import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:oktoast/oktoast.dart';
import 'package:quickefi/pages/shared/widgets/app_card.dart';
import 'package:quickefi/pages/shared/widgets/app_frame.dart';
import 'package:quickefi/pages/shared/widgets/app_ui.dart';
import 'package:quickefi/pages/tools/reims_go_page.dart';
import 'package:quickefi/utils/app_design.dart';
import 'package:quickefi/utils/reims/reims_go_service.dart';

/// 第一个 Tab：虚拟机（Reims-Go 的 VM）列表与管理。
class ReimsGoVmsTab extends StatelessWidget {
  const ReimsGoVmsTab({
    super.key,
    required this.controller,
    required this.onOpenInstall,
  });

  final ReimsGoController controller;
  final VoidCallback onOpenInstall;

  @override
  Widget build(BuildContext context) {
    if (controller.loading &&
        controller.vms.isEmpty &&
        controller.runtimes.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }

    return AppPageContent(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!controller.ready)
            _NotReady(controller: controller, onOpenInstall: onOpenInstall)
          else ...[
            _VmHeader(controller: controller),
            const SizedBox(height: AppSpacing.md),
            if (controller.lastError != null) ...[
              AppInfoBanner(
                message: controller.lastError!,
                tone: AppTone.danger,
                icon: Icons.error_outline_rounded,
              ),
              const SizedBox(height: AppSpacing.md),
            ],
            if (controller.vms.isEmpty)
              AppCard(
                padding: const EdgeInsets.symmetric(vertical: AppSpacing.xl),
                child: AppEmptyState(
                  icon: Icons.desktop_windows_outlined,
                  title: '还没有虚拟机',
                  message: '选一个 macOS 版本创建虚拟机，首次启动会进入恢复模式安装系统。',
                  actions: [
                    FilledButton.icon(
                      onPressed: controller.busy
                          ? null
                          : () => _openCreate(context, controller),
                      icon: const Icon(Icons.add_rounded, size: 17),
                      label: const Text('新建虚拟机'),
                    ),
                    OutlinedButton.icon(
                      onPressed: onOpenInstall,
                      icon: const Icon(Icons.download_rounded, size: 17),
                      label: const Text('先下载镜像'),
                    ),
                  ],
                ),
              )
            else if (controller.vmView == ReimsVmView.cards)
              _VmCardGrid(controller: controller)
            else
              _VmListView(controller: controller),
          ],
        ],
      ),
    );
  }
}

class _NotReady extends StatelessWidget {
  const _NotReady({required this.controller, required this.onOpenInstall});

  final ReimsGoController controller;
  final VoidCallback onOpenInstall;

  @override
  Widget build(BuildContext context) {
    final missingClient = !controller.hasClient;
    return AppCard(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xl),
      child: AppEmptyState(
        icon:
            missingClient ? Icons.extension_off_outlined : Icons.memory_rounded,
        title: missingClient ? '尚未安装 Reims-Go 组件' : '还没有可用的运行时',
        message: missingClient
            ? '安装客户端与 QEMU 运行时之后，才能创建和启动虚拟机。'
            : '运行时包含 QEMU 与图形加速组件，安装后再回来创建虚拟机。',
        actions: [
          FilledButton.icon(
            onPressed: onOpenInstall,
            icon: const Icon(Icons.settings_suggest_outlined, size: 17),
            label: const Text('去安装组件'),
          ),
        ],
      ),
    );
  }
}

class _VmHeader extends StatelessWidget {
  const _VmHeader({required this.controller});

