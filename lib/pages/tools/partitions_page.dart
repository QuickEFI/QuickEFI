import 'package:flutter/material.dart';
import 'package:oktoast/oktoast.dart';
import 'package:quickefi/pages/shared/widgets/app_frame.dart';
import 'package:quickefi/pages/shared/widgets/app_ui.dart';
import 'package:quickefi/utils/app_design.dart';
import 'package:quickefi/utils/device_util.dart';
import 'package:quickefi/utils/file_util.dart';
import 'package:quickefi/utils/platform/elevation_service.dart';
import 'package:quickefi/utils/storage/partition_service.dart';

/// 分区挂载：列出 ESP/EFI 分区，挂载、打开、卸载。
class PartitionsPage extends StatefulWidget {
  const PartitionsPage({super.key, this.embedded = false});

  final bool embedded;

  @override
  State<PartitionsPage> createState() => _PartitionsPageState();
}

class _PartitionsPageState extends State<PartitionsPage> {
  List<DiskPartition> _partitions = const [];
  bool _loading = false;
  bool _elevated = true;
  final Map<String, String> _mountPoints = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (_loading) return;
    setState(() => _loading = true);
    try {
      final partitions = await PartitionService.list();
      final elevated = await PartitionService.isElevated();
      if (!mounted) return;
      setState(() {
        _partitions = partitions;
        _elevated = elevated;
        for (final partition in partitions) {
          if (partition.mounted) {
            _mountPoints[partition.id] = partition.mountPath;
          }
        }
      });
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _mount(DiskPartition partition) async {
    if (!await ElevationService.ensureElevated()) return;
    final path = await PartitionService.mount(partition);
    if (!mounted) return;
    if (path.isEmpty) {
      showToast('挂载失败，请确认以管理员身份运行');
      return;
    }
    setState(() => _mountPoints[partition.id] = path);
    showToast('已挂载到 $path');
  }

  Future<void> _unmount(DiskPartition partition) async {
    if (!await ElevationService.ensureElevated()) return;
    final ok = await PartitionService.unmount(partition);
    if (!mounted) return;
    if (ok) {
      setState(() => _mountPoints.remove(partition.id));
      showToast('已卸载');
    } else {
      showToast('卸载失败');
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);

    return AppPageShell(
      title: '分区挂载',
      icon: Icons.storage_rounded,
      showHeader: !widget.embedded,
      trailing: TextButton.icon(
        onPressed: _loading ? null : _load,
        icon: _loading
            ? const SizedBox(
                width: 12,
                height: 12,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : const Icon(Icons.refresh_rounded, size: 16),
        label: Text(_loading ? '读取中…' : '刷新'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.pageGutter,
          0,
          AppSpacing.pageGutter,
          AppSpacing.xxl,
        ),
        children: [
          const SizedBox(height: AppSpacing.md),
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: AppLayout.pageMaxWidth),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (!Device.isWindows && !Device.isMacOS)
                    const AppInfoBanner(
                      title: '当前系统不支持',
                      message: '分区枚举与挂载暂只在 Windows / macOS 提供。',
                      tone: AppTone.warning,
                      icon: Icons.info_outline_rounded,
                    ),
                  if (Device.isWindows && !_elevated)
                    const AppInfoBanner(
                      title: '需要管理员权限',
                      message: '挂载 ESP 需要管理员权限；未提权时只能查看已挂载的分区。',
                      tone: AppTone.warning,
                      icon: Icons.shield_outlined,
                    ),
                  if (_partitions.isEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: AppSpacing.lg),
                      child: AppEmptyState(
                        icon: Icons.storage_outlined,
                        title: '没有找到 ESP/EFI 分区',
                        message: '确认磁盘使用 GPT 分区表，或点击刷新重新枚举。',
                        actions: [
                          FilledButton.icon(
                            onPressed: _load,
                            icon: const Icon(Icons.refresh_rounded, size: 18),
                            label: const Text('重新枚举'),
                          ),
                        ],
                      ),
                    )
                  else
                    Container(
                      margin: const EdgeInsets.only(top: AppSpacing.md),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.surface,
                        borderRadius: BorderRadius.circular(AppRadius.md),
                        border: Border.all(color: palette.hairline),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: Column(
                        children: [
                          for (final partition in _partitions)
                            ListTile(
                              dense: true,
                              leading: Icon(
                                Icons.save_outlined,
                                size: 18,
                                color: partition.mounted
                                    ? palette.accent
                                    : theme.colorScheme.onSurfaceVariant,
                              ),
                              title: Text(partition.displayName),
                              subtitle: Text(
                                _mountPoints[partition.id]?.isNotEmpty == true
                                    ? '已挂载：${_mountPoints[partition.id]}'
                                    : '未挂载',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: monoStyle(context),
                              ),
                              trailing: Wrap(
                                spacing: AppSpacing.xs,
                                children: [
                                  if (_mountPoints[partition.id]?.isNotEmpty ==
                                      true) ...[
                                    TextButton(
                                      onPressed: () =>
                                          FileUtils.revealInFileExplorer(
                                        _mountPoints[partition.id]!,
                                      ),
                                      child: const Text('打开'),
                                    ),
                                    TextButton(
                                      onPressed: () => _unmount(partition),
                                      child: const Text('卸载'),
                                    ),
                                  ] else
                                    FilledButton(
                                      onPressed: () => _mount(partition),
                                      child: const Text('挂载'),
                                    ),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
