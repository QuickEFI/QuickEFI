import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:oktoast/oktoast.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:quickefi/pages/shared/widgets/app_card.dart';
import 'package:quickefi/pages/shared/widgets/app_frame.dart';
import 'package:quickefi/pages/shared/widgets/app_ui.dart';
import 'package:quickefi/pages/tools/hyperv_page.dart';
import 'package:quickefi/pages/tools/vm_common.dart';
import 'package:quickefi/utils/app_design.dart';
import 'package:quickefi/utils/image/media_library_service.dart';
import 'package:quickefi/utils/hyperv/hyperv_service.dart';
import 'package:quickefi/utils/image/mac_recovery_service.dart';

/// 虚拟机 Tab：列表、视图切换、创建与常用电源操作。
class HyperMacVmsTab extends StatelessWidget {
  const HyperMacVmsTab({
    super.key,
    required this.controller,
    required this.onOpenSetup,
  });

  final HyperMacController controller;
  final VoidCallback onOpenSetup;

  @override
  Widget build(BuildContext context) {
    if (controller.loading && controller.env == null) {
      return const Center(child: CircularProgressIndicator());
    }

    return AppPageContent(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: AppSpacing.sm),
          if (controller.env == null)
            _EnvironmentError(controller: controller)
          else if (!controller.ready)
            _NotReady(controller: controller, onOpenSetup: onOpenSetup)
          else ...[
            _VmHeader(
              controller: controller,
              onCreate: () => openHyperCreateDialog(
                context,
                controller,
                onOpenSetup: onOpenSetup,
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            if (controller.lastError != null) ...[
              AppInfoBanner(
                message: controller.lastError!,
                tone: AppTone.danger,
                icon: Icons.error_outline_rounded,
              ),
              const SizedBox(height: AppSpacing.md),
            ],
            if (controller.notice != null) ...[
              AppInfoBanner(
                message: controller.notice!,
                tone: AppTone.success,
                icon: Icons.check_circle_outline_rounded,
              ),
              const SizedBox(height: AppSpacing.md),
            ],
            if (controller.log.isNotEmpty) ...[
              VmLogPanel(
                lines: controller.log,
                title: controller.logTitle ?? controller.busyLabel,
                running: controller.logRunning,
                failed: controller.logFailed,
              ),
              const SizedBox(height: AppSpacing.md),
            ],
            if (controller.vms.isEmpty)
              AppCard(
                padding: const EdgeInsets.symmetric(vertical: AppSpacing.xl),
                child: AppEmptyState(
                  icon: Icons.desktop_windows_outlined,
                  title: '还没有虚拟机',
                  message: '使用 OpenCore EFI 与 macOS 恢复介质创建第二代虚拟机，'
                      '首次启动会进入恢复模式安装系统。',
                  actions: [
                    FilledButton.icon(
                      onPressed: controller.busy
                          ? null
                          : () => openHyperCreateDialog(
                                context,
                                controller,
                                onOpenSetup: onOpenSetup,
                              ),
                      icon: const Icon(Icons.add_rounded, size: 17),
                      label: const Text('新建虚拟机'),
                    ),
                    OutlinedButton.icon(
                      onPressed: onOpenSetup,
                      icon: const Icon(Icons.download_rounded, size: 17),
                      label: const Text('准备组件与镜像'),
                    ),
                  ],
                ),
              )
            else if (controller.view == VmLayoutView.cards)
              _VmCardGrid(controller: controller)
            else
              _VmListView(controller: controller),
          ],
        ],
      ),
    );
  }
}

class _EnvironmentError extends StatelessWidget {
  const _EnvironmentError({required this.controller});

  final HyperMacController controller;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xl),
      child: AppEmptyState(
        icon: Icons.report_gmailerrorred_rounded,
        title: '无法读取 Hyper-V 环境',
        message: controller.lastError ?? '请确认已启用 Hyper-V 功能并安装了管理工具。',
        actions: [
          FilledButton.icon(
            onPressed: controller.loading ? null : controller.refresh,
            icon: const Icon(Icons.refresh_rounded, size: 17),
            label: const Text('重新检查'),
          ),
        ],
      ),
    );
  }
}

class _NotReady extends StatelessWidget {
  const _NotReady({required this.controller, required this.onOpenSetup});

  final HyperMacController controller;
  final VoidCallback onOpenSetup;

