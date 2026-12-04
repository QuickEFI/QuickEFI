import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:path/path.dart' as p;
import 'package:quickefi/utils/app_paths.dart';
import 'package:quickefi/utils/constant.dart';
import 'package:quickefi/utils/device_util.dart';
import 'package:quickefi/utils/image/mac_recovery_service.dart';
import 'package:quickefi/utils/log/log.dart';
import 'package:quickefi/utils/update/github_releases.dart';
import 'package:quickefi/utils/update/update_http.dart';
import 'package:quickefi/utils/vmware/dmg_converter.dart';
import 'package:sp_util/sp_util.dart';

/// VMware / Unlocker 相关错误：消息可直接展示给用户。
class VmwareException implements Exception {
  const VmwareException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// 已安装的 VMware Workstation / Player。
class VmwareInstall {
  const VmwareInstall({
    required this.product,
    required this.version,
    required this.build,
    required this.installDir,
    required this.cpuVendor,
    required this.cpuName,
  });

  factory VmwareInstall.fromJson(Map<String, dynamic> json) {
    return VmwareInstall(
      product: (json['product'] ?? '').toString(),
      version: (json['version'] ?? '').toString(),
      build: (json['build'] ?? '').toString(),
      installDir: (json['path'] ?? '').toString(),
      cpuVendor: (json['cpuVendor'] ?? '').toString(),
      cpuName: (json['cpuName'] ?? '').toString(),
    );
  }

  final String product;
  final String version;
  final String build;
  final String installDir;
  final String cpuVendor;
  final String cpuName;

  bool get isPlayer => product.toLowerCase().contains('player');

  bool get isAmdHost {
    final vendor = cpuVendor.toLowerCase();
    return vendor.contains('amd') || vendor.contains('authenticamd');
  }

  String get vmrunPath => p.join(installDir, 'vmrun.exe');

  String get diskManagerPath => p.join(installDir, 'vmware-vdiskmanager.exe');

  String get uiPath =>
      p.join(installDir, isPlayer ? 'vmplayer.exe' : 'vmware.exe');

  String get vmwareBasePath => p.join(installDir, 'vmwarebase.dll');

  String get vmxPath => p.join(installDir, 'x64', 'vmware-vmx.exe');

  /// Unlocker 复制到安装目录的 macOS Tools 镜像。
  String get toolsIsoPath => p.join(installDir, 'darwin.iso');

  String get label => '$product ${version.isEmpty ? '' : version}'.trim();

  bool get valid => installDir.trim().isNotEmpty;
}

/// Unlocker 的一个发布包。
class UnlockerRelease {
  const UnlockerRelease({
    required this.tag,
    required this.name,
    required this.asset,
  });

  final String tag;
  final String name;
  final GithubReleaseAsset asset;
}

/// 已下载解压的 Unlocker 工具。
class UnlockerInstall {
  const UnlockerInstall({
    required this.tag,
    required this.directory,
    required this.installedAt,
  });

  final String tag;
  final String directory;
  final String installedAt;

  String get binDir => p.join(directory, 'bin');

  String get isoDir => p.join(directory, 'iso');

  String get unlockExe => p.join(binDir, 'unlock.exe');

  String get relockExe => p.join(binDir, 'relock.exe');

  String get checkExe => p.join(binDir, 'check.exe');

  String get toolsIso => p.join(isoDir, 'darwin.iso');

  String get legacyToolsIso => p.join(isoDir, 'darwinPre15.iso');

  String get version => tag.replaceFirst(RegExp(r'^[vV]'), '');
}

/// Unlocker 检查结果。
class UnlockerStatus {
  const UnlockerStatus({
    required this.checked,
    required this.patched,
    required this.lines,
  });

  const UnlockerStatus.unknown()
      : checked = false,
        patched = false,
        lines = const [];

  final bool checked;
  final bool patched;
  final List<String> lines;

  String get label => !checked ? '未检查' : (patched ? '已解锁 macOS' : '尚未解锁');
}

/// 一个 VMware 虚拟机（以 .vmx 为准）。
class VmwareVmInfo {
  const VmwareVmInfo({
    required this.name,
    required this.vmxPath,
    required this.directory,
    required this.state,
    required this.guestOs,
    required this.model,
    required this.boardId,
    required this.cpus,
    required this.coresPerSocket,
    required this.memoryMb,
    required this.diskFile,
    required this.diskSizeGb,
    required this.networkType,
    required this.hasSound,
    required this.hasUsb,
    required this.syncTime,
    required this.installerFile,
    required this.installerIsCdrom,
    required this.toolsFile,
    required this.hardwareVersion,
    required this.modified,
  });

  final String name;
  final String vmxPath;
  final String directory;

  /// `running` / `suspended` / `stopped`。
  final String state;
  final String guestOs;
  final String model;
  final String boardId;
  final int cpus;
  final int coresPerSocket;
  final int memoryMb;
  final String diskFile;
  final double diskSizeGb;
  final String networkType;
  final bool hasSound;
  final bool hasUsb;
  final bool syncTime;
  final String installerFile;
  final bool installerIsCdrom;
  final String toolsFile;
  final String hardwareVersion;
  final DateTime? modified;

  bool get isRunning => state == 'running';

  bool get isSuspended => state == 'suspended';

  String get stateLabel => switch (state) {
        'running' => '运行中',
        'suspended' => '已挂起',
        _ => '已停止',
      };

  String get memoryLabel => memoryMb <= 0
      ? ''
      : memoryMb % 1024 == 0
          ? '${memoryMb ~/ 1024} GB'
          : '${(memoryMb / 1024).toStringAsFixed(1)} GB';

  String get diskLabel => diskSizeGb <= 0
      ? ''
      : '${diskSizeGb.toStringAsFixed(diskSizeGb.roundToDouble() == diskSizeGb ? 0 : 1)} GB';

  /// 例如 `macOS 13 Ventura`。
  String get guestLabel {
    for (final item in VmwareService.guestSystems) {
      if (item.$1 == guestOs) return item.$2;
    }
    return guestOs;
  }

  String get networkLabel => switch (networkType.toLowerCase()) {
        'nat' => 'NAT',
        'bridged' => '桥接',
        'hostonly' => '仅主机',
        'custom' => '自定义',
        '' => '未连接',
        _ => networkType,
      };

  VmwareVmInfo copyWith({String? state}) {
    return VmwareVmInfo(
      name: name,
      vmxPath: vmxPath,
      directory: directory,
      state: state ?? this.state,
      guestOs: guestOs,
      model: model,
      boardId: boardId,
      cpus: cpus,
      coresPerSocket: coresPerSocket,
      memoryMb: memoryMb,
      diskFile: diskFile,
      diskSizeGb: diskSizeGb,
      networkType: networkType,
      hasSound: hasSound,
      hasUsb: hasUsb,
      syncTime: syncTime,
      installerFile: installerFile,
      installerIsCdrom: installerIsCdrom,
      toolsFile: toolsFile,
      hardwareVersion: hardwareVersion,
      modified: modified,
    );
  }
}

/// VMware 快照。
class VmwareSnapshot {
  const VmwareSnapshot({required this.name});

  final String name;
}

/// VMware 检测、Unlocker 解锁、VMX 生成与虚拟机管理。
class VmwareService {
  VmwareService({String? root}) : _rootOverride = root?.trim() ?? '';

  static VmwareService? _shared;

  static VmwareService get instance => _shared ??= VmwareService();

  static const String repo = 'DrDonk/unlocker';
  static const String projectUrl = 'https://github.com/$repo';
  static const String releasesUrl = '$projectUrl/releases';