  final ReimsGoController controller;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);

    return Row(
      children: [
        Text('虚拟机', style: theme.textTheme.titleMedium),
        const SizedBox(width: AppSpacing.sm),
        Text(
          '${controller.vms.length} 台',
          style: theme.textTheme.labelSmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const Spacer(),
        Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadius.sm),
            border: Border.all(color: palette.hairline),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _ViewButton(
                icon: Icons.grid_view_rounded,
                tooltip: '卡片视图',
                selected: controller.vmView == ReimsVmView.cards,
                onPressed: () => controller.setVmView(ReimsVmView.cards),
              ),
              _ViewButton(
                icon: Icons.view_list_rounded,
                tooltip: '列表视图',
                selected: controller.vmView == ReimsVmView.list,
                onPressed: () => controller.setVmView(ReimsVmView.list),
              ),
            ],
          ),
        ),
        const SizedBox(width: AppSpacing.xs),
        IconButton(
          tooltip: '刷新',
          onPressed: controller.loading
              ? null
              : () {
                  controller.refresh();
                  controller.refreshScreenshots(force: true);
                },
          icon: const Icon(Icons.refresh_rounded, size: 18),
        ),
        const SizedBox(width: AppSpacing.xs),
        FilledButton.icon(
          onPressed:
              controller.busy ? null : () => _openCreate(context, controller),
          icon: const Icon(Icons.add_rounded, size: 17),
          label: const Text('新建虚拟机'),
        ),
      ],
    );
  }
}

class _ViewButton extends StatelessWidget {
  const _ViewButton({
    required this.icon,
    required this.tooltip,
    required this.selected,
    required this.onPressed,
  });

  final IconData icon;
  final String tooltip;
  final bool selected;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(AppRadius.sm),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          color: selected ? palette.accentStrong.withValues(alpha: 0.12) : null,
          child: Icon(
            icon,
            size: 17,
            color: selected
                ? palette.accentStrong
                : Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
      ),
    );
  }
}

// --- 卡片视图 --------------------------------------------------------------

class _VmCardGrid extends StatelessWidget {
  const _VmCardGrid({required this.controller});

  final ReimsGoController controller;

  @override
  Widget build(BuildContext context) {
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      padding: EdgeInsets.zero,
      itemCount: controller.vms.length,
      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: 360,
        mainAxisExtent: 312,
        crossAxisSpacing: AppSpacing.sm,
        mainAxisSpacing: AppSpacing.sm,
      ),
      itemBuilder: (context, index) => _VmCard(
        controller: controller,
        vm: controller.vms[index],
      ),
    );
  }
}

class _VmCard extends StatelessWidget {
  const _VmCard({required this.controller, required this.vm});

  final ReimsGoController controller;
  final ReimsVmInfo vm;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final busy = controller.vmAction == vm.name;

