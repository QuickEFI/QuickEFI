import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:path/path.dart' as p;
import 'package:quickefi/utils/app_paths.dart';
import 'package:quickefi/utils/device_util.dart';
import 'package:quickefi/utils/file_util.dart';
import 'package:quickefi/utils/image/mac_recovery_service.dart';
import 'package:quickefi/utils/log/log.dart';
import 'package:quickefi/utils/update/github_releases.dart';
import 'package:quickefi/utils/update/update_http.dart';
import 'package:sp_util/sp_util.dart';

import 'package:quickefi/utils/constant.dart';

/// Hyper-V 相关错误：消息可直接展示给用户。
class HyperVException implements Exception {
  const HyperVException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Hyper-V 宿主机状态。
class HyperVEnvironment {
  const HyperVEnvironment({
    required this.elevated,
    required this.featureState,
    required this.vmms,
    required this.moduleAvailable,
    required this.switches,
    required this.logicalCpus,
    required this.totalRamMb,
    required this.os,
  });

  factory HyperVEnvironment.fromJson(Map<String, dynamic> json) {
    final switches = (json['switches'] as List? ?? const [])
        .map((item) => item.toString())
        .where((item) => item.trim().isNotEmpty)
        .toList(growable: false);
    return HyperVEnvironment(
      elevated: json['elevated'] == true,
      featureState: (json['feature'] as num?)?.toInt() ?? 0,
      vmms: (json['vmms'] ?? 'unknown').toString(),
      moduleAvailable: json['module'] == true,
      switches: switches,
      logicalCpus: (json['cpus'] as num?)?.toInt() ?? 0,
      totalRamMb: (json['ramMb'] as num?)?.toInt() ?? 0,
      os: (json['os'] ?? '').toString(),
    );
  }

  final bool elevated;

  /// `Win32_OptionalFeature.InstallState`：1 已启用、2 已禁用、3 不存在。
  final int featureState;

  /// `vmms` 服务状态（`Running` / `Stopped` / `missing`）。
  final String vmms;
  final bool moduleAvailable;
  final List<String> switches;
  final int logicalCpus;
  final int totalRamMb;
  final String os;

  bool get featureEnabled => featureState == 1;

  bool get featureAbsent => featureState == 3;

  bool get vmmsRunning => vmms.toLowerCase() == 'running';

  bool get ready => featureEnabled && vmmsRunning && moduleAvailable;

  /// 创建虚拟机时默认连接的虚拟交换机。
  String get defaultSwitch {
    if (switches.contains('Default Switch')) return 'Default Switch';
    return switches.isEmpty ? '' : switches.first;
  }

  String get featureLabel => switch (featureState) {
        1 => '已启用',
        2 => '已禁用（需要重启或重新启用）',
        3 => '未安装',
        _ => '未知',
      };
}

/// `Get-VM` 返回的虚拟机摘要。
class HyperVVmInfo {
  const HyperVVmInfo({
    required this.name,
    required this.id,
    required this.state,
    required this.cpus,
    required this.generation,
    required this.memoryStartupMb,
    required this.memoryAssignedMb,
    required this.path,
    required this.uptime,
    required this.notes,
    required this.version,
    required this.status,
  });

  factory HyperVVmInfo.fromJson(Map<String, dynamic> json) {
    return HyperVVmInfo(
      name: (json['name'] ?? '').toString(),
      id: (json['id'] ?? '').toString(),
      state: (json['state'] ?? 'Off').toString(),
      cpus: (json['cpus'] as num?)?.toInt() ?? 0,
      generation: (json['generation'] as num?)?.toInt() ?? 0,
      memoryStartupMb: (json['memoryStartupMb'] as num?)?.toInt() ?? 0,
      memoryAssignedMb: (json['memoryAssignedMb'] as num?)?.toInt() ?? 0,
      path: (json['path'] ?? '').toString(),
      uptime: (json['uptime'] ?? '').toString(),
      notes: (json['notes'] ?? '').toString(),
      version: (json['version'] ?? '').toString(),
      status: (json['status'] ?? '').toString(),
    );
  }

  final String name;
  final String id;
  final String state;
  final int cpus;
  final int generation;
  final int memoryStartupMb;
  final int memoryAssignedMb;
  final String path;
  final String uptime;
  final String notes;
  final String version;
  final String status;

  bool get isRunning => state.toLowerCase() == 'running';

  bool get isPaused => state.toLowerCase() == 'paused';

  bool get isSaved => state.toLowerCase() == 'saved';

  String get stateLabel => switch (state.toLowerCase()) {
        'running' => '运行中',
        'off' => '已停止',
        'saved' => '已保存',
        'paused' => '已暂停',
        'starting' => '正在启动',
        'stopping' => '正在停止',
        'saving' => '正在保存',
        'pausing' => '正在暂停',
        'resuming' => '正在恢复',
        _ => state.isEmpty ? '未知' : state,
      };

  String get memoryLabel {
    final mb = memoryAssignedMb > 0 ? memoryAssignedMb : memoryStartupMb;
    if (mb <= 0) return '';
    return mb >= 1024
        ? '${(mb / 1024).toStringAsFixed(mb % 1024 == 0 ? 0 : 1)} GB'
        : '$mb MB';
  }
}

/// Hyper-V 磁盘。
class HyperVDiskInfo {
  const HyperVDiskInfo({
    required this.path,
    required this.controllerType,
    required this.controllerNumber,
    required this.controllerLocation,
  });

  factory HyperVDiskInfo.fromJson(Map<String, dynamic> json) {
    return HyperVDiskInfo(
      path: (json['path'] ?? '').toString(),
      controllerType: (json['controllerType'] ?? '').toString(),
      controllerNumber: (json['controllerNumber'] as num?)?.toInt() ?? 0,
      controllerLocation: (json['controllerLocation'] as num?)?.toInt() ?? 0,
    );
  }

  final String path;
  final String controllerType;
  final int controllerNumber;
  final int controllerLocation;

  String get fileName => p.basename(path);

  bool get isEfiDisk => fileName.toLowerCase().startsWith('efi');
}

/// Hyper-V 网络适配器。
class HyperVNetworkAdapter {
  const HyperVNetworkAdapter({
    required this.name,
    required this.switchName,
    required this.macAddress,
    required this.status,
  });

  factory HyperVNetworkAdapter.fromJson(Map<String, dynamic> json) {
    return HyperVNetworkAdapter(
      name: (json['name'] ?? '').toString(),
      switchName: (json['switch'] ?? '').toString(),
      macAddress: (json['mac'] ?? '').toString(),
      status: (json['status'] ?? '').toString(),
    );
  }

  final String name;
  final String switchName;
  final String macAddress;
  final String status;
}

/// Hyper-V 检查点。
class HyperVSnapshot {
  const HyperVSnapshot({
    required this.name,
    required this.created,
    required this.type,
  });

  factory HyperVSnapshot.fromJson(Map<String, dynamic> json) {
    return HyperVSnapshot(
      name: (json['name'] ?? '').toString(),
      created: (json['created'] ?? '').toString(),
      type: (json['type'] ?? '').toString(),
    );
  }

  final String name;
  final String created;
  final String type;
}

/// Hyper-V 集成服务状态。
class HyperVIntegrationService {
  const HyperVIntegrationService({
    required this.name,
    required this.enabled,
    required this.status,
  });

  factory HyperVIntegrationService.fromJson(Map<String, dynamic> json) {
    return HyperVIntegrationService(
      name: (json['name'] ?? '').toString(),
      enabled: json['enabled'] == true,
      status: (json['status'] ?? '').toString(),
    );
  }

