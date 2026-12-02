import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quickefi/utils/app_design.dart';

void main() {
  test('亚克力主题下表面色半透明，文字与边框保持不透明', () {
    for (final brightness in Brightness.values) {
      final theme = buildAppMaterialTheme(
        accent: Colors.blue,
        brightness: brightness,
        glass: true,
      );
      final scheme = theme.colorScheme;

      expect(scheme.surface.a, lessThan(1));
      expect(scheme.surfaceContainerLowest.a, lessThan(1));
      expect(scheme.surfaceContainerLow.a, lessThan(1));
      expect(scheme.surfaceContainerHighest.a, lessThan(1));

      // 浅色要足够透，深色要足够实，避免重蹈“看不清/看不出透明”的问题。
      if (brightness == Brightness.light) {
        expect(scheme.surfaceContainerLow.a, lessThanOrEqualTo(0.45));
      } else {
        expect(scheme.surfaceContainerLow.a, greaterThanOrEqualTo(0.7));
      }

      // 卡片、对话框都跟着 surface 一起变透明，避免出现白色不透明块。
      expect(theme.cardTheme.color?.a, lessThan(1));
      expect(theme.dialogTheme.backgroundColor?.a, lessThan(1));

      // 文字与文字描边不能变透明，否则毛玻璃上会难以阅读。
      expect(scheme.onSurface.a, 1);
      expect(scheme.onSurfaceVariant.a, 1);
    }
  });

  test('关闭亚克力时保持不透明表面', () {
    final theme = buildAppMaterialTheme(
      accent: Colors.blue,
      brightness: Brightness.light,
    );

    expect(theme.colorScheme.surface.a, 1);
    expect(theme.cardTheme.color?.a, 1);
  });
}
