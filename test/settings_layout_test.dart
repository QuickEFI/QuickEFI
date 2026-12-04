import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:quickefi/pages/settings/setting_page.dart';
import 'package:quickefi/pages/settings/theme_widget.dart';
import 'package:quickefi/pages/shared/widgets/app_card.dart';
import 'package:quickefi/utils/app_design.dart';
import 'package:quickefi/utils/i18n.dart';
import 'package:quickefi/utils/theme.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sp_util/sp_util.dart';

Future<void> _pumpSettings(
  WidgetTester tester, {
  Size size = const Size(1400, 1900),
}) async {
  SharedPreferences.setMockInitialValues({});
  await SpUtil.getInstance();
  // 测试固定中文，避免跟随开发机/CI 的系统语言。
  L10n.setLanguage(AppLanguage.zh, persist: false);

  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  await tester.pumpWidget(
    MaterialApp(
      theme: buildAppMaterialTheme(
        accent: Colors.blue,
        brightness: Brightness.light,
        glass: true,
      ),
      home: MultiProvider(
        providers: [
          ChangeNotifierProvider<AppTheme>(create: (_) => AppTheme()),
        ],
        child: const SettingPage(),
      ),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
}

void main() {
  testWidgets('外观四项合并为一个面板，色板与字体列表内联展开', (tester) async {
    await _pumpSettings(tester);

    expect(tester.takeException(), isNull);
    // 外观、输出、系统三个分组面板（资源源是卡片网格）。
    expect(find.byType(AppSection), findsNWidgets(3));
    // 主题色板与字体选项不再收进弹窗，而是行内直接展示。
    expect(find.byType(ThemeWidget), findsOneWidget);
    // 字体下拉当前值。
    expect(find.text('Maple Mono SC NF'), findsOneWidget);
  });

  testWidgets('资源 URL 宽屏两列、窄屏单列', (tester) async {
    await _pumpSettings(tester);

    final wideThemeUrl = tester.getRect(
      find.widgetWithText(AppCard, '主题列表 URL'),
    );
    final wideImageUrl = tester.getRect(
      find.widgetWithText(AppCard, 'macOS 镜像索引 URL'),
    );
    expect(wideThemeUrl.top, closeTo(wideImageUrl.top, 1));
    expect(wideImageUrl.left, greaterThan(wideThemeUrl.right));

    await _pumpSettings(tester, size: const Size(700, 1900));

    final narrowThemeUrl = tester.getRect(
      find.widgetWithText(AppCard, '主题列表 URL'),
    );
    final narrowImageUrl = tester.getRect(
      find.widgetWithText(AppCard, 'macOS 镜像索引 URL'),
    );
    expect(narrowImageUrl.top, greaterThan(narrowThemeUrl.bottom));
  });

  testWidgets('系统分组把两个不支持功能选项合并为一个开关', (tester) async {
    await _pumpSettings(tester);

    expect(tester.takeException(), isNull);
    expect(find.text('显示当前不支持的功能'), findsOneWidget);
    expect(find.text('非 macOS 隐藏 OCLP 页面'), findsNothing);
    expect(find.text('允许不支持核显的显示接口定制'), findsNothing);
  });
}
