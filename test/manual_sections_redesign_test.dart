import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rapidefi/pages/manual/widgets/connectivity/sound_widget.dart';
import 'package:rapidefi/pages/manual/widgets/graphics/igpu.dart';
import 'package:rapidefi/utils/app_design.dart';

void main() {
  testWidgets('核显页为单下拉且已移除 OCLP 按钮', (tester) async {
    tester.view.physicalSize = const Size(1100, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppMaterialTheme(
          accent: Colors.blue,
          brightness: Brightness.light,
        ),
        home: Scaffold(
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: IgpuWidget(
              igpuModels: const [],
              platformCode: 'test',
              igPlatformId: '',
              preferExternalConnectors: true,
              onChanged: (_) {},
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('核显方案'), findsOneWidget);
    expect(find.text('高级属性'), findsOneWidget);
    expect(find.text('获取修改版 OCLP'), findsNothing);
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('高级属性'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.byType(Dialog), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('声卡驱动为单选下拉，不再显示长标题', (tester) async {
    tester.view.physicalSize = const Size(1100, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppMaterialTheme(
          accent: Colors.blue,
          brightness: Brightness.light,
        ),
        home: Scaffold(
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: SoundWidget(
              onChanged: (_, __, ___) {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('声卡驱动'), findsOneWidget);
    expect(find.textContaining('默认使用AppleALC驱动'), findsNothing);
    expect(find.byType(DropdownButtonFormField<String>), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
