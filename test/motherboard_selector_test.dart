import 'package:fluent_ui/fluent_ui.dart' as f;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quickefi/pages/manual/widgets/platform/motherboard_selector.dart';

void main() {
  testWidgets('预设页按厂商过滤平台并可选择', (tester) async {
    tester.view.physicalSize = const Size(1300, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      f.FluentApp(
        home: Scaffold(
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: const MotherboardSelectorWidget(),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 400));
    });
    await tester.pump(const Duration(milliseconds: 300));

    // 四个下拉都在
    expect(find.text('CPU 厂商'), findsOneWidget);
    expect(find.text('平台代数'), findsOneWidget);
    expect(find.text('品牌'), findsOneWidget);
    expect(find.text('主板型号'), findsOneWidget);

    // 选 AMD 后，平台下拉里只剩 AMD 平台
    await tester.tap(find.byType(DropdownButton<String>).at(0));
    await tester.pumpAndSettle();
    await tester.tap(find.text('AMD').last);
    await tester.pumpAndSettle();

    await tester.tap(find.byType(DropdownButton<String>).at(1));
    await tester.pumpAndSettle();
    expect(find.textContaining('AMD Zen'), findsWidgets);
    expect(find.textContaining('Intel 8th Gen'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
