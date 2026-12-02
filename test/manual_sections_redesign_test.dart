import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quickefi/pages/manual/widgets/connectivity/nic_widget.dart';
import 'package:quickefi/pages/manual/widgets/connectivity/sound_widget.dart';
import 'package:quickefi/pages/manual/widgets/graphics/igpu.dart';
import 'package:quickefi/pages/manual/widgets/options/kernel_widget.dart';
import 'package:quickefi/utils/app_design.dart';
import 'package:quickefi/utils/config/models/kernel/kernel.dart';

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
    // 高级属性已内嵌，不再是弹窗；接口定制与 EDID 已移到独立页面。
    expect(find.byType(Dialog), findsNothing);
    expect(find.text('接口定制'), findsNothing);
    expect(find.text('显示器 EDID'), findsNothing);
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
    expect(
      find.byWidgetPredicate((widget) => widget is DropdownButton),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('有线网卡与内核选项展示详细说明', (tester) async {
    tester.view.physicalSize = const Size(1100, 1400);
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
            child: Column(
              children: [
                const NicWidget(),
                const SizedBox(height: 24),
                KernelWidget(
                  kernel: Kernel(),
                  onChanged: (_) {},
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // 网卡行不再只显示“千兆有线网卡驱动”，而是带出支持型号。
    expect(find.textContaining('支持AR8131'), findsOneWidget);
    expect(find.textContaining('82578LM'), findsWidgets);

    // 内核 Quirks 逐项带中文说明，而不是只有选项名。
    expect(find.textContaining('MSR 0xE2'), findsWidgets);
    expect(find.textContaining('IOMapper'), findsWidgets);
    expect(find.textContaining('15 个 USB 端口限制'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
