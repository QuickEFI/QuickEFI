import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:oktoast/oktoast.dart';
import 'package:path/path.dart' as p;
import 'package:quickefi/pages/shared/widgets/app_card.dart';
import 'package:quickefi/pages/shared/widgets/app_frame.dart';
import 'package:quickefi/pages/shared/widgets/app_ui.dart';
import 'package:quickefi/pages/tools/reims_go_page.dart';
import 'package:quickefi/utils/app_design.dart';
import 'package:quickefi/utils/file_util.dart';
import 'package:quickefi/utils/reims/reims_go_service.dart';
import 'package:url_launcher/url_launcher.dart';

/// 第二个 Tab：安装 Reims-Go 客户端、QEMU 运行时与数据目录设置。
class ReimsGoInstallTab extends StatefulWidget {
  const ReimsGoInstallTab({super.key, required this.controller});

  final ReimsGoController controller;

  @override
  State<ReimsGoInstallTab> createState() => _ReimsGoInstallTabState();
}

class _ReimsGoInstallTabState extends State<ReimsGoInstallTab> {
  String? _detectedExe;

  ReimsGoController get _controller => widget.controller;

  @override
  void initState() {
    super.initState();
    _detectExisting();
    if (_controller.hasClient && _controller.latestTag == null) {
      _controller.loadLatestRelease();
    }
  }

  Future<void> _detectExisting() async {
    final path = await ReimsGoService.detectExistingExe();
    if (!mounted) return;
    setState(() => _detectedExe = path);
  }

  @override
  Widget build(BuildContext context) {
    return AppPageContent(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_controller.lastError != null) ...[
            AppInfoBanner(
              title: '操作失败',
              message: _controller.lastError!,
              tone: AppTone.danger,
              icon: Icons.error_outline_rounded,
            ),
            const SizedBox(height: AppSpacing.md),
          ],
          if (_controller.notice != null &&
              !_controller.clientInstalling &&
              !_controller.runtimeInstalling) ...[
            AppInfoBanner(
              message: _controller.notice!,
              tone: AppTone.success,
              icon: Icons.check_circle_outline_rounded,
            ),
            const SizedBox(height: AppSpacing.md),
          ],
          _ClientCard(controller: _controller, detectedExe: _detectedExe),
          const SizedBox(height: AppSpacing.md),
          _RuntimeCard(controller: _controller),
          const SizedBox(height: AppSpacing.md),
          _DataRootCard(controller: _controller),
          const SizedBox(height: AppSpacing.md),
          _EnvironmentCard(controller: _controller),
          if (_controller.log != null &&
              _controller.log!.trim().isNotEmpty) ...[
            const SizedBox(height: AppSpacing.md),
            _LogCard(controller: _controller),
          ],
        ],
      ),
    );
  }
}

class _ClientCard extends StatelessWidget {
  const _ClientCard({required this.controller, this.detectedExe});

