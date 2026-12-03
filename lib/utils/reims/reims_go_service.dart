import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:quickefi/utils/app_paths.dart';
import 'package:quickefi/utils/constant.dart';
import 'package:quickefi/utils/update/github_releases.dart';
import 'package:quickefi/utils/update/update_http.dart';
import 'package:sp_util/sp_util.dart';

/// Reims-Go 相关错误：消息可直接展示给用户。
class ReimsGoException implements Exception {
  const ReimsGoException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// GitHub 下载镜像（与 OCLP 页面一致的选项）。
class ReimsDownloadMirror {
  const ReimsDownloadMirror(this.label, this.prefix);

  final String label;
  final String prefix;

  static const options = [
    ReimsDownloadMirror('直连', ''),
    ReimsDownloadMirror('ghproxy.net', 'https://ghproxy.net/'),
    ReimsDownloadMirror('gh-proxy.com', 'https://gh-proxy.com/'),
    ReimsDownloadMirror('ghfast.top', 'https://ghfast.top/'),
  ];
}

/// 命令行执行结果。
class ReimsCommandResult {
  const ReimsCommandResult({
    required this.args,
    required this.exitCode,
    required this.stdout,
    required this.stderr,
  });

  final List<String> args;
  final int exitCode;
  final String stdout;
  final String stderr;

  bool get ok => exitCode == 0;

  String get output => stdout.trim().isNotEmpty ? stdout.trim() : stderr.trim();
}

/// 已安装的运行时（QEMU + reims-vgpu 组件）。
class ReimsInstalledRuntime {
  const ReimsInstalledRuntime({
    required this.commit,
    required this.kind,
    required this.qemuVersion,
    required this.directory,
    required this.active,
  });

  final String commit;
  final String kind;
  final String qemuVersion;
  final String directory;
  final bool active;
}

/// 在线可下载的运行时。
class ReimsRuntimeRelease {
  const ReimsRuntimeRelease({
    required this.commit,
    required this.channel,
    required this.publishedAt,
    required this.size,
    required this.installed,
  });

  final String commit;
  final String channel;
  final String publishedAt;
  final String size;
  final bool installed;
}

/// Apple 发布的一个 macOS 安装器（镜像来源）。
class ReimsInstallerEntry {
  const ReimsInstallerEntry({
    required this.version,
    required this.build,
    required this.title,
    required this.posted,
    required this.size,
  });

  final String version;
  final String build;
  final String title;
  final String posted;
  final String size;

  /// 适合显示的名称，例如 `Tahoe 26.7.3`。
  String get label => '$title $version'.trim();

  /// 作为虚拟机创建时的 macOS 版本标识。
  String get family => title.toLowerCase().trim();
}

/// 已下载到数据目录的安装器。
class ReimsCachedInstaller {
  const ReimsCachedInstaller({
    required this.name,
    required this.size,
    required this.title,
  });

  final String name;
  final String size;
  final String title;
}

/// `reims-go vm list` 返回的虚拟机（镜像）信息。
class ReimsVmInfo {
  const ReimsVmInfo({
    required this.name,
    required this.driverId,
    required this.state,
    required this.cpus,
    required this.memory,
    required this.diskSummary,
    required this.directory,
    required this.pid,
    required this.sshPort,
    this.capabilities = const [],
  });

  factory ReimsVmInfo.fromJson(Map<String, dynamic> json) {
    return ReimsVmInfo(
      name: (json['name'] ?? '').toString(),
      driverId: (json['driver_id'] ?? '').toString(),
      state: (json['state'] ?? 'stopped').toString(),
      cpus: (json['cpus'] as num?)?.toInt() ?? 0,
      memory: (json['memory'] ?? '').toString(),
      diskSummary: (json['disk_summary'] ?? '').toString(),
      directory: (json['directory'] ?? '').toString(),
      pid: (json['pid'] as num?)?.toInt(),
      sshPort: (json['ssh_port'] as num?)?.toInt() ?? 0,
      capabilities: (json['capabilities'] as List? ?? const [])
          .map((item) => item.toString())
          .toList(growable: false),
    );
  }

  final String name;
  final String driverId;
  final String state;
  final int cpus;
  final String memory;
  final String diskSummary;
  final String directory;
  final int? pid;
  final int sshPort;

  /// Reims-Go 声明支持的驱动能力（snapshot、cow_clone、resize、qmp…）。
  final List<String> capabilities;

  bool supports(String capability) => capabilities.contains(capability);

  bool get isRunning => state.toLowerCase() == 'running';

  bool get isBroken =>
      state.toLowerCase() == 'broken' ||
      state.toLowerCase() == 'driver_unavailable';

  /// 状态中文标签。
  String get stateLabel => switch (state.toLowerCase()) {
        'running' => '运行中',
        'stopped' => '已停止',
        'suspended' => '已挂起',
        'broken' => '配置异常',
        'driver_unavailable' => '驱动不可用',
        _ => state.isEmpty ? '未知' : state,
      };
}

/// 显卡信息（来自 doctor）。
class ReimsGpuInfo {
  const ReimsGpuInfo({
    required this.name,
    required this.kind,
    required this.compatibility,
    required this.driverVersion,
    required this.vulkanVersion,
  });

