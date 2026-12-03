import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:oktoast/oktoast.dart';
import 'package:provider/provider.dart';
import 'package:quickefi/extension/bool_extension.dart';
import 'package:quickefi/extension/color_extension.dart';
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
import 'package:quickefi/utils/remote/remote_index_service.dart';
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

  Future<void> _pickBackgroundImage() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.image,
        allowMultiple: false,
        dialogTitle: '选择背景图片',
      );
      final path = result?.files.single.path;
      if (path == null || path.isEmpty) return;
      setState(() => appTheme.backgroundImagePath = path);
    } catch (error) {
      showToast('选择图片失败：$error');
    }
  }

  // ─────────────────────────────────────────────────────────────────────────
  // 外观
  // ─────────────────────────────────────────────────────────────────────────
  Widget _appearanceSection() {
    return AppSection(
      index: '01',
      title: '外观',
      rows: [
        AppDropdownRow<String>(
          title: '语言',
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
          title: '深色模式',
          options: [
            for (final entry in themeModeCHMap.entries)
              AppSegmentOption<String>(entry.key, entry.value),
          ],
          selected: appTheme.themeMode.name,
          onChanged: (key) => appTheme.mode = themeModeMap[key]!,
        ),
        AppControlRow(
          title: '主题颜色',
          description: '选择窗口与控件的强调色',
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
          title: '透明效果（亚克力）',
          description: '窗口、卡片与面板使用系统毛玻璃材质；Windows 10/11 生效',
          info: '开启后页面背景变为半透明；其它平台或关闭系统透明效果时不显示。',
          value: appTheme.acrylicEnabled,
          onChanged: (value) async {
            setState(() => appTheme.acrylicEnabled = value);
            await appTheme.applyWindowEffect(context);
          },
        ),
        if (appTheme.acrylicEnabled)
          AppSliderRow(
            title: '界面不透明度',
            description: '越低越透明，最低 15%；深色模式会自动保留文字可读性',
            info: '只影响卡片、面板和输入框等界面表面；'
                '窗口背景始终由系统亚克力提供。',
            value: appTheme.glassOpacity,
            min: AppTheme.minGlassOpacityPercent / 100.0,
            max: AppTheme.maxGlassOpacityPercent / 100.0,
            onChanged: (value) => setState(() {
              appTheme.glassOpacity = value;
            }),
          ),
        if (appTheme.acrylicEnabled)
          AppControlRow(
            title: '背景图片',
            description: '透明模式下铺满整个窗口；不设置则使用系统亚克力',
            info: '支持 PNG、JPG、WebP。图片按原路径引用，'
                '移动或删除后会回退到系统亚克力。',
            control: _BackgroundImageControl(
              path: appTheme.backgroundImagePath,
              onPick: _pickBackgroundImage,
              onClear: () => setState(() {
                appTheme.backgroundImagePath = '';
              }),
            ),
          ),
        AppDropdownRow<String>(
          title: '应用字体',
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
      title: '输出',
      expand: expand,
      description: 'Zip 压缩会明显增加导出时间',
      rows: [
        for (final option in EFIOptionsList)
          AppCheckRow(
            title: option.name,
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
        title: '主题列表 URL',
        hint: 'https://example.com/themes.json',
        value: appTheme.themeIndexUrl,
        snippet: '主题市场从这里读取列表；schema=1，themes[] 结构。',
        onSave: (url) => appTheme.themeIndexUrl = url,
        onTest: (url) async {
          final index = await RemoteIndexService.fetchThemeIndex(url);
          return '读取成功：${index.themes.length} 个主题';
        },
      ),
      _UrlSourceCard(
        title: 'macOS 镜像索引 URL',
        hint: '留空使用内置资源站索引',
        value: appTheme.imageIndexUrl,
        snippet: 'schema=1，releases[] 结构。镜像下载页按主版本展开，'
            '每个子版本提供在线 REC / 离线安装包 / 恢复版三类来源；'
            '留空时使用 efires.opkg.cn 的 releases.json，离线回退到内置索引。',
        onSave: (url) => appTheme.imageIndexUrl = url,
        onTest: (url) async {
          final index = await MacOsIndexService.fetchRemote(
            url.trim().isEmpty ? MacOsIndexService.defaultUrl : url,
          );
          return '读取成功：${index.releases.length} 个主版本';
        },
      ),
      _UrlSourceCard(
        title: 'OCLP 自定义索引 URL',
        hint: 'https://example.com/oclp.json',
        value: appTheme.oclpIndexUrl,
        snippet: '可选。与 GitHub 发布列表合并显示，适合自建镜像或离线包。',
        onSave: (url) => appTheme.oclpIndexUrl = url,
        onTest: (url) async {
          final body = await RemoteIndexService.fetchText(url);
          if (!body.trim().startsWith('{') && !body.trim().startsWith('[')) {
            return '内容不是 JSON';
          }
          return '读取成功';
        },
      ),
      _UrlSourceCard(
        title: 'GitHub 加速前缀',
        hint: 'https://ghproxy.net/',
        value: appTheme.githubProxyPrefix,
        snippet: '可选。填写后 OCLP / KDK 下载会优先拼接此前缀。',
        onSave: (url) => appTheme.githubProxyPrefix = url,
        onTest: (url) async => url.trim().isEmpty ? '留空表示直连' : '已记录前缀',
      ),
    ];
  }

  Widget _sourceSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const AppSectionLabel('下载'),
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
      title: '系统',
      expand: expand,
      rows: [
        AppControlRow(
          title: 'GitHub API Token',
          description: '填写个人 Token 可提高 OCLP、KDK 发布列表获取成功率',
          info: 'GitHub API 未登录时可能触发限流。',
          control: SizedBox(
            width: 240,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Expanded(
                  child: TextField(
                    controller: _githubTokenController,
                    obscureText: true,
                    decoration: const InputDecoration(
                      isDense: true,
                      hintText: '可选',
                    ),
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                FilledButton(
                  onPressed: () {
                    appTheme.githubApiToken = _githubTokenController.text;
                    showToast('GitHub Token 已保存');
                  },
                  child: const Text('保存'),
                ),
              ],
            ),
          ),
        ),
        AppSwitchRow(
          title: '非 macOS 隐藏 OCLP 页面',
          description: '关闭后可在 Windows 调试 OCLP 页面（启动按钮仍仅 macOS 可用）',
          value: appTheme.hideOclpNonMac,
          onChanged: (value) => setState(() => appTheme.hideOclpNonMac = value),
        ),
        AppSwitchRow(
          title: '允许不支持核显的显示接口定制',
          description: '关闭且当前平台无核显时隐藏「显示接口」；开启后可在 AMD / 无核显环境测试 EDID 与接口定制',
          value: appTheme.allowUnsupportedDisplayInterfaces,
          onChanged: (value) => setState(
            () => appTheme.allowUnsupportedDisplayInterfaces = value,
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return AppPageShell(
      title: '偏好设置',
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
                  height: 272,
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
          child: Text(_testing ? '测试中…' : '测试'),
        ),
        const SizedBox(width: AppSpacing.sm),
        FilledButton(
          onPressed: () {
            widget.onSave(_controller.text.trim());
            showToast('已保存');
          },
          child: const Text('保存'),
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
          label: Text(hasImage ? '更换图片' : '选择图片'),
        ),
        if (hasImage) TextButton(onPressed: onClear, child: const Text('清除')),
      ],
    );
  }
}
