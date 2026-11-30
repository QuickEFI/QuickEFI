import 'package:flutter/material.dart';
import 'package:quickefi/utils/app_design.dart';
import 'package:quickefi/utils/hardware/analysis/hardware_analysis_models.dart';

export 'package:quickefi/utils/hardware/analysis/hardware_analysis_models.dart';

class HardwareThemeColors {
  const HardwareThemeColors({
    required this.cardColor,
    required this.borderColor,
    required this.textColor,
    required this.noteColor,
    required this.buttonColor,
    required this.highlightColor,
    required this.progressTrack,
  });

  final Color cardColor;
  final Color borderColor;
  final Color textColor;
  final Color noteColor;
  final Color buttonColor;
  final Color highlightColor;
  final Color progressTrack;
}

HardwareThemeColors hardwareThemeColors(BuildContext context) {
  final theme = Theme.of(context);
  final scheme = theme.colorScheme;
  final dark = theme.brightness == Brightness.dark;
  return HardwareThemeColors(
    cardColor: scheme.surfaceContainerLow,
    borderColor: scheme.outlineVariant.withValues(alpha: dark ? 0.55 : 0.8),
    textColor: scheme.onSurface,
    noteColor: scheme.onSurfaceVariant,
    buttonColor: scheme.surfaceContainerHighest.withValues(alpha: 0.6),
    highlightColor: scheme.primary,
    progressTrack: scheme.surfaceContainerHighest,
  );
}

extension CompatibilityNoteColor on CompatibilityNote {
  Color get color {
    return switch (level) {
      CompatibilityLevel.supported => const Color(0xFF4CAF50),
      CompatibilityLevel.limited => const Color(0xFFFFB627),
      CompatibilityLevel.unsupported => const Color(0xFFD94B4B),
    };
  }

  /// 按当前主题返回对比度更合适的语义色。
  Color colorFor(BuildContext context) {
    final palette = AppPalette.of(context);
    return switch (level) {
      CompatibilityLevel.supported => palette.success,
      CompatibilityLevel.limited => palette.warning,
      CompatibilityLevel.unsupported => palette.danger,
    };
  }
}