  final String name;
  final bool enabled;
  final String status;
}

/// 单台虚拟机的完整设置。
class HyperVVmSettings {
  const HyperVVmSettings({
    required this.vm,
    required this.cpus,
    required this.memoryMb,
    required this.dynamicMemory,
    required this.secureBoot,
    required this.checkpointsEnabled,
    required this.autoStart,
    required this.autoStop,
    required this.disks,
    required this.adapters,
    required this.dvdPath,
    required this.snapshots,
    required this.integration,
  });

  factory HyperVVmSettings.fromJson(Map<String, dynamic> json) {
    final vm = HyperVVmInfo.fromJson(
      (json['vm'] as Map?)?.cast<String, dynamic>() ?? const {},
    );
    List<T> list<T>(String key, T Function(Map<String, dynamic>) build) {
      return (json[key] as List? ?? const [])
          .whereType<Map>()
          .map((item) => build(item.cast<String, dynamic>()))
          .toList(growable: false);
    }

    return HyperVVmSettings(
      vm: vm,
      cpus: (json['cpus'] as num?)?.toInt() ?? vm.cpus,
      memoryMb: (json['memoryMb'] as num?)?.toInt() ?? vm.memoryStartupMb,
      dynamicMemory: json['dynamicMemory'] == true,
      secureBoot: _boolOf(json['secureBoot']),
      checkpointsEnabled: json['checkpoints'] == true,
      autoStart: (json['autoStart'] ?? 'Nothing').toString(),
      autoStop: (json['autoStop'] ?? 'TurnOff').toString(),
      disks: list('disks', HyperVDiskInfo.fromJson),
      adapters: list('adapters', HyperVNetworkAdapter.fromJson),
      dvdPath: (json['dvdPath'] ?? '').toString(),
      snapshots: list('snapshots', HyperVSnapshot.fromJson),
      integration: list('integration', HyperVIntegrationService.fromJson),
    );
  }

  final HyperVVmInfo vm;
  final int cpus;
  final int memoryMb;
  final bool dynamicMemory;

  /// Secure Boot 当前是否开启（`Off` 为关闭）。
  final bool secureBoot;
  final bool checkpointsEnabled;
  final String autoStart;
  final String autoStop;
  final List<HyperVDiskInfo> disks;
  final List<HyperVNetworkAdapter> adapters;
  final String dvdPath;
  final List<HyperVSnapshot> snapshots;
  final List<HyperVIntegrationService> integration;

  static bool _boolOf(Object? value) {
    if (value is bool) return value;
    final text = value?.toString().trim().toLowerCase() ?? '';
    return text == 'true' || text == 'on' || text == 'enabled' || text == '1';
  }

  /// 主数据盘（排除 EFI 盘）。
  HyperVDiskInfo? get dataDisk {
    for (final disk in disks) {
      if (!disk.isEfiDisk) return disk;
    }
    return null;
  }

  HyperVDiskInfo? get efiDisk {
    for (final disk in disks) {
      if (disk.isEfiDisk) return disk;
    }
    return null;
  }

  String get switchName => adapters.isEmpty ? '' : adapters.first.switchName;
}

/// OSX-Hyper-V 的一个 EFI 发布包。
class HyperVEfiRelease {
  const HyperVEfiRelease({
    required this.tag,
    required this.name,
    required this.asset,
  });

  final String tag;
  final String name;
  final GithubReleaseAsset asset;
}

/// 已下载解压的 EFI。
class HyperVEfiInstall {
  const HyperVEfiInstall({
    required this.tag,
    required this.version,
    required this.directory,
    required this.installedAt,
  });

  final String tag;
  final String version;
  final String directory;
  final String installedAt;

  String get efiPath => p.join(directory, 'EFI');
}

/// 缓存的 macOS 恢复介质（com.apple.recovery.boot）。
class HyperVRecoveryMedia {
  const HyperVRecoveryMedia({
    required this.label,
    required this.directory,
    required this.sizeBytes,
  });

  final String label;
  final String directory;
  final int sizeBytes;

  String get displayName => label.replaceAll('_', ' ');
}

/// Hyper-V 环境检查、EFI 发布、恢复介质与虚拟机管理。
///
/// 所有特权操作通过 PowerShell 完成：Dart 侧只写参数 JSON 与脚本文件，
/// 再读取脚本写出的 UTF-8 JSON 结果，避免控制台编码与转义问题。
class HyperVService {
  HyperVService({String? root}) : _rootOverride = root?.trim() ?? '';

  static HyperVService? _shared;

  static HyperVService get instance => _shared ??= HyperVService();

  static const String repo = 'Qonfused/OSX-Hyper-V';
  static const String projectUrl = 'https://github.com/$repo';
  static const String releasesUrl = '$projectUrl/releases';
  static const String macHyperVRepo =
      'https://github.com/acidanthera/MacHyperVSupport';

  /// EFI 启动盘容量，与官方 create-virtual-machine.ps1 一致。
  static const int efiDiskBytes = 5 * 1024 * 1024 * 1024;

  final String _rootOverride;

  GithubReleaseInfo? _latestRelease;
  DateTime? _latestFetchedAt;

  bool get isSupported => Device.isWindows;

  static String get managedRoot => p.join(AppPaths.rootSync(), 'hyperv');

  static String get vmsRoot => p.join(managedRoot, 'vms');

  static String get efiRoot => p.join(managedRoot, 'efi');

  static String get recoveryRoot => p.join(managedRoot, 'recovery');

  static String get mediaRoot => p.join(managedRoot, 'media');

  static String get tmpRoot => p.join(managedRoot, 'tmp');

  String get root {
    final custom = _rootOverride;
    return custom.isEmpty ? managedRoot : custom;
  }

  String get _vms => p.join(root, 'vms');

  String get _efi => p.join(root, 'efi');

  String get _recovery => p.join(root, 'recovery');

  String get _media => p.join(root, 'media');

  File get _manifest => File(p.join(_efi, 'install.json'));

  // --- 环境 ---------------------------------------------------------------

  /// 读取 Hyper-V 状态；非 Windows 或模块缺失时返回带错误信息的结果。
  Future<HyperVEnvironment> environment() async {
    if (!isSupported) {
      throw const HyperVException('Hyper-V 只支持 Windows 宿主机');
    }
    final result = await _run(
      _environmentScript,
      const {},
      timeout: const Duration(seconds: 90),
    );
    final json = result.json;
    if (json == null || json['ok'] != true) {
      throw HyperVException(
        (json?['error'] ?? result.errorText).toString(),
      );
    }
    return HyperVEnvironment.fromJson(json);
  }

  /// 启用 Hyper-V 功能（需要管理员权限，完成后必须重启）。
  Future<void> enableFeature({void Function(String line)? onLine}) async {
    final result = await _run(
      _enableFeatureScript,
      const {},
      timeout: const Duration(minutes: 30),
      onLine: onLine,
    );
    _ensureOk(result);
  }

  // --- EFI 发布 -----------------------------------------------------------

