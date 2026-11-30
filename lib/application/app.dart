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
import 'package:quickefi/pages/history/history_page.dart';
import 'package:quickefi/pages/oclp/oclp_tab_page.dart';
import 'package:quickefi/pages/settings/setting_page.dart';
import 'package:quickefi/pages/tools/boot_page.dart';
import 'package:quickefi/pages/tools/images_page.dart';
import 'package:quickefi/pages/tools/partitions_page.dart';
import 'package:quickefi/pages/updates/update_center_page.dart';
import 'package:quickefi/utils/app_design.dart';
import 'package:quickefi/utils/constant.dart';
import 'package:quickefi/utils/device_util.dart';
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
          tips: () => showToast('再次点击退出'),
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
        Locale('en', 'US'),
        Locale('zh', 'CH'),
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
    );
  }

  static FluentThemeData _fluentTheme(
    BuildContext context,
    AppTheme appTheme,
    Brightness brightness,
  ) {
    return FluentThemeData(
      brightness: brightness,
      accentColor: appTheme.accentColor,
      visualDensity: VisualDensity.standard,
      fontFamily: appTheme.appFontFamily,
      focusTheme: FocusThemeData(
        glowFactor: is10footScreen(context) ? 2.0 : 0.0,
      ),
    );
  }
}

class _AppChrome extends StatelessWidget {
  const _AppChrome({
    required this.appTheme,
    required this.child,
  });

  final AppTheme appTheme;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    _syncAndroidSystemUi(context);

    return Directionality(
      textDirection: appTheme.textDirection,
      child: NavigationPaneTheme(
        data: NavigationPaneThemeData(
          backgroundColor:
              appTheme.windowEffect != flutter_acrylic.WindowEffect.disabled
                  ? material.Colors.black
                  : null,
        ),
        child: MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: const TextScaler.linear(1.0),
          ),
          child: child,
        ),
      ),
    );
  }

  void _syncAndroidSystemUi(BuildContext context) {
    if (!Device.isAndroid) return;

    final isDarkMode = _AppHost._isDarkMode(context, appTheme);

    SystemChrome.setSystemUIOverlayStyle(
      isDarkMode ? _darkSystemUiStyle : _lightSystemUiStyle,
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
    return [
      _paneItem(hardwareNav, compact: compact),
      if (guideNavGroup.hasVisibleEntries)
        _paneExpander(guideNavGroup, compact: compact),
      if (toolsNavGroup.hasVisibleEntries)
        _paneExpander(toolsNavGroup, compact: compact),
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
      title: Text(entry.title),
      body: const SizedBox.shrink(),
      onTap: () => _openPath(entry.path),
    );
  }

  PaneItemExpander _paneExpander(NavGroup group, {required bool compact}) {
    return PaneItemExpander(
      key: ValueKey('nav-group-${group.section.name}'),
      icon: compact
          ? _buildCompactLabelIcon(
              icon: Icon(group.icon),
              label: group.shortTitle ?? '',
            )
          : Icon(group.icon),
      title: Text(group.title),
      initiallyExpanded: true,
      items: [
        for (final entry in group.visibleEntries)
          _paneItem(entry, compact: compact),
      ],
    );
  }

  Widget _buildPaneIcon(NavEntry entry, {required bool compact}) {
    final icon = Icon(entry.icon);
    if (!compact) return icon;
    return _buildCompactLabelIcon(
      icon: icon,
      label: entry.shortTitle ?? entry.title,
    );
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
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsetsDirectional.only(end: 6.0),
          child: ToggleSwitch(
            content: const Text('深色', style: TextStyle(fontSize: 12)),
            checked: FluentTheme.of(context).brightness == Brightness.dark,
            onChanged: (value) {
              appTheme.mode = value ? ThemeMode.dark : ThemeMode.light;
            },
          ),
        ),
        if (Device.isDesktop) const WindowButtons(),
      ],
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
      header: _buildPaneHeader(context, appTheme),
      displayMode:
          collapsed ? PaneDisplayMode.compact : PaneDisplayMode.expanded,
      toggleButton: collapsed ? _buildPaneExpandButton(appTheme) : null,
      toggleButtonPosition: PaneToggleButtonPreferredPosition.pane,
      indicator: _buildNavigationIndicator(appTheme),
      items: _buildPaneItems(
        compact: collapsed,
      ),
      footerItems: _buildFooterItems(compact: collapsed),
    );
  }

  Widget _buildPaneExpandButton(AppTheme appTheme) {
    return SizedBox(
      width: _compactPaneWidth,
      height: 40,
      child: Center(
        child: Tooltip(
          message: '展开侧边栏',
          child: IconButton(
            onPressed: () => appTheme.paneCollapsed = false,
            icon: const Icon(FluentIcons.double_chevron_right, size: 12),
          ),
        ),
      ),
    );
  }

  Widget _buildPaneHeader(BuildContext context, AppTheme appTheme) {
    return Row(
      children: [
        const Spacer(),
        Tooltip(
          message: '折叠侧边栏',
          child: IconButton(
            onPressed: () => appTheme.paneCollapsed = true,
            icon: const Icon(FluentIcons.double_chevron_left, size: 12),
          ),
        ),
      ],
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
    '/tools/oclp' => const OCLPTabPage(),
    '/tools/updates' => const UpdateCenterPage(),
    '/tools/partitions' => const PartitionsPage(),
    '/tools/boot' => const BootPage(),
    '/tools/faq' => const FaqPage(),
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
                redirect: (context, state) =>
                    entry.path == '/tools/oclp' && !oclpPageAvailable()
                        ? '/tools/updates'
                        : null,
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