  /// 默认机型：与 Unlocker 模板一致的 MacBookPro15,1。
  static const List<(String, String)> models = [
    ('MacBookPro15,1', 'Mac-937A206F2EE63C01'),
    ('MacBookPro16,1', 'Mac-E1008331FDC96864'),
    ('iMac19,1', 'Mac-AA95B1DDAB278B95'),
    ('iMacPro1,1', 'Mac-7BA5B2D9E42DDD94'),
    ('MacPro7,1', 'Mac-27AD2F918AE68F61'),
    ('Macmini8,1', 'Mac-7BA5B2DFE22DDD8C'),
  ];

  /// VMware guestOS 与 macOS 版本对应关系。
  static const List<(String, String)> guestSystems = [
    ('darwin19-64', 'macOS 10.15 Catalina'),
    ('darwin20-64', 'macOS 11 Big Sur'),
    ('darwin21-64', 'macOS 12 Monterey'),
    ('darwin22-64', 'macOS 13 Ventura'),
    ('darwin23-64', 'macOS 14 Sonoma'),
    ('darwin24-64', 'macOS 15 Sequoia'),
    ('darwin25-64', 'macOS 26 Tahoe'),
  ];

  final String _rootOverride;

  GithubReleaseInfo? _latestRelease;
  DateTime? _latestFetchedAt;

  bool get isSupported => Device.isWindows;

  static String get managedRoot => p.join(AppPaths.rootSync(), 'vmware');

  static String get vmsRoot => p.join(managedRoot, 'vms');

  static String get unlockerRoot => p.join(managedRoot, 'unlocker');

  static String get mediaRoot => p.join(managedRoot, 'media');

  String get root {
    final custom = _rootOverride;
    return custom.isEmpty ? managedRoot : custom;
  }

  String get _vms => p.join(root, 'vms');

  String get _unlocker => p.join(root, 'unlocker');

  String get _media => p.join(root, 'media');

  File get _unlockerManifest => File(p.join(_unlocker, 'install.json'));

  File get _importedFile => File(p.join(root, 'imported.json'));

  // --- 检测 ---------------------------------------------------------------

  /// 读取 VMware 安装信息（注册表 32/64 位与默认安装目录）。
  Future<VmwareInstall?> detectInstall() async {
    if (!isSupported) return null;
    final json = await _runPowerShell(_detectScript);
    if (json == null || json['ok'] != true) {
      throw VmwareException(
        (json?['error'] ?? '无法读取 VMware 安装信息').toString(),
      );
    }
    if (json['found'] != true) return null;
    final install = (json['install'] as Map?)?.cast<String, dynamic>();
    if (install == null) return null;
    install['cpuVendor'] = json['cpuVendor'];
    install['cpuName'] = json['cpuName'];
    final info = VmwareInstall.fromJson(install);
    if (!info.valid) return null;
    return info;
  }

  /// 打开 VMware Workstation / Player 主界面。
  Future<void> openVmware(VmwareInstall install) async {
    final ui = File(install.uiPath);
    if (!await ui.exists()) {
      throw VmwareException('未找到 ${p.basename(install.uiPath)}');
    }
    await Process.start(ui.path, const [], mode: ProcessStartMode.detached);
  }

  // --- Unlocker -----------------------------------------------------------

  Future<UnlockerRelease> latestUnlockerRelease({bool refresh = false}) async {
    final cached = _latestRelease;
    final fetchedAt = _latestFetchedAt;
    if (!refresh &&
        cached != null &&
        fetchedAt != null &&
        DateTime.now().difference(fetchedAt) < const Duration(minutes: 10)) {
      final asset = pickAsset(cached);
      if (asset != null) {
        return UnlockerRelease(tag: cached.tag, name: cached.name, asset: asset);
      }
    }
    final releases = await GithubReleasesService.fetch(repo, perPage: 10);
    for (final release in releases) {
      final asset = pickAsset(release);
      if (asset == null) continue;
      _latestRelease = release;
      _latestFetchedAt = DateTime.now();
      return UnlockerRelease(
        tag: release.tag,
        name: release.name,
        asset: asset,
      );
    }
    throw const VmwareException('发布列表里没有找到 Unlocker 压缩包');
  }

  /// 选择 `unlocker*.zip`（Windows 版解压后含 `windows/` 与 `iso/`）。
  static GithubReleaseAsset? pickAsset(GithubReleaseInfo release) {
    for (final asset in release.assets) {
      final name = asset.name.toLowerCase();
      if (name.startsWith('unlocker') && name.endsWith('.zip')) return asset;
    }
    for (final asset in release.assets) {
      if (asset.name.toLowerCase().endsWith('.zip')) return asset;
    }
    return null;
  }

  Future<UnlockerInstall?> installedUnlocker() async {
    final manifest = _unlockerManifest;
    var directory = '';
    var tag = '';
    var installedAt = '';
    try {
      if (await manifest.exists()) {
        final decoded = jsonDecode(await manifest.readAsString());
        if (decoded is Map) {
          directory = (decoded['directory'] ?? '').toString();
          tag = (decoded['tag'] ?? '').toString();
          installedAt = (decoded['installedAt'] ?? '').toString();
        }
      }
    } catch (error) {
      Log('读取 Unlocker 安装信息失败: $error');
    }
    if (directory.isEmpty) directory = p.join(_unlocker, 'current');
    if (!await File(p.join(directory, 'bin', 'unlock.exe')).exists()) {
      return null;
    }
    if (tag.isEmpty) tag = 'unknown';
    return UnlockerInstall(
      tag: tag,
      directory: directory,
      installedAt: installedAt,
    );
  }

  /// 下载并解压 Unlocker（只取 Windows 可执行文件与 Tools 镜像）。
  Future<UnlockerInstall> downloadUnlocker(
    UnlockerRelease release, {
    void Function(double? fraction, int received, int total)? onProgress,
    void Function(String stage)? onStage,
  }) async {
    final downloads = Directory(p.join(_unlocker, 'downloads'));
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

    onStage?.call('解压 Unlocker');
    final zip = ZipDecoder().decodeBytes(await archive.readAsBytes());
    final target = Directory(p.join(_unlocker, 'current'));
    if (await target.exists()) await target.delete(recursive: true);
    final binDir = Directory(p.join(target.path, 'bin'));
    final isoDir = Directory(p.join(target.path, 'iso'));
    await binDir.create(recursive: true);
    await isoDir.create(recursive: true);

    var found = 0;
    for (final entry in zip.files) {
      if (!entry.isFile) continue;
      final name = entry.name.replaceAll('\\', '/');
      final lower = name.toLowerCase();
      final isExe = lower.startsWith('windows/') && lower.endsWith('.exe');
      final isIso = lower.startsWith('iso/') && lower.endsWith('.iso');
      if (!isExe && !isIso) continue;
      final data = entry.readBytes();
      if (data == null) continue;
      final file = File(
        p.join(isExe ? binDir.path : isoDir.path, p.basename(name)),
      );
      await file.writeAsBytes(data, flush: false);
      found++;
    }
    if (found == 0 ||
        !await File(p.join(binDir.path, 'unlock.exe')).exists()) {
      throw const VmwareException('Unlocker 压缩包结构不完整（缺少 windows/unlock.exe）');
    }

    final install = UnlockerInstall(
      tag: release.tag,
      directory: target.path,
      installedAt: DateTime.now().toIso8601String(),
    );
    await _unlockerManifest.parent.create(recursive: true);
    await _unlockerManifest.writeAsString(
      jsonEncode({
        'tag': install.tag,
        'directory': install.directory,
        'asset': release.asset.name,
        'installedAt': install.installedAt,
      }),
      flush: true,
    );
    onStage?.call('Unlocker ${release.tag} 已就绪');
    return install;
  }