    return AppCard(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _VmScreen(
            vm: vm,
            png: controller.screenshots[vm.name],
            height: 158,
            busy: busy,
            onCapture: () => controller.refreshScreenshots(force: true),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.md,
              AppSpacing.sm + 2,
              AppSpacing.sm,
              AppSpacing.sm,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        vm.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall,
                      ),
                    ),
                    _VmActionMenu(controller: controller, vm: vm),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  _metaLine(vm),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                Row(
                  children: [
                    Expanded(
                      child: _PrimaryAction(
                        controller: controller,
                        vm: vm,
                        busy: busy,
                      ),
                    ),
                    const SizedBox(width: AppSpacing.xs),
                    IconButton(
                      tooltip: '设置',
                      onPressed: busy || controller.busy
                          ? null
                          : () => _openSettings(context, controller, vm),
                      icon: const Icon(Icons.tune_rounded, size: 18),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// --- 列表视图 --------------------------------------------------------------

class _VmListView extends StatelessWidget {
  const _VmListView({required this.controller});

  final ReimsGoController controller;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);

    return AppCard(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
      child: Column(
        children: [
          for (var index = 0; index < controller.vms.length; index++) ...[
            if (index > 0) Divider(height: 1, color: palette.hairline),
            _VmListRow(
              controller: controller,
              vm: controller.vms[index],
            ),
          ],
          const SizedBox(height: 2),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
            child: Text(
              '双击卡片可打开设置；运行状态每 4 秒自动同步。',
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _VmListRow extends StatelessWidget {
  const _VmListRow({required this.controller, required this.vm});

  final ReimsGoController controller;
  final ReimsVmInfo vm;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final busy = controller.vmAction == vm.name;

    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.sm,
      ),
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(AppRadius.xs),
            child: SizedBox(
              width: 104,
              height: 60,
              child: _VmScreen(
                vm: vm,
                png: controller.screenshots[vm.name],
                height: 60,
                compact: true,
                busy: busy,
                onCapture: () => controller.refreshScreenshots(force: true),
              ),
            ),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        vm.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall,
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    _StatePill(vm: vm),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  _metaLine(vm),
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
          SizedBox(
            width: 104,
            child: _PrimaryAction(controller: controller, vm: vm, busy: busy),
          ),
          IconButton(
            tooltip: '设置',
            onPressed: busy || controller.busy
                ? null
                : () => _openSettings(context, controller, vm),
            icon: const Icon(Icons.tune_rounded, size: 18),
          ),
          _VmActionMenu(controller: controller, vm: vm),
        ],
      ),
    );
  }
}

// --- 画面 ------------------------------------------------------------------

class _VmScreen extends StatelessWidget {
  const _VmScreen({
    required this.vm,
    required this.png,
    required this.height,
    required this.busy,
    required this.onCapture,
    this.compact = false,
  });

  final ReimsVmInfo vm;
  final Uint8List? png;
  final double height;
  final bool busy;
  final VoidCallback onCapture;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);
    final image = png;

    return SizedBox(
      height: height,
      child: Stack(
        fit: StackFit.expand,
        children: [
          Container(
            color: theme.colorScheme.surfaceContainerHighest.withValues(
              alpha: palette.isDark ? 0.22 : 0.32,
            ),
          ),
          if (image != null)
            Image.memory(
              image,
              fit: BoxFit.cover,
              gaplessPlayback: true,
              filterQuality: FilterQuality.medium,
            )
          else
            Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    vm.isRunning
                        ? Icons.monitor_heart_outlined
                        : Icons.desktop_windows_outlined,
                    size: compact ? 20 : 28,
                    color: theme.colorScheme.onSurfaceVariant
                        .withValues(alpha: 0.7),
                  ),
                  if (!compact) ...[
                    const SizedBox(height: 6),
                    Text(
                      vm.isRunning ? '正在获取画面…' : '未运行',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          Positioned(
            left: 8,
            top: 8,
            child: _StatePill(vm: vm),
          ),
          if (vm.isRunning)
            Positioned(
              right: 6,
              top: 6,
              child: _OverlayButton(
                tooltip: '刷新画面',
                icon: Icons.photo_camera_outlined,
                onPressed: busy ? null : onCapture,
              ),
            ),
        ],
      ),
    );
  }
}

class _OverlayButton extends StatelessWidget {
  const _OverlayButton({
    required this.tooltip,
    required this.icon,
    required this.onPressed,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(AppRadius.xs),
        child: Container(
          padding: const EdgeInsets.all(5),
          decoration: BoxDecoration(
            color: theme.colorScheme.surface.withValues(alpha: 0.72),
            borderRadius: BorderRadius.circular(AppRadius.xs),
          ),
          child: Icon(icon, size: 15, color: theme.colorScheme.onSurface),
        ),
      ),
    );
  }
}

class _StatePill extends StatelessWidget {
  const _StatePill({required this.vm});

  final ReimsVmInfo vm;

  @override
  Widget build(BuildContext context) {
    final tone = vm.isRunning
        ? AppTone.success
        : vm.isBroken
            ? AppTone.danger
            : vm.state.toLowerCase() == 'suspended'
                ? AppTone.warning
                : AppTone.neutral;
    return AppPill(
      vm.stateLabel,
      tone: tone,
      icon: vm.isRunning
          ? Icons.play_circle_outline
          : vm.isBroken
              ? Icons.error_outline
              : Icons.pause_circle_outline,
    );
  }
}

// --- 操作 ------------------------------------------------------------------

class _PrimaryAction extends StatelessWidget {
  const _PrimaryAction({
    required this.controller,
    required this.vm,
    required this.busy,
  });