  @override
  Widget build(BuildContext context) {
    final env = controller.env!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppInfoBanner(
          title: 'Hyper-V 尚未就绪',
          message: '功能状态：${env.featureLabel} · 管理服务：${env.vmms} · '
              'PowerShell 模块：${env.moduleAvailable ? '可用' : '不可用'}。'
              '请先在「环境与安装介质」启用 Hyper-V 并准备 OpenCore EFI。',
          tone: AppTone.warning,
          icon: Icons.info_outline_rounded,
        ),
        const SizedBox(height: AppSpacing.md),
        AppCard(
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.xl),
          child: AppEmptyState(
            icon: Icons.settings_suggest_outlined,
            title: env.featureAbsent ? '未安装 Hyper-V' : '需要准备运行环境',
            message: env.featureAbsent
                ? '在 Windows 功能中启用 Hyper-V（会重启系统），然后回来创建 macOS 虚拟机。'
                : '检查 Hyper-V 功能与服务状态，并下载 OSX-Hyper-V 提供的 OpenCore EFI。',
            actions: [
              FilledButton.icon(
                onPressed: onOpenSetup,
                icon: const Icon(Icons.tune_rounded, size: 17),
                label: const Text('去准备环境'),
              ),
              OutlinedButton.icon(
                onPressed: controller.loading ? null : controller.refresh,
                icon: const Icon(Icons.refresh_rounded, size: 17),
                label: const Text('重新检查'),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _VmHeader extends StatelessWidget {
  const _VmHeader({required this.controller, required this.onCreate});

  final HyperMacController controller;
  final VoidCallback onCreate;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final running = controller.vms.where((vm) => vm.isRunning).length;
    return Row(
      children: [
        Text('虚拟机', style: theme.textTheme.titleMedium),
        const SizedBox(width: AppSpacing.sm),
        Text(
          '${controller.vms.length} 台${running > 0 ? ' · $running 台运行中' : ''}',
          style: theme.textTheme.labelSmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const Spacer(),
        VmViewToggle(view: controller.view, onChanged: controller.setView),
        const SizedBox(width: AppSpacing.xs),
        IconButton(
          tooltip: '刷新',
          onPressed: controller.loading ? null : controller.refresh,
          icon: const Icon(Icons.refresh_rounded, size: 18),
        ),
        const SizedBox(width: AppSpacing.xs),
        FilledButton.icon(
          onPressed: controller.busy ? null : onCreate,
          icon: const Icon(Icons.add_rounded, size: 17),
          label: const Text('新建虚拟机'),
        ),
      ],
    );
  }
}

// --- 卡片视图 --------------------------------------------------------------

class _VmCardGrid extends StatelessWidget {
  const _VmCardGrid({required this.controller});

  final HyperMacController controller;

  @override
  Widget build(BuildContext context) {
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      padding: EdgeInsets.zero,
      itemCount: controller.vms.length,
      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: 400,
        mainAxisExtent: 304,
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

  final HyperMacController controller;
  final HyperVVmInfo vm;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final busy = controller.vmAction == vm.name;

    return AppCard(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          VmPreviewSurface(
            height: 158,
            running: vm.isRunning,
            stateLabel: vm.stateLabel,
            placeholderIcon: Icons.desktop_windows_outlined,
            placeholderText: vm.isRunning ? '在控制台中查看画面' : '虚拟机未运行',
            overlay: vm.isRunning
                ? VmOverlayButton(
                    tooltip: '打开控制台',
                    icon: Icons.open_in_new_rounded,
                    onPressed: busy
                        ? null
                        : () => runHyperMacAction(
                              context,
                              () => controller.openConsole(vm.name),
                            ),
                  )
                : null,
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
                          : () => openHyperSettingsDialog(
                                context,
                                controller,
                                vm,
                              ),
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

  final HyperMacController controller;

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
            _VmListRow(controller: controller, vm: controller.vms[index]),
          ],
          const SizedBox(height: 2),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
            child: Text(
              '列表包含本机全部 Hyper-V 虚拟机；控制台操作在 vmconnect 中完成，'
              '状态每 8 秒自动同步。',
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

  final HyperMacController controller;
  final HyperVVmInfo vm;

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
              width: 96,
              height: 56,
              child: VmPreviewSurface(
                height: 56,
                running: vm.isRunning,
                stateLabel: vm.stateLabel,
                compact: true,
              ),
            ),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  vm.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall,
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
                : () => openHyperSettingsDialog(context, controller, vm),
            icon: const Icon(Icons.tune_rounded, size: 18),
          ),
          _VmActionMenu(controller: controller, vm: vm),
        ],
      ),
    );
  }
}

String _metaLine(HyperVVmInfo vm) {
  final parts = <String>[
    if (vm.cpus > 0) '${vm.cpus} 核',
    if (vm.memoryLabel.isNotEmpty) vm.memoryLabel,
    if (vm.generation > 0) '第 ${vm.generation} 代',
  ];
  return parts.isEmpty ? vm.path : parts.join(' · ');
}

// --- 操作 ------------------------------------------------------------------

class _PrimaryAction extends StatelessWidget {
  const _PrimaryAction({
    required this.controller,
    required this.vm,
    required this.busy,
  });

  final HyperMacController controller;
  final HyperVVmInfo vm;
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
    final label = vm.isRunning
        ? '停止'
        : vm.isPaused
            ? '继续'
            : vm.isSaved
                ? '恢复'
                : '启动';
    final icon = vm.isRunning
        ? Icons.stop_rounded
        : vm.isPaused
            ? Icons.play_circle_outline
            : Icons.play_arrow_rounded;

    return SizedBox(
      height: 32,
      child: vm.isRunning
          ? OutlinedButton.icon(
              onPressed: () =>
                  runHyperMacAction(context, () => controller.stopVm(vm.name)),
              icon: Icon(icon, size: 16),
              label: Text(label),
            )
          : FilledButton.icon(
              onPressed: () => runHyperMacAction(context, () {
                if (vm.isPaused) return controller.resumeVm(vm.name);
                return controller.startVm(vm.name);
              }),
              icon: Icon(icon, size: 16),
              label: Text(label),
            ),
    );
  }
}

class _VmActionMenu extends StatelessWidget {
  const _VmActionMenu({required this.controller, required this.vm});

  final HyperMacController controller;
  final HyperVVmInfo vm;

  @override
  Widget build(BuildContext context) {
    final running = vm.isRunning;
    final paused = vm.isPaused;
    return PopupMenuButton<String>(
      tooltip: '更多操作',
      icon: const Icon(Icons.more_horiz_rounded, size: 18),
      onSelected: (action) => _handle(context, action),
      itemBuilder: (context) => [
        if (running) ...[
          const PopupMenuItem(value: 'console', child: Text('打开控制台')),
          const PopupMenuItem(value: 'pause', child: Text('暂停')),
          const PopupMenuItem(value: 'save', child: Text('保存状态')),
          const PopupMenuItem(value: 'restart', child: Text('重启')),
          const PopupMenuItem(value: 'stop', child: Text('关闭（集成服务）')),
          const PopupMenuItem(value: 'turnoff', child: Text('强制关机')),
        ],
        if (paused) ...[
          const PopupMenuItem(value: 'resume', child: Text('继续运行')),
        ],
        if (!running && !paused) ...[
          const PopupMenuItem(value: 'console', child: Text('打开控制台')),
        ],
        const PopupMenuItem(value: 'settings', child: Text('设置…')),
        if (!running) ...[
          const PopupMenuItem(value: 'checkpoint', child: Text('新建检查点…')),
          const PopupMenuItem(value: 'resize', child: Text('扩容磁盘…')),
        ],
        const PopupMenuItem(value: 'dvd', child: Text('挂载 ISO…')),
        const PopupMenuItem(value: 'folder', child: Text('打开虚拟机目录')),
        const PopupMenuDivider(),
        const PopupMenuItem(value: 'delete', child: Text('删除虚拟机…')),
      ],
    );
  }

  Future<void> _handle(BuildContext context, String action) async {
    switch (action) {
      case 'console':
        await runHyperMacAction(
          context,
          () => controller.openConsole(vm.name),
        );
        break;
      case 'pause':
        await runHyperMacAction(
          context,
          () => controller.suspendVm(vm.name),
        );
        break;
      case 'save':
        await runHyperMacAction(context, () => controller.saveVm(vm.name));
        break;
      case 'restart':
        await runHyperMacAction(
          context,
          () => controller.restartVm(vm.name, force: true),
        );
        break;
      case 'stop':
        await runHyperMacAction(context, () => controller.stopVm(vm.name));
        break;
      case 'turnoff':
        await runHyperMacAction(
          context,
          () => controller.stopVm(vm.name, force: true),
        );
        break;
      case 'resume':
        await runHyperMacAction(context, () => controller.resumeVm(vm.name));
        break;
      case 'settings':
        await openHyperSettingsDialog(context, controller, vm);
        break;
      case 'checkpoint':
        await _createCheckpoint(context);
        break;
      case 'resize':
        await _resize(context);
        break;
      case 'dvd':
        await _attachIso(context);
        break;
      case 'folder':
        if (vm.path.isNotEmpty) {
          await controller.openVmFolder(vm.path);
        }
        break;
      case 'delete':
        await _delete(context);
        break;
    }
  }

  Future<void> _createCheckpoint(BuildContext context) async {
    final name = await showDialog<String>(
      context: context,
      builder: (dialogContext) => VmTextPromptDialog(
        title: '新建检查点',
        label: '检查点名称',
        initialValue: 'QuickEFI-${DateTime.now().month}-${DateTime.now().day}',
        hint: '检查点会保存当前磁盘与内存状态。',
        confirmLabel: '创建',
        validator: (value) => value.isEmpty ? '请输入名称' : null,
      ),
    );
    if (name == null || !context.mounted) return;
    await runHyperMacAction(
      context,
      () => controller.createCheckpoint(vm.name, name),
    );
  }