  Future<void> deleteUnlocker() async {
    final dir = Directory(_unlocker);
    if (await dir.exists()) await dir.delete(recursive: true);
  }

  /// 运行 check.exe 读取补丁状态（需要管理员权限）。
  Future<UnlockerStatus> checkStatus(
    UnlockerInstall install, {
    void Function(String line)? onLine,
  }) async {
    final result = await runUnlocker(install.checkExe, onLine: onLine);
    final lines = result.lines;
    var checked = false;
    var patched = false;
    var anyUnpatched = false;
    for (final line in lines) {
      if (!line.toLowerCase().startsWith('patch status:')) continue;
      checked = true;
      final value = line.substring('patch status:'.length).trim().toLowerCase();
      if (value.startsWith('unpatched')) {
        anyUnpatched = true;
      } else if (value.startsWith('patched')) {
        patched = true;
      }
    }
    if (!checked) {
      // 检查程序在补丁已存在时会输出 "already patched, skipping"。
      final text = result.output.toLowerCase();
      if (text.contains('already patched')) {
        checked = true;
        patched = true;
      }
    }
    return UnlockerStatus(
      checked: checked,
      patched: checked && patched && !anyUnpatched,
      lines: lines,
    );
  }

  Future<UnlockerStatus> unlock(
    UnlockerInstall install, {
    void Function(String line)? onLine,
  }) async {
    final result = await runUnlocker(install.unlockExe, onLine: onLine);
    final text = result.output.toLowerCase();
    if (result.exitCode != 0 && text.isEmpty) {
      throw VmwareException(result.errorText);
    }
    return checkStatus(install, onLine: onLine);
  }

  Future<UnlockerStatus> relock(
    UnlockerInstall install, {
    void Function(String line)? onLine,
  }) async {
    final result = await runUnlocker(install.relockExe, onLine: onLine);
    if (result.exitCode != 0 && result.output.trim().isEmpty) {
      throw VmwareException(result.errorText);
    }
    return checkStatus(install, onLine: onLine);
  }

  /// 运行 Unlocker 工具（自动设置 `UNLOCK_QUIET=1` 避免等待回车）。
  Future<VmwareProcessResult> runUnlocker(
    String executable, {
    void Function(String line)? onLine,
    Duration timeout = const Duration(minutes: 15),
  }) async {
    if (!await File(executable).exists()) {
      throw const VmwareException('Unlocker 工具不存在，请重新下载');
    }
    return _runProcess(
      executable,
      const [],
      timeout: timeout,
      onLine: onLine,
      environment: const {'UNLOCK_QUIET': '1'},
    );
  }

  // --- 虚拟机列表 ---------------------------------------------------------

  /// 扫描受管目录与手动导入的 .vmx，合并 `vmrun list` 的运行状态。
  Future<List<VmwareVmInfo>> listVms({VmwareInstall? install}) async {
    final info = install ?? await detectInstall();
    final paths = <String>{};
    final dir = Directory(_vms);
    if (await dir.exists()) {
      await for (final entity in dir.list(recursive: true)) {
        if (entity is File && entity.path.toLowerCase().endsWith('.vmx')) {
          paths.add(p.normalize(entity.path));
        }
      }
    }
    for (final path in await _importedPaths()) {
      if (await File(path).exists()) paths.add(p.normalize(path));
    }

    final running =
        info == null || paths.isEmpty ? <String>{} : await _runningVmPaths(info);
    final result = <VmwareVmInfo>[];
    for (final path in paths) {
      try {
        final vm = await readVm(path, running: running);
        if (vm != null) result.add(vm);
      } catch (error) {
        Log('读取虚拟机配置失败 $path: $error');
      }
    }
    result.sort((a, b) {
      if (a.isRunning != b.isRunning) return a.isRunning ? -1 : 1;
      return a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });
    return result;
  }

  Future<VmwareVmInfo?> readVm(String vmxPath, {Set<String>? running}) async {
    final file = File(vmxPath);
    if (!await file.exists()) return null;
    final text = await file.readAsString();
    final keys = parseVmx(text);
    final runningSet = running ?? <String>{};
    final normalized = p.normalize(vmxPath).toLowerCase();
    final dir = p.dirname(vmxPath);
    final base = p.basenameWithoutExtension(vmxPath);
    var state = runningSet.contains(normalized) ? 'running' : 'stopped';
    if (state != 'running' &&
        await File(p.join(dir, '$base.vmss')).exists()) {
      state = 'suspended';
    }

    final diskFile = _firstNonEmpty([
      keys['sata0:0.fileName'],
      keys['scsi0:0.fileName'],
      keys['nvme0:0.fileName'],
      keys['ide0:0.fileName'],
    ]);
    final installer = _firstNonEmpty([
      keys['sata0:1.fileName'],
      keys['scsi0:1.fileName'],
      keys['ide1:0.fileName'],
    ]);
    final installerIsCdrom =
        (keys['sata0:1.deviceType'] ??
                    keys['scsi0:1.deviceType'] ??
                    keys['ide1:0.deviceType'] ??
                    '')
                .toLowerCase()
                .contains('cdrom') ||
            installer.toLowerCase().endsWith('.iso');
    final tools = _firstNonEmpty([
      keys['sata0:2.fileName'],
      keys['sata0:3.fileName'],
      keys['ide1:1.fileName'],
    ]);

    final diskPath = diskFile.isEmpty
        ? ''
        : (p.isAbsolute(diskFile) ? diskFile : p.join(dir, diskFile));
    final diskSizeGb = diskPath.isEmpty ? 0.0 : await _diskSizeGb(diskPath);

    DateTime? modified;
    try {
      modified = (await file.stat()).modified;
    } catch (_) {}

    return VmwareVmInfo(
      name: _firstNonEmpty([keys['displayName'], base]),
      vmxPath: vmxPath,
      directory: dir,
      state: state,
      guestOs: _firstNonEmpty([keys['guestOS'], 'darwin20-64']),
      model: _firstNonEmpty([keys['hw.model'], '']),
      boardId: _firstNonEmpty([keys['board-id'], '']),
      cpus: int.tryParse(keys['numvcpus'] ?? '') ?? 2,
      coresPerSocket: int.tryParse(keys['cpuid.coresPerSocket'] ?? '') ?? 0,
      memoryMb: int.tryParse(keys['memsize'] ?? '') ?? 0,
      diskFile: diskPath,
      diskSizeGb: diskSizeGb,
      networkType: _firstNonEmpty([
        keys['ethernet0.connectionType'],
        keys['ethernet0.present'] == 'TRUE' ? 'nat' : '',
      ]),
      hasSound: (keys['sound.present'] ?? '').toUpperCase() == 'TRUE',
      hasUsb: (keys['usb_xhci.present'] ?? 'TRUE').toUpperCase() == 'TRUE',
      syncTime: (keys['tools.syncTime'] ?? 'TRUE').toUpperCase() == 'TRUE',
      installerFile: installer,
      installerIsCdrom: installerIsCdrom,
      toolsFile: tools,
      hardwareVersion: _firstNonEmpty([keys['virtualHW.version'], '']),
      modified: modified,
    );
  }

  // --- 创建与设置 ---------------------------------------------------------

