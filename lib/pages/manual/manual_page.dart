import 'package:flutter/material.dart';
import 'package:oktoast/oktoast.dart';
import 'package:provider/provider.dart';
import 'package:quickefi/application/guide/guide_session.dart';
import 'package:quickefi/pages/hardware/widgets/efi_build_progress_dialog.dart';
import 'package:quickefi/pages/manual/advanced/advanced_config_view.dart';
import 'package:quickefi/pages/manual/manual_config_controller.dart';
import 'package:quickefi/pages/manual/sections/manual_sections.dart';
import 'package:quickefi/pages/shared/widgets/app_card.dart';
import 'package:quickefi/pages/shared/widgets/app_tabs.dart';
import 'package:quickefi/pages/shared/widgets/app_ui.dart';
import 'package:quickefi/pages/shared/widgets/guide_step_bar.dart';
import 'package:quickefi/utils/app_design.dart';
import 'package:quickefi/utils/config/advanced/advanced_config_document.dart';
import 'package:quickefi/utils/config/build/efi_build_options.dart';
import 'package:quickefi/utils/config/config_model.dart';
import 'package:quickefi/utils/config/services/config_option_provider.dart';
import 'package:quickefi/utils/config/services/config_session.dart';
import 'package:quickefi/utils/device_util.dart';
import 'package:quickefi/utils/file_util.dart';
import 'package:quickefi/widgets/state_keep_container.dart';

class ManualPage extends StatefulWidget {
  const ManualPage({
    super.key,
    this.configModel,
    this.configModelMode = ConfigModelMode.manual,
    this.acpiSourceDirectory,
    this.onReady,
    this.guideSession,
    this.onNextStep,
    this.onPreviousStep,
    this.nextStepLabel = '下一步',
    this.showAdvancedEditor = true,
    this.headerBuilder,
  });

  final ConfigModel? configModel;
  final ConfigModelMode configModelMode;
  final String? acpiSourceDirectory;
  final VoidCallback? onReady;

  /// 共享的生成引导计划；为空时按传统方式生成。
  final GuideSession? guideSession;

  /// 引导流程里的「下一步」；为空表示不显示。
  final VoidCallback? onNextStep;

  /// 引导流程里的「上一步」；为空表示不显示。
  final VoidCallback? onPreviousStep;

  final String nextStepLabel;

  /// 是否在页内显示“简化 / 高级”切换。
  /// 生成引导使用独立的“高级配置”页面，向导中关闭此入口。
  final bool showAdvancedEditor;

  /// 由调用方渲染页面头（目前只有设置向导使用）。
  ///
  /// 设置后不再渲染页内的编辑模式栏，并把「读取本机配置」动作交给调用方，
  /// 便于放到标题同一行。
  final Widget Function(BuildContext context, ManualHeaderActions actions)?
      headerBuilder;

  @override
  State<ManualPage> createState() => _ManualPageState();
}

class _ManualPageState extends State<ManualPage> {
  late final ManualConfigController _controller;
  late final ConfigOptionProvider _configOptionProvider;
  bool _exporting = false;
  bool _pickingDirectory = false;
  bool _resetting = false;
  bool _advancedMode = false;
  AdvancedConfigDocument? _advancedDocument;

  @override
  void initState() {
    super.initState();

    _controller = ManualConfigController(guideSession: widget.guideSession);
    _configOptionProvider = ConfigOptionProvider();

    Future.microtask(() async {
      await _controller.initialize(
        widget.configModel,
        mode: widget.configModelMode,
      );
      if (!mounted) return;
      widget.onReady?.call();
    });
  }

  @override
  void dispose() {
    _advancedDocument?.dispose();
    _configOptionProvider.dispose();
    _controller.dispose();
    super.dispose();
  }

  Future<void> _resetFromHardware() async {
    if (_resetting) return;
    setState(() => _resetting = true);
    final ok = await _controller.resetFromHardware();
    if (!mounted) return;
    setState(() => _resetting = false);
    if (!ok) {
      showToast('无法读取本机硬件；当前平台可能不支持或缺少管理员权限');
    }
  }

  void _setAdvancedMode(bool value) {
    if (!widget.showAdvancedEditor) return;
    if (value == _advancedMode) return;

    if (value) {
      _advancedDocument?.dispose();
      _advancedDocument = AdvancedConfigDocument(
        source: _controller.model,
        onPathEdited: _controller.applyAdvancedPath,
      );
    } else {
      _advancedDocument?.flush();
      _advancedDocument?.dispose();
      _advancedDocument = null;
      _controller.notifyConfigChanged();
    }

    setState(() => _advancedMode = value);
  }