  Future<void> _resize(BuildContext context) async {
    final input = await showDialog<String>(
      context: context,
      builder: (dialogContext) => VmTextPromptDialog(
        title: '扩容 ${vm.name}',
        label: '新的磁盘容量（GB）',
        initialValue: '128',
        hint: '只能扩大不能缩小；扩容后需要在 macOS 磁盘工具中扩展分区。',
        confirmLabel: '扩容',
        validator: (value) {
          final size = int.tryParse(value);
          if (size == null || size < 16) return '请输入不小于 16 的整数';
          return null;
        },
      ),
    );
    if (input == null || !context.mounted) return;
    final size = int.tryParse(input);
    if (size == null) return;

    HyperVDiskInfo? target;
    try {
      final settings = await controller.loadSettings(vm.name);
      target = settings.dataDisk;
    } catch (error) {
      if (context.mounted) showToast('$error');
      return;
    }
    if (target == null) {
      if (context.mounted) showToast('没有找到可扩容的数据盘');
      return;
    }
    if (!context.mounted) return;
    await runHyperMacAction(
      context,
      () => controller.resizeVm(vm.name, target!.path, size),
    );
  }

  Future<void> _attachIso(BuildContext context) async {
    final iso = await _pickIso(context, controller);
    if (iso == null || !context.mounted) return;
    await runHyperMacAction(
      context,
      () => controller.attachDvd(vm.name, iso),
    );
  }

  Future<void> _delete(BuildContext context) async {
    final ok = await confirmVmAction(
      context,
      title: '删除 ${vm.name}？',
      message: '虚拟机会从 Hyper-V 中移除，磁盘文件（EFI.vhdx 与数据盘）也会一并删除，'
          '且无法恢复。',
      confirmLabel: '删除',
      danger: true,
    );
    if (!ok || !context.mounted) return;
    await runHyperMacAction(context, () => controller.deleteVm(vm.name));
  }
}

Future<String?> _pickIso(
  BuildContext context,
  HyperMacController controller,
) async {
  final cached = controller.isos;
  final library = (await MediaLibraryService.list())
      .where((entry) => !entry.isDirectory && entry.format == 'ISO')
      .toList();
  if (!context.mounted) return null;
  if (cached.isNotEmpty || library.isNotEmpty) {
    final candidates = <MapEntry<String, String>>[
      for (final iso in cached) MapEntry(iso.path, _fileName(iso.path)),
      for (final entry in library)
        MapEntry('library:${entry.path}', '[镜像管理] ${entry.name}'),
    ];
    final selected = await showDialog<String>(
      context: context,
      builder: (dialogContext) => SimpleDialog(
        title: const Text('选择 ISO'),
        children: [
          for (final candidate in candidates)
            SimpleDialogOption(
              onPressed: () => Navigator.of(dialogContext).pop(candidate.key),
              child: Text(candidate.value),
            ),
          SimpleDialogOption(
            onPressed: () => Navigator.of(dialogContext).pop('__browse__'),
            child: const Text('选择其它文件…'),
          ),
        ],
      ),
    );
    if (selected != null && selected.startsWith('library:')) {
      final imported = await controller.service.importIso(
        File(selected.substring('library:'.length)),
      );
      await controller.loadMedia();
      return imported.path;
    }
    if (selected != null && selected != '__browse__') return selected;
    if (selected == null) return null;
  }

  final result = await FilePicker.platform.pickFiles(
    dialogTitle: '选择 ISO 镜像',
    type: FileType.custom,
    allowedExtensions: const ['iso'],
  );
  final path = result?.files.single.path;
  if (path == null || path.isEmpty) return null;
  final file = File(path);
  try {
    final imported = await controller.service.importIso(file);
    await controller.loadMedia();
    return imported.path;
  } catch (error) {
    if (context.mounted) showToast('$error');
    return null;
  }
}

String _fileName(String path) => path.split(RegExp(r'[\\/]')).last;

// --- 新建对话框 ------------------------------------------------------------

Future<void> openHyperCreateDialog(
  BuildContext context,
  HyperMacController controller, {
  required VoidCallback onOpenSetup,
}) async {
  final created = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => _CreateVmDialog(
      controller: controller,
      onOpenSetup: onOpenSetup,
    ),
  );
  if (created == true && context.mounted) {
    showToast('虚拟机创建完成');
  }
}

class _CreateVmDialog extends StatefulWidget {
  const _CreateVmDialog({
    required this.controller,
    required this.onOpenSetup,
  });

  final HyperMacController controller;
  final VoidCallback onOpenSetup;

  @override
  State<_CreateVmDialog> createState() => _CreateVmDialogState();
}

class _CreateVmDialogState extends State<_CreateVmDialog> {
  final _name = TextEditingController();
  final _disk = TextEditingController(text: '128');
  final _directory = TextEditingController();
  final _memory = TextEditingController(text: '16');
  int _cpus = 8;
  String _switch = '';
  String _recovery = '';
  String _iso = '';
  bool _dynamicMemory = false;
  bool _checkpoints = false;
  bool _start = true;