  /// OSX-Hyper-V 的最新 64 位正式 EFI 包（发布者提供 DEBUG/RELEASE 两种）。
  Future<HyperVEfiRelease> latestEfiRelease({bool refresh = false}) async {
    final cached = _latestRelease;
    final fetchedAt = _latestFetchedAt;
    if (!refresh &&
        cached != null &&
        fetchedAt != null &&
        DateTime.now().difference(fetchedAt) < const Duration(minutes: 10)) {
      final asset = pickEfiAsset(cached);
      if (asset != null) {
        return HyperVEfiRelease(tag: cached.tag, name: cached.name, asset: asset);
      }
    }
    final releases = await GithubReleasesService.fetch(repo, perPage: 10);
    for (final release in releases) {
      final asset = pickEfiAsset(release);
      if (asset == null) continue;
      _latestRelease = release;
      _latestFetchedAt = DateTime.now();
      return HyperVEfiRelease(tag: release.tag, name: release.name, asset: asset);
    }
    throw const HyperVException('发布列表里没有找到 64 位 EFI 包');
  }

  /// 选择 `EFI-<ver>-64-bit-RELEASE.zip`；没有正式包时退回 DEBUG 包。
  static GithubReleaseAsset? pickEfiAsset(GithubReleaseInfo release) {
    GithubReleaseAsset? debug;
    for (final asset in release.assets) {
      final name = asset.name.toLowerCase();
      if (!name.startsWith('efi-') || !name.endsWith('.zip')) continue;
      if (!name.contains('64-bit')) continue;
      if (name.contains('legacy') || name.contains('32-bit')) continue;
      if (name.contains('release')) return asset;
      if (name.contains('debug')) debug = asset;
    }
    return debug;
  }

  /// 已安装的 EFI（以目录中 `EFI/BOOT/BOOTx64.efi` 存在为准）。
  Future<HyperVEfiInstall?> installedEfi() async {
    final dir = Directory(_efi);
    if (!await dir.exists()) return null;
    var tag = '';
    var version = '';
    var installedAt = '';
    var directory = '';
    try {
      final manifest = await _manifest.readAsString();
      final decoded = jsonDecode(manifest);
      if (decoded is Map) {
        tag = (decoded['tag'] ?? '').toString();
        version = (decoded['version'] ?? '').toString();
        installedAt = (decoded['installedAt'] ?? '').toString();
        directory = (decoded['directory'] ?? '').toString();
      }
    } catch (_) {
      // manifest 缺失时按目录结构推断。
    }
    if (directory.isEmpty || !await Directory(directory).exists()) {
      for (final entity in await dir.list().toList()) {
        if (entity is Directory) {
          if (await File(p.join(entity.path, 'EFI', 'BOOT', 'BOOTx64.efi'))
              .exists()) {
            directory = entity.path;
            break;
          }
        }
      }
    }
    if (directory.isEmpty) return null;
    if (!await File(p.join(directory, 'EFI', 'BOOT', 'BOOTx64.efi')).exists()) {
      return null;
    }
    if (tag.isEmpty) tag = p.basename(directory);
    return HyperVEfiInstall(
      tag: tag,
      version: version.isEmpty ? tag : version,
      directory: directory,
      installedAt: installedAt,
    );
  }

  /// 下载并解压 EFI 包；只保留 EFI、Scripts、Tools 三个目录。
  Future<HyperVEfiInstall> downloadEfi(
    HyperVEfiRelease release, {
    void Function(double? fraction, int received, int total)? onProgress,
    void Function(String stage)? onStage,
  }) async {
    if (!isSupported) {
      throw const HyperVException('Hyper-V 只支持 Windows 宿主机');
    }
    final target = Directory(p.join(_efi, _safe(release.tag)));
    final downloads = Directory(p.join(_efi, 'downloads'));
    await downloads.create(recursive: true);
    final archive = File(p.join(downloads.path, _safe(release.asset.name)));

    if (!await archive.exists() || await archive.length() < 1024 * 1024) {
      onStage?.call('下载 ${release.asset.name}');
      await UpdateHttp.download(
        downloadCandidates(release.asset.downloadUrl),
        archive,
        onProgress: onProgress,
        expectedBytes: release.asset.size,
        timeout: const Duration(minutes: 5),
      );
    }

    onStage?.call('解压 EFI');
    final bytes = await archive.readAsBytes();
    final zip = ZipDecoder().decodeBytes(bytes);
    if (await target.exists()) await target.delete(recursive: true);
    await target.create(recursive: true);
    var extracted = 0;
    for (final entry in zip.files) {
      if (!entry.isFile) continue;
      final name = entry.name.replaceAll('\\', '/');
      final parts = name.split('/');
      if (parts.isEmpty) continue;
      final top = parts.first.toLowerCase();
      if (top != 'efi' && top != 'scripts' && top != 'tools') continue;
      final data = entry.readBytes();
      if (data == null) continue;
      final file = File(p.joinAll([target.path, ...parts]));
      await file.parent.create(recursive: true);
      await file.writeAsBytes(data, flush: false);
      extracted++;
    }
    if (extracted == 0 ||
        !await File(p.join(target.path, 'EFI', 'BOOT', 'BOOTx64.efi')).exists()) {
      throw const HyperVException('EFI 包结构不完整（缺少 EFI/BOOT/BOOTx64.efi）');
    }

    final install = HyperVEfiInstall(
      tag: release.tag,
      version: release.tag.replaceFirst(RegExp(r'^[vV]'), ''),
      directory: target.path,
      installedAt: DateTime.now().toIso8601String(),
    );
    await _manifest.parent.create(recursive: true);
    await _manifest.writeAsString(
      jsonEncode({
        'tag': install.tag,
        'version': install.version,
        'directory': install.directory,
        'asset': release.asset.name,
        'installedAt': install.installedAt,
      }),
      flush: true,
    );
    onStage?.call('EFI ${release.tag} 已就绪');
    return install;
  }

  Future<void> deleteEfi() async {
    final dir = Directory(_efi);
    if (await dir.exists()) {
      await dir.delete(recursive: true);
    }
  }

  // --- 安装介质 -----------------------------------------------------------

  /// 已下载的 macOS 恢复介质列表。
  Future<List<HyperVRecoveryMedia>> cachedRecoveries() async {
    final dir = Directory(_recovery);
    if (!await dir.exists()) return const [];
    final result = <HyperVRecoveryMedia>[];
    await for (final entity in dir.list()) {
      if (entity is! Directory) continue;
      final boot = Directory(p.join(entity.path, 'com.apple.recovery.boot'));
      if (!await boot.exists()) continue;
      result.add(
        HyperVRecoveryMedia(
          label: p.basename(entity.path),
          directory: boot.path,
          sizeBytes: await _directorySize(boot),
        ),
      );
    }
    result.sort((a, b) => a.label.compareTo(b.label));
    return result;
  }

  /// 通过 macrecovery 下载恢复镜像并归档到 Hyper-V 目录。
  Future<HyperVRecoveryMedia> downloadRecovery(
    MacRecoveryEntry entry, {
    void Function(String stage)? onStage,
  }) async {
    final source = await MacRecoveryService.download(entry, onStage: onStage);
    final label = _safe('${entry.label}_${entry.boardId}');
    final target = Directory(p.join(_recovery, label));
    if (await target.exists()) await target.delete(recursive: true);
    await target.create(recursive: true);
    onStage?.call('复制恢复镜像到 Hyper-V 目录');
    await FileUtils.copyDirectory(source, target);
    try {
      await source.delete(recursive: true);
    } catch (_) {
      // 源目录清理失败不影响使用。
    }
    return HyperVRecoveryMedia(
      label: label,
      directory: target.path,
      sizeBytes: await _directorySize(target),
    );
  }

