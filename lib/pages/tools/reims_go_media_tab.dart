import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:quickefi/pages/shared/widgets/app_card.dart';
import 'package:quickefi/pages/shared/widgets/app_frame.dart';
import 'package:quickefi/pages/shared/widgets/app_ui.dart';
import 'package:quickefi/pages/tools/reims_go_page.dart';
import 'package:quickefi/utils/app_design.dart';
import 'package:quickefi/utils/reims/reims_go_service.dart';

/// 第二个 Tab：镜像（macOS 安装器）管理。
class ReimsGoMediaTab extends StatefulWidget {
  const ReimsGoMediaTab({
    super.key,
    required this.controller,
    required this.onOpenInstall,
  });

  final ReimsGoController controller;
  final VoidCallback onOpenInstall;

  @override
  State<ReimsGoMediaTab> createState() => _ReimsGoMediaTabState();
}

class _ReimsGoMediaTabState extends State<ReimsGoMediaTab> {
  bool _requested = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final controller = widget.controller;
    if (_requested || !controller.hasClient) return;
    _requested = true;
    if (controller.cachedInstallers.isEmpty &&
        controller.installers.isEmpty &&
        !controller.loadingInstallers) {
      controller.loadInstallers();
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;

    return AppPageContent(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!controller.hasClient)
            AppCard(
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.xl),
              child: AppEmptyState(
                icon: Icons.extension_off_outlined,
                title: '尚未安装 Reims-Go 组件',
                message: '镜像由 Reims-Go 从 Apple 官方目录读取，先安装客户端与运行时。',
                actions: [
                  FilledButton.icon(
                    onPressed: widget.onOpenInstall,
                    icon: const Icon(Icons.settings_suggest_outlined, size: 17),
                    label: const Text('去安装组件'),
                  ),
                ],
              ),
            )
          else ...[
            _MediaHeader(controller: controller),
            const SizedBox(height: AppSpacing.md),
            if (controller.lastError != null) ...[
              AppInfoBanner(
                message: controller.lastError!,
                tone: AppTone.danger,
                icon: Icons.error_outline_rounded,
              ),
              const SizedBox(height: AppSpacing.md),
            ],
            if (controller.mediaNotice != null) ...[
              AppInfoBanner(
                message: controller.mediaNotice!,
                tone: AppTone.success,
                icon: Icons.check_circle_outline,
              ),
              const SizedBox(height: AppSpacing.md),
            ],
            const AppSectionLabel('已下载的镜像'),
            _CachedList(controller: controller),
            const SizedBox(height: AppSpacing.lg),
            const AppSectionLabel('Apple 提供的安装器'),
            _AvailableList(controller: controller),
            if (controller.installerDownloading) ...[
              const SizedBox(height: AppSpacing.md),
              _DownloadProgress(controller: controller),
            ],
          ],
        ],
      ),
    );
  }
}

class _MediaHeader extends StatelessWidget {
  const _MediaHeader({required this.controller});

  final ReimsGoController controller;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        Text('镜像', style: theme.textTheme.titleMedium),
        const SizedBox(width: AppSpacing.sm),
        Text(
          '${controller.cachedInstallers.length} 个已下载',
          style: theme.textTheme.labelSmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const Spacer(),
        if (controller.loadingInstallers)
          const Padding(
            padding: EdgeInsets.only(right: AppSpacing.sm),
            child: SizedBox(
              width: 14,
              height: 14,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
          ),
        TextButton.icon(
          onPressed: () => context.go('/tools/images'),
          icon: const Icon(Icons.inventory_2_outlined, size: 16),
          label: const Text('镜像管理'),
        ),
        TextButton.icon(
          onPressed:
              controller.loadingInstallers || controller.installerDownloading
                  ? null
                  : () => controller.loadInstallers(refresh: true),
          icon: const Icon(Icons.refresh_rounded, size: 16),
          label: Text(controller.installers.isEmpty ? '读取列表' : '刷新列表'),
        ),
      ],
    );
  }
}

class _CachedList extends StatelessWidget {
  const _CachedList({required this.controller});

  final ReimsGoController controller;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);

    if (controller.cachedInstallers.isEmpty) {
      return AppCard(
        child: Row(
          children: [
            Icon(
              Icons.inventory_2_outlined,
              size: 18,
              color: theme.colorScheme.onSurfaceVariant,
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Text(
                '还没有下载镜像。下载后可以离线安装系统，也可以重复使用。',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          ],
        ),
      );
    }

    return AppCard(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
      child: Column(
        children: [
          for (var index = 0;
              index < controller.cachedInstallers.length;
              index++) ...[
            if (index > 0) Divider(height: 1, color: palette.hairline),
            _CachedRow(
              controller: controller,
              item: controller.cachedInstallers[index],
            ),
          ],
        ],
      ),
    );
  }
}

class _CachedRow extends StatelessWidget {
  const _CachedRow({required this.controller, required this.item});

  final ReimsGoController controller;
  final ReimsCachedInstaller item;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.sm,
      ),
      child: Row(
        children: [
          AppIconBadge(icon: Icons.album_outlined, size: 34),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall,
                ),
                Text(
                  item.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          AppPill(item.size, tone: AppTone.neutral),
          const SizedBox(width: AppSpacing.xs),
          IconButton(
            tooltip: '删除镜像',
            onPressed: controller.busy
                ? null
                : () => _confirmDelete(context, controller, item),
            icon: const Icon(Icons.delete_outline_rounded, size: 18),
          ),
        ],
      ),
    );
  }
}

