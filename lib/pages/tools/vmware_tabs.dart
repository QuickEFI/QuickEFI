import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:oktoast/oktoast.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:quickefi/pages/shared/widgets/app_card.dart';
import 'package:quickefi/pages/shared/widgets/app_frame.dart';
import 'package:quickefi/pages/shared/widgets/app_ui.dart';
import 'package:quickefi/pages/tools/vm_common.dart';
import 'package:quickefi/pages/tools/vmware_page.dart';
import 'package:quickefi/utils/app_design.dart';
import 'package:quickefi/utils/image/media_library_service.dart';
import 'package:quickefi/utils/image/mac_recovery_service.dart';
import 'package:quickefi/utils/vmware/vmware_service.dart';

/// 虚拟机 Tab：列表、截图、创建、电源与快照操作。
class VMwareOsVmsTab extends StatelessWidget {
  const VMwareOsVmsTab({
    super.key,
    required this.controller,
    required this.onOpenSetup,
  });

  final VMwareOsController controller;
  final VoidCallback onOpenSetup;

  @override
  Widget build(BuildContext context) {
    if (controller.loading && controller.install == null) {
      return const Center(child: CircularProgressIndicator());
    }

    return AppPageContent(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: AppSpacing.sm),
          if (controller.install == null)
            _MissingVmware(controller: controller)
          else ...[
            _VmHeader(
              controller: controller,
              onCreate: () => openVmwareCreateDialog(
                context,
                controller,
                onOpenSetup: onOpenSetup,
              ),
              onImport: () => _importVmx(context, controller),
            ),
            const SizedBox(height: AppSpacing.md),
            if (!controller.unlocked) ...[
              AppInfoBanner(
                title: 'VMware 尚未解锁 macOS',
                message: '创建前建议先在「解锁与环境」中下载并运行 Unlocker，'
                    '否则 Apple SMC 模拟不可用，macOS 无法启动。',
                tone: AppTone.warning,
                icon: Icons.lock_outline_rounded,
                action: TextButton(
                  onPressed: onOpenSetup,
                  child: const Text('去解锁'),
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
            if (controller.vmError != null) ...[
              AppInfoBanner(
                message: controller.vmError!,
                tone: AppTone.warning,
                icon: Icons.warning_amber_rounded,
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
                  message: '解锁 VMware 后，用 BaseSystem.dmg 或 ISO 创建 macOS 虚拟机；'
                      '首次启动从安装镜像引导，安装完成后即可在列表里直接启动。',
                  actions: [
                    FilledButton.icon(
                      onPressed: controller.busy
                          ? null
                          : () => openVmwareCreateDialog(
                                context,
                                controller,
                                onOpenSetup: onOpenSetup,
                              ),
                      icon: const Icon(Icons.add_rounded, size: 17),
                      label: const Text('新建虚拟机'),
                    ),
                    OutlinedButton.icon(
                      onPressed: onOpenSetup,
                      icon: const Icon(Icons.lock_open_rounded, size: 17),
                      label: const Text('解锁与环境'),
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

class _MissingVmware extends StatelessWidget {
  const _MissingVmware({required this.controller});

  final VMwareOsController controller;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xl),
      child: AppEmptyState(
        icon: Icons.search_off_rounded,
        title: '未检测到 VMware Workstation / Player',
        message: controller.lastError ??
            '请先安装 VMware Workstation Pro 或 Player（Windows x64），'
                '安装后回到本页重新检测。',
        actions: [
          FilledButton.icon(
            onPressed: controller.loading ? null : controller.refresh,
            icon: const Icon(Icons.refresh_rounded, size: 17),
            label: const Text('重新检测'),
          ),
          OutlinedButton.icon(
            onPressed: () => launchUrl(
              Uri.parse('https://www.vmware.com/go/getworkstation-win'),
              mode: LaunchMode.externalApplication,
            ),
            icon: const Icon(Icons.download_rounded, size: 17),
            label: const Text('下载 VMware'),
          ),
        ],
      ),
    );
  }
}

class _VmHeader extends StatelessWidget {
  const _VmHeader({
    required this.controller,
    required this.onCreate,
    required this.onImport,
  });

  final VMwareOsController controller;
  final VoidCallback onCreate;
  final VoidCallback onImport;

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
          onPressed: controller.loading
              ? null
              : () async {
                  await controller.refresh();
                  await controller.captureScreenshots(force: true);
                },
          icon: const Icon(Icons.refresh_rounded, size: 18),
        ),
        const SizedBox(width: AppSpacing.xs),
        OutlinedButton.icon(
          onPressed: controller.busy ? null : onImport,
          icon: const Icon(Icons.folder_open_rounded, size: 17),
          label: const Text('导入'),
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

Future<void> _importVmx(
  BuildContext context,
  VMwareOsController controller,
) async {
  final result = await FilePicker.platform.pickFiles(
    dialogTitle: '选择虚拟机配置（.vmx）',
    type: FileType.custom,
    allowedExtensions: const ['vmx'],
  );
  final path = result?.files.single.path;
  if (path == null || path.isEmpty) return;
  if (!context.mounted) return;
  await runVmwareAction(context, () => controller.importVmx(File(path)));
}

// --- 卡片视图 --------------------------------------------------------------

class _VmCardGrid extends StatelessWidget {
  const _VmCardGrid({required this.controller});

  final VMwareOsController controller;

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

  final VMwareOsController controller;
  final VmwareVmInfo vm;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final busy = controller.vmAction == vm.name;
    final png = controller.screenshots[vm.name];

    return AppCard(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          VmPreviewSurface(
            height: 158,
            running: vm.isRunning,
            stateLabel: vm.stateLabel,
            image: png == null ? null : MemoryImage(png),
            placeholderIcon: Icons.desktop_windows_outlined,
            placeholderText: vm.isRunning ? '正在获取画面…' : '虚拟机未运行',
            overlay: vm.isRunning
                ? Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      VmOverlayButton(
                        tooltip: '刷新画面',
                        icon: Icons.photo_camera_outlined,
                        onPressed: busy
                            ? null
                            : () => controller.captureScreenshots(force: true),
                      ),
                      const SizedBox(width: 4),
                      VmOverlayButton(
                        tooltip: '打开 VMware 窗口',
                        icon: Icons.open_in_new_rounded,
                        onPressed: busy
                            ? null
                            : () => runVmwareAction(
                                  context,
                                  () => controller.openConsole(vm),
                                ),
                      ),
                    ],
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
                          : () => openVmwareSettingsDialog(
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

  final VMwareOsController controller;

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
              '双击右侧按钮打开 VMware 窗口；运行中的虚拟机会自动抓取画面。',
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

  final VMwareOsController controller;
  final VmwareVmInfo vm;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final busy = controller.vmAction == vm.name;
    final png = controller.screenshots[vm.name];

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
              child: VmPreviewSurface(
                height: 60,
                running: vm.isRunning,
                stateLabel: vm.stateLabel,
                image: png == null ? null : MemoryImage(png),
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
            tooltip: '打开 VMware 窗口',
            onPressed: busy
                ? null
                : () =>
                    runVmwareAction(context, () => controller.openConsole(vm)),
            icon: const Icon(Icons.open_in_new_rounded, size: 18),
          ),
          _VmActionMenu(controller: controller, vm: vm),
        ],
      ),
    );
  }
}

String _metaLine(VmwareVmInfo vm) {
  final parts = <String>[
    if (vm.cpus > 0) '${vm.cpus} 核',
    if (vm.memoryLabel.isNotEmpty) vm.memoryLabel,
    if (vm.diskLabel.isNotEmpty) vm.diskLabel,
    if (vm.guestLabel.isNotEmpty) vm.guestLabel,
  ];
  return parts.isEmpty ? vm.vmxPath : parts.join(' · ');
}

// --- 操作 ------------------------------------------------------------------

class _PrimaryAction extends StatelessWidget {
  const _PrimaryAction({
    required this.controller,
    required this.vm,
    required this.busy,
  });

  final VMwareOsController controller;
  final VmwareVmInfo vm;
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
    return SizedBox(
      height: 32,
      child: vm.isRunning
          ? OutlinedButton.icon(
              onPressed: () =>
                  runVmwareAction(context, () => controller.stopVm(vm)),
              icon: const Icon(Icons.stop_rounded, size: 16),
              label: const Text('关闭'),
            )
          : FilledButton.icon(
              onPressed: () =>
                  runVmwareAction(context, () => controller.startVm(vm)),
              icon: const Icon(Icons.play_arrow_rounded, size: 16),
              label: const Text('启动'),
            ),
    );
  }
}

class _VmActionMenu extends StatelessWidget {
  const _VmActionMenu({required this.controller, required this.vm});

  final VMwareOsController controller;
  final VmwareVmInfo vm;

  @override
  Widget build(BuildContext context) {
    final running = vm.isRunning;
    return PopupMenuButton<String>(
      tooltip: '更多操作',
      icon: const Icon(Icons.more_horiz_rounded, size: 18),
      onSelected: (action) => _handle(context, action),
      itemBuilder: (context) => [
        const PopupMenuItem(value: 'console', child: Text('打开 VMware 窗口')),
        if (running) ...[
          const PopupMenuItem(value: 'pause', child: Text('暂停')),
          const PopupMenuItem(value: 'unpause', child: Text('继续运行')),
          const PopupMenuItem(value: 'reset', child: Text('重启')),
          const PopupMenuItem(value: 'suspend', child: Text('挂起')),
          const PopupMenuItem(value: 'tools', child: Text('挂载 VMware Tools')),
          const PopupMenuItem(value: 'stop', child: Text('强制关机')),
        ],
        const PopupMenuItem(value: 'settings', child: Text('设置…')),
        if (!running) ...[
          const PopupMenuItem(value: 'snapshot', child: Text('快照…')),
          const PopupMenuItem(value: 'resize', child: Text('扩容磁盘…')),
          const PopupMenuItem(value: 'compact', child: Text('压缩磁盘')),
          const PopupMenuItem(value: 'installer', child: Text('挂载安装镜像…')),
        ],
        const PopupMenuItem(value: 'folder', child: Text('打开虚拟机目录')),
        const PopupMenuDivider(),
        const PopupMenuItem(value: 'delete', child: Text('删除虚拟机…')),
      ],
    );
  }

  Future<void> _handle(BuildContext context, String action) async {
    switch (action) {
      case 'console':
        await runVmwareAction(context, () => controller.openConsole(vm));
        break;
      case 'pause':
        await runVmwareAction(context, () => controller.pauseVm(vm));
        break;
      case 'unpause':
        await runVmwareAction(context, () => controller.unpauseVm(vm));
        break;
      case 'reset':
        await runVmwareAction(context, () => controller.resetVm(vm));
        break;
      case 'suspend':
        await runVmwareAction(context, () => controller.suspendVm(vm));
        break;
      case 'tools':
        await runVmwareAction(context, () => controller.attachTools(vm));
        break;
      case 'stop':
        await runVmwareAction(
          context,
          () => controller.stopVm(vm, force: true),
        );
        break;
      case 'settings':
        await openVmwareSettingsDialog(context, controller, vm);
        break;
      case 'snapshot':
        await openVmwareSnapshotsDialog(context, controller, vm);
        break;
      case 'resize':
        await _resize(context);
        break;
      case 'compact':
        await runVmwareAction(context, () => controller.compactVm(vm));
        break;
      case 'installer':
        await _installer(context);
        break;
      case 'folder':
        await controller.openFolder(vm);
        break;
      case 'delete':
        await _delete(context);
        break;
    }
  }

  Future<void> _resize(BuildContext context) async {
    final current = vm.diskSizeGb > 0 ? vm.diskSizeGb.ceil() : 64;
    final input = await showDialog<String>(
      context: context,
      builder: (dialogContext) => VmTextPromptDialog(
        title: '扩容 ${vm.name}',
        label: '新的磁盘容量（GB）',
        initialValue: '${current + 32}',
        hint: '只能扩大不能缩小；扩容后需要在 macOS 磁盘工具中扩展分区。',
        confirmLabel: '扩容',
        validator: (value) {
          final size = int.tryParse(value);
          if (size == null || size < 16) return '请输入不小于 16 的整数';
          if (size <= current) return '新容量需要大于当前容量（$current GB）';
          return null;
        },
      ),
    );
    final size = int.tryParse(input ?? '');
    if (size == null || !context.mounted) return;
    await runVmwareAction(context, () => controller.resizeVm(vm, size));
  }

  Future<void> _installer(BuildContext context) async {
    final path = await _pickImage(context, controller);
    if (path == null || !context.mounted) return;
    await runVmwareAction(
      context,
      () => controller.attachInstaller(vm, path),
    );
  }

  Future<void> _delete(BuildContext context) async {
    final ok = await confirmVmAction(
      context,
      title: '删除 ${vm.name}？',
      message: '会从 VMware 注销虚拟机并删除虚拟机目录（含虚拟磁盘与快照），'
          '无法恢复。',
      confirmLabel: '删除',
      danger: true,
    );
    if (!ok || !context.mounted) return;
    await runVmwareAction(context, () => controller.deleteVm(vm));
  }
}

/// 选择一个已缓存镜像（或浏览并导入）。
Future<String?> _pickImage(
  BuildContext context,
  VMwareOsController controller,
) async {
  final images = controller.images;
  final library = (await MediaLibraryService.list())
      .where((entry) =>
          !entry.isDirectory &&
          (entry.format == 'DMG' || entry.format == 'ISO'))
      .toList();
  if (!context.mounted) return null;
  if (images.isNotEmpty || library.isNotEmpty) {
    final candidates = <MapEntry<String, String>>[
      for (final image in images) MapEntry(image.path, _fileName(image.path)),
      for (final entry in library)
        MapEntry('library:${entry.path}', '[镜像管理] ${entry.name}'),
    ];
    final selected = await showDialog<String>(
      context: context,
      builder: (dialogContext) => SimpleDialog(
        title: const Text('选择安装镜像'),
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
      final imported = await controller.service.importImage(
        File(selected.substring('library:'.length)),
      );
      await controller.loadMedia();
      return imported.path;
    }
    if (selected != null && selected != '__browse__') return selected;
    if (selected == null) return null;
  }

  final result = await FilePicker.platform.pickFiles(
    dialogTitle: '选择 BaseSystem.dmg 或 ISO',
    type: FileType.custom,
    allowedExtensions: const ['dmg', 'iso'],
  );
  final path = result?.files.single.path;
  if (path == null || path.isEmpty) return null;
  final file = File(path);
  try {
    final imported = await controller.service.importImage(file);
    await controller.loadMedia();
    return imported.path;
  } catch (error) {
    if (context.mounted) showToast('$error');
    return null;
  }
}

String _fileName(String path) => path.split(RegExp(r'[\\/]')).last;

// --- 新建对话框 ------------------------------------------------------------

Future<void> openVmwareCreateDialog(
  BuildContext context,
  VMwareOsController controller, {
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

  final VMwareOsController controller;
  final VoidCallback onOpenSetup;

  @override
  State<_CreateVmDialog> createState() => _CreateVmDialogState();
}

class _CreateVmDialogState extends State<_CreateVmDialog> {
  final _name = TextEditingController();
  final _disk = TextEditingController(text: '80');
  final _memory = TextEditingController(text: '8192');
  final _directory = TextEditingController();
  String _guestOs = 'darwin24-64';
  String _model = VmwareService.models.first.$1;
  String _network = 'nat';
  String _image = '';
  int _cpus = 4;
  int _coresPerSocket = 2;
  bool _sound = true;
  bool _usb = true;
  bool _syncTime = true;
  bool _start = true;

  @override
  void dispose() {
    _name.dispose();
    _disk.dispose();
    _memory.dispose();
    _directory.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final controller = widget.controller;
    final images = controller.images;

    return AlertDialog(
      title: const Text('新建 VMware macOS 虚拟机'),
      content: SizedBox(
        width: 600,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (!controller.unlocked) ...[
                AppInfoBanner(
                  title: '建议先解锁 VMware',
                  message: '没有 Unlocker 补丁时 Apple SMC 不可用，macOS 无法启动。'
                      '可先创建虚拟机，解锁后再启动。',
                  tone: AppTone.warning,
                  icon: Icons.lock_outline_rounded,
                  action: TextButton(
                    onPressed: () {
                      Navigator.of(context).pop(false);
                      widget.onOpenSetup();
                    },
                    child: const Text('去解锁'),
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
                    child: DropdownButtonFormField<String>(
                      isExpanded: true,
                      initialValue: _guestOs,
                      decoration: const InputDecoration(labelText: 'macOS 版本'),
                      items: [
                        for (final item in VmwareService.guestSystems)
                          DropdownMenuItem(
                            value: item.$1,
                            child: Text(item.$2),
                          ),
                      ],
                      onChanged: (value) {
                        if (value != null) setState(() => _guestOs = value);
                      },
                    ),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      isExpanded: true,
                      initialValue: _model,
                      decoration: const InputDecoration(labelText: '机型'),
                      items: [
                        for (final item in VmwareService.models)
                          DropdownMenuItem(
                            value: item.$1,
                            child: Text(item.$1),
                          ),
                      ],
                      onChanged: (value) {
                        if (value != null) setState(() => _model = value);
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.md),
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<int>(
                      isExpanded: true,
                      initialValue: _cpus,
                      decoration: const InputDecoration(labelText: 'CPU 核心'),
                      items: const [
                        DropdownMenuItem(value: 2, child: Text('2')),
                        DropdownMenuItem(value: 4, child: Text('4')),
                        DropdownMenuItem(value: 6, child: Text('6')),
                        DropdownMenuItem(value: 8, child: Text('8')),
                        DropdownMenuItem(value: 12, child: Text('12')),
                        DropdownMenuItem(value: 16, child: Text('16')),
                      ],
                      onChanged: (value) {
                        if (value == null) return;
                        setState(() {
                          _cpus = value;
                          _coresPerSocket = value >= 2 ? 2 : value;
                        });
                      },
                    ),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: DropdownButtonFormField<int>(
                      isExpanded: true,
                      initialValue: _coresPerSocket,
                      decoration: const InputDecoration(labelText: '每插槽核心'),
                      items: [
                        for (final value in {1, 2, 4, 8})
                          if (value <= _cpus)
                            DropdownMenuItem(
                                value: value, child: Text('$value')),
                      ],
                      onChanged: (value) {
                        if (value != null) {
                          setState(() => _coresPerSocket = value);
                        }
                      },
                    ),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: TextField(
                      controller: _memory,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: '内存（MB）',
                        hintText: '8192',
                      ),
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
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: '磁盘容量（GB）',
                      ),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      isExpanded: true,
                      initialValue: _network,
                      decoration: const InputDecoration(labelText: '网络'),
                      items: const [
                        DropdownMenuItem(value: 'nat', child: Text('NAT')),
                        DropdownMenuItem(value: 'bridged', child: Text('桥接')),
                        DropdownMenuItem(value: 'hostonly', child: Text('仅主机')),
                      ],
                      onChanged: (value) {
                        if (value != null) setState(() => _network = value);
                      },
                    ),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: TextField(
                      controller: _directory,
                      decoration: const InputDecoration(
                        labelText: '目录（可选）',
                        hintText: '留空使用 QuickEFI 数据目录',
                      ),
                    ),
                  ),
                ],
              ),
              const Divider(height: AppSpacing.xl),
              Text('安装镜像', style: theme.textTheme.labelMedium),
              const SizedBox(height: AppSpacing.sm),
              DropdownButtonFormField<String>(
                isExpanded: true,
                initialValue: _image,
                decoration: const InputDecoration(
                  labelText: 'BaseSystem.dmg / ISO',
                  helperText: 'DMG 会转换为 flat VMDK 并挂载为第二块 SATA 磁盘',
                ),
                items: [
                  const DropdownMenuItem(value: '', child: Text('不使用（稍后手动挂载）')),
                  for (final image in images)
                    DropdownMenuItem(
                      value: image.path,
                      child: Text(
                        _fileName(image.path),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                onChanged: (value) => setState(() => _image = value ?? ''),
              ),
              if (images.isEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  '还没有缓存镜像：可在「解锁与环境」下载 macOS 恢复镜像，或导入本地 DMG/ISO。',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
              const SizedBox(height: AppSpacing.sm),
              Wrap(
                spacing: AppSpacing.lg,
                children: [
                  _Check(
                    label: '声卡',
                    value: _sound,
                    onChanged: (value) => setState(() => _sound = value),
                  ),
                  _Check(
                    label: 'USB 3.0',
                    value: _usb,
                    onChanged: (value) => setState(() => _usb = value),
                  ),
                  _Check(
                    label: '时间同步',
                    value: _syncTime,
                    onChanged: (value) => setState(() => _syncTime = value),
                  ),
                  _Check(
                    label: '创建后启动',
                    value: _start,
                    onChanged: (value) => setState(() => _start = value),
                  ),
                ],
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
        FilledButton(onPressed: _submit, child: const Text('创建')),
      ],
    );
  }

  void _submit() {
    final name = _name.text.trim();
    if (name.isEmpty) {
      showToast('请输入虚拟机名称');
      return;
    }
    final memoryMb = int.tryParse(_memory.text.trim());
    final diskGb = int.tryParse(_disk.text.trim());
    if (memoryMb == null || memoryMb < 2048) {
      showToast('内存至少需要 2048 MB');
      return;
    }
    if (diskGb == null || diskGb < 16) {
      showToast('磁盘容量至少 16 GB');
      return;
    }
    String boardId = '';
    for (final item in VmwareService.models) {
      if (item.$1 == _model) boardId = item.$2;
    }
    final navigator = Navigator.of(context);
    final controller = widget.controller;
    navigator.pop(true);
    runVmwareAction(context, () {
      return controller.createVm(
        name: name,
        guestOs: _guestOs,
        model: _model,
        boardId: boardId,
        cpus: _cpus,
        coresPerSocket: _coresPerSocket,
        memoryMb: memoryMb,
        diskGb: diskGb,
        network: _network,
        sound: _sound,
        usb: _usb,
        syncTime: _syncTime,
        directory: _directory.text.trim(),
        installerImage: _image.isEmpty ? null : File(_image),
        startAfterCreate: _start,
      );
    });
  }
}

class _Check extends StatelessWidget {
  const _Check({
    required this.label,
    required this.value,
    required this.onChanged,
  });

  final String label;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Checkbox(
          value: value,
          onChanged: (next) => onChanged(next ?? false),
        ),
        Text(label, style: Theme.of(context).textTheme.labelMedium),
      ],
    );
  }
}

// --- 设置对话框 ------------------------------------------------------------

Future<void> openVmwareSettingsDialog(
  BuildContext context,
  VMwareOsController controller,
  VmwareVmInfo vm,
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

  final VMwareOsController controller;
  final VmwareVmInfo vm;

  @override
  State<_VmSettingsDialog> createState() => _VmSettingsDialogState();
}

class _VmSettingsDialogState extends State<_VmSettingsDialog> {
  late final TextEditingController _memory =
      TextEditingController(text: '${widget.vm.memoryMb}');
  late int _cpus = widget.vm.cpus;
  late int _coresPerSocket = widget.vm.coresPerSocket;
  late String _network = widget.vm.networkType;
  late String _model = widget.vm.model;
  late String _guestOs = widget.vm.guestOs;
  late bool _sound = widget.vm.hasSound;
  late bool _usb = widget.vm.hasUsb;
  late bool _syncTime = widget.vm.syncTime;
  bool _saving = false;

  @override
  void dispose() {
    _memory.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final vm = widget.vm;
    final running = vm.isRunning;
    final models = <String>{
      ...VmwareService.models.map((item) => item.$1),
      if (_model.isNotEmpty) _model,
    }.toList();
    final networkOptions = <String>{
      'nat',
      'bridged',
      'hostonly',
      if (_network.isNotEmpty) _network,
    }.toList();

    return AlertDialog(
      title: Text('${vm.name} 设置'),
      content: SizedBox(
        width: 620,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * 0.7,
          ),
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  decoration: BoxDecoration(
                    color: AppPalette.of(context)
                        .surfaceMuted
                        .withValues(alpha: 0.36),
                    borderRadius: BorderRadius.circular(AppRadius.sm),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${vm.stateLabel} · ${vm.guestLabel} · '
                        '${vm.diskLabel.isEmpty ? '磁盘未知' : '磁盘 ${vm.diskLabel}'}',
                        style: theme.textTheme.labelMedium,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        vm.vmxPath,
                        style: monoStyle(context),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      Row(
                        children: [
                          TextButton.icon(
                            onPressed: () => widget.controller.openConsole(vm),
                            icon: const Icon(
                              Icons.open_in_new_rounded,
                              size: 16,
                            ),
                            label: const Text('打开 VMware 窗口'),
                          ),
                          TextButton.icon(
                            onPressed: () => widget.controller.openFolder(vm),
                            icon:
                                const Icon(Icons.folder_open_rounded, size: 16),
                            label: const Text('打开目录'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        isExpanded: true,
                        initialValue: _guestOs,
                        decoration:
                            const InputDecoration(labelText: 'macOS 版本'),
                        items: [
                          for (final item in VmwareService.guestSystems)
                            DropdownMenuItem(
                              value: item.$1,
                              child: Text(item.$2),
                            ),
                        ],
                        onChanged: (value) {
                          if (value != null) setState(() => _guestOs = value);
                        },
                      ),
                    ),
                    const SizedBox(width: AppSpacing.md),
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        isExpanded: true,
                        initialValue: models.contains(_model) ? _model : null,
                        decoration: const InputDecoration(labelText: '机型'),
                        items: [
                          for (final item in models)
                            DropdownMenuItem(
                              value: item,
                              child: Text(item),
                            ),
                        ],
                        onChanged: (value) =>
                            setState(() => _model = value ?? _model),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.md),
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<int>(
                        isExpanded: true,
                        initialValue: _cpus,
                        decoration: InputDecoration(
                          labelText: 'CPU 核心',
                          helperText: running ? '需关闭虚拟机后修改' : null,
                        ),
                        items: [
                          for (final value in {2, 4, 6, 8, 12, 16})
                            DropdownMenuItem(
                              value: value,
                              child: Text('$value'),
                            ),
                        ],
                        onChanged: running
                            ? null
                            : (value) {
                                if (value != null) {
                                  setState(() {
                                    _cpus = value;
                                    if (_coresPerSocket > value) {
                                      _coresPerSocket = 1;
                                    }
                                  });
                                }
                              },
                      ),
                    ),
                    const SizedBox(width: AppSpacing.md),
                    Expanded(
                      child: DropdownButtonFormField<int>(
                        isExpanded: true,
                        initialValue:
                            _coresPerSocket <= 0 ? 1 : _coresPerSocket,
                        decoration: const InputDecoration(labelText: '每插槽核心'),
                        items: [
                          for (final value in {1, 2, 4, 8})
                            if (value <= _cpus)
                              DropdownMenuItem(
                                value: value,
                                child: Text('$value'),
                              ),
                        ],
                        onChanged: (value) => setState(
                          () => _coresPerSocket = value ?? _coresPerSocket,
                        ),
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
                  initialValue: _network,
                  decoration: const InputDecoration(labelText: '网络'),
                  items: [
                    for (final value in networkOptions)
                      DropdownMenuItem(
                        value: value,
                        child: Text(
                          switch (value) {
                            'nat' => 'NAT',
                            'bridged' => '桥接',
                            'hostonly' => '仅主机',
                            _ => value,
                          },
                        ),
                      ),
                  ],
                  onChanged: (value) =>
                      setState(() => _network = value ?? _network),
                ),
                const SizedBox(height: AppSpacing.xs),
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  value: _sound,
                  onChanged: (value) => setState(() => _sound = value),
                  title: const Text('声卡'),
                ),
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  value: _usb,
                  onChanged: (value) => setState(() => _usb = value),
                  title: const Text('USB 3.0 控制器'),
                ),
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  value: _syncTime,
                  onChanged: (value) => setState(() => _syncTime = value),
                  title: const Text('与主机同步时间'),
                ),
                const SizedBox(height: AppSpacing.sm),
                Text('光驱', style: theme.textTheme.labelMedium),
                const SizedBox(height: AppSpacing.xs),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        vm.installerFile.isEmpty
                            ? '未挂载安装镜像'
                            : _fileName(vm.installerFile),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelSmall,
                      ),
                    ),
                    TextButton(
                      onPressed: _saving ? null : _attachInstaller,
                      child: const Text('更换…'),
                    ),
                    TextButton(
                      onPressed: _saving ? null : _ejectInstaller,
                      child: const Text('弹出'),
                    ),
                  ],
                ),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        vm.toolsFile.isEmpty
                            ? '未挂载 VMware Tools'
                            : _fileName(vm.toolsFile),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelSmall,
                      ),
                    ),
                    TextButton(
                      onPressed: _saving ? null : _attachTools,
                      child: const Text('挂载 Tools'),
                    ),
                    TextButton(
                      onPressed: _saving ? null : _ejectTools,
                      child: const Text('弹出'),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.sm),
                Row(
                  children: [
                    Text('快照', style: theme.textTheme.labelMedium),
                    const Spacer(),
                    TextButton.icon(
                      onPressed: () => openVmwareSnapshotsDialog(
                        context,
                        widget.controller,
                        vm,
                      ),
                      icon: const Icon(Icons.history_rounded, size: 16),
                      label: const Text('管理快照'),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.sm),
                Text(
                  'CPU / 内存设置需要关闭虚拟机；机型与 macOS 版本会改变 board-id，'
                  '可能导致已安装系统需要重新登录 iCloud。',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('关闭'),
        ),
        FilledButton(
          onPressed: _saving ? null : _save,
          child: Text(_saving ? '保存中…' : '保存设置'),
        ),
      ],
    );
  }

  Future<void> _save() async {
    final memory = int.tryParse(_memory.text.trim());
    if (memory == null || memory < 2048) {
      showToast('内存至少需要 2048 MB');
      return;
    }
    String boardId = '';
    for (final item in VmwareService.models) {
      if (item.$1 == _model) boardId = item.$2;
    }
    setState(() => _saving = true);
    try {
      await widget.controller.updateVmSettings(
        widget.vm,
        cpus: _cpus,
        coresPerSocket: _coresPerSocket,
        memoryMb: memory,
        network: _network,
        sound: _sound,
        usb: _usb,
        syncTime: _syncTime,
        model: _model,
        boardId: boardId.isEmpty ? null : boardId,
        guestOs: _guestOs,
      );
      if (mounted) {
        Navigator.of(context).pop();
        showToast('设置已保存');
      }
    } catch (error) {
      if (mounted) showToast('$error');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _attachInstaller() async {
    final path = await _pickImage(context, widget.controller);
    if (path == null || !mounted) return;
    setState(() => _saving = true);
    try {
      await widget.controller.attachInstaller(widget.vm, path);
      if (mounted) Navigator.of(context).pop();
    } catch (error) {
      if (mounted) showToast('$error');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _ejectInstaller() async {
    setState(() => _saving = true);
    try {
      await widget.controller.ejectInstaller(widget.vm);
      if (mounted) Navigator.of(context).pop();
    } catch (error) {
      if (mounted) showToast('$error');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _attachTools() async {
    setState(() => _saving = true);
    try {
      await widget.controller.attachTools(widget.vm);
      if (mounted) Navigator.of(context).pop();
    } catch (error) {
      if (mounted) showToast('$error');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _ejectTools() async {
    setState(() => _saving = true);
    try {
      await widget.controller.ejectTools(widget.vm);
      if (mounted) Navigator.of(context).pop();
    } catch (error) {
      if (mounted) showToast('$error');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }
}

// --- 快照对话框 ------------------------------------------------------------

Future<void> openVmwareSnapshotsDialog(
  BuildContext context,
  VMwareOsController controller,
  VmwareVmInfo vm,
) async {
  await showDialog<void>(
    context: context,
    builder: (dialogContext) => _SnapshotsDialog(
      controller: controller,
      vm: vm,
    ),
  );
}

class _SnapshotsDialog extends StatefulWidget {
  const _SnapshotsDialog({required this.controller, required this.vm});

  final VMwareOsController controller;
  final VmwareVmInfo vm;

  @override
  State<_SnapshotsDialog> createState() => _SnapshotsDialogState();
}

class _SnapshotsDialogState extends State<_SnapshotsDialog> {
  List<VmwareSnapshot> _snapshots = const [];
  bool _loading = true;
  bool _working = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final snapshots = await widget.controller.loadSnapshots(widget.vm);
      if (!mounted) return;
      setState(() {
        _snapshots = snapshots;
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
    final theme = Theme.of(context);
    return AlertDialog(
      title: Text('${widget.vm.name} 快照'),
      content: SizedBox(
        width: 520,
        height: 320,
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : _error != null
                ? AppEmptyState(
                    icon: Icons.error_outline_rounded,
                    title: '读取快照失败',
                    message: _error,
                    actions: [
                      FilledButton(onPressed: _load, child: const Text('重试')),
                    ],
                  )
                : _snapshots.isEmpty
                    ? AppEmptyState(
                        icon: Icons.history_toggle_off_rounded,
                        title: '暂无快照',
                        message: '快照会保存虚拟机的磁盘状态，可在安装或升级前创建。',
                        compact: true,
                        actions: [
                          FilledButton.icon(
                            onPressed: _working ? null : _create,
                            icon: const Icon(Icons.add_rounded, size: 16),
                            label: const Text('新建快照'),
                          ),
                        ],
                      )
                    : ListView.separated(
                        itemCount: _snapshots.length,
                        separatorBuilder: (_, __) => const Divider(height: 1),
                        itemBuilder: (context, index) {
                          final snapshot = _snapshots[index];
                          return ListTile(
                            dense: true,
                            leading:
                                const Icon(Icons.history_rounded, size: 18),
                            title: Text(
                              snapshot.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.labelMedium,
                            ),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                TextButton(
                                  onPressed: _working
                                      ? null
                                      : () => _revert(snapshot.name),
                                  child: const Text('恢复'),
                                ),
                                TextButton(
                                  onPressed: _working
                                      ? null
                                      : () => _delete(snapshot.name),
                                  child: const Text('删除'),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
      ),
      actions: [
        if (!_loading && _error == null && _snapshots.isNotEmpty)
          TextButton.icon(
            onPressed: _working ? null : _create,
            icon: const Icon(Icons.add_rounded, size: 16),
            label: const Text('新建快照'),
          ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('关闭'),
        ),
      ],
    );
  }

  Future<void> _create() async {
    final name = await showDialog<String>(
      context: context,
      builder: (dialogContext) => VmTextPromptDialog(
        title: '新建快照',
        label: '快照名称',
        initialValue: 'QuickEFI-${DateTime.now().month}-${DateTime.now().day}',
        confirmLabel: '创建',
        validator: (value) => value.isEmpty ? '请输入名称' : null,
      ),
    );
    if (name == null || !mounted) return;
    setState(() => _working = true);
    try {
      await widget.controller.createSnapshot(widget.vm, name);
      await _load();
    } catch (error) {
      if (mounted) showToast('$error');
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  Future<void> _revert(String name) async {
    final ok = await confirmVmAction(
      context,
      title: '恢复到 $name？',
      message: '当前磁盘状态会被快照覆盖，未保存的数据会丢失。',
      confirmLabel: '恢复',
    );
    if (!ok || !mounted) return;
    setState(() => _working = true);
    try {
      await widget.controller.revertSnapshot(widget.vm, name);
      await _load();
    } catch (error) {
      if (mounted) showToast('$error');
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  Future<void> _delete(String name) async {
    final ok = await confirmVmAction(
      context,
      title: '删除快照 $name？',
      message: '快照数据会被删除，无法恢复。',
      confirmLabel: '删除',
      danger: true,
    );
    if (!ok || !mounted) return;
    setState(() => _working = true);
    try {
      await widget.controller.deleteSnapshot(widget.vm, name);
      await _load();
    } catch (error) {
      if (mounted) showToast('$error');
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }
}

// --- 解锁与环境 Tab --------------------------------------------------------

class VMwareOsSetupTab extends StatelessWidget {
  const VMwareOsSetupTab({super.key, required this.controller});

  final VMwareOsController controller;

  @override
  Widget build(BuildContext context) {
    return AppPageContent(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: AppSpacing.sm),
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
            'VMware 环境',
            trailing: TextButton.icon(
              onPressed: controller.loading ? null : controller.refresh,
              icon: const Icon(Icons.refresh_rounded, size: 16),
              label: const Text('重新检测'),
            ),
          ),
          _VmwareCard(controller: controller),
          AppSectionLabel(
            'macOS Unlocker',
            trailing: TextButton.icon(
              onPressed: controller.checkingUnlocker
                  ? null
                  : () => controller.loadAvailableUnlocker(refresh: true),
              icon: controller.checkingUnlocker
                  ? const SizedBox(
                      width: 12,
                      height: 12,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.refresh_rounded, size: 16),
              label: Text(controller.checkingUnlocker ? '读取中…' : '检查更新'),
            ),
          ),
          _UnlockerCard(controller: controller),
          AppSectionLabel(
            '安装镜像',
            trailing: TextButton.icon(
              onPressed: controller.loadingMedia ? null : controller.loadMedia,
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
          _ImagesCard(controller: controller),
          const SizedBox(height: AppSpacing.md),
          Text(
            '解锁补丁会在 VMware 升级后被覆盖；升级 Workstation/Player 后需要重新解锁。',
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
          ),
        ],
      ),
    );
  }
}

class _VmwareCard extends StatelessWidget {
  const _VmwareCard({required this.controller});

  final VMwareOsController controller;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final install = controller.install;
    final palette = AppPalette.of(context);
    if (install == null) {
      return AppCard(
        child: Row(
          children: [
            Icon(Icons.search_off_rounded, size: 18, color: palette.warning),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Text(
                controller.loading
                    ? '正在检测 VMware…'
                    : '未检测到 VMware Workstation/Player',
                style: theme.textTheme.labelMedium,
              ),
            ),
            OutlinedButton(
              onPressed: () => launchUrl(
                Uri.parse('https://www.vmware.com/go/getworkstation-win'),
                mode: LaunchMode.externalApplication,
              ),
              child: const Text('下载 VMware'),
            ),
          ],
        ),
      );
    }
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.check_circle_rounded,
                  size: 18, color: palette.success),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  '${install.product} ${install.version}',
                  style: theme.textTheme.titleSmall,
                ),
              ),
              OutlinedButton.icon(
                onPressed: () => controller.service.openVmware(install),
                icon: const Icon(Icons.open_in_new_rounded, size: 16),
                label: const Text('打开 VMware'),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          _InfoRow(label: '安装目录', value: install.installDir),
          _InfoRow(
            label: '构建版本',
            value: install.build.isEmpty ? install.version : install.build,
          ),
          _InfoRow(
            label: '主机 CPU',
            value: '${install.cpuName}'
                '${install.isAmdHost ? '（AMD：自动写入 CPUID 伪装）' : ''}',
          ),
          _InfoRow(
            label: 'vmrun',
            value: install.vmrunPath,
          ),
          const SizedBox(height: AppSpacing.xs),
          Row(
            children: [
              const Icon(Icons.info_outline_rounded, size: 14),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  '创建前请退出所有 VMware 窗口与虚拟机，解锁时服务会被临时停止。',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _UnlockerCard extends StatelessWidget {
  const _UnlockerCard({required this.controller});

  final VMwareOsController controller;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tool = controller.unlocker;
    final release = controller.availableUnlocker;
    final palette = AppPalette.of(context);
    final status = controller.status;

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(
                tool == null ? Icons.extension_off_outlined : Icons.key_rounded,
                size: 20,
                color: palette.accent,
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      tool == null
                          ? '尚未下载 Unlocker 工具'
                          : 'Unlocker ${tool.version}',
                      style: theme.textTheme.titleSmall,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      tool == null
                          ? '来自 DrDonk/unlocker 的官方 unlock / relock / check 工具与 darwin.iso。'
                          : tool.directory,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              if (tool != null)
                TextButton(
                  onPressed: () => launchUrl(
                    Uri.parse(VmwareService.releasesUrl),
                    mode: LaunchMode.externalApplication,
                  ),
                  child: const Text('发布页'),
                ),
              const SizedBox(width: AppSpacing.xs),
              FilledButton.icon(
                onPressed: controller.downloadingUnlocker
                    ? null
                    : controller.downloadUnlocker,
                icon: controller.downloadingUnlocker
                    ? const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.download_rounded, size: 17),
                label: Text(
                  controller.downloadingUnlocker
                      ? '下载中…'
                      : tool == null
                          ? '下载工具'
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
          if (controller.downloadingUnlocker) ...[
            const SizedBox(height: AppSpacing.sm),
            LinearProgressIndicator(value: controller.unlockerProgress),
            const SizedBox(height: 6),
            Text(
              controller.unlockerStage,
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
          const SizedBox(height: AppSpacing.sm),
          Container(
            padding: const EdgeInsets.all(AppSpacing.md),
            decoration: BoxDecoration(
              color: palette.surfaceMuted.withValues(alpha: 0.36),
              borderRadius: BorderRadius.circular(AppRadius.sm),
            ),
            child: Row(
              children: [
                Icon(
                  status.patched
                      ? Icons.verified_rounded
                      : Icons.lock_outline_rounded,
                  size: 18,
                  color: status.patched ? palette.success : palette.warning,
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('补丁状态：${status.label}',
                          style: theme.textTheme.labelMedium),
                      const SizedBox(height: 2),
                      Text(
                        status.patched
                            ? 'vmwarebase.dll 与 vmware-vmx 已打补丁，可以选择 Apple macOS 客户机。'
                            : '运行解锁后，VMware 的客户机类型会出现 Apple macOS，'
                                '并且 Apple SMC 设备可用。',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: [
              OutlinedButton.icon(
                onPressed: tool == null || controller.patching
                    ? null
                    : () => runVmwareAction(context, controller.checkPatch),
                icon: const Icon(Icons.fact_check_outlined, size: 16),
                label: const Text('检查状态'),
              ),
              FilledButton.icon(
                onPressed: tool == null || controller.patching
                    ? null
                    : () => _apply(context, unlock: true),
                icon: const Icon(Icons.lock_open_rounded, size: 16),
                label: Text(controller.patching ? '执行中…' : '解锁 macOS'),
              ),
              OutlinedButton.icon(
                onPressed: tool == null || controller.patching
                    ? null
                    : () => _apply(context, unlock: false),
                icon: const Icon(Icons.lock_rounded, size: 16),
                label: const Text('移除补丁'),
              ),
            ],
          ),
          if (controller.patching || controller.patchLog.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.md),
            VmLogPanel(
              lines: controller.patchLog,
              title: 'Unlocker 输出',
              running: controller.patching,
              failed: controller.lastError != null,
              height: 180,
            ),
          ],
          const SizedBox(height: AppSpacing.sm),
          Text(
            '解锁需要管理员权限；请先关闭 VMware 与所有正在运行的虚拟机。'
            'VMware 升级后补丁会失效，需要重新解锁。解锁完成后建议以普通权限重新启动 '
            'QuickEFI 再启动虚拟机（VMware 不推荐以管理员身份运行虚拟机）。',
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _apply(BuildContext context, {required bool unlock}) async {
    final ok = await confirmVmAction(
      context,
      title: unlock ? '解锁 VMware macOS 支持？' : '移除 Unlocker 补丁？',
      message: unlock
          ? '将停止 VMware 服务并修改 vmwarebase.dll 与 vmware-vmx 文件；'
              '请先保存工作并关闭所有虚拟机。'
          : '将恢复备份的原始文件并删除已复制的 darwin.iso；'
              '之后 macOS 虚拟机将无法启动。',
      confirmLabel: unlock ? '解锁' : '移除',
    );
    if (!ok || !context.mounted) return;
    await runVmwareAction(
      context,
      unlock ? controller.applyUnlock : controller.applyRelock,
    );
  }
}

class _ImagesCard extends StatelessWidget {
  const _ImagesCard({required this.controller});

  final VMwareOsController controller;

  static String _entryKey(MacRecoveryEntry entry) =>
      '${entry.label}|${entry.boardId}|${entry.osType}|${entry.diagnostics}';

  MacRecoveryEntry? _findEntry(String key) {
    for (final entry in controller.recoveryEntries) {
      if (_entryKey(entry) == key) return entry;
    }
    return null;
  }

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
                    labelText: '下载 macOS 恢复镜像',
                    helperText: 'macrecovery 下载 BaseSystem.dmg，用于转换安装盘',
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
                          if (entry != null) controller.downloadRecovery(entry);
                        },
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              OutlinedButton.icon(
                onPressed: () async {
                  final result = await FilePicker.platform.pickFiles(
                    dialogTitle: '选择 BaseSystem.dmg 或 ISO',
                    type: FileType.custom,
                    allowedExtensions: const ['dmg', 'iso'],
                  );
                  final path = result?.files.single.path;
                  if (path == null || path.isEmpty) return;
                  if (!context.mounted) return;
                  await runVmwareAction(
                    context,
                    () => controller.importImage(File(path)),
                  );
                },
                icon: const Icon(Icons.add_rounded, size: 16),
                label: const Text('导入镜像'),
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
          if (controller.images.isEmpty)
            Text(
              '还没有缓存镜像。BaseSystem.dmg 会在创建虚拟机时转换为 flat VMDK；'
              'ISO 可直接挂载为虚拟光驱。',
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            )
          else
            for (final image in controller.images)
              Row(
                children: [
                  Icon(
                    image.path.toLowerCase().endsWith('.iso')
                        ? Icons.album_outlined
                        : Icons.cloud_download_outlined,
                    size: 15,
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Text(
                      _fileName(image.path),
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
                              title: '删除安装镜像？',
                              message: '会删除本地文件，已创建的虚拟机不受影响。',
                              confirmLabel: '删除',
                              danger: true,
                            );
                            if (ok) {
                              if (!context.mounted) return;
                              await runVmwareAction(
                                context,
                                () => controller.deleteImage(image),
                              );
                            }
                          },
                    child: const Text('删除'),
                  ),
                ],
              ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            'DMG 转换使用 QuickEFI 内置的 UDIF 解析器，还原为原始的 GPT 磁盘镜像，'
            '再写成 VMware 的 monolithicFlat 磁盘。',
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

// --- 关于 Tab --------------------------------------------------------------

class VMwareOsAboutTab extends StatelessWidget {
  const VMwareOsAboutTab({super.key});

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
                    Icon(
                      Icons.desktop_windows_rounded,
                      size: 22,
                      color: palette.accent,
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Text('VMwareOS', style: theme.textTheme.titleMedium),
                    const SizedBox(width: AppSpacing.sm),
                    const AppPill('Workstation / Player'),
                  ],
                ),
                const SizedBox(height: AppSpacing.sm),
                Text(
                  '在 VMware Workstation/Player 上运行 macOS：通过 DrDonk/unlocker 的补丁'
                  '启用 Apple SMC 与 macOS 客户机类型，再按 Unlocker 的 macOS 模板'
                  '生成 .vmx（MacBookPro15,1 + board-id + vmxnet3 + hdaudio）。',
                  style: theme.textTheme.bodySmall?.copyWith(height: 1.7),
                ),
                const SizedBox(height: AppSpacing.md),
                Wrap(
                  spacing: AppSpacing.sm,
                  runSpacing: AppSpacing.sm,
                  children: [
                    OutlinedButton.icon(
                      onPressed: () => launchUrl(
                        Uri.parse(VmwareService.projectUrl),
                        mode: LaunchMode.externalApplication,
                      ),
                      icon: const Icon(Icons.link_rounded, size: 16),
                      label: const Text('DrDonk/unlocker'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () => launchUrl(
                        Uri.parse(VmwareService.releasesUrl),
                        mode: LaunchMode.externalApplication,
                      ),
                      icon: const Icon(Icons.download_rounded, size: 16),
                      label: const Text('Unlocker 发布页'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () => launchUrl(
                        Uri.parse('https://github.com/DrDonk/OC4VM'),
                        mode: LaunchMode.externalApplication,
                      ),
                      icon: const Icon(Icons.science_outlined, size: 16),
                      label: const Text('OC4VM（无需补丁）'),
                    ),
                  ],
                ),
              ],
            ),
          ),
          AppSectionLabel('工作流程'),
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _StepRow(
                  index: 1,
                  title: '安装 VMware 并下载 Unlocker',
                  message: '支持 Workstation Pro / Player 16、17、25、26。'
                      '在「解锁与环境」下载官方发布的 unlock.exe 等工具。',
                ),
                _StepRow(
                  index: 2,
                  title: '解锁 macOS 支持',
                  message: '关闭 VMware 与虚拟机后点击「解锁 macOS」，'
                      '工具会停止服务、备份并修改 vmwarebase.dll 与 vmware-vmx。',
                ),
                _StepRow(
                  index: 3,
                  title: '准备安装镜像',
                  message: '下载 BaseSystem.dmg 或导入 ISO；DMG 会转换为 flat VMDK，'
                      'ISO 直接挂载为光驱。',
                ),
                _StepRow(
                  index: 4,
                  title: '创建并安装',
                  message: '创建虚拟机后启动，从安装镜像引导进入恢复模式，'
                      '用磁盘工具格式化 SATA 数据盘并安装 macOS。',
                ),
                _StepRow(
                  index: 5,
                  title: '安装 VMware Tools',
                  message: '系统中挂载 darwin.iso（Unlocker 自带），'
                      '安装后在「设置」中可启用时间同步与分辨率自适应。',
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
                  '• Unlocker 不能为 AMD 主机添加内核补丁；AMD 平台需要额外的 oc4vm '
                  '或 AMD_Vanilla 内核补丁，本页只写入 CPUID 伪装。\n'
                  '• 不支持 Apple Silicon 宿主或 ARM 版 Windows。\n'
                  '• 无 GPU 加速；音频、USB 与网络依赖 VMware 的虚拟设备。\n'
                  '• macOS 27 起将移除 Intel 支持，未来版本可能无法安装。',
                  style: theme.textTheme.bodySmall?.copyWith(height: 1.7),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          Text(
            'DrDonk/unlocker 使用 MIT 许可证；其中包含的 VMware Tools darwin.iso '
            '版权归 Broadcom/VMware 所有。本页面只调用官方工具，不修改其逻辑。',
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
            width: 96,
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
