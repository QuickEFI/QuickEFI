import 'package:flutter/material.dart' as material;
import 'package:flutter_acrylic/flutter_acrylic.dart';
import 'package:fluent_ui/fluent_ui.dart';
import 'package:rapidefi/extension/color_extension.dart';
import 'package:rapidefi/utils/device_util.dart';
import 'package:sp_util/sp_util.dart';

import 'constant.dart';

enum NavigationIndicators { sticky, end }

/// 当前系统是否提供 OCLP 页面入口：非 macOS 默认隐藏，可在偏好设置关闭隐藏。
///
/// 侧栏注册表与页面共用此判断，避免两处逻辑漂移。
bool oclpPageAvailable() {
  if (Device.isWeb) return false;
  if (Device.isMacOS) return true;
  try {
    final hidden =
        SpUtil.getBool(Constant.hideOclpNonMac, defValue: true) ?? true;
    return !hidden;
  } catch (_) {
    // SpUtil 尚未初始化（如单元测试）时按默认隐藏处理。
    return false;
  }
}

Map<String, ThemeMode> get themeModeMap => {
      'system': ThemeMode.system,
      'light': ThemeMode.light,
      'dark': ThemeMode.dark,
    };
Map<String, String> get themeModeCHMap => {
      'system': '跟随系统',
      'light': '浅色',
      'dark': '深色',
    };

Map<String, String> get appFontFamilyMap => {
      'MapleMono-SC-NF': 'Maple Mono SC NF',
      'msyh': '微软雅黑',
      'Sarasa-Gothic-Mono-Nerd-SC-Regular': '更纱黑体',
      'NotoSerifSC-Regular': '思源宋体',
    };

List<String> get themeModeCHList => themeModeCHMap.values.toList();

class AppTheme extends ChangeNotifier {
  AccentColor? _accentColor;
  AccentColor get accentColor => _accentColor ?? _theme!.toAccentColor();
  set color(AccentColor accentColor) {
    _accentColor = accentColor;
    notifyListeners();
  }

  material.MaterialColor? _theme;
  material.MaterialColor get theme {
    final themeValue = SpUtil.getInt(Constant.theme,
        defValue: material.Colors.blue.toARGB32());
    _theme = material.Color(themeValue!).toMaterialColor();
    return _theme!;
  }

  String? _appFontFamily;
  final String _appDefaultFontFamily = 'MapleMono-SC-NF';
  String? get appFontFamily => _appFontFamily ??=
      SpUtil.getString(Constant.appFontFamily, defValue: _appDefaultFontFamily);

  set appFontFamily(String? newFontFamily) {
    if (newFontFamily != null && newFontFamily != _appFontFamily) {
      _appFontFamily = newFontFamily;
      notifyListeners();
      SpUtil.putString(Constant.appFontFamily, newFontFamily);
    }
  }

  set primaryColor(material.MaterialColor newTheme) {
    if (newTheme == _theme) return;
    _theme = newTheme;
    notifyListeners();

    SpUtil.putInt(Constant.theme, newTheme.toARGB32());
  }

  ThemeMode _themeMode = ThemeMode.system;
  ThemeMode get themeMode {
    final themeModeName =
        SpUtil.getString(Constant.themeMode, defValue: ThemeMode.system.name);
    _themeMode = themeModeMap[themeModeName] ?? ThemeMode.system;

    return _themeMode;
  }

  set mode(ThemeMode newThemeMode) {
    _themeMode = newThemeMode;
    notifyListeners();

    SpUtil.putString(Constant.themeMode, newThemeMode.name);
  }

  bool? _paneCollapsed;
  bool get paneCollapsed =>
      _paneCollapsed ??= SpUtil.getBool(Constant.paneCollapsed) ?? false;
  set paneCollapsed(bool collapsed) {
    if (collapsed == _paneCollapsed) return;
    _paneCollapsed = collapsed;
    SpUtil.putBool(Constant.paneCollapsed, collapsed);
    notifyListeners();
  }

  PaneDisplayMode _displayMode = PaneDisplayMode.auto;
  PaneDisplayMode get displayMode => _displayMode;
  set displayMode(PaneDisplayMode displayMode) {
    _displayMode = displayMode;
    notifyListeners();
  }

  String get githubApiToken =>
      SpUtil.getString(Constant.githubApiToken, defValue: '') ?? '';

  set githubApiToken(String token) {
    SpUtil.putString(Constant.githubApiToken, token.trim());
    notifyListeners();
  }

  bool get hideOclpNonMac =>
      SpUtil.getBool(Constant.hideOclpNonMac, defValue: true) ?? true;

  set hideOclpNonMac(bool value) {
    SpUtil.putBool(Constant.hideOclpNonMac, value);
    notifyListeners();
  }

  bool get showOclpPage => oclpPageAvailable();

  String get themeIndexUrl =>
      SpUtil.getString(Constant.themeIndexUrl, defValue: '') ?? '';

  set themeIndexUrl(String value) {
    SpUtil.putString(Constant.themeIndexUrl, value.trim());
    notifyListeners();
  }

  String get imageIndexUrl =>
      SpUtil.getString(Constant.imageIndexUrl, defValue: '') ?? '';

  set imageIndexUrl(String value) {
    SpUtil.putString(Constant.imageIndexUrl, value.trim());
    notifyListeners();
  }

  String get oclpIndexUrl =>
      SpUtil.getString(Constant.oclpIndexUrl, defValue: '') ?? '';

  set oclpIndexUrl(String value) {
    SpUtil.putString(Constant.oclpIndexUrl, value.trim());
    notifyListeners();
  }

  String get githubProxyPrefix =>
      SpUtil.getString(Constant.githubProxyPrefix, defValue: '') ?? '';

  set githubProxyPrefix(String value) {
    SpUtil.putString(Constant.githubProxyPrefix, value.trim());
    notifyListeners();
  }

  NavigationIndicators _indicator = NavigationIndicators.sticky;
  NavigationIndicators get indicator => _indicator;
  set indicator(NavigationIndicators indicator) {
    _indicator = indicator;
    notifyListeners();
  }

  WindowEffect _windowEffect = WindowEffect.disabled;
  WindowEffect get windowEffect => _windowEffect;
  set windowEffect(WindowEffect windowEffect) {
    _windowEffect = windowEffect;
    notifyListeners();
  }

  void setEffect(WindowEffect effect, BuildContext context) {
    Window.setEffect(
      effect: effect,
      color: [
        WindowEffect.solid,
        WindowEffect.acrylic,
      ].contains(effect)
          ? FluentTheme.of(context).micaBackgroundColor.withValues(alpha: 0.05)
          : Colors.transparent,
      dark: FluentTheme.of(context).brightness == Brightness.dark,
    );
  }

  TextDirection _textDirection = TextDirection.ltr;
  TextDirection get textDirection => _textDirection;
  set textDirection(TextDirection direction) {
    _textDirection = direction;
    notifyListeners();
  }

  Locale? _locale;
  Locale? get locale => _locale;
  set locale(Locale? locale) {
    _locale = locale;
    notifyListeners();
  }
}
