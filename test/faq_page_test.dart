import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quickefi/pages/faq/faq_page.dart';
import 'package:quickefi/utils/app_design.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('FAQ 数据包含分类与教程链接', () async {
    final raw = await rootBundle.loadString('assets/data/faq.json');
    expect(raw, contains('"排错与修复"'));
    expect(raw, contains('"教程与延伸阅读"'));
    expect(raw, contains('apple.sqlsec.com'));
    expect(raw, contains('heipg.cn'));
    expect(raw, contains('daliansky.net'));
  });

  test('AGPL 许可证全文可读取', () async {
    final license = await rootBundle.loadString('assets/licenses/AGPL-3.0.txt');
    expect(license, contains('GNU AFFERO GENERAL PUBLIC LICENSE'));
    expect(license, contains('Version 3, 19 November 2007'));
    expect(license.length, greaterThan(10000));
  });

  testWidgets('常见问题按分类 Tab 展示', (tester) async {
    tester.view.physicalSize = const Size(1200, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppMaterialTheme(
          accent: Colors.blue,
          brightness: Brightness.light,
        ),
        home: const FaqPage(),
      ),
    );
    await tester.pump();
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 300));
    });
    await tester.pump(const Duration(milliseconds: 300));

    // Tab 标题带条目数。
    expect(find.textContaining('本软件使用'), findsOneWidget);
    expect(find.textContaining('排错与修复'), findsOneWidget);
    expect(find.textContaining('教程与延伸阅读'), findsOneWidget);
    // 分类标签铺满内容宽度，与搜索框、问答列表左对齐，不再居中留白。
    final firstChip = tester.getRect(
      find.textContaining('本软件使用').first,
    );
    expect(firstChip.left, lessThan(60));
    expect(tester.takeException(), isNull);
  });
}
