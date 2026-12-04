import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:oktoast/oktoast.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';
import 'package:quickefi/pages/shared/widgets/app_card.dart';
import 'package:quickefi/pages/shared/widgets/app_frame.dart';
import 'package:quickefi/pages/shared/widgets/app_tabs.dart';
import 'package:quickefi/pages/shared/widgets/app_ui.dart';
import 'package:quickefi/utils/app_design.dart';
import 'package:quickefi/utils/device_util.dart';
import 'package:quickefi/utils/file_util.dart';
import 'package:quickefi/widgets/app_drop_target.dart';
import 'package:quickefi/utils/image/image_convert_service.dart';
import 'package:quickefi/utils/image/image_download_service.dart';
import 'package:quickefi/utils/image/media_library_service.dart';
import 'package:quickefi/utils/image/image_market.dart';
import 'package:quickefi/utils/image/mac_media_service.dart';
import 'package:quickefi/utils/image/mac_os_index.dart';
import 'package:quickefi/utils/image/mac_recovery_service.dart';
import 'package:quickefi/utils/storage/partition_service.dart';
import 'package:quickefi/utils/image/image_writer_service.dart';
import 'package:quickefi/utils/image/r_drive_service.dart';
import 'package:quickefi/utils/image/usb_disk_service.dart';
import 'package:quickefi/utils/platform/elevation_service.dart';
import 'package:quickefi/utils/theme.dart';
import 'package:quickefi/utils/update/update_http.dart';

/// 镜像管理：下载安装镜像，或把镜像写入 U 盘。
class ImagesPage extends StatefulWidget {
  const ImagesPage({super.key});

  @override
  State<ImagesPage> createState() => _ImagesPageState();
}

