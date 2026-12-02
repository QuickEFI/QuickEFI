import 'package:flutter/material.dart';
import 'package:oktoast/oktoast.dart';
import 'package:provider/provider.dart';
import 'package:quickefi/extension/bool_extension.dart';
import 'package:quickefi/extension/color_extension.dart';
import 'package:quickefi/pages/settings/out_efi_options.dart';
import 'package:quickefi/pages/shared/widgets/app_ui.dart';
import 'package:quickefi/pages/shared/widgets/choice_list.dart';
import 'package:quickefi/pages/shared/widgets/config_deck.dart';
import 'package:quickefi/pages/shared/widgets/settings_choice_card.dart';
import 'package:quickefi/pages/shared/widgets/title_card.dart';
import 'package:quickefi/utils/app_design.dart';
import 'package:quickefi/utils/constant.dart';
import 'package:quickefi/utils/i18n.dart';
import 'package:quickefi/utils/remote/remote_index_service.dart';
import 'package:quickefi/utils/theme.dart';
import 'package:quickefi/pages/settings/theme_widget.dart';
import 'package:quickefi/widgets/inkwell_widget.dart';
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
  List<OutEfiOptions> EFIOptionsList = [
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

  Widget get languageCard {
    return SettingsChoiceCard<String>(
        title: L10n.t('settings.language'),
        choices: [
          for (final language in AppLanguage.values) language.nativeName
        ],
        selectedChoices: [appTheme.language.nativeName],
        onChanged: (List<String> value) {
          final selected = value.firstOrNull;
          if (selected == null) return;
          final language = AppLanguage.values.firstWhere(
            (item) => item.nativeName == selected,
            orElse: () => appTheme.language,
          );
          setState(() => appTheme.language = language);
        });
  }

  /// 深色模式、主题颜色、透明效果与应用字体共用一个设置面板。
  List<Widget> get appearanceGroupChildren {
    return [
      SettingsChoiceCard<String>(
          title: '深色模式',
          choices: themeModeCHMap.values.toList(),
          selectedChoices: [themeModeCHMap[appTheme.themeMode.name] ?? ''],
          onChanged: (List<String> value) {
            String? selectedValue = value.firstOrNull;
            var key = themeModeCHMap.keys.firstWhere(
              (type) => themeModeCHMap[type] == selectedValue,
              orElse: () => appTheme.themeMode.name,
            );
            appTheme.mode = themeModeMap[key]!;
          }),
      TitleCard(
          title: '主题颜色',
          content: InkWellWidget(
            height: 30,
            width: 30,
            radius: 6,
            backgroundColor: appTheme.theme,
          ),
          expander: ThemeWidget(
              onTap: (primaryColor) {
                appTheme.primaryColor = primaryColor;
              },
              hasExpaner: false,
              primary: appTheme.theme,
              defaultPrimary: Colors.blue,
              defaultCustomPrimary:
                  Theme.of(context).colorScheme.primary.toMaterialColor()),
          inlineExpander: true),
      TitleCard(
        title: '透明效果（亚克力）',
        content: Switch(
          value: appTheme.acrylicEnabled,
          onChanged: (value) async {
            setState(() => appTheme.acrylicEnabled = value);
            await appTheme.applyWindowEffect(context);
          },
        ),
        snippet: '开启后窗口、卡片与面板使用系统亚克力（毛玻璃）材质；'
            'Windows 10/11 生效，其它平台或关闭系统透明效果时不显示。',
      ),
      TitleCard(
        title: '应用字体',
        content: Text(appFontFamilyMap[appTheme.appFontFamily] ??
            appTheme.appFontFamily ??
            ''),
        expander: ChoiceList(
          isMultipleSelection: false,
          allowToggle: false,
          onChanged: (value) {
            if (value.isNotEmpty) {
              final matchingKeys = appFontFamilyMap.entries
                  .where((entry) => entry.value == value.first)
                  .map((entry) => entry.key)
                  .toList();
              if (matchingKeys.isNotEmpty) {
                appTheme.appFontFamily = matchingKeys.first;
              }
            }
          },
          choices: appFontFamilyMap.values.toList(),
          selectedChoices: [
            appFontFamilyMap[appTheme.appFontFamily] ??
                appTheme.appFontFamily ??
                '',
          ],
        ),
        inlineExpander: true,
      ),
    ];
  }

  List<Widget> get outputChildren {
    return [
      SettingsChoiceCard<String>(
        title: 'EFI 相关设置',
        choices: EFIOptionsList.map((e) => e.name).toList(),
        selectedChoices:
            EFIOptionsList.where((e) => e.enabled).map((e) => e.name).toList(),
        isMultipleSelection: true,
        allowToggle: false,
        stacked: true,
        onChanged: (List<String> value) {
          final valueSet = value.toSet();

          for (var op in EFIOptionsList) {
            op.enabled = valueSet.contains(op.name);
            SpUtil.putBool(op.key, op.enabled);
          }
        },
        snippet: '输出选项均可选；Zip 压缩会明显增加导出时间。',
      ),
    ];
  }

  @override
  void dispose() {
    _githubTokenController.dispose();
    super.dispose();
  }

  List<Widget> get sourceChildren {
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
        title: '镜像列表 URL',
        hint: 'https://example.com/images.json',
        value: appTheme.imageIndexUrl,
        snippet: '镜像下载页从这里读取列表；schema=1，images[] 内用 type 区分 dmg/iso/rdr/cdr。',
        onSave: (url) => appTheme.imageIndexUrl = url,
        onTest: (url) async {
          final index = await RemoteIndexService.fetchImageIndex(url);
          return '读取成功：${index.images.length} 个镜像';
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

  List<Widget> get systemChildren {
    return [
      TitleCard(
        title: 'GitHub API Token',
        content: SizedBox(
          width: 360,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Expanded(
                child: TextField(
                  controller: _githubTokenController,
                  obscureText: true,
                  decoration: const InputDecoration(
                    isDense: true,
                    hintText: '可选，提高 OCLP/KDK 发布列表成功率',
                    border: OutlineInputBorder(),
                  ),
                ),
              ),
              const SizedBox(width: 8),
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
        snippet: 'GitHub API 未登录时可能触发限流。填写个人 Token 可提高 OCLP、KDK 发布列表获取成功率。',
      ),
      TitleCard(
        title: '非 macOS 隐藏 OCLP 页面',
        content: Switch(
          value: appTheme.hideOclpNonMac,
          onChanged: (value) {
            setState(() => appTheme.hideOclpNonMac = value);
          },
        ),
        snippet: '默认开启。关闭后可在 Windows 调试 OCLP 页面（启动按钮仍仅 macOS 可用）。',
      ),
      TitleCard(
        title: '允许不支持核显的显示接口定制',
        content: Switch(
          value: appTheme.allowUnsupportedDisplayInterfaces,
          onChanged: (value) {
            setState(
              () => appTheme.allowUnsupportedDisplayInterfaces = value,
            );
          },
        ),
        snippet: '默认关闭。关闭且当前平台无核显时隐藏「显示接口」；'
            '开启后可在 AMD / 无核显环境测试 EDID 与接口定制。',
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: ListView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.pageGutter,
          0,
          AppSpacing.pageGutter,
          AppSpacing.xl,
        ),
        children: [
          AppPageHeader(
            padding: const EdgeInsets.fromLTRB(0, AppSpacing.xl, 0, 0),
            title: '偏好设置',
            leading: const AppIconBadge(icon: Icons.settings_rounded),
          ),
          const AppSectionLabel('外观'),
          languageCard,
          const SizedBox(height: AppSpacing.sm + 2),
          ConfigDeck(children: appearanceGroupChildren),
          const AppSectionLabel('输出'),
          ..._withGaps(outputChildren),
          const AppSectionLabel('资源源'),
          _buildSourceGrid(),
          const AppSectionLabel('系统'),
          ConfigDeck(children: systemChildren),
        ],
      ),
    );
  }

  /// 资源 URL 在宽屏下两列排布，窄屏退回单列。
  Widget _buildSourceGrid() {
    return LayoutBuilder(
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
            for (final card in sourceChildren)
              SizedBox(width: itemWidth, child: card),
          ],
        );
      },
    );
  }

  List<Widget> _withGaps(List<Widget> children) {
    final result = <Widget>[];
    for (var i = 0; i < children.length; i++) {
      result.add(children[i]);
      if (i != children.length - 1) {
        result.add(const SizedBox(height: AppSpacing.sm + 2));
      }
    }
    return result;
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
    final field = TextField(
      controller: _controller,
      decoration: InputDecoration(
        isDense: true,
        hintText: widget.hint,
        border: const OutlineInputBorder(),
      ),
    );
    final actions = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        OutlinedButton(
          onPressed: _testing ? null : _test,
          child: Text(_testing ? '测试中…' : '测试'),
        ),
        const SizedBox(width: 8),
        FilledButton(
          onPressed: () {
            widget.onSave(_controller.text.trim());
            showToast('已保存');
          },
          child: const Text('保存'),
        ),
      ],
    );

    return TitleCard(
      title: widget.title,
      content: LayoutBuilder(
        builder: (context, constraints) {
          // 两列网格里输入框占满整行，按钮换到下一行，避免 URL 被截断。
          if (constraints.maxWidth < 420) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                field,
                const SizedBox(height: AppSpacing.sm),
                Align(alignment: Alignment.centerRight, child: actions),
              ],
            );
          }
          return Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Expanded(child: field),
              const SizedBox(width: AppSpacing.sm),
              actions,
            ],
          );
        },
      ),
      snippet: widget.snippet,
    );
  }
}