  @override
  void initState() {
    super.initState();
    final env = widget.controller.env;
    _switch = env?.defaultSwitch ?? '';
    final logical = env?.logicalCpus ?? 8;
    _cpus = logical >= 8 ? 8 : (logical >= 4 ? 4 : logical.clamp(1, 8));
    if (logical < _cpus) _cpus = logical;
    if (widget.controller.recoveries.length == 1) {
      _recovery = widget.controller.recoveries.first.directory;
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _disk.dispose();
    _directory.dispose();
    _memory.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final controller = widget.controller;
    final efi = controller.efi;
    final recoveries = controller.recoveries;
    final isos = controller.isos;
    final env = controller.env;
    final logical = env?.logicalCpus ?? 8;
    final maxCpus = logical.clamp(1, 32);
    final cpuOptions = <int>{
      2,
      4,
      6,
      8,
      12,
      16,
      if (maxCpus < 16) maxCpus,
    }.where((value) => value <= maxCpus).toList()
      ..sort();
    final switchOptions = <String>{
      ...env?.switches ?? const <String>[],
      if (_switch.isNotEmpty) _switch,
    }.toList();

    return AlertDialog(
      title: const Text('新建 Hyper-V 虚拟机'),
      content: SizedBox(
        width: 560,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (efi == null) ...[
                AppInfoBanner(
                  title: '缺少 OpenCore EFI',
                  message: '创建虚拟机需要 OSX-Hyper-V 提供的 EFI 启动盘。'
                      '请先在「环境与安装介质」下载 EFI 组件。',
                  tone: AppTone.warning,
                  icon: Icons.extension_off_outlined,
                  action: TextButton(
                    onPressed: () {
                      Navigator.of(context).pop(false);
                      widget.onOpenSetup();
                    },
                    child: const Text('去准备'),
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
              ],
              TextField(
                controller: _name,
                autofocus: true,
                decoration: const InputDecoration(
                  labelText: '名称',
                  hintText: '例如 macos-sequoia',
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<int>(
                      isExpanded: true,
                      initialValue: _cpus,
                      decoration: const InputDecoration(labelText: 'CPU 核心'),
                      items: [
                        for (final value in cpuOptions)
                          DropdownMenuItem(value: value, child: Text('$value')),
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
                        labelText: '内存（GB）',
                        hintText: 'Big Sur 及以上建议 8 GB',
                      ),
                      keyboardType: TextInputType.number,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.md),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _disk,
                      decoration: const InputDecoration(
                        labelText: '数据盘容量（GB）',
                      ),
                      keyboardType: TextInputType.number,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: TextField(
                      controller: _directory,
                      decoration: const InputDecoration(
                        labelText: '虚拟机目录（可选）',
                        hintText: '留空使用 QuickEFI 数据目录',
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.md),
              DropdownButtonFormField<String>(
                isExpanded: true,
                initialValue: _switch.isEmpty ? null : _switch,
                decoration: const InputDecoration(labelText: '虚拟交换机'),
                items: [
                  for (final name in switchOptions)
                    DropdownMenuItem(value: name, child: Text(name)),
                ],
                onChanged: (value) => setState(() => _switch = value ?? ''),
                hint: const Text('选择虚拟交换机'),
              ),
              const Divider(height: AppSpacing.xl),
              Text('安装介质', style: theme.textTheme.labelMedium),
              const SizedBox(height: AppSpacing.sm),
              DropdownButtonFormField<String>(
                isExpanded: true,
                initialValue: _recovery,
                decoration: const InputDecoration(
                  labelText: 'macOS 恢复介质',
                  helperText:
                      '写入 EFI 盘的 com.apple.recovery.boot，启动时选择 EFI (dmg)',
                ),
                items: [
                  const DropdownMenuItem(value: '', child: Text('不使用（稍后自行准备）')),
                  for (final media in recoveries)
                    DropdownMenuItem(
                      value: media.directory,
                      child: Text(
                        '${media.displayName}（${formatVmBytes(media.sizeBytes)}）',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                onChanged: (value) => setState(() => _recovery = value ?? ''),
              ),
              if (recoveries.isEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  '还没有缓存恢复介质：可在「环境与安装介质」下载，或创建空 EFI 盘后手动放入镜像。',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
              const SizedBox(height: AppSpacing.md),
              DropdownButtonFormField<String>(
                isExpanded: true,
                initialValue: _iso,
                decoration: const InputDecoration(
                  labelText: '额外 ISO（可选）',
                  helperText: '创建后挂载到虚拟光驱',
                ),
                items: [
                  const DropdownMenuItem(value: '', child: Text('不挂载')),
                  for (final iso in isos)
                    DropdownMenuItem(
                      value: iso.path,
                      child: Text(
                        _fileName(iso.path),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                onChanged: (value) => setState(() => _iso = value ?? ''),
              ),
              const SizedBox(height: AppSpacing.sm),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                value: _dynamicMemory,
                onChanged: (value) => setState(() => _dynamicMemory = value),
                title: const Text('启用动态内存'),
                subtitle: const Text('macOS 建议关闭；开启后最小内存为启动内存'),
              ),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                value: _checkpoints,
                onChanged: (value) => setState(() => _checkpoints = value),
                title: const Text('允许自动检查点'),
              ),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                value: _start,
                onChanged: (value) => setState(() => _start = value),
                title: const Text('创建后立即启动'),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: efi == null ? null : _submit,
          child: const Text('创建'),
        ),
      ],
    );
  }

  void _submit() {
    final name = _name.text.trim();
    if (name.isEmpty) {
      showToast('请输入虚拟机名称');
      return;
    }
    final memoryGb = int.tryParse(_memory.text.trim());
    final diskGb = int.tryParse(_disk.text.trim());
    if (memoryGb == null || memoryGb < 1) {
      showToast('内存需要填写整数 GB');
      return;
    }
    if (diskGb == null || diskGb < 16) {
      showToast('磁盘容量至少 16 GB');
      return;
    }
    final navigator = Navigator.of(context);
    final controller = widget.controller;
    navigator.pop(true);
    runHyperMacAction(context, () {
      return controller.createVm(
        name: name,
        cpus: _cpus,
        memoryMb: memoryGb * 1024,
        diskGb: diskGb,
        switchName: _switch,
        recoveryDirectory: _recovery.isEmpty ? null : _recovery,
        isoPath: _iso.isEmpty ? null : _iso,
        directory: _directory.text.trim(),
        dynamicMemory: _dynamicMemory,
        checkpoints: _checkpoints,
        startAfterCreate: _start,
      );
    });
  }
}

// --- 设置对话框 ------------------------------------------------------------

Future<void> openHyperSettingsDialog(
  BuildContext context,
  HyperMacController controller,
  HyperVVmInfo vm,
) async {
  await showDialog<void>(
    context: context,
    builder: (dialogContext) => _VmSettingsDialog(
      controller: controller,
      vm: vm,
    ),
  );
}

class _VmSettingsDialog extends StatefulWidget {
  const _VmSettingsDialog({required this.controller, required this.vm});

  final HyperMacController controller;
  final HyperVVmInfo vm;

  @override
  State<_VmSettingsDialog> createState() => _VmSettingsDialogState();
}

class _VmSettingsDialogState extends State<_VmSettingsDialog> {
  HyperVVmSettings? _settings;
  String? _error;
  bool _loading = true;
  bool _saving = false;

  final _memory = TextEditingController();
  int _cpus = 8;
  int _initialCpus = 8;
  int _initialMemory = 0;
  bool _dynamicMemory = false;
  bool _initialDynamicMemory = false;
  bool _checkpoints = false;
  String _switch = '';
  String _autoStart = 'Nothing';
  String _autoStop = 'TurnOff';

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _memory.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final settings = await widget.controller.loadSettings(widget.vm.name);
      if (!mounted) return;
      setState(() {
        _settings = settings;
        _cpus = settings.cpus;
        _initialCpus = settings.cpus;
        _memory.text = '${settings.memoryMb}';
        _initialMemory = settings.memoryMb;
        _dynamicMemory = settings.dynamicMemory;
        _initialDynamicMemory = settings.dynamicMemory;
        _checkpoints = settings.checkpointsEnabled;
        _switch = settings.switchName;
        _autoStart =
            settings.autoStart.isEmpty ? 'Nothing' : settings.autoStart;
        _autoStop = settings.autoStop.isEmpty ? 'TurnOff' : settings.autoStop;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = '$error';
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final vm = _settings?.vm ?? widget.vm;
    final running = vm.isRunning;

    return AlertDialog(
      title: Text('${vm.name} 设置'),
      content: SizedBox(
        width: 620,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * 0.68,
          ),
          child: _loading
              ? const SizedBox(
                  height: 200,
                  child: Center(child: CircularProgressIndicator()),
                )
              : _error != null
                  ? SizedBox(
                      height: 200,
                      child: AppEmptyState(
                        icon: Icons.error_outline_rounded,
                        title: '读取设置失败',
                        message: _error,
                        actions: [
                          FilledButton(
                            onPressed: _load,
                            child: const Text('重试'),
                          ),
                        ],
                      ),
                    )
                  : SingleChildScrollView(
                      child: _buildBody(context, vm, running)),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('关闭'),
        ),
        if (_settings != null)
          FilledButton(
            onPressed: _saving ? null : _save,
            child: Text(_saving ? '保存中…' : '保存设置'),
          ),
      ],
    );
  }

  Widget _buildBody(BuildContext context, HyperVVmInfo vm, bool running) {
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);
    final settings = _settings;
    if (settings == null) return const SizedBox.shrink();
    final env = widget.controller.env;
    final maxCpus = (env?.logicalCpus ?? 16).clamp(1, 32);
    final cpuOptions = <int>{
      1,
      2,
      4,
      6,
      8,
      12,
      16,
      maxCpus,
    }.where((value) => value <= maxCpus).toList()
      ..sort();
    final switchOptions = <String>{
      ...env?.switches ?? const <String>[],
      if (_switch.isNotEmpty) _switch,
    }.toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.all(AppSpacing.md),
          decoration: BoxDecoration(
            color: palette.surfaceMuted.withValues(alpha: 0.36),
            borderRadius: BorderRadius.circular(AppRadius.sm),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${vm.stateLabel} · 第 ${vm.generation} 代 · 管理版本 ${vm.version}',
                style: theme.textTheme.labelMedium,
              ),
              const SizedBox(height: 2),
              Text(
                vm.path,
                style: monoStyle(context),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: AppSpacing.xs),
              Row(
                children: [
                  TextButton.icon(
                    onPressed: () => widget.controller.openConsole(vm.name),
                    icon: const Icon(Icons.open_in_new_rounded, size: 16),
                    label: const Text('打开控制台'),
                  ),
                  TextButton.icon(
                    onPressed: vm.path.isEmpty
                        ? null
                        : () => widget.controller.openVmFolder(vm.path),
                    icon: const Icon(Icons.folder_open_rounded, size: 16),
                    label: const Text('打开目录'),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        Text('硬件', style: theme.textTheme.labelMedium),
        const SizedBox(height: AppSpacing.sm),
        Row(
          children: [
            Expanded(
              child: DropdownButtonFormField<int>(
                isExpanded: true,
                initialValue: cpuOptions.contains(_cpus) ? _cpus : null,
                decoration: InputDecoration(
                  labelText: 'CPU 核心',
                  helperText: running ? '需关闭虚拟机后修改' : null,
                ),
                items: [
                  for (final value in cpuOptions)
                    DropdownMenuItem(value: value, child: Text('$value')),
                ],
                onChanged: running
                    ? null
                    : (value) {
                        if (value != null) setState(() => _cpus = value);
                      },
              ),
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: TextField(
                controller: _memory,
                enabled: !running,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: '内存（MB）',
                  helperText: '例如 8192',
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.md),
        DropdownButtonFormField<String>(
          isExpanded: true,
          initialValue: _switch.isEmpty ? null : _switch,
          decoration: const InputDecoration(labelText: '虚拟交换机'),
          items: [
            for (final name in switchOptions)
              DropdownMenuItem(value: name, child: Text(name)),
          ],
          onChanged: (value) => setState(() => _switch = value ?? ''),
          hint: const Text('选择虚拟交换机'),
        ),
        const SizedBox(height: AppSpacing.xs),
        SwitchListTile.adaptive(
          contentPadding: EdgeInsets.zero,
          value: _dynamicMemory,
          onChanged: running
              ? null
              : (value) => setState(() => _dynamicMemory = value),
          title: const Text('动态内存'),
          subtitle: const Text('macOS 建议关闭'),
        ),
        SwitchListTile.adaptive(
          contentPadding: EdgeInsets.zero,
          value: _checkpoints,
          onChanged: (value) => setState(() => _checkpoints = value),
          title: const Text('允许自动检查点'),
        ),
        Row(
          children: [
            Expanded(
              child: DropdownButtonFormField<String>(
                isExpanded: true,
                initialValue: _autoStart,
                decoration: const InputDecoration(labelText: '主机启动时'),
                items: const [
                  DropdownMenuItem(value: 'Nothing', child: Text('不做任何操作')),
                  DropdownMenuItem(
                      value: 'StartIfRunning', child: Text('随服务启动')),
                  DropdownMenuItem(value: 'Start', child: Text('总是启动')),
                ],
                onChanged: (value) =>
                    setState(() => _autoStart = value ?? 'Nothing'),
              ),
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: DropdownButtonFormField<String>(
                isExpanded: true,
                initialValue: _autoStop,
                decoration: const InputDecoration(labelText: '主机停止时'),
                items: const [
                  DropdownMenuItem(value: 'TurnOff', child: Text('强制关机')),
                  DropdownMenuItem(value: 'Save', child: Text('保存状态')),
                  DropdownMenuItem(value: 'ShutDown', child: Text('正常关闭')),
                ],
                onChanged: (value) =>
                    setState(() => _autoStop = value ?? 'TurnOff'),
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.md),
        Text('磁盘', style: theme.textTheme.labelMedium),
        const SizedBox(height: AppSpacing.xs),
        if (settings.disks.isEmpty)
          Text('没有挂载磁盘', style: theme.textTheme.labelSmall)
        else
          for (final disk in settings.disks)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Row(
                children: [
                  Icon(
                    disk.isEfiDisk
                        ? Icons.memory_rounded
                        : Icons.storage_rounded,
                    size: 15,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Text(
                      '${disk.fileName} · ${disk.controllerType} '
                      '${disk.controllerNumber}:${disk.controllerLocation}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelSmall,
                    ),
                  ),
                  TextButton(
                    onPressed: running ? null : () => _resize(disk),
                    child: const Text('扩容'),
                  ),
                ],
              ),
            ),
        const SizedBox(height: AppSpacing.sm),
        Text('光驱', style: theme.textTheme.labelMedium),
        const SizedBox(height: AppSpacing.xs),
        Row(
          children: [
            Expanded(
              child: Text(
                settings.dvdPath.isEmpty
                    ? '未挂载 ISO'
                    : _fileName(settings.dvdPath),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelSmall,
              ),
            ),
            TextButton(
              onPressed: _saving ? null : _attachDvd,
              child: const Text('挂载 ISO…'),
            ),
            TextButton(
              onPressed: _saving ? null : _ejectDvd,
              child: const Text('弹出'),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
        Row(
          children: [
            Text('检查点', style: theme.textTheme.labelMedium),
            const Spacer(),
            TextButton.icon(
              onPressed: _saving ? null : _createCheckpoint,
              icon: const Icon(Icons.add_rounded, size: 15),
              label: const Text('新建'),
            ),
          ],
        ),
        if (settings.snapshots.isEmpty)
          Text('暂无检查点', style: theme.textTheme.labelSmall)
        else
          for (final snapshot in settings.snapshots)
            Row(
              children: [
                const Icon(Icons.history_rounded, size: 15),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Text(
                    '${snapshot.name} · ${snapshot.type}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelSmall,
                  ),
                ),
                TextButton(
                  onPressed:
                      _saving ? null : () => _applySnapshot(snapshot.name),
                  child: const Text('恢复'),
                ),
                TextButton(
                  onPressed:
                      _saving ? null : () => _removeSnapshot(snapshot.name),
                  child: const Text('删除'),
                ),
              ],
            ),
        if (settings.integration.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.sm),
          Text('集成服务', style: theme.textTheme.labelMedium),
          const SizedBox(height: AppSpacing.xs),
          for (final service in settings.integration)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 1),
              child: Row(
                children: [
                  Icon(
                    service.enabled
                        ? Icons.check_circle_outline_rounded
                        : Icons.remove_circle_outline_rounded,
                    size: 14,
                    color: service.enabled
                        ? palette.success
                        : theme.colorScheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      '${service.name} · ${service.status}',
                      style: theme.textTheme.labelSmall,
                    ),
                  ),
                ],
              ),
            ),
        ],
        const SizedBox(height: AppSpacing.sm),
        Text(
          '修改 CPU / 内存需要先关闭虚拟机；磁盘扩容后需在 macOS 磁盘工具中扩展分区。',
          style: theme.textTheme.labelSmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }

  Future<void> _save() async {
    final memory = int.tryParse(_memory.text.trim());
    if (memory == null || memory < 512) {
      showToast('内存需要填写不小于 512 的整数（MB）');
      return;
    }
    setState(() => _saving = true);
    try {
      await widget.controller.updateVmSettings(
        widget.vm.name,
        cpus: _cpus == _initialCpus ? null : _cpus,
        memoryMb: memory == _initialMemory ? null : memory,
        dynamicMemory:
            _dynamicMemory == _initialDynamicMemory ? null : _dynamicMemory,
        switchName: _switch.isEmpty ? null : _switch,
        checkpointsEnabled: _checkpoints,
        autoStart: _autoStart,
        autoStop: _autoStop,
      );
      await _load();
      if (mounted) showToast('设置已保存');
    } catch (error) {
      if (mounted) showToast('$error');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _resize(HyperVDiskInfo disk) async {
    final input = await showDialog<String>(
      context: context,
      builder: (dialogContext) => VmTextPromptDialog(
        title: '扩容 ${disk.fileName}',
        label: '新的容量（GB）',
        initialValue: '128',
        hint: '只能扩大不能缩小。',
        confirmLabel: '扩容',
        validator: (value) {
          final size = int.tryParse(value);
          if (size == null || size < 16) return '请输入不小于 16 的整数';
          return null;
        },
      ),
    );
    final size = int.tryParse(input ?? '');
    if (size == null || !mounted) return;
    setState(() => _saving = true);
    try {
      await widget.controller.resizeVm(widget.vm.name, disk.path, size);
      await _load();
    } catch (error) {
      if (mounted) showToast('$error');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _attachDvd() async {
    final iso = await _pickIso(context, widget.controller);
    if (iso == null || !mounted) return;
    setState(() => _saving = true);
    try {
      await widget.controller.attachDvd(widget.vm.name, iso);
      await _load();
    } catch (error) {
      if (mounted) showToast('$error');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _ejectDvd() async {
    setState(() => _saving = true);
    try {
      await widget.controller.ejectDvd(widget.vm.name);
      await _load();
    } catch (error) {
      if (mounted) showToast('$error');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _createCheckpoint() async {
    final name = await showDialog<String>(
      context: context,
      builder: (dialogContext) => VmTextPromptDialog(
        title: '新建检查点',
        label: '检查点名称',
        initialValue: 'QuickEFI-${DateTime.now().month}-${DateTime.now().day}',
        confirmLabel: '创建',
        validator: (value) => value.isEmpty ? '请输入名称' : null,
      ),
    );
    if (name == null || !mounted) return;
    setState(() => _saving = true);
    try {
      await widget.controller.createCheckpoint(widget.vm.name, name);
      await _load();
    } catch (error) {
      if (mounted) showToast('$error');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _applySnapshot(String name) async {
    final ok = await confirmVmAction(
      context,
      title: '恢复到 $name？',
      message: '当前磁盘与内存状态会被检查点覆盖，未保存的数据会丢失。',
      confirmLabel: '恢复',
    );
    if (!ok || !mounted) return;
    setState(() => _saving = true);
    try {
      await widget.controller.restoreCheckpoint(widget.vm.name, name);
      await _load();
    } catch (error) {
      if (mounted) showToast('$error');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _removeSnapshot(String name) async {
    final ok = await confirmVmAction(
      context,
      title: '删除检查点 $name？',
      message: '检查点数据会被删除，无法恢复。',
      confirmLabel: '删除',
      danger: true,
    );
    if (!ok || !mounted) return;
    setState(() => _saving = true);
    try {
      await widget.controller.deleteCheckpoint(widget.vm.name, name);
      await _load();
    } catch (error) {
      if (mounted) showToast('$error');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }
}

// --- 环境与安装介质 Tab ----------------------------------------------------

class HyperMacSetupTab extends StatelessWidget {
  const HyperMacSetupTab({super.key, required this.controller});

  final HyperMacController controller;

  @override
  Widget build(BuildContext context) {
    return AppPageContent(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: AppSpacing.sm),
          if (controller.env != null && !controller.elevated) ...[
            AppInfoBanner(
              title: '需要管理员权限',
              message: '创建、启动虚拟机与写入 EFI 磁盘需要管理员权限。'
                  '点击操作后会弹出 UAC，本程序将以管理员身份重新启动。',
              tone: AppTone.warning,
              icon: Icons.shield_outlined,
              action: TextButton(
                onPressed: () => controller.ensureElevated(),
                child: const Text('立即提权'),
              ),
            ),
            const SizedBox(height: AppSpacing.md),
          ],
          if (controller.lastError != null) ...[
            AppInfoBanner(
              message: controller.lastError!,
              tone: AppTone.danger,
              icon: Icons.error_outline_rounded,
            ),
            const SizedBox(height: AppSpacing.md),
          ],
          if (controller.mediaError != null) ...[
            AppInfoBanner(
              message: controller.mediaError!,
              tone: AppTone.danger,
              icon: Icons.error_outline_rounded,
            ),
            const SizedBox(height: AppSpacing.md),
          ],
          AppSectionLabel(
            'Hyper-V 环境',
            trailing: TextButton.icon(
              onPressed: controller.loading ? null : controller.refresh,
              icon: const Icon(Icons.refresh_rounded, size: 16),
              label: const Text('重新检查'),
            ),
          ),
          _EnvironmentCard(controller: controller),
          AppSectionLabel(
            'OpenCore EFI（MacHyperVSupport）',
            trailing: TextButton.icon(
              onPressed: controller.checkingEfi
                  ? null
                  : () => controller.loadAvailableEfi(refresh: true),
              icon: controller.checkingEfi
                  ? const SizedBox(
                      width: 12,
                      height: 12,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.refresh_rounded, size: 16),
              label: Text(controller.checkingEfi ? '读取中…' : '检查更新'),
            ),
          ),
          _EfiCard(controller: controller),
          AppSectionLabel(
            'macOS 恢复介质',
            trailing: TextButton.icon(
              onPressed: controller.loadingMedia
                  ? null
                  : () => controller.loadMedia(refreshEntries: true),
              icon: controller.loadingMedia
                  ? const SizedBox(
                      width: 12,
                      height: 12,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.refresh_rounded, size: 16),
              label: Text(controller.loadingMedia ? '刷新中…' : '刷新'),
            ),
          ),
          _RecoveryCard(controller: controller),
          AppSectionLabel('ISO 镜像'),
          _IsoCard(controller: controller),
          const SizedBox(height: AppSpacing.md),
          Text(
            'EFI 与恢复介质下载后保存在 QuickEFI 数据目录；创建虚拟机时会写入 5 GB 的 '
            'EFI 启动盘，并挂载为第一块 SCSI 磁盘。',
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
          ),
        ],
      ),
    );
  }
}

class _EnvironmentCard extends StatelessWidget {
  const _EnvironmentCard({required this.controller});

  final HyperMacController controller;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final env = controller.env;
    if (env == null) {
      return AppCard(
        child: Row(
          children: [
            const SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
            const SizedBox(width: AppSpacing.sm),
            Text(controller.loading ? '正在检查 Hyper-V…' : '尚未读取环境信息'),
          ],
        ),
      );
    }
    final palette = AppPalette.of(context);
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                env.ready
                    ? Icons.check_circle_rounded
                    : Icons.warning_amber_rounded,
                size: 18,
                color: env.ready ? palette.success : palette.warning,
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  env.ready ? 'Hyper-V 已就绪' : 'Hyper-V 尚未就绪',
                  style: theme.textTheme.titleSmall,
                ),
              ),
              if (!env.featureEnabled)
                FilledButton.icon(
                  onPressed: controller.busy
                      ? null
                      : () => runHyperMacAction(
                            context,
                            () async {
                              if (!await controller.ensureElevated()) return;
                              await controller.enableFeature();
                            },
                          ),
                  icon: const Icon(Icons.playlist_add_check_rounded, size: 16),
                  label: const Text('启用 Hyper-V'),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          _InfoRow(label: 'Windows', value: env.os),
          _InfoRow(label: 'Hyper-V 功能', value: env.featureLabel),
          _InfoRow(label: '虚拟机管理服务', value: env.vmms),
          _InfoRow(
            label: 'PowerShell 模块',
            value: env.moduleAvailable ? 'Get-VM 可用' : '不可用',
          ),
          _InfoRow(
            label: '主机资源',
            value: '${env.logicalCpus} 线程 · '
                '${formatVmBytes(env.totalRamMb * 1024 * 1024)} 内存',
          ),
          _InfoRow(
            label: '虚拟交换机',
            value: env.switches.isEmpty ? '没有可用的虚拟交换机' : env.switches.join('、'),
          ),
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: [
              OutlinedButton.icon(
                onPressed: controller.loading ? null : controller.refresh,
                icon: const Icon(Icons.refresh_rounded, size: 16),
                label: const Text('刷新状态'),
              ),
              OutlinedButton.icon(
                onPressed: () async {
                  await launchUrl(
                    Uri.parse(
                      'https://learn.microsoft.com/windows-server/virtualization/hyper-v/quick-start/enable-hyper-v',
                    ),
                    mode: LaunchMode.externalApplication,
                  );
                },
                icon: const Icon(Icons.menu_book_outlined, size: 16),
                label: const Text('启用说明'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 132,
            child: Text(
              label,
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value.isEmpty ? '—' : value,
              style: theme.textTheme.labelMedium,
            ),
          ),
        ],
      ),
    );
  }
}

class _EfiCard extends StatelessWidget {
  const _EfiCard({required this.controller});

  final HyperMacController controller;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final efi = controller.efi;
    final release = controller.availableEfi;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(
                efi == null
                    ? Icons.extension_off_outlined
                    : Icons.memory_rounded,
                size: 20,
                color: AppPalette.of(context).accent,
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      efi == null ? '尚未下载 OpenCore EFI' : 'EFI ${efi.version}',
                      style: theme.textTheme.titleSmall,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      efi == null
                          ? '来自 Qonfused/OSX-Hyper-V 的 EFI.vhdx 内容，包含 OpenCore、'
                              'MacHyperVSupport 与 post-install 脚本。'
                          : efi.directory,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              if (efi != null)
                TextButton(
                  onPressed: controller.busy
                      ? null
                      : () => controller.openVmFolder(efi.directory),
                  child: const Text('打开目录'),
                ),
              const SizedBox(width: AppSpacing.xs),
              FilledButton.icon(
                onPressed:
                    controller.downloadingEfi ? null : controller.downloadEfi,
                icon: controller.downloadingEfi
                    ? const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.download_rounded, size: 17),
                label: Text(
                  controller.downloadingEfi
                      ? '下载中…'
                      : efi == null
                          ? '下载 EFI'
                          : '重新下载',
                ),
              ),
            ],
          ),
          if (release != null) ...[
            const SizedBox(height: 6),
            Text(
              '最新发布：${release.tag} · ${release.asset.name} · '
              '${formatVmBytes(release.asset.size)}',
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
          if (controller.downloadingEfi) ...[
            const SizedBox(height: AppSpacing.sm),
            LinearProgressIndicator(value: controller.efiProgress),
            const SizedBox(height: 6),
            Text(
              controller.efiStage,
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
          const SizedBox(height: AppSpacing.sm),
          Row(
            children: [
              Expanded(
                child: Text(
                  'EFI 版本需与 VMwareOS / HyperMac 的宿主环境匹配；'
                  '更新后新建虚拟机才会使用新版本。',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
              TextButton(
                onPressed: () => launchUrl(
                  Uri.parse(HyperVService.releasesUrl),
                  mode: LaunchMode.externalApplication,
                ),
                child: const Text('打开发布页'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _RecoveryCard extends StatelessWidget {
  const _RecoveryCard({required this.controller});

  final HyperMacController controller;

  MacRecoveryEntry? _findEntry(String key) {
    for (final entry in controller.recoveryEntries) {
      if (_entryKey(entry) == key) return entry;
    }
    return null;
  }

  static String _entryKey(MacRecoveryEntry entry) =>
      '${entry.label}|${entry.boardId}|${entry.osType}|${entry.diagnostics}';

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final entries = controller.recoveryEntries;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: DropdownButtonFormField<String>(
                  isExpanded: true,
                  initialValue:
                      entries.isEmpty ? null : _entryKey(entries.first),
                  decoration: const InputDecoration(
                    labelText: '可下载的 macOS 恢复镜像',
                    helperText: '通过 macrecovery 从 Apple 服务器下载 BaseSystem.dmg',
                  ),
                  items: [
                    for (final entry in entries)
                      DropdownMenuItem(
                        value: _entryKey(entry),
                        child: Text(entry.displayLabel),
                      ),
                  ],
                  onChanged: controller.downloadingRecovery
                      ? null
                      : (value) {
                          final entry =
                              value == null ? null : _findEntry(value);
                          if (entry != null) {
                            controller.downloadRecovery(entry);
                          }
                        },
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              OutlinedButton.icon(
                onPressed: controller.downloadingRecovery
                    ? null
                    : () async {
                        final result = await FilePicker.platform.pickFiles(
                          dialogTitle: '选择 BaseSystem.dmg',
                          type: FileType.custom,
                          allowedExtensions: const ['dmg'],
                        );
                        final path = result?.files.single.path;
                        if (path == null || path.isEmpty) return;
                        await controller.importRecoveryDmg(File(path));
                      },
                icon: const Icon(Icons.folder_open_rounded, size: 16),
                label: const Text('导入 DMG'),
              ),
            ],
          ),
          if (controller.downloadingRecovery) ...[
            const SizedBox(height: AppSpacing.sm),
            const LinearProgressIndicator(),
            const SizedBox(height: 6),
            Text(
              '${controller.recoveryName ?? ''} · ${controller.recoveryStage}',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
          const SizedBox(height: AppSpacing.sm),
          if (controller.recoveries.isEmpty)
            Text(
              '还没有缓存的恢复介质。没有恢复介质时也可以创建虚拟机，'
              '之后手动把 com.apple.recovery.boot 放进 EFI 盘。',
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            )
          else
            for (final media in controller.recoveries)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Row(
                  children: [
                    const Icon(Icons.archive_outlined, size: 15),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: Text(
                        '${media.displayName} · ${formatVmBytes(media.sizeBytes)}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelMedium,
                      ),
                    ),
                    TextButton(
                      onPressed: controller.busy
                          ? null
                          : () async {
                              final ok = await confirmVmAction(
                                context,
                                title: '删除恢复介质？',
                                message: '会删除 ${media.displayName} 的本地文件，'
                                    '已创建的虚拟机不受影响。',
                                confirmLabel: '删除',
                                danger: true,
                              );
                              if (ok) {
                                await controller.deleteRecovery(media.label);
                              }
                            },
                      child: const Text('删除'),
                    ),
                  ],
                ),
              ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            '恢复介质会写入 EFI 启动盘的 com.apple.recovery.boot，'
            'OpenCore 启动菜单中显示为 EFI (dmg)。',
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

class _IsoCard extends StatelessWidget {
  const _IsoCard({required this.controller});

  final HyperMacController controller;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'ISO 会复制到 QuickEFI 数据目录，可在虚拟机设置或菜单中挂载。',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
              OutlinedButton.icon(
                onPressed: () async {
                  final path = await FilePicker.platform.pickFiles(
                    dialogTitle: '选择 ISO 镜像',
                    type: FileType.custom,
                    allowedExtensions: const ['iso'],
                  );
                  final file = path?.files.single.path;
                  if (file == null || file.isEmpty) return;
                  await controller.importIso(File(file));
                },
                icon: const Icon(Icons.add_rounded, size: 16),
                label: const Text('导入 ISO'),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          if (controller.isos.isEmpty)
            Text('没有导入的 ISO', style: theme.textTheme.labelSmall)
          else
            for (final iso in controller.isos)
              Row(
                children: [
                  const Icon(Icons.album_outlined, size: 15),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Text(
                      _fileName(iso.path),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelMedium,
                    ),
                  ),
                  TextButton(
                    onPressed: controller.busy
                        ? null
                        : () => controller.deleteIso(iso),
                    child: const Text('删除'),
                  ),
                ],
              ),
        ],
      ),
    );
  }
}

// --- 关于 Tab --------------------------------------------------------------

class HyperMacAboutTab extends StatelessWidget {
  const HyperMacAboutTab({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);

    return AppPageContent(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: AppSpacing.sm),
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.hub_rounded, size: 22, color: palette.accent),
                    const SizedBox(width: AppSpacing.sm),
                    Text('HyperMac', style: theme.textTheme.titleMedium),
                    const SizedBox(width: AppSpacing.sm),
                    const AppPill('Hyper-V · 第二代虚拟机'),
                  ],
                ),
                const SizedBox(height: AppSpacing.sm),
                Text(
                  '在 Windows 的 Hyper-V 上运行 macOS：使用 Qonfused/OSX-Hyper-V 提供的 '
                  'OpenCore EFI 与 Acidanthera 的 MacHyperVSupport 驱动，为 macOS 补充 '
                  '合成显卡、键鼠、网络与 SCSI 控制器支持。',
                  style: theme.textTheme.bodySmall?.copyWith(height: 1.7),
                ),
                const SizedBox(height: AppSpacing.md),
                Wrap(
                  spacing: AppSpacing.sm,
                  runSpacing: AppSpacing.sm,
                  children: [
                    OutlinedButton.icon(
                      onPressed: () => launchUrl(
                        Uri.parse(HyperVService.projectUrl),
                        mode: LaunchMode.externalApplication,
                      ),
                      icon: const Icon(Icons.link_rounded, size: 16),
                      label: const Text('OSX-Hyper-V'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () => launchUrl(
                        Uri.parse(HyperVService.macHyperVRepo),
                        mode: LaunchMode.externalApplication,
                      ),
                      icon: const Icon(Icons.link_rounded, size: 16),
                      label: const Text('MacHyperVSupport'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () => launchUrl(
                        Uri.parse(HyperVService.releasesUrl),
                        mode: LaunchMode.externalApplication,
                      ),
                      icon: const Icon(Icons.download_rounded, size: 16),
                      label: const Text('EFI 发布页'),
                    ),
                  ],
                ),
              ],
            ),
          ),
          AppSectionLabel('安装流程'),
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _StepRow(
                  index: 1,
                  title: '启用 Hyper-V 并准备 EFI',
                  message: '在「环境与安装介质」启用 Hyper-V（需重启），'
                      '下载与 OSX-Hyper-V 对应的 EFI 包。',
                ),
                _StepRow(
                  index: 2,
                  title: '下载 macOS 恢复镜像',
                  message: '选择 macOS 版本下载 BaseSystem.dmg，'
                      '会写入 EFI 盘的 com.apple.recovery.boot。',
                ),
                _StepRow(
                  index: 3,
                  title: '创建虚拟机并安装',
                  message: '创建第二代虚拟机后启动，在 OpenCore 菜单选择 EFI (dmg)，'
                      '进入磁盘工具格式化数据盘，再安装 macOS。',
                ),
                _StepRow(
                  index: 4,
                  title: '安装 Hyper-V 集成组件',
                  message: '首次进入系统后打开终端，执行 EFI 盘上的 '
                      'bash /Volumes/EFI/Scripts/post-install.sh，重启后显卡与时间同步可用。',
                ),
              ],
            ),
          ),
          AppSectionLabel('已知限制'),
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '• 默认只有 1024×768 的合成显卡与 8 MB 显存，没有 GPU 加速；'
                  'DDA 直通仅在 Windows Server 上支持。\n'
                  '• Hyper-V 不向 macOS 暴露音频设备。\n'
                  '• macOS 11 及以上建议至少 6–8 GB 内存，内存不足会在安装器启动时重启。\n'
                  '• Windows Server 2016 的第二代虚拟机暂不受支持。',
                  style: theme.textTheme.bodySmall?.copyWith(height: 1.7),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          Text(
            'OSX-Hyper-V 使用 BSD-3-Clause，MacHyperVSupport 使用 MIT；'
            '本页面只下载官方发布包并调用系统 Hyper-V 管理接口，不包含 Apple 软件。',
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

class _StepRow extends StatelessWidget {
  const _StepRow({
    required this.index,
    required this.title,
    required this.message,
  });

  final int index;
  final String title;
  final String message;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 22,
            height: 22,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: AppPalette.of(context).accent.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(AppRadius.xs),
            ),
            child: Text(
              '$index',
              style: theme.textTheme.labelSmall?.copyWith(
                color: AppPalette.of(context).accentStrong,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: theme.textTheme.labelMedium),
                const SizedBox(height: 2),
                Text(
                  message,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    height: 1.6,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