  /// 使用本地 BaseSystem.dmg 建立恢复介质（不依赖 Python/macrecovery）。
  Future<HyperVRecoveryMedia> importRecoveryDmg(
    File dmg, {
    String? label,
  }) async {
    if (!dmg.path.toLowerCase().endsWith('.dmg')) {
      throw const HyperVException('请选择 BaseSystem.dmg 或 InstallAssistant.dmg');
    }
    final name = _safe(label == null || label.trim().isEmpty
        ? p.basenameWithoutExtension(dmg.path)
        : label);
    final target = Directory(p.join(_recovery, name, 'com.apple.recovery.boot'));
    if (await target.exists()) await target.delete(recursive: true);
    await target.create(recursive: true);
    await dmg.copy(p.join(target.path, 'BaseSystem.dmg'));
    final chunklist = File('${dmg.path}.chunklist');
    if (await chunklist.exists()) {
      await chunklist.copy(p.join(target.path, 'BaseSystem.chunklist'));
    }
    return HyperVRecoveryMedia(
      label: name,
      directory: target.path,
      sizeBytes: await _directorySize(target),
    );
  }

  Future<void> deleteRecovery(String label) async {
    final dir = Directory(p.join(_recovery, label));
    if (await dir.exists()) await dir.delete(recursive: true);
  }

  /// 已缓存的 ISO（供挂载到虚拟光驱）。
  Future<List<File>> cachedIsos() async {
    final dir = Directory(_media);
    if (!await dir.exists()) return const [];
    final files = <File>[];
    await for (final entity in dir.list(recursive: true)) {
      if (entity is File && entity.path.toLowerCase().endsWith('.iso')) {
        files.add(entity);
      }
    }
    files.sort((a, b) => p.basename(a.path).compareTo(p.basename(b.path)));
    return files;
  }

  /// 把用户选择的 ISO 复制到 Hyper-V 媒体目录。
  Future<File> importIso(File iso) async {
    final dir = Directory(_media);
    await dir.create(recursive: true);
    final target = File(p.join(dir.path, p.basename(iso.path)));
    if (!await target.exists() || await target.length() != await iso.length()) {
      await iso.copy(target.path);
    }
    return target;
  }

  // --- 虚拟机 -------------------------------------------------------------

  Future<List<HyperVVmInfo>> listVms() async {
    if (!isSupported) return const [];
    final result = await _run(
      _listScript,
      const {},
      timeout: const Duration(seconds: 90),
    );
    final json = result.json;
    if (json == null || json['ok'] != true) {
      throw HyperVException((json?['error'] ?? result.errorText).toString());
    }
    return parseVmList(json);
  }

  static List<HyperVVmInfo> parseVmList(Map<String, dynamic> json) {
    return (json['vms'] as List? ?? const [])
        .whereType<Map>()
        .map((item) => HyperVVmInfo.fromJson(item.cast<String, dynamic>()))
        .where((vm) => vm.name.isNotEmpty)
        .toList(growable: false);
  }

  /// 新建第二代虚拟机：EFI 启动盘 + macOS 数据盘 + 可选恢复介质。
  Future<void> createVm({
    required String name,
    required int cpus,
    required int memoryMb,
    required int diskGb,
    required String efiDirectory,
    String? recoveryDirectory,
    String? switchName,
    String? directory,
    bool dynamicMemory = false,
    bool checkpoints = false,
    bool startAfterCreate = false,
    void Function(String line)? onLine,
  }) async {
    if (!isSupported) {
      throw const HyperVException('Hyper-V 只支持 Windows 宿主机');
    }
    if (name.trim().isEmpty) throw const HyperVException('虚拟机名称不能为空');
    if (cpus < 1) throw const HyperVException('CPU 核心数至少为 1');
    if (memoryMb < 1024) throw const HyperVException('内存至少需要 1 GB');
    if (diskGb < 16) throw const HyperVException('磁盘容量至少需要 16 GB');
    final result = await _run(
      _createScript,
      {
        'name': name.trim(),
        'cpus': cpus,
        'memoryMb': memoryMb,
        'diskGb': diskGb,
        'vmRoot': directory?.trim().isNotEmpty == true ? directory!.trim() : _vms,
        'efiSource': efiDirectory,
        'recoverySource': recoveryDirectory ?? '',
        'switchName': switchName ?? '',
        'dynamicMemory': dynamicMemory,
        'checkpoints': checkpoints,
        'start': startAfterCreate,
      },
      timeout: const Duration(minutes: 40),
      onLine: onLine,
    );
    _ensureOk(result);
  }

  Future<void> startVm(String name, {void Function(String line)? onLine}) =>
      _power('start', name, onLine: onLine);

  Future<void> stopVm(
    String name, {
    bool force = false,
    void Function(String line)? onLine,
  }) =>
      _power(force ? 'turnoff' : 'stop', name, onLine: onLine);

  Future<void> restartVm(
    String name, {
    bool force = false,
    void Function(String line)? onLine,
  }) =>
      _power(force ? 'reset' : 'restart', name, onLine: onLine);

  Future<void> suspendVm(String name, {void Function(String line)? onLine}) =>
      _power('suspend', name, onLine: onLine);

  Future<void> resumeVm(String name, {void Function(String line)? onLine}) =>
      _power('resume', name, onLine: onLine);

  Future<void> saveVm(String name, {void Function(String line)? onLine}) =>
      _power('save', name, onLine: onLine);

  Future<void> _power(
    String op,
    String name, {
    void Function(String line)? onLine,
  }) async {
    final result = await _run(
      _powerScript,
      {'name': name, 'op': op},
      timeout: const Duration(minutes: 6),
      onLine: onLine,
    );
    _ensureOk(result);
  }

  /// 删除虚拟机；[deleteDisks] 为 true 时同时删除 VM 目录中的磁盘。
  Future<void> deleteVm(
    String name, {
    bool deleteDisks = true,
    void Function(String line)? onLine,
  }) async {
    final result = await _run(
      _deleteScript,
      {'name': name, 'deleteDisks': deleteDisks},
      timeout: const Duration(minutes: 10),
      onLine: onLine,
    );
    _ensureOk(result);
  }

  /// 读取单台虚拟机的完整设置。
  Future<HyperVVmSettings> settings(String name) async {
    final result = await _run(
      _settingsScript,
      {'name': name},
      timeout: const Duration(seconds: 90),
    );
    final json = result.json;
    if (json == null || json['ok'] != true) {
      throw HyperVException((json?['error'] ?? result.errorText).toString());
    }
    return HyperVVmSettings.fromJson(json);
  }

  /// 修改虚拟机设置；为 null 的字段保持不变。
  Future<void> updateVm(
    String name, {
    int? cpus,
    int? memoryMb,
    bool? dynamicMemory,
    String? switchName,
    bool? checkpointsEnabled,
    String? autoStart,
    String? autoStop,
    void Function(String line)? onLine,
  }) async {
    final result = await _run(
      _updateScript,
      {
        'name': name,
        'cpus': cpus,
        'memoryMb': memoryMb,
        'dynamicMemory': dynamicMemory,
        'switchName': switchName,
        'checkpoints': checkpointsEnabled,
        'autoStart': autoStart,
        'autoStop': autoStop,
      },
      timeout: const Duration(minutes: 5),
      onLine: onLine,
    );
    _ensureOk(result);
  }