  final ReimsGoController controller;
  final ReimsVmInfo vm;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    if (busy) {
      return const SizedBox(
        height: 32,
        child: Center(
          child: SizedBox(
            width: 16,
            height: 16,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        ),
      );
    }
    final suspended = vm.state.toLowerCase() == 'suspended';
    final label = vm.isRunning
        ? '停止'
        : suspended
            ? '继续'
            : '启动';
    final icon = vm.isRunning
        ? Icons.stop_rounded
        : suspended
            ? Icons.play_circle_outline
            : Icons.play_arrow_rounded;

    return SizedBox(
      height: 32,
      child: vm.isRunning
          ? OutlinedButton.icon(
              onPressed: () => runReimsAction(context, () {
                return controller.stopVm(vm.name);
              }),
              icon: Icon(icon, size: 16),
              label: Text(label),
            )
          : FilledButton.icon(
              onPressed: () {
                if (suspended) {
                  runReimsAction(context, () => controller.resumeVm(vm.name));
                } else {
                  runReimsAction(context, () => controller.startVm(vm.name));
                }
              },
              icon: Icon(icon, size: 16),
              label: Text(label),
            ),
    );
  }
}

class _VmActionMenu extends StatelessWidget {
  const _VmActionMenu({required this.controller, required this.vm});

  final ReimsGoController controller;
  final ReimsVmInfo vm;

  @override
  Widget build(BuildContext context) {
    final running = vm.isRunning;
    final suspended = vm.state.toLowerCase() == 'suspended';

    return PopupMenuButton<String>(
      tooltip: '更多操作',
      icon: const Icon(Icons.more_horiz_rounded, size: 18),
      onSelected: (value) => _handle(context, controller, vm, value),
      itemBuilder: (context) => [
        if (running) ...[
          const PopupMenuItem(value: 'capture', child: Text('刷新画面')),
          const PopupMenuItem(value: 'type', child: Text('输入文本…')),
          const PopupMenuItem(value: 'eject', child: Text('弹出安装器')),
          const PopupMenuItem(value: 'suspend', child: Text('挂起')),
          const PopupMenuItem(value: 'stop', child: Text('停止')),
        ],
        if (!running && suspended) ...[
          const PopupMenuItem(value: 'resume', child: Text('继续运行')),
          const PopupMenuItem(value: 'discard', child: Text('丢弃挂起状态')),
        ],
        const PopupMenuItem(value: 'settings', child: Text('设置…')),
        if (!running) ...[
          const PopupMenuItem(value: 'resize', child: Text('扩容磁盘…')),
          const PopupMenuItem(value: 'compact', child: Text('压缩磁盘')),
        ],
        const PopupMenuDivider(),
        const PopupMenuItem(value: 'delete', child: Text('删除虚拟机…')),
      ],
    );
  }
}

Future<void> _handle(
  BuildContext context,
  ReimsGoController controller,
  ReimsVmInfo vm,
  String action,
) async {
  switch (action) {
    case 'capture':
      await controller.refreshScreenshots(force: true);
      if (context.mounted) showToast('已刷新 ${vm.name} 的画面');
      break;
    case 'type':
      await _openTypeText(context, controller, vm);
      break;
    case 'eject':
      await runReimsAction(context, () => controller.ejectVm(vm.name));
      break;
    case 'suspend':
      await runReimsAction(context, () => controller.suspendVm(vm.name));
      break;
    case 'stop':
      await runReimsAction(context, () => controller.stopVm(vm.name));
      break;
    case 'resume':
      await runReimsAction(context, () => controller.resumeVm(vm.name));
      break;
    case 'discard':
      await runReimsAction(context, () => controller.discardSuspendVm(vm.name));
      break;
    case 'settings':
      await _openSettings(context, controller, vm);
      break;
    case 'resize':
      await _openResize(context, controller, vm);
      break;
    case 'compact':
      await runReimsAction(context, () => controller.compactVm(vm.name));
      break;
    case 'delete':
      await _confirmDelete(context, controller, vm);
      break;
  }
}

String _metaLine(ReimsVmInfo vm) {
  final parts = <String>[
    if (vm.cpus > 0) '${vm.cpus} 核',
    if (vm.memory.isNotEmpty) vm.memory,
    if (vm.diskSummary.isNotEmpty) vm.diskSummary,
  ];
  return parts.isEmpty ? vm.driverId : parts.join(' · ');
}

// --- 对话框 ----------------------------------------------------------------

Future<void> _openCreate(
    BuildContext context, ReimsGoController controller) async {
  await showDialog<void>(
    context: context,
    builder: (dialogContext) => _CreateVmDialog(
      controller: controller,
      installers: controller.cachedInstallers,
    ),
  );
}

Future<void> _openSettings(
  BuildContext context,
  ReimsGoController controller,
  ReimsVmInfo vm,
) async {
  await showDialog<void>(
    context: context,
    builder: (dialogContext) => _VmSettingsDialog(
      controller: controller,
      vm: vm,
    ),
  );
}

Future<void> _openResize(
  BuildContext context,
  ReimsGoController controller,
  ReimsVmInfo vm,
) async {
  final input = await showDialog<String>(
    context: context,
    builder: (dialogContext) => _TextPromptDialog(
      title: '扩容 ${vm.name}',
      label: '新的容量',
      initialValue: '+64G',
      hint: '可以写 256G 或 +64G；只能扩大，不能缩小。',
      confirmLabel: '扩容',
    ),
  );
  if (input == null || input.trim().isEmpty) return;
  if (!context.mounted) return;
  await runReimsAction(context, () => controller.resizeVm(vm.name, input));
}

Future<void> _openTypeText(
  BuildContext context,
  ReimsGoController controller,
  ReimsVmInfo vm,
) async {
  final text = await showDialog<String>(
    context: context,
    builder: (dialogContext) => _TextPromptDialog(
      title: '向 ${vm.name} 输入文本',
      label: '要输入的文本',
      initialValue: '',
      hint: '按 US 键盘逐字发送，运行中的虚拟机会收到这些按键。',
      confirmLabel: '发送',
      multiline: true,
    ),
  );
  if (text == null || text.isEmpty) return;
  if (!context.mounted) return;
  await runReimsAction(context, () => controller.typeText(vm.name, text));
}

Future<void> _confirmDelete(
  BuildContext context,
  ReimsGoController controller,
  ReimsVmInfo vm,
) async {
  final palette = AppPalette.of(context);
  final ok = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text('删除 ${vm.name}？'),
      content: const Text('虚拟机的磁盘镜像会一并删除，且无法恢复。'),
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
  await runReimsAction(context, () => controller.deleteVm(vm.name));
}

class _TextPromptDialog extends StatefulWidget {
  const _TextPromptDialog({
    required this.title,
    required this.label,
    required this.initialValue,
    required this.hint,
    required this.confirmLabel,
    this.multiline = false,
  });

