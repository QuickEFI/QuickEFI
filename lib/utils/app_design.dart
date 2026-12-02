import 'package:flutter/material.dart';

/// QuickEFI 的统一视觉令牌。
///
/// 设计方向：Precision Instrument（精密仪器）
/// - 中性底色 + 单一强调色，只在关键动作上使用强调色
/// - 1px 发丝边框与克制的层级阴影，避免厚重卡片
/// - 紧凑但不拥挤的桌面密度，技术数值使用等宽字体
abstract final class AppSpacing {
  static const double xxs = 2;
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 20;
  static const double xxl = 28;

  /// 页面左右统一留白
  static const double pageGutter = 20;

  /// 卡片之间的垂直间距
  static const double section = 12;
}

/// 页面骨架尺寸。
abstract final class AppLayout {
  /// 设置向导等内容页的最大内容宽度。
  ///
  /// 桌面窗口较宽时，过窄的居中内容会留下大片空白；
  /// 统一在这里调整，避免各页面各自写死数值。
  static const double contentMaxWidth = 1180;

  /// 页面级最大宽度（别名，语义更明确）。
  static const double pageMaxWidth = contentMaxWidth;

  /// 宽版页面（仅硬件仪表盘等数据密集页）。
  static const double widePageMaxWidth = 1560;

  /// 卡片统一内边距。
  static const double cardPadding = 16;

  /// 设置行水平内边距。
  static const double rowHorizontalPadding = 16;

  /// 输入框/下拉统一高度。
  static const double controlHeight = 36;

  /// 主要操作按钮高度。
  static const double buttonHeight = 40;

  /// 页面级主 Tab 高度。
  static const double primaryTabHeight = 44;

  /// 卡片内子 Tab / 胶囊分段高度。
  static const double secondaryTabHeight = 36;

  /// 设置行左侧标签列宽度。
  static const double settingLabelWidth = 160;
}

abstract final class AppRadius {
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double pill = 999;
}

abstract final class AppMotion {
  static const Duration fast = Duration(milliseconds: 120);
  static const Duration normal = Duration(milliseconds: 200);
  static const Duration slow = Duration(milliseconds: 320);
  static const Curve curve = Curves.easeOutCubic;
}

/// 语义色。亮/暗色模式分别取不同的明度，保证正文对比度。
@immutable
class AppPalette {
  const AppPalette({
    required this.accent,
    required this.accentStrong,
    required this.surface,
    required this.surfaceMuted,
    required this.hairline,
    required this.success,
    required this.warning,
    required this.danger,
    required this.info,
    required this.isDark,
  });

  final Color accent;

  /// 用于浅色底上文字/图标的强调色，比 [accent] 更深以保证对比度。
  final Color accentStrong;
  final Color surface;
  final Color surfaceMuted;
  final Color hairline;
  final Color success;
  final Color warning;
  final Color danger;
  final Color info;
  final bool isDark;

  factory AppPalette.of(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dark = scheme.brightness == Brightness.dark;
    return AppPalette(
      accent: scheme.primary,
      accentStrong: dark
          ? scheme.primary
          : Color.lerp(scheme.primary, Colors.black, 0.24) ?? scheme.primary,
      surface: scheme.surface,
      surfaceMuted: scheme.surfaceContainerHighest,
      hairline: scheme.outlineVariant.withValues(alpha: dark ? 0.55 : 0.8),
      success: dark ? const Color(0xFF4ADE80) : const Color(0xFF15803D),
      warning: dark ? const Color(0xFFFBBF24) : const Color(0xFFB45309),
      danger: dark ? const Color(0xFFF87171) : const Color(0xFFB91C1C),
      info: dark ? const Color(0xFF60A5FA) : const Color(0xFF1D4ED8),
      isDark: dark,
    );
  }

  /// 语义色的柔和底色，用于徽标、提示条。
  Color soft(Color tone) => tone.withValues(alpha: isDark ? 0.16 : 0.1);

  /// 技术数值的等宽字体族，未安装时回退到默认字体。
  static const String monoFontFamily = 'Sarasa-Gothic-Mono-Nerd-SC-Regular';
}

