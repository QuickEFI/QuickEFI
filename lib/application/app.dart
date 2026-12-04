import 'dart:async';
import 'dart:io';

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/material.dart' as material;
import 'package:flutter/services.dart';
import 'package:flutter_acrylic/flutter_acrylic.dart' as flutter_acrylic;
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:go_router/go_router.dart';
import 'package:oktoast/oktoast.dart';
import 'package:provider/provider.dart';
import 'package:quickefi/application/guide/guide_session.dart';
import 'package:quickefi/application/nav_registry.dart';
import 'package:quickefi/application/title_bar_actions.dart';
import 'package:quickefi/pages/about/about_page.dart';
import 'package:quickefi/pages/faq/faq_page.dart';
import 'package:quickefi/pages/guide/advanced_page.dart';
import 'package:quickefi/pages/guide/edid_page.dart';
import 'package:quickefi/pages/guide/generate_page.dart';
import 'package:quickefi/pages/guide/ssdt_page.dart';
import 'package:quickefi/pages/guide/theme_page.dart';
import 'package:quickefi/pages/guide/usb_page.dart';
import 'package:quickefi/pages/guide/wizard_page.dart';
import 'package:quickefi/pages/hardware/hardware_page.dart';
import 'package:quickefi/pages/docs/docs_page.dart';
import 'package:quickefi/pages/history/history_page.dart';
import 'package:quickefi/pages/oclp/oclp_tab_page.dart';
import 'package:quickefi/pages/settings/setting_page.dart';
import 'package:quickefi/pages/tools/boot_page.dart';
import 'package:quickefi/pages/tools/hyperv_page.dart';
import 'package:quickefi/pages/tools/images_page.dart';
import 'package:quickefi/pages/tools/partitions_page.dart';
import 'package:quickefi/pages/tools/reims_go_page.dart';
import 'package:quickefi/pages/tools/stela_page.dart';
import 'package:quickefi/pages/tools/storage_boot_page.dart';
import 'package:quickefi/pages/tools/vmware_page.dart';
import 'package:quickefi/pages/updates/update_center_page.dart';
import 'package:quickefi/utils/app_design.dart';
import 'package:quickefi/utils/constant.dart';
import 'package:quickefi/utils/device_util.dart';
import 'package:quickefi/utils/i18n.dart';
import 'package:quickefi/utils/image_util.dart';
import 'package:quickefi/utils/update/oc_version_notifier.dart';
import 'package:quickefi/widgets/double_click_exit_app.dart';
import 'package:quickefi/widgets/flutter_picker/picker_localizations_delegate.dart';
import 'package:sp_util/sp_util.dart';
import 'package:window_manager/window_manager.dart';

import '../utils/theme.dart';

final _appTheme = AppTheme();

/// “生成引导”各步骤共享的计划（SSDT / USB / EDID / 主题 / 部署目标）。
final GuideSession _guideSession = GuideSession();

/// 启动阶段（main）需要恢复主题选择时使用。
GuideSession get appGuideSession => _guideSession;

class QuickEFIApp extends StatelessWidget {
  const QuickEFIApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider<AppTheme>.value(value: _appTheme),
        ChangeNotifierProvider<GuideSession>.value(value: _guideSession),
      ],
      child: const _AppHost(),
    );
  }
}

class _AppHost extends StatelessWidget {
  const _AppHost();

  @override
  Widget build(BuildContext context) {
    final appTheme = context.watch<AppTheme>();
    final isDarkMode = _isDarkMode(context, appTheme);
    final materialTheme = _materialTheme(appTheme, isDarkMode);

    return material.Theme(
      data: materialTheme,
      child: OKToast(
        backgroundColor: materialTheme.colorScheme.primary,
        textStyle: material.TextStyle(
          color: materialTheme.colorScheme.onPrimary,
          fontSize: 13,
          height: 1.4,
        ),
        textPadding: const EdgeInsets.symmetric(
          horizontal: 15.0,
          vertical: 10.0,
        ),
        radius: 10,
        position: ToastPosition.center,
        child: DoubleClickBackExitApp(
          tips: () => showToast(L10n.s('再次点击退出')),
          child: _buildFluentApp(context, appTheme),
        ),
      ),
    );
  }

