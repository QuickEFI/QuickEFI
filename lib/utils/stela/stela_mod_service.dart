import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;
import 'package:quickefi/utils/app_paths.dart';
import 'package:quickefi/utils/device_util.dart';
import 'package:quickefi/utils/image/usb_disk_service.dart';
import 'package:quickefi/utils/log/log.dart';
import 'package:quickefi/utils/update/github_releases.dart';
import 'package:quickefi/utils/update/update_http.dart';

/// 一个适用于当前平台的 StelaMod 发布版本。
class StelaModRelease {
  const StelaModRelease({
    required this.repo,
    required this.release,
    required this.asset,
  });

  /// 实际提供发布包的仓库（StelaMod 主仓库暂无 Release，
  /// 目前由 reece-builds/Stela-Mods 提供测试构建）。
  final String repo;
  final GithubReleaseInfo release;
  final GithubReleaseAsset asset;

  String get tag => release.tag;
  String get title => release.name;
  String get publishedAt => release.publishedAt ?? '';
  String get assetName => asset.name;
  int get assetSize => asset.size;

  String get version => tag.replaceFirst(RegExp(r'^[vV]'), '');
}

/// 本地已落盘的 Stela 引擎。
class StelaModInstall {
  const StelaModInstall({
    required this.path,
    required this.tag,
    required this.title,
    required this.repo,
    required this.assetName,
  });

  final String path;
  final String tag;
  final String title;
  final String repo;
  final String assetName;

  String get version => tag.replaceFirst(RegExp(r'^[vV]'), '');
}

/// 运行中的 stela 进程。
class StelaModRun {
  StelaModRun(this._process);

  final Process _process;

  Future<int> get exitCode => _process.exitCode;

  void stop() {
    try {
      _process.kill();
    } catch (error) {
      Log('停止 stela 失败: $error');
    }
  }
}

/// StelaMod（x86 PC 上的 Apple Silicon 层）U 盘安装器的下载、运行与维护。
///
/// 引擎本体来自 Stela 官方 `stela` 命令行：创建/更新/修复 U 盘的能力全在
/// 二进制里（内嵌 `stela.efi`），本服务只负责下载、参数拼装与输出转发。
class StelaModService {
  const StelaModService._();

  /// 用户要求支持的项目。
  static const String sourceRepo = 'QuickEFI/StelaMod';

  /// 按顺序查找发布包的仓库：主仓库暂时没有 Release，测试构建在这里。
  static const List<String> releaseRepos = [
    'QuickEFI/StelaMod',
    'reece-builds/Stela-Mods',
  ];

  static const String releasesPage =
      'https://github.com/reece-builds/Stela-Mods/releases';

  /// 离线安装（整包 IPSW 写入 U 盘）的最小容量，与 stela 的 FULL_MIN 一致。
  static const int offlineMinBytes = 26 * 1024 * 1024 * 1024;

  /// 支持创建 U 盘的平台。
  static bool get isSupported => Device.isWindows || Device.isMacOS;

  static String get binaryName => Platform.isWindows ? 'stela.exe' : 'stela';

  // --- 本地安装 -------------------------------------------------------------

  static Future<Directory> rootDir() async {
    return Directory(await AppPaths.sub('stelamod'));
  }

  static Future<File> binaryFile() async {
    final root = await rootDir();
    return File(p.join(root.path, 'bin', binaryName));
  }

  static Future<File> _manifestFile() async {
    final root = await rootDir();
    return File(p.join(root.path, 'install.json'));
  }

  /// 下载缓存与 stela 自己的镜像缓存目录。
  static Future<Directory> cacheDir() async {
    return Directory(await AppPaths.sub(p.join('stelamod', 'cache')));
  }

  /// 读取本地引擎；二进制存在即视为可用（manifest 可能来自旧版本）。
  static Future<StelaModInstall?> installed() async {
    final binary = await binaryFile();
    if (!await binary.exists()) return null;
    var tag = '';
    var title = '';
    var repo = '';
    var asset = '';
    try {
      final manifest = await _manifestFile();
      if (await manifest.exists()) {
        final decoded = jsonDecode(await manifest.readAsString());
        if (decoded is Map) {
          tag = decoded['tag']?.toString() ?? '';
          title = decoded['title']?.toString() ?? '';
          repo = decoded['repo']?.toString() ?? '';
          asset = decoded['asset']?.toString() ?? '';
        }
      }
    } catch (error) {
      Log('读取 StelaMod 安装信息失败: $error');
    }
    if (tag.isEmpty) {
      tag = await version(binary) ?? '';
    }
    return StelaModInstall(
      path: binary.path,
      tag: tag,
      title: title,
      repo: repo,
      assetName: asset,
    );
  }

  /// `stela --version` 输出 `stela 0.5.103`，只取版本号。
  static Future<String?> version(File binary) async {
    if (!await binary.exists()) return null;
    try {
      final result = await Process.run(
        binary.path,
        ['--version'],
      ).timeout(const Duration(seconds: 15));
      final text = result.stdout.toString().trim();
      if (result.exitCode != 0 || text.isEmpty) return null;
      return text.split(RegExp(r'\s+')).last;
    } catch (error) {
      Log('读取 stela 版本失败: $error');
      return null;
    }
  }