  /// 扩容磁盘（虚拟机需处于关闭状态）。
  Future<void> resizeDisk(
    String name, {
    required String diskPath,
    required int sizeGb,
    void Function(String line)? onLine,
  }) async {
    final result = await _run(
      _resizeScript,
      {'name': name, 'diskPath': diskPath, 'sizeGb': sizeGb},
      timeout: const Duration(minutes: 30),
      onLine: onLine,
    );
    _ensureOk(result);
  }

  /// 挂载 ISO 到虚拟光驱。
  Future<void> attachDvd(String name, String isoPath) async {
    final result = await _run(
      _dvdScript,
      {'name': name, 'isoPath': isoPath, 'eject': false},
      timeout: const Duration(minutes: 3),
    );
    _ensureOk(result);
  }

  /// 弹出虚拟光驱。
  Future<void> ejectDvd(String name) async {
    final result = await _run(
      _dvdScript,
      {'name': name, 'isoPath': '', 'eject': true},
      timeout: const Duration(minutes: 3),
    );
    _ensureOk(result);
  }

  Future<void> createCheckpoint(String name, String snapshotName) async {
    final result = await _run(
      _checkpointScript,
      {'name': name, 'action': 'create', 'snapshot': snapshotName},
      timeout: const Duration(minutes: 15),
    );
    _ensureOk(result);
  }

  Future<void> restoreCheckpoint(String name, String snapshotName) async {
    final result = await _run(
      _checkpointScript,
      {'name': name, 'action': 'restore', 'snapshot': snapshotName},
      timeout: const Duration(minutes: 20),
    );
    _ensureOk(result);
  }

  Future<void> deleteCheckpoint(String name, String snapshotName) async {
    final result = await _run(
      _checkpointScript,
      {'name': name, 'action': 'delete', 'snapshot': snapshotName},
      timeout: const Duration(minutes: 10),
    );
    _ensureOk(result);
  }

  /// 打开 Hyper-V 控制台（vmconnect）。
  Future<void> openConsole(String name) async {
    if (!isSupported) {
      throw const HyperVException('Hyper-V 只支持 Windows 宿主机');
    }
    try {
      await Process.start(
        'vmconnect.exe',
        ['localhost', name],
        mode: ProcessStartMode.detached,
      );
    } catch (error) {
      Log('打开 Hyper-V 控制台失败: $error');
      throw HyperVException('无法启动 vmconnect.exe：$error');
    }
  }

  Future<void> revealFolder(String path) async {
    if (path.trim().isEmpty) return;
    await FileUtils.revealInFileExplorer(path);
  }

  // --- 命令行 -------------------------------------------------------------

  Future<_PowerShellResult> _run(
    String script,
    Map<String, Object?> params, {
    Duration timeout = const Duration(minutes: 5),
    void Function(String line)? onLine,
  }) async {
    final temp = Directory(tmpRoot);
    await temp.create(recursive: true);
    final stamp = DateTime.now().microsecondsSinceEpoch;
    final scriptFile = File(p.join(temp.path, 'hv_$stamp.ps1'));
    final paramsFile = File(p.join(temp.path, 'hv_$stamp.json'));
    final resultFile = File(p.join(temp.path, 'hv_$stamp.result.json'));

    // PowerShell 5.1 只有带 BOM 的 UTF-8 脚本才会按 UTF-8 解析中文。
    await scriptFile.writeAsBytes([
      0xEF,
      0xBB,
      0xBF,
      ...utf8.encode(script),
    ], flush: true);
    await paramsFile.writeAsString(jsonEncode(params), flush: true);

    final process = await Process.start(
      'powershell.exe',
      [
        '-NoProfile',
        '-NonInteractive',
        '-ExecutionPolicy',
        'Bypass',
        '-File',
        scriptFile.path,
        '-ParamsPath',
        paramsFile.path,
        '-ResultPath',
        resultFile.path,
      ],
      runInShell: false,
    );

    final stdout = StringBuffer();
    final stderr = StringBuffer();
    final stdoutDone = _decodeLines(process.stdout).listen((line) {
      stdout.writeln(line);
      onLine?.call(line);
    }).asFuture<void>();
    final stderrDone = _decodeLines(process.stderr).listen((line) {
      stderr.writeln(line);
      onLine?.call(line);
    }).asFuture<void>();

    int exitCode;
    try {
      exitCode = await process.exitCode.timeout(timeout);
    } on TimeoutException {
      process.kill();
      throw const HyperVException('Hyper-V 命令执行超时，请稍后重试');
    }
    try {
      await Future.wait([stdoutDone, stderrDone])
          .timeout(const Duration(seconds: 5));
    } catch (_) {
      // 管道可能被子进程占用，超时后忽略。
    }

    Map<String, dynamic>? json;
    try {
      if (await resultFile.exists()) {
        final text = await resultFile.readAsString();
        if (text.trim().isNotEmpty) {
          final decoded = jsonDecode(text);
          if (decoded is Map) json = decoded.cast<String, dynamic>();
        }
      }
    } catch (error) {
      Log('读取 Hyper-V 结果失败: $error');
    }
    try {
      await scriptFile.delete();
      await paramsFile.delete();
      await resultFile.delete();
    } catch (_) {}

    return _PowerShellResult(
      exitCode: exitCode,
      stdout: stdout.toString(),
      stderr: stderr.toString(),
      json: json,
    );
  }

  static void _ensureOk(_PowerShellResult result) {
    if (result.json?['ok'] == true) return;
    throw HyperVException((result.json?['error'] ?? result.errorText).toString());
  }

  static Stream<String> _decodeLines(Stream<List<int>> stream) async* {
    var buffer = '';
    await for (final chunk
        in stream.transform(const Utf8Decoder(allowMalformed: true))) {
      buffer += chunk;
      final parts = buffer.split(RegExp(r'[\r\n]'));
      buffer = parts.removeLast();
      for (final part in parts) {
        if (part.trim().isNotEmpty) yield part.trimRight();
      }
    }
    if (buffer.trim().isNotEmpty) yield buffer.trimRight();
  }

  static List<String> downloadCandidates(String url) {
    final custom =
        (SpUtil.getString(Constant.githubProxyPrefix, defValue: '') ?? '').trim();
    final proxies = <String>[
      if (custom.isNotEmpty) custom,
      'https://ghproxy.net/',
      'https://gh-proxy.com/',
      'https://ghfast.top/',
    ];
    final seen = <String>{};
    return [
      url,
      for (final prefix in proxies) '$prefix$url',
    ].where(seen.add).toList(growable: false);
  }

  static String formatBytes(int bytes) {
    if (bytes <= 0) return '0 MB';
    final mb = bytes / (1024 * 1024);
    if (mb >= 1024) return '${(mb / 1024).toStringAsFixed(1)} GB';
    return '${mb.toStringAsFixed(0)} MB';
  }

  static String _safe(String value) {
    final cleaned = value.replaceAll(RegExp(r'[^0-9A-Za-z._-]+'), '_');
    return cleaned.isEmpty ? 'macos' : cleaned;
  }

  static Future<int> _directorySize(Directory dir) async {
    var total = 0;
    try {
      await for (final entity in dir.list(recursive: true)) {
        if (entity is File) total += await entity.length();
      }
    } catch (_) {}
    return total;
  }
}

class _PowerShellResult {
  const _PowerShellResult({
    required this.exitCode,
    required this.stdout,
    required this.stderr,
    required this.json,
  });

  final int exitCode;
  final String stdout;
  final String stderr;
  final Map<String, dynamic>? json;