  final String title;
  final String label;
  final String initialValue;
  final String hint;
  final String confirmLabel;
  final bool multiline;

  @override
  State<_TextPromptDialog> createState() => _TextPromptDialogState();
}

class _TextPromptDialogState extends State<_TextPromptDialog> {
  late final TextEditingController _input =
      TextEditingController(text: widget.initialValue);

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: _input,
              autofocus: true,
              minLines: widget.multiline ? 3 : 1,
              maxLines: widget.multiline ? 6 : 1,
              decoration: InputDecoration(labelText: widget.label),
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(
              widget.hint,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(_input.text),
          child: Text(widget.confirmLabel),
        ),
      ],
    );
  }
}

class _CreateVmDialog extends StatefulWidget {
  const _CreateVmDialog({required this.controller, required this.installers});

  final ReimsGoController controller;
  final List<ReimsCachedInstaller> installers;

  @override
  State<_CreateVmDialog> createState() => _CreateVmDialogState();
}

class _CreateVmDialogState extends State<_CreateVmDialog> {
  final _name = TextEditingController();
  final _disk = TextEditingController(text: '128G');
  final _directory = TextEditingController();
  String _macos = 'tahoe';
  int _cpus = 8;
  String _memory = '16G';
  String _lang = 'zh-Hans:0';
  bool _capture = false;
  bool _start = true;