  // --- 发布包 ---------------------------------------------------------------

  /// 当前平台对应的发布包。
  static GithubReleaseAsset? pickAsset(GithubReleaseInfo release) {
    for (final asset in release.assets) {
      final name = asset.name.toLowerCase();
      if (Platform.isWindows &&
          name.contains('windows') &&
          name.endsWith('.zip')) {
        return asset;
      }
      if (Platform.isMacOS &&
          name.contains('macos') &&
          name.endsWith('.tar.gz')) {
        return asset;
      }
      if (Platform.isLinux &&
          name.contains('linux') &&
          name.endsWith('.tar.gz')) {
        return asset;
      }
    }
    return null;
  }

  /// 最新可用发布：先查主仓库，退回提供测试构建的仓库。
  static Future<StelaModRelease> fetchLatest() async {
    Object? lastError;
    for (final repo in releaseRepos) {
      try {
        final releases = await GithubReleasesService.fetch(repo, perPage: 8);
        for (final release in releases) {
          final asset = pickAsset(release);
          if (asset == null) continue;
          return StelaModRelease(
            repo: repo,
            release: release,
            asset: asset,
          );
        }
      } catch (error) {
        lastError = error;
      }
    }
    throw StateError(
      lastError == null
          ? '没有找到适用于当前平台的 StelaMod 发布包'
          : '获取 StelaMod 发布包失败：$lastError',
    );
  }

  /// 下载并解压引擎，返回可执行文件。已下载的发布包会复用。
  static Future<File> download(
    StelaModRelease release, {
    void Function(double? fraction, int received, int total)? onProgress,
    void Function(String stage)? onStage,
  }) async {
    final root = await rootDir();
    final downloadDir =
        Directory(p.join(root.path, 'downloads', _safe(release.tag)));
    await downloadDir.create(recursive: true);
    final archiveFile =
        File(p.join(downloadDir.path, _safe(release.assetName)));

    if (!await archiveFile.exists()) {
      onStage?.call('下载 ${release.assetName}');
      await UpdateHttp.download(
        _downloadUrls(release.asset.downloadUrl),
        archiveFile,
        onProgress: onProgress,
        timeout: const Duration(seconds: 60),
      );
    }

    onStage?.call('校验下载');
    await _verifyChecksum(release, archiveFile);

    onStage?.call('解压引擎');
    final binary = await _extractBinary(archiveFile);
    onStage?.call('校验引擎');
    final version = await StelaModService.version(binary);
    if (version == null) {
      await binary.delete();
      throw StateError('下载的 stela 无法运行，请稍后重试或手动放置引擎');
    }

    final manifest = await _manifestFile();
    await manifest.writeAsString(
      jsonEncode({
        'tag': release.tag,
        'title': release.title,
        'repo': release.repo,
        'asset': release.assetName,
        'installedAt': DateTime.now().toIso8601String(),
        'version': version,
      }),
      flush: true,
    );
    return binary;
  }

  /// 用发布附带的 SHA256SUMS 校验下载包；校验失败时删除，防止执行损坏的引擎。
  static Future<void> _verifyChecksum(
    StelaModRelease release,
    File archive,
  ) async {
    GithubReleaseAsset? sums;
    for (final asset in release.release.assets) {
      if (asset.name.toUpperCase() == 'SHA256SUMS') {
        sums = asset;
        break;
      }
    }
    if (sums == null) return;
    final sumsFile = File(p.join(archive.parent.path, 'SHA256SUMS'));
    try {
      if (!await sumsFile.exists()) {
        await UpdateHttp.download(
          _downloadUrls(sums.downloadUrl),
          sumsFile,
          timeout: const Duration(seconds: 30),
        );
      }
      String? expected;
      for (final line
          in (await sumsFile.readAsString()).split(RegExp(r'\r?\n'))) {
        final parts = line.trim().split(RegExp(r'\s+'));
        if (parts.length >= 2 && parts.last == release.assetName) {
          expected = parts.first.toLowerCase();
          break;
        }
      }
      if (expected == null) return;
      final digest = await sha256.bind(archive.openRead()).first;
      if (digest.toString().toLowerCase() != expected) {
        await archive.delete();
        throw StateError('sha256 校验失败，已删除下载文件');
      }
    } on StateError {
      rethrow;
    } catch (error) {
      // 校验文件读不到并不影响安装，保留日志以便排查。
      Log('StelaMod 校验和读取失败: $error');
    }
  }