  Widget _buildFluentApp(BuildContext context, AppTheme appTheme) {
    return FluentApp.router(
      title: Constant.appName,
      themeMode: appTheme.themeMode,
      debugShowCheckedModeBanner: false,
      color: appTheme.theme,
      darkTheme: _fluentTheme(context, appTheme, Brightness.dark),
      theme: _fluentTheme(context, appTheme, Brightness.light),
      localizationsDelegates: const [
        PickerLocalizationsDelegate.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: const [
        Locale('zh', 'CN'),
        Locale('zh', 'TW'),
        Locale('en', 'US'),
        Locale('ja', 'JP'),
        Locale('ko', 'KR'),
        Locale('de', 'DE'),
        Locale('fr', 'FR'),
        Locale('it', 'IT'),
        Locale('es', 'ES'),
        Locale('pt', 'PT'),
        Locale('ru', 'RU'),
        Locale('ar', 'SA'),
      ],
      locale: appTheme.locale,
      builder: (context, child) => _AppChrome(
        appTheme: appTheme,
        child: child ?? const SizedBox.shrink(),
      ),
      routeInformationParser: router.routeInformationParser,
      routerDelegate: router.routerDelegate,
      routeInformationProvider: router.routeInformationProvider,
    );
  }

  static bool _isDarkMode(BuildContext context, AppTheme appTheme) {
    final platformBrightness =
        material.MediaQuery.platformBrightnessOf(context);

    return appTheme.themeMode == material.ThemeMode.dark ||
        (appTheme.themeMode == material.ThemeMode.system &&
            platformBrightness == Brightness.dark);
  }

  static material.ThemeData _materialTheme(AppTheme appTheme, bool isDarkMode) {
    return buildAppMaterialTheme(
      accent: appTheme.theme,
      brightness: isDarkMode ? Brightness.dark : Brightness.light,
      fontFamily: appTheme.appFontFamily,
      // 亚克力开启时让所有 surface 半透明，否则卡片会盖住窗口的模糊背景。
      glass: appTheme.windowEffect != flutter_acrylic.WindowEffect.disabled,
      glassOpacity: appTheme.glassOpacity,
    );
  }

  static FluentThemeData _fluentTheme(
    BuildContext context,
    AppTheme appTheme,
    Brightness brightness,
  ) {
    final acrylic =
        appTheme.windowEffect != flutter_acrylic.WindowEffect.disabled;
    return FluentThemeData(
      brightness: brightness,
      accentColor: appTheme.accentColor,
      visualDensity: VisualDensity.standard,
      fontFamily: appTheme.appFontFamily,
      // Fluent 默认会在亚克力上再盖 25% 白色（深色 3.5%），
      // 会把壁纸颜色洗淡，导致透明效果看起来不明显。
      // 开启亚克力时只保留很轻的一层，让窗口级模糊真正透出来。
      scaffoldBackgroundColor: acrylic
          ? (brightness == Brightness.dark
              ? const Color(0x33000000)
              : const Color(0x14FFFFFF))
          : null,
      focusTheme: FocusThemeData(
        glowFactor: is10footScreen(context) ? 2.0 : 0.0,
      ),
    );
  }
}

class _AppChrome extends StatefulWidget {
  const _AppChrome({
    required this.appTheme,
    required this.child,
  });

  final AppTheme appTheme;
  final Widget child;

