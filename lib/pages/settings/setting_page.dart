import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:oktoast/oktoast.dart';
import 'package:provider/provider.dart';
import 'package:quickefi/extension/bool_extension.dart';
import 'package:quickefi/extension/color_extension.dart';
import 'package:quickefi/pages/settings/mcp_server_dialog.dart';
import 'package:quickefi/pages/settings/out_efi_options.dart';
import 'package:quickefi/pages/settings/theme_widget.dart';
import 'package:quickefi/pages/shared/widgets/app_card.dart';
import 'package:quickefi/pages/shared/widgets/app_frame.dart';
import 'package:quickefi/pages/shared/widgets/app_ui.dart';
import 'package:quickefi/pages/shared/widgets/setting_controls.dart';
import 'package:quickefi/utils/app_design.dart';
import 'package:quickefi/utils/constant.dart';
import 'package:quickefi/utils/i18n.dart';
import 'package:quickefi/utils/image/mac_os_index.dart';
import 'package:quickefi/utils/mcp/mcp_server_service.dart';
import 'package:quickefi/utils/remote/remote_index_service.dart';
import 'package:quickefi/utils/resource_defaults.dart';
import 'package:quickefi/utils/theme.dart';
import 'package:sp_util/sp_util.dart';

class SettingPage extends StatefulWidget {
  const SettingPage({super.key});

  @override
  State<SettingPage> createState() => _SettingPageState();
}

class _SettingPageState extends State<SettingPage> {
  late final appTheme = context.watch<AppTheme>();
  late final TextEditingController _githubTokenController =
      TextEditingController(text: appTheme.githubApiToken);
  final List<OutEfiOptions> EFIOptionsList = [
    OutEfiOptions(
        key: Constant.configOpenCoreTheme,
        enabled: SpUtil.getBool(Constant.configOpenCoreTheme, defValue: true)
            .nullSafe,
        name: '配置EFI时添加OpenCore引导主题'),
    OutEfiOptions(
        key: Constant.outConfigModel,
        enabled:
            SpUtil.getBool(Constant.outConfigModel, defValue: true).nullSafe,
        name: '生成configModel文件到EFI文件夹'),
    OutEfiOptions(
        key: Constant.zipEFI,
        enabled: SpUtil.getBool(Constant.zipEFI, defValue: false).nullSafe,
        name: 'EFI压缩成Zip文件'),
  ];

  @override
  void dispose() {
    _githubTokenController.dispose();
    super.dispose();
  }

  Future<void> _toggleMcpServer(bool value) async {
    final service = McpServerService.instance;
    await service.setEnabled(value);
    if (!mounted) return;
    if (value && service.status == McpServerStatus.error) {
      showToast(
        L10n.sp('启动失败：{error}', {'error': service.lastError ?? ''}),
      );
    }
  }