  String get errorText {
    final text = stderr.trim().isNotEmpty ? stderr.trim() : stdout.trim();
    final lines = text
        .split(RegExp(r'[\r\n]'))
        .map((line) => line.trim())
        .where((line) => line.isNotEmpty)
        .toList();
    if (lines.isEmpty) return '命令执行失败（退出码 $exitCode）';
    for (final line in lines.reversed) {
      if (line.startsWith('ERROR:')) {
        return line.substring(6).trim();
      }
    }
    return lines.last;
  }
}

// ---------------------------------------------------------------------------
// PowerShell 脚本（保持简短：参数统一从 JSON 读取，结果写回 JSON 文件）
// ---------------------------------------------------------------------------

const String _prologue = r'''
param(
  [Parameter(Mandatory=$false)][string]$ParamsPath,
  [Parameter(Mandatory=$false)][string]$ResultPath
)
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
$p = $null
if ($ParamsPath -and (Test-Path -LiteralPath $ParamsPath)) {
  $p = Get-Content -LiteralPath $ParamsPath -Raw -Encoding UTF8 | ConvertFrom-Json
}
function Save-Result($obj) {
  if ($ResultPath) {
    $json = $obj | ConvertTo-Json -Depth 8 -Compress
    $utf8 = New-Object System.Text.UTF8Encoding($false)
    [IO.File]::WriteAllText($ResultPath, $json, $utf8)
  }
}
function Fail($msg) {
  Save-Result @{ ok = $false; error = "$msg" }
  Write-Output ("ERROR: " + $msg)
  exit 1
}
function Step($msg) {
  Write-Output ("==> " + $msg)
}
function Dismount-Safe($path) {
  for ($i = 0; $i -lt 6; $i++) {
    try {
      Dismount-VHD -Path $path -ErrorAction Stop
      return
    } catch {
      Start-Sleep -Milliseconds 700
    }
  }
  try { Dismount-VHD -Path $path -ErrorAction SilentlyContinue } catch { }
}
''';

const String _environmentScript = '''
$_prologue
try {
  \$result = @{
    ok = \$true
    elevated = \$false
    feature = 0
    vmms = 'unknown'
    module = \$false
    switches = @()
    cpus = 0
    ramMb = 0
    os = ''
  }
  try {
    \$result.elevated = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
  } catch { }
  try {
    \$feature = Get-CimInstance Win32_OptionalFeature -Filter "Name='Microsoft-Hyper-V'" -ErrorAction Stop | Select-Object -First 1
    if (\$feature) { \$result.feature = [int]\$feature.InstallState }
  } catch { }
  try {
    \$svc = Get-Service vmms -ErrorAction Stop
    \$result.vmms = "\$(\$svc.Status)"
  } catch {
    \$result.vmms = 'missing'
  }
  try {
    \$result.module = [bool](Get-Command Get-VM -ErrorAction Stop)
  } catch {
    \$result.module = \$false
  }
  if (\$result.module) {
    try {
      \$result.switches = @(Get-VMSwitch -ErrorAction Stop | Select-Object -ExpandProperty Name)
    } catch { }
  }
  try {
    \$cs = Get-CimInstance Win32_ComputerSystem
    \$result.cpus = [int]\$cs.NumberOfLogicalProcessors
    \$result.ramMb = [int64](\$cs.TotalPhysicalMemory / 1MB)
  } catch { }
  try {
    \$os = Get-CimInstance Win32_OperatingSystem
    \$result.os = "\$(\$os.Caption) \$([Environment]::OSVersion.Version)"
  } catch { }
  Save-Result \$result
} catch {
  Fail \$_.Exception.Message
}
''';

const String _enableFeatureScript = '''
$_prologue
try {
  Step "正在启用 Hyper-V 功能（可能需要数分钟）"
  \$r = Enable-WindowsOptionalFeature -Online -FeatureName Microsoft-Hyper-V -All -NoRestart -ErrorAction Stop
  Save-Result @{ ok = \$true; restart = [bool]\$r.RestartNeeded }
} catch {
  Fail \$_.Exception.Message
}
''';

const String _listScript = '''
$_prologue
try {
  \$vms = @()
  if (Get-Command Get-VM -ErrorAction SilentlyContinue) {
    foreach (\$vm in @(Get-VM -ErrorAction Stop)) {
      \$vms += [pscustomobject]@{
        name = "\$(\$vm.Name)"
        id = "\$(\$vm.Id)"
        state = "\$(\$vm.State)"
        cpus = [int]\$vm.ProcessorCount
        generation = [int]\$vm.Generation
        memoryStartupMb = [int64](\$vm.MemoryStartup / 1MB)
        memoryAssignedMb = [int64](\$vm.MemoryAssigned / 1MB)
        path = "\$(\$vm.Path)"
        uptime = "\$(\$vm.Uptime)"
        notes = "\$(\$vm.Notes)"
        version = "\$(\$vm.Version)"
        status = "\$(\$vm.Status)"
      }
    }
  }
  Save-Result @{ ok = \$true; vms = \$vms }
} catch {
  Fail \$_.Exception.Message
}
''';

const String _createScript = '''
$_prologue
\$vmName = [string]\$p.name
\$vmRoot = [string]\$p.vmRoot
\$efiSource = [string]\$p.efiSource
\$recoverySource = [string]\$p.recoverySource
\$cpu = [int]\$p.cpus
\$memBytes = [int64]\$p.memoryMb * 1MB
\$diskBytes = [int64]\$p.diskGb * 1GB
\$switchName = [string]\$p.switchName
\$startAfter = [bool]\$p.start
\$dynamicMem = [bool]\$p.dynamicMemory
\$checkpoints = [bool]\$p.checkpoints
\$vmDir = Join-Path \$vmRoot \$vmName
\$efiVhd = Join-Path \$vmDir 'EFI.vhdx'
\$dataVhd = Join-Path \$vmDir (\$vmName + '.vhdx')
try {
  Step "检查 Hyper-V 环境"
  if (-not (Get-Command New-VM -ErrorAction SilentlyContinue)) {
    Fail '未找到 Hyper-V PowerShell 模块，请先启用 Hyper-V 功能'
  }
  \$svc = Get-Service vmms -ErrorAction SilentlyContinue
  if (-not \$svc) { Fail 'Hyper-V 虚拟机管理服务（vmms）未安装' }
  if (\$svc.Status -ne 'Running') { Fail 'Hyper-V 虚拟机管理服务（vmms）未运行' }
  if (Get-VM -Name \$vmName -ErrorAction SilentlyContinue) {
    Fail "已存在同名虚拟机：\$vmName"
  }
  if (-not (Test-Path -LiteralPath \$efiSource)) { Fail "EFI 目录不存在：\$efiSource" }
  if (-not (Test-Path -LiteralPath (Join-Path \$efiSource 'EFI\\BOOT\\BOOTx64.efi'))) {
    Fail "EFI 目录结构不完整：\$efiSource"
  }

  Step "创建第二代虚拟机"
  New-Item -ItemType Directory -Path \$vmRoot -Force | Out-Null
  New-VM -Name \$vmName -Generation 2 -Path \$vmRoot -NoVHD -MemoryStartupBytes \$memBytes | Out-Null
  \$vmDir = [string](Get-VM -Name \$vmName).Path
  \$efiVhd = Join-Path \$vmDir 'EFI.vhdx'
  \$dataVhd = Join-Path \$vmDir (\$vmName + '.vhdx')
  if (Test-Path -LiteralPath \$efiVhd) { Remove-Item -LiteralPath \$efiVhd -Force }
  if (Test-Path -LiteralPath \$dataVhd) { Remove-Item -LiteralPath \$dataVhd -Force }
  Set-VMProcessor -VMName \$vmName -Count \$cpu
  Set-VMMemory -VMName \$vmName -StartupBytes \$memBytes -DynamicMemoryEnabled \$dynamicMem
  Set-VM -VMName \$vmName -AutomaticCheckpointsEnabled \$checkpoints -AutomaticStartAction Nothing -AutomaticStopAction TurnOff
  Set-VMFirmware -VMName \$vmName -EnableSecureBoot Off
  if (\$switchName) {
    \$adapter = Get-VMNetworkAdapter -VMName \$vmName | Select-Object -First 1
    if (\$adapter) {
      Connect-VMNetworkAdapter -VMName \$vmName -Name \$adapter.Name -SwitchName \$switchName
    }
  }

  Step "创建 EFI 启动盘（5 GB，FAT32）"
  \$efiDisk = New-VHD -Path \$efiVhd -Dynamic -SizeBytes 5GB |
    Mount-VHD -Passthru |
    Initialize-Disk -PartitionStyle GPT -Confirm:\$false -Passthru
  \$efiPart = \$efiDisk | New-Partition -AssignDriveLetter -UseMaximumSize
  \$efiVol = \$efiPart | Format-Volume -FileSystem FAT32 -NewFileSystemLabel 'EFI' -Confirm:\$false -Force
  \$efiDrive = "\$(\$efiVol.DriveLetter):"
  Step "写入 OpenCore EFI"
  Copy-Item -LiteralPath (Join-Path \$efiSource 'EFI') -Destination (\$efiDrive + '\\') -Recurse -Force
  foreach (\$extra in @('Scripts', 'Tools')) {
    \$src = Join-Path \$efiSource \$extra
    if (Test-Path -LiteralPath \$src) {
      Copy-Item -LiteralPath \$src -Destination (\$efiDrive + '\\') -Recurse -Force
    }
  }
  if (\$recoverySource -and (Test-Path -LiteralPath \$recoverySource)) {
    Step "写入 macOS 恢复镜像"
    Copy-Item -LiteralPath \$recoverySource -Destination (\$efiDrive + '\\') -Recurse -Force
  }
  Dismount-Safe \$efiVhd

  Step "创建 macOS 数据盘（\$(\$p.diskGb) GB）"
  \$dataDisk = New-VHD -Path \$dataVhd -Dynamic -SizeBytes \$diskBytes |
    Mount-VHD -Passthru |
    Initialize-Disk -PartitionStyle GPT -Confirm:\$false -Passthru
  \$dataPart = \$dataDisk | New-Partition -AssignDriveLetter -UseMaximumSize
  \$dataPart | Format-Volume -FileSystem exFAT -NewFileSystemLabel 'macOS' -Confirm:\$false -Force | Out-Null
  Dismount-Safe \$dataVhd

  Step "挂载磁盘并设置启动顺序"
  Add-VMHardDiskDrive -VMName \$vmName -Path \$efiVhd -ControllerType SCSI -ControllerNumber 0 -ControllerLocation 0
  Add-VMHardDiskDrive -VMName \$vmName -Path \$dataVhd -ControllerType SCSI -ControllerNumber 0 -ControllerLocation 1
  \$efiHd = Get-VMHardDiskDrive -VMName \$vmName | Where-Object { \$_.Path -eq \$efiVhd } | Select-Object -First 1
  Set-VMFirmware -VMName \$vmName -FirstBootDevice \$efiHd

  Step "压缩 EFI 启动盘"
  try { Optimize-VHD -Path \$efiVhd -Mode Full -ErrorAction Stop } catch { }
  try { Resize-VHD -Path \$efiVhd -ToMinimumSize -ErrorAction Stop } catch { }

  if (\$startAfter) {
    Step "启动虚拟机"
    Start-VM -Name \$vmName | Out-Null
  }
  Save-Result @{ ok = \$true; name = \$vmName; path = \$vmDir; started = \$startAfter }
} catch {
  \$msg = \$_.Exception.Message
  try {
    \$vm = Get-VM -Name \$vmName -ErrorAction SilentlyContinue
    if (\$vm) {
      if (\$vm.State -ne 'Off') { Stop-VM -Name \$vmName -TurnOff -Force -ErrorAction SilentlyContinue }
      Remove-VM -Name \$vmName -Force -ErrorAction SilentlyContinue
    }
  } catch { }
  try { Dismount-VHD -Path \$efiVhd -ErrorAction SilentlyContinue } catch { }
  try { Dismount-VHD -Path \$dataVhd -ErrorAction SilentlyContinue } catch { }
  Fail \$msg
}
''';

const String _powerScript = '''
$_prologue
try {
  \$name = [string]\$p.name
  \$op = [string]\$p.op
  if (-not (Get-VM -Name \$name -ErrorAction SilentlyContinue)) { Fail "虚拟机不存在：\$name" }
  Step "\$op \$name"
  switch (\$op) {
    'start' { Start-VM -Name \$name | Out-Null }
    'stop' { Stop-VM -Name \$name }
    'turnoff' { Stop-VM -Name \$name -TurnOff -Force }
    'restart' { Restart-VM -Name \$name -Force }
    'reset' { Restart-VM -Name \$name -TurnOff -Force }
    'suspend' { Suspend-VM -Name \$name }
    'resume' { Resume-VM -Name \$name }
    'save' { Save-VM -Name \$name }
    default { Fail "未知的电源操作：\$op" }
  }
  Save-Result @{ ok = \$true }
} catch {
  Fail \$_.Exception.Message
}
''';

const String _deleteScript = '''
$_prologue
try {
  \$name = [string]\$p.name
  \$deleteDisks = [bool]\$p.deleteDisks
  \$vm = Get-VM -Name \$name -ErrorAction Stop
  \$path = [string]\$vm.Path
  Step "删除虚拟机 \$name"
  if (\$vm.State -ne 'Off') {
    Stop-VM -Name \$name -TurnOff -Force -ErrorAction SilentlyContinue
  }
  Remove-VM -Name \$name -Force
  if (\$deleteDisks -and \$path -and (Test-Path -LiteralPath \$path)) {
    Step "删除虚拟机目录"
    Remove-Item -LiteralPath \$path -Recurse -Force
  }
  Save-Result @{ ok = \$true; path = \$path }
} catch {
  Fail \$_.Exception.Message
}
''';

const String _settingsScript = '''
$_prologue
try {
  \$name = [string]\$p.name
  \$vm = Get-VM -Name \$name -ErrorAction Stop
  \$proc = Get-VMProcessor -VMName \$name
  \$mem = Get-VMMemory -VMName \$name
  \$fw = Get-VMFirmware -VMName \$name
  \$disks = @()
  foreach (\$d in @(Get-VMHardDiskDrive -VMName \$name)) {
    \$disks += [pscustomobject]@{
      path = "\$(\$d.Path)"
      controllerType = "\$(\$d.ControllerType)"
      controllerNumber = [int]\$d.ControllerNumber
      controllerLocation = [int]\$d.ControllerLocation
    }
  }
  \$adapters = @()
  foreach (\$a in @(Get-VMNetworkAdapter -VMName \$name)) {
    \$adapters += [pscustomobject]@{
      name = "\$(\$a.Name)"
      switch = "\$(\$a.SwitchName)"
      mac = "\$(\$a.MacAddress)"
      status = "\$(\$a.Status)"
    }
  }
  \$dvdPath = ''
  \$dvds = @(Get-VMDvdDrive -VMName \$name -ErrorAction SilentlyContinue)
  if (\$dvds.Count -gt 0) { \$dvdPath = "\$(\$dvds[0].Path)" }
  \$snapshots = @()
  foreach (\$s in @(Get-VMSnapshot -VMName \$name -ErrorAction SilentlyContinue)) {
    \$snapshots += [pscustomobject]@{
      name = "\$(\$s.Name)"
      created = "\$(\$s.CreationTime)"
      type = "\$(\$s.SnapshotType)"
    }
  }
  \$integration = @()
  foreach (\$i in @(Get-VMIntegrationService -VMName \$name -ErrorAction SilentlyContinue)) {
    \$integration += [pscustomobject]@{
      name = "\$(\$i.Name)"
      enabled = [bool]\$i.Enabled
      status = "\$(\$i.PrimaryStatusDescription)"
    }
  }
  \$vmJson = [pscustomobject]@{
    name = "\$(\$vm.Name)"
    id = "\$(\$vm.Id)"
    state = "\$(\$vm.State)"
    cpus = [int]\$vm.ProcessorCount
    generation = [int]\$vm.Generation
    memoryStartupMb = [int64](\$vm.MemoryStartup / 1MB)
    memoryAssignedMb = [int64](\$vm.MemoryAssigned / 1MB)
    path = "\$(\$vm.Path)"
    uptime = "\$(\$vm.Uptime)"
    notes = "\$(\$vm.Notes)"
    version = "\$(\$vm.Version)"
    status = "\$(\$vm.Status)"
  }
  Save-Result @{
    ok = \$true
    vm = \$vmJson
    cpus = [int]\$proc.Count
    memoryMb = [int64](\$mem.Startup / 1MB)
    dynamicMemory = [bool]\$mem.DynamicMemoryEnabled
    secureBoot = "\$(\$fw.SecureBoot)"
    checkpoints = [bool]\$vm.AutomaticCheckpointsEnabled
    autoStart = "\$(\$vm.AutomaticStartAction)"
    autoStop = "\$(\$vm.AutomaticStopAction)"
    disks = \$disks
    adapters = \$adapters
    dvdPath = \$dvdPath
    snapshots = \$snapshots
    integration = \$integration
  }
} catch {
  Fail \$_.Exception.Message
}
''';

const String _updateScript = '''
$_prologue
try {
  \$name = [string]\$p.name
  if (-not (Get-VM -Name \$name -ErrorAction SilentlyContinue)) { Fail "虚拟机不存在：\$name" }
  if (\$null -ne \$p.cpus) {
    Step "设置 CPU 核心数为 \$(\$p.cpus)"
    Set-VMProcessor -VMName \$name -Count ([int]\$p.cpus)
  }
  if (\$null -ne \$p.memoryMb) {
    Step "设置启动内存为 \$(\$p.memoryMb) MB"
    Set-VMMemory -VMName \$name -StartupBytes ([int64]\$p.memoryMb * 1MB)
  }
  if (\$null -ne \$p.dynamicMemory) {
    Step "设置动态内存"
    Set-VMMemory -VMName \$name -DynamicMemoryEnabled ([bool]\$p.dynamicMemory)
  }
  if (\$p.switchName) {
    Step "连接虚拟交换机 \$(\$p.switchName)"
    \$adapter = Get-VMNetworkAdapter -VMName \$name | Select-Object -First 1
    if (-not \$adapter) { Fail '虚拟机没有网络适配器' }
    Connect-VMNetworkAdapter -VMName \$name -Name \$adapter.Name -SwitchName \$p.switchName
  }
  if (\$null -ne \$p.checkpoints) {
    Set-VM -VMName \$name -AutomaticCheckpointsEnabled ([bool]\$p.checkpoints)
  }
  if (\$p.autoStart) {
    Set-VM -VMName \$name -AutomaticStartAction \$p.autoStart
  }
  if (\$p.autoStop) {
    Set-VM -VMName \$name -AutomaticStopAction \$p.autoStop
  }
  Save-Result @{ ok = \$true }
} catch {
  Fail \$_.Exception.Message
}
''';

const String _resizeScript = '''
$_prologue
try {
  \$name = [string]\$p.name
  \$diskPath = [string]\$p.diskPath
  \$sizeBytes = [int64]\$p.sizeGb * 1GB
  \$vm = Get-VM -Name \$name -ErrorAction Stop
  \$owned = @(Get-VMHardDiskDrive -VMName \$name) | Where-Object { \$_.Path -eq \$diskPath }
  if (-not \$owned) { Fail "该磁盘不属于虚拟机 \$name" }
  if (\$vm.State -ne 'Off') { Fail '请先关闭虚拟机再扩容磁盘' }
  \$vhd = Get-VHD -Path \$diskPath
  if (\$sizeBytes -le \$vhd.Size) { Fail '新容量必须大于当前容量' }
  Step "扩容磁盘到 \$(\$p.sizeGb) GB"
  Resize-VHD -Path \$diskPath -SizeBytes \$sizeBytes
  Save-Result @{ ok = \$true; sizeBytes = \$sizeBytes }
} catch {
  Fail \$_.Exception.Message
}
''';

const String _dvdScript = '''
$_prologue
try {
  \$name = [string]\$p.name
  \$isoPath = [string]\$p.isoPath
  \$eject = [bool]\$p.eject
  \$vm = Get-VM -Name \$name -ErrorAction Stop
  if (\$eject) {
    \$dvds = @(Get-VMDvdDrive -VMName \$name -ErrorAction SilentlyContinue)
    foreach (\$d in \$dvds) {
      Remove-VMDvdDrive -VMName \$name -ControllerNumber \$d.ControllerNumber -ControllerLocation \$d.ControllerLocation -ErrorAction SilentlyContinue
    }
    Save-Result @{ ok = \$true }
  } else {
    if (-not (Test-Path -LiteralPath \$isoPath)) { Fail "ISO 文件不存在：\$isoPath" }
    \$dvd = Get-VMDvdDrive -VMName \$name -ErrorAction SilentlyContinue | Select-Object -First 1
    if (\$dvd) {
      Set-VMDvdDrive -VMName \$name -Path \$isoPath -ControllerNumber \$dvd.ControllerNumber -ControllerLocation \$dvd.ControllerLocation
    } else {
      Add-VMDvdDrive -VMName \$name -Path \$isoPath -ControllerNumber 0 -ControllerLocation 2
    }
    Save-Result @{ ok = \$true; path = \$isoPath }
  }
} catch {
  Fail \$_.Exception.Message
}
''';

const String _checkpointScript = '''
$_prologue
try {
  \$name = [string]\$p.name
  \$action = [string]\$p.action
  \$snapshot = [string]\$p.snapshot
  if (\$action -eq 'create') {
    Step "创建检查点 \$snapshot"
    Checkpoint-VM -Name \$name -SnapshotName \$snapshot
  } elseif (\$action -eq 'restore') {
    Step "恢复检查点 \$snapshot"
    Restore-VMSnapshot -VMName \$name -Name \$snapshot -Confirm:\$false
  } elseif (\$action -eq 'delete') {
    Step "删除检查点 \$snapshot"
    Remove-VMSnapshot -VMName \$name -Name \$snapshot -Confirm:\$false
  } else {
    Fail "未知的检查点操作：\$action"
  }
  Save-Result @{ ok = \$true }
} catch {
  Fail \$_.Exception.Message
}
''';