  /// 创建 macOS 虚拟机：生成磁盘、写入 VMX、可选转换恢复镜像。
  Future<VmwareVmInfo> createVm({
    required VmwareInstall install,
    required String name,
    required String guestOs,
    required String model,
    required String boardId,
    required int cpus,
    required int coresPerSocket,
    required int memoryMb,
    required int diskGb,
    String network = 'nat',
    bool sound = true,
    bool usb = true,
    bool syncTime = true,
    String? directory,
    String? installerIso,
    File? installerDmg,
    File? toolsIso,
    bool startAfterCreate = false,
    void Function(double? fraction, String stage)? onProgress,
    void Function(String line)? onLine,
  }) async {
    if (name.trim().isEmpty) throw const VmwareException('虚拟机名称不能为空');
    if (cpus < 1) throw const VmwareException('CPU 核心数至少为 1');
    if (memoryMb < 2048) throw const VmwareException('内存至少需要 2 GB');
    if (diskGb < 16) throw const VmwareException('磁盘容量至少需要 16 GB');

    final safeName = _safe(name.trim());
    final dir = directory?.trim().isNotEmpty == true
        ? Directory(directory!.trim())
        : Directory(p.join(_vms, safeName));
    if (await dir.exists()) {
      final existing = dir.listSync().where(
            (entity) => entity.path.toLowerCase().endsWith('.vmx'),
          );
      if (existing.isNotEmpty) {
        throw VmwareException('目录中已存在虚拟机：${dir.path}');
      }
    }
    await dir.create(recursive: true);
    final vmx = File(p.join(dir.path, '$safeName.vmx'));
    final disk = p.join(dir.path, '$safeName.vmdk');

    if (!await File(install.diskManagerPath).exists()) {
      throw VmwareException('未找到 vmware-vdiskmanager.exe：${install.installDir}');
    }
    if (!await File(disk).exists()) {
      onProgress?.call(null, '创建虚拟磁盘（$diskGb GB）');
      final result = await _runProcess(
        install.diskManagerPath,
        ['-c', '-s', '${diskGb}GB', '-a', 'lsilogic', '-t', '0', disk],
        timeout: const Duration(minutes: 30),
        onLine: onLine,
      );
      if (result.exitCode != 0) {
        throw VmwareException('创建虚拟磁盘失败：${result.errorText}');
      }
    }

    String installerName = '';
    var installerCdrom = false;
    if (installerDmg != null && await installerDmg.exists()) {
      onProgress?.call(0, '转换 macOS 恢复镜像');
      final descriptor = await DmgConverter.toFlatVmdk(
        dmg: installerDmg,
        descriptorPath: p.join(dir.path, 'installer.vmdk'),
        onProgress: (fraction, stage) => onProgress?.call(fraction, stage),
      );
      installerName = p.basename(descriptor.path);
    } else if (installerIso != null && installerIso.trim().isNotEmpty) {
      installerName = installerIso.trim();
      installerCdrom = true;
    }

    final keys = buildVmxKeys(
      name: name.trim(),
      guestOs: guestOs,
      model: model,
      boardId: boardId,
      cpus: cpus,
      coresPerSocket: coresPerSocket,
      memoryMb: memoryMb,
      diskFileName: p.basename(disk),
      network: network,
      sound: sound,
      usb: usb,
      syncTime: syncTime,
      amdHost: install.isAmdHost,
      installerName: installerName,
      installerCdrom: installerCdrom,
      toolsIso: toolsIso == null ? '' : toolsIso.path,
    );
    await vmx.parent.create(recursive: true);
    await _writeVmxFile(vmx, keys, replace: true);
    onProgress?.call(1, '虚拟机已创建');

    if (startAfterCreate) {
      await startVm(
        VmwareVmInfo(
          name: name.trim(),
          vmxPath: vmx.path,
          directory: dir.path,
          state: 'stopped',
          guestOs: guestOs,
          model: model,
          boardId: boardId,
          cpus: cpus,
          coresPerSocket: coresPerSocket,
          memoryMb: memoryMb,
          diskFile: disk,
          diskSizeGb: diskGb.toDouble(),
          networkType: network,
          hasSound: sound,
          hasUsb: usb,
          syncTime: syncTime,
          installerFile: installerName,
          installerIsCdrom: installerCdrom,
          toolsFile: toolsIso?.path ?? '',
          hardwareVersion: '19',
          modified: null,
        ),
        install: install,
        onLine: onLine,
      );
    }
    return (await readVm(vmx.path)) ??
        (throw const VmwareException('虚拟机配置写入后无法读取'));
  }

  /// 生成 VMX 键值（顺序稳定，便于阅读与排查）。
  static Map<String, String> buildVmxKeys({
    required String name,
    required String guestOs,
    required String model,
    required String boardId,
    required int cpus,
    required int coresPerSocket,
    required int memoryMb,
    required String diskFileName,
    required String network,
    required bool sound,
    required bool usb,
    required bool syncTime,
    required bool amdHost,
    required String installerName,
    required bool installerCdrom,
    required String toolsIso,
  }) {
    final cores = coresPerSocket > 0 ? coresPerSocket : cpus;
    final keys = <String, String>{
      '.encoding': 'UTF-8',
      'config.version': '8',
      'virtualHW.version': '19',
      'virtualHW.productCompatibility': 'hosted',
      'displayName': name,
      'guestOS': guestOs,
      'firmware': 'efi',
      'hw.model.reflectHost': 'FALSE',
      'hw.model': model,
      'board-id.reflectHost': 'FALSE',
      'board-id': boardId,
      'smbios.restrictSerialCharset': 'TRUE',
      'smc.present': 'TRUE',
      'memsize': '$memoryMb',
      'numvcpus': '$cpus',
      'cpuid.coresPerSocket': '$cores',
      'hpet0.present': 'TRUE',
      'ich7m.present': 'TRUE',
      'ehci.present': 'TRUE',
      'usb.present': 'TRUE',
      'usb_xhci.present': usb ? 'TRUE' : 'FALSE',
      'usb.vbluetooth.startConnected': usb ? 'TRUE' : 'FALSE',
      'pciBridge0.present': 'TRUE',
      'pciBridge4.present': 'TRUE',
      'pciBridge4.virtualDev': 'pcieRootPort',
      'pciBridge4.functions': '8',
      'pciBridge5.present': 'TRUE',
      'pciBridge5.virtualDev': 'pcieRootPort',
      'pciBridge5.functions': '8',
      'pciBridge6.present': 'TRUE',
      'pciBridge6.virtualDev': 'pcieRootPort',
      'pciBridge6.functions': '8',
      'pciBridge7.present': 'TRUE',
      'pciBridge7.virtualDev': 'pcieRootPort',
      'pciBridge7.functions': '8',
      'floppy0.present': 'FALSE',
      'sata0.present': 'TRUE',
      'sata0:0.present': 'TRUE',
      'sata0:0.fileName': diskFileName,
      'sata0:0.deviceType': 'disk',
      'sound.present': sound ? 'TRUE' : 'FALSE',
      'sound.virtualDev': 'hdaudio',
      'sound.autoDetect': sound ? 'TRUE' : 'FALSE',
      'sound.fileName': '-1',
      'ethernet0.present': 'TRUE',
      'ethernet0.virtualDev': 'vmxnet3',
      'ethernet0.connectionType': network,
      'ethernet0.addressType': 'generated',
      'ethernet0.linkStatePropagation.enable': 'TRUE',
      'vmci0.present': 'TRUE',
      'powerType.powerOff': 'soft',
      'powerType.powerOn': 'soft',
      'powerType.reset': 'soft',
      'powerType.suspend': 'soft',
      'tools.syncTime': syncTime ? 'TRUE' : 'FALSE',
      'tools.upgrade.policy': 'upgradeAtPowerCycle',
      'vhv.enable': 'FALSE',
      'vpmc.enable': 'FALSE',
      'vvtd.enable': 'FALSE',
      'nvram': '${_safe(name)}.nvram',
      'extendedConfigFile': '${_safe(name)}.vmxf',
    };
    if (installerName.isNotEmpty) {
      keys['sata0:1.present'] = 'TRUE';
      keys['sata0:1.fileName'] = installerName;
      keys['sata0:1.deviceType'] =
          installerCdrom ? 'cdrom-image' : 'disk';
    }
    if (toolsIso.isNotEmpty) {
      keys['sata0:2.present'] = 'TRUE';
      keys['sata0:2.fileName'] = toolsIso;
      keys['sata0:2.deviceType'] = 'cdrom-image';
    }
    if (amdHost) {
      keys.addAll(_amdCpuidKeys);
    }
    // macOS 13 起要求 AVX2；提前让 VMware 给出明确提示。
    if (guestOs.compareTo('darwin22-64') >= 0) {
      keys['featMask.vm.cpuid.AVX2'] = 'Min:1';
    }
    return keys;
  }