  Future<void> _pickBackgroundImage() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.image,
        allowMultiple: false,
        dialogTitle: L10n.s('选择背景图片'),
      );
      final path = result?.files.single.path;
      if (path == null || path.isEmpty) return;
      setState(() => appTheme.backgroundImagePath = path);
    } catch (error) {
      showToast(L10n.sp('选择图片失败：{error}', {'error': '$error'}));
    }
  }

  // ─────────────────────────────────────────────────────────────────────────
  // 外观
  // ─────────────────────────────────────────────────────────────────────────
  Widget _appearanceSection() {
    return AppSection(
      index: '01',
      title: L10n.s('外观'),
      rows: [
        AppDropdownRow<String>(
          title: L10n.s('语言'),
          value: appTheme.language.nativeName,
          items: [
            for (final language in AppLanguage.values) language.nativeName
          ],
          labelBuilder: (value) => value,
          onChanged: (value) {
            if (value == null) return;
            final language = AppLanguage.values.firstWhere(
              (item) => item.nativeName == value,
              orElse: () => appTheme.language,
            );
            setState(() => appTheme.language = language);
          },
        ),
        AppSegmentedRow<String>(
          title: L10n.s('深色模式'),
          options: [
            for (final entry in themeModeCHMap.entries)
              AppSegmentOption<String>(entry.key, L10n.s(entry.value)),
          ],
          selected: appTheme.themeMode.name,
          onChanged: (key) => appTheme.mode = themeModeMap[key]!,
        ),
        AppControlRow(
          title: L10n.s('主题颜色'),
          description: L10n.s('选择窗口与控件的强调色'),
          control: ThemeWidget(
            hasExpaner: false,
            onTap: (primaryColor) {
              appTheme.primaryColor = primaryColor;
            },
            primary: appTheme.theme,
            defaultPrimary: Colors.blue,
            defaultCustomPrimary:
                Theme.of(context).colorScheme.primary.toMaterialColor(),
          ),
        ),
        AppSwitchRow(
          title: L10n.s('透明效果（亚克力）'),
          description: L10n.s('窗口、卡片与面板使用系统毛玻璃材质；Windows 10/11 生效'),
          info: L10n.s('开启后页面背景变为半透明；其它平台或关闭系统透明效果时不显示。'),
          value: appTheme.acrylicEnabled,
          onChanged: (value) async {
            setState(() => appTheme.acrylicEnabled = value);
            await appTheme.applyWindowEffect(context);
          },
        ),
        if (appTheme.acrylicEnabled)
          AppSliderRow(
            title: L10n.s('界面不透明度'),
            description: L10n.s('越低越透明，最低 15%；深色模式会自动保留文字可读性'),
            info: L10n.s('只影响卡片、面板和输入框等界面表面；窗口背景始终由系统亚克力提供。'),
            value: appTheme.glassOpacity,
            min: AppTheme.minGlassOpacityPercent / 100.0,
            max: AppTheme.maxGlassOpacityPercent / 100.0,
            onChanged: (value) => setState(() {
              appTheme.glassOpacity = value;
            }),
          ),
        if (appTheme.acrylicEnabled)
          AppControlRow(
            title: L10n.s('背景图片'),
            description: L10n.s('透明模式下铺满整个窗口；不设置则使用系统亚克力'),
            info: L10n.s('支持 PNG、JPG、WebP。图片按原路径引用，移动或删除后会回退到系统亚克力。'),
            control: _BackgroundImageControl(
              path: appTheme.backgroundImagePath,
              onPick: _pickBackgroundImage,
              onClear: () => setState(() {
                appTheme.backgroundImagePath = '';
              }),
            ),
          ),
        AppDropdownRow<String>(
          title: L10n.s('应用字体'),
          value: appFontFamilyMap[appTheme.appFontFamily] ??
              appTheme.appFontFamily ??
              '',
          items: appFontFamilyMap.values.toList(),
          labelBuilder: (value) => value,
          onChanged: (value) {
            if (value == null) return;
            final matchingKeys = appFontFamilyMap.entries
                .where((entry) => entry.value == value)
                .map((entry) => entry.key)
                .toList();
            if (matchingKeys.isNotEmpty) {
              appTheme.appFontFamily = matchingKeys.first;
            }
          },
        ),
      ],
    );
  }

  // ─────────────────────────────────────────────────────────────────────────
  // 输出
  // ─────────────────────────────────────────────────────────────────────────
  Widget _outputSection({bool expand = false}) {
    return AppSection(
      index: '02',
      title: L10n.s('输出'),
      expand: expand,
      description: L10n.s('Zip 压缩会明显增加导出时间'),
      rows: [
        for (final option in EFIOptionsList)
          AppCheckRow(
            title: L10n.s(option.name),
            value: option.enabled,
            onChanged: (value) {
              setState(() {
                option.enabled = value;
                SpUtil.putBool(option.key, value);
              });
            },
          ),
      ],
    );
  }

  // ─────────────────────────────────────────────────────────────────────────
  // 资源源
  // ─────────────────────────────────────────────────────────────────────────
  List<Widget> get sourceCards {
    return [
      _UrlSourceCard(
        title: L10n.s('主题列表 URL'),
        hint: ResourceDefaults.themeIndexUrl,
        value: appTheme.themeIndexUrl,
        snippet: L10n.s('主题市场从这里读取列表；schema=1，themes[] 结构。'),
        onSave: (url) => appTheme.themeIndexUrl = url,
        onTest: (url) async {
          final index = await RemoteIndexService.fetchThemeIndex(url);
          return L10n.sp('读取成功：{count} 个主题', {
            'count': '${index.themes.length}',
          });
        },
      ),
      _UrlSourceCard(
        title: L10n.s('macOS 镜像索引 URL'),
        hint: L10n.s('留空使用内置资源站索引'),
        value: appTheme.imageIndexUrl,
        snippet: L10n.s(
          'schema=1，releases[] 结构。镜像下载页按主版本展开，'
          '每个子版本提供在线 REC / 离线安装包 / 恢复版三类来源；'
          '留空时使用 efires.opkg.cn 的 releases.json，离线回退到内置索引。',
        ),
        onSave: (url) => appTheme.imageIndexUrl = url,
        onTest: (url) async {
          final index = await MacOsIndexService.fetchRemote(
            url.trim().isEmpty ? MacOsIndexService.defaultUrl : url,
          );
          return L10n.sp('读取成功：{count} 个主版本', {
            'count': '${index.releases.length}',
          });
        },
      ),
      _UrlSourceCard(
        title: L10n.s('OCLP 自定义索引 URL'),
        hint: ResourceDefaults.oclpIndexUrl,
        value: appTheme.oclpIndexUrl,
        snippet: L10n.s('默认读取资源站的 OCLP 索引；可替换为自建镜像或离线包地址。'),
        onSave: (url) => appTheme.oclpIndexUrl = url,
        onTest: (url) async {
          final body = await RemoteIndexService.fetchText(url);
          if (!body.trim().startsWith('{') && !body.trim().startsWith('[')) {
            return L10n.s('内容不是 JSON');
          }
          return L10n.s('读取成功');
        },
      ),
      _UrlSourceCard(
        title: L10n.s('GitHub 加速前缀'),
        hint: ResourceDefaults.githubProxyPrefix,
        value: appTheme.githubProxyPrefix,
        snippet: L10n.s('默认使用 ghproxy.net；可替换为其他加速前缀。'),
        onSave: (url) => appTheme.githubProxyPrefix = url,
        onTest: (url) async =>
            url.trim().isEmpty ? L10n.s('留空表示直连') : L10n.s('已记录前缀'),
      ),
    ];
  }

  Widget _sourceSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppSectionLabel(L10n.s('下载')),
        LayoutBuilder(
          builder: (context, constraints) {
            const gap = AppSpacing.md;
            final twoColumns = constraints.maxWidth >= 720;
            final itemWidth = twoColumns
                ? (constraints.maxWidth - gap) / 2
                : constraints.maxWidth;
            return Wrap(
              spacing: gap,
              runSpacing: AppSpacing.sm + 2,
              children: [
                for (final card in sourceCards)
                  SizedBox(width: itemWidth, child: card),
              ],
            );
          },
        ),
      ],
    );
  }

  // ─────────────────────────────────────────────────────────────────────────
  // 系统
  // ─────────────────────────────────────────────────────────────────────────
  Widget _systemSection({bool expand = false}) {
    return AppSection(
      index: '03',
      title: L10n.s('系统'),
      expand: expand,
      rows: [
        AppControlRow(
          title: 'GitHub API Token',
          description: L10n.s('填写个人 Token 可提高 OCLP、KDK 发布列表获取成功率'),
          info: L10n.s('GitHub API 未登录时可能触发限流。'),
          control: SizedBox(
            width: 240,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Expanded(
                  child: TextField(
                    controller: _githubTokenController,
                    obscureText: true,
                    decoration: InputDecoration(
                      isDense: true,
                      hintText: L10n.s('可选'),
                    ),
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                FilledButton(
                  onPressed: () {
                    appTheme.githubApiToken = _githubTokenController.text;
                    showToast(L10n.s('GitHub Token 已保存'));
                  },
                  child: Text(L10n.s('保存')),
                ),
              ],
            ),
          ),
        ),
        AppControlRow(
          title: L10n.s('MCP 服务'),
          description: L10n.s('本机只读接口，供 AI 客户端读取硬件与文档'),
          info: L10n.s('仅监听 127.0.0.1，局域网无法访问；所有工具均为只读。'),
          onTap: () => showMcpServerDialog(context),
          control: _McpServerControl(
            onToggle: _toggleMcpServer,
            onManage: () => showMcpServerDialog(context),
          ),
        ),
        AppSwitchRow(
          title: L10n.s('显示当前不支持的功能'),
          description: L10n.s('在非 macOS 显示 OCLP 页面，并在无核显时显示「显示接口」定制'),
          info: L10n.s('仅供调试与测试；实际安装仍以目标平台的真实硬件能力为准。'),
          value: appTheme.showUnsupportedFeatures,
          onChanged: (value) =>
              setState(() => appTheme.showUnsupportedFeatures = value),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return AppPageShell(
      title: L10n.s('偏好设置'),
      icon: Icons.settings_rounded,
      body: AppPageContent(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _appearanceSection(),
            const SizedBox(height: AppSpacing.section + 4),
            LayoutBuilder(
              builder: (context, constraints) {
                if (constraints.maxWidth < 900) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _outputSection(),
                      const SizedBox(height: AppSpacing.section + 4),
                      _systemSection(),
                    ],
                  );
                }
                return SizedBox(
                  height: 320,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(child: _outputSection(expand: true)),
                      const SizedBox(width: AppSpacing.lg),
                      Expanded(child: _systemSection(expand: true)),
                    ],
                  ),
                );
              },
            ),
            const SizedBox(height: AppSpacing.section + 4),
            _sourceSection(),
          ],
        ),
      ),
    );
  }
}