  final ReimsGoController controller;
  final String? detectedExe;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hasClient = controller.hasClient;

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              AppIconBadge(
                icon: Icons.download_for_offline_outlined,
                tone: hasClient ? AppTone.success : AppTone.accent,
                size: 38,
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Reims-Go 客户端',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      hasClient
                          ? '已安装${controller.clientVersion == null ? '' : ' · v${controller.clientVersion}'}'
                          : '尚未安装；下载后即可管理镜像与运行时',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              if (controller.checkingUpdate)
                const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              else if (controller.latestTag != null)
                AppPill('最新 ${controller.latestTag}', tone: AppTone.neutral),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            controller.service.exePath,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: monoStyle(context).copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.xs,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              FilledButton.icon(
                onPressed: controller.busy ? null : () => _install(context),
                icon: controller.busy
                    ? const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.download_rounded, size: 17),
                label: Text(hasClient ? '重新安装 / 更新' : '下载并安装最新版'),
              ),
              OutlinedButton.icon(
                onPressed: controller.busy || !hasClient
                    ? null
                    : () => _checkUpdate(context),
                icon: const Icon(Icons.system_update_alt_rounded, size: 16),
                label: const Text('检查更新'),
              ),
              TextButton.icon(
                onPressed: controller.busy ? null : () => _pickExe(context),
                icon: const Icon(Icons.folder_open_rounded, size: 16),
                label: const Text('选择已有 EXE'),
              ),
              if (controller.hasCustomExe)
                TextButton(
                  onPressed:
                      controller.busy ? null : () => _applyExe(context, null),
                  child: const Text('使用内置安装'),
                ),
              TextButton.icon(
                onPressed: () => _openFolder(controller.service.exePath),
                icon: const Icon(Icons.drive_folder_upload_rounded, size: 16),
                label: const Text('打开所在目录'),
              ),
              TextButton.icon(
                onPressed: () => _openUrl(ReimsGoService.releasesUrl),
                icon: const Icon(Icons.open_in_new_rounded, size: 15),
                label: const Text('发布页'),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Row(
            children: [
              Text(
                '下载镜像',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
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
                        child: Text(
                          mirror.label,
                          style: theme.textTheme.labelSmall,
                        ),
                      ),
                  ],
                  onChanged: controller.busy
                      ? null
                      : (value) {
                          if (value != null) controller.setMirror(value);
                        },
                ),
              ),
              const Spacer(),
              if (hasClient)
                Text(
                  '更新会替换内置目录中的 reims-go.exe',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
            ],
          ),
          if (controller.progress != null && controller.clientInstalling) ...[
            const SizedBox(height: AppSpacing.sm),
            LinearProgressIndicator(value: controller.progress),
            const SizedBox(height: 4),
            Text(
              controller.notice ?? '正在下载…',
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
          if (!hasClient &&
              detectedExe != null &&
              detectedExe != controller.service.exePath) ...[
            const SizedBox(height: AppSpacing.sm),
            AppInfoBanner(
              title: '检测到已有的 Reims-Go',
              message: detectedExe!,
              tone: AppTone.neutral,
              icon: Icons.info_outline_rounded,
              action: TextButton(
                onPressed: controller.busy
                    ? null
                    : () => _applyExe(context, detectedExe),
                child: const Text('直接使用'),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _install(BuildContext context) async {
    final ok = await runReimsAction(context, controller.installClient);
    if (ok && context.mounted) showToast('Reims-Go 客户端已安装');
  }

  Future<void> _checkUpdate(BuildContext context) async {
    final ok = await runReimsAction(
      context,
      () => controller.loadLatestRelease(refresh: true),
    );
    if (!ok || !context.mounted) return;
    final tag = controller.latestTag;
    if (tag == null) return;
    if (tag.replaceFirst('v', '') ==
        (controller.clientVersion ?? '').replaceFirst('v', '')) {
      showToast('已是最新版本 $tag');
    } else {
      showToast('发现新版本 $tag，可点击「重新安装 / 更新」');
    }
  }

  Future<void> _pickExe(BuildContext context) async {
    final result = await FilePicker.platform.pickFiles(
      dialogTitle: '选择 reims-go.exe',
      type: FileType.custom,
      allowedExtensions: const ['exe'],
    );
    final path = result?.files.single.path;
    if (path == null || !context.mounted) return;
    await _applyExe(context, path);
  }

  Future<void> _applyExe(BuildContext context, String? path) async {
    await runReimsAction(context, () => controller.applyExePath(path));
  }

  static Future<void> _openFolder(String target) async {
    final directory = File(target).existsSync()
        ? File(target).parent.path
        : p.dirname(target);
    try {
      await Directory(directory).create(recursive: true);
    } catch (_) {}
    await FileUtils.revealInFileExplorer(directory);
  }

  static Future<void> _openUrl(String url) async {
    await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
  }
}

class _RuntimeCard extends StatelessWidget {
  const _RuntimeCard({required this.controller});

  final ReimsGoController controller;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);
    final hasClient = controller.hasClient;

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              AppIconBadge(
                icon: Icons.memory_rounded,
                tone: controller.hasRuntime ? AppTone.success : AppTone.accent,
                size: 38,
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'QEMU 运行时（reims-vgpu）',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      controller.hasRuntime
                          ? '已安装 ${controller.runtimes.length} 个运行时'
                          : '包含 QEMU 与图形加速组件，体积较大',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              if (controller.runtimes.any((runtime) => runtime.active))
                AppPill(
                  '活动 ${controller.runtimes.firstWhere((runtime) => runtime.active).commit}',
                  tone: AppTone.success,
                ),
            ],
          ),
          if (!hasClient) ...[
            const SizedBox(height: AppSpacing.md),
            AppInfoBanner(
              title: '请先安装 Reims-Go 客户端',
              message: '运行时安装依赖 reims-go.exe，安装客户端后这里会自动启用。',
              tone: AppTone.warning,
              icon: Icons.info_outline_rounded,
            ),
          ] else ...[
            if (controller.runtimeError != null) ...[
              const SizedBox(height: AppSpacing.sm),
              AppInfoBanner(
                title: '运行时列表读取失败',
                message: controller.runtimeError!,
                tone: AppTone.warning,
                icon: Icons.error_outline_rounded,
                action: TextButton(
                  onPressed: controller.refresh,
                  child: const Text('重试'),
                ),
              ),
            ],
            if (controller.runtimes.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.md),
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
                      if (index > 0)
                        Divider(height: 1, color: palette.hairline),
                      _RuntimeRow(
                        runtime: controller.runtimes[index],
                        controller: controller,
                      ),
                    ],
                  ],
                ),
              ),
            ],
            const SizedBox(height: AppSpacing.md),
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
                  onSelected: controller.busy
                      ? null
                      : (_) => _switchChannel(context, false),
                ),
                const SizedBox(width: AppSpacing.xs),
                ChoiceChip(
                  label: const Text('Alpha'),
                  selected: controller.alphaChannel,
                  onSelected: controller.busy
                      ? null
                      : (_) => _switchChannel(context, true),
                ),
                const Spacer(),
                TextButton.icon(
                  onPressed: controller.loadingAvailable
                      ? null
                      : controller.loadAvailableRuntimes,
                  icon: controller.loadingAvailable
                      ? const SizedBox(
                          width: 12,
                          height: 12,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.refresh_rounded, size: 16),
                  label: const Text('读取可用版本'),
                ),
                const SizedBox(width: AppSpacing.xs),
                FilledButton.icon(
                  onPressed:
                      controller.busy ? null : () => _installRuntime(context),
                  icon: controller.busy
                      ? const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.download_rounded, size: 17),
                  label: const Text('安装最新运行时'),
                ),
              ],
            ),
            if (controller.runtimeInstalling) ...[
              const SizedBox(height: AppSpacing.sm),
              LinearProgressIndicator(
                value: controller.progress,
              ),
            ],
            if (controller.loadingAvailable)
              const Padding(
                padding: EdgeInsets.all(AppSpacing.lg),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (controller.availableRuntimes.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.md),
              Text(
                '可用版本（${controller.availableRuntimes.length}）',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: AppSpacing.xs),
              Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(AppRadius.sm),
                  border: Border.all(color: palette.hairline),
                ),
                clipBehavior: Clip.antiAlias,
                child: Column(
                  children: [
                    for (var index = 0;
                        index < controller.availableRuntimes.length;
                        index++) ...[
                      if (index > 0)
                        Divider(height: 1, color: palette.hairline),
                      _AvailableRuntimeRow(
                        release: controller.availableRuntimes[index],
                        busy: controller.busy,
                        onInstall: () => _installRuntime(
                          context,
                          commit: controller.availableRuntimes[index].commit,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
            if (controller.availableLoaded &&
                controller.availableRuntimes.isEmpty &&
                !controller.loadingAvailable) ...[
              const SizedBox(height: AppSpacing.sm),
              Text(
                controller.alphaChannel
                    ? '暂时没有可安装的运行时，稍后再试。'
                    : '稳定版通道暂时没有运行时，切换到 Alpha 可以安装每日构建。',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
            const SizedBox(height: AppSpacing.sm),
            AppInfoBanner(
              message: '运行时由 reims-vgpu 发布，包含 QEMU、OpenCore 辅助工具和'
                  '图形加速组件。安装过程会显示在下方日志中。',
              tone: AppTone.neutral,
              icon: Icons.info_outline_rounded,
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _switchChannel(BuildContext context, bool alpha) async {
    await runReimsAction(
      context,
      () => controller.setAlphaChannel(alpha),
    );
  }

  Future<void> _installRuntime(BuildContext context, {String? commit}) async {
    final ok = await runReimsAction(
      context,
      () => controller.installRuntime(commit: commit),
    );
    if (ok && context.mounted) {
      showToast(commit == null ? '运行时已安装' : '运行时 $commit 已安装');
    }
  }
}

class _RuntimeRow extends StatelessWidget {
  const _RuntimeRow({required this.runtime, required this.controller});

  final ReimsInstalledRuntime runtime;
  final ReimsGoController controller;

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
          SizedBox(
            width: 130,
            child: Text(
              runtime.commit,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: monoStyle(context).copyWith(fontWeight: FontWeight.w600),
            ),
          ),
          SizedBox(
            width: 64,
            child: Text(
              runtime.kind.isEmpty ? 'runtime' : runtime.kind,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          if (runtime.qemuVersion.isNotEmpty)
            SizedBox(
              width: 90,
              child: Text(
                'QEMU ${runtime.qemuVersion}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          Expanded(
            child: Text(
              runtime.directory,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: monoStyle(context).copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          if (runtime.active)
            const AppPill('活动', tone: AppTone.success, icon: Icons.check)
          else
            TextButton(
              onPressed: controller.busy
                  ? null
                  : () => runReimsAction(
                        context,
                        () => controller.activateRuntime(runtime.commit),
                      ),
              child: const Text('设为活动'),
            ),
          IconButton(
            tooltip: '打开运行时目录',
            onPressed: runtime.directory.isEmpty
                ? null
                : () => FileUtils.revealInFileExplorer(runtime.directory),
            icon: Icon(
              Icons.folder_open_rounded,
              size: 17,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

class _AvailableRuntimeRow extends StatelessWidget {
  const _AvailableRuntimeRow({
    required this.release,
    required this.busy,
    required this.onInstall,
  });

  final ReimsRuntimeRelease release;
  final bool busy;
  final VoidCallback onInstall;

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
          SizedBox(
            width: 130,
            child: Text(
              release.commit,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: monoStyle(context).copyWith(fontWeight: FontWeight.w600),
            ),
          ),
          SizedBox(
            width: 96,
            child: AppPill(
              release.channel.isEmpty ? 'stable' : release.channel,
              tone: release.channel == 'alpha'
                  ? AppTone.warning
                  : AppTone.neutral,
            ),
          ),
          SizedBox(
            width: 100,
            child: Text(
              release.publishedAt,
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          SizedBox(
            width: 90,
            child: Text(
              release.size,
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          const Spacer(),
          if (release.installed)
            const AppPill('已安装', tone: AppTone.success)
          else
            TextButton(
              onPressed: busy ? null : onInstall,
              child: const Text('安装'),
            ),
        ],
      ),
    );
  }
}

class _DataRootCard extends StatefulWidget {
  const _DataRootCard({required this.controller});

  final ReimsGoController controller;

  @override
  State<_DataRootCard> createState() => _DataRootCardState();
}

class _DataRootCardState extends State<_DataRootCard> {
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final controller = widget.controller;
    final detected = ReimsGoService.detectExistingDataRoot();
    final showDetected = detected != null &&
        !p.equals(
            p.normalize(detected), p.normalize(controller.service.dataRoot));

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              AppIconBadge(icon: Icons.storage_rounded, size: 38),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '数据目录',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '运行时、镜像磁盘和安装包都会保存在这里',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            controller.service.dataRoot,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: monoStyle(context).copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.xs,
            children: [
              OutlinedButton.icon(
                onPressed:
                    controller.busy ? null : () => _pickDirectory(context),
                icon: const Icon(Icons.folder_rounded, size: 16),
                label: const Text('选择目录'),
              ),
              TextButton.icon(
                onPressed: () => _openDirectory(controller.service.dataRoot),
                icon: const Icon(Icons.open_in_new_rounded, size: 15),
                label: const Text('打开目录'),
              ),
              if (controller.service.dataRoot != ReimsGoService.managedDataRoot)
                TextButton(
                  onPressed: controller.busy ? null : () => _apply(context, ''),
                  child: const Text('恢复默认'),
                ),
            ],
          ),
          if (showDetected) ...[
            const SizedBox(height: AppSpacing.sm),
            AppInfoBanner(
              title: '检测到已有的 Reims-Go 数据目录',
              message: detected,
              tone: AppTone.neutral,
              icon: Icons.info_outline_rounded,
              action: TextButton(
                onPressed:
                    controller.busy ? null : () => _apply(context, detected),
                child: const Text('使用'),
              ),
            ),
          ],
          const SizedBox(height: AppSpacing.sm),
          AppInfoBanner(
            message: '每个 macOS 镜像通常占用 64 GB 以上空间，建议把数据目录放在'
                '非系统盘。切换目录不会移动已有文件。',
            tone: AppTone.warning,
            icon: Icons.info_outline_rounded,
          ),
        ],
      ),
    );
  }

  Future<void> _pickDirectory(BuildContext context) async {
    final selected = await FilePicker.platform.getDirectoryPath(
      dialogTitle: '选择 Reims-Go 数据目录',
    );
    if (selected == null || !context.mounted) return;
    await _apply(context, selected);
  }

  Future<void> _apply(BuildContext context, String path) async {
    final ok = await runReimsAction(
      context,
      () => widget.controller.applyDataRoot(path),
    );
    if (ok && context.mounted) showToast('数据目录已更新');
  }

  static Future<void> _openDirectory(String target) async {
    try {
      await Directory(target).create(recursive: true);
    } catch (_) {}
    await FileUtils.revealInFileExplorer(target);
  }
}

class _EnvironmentCard extends StatelessWidget {
  const _EnvironmentCard({required this.controller});

  final ReimsGoController controller;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);
    final doctor = controller.doctor;

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              AppIconBadge(icon: Icons.health_and_safety_outlined, size: 38),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '环境检查',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '检查 WHPX 虚拟化、内存、磁盘与 Vulkan 显卡',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              TextButton.icon(
                onPressed: controller.checkingDoctor || !controller.hasClient
                    ? null
                    : controller.refreshDoctor,
                icon: controller.checkingDoctor
                    ? const SizedBox(
                        width: 12,
                        height: 12,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.play_circle_outline_rounded, size: 16),
                label: Text(controller.checkingDoctor ? '检查中…' : '开始检查'),
              ),
            ],
          ),
          if (doctor == null) ...[
            const SizedBox(height: AppSpacing.sm),
            AppInfoBanner(
              message: controller.hasClient
                  ? '点击「开始检查」运行 reims-go doctor，确认当前电脑能否启动带图形加速的'
                      ' macOS 虚拟机。'
                  : '安装客户端后即可进行环境检查。',
              tone: AppTone.neutral,
              icon: Icons.info_outline_rounded,
            ),
          ] else ...[
            const SizedBox(height: AppSpacing.md),
            if (!doctor.whpxReady)
              Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                child: AppInfoBanner(
                  title: 'WHPX 未就绪：${doctor.whpxLabel}',
                  message: '请在 BIOS 中开启 CPU 虚拟化，并在 Windows 功能里启用'
                      '「虚拟机平台 / Windows 虚拟机监控程序平台」，然后重启。',
                  tone: AppTone.warning,
                  icon: Icons.warning_amber_rounded,
                ),
              ),
            Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(AppRadius.sm),
                border: Border.all(color: palette.hairline),
              ),
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: [
                  _InfoRow('系统', '${doctor.os} / ${doctor.arch}'),
                  _InfoRow(
                    'CPU',
                    '${doctor.physicalCores} 核 / ${doctor.logicalCpus} 线程',
                  ),
                  _InfoRow(
                    '内存',
                    '${doctor.totalRamGb.toStringAsFixed(1)} GB'
                        '（可用 ${doctor.availRamGb.toStringAsFixed(1)} GB）',
                  ),
                  _InfoRow(
                    '可用磁盘',
                    '${doctor.freeDiskGb.toStringAsFixed(1)} GB',
                  ),
                  _InfoRow(
                    'WHPX',
                    doctor.whpxLabel,
                    tone: doctor.whpxReady ? AppTone.success : AppTone.warning,
                  ),
                  _InfoRow(
                    '活动运行时',
                    doctor.runtimeCommit.isEmpty ? '未安装' : doctor.runtimeCommit,
                    tone: doctor.runtimeCommit.isEmpty
                        ? AppTone.warning
                        : AppTone.success,
                  ),
                  if (doctor.gpus.isEmpty)
                    _InfoRow('显卡', '未检测到 Vulkan 显卡', tone: AppTone.warning)
                  else
                    for (final gpu in doctor.gpus)
                      _InfoRow(
                        '显卡',
                        '${gpu.name}'
                            '${gpu.compatibility.isEmpty ? '' : '（${gpu.compatibility}）'}',
                        tone: gpu.compatibility == 'supported'
                            ? AppTone.success
                            : AppTone.warning,
                      ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow(this.label, this.value, {this.tone = AppTone.neutral});

  final String label;
  final String value;
  final AppTone tone;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = appToneColor(context, tone);
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.sm,
      ),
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
              value,
              style: theme.textTheme.labelSmall?.copyWith(color: color),
            ),
          ),
        ],
      ),
    );
  }
}

class _LogCard extends StatelessWidget {
  const _LogCard({required this.controller});

  final ReimsGoController controller;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text('执行日志', style: theme.textTheme.titleSmall),
              const Spacer(),
              if (controller.busy)
                const SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Container(
            constraints: const BoxConstraints(maxHeight: 180),
            padding: const EdgeInsets.all(AppSpacing.sm),
            decoration: BoxDecoration(
              color: palette.surfaceMuted.withValues(alpha: 0.4),
              borderRadius: BorderRadius.circular(AppRadius.sm),
              border: Border.all(color: palette.hairline),
            ),
            child: Scrollbar(
              child: SingleChildScrollView(
                child: SelectableText(
                  controller.log!.trimRight(),
                  style: monoStyle(context).copyWith(
                    height: 1.5,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