  /// 把 VMX 键值渲染为文本。
  static String renderVmx(Map<String, String> keys) {
    final buffer = StringBuffer();
    buffer.writeln('# Virtual machine configuration generated by QuickEFI');
    buffer.writeln('# macOS guest: unlocker patches are required');
    buffer.writeln();
    for (final entry in keys.entries) {
      final value = entry.value.replaceAll('"', '');
      buffer.writeln('${entry.key} = "$value"');
    }
    return buffer.toString();
  }

  /// 解析 VMX 文本为键值表（忽略注释与空行）。
  static Map<String, String> parseVmx(String text) {
    final map = <String, String>{};
    for (final raw in text.split(RegExp(r'\r?\n'))) {
      final line = raw.trim();
      if (line.isEmpty || line.startsWith('#') || line.startsWith('//')) {
        continue;
      }
      final index = line.indexOf('=');
      if (index <= 0) continue;
      final key = line.substring(0, index).trim();
      var value = line.substring(index + 1).trim();
      if (value.length >= 2 && value.startsWith('"') && value.endsWith('"')) {
        value = value.substring(1, value.length - 1).replaceAll('""', '"');
      }
      map[key] = value;
    }
    return map;
  }

  /// 修改虚拟机设置（只改 vmx，未提供的字段保持原样）。
  Future<void> updateVm(
    VmwareVmInfo vm, {
    int? cpus,
    int? coresPerSocket,
    int? memoryMb,
    String? network,
    bool? sound,
    bool? usb,
    String? model,
    String? boardId,
    String? guestOs,
    String? installerIso,
    bool installerIsDisk = false,
    String? toolsIso,
    bool? syncTime,
    void Function(String line)? onLine,
  }) async {
    final changes = <String, String?>{};
    if (cpus != null) changes['numvcpus'] = '$cpus';
    if (coresPerSocket != null) {
      changes['cpuid.coresPerSocket'] = '$coresPerSocket';
    }
    if (memoryMb != null) changes['memsize'] = '$memoryMb';
    if (network != null) changes['ethernet0.connectionType'] = network;
    if (sound != null) {
      changes['sound.present'] = sound ? 'TRUE' : 'FALSE';
      changes['sound.autoDetect'] = sound ? 'TRUE' : 'FALSE';
    }
    if (usb != null) {
      changes['usb_xhci.present'] = usb ? 'TRUE' : 'FALSE';
      changes['usb.vbluetooth.startConnected'] = usb ? 'TRUE' : 'FALSE';
    }
    if (syncTime != null) {
      changes['tools.syncTime'] = syncTime ? 'TRUE' : 'FALSE';
    }
    if (model != null && model.isNotEmpty) {
      changes['hw.model'] = model;
      changes['hw.model.reflectHost'] = 'FALSE';
    }
    if (boardId != null && boardId.isNotEmpty) {
      changes['board-id'] = boardId;
      changes['board-id.reflectHost'] = 'FALSE';
    }
    if (guestOs != null && guestOs.isNotEmpty) changes['guestOS'] = guestOs;
    if (installerIso != null) {
      if (installerIso.trim().isEmpty) {
        changes['sata0:1.present'] = null;
        changes['sata0:1.fileName'] = null;
        changes['sata0:1.deviceType'] = null;
      } else {
        changes['sata0:1.present'] = 'TRUE';
        changes['sata0:1.fileName'] = installerIso.trim();
        changes['sata0:1.deviceType'] =
            installerIsDisk ? 'disk' : 'cdrom-image';
      }
    }
    if (toolsIso != null) {
      if (toolsIso.trim().isEmpty) {
        changes['sata0:2.present'] = null;
        changes['sata0:2.fileName'] = null;
        changes['sata0:2.deviceType'] = null;
      } else {
        changes['sata0:2.present'] = 'TRUE';
        changes['sata0:2.fileName'] = toolsIso.trim();
        changes['sata0:2.deviceType'] = 'cdrom-image';
      }
    }
    if (changes.isEmpty) return;
    await _writeVmxFile(File(vm.vmxPath), changes, replace: false);
    onLine?.call('已更新 ${vm.name} 的配置');
  }

  /// 挂载安装镜像：DMG 先转换为 flat VMDK，ISO 直接作为虚拟光驱。
  Future<void> attachInstallerImage(
    VmwareVmInfo vm,
    String imagePath, {
    void Function(double fraction, String stage)? onProgress,
    void Function(String line)? onLine,
  }) async {
    final file = File(imagePath);
    if (!await file.exists()) {
      throw VmwareException('安装镜像不存在：$imagePath');
    }
    if (imagePath.toLowerCase().endsWith('.dmg')) {
      final descriptor = await DmgConverter.toFlatVmdk(
        dmg: file,
        descriptorPath: p.join(vm.directory, 'installer.vmdk'),
        onProgress: onProgress,
      );
      await updateVm(
        vm,
        installerIso: p.basename(descriptor.path),
        installerIsDisk: true,
        onLine: onLine,
      );
    } else {
      await updateVm(vm, installerIso: imagePath, onLine: onLine);
    }
  }