  factory ReimsGpuInfo.fromJson(Map<String, dynamic> json) {
    return ReimsGpuInfo(
      name: (json['name'] ?? '').toString(),
      kind: (json['kind'] ?? '').toString(),
      compatibility: (json['compat'] ?? '').toString(),
      driverVersion: (json['driver_version'] ?? '').toString(),
      vulkanVersion: (json['vulkan_version'] ?? '').toString(),
    );
  }

  final String name;
  final String kind;
  final String compatibility;
  final String driverVersion;
  final String vulkanVersion;
}

/// `reims-go doctor --json` 的宿主机检查结果。
class ReimsDoctorReport {
  const ReimsDoctorReport({
    required this.os,
    required this.arch,
    required this.logicalCpus,
    required this.physicalCores,
    required this.totalRamGb,
    required this.availRamGb,
    required this.freeDiskGb,
    required this.whpx,
    required this.gpus,
    required this.dataRoot,
    required this.runtimeCommit,
  });

  factory ReimsDoctorReport.fromJson(Map<String, dynamic> root) {
    final host = (root['host'] as Map?)?.cast<String, dynamic>() ?? const {};
    final runtime = (root['runtime'] as Map?)?.cast<String, dynamic>();
    final gpus = (host['gpus'] as List? ?? const [])
        .whereType<Map>()
        .map((item) => ReimsGpuInfo.fromJson(item.cast<String, dynamic>()))
        .toList();
    return ReimsDoctorReport(
      os: (host['os'] ?? '').toString(),
      arch: (host['arch'] ?? '').toString(),
      logicalCpus: (host['logical_cpus'] as num?)?.toInt() ?? 0,
      physicalCores: (host['physical_cores'] as num?)?.toInt() ?? 0,
      totalRamGb: (host['total_ram_gb'] as num?)?.toDouble() ?? 0,
      availRamGb: (host['avail_ram_gb'] as num?)?.toDouble() ?? 0,
      freeDiskGb: (host['free_disk_gb'] as num?)?.toDouble() ?? 0,
      whpx: (host['whpx'] ?? '').toString(),
      gpus: gpus,
      dataRoot: (host['data_root'] ?? '').toString(),
      runtimeCommit:
          runtime == null ? '' : (runtime['commit'] ?? '').toString(),
    );
  }

  final String os;
  final String arch;
  final int logicalCpus;
  final int physicalCores;
  final double totalRamGb;
  final double availRamGb;
  final double freeDiskGb;

  /// `ready` / `no_hypervisor` / `missing` / `unsupported`。
  final String whpx;
  final List<ReimsGpuInfo> gpus;
  final String dataRoot;
  final String runtimeCommit;

  bool get whpxReady => whpx == 'ready';

  String get whpxLabel => switch (whpx) {
        'ready' => '已就绪',
        'no_hypervisor' => '未开启虚拟化',
        'missing' => '未启用 WHPX',
        'unsupported' => '不支持',
        _ => whpx.isEmpty ? '未知' : whpx,
      };
}

/// Reims-Go 命令行与安装管理。
///
/// 所有命令都显式传入 `--data-root`，让 `vm start` 在命令行进程内启动，
/// 不依赖 Reims-Go 桌面窗口（窗口未打开时也不会拉起托盘进程）。
class ReimsGoService {
  ReimsGoService({String? exePath, String? dataRoot})
      : _exePathOverride = exePath ?? _readPref(Constant.reimsGoExePath),
        _dataRootOverride = dataRoot ?? _readPref(Constant.reimsGoDataRoot);

  static ReimsGoService? _shared;

  /// 延迟到 SpUtil 初始化之后创建，避免读不到自定义路径。
  static ReimsGoService get instance => _shared ??= ReimsGoService();

  static const String repo = 'Nwflower/Reims-Go';
  static const String projectUrl = 'https://github.com/Nwflower/Reims-Go';
  static const String releasesUrl = '$projectUrl/releases';
  static const String docsUrl = '$projectUrl#readme';

  String _exePathOverride;
  String _dataRootOverride;
  final Map<String, Process> _startProcesses = {};

  GithubReleaseInfo? _latestRelease;
  DateTime? _latestFetchedAt;

  /// QuickEFI 管理的 Reims-Go 目录。
  static String get managedRoot => p.join(AppPaths.rootSync(), 'reims_go');

  static String get managedExe => p.join(managedRoot, 'reims-go.exe');

  static String get managedDataRoot => p.join(managedRoot, 'data');

  /// 实际使用的可执行文件：自定义路径优先，否则使用内置安装目录。
  String get exePath =>
      _exePathOverride.trim().isEmpty ? managedExe : _exePathOverride.trim();

  /// 实际使用的数据目录（运行时、镜像、安装包都在这里）。
  String get dataRoot {
    final custom = _dataRootOverride.trim();
    return custom.isEmpty ? managedDataRoot : custom;
  }

  bool get usesManagedExe => p.equals(exePath, managedExe);

  bool get isClientInstalled => File(exePath).existsSync();

  bool get hasRunningStartProcess => _startProcesses.isNotEmpty;

  /// 自定义可执行文件路径；传空字符串恢复为内置安装。
  Future<void> setExePath(String? path) async {
    final value = path?.trim() ?? '';
    _exePathOverride = value;
    try {
      await SpUtil.putString(Constant.reimsGoExePath, value);
    } catch (_) {
      // SpUtil 未初始化（测试）时仅影响持久化。
    }
  }