  @override
  State<_AppChrome> createState() => _AppChromeState();
}

class _AppChromeState extends State<_AppChrome>
    with material.WidgetsBindingObserver, WindowListener {
  bool? _appliedDark;
  bool? _appliedAcrylic;
  Timer? _reapplyTimer;

  @override
  void initState() {
    super.initState();
    material.WidgetsBinding.instance.addObserver(this);
    // DWM 会在窗口移动、最小化还原、拖到另一块显示器或远程桌面重连后
    // 丢掉亚克力材质。监听这些窗口事件并重新下发，才能避免
    // “透明效果一会儿有一会儿没有”。
    windowManager.addListener(this);
    _startAcrylicProbeIfNeeded();
  }

  // TODO(probe): 临时调试探针，定位首次开启透明发灰的问题，修复后删除。
  void _startAcrylicProbeIfNeeded() {
    if (!Device.isWindows) return;
    final temp = Platform.environment['TEMP'] ?? '.';
    final planFile = File('$temp\\acrylic_probe.plan');
    if (!planFile.existsSync()) return;
    final plan = planFile.readAsStringSync().trim();
    try {
      planFile.deleteSync();
    } catch (_) {}
    final log = File('$temp\\acrylic_probe.log');
    void write(String message) => log.writeAsStringSync(
          '${DateTime.now().toIso8601String()} $message\n',
          mode: FileMode.append,
          flush: true,
        );

    write('init acrylic=${widget.appTheme.acrylicEnabled}');
    for (final step in plan.split(',')) {
      final parts = step.split(':');
      final delay = int.tryParse(parts.first) ?? 0;
      final action = parts.length > 1 ? parts[1] : '';
      Timer(Duration(milliseconds: delay), () async {
        if (!mounted) return;
        switch (action) {
          case 'top':
            await windowManager.setAlwaysOnTop(true);
            await windowManager.setPosition(const Offset(0, 0));
            await windowManager.setSize(const Size(1200, 900));
            write('top');
          case 'focus':
            await windowManager.focus();
            write('focus');
          case 'blur':
            await windowManager.blur();
            write('blur');
          case 'on':
          case 'off':
            widget.appTheme.acrylicEnabled = action == 'on';
            await widget.appTheme.applyWindowEffect(context);
            write('acrylic=$action');
        }
      });
    }
  }

  @override
  void dispose() {
    _reapplyTimer?.cancel();
    windowManager.removeListener(this);
    material.WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangePlatformBrightness() => _scheduleWindowEffect();

  @override
  void didChangeAppLifecycleState(material.AppLifecycleState state) {
    if (state == material.AppLifecycleState.resumed) {
      _scheduleWindowEffect();
    }
  }

  @override
  void onWindowFocus() => _scheduleWindowEffect();

  @override
  void onWindowBlur() => _scheduleWindowEffect();

  @override
  void onWindowRestore() => _scheduleWindowEffect();

  @override
  void onWindowMaximize() => _scheduleWindowEffect();

  @override
  void onWindowUnmaximize() => _scheduleWindowEffect();

  @override
  void onWindowMoved() => _scheduleWindowEffect();

  @override
  void onWindowResized() => _scheduleWindowEffect();

  @override
  void onWindowLeaveFullScreen() => _scheduleWindowEffect();

  @override
  Widget build(BuildContext context) {
    _syncAndroidSystemUi(context);
    _syncWindowEffect(context);

    return Directionality(
      textDirection: widget.appTheme.textDirection,
      child: NavigationPaneTheme(
        data: NavigationPaneThemeData(
          backgroundColor: widget.appTheme.windowEffect !=
                  flutter_acrylic.WindowEffect.disabled
              ? material.Colors.transparent
              : null,
        ),
        child: MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: const TextScaler.linear(1.0),
          ),
          child: _GlassBackground(
            path: widget.appTheme.backgroundImagePath,
            enabled: widget.appTheme.acrylicEnabled,
            child: widget.child,
          ),
        ),
      ),
    );
  }

  /// 窗口事件触发的重新下发。
  ///
  /// 拖动与缩放会连续触发事件，这里做一次短延迟合并，只在动作结束后
  /// 下发一次，避免 Windows 10 上拖动窗口时反复重算材质导致卡顿。
  void _scheduleWindowEffect() {
    if (!mounted) return;
    _reapplyTimer?.cancel();
    _reapplyTimer = Timer(const Duration(milliseconds: 150), () {
      if (!mounted) return;
      _syncWindowEffect(context, force: true);
    });
  }