  static Future<File> _extractBinary(File archiveFile) async {
    final bytes = await archiveFile.readAsBytes();
    final Archive archive;
    if (archiveFile.path.toLowerCase().endsWith('.zip')) {
      archive = ZipDecoder().decodeBytes(bytes);
    } else {
      archive = TarDecoder().decodeBytes(GZipDecoder().decodeBytes(bytes));
    }

    ArchiveFile? found;
    for (final entry in archive) {
      if (!entry.isFile) continue;
      final name = p.basename(entry.name.replaceAll('\\', '/')).toLowerCase();
      if (name == binaryName) {
        found = entry;
        break;
      }
    }
    if (found == null) {
      throw StateError('发布包内没有 $binaryName');
    }

    final target = await binaryFile();
    await target.parent.create(recursive: true);
    final data = found.readBytes();
    if (data == null) throw StateError('发布包内的 $binaryName 为空');
    await target.writeAsBytes(data, flush: true);
    if (!Platform.isWindows) {
      await Process.run('chmod', ['+x', target.path]);
    }
    return target;
  }

  static List<String> _downloadUrls(String url) {
    final urls = <String>[
      url,
      GithubReleasesService.proxied(url),
      'https://ghproxy.net/$url',
      'https://gh-proxy.com/$url',
      'https://ghfast.top/$url',
    ];
    final seen = <String>{};
    return [
      for (final item in urls)
        if (item.trim().isNotEmpty && seen.add(item)) item,
    ];
  }

  // --- U 盘 -----------------------------------------------------------------

  /// stela 接受的整盘名称：Windows `PhysicalDriveN`，macOS `diskN`。
  static String wholeDiskId(UsbDisk disk) {
    if (Device.isWindows) return 'PhysicalDrive${disk.number}';
    final base = p.basename(disk.devicePath);
    if (base.isNotEmpty && base != '.' && base != p.separator) return base;
    return 'disk${disk.number}';
  }

  /// stela 用十进制 GB 的一位小数显示容量，并要求用户键入同样的文本。
  static String sizeText(int bytes) {
    if (bytes <= 0) return '大小未知';
    return '${(bytes / 1e9).toStringAsFixed(1)} GB';
  }

  /// 与 stela `names_disk` 相同的规则：型号名，或显示的容量（也接受整数 GB）。
  static bool confirmsDisk(UsbDisk disk, String typed) {
    String squeeze(String text) =>
        text.replaceAll(RegExp(r'\s+'), '').toLowerCase();

    final value = squeeze(typed);
    if (value.isEmpty) return false;
    if (value == squeeze(disk.name)) return true;
    final shown = squeeze(sizeText(disk.sizeBytes));
    if (value == shown) return true;
    if (shown.endsWith('gb')) {
      final number = shown.substring(0, shown.length - 2);
      if (number.endsWith('.0')) {
        final whole = number.substring(0, number.length - 2);
        return value == '${whole}gb';
      }
    }
    return false;
  }

  // --- 命令参数 -------------------------------------------------------------

  static List<String> createArgs({
    required UsbDisk disk,
    required String installer,
    required String macos,
    required String downloadDir,
    String? wifiSsid,
    String? wifiPassphraseFile,
  }) {
    return [
      'create',
      wholeDiskId(disk),
      '--confirm-disk',
      sizeText(disk.sizeBytes),
      '--installer',
      installer,
      '--macos',
      macos,
      '--download-dir',
      downloadDir,
      if (wifiSsid != null && wifiSsid.trim().isNotEmpty) ...[
        '--wifi',
        wifiSsid.trim(),
        if (wifiPassphraseFile != null) ...[
          '--wifi-passphrase-file',
          wifiPassphraseFile,
        ],
      ],
      '-y',
    ];
  }

  static List<String> statusArgs(String stick) => ['status', stick];

  static List<String> updateArgs(String stick, String downloadDir) => [
        'update',
        stick,
        '--download-dir',
        downloadDir,
        '-y',
      ];

  static List<String> repairArgs(String stick, String downloadDir) => [
        'repair',
        stick,
        '--download-dir',
        downloadDir,
        '-y',
      ];

  static List<String> logArgs(String? stick, String outputPath) => [
        'log',
        if (stick != null && stick.trim().isNotEmpty) stick.trim(),
        '--output',
        outputPath,
      ];

  static List<String> uninstallArgs(String stick) => ['uninstall', stick];

  // --- 运行 -----------------------------------------------------------------

  /// 启动 stela，合并 stdout / stderr 逐行回调；调用方负责等待退出码。
  static Future<StelaModRun> start(
    File binary,
    List<String> args, {
    required void Function(String line) onLine,
  }) async {
    final process = await Process.start(binary.path, args, runInShell: false);
    unawaited(process.stdin.close());
    const decoder = Utf8Decoder(allowMalformed: true);
    void listen(Stream<List<int>> stream) {
      stream.transform(decoder).transform(const LineSplitter()).listen(onLine);
    }

    listen(process.stdout);
    listen(process.stderr);
    Log('stela ${args.join(' ')}');
    return StelaModRun(process);
  }

  /// 去掉终端控制字符，供日志面板显示。
  static String cleanLine(String line) {
    return line
        .replaceAll(RegExp(r'\x1B\[[0-9;?]*[ -/]*[@-~]'), '')
        .trimRight();
  }

  static String _safe(String value) {
    final cleaned = value.replaceAll(RegExp(r'[^0-9A-Za-z._-]'), '_');
    return cleaned.isEmpty ? 'unknown' : cleaned;
  }
}