  /// 自定义数据目录；传空字符串恢复默认。
  Future<void> setDataRoot(String? path) async {
    final value = path?.trim() ?? '';
    _dataRootOverride = value;
    try {
      await SpUtil.putString(Constant.reimsGoDataRoot, value);
    } catch (_) {}
  }

  /// 检测已有的 Reims-Go 数据目录（%APPDATA%\reims-go\location.json）。
  static String? detectExistingDataRoot() {
    final appData = Platform.environment['APPDATA']?.trim() ?? '';
    if (appData.isEmpty) return null;
    final location = File(p.join(appData, 'reims-go', 'location.json'));
    if (!location.existsSync()) return null;
    try {
      final decoded = jsonDecode(location.readAsStringSync());
      if (decoded is! Map) return null;
      final root = (decoded['data_root'] ?? '').toString().trim();
      if (root.isEmpty || !Directory(root).existsSync()) return null;
      return root;
    } catch (_) {
      return null;
    }
  }

  /// PATH 中或常见位置已有的 reims-go.exe。
  static Future<String?> detectExistingExe() async {
    if (File(managedExe).existsSync()) return managedExe;
    try {
      final result = await Process.run('where', ['reims-go.exe']);
      if (result.exitCode == 0) {
        for (final line in result.stdout.toString().split(RegExp(r'\r?\n'))) {
          final path = line.trim();
          if (path.isNotEmpty && File(path).existsSync()) return path;
        }
      }
    } catch (_) {
      // 忽略：没有 PATH 项时继续返回 null。
    }
    return null;
  }

  Future<void> ensureClientInstalled() async {
    if (!isClientInstalled) {
      throw const ReimsGoException('尚未安装 Reims-Go 客户端');
    }
  }

  /// 读取客户端版本。未安装或执行失败时返回 null。
  Future<String?> clientVersion() async {
    if (!isClientInstalled) return null;
    try {
      final result =
          await run(['version'], timeout: const Duration(seconds: 20));
      if (!result.ok) return null;
      final match = RegExp(r'reims-go\s+(\S+)').firstMatch(result.stdout);
      final raw = match?.group(1) ?? result.output;
      return raw.replaceFirst(RegExp(r'^[vV]'), '').trim();
    } catch (_) {
      return null;
    }
  }

  /// 最近一次发布信息（5 分钟内复用缓存）。
  Future<GithubReleaseInfo> latestRelease({bool refresh = false}) async {
    final cached = _latestRelease;
    final fetchedAt = _latestFetchedAt;
    if (!refresh &&
        cached != null &&
        fetchedAt != null &&
        DateTime.now().difference(fetchedAt) < const Duration(minutes: 5)) {
      return cached;
    }
    final releases = await GithubReleasesService.fetch(repo, perPage: 10);
    final release = pickClientRelease(releases);
    if (release == null) {
      throw const ReimsGoException('发布列表中没有找到 Windows x64 安装包');
    }
    _latestRelease = release;
    _latestFetchedAt = DateTime.now();
    return release;
  }

  static GithubReleaseInfo? pickClientRelease(
    List<GithubReleaseInfo> releases,
  ) {
    // 只接受 v1.2.3 形式的正式版本，跳过 dev 每日构建与 runtime-* 标签。
    final stableTag = RegExp(r'^v\d+\.\d+\.\d+$');
    for (final release in releases) {
      if (!stableTag.hasMatch(release.tag)) continue;
      if (pickClientAsset(release) != null) return release;
    }
    return null;
  }

  static GithubReleaseAsset? pickClientAsset(GithubReleaseInfo release) {
    for (final asset in release.assets) {
      final name = asset.name.toLowerCase();
      if (name.endsWith('windows-amd64.exe') && !name.contains('sha')) {
        return asset;
      }
    }
    for (final asset in release.assets) {
      final name = asset.name.toLowerCase();
      if (name.endsWith('windows-amd64.zip') && !name.contains('sha')) {
        return asset;
      }
    }
    return null;
  }

  /// 运行时发布仓库（reims-go 组织发布的 Windows 便携运行时）。
  static const String runtimeRepo = 'reims-go/reims-vgpu';

  /// `runtime-<commit>` 标签里的 commit；不是运行时发布时返回空串。
  static String runtimeCommitOf(GithubReleaseInfo release) {
    const prefix = 'runtime-';
    final tag = release.tag.trim();
    if (!tag.startsWith(prefix) || tag.length <= prefix.length) return '';
    return tag.substring(prefix.length);
  }

  /// 指定 commit 的 Windows 运行时包（`.tar.zst`）。
  static GithubReleaseAsset? runtimeAssetOf(
    GithubReleaseInfo release,
    String commit,
  ) {
    final suffix = '-win-x64-$commit.tar.zst'.toLowerCase();
    for (final asset in release.assets) {
      if (asset.name.toLowerCase().endsWith(suffix)) return asset;
    }
    return null;
  }

  /// 发布是否标注为 alpha（运行时目前全部是 alpha 通道）。
  static bool isAlphaRuntime(GithubReleaseInfo release) {
    final text = '${release.name} ${release.tag}'.toLowerCase();
    return text.contains('alpha');
  }