class _ImagesPageState extends State<ImagesPage>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 3, vsync: this);

  // 下载
  MacOsIndex? _osIndex;
  bool _loadingIndex = false;
  String? _indexError;
  String _macQuery = '';
  final Map<String, String> _selectedVersions = <String, String>{};
  final Map<String, String> _selectedFormats = <String, String>{};
  final Map<String, _MacSourceType> _sourceTypes = <String, _MacSourceType>{};
  bool _showLegacy = false;
  String? _busyAction;
  double? _busyProgress;
  String _busyStage = '';
  int _busyReceived = 0;
  int _busyTotal = 0;
  double? _busySpeed;
  DateTime? _speedSampleAt;
  int _speedSampleBytes = 0;
  DownloadCancelToken? _downloadCancel;
  File? _offlinePkg;
  String _offlinePkgLabel = '';
  MacOnlineSource? _offlinePkgOnline;
  bool _offlinePkgLegacyRecovery = false;
  Directory? _offlineEfi;
  bool _creatingMedia = false;
  String _mediaStage = '';
  double? _mediaProgress;
  List<LibraryMediaEntry> _library = const [];
  bool _loadingLibrary = false;
  final Set<String> _collapsedManagedGroups = <String>{};
  String? _convertingPath;
  String _convertingStage = '';

  // 烧录
  List<UsbDisk> _disks = const [];
  UsbDisk? _disk;
  bool _loadingDisks = false;
  File? _sourceFile;
  bool _localSource = false;
  String _rdrSource = '1:1';
  bool _writing = false;
  bool _cancelRequested = false;
  double? _writeProgress;
  String _writeStage = '';
  String? _rDrivePath;
  bool _elevated = true;
  bool _dragging = false;
  Directory? _recoveryDir;
  bool _recoveryBusy = false;
  List<DiskPartition> _recoveryPartitions = const [];
  DiskPartition? _recoveryPartition;

  @override
  void initState() {
    super.initState();
    _loadIndex();
    _loadLibrary();
    if (UsbDiskService.isSupported) {
      _loadDisks();
      _checkElevated();
      RDriveService.findExecutable().then((path) {
        if (mounted) setState(() => _rDrivePath = path);
      });
    }
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  Future<void> _checkElevated() async {
    final elevated = await ImageWriterService.isElevated();
    if (mounted) setState(() => _elevated = elevated);
  }

  Future<void> _loadDisks() async {
    if (_loadingDisks) return;
    setState(() => _loadingDisks = true);
    try {
      final disks = await UsbDiskService.list();
      if (!mounted) return;
      setState(() {
        _disks = disks;
        _disk = disks.where((item) => item.id == _disk?.id).firstOrNull;
        _disk ??= disks.firstOrNull;
      });
    } finally {
      if (mounted) setState(() => _loadingDisks = false);
    }
  }

  Future<void> _loadIndex() async {
    if (_loadingIndex) return;
    final custom = context.read<AppTheme>().imageIndexUrl.trim();
    setState(() {
      _loadingIndex = true;
      _indexError = null;
    });
    try {
      final index = await MacOsIndexService.load(
        url: custom.isEmpty ? null : custom,
      );
      if (!mounted) return;
      setState(() {
        _osIndex = index;
        for (final release in index.releases) {
          _selectedVersions.putIfAbsent(
            release.id,
            () => release.defaultVersion?.id ?? '',
          );
        }
      });
    } catch (error) {
      if (mounted) setState(() => _indexError = '$error');
    } finally {
      if (mounted) setState(() => _loadingIndex = false);
    }
  }

  static List<MacOsVersion> _sortedVersions(MacOsRelease release) {
    return [...release.versions]..sort(_compareVersions);
  }

  static String _actionKey(String releaseId, String versionId, String kind) =>
      '$releaseId::$versionId::$kind';

  Future<void> _runAction(
    String key,
    Future<void> Function(DownloadCancelToken cancelToken) body,
  ) async {
    if (_busyAction != null) return;
    final cancelToken = DownloadCancelToken();
    setState(() {
      _downloadCancel = cancelToken;
      _busyAction = key;
      _busyProgress = null;
      _busyStage = '';
      _busyReceived = 0;
      _busyTotal = 0;
      _busySpeed = null;
      _speedSampleAt = null;
      _speedSampleBytes = 0;
    });
    try {
      await body(cancelToken);
    } on DownloadCancelledException {
      if (mounted) showToast('已取消下载');
    } catch (error) {
      if (mounted) showToast('操作失败：$error');
    } finally {
      if (mounted) {
        setState(() {
          _downloadCancel = null;
          _busyAction = null;
          _busyProgress = null;
          _busyStage = '';
          _busyReceived = 0;
          _busyTotal = 0;
          _busySpeed = null;
          _speedSampleAt = null;
          _speedSampleBytes = 0;
        });
      }
      await _loadLibrary();
    }
  }

  void _cancelDownload() {
    final token = _downloadCancel;
    if (token == null || token.isCancelled) return;
    token.cancel();
    if (mounted) setState(() => _busyStage = '正在取消…');
  }

  /// 下载进度：百分比、已下载/总量与实时速度。
  void _reportDownloadProgress(int received, int total, {String? stage}) {
    if (!mounted) return;
    if (stage == null && received == _busyReceived && total == _busyTotal) {
      return;
    }
    final now = DateTime.now();
    var speed = _busySpeed;
    final sampleAt = _speedSampleAt;
    if (sampleAt == null) {
      _speedSampleAt = now;
      _speedSampleBytes = received;
    } else {
      final elapsed = now.difference(sampleAt).inMilliseconds;
      if (elapsed >= 400) {
        final delta = received - _speedSampleBytes;
        if (delta > 0) speed = delta * 1000 / elapsed;
        _speedSampleAt = now;
        _speedSampleBytes = received;
      }
    }
    setState(() {
      _busyReceived = received;
      _busyTotal = total;
      _busySpeed = speed;
      _busyProgress =
          total > 0 ? (received / total).clamp(0.0, 1.0).toDouble() : null;
      if (stage != null && !(_downloadCancel?.isCancelled ?? false)) {
        _busyStage = stage;
      }
    });
  }

  String get _busyDetail {
    final parts = <String>[];
    if (_busyStage.isNotEmpty) parts.add(_busyStage);
    if (_busyReceived > 0) {
      parts.add(
        _busyTotal > 0
            ? '${_formatBytes(_busyReceived)} / ${_formatBytes(_busyTotal)}'
            : _formatBytes(_busyReceived),
      );
    }
    final speed = _busySpeed;
    if (speed != null && speed > 0) {
      parts.add('${_formatBytes(speed.round())}/s');
    }
    return parts.isEmpty ? '处理中…' : parts.join(' · ');
  }

  Future<void> _downloadOnline(
      MacOsRelease release, MacOsVersion version) async {
    final online = release.online;
    if (online == null) return;
    final key = _actionKey(release.id, version.id, 'online');
    await _runAction(key, (cancelToken) async {
      final label = '${release.name} ${version.version}';
      final directory = await MacMediaService.downloadRecoveryBoot(
        source: online,
        label: label,
        onStage: (stage) {
          if (mounted && _busyAction == key) setState(() => _busyStage = stage);
        },
        onProgress: (received, total) {
          if (mounted && _busyAction == key) {
            _reportDownloadProgress(received, total);
          }
        },
        cancelToken: cancelToken,
      );
      if (!mounted) return;
      setState(() {
        _recoveryDir = directory;
        _sourceFile = null;
        _localSource = false;
      });
      await _loadRecoveryPartitions();
      if (!mounted) return;
      showToast('恢复镜像已就绪，请选择分区写入');
      _tabs.animateTo(2);
    });
  }

  Future<void> _downloadOffline(
    MacOsRelease release,
    MacOsVersion version, {
    bool force = false,
  }) async {
    final offline = version.offline;
    if (offline == null) return;
    final key = _actionKey(release.id, version.id, 'offline');
    await _runAction(key, (cancelToken) async {
      final label = '${release.name} ${version.version}';
      if (mounted && _busyAction == key) {
        setState(() => _busyStage = '正在准备离线安装包…');
      }
      final file = await MacMediaService.downloadOffline(
        offline,
        label: label,
        force: force,
        onProgress: (fraction, received, total) {
          if (!mounted || _busyAction != key) return;
          _reportDownloadProgress(
            received,
            total,
            stage: '正在下载离线安装包',
          );
        },
        cancelToken: cancelToken,
      );
      if (!mounted) return;
      if (offline.kind == MacInstallKind.pkg) {
        setState(() {
          _offlinePkg = file;
          _offlinePkgLabel = label;
          _offlinePkgOnline = release.online;
          _offlinePkgLegacyRecovery = release.legacyRecovery;
          _sourceFile = null;
        });
        showToast('离线安装包已下载，请在「镜像烧录」制作双分区安装盘');
        _tabs.animateTo(2);
      } else {
        showToast('安装映像已下载');
        _useForFlash(file);
      }
    });
  }

  Future<void> _downloadRdr(
    MacOsRelease release,
    MacOsVersion version, {
    bool force = false,
  }) async {
    final recovery = version.recovery;
    if (recovery == null || recovery.parts.isEmpty) return;
    final key = _actionKey(release.id, version.id, 'recovery');
    await _runAction(key, (cancelToken) async {
      final label = '${release.name} ${version.version}';
      final file = await MacMediaService.downloadRecovery(
        recovery,
        label: label,
        force: force,
        onStage: (stage) {
          if (mounted && _busyAction == key) setState(() => _busyStage = stage);
        },
        onProgress: (fraction, received, total) {
          if (mounted && _busyAction == key) {
            _reportDownloadProgress(received, total);
          }
        },
        cancelToken: cancelToken,
      );
      if (!mounted) return;
      showToast('恢复版已解压，请选择 U 盘后用 R-Drive 还原');
      _useForFlash(file);
    });
  }

  Future<void> _pickOfflineEfi() async {
    final path = await FilePicker.platform.getDirectoryPath(
      dialogTitle: '选择 OpenCore EFI 目录',
    );
    if (path == null || path.isEmpty) return;
    setState(() => _offlineEfi = Directory(path));
  }

  Future<void> _createOfflineMedia() async {
    if (_creatingMedia) return;
    final disk = _disk;
    final pkg = _offlinePkg;
    if (disk == null) {
      showToast('请先插入并选择 U 盘');
      return;
    }
    if (pkg == null) {
      showToast('请先下载离线安装包');
      return;
    }
    if (_offlineEfi == null) {
      showToast('请先选择用于引导的 EFI 目录');
      return;
    }
    if (!await ElevationService.ensureElevated()) return;
    if (!mounted) return;
    final confirmed = await _confirmEraseDisk(disk);
    if (confirmed != true || !mounted) return;

    setState(() {
      _creatingMedia = true;
      _mediaStage = '准备中…';
      _mediaProgress = null;
    });
    try {
      var boot = _recoveryDir;
      if (_offlinePkgLegacyRecovery) {
        final legacy = _legacyRecoverySource();
        if (legacy != null) {
          setState(() => _mediaStage = '正在下载 Monterey 引导 Recovery…');
          boot = await MacMediaService.downloadRecoveryBoot(
            source: legacy,
            label: 'macOS Monterey Recovery',
            onStage: (stage) {
              if (mounted) setState(() => _mediaStage = stage);
            },
          );
        }
      }
      if (boot == null && _offlinePkgOnline != null) {
        setState(() => _mediaStage = '正在下载对应版本 Recovery…');
        boot = await MacMediaService.downloadRecoveryBoot(
          source: _offlinePkgOnline!,
          label: _offlinePkgLabel,
          onStage: (stage) {
            if (mounted) setState(() => _mediaStage = stage);
          },
        );
      }
      await MacMediaService.createOfflineMedia(
        disk: disk,
        pkg: pkg,
        efi: _offlineEfi,
        recoveryBoot: boot,
        onProgress: (stage, fraction) {
          if (!mounted) return;
          setState(() {
            _mediaStage = stage;
            _mediaProgress = fraction;
          });
        },
      );
      if (!mounted) return;
      setState(() => _recoveryDir = boot);
      showToast('离线安装盘制作完成：FAT32 引导 + ExFAT 安装包');
      await _loadDisks();
    } catch (error) {
      if (mounted) showToast('制作失败：$error');
    } finally {
      if (mounted) {
        setState(() {
          _creatingMedia = false;
          _mediaStage = '';
          _mediaProgress = null;
        });
      }
    }
  }

  MacOnlineSource? _legacyRecoverySource() {
    final index = _osIndex;
    if (index == null) return null;
    for (final release in index.releases) {
      if (release.id == 'monterey' || release.major == '12') {
        return release.online;
      }
    }
    return null;
  }

  Future<bool?> _confirmEraseDisk(UsbDisk disk) {
    final expected = 'ERASE';
    final controller = TextEditingController();
    return showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        var acknowledged = false;
        return StatefulBuilder(
          builder: (context, setDialogState) {
            final confirmed = acknowledged &&
                controller.text.trim().toUpperCase() == expected;
            return AlertDialog(
              title: const Text('重建 U 盘分区（会清空整个磁盘）'),
              content: SizedBox(
                width: 480,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('目标：${disk.displayName}'),
                    const SizedBox(height: 4),
                    Text(
                      '将重建为 GPT：2GB FAT32（EFI + Recovery）+ '
                      '剩余容量 ExFAT（${p.basename(_offlinePkg?.path ?? '')}）。',
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    const Text(
                      '该磁盘上的所有分区与数据都会被清除，且不可恢复。',
                      style: TextStyle(color: Colors.redAccent),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    CheckboxListTile(
                      value: acknowledged,
                      onChanged: (value) => setDialogState(
                        () => acknowledged = value ?? false,
                      ),
                      title: const Text('我已确认目标磁盘正确'),
                      controlAffinity: ListTileControlAffinity.leading,
                      dense: true,
                    ),
                    TextField(
                      controller: controller,
                      decoration: const InputDecoration(
                        labelText: '输入 ERASE 以继续',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                      onChanged: (_) => setDialogState(() {}),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(false),
                  child: const Text('取消'),
                ),
                FilledButton(
                  onPressed: confirmed
                      ? () => Navigator.of(dialogContext).pop(true)
                      : null,
                  child: const Text('开始制作'),
                ),
              ],
            );
          },
        );
      },
    ).whenComplete(controller.dispose);
  }

  Future<void> _openDownloadsDirectory() async {
    final dir = await ImageDownloadService.root();
    FileUtils.revealInFileExplorer(dir.path);
  }

  Future<void> _pickLocalSource() async {
    final result = await FilePicker.platform.pickFiles(
      dialogTitle: '选择镜像文件',
      type: FileType.custom,
      allowedExtensions: const [
        'dmg',
        'iso',
        'img',
        'cdr',
        'rdr',
        'raw',
      ],
    );
    final path = result?.files.single.path;
    if (path == null || path.isEmpty) return;
    setState(() {
      _sourceFile = File(path);
      _localSource = true;
    });
  }

  void _handleDroppedImage(List<DropItem> files) {
    if (files.isEmpty || _writing) return;
    final path = files.first.path;
    final lower = path.toLowerCase();
    if (!const ['.dmg', '.iso', '.img', '.cdr', '.rdr', '.raw']
        .any(lower.endsWith)) {
      showToast('只支持 .dmg / .iso / .img / .cdr / .rdr / .raw');
      return;
    }
    setState(() {
      _dragging = false;
      _sourceFile = File(path);
      _localSource = true;
    });
    showToast('已选择 ${p.basename(path)}，请选择目标磁盘后开始写入');
  }

  Future<void> _loadRecoveryPartitions() async {
    try {
      final partitions = await PartitionService.list();
      if (!mounted) return;
      setState(() {
        _recoveryPartitions = partitions
            .where(
              (item) =>
                  item.isEsp || item.fileSystem.toUpperCase().contains('FAT'),
            )
            .toList();
        _recoveryPartition ??=
            _recoveryPartitions.isEmpty ? null : _recoveryPartitions.first;
      });
    } catch (error) {
      if (mounted) showToast('读取分区失败：$error');
    }
  }

  Future<void> _writeRecovery() async {
    if (!await ElevationService.ensureElevated()) return;
    final dir = _recoveryDir;
    final partition = _recoveryPartition;
    if (dir == null || partition == null || _recoveryBusy) return;
    setState(() => _recoveryBusy = true);
    try {
      await MacRecoveryService.writeToPartition(dir, partition);
      if (mounted) showToast('REC 已写入 ${partition.displayName}');
    } catch (error) {
      if (mounted) showToast('REC 写入失败：$error');
    } finally {
      if (mounted) setState(() => _recoveryBusy = false);
    }
  }

  void _useForFlash(File file) {
    setState(() {
      _sourceFile = file;
      _localSource = false;
    });
    _tabs.animateTo(2);
  }

  Future<void> _startWrite() async {
    if (!await ElevationService.ensureElevated()) return;
    final image = _sourceFile;
    final disk = _disk;
    if (image == null) {
      showToast('请先选择要写入的镜像');
      return;
    }
    if (disk == null) {
      showToast('请先插入并选择 U 盘');
      return;
    }
    if (!await image.exists()) {
      showToast('镜像文件不存在');
      return;
    }

    final kind = ImageDownloadService.kindOf(image.path);
    final confirmed = await _confirmWrite(disk, image, kind);
    if (confirmed != true || !mounted) return;

    setState(() {
      _writing = true;
      _cancelRequested = false;
      _writeProgress = null;
      _writeStage = '准备中…';
    });
    try {
      var payload = image;
      if (kind == ImageKind.dmg) {
        payload = await ImageWriterService.convertDmgToRaw(
          image,
          onStage: (message) {
            if (mounted) setState(() => _writeStage = message);
          },
        );
      }

      if (kind == ImageKind.rdr) {
        setState(() => _writeStage = '正在通过 R-Drive 还原…');
        await RDriveService.restore(
          imagePath: image.path,
          disk: disk,
          sourcePartition: _rdrSource,
        );
        if (mounted) showToast('R-Drive 还原完成');
      } else {
        await ImageWriterService.writeRaw(
          image: payload,
          disk: disk,
          isCancelled: () => _cancelRequested,
          onProgress: (progress) {
            if (!mounted) return;
            setState(() {
              _writeProgress = progress.fraction;
              _writeStage = '${progress.stage} ${progress.speedText}';
            });
          },
        );
        if (mounted) showToast('写入完成，可安全弹出 U 盘');
      }
    } catch (error) {
      if (mounted) showToast('$error');
    } finally {
      if (mounted) {
        setState(() {
          _writing = false;
          _writeProgress = null;
          _writeStage = '';
        });
      }
    }
  }

  Future<bool?> _confirmWrite(UsbDisk disk, File image, ImageKind kind) {
    final expected = 'WRITE';
    final controller = TextEditingController();
    return showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        var acknowledged = false;
        return StatefulBuilder(
          builder: (context, setDialogState) {
            final confirmed = acknowledged &&
                controller.text.trim().toUpperCase() == expected;
            return AlertDialog(
              title: const Text('确认写入（会清空整个磁盘）'),
              content: SizedBox(
                width: 480,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('目标：${disk.displayName}'),
                    const SizedBox(height: 4),
                    Text(
                      '镜像：${p.basename(image.path)}（${kind.label}）',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    const Text(
                      '该磁盘上的所有分区与数据都会被清除，且不可恢复。',
                      style: TextStyle(color: Colors.redAccent),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    CheckboxListTile(
                      value: acknowledged,
                      onChanged: (value) => setDialogState(
                        () => acknowledged = value ?? false,
                      ),
                      title: const Text('我已确认目标磁盘正确'),
                      controlAffinity: ListTileControlAffinity.leading,
                      dense: true,
                    ),
                    TextField(
                      controller: controller,
                      decoration: const InputDecoration(
                        labelText: '输入 WRITE 以继续',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                      onChanged: (_) => setDialogState(() {}),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(false),
                  child: const Text('取消'),
                ),
                FilledButton(
                  onPressed: confirmed
                      ? () => Navigator.of(dialogContext).pop(true)
                      : null,
                  child: const Text('开始写入'),
                ),
              ],
            );
          },
        );
      },
    ).whenComplete(controller.dispose);
  }

  @override
  Widget build(BuildContext context) {
    return AppPageShell(
      title: '镜像管理',
      icon: Icons.usb_rounded,
      trailing: AppPill(
        UsbWriterCapability.label,
        tone: UsbWriterCapability.supported ? AppTone.success : AppTone.warning,
      ),
      tabs: AppTabs(
        variant: AppTabVariant.underline,
        controller: _tabs,
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.pageGutter,
        ),
        tabs: const [
          Tab(text: '镜像下载'),
          Tab(text: '镜像管理'),
          Tab(text: '镜像烧录'),
        ],
      ),
      body: TabBarView(
        controller: _tabs,
        children: [
          _buildDownloadTab(context),
          _buildManagementTab(context),
          _buildFlashTab(context),
        ],
      ),
    );
  }

  // --- 下载 TAB -------------------------------------------------------------

  Widget _buildDownloadTab(BuildContext context) {
    final theme = Theme.of(context);
    final index = _osIndex;
    final query = _macQuery.trim().toLowerCase();
    final allReleases =
        (index?.releases ?? const <MacOsRelease>[]).where((release) {
      if (query.isEmpty) return true;
      if (release.name.toLowerCase().contains(query)) return true;
      if (release.major.contains(query)) return true;
      return release.versions.any(
        (version) =>
            version.version.contains(query) ||
            version.build.toLowerCase().contains(query),
      );
    }).toList()
          ..sort(
            (a, b) => _majorNumberOf(b).compareTo(_majorNumberOf(a)),
          );
    final releases =
        allReleases.where((release) => _majorNumberOf(release) >= 11).toList();
    final legacyReleases =
        allReleases.where((release) => _majorNumberOf(release) < 11).toList();
    final showLegacy = _showLegacy || query.isNotEmpty;

    return ListView(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.pageGutter,
        AppSpacing.md,
        AppSpacing.pageGutter,
        AppSpacing.xxl,
      ),
      children: [
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: AppLayout.pageMaxWidth),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'macOS 安装介质',
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            index == null
                                ? '正在读取版本索引…'
                                : '共 ${index.releases.length} 个版本 · '
                                    '在线恢复 / 离线安装包 / 恢复版'
                                    '${index.fromRemote ? '' : ' · 内置索引'}',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    SizedBox(
                      width: 220,
                      child: TextField(
                        decoration: const InputDecoration(
                          isDense: true,
                          hintText: '搜索版本或构建号',
                          prefixIcon: Icon(Icons.search_rounded, size: 16),
                          border: OutlineInputBorder(),
                        ),
                        onChanged: (value) => setState(() => _macQuery = value),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.xs),
                    TextButton.icon(
                      onPressed: _loadingIndex ? null : _loadIndex,
                      icon: _loadingIndex
                          ? const SizedBox(
                              width: 12,
                              height: 12,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.refresh_rounded, size: 16),
                      label: Text(_loadingIndex ? '刷新中…' : '刷新索引'),
                    ),
                    TextButton(
                      onPressed: _openDownloadsDirectory,
                      child: const Text('下载目录'),
                    ),
                  ],
                ),
                if (_indexError != null) ...[
                  const SizedBox(height: AppSpacing.sm),
                  AppInfoBanner(
                    title: '索引读取失败',
                    message: _indexError!,
                    tone: AppTone.danger,
                    icon: Icons.error_outline_rounded,
                  ),
                ],
                const SizedBox(height: AppSpacing.md),
                AppSectionLabel('版本列表（${releases.length}）'),
                if (index == null && _loadingIndex)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: AppSpacing.lg),
                    child: LinearProgressIndicator(),
                  )
                else if (releases.isEmpty)
                  AppEmptyState(
                    icon: Icons.cloud_download_outlined,
                    title: query.isEmpty ? '还没有版本索引' : '没有匹配的版本',
                    message: query.isEmpty
                        ? '点击「刷新索引」从资源站拉取；离线时会自动使用内置索引。'
                        : '换个版本号或构建号再试。',
                    actions: [
                      FilledButton.icon(
                        onPressed: _loadIndex,
                        icon: const Icon(Icons.refresh_rounded, size: 18),
                        label: const Text('刷新索引'),
                      ),
                    ],
                  )
                else ...[
                  for (final release in releases) ...[
                    _buildReleaseCard(context, release),
                    const SizedBox(height: AppSpacing.sm),
                  ],
                  if (legacyReleases.isNotEmpty && !showLegacy) ...[
                    const SizedBox(height: AppSpacing.xs),
                    Center(
                      child: OutlinedButton.icon(
                        onPressed: () => setState(() => _showLegacy = true),
                        icon: const Icon(Icons.expand_more_rounded, size: 18),
                        label: Text(
                          '显示 macOS 11 以前的旧版本（${legacyReleases.length}）',
                        ),
                      ),
                    ),
                  ],
                  if (legacyReleases.isNotEmpty && showLegacy) ...[
                    const SizedBox(height: AppSpacing.md),
                    AppSectionLabel('macOS 11 以前的旧版本'),
                    for (final release in legacyReleases) ...[
                      _buildReleaseCard(context, release),
                      const SizedBox(height: AppSpacing.sm),
                    ],
                    if (query.isEmpty)
                      Center(
                        child: TextButton.icon(
                          onPressed: () => setState(() => _showLegacy = false),
                          icon: const Icon(Icons.expand_less_rounded, size: 18),
                          label: const Text('收起旧版本'),
                        ),
                      ),
                  ],
                ],
                const SizedBox(height: AppSpacing.sm),
                Text(
                  '在线恢复 = macrecovery 直接从 Apple 下载 Recovery；'
                  '离线安装包 = Apple PKG/DMG 原样下载（Windows 上做成'
                  'FAT32 + ExFAT 双分区安装盘，不做 PKG 转 DMG）；'
                  '恢复版 = pika 的 .rdr 分卷，解压后用 R-Drive 还原。'
                  '切换来源后，版本列表只显示该来源可用的版本。',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  static int _majorNumberOf(MacOsRelease release) {
    return int.tryParse(release.major.split('.').first) ?? 0;
  }

  static int _compareVersions(MacOsVersion a, MacOsVersion b) {
    final left = a.version.split('.').map(int.tryParse).toList();
    final right = b.version.split('.').map(int.tryParse).toList();
    for (var i = 0; i < left.length && i < right.length; i++) {
      final diff = (right[i] ?? 0).compareTo(left[i] ?? 0);
      if (diff != 0) return diff;
    }
    return b.version.compareTo(a.version);
  }

  /// 按整个主版本判断可用来源；某类型只要有子版本可用就会单独出现。
  List<_MacSourceType> _availableTypes(MacOsRelease release) {
    final versions = _sortedVersions(release);
    return [
      if (versions.any((version) => version.offline != null))
        _MacSourceType.offline,
      if (release.online != null) _MacSourceType.online,
      if (versions.any((version) => version.recovery?.parts.isNotEmpty == true))
        _MacSourceType.recovery,
    ];
  }

  /// 某个版本在指定来源下对应的格式；空串表示该版本没有这种来源。
  static String _sourceFormat(MacOsVersion version, _MacSourceType type) {
    return switch (type) {
      _MacSourceType.offline => version.offline?.kind.label ?? '',
      _MacSourceType.online => 'REC',
      _MacSourceType.recovery =>
        version.recovery?.parts.isNotEmpty == true ? 'RDR' : '',
    };
  }

  Future<void> _downloadSelected(
    MacOsRelease release,
    MacOsVersion version,
    _MacSourceType type, {
    bool force = false,
  }) async {
    switch (type) {
      case _MacSourceType.online:
        return _downloadOnline(release, version);
      case _MacSourceType.offline:
        return _downloadOffline(release, version, force: force);
      case _MacSourceType.recovery:
        return _downloadRdr(release, version, force: force);
    }
  }

  Widget _buildReleaseCard(BuildContext context, MacOsRelease release) {
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);
    final accent = _parseAccent(release.accent) ?? palette.accent;
    final pool = _sortedVersions(release);
    final types = _availableTypes(release);
    final storedType = _sourceTypes[release.id];
    final type = types.contains(storedType) ? storedType! : types.firstOrNull;

    // 格式跟随来源：离线包按该版本的 PKG/DMG 区分，在线恢复固定 REC，恢复版固定 RDR。
    final formats = <String>{
      if (type != null)
        for (final version in pool)
          if (_sourceFormat(version, type).isNotEmpty)
            _sourceFormat(version, type),
    }.toList();
    final storedFormat = _selectedFormats[release.id];
    final format =
        formats.contains(storedFormat) ? storedFormat : formats.firstOrNull;

    // 版本列表只保留当前来源/格式真正可用的版本，避免 RDR 混进离线包。
    final versions = type == null || format == null
        ? const <MacOsVersion>[]
        : pool
            .where((version) => _sourceFormat(version, type) == format)
            .toList();
    final storedVersion = _selectedVersions[release.id];
    final selected =
        versions.where((version) => version.id == storedVersion).firstOrNull ??
            versions.firstOrNull;

    final offline = selected?.offline;
    final recovery = selected?.recovery;
    final sizeBytes = switch (type) {
      _MacSourceType.offline => offline?.size ?? 0,
      _MacSourceType.recovery => recovery?.totalSize ?? 0,
      _ => 0,
    };
    final sizeText = switch (type) {
      _MacSourceType.online => 'Apple 在线',
      null => '—',
      _ => _formatBytes(sizeBytes),
    };
    final busyKey = selected == null || type == null
        ? ''
        : _actionKey(release.id, selected.id, type.name);
    final busy = busyKey.isNotEmpty && _busyAction == busyKey;
    final anyBusy = _busyAction != null;
    final latest = release.defaultVersion;
    final downloaded = selected != null &&
        type != null &&
        _isDownloaded(release, selected, type);

    final controls = <Widget>[
      SizedBox(
        width: 160,
        child: _buildDropdown<_MacSourceType>(
          key: ValueKey('type-${release.id}-${type?.name}'),
          value: type,
          hint: '下载类型',
          items: [
            for (final item in types)
              DropdownMenuItem(
                value: item,
                child: _dropdownLabel(item.icon, item.label),
              ),
          ],
          onChanged: anyBusy
              ? null
              : (value) {
                  if (value == null) return;
                  setState(() {
                    _sourceTypes[release.id] = value;
                    _selectedFormats.remove(release.id);
                    _selectedVersions.remove(release.id);
                  });
                },
        ),
      ),
      SizedBox(
        width: 108,
        child: _buildDropdown<String>(
          key: ValueKey('format-${release.id}-${format ?? 'none'}'),
          value: format,
          hint: '格式',
          items: [
            for (final item in formats)
              DropdownMenuItem(
                value: item,
                child: _dropdownLabel(_mediaIcon(item), item),
              ),
          ],
          onChanged: anyBusy || type == null
              ? null
              : (value) {
                  if (value == null) return;
                  setState(() {
                    _selectedFormats[release.id] = value;
                    _selectedVersions.remove(release.id);
                  });
                },
        ),
      ),
      SizedBox(
        width: 178,
        child: _buildDropdown<String>(
          key: ValueKey('version-${release.id}-${selected?.id}'),
          value: selected?.id,
          hint: '版本',
          items: [
            for (final version in versions)
              DropdownMenuItem(
                value: version.id,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.tag_rounded, size: 14),
                    const SizedBox(width: 4),
                    Flexible(
                      child: Text(
                        version.build.isEmpty
                            ? version.version
                            : '${version.version} (${version.build})',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (version.latest) ...[
                      const SizedBox(width: 4),
                      const Icon(
                        Icons.star_rounded,
                        size: 14,
                        color: Colors.amber,
                      ),
                    ],
                  ],
                ),
              ),
          ],
          onChanged: anyBusy
              ? null
              : (value) {
                  if (value == null) return;
                  setState(() => _selectedVersions[release.id] = value);
                },
        ),
      ),
      SizedBox(
        width: 80,
        child: Text(
          sizeText,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.right,
          style: theme.textTheme.labelSmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ),
      _buildDownloadButton(
        release: release,
        version: selected,
        type: type,
        busy: busy,
        anyBusy: anyBusy,
        downloaded: downloaded,
      ),
    ];

    return Container(
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: palette.hairline),
      ),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final compact = constraints.maxWidth < 980;
            final info = Row(
              children: [
                _MacVersionBadge(
                  label: release.major,
                  accent: accent,
                  iconAsset: 'assets/macos/icons/${release.id}.png',
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              release.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          if (latest != null) ...[
                            const SizedBox(width: AppSpacing.xs),
                            AppPill(latest.version, tone: AppTone.success),
                          ],
                          if (release.legacyRecovery) ...[
                            const SizedBox(width: AppSpacing.xs),
                            const AppPill(
                              '旧版 Recovery',
                              tone: AppTone.warning,
                              icon: Icons.info_outline_rounded,
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 3),
                      Text(
                        '${release.major} · ${release.versions.length} 个子版本 · '
                        '已选 ${selected?.version ?? '—'}'
                        '${selected != null && selected.build.isNotEmpty ? '（${selected.build}）' : ''}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            );

            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (compact) ...[
                  info,
                  const SizedBox(height: AppSpacing.sm),
                  Wrap(
                    spacing: AppSpacing.sm,
                    runSpacing: AppSpacing.sm,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: controls,
                  ),
                ] else
                  Row(
                    children: [
                      Expanded(flex: 4, child: info),
                      const SizedBox(width: AppSpacing.md),
                      Expanded(
                        flex: 6,
                        child: Wrap(
                          spacing: AppSpacing.sm,
                          runSpacing: AppSpacing.xs,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          alignment: WrapAlignment.end,
                          children: controls,
                        ),
                      ),
                    ],
                  ),
                if (busy) ...[
                  const SizedBox(height: AppSpacing.sm),
                  Row(
                    children: [
                      Expanded(
                        child: LinearProgressIndicator(
                          value: _busyProgress,
                          minHeight: 4,
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      SizedBox(
                        width: 44,
                        child: Text(
                          _busyProgress == null
                              ? '下载中'
                              : '${(_busyProgress! * 100).toStringAsFixed(0)}%',
                          textAlign: TextAlign.right,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          _busyDetail,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.xs),
                      TextButton.icon(
                        onPressed: (_downloadCancel?.isCancelled ?? true)
                            ? null
                            : _cancelDownload,
                        icon: const Icon(Icons.close_rounded, size: 15),
                        label: Text(
                          (_downloadCancel?.isCancelled ?? false)
                              ? '取消中…'
                              : '取消下载',
                        ),
                        style: TextButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildDownloadButton({
    required MacOsRelease release,
    required MacOsVersion? version,
    required _MacSourceType? type,
    required bool busy,
    required bool anyBusy,
    required bool downloaded,
  }) {
    if (busy) {
      return FilledButton.icon(
        onPressed: null,
        icon: const SizedBox(
          width: 14,
          height: 14,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
        label: const Text('下载中'),
        style: FilledButton.styleFrom(
          visualDensity: VisualDensity.compact,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        ),
      );
    }
    if (downloaded) {
      return PopupMenuButton<String>(
        tooltip: '镜像已下载',
        enabled: !anyBusy,
        onSelected: (value) {
          if (value == 'manage') {
            _tabs.animateTo(1);
            _loadLibrary(showLoading: true);
            return;
          }
          if (version != null && type != null) {
            _downloadSelected(release, version, type, force: true);
          }
        },
        itemBuilder: (context) => const [
          PopupMenuItem(
            value: 'manage',
            child: Row(
              children: [
                Icon(Icons.inventory_2_outlined, size: 16),
                SizedBox(width: 8),
                Text('打开镜像管理'),
              ],
            ),
          ),
          PopupMenuItem(
            value: 'redownload',
            child: Row(
              children: [
                Icon(Icons.refresh_rounded, size: 16),
                SizedBox(width: 8),
                Text('重新下载'),
              ],
            ),
          ),
        ],
        child: IgnorePointer(
          child: OutlinedButton.icon(
            onPressed: () {},
            icon: const Icon(Icons.check_circle_outline_rounded, size: 16),
            label: const Text('已下载'),
            style: OutlinedButton.styleFrom(
              visualDensity: VisualDensity.compact,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            ),
          ),
        ),
      );
    }
    return FilledButton.icon(
      onPressed: anyBusy || version == null || type == null
          ? null
          : () => _downloadSelected(release, version, type),
      icon: const Icon(Icons.download_rounded, size: 16),
      label: const Text('下载'),
      style: FilledButton.styleFrom(
        visualDensity: VisualDensity.compact,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      ),
    );
  }

  Widget _buildDropdown<T>({
    required Key key,
    required T? value,
    required String hint,
    required List<DropdownMenuItem<T>> items,
    required ValueChanged<T?>? onChanged,
  }) {
    return DropdownButtonFormField<T>(
      key: key,
      initialValue: value,
      hint: Text(hint),
      isDense: true,
      isExpanded: true,
      icon: const Icon(Icons.keyboard_arrow_down_rounded, size: 18),
      decoration: const InputDecoration(
        isDense: true,
        contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 10),
        border: OutlineInputBorder(),
      ),
      items: items,
      onChanged: onChanged,
    );
  }

  Widget _dropdownLabel(IconData icon, String label) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 15),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }

  static Color? _parseAccent(String raw) {
    final value = raw.trim().replaceFirst('#', '');
    if (value.length != 6) return null;
    final parsed = int.tryParse(value, radix: 16);
    if (parsed == null) return null;
    return Color(0xFF000000 | parsed);
  }

  static String _formatBytes(int bytes) {
    if (bytes <= 0) return '0 B';
    const units = ['B', 'KB', 'MB', 'GB', 'TB'];
    var value = bytes.toDouble();
    var unit = 0;
    while (value >= 1024 && unit < units.length - 1) {
      value /= 1024;
      unit++;
    }
    return '${value.toStringAsFixed(unit >= 3 ? 1 : 0)} ${units[unit]}';
  }

  // --- 管理 TAB -------------------------------------------------------------

  Future<void> _loadLibrary({bool showLoading = false}) async {
    if (_loadingLibrary) return;
    if (showLoading && mounted) setState(() => _loadingLibrary = true);
    try {
      final entries = await MediaLibraryService.list();
      if (!mounted) return;
      setState(() => _library = entries);
    } finally {
      if (mounted) setState(() => _loadingLibrary = false);
    }
  }

  bool _isDownloaded(
    MacOsRelease release,
    MacOsVersion version,
    _MacSourceType type,
  ) {
    return _entryFor(release, version, type) != null;
  }

  /// 在本地镜像库中查找某个版本对应的下载条目。
  LibraryMediaEntry? _entryFor(
    MacOsRelease release,
    MacOsVersion version,
    _MacSourceType type, {
    Set<String>? used,
  }) {
    bool free(LibraryMediaEntry entry) =>
        used == null || !used.contains(entry.path);

    final label = '${release.name} ${version.version}';
    switch (type) {
      case _MacSourceType.offline:
        final offline = version.offline;
        if (offline == null) return null;
        final fileName = MacMediaService.offlineFileName(offline);
        final folder = MacMediaService.offlineFolderName(label);
        final exact = _library
            .where(
              (entry) =>
                  free(entry) &&
                  !entry.isDirectory &&
                  entry.name == fileName &&
                  entry.path.split(RegExp(r'[\\/]')).contains(folder),
            )
            .firstOrNull;
        if (exact != null) return exact;
        if (offline.kind == MacInstallKind.dmg) {
          return _library
              .where(
                (entry) =>
                    free(entry) &&
                    !entry.isDirectory &&
                    entry.format == 'DMG' &&
                    entry.name == fileName,
              )
              .firstOrNull;
        }
        return null;
      case _MacSourceType.online:
        final online = release.online;
        if (online == null) return null;
        final exactNames = {
          MacMediaService.recoveryFolderName(label),
          MacMediaService.recoveryFolderName(label, online.boardId),
        };
        final recoveries = _library
            .where((entry) => entry.isDirectory && entry.format == 'REC')
            .toList();
        final exact = recoveries
            .where((entry) => free(entry) && exactNames.contains(entry.name))
            .firstOrNull;
        if (exact != null) return exact;
        final versionKey = _mediaKey(label);
        final releaseKey = _mediaKey(release.name);
        return recoveries.where((entry) {
          if (!free(entry)) return false;
          final key = _mediaKey(entry.name);
          return key == versionKey || key == releaseKey;
        }).firstOrNull;
      case _MacSourceType.recovery:
        final recovery = version.recovery;
        if (recovery == null || recovery.parts.isEmpty) return null;
        final folder = MacMediaService.rdrFolderName(label);
        final directories = _library
            .where((entry) => entry.isDirectory && entry.format == 'RDR')
            .toList();
        final exact = directories
            .where((entry) => free(entry) && entry.name == folder)
            .firstOrNull;
        if (exact != null) return exact;
        final versionKey = _mediaKey(label);
        return directories
            .where(
              (entry) => free(entry) && _mediaKey(entry.name) == versionKey,
            )
            .firstOrNull;
    }
  }

  /// 把旧目录名（带 Mac 主板号、下划线、中文）归一化后用于匹配索引。
  static String _mediaKey(String raw) {
    var text = raw
        .replaceAll(
          RegExp(r'Mac-[0-9A-Fa-f]{6,}', caseSensitive: false),
          ' ',
        )
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9.]+'), ' ');
    text = text.replaceAll(RegExp(r'\b(macos|mac|osx|os|x)\b'), ' ');
    return text.replaceAll(RegExp(r'\s+'), ' ').trim();
  }

  /// 可读名称：去掉主板号与下划线。
  static String _friendlyName(String raw) {
    var text = raw.replaceAll(
      RegExp(r'Mac-[0-9A-Fa-f]{6,}', caseSensitive: false),
      ' ',
    );
    text = text.replaceAll(RegExp(r'[_-]+'), ' ');
    text = text.replaceAll(RegExp(r'\s+'), ' ').trim();
    return text.isEmpty ? raw : text;
  }

  List<_ManagedGroup> _managedGroups() {
    final used = <String>{};
    final groups = <_ManagedGroup>[];
    final index = _osIndex;
    if (index != null) {
      final releases = [...index.releases]
        ..sort((a, b) => _majorNumberOf(b).compareTo(_majorNumberOf(a)));
      for (final release in releases) {
        final images = <_ManagedImage>[];
        for (final version in _sortedVersions(release)) {
          for (final type in _availableTypes(release)) {
            final entry = _entryFor(release, version, type, used: used);
            if (entry == null) continue;
            used.add(entry.path);
            images.add(
              _ManagedImage(
                entry: entry,
                release: release,
                version: version,
                type: type,
                format: _sourceFormat(version, type),
              ),
            );
          }
        }
        if (images.isNotEmpty) {
          groups.add(
            _ManagedGroup(
              id: release.id,
              name: release.name,
              major: release.major,
              accent: release.accent,
              iconAsset: 'assets/macos/icons/${release.id}.png',
              release: release,
              images: images,
            ),
          );
        }
      }
    }
    final others =
        _library.where((entry) => !used.contains(entry.path)).toList();
    if (others.isNotEmpty) {
      groups.add(
        _ManagedGroup(
          id: '__others__',
          name: '其他镜像',
          major: '',
          accent: '',
          iconAsset: null,
          release: null,
          images: [
            for (final entry in others)
              _ManagedImage(
                entry: entry,
                release: null,
                version: null,
                type: null,
                format: entry.format,
              ),
          ],
        ),
      );
    }
    return groups;
  }

  static Future<File?> _findRdrFile(Directory directory) async {
    try {
      await for (final entity in directory.list(recursive: true)) {
        if (entity is File && entity.path.toLowerCase().endsWith('.rdr')) {
          return entity;
        }
      }
    } catch (_) {}
    return null;
  }

  Future<void> _applyManagedSelection(
    _ManagedImage image, {
    required bool switchTab,
  }) async {
    final entry = image.entry;
    if (entry.isDirectory && entry.format == 'REC') {
      final inner = Directory(p.join(entry.path, 'com.apple.recovery.boot'));
      final hasInner = await inner.exists();
      final hasBaseSystem = await File(
        p.join(entry.path, 'BaseSystem.dmg'),
      ).exists();
      final isBootDir = p.basename(entry.path) == 'com.apple.recovery.boot';
      final recovery = hasInner
          ? inner
          : (isBootDir || hasBaseSystem ? Directory(entry.path) : null);
      if (recovery == null) {
        if (mounted) showToast('恢复目录不完整，缺少 com.apple.recovery.boot');
        return;
      }
      if (!mounted) return;
      setState(() {
        _recoveryDir = recovery;
        _sourceFile = null;
        _localSource = false;
      });
      await _loadRecoveryPartitions();
      if (!mounted) return;
      showToast('已选择 ${image.title}，请选择分区写入');
      if (switchTab) _tabs.animateTo(2);
      return;
    }
    if (entry.isDirectory && entry.format == 'RDR') {
      final rdr = await _findRdrFile(Directory(entry.path));
      if (rdr == null) {
        if (mounted) showToast('该恢复版目录里没有 .rdr，请先解压分卷');
        return;
      }
      if (!mounted) return;
      setState(() {
        _sourceFile = rdr;
        _localSource = false;
      });
      if (switchTab) _tabs.animateTo(2);
      return;
    }
    if (!entry.isDirectory && entry.format == 'PKG') {
      final file = File(entry.path);
      final label = image.release != null && image.version != null
          ? '${image.release!.name} ${image.version!.version}'
          : await MacMediaService.offlineLabel(file);
      if (!mounted) return;
      setState(() {
        _offlinePkg = file;
        _offlinePkgLabel = label;
        _offlinePkgOnline = image.release?.online;
        _offlinePkgLegacyRecovery = image.release?.legacyRecovery ?? false;
        _sourceFile = null;
        _localSource = false;
      });
      showToast('已选择离线安装包，请选择 EFI 与 U 盘');
      if (switchTab) _tabs.animateTo(2);
      return;
    }
    setState(() {
      _sourceFile = File(entry.path);
      _localSource = false;
    });
    if (switchTab) _tabs.animateTo(2);
  }

  bool _isFlashSelection(_ManagedImage image) {
    final entry = image.entry;
    if (entry.isDirectory && entry.format == 'REC') {
      final recovery = _recoveryDir?.path;
      return recovery == entry.path ||
          recovery == p.join(entry.path, 'com.apple.recovery.boot');
    }
    if (entry.isDirectory && entry.format == 'RDR') {
      final path = _sourceFile?.path;
      return path != null &&
          (path == entry.path || p.isWithin(entry.path, path));
    }
    if (entry.format == 'PKG') {
      return _offlinePkg?.path == entry.path;
    }
    return _sourceFile?.path == entry.path;
  }

  Future<void> _deleteMedia(
    LibraryMediaEntry entry, {
    String? title,
  }) async {
    final name = title ?? _friendlyName(entry.name);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('删除镜像？'),
        content: Text(
          '$name\n${entry.sizeText} · ${entry.source.label}\n'
          '删除后无法恢复。',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.error,
            ),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('删除'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await MediaLibraryService.delete(entry);
      if (mounted) {
        setState(() {
          if (_isInside(entry.path, _sourceFile?.path)) _sourceFile = null;
          if (_isInside(entry.path, _recoveryDir?.path)) _recoveryDir = null;
          if (_isInside(entry.path, _offlinePkg?.path)) _offlinePkg = null;
        });
      }
      await _loadLibrary();
      if (mounted) showToast('已删除 $name');
    } catch (error) {
      if (mounted) showToast('删除失败：$error');
    }
  }

  static bool _isInside(String parent, String? child) {
    return child != null && (child == parent || p.isWithin(parent, child));
  }

  Future<void> _convertEntry(
    LibraryMediaEntry entry,
    ImageConvertFormat target,
  ) async {
    if (_convertingPath != null) return;
    setState(() {
      _convertingPath = entry.path;
      _convertingStage = '准备转换…';
    });
    try {
      final output = await ImageConvertService.convert(
        entry,
        target,
        onStage: (stage) {
          if (mounted && _convertingPath == entry.path) {
            setState(() => _convertingStage = stage);
          }
        },
      );
      await _loadLibrary();
      if (mounted) {
        showToast('已生成 ${p.basename(output.path)}');
      }
    } catch (error) {
      if (mounted) showToast('转换失败：$error');
    } finally {
      if (mounted) {
        setState(() {
          _convertingPath = null;
          _convertingStage = '';
        });
      }
    }
  }

  Widget _buildManagementTab(BuildContext context) {
    final theme = Theme.of(context);
    final groups = _managedGroups();
    final totalBytes = _library.fold<int>(0, (sum, entry) => sum + entry.size);

    return ListView(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.pageGutter,
        AppSpacing.md,
        AppSpacing.pageGutter,
        AppSpacing.xxl,
      ),
      children: [
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: AppLayout.pageMaxWidth),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '已下载镜像',
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${groups.where((group) => group.release != null).length} 个版本 · '
                            '${_library.length} 项 · '
                            '${LibraryMediaEntry.formatBytes(totalBytes)}',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    TextButton.icon(
                      onPressed: _loadingLibrary
                          ? null
                          : () => _loadLibrary(showLoading: true),
                      icon: const Icon(Icons.refresh_rounded, size: 16),
                      label: const Text('刷新'),
                    ),
                    TextButton.icon(
                      onPressed: () async {
                        final root = await ImageDownloadService.root();
                        if (!context.mounted) return;
                        await Process.run(
                          Platform.isWindows ? 'explorer.exe' : 'open',
                          [root.path],
                        );
                      },
                      icon: const Icon(Icons.folder_open_rounded, size: 16),
                      label: const Text('镜像目录'),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.md),
                if (_loadingLibrary && _library.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: AppSpacing.lg),
                    child: LinearProgressIndicator(),
                  )
                else if (groups.isEmpty)
                  AppEmptyState(
                    icon: Icons.inventory_2_outlined,
                    title: '还没有本地镜像',
                    message: '在「镜像下载」下载，或在虚拟机/StelaMod 下载后会出现在这里。',
                    actions: [
                      FilledButton.icon(
                        onPressed: () => _tabs.animateTo(0),
                        icon: const Icon(Icons.download_rounded, size: 18),
                        label: const Text('去下载'),
                      ),
                    ],
                  )
                else
                  for (final group in groups) ...[
                    _buildManagedGroupCard(context, group),
                    const SizedBox(height: AppSpacing.sm),
                  ],
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildManagedGroupCard(
    BuildContext context,
    _ManagedGroup group,
  ) {
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);
    final collapsed = _collapsedManagedGroups.contains(group.id);
    final accent = _parseAccent(group.accent) ?? palette.accent;
    final sizeBytes = group.images.fold<int>(
      0,
      (sum, image) => sum + image.entry.size,
    );

    return Container(
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: palette.hairline),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          InkWell(
            onTap: () => setState(() {
              if (collapsed) {
                _collapsedManagedGroups.remove(group.id);
              } else {
                _collapsedManagedGroups.add(group.id);
              }
            }),
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Row(
                children: [
                  if (group.iconAsset != null)
                    _MacVersionBadge(
                      label: group.major,
                      accent: accent,
                      iconAsset: group.iconAsset,
                    )
                  else
                    Container(
                      width: 46,
                      height: 46,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: palette.surfaceMuted,
                        borderRadius: BorderRadius.circular(AppRadius.sm),
                      ),
                      child: Icon(
                        Icons.inventory_2_outlined,
                        size: 20,
                        color: palette.accentStrong,
                      ),
                    ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                group.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            if (group.major.isNotEmpty) ...[
                              const SizedBox(width: AppSpacing.xs),
                              AppPill(group.major, tone: AppTone.neutral),
                            ],
                          ],
                        ),
                        const SizedBox(height: 3),
                        Text(
                          '${group.images.length} 个镜像 · '
                          '${LibraryMediaEntry.formatBytes(sizeBytes)}',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Icon(
                    collapsed
                        ? Icons.keyboard_arrow_right_rounded
                        : Icons.keyboard_arrow_down_rounded,
                    size: 20,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ],
              ),
            ),
          ),
          if (!collapsed) ...[
            Divider(height: 1, color: palette.hairline),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.sm,
                AppSpacing.xs,
                AppSpacing.sm,
                AppSpacing.sm,
              ),
              child: Column(
                children: [
                  for (final image in group.images)
                    _buildManagedImageRow(context, image),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildManagedImageRow(
    BuildContext context,
    _ManagedImage image,
  ) {
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);
    final entry = image.entry;
    final converting = _convertingPath == entry.path;

    final actions = <Widget>[
      TextButton.icon(
        onPressed: () => _applyManagedSelection(image, switchTab: true),
        icon: const Icon(Icons.usb_rounded, size: 16),
        label: const Text('烧录'),
        style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
      ),
      TextButton.icon(
        onPressed: () => MediaLibraryService.reveal(entry),
        icon: const Icon(Icons.folder_open_rounded, size: 16),
        label: const Text('打开目录'),
        style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
      ),
      IconButton(
        tooltip: '删除',
        visualDensity: VisualDensity.compact,
        onPressed: () => _deleteMedia(entry, title: image.title),
        icon: const Icon(Icons.delete_outline_rounded, size: 18),
      ),
      if (ImageConvertService.targetsFor(entry).isNotEmpty)
        PopupMenuButton<ImageConvertFormat>(
          tooltip: '格式转换',
          enabled: _convertingPath == null,
          onSelected: (format) => _convertEntry(entry, format),
          itemBuilder: (menuContext) => [
            for (final target in ImageConvertService.targetsFor(entry))
              PopupMenuItem(
                value: target,
                child: Text('转换为 ${target.label}'),
              ),
          ],
          icon: const Icon(Icons.swap_horiz_rounded, size: 18),
        ),
    ];

    final head = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          _mediaIcon(image.format),
          size: 18,
          color: palette.accentStrong,
        ),
        const SizedBox(width: AppSpacing.xs),
        Flexible(
          child: Text(
            image.typeLabel,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodySmall?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        const SizedBox(width: AppSpacing.xs),
        AppPill(image.format, tone: AppTone.neutral),
      ],
    );
    final title = Text(
      image.versionText,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: theme.textTheme.bodySmall?.copyWith(
        color: theme.colorScheme.onSurfaceVariant,
      ),
    );
    final date = Text(
      image.dateText,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: theme.textTheme.labelSmall?.copyWith(
        color: theme.colorScheme.onSurfaceVariant,
      ),
    );
    final size = Text(
      entry.sizeText,
      textAlign: TextAlign.right,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: theme.textTheme.labelSmall?.copyWith(
        color: theme.colorScheme.onSurfaceVariant,
      ),
    );

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LayoutBuilder(
            builder: (innerContext, constraints) {
              if (constraints.maxWidth < 860) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    head,
                    const SizedBox(height: 2),
                    title,
                    const SizedBox(height: 2),
                    Text(
                      '${image.dateText} · ${entry.sizeText}',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Wrap(
                      spacing: AppSpacing.xs,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: actions,
                    ),
                  ],
                );
              }
              return Row(
                children: [
                  SizedBox(width: 150, child: head),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(child: title),
                  SizedBox(width: 96, child: date),
                  SizedBox(width: 80, child: size),
                  ...actions,
                ],
              );
            },
          ),
          if (converting) ...[
            const SizedBox(height: 4),
            const LinearProgressIndicator(minHeight: 3),
            const SizedBox(height: 2),
            Text(
              _convertingStage,
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ],
      ),
    );
  }

  static IconData _mediaIcon(String format) {
    return switch (format) {
      'REC' => Icons.settings_backup_restore_rounded,
      'RDR' => Icons.archive_outlined,
      'PKG' => Icons.inventory_2_outlined,
      'DMG' || 'ISO' || 'CDR' => Icons.album_outlined,
      'IMG' => Icons.disc_full_rounded,
      _ => Icons.insert_drive_file_outlined,
    };
  }

  List<_ManagedImage> _flashSources() {
    final sources = <_ManagedImage>[];
    for (final group in _managedGroups()) {
      for (final image in group.images) {
        final entry = image.entry;
        if (entry.isDirectory) {
          if (entry.format == 'REC' || entry.format == 'RDR') {
            sources.add(image);
          }
          continue;
        }
        if (const {'PKG', 'DMG', 'ISO', 'CDR', 'IMG', 'RDR'}
            .contains(entry.format)) {
          sources.add(image);
        }
      }
    }
    return sources;
  }

  Widget _buildFlashSourceList(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);
    final sources = _flashSources();
    if (sources.isEmpty) {
      return Container(
        decoration: BoxDecoration(
          color: theme.colorScheme.surface,
          borderRadius: BorderRadius.circular(AppRadius.md),
          border: Border.all(color: palette.hairline),
        ),
        clipBehavior: Clip.antiAlias,
        child: const ListTile(
          dense: true,
          title: Text('还没有已下载的镜像'),
          subtitle: Text('先到「镜像下载」下载，或改用本地文件。'),
        ),
      );
    }
    return Container(
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: palette.hairline),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          for (final image in sources)
            ListTile(
              dense: true,
              leading: Icon(
                _mediaIcon(image.entry.format),
                size: 18,
                color: palette.accentStrong,
              ),
              title: Text(
                image.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              subtitle: Text(
                '${image.typeLabel} · ${image.format} · '
                '${image.entry.sizeText}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              selected: _isFlashSelection(image),
              trailing: _isFlashSelection(image)
                  ? Icon(
                      Icons.check_circle_rounded,
                      size: 18,
                      color: palette.success,
                    )
                  : const Icon(Icons.chevron_right_rounded, size: 18),
              onTap: _writing
                  ? null
                  : () => _applyManagedSelection(image, switchTab: false),
            ),
        ],
      ),
    );
  }

  // --- 烧录 TAB -------------------------------------------------------------

  Widget _buildFlashTab(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);
    final image = _sourceFile;
    final kind = image == null ? null : ImageDownloadService.kindOf(image.path);

    return ListView(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.pageGutter,
        AppSpacing.md,
        AppSpacing.pageGutter,
        AppSpacing.xxl,
      ),
      children: [
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: AppLayout.pageMaxWidth),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (!UsbWriterCapability.supported) ...[
                  AppInfoBanner(
                    title: '当前系统暂不支持写入',
                    message: Platform.isLinux
                        ? 'Linux 下请使用 dd 或 balenaEtcher 写入；'
                            '本页仅在 Windows / macOS 提供写入。'
                        : '当前平台无法枚举整盘设备。',
                    tone: AppTone.warning,
                    icon: Icons.info_outline_rounded,
                  ),
                  const SizedBox(height: AppSpacing.md),
                ],
                if (!_elevated && Device.isWindows) ...[
                  const AppInfoBanner(
                    title: '需要管理员权限',
                    message: '写入磁盘与清理分区需要管理员权限，请以管理员身份重新启动本程序。',
                    tone: AppTone.warning,
                    icon: Icons.shield_outlined,
                  ),
                  const SizedBox(height: AppSpacing.md),
                ],
                DropTarget(
                  onDragEntered: (_) {
                    if (!_dragging) setState(() => _dragging = true);
                  },
                  onDragExited: (_) => setState(() => _dragging = false),
                  onDragDone: (details) => _handleDroppedImage(details.files),
                  child: Container(
                    padding: const EdgeInsets.all(AppSpacing.lg),
                    decoration: BoxDecoration(
                      color: _dragging
                          ? palette.soft(palette.accent)
                          : palette.surfaceMuted.withValues(alpha: 0.3),
                      borderRadius: BorderRadius.circular(AppRadius.md),
                      border: Border.all(
                        color: _dragging ? palette.accent : palette.hairline,
                        width: _dragging ? 1.4 : 1,
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          _dragging
                              ? Icons.file_download_rounded
                              : Icons.upload_file_rounded,
                          size: 22,
                          color: _dragging
                              ? palette.accentStrong
                              : theme.colorScheme.onSurfaceVariant,
                        ),
                        const SizedBox(width: AppSpacing.md),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                _dragging ? '松开以选择镜像' : '拖拽镜像到这里开始烧录',
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                image == null
                                    ? '支持 .dmg / .iso / .img / .cdr / .rdr / .raw'
                                    : '当前：${p.basename(image.path)}',
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (image != null)
                          AppPill(
                            kind?.label ?? '镜像',
                            tone: AppTone.success,
                            icon: Icons.check_circle_outline_rounded,
                          ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                if (_recoveryDir != null) ...[
                  AppSectionLabel('REC 恢复'),
                  AppCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          'REC 镜像已下载：${p.basename(_recoveryDir!.path)}',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                        const SizedBox(height: AppSpacing.sm),
                        DropdownButtonFormField<String>(
                          initialValue: _recoveryPartition?.id,
                          isExpanded: true,
                          isDense: true,
                          decoration: const InputDecoration(
                            labelText: '写入 ESP / FAT32 分区（不会格式化）',
                            isDense: true,
                          ),
                          items: [
                            for (final partition in _recoveryPartitions)
                              DropdownMenuItem(
                                value: partition.id,
                                child: Text(partition.displayName),
                              ),
                          ],
                          onChanged: _recoveryBusy
                              ? null
                              : (value) => setState(() {
                                    _recoveryPartition = _recoveryPartitions
                                        .where((item) => item.id == value)
                                        .firstOrNull;
                                  }),
                        ),
                        const SizedBox(height: AppSpacing.sm),
                        Align(
                          alignment: Alignment.centerRight,
                          child: FilledButton.icon(
                            onPressed:
                                _recoveryBusy || _recoveryPartition == null
                                    ? null
                                    : _writeRecovery,
                            icon: const Icon(
                              Icons.save_rounded,
                              size: 17,
                            ),
                            label: const Text('写入 REC 到分区'),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                ],
                AppSectionLabel(
                  '目标 U 盘',
                  trailing: TextButton.icon(
                    onPressed: _loadingDisks ? null : _loadDisks,
                    icon: _loadingDisks
                        ? const SizedBox(
                            width: 12,
                            height: 12,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.refresh_rounded, size: 16),
                    label: Text(_loadingDisks ? '刷新中…' : '刷新'),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.surface,
                    borderRadius: BorderRadius.circular(AppRadius.md),
                    border: Border.all(color: palette.hairline),
                  ),
                  child: _disks.isEmpty
                      ? const Text('没有检测到 USB 磁盘，请插入 U 盘后刷新。')
                      : DropdownButtonFormField<String>(
                          initialValue: _disk?.id,
                          isDense: true,
                          decoration: const InputDecoration(
                            labelText: '选择要写入的磁盘（会清空整个磁盘）',
                            border: OutlineInputBorder(),
                            isDense: true,
                          ),
                          items: [
                            for (final disk in _disks)
                              DropdownMenuItem(
                                value: disk.id,
                                child: Text(
                                  disk.displayName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                          ],
                          onChanged: _writing
                              ? null
                              : (value) => setState(() {
                                    _disk = _disks
                                        .where((item) => item.id == value)
                                        .firstOrNull;
                                  }),
                        ),
                ),
                if (_offlinePkg != null) ...[
                  AppSectionLabel(
                    '离线安装盘（PKG 原样写入）',
                    trailing: TextButton(
                      onPressed: _creatingMedia
                          ? null
                          : () => setState(() => _offlinePkg = null),
                      child: const Text('移除'),
                    ),
                  ),
                  AppCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            const AppPill('PKG', tone: AppTone.accent),
                            const SizedBox(width: AppSpacing.sm),
                            Expanded(
                              child: Text(
                                _offlinePkgLabel.isEmpty
                                    ? p.basename(_offlinePkg!.path)
                                    : '$_offlinePkgLabel · '
                                        '${p.basename(_offlinePkg!.path)}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            Text(
                              _formatBytes(_offlinePkg!.lengthSync()),
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Windows 不把 PKG 转成 DMG：改为 GPT 双分区，'
                          'FAT32 放 OpenCore 与 Recovery，ExFAT 放安装包。',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: AppSpacing.sm),
                        Row(
                          children: [
                            Icon(
                              Icons.folder_open_rounded,
                              size: 16,
                              color: palette.accent,
                            ),
                            const SizedBox(width: AppSpacing.xs),
                            Expanded(
                              child: Text(
                                _offlineEfi == null
                                    ? '未选择引导 EFI（必填）'
                                    : _offlineEfi!.path,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: monoStyle(context),
                              ),
                            ),
                            TextButton(
                              onPressed:
                                  _creatingMedia ? null : _pickOfflineEfi,
                              child: Text(
                                _offlineEfi == null ? '选择 EFI' : '更换 EFI',
                              ),
                            ),
                          ],
                        ),
                        Text(
                          _offlinePkgLegacyRecovery
                              ? 'Recovery：该版本需旧版引导，制作时自动下载 Monterey Recovery'
                              : _recoveryDir != null
                                  ? 'Recovery：使用已下载的 ${p.basename(_recoveryDir!.path)}'
                                  : _offlinePkgOnline != null
                                      ? 'Recovery：制作时自动通过 macrecovery 下载'
                                      : 'Recovery：无可用参数，将只写入 EFI 与安装包',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                        if (_creatingMedia) ...[
                          const SizedBox(height: AppSpacing.sm),
                          LinearProgressIndicator(
                            value: _mediaProgress,
                            minHeight: 4,
                          ),
                          const SizedBox(height: 4),
                          Text(
                            _mediaStage.isEmpty ? '制作中…' : _mediaStage,
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                        const SizedBox(height: AppSpacing.sm),
                        Align(
                          alignment: Alignment.centerRight,
                          child: FilledButton.icon(
                            onPressed: _creatingMedia ||
                                    _disk == null ||
                                    _offlineEfi == null
                                ? null
                                : _createOfflineMedia,
                            icon: const Icon(
                              Icons.usb_rounded,
                              size: 17,
                            ),
                            label: const Text('制作双分区安装盘'),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                ],
                AppSectionLabel(
                  '镜像来源',
                  trailing: TextButton(
                    onPressed: _writing
                        ? null
                        : () => setState(() => _localSource = !_localSource),
                    child: Text(_localSource ? '改用已下载镜像' : '改用本地文件'),
                  ),
                ),
                if (!_localSource)
                  _buildFlashSourceList(context)
                else
                  DropTarget(
                    onDragDone: (details) {
                      if (details.files.isEmpty || _writing) return;
                      setState(
                        () => _sourceFile = File(details.files.first.path),
                      );
                    },
                    onDragEntered: (_) => setState(() {}),
                    onDragExited: (_) => setState(() {}),
                    child: Container(
                      padding: const EdgeInsets.all(AppSpacing.lg),
                      decoration: BoxDecoration(
                        color: palette.surfaceMuted.withValues(alpha: 0.35),
                        borderRadius: BorderRadius.circular(AppRadius.md),
                        border: Border.all(
                          color: palette.hairline,
                          style: BorderStyle.solid,
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              Icon(Icons.file_open_outlined,
                                  size: 18, color: palette.accent),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  image == null
                                      ? '拖入 .dmg / .iso / .img / .cdr / .rdr，或点右侧选择'
                                      : image.path,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: monoStyle(context),
                                ),
                              ),
                              TextButton(
                                onPressed: _writing ? null : _pickLocalSource,
                                child: const Text('选择文件'),
                              ),
                            ],
                          ),
                          if (image != null && kind != null) ...[
                            const SizedBox(height: 4),
                            Text(
                              '${kind.label} · ${kind.description} · '
                              '${(image.lengthSync() / (1024 * 1024)).toStringAsFixed(0)} MB',
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                if (kind == ImageKind.dmg) ...[
                  const SizedBox(height: AppSpacing.sm),
                  const AppInfoBanner(
                    title: 'DMG 需要先转换',
                    message: 'Windows 需要 dmg2img.exe（放在程序目录或 PATH）；'
                        'macOS 会用系统自带 hdiutil 自动转换。',
                    tone: AppTone.warning,
                    icon: Icons.transform_rounded,
                  ),
                ],
                if (kind == ImageKind.rdr) ...[
                  const SizedBox(height: AppSpacing.sm),
                  Container(
                    padding: const EdgeInsets.all(AppSpacing.md),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.surface,
                      borderRadius: BorderRadius.circular(AppRadius.md),
                      border: Border.all(color: palette.hairline),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _rDrivePath == null
                              ? '未检测到 R-Drive Image（.rdr 需要先安装）'
                              : 'R-Drive：$_rDrivePath',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 6),
                        SizedBox(
                          width: 200,
                          child: TextFormField(
                            initialValue: _rdrSource,
                            decoration: const InputDecoration(
                              labelText: '镜像内源分区（如 1:1）',
                              border: OutlineInputBorder(),
                              isDense: true,
                            ),
                            onChanged: (value) => _rdrSource = value,
                          ),
                        ),
                        if (_rDrivePath == null)
                          TextButton(
                            onPressed: () async {
                              final opened = await RDriveService.launchGui();
                              if (!opened) {
                                showToast('未找到 R-Drive Image，请先安装');
                              }
                            },
                            child: const Text('打开 R-Drive Image'),
                          ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: AppSpacing.lg),
                if (_writing) ...[
                  LinearProgressIndicator(value: _writeProgress),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          _writeStage,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                      TextButton(
                        onPressed: () =>
                            setState(() => _cancelRequested = true),
                        child: const Text('取消'),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.sm),
                ],
                Align(
                  alignment: Alignment.centerRight,
                  child: FilledButton.icon(
                    onPressed: _writing ||
                            !UsbWriterCapability.supported ||
                            image == null ||
                            _disk == null
                        ? null
                        : _startWrite,
                    icon: const Icon(Icons.playlist_add_rounded, size: 18),
                    label: Text(_writing ? '正在写入…' : '开始写入'),
                    style: const ButtonStyle(
                      minimumSize: WidgetStatePropertyAll(Size(150, 40)),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class UsbWriterCapability {
  static bool get supported =>
      UsbDiskService.isSupported && ImageWriterService.canWriteRaw;

  static String get label => supported ? '可写入' : '仅支持查看';
}

enum _MacSourceType {
  offline('离线安装包', Icons.inventory_2_outlined),
  online('在线恢复', Icons.cloud_download_rounded),
  recovery('恢复版', Icons.archive_outlined);

  const _MacSourceType(this.label, this.icon);

  final String label;
  final IconData icon;
}

class _ManagedImage {
  const _ManagedImage({
    required this.entry,
    required this.release,
    required this.version,
    required this.type,
    required this.format,
  });

  final LibraryMediaEntry entry;
  final MacOsRelease? release;
  final MacOsVersion? version;
  final _MacSourceType? type;
  final String format;

  String get typeLabel {
    final value = type;
    if (value != null) return value.label;
    return switch (format) {
      'REC' => '在线恢复',
      'RDR' => '恢复版',
      'PKG' || 'DMG' => '离线安装包',
      _ => '镜像',
    };
  }

  String get title {
    final currentRelease = release;
    final currentVersion = version;
    if (currentRelease != null && currentVersion != null) {
      return '${currentRelease.name} ${currentVersion.version}';
    }
    if (currentRelease != null) return currentRelease.name;
    return _ImagesPageState._friendlyName(entry.name);
  }

  String get versionText {
    final currentVersion = version;
    if (currentVersion == null) return title;
    return currentVersion.build.isEmpty
        ? currentVersion.version
        : '${currentVersion.version} (${currentVersion.build})';
  }

  String get dateText {
    final date = version?.date ?? '';
    if (date.isNotEmpty) return date;
    final modified = entry.modified;
    String two(int value) => value.toString().padLeft(2, '0');
    return '${modified.year}-${two(modified.month)}-${two(modified.day)}';
  }
}

class _ManagedGroup {
  const _ManagedGroup({
    required this.id,
    required this.name,
    required this.major,
    required this.accent,
    required this.iconAsset,
    required this.release,
    required this.images,
  });

  final String id;
  final String name;
  final String major;
  final String accent;
  final String? iconAsset;
  final MacOsRelease? release;
  final List<_ManagedImage> images;
}

class _MacVersionBadge extends StatelessWidget {
  const _MacVersionBadge({
    required this.label,
    required this.accent,
    this.iconAsset,
  });

  final String label;
  final Color accent;
  final String? iconAsset;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final asset = iconAsset?.trim() ?? '';
    if (asset.isNotEmpty) {
      return SizedBox(
        width: 46,
        height: 46,
        child: Image.asset(
          asset,
          fit: BoxFit.contain,
          filterQuality: FilterQuality.high,
          errorBuilder: (_, __, ___) => _fallback(theme),
        ),
      );
    }
    return _fallback(theme);
  }

  Widget _fallback(ThemeData theme) {
    final dark = theme.brightness == Brightness.dark;
    return Container(
      width: 46,
      height: 46,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            accent.withValues(alpha: dark ? 0.85 : 1),
            Color.lerp(accent, Colors.black, 0.4) ?? accent,
          ],
        ),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.laptop_mac_rounded, size: 17, color: Colors.white),
          const SizedBox(height: 1),
          Text(
            label,
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.fade,
            style: theme.textTheme.labelSmall?.copyWith(
              color: Colors.white,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.2,
            ),
          ),
        ],
      ),
    );
  }
}