  /// 主题明暗或透明开关变化后，重新应用窗口材质。
  ///
  /// 亚克力的明暗底色是窗口级参数，不随 Flutter 主题自动变化；
  /// 若只在设置页切换开关时调用，深色模式会继续使用浅色毛玻璃，
  /// 页面与卡片的文字对比度会明显变差。
  ///
  /// Windows 上 [AppTheme.resolveWindowMaterialEffect] 会让窗口材质保持
  /// 常开（DWM 只在窗口首次合成时采样壁纸），这里重新下发只用于同步
  /// 明暗底色与恢复被 DWM 丢掉的材质。
  void _syncWindowEffect(BuildContext context, {bool force = false}) {
    final isDark = material.Theme.of(context).brightness == Brightness.dark;
    final acrylic = widget.appTheme.acrylicEnabled;
    if (!force && _appliedDark == isDark && _appliedAcrylic == acrylic) return;

    _appliedDark = isDark;
    _appliedAcrylic = acrylic;
    material.WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      widget.appTheme.applyWindowEffect(context, dark: isDark);
    });
  }

  void _syncAndroidSystemUi(BuildContext context) {
    if (!Device.isAndroid) return;

    final isDarkMode = _AppHost._isDarkMode(context, widget.appTheme);

    SystemChrome.setSystemUIOverlayStyle(
      isDarkMode ? _darkSystemUiStyle : _lightSystemUiStyle,
    );
  }
}

/// 透明模式的自定义背景：铺满整个窗口，位于所有页面之前。
///
/// 没有设置图片时直接返回原内容，继续显示系统亚克力。
class _GlassBackground extends StatefulWidget {
  const _GlassBackground({
    required this.path,
    required this.enabled,
    required this.child,
  });

  final String path;
  final bool enabled;
  final Widget child;

  @override
  State<_GlassBackground> createState() => _GlassBackgroundState();
}

class _GlassBackgroundState extends State<_GlassBackground> {
  bool _exists = false;

  @override
  void initState() {
    super.initState();
    _exists = _fileExists;
  }

  @override
  void didUpdateWidget(covariant _GlassBackground oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.path != widget.path) {
      _exists = _fileExists;
    }
  }

  bool get _fileExists =>
      widget.path.isNotEmpty && File(widget.path).existsSync();

  @override
  Widget build(BuildContext context) {
    if (!widget.enabled || !_exists) return widget.child;

    final isDark = material.Theme.of(context).brightness == Brightness.dark;
    return Stack(
      fit: StackFit.expand,
      children: [
        Image.file(
          File(widget.path),
          fit: BoxFit.cover,
          filterQuality: FilterQuality.medium,
          errorBuilder: (_, __, ___) => const SizedBox.shrink(),
        ),
        ColoredBox(
          color: isDark ? const Color(0x4D000000) : const Color(0x2EFFFFFF),
        ),
        widget.child,
      ],
    );
  }
}

const _lightSystemUiStyle = SystemUiOverlayStyle(
  statusBarColor: material.Colors.transparent,
  statusBarBrightness: Brightness.dark,
  statusBarIconBrightness: Brightness.dark,
  systemNavigationBarIconBrightness: Brightness.dark,
  systemNavigationBarColor: Color(0xFFf9f9f9),
);

const _darkSystemUiStyle = SystemUiOverlayStyle(
  statusBarColor: material.Colors.transparent,
  statusBarBrightness: Brightness.light,
  statusBarIconBrightness: Brightness.light,
  systemNavigationBarIconBrightness: Brightness.light,
  systemNavigationBarColor: Color(0xFF292929),
);

class App extends StatefulWidget {
  const App({
    super.key,
    required this.navigationShell,
    required this.currentPath,
  });

  final StatefulNavigationShell navigationShell;

  /// 当前路由路径，用于侧栏高亮与标题栏文案（不能再用 branch 下标）。
  final String currentPath;

  @override
  State<App> createState() => _AppState();
}

