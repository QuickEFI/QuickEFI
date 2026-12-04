import 'dart:io';

import 'package:flutter/material.dart' as material;
import 'package:flutter/services.dart';
import 'package:flutter_acrylic/flutter_acrylic.dart';
import 'package:fluent_ui/fluent_ui.dart';
import 'package:quickefi/extension/color_extension.dart';
import 'package:quickefi/utils/config/services/config_service.dart';
import 'package:quickefi/utils/device_util.dart';
import 'package:quickefi/utils/i18n.dart';
import 'package:quickefi/utils/resource_defaults.dart';
import 'package:sp_util/sp_util.dart';

import 'constant.dart';

enum NavigationIndicators { sticky, end }

/// 是否显示当前平台不支持的功能（OCLP 页面、无核显时的显示接口）。
///
/// 新开关默认关闭；老版本分别控制这两处，读取时做一次兼容迁移。
bool unsupportedFeaturesVisible() {
  try {
    final saved = SpUtil.getBool(
      Constant.showUnsupportedFeatures,
      defValue: null,
    );
    if (saved != null) return saved;
    final legacyAllow = SpUtil.getBool(
          Constant.allowUnsupportedDisplayInterfaces,
          defValue: false,
        ) ??
        false;
    final legacyHidden = SpUtil.getBool(
          Constant.hideOclpNonMac,
          defValue: true,
        ) ??
        true;
    return legacyAllow || !legacyHidden;
  } catch (_) {
    return false;
  }
}

/// 当前系统是否提供 OCLP 页面入口：非 macOS 默认隐藏，可在偏好设置里显示。
///
/// 侧栏注册表与页面共用此判断，避免两处逻辑漂移。
bool oclpPageAvailable() {
  if (Device.isWeb) return false;
  if (Device.isMacOS) return true;
  return unsupportedFeaturesVisible();
}

/// StelaMod 页是否可见：U 盘创建与维护只在 Windows / macOS 提供。
bool stelaPageAvailable() => Device.isWindows || Device.isMacOS;

/// Reims-Go 页是否可见：客户端只支持 Windows x64。
bool reimsGoPageAvailable() => Device.isWindows;

/// HyperMac 页是否可见：Hyper-V 只在 Windows 提供。
bool hyperMacPageAvailable() => Device.isWindows;

/// VMwareOS 页是否可见：VMware Workstation/Player 只在 Windows 提供。
bool vmwareOsPageAvailable() => Device.isWindows;

