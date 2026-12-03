import 'package:flutter/material.dart';
import 'package:quickefi/pages/shared/widgets/app_card.dart';
import 'package:quickefi/pages/shared/widgets/app_frame.dart';
import 'package:quickefi/pages/shared/widgets/app_ui.dart';
import 'package:quickefi/pages/tools/reims_go_page.dart';
import 'package:quickefi/utils/app_design.dart';
import 'package:quickefi/utils/reims/reims_go_service.dart';

/// 第三个 Tab：组件安装与运行环境。
///
/// 结构：概览 → 客户端 → 运行时 → 目录与下载源 → 环境检查 → 日志。
/// 破坏性操作（重新安装、换路径）收进菜单并要求确认，避免误触。
class ReimsGoInstallTab extends StatelessWidget {
  const ReimsGoInstallTab({super.key, required this.controller});

  final ReimsGoController controller;

  @override
  Widget build(BuildContext context) {
    return AppPageContent(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _Overview(controller: controller),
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
              icon: Icons.check_circle_outline,
            ),
            const SizedBox(height: AppSpacing.md),
          ],
          _ClientCard(controller: controller),
          const SizedBox(height: AppSpacing.md),
          _RuntimeCard(controller: controller),
          const SizedBox(height: AppSpacing.md),
          _SettingsCard(controller: controller),
          const SizedBox(height: AppSpacing.md),
          _DoctorCard(controller: controller),
          if ((controller.log ?? '').isNotEmpty) ...[
            const SizedBox(height: AppSpacing.md),
            _LogCard(controller: controller),
          ],
        ],
      ),
    );
  }
}

// --- 概览 ------------------------------------------------------------------

class _Overview extends StatelessWidget {
  const _Overview({required this.controller});

  final ReimsGoController controller;

  @override
  Widget build(BuildContext context) {
    final doctor = controller.doctor;
    final active = controller.runtimes.where((item) => item.active).toList();

    return AppCard(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: _OverviewItem(
              label: '客户端',
              value: controller.hasClient
                  ? (controller.clientVersion ?? '已安装')
                  : '未安装',
              tone: controller.hasClient ? AppTone.success : AppTone.warning,
              icon: Icons.terminal_rounded,
            ),
          ),
          _OverviewDivider(),
          Expanded(
            child: _OverviewItem(
              label: '运行时',
              value: active.isNotEmpty
                  ? active.first.commit
                  : (controller.hasRuntime ? '未激活' : '未安装'),
              tone: controller.hasRuntime ? AppTone.success : AppTone.warning,
              icon: Icons.memory_rounded,
            ),
          ),
          _OverviewDivider(),
          Expanded(
            child: _OverviewItem(
              label: '虚拟化',
              value: doctor == null ? '未检查' : doctor.whpxLabel,
              tone: doctor == null
                  ? AppTone.neutral
                  : doctor.whpxReady
                      ? AppTone.success
                      : AppTone.danger,
              icon: Icons.speed_rounded,
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          OutlinedButton.icon(
            onPressed: controller.busy || controller.loading
                ? null
                : () => controller.refresh(includeDoctor: true),
            icon: controller.loading
                ? const SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.refresh_rounded, size: 16),
            label: const Text('刷新'),
          ),
        ],
      ),
    );
  }
}

class _OverviewDivider extends StatelessWidget {
  const _OverviewDivider();

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    return Container(
      width: 1,
      height: 34,
      margin: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
      color: palette.hairline,
    );
  }
}

class _OverviewItem extends StatelessWidget {
  const _OverviewItem({
    required this.label,
    required this.value,
    required this.tone,
    required this.icon,
  });

