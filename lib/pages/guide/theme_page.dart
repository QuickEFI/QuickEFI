import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:oktoast/oktoast.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';
import 'package:quickefi/application/guide/guide_session.dart';
import 'package:quickefi/pages/guide/widgets/guide_step_footer.dart';
import 'package:quickefi/pages/shared/widgets/app_frame.dart';
import 'package:quickefi/pages/shared/widgets/app_tabs.dart';
import 'package:quickefi/pages/shared/widgets/app_ui.dart';
import 'package:quickefi/pages/shared/widgets/setting_controls.dart';
import 'package:quickefi/utils/app_design.dart';
import 'package:quickefi/utils/file_util.dart';
import 'package:quickefi/utils/image/image_download_service.dart';
import 'package:quickefi/utils/image/mac_os_index.dart';
import 'package:quickefi/utils/remote/remote_index_service.dart';
import 'package:quickefi/utils/theme.dart';
import 'package:quickefi/utils/theme/oc_theme_service.dart';
import 'package:quickefi/utils/update/update_http.dart';

enum _ThemeViewMode { card, list }

/// 主题管理：选择已安装主题 / 主题市场 / 制作主题。
class ThemePage extends StatefulWidget {
  const ThemePage({super.key});

  @override
  State<ThemePage> createState() => _ThemePageState();
}

