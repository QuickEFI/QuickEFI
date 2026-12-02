import 'package:fluent_ui/fluent_ui.dart' as f;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:quickefi/pages/manual/manual_page.dart';
import 'package:quickefi/pages/settings/setting_page.dart';
import 'package:quickefi/utils/app_design.dart';
import 'package:quickefi/utils/config/config_model.dart';
import 'package:quickefi/utils/theme.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sp_util/sp_util.dart';

/// 关键页面在多档窗口宽度下渲染无溢出/异常。
void main() {
  Future<void> pumpApp(
    WidgetTester tester,
    Widget child, {
    required Size size,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      f.FluentApp(
        home: Theme(
          data: buildAppMaterialTheme(
            accent: const Color(0xFF2F6BFF),
            brightness: Brightness.light,
          ),
          child: child,
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(tester.takeException(), isNull);
  }

  testWidgets('设置页在 800/1400 宽度下无溢出', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await SpUtil.getInstance();
    for (final size in const [Size(800, 1000), Size(1400, 1000)]) {
      await pumpApp(
        tester,
        MultiProvider(
          providers: [
            ChangeNotifierProvider<AppTheme>(create: (_) => AppTheme()),
          ],
          child: const SettingPage(),
        ),
        size: size,
      );
    }
  });

  testWidgets('设置向导平台页在 800/1400 宽度下无溢出', (tester) async {
    for (final size in const [Size(800, 1000), Size(1400, 1000)]) {
      await pumpApp(
        tester,
        Scaffold(
          body: ManualPage(
            configModel: ConfigModel(),
            onNextStep: () {},
            onPreviousStep: () {},
          ),
        ),
        size: size,
      );
    }
  });
}