  Future<void> _pickOutputDirectory() async {
    if (_pickingDirectory) return;
    setState(() => _pickingDirectory = true);
    try {
      final picked = await _controller.pickOutputDirectory(
        _controller.configService.outputDirectory,
      );
      if (!mounted || picked.isEmpty) return;
      _controller.editor.setOutputDirectory(picked);
      setState(() {});
    } finally {
      if (mounted) setState(() => _pickingDirectory = false);
    }
  }

  Future<void> _generateEfi() async {
    if (_exporting) return;

    _advancedDocument?.flush();
    widget.guideSession?.applyToModel();
    setState(() => _exporting = true);
    final progress = EfiBuildProgressDialog.show(context);
    progress.addLine('正在准备配置数据...');

    try {
      final result = await _controller.exportEfiResult(
        options: widget.guideSession?.buildOptions() ??
            EfiBuildOptions(
              acpiSourceDirectory: widget.acpiSourceDirectory ??
                  (_controller.configService.ssdtSourceDirectory.trim().isEmpty
                      ? null
                      : _controller.configService.ssdtSourceDirectory),
            ),
      );
      progress.complete(
        success: result.success,
        outputPath: result.efiRootPath.isNotEmpty
            ? result.efiRootPath
            : result.outputDirectory,
        message: result.success
            ? 'EFI 已生成。请将 EFI 文件夹完整复制到 ESP 分区的 EFI 目录。'
            : '生成失败，请确认输出目录可写，并在 EFI 目录未被占用时重试。',
      );
    } catch (error, stackTrace) {
      debugPrint('manual EFI export failed: $error');
      debugPrintStack(stackTrace: stackTrace);
      progress.addLine('生成失败: $error');
      progress.complete(
        success: false,
        outputPath: '',
        message: '配置 EFI 发生错误：$error',
      );
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  void _revealOutputDirectory() {
    final directory = _controller.configService.outputDirectory;
    if (directory.trim().isEmpty) return;
    FileUtils.revealInFileExplorer(directory);
  }

  @override
  Widget build(BuildContext context) {
    _controller.activateSession();
    return MultiProvider(
      providers: [
        ChangeNotifierProvider<ManualConfigController>.value(
          value: _controller,
        ),
        ChangeNotifierProvider<ConfigOptionProvider>.value(
          value: _configOptionProvider,
        ),
      ],
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: Column(
          children: [
            if (widget.headerBuilder != null)
              widget.headerBuilder!(
                context,
                ManualHeaderActions(
                  resetting: _resetting,
                  onReset: _resetting ? null : _resetFromHardware,
                ),
              )
            else
              _ConfigModeBar(
                advanced: _advancedMode,
                showAdvanced: widget.showAdvancedEditor,
                resetting: _resetting,
                onChanged: _setAdvancedMode,
                onReset: _resetFromHardware,
              ),
            Expanded(
              child: IndexedStack(
                index: _advancedMode ? 1 : 0,
                children: [
                  const _ManualPageBody(),
                  if (_advancedDocument != null)
                    AdvancedConfigView(document: _advancedDocument!)
                  else
                    const SizedBox.shrink(),
                ],
              ),
            ),
          ],
        ),
        bottomNavigationBar: widget.headerBuilder != null
            // 摘要读取的是控制器里的当前配置，必须随控制器通知一起重建，
            // 否则在向导里改了平台/系统版本后底部仍显示旧值。
            ? ListenableBuilder(
                listenable: _controller,
                builder: (context, _) => GuideStepBar(
                  summary: _buildStepSummary(context),
                  hint: '下一步到定制 SSDT',
                  onBack: widget.onPreviousStep,
                  backLabel: '上一步',
                  onNext: widget.onNextStep,
                  nextLabel: widget.nextStepLabel,
                ),
              )
            : _ManualActionBar(
                exporting: _exporting,
                pickingDirectory: _pickingDirectory,
                onGenerate: _generateEfi,
                onPickDirectory: _pickOutputDirectory,
                onRevealDirectory:
                    Device.isDesktop ? _revealOutputDirectory : null,
                onNextStep: widget.onNextStep,
              ),
      ),
    );
  }

  /// 引导底部栏里的当前配置摘要。
  List<Widget> _buildStepSummary(BuildContext context) {
    final model = _controller.model;
    final macOSVersion = model.macOSVersion.trim();
    final smbios = model.platformInfo.generic?.systemProductName ?? '';
    final platform = _controller.configService.platformInfoFor(model);
    return [
      if (macOSVersion.isNotEmpty)
        AppPill(
          macOSVersion,
          tone: AppTone.accent,
          icon: Icons.laptop_mac_rounded,
        ),
      if (smbios.isNotEmpty)
        AppPill(
          'SMBIOS $smbios',
          tone: AppTone.neutral,
          icon: Icons.memory_rounded,
        ),
      if (platform.isNotEmpty)
        AppPill(
          platform,
          tone: AppTone.neutral,
          icon: Icons.developer_board_rounded,
        ),
    ];
  }
}

/// 交给调用方页面头的动作（读取本机配置）。
class ManualHeaderActions {
  const ManualHeaderActions({required this.resetting, required this.onReset});

