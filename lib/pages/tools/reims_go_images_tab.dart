import 'package:flutter/material.dart';
import 'package:oktoast/oktoast.dart';
import 'package:quickefi/pages/shared/widgets/app_card.dart';
import 'package:quickefi/pages/shared/widgets/app_frame.dart';
import 'package:quickefi/pages/shared/widgets/app_ui.dart';
import 'package:quickefi/pages/tools/reims_go_page.dart';
import 'package:quickefi/utils/app_design.dart';
import 'package:quickefi/utils/file_util.dart';
import 'package:quickefi/utils/reims/reims_go_service.dart';

/// 第一个 Tab：镜像（虚拟机）列表与创建、启停。
class ReimsGoImagesTab extends StatelessWidget {
  const ReimsGoImagesTab({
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
            _MissingComponents(
              controller: controller,
              onOpenInstall: onOpenInstall,
            )
          else
            _buildList(context),
        ],
      ),
    );
  }

  Widget _buildList(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Text('镜像列表', style: theme.textTheme.titleMedium),
            const SizedBox(width: AppSpacing.sm),
            Text(
              '${controller.vms.length} 个',
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const Spacer(),
            IconButton(
              tooltip: '刷新',
              onPressed: controller.loading ? null : controller.refresh,
              icon: const Icon(Icons.refresh_rounded, size: 18),
            ),
            const SizedBox(width: AppSpacing.xs),
            FilledButton.icon(
              onPressed: controller.busy ? null : () => _createVm(context),
              icon: const Icon(Icons.add_rounded, size: 17),
              label: const Text('新建镜像'),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
        if (controller.busy)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.sm),
            child: AppInfoBanner(
              title: controller.busyLabel ?? '正在执行',
              message: '请稍候，任务完成后会自动刷新列表。',
              tone: AppTone.accent,
              icon: Icons.hourglass_top_rounded,
              action: const SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ),
          ),
        if (controller.lastError != null)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.sm),
            child: AppInfoBanner(
              title: '操作失败',
              message: controller.lastError!,
              tone: AppTone.danger,
              icon: Icons.error_outline_rounded,
            ),
          ),
        if (controller.notice != null)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.sm),
            child: AppInfoBanner(
              message: controller.notice!,
              tone: AppTone.success,
              icon: Icons.check_circle_outline_rounded,
            ),
          ),
        if (controller.vmError != null)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.sm),
            child: AppInfoBanner(
              title: '镜像列表读取失败',
              message: controller.vmError!,
              tone: AppTone.warning,
              icon: Icons.cloud_off_rounded,
              action: TextButton(
                onPressed: controller.refresh,
                child: const Text('重试'),
              ),
            ),
          ),
        if (!controller.hasActiveRuntime)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.sm),
            child: AppInfoBanner(
              title: '尚未选择活动运行时',
              message: '可以安装或切换一个 QEMU 运行时后再启动镜像。',
              tone: AppTone.warning,
              icon: Icons.info_outline_rounded,
              action: TextButton(
                onPressed: onOpenInstall,
                child: const Text('去安装部署'),
              ),
            ),
          ),
        if (controller.vms.isEmpty)
          Container(
            decoration: BoxDecoration(
              color: theme.colorScheme.surface,
              borderRadius: BorderRadius.circular(AppRadius.md),
              border: Border.all(color: palette.hairline),
            ),
            child: AppEmptyState(
              icon: Icons.desktop_windows_outlined,
              title: '还没有镜像',
              message: '新建一个 macOS 镜像后，可在这里启动、停止和删除，'
                  '无需打开 Reims-Go 图形窗口。',
              actions: [
                FilledButton.icon(
                  onPressed: () => _createVm(context),
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: const Text('新建镜像'),
                ),
              ],
            ),
          )
        else
          for (final vm in controller.vms)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.sm),
              child: _VmCard(controller: controller, vm: vm),
            ),
      ],
    );
  }

  Future<void> _createVm(BuildContext context) async {
    final request = await showDialog<VmCreateRequest>(
      context: context,
      builder: (dialogContext) => const _CreateVmDialog(),
    );
    if (request == null || !context.mounted) return;

    final ok = await runReimsAction(
      context,
      () => controller.createVm(
        name: request.name,
        macos: request.macos,
        cpus: request.cpus,
        memory: request.memory,
        diskSize: request.diskSize,
        guestLang: request.guestLang,
        startAfterCreate: request.startAfterCreate,
      ),
    );
    if (ok && context.mounted) {
      showToast('镜像 ${request.name} 已创建');
    }
  }
}