  /// 写入 VMX：[replace] 为 true 时整体重写，否则只更新/追加指定键。
  static Future<void> _writeVmxFile(
    File file,
    Map<String, String?> changes, {
    required bool replace,
  }) async {
    if (replace) {
      final keys = <String, String>{};
      for (final entry in changes.entries) {
        if (entry.value != null) keys[entry.key] = entry.value!;
      }
      await file.writeAsString(renderVmx(keys), flush: true);
      return;
    }
    final text = await file.readAsString();
    final remaining = Map<String, String?>.of(changes);
    final output = <String>[];
    for (final raw in text.split(RegExp(r'\r?\n'))) {
      final line = raw.trimRight();
      final index = line.indexOf('=');
      if (index > 0 && !line.trimLeft().startsWith('#')) {
        final key = line.substring(0, index).trim();
        if (remaining.containsKey(key)) {
          final value = remaining.remove(key);
          if (value != null) {
            output.add('$key = "${value.replaceAll('"', '')}"');
          }
          continue;
        }
      }
      output.add(line);
    }
    for (final entry in remaining.entries) {
      if (entry.value == null) continue;
      output.add('${entry.key} = "${entry.value!.replaceAll('"', '')}"');
    }
    await file.writeAsString('${output.join('\n')}\n', flush: true);
  }

  // --- 电源与快照 ---------------------------------------------------------

  Future<void> startVm(
    VmwareVmInfo vm, {
    VmwareInstall? install,
    bool gui = true,
    void Function(String line)? onLine,
  }) async {
    final info = install ?? await detectInstall();
    if (info == null) throw const VmwareException('未检测到 VMware Workstation/Player');
    final result = await _vmrun(
      info,
      ['start', vm.vmxPath, gui ? 'gui' : 'nogui'],
      timeout: const Duration(minutes: 3),
      onLine: onLine,
    );
    if (result.exitCode != 0) {
      throw VmwareException(_vmrunError(result, '启动虚拟机失败'));
    }
  }

  Future<void> stopVm(
    VmwareVmInfo vm, {
    VmwareInstall? install,
    bool force = false,
    void Function(String line)? onLine,
  }) async {
    final info = install ?? await detectInstall();
    if (info == null) throw const VmwareException('未检测到 VMware Workstation/Player');
    final mode = force ? 'hard' : 'soft';
    final result = await _vmrun(
      info,
      ['stop', vm.vmxPath, mode],
      timeout: const Duration(minutes: 6),
      onLine: onLine,
    );
    if (result.exitCode != 0) {
      throw VmwareException(_vmrunError(result, '关闭虚拟机失败'));
    }
  }

  Future<void> resetVm(
    VmwareVmInfo vm, {
    VmwareInstall? install,
    void Function(String line)? onLine,
  }) async {
    final info = install ?? await detectInstall();
    if (info == null) throw const VmwareException('未检测到 VMware Workstation/Player');
    final result = await _vmrun(
      info,
      ['reset', vm.vmxPath, 'soft'],
      timeout: const Duration(minutes: 3),
      onLine: onLine,
    );
    if (result.exitCode != 0) {
      throw VmwareException(_vmrunError(result, '重启虚拟机失败'));
    }
  }

  Future<void> suspendVm(
    VmwareVmInfo vm, {
    VmwareInstall? install,
    void Function(String line)? onLine,
  }) async {
    final info = install ?? await detectInstall();
    if (info == null) throw const VmwareException('未检测到 VMware Workstation/Player');
    final result = await _vmrun(
      info,
      ['suspend', vm.vmxPath, 'soft'],
      timeout: const Duration(minutes: 6),
      onLine: onLine,
    );
    if (result.exitCode != 0) {
      throw VmwareException(_vmrunError(result, '挂起虚拟机失败'));
    }
  }

  Future<void> pauseVm(VmwareVmInfo vm, {VmwareInstall? install}) async {
    final info = install ?? await detectInstall();
    if (info == null) throw const VmwareException('未检测到 VMware Workstation/Player');
    final result = await _vmrun(info, ['pause', vm.vmxPath]);
    if (result.exitCode != 0) {
      throw VmwareException(_vmrunError(result, '暂停虚拟机失败'));
    }
  }

  Future<void> unpauseVm(VmwareVmInfo vm, {VmwareInstall? install}) async {
    final info = install ?? await detectInstall();
    if (info == null) throw const VmwareException('未检测到 VMware Workstation/Player');
    final result = await _vmrun(info, ['unpause', vm.vmxPath]);
    if (result.exitCode != 0) {
      throw VmwareException(_vmrunError(result, '继续运行失败'));
    }
  }

  /// 删除虚拟机；[deleteFiles] 为 true 时连同目录一起删除。
  Future<void> deleteVm(
    VmwareVmInfo vm, {
    VmwareInstall? install,
    bool deleteFiles = true,
    void Function(String line)? onLine,
  }) async {
    final info = install ?? await detectInstall();
    if (info != null) {
      final result = await _vmrun(
        info,
        ['deleteVM', vm.vmxPath],
        timeout: const Duration(minutes: 10),
        onLine: onLine,
      );
      if (result.exitCode != 0) {
        final text = result.output.toLowerCase();
        // 已停止或文件缺失时直接删除目录即可。
        if (!text.contains('not running') && !text.contains('cannot find')) {
          throw VmwareException(_vmrunError(result, '删除虚拟机失败'));
        }
      }
    }
    if (deleteFiles) {
      // 只删除受管目录下的虚拟机目录；手动导入的虚拟机保留原位置的文件。
      final managed = p.normalize(_vms).toLowerCase();
      final dir = p.normalize(vm.directory).toLowerCase();
      if (dir == managed || dir.startsWith('$managed${p.separator}')) {
        final folder = Directory(vm.directory);
        if (await folder.exists()) await folder.delete(recursive: true);
      }
    }
    final imported = await _importedPaths();
    final remained = imported
        .where((item) => !p.equals(item, vm.vmxPath))
        .toList(growable: false);
    if (remained.length != imported.length) {
      await _writeImportedPaths(remained);
    }
  }

  Future<List<VmwareSnapshot>> snapshots(
    VmwareVmInfo vm, {
    VmwareInstall? install,
  }) async {
    final info = install ?? await detectInstall();
    if (info == null) return const [];
    final result = await _vmrun(info, ['listSnapshots', vm.vmxPath]);
    if (result.exitCode != 0) return const [];
    final snapshots = <VmwareSnapshot>[];
    var started = false;
    for (final line in result.lines) {
      if (!started) {
        if (line.toLowerCase().startsWith('total snapshots')) started = true;
        continue;
      }
      snapshots.add(VmwareSnapshot(name: line.trim()));
    }
    return snapshots;
  }

  Future<void> createSnapshot(
    VmwareVmInfo vm,
    String name, {
    VmwareInstall? install,
  }) async {
    final info = install ?? await detectInstall();
    if (info == null) throw const VmwareException('未检测到 VMware Workstation/Player');
    final result = await _vmrun(
      info,
      ['snapshot', vm.vmxPath, name],
      timeout: const Duration(minutes: 5),
    );
    if (result.exitCode != 0) {
      throw VmwareException(_vmrunError(result, '创建快照失败'));
    }
  }

  Future<void> revertSnapshot(
    VmwareVmInfo vm,
    String name, {
    VmwareInstall? install,
  }) async {
    final info = install ?? await detectInstall();
    if (info == null) throw const VmwareException('未检测到 VMware Workstation/Player');
    final result = await _vmrun(
      info,
      ['revertToSnapshot', vm.vmxPath, name],
      timeout: const Duration(minutes: 10),
    );
    if (result.exitCode != 0) {
      throw VmwareException(_vmrunError(result, '恢复快照失败'));
    }
  }

  Future<void> deleteSnapshot(
    VmwareVmInfo vm,
    String name, {
    VmwareInstall? install,
  }) async {
    final info = install ?? await detectInstall();
    if (info == null) throw const VmwareException('未检测到 VMware Workstation/Player');
    final result = await _vmrun(
      info,
      ['deleteSnapshot', vm.vmxPath, name],
      timeout: const Duration(minutes: 10),
    );
    if (result.exitCode != 0) {
      throw VmwareException(_vmrunError(result, '删除快照失败'));
    }
  }

  /// 抓取虚拟机画面（PNG）。
  Future<Uint8List?> captureScreen(
    VmwareVmInfo vm, {
    VmwareInstall? install,
    required String targetPath,
  }) async {
    final info = install ?? await detectInstall();
    if (info == null) return null;
    if (!vm.isRunning) return null;
    final file = File(targetPath);
    await file.parent.create(recursive: true);
    final result = await _vmrun(
      info,
      ['captureScreen', vm.vmxPath, file.path],
      timeout: const Duration(seconds: 60),
    );
    if (result.exitCode != 0 || !await file.exists()) return null;
    try {
      return await file.readAsBytes();
    } catch (_) {
      return null;
    }
  }

  /// 打开 VMware 窗口（GUI 启动已在运行时只是聚焦窗口）。
  Future<void> openConsole(
    VmwareVmInfo vm, {
    VmwareInstall? install,
  }) async {
    final info = install ?? await detectInstall();
    if (info == null) throw const VmwareException('未检测到 VMware Workstation/Player');
    final ui = File(info.uiPath);
    if (!await ui.exists()) {
      throw VmwareException('未找到 ${p.basename(info.uiPath)}');
    }
    await Process.start(ui.path, [vm.vmxPath], mode: ProcessStartMode.detached);
  }

  Future<void> openFolder(VmwareVmInfo vm) async {
    if (vm.directory.trim().isEmpty) return;
    final dir = Directory(vm.directory);
    if (!await dir.exists()) return;
    await Process.start('explorer.exe', [dir.path], mode: ProcessStartMode.detached);
  }

  /// 扩容虚拟磁盘（需要虚拟机关闭）。
  Future<void> resizeDisk(
    VmwareVmInfo vm,
    int sizeGb, {
    VmwareInstall? install,
    void Function(String line)? onLine,
  }) async {
    final info = install ?? await detectInstall();
    if (info == null) throw const VmwareException('未检测到 VMware Workstation/Player');
    if (vm.diskFile.isEmpty) throw const VmwareException('没有找到虚拟磁盘文件');
    if (vm.isRunning) throw const VmwareException('请先关闭虚拟机再扩容磁盘');
    final result = await _runProcess(
      info.diskManagerPath,
      ['-x', '${sizeGb}GB', vm.diskFile],
      timeout: const Duration(minutes: 30),
      onLine: onLine,
    );
    if (result.exitCode != 0) {
      throw VmwareException('扩容磁盘失败：${result.errorText}');
    }
  }

  /// 压缩虚拟磁盘，回收未使用空间。
  Future<void> compactDisk(
    VmwareVmInfo vm, {
    VmwareInstall? install,
    void Function(String line)? onLine,
  }) async {
    final info = install ?? await detectInstall();
    if (info == null) throw const VmwareException('未检测到 VMware Workstation/Player');
    if (vm.diskFile.isEmpty) throw const VmwareException('没有找到虚拟磁盘文件');
    if (vm.isRunning) throw const VmwareException('请先关闭虚拟机再压缩磁盘');
    final result = await _runProcess(
      info.diskManagerPath,
      ['-k', vm.diskFile],
      timeout: const Duration(minutes: 60),
      onLine: onLine,
    );
    if (result.exitCode != 0) {
      throw VmwareException('压缩磁盘失败：${result.errorText}');
    }
  }

  // --- 导入 ---------------------------------------------------------------

  /// 已缓存的安装镜像（BaseSystem.dmg / ISO）。
  Future<List<File>> cachedImages() async {
    final dir = Directory(_media);
    if (!await dir.exists()) return const [];
    final files = <File>[];
    await for (final entity in dir.list(recursive: true)) {
      if (entity is! File) continue;
      final lower = entity.path.toLowerCase();
      if (lower.endsWith('.dmg') || lower.endsWith('.iso')) files.add(entity);
    }
    files.sort((a, b) => p.basename(a.path).compareTo(p.basename(b.path)));
    return files;
  }

  /// 把本地镜像复制到 VMware 媒体目录。
  Future<File> importImage(File source) async {
    if (!await source.exists()) {
      throw VmwareException('镜像不存在：${source.path}');
    }
    final dir = Directory(_media);
    await dir.create(recursive: true);
    final target = File(p.join(dir.path, p.basename(source.path)));
    if (!await target.exists() || await target.length() != await source.length()) {
      await source.copy(target.path);
    }
    return target;
  }

  /// 下载 macOS 恢复镜像并把 BaseSystem.dmg 归档为 VMware 安装镜像。
  Future<File> downloadRecoveryDmg(
    MacRecoveryEntry entry, {
    void Function(String stage)? onStage,
  }) async {
    final source = await MacRecoveryService.download(entry, onStage: onStage);
    final dmg = File(p.join(source.path, 'BaseSystem.dmg'));
    if (!await dmg.exists()) {
      throw const VmwareException('恢复镜像中没有 BaseSystem.dmg');
    }
    final dir = Directory(_media);
    await dir.create(recursive: true);
    final label = _safe('${entry.label}_${entry.boardId}');
    final target = File(p.join(dir.path, '$label.dmg'));
    onStage?.call('复制 BaseSystem.dmg');
    await dmg.copy(target.path);
    try {
      await source.delete(recursive: true);
    } catch (_) {
      // 缓存目录清理失败不影响使用。
    }
    return target;
  }

  /// 记录一个已有的 .vmx，让它出现在虚拟机列表中。
  Future<void> importVmx(String vmxPath) async {
    final file = File(vmxPath);
    if (!await file.exists()) {
      throw VmwareException('找不到虚拟机配置：$vmxPath');
    }
    if (!vmxPath.toLowerCase().endsWith('.vmx')) {
      throw const VmwareException('请选择 .vmx 配置文件');
    }
    final paths = await _importedPaths();
    final normalized = p.normalize(vmxPath);
    if (!paths.any((item) => p.equals(item, normalized))) {
      paths.add(normalized);
      await _writeImportedPaths(paths);
    }
  }

  Future<List<String>> _importedPaths() async {
    try {
      if (!await _importedFile.exists()) return [];
      final decoded = jsonDecode(await _importedFile.readAsString());
      if (decoded is Map && decoded['vmx'] is List) {
        return (decoded['vmx'] as List)
            .map((item) => item.toString())
            .where((item) => item.trim().isNotEmpty)
            .toList();
      }
    } catch (error) {
      Log('读取导入列表失败: $error');
    }
    return [];
  }

  Future<void> _writeImportedPaths(List<String> paths) async {
    await _importedFile.parent.create(recursive: true);
    await _importedFile.writeAsString(
      jsonEncode({'vmx': paths}),
      flush: true,
    );
  }

  // --- 命令执行 -----------------------------------------------------------

  Future<Set<String>> _runningVmPaths(VmwareInstall install) async {
    final result = await _vmrun(
      install,
      ['list'],
      timeout: const Duration(seconds: 40),
    );
    if (result.exitCode != 0) return {};
    final paths = <String>{};
    for (final line in result.lines) {
      final value = line.trim();
      if (value.toLowerCase().startsWith('total running')) continue;
      if (!value.toLowerCase().endsWith('.vmx')) continue;
      paths.add(p.normalize(value).toLowerCase());
    }
    return paths;
  }

  Future<VmwareProcessResult> _vmrun(
    VmwareInstall install,
    List<String> args, {
    Duration timeout = const Duration(seconds: 60),
    void Function(String line)? onLine,
  }) {
    return _runProcess(
      install.vmrunPath,
      ['-T', 'ws', ...args],
      timeout: timeout,
      onLine: onLine,
    );
  }

  static String _vmrunError(VmwareProcessResult result, String fallback) {
    final text = result.errorText;
    return text.isEmpty ? fallback : '$fallback：$text';
  }

  Future<VmwareProcessResult> _runProcess(
    String executable,
    List<String> args, {
    Duration timeout = const Duration(minutes: 5),
    void Function(String line)? onLine,
    Map<String, String>? environment,
  }) async {
    if (!await File(executable).exists()) {
      throw VmwareException('找不到可执行文件：$executable');
    }
    final process = await Process.start(
      executable,
      args,
      runInShell: false,
      environment: environment,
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
      throw const VmwareException('VMware 命令执行超时');
    }
    try {
      await Future.wait([stdoutDone, stderrDone])
          .timeout(const Duration(seconds: 5));
    } catch (_) {}

    return VmwareProcessResult(
      exitCode: exitCode,
      stdout: stdout.toString(),
      stderr: stderr.toString(),
    );
  }

  static Stream<String> _decodeLines(Stream<List<int>> stream) async* {
    final decoder = const Utf8Decoder(allowMalformed: true);
    var buffer = '';
    await for (final chunk in stream.transform(decoder)) {
      buffer += chunk;
      final parts = buffer.split(RegExp(r'[\r\n]'));
      buffer = parts.removeLast();
      for (final part in parts) {
        if (part.trim().isNotEmpty) yield part.trimRight();
      }
    }
    if (buffer.trim().isNotEmpty) yield buffer.trimRight();
  }

  /// 读取 VMware 安装信息（PowerShell 写 JSON，避免编码与引号问题）。
  Future<Map<String, dynamic>?> _runPowerShell(String script) async {
    final temp = Directory(p.join(root, 'tmp'));
    await temp.create(recursive: true);
    final stamp = DateTime.now().microsecondsSinceEpoch;
    final scriptFile = File(p.join(temp.path, 'vmw_$stamp.ps1'));
    final resultFile = File(p.join(temp.path, 'vmw_$stamp.json'));
    await scriptFile.writeAsBytes([
      0xEF,
      0xBB,
      0xBF,
      ...utf8.encode(script),
    ], flush: true);
    try {
      final result = await Process.run(
        'powershell.exe',
        [
          '-NoProfile',
          '-NonInteractive',
          '-ExecutionPolicy',
          'Bypass',
          '-File',
          scriptFile.path,
          '-ResultPath',
          resultFile.path,
        ],
        stdoutEncoding: utf8,
        stderrEncoding: utf8,
      ).timeout(const Duration(seconds: 90));
      if (await resultFile.exists()) {
        final text = await resultFile.readAsString();
        final decoded = jsonDecode(text);
        if (decoded is Map) return decoded.cast<String, dynamic>();
      }
      if (result.exitCode != 0) {
        Log('VMware 检测脚本失败: ${result.stderr}');
      }
      return null;
    } finally {
      try {
        await scriptFile.delete();
        await resultFile.delete();
      } catch (_) {}
    }
  }

  /// 读取 vmdk 描述文件中的容量（sectors * 512）。
  Future<double> _diskSizeGb(String vmdkPath) async {
    final file = File(vmdkPath);
    if (!await file.exists()) return 0;
    try {
      final length = await file.length();
      String text = '';
      if (length <= 65536) {
        text = await file.readAsString();
      } else {
        final raf = await file.open();
        try {
          await raf.setPosition(length - 8192);
          final tail = await raf.read(8192);
          text = latin1.decode(tail, allowInvalid: true);
          if (!text.contains('createType')) {
            await raf.setPosition(0);
            text = latin1.decode(await raf.read(8192), allowInvalid: true);
          }
        } finally {
          await raf.close();
        }
      }
      final match = RegExp(r'RW\s+(\d+)\s+(SPARSE|FLAT|ZERO)').firstMatch(text);
      if (match == null) return 0;
      final sectors = int.tryParse(match.group(1) ?? '') ?? 0;
      return sectors * 512 / (1024 * 1024 * 1024);
    } catch (error) {
      Log('读取磁盘容量失败 $vmdkPath: $error');
      return 0;
    }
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

  static String _firstNonEmpty(List<String?> values) {
    for (final value in values) {
      if (value != null && value.trim().isNotEmpty) return value.trim();
    }
    return '';
  }

  static String _safe(String value) {
    final cleaned = value.replaceAll(RegExp(r'[^0-9A-Za-z._-]+'), '_');
    return cleaned.isEmpty ? 'macos' : cleaned;
  }
}

class VmwareProcessResult {
  const VmwareProcessResult({
    required this.exitCode,
    required this.stdout,
    required this.stderr,
  });

  final int exitCode;
  final String stdout;
  final String stderr;

  String get output =>
      stdout.trim().isNotEmpty ? stdout.trim() : stderr.trim();

  List<String> get lines => output
      .split(RegExp(r'[\r\n]'))
      .map((line) => line.trim())
      .where((line) => line.isNotEmpty)
      .toList();

  String get errorText {
    final text = stderr.trim().isNotEmpty ? stderr.trim() : stdout.trim();
    final lines = text
        .split(RegExp(r'[\r\n]'))
        .map((line) => line.trim())
        .where((line) => line.isNotEmpty)
        .toList();
    if (lines.isEmpty) return '命令执行失败（退出码 $exitCode）';
    return lines.last;
  }
}

/// AMD 主机需要的 CPUID 伪装（来自 Unlocker 的 macOS 模板）。
const Map<String, String> _amdCpuidKeys = {
  'cpuid.0.0.ebx': '0111:0101:0110:1110:0110:0101:0100:0111',
  'cpuid.0.0.ecx': '0110:1100:0110:0101:0111:0100:0110:1110',
  'cpuid.0.0.edx': '0100:1001:0110:0101:0110:1110:0110:1001',
  'featMask.vm.cpuid.FAMILY': 'Val:0x6',
  'featMask.vm.cpuid.MODEL': 'Val:0x9e',
  'featMask.vm.cpuid.STEPPING': 'Val:0x0a',
  'cpuid.brandstring': 'Intel(R) Core(TM) i7-8850H CPU @ 2.60GHz',
};

const String _detectScript = r'''
param(
  [Parameter(Mandatory=$false)][string]$ResultPath
)
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
function Save-Result($obj) {
  if ($ResultPath) {
    $json = $obj | ConvertTo-Json -Depth 8 -Compress
    $utf8 = New-Object System.Text.UTF8Encoding($false)
    [IO.File]::WriteAllText($ResultPath, $json, $utf8)
  }
}
try {
  $found = $null
  $keys = @(
    @{ Path = 'HKLM:\SOFTWARE\VMware, Inc.\VMware Workstation'; Name = 'Workstation' },
    @{ Path = 'HKLM:\SOFTWARE\VMware, Inc.\VMware Player'; Name = 'Player' },
    @{ Path = 'HKLM:\SOFTWARE\WOW6432Node\VMware, Inc.\VMware Workstation'; Name = 'Workstation' },
    @{ Path = 'HKLM:\SOFTWARE\WOW6432Node\VMware, Inc.\VMware Player'; Name = 'Player' }
  )
  foreach ($item in $keys) {
    if (-not (Test-Path -LiteralPath $item.Path)) { continue }
    $props = Get-ItemProperty -LiteralPath $item.Path -ErrorAction SilentlyContinue
    if ($props -and $props.InstallPath) {
      $build = ''
      if ($props.BuildNumber) { $build = "$($props.BuildNumber)" }
      $found = [pscustomobject]@{
        product = $item.Name
        path = "$($props.InstallPath)"
        version = "$($props.ProductVersion)"
        build = $build
      }
      break
    }
  }
  if (-not $found) {
    $candidates = @()
    if ($env:ProgramFiles) { $candidates += (Join-Path $env:ProgramFiles 'VMware\VMware Workstation') }
    if (${env:ProgramFiles(x86)}) { $candidates += (Join-Path ${env:ProgramFiles(x86)} 'VMware\VMware Workstation') }
    foreach ($dir in $candidates) {
      if (Test-Path -LiteralPath (Join-Path $dir 'vmrun.exe')) {
        $found = [pscustomobject]@{
          product = 'Workstation'
          path = $dir
          version = ''
          build = ''
        }
        break
      }
    }
  }
  $cpu = Get-CimInstance Win32_Processor -ErrorAction SilentlyContinue | Select-Object -First 1
  $vendor = ''
  $cpuName = ''
  if ($cpu) {
    $vendor = "$($cpu.Manufacturer)"
    $cpuName = "$($cpu.Name)"
  }
  Save-Result @{
    ok = $true
    found = ($null -ne $found)
    install = $found
    cpuVendor = $vendor
    cpuName = $cpuName
  }
} catch {
  Save-Result @{ ok = $false; error = "$($_.Exception.Message)" }
}
''';