/// 可保存、可测试的 URL 资源源卡片。
class _UrlSourceCard extends StatefulWidget {
  const _UrlSourceCard({
    required this.title,
    required this.hint,
    required this.value,
    required this.snippet,
    required this.onSave,
    required this.onTest,
  });

  final String title;
  final String hint;
  final String value;
  final String snippet;
  final ValueChanged<String> onSave;
  final Future<String> Function(String url) onTest;

  @override
  State<_UrlSourceCard> createState() => _UrlSourceCardState();
}

class _UrlSourceCardState extends State<_UrlSourceCard> {
  late final TextEditingController _controller =
      TextEditingController(text: widget.value);
  bool _testing = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _test() async {
    final url = _controller.text.trim();
    if (_testing) return;
    setState(() => _testing = true);
    try {
      final message = await widget.onTest(url);
      showToast(message);
    } catch (error) {
      showToast('$error');
    } finally {
      if (mounted) setState(() => _testing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final field = TextField(
      controller: _controller,
      decoration: InputDecoration(
        isDense: true,
        hintText: widget.hint,
      ),
    );
    final actions = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        OutlinedButton(
          onPressed: _testing ? null : _test,
          child: Text(_testing ? L10n.s('测试中…') : L10n.s('测试')),
        ),
        const SizedBox(width: AppSpacing.sm),
        FilledButton(
          onPressed: () {
            widget.onSave(_controller.text.trim());
            showToast(L10n.s('已保存'));
          },
          child: Text(L10n.s('保存')),
        ),
      ],
    );

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            widget.title,
            style: theme.textTheme.bodyMedium?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            widget.snippet,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
              height: 1.45,
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          Row(
            children: [
              Expanded(child: field),
              const SizedBox(width: AppSpacing.sm),
              actions,
            ],
          ),
        ],
      ),
    );
  }
}