class _MissingComponents extends StatelessWidget {
  const _MissingComponents({
    required this.controller,
    required this.onOpenInstall,
  });

  final ReimsGoController controller;
  final VoidCallback onOpenInstall;

  @override
  Widget build(BuildContext context) {
    final hasClient = controller.hasClient;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (controller.lastError != null) ...[
          AppInfoBanner(
            title: '读取状态失败',
            message: controller.lastError!,
            tone: AppTone.danger,
            icon: Icons.error_outline_rounded,
            action: TextButton(
              onPressed: controller.refresh,
              child: const Text('重试'),
            ),
          ),
          const SizedBox(height: AppSpacing.md),
        ],
        AppCard(
          child: AppEmptyState(
            icon: Icons.desktop_windows_outlined,
            title: hasClient ? '还缺少 QEMU 运行时' : '尚未安装 Reims-Go 组件',
            message: hasClient
                ? '客户端已安装${controller.clientVersion == null ? '' : '（${controller.clientVersion}）'}，'
                    '但还没有可用的 QEMU 运行时。安装后即可创建和启动镜像。'
                : '镜像管理依赖 Reims-Go 客户端和对应的 QEMU 运行时。'
                    '请先到「安装部署」完成组件安装。',
            actions: [
              FilledButton.icon(
                onPressed: onOpenInstall,
                icon: const Icon(Icons.download_rounded, size: 18),
                label: const Text('去安装组件'),
              ),
              TextButton.icon(
                onPressed: controller.refresh,
                icon: const Icon(Icons.refresh_rounded, size: 16),
                label: const Text('重新检测'),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        AppInfoBanner(
          title: '安装说明',
          message: '“安装部署”页会自动下载 Reims-Go 客户端，并通过命令行安装'
              ' QEMU / reims-vgpu 运行时；全部完成后回到这里即可管理镜像。',
          tone: AppTone.neutral,
          icon: Icons.info_outline_rounded,
        ),
      ],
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
    final palette = AppPalette.of(context);
    final working = controller.vmAction == vm.name;
    final canAct = !controller.busy && controller.vmAction == null;

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              AppIconBadge(
                icon: vm.isRunning
                    ? Icons.desktop_windows_rounded
                    : Icons.desktop_windows_outlined,
                tone: vm.isRunning ? AppTone.success : AppTone.accent,
                size: 38,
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
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      vm.directory.isEmpty ? '目录未知' : vm.directory,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: monoStyle(context).copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              AppPill(
                vm.stateLabel,
                tone: vm.isRunning
                    ? AppTone.success
                    : (vm.isBroken ? AppTone.danger : AppTone.neutral),
                icon: vm.isRunning
                    ? Icons.play_circle_outline
                    : (vm.isBroken
                        ? Icons.error_outline
                        : Icons.pause_circle_outline),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          Wrap(
            spacing: AppSpacing.lg,
            runSpacing: AppSpacing.xs,
            children: [
              if (vm.cpus > 0)
                _Meta(icon: Icons.memory_rounded, label: '${vm.cpus} vCPU'),
              if (vm.memory.isNotEmpty)
                _Meta(icon: Icons.developer_board_rounded, label: vm.memory),
              if (vm.diskSummary.isNotEmpty)
                _Meta(icon: Icons.storage_rounded, label: vm.diskSummary),
              if (vm.sshPort > 0)
                _Meta(
                  icon: Icons.terminal_rounded,
                  label: 'SSH ${vm.sshPort}',
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          Divider(height: 1, color: palette.hairline),
          const SizedBox(height: AppSpacing.sm),
          Row(
            children: [
              if (working) ...[
                const SizedBox(
                  width: 15,
                  height: 15,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
                const SizedBox(width: AppSpacing.sm),
                Text(
                  '正在${controller.busyLabel ?? '处理'}…',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ] else if (vm.isRunning) ...[
                OutlinedButton.icon(
                  onPressed: canAct ? () => _stop(context) : null,
                  icon: const Icon(Icons.stop_rounded, size: 17),
                  label: const Text('停止'),
                ),
                const SizedBox(width: AppSpacing.xs),
                TextButton.icon(
                  onPressed: canAct ? () => _suspend(context) : null,
                  icon: const Icon(Icons.pause_rounded, size: 17),
                  label: const Text('挂起'),
                ),
              ] else ...[
                FilledButton.icon(
                  onPressed: canAct ? () => _start(context) : null,
                  icon: const Icon(Icons.play_arrow_rounded, size: 18),
                  label: const Text('启动'),
                ),
              ],
              const Spacer(),
              IconButton(
                tooltip: '打开镜像目录',
                onPressed: vm.directory.isEmpty
                    ? null
                    : () => FileUtils.revealInFileExplorer(vm.directory),
                icon: const Icon(Icons.folder_open_rounded, size: 18),
              ),
              IconButton(
                tooltip: '删除镜像',
                onPressed: canAct ? () => _delete(context) : null,
                icon: Icon(
                  Icons.delete_outline_rounded,
                  size: 18,
                  color: palette.danger,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _start(BuildContext context) async {
    final ok = await runReimsAction(
      context,
      () => controller.startVm(vm.name),
    );
    if (ok && context.mounted) showToast('${vm.name} 已启动');
  }

  Future<void> _stop(BuildContext context) async {
    final ok = await runReimsAction(
      context,
      () => controller.stopVm(vm.name),
    );
    if (ok && context.mounted) showToast('${vm.name} 已停止');
  }

  Future<void> _suspend(BuildContext context) async {
    final ok = await runReimsAction(
      context,
      () => controller.suspendVm(vm.name),
    );
    if (ok && context.mounted) showToast('${vm.name} 已挂起');
  }

  Future<void> _delete(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        final palette = AppPalette.of(dialogContext);
        return AlertDialog(
          title: const Text('删除镜像'),
          content: Text(
            '将删除「${vm.name}」及其磁盘文件，此操作不可撤销。',
            style: TextStyle(color: palette.danger),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('删除'),
            ),
          ],
        );
      },
    );
    if (confirmed != true || !context.mounted) return;
    final ok = await runReimsAction(
      context,
      () => controller.deleteVm(vm.name),
    );
    if (ok && context.mounted) showToast('${vm.name} 已删除');
  }
}

class _Meta extends StatelessWidget {
  const _Meta({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.onSurfaceVariant;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 15, color: color),
        const SizedBox(width: 5),
        Text(
          label,
          style: Theme.of(context).textTheme.labelSmall?.copyWith(color: color),
        ),
      ],
    );
  }
}

class VmCreateRequest {
  const VmCreateRequest({
    required this.name,
    required this.macos,
    required this.cpus,
    required this.memory,
    required this.diskSize,
    required this.guestLang,
    required this.startAfterCreate,
  });

  final String name;
  final String macos;
  final int cpus;
  final String memory;
  final String diskSize;
  final String guestLang;
  final bool startAfterCreate;
}

class _CreateVmDialog extends StatefulWidget {
  const _CreateVmDialog();

  @override
  State<_CreateVmDialog> createState() => _CreateVmDialogState();
}

class _CreateVmDialogState extends State<_CreateVmDialog> {
  static const _macosOptions = <(String, String)>[
    ('tahoe', 'macOS Tahoe 26'),
    ('sequoia', 'macOS Sequoia 15'),
    ('sonoma', 'macOS Sonoma 14'),
    ('ventura', 'macOS Ventura 13'),
  ];
  static const _languages = <(String, String)>[
    ('zh-Hans:0', '简体中文'),
    ('en-US:0', 'English'),
  ];

  final _nameController = TextEditingController(text: 'macos-tahoe');
  String _macos = 'tahoe';
  int _cpus = 8;
  String _memory = '16G';
  String _diskSize = '128G';
  String _guestLang = 'zh-Hans:0';
  bool _startAfterCreate = false;
  bool _nameTouched = false;

  bool get _nameValid => RegExp(r'^[A-Za-z0-9][A-Za-z0-9._-]{0,31}$').hasMatch(
        _nameController.text.trim(),
      );

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final showNameError =
        _nameTouched && _nameController.text.trim().isNotEmpty && !_nameValid;

    return AlertDialog(
      title: const Text('新建镜像'),
      content: SizedBox(
        width: 520,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: _nameController,
                autofocus: true,
                decoration: InputDecoration(
                  labelText: '镜像名称',
                  isDense: true,
                  errorText: showNameError ? '仅支持字母、数字、点、下划线和短横线' : null,
                ),
                onChanged: (_) => setState(() => _nameTouched = true),
              ),
              const SizedBox(height: AppSpacing.md),
              DropdownButtonFormField<String>(
                initialValue: _macos,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'macOS 版本',
                  isDense: true,
                ),
                items: [
                  for (final option in _macosOptions)
                    DropdownMenuItem(
                      value: option.$1,
                      child: Text(option.$2),
                    ),
                ],
                onChanged: (value) {
                  if (value != null) setState(() => _macos = value);
                },
              ),
              const SizedBox(height: AppSpacing.md),
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<int>(
                      initialValue: _cpus,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'CPU 核心',
                        isDense: true,
                      ),
                      items: const [2, 4, 6, 8, 10, 12, 16]
                          .map(
                            (value) => DropdownMenuItem(
                              value: value,
                              child: Text('$value vCPU'),
                            ),
                          )
                          .toList(),
                      onChanged: (value) {
                        if (value != null) setState(() => _cpus = value);
                      },
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      initialValue: _memory,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: '内存',
                        isDense: true,
                      ),
                      items: const ['8G', '12G', '16G', '24G', '32G', '48G']
                          .map(
                            (value) => DropdownMenuItem(
                              value: value,
                              child: Text(value),
                            ),
                          )
                          .toList(),
                      onChanged: (value) {
                        if (value != null) setState(() => _memory = value);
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
                      initialValue: _diskSize,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: '磁盘大小',
                        isDense: true,
                      ),
                      items: const ['64G', '128G', '256G', '512G']
                          .map(
                            (value) => DropdownMenuItem(
                              value: value,
                              child: Text(value),
                            ),
                          )
                          .toList(),
                      onChanged: (value) {
                        if (value != null) setState(() => _diskSize = value);
                      },
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      initialValue: _guestLang,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'macOS 语言',
                        isDense: true,
                      ),
                      items: [
                        for (final language in _languages)
                          DropdownMenuItem(
                            value: language.$1,
                            child: Text(language.$2),
                          ),
                      ],
                      onChanged: (value) {
                        if (value != null) setState(() => _guestLang = value);
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.md),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: _startAfterCreate,
                onChanged: (value) => setState(() => _startAfterCreate = value),
                title: const Text('创建后立即启动'),
                subtitle: const Text('首次启动会进入 macOS 恢复模式'),
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(
                '镜像会创建在 Reims-Go 数据目录中。请确认对应磁盘至少有 '
                '${_diskSize.replaceAll('G', '')} GB 可用空间。',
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
          onPressed: _nameValid
              ? () => Navigator.of(context).pop(
                    VmCreateRequest(
                      name: _nameController.text.trim(),
                      macos: _macos,
                      cpus: _cpus,
                      memory: _memory,
                      diskSize: _diskSize,
                      guestLang: _guestLang,
                      startAfterCreate: _startAfterCreate,
                    ),
                  )
              : null,
          child: const Text('创建'),
        ),
      ],
    );
  }
}