  /// CLI 失败是否属于网络/证书问题——这类失败可以改用镜像下载。
  static bool isNetworkFailure(String message) {
    final lower = message.toLowerCase();
    return lower.contains('x509') ||
        lower.contains('certificate') ||
        lower.contains('tls:') ||
        lower.contains('handshake') ||
        lower.contains('dial tcp') ||
        lower.contains('no such host') ||
        lower.contains('connection refused') ||
        lower.contains('connection reset') ||
        lower.contains('i/o timeout') ||
        lower.contains('proxyconnect');
  }

  /// 人类可读的字节数（与页面上的显示保持一致）。
  static String formatBytes(int bytes) {
    if (bytes <= 0) return '0 MB';
    final mb = bytes / (1024 * 1024);
    if (mb >= 1024) return '${(mb / 1024).toStringAsFixed(1)} GB';
    return '${mb.toStringAsFixed(0)} MB';
  }

  /// 下载候选地址：所选镜像优先，其次其它镜像，最后直连。
  ///
  /// 单个镜像的证书或网络出问题时不必让用户手动切换。
  static List<String> downloadCandidates(
    String url,
    ReimsDownloadMirror mirror,
  ) {
    final seen = <String>{};
    return [
      if (mirror.prefix.isEmpty) url else '${mirror.prefix}$url',
      for (final option in ReimsDownloadMirror.options)
        if (option.prefix.isNotEmpty) '${option.prefix}$url',
      url,
    ].where(seen.add).toList(growable: false);
  }

  /// 下载并安装最新的 Reims-Go 客户端。
  Future<File> downloadClient({
    required GithubReleaseInfo release,
    required GithubReleaseAsset asset,
    required ReimsDownloadMirror mirror,
    void Function(double? fraction, int received, int total)? onProgress,
  }) async {
    if (asset.name.toLowerCase().endsWith('.zip')) {
      throw const ReimsGoException('暂不支持从 ZIP 包安装，请改用 EXE 资产');
    }
    if (hasRunningStartProcess) {
      throw const ReimsGoException('请先在镜像管理里停止正在启动的镜像，再更新客户端');
    }
    final target = File(managedExe);
    await target.parent.create(recursive: true);
    final temp = File('${target.path}.download');
    final urls = downloadCandidates(asset.downloadUrl, mirror);
    await UpdateHttp.download(
      urls,
      temp,
      onProgress: onProgress,
      expectedBytes: asset.size,
    );
    final length = await temp.length();
    if (length < 1024 * 1024) {
      try {
        await temp.delete();
      } catch (_) {}
      throw const ReimsGoException('下载的客户端文件不完整');
    }
    final backup = File('${target.path}.old');
    try {
      if (await backup.exists()) await backup.delete();
      // 先改名旧文件；文件被占用时这里就会失败，不会破坏现有安装。
      if (await target.exists()) await target.rename(backup.path);
      await temp.rename(target.path);
      try {
        if (await backup.exists()) await backup.delete();
      } catch (_) {}
    } on FileSystemException catch (error) {
      if (!await target.exists() && await backup.exists()) {
        try {
          await backup.rename(target.path);
        } catch (_) {}
      }
      throw ReimsGoException('替换客户端失败，请先关闭正在运行的 Reims-Go：$error');
    }
    await setExePath('');
    return target;
  }

  /// 已安装运行时列表。
  Future<List<ReimsInstalledRuntime>> installedRuntimes() async {
    await ensureClientInstalled();
    final result =
        await run(['runtime', 'list'], timeout: const Duration(seconds: 60));
    if (!result.ok) throw ReimsGoException(failureMessage(result));
    return parseRuntimeList(result.stdout);
  }

  /// 在线运行时列表。
  ///
  /// CLI 走不通 GitHub 时（企业代理/杀毒软件的 HTTPS 拦截会让 Go 的
  /// `x509` 校验失败），改用 QuickEFI 的镜像通道读取同一份发布列表。
  Future<List<ReimsRuntimeRelease>> availableRuntimes({
    bool alpha = false,
  }) async {
    await ensureClientInstalled();
    final result = await run(
      ['runtime', 'available', if (alpha) '--alpha'],
      timeout: const Duration(seconds: 90),
    );
    if (result.ok) return parseRuntimeAvailable(result.stdout);
    final message = failureMessage(result);
    if (!isNetworkFailure(message)) throw ReimsGoException(message);
    try {
      return await _runtimeReleasesFromGithub(alpha: alpha);
    } catch (_) {
      throw ReimsGoException(message);
    }
  }

  /// 安装运行时；[commit] 为空表示安装最新稳定版。
  ///
  /// `reims-go` 自己拉取运行时时无法使用镜像，证书被拦截时退回到
  /// 「用镜像下载运行时包 → `runtime install <archive>`」。
  Future<void> installRuntime({
    String? commit,
    bool alpha = false,
    ReimsDownloadMirror? mirror,
    void Function(String line)? onLine,
  }) async {
    await ensureClientInstalled();
    final result = await run(
      [
        'runtime',
        'fetch',
        if (commit != null && commit.trim().isNotEmpty)
          commit.trim()
        else
          'latest',
        if (alpha) '--alpha',
      ],
      timeout: const Duration(minutes: 90),
      onLine: onLine,
    );
    if (result.ok) return;
    final message = failureMessage(result);
    if (!isNetworkFailure(message)) throw ReimsGoException(message);
    try {
      await _installRuntimeFromGithub(
        commit: commit,
        alpha: alpha,
        mirror: mirror ?? ReimsDownloadMirror.options.first,
        onLine: onLine,
      );
    } catch (error) {
      throw ReimsGoException('在线安装失败（GitHub 连接异常），镜像下载安装也没成功：$error');
    }
  }

