import 'package:flutter/material.dart';
import 'package:flutter_acrylic/flutter_acrylic.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quickefi/utils/app_design.dart';
import 'package:quickefi/utils/theme.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sp_util/sp_util.dart';

void main() {
  test('Windows 11 22H2+ 保持窗口材质常开，避免首次开启发灰', () {
    // DWM 系统背景只在窗口第一次合成时采样壁纸，运行时切回亚克力会变成
    // 纯灰；这条规则保证透明开关关闭时材质依然存在，再次开启立即有模糊。
    expect(
      AppTheme.resolveWindowMaterialEffect(enabled: false, alwaysOn: true),
      WindowEffect.acrylic,
    );
    expect(
      AppTheme.resolveWindowMaterialEffect(enabled: true, alwaysOn: true),
      WindowEffect.acrylic,
    );

    // 旧版 Windows / macOS 仍按开关下发，关闭时不留材质。
    expect(
      AppTheme.resolveWindowMaterialEffect(enabled: false, alwaysOn: false),
      WindowEffect.disabled,
    );
    expect(
      AppTheme.resolveWindowMaterialEffect(enabled: true, alwaysOn: false),
      WindowEffect.acrylic,
    );
  });

  test('窗口失焦时退出玻璃外观，避免亚克力纯色底发灰', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    await SpUtil.getInstance();

    final appTheme = AppTheme();
    appTheme.acrylicEnabled = true;
    appTheme.windowActive = true;
    expect(appTheme.glassActive, isTrue);

    // 失焦后 DWM 只给纯色底，此时必须回到不透明外观。
    appTheme.windowActive = false;
    expect(appTheme.glassActive, isFalse);

    // 开关关闭时无论焦点状态都不做玻璃外观。
    appTheme.acrylicEnabled = false;
    appTheme.windowActive = true;
    expect(appTheme.glassActive, isFalse);
  });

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
        expect(scheme.surfaceContainerLow.a, lessThanOrEqualTo(0.40));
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

  test('不透明度滑杆最低到 15%，深色模式自动抬高', () {
    final light = buildAppMaterialTheme(
      accent: Colors.blue,
      brightness: Brightness.light,
      glass: true,
      glassOpacity: 0.15,
    );
    expect(light.colorScheme.surfaceContainerLow.a, closeTo(0.15, 0.001));
    expect(light.colorScheme.surface.a, closeTo(0.23, 0.001));

    // 低于下限时按 15% 处理。
    final clamped = buildAppMaterialTheme(
      accent: Colors.blue,
      brightness: Brightness.light,
      glass: true,
      glassOpacity: 0.02,
    );
    expect(clamped.colorScheme.surfaceContainerLow.a, closeTo(0.15, 0.001));

    // 深色自动抬高到 55% 以上，保留文字对比度。
    final dark = buildAppMaterialTheme(
      accent: Colors.blue,
      brightness: Brightness.dark,
      glass: true,
      glassOpacity: 0.15,
    );
    expect(dark.colorScheme.surfaceContainerLow.a, greaterThan(0.55));
  });

  test('界面不透明度持久化并夹紧在 15–100', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    await SpUtil.getInstance();

    final appTheme = AppTheme();
    expect(appTheme.glassOpacity, closeTo(0.35, 0.001));

    appTheme.glassOpacity = 0.15;
    expect(appTheme.glassOpacity, closeTo(0.15, 0.001));

    appTheme.glassOpacity = 0.02;
    expect(appTheme.glassOpacity, closeTo(0.15, 0.001));

    appTheme.glassOpacity = 2;
    expect(appTheme.glassOpacity, closeTo(1.0, 0.001));
  });

  test('背景图片路径默认为空并可持久化', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    await SpUtil.getInstance();

    final appTheme = AppTheme();
    expect(appTheme.backgroundImagePath, isEmpty);

    const path = r'C:\wallpapers\quickefi.png';
    appTheme.backgroundImagePath = path;
    expect(appTheme.backgroundImagePath, path);

    appTheme.backgroundImagePath = '';
    expect(appTheme.backgroundImagePath, isEmpty);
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