/// 生成 Material 主题。
///
/// 全应用共享一套组件样式，避免各页面出现大小/圆角/配色不一致的按钮与输入框。
///
/// [glass] 为 true 时（窗口开启亚克力/云母），所有表面色改为半透明，
/// 让系统在窗口下方做的模糊透出来；文字与强调色保持不透明。
///
/// [glassOpacity] 是用户可调的界面不透明度（0.15–1.0）；
/// 深色模式会在内部自动抬高，避免文字失去对比度。
ThemeData buildAppMaterialTheme({
  required Color accent,
  required Brightness brightness,
  String? fontFamily,
  bool glass = false,
  double glassOpacity = 0.35,
}) {
  final seededScheme = ColorScheme.fromSeed(
    seedColor: accent,
    brightness: brightness,
  );
  final effectivePrimary =
      brightness == Brightness.dark && accent.computeLuminance() < 0.3
          ? Color.lerp(accent, Colors.white, 0.38) ?? accent
          : accent;
  final baseScheme = seededScheme.copyWith(
    primary: effectivePrimary,
    onPrimary: _onAccent(effectivePrimary),
  );
  final scheme = glass
      ? _translucentScheme(baseScheme, brightness, glassOpacity)
      : baseScheme;
  final accentText = brightness == Brightness.dark
      ? scheme.primary
      : Color.lerp(scheme.primary, Colors.black, 0.24) ?? scheme.primary;

  final base = ThemeData(
    useMaterial3: true,
    brightness: brightness,
    colorScheme: scheme,
    fontFamily: fontFamily,
    visualDensity: VisualDensity.standard,
  );

  final text = base.textTheme;
  final textTheme = text.copyWith(
    titleLarge: text.titleLarge?.copyWith(
      fontSize: 20,
      fontWeight: FontWeight.w700,
      height: 1.25,
      letterSpacing: -0.2,
    ),
    titleMedium: text.titleMedium?.copyWith(
      fontSize: 15,
      fontWeight: FontWeight.w600,
      height: 1.35,
    ),
    titleSmall: text.titleSmall?.copyWith(
      fontSize: 13,
      fontWeight: FontWeight.w600,
      height: 1.35,
    ),
    bodyLarge: text.bodyLarge?.copyWith(fontSize: 14, height: 1.55),
    bodyMedium: text.bodyMedium?.copyWith(fontSize: 13, height: 1.5),
    bodySmall: text.bodySmall?.copyWith(fontSize: 12, height: 1.45),
    labelLarge: text.labelLarge?.copyWith(
      fontSize: 13,
      fontWeight: FontWeight.w600,
      height: 1.2,
    ),
    labelMedium: text.labelMedium?.copyWith(
      fontSize: 12,
      fontWeight: FontWeight.w600,
      height: 1.2,
    ),
    labelSmall: text.labelSmall?.copyWith(
      fontSize: 11,
      fontWeight: FontWeight.w500,
      height: 1.2,
      letterSpacing: 0.2,
    ),
  );

  final hairline = scheme.outlineVariant.withValues(
    alpha: brightness == Brightness.dark ? 0.45 : 0.75,
  );

  final buttonShape = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(AppRadius.sm),
  );

  return base.copyWith(
    textTheme: textTheme,
    scaffoldBackgroundColor: Colors.transparent,
    canvasColor: scheme.surface,
    dividerColor: hairline,
    dividerTheme: DividerThemeData(
      color: hairline,
      thickness: 1,
      space: 1,
    ),
    cardTheme: CardThemeData(
      color: scheme.surface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.md),
        side: BorderSide(color: hairline),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: ButtonStyle(
        minimumSize: const WidgetStatePropertyAll(Size(0, 36)),
        padding: const WidgetStatePropertyAll(
          EdgeInsets.symmetric(horizontal: 18, vertical: 8),
        ),
        elevation: const WidgetStatePropertyAll(0),
        iconSize: const WidgetStatePropertyAll(18),
        textStyle: WidgetStatePropertyAll(textTheme.labelLarge),
        shape: WidgetStatePropertyAll(buttonShape),
      ),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ButtonStyle(
        minimumSize: const WidgetStatePropertyAll(Size(0, 36)),
        padding: const WidgetStatePropertyAll(
          EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        ),
        elevation: const WidgetStatePropertyAll(0),
        iconSize: const WidgetStatePropertyAll(18),
        textStyle: WidgetStatePropertyAll(textTheme.labelLarge),
        shape: WidgetStatePropertyAll(buttonShape),
        backgroundColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.disabled)) {
            return scheme.onSurface.withValues(alpha: 0.05);
          }
          return scheme.surfaceContainerHighest;
        }),
        foregroundColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.disabled)) {
            return scheme.onSurface.withValues(alpha: 0.38);
          }
          return scheme.onSurface;
        }),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: ButtonStyle(
        minimumSize: const WidgetStatePropertyAll(Size(0, 36)),
        padding: const WidgetStatePropertyAll(
          EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        ),
        iconSize: const WidgetStatePropertyAll(18),
        textStyle: WidgetStatePropertyAll(textTheme.labelLarge),
        shape: WidgetStatePropertyAll(buttonShape),
        side: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.focused) ||
              states.contains(WidgetState.hovered)) {
            return BorderSide(color: scheme.primary.withValues(alpha: 0.7));
          }
          return BorderSide(color: hairline);
        }),
        foregroundColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.disabled)) {
            return scheme.onSurface.withValues(alpha: 0.38);
          }
          return scheme.onSurface;
        }),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: ButtonStyle(
        minimumSize: const WidgetStatePropertyAll(Size(0, 32)),
        padding: const WidgetStatePropertyAll(
          EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        ),
        shape: WidgetStatePropertyAll(buttonShape),
        textStyle: WidgetStatePropertyAll(textTheme.labelLarge),
        foregroundColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.disabled)) {
            return scheme.onSurface.withValues(alpha: 0.38);
          }
          return accentText;
        }),
      ),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: ButtonStyle(
        minimumSize: const WidgetStatePropertyAll(Size(32, 32)),
        maximumSize: const WidgetStatePropertyAll(Size(40, 40)),
        padding: const WidgetStatePropertyAll(EdgeInsets.all(6)),
        iconSize: const WidgetStatePropertyAll(18),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.sm),
          ),
        ),
        foregroundColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.disabled)) {
            return scheme.onSurface.withValues(alpha: 0.38);
          }
          return scheme.onSurfaceVariant;
        }),
      ),
    ),
    inputDecorationTheme: InputDecorationThemeData(
      isDense: true,
      filled: true,
      fillColor: scheme.surfaceContainerHighest.withValues(alpha: 0.55),
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      hintStyle: textTheme.bodyMedium?.copyWith(
        color: scheme.onSurfaceVariant.withValues(alpha: 0.8),
      ),
      labelStyle:
          textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppRadius.sm),
        borderSide: BorderSide(color: hairline),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppRadius.sm),
        borderSide: BorderSide(color: hairline),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppRadius.sm),
        borderSide: BorderSide(color: scheme.primary, width: 1.4),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppRadius.sm),
        borderSide: BorderSide(color: scheme.error),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppRadius.sm),
        borderSide: BorderSide(color: scheme.error, width: 1.4),
      ),
    ),
    checkboxTheme: CheckboxThemeData(
      visualDensity: VisualDensity.compact,
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.xs),
      ),
      side: BorderSide(color: scheme.onSurfaceVariant.withValues(alpha: 0.6)),
      fillColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.selected)) return scheme.primary;
        return Colors.transparent;
      }),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: scheme.surfaceContainerHighest.withValues(alpha: 0.6),
      selectedColor: scheme.primary.withValues(alpha: 0.14),
      disabledColor: scheme.surfaceContainerHighest.withValues(alpha: 0.3),
      labelStyle: textTheme.labelMedium?.copyWith(
        color: scheme.onSurfaceVariant,
      ),
      secondaryLabelStyle: textTheme.labelMedium?.copyWith(
        color: accentText,
      ),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      side: BorderSide(color: hairline),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.sm),
      ),
    ),
    tabBarTheme: TabBarThemeData(
      labelColor: accentText,
      unselectedLabelColor: scheme.onSurfaceVariant,
      indicatorColor: scheme.primary,
      dividerColor: Colors.transparent,
      labelStyle: textTheme.labelLarge,
      unselectedLabelStyle: textTheme.bodyMedium,
      indicatorSize: TabBarIndicatorSize.label,
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: scheme.surface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.lg),
        side: BorderSide(color: hairline),
      ),
      titleTextStyle: textTheme.titleMedium?.copyWith(fontSize: 16),
      contentTextStyle: textTheme.bodyMedium,
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: scheme.surface,
      surfaceTintColor: Colors.transparent,
      elevation: 8,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.md),
        side: BorderSide(color: hairline),
      ),
      textStyle: textTheme.bodyMedium,
    ),
    tooltipTheme: TooltipThemeData(
      waitDuration: const Duration(milliseconds: 400),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: BoxDecoration(
        color: brightness == Brightness.dark
            ? const Color(0xFF2B2D33)
            : const Color(0xFF303237),
        borderRadius: BorderRadius.circular(AppRadius.xs + 2),
      ),
      textStyle: const TextStyle(
        color: Colors.white,
        fontSize: 12,
        height: 1.3,
      ),
    ),
    scrollbarTheme: ScrollbarThemeData(
      thickness: const WidgetStatePropertyAll(6),
      radius: const Radius.circular(3),
      crossAxisMargin: 2,
      thumbColor: WidgetStatePropertyAll(
        scheme.onSurface.withValues(alpha: 0.22),
      ),
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(
      color: scheme.primary,
      linearTrackColor: scheme.surfaceContainerHighest,
      linearMinHeight: 4,
      circularTrackColor: scheme.surfaceContainerHighest,
    ),
    listTileTheme: ListTileThemeData(
      iconColor: scheme.onSurfaceVariant,
      textColor: scheme.onSurface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.sm + 2),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 12),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: scheme.surface,
      surfaceTintColor: Colors.transparent,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.lg)),
      ),
    ),
    textSelectionTheme: TextSelectionThemeData(
      cursorColor: scheme.primary,
      selectionColor: scheme.primary.withValues(alpha: 0.24),
      selectionHandleColor: scheme.primary,
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.selected)) return scheme.onPrimary;
        return scheme.onSurfaceVariant;
      }),
      trackColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.selected)) return scheme.primary;
        return scheme.surfaceContainerHighest;
      }),
      trackOutlineColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.selected)) return scheme.primary;
        return hairline;
      }),
    ),
    radioTheme: RadioThemeData(
      fillColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.selected)) return scheme.primary;
        return scheme.onSurfaceVariant.withValues(alpha: 0.6);
      }),
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
    ),
    dropdownMenuTheme: DropdownMenuThemeData(
      menuStyle: MenuStyle(
        backgroundColor: WidgetStatePropertyAll(scheme.surface),
        surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
        elevation: const WidgetStatePropertyAll(8),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.md),
            side: BorderSide(color: hairline),
          ),
        ),
      ),
    ),
    menuTheme: MenuThemeData(
      style: MenuStyle(
        backgroundColor: WidgetStatePropertyAll(scheme.surface),
        surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
        elevation: const WidgetStatePropertyAll(8),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.md),
            side: BorderSide(color: hairline),
          ),
        ),
      ),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(
        minimumSize: const WidgetStatePropertyAll(
          Size(0, AppLayout.secondaryTabHeight),
        ),
        visualDensity: VisualDensity.compact,
        textStyle: WidgetStatePropertyAll(
          textTheme.labelLarge?.copyWith(fontSize: 12.5),
        ),
        side: WidgetStatePropertyAll(BorderSide(color: hairline)),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppRadius.sm)),
        ),
        backgroundColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return scheme.primary.withValues(
              alpha: brightness == Brightness.dark ? 0.24 : 0.12,
            );
          }
          return scheme.surfaceContainerHighest.withValues(
            alpha: brightness == Brightness.dark ? 0.24 : 0.35,
          );
        }),
        foregroundColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return accentText;
          return scheme.onSurfaceVariant;
        }),
      ),
    ),
    focusColor: scheme.primary.withValues(alpha: 0.12),
    hoverColor: scheme.onSurface.withValues(alpha: 0.04),
    highlightColor: scheme.primary.withValues(alpha: 0.08),
    disabledColor: scheme.onSurface.withValues(alpha: 0.38),
  );
}