  /// 切换活动运行时。
  Future<void> activateRuntime(String commit) async {
    await ensureClientInstalled();
    final result = await run(['runtime', 'use', commit],
        timeout: const Duration(seconds: 60));
    if (!result.ok) throw ReimsGoException(failureMessage(result));
  }

  /// 从 GitHub 发布列表重建「在线运行时」（CLI 连不上 GitHub 时使用）。
  Future<List<ReimsRuntimeRelease>> _runtimeReleasesFromGithub({
    required bool alpha,
  }) async {
    final releases =
        await GithubReleasesService.fetch(runtimeRepo, perPage: 100);
    final installed = <String>{};
    try {
      for (final runtime in await installedRuntimes()) {
        installed.add(runtime.commit);
      }
    } catch (_) {
      // 本地列表读不到时只影响「已安装」标记。
    }

    final result = <ReimsRuntimeRelease>[];
    for (final release in releases) {
      final commit = runtimeCommitOf(release);
      if (commit.isEmpty) continue;
      final asset = runtimeAssetOf(release, commit);
      if (asset == null) continue;
      final isAlpha = isAlphaRuntime(release);
      if (isAlpha && !alpha) continue;
      final published = release.publishedAt ?? '';
      result.add(
        ReimsRuntimeRelease(
          commit: commit,
          channel: isAlpha ? 'alpha' : 'stable',
          publishedAt:
              published.length >= 10 ? published.substring(0, 10) : published,
          size: formatBytes(asset.size),
          installed: installed.contains(commit),
        ),
      );
    }
    return result;
  }

  /// 用镜像下载运行时包，再交给 `runtime install` 校验安装。
  Future<void> _installRuntimeFromGithub({
    required String? commit,
    required bool alpha,
    required ReimsDownloadMirror mirror,
    void Function(String line)? onLine,
  }) async {
    final releases =
        await GithubReleasesService.fetch(runtimeRepo, perPage: 100);
    final wanted = commit?.trim() ?? '';
    GithubReleaseAsset? asset;
    var pickedCommit = '';
    for (final release in releases) {
      final candidate = runtimeCommitOf(release);
      if (candidate.isEmpty) continue;
      if (wanted.isNotEmpty) {
        if (candidate != wanted) continue;
      } else if (isAlphaRuntime(release) && !alpha) {
        continue;
      }
      final found = runtimeAssetOf(release, candidate);
      if (found == null) continue;
      asset = found;
      pickedCommit = candidate;
      break;
    }
    if (asset == null) {
      throw ReimsGoException(
        wanted.isEmpty ? '发布列表里没有可用的运行时' : '发布列表里没有 $wanted 对应的运行时',
      );
    }

    final tempDir =
        await Directory.systemTemp.createTemp('quickefi_reims_runtime_');
    final archive = File(p.join(tempDir.path, asset.name));
    try {
      onLine?.call('CLI 无法连接 GitHub，改用镜像下载 ${asset.name}');
      var lastPercent = -1;
      await UpdateHttp.download(
        downloadCandidates(asset.downloadUrl, mirror),
        archive,
        expectedBytes: asset.size,
        timeout: const Duration(minutes: 5),
        onProgress: (fraction, received, total) {
          final percent = fraction == null ? -1 : (fraction * 100).round();
          if (percent < 0) {
            onLine?.call('下载中 ${formatBytes(received)}');
            return;
          }
          if (percent == lastPercent) return;
          lastPercent = percent;
          onLine?.call(
            '下载中 $percent% ${formatBytes(received)} / ${formatBytes(total)}',
          );
        },
      );
      onLine?.call('下载完成，开始校验并安装运行时');
      final install = await run(
        ['runtime', 'install', archive.path],
        timeout: const Duration(minutes: 30),
        onLine: onLine,
      );
      if (!install.ok) throw ReimsGoException(failureMessage(install));

      final installedList = await installedRuntimes();
      if (!installedList.any((runtime) => runtime.active)) {
        await activateRuntime(pickedCommit);
      }
      onLine?.call('运行时 $pickedCommit 已安装');
    } finally {
      try {
        await tempDir.delete(recursive: true);
      } catch (_) {}
    }
  }

  /// 环境检查。
  Future<ReimsDoctorReport> doctor() async {
    await ensureClientInstalled();
    final result =
        await run(['doctor', '--json'], timeout: const Duration(seconds: 90));
    if (!result.ok) throw ReimsGoException(failureMessage(result));
    return parseDoctorReport(result.stdout);
  }

  /// 解析 `doctor --json` 输出：CLI 有时会在 JSON 前后附带提示文本。
  static ReimsDoctorReport parseDoctorReport(String text) {
    final start = text.indexOf('{');
    final end = text.lastIndexOf('}');
    if (start < 0 || end <= start) {
      throw const ReimsGoException('环境检查结果格式错误');
    }
    final decoded = jsonDecode(text.substring(start, end + 1));
    if (decoded is! Map) {
      throw const ReimsGoException('环境检查结果格式错误');
    }
    return ReimsDoctorReport.fromJson(decoded.cast<String, dynamic>());
  }