class _AvailableList extends StatelessWidget {
  const _AvailableList({required this.controller});

  final ReimsGoController controller;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);

    if (controller.installers.isEmpty) {
      return AppCard(
        child: Row(
          children: [
            Icon(
              Icons.cloud_outlined,
              size: 18,
              color: theme.colorScheme.onSurfaceVariant,
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Text(
                controller.loadingInstallers
                    ? '正在读取 Apple 的安装器目录…'
                    : '点「读取列表」获取 Apple 官方提供的 macOS 安装器。',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          ],
        ),
      );
    }

    return AppCard(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.md,
              vertical: AppSpacing.xs,
            ),
            child: Row(
              children: [
                Expanded(flex: 3, child: _HeaderText('版本')),
                Expanded(flex: 3, child: _HeaderText('构建')),
                Expanded(flex: 4, child: _HeaderText('系统')),
                Expanded(flex: 5, child: _HeaderText('发布时间')),
                Expanded(flex: 3, child: _HeaderText('大小')),
                const SizedBox(width: 88),
              ],
            ),
          ),
          Divider(height: 1, color: palette.hairline),
          for (var index = 0;
              index < controller.installers.length;
              index++) ...[
            if (index > 0) Divider(height: 1, color: palette.hairline),
            _AvailableRow(
              controller: controller,
              entry: controller.installers[index],
            ),
          ],
        ],
      ),
    );
  }
}

class _HeaderText extends StatelessWidget {
  const _HeaderText(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Text(
      text,
      style: theme.textTheme.labelSmall?.copyWith(
        color: theme.colorScheme.onSurfaceVariant,
      ),
    );
  }
}

class _AvailableRow extends StatelessWidget {
  const _AvailableRow({required this.controller, required this.entry});

  final ReimsGoController controller;
  final ReimsInstallerEntry entry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final body = theme.textTheme.bodySmall;
    final downloaded = controller.cachedInstallers.any(
      (item) =>
          item.title.toLowerCase().contains(entry.title.toLowerCase()) &&
          item.name.toLowerCase().contains(entry.version),
    );

    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.sm,
      ),
      child: Row(
        children: [
          Expanded(
            flex: 3,
            child: Text(
              entry.version,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: body?.copyWith(fontWeight: FontWeight.w600),
            ),
          ),
          Expanded(
            flex: 3,
            child: Text(
              entry.build,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: body,
            ),
          ),
          Expanded(
            flex: 4,
            child: Text(
              entry.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: body,
            ),
          ),
          Expanded(
            flex: 5,
            child: Text(
              entry.posted,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: body,
            ),
          ),
          Expanded(
            flex: 3,
            child: Text(
              entry.size,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: body,
            ),
          ),
          SizedBox(
            width: 88,
            child: downloaded
                ? const Center(
                    child: AppPill(
                      '已下载',
                      tone: AppTone.success,
                      icon: Icons.check_circle_outline,
                    ),
                  )
                : TextButton(
                    onPressed: controller.installerDownloading ||
                            controller.busy
                        ? null
                        : () => _confirmDownload(context, controller, entry),
                    child: const Text('下载'),
                  ),
          ),
        ],
      ),
    );
  }
}

class _DownloadProgress extends StatelessWidget {
  const _DownloadProgress({required this.controller});

  final ReimsGoController controller;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text('正在下载 ${controller.busyLabel ?? '镜像'}',
                  style: theme.textTheme.titleSmall),
              const Spacer(),
              Text(
                controller.progress == null
                    ? '准备中'
                    : '${(controller.progress! * 100).round()}%',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          LinearProgressIndicator(value: controller.progress),
          const SizedBox(height: AppSpacing.sm),
          Text(
            '安装器通常 12 ~ 18 GB，下载期间可以继续使用其它页面；'
            '关掉这个提示不会中断下载。',
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

Future<void> _confirmDownload(
  BuildContext context,
  ReimsGoController controller,
  ReimsInstallerEntry entry,
) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text('下载 ${entry.label}？'),
      content: Text(
        '约 ${entry.size}，保存在数据目录的 installers 下；'
        '下载完成后可以创建虚拟机并离线安装。',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(false),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(dialogContext).pop(true),
          child: const Text('开始下载'),
        ),
      ],
    ),
  );
  if (ok != true) return;
  if (!context.mounted) return;
  await runReimsAction(
      context, () => controller.downloadInstaller(entry.version));
}

Future<void> _confirmDelete(
  BuildContext context,
  ReimsGoController controller,
  ReimsCachedInstaller item,
) async {
  final palette = AppPalette.of(context);
  final ok = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('删除这个镜像？'),
      content: Text('${item.name}\n删除后需要重新下载才能使用。'),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(false),
          child: const Text('取消'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: palette.danger),
          onPressed: () => Navigator.of(dialogContext).pop(true),
          child: const Text('删除'),
        ),
      ],
    ),
  );
  if (ok != true) return;
  if (!context.mounted) return;
  await runReimsAction(context, () => controller.deleteInstaller(item.name));
}