/// 亚克力模式下的表面色：按用户设定的不透明度形成层层玻璃面板。
///
/// 面板比卡片略实，输入框更透；深色模式自动抬高不透明度，
/// 保证白色文字在亮色壁纸/浅色亚克力上仍然清晰。文字色不变。
ColorScheme _translucentScheme(
  ColorScheme scheme,
  Brightness brightness,
  double opacity,
) {
  final requested = opacity.clamp(0.15, 1.0).toDouble();
  final effective = brightness == Brightness.dark
      ? (0.55 + requested * 0.45).clamp(0.55, 1.0).toDouble()
      : requested;

  double up(double offset) => (effective + offset).clamp(0.05, 1.0).toDouble();
  double down(double offset) =>
      (effective - offset).clamp(0.05, 1.0).toDouble();

  Color glass(Color color, double alpha) => color.withValues(alpha: alpha);

  return scheme.copyWith(
    surface: glass(scheme.surface, up(0.08)),
    surfaceDim: glass(scheme.surfaceDim, up(0.08)),
    surfaceBright: glass(scheme.surfaceBright, up(0.08)),
    surfaceContainerLowest: glass(scheme.surfaceContainerLowest, down(0.02)),
    surfaceContainerLow: glass(scheme.surfaceContainerLow, effective),
    surfaceContainer: glass(scheme.surfaceContainer, down(0.02)),
    surfaceContainerHigh: glass(scheme.surfaceContainerHigh, down(0.06)),
    surfaceContainerHighest: glass(scheme.surfaceContainerHighest, down(0.10)),
  );
}

Color _onAccent(Color color) {
  return color.computeLuminance() > 0.55
      ? const Color(0xFF101114)
      : Colors.white;
}

/// 技术数值（路径、版本号、设备 ID）的等宽文本样式。
TextStyle monoStyle(BuildContext context, {double fontSize = 12}) {
  return TextStyle(
    fontFamily: AppPalette.monoFontFamily,
    fontSize: fontSize,
    height: 1.45,
    color: Theme.of(context).colorScheme.onSurface,
    fontFeatures: const [FontFeature.tabularFigures()],
  );
}