/// 背景图片设置控件：缩略图 + 选择/清除。
class _BackgroundImageControl extends StatelessWidget {
  const _BackgroundImageControl({
    required this.path,
    required this.onPick,
    required this.onClear,
  });

  final String path;
  final VoidCallback onPick;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hasImage = path.isNotEmpty && File(path).existsSync();
    final placeholder = Container(
      width: 64,
      height: 40,
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(AppRadius.xs),
      ),
      child: Icon(
        Icons.image_outlined,
        size: 18,
        color: theme.colorScheme.onSurfaceVariant,
      ),
    );

    return Wrap(
      spacing: AppSpacing.sm,
      runSpacing: AppSpacing.sm,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(AppRadius.xs),
          child: hasImage
              ? Image.file(
                  File(path),
                  width: 64,
                  height: 40,
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => placeholder,
                )
              : placeholder,
        ),
        OutlinedButton.icon(
          onPressed: onPick,
          icon: const Icon(Icons.image_outlined, size: 16),
          label: Text(hasImage ? L10n.s('更换图片') : L10n.s('选择图片')),
        ),
        if (hasImage) TextButton(onPressed: onClear, child: Text(L10n.s('清除'))),
      ],
    );
  }
}

/// 「系统」分组里的 MCP 服务状态：运行胶囊 + 开关 + 管理入口。
class _McpServerControl extends StatelessWidget {
  const _McpServerControl({
    required this.onToggle,
    required this.onManage,
  });

  final ValueChanged<bool> onToggle;
  final VoidCallback onManage;

  @override
  Widget build(BuildContext context) {
    final service = McpServerService.instance;
    return AnimatedBuilder(
      animation: service,
      builder: (context, _) {
        final running = service.isRunning;
        final error = service.status == McpServerStatus.error;
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            AppPill(
              running
                  ? L10n.s('运行中')
                  : error
                      ? L10n.s('启动失败')
                      : L10n.s('已停止'),
              tone: running
                  ? AppTone.success
                  : error
                      ? AppTone.danger
                      : AppTone.neutral,
              icon: running
                  ? Icons.check_circle_outline
                  : error
                      ? Icons.error_outline
                      : Icons.pause_circle_outline,
            ),
            const SizedBox(width: AppSpacing.xs),
            Switch(value: service.enabled, onChanged: onToggle),
            IconButton(
              tooltip: L10n.s('管理'),
              visualDensity: VisualDensity.compact,
              onPressed: onManage,
              icon: const Icon(Icons.tune_rounded, size: 18),
            ),
          ],
        );
      },
    );
  }
}