/// 显示接口页是否可见。
///
/// 默认只在核显可用时出现；「显示当前不支持的功能」打开后始终可见，
/// 用于在 AMD / 无核显环境测试接口与 EDID。
bool displayInterfacesPageAvailable() {
  try {
    if (unsupportedFeaturesVisible()) return true;
    // 普通单元测试没有 Flutter binding，ConfigService 的 rootBundle 初始化会失败；
    // 此时保持入口可见，不把测试环境当作“无核显”。
    try {
      ServicesBinding.instance;
    } catch (_) {
      return true;
    }
    return ConfigService().showIGPU;
  } catch (_) {
    // 无法判断时保持可见，避免误隐藏入口。
    return true;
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
      'SourceHanSansSC': '思源黑体 Source Han Sans',
      'IBMPlexSans': 'IBM Plex Sans',
      'msyh': '微软雅黑',
      'Sarasa-Gothic-Mono-Nerd-SC-Regular': '更纱黑体',
      'NotoSerifSC-Regular': '思源宋体',
      // 下面这些使用系统字体：没安装时由 Flutter 回退到默认字体。
      'PingFang SC': '苹方 PingFang（macOS）',
      'Segoe UI': 'Segoe UI（Windows）',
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

  /// 是否显示当前平台不支持的功能（OCLP 页面、无核显时的显示接口）。
  bool get showUnsupportedFeatures => unsupportedFeaturesVisible();

  set showUnsupportedFeatures(bool value) {
    SpUtil.putBool(Constant.showUnsupportedFeatures, value);
    notifyListeners();
  }

  bool get showOclpPage => oclpPageAvailable();

  String get themeIndexUrl {
    final value = SpUtil.getString(Constant.themeIndexUrl, defValue: '') ?? '';
    return value.trim().isEmpty ? ResourceDefaults.themeIndexUrl : value.trim();
  }

  set themeIndexUrl(String value) {
    SpUtil.putString(Constant.themeIndexUrl, value.trim());
    notifyListeners();
  }

  String get imageIndexUrl {
    final value = SpUtil.getString(Constant.imageIndexUrl, defValue: '') ?? '';
    return value.trim().isEmpty ? ResourceDefaults.imageIndexUrl : value.trim();
  }

  set imageIndexUrl(String value) {
    SpUtil.putString(Constant.imageIndexUrl, value.trim());
    notifyListeners();
  }

  String get oclpIndexUrl {
    final value = SpUtil.getString(Constant.oclpIndexUrl, defValue: '') ?? '';
    return value.trim().isEmpty ? ResourceDefaults.oclpIndexUrl : value.trim();
  }

  set oclpIndexUrl(String value) {
    SpUtil.putString(Constant.oclpIndexUrl, value.trim());
    notifyListeners();
  }

  String get githubProxyPrefix {
    final value =
        SpUtil.getString(Constant.githubProxyPrefix, defValue: '') ?? '';
    return value.trim().isEmpty
        ? ResourceDefaults.githubProxyPrefix
        : value.trim();
  }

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

  /// 透明（亚克力）效果开关，重启后保持。
  bool get acrylicEnabled {
    try {
      return SpUtil.getBool(Constant.acrylicEnabled, defValue: false) ?? false;
    } catch (_) {
      return false;
    }
  }

  set acrylicEnabled(bool value) {
    SpUtil.putBool(Constant.acrylicEnabled, value);
    notifyListeners();
  }

  bool _windowActive = true;

  /// 窗口当前是否处于激活状态。
  ///
  /// Windows 的亚克力在窗口失焦后会退化成一层纯色；界面层若继续用
  /// 半透明白色，叠在这层纯色上就会整体发灰（“首次开启很灰，聚焦后
  /// 又正常”）。所以失焦时界面层切回不透明外观。
  bool get windowActive => _windowActive;

  set windowActive(bool value) {
    if (_windowActive == value) return;
    _windowActive = value;
    notifyListeners();
  }

  /// 界面层是否按透明（亚克力）外观绘制：开关开启 **且** 窗口激活。
  ///
  /// 窗口失焦时 DWM 不再提供模糊，只给一层纯色底；此时继续用半透明
  /// 界面叠加就会得到整窗发灰的观感，所以失焦时切回不透明外观。
  bool get glassActive => acrylicEnabled && _windowActive;

  /// 亚克力界面不透明度范围与默认值（百分比）。
  static const int minGlassOpacityPercent = 15;
  static const int maxGlassOpacityPercent = 100;
  static const int defaultGlassOpacityPercent = 35;

  /// 界面不透明度：1.0 为完全不透明，0.15 为最透明。
  ///
  /// 深色模式在主题层会自动抬高实际不透明度，保证文字仍然可读。
  double get glassOpacity {
    final percent = SpUtil.getInt(
          Constant.glassOpacity,
          defValue: defaultGlassOpacityPercent,
        ) ??
        defaultGlassOpacityPercent;
    return percent.clamp(minGlassOpacityPercent, maxGlassOpacityPercent) /
        100.0;
  }

  set glassOpacity(double value) {
    final percent = (value * 100)
        .round()
        .clamp(minGlassOpacityPercent, maxGlassOpacityPercent)
        .toInt();
    SpUtil.putInt(Constant.glassOpacity, percent);
    notifyListeners();
  }

  /// 透明模式下的自定义背景图片路径；空字符串表示使用系统亚克力。
  String get backgroundImagePath =>
      SpUtil.getString(Constant.backgroundImagePath, defValue: '') ?? '';

  set backgroundImagePath(String value) {
    SpUtil.putString(Constant.backgroundImagePath, value.trim());
    notifyListeners();
  }

  /// 浅色亚克力的窗口级白色提亮。
  ///
  /// Windows 的浅色亚克力只靠界面层半透明白色会显得发灰；
  /// 给系统模糊本身加一层偏冷的白色，才能得到“透亮”的磨砂感。
  static const Color lightAcrylicTint = Color(0x73F2F8FF);

  /// 深色亚克力的窗口级压暗底色。
  ///
  /// 不能传全透明：亚克力的模糊浓度跟底色 alpha 绑定，alpha 为 0 时
  /// 系统会直接不给模糊，表现就是“透明效果时有时无”。
  static const Color darkAcrylicTint = Color(0x24080A0F);

  /// 按明暗返回窗口级底色，启动阶段与界面内共用同一套取值。
  static Color acrylicTint({required bool dark}) =>
      dark ? darkAcrylicTint : lightAcrylicTint;

  /// 按当前设置刷新窗口透明效果，设置页切换时调用。
  ///
  /// [dark] 由调用方按当前渲染亮度传入；不传时回退到 Material 主题。
  /// 主题切换后必须重新应用，否则亚克力会保持上一种明暗底色。
  Future<void> applyWindowEffect(BuildContext context, {bool? dark}) {
    final isDark =
        dark ?? material.Theme.of(context).brightness == Brightness.dark;
    return applyWindowMaterial(enabled: acrylicEnabled, dark: isDark);
  }

  /// Windows 11 22H2（build 22523）起，flutter_acrylic 改用 DWM 的
  /// `DWMWA_SYSTEMBACKDROP_TYPE` 实现亚克力，旧版则走
  /// `SetWindowCompositionAttribute`。
  ///
  /// 只有前者需要在窗口首次合成时就建立材质；旧版接口运行时切换正常。
  static final bool _usesDwmSystemBackdrop = () {
    if (!Device.isWindows) return false;
    final match =
        RegExp(r'Build (\d+)').firstMatch(Platform.operatingSystemVersion);
    final build = int.tryParse(match?.group(1) ?? '');
    return build != null && build >= 22523;
  }();

  static bool get usesDwmSystemBackdrop => _usesDwmSystemBackdrop;

  /// 实际下发给窗口的材质。
  ///
  /// Windows 11 22H2 起亚克力由 DWM 的系统背景实现；运行中反复切换材质
  /// 容易和窗口的合成状态打架（实测出现过整窗纯灰），所以使用 DWM 系统
  /// 背景时材质常开。窗口是否显示透明只由 [glassActive] 控制界面层，
  /// 失焦时 DWM 会退化成纯色底，界面层随之改为不透明，不再发灰。
  ///
  /// [alwaysOn] 仅用于测试，默认按当前系统判断。
  static WindowEffect resolveWindowMaterialEffect({
    required bool enabled,
    bool? alwaysOn,
  }) {
    final keepOn = alwaysOn ?? usesDwmSystemBackdrop;
    return enabled || keepOn ? WindowEffect.acrylic : WindowEffect.disabled;
  }

  /// 不依赖 [BuildContext] 的应用入口（启动阶段、窗口事件回调使用）。
  ///
  /// 每次调用都会重新下发一次窗口材质。DWM 在窗口移动、最小化还原、
  /// 换显示器或远程桌面重连后可能丢掉亚克力，重新下发即可恢复。
  static Future<void> applyWindowMaterial({
    required bool enabled,
    required bool dark,
  }) async {
    final effect = resolveWindowMaterialEffect(enabled: enabled);
    final acrylic = effect != WindowEffect.disabled;
    try {
      await Window.setEffect(
        effect: effect,
        color: acrylic ? acrylicTint(dark: dark) : Colors.transparent,
        dark: dark,
      );
    } catch (_) {
      // 平台不支持亚克力时忽略，界面仍然是纯色。
    }
  }

  TextDirection get textDirection => language.textDirection;

  /// 界面语言（持久化在 [Constant.appLocale]）。
  AppLanguage get language => L10n.current;

  set language(AppLanguage value) {
    if (value == L10n.current) return;
    L10n.setLanguage(value);
    notifyListeners();
  }

  Locale? get locale => language.locale;

  set locale(Locale? locale) {
    final code = locale?.languageCode;
    if (code == null || code.isEmpty) return;
    final matched = AppLanguage.values.firstWhere(
      (item) => item.code == code || item.locale.languageCode == code,
      orElse: () => L10n.current,
    );
    language = matched;
  }
}