class _AppState extends State<App> {
  static const List<LogicalKeyboardKey> _digitKeys = [
    LogicalKeyboardKey.digit1,
    LogicalKeyboardKey.digit2,
    LogicalKeyboardKey.digit3,
    LogicalKeyboardKey.digit4,
    LogicalKeyboardKey.digit5,
    LogicalKeyboardKey.digit6,
    LogicalKeyboardKey.digit7,
    LogicalKeyboardKey.digit8,
    LogicalKeyboardKey.digit9,
  ];

  @override
  Widget build(BuildContext context) {
    final appTheme = context.watch<AppTheme>();
    // 平台切换后核显支持情况会变化，侧栏入口需要同步显示/隐藏。
    context.watch<GuideSession>();
    final visibleEntries = visibleNavEntries();

    return CallbackShortcuts(
      bindings: {
        for (var i = 0; i < visibleEntries.length && i < _digitKeys.length; i++)
          SingleActivator(_digitKeys[i], control: true): () =>
              _openPath(visibleEntries[i].path),
        const SingleActivator(LogicalKeyboardKey.comma, control: true): () =>
            _openPath('/settings'),
      },
      child: Focus(
        autofocus: true,
        child: NavigationView(
          titleBar: _buildTitleBar(context, appTheme),
          paneBodyBuilder: _buildPaneBody,
          pane: _buildNavigationPane(context, appTheme),
        ),
      ),
    );
  }

  void _openPath(String path) {
    if (!mounted) return;
    if (GoRouterState.of(context).uri.path == path) return;
    context.go(path);
  }

  int get _selectedPaneIndex {
    final index = navSelectedIndex(widget.currentPath);
    return index < 0 ? 0 : index;
  }

  List<NavigationPaneItem> _buildPaneItems({required bool compact}) {
    if (!compact) {
      return [
        _paneItem(hardwareNav, compact: false),
        for (final group in navGroups)
          if (group.hasVisibleEntries) _paneExpander(group, compact: false),
      ];
    }
    // 折叠时直接展示子菜单，用分割线区分主分组，避免只剩三个主菜单。
    return [
      _paneItem(hardwareNav, compact: true),
      for (final group in navGroups) ...[
        if (group.hasVisibleEntries) ...[
          PaneItemSeparator(),
          for (final entry in group.visibleEntries)
            _paneItem(entry, compact: true),
        ],
      ],
    ];
  }

  List<NavigationPaneItem> _buildFooterItems({required bool compact}) => [
        PaneItemSeparator(),
        for (final entry in footerNavEntries)
          if (entry.isVisible) _paneItem(entry, compact: compact),
      ];

  PaneItem _paneItem(NavEntry entry, {required bool compact}) {
    return PaneItem(
      key: ValueKey(entry.path),
      icon: _buildPaneIcon(entry, compact: compact),
      title: Text(entry.localizedTitle),
      body: const SizedBox.shrink(),
      onTap: () => _openPath(entry.path),
    );
  }

  PaneItemExpander _paneExpander(NavGroup group, {required bool compact}) {
    return PaneItemExpander(
      // compact 模式靠 flyout 展示子项：必须初始收起，单击才会弹出菜单。
      // 同时用 key 区分两种布局，避免折叠/展开切换时复用旧状态。
      key: ValueKey(
        'nav-group-${group.section.name}-${compact ? 'compact' : 'expanded'}',
      ),
      icon: compact
          ? _buildCompactLabelIcon(
              icon: Icon(group.icon),
              label: group.localizedShortTitle ?? '',
            )
          : Icon(group.icon),
      title: Text(group.localizedTitle),
      initiallyExpanded: !compact,
      items: [
        // flyout 自带图标与文字，子项始终用普通图标，避免出现两行标签块。
        for (final entry in group.visibleEntries)
          _paneItem(entry, compact: false),
      ],
    );
  }

  Widget _buildPaneIcon(NavEntry entry, {required bool compact}) {
    final icon = Icon(entry.icon);
    if (!compact) return icon;
    return _buildCompactLabelIcon(
      icon: icon,
      label: _compactLabel(entry),
    );
  }