  @override
  void dispose() {
    _name.dispose();
    _disk.dispose();
    _directory.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AlertDialog(
      title: const Text('新建虚拟机'),
      content: SizedBox(
        width: 520,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                controller: _name,
                autofocus: true,
                decoration: const InputDecoration(
                  labelText: '名称',
                  hintText: '例如 macos-tahoe',
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      initialValue: _macos,
                      decoration: const InputDecoration(labelText: 'macOS 版本'),
                      items: const [
                        DropdownMenuItem(
                            value: 'tahoe', child: Text('Tahoe 26')),
                        DropdownMenuItem(
                          value: 'sequoia',
                          child: Text('Sequoia 15'),
                        ),
                        DropdownMenuItem(
                            value: 'sonoma', child: Text('Sonoma 14')),
                        DropdownMenuItem(
                          value: 'ventura',
                          child: Text('Ventura 13'),
                        ),
                      ],
                      onChanged: (value) {
                        if (value != null) setState(() => _macos = value);
                      },
                    ),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: DropdownButtonFormField<int>(
                      initialValue: _cpus,
                      decoration: const InputDecoration(labelText: 'CPU 核心'),
                      items: const [
                        DropdownMenuItem(value: 4, child: Text('4')),
                        DropdownMenuItem(value: 6, child: Text('6')),
                        DropdownMenuItem(value: 8, child: Text('8')),
                        DropdownMenuItem(value: 12, child: Text('12')),
                        DropdownMenuItem(value: 16, child: Text('16')),
                      ],
                      onChanged: (value) {
                        if (value != null) setState(() => _cpus = value);
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.md),
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      initialValue: _memory,
                      decoration: const InputDecoration(labelText: '内存'),
                      items: const [
                        DropdownMenuItem(value: '8G', child: Text('8 GB')),
                        DropdownMenuItem(value: '12G', child: Text('12 GB')),
                        DropdownMenuItem(value: '16G', child: Text('16 GB')),
                        DropdownMenuItem(value: '24G', child: Text('24 GB')),
                        DropdownMenuItem(value: '32G', child: Text('32 GB')),
                      ],
                      onChanged: (value) {
                        if (value != null) setState(() => _memory = value);
                      },
                    ),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: TextField(
                      controller: _disk,
                      decoration: const InputDecoration(labelText: '磁盘容量'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.md),
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      initialValue: _lang,
                      decoration: const InputDecoration(labelText: '引导语言'),
                      items: const [
                        DropdownMenuItem(
                          value: 'zh-Hans:0',
                          child: Text('简体中文'),
                        ),
                        DropdownMenuItem(
                          value: 'en-US:0',
                          child: Text('English'),
                        ),
                      ],
                      onChanged: (value) {
                        if (value != null) setState(() => _lang = value);
                      },
                    ),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: TextField(
                      controller: _directory,
                      decoration: const InputDecoration(
                        labelText: '自定义目录（可选）',
                        hintText: '留空使用数据目录',
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.sm),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                value: _capture,
                onChanged: (value) => setState(() => _capture = value),
                title: const Text('点击窗口时捕获键盘与鼠标'),
              ),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                value: _start,
                onChanged: (value) => setState(() => _start = value),
                title: const Text('创建后立即启动'),
              ),
              if (widget.installers.isNotEmpty) ...[
                const SizedBox(height: AppSpacing.sm),
                Text(
                  '已下载的镜像：${widget.installers.map((item) => item.title).join('、')}',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: () {
            final name = _name.text.trim();
            if (name.isEmpty) return;
            Navigator.of(context).pop();
            runReimsAction(context, () {
              return widget.controller.createVm(
                name: name,
                macos: _macos,
                cpus: _cpus,
                memory: _memory,
                diskSize:
                    _disk.text.trim().isEmpty ? '128G' : _disk.text.trim(),
                guestLang: _lang,
                directory: _directory.text.trim(),
                capture: _capture,
                startAfterCreate: _start,
              );
            });
          },
          child: const Text('创建'),
        ),
      ],
    );
  }
}

