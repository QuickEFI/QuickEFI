import 'package:fluent_ui/fluent_ui.dart' as f;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:quickefi/pages/docs/docs_page.dart';
import 'package:quickefi/pages/history/history_page.dart';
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

  testWidgets('历史记录工具条铺满内容宽度，不再居中留白', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await SpUtil.getInstance();

    await pumpApp(
      tester,
      ChangeNotifierProvider<AppTheme>(
        create: (_) => AppTheme(),
        child: const Scaffold(body: HistoryPage(embedded: true)),
      ),
      size: const Size(1400, 900),
    );

    final importRect = tester.getRect(find.text('导入 EFI'));
    final searchRect = tester.getRect(find.text('搜索名称或文件名'));
    // 居中时工具条会从内容区右半侧开始（约 400px），左对齐后回到留白处。
    expect(importRect.left, lessThan(200));
    expect(importRect.left, lessThan(searchRect.left));
  });

  testWidgets('使用文档页作为内容区页面渲染，目录与正文同在内容网格内', (tester) async {
    await pumpApp(
      tester,
      const DocsPage(),
      size: const Size(1200, 900),
    );

    expect(find.text('指南总览'), findsWidgets);
    expect(find.text('在线版'), findsOneWidget);
    // 目录在左列，Markdown 正文在它的右侧，同一内容网格内。
    final toc = tester.getRect(find.text('指南总览').first);
    final content = tester.getRect(find.text('指南总览').last);
    expect(content.left, greaterThan(toc.right));
  });
}