  String _compactLabel(NavEntry entry) {
    final short = entry.localizedShortTitle?.trim() ?? '';
    if (short.isNotEmpty) return short;
    final runes = entry.localizedTitle.runes.toList();
    if (runes.isEmpty) return '';
    if (runes.first <= 0x7f) {
      final title = entry.localizedTitle;
      return title.substring(0, title.length >= 2 ? 2 : 1).toUpperCase();
    }
    return String.fromCharCodes(runes.take(2));
  }

  Widget _buildCompactLabelIcon({
    required Widget icon,
    required String label,
  }) {
    return Builder(
      builder: (context) {
        final color = IconTheme.of(context).color;
        return SizedBox(
          width: double.infinity,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              icon,
              const SizedBox(height: 2),
              Text(
                label,
                maxLines: 1,
                softWrap: false,
                style: TextStyle(
                  fontSize: 10,
                  height: 1.1,
                  color: color,
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildTitleBar(BuildContext context, AppTheme appTheme) {
    final topPadding = MediaQuery.paddingOf(context).top;

    return DragToMoveArea(
      child: Container(
        height: 48 + topPadding,
        padding: EdgeInsetsDirectional.only(top: topPadding),
        child: Stack(
          children: [
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: _buildWindowTitle(context),
            ),
            PositionedDirectional(
              start: 0,
              end: 0,
              top: 0,
              bottom: 0,
              child: Align(
                alignment: AlignmentDirectional.topEnd,
                child: _buildWindowActions(context, appTheme),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildWindowTitle(BuildContext context) {
    final theme = FluentTheme.of(context);
    final appVersion = SpUtil.getString(Constant.appVersionKey) ?? '';
    final captionStyle = theme.typography.caption?.copyWith(fontSize: 11);
    final titleStyle = theme.typography.body?.copyWith(
      fontSize: 13,
      fontWeight: FontWeight.w600,
    );

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const SizedBox(width: 12),
        const LoadAssetsImage(
          'Icon-App-60x60',
          format: ImageFormat.png,
          width: 18,
          height: 18,
        ),
        const SizedBox(width: 8),
        Tooltip(
          message: appVersion.isEmpty
              ? Constant.appName
              : '${Constant.appName} v$appVersion',
          child: Text(Constant.appName, style: titleStyle),
        ),
        const SizedBox(width: 10),
        Container(
          width: 1,
          height: 12,
          color: theme.resources.controlStrokeColorSecondary,
        ),
        const SizedBox(width: 10),
        Text(navTitleBarLabel(widget.currentPath), style: captionStyle),
        ValueListenableBuilder<String>(
          valueListenable: openCoreVersionNotifier,
          builder: (context, version, _) {
            if (version.isEmpty) return const SizedBox.shrink();
            return Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SizedBox(width: 10),
                Text(
                  'OpenCore $version',
                  style: captionStyle?.copyWith(
                    color: captionStyle.color?.withValues(alpha: 0.72),
                  ),
                ),
              ],
            );
          },
        ),
      ],
    );
  }

  Widget _buildWindowActions(BuildContext context, AppTheme appTheme) {
    return AppTitleBarActions(
      paneCollapsed: appTheme.paneCollapsed,
      onTogglePane: () => appTheme.paneCollapsed = !appTheme.paneCollapsed,
      darkMode: FluentTheme.of(context).brightness == Brightness.dark,
      onDarkModeChanged: (value) {
        appTheme.mode = value ? ThemeMode.dark : ThemeMode.light;
      },
      windowButtons: Device.isDesktop ? const WindowButtons() : null,
    );
  }

  Widget _buildPaneBody(PaneItem? item, Widget? child) {
    return FocusTraversalGroup(
      child: widget.navigationShell,
    );
  }

  NavigationPane _buildNavigationPane(BuildContext context, AppTheme appTheme) {
    final collapsed = appTheme.paneCollapsed;

    return NavigationPane(
      selected: _selectedPaneIndex,
      size: const NavigationPaneSize(
        openMaxWidth: 200,
        compactWidth: _compactPaneWidth,
      ),
      displayMode:
          collapsed ? PaneDisplayMode.compact : PaneDisplayMode.expanded,
      indicator: _buildNavigationIndicator(appTheme),
      items: _buildPaneItems(
        compact: collapsed,
      ),
      footerItems: _buildFooterItems(compact: collapsed),
    );
  }

  Widget _buildNavigationIndicator(AppTheme appTheme) {
    return switch (appTheme.indicator) {
      NavigationIndicators.end => const EndNavigationIndicator(),
      NavigationIndicators.sticky => const StickyNavigationIndicator(),
    };
  }
}

const double _compactPaneWidth = 60;

final Map<String, GlobalKey<NavigatorState>> _branchNavigatorKeys = {
  for (final entry in allNavEntries())
    entry.path: GlobalKey<NavigatorState>(debugLabel: '${entry.path}Branch'),
};

Widget _pageFor(String path) {
  return switch (path) {
    '/hardware' => const HardwarePage(),
    '/guide/wizard' => const WizardPage(),
    '/guide/ssdt' => const SsdtPage(),
    '/guide/usb' => const UsbPage(),
    '/guide/edid' => const EdidPage(),
    '/guide/theme' => const ThemePage(),
    '/guide/advanced' => const AdvancedPage(),
    '/guide/generate' => const GeneratePage(),
    '/guide/history' => const HistoryPage(),
    '/tools/images' => const ImagesPage(),
    '/tools/reims' => const ReimsGoPage(),
    '/tools/oclp' => const OCLPTabPage(),
    '/tools/updates' => const UpdateCenterPage(),
    '/tools/partitions' => const PartitionsPage(),
    '/tools/boot' => const BootPage(),
    '/tools/storage-boot' => const StorageBootPage(),
    '/tools/stela' => const StelaModPage(),
    '/tools/hyperv' => const HyperMacPage(),
    '/tools/vmware' => const VMwareOsPage(),
    '/tools/faq' => const FaqPage(),
    '/docs' => const DocsPage(),
    '/settings' => const SettingPage(),
    '/about' => const AboutPage(),
    _ => const HardwarePage(),
  };
}

final GlobalKey<NavigatorState> rootNavigatorKey = GlobalKey<NavigatorState>();

final GoRouter router = GoRouter(
  navigatorKey: rootNavigatorKey,
  initialLocation: '/hardware',
  routes: [
    StatefulShellRoute.indexedStack(
      builder: (context, state, navigationShell) {
        return App(
          navigationShell: navigationShell,
          currentPath: state.uri.path,
        );
      },
      branches: [
        for (final entry in allNavEntries())
          StatefulShellBranch(
            navigatorKey: _branchNavigatorKeys[entry.path]!,
            routes: [
              GoRoute(
                path: entry.path,
                redirect: (context, state) {
                  if (entry.path == '/tools/reims' && !reimsGoPageAvailable()) {
                    return '/tools/updates';
                  }
                  if (entry.path == '/tools/oclp' && !oclpPageAvailable()) {
                    return '/tools/updates';
                  }
                  if (entry.path == '/guide/edid' &&
                      !displayInterfacesPageAvailable()) {
                    return '/guide/usb';
                  }
                  if (entry.path == '/tools/stela' && !stelaPageAvailable()) {
                    return '/tools/images';
                  }
                  if (entry.path == '/tools/hyperv' &&
                      !hyperMacPageAvailable()) {
                    return '/tools/images';
                  }
                  if (entry.path == '/tools/vmware' &&
                      !vmwareOsPageAvailable()) {
                    return '/tools/images';
                  }
                  return null;
                },
                builder: (context, state) => _pageFor(entry.path),
              ),
            ],
          ),
      ],
    ),
  ],
);

class WindowButtons extends StatelessWidget {
  const WindowButtons({super.key});

  @override
  Widget build(BuildContext context) {
    final FluentThemeData theme = FluentTheme.of(context);

    return SizedBox(
      width: 138,
      height: 48,
      child: WindowCaption(
        brightness: theme.brightness,
        backgroundColor: Colors.transparent,
      ),
    );
  }
}
