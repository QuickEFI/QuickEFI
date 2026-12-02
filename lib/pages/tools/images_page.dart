import 'dart:io';

import 'package:desktop_drop/desktop_drop.dart';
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
import 'package:quickefi/utils/image/image_download_service.dart';
import 'package:quickefi/utils/image/image_market.dart';
import 'package:quickefi/utils/image/mac_recovery_service.dart';
import 'package:quickefi/utils/storage/partition_service.dart';
import 'package:quickefi/utils/image/image_writer_service.dart';
import 'package:quickefi/utils/image/r_drive_service.dart';
import 'package:quickefi/utils/image/usb_disk_service.dart';
import 'package:quickefi/utils/platform/elevation_service.dart';
import 'package:quickefi/utils/remote/remote_index_service.dart';
import 'package:quickefi/utils/theme.dart';

/// 镜像管理：下载安装镜像，或把镜像写入 U 盘。
class ImagesPage extends StatefulWidget {
  const ImagesPage({super.key});

  @override
  State<ImagesPage> createState() => _ImagesPageState();
}

class _ImagesPageState extends State<ImagesPage>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 2, vsync: this);

  // 下载
  List<ImageMarketEntry> _market = const [];
  ImageKind? _filter;
  String _query = '';
  bool _loadingMarket = false;
  String? _marketError;
  String? _downloadingId;
  double? _downloadProgress;
  List<File> _downloaded = const [];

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
  List<MacRecoveryEntry> _recoveryEntries = const [];
  MacRecoveryEntry? _recoveryEntry;
  Directory? _recoveryDir;
  bool _recoveryBusy = false;
  List<DiskPartition> _recoveryPartitions = const [];
  DiskPartition? _recoveryPartition;

  @override
  void initState() {
    super.initState();
    _loadDownloaded();
    _loadRecoveryEntries();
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

  Future<void> _loadDownloaded() async {
    final files = await ImageDownloadService.listDownloaded();
    if (mounted) setState(() => _downloaded = files);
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

  Future<void> _loadMarket() async {
    if (_loadingMarket) return;
    final url = context.read<AppTheme>().imageIndexUrl.trim();
    if (url.isEmpty) {
      setState(() => _marketError = '尚未设置镜像列表 URL');
      return;
    }
    setState(() {
      _loadingMarket = true;
      _marketError = null;
    });
    try {
      final index = await RemoteIndexService.fetchImageIndex(url);
      if (!mounted) return;
      setState(() => _market = index.images);
    } catch (error) {
      if (mounted) setState(() => _marketError = '$error');
    } finally {
      if (mounted) setState(() => _loadingMarket = false);
    }
  }

  Future<void> _download(ImageMarketEntry entry) async {
    if (_downloadingId != null) return;
    setState(() {
      _downloadingId = entry.id;
      _downloadProgress = null;
    });
    try {
      final file = await ImageDownloadService.download(
        entry,
        onProgress: (fraction, received, total) {
          if (!mounted) return;
          setState(() => _downloadProgress = fraction);
        },
      );
      if (entry.sha256.trim().isNotEmpty) {
        final ok = await ImageDownloadService.verify(file, entry.sha256);
        if (!ok) {
          await file.delete();
          throw StateError('sha256 校验失败，已删除下载文件');
        }
      }
      await _loadDownloaded();
      if (mounted) showToast('已下载 ${p.basename(file.path)}');
    } catch (error) {
      if (mounted) showToast('下载失败：$error');
    } finally {
      if (mounted) {
        setState(() {
          _downloadingId = null;
          _downloadProgress = null;
        });
      }
    }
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

  Future<void> _burnMarketEntry(ImageMarketEntry entry) async {
    File? file;
    for (final item in _downloaded) {
      if (p.basename(item.path) == entry.fileName) {
        file = item;
        break;
      }
    }
    if (file == null) {
      await _download(entry);
      for (final item in _downloaded) {
        if (p.basename(item.path) == entry.fileName) {
          file = item;
          break;
        }
      }
    }
    if (file == null) {
      if (mounted) showToast('镜像尚未下载完成');
      return;
    }
    if (!mounted) return;
    _useForFlash(file);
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

  Future<void> _loadRecoveryEntries() async {
    try {
      final entries = await MacRecoveryService.loadEntries();
      if (!mounted) return;
      setState(() {
        _recoveryEntries = entries;
        _recoveryEntry ??= entries.isEmpty
            ? null
            : entries.lastWhere(
                (entry) => !entry.diagnostics,
                orElse: () => entries.last,
              );
      });
    } catch (_) {}
  }

  Future<void> _loadRecoveryPartitions() async {
    final partitions = await PartitionService.list();
    if (!mounted) return;
    setState(() {
      _recoveryPartitions = partitions
          .where((item) =>
              item.isEsp ||
              item.fileSystem.toUpperCase().contains('FAT'))
          .toList();
      _recoveryPartition ??= _recoveryPartitions.isEmpty
          ? null
          : _recoveryPartitions.first;
    });
  }

  Future<void> _downloadRecovery() async {
    final entry = _recoveryEntry;
    if (entry == null || _recoveryBusy) return;
    setState(() => _recoveryBusy = true);
    try {
      final directory = await MacRecoveryService.download(
        entry,
        onStage: (stage) {},
      );
      if (!mounted) return;
      setState(() {
        _recoveryDir = directory;
        _localSource = false;
        _sourceFile = null;
      });
      await _loadRecoveryPartitions();
      if (mounted) showToast('REC 恢复镜像已下载');
    } catch (error) {
      if (mounted) showToast('REC 下载失败：$error');
    } finally {
      if (mounted) setState(() => _recoveryBusy = false);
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
      _localSource = true;
    });
    _tabs.animateTo(1);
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
        tone: UsbWriterCapability.supported
            ? AppTone.success
            : AppTone.warning,
      ),
      tabs: AppTabs(
        variant: AppTabVariant.underline,
        controller: _tabs,
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.pageGutter,
        ),
        tabs: const [
          Tab(text: '镜像下载'),
          Tab(text: '镜像烧录'),
        ],
      ),
      body: TabBarView(
        controller: _tabs,
        children: [
          _buildDownloadTab(context),
          _buildFlashTab(context),
        ],
      ),
    );
  }

  // --- 下载 TAB -------------------------------------------------------------

  Widget _buildDownloadTab(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);
    final url = context.watch<AppTheme>().imageIndexUrl.trim();
    final filtered = _market.where((entry) {
      if (_filter != null && entry.kind != _filter) return false;
      final query = _query.trim().toLowerCase();
      if (query.isEmpty) return true;
      return entry.name.toLowerCase().contains(query) ||
          entry.id.toLowerCase().contains(query) ||
          entry.version.toLowerCase().contains(query);
    }).toList();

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
                      child: Text(
                        url.isEmpty ? '未设置镜像列表 URL（偏好设置 → 资源源）' : url,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: monoStyle(context).copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                    TextButton.icon(
                      onPressed: _loadingMarket ? null : _loadMarket,
                      icon: _loadingMarket
                          ? const SizedBox(
                              width: 12,
                              height: 12,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.cloud_download_rounded, size: 16),
                      label: Text(_loadingMarket ? '读取中…' : '读取列表'),
                    ),
                    TextButton(
                      onPressed: () async {
                        final dir = await ImageDownloadService.root();
                        FileUtils.revealInFileExplorer(dir.path);
                      },
                      child: const Text('打开下载目录'),
                    ),
                  ],
                ),
                if (_marketError != null) ...[
                  const SizedBox(height: AppSpacing.sm),
                  AppInfoBanner(
                    title: '读取失败',
                    message: _marketError!,
                    tone: AppTone.danger,
                    icon: Icons.error_outline_rounded,
                  ),
                ],
                const SizedBox(height: AppSpacing.sm),
                Wrap(
                  spacing: AppSpacing.xs,
                  runSpacing: AppSpacing.xs,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    ChoiceChip(
                      label: const Text('全部'),
                      selected: _filter == null,
                      onSelected: (_) => setState(() => _filter = null),
                    ),
                    for (final kind in ImageKind.values)
                      ChoiceChip(
                        label: Text(kind.label),
                        selected: _filter == kind,
                        onSelected: (_) => setState(() => _filter = kind),
                      ),
                    SizedBox(
                      width: 240,
                      child: TextField(
                        decoration: const InputDecoration(
                          isDense: true,
                          hintText: '搜索名称或版本',
                          prefixIcon: Icon(Icons.search_rounded, size: 16),
                          border: OutlineInputBorder(),
                        ),
                        onChanged: (value) => setState(() => _query = value),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.md),
                _buildRecoveryCard(context),
                const SizedBox(height: AppSpacing.md),
                if (_downloaded.isNotEmpty) ...[
                  const AppSectionLabel('已下载'),
                  Container(
                    decoration: BoxDecoration(
                      color: theme.colorScheme.surface,
                      borderRadius: BorderRadius.circular(AppRadius.md),
                      border: Border.all(color: palette.hairline),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: Column(
                      children: [
                        for (final file in _downloaded)
                          ListTile(
                            dense: true,
                            leading:
                                const Icon(Icons.disc_full_rounded, size: 18),
                            title: Text(
                              p.basename(file.path),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            subtitle: Text(
                              '${ImageDownloadService.kindOf(file.path).label} · '
                              '${(file.lengthSync() / (1024 * 1024)).toStringAsFixed(0)} MB',
                            ),
                            trailing: Wrap(
                              spacing: AppSpacing.xs,
                              children: [
                                TextButton(
                                  onPressed: () => _useForFlash(file),
                                  child: const Text('用于烧录'),
                                ),
                                IconButton(
                                  tooltip: '删除',
                                  onPressed: () async {
                                    await file.delete();
                                    await _loadDownloaded();
                                  },
                                  icon: const Icon(Icons.delete_outline_rounded,
                                      size: 17),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                ],
                AppSectionLabel('镜像列表（${filtered.length}）'),
                if (_market.isEmpty)
                  AppEmptyState(
                    icon: Icons.cloud_download_outlined,
                    title: '还没有镜像列表',
                    message: url.isEmpty
                        ? '先在偏好设置里填写镜像列表 URL。'
                        : '点击「读取列表」从服务器拉取可用镜像。',
                    actions: [
                      if (url.isNotEmpty)
                        FilledButton.icon(
                          onPressed: _loadMarket,
                          icon: const Icon(Icons.cloud_download_rounded,
                              size: 18),
                          label: const Text('读取列表'),
                        ),
                    ],
                  )
                else
                  for (final entry in filtered)
                    _MarketImageRow(
                      entry: entry,
                      downloading: _downloadingId == entry.id,
                      progress:
                          _downloadingId == entry.id ? _downloadProgress : null,
                      onDownload: () => _download(entry),
                      onBurn: () => _burnMarketEntry(entry),
                    ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildRecoveryCard(BuildContext context) {
    final theme = Theme.of(context);
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const AppPill('REC', tone: AppTone.accent),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  'OpenCore 恢复镜像',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              TextButton.icon(
                onPressed: _recoveryBusy ? null : _downloadRecovery,
                icon: _recoveryBusy
                    ? const SizedBox(
                        width: 13,
                        height: 13,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.download_rounded, size: 17),
                label: Text(_recoveryBusy ? '下载中…' : '下载 REC'),
              ),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            '无需提供镜像 URL，直接通过 macrecovery 从 Apple 下载；写入时选择 ESP 或任意 FAT32 分区，不格式化 U 盘。',
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          if (_recoveryEntries.isEmpty)
            const Text('未读取到 macrecovery 版本列表')
          else
            DropdownButtonFormField<MacRecoveryEntry>(
              initialValue: _recoveryEntry,
              isExpanded: true,
              isDense: true,
              decoration: const InputDecoration(
                labelText: 'macOS 版本',
                isDense: true,
              ),
              items: [
                for (final entry in _recoveryEntries)
                  DropdownMenuItem(
                    value: entry,
                    child: Text(entry.displayLabel),
                  ),
              ],
              onChanged: _recoveryBusy
                  ? null
                  : (value) => setState(() => _recoveryEntry = value),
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
                            onPressed: _recoveryBusy || _recoveryPartition == null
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
                  Container(
                    decoration: BoxDecoration(
                      color: theme.colorScheme.surface,
                      borderRadius: BorderRadius.circular(AppRadius.md),
                      border: Border.all(color: palette.hairline),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: Column(
                      children: [
                        if (_downloaded.isEmpty)
                          const ListTile(
                            dense: true,
                            title: Text('还没有已下载的镜像'),
                            subtitle: Text('先到「镜像下载」下载，或改用本地文件。'),
                          )
                        else
                          for (final file in _downloaded)
                            RadioGroup<String>(
                              groupValue: image?.path,
                              onChanged: _writing
                                  ? (_) {}
                                  : (value) => setState(
                                        () => _sourceFile =
                                            value == null ? null : File(value),
                                      ),
                              child: RadioListTile<String>(
                                value: file.path,
                                title: Text(
                                  p.basename(file.path),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                subtitle: Text(
                                  '${ImageDownloadService.kindOf(file.path).label} · '
                                  '${(file.lengthSync() / (1024 * 1024)).toStringAsFixed(0)} MB',
                                ),
                                dense: true,
                              ),
                            ),
                      ],
                    ),
                  )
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

class _MarketImageRow extends StatelessWidget {
  const _MarketImageRow({
    required this.entry,
    required this.downloading,
    required this.progress,
    required this.onDownload,
    required this.onBurn,
  });

  final ImageMarketEntry entry;
  final bool downloading;
  final double? progress;
  final VoidCallback onDownload;
  final VoidCallback onBurn;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);
    return Container(
      margin: const EdgeInsets.only(bottom: AppSpacing.sm),
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: palette.hairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              AppPill(entry.kind.label, tone: AppTone.neutral),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      entry.name.isEmpty ? entry.id : entry.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      [
                        if (entry.version.trim().isNotEmpty) entry.version,
                        entry.sizeText,
                        if (entry.notes.trim().isNotEmpty) entry.notes,
                      ].join(' · '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              OutlinedButton.icon(
                onPressed: downloading ? null : onBurn,
                icon: const Icon(Icons.local_fire_department_outlined, size: 17),
                label: const Text('烧录'),
              ),
              const SizedBox(width: AppSpacing.xs),
              FilledButton.icon(
                onPressed: downloading ? null : onDownload,
                icon: downloading
                    ? const SizedBox(
                        width: 13,
                        height: 13,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.download_rounded, size: 17),
                label: Text(downloading ? '下载中…' : '下载'),
              ),
            ],
          ),
          if (downloading) ...[
            const SizedBox(height: AppSpacing.sm),
            LinearProgressIndicator(value: progress),
          ],
        ],
      ),
    );
  }
}