  /// 镜像（虚拟机）列表。
  Future<List<ReimsVmInfo>> listVms() async {
    await ensureClientInstalled();
    final result =
        await run(['vm', 'list'], timeout: const Duration(seconds: 90));
    if (!result.ok) throw ReimsGoException(failureMessage(result));
    return parseVmList(result.stdout);
  }

  /// 新建虚拟机。创建完成后由调用方决定是否启动。
  Future<void> createVm({
    required String name,
    required String macos,
    required int cpus,
    required String memory,
    required String diskSize,
    String gpu = 'auto',
    String guestLang = 'zh-Hans:0',
    String? directory,
    bool startAfterCreate = false,
    bool capture = false,
    void Function(String line)? onLine,
  }) async {
    await ensureClientInstalled();
    final result = await run(
      [
        'vm',
        'create',
        '--macos',
        macos,
        '--cpus',
        '$cpus',
        '--memory',
        memory,
        '--disk-size',
        diskSize,
        '--gpu',
        gpu,
        '--guest-lang',
        guestLang,
        if (directory != null && directory.trim().isNotEmpty) ...[
          '--dir',
          directory.trim()
        ],
        if (startAfterCreate) '--start',
        if (capture) '--capture',
        name,
      ],
      timeout: const Duration(minutes: 30),
      onLine: onLine,
    );
    if (!result.ok) throw ReimsGoException(failureMessage(result));
  }

  /// 启动镜像。
  ///
  /// `vm start` 在显式 data-root 下由命令行进程托管；这里不等待整个虚拟机
  /// 生命周期，只观察启动初期的失败信息。
  Future<void> startVm(String name,
      {void Function(String line)? onLine}) async {
    await ensureClientInstalled();
    if (_startProcesses.containsKey(name)) return;

    final process = await Process.start(
      exePath,
      _arguments(['vm', 'start', name]),
      runInShell: false,
      workingDirectory: p.dirname(exePath),
    );
    _startProcesses[name] = process;
    final stderrBuffer = StringBuffer();
    final stdoutDone = _decodeLines(process.stdout).listen((line) {
      onLine?.call(line);
    }).asFuture<void>();
    final stderrDone = _decodeLines(process.stderr).listen((line) {
      stderrBuffer.writeln(line);
      onLine?.call(line);
    }).asFuture<void>();

    unawaited(
      process.exitCode.whenComplete(() {
        _startProcesses.remove(name);
      }),
    );

    final early = await Future.any<int>([
      process.exitCode,
      Future<int>.delayed(const Duration(seconds: 8), () => -1),
    ]);
    if (early != -1 && early != 0) {
      try {
        await Future.wait([stdoutDone, stderrDone]);
      } catch (_) {}
      throw ReimsGoException(
        _cleanError(stderrBuffer.toString(), '启动失败（退出码 $early）'),
      );
    }
  }

  Future<void> stopVm(String name) async {
    await ensureClientInstalled();
    final result =
        await run(['vm', 'stop', name], timeout: const Duration(minutes: 6));
    if (!result.ok) throw ReimsGoException(failureMessage(result));
  }

  Future<void> suspendVm(String name) async {
    await ensureClientInstalled();
    final result =
        await run(['vm', 'suspend', name], timeout: const Duration(minutes: 6));
    if (!result.ok) throw ReimsGoException(failureMessage(result));
  }

  Future<void> resumeVm(String name) async {
    await ensureClientInstalled();
    final result =
        await run(['vm', 'resume', name], timeout: const Duration(minutes: 10));
    if (!result.ok) throw ReimsGoException(failureMessage(result));
  }

  Future<void> deleteVm(String name) async {
    await ensureClientInstalled();
    final result =
        await run(['vm', 'delete', name], timeout: const Duration(minutes: 10));
    if (!result.ok) throw ReimsGoException(failureMessage(result));
  }

  /// 修改虚拟机设置（CPU / 内存 / 分辨率 / GPU / 音频后端 / 引导语言）。
  Future<void> updateVm(
    String name, {
    int? cpus,
    String? memory,
    String? resolution,
    String? gpu,
    String? audioBackend,
    String? guestLang,
  }) async {
    await ensureClientInstalled();
    final args = <String>[
      'vm',
      'set',
      if (cpus != null) ...['--cpus', '$cpus'],
      if (memory != null && memory.trim().isNotEmpty) ...[
        '--memory',
        memory.trim()
      ],
      if (resolution != null && resolution.trim().isNotEmpty) ...[
        '--resolution',
        resolution.trim()
      ],
      if (gpu != null && gpu.trim().isNotEmpty) ...['--gpu', gpu.trim()],
      if (audioBackend != null && audioBackend.trim().isNotEmpty) ...[
        '--audio-backend',
        audioBackend.trim()
      ],
      if (guestLang != null && guestLang.trim().isNotEmpty) ...[
        '--guest-lang',
        guestLang.trim()
      ],
      name,
    ];
    if (args.length <= 3) return;
    final result = await run(args, timeout: const Duration(minutes: 3));
    if (!result.ok) throw ReimsGoException(failureMessage(result));
  }

  /// 弹出安装器（结束安装引导）。
  Future<void> ejectInstaller(String name) async {
    await ensureClientInstalled();
    final result =
        await run(['vm', 'eject', name], timeout: const Duration(minutes: 3));
    if (!result.ok) throw ReimsGoException(failureMessage(result));
  }