  final String label;
  final String value;
  final AppTone tone;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = appToneColor(context, tone);
    return Row(
      children: [
        Icon(icon, size: 18, color: color),
        const SizedBox(width: AppSpacing.sm),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              Text(
                value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleSmall?.copyWith(color: color),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

// --- 客户端 ----------------------------------------------------------------

class _ClientCard extends StatelessWidget {
  const _ClientCard({required this.controller});

  final ReimsGoController controller;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final installed = controller.hasClient;

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const AppIconBadge(icon: Icons.terminal_rounded, size: 36),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          'Reims-Go 客户端',
                          style: theme.textTheme.titleSmall,
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        if (installed)
                          AppPill(
                            controller.clientVersion == null
                                ? '已安装'
                                : 'v${controller.clientVersion}',
                            tone: AppTone.success,
                          ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      controller.service.exePath,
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
              if (!installed)
                FilledButton.icon(
                  onPressed: controller.busy
                      ? null
                      : () => _installClient(context, controller),
                  icon: const Icon(Icons.download_rounded, size: 17),
                  label: const Text('下载并安装'),
                )
              else
                OutlinedButton.icon(
                  onPressed: controller.busy
                      ? null
                      : () => controller.loadLatestRelease(refresh: true),
                  icon: controller.checkingUpdate
                      ? const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.sync_rounded, size: 16),
                  label: Text(
                    controller.latestTag == null
                        ? '检查更新'
                        : '最新 ${controller.latestTag}',
                  ),
                ),
              PopupMenuButton<String>(
                tooltip: '更多',
                icon: const Icon(Icons.more_horiz_rounded, size: 18),
                onSelected: (value) async {
                  switch (value) {
                    case 'pick':
                      await _pickClient(context, controller);
                      break;
                    case 'reinstall':
                      await _confirmReinstall(context, controller);
                      break;
                    case 'folder':
                      await controller.openManagedFolder();
                      break;
                  }
                },
                itemBuilder: (context) => const [
                  PopupMenuItem(value: 'pick', child: Text('选择已有 EXE…')),
                  PopupMenuItem(value: 'reinstall', child: Text('重新安装最新版…')),
                  PopupMenuItem(value: 'folder', child: Text('打开所在目录')),
                ],
              ),
            ],
          ),
          if (controller.clientInstalling) ...[
            const SizedBox(height: AppSpacing.sm),
            LinearProgressIndicator(value: controller.progress),
            const SizedBox(height: AppSpacing.xs),
            Text(
              controller.notice ?? '正在下载客户端…',
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

// --- 运行时 ----------------------------------------------------------------

class _RuntimeCard extends StatelessWidget {
  const _RuntimeCard({required this.controller});

  final ReimsGoController controller;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const AppIconBadge(icon: Icons.memory_rounded, size: 36),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text('QEMU 运行时', style: theme.textTheme.titleSmall),
                        const SizedBox(width: AppSpacing.sm),
                        if (controller.hasRuntime)
                          AppPill(
                            '${controller.runtimes.length} 个版本',
                            tone: AppTone.success,
                          ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '包含 QEMU、OpenCore 辅助工具与图形加速组件。',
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
              if (controller.hasRuntime)
                PopupMenuButton<String>(
                  tooltip: '更多',
                  icon: const Icon(Icons.more_horiz_rounded, size: 18),
                  onSelected: (value) {
                    if (value == 'reinstall') {
                      _confirmReinstallRuntime(context, controller);
                    } else if (value == 'refresh') {
                      controller.refresh();
                    }
                  },
                  itemBuilder: (context) => const [
                    PopupMenuItem(value: 'refresh', child: Text('重新读取列表')),
                    PopupMenuItem(value: 'reinstall', child: Text('重新安装当前版本…')),
                  ],
                ),
              const SizedBox(width: AppSpacing.xs),
              FilledButton.icon(
                onPressed: controller.busy
                    ? null
                    : () => _openRuntimePicker(context, controller),
                icon: const Icon(Icons.add_rounded, size: 17),
                label: Text(controller.hasRuntime ? '安装其它版本' : '安装运行时'),
              ),
            ],
          ),
          if (controller.runtimeInstalling) ...[
            const SizedBox(height: AppSpacing.sm),
            LinearProgressIndicator(value: controller.progress),
            const SizedBox(height: AppSpacing.xs),
            Text(
              '正在安装运行时，日志见下方。',
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
          if (controller.runtimeError != null) ...[
            const SizedBox(height: AppSpacing.sm),
            AppInfoBanner(
              message: controller.runtimeError!,
              tone: AppTone.warning,
              icon: Icons.warning_amber_rounded,
            ),
          ],
          if (controller.runtimes.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.sm),
            Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(AppRadius.sm),
                border: Border.all(color: palette.hairline),
              ),
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: [
                  for (var index = 0;
                      index < controller.runtimes.length;
                      index++) ...[
                    if (index > 0) Divider(height: 1, color: palette.hairline),
                    _RuntimeRow(
                      controller: controller,
                      runtime: controller.runtimes[index],
                    ),
                  ],
                ],
              ),
            ),
          ] else ...[
            const SizedBox(height: AppSpacing.sm),
            Text(
              '还没有安装运行时。安装后才能在“虚拟机”里创建系统。',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _RuntimeRow extends StatelessWidget {
  const _RuntimeRow({required this.controller, required this.runtime});

  final ReimsGoController controller;
  final ReimsInstalledRuntime runtime;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.sm,
      ),
      child: Row(
        children: [
          Icon(
            runtime.active
                ? Icons.radio_button_checked_rounded
                : Icons.radio_button_unchecked_rounded,
            size: 16,
            color: runtime.active
                ? palette.success
                : theme.colorScheme.onSurfaceVariant,
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(runtime.commit, style: theme.textTheme.bodyMedium),
                    const SizedBox(width: AppSpacing.sm),
                    if (runtime.active)
                      const AppPill('使用中', tone: AppTone.success),
                  ],
                ),
                Text(
                  [
                    if (runtime.kind.isNotEmpty) runtime.kind,
                    if (runtime.qemuVersion.isNotEmpty)
                      'QEMU ${runtime.qemuVersion}',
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
          if (!runtime.active)
            TextButton(
              onPressed: controller.busy
                  ? null
                  : () => runReimsAction(
                        context,
                        () => controller.activateRuntime(runtime.commit),
                      ),
              child: const Text('使用'),
            ),
        ],
      ),
    );
  }
}

// --- 设置 ------------------------------------------------------------------

class _SettingsCard extends StatelessWidget {
  const _SettingsCard({required this.controller});

  final ReimsGoController controller;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('目录与下载', style: theme.textTheme.titleSmall),
          const SizedBox(height: AppSpacing.sm),
          _SettingRow(
            label: '数据目录',
            value: controller.service.dataRoot,
            action: TextButton(
              onPressed: controller.busy
                  ? null
                  : () => _editDataRoot(context, controller),
              child: const Text('修改'),
            ),
          ),
          Divider(height: 20, color: palette.hairline),
          _SettingRow(
            label: '客户端路径',
            value: controller.service.exePath,
            action: TextButton(
              onPressed: controller.busy
                  ? null
                  : () => _pickClient(context, controller),
              child: Text(controller.hasCustomExe ? '更换' : '自定义'),
            ),
          ),
          Divider(height: 20, color: palette.hairline),
          Row(
            children: [
              SizedBox(
                width: 88,
                child: Text(
                  '下载镜像',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
              Tooltip(
                message: '所选镜像失败时会自动尝试其它镜像',
                child: DropdownButton<ReimsDownloadMirror>(
                  value: controller.mirror,
                  isDense: true,
                  underline: const SizedBox.shrink(),
                  items: [
                    for (final mirror in ReimsDownloadMirror.options)
                      DropdownMenuItem(
                        value: mirror,
                        child: Text(mirror.label),
                      ),
                  ],
                  onChanged: controller.busy
                      ? null
                      : (value) {
                          if (value != null) controller.setMirror(value);
                        },
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SettingRow extends StatelessWidget {
  const _SettingRow({
    required this.label,
    required this.value,
    required this.action,
  });

  final String label;
  final String value;
  final Widget action;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        SizedBox(
          width: 88,
          child: Text(
            label,
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
        Expanded(
          child: Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodySmall,
          ),
        ),
        const SizedBox(width: AppSpacing.sm),
        action,
      ],
    );
  }
}

// --- 环境检查 --------------------------------------------------------------

class _DoctorCard extends StatelessWidget {
  const _DoctorCard({required this.controller});

  final ReimsGoController controller;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final doctor = controller.doctor;

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text('运行环境', style: theme.textTheme.titleSmall),
              const Spacer(),
              TextButton.icon(
                onPressed: !controller.hasClient || controller.checkingDoctor
                    ? null
                    : () => controller.refreshDoctor(),
                icon: controller.checkingDoctor
                    ? const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.health_and_safety_outlined, size: 16),
                label: Text(doctor == null ? '检查环境' : '重新检查'),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          if (doctor == null)
            Text(
              controller.hasClient
                  ? '检查 WHPX 虚拟化、显卡与磁盘空间是否满足要求。'
                  : '安装客户端后可以检查运行环境。',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            )
          else
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.xs,
              children: [
                AppPill(
                  doctor.whpxLabel,
                  tone: doctor.whpxReady ? AppTone.success : AppTone.danger,
                  icon: Icons.speed_rounded,
                ),
                AppPill(
                  '${doctor.logicalCpus} 线程',
                  tone: AppTone.neutral,
                  icon: Icons.developer_board_outlined,
                ),
                AppPill(
                  '${doctor.totalRamGb.toStringAsFixed(0)} GB 内存',
                  tone: AppTone.neutral,
                  icon: Icons.memory_outlined,
                ),
                AppPill(
                  '${doctor.freeDiskGb.toStringAsFixed(0)} GB 可用',
                  tone: AppTone.neutral,
                  icon: Icons.storage_rounded,
                ),
                if (doctor.gpus.isNotEmpty)
                  AppPill(
                    doctor.gpus.first.name,
                    tone: doctor.gpus.first.compatibility == 'supported'
                        ? AppTone.success
                        : AppTone.warning,
                    icon: Icons.videocam_outlined,
                  ),
              ],
            ),
        ],
      ),
    );
  }
}

// --- 日志 ------------------------------------------------------------------

class _LogCard extends StatelessWidget {
  const _LogCard({required this.controller});

  final ReimsGoController controller;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('输出日志', style: theme.textTheme.titleSmall),
          const SizedBox(height: AppSpacing.sm),
          Container(
            height: 160,
            padding: const EdgeInsets.all(AppSpacing.sm),
            decoration: BoxDecoration(
              color: palette.surfaceMuted.withValues(alpha: 0.4),
              borderRadius: BorderRadius.circular(AppRadius.sm),
              border: Border.all(color: palette.hairline),
            ),
            child: SingleChildScrollView(
              reverse: true,
              child: SelectableText(
                controller.log ?? '',
                style: monoStyle(context),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// --- 动作 ------------------------------------------------------------------

Future<void> _installClient(
  BuildContext context,
  ReimsGoController controller,
) async {
  await runReimsAction(context, controller.installClient);
}

Future<void> _pickClient(
  BuildContext context,
  ReimsGoController controller,
) async {
  await controller.pickExistingClient();
}

Future<void> _confirmReinstall(
  BuildContext context,
  ReimsGoController controller,
) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('重新安装客户端？'),
      content: const Text('会重新下载并替换当前 reims-go.exe，需要先停止正在运行的虚拟机。'),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(false),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(dialogContext).pop(true),
          child: const Text('重新安装'),
        ),
      ],
    ),
  );
  if (ok != true || !context.mounted) return;
  await runReimsAction(context, controller.installClient);
}

Future<void> _confirmReinstallRuntime(
  BuildContext context,
  ReimsGoController controller,
) async {
  final active = controller.runtimes.where((item) => item.active).toList();
  if (active.isEmpty) return;
  final ok = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('重新安装当前运行时？'),
      content: Text('会重新下载并覆盖 ${active.first.commit}，已创建的虚拟机不受影响。'),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(false),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(dialogContext).pop(true),
          child: const Text('重新安装'),
        ),
      ],
    ),
  );
  if (ok != true || !context.mounted) return;
  await runReimsAction(
    context,
    () => controller.installRuntime(commit: active.first.commit),
  );
}