  final bool resetting;
  final VoidCallback? onReset;
}

/// 编辑模式切换：简化（按平台推荐）与高级（完整字段）。
class _ConfigModeBar extends StatelessWidget {
  const _ConfigModeBar({
    required this.advanced,
    required this.showAdvanced,
    required this.resetting,
    required this.onChanged,
    required this.onReset,
  });

  final bool advanced;
  final bool showAdvanced;
  final bool resetting;
  final ValueChanged<bool> onChanged;
  final VoidCallback onReset;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);
    final loading = context.select<ManualConfigController, bool>(
      (controller) => controller.isLoading,
    );

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.pageGutter,
        0,
        AppSpacing.pageGutter,
        AppSpacing.xs,
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            maxWidth: AppLayout.contentMaxWidth,
          ),
          child: Row(
            children: [
              if (showAdvanced) ...[
                Text(
                  '编辑模式',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Opacity(
                  opacity: loading ? 0.5 : 1,
                  child: Container(
                    height: 30,
                    padding: const EdgeInsets.all(2),
                    decoration: BoxDecoration(
                      color: palette.surfaceMuted,
                      borderRadius: BorderRadius.circular(AppRadius.sm),
                      border: Border.all(color: palette.hairline),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _segment(
                          context: context,
                          label: '简化',
                          selected: !advanced,
                          onTap: loading ? null : () => onChanged(false),
                        ),
                        _segment(
                          context: context,
                          label: '高级',
                          selected: advanced,
                          onTap: loading ? null : () => onChanged(true),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 4),
                InfoDot(
                  message: advanced
                      ? '高级模式直接编辑 ACPI、Kernel、UEFI 等全部字段，修改会自动写回当前配置。'
                      : '简化模式按平台、SMBIOS 与驱动推荐生成配置；需要逐项微调时切换到高级模式。',
                  size: 14,
                ),
              ],
              const Spacer(),
              OutlinedButton.icon(
                onPressed: loading || resetting ? null : onReset,
                icon: resetting
                    ? const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.auto_fix_high_rounded, size: 16),
                label: Text(resetting ? '读取中…' : '读取本机配置'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _segment({
    required BuildContext context,
    required String label,
    required bool selected,
    required VoidCallback? onTap,
  }) {
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);
    return InkWell(
      borderRadius: BorderRadius.circular(5),
      onTap: onTap,
      child: AnimatedContainer(
        duration: AppMotion.fast,
        width: 58,
        height: 26,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? theme.colorScheme.surface : Colors.transparent,
          borderRadius: BorderRadius.circular(5),
          border: Border.all(
            color: selected ? palette.hairline : Colors.transparent,
          ),
        ),
        child: Text(
          label,
          style: theme.textTheme.labelSmall?.copyWith(
            fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
            color: selected
                ? palette.accentStrong
                : theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ),
    );
  }
}

class _ManualPageBody extends StatefulWidget {
  const _ManualPageBody();

  @override
  State<_ManualPageBody> createState() => _ManualPageBodyState();
}

class _ManualPageBodyState extends State<_ManualPageBody>
    with SingleTickerProviderStateMixin {
  /// 必须在 initState 里创建：惰性初始化时若本组件尚未构建就被卸载，
  /// dispose() 会先创建 Ticker 再销毁，触发“查找已停用组件祖先”的断言。
  late final TabController _sectionController;

  @override
  void initState() {
    super.initState();
    _sectionController = TabController(
      length: ManualSections.tabs.length,
      vsync: this,
    );
  }

  @override
  void dispose() {
    _sectionController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isLoading = context.select<ManualConfigController, bool>(
      (controller) => controller.isLoading,
    );

    if (isLoading) {
      return const _ManualLoadingState();
    }

    return Column(
      children: [
        _ManualSectionTabs(controller: _sectionController),
        Expanded(
          child: TabBarView(
            controller: _sectionController,
            physics: const NeverScrollableScrollPhysics(),
            children: [
              for (var i = 0; i < ManualSections.tabs.length; i++)
                StateKeepContainer(
                  child: _ManualTabScroll(
                    carded: ManualSections.tabs[i].carded,
                    index: (i + 1).toString().padLeft(2, '0'),
                    title: ManualSections.tabs[i].title,
                    child: ManualSections.tabs[i].content,
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

/// 顶部分类 Tab：平台 / 预设 / 核显 …，统一使用 [AppTabs] 下划线样式。
class _ManualSectionTabs extends StatelessWidget {
  const _ManualSectionTabs({required this.controller});

  final TabController controller;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          maxWidth: AppLayout.contentMaxWidth,
        ),
        child: AppTabs(
          variant: AppTabVariant.underline,
          controller: controller,
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.pageGutter,
            AppSpacing.xs,
            AppSpacing.pageGutter,
            0,
          ),
          tabs: [
            for (final tab in ManualSections.tabs) Tab(text: tab.label),
          ],
        ),
      ),
    );
  }
}

/// 分类页滚动容器：限制内容宽度并统一留白。
///
/// 所有非平台分类都由这里套同一个整体卡片（AppCard + 分组标题），
/// 保证切换 Tab 时内容起点、背景与圆角完全一致。
class _ManualTabScroll extends StatefulWidget {
  const _ManualTabScroll({
    required this.child,
    required this.index,
    required this.title,
    this.carded = true,
  });

  final Widget child;
  final String index;
  final String title;

  /// 平台页自身是 ConfigDeck，已带卡片，回调时不再重复包一层。
  final bool carded;

  @override
  State<_ManualTabScroll> createState() => _ManualTabScrollState();
}

class _ManualTabScrollState extends State<_ManualTabScroll> {
  final ScrollController _controller = ScrollController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);

    return LayoutBuilder(
      builder: (context, constraints) {
        // 高窗口下让卡片至少铺满可视区域，避免内容下方留出整块空白。
        final viewportHeight =
            (constraints.maxHeight - AppSpacing.xl - AppSpacing.xxl)
                .clamp(0.0, double.infinity)
                .toDouble();
        final content = Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: AppLayout.contentMaxWidth,
              minHeight: viewportHeight,
            ),
            child: widget.carded
                ? AppCard(
                    padding: EdgeInsets.zero,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Padding(
                          padding: const EdgeInsets.fromLTRB(
                            AppSpacing.lg,
                            AppSpacing.md + 2,
                            AppSpacing.lg,
                            AppSpacing.md,
                          ),
                          child: AppSectionHeader(
                            index: widget.index,
                            title: widget.title,
                          ),
                        ),
                        Divider(
                          height: 1,
                          thickness: 1,
                          color: palette.hairline.withValues(
                            alpha: palette.isDark ? 0.5 : 0.62,
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.all(AppSpacing.lg),
                          child: widget.child,
                        ),
                      ],
                    ),
                  )
                : widget.child,
          ),
        );

        return Scrollbar(
          controller: _controller,
          child: SingleChildScrollView(
            controller: _controller,
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.pageGutter,
              AppSpacing.xl,
              AppSpacing.pageGutter,
              AppSpacing.xxl,
            ),
            child: content,
          ),
        );
      },
    );
  }
}

class _ManualLoadingState extends StatelessWidget {
  const _ManualLoadingState();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(
            width: 22,
            height: 22,
            child: CircularProgressIndicator(strokeWidth: 2.4),
          ),
          const SizedBox(height: AppSpacing.md),
          Text(
            '正在准备配置数据…',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

/// 常驻底部操作栏：随时确认“要生成什么”，并直接更改输出目录。
class _ManualActionBar extends StatelessWidget {
  const _ManualActionBar({
    required this.exporting,
    required this.pickingDirectory,
    required this.onGenerate,
    required this.onPickDirectory,
    this.onRevealDirectory,
    this.onNextStep,
  });

  final bool exporting;
  final bool pickingDirectory;
  final VoidCallback onGenerate;
  final VoidCallback onPickDirectory;
  final VoidCallback? onRevealDirectory;
  final VoidCallback? onNextStep;

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<ManualConfigController>();
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);
    final model = controller.model;
    final outputDirectory = controller.configService.outputDirectory;
    final macOSVersion = model.macOSVersion.trim();
    final smbios = model.platformInfo.generic?.systemProductName ?? '';
    final platformLabel =
        '${model.platformType.value} · ${model.cpuType.text.title}';
    final platformCode = model.platformCode;

    return Material(
      color: theme.colorScheme.surface,
      child: Container(
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: palette.hairline)),
        ),
        child: SafeArea(
          top: false,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final showSummary = constraints.maxWidth >= 760;

              return Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.pageGutter,
                  AppSpacing.sm + 2,
                  AppSpacing.pageGutter,
                  AppSpacing.sm + 2,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (showSummary)
                            Wrap(
                              spacing: 6,
                              runSpacing: 4,
                              children: [
                                if (macOSVersion.isNotEmpty)
                                  AppPill(
                                    macOSVersion,
                                    tone: AppTone.accent,
                                    icon: Icons.laptop_mac_rounded,
                                  ),
                                if (smbios.isNotEmpty)
                                  AppPill(
                                    'SMBIOS $smbios',
                                    tone: AppTone.neutral,
                                    icon: Icons.memory_rounded,
                                  ),
                                if (platformCode.isNotEmpty)
                                  Tooltip(
                                    message: '平台代码：$platformCode',
                                    child: AppPill(
                                      platformLabel,
                                      tone: AppTone.neutral,
                                      icon: Icons.developer_board_rounded,
                                    ),
                                  ),
                              ],
                            ),
                          if (showSummary) const SizedBox(height: 5),
                          _buildOutputRow(
                            context,
                            outputDirectory,
                            showLabel: showSummary,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: AppSpacing.lg),
                    if (onNextStep != null) ...[
                      OutlinedButton.icon(
                        onPressed: exporting || controller.isLoading
                            ? null
                            : onNextStep,
                        icon: const Icon(Icons.arrow_forward_rounded, size: 17),
                        label: const Text('下一步：定制 SSDT'),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                    ],
                    FilledButton.icon(
                      onPressed:
                          exporting || controller.isLoading ? null : onGenerate,
                      icon: exporting
                          ? SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: theme.colorScheme.onPrimary,
                              ),
                            )
                          : const Icon(Icons.bolt_rounded, size: 18),
                      label: Text(exporting ? '正在生成…' : '生成 EFI'),
                      style: const ButtonStyle(
                        minimumSize: WidgetStatePropertyAll(Size(132, 40)),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildOutputRow(
    BuildContext context,
    String outputDirectory, {
    required bool showLabel,
  }) {
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);
    final path = outputDirectory.trim();

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          Icons.folder_outlined,
          size: 14,
          color: theme.colorScheme.onSurfaceVariant,
        ),
        const SizedBox(width: 5),
        if (showLabel)
          Text(
            '输出',
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        if (showLabel) const SizedBox(width: 6),
        Flexible(
          child: Tooltip(
            message: path.isEmpty ? '未设置输出目录' : path,
            child: InkWell(
              onTap: pickingDirectory ? null : onPickDirectory,
              borderRadius: BorderRadius.circular(AppRadius.xs),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 2,
                  vertical: 1,
                ),
                child: Text(
                  path.isEmpty ? '选择输出目录' : path,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: monoStyle(context).copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 2),
        InkWell(
          onTap: pickingDirectory ? null : onPickDirectory,
          borderRadius: BorderRadius.circular(AppRadius.xs),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
            child: pickingDirectory
                ? const SizedBox(
                    width: 10,
                    height: 10,
                    child: CircularProgressIndicator(strokeWidth: 1.5),
                  )
                : Text(
                    '更改',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: palette.accentStrong,
                    ),
                  ),
          ),
        ),
        if (onRevealDirectory != null) ...[
          const SizedBox(width: 2),
          Tooltip(
            message: '在资源管理器中打开',
            child: InkWell(
              onTap: onRevealDirectory,
              borderRadius: BorderRadius.circular(AppRadius.xs),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                child: Icon(
                  Icons.open_in_new_rounded,
                  size: 12,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}