  /// 丢弃已保存的挂起状态。
  Future<void> discardSuspend(String name) async {
    await ensureClientInstalled();
    final result = await run(
      ['vm', 'discard-suspend', name],
      timeout: const Duration(minutes: 3),
    );
    if (!result.ok) throw ReimsGoException(failureMessage(result));
  }

  /// 扩容磁盘（如 `256G` 或 `+64G`）。
  Future<void> resizeVm(String name, String size) async {
    await ensureClientInstalled();
    final result = await run(
      ['vm', 'resize', name, size.trim()],
      timeout: const Duration(minutes: 30),
    );
    if (!result.ok) throw ReimsGoException(failureMessage(result));
  }

  /// 压缩磁盘，回收未使用空间。
  Future<void> compactVm(String name) async {
    await ensureClientInstalled();
    final result = await run(
      ['vm', 'compact', name],
      timeout: const Duration(minutes: 60),
    );
    if (!result.ok) throw ReimsGoException(failureMessage(result));
  }

  /// 向运行中的虚拟机输入文本（按 US 键盘逐字发送）。
  Future<void> typeText(String name, String text) async {
    await ensureClientInstalled();
    final result = await run(
      ['vm', 'type', name, text],
      timeout: const Duration(minutes: 2),
    );
    if (!result.ok) throw ReimsGoException(failureMessage(result));
  }

  // --- 镜像（macOS 安装器） --------------------------------------------

  /// Apple 提供的可下载安装器列表。
  Future<List<ReimsInstallerEntry>> availableInstallers() async {
    await ensureClientInstalled();
    final result =
        await run(['installer', 'list'], timeout: const Duration(minutes: 5));
    if (!result.ok) throw ReimsGoException(failureMessage(result));
    return parseInstallerList(result.stdout);
  }

  /// 已下载的安装器。
  Future<List<ReimsCachedInstaller>> cachedInstallers() async {
    await ensureClientInstalled();
    final result =
        await run(['installer', 'cached'], timeout: const Duration(minutes: 2));
    if (!result.ok) throw ReimsGoException(failureMessage(result));
    return parseCachedInstallers(result.stdout);
  }

  /// 下载安装器；[version] 可以是版本号（`26.7.1`）、`tahoe` 或 `latest`。
  Future<void> downloadInstaller(
    String version, {
    void Function(String line)? onLine,
  }) async {
    await ensureClientInstalled();
    final result = await run(
      ['installer', 'download', version.trim()],
      timeout: const Duration(hours: 3),
      onLine: onLine,
    );
    if (!result.ok) throw ReimsGoException(failureMessage(result));
  }

  /// 删除已下载的安装器。
  Future<void> deleteInstaller(String name) async {
    await ensureClientInstalled();
    final result = await run(
      ['installer', 'delete', name],
      timeout: const Duration(minutes: 3),
    );
    if (!result.ok) throw ReimsGoException(failureMessage(result));
  }

  /// 执行任意 CLI 命令（供扩展使用）。
  Future<ReimsCommandResult> run(
    List<String> args, {
    Duration timeout = const Duration(minutes: 10),
    void Function(String line)? onLine,
  }) async {
    await ensureClientInstalled();
    final process = await Process.start(
      exePath,
      _arguments(args),
      runInShell: false,
      workingDirectory: p.dirname(exePath),
    );

    final stdoutBuffer = StringBuffer();
    final stderrBuffer = StringBuffer();
    final stdoutDone = _decodeLines(process.stdout).listen((line) {
      stdoutBuffer.writeln(line);
      onLine?.call(line);
    }).asFuture<void>();
    final stderrDone = _decodeLines(process.stderr).listen((line) {
      stderrBuffer.writeln(line);
      onLine?.call(line);
    }).asFuture<void>();

    int exitCode;
    try {
      exitCode = await process.exitCode.timeout(timeout);
    } on TimeoutException {
      process.kill();
      throw const ReimsGoException('命令执行超时，请稍后重试');
    }
    // 命令结束后子进程可能仍持有管道；短暂等待即可，避免无限挂起。
    try {
      await Future.wait([stdoutDone, stderrDone])
          .timeout(const Duration(seconds: 3));
    } catch (_) {}
    return ReimsCommandResult(
      args: args,
      exitCode: exitCode,
      stdout: stdoutBuffer.toString(),
      stderr: stderrBuffer.toString(),
    );
  }

  List<String> _arguments(List<String> args) {
    return [
      '--data-root',
      dataRoot,
      '--lang',
      'zh-CN',
      ...args,
    ];
  }

  static Stream<String> _decodeLines(Stream<List<int>> stream) async* {
    var buffer = '';
    await for (final chunk
        in stream.transform(const Utf8Decoder(allowMalformed: true))) {
      buffer += chunk;
      final parts = buffer.split(RegExp(r'[\r\n]'));
      buffer = parts.removeLast();
      for (final part in parts) {
        if (part.trim().isNotEmpty) yield part.trim();
      }
    }
    if (buffer.trim().isNotEmpty) yield buffer.trim();
  }

  static String failureMessage(ReimsCommandResult result) {
    final stderr = result.stderr.trim();
    final stdout = result.stdout.trim();
    final source = stderr.isNotEmpty ? stderr : stdout;
    return _cleanError(source, '命令执行失败（退出码 ${result.exitCode}）');
  }