Future<void> _editDataRoot(
  BuildContext context,
  ReimsGoController controller,
) async {
  final value = await showDialog<String>(
    context: context,
    builder: (dialogContext) => _PathDialog(
      title: '数据目录',
      initial: controller.service.dataRoot,
      hint: '运行时会下载到这里，镜像与虚拟机也保存在这里。',
    ),
  );
  if (value == null || !context.mounted) return;
  await controller.applyDataRoot(value.trim().isEmpty ? null : value.trim());
}

Future<void> _openRuntimePicker(
  BuildContext context,
  ReimsGoController controller,
) async {
  if (controller.availableRuntimes.isEmpty && !controller.loadingAvailable) {
    controller.loadAvailableRuntimes();
  }
  await showDialog<void>(
    context: context,
    builder: (dialogContext) => _RuntimePickerDialog(controller: controller),
  );
}

class _RuntimePickerDialog extends StatefulWidget {
  const _RuntimePickerDialog({required this.controller});

  final ReimsGoController controller;

  @override
  State<_RuntimePickerDialog> createState() => _RuntimePickerDialogState();
}

class _RuntimePickerDialogState extends State<_RuntimePickerDialog> {
  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_refresh);
  }

  @override
  void dispose() {
    widget.controller.removeListener(_refresh);
    super.dispose();
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);

    return AlertDialog(
      title: const Text('安装运行时'),
      content: SizedBox(
        width: 560,
        height: 420,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  '下载渠道',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                ChoiceChip(
                  label: const Text('稳定版'),
                  selected: !controller.alphaChannel,
                  onSelected: controller.loadingAvailable
                      ? null
                      : (_) => controller.setAlphaChannel(false),
                ),
                const SizedBox(width: AppSpacing.xs),
                ChoiceChip(
                  label: const Text('Alpha'),
                  selected: controller.alphaChannel,
                  onSelected: controller.loadingAvailable
                      ? null
                      : (_) => controller.setAlphaChannel(true),
                ),
                const Spacer(),
                IconButton(
                  tooltip: '刷新',
                  onPressed: controller.loadingAvailable
                      ? null
                      : controller.loadAvailableRuntimes,
                  icon: const Icon(Icons.refresh_rounded, size: 18),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            Expanded(
              child: controller.loadingAvailable
                  ? const Center(child: CircularProgressIndicator())
                  : controller.availableRuntimes.isEmpty
                      ? Center(
                          child: Text(
                            controller.alphaChannel
                                ? '暂时没有可安装的版本，稍后再试。'
                                : '稳定版通道暂时没有运行时，切到 Alpha 可以安装每日构建。',
                            textAlign: TextAlign.center,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        )
                      : Container(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(AppRadius.sm),
                            border: Border.all(color: palette.hairline),
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: ListView.separated(
                            itemCount: controller.availableRuntimes.length,
                            separatorBuilder: (context, index) =>
                                Divider(height: 1, color: palette.hairline),
                            itemBuilder: (context, index) {
                              final release =
                                  controller.availableRuntimes[index];
                              return ListTile(
                                dense: true,
                                title: Text(release.commit),
                                subtitle: Text(
                                  '${release.channel} · ${release.publishedAt} · ${release.size}',
                                ),
                                trailing: release.installed
                                    ? const AppPill(
                                        '已安装',
                                        tone: AppTone.success,
                                      )
                                    : TextButton(
                                        onPressed: controller.busy
                                            ? null
                                            : () {
                                                Navigator.of(context).pop();
                                                runReimsAction(
                                                  context,
                                                  () =>
                                                      controller.installRuntime(
                                                    commit: release.commit,
                                                  ),
                                                );
                                              },
                                        child: const Text('安装'),
                                      ),
                              );
                            },
                          ),
                        ),
            ),
            if (controller.runtimeInstalling) ...[
              const SizedBox(height: AppSpacing.sm),
              LinearProgressIndicator(value: controller.progress),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('关闭'),
        ),
      ],
    );
  }
}

class _PathDialog extends StatefulWidget {
  const _PathDialog({
    required this.title,
    required this.initial,
    required this.hint,
  });

  final String title;
  final String initial;
  final String hint;

  @override
  State<_PathDialog> createState() => _PathDialogState();
}

class _PathDialogState extends State<_PathDialog> {
  late final TextEditingController _input =
      TextEditingController(text: widget.initial);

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
        width: 480,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: _input,
              autofocus: true,
              decoration: const InputDecoration(labelText: '路径'),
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
          child: const Text('保存'),
        ),
      ],
    );
  }
}