class _ThemePageState extends State<ThemePage>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 3, vsync: this);
  late final GuideSession _session = context.read<GuideSession>();

  List<OcThemeInfo> _installed = const [];
  bool _loadingInstalled = false;
  _ThemeViewMode _themeViewMode = _ThemeViewMode.card;

  List<ThemeMarketEntry> _market = const [];
  bool _loadingMarket = false;
  String? _marketError;
  String? _downloadingId;
  double? _downloadProgress;

  OcThemeInfo? _editingTheme;
  List<String> _editingSlots = const [];
  bool _creating = false;

  @override
  void initState() {
    super.initState();
    _session.addListener(_onSessionChanged);
    _loadInstalled();
    _loadMarket();
  }

  @override
  void dispose() {
    _session.removeListener(_onSessionChanged);
    _tabs.dispose();
    super.dispose();
  }

  void _onSessionChanged() {
    if (mounted) setState(() {});
  }

  Future<void> _loadInstalled() async {
    if (_loadingInstalled) return;
    setState(() => _loadingInstalled = true);
    try {
      final themes = await OcThemeService.listInstalled();
      if (!mounted) return;
      setState(() => _installed = themes);
    } catch (error) {
      if (mounted) showToast('读取主题失败：$error');
    } finally {
      if (mounted) setState(() => _loadingInstalled = false);
    }
  }

  Future<void> _apply(OcThemeInfo theme) async {
    await _session.applyTheme(theme);
    if (mounted) {
      showToast(theme.builtIn ? '已切换为内置 GoldenGate 主题' : '已应用主题：${theme.name}');
    }
  }

  Future<void> _delete(OcThemeInfo theme) async {
    if (theme.builtIn) return;
    if (_session.themeId == theme.id) {
      await _session.clearTheme();
    }
    await OcThemeService.remove(theme.id);
    await _loadInstalled();
    if (mounted) showToast('已删除 ${theme.name}');
  }

  Future<void> _loadMarket() async {
    if (_loadingMarket) return;
    final custom = context.read<AppTheme>().themeIndexUrl.trim();
    final candidates = <String>[
      if (custom.isNotEmpty) custom,
      if (custom.isEmpty) ...MacOsIndexService.themeMirrors,
    ];
    setState(() {
      _loadingMarket = true;
      _marketError = null;
    });
    Object? lastError;
    try {
      for (final url in candidates) {
        try {
          final index = await RemoteIndexService.fetchThemeIndex(url);
          if (!mounted) return;
          setState(() => _market = index.themes);
          return;
        } catch (error) {
          lastError = error;
        }
      }
      if (mounted && lastError != null) {
        setState(() => _marketError = '$lastError');
      }
    } finally {
      if (mounted) setState(() => _loadingMarket = false);
    }
  }

  Future<void> _download(ThemeMarketEntry entry) async {
    if (_downloadingId != null) return;
    setState(() {
      _downloadingId = entry.id;
      _downloadProgress = null;
    });
    try {
      final root = await OcThemeService.root();
      final target = File(
        p.join(root.path, '.download-${entry.id}.zip'),
      );
      await UpdateHttp.download(
        entry.downloadUrls,
        target,
        onProgress: (fraction, received, total) {
          if (!mounted) return;
          setState(() => _downloadProgress = fraction);
        },
      );
      final crypto = await ImageDownloadService.sha256Of(target);
      final expected = entry.sha256.trim().toLowerCase();
      if (expected.isNotEmpty && crypto != expected) {
        await target.delete();
        throw StateError('sha256 校验失败，文件可能不完整');
      }
      final theme = await OcThemeService.installFromZip(
        zip: target,
        entry: entry,
      );
      if (await target.exists()) await target.delete();
      await _loadInstalled();
      if (!mounted) return;
      setState(() => _downloadProgress = 1);
      await _session.applyTheme(theme);
      showToast('已下载并应用 ${theme.name}');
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

  Future<void> _createTheme() async {
    final nameController = TextEditingController(text: '我的主题');
    final authorController = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('新建主题'),
        content: SizedBox(
          width: 380,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameController,
                decoration: const InputDecoration(
                  labelText: '主题名称',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: authorController,
                decoration: const InputDecoration(
                  labelText: '作者（可选）',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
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
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('创建'),
          ),
        ],
      ),
    );
    final name = nameController.text;
    final author = authorController.text;
    nameController.dispose();
    authorController.dispose();
    if (confirmed != true || !mounted) return;

    setState(() => _creating = true);
    try {
      final theme = await OcThemeService.createFromBuiltInTemplate(
        name: name,
        author: author,
      );
      final slots = OcThemeService.listImageSlots(theme);
      if (!mounted) return;
      setState(() {
        _editingTheme = theme;
        _editingSlots = slots;
      });
      await _loadInstalled();
      showToast('已基于内置主题创建 ${theme.name}');
    } catch (error) {
      if (mounted) showToast('创建失败：$error');
    } finally {
      if (mounted) setState(() => _creating = false);
    }
  }

  Future<void> _openEditing(OcThemeInfo theme) async {
    final slots = OcThemeService.listImageSlots(theme);
    setState(() {
      _editingTheme = theme;
      _editingSlots = slots;
    });
  }

  Future<void> _replaceSlot(String relativePath) async {
    final theme = _editingTheme;
    if (theme == null) return;
    final result = await FilePicker.platform.pickFiles(
      dialogTitle: '选择替换图像（.icns / .png）',
      type: FileType.custom,
      allowedExtensions: const ['icns', 'png'],
    );
    final path = result?.files.single.path;
    if (path == null || path.isEmpty) return;
    try {
      await OcThemeService.replaceImageSlot(
        theme,
        relativePath,
        File(path),
      );
      if (mounted) showToast('已替换 $relativePath');
    } catch (error) {
      if (mounted) showToast('替换失败：$error');
    }
  }

  Future<void> _exportEditing() async {
    final theme = _editingTheme;
    if (theme == null) return;
    final zipPath = p.join(
      p.dirname(theme.directory),
      '${theme.id}.zip',
    );
    final ok = await FileUtils.compressFileOrFolder(
      theme.directory,
      outputPath: zipPath,
    );
    if (!mounted) return;
    if (ok) {
      showToast('已导出 $zipPath');
      FileUtils.revealInFileExplorer(zipPath);
    } else {
      showToast('导出失败');
    }
  }

  @override
  Widget build(BuildContext context) {
    context.watch<AppTheme>();
    final displayInterfacesAvailable = displayInterfacesPageAvailable();
    return AppPageShell(
      title: '主题管理',
      icon: Icons.palette_outlined,
      trailing: AppPill(
        _session.themeId == OcThemeService.builtInId
            ? '内置主题'
            : _session.themeVariant,
        tone: AppTone.neutral,
      ),
      bottomBar: GuideStepFooter(
        onBack: () => context.go(
          displayInterfacesAvailable ? '/guide/edid' : '/guide/usb',
        ),
        backLabel: '上一步',
        onNext: () => context.go('/guide/advanced'),
        nextLabel: '下一步：高级配置',
        extraSummary: [
          AppPill(
            _session.themeId == OcThemeService.builtInId
                ? '内置主题'
                : _session.themeVariant,
            tone: AppTone.neutral,
            icon: Icons.palette_outlined,
          ),
        ],
      ),
      tabs: AppTabs(
        variant: AppTabVariant.underline,
        controller: _tabs,
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.pageGutter,
        ),
        tabs: [
          Tab(text: '选择主题（${_installed.length + 1}）'),
          const Tab(text: '主题市场'),
          const Tab(text: '制作主题'),
        ],
      ),
      body: TabBarView(
        controller: _tabs,
        children: [
          _buildInstalledTab(context),
          _buildMarketTab(context),
          _buildMakerTab(context),
        ],
      ),
    );
  }

  Widget _buildInstalledTab(BuildContext context) {
    final themes = [OcThemeService.builtInTheme, ..._installed];
    final appliedVariant =
        _session.configService.configModel.misc.miscBoot.pickerVariant;
    bool isThemeApplied(OcThemeInfo theme) =>
        _session.themeId == theme.id ||
        (theme.variant.trim().isNotEmpty &&
            theme.variant.trim() == appliedVariant.trim());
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
                        '应用后会把 PickerVariant 写入 config.plist，'
                        '生成 EFI 时叠加主题资源。',
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                              color: Theme.of(context)
                                  .colorScheme
                                  .onSurfaceVariant,
                            ),
                      ),
                    ),
                    AppSegmentedControl<_ThemeViewMode>(
                      options: const [
                        AppSegmentOption(_ThemeViewMode.card, '卡片'),
                        AppSegmentOption(_ThemeViewMode.list, '列表'),
                      ],
                      selected: _themeViewMode,
                      onChanged: (mode) =>
                          setState(() => _themeViewMode = mode),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    TextButton.icon(
                      onPressed: _loadingInstalled ? null : _loadInstalled,
                      icon: const Icon(Icons.refresh_rounded, size: 16),
                      label: const Text('刷新'),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.sm),
                if (_themeViewMode == _ThemeViewMode.card)
                  GridView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    gridDelegate:
                        const SliverGridDelegateWithMaxCrossAxisExtent(
                      maxCrossAxisExtent: 360,
                      mainAxisExtent: 252,
                      crossAxisSpacing: AppSpacing.md,
                      mainAxisSpacing: AppSpacing.md,
                    ),
                    itemCount: themes.length,
                    itemBuilder: (context, index) {
                      final theme = themes[index];
                      return _ThemeCard(
                        theme: theme,
                        applied: isThemeApplied(theme),
                        onApply: () => _apply(theme),
                        onDelete: theme.builtIn ? null : () => _delete(theme),
                        onEdit:
                            theme.builtIn ? null : () => _openEditing(theme),
                      );
                    },
                  )
                else
                  for (final theme in themes)
                    _ThemeRow(
                      theme: theme,
                      applied: isThemeApplied(theme),
                      onApply: () => _apply(theme),
                      onDelete: theme.builtIn ? null : () => _delete(theme),
                      onEdit: theme.builtIn ? null : () => _openEditing(theme),
                    ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildMarketTab(BuildContext context) {
    final appTheme = context.watch<AppTheme>();
    final url = appTheme.themeIndexUrl.trim();
    if (url.isEmpty) {
      return AppEmptyState(
        icon: Icons.storefront_outlined,
        title: '尚未设置主题列表 URL',
        message: '在偏好设置的「资源源」里填写主题列表地址后即可浏览主题市场。',
        actions: [
          FilledButton.icon(
            onPressed: () => context.go('/settings'),
            icon: const Icon(Icons.settings_rounded, size: 18),
            label: const Text('打开偏好设置'),
          ),
        ],
      );
    }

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
                        url,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: monoStyle(context).copyWith(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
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
                          : const Icon(Icons.refresh_rounded, size: 16),
                      label: Text(_loadingMarket ? '读取中…' : '重新读取'),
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
                if (_loadingMarket && _market.isEmpty)
                  const Center(child: CircularProgressIndicator())
                else if (_market.isEmpty)
                  AppEmptyState(
                    icon: Icons.cloud_download_outlined,
                    title: '还没有主题列表',
                    message: '点击「重新读取」从上面的地址拉取主题。',
                    actions: [
                      FilledButton.icon(
                        onPressed: _loadMarket,
                        icon:
                            const Icon(Icons.cloud_download_rounded, size: 18),
                        label: const Text('读取列表'),
                      ),
                    ],
                  )
                else
                  for (final entry in _market)
                    _MarketRow(
                      entry: entry,
                      installed: _installed.any((item) => item.id == entry.id),
                      downloading: _downloadingId == entry.id,
                      progress:
                          _downloadingId == entry.id ? _downloadProgress : null,
                      onDownload: () => _download(entry),
                    ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildMakerTab(BuildContext context) {
    final theme = _editingTheme;
    final palette = AppPalette.of(context);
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
                const AppInfoBanner(
                  title: '以 GoldenGate 为模板',
                  message: '新建主题会复制内置 GoldenGate 的图标与音频；'
                      '可逐个替换 .icns / .png，导出后即为可分发的主题包。',
                  tone: AppTone.accent,
                  icon: Icons.info_outline_rounded,
                ),
                const SizedBox(height: AppSpacing.md),
                Row(
                  children: [
                    FilledButton.icon(
                      onPressed: _creating ? null : _createTheme,
                      icon: _creating
                          ? const SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.add_rounded, size: 18),
                      label: const Text('新建主题'),
                    ),
                    const Spacer(),
                    if (theme != null) ...[
                      OutlinedButton.icon(
                        onPressed: () => _apply(theme),
                        icon: const Icon(Icons.check_rounded, size: 17),
                        label: const Text('应用到 EFI'),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      OutlinedButton.icon(
                        onPressed: _exportEditing,
                        icon: const Icon(Icons.archive_outlined, size: 17),
                        label: const Text('导出 zip'),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: AppSpacing.md),
                if (theme == null)
                  AppEmptyState(
                    icon: Icons.brush_outlined,
                    title: '还没有正在编辑的主题',
                    message: '点「新建主题」从内置模板开始，或到「选择主题」里编辑已有主题。',
                    actions: [
                      FilledButton.icon(
                        onPressed: _creating ? null : _createTheme,
                        icon: const Icon(Icons.add_rounded, size: 18),
                        label: const Text('新建主题'),
                      ),
                    ],
                  )
                else ...[
                  AppSectionLabel(
                    '${theme.name} · ${_editingSlots.length} 个图像槽位',
                    trailing: TextButton.icon(
                      onPressed: () =>
                          FileUtils.revealInFileExplorer(theme.directory),
                      icon: const Icon(Icons.folder_open_rounded, size: 16),
                      label: const Text('打开目录'),
                    ),
                  ),
                  Container(
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.surface,
                      borderRadius: BorderRadius.circular(AppRadius.md),
                      border: Border.all(color: palette.hairline),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: Column(
                      children: [
                        for (final slot in _editingSlots)
                          ListTile(
                            dense: true,
                            leading: const Icon(
                              Icons.image_outlined,
                              size: 18,
                            ),
                            title: Text(
                              p.basename(slot),
                              style: Theme.of(context).textTheme.bodyMedium,
                            ),
                            subtitle: Text(
                              p.dirname(slot),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: monoStyle(context),
                            ),
                            trailing: TextButton(
                              onPressed: () => _replaceSlot(slot),
                              child: const Text('替换'),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _ThemeCard extends StatelessWidget {
  const _ThemeCard({
    required this.theme,
    required this.applied,
    required this.onApply,
    this.onDelete,
    this.onEdit,
  });

  final OcThemeInfo theme;
  final bool applied;
  final VoidCallback onApply;
  final VoidCallback? onDelete;
  final VoidCallback? onEdit;

  @override
  Widget build(BuildContext context) {
    final themeData = Theme.of(context);
    final palette = AppPalette.of(context);
    final background = theme.backgroundPath;
    return Container(
      decoration: BoxDecoration(
        color: themeData.colorScheme.surface,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(
          color: applied ? palette.accent : palette.hairline,
          width: applied ? 1.4 : 1,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: 128,
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (background != null)
                  Image.file(
                    File(background),
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => _placeholder(context),
                  )
                else
                  _placeholder(context),
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: Container(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.md,
                      AppSpacing.lg,
                      AppSpacing.md,
                      AppSpacing.sm,
                    ),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Colors.transparent,
                          Colors.black.withValues(alpha: 0.72),
                        ],
                      ),
                    ),
                    child: Text(
                      theme.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: themeData.textTheme.titleSmall?.copyWith(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
                if (applied)
                  const Positioned(
                    top: AppSpacing.sm,
                    right: AppSpacing.sm,
                    child: AppPill('使用中', tone: AppTone.success),
                  ),
              ],
            ),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.md,
                AppSpacing.sm,
                AppSpacing.sm,
                AppSpacing.sm,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    [
                      if (theme.author.trim().isNotEmpty) theme.author,
                      if (theme.version.trim().isNotEmpty) 'v${theme.version}',
                      if (theme.variant.trim().isNotEmpty) theme.variant,
                    ].join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: themeData.textTheme.labelSmall?.copyWith(
                      color: themeData.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  if (theme.description.trim().isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      theme.description,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: themeData.textTheme.labelSmall?.copyWith(
                        color: themeData.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                  const Spacer(),
                  Row(
                    children: [
                      if (onEdit != null)
                        IconButton(
                          tooltip: '编辑',
                          visualDensity: VisualDensity.compact,
                          onPressed: onEdit,
                          icon: const Icon(Icons.edit_outlined, size: 17),
                        ),
                      if (onDelete != null)
                        IconButton(
                          tooltip: '删除',
                          visualDensity: VisualDensity.compact,
                          onPressed: onDelete,
                          icon: const Icon(
                            Icons.delete_outline_rounded,
                            size: 17,
                          ),
                        ),
                      const Spacer(),
                      FilledButton(
                        onPressed: applied ? null : onApply,
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(0, 34),
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.md,
                          ),
                        ),
                        child: Text(applied ? '已应用' : '应用'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _placeholder(BuildContext context) {
    final palette = AppPalette.of(context);
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            palette.soft(palette.accent),
            Theme.of(context).colorScheme.surfaceContainerHighest,
          ],
        ),
      ),
      alignment: Alignment.center,
      child: Icon(
        Icons.palette_rounded,
        color: palette.accent,
        size: 34,
      ),
    );
  }
}

class _ThemeRow extends StatelessWidget {
  const _ThemeRow({
    required this.theme,
    required this.applied,
    required this.onApply,
    this.onDelete,
    this.onEdit,
  });

  final OcThemeInfo theme;
  final bool applied;
  final VoidCallback onApply;
  final VoidCallback? onDelete;
  final VoidCallback? onEdit;

  @override
  Widget build(BuildContext context) {
    final themeData = Theme.of(context);
    final palette = AppPalette.of(context);
    final preview = theme.previewPath;
    return Container(
      margin: const EdgeInsets.only(bottom: AppSpacing.sm),
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: themeData.colorScheme.surface,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(
          color: applied ? palette.accent : palette.hairline,
          width: applied ? 1.4 : 1,
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              color: palette.soft(palette.accent),
              borderRadius: BorderRadius.circular(AppRadius.sm),
            ),
            clipBehavior: Clip.antiAlias,
            child: preview != null
                ? Image.file(File(preview), fit: BoxFit.cover)
                : Icon(
                    Icons.palette_rounded,
                    color: palette.accent,
                    size: 24,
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
                        theme.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: themeData.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    if (applied) ...[
                      const SizedBox(width: 6),
                      AppPill('使用中', tone: AppTone.success),
                    ],
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  [
                    if (theme.author.trim().isNotEmpty) theme.author,
                    if (theme.version.trim().isNotEmpty) 'v${theme.version}',
                    if (theme.variant.trim().isNotEmpty) theme.variant,
                  ].join(' · '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: themeData.textTheme.labelSmall?.copyWith(
                    color: themeData.colorScheme.onSurfaceVariant,
                  ),
                ),
                if (theme.description.trim().isNotEmpty)
                  Text(
                    theme.description,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: themeData.textTheme.labelSmall?.copyWith(
                      color: themeData.colorScheme.onSurfaceVariant,
                    ),
                  ),
              ],
            ),
          ),
          if (onEdit != null)
            IconButton(
              tooltip: '编辑',
              onPressed: onEdit,
              icon: const Icon(Icons.edit_outlined, size: 17),
            ),
          if (onDelete != null)
            IconButton(
              tooltip: '删除',
              onPressed: onDelete,
              icon: const Icon(Icons.delete_outline_rounded, size: 17),
            ),
          const SizedBox(width: 4),
          FilledButton(
            onPressed: applied ? null : onApply,
            child: Text(applied ? '已应用' : '应用'),
          ),
        ],
      ),
    );
  }
}

class _MarketRow extends StatelessWidget {
  const _MarketRow({
    required this.entry,
    required this.installed,
    required this.downloading,
    required this.progress,
    required this.onDownload,
  });

  final ThemeMarketEntry entry;
  final bool installed;
  final bool downloading;
  final double? progress;
  final VoidCallback onDownload;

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
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      entry.name.isEmpty ? entry.id : entry.name,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      [
                        if (entry.author.trim().isNotEmpty) entry.author,
                        if (entry.version.trim().isNotEmpty)
                          'v${entry.version}',
                        if (entry.sizeText.isNotEmpty) entry.sizeText,
                        ...entry.tags,
                      ].join(' · '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    if (entry.description.trim().isNotEmpty)
                      Text(
                        entry.description,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              FilledButton.icon(
                onPressed: downloading ? null : onDownload,
                icon: downloading
                    ? const SizedBox(
                        width: 13,
                        height: 13,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Icon(
                        installed
                            ? Icons.refresh_rounded
                            : Icons.download_rounded,
                        size: 17,
                      ),
                label: Text(
                  downloading
                      ? '下载中…'
                      : installed
                          ? '重新安装'
                          : '下载',
                ),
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