  static String _cleanError(String source, String fallback) {
    final lines = source
        .split(RegExp(r'[\r\n]'))
        .map((line) => line.trim())
        .where((line) => line.isNotEmpty)
        .toList();
    if (lines.isEmpty) return fallback;
    for (final line in lines.reversed) {
      if (line.toLowerCase().startsWith('error:')) {
        return line.substring(6).trim();
      }
    }
    return lines.last;
  }

  // --- 输出解析（公开静态方法便于单测） ---------------------------------

  static List<ReimsInstalledRuntime> parseRuntimeList(String output) {
    final result = <ReimsInstalledRuntime>[];
    for (final rawLine in output.split(RegExp(r'[\r\n]'))) {
      final line = rawLine.trim();
      if (line.isEmpty) continue;
      final lower = line.toLowerCase();
      if (lower.startsWith('error:') ||
          line.startsWith('COMMIT') ||
          lower.contains('no portable runtimes') ||
          line.contains('未安装')) {
        continue;
      }
      final match = RegExp(r'^\*?\s*(.*)$').firstMatch(line);
      final active = line.startsWith('*');
      var body = match?.group(1)?.trim() ?? line;
      if (body.isEmpty) continue;

      String directory = '';
      final dirMatch = RegExp(r'\((.+)\)\s*$').firstMatch(body);
      if (dirMatch != null) {
        directory = dirMatch.group(1)!.trim();
        body = body.substring(0, dirMatch.start).trim();
      }
      final tokens = body
          .split(RegExp(r'\s+'))
          .where((token) => token.isNotEmpty)
          .toList();
      if (tokens.length < 2) continue;
      final apiIndex = tokens.indexWhere((token) => token.startsWith('api='));
      result.add(
        ReimsInstalledRuntime(
          kind: tokens[0],
          commit: tokens[1],
          qemuVersion: apiIndex >= 0 && apiIndex + 1 < tokens.length
              ? tokens[apiIndex + 1]
              : '',
          directory: directory,
          active: active,
        ),
      );
    }
    return result;
  }

  static List<ReimsRuntimeRelease> parseRuntimeAvailable(String output) {
    final result = <ReimsRuntimeRelease>[];
    final pattern = RegExp(
      r'^(\S+)\s+(\S+)\s+(\d{4}-\d{2}-\d{2})\s+(.+?)\s*(\*)?$',
    );
    for (final rawLine in output.split(RegExp(r'[\r\n]'))) {
      final line = rawLine.trim();
      if (line.isEmpty) continue;
      if (line.toLowerCase().startsWith('error:')) continue;
      final match = pattern.firstMatch(line);
      if (match == null) continue;
      final commit = match.group(1)!;
      if (commit.toUpperCase() == 'COMMIT') continue;
      result.add(
        ReimsRuntimeRelease(
          commit: commit,
          channel: match.group(2) ?? '',
          publishedAt: match.group(3) ?? '',
          size: (match.group(4) ?? '').trim(),
          installed: match.group(5) == '*',
        ),
      );
    }
    return result;
  }

  /// 解析 `installer list` 的表格（列之间用多个空格分隔）。
  static List<ReimsInstallerEntry> parseInstallerList(String output) {
    final result = <ReimsInstallerEntry>[];
    for (final rawLine in output.split(RegExp(r'[\r\n]'))) {
      final line = rawLine.trimRight();
      if (line.trim().isEmpty) continue;
      final columns = line
          .trim()
          .split(RegExp(r'\s{2,}'))
          .map((column) => column.trim())
          .where((column) => column.isNotEmpty)
          .toList();
      if (columns.length < 5) continue;
      if (columns.first.toUpperCase() == 'VERSION') continue;
      result.add(
        ReimsInstallerEntry(
          version: columns[0],
          build: columns[1],
          title: columns[2],
          posted: columns[3],
          size: columns.sublist(4).join(' '),
        ),
      );
    }
    return result;
  }

  /// 解析 `installer cached` 的列表（末尾的汇总行会被忽略）。
  static List<ReimsCachedInstaller> parseCachedInstallers(String output) {
    final result = <ReimsCachedInstaller>[];
    final pattern = RegExp(r'^(\S+)\s{2,}([\d.]+\s*(?:MB|GB))\s{2,}(.+)$');
    for (final rawLine in output.split(RegExp(r'[\r\n]'))) {
      final line = rawLine.trim();
      if (line.isEmpty) continue;
      final match = pattern.firstMatch(line);
      if (match == null) continue;
      result.add(
        ReimsCachedInstaller(
          name: match.group(1)!,
          size: match.group(2)!.trim(),
          title: match.group(3)!.trim(),
        ),
      );
    }
    return result;
  }

  static List<ReimsVmInfo> parseVmList(String output) {
    final text = output.trim();
    if (text.isEmpty) return const [];
    final start = text.indexOf('[');
    final end = text.lastIndexOf(']');
    if (start < 0 || end <= start) return const [];
    try {
      final decoded = jsonDecode(text.substring(start, end + 1));
      if (decoded is! List) return const [];
      return decoded
          .whereType<Map>()
          .map((item) => ReimsVmInfo.fromJson(item.cast<String, dynamic>()))
          .where((vm) => vm.name.isNotEmpty)
          .toList();
    } catch (_) {
      return const [];
    }
  }

  static String _readPref(String key) {
    try {
      return SpUtil.getString(key, defValue: '') ?? '';
    } catch (_) {
      return '';
    }
  }
}