class _VmSettingsDialog extends StatefulWidget {
  const _VmSettingsDialog({required this.controller, required this.vm});

  final ReimsGoController controller;
  final ReimsVmInfo vm;

  @override
  State<_VmSettingsDialog> createState() => _VmSettingsDialogState();
}

class _VmSettingsDialogState extends State<_VmSettingsDialog> {
  final _memory = TextEditingController();
  final _resolution = TextEditingController();
  final _gpu = TextEditingController();
  late int _cpus = widget.vm.cpus > 0 ? widget.vm.cpus : 8;
  String _audio = 'auto';
  String _lang = 'zh-Hans:0';

  @override
  void initState() {
    super.initState();
    _memory.text = widget.vm.memory.replaceAll(' ', '').toUpperCase();
    if (_memory.text.endsWith('GB')) {
      _memory.text = '${_memory.text.substring(0, _memory.text.length - 2)}G';
    }
  }

  @override
  void dispose() {
    _memory.dispose();
    _resolution.dispose();
    _gpu.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AlertDialog(
      title: Text('${widget.vm.name} 设置'),
      content: SizedBox(
        width: 520,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<int>(
                      initialValue: _cpus,
                      decoration: const InputDecoration(labelText: 'CPU 核心'),
                      items: const [
                        DropdownMenuItem(value: 4, child: Text('4')),
                        DropdownMenuItem(value: 6, child: Text('6')),
                        DropdownMenuItem(value: 8, child: Text('8')),
                        DropdownMenuItem(value: 12, child: Text('12')),
                        DropdownMenuItem(value: 16, child: Text('16')),
                      ],
                      onChanged: (value) {
                        if (value != null) setState(() => _cpus = value);
                      },
                    ),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: TextField(
                      controller: _memory,
                      decoration: const InputDecoration(
                        labelText: '内存',
                        hintText: '例如 16G',
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.md),
              TextField(
                controller: _resolution,
                decoration: const InputDecoration(
                  labelText: '窗口分辨率',
                  hintText: '例如 1920x1080（留空保持不变）',
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              TextField(
                controller: _gpu,
                decoration: const InputDecoration(
                  labelText: 'GPU',
                  hintText: '例如 auto 或 Vulkan ICD 路径（留空保持不变）',
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      initialValue: _audio,
                      decoration: const InputDecoration(labelText: '音频后端'),
                      items: const [
                        DropdownMenuItem(value: 'auto', child: Text('自动')),
                        DropdownMenuItem(
                            value: 'dsound', child: Text('DirectSound')),
                        DropdownMenuItem(value: 'none', child: Text('关闭')),
                        DropdownMenuItem(value: 'wav', child: Text('录制 WAV')),
                      ],
                      onChanged: (value) {
                        if (value != null) setState(() => _audio = value);
                      },
                    ),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      initialValue: _lang,
                      decoration: const InputDecoration(labelText: '引导语言'),
                      items: const [
                        DropdownMenuItem(
                          value: 'zh-Hans:0',
                          child: Text('简体中文'),
                        ),
                        DropdownMenuItem(
                          value: 'en-US:0',
                          child: Text('English'),
                        ),
                      ],
                      onChanged: (value) {
                        if (value != null) setState(() => _lang = value);
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(
                '设置会在下次启动时生效；运行中的虚拟机请先停止。',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: () {
            final memory = _memory.text.trim();
            final resolution = _resolution.text.trim();
            final gpu = _gpu.text.trim();
            Navigator.of(context).pop();
            runReimsAction(context, () {
              return widget.controller.updateVmSettings(
                widget.vm.name,
                cpus: _cpus,
                memory: memory.isEmpty ? null : memory,
                resolution: resolution.isEmpty ? null : resolution,
                gpu: gpu.isEmpty ? null : gpu,
                audioBackend: _audio,
                guestLang: _lang,
              );
            });
          },
          child: const Text('保存'),
        ),
      ],
    );
  }
}
