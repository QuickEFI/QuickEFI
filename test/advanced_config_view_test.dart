import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oktoast/oktoast.dart';
import 'package:quickefi/pages/manual/advanced/advanced_config_view.dart';
import 'package:quickefi/utils/app_design.dart';
import 'package:quickefi/utils/config/advanced/advanced_config_document.dart';
import 'package:quickefi/utils/config/config_model.dart';
import 'package:quickefi/utils/config/models/acpi/acpi_add_item.dart';
import 'package:quickefi/utils/config/models/kernel/kernel_kext.dart';
import 'package:quickefi/utils/config/models/platform_info/pi_generic.dart';

void main() {
  testWidgets('高级配置视图可切换分区并在空列表中添加条目', (tester) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final model = ConfigModel();
    model.acpi.acpiAddItems = [
      AcpiAddItem(path: 'SSDT-EC.aml', enabled: true),
      AcpiAddItem(path: 'SSDT-PLUG.aml', enabled: true),
    ];
    model.kernel.kernelKexts = [
      KernelKext(name: 'Lilu', bundlePath: 'Lilu.kext', enabled: true),
    ];

    final applied = <ConfigModel>[];
    final document = AdvancedConfigDocument(
      source: model,
      onApply: (model, {notify = false}) => applied.add(model),
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppMaterialTheme(
          accent: Colors.blue,
          brightness: Brightness.light,
        ),
        home: Scaffold(
          body: AdvancedConfigView(document: document),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // 空列表必须提供“添加第一项”，而不是普通文本输入框。
    await tester.tap(find.text('重命名补丁').first);
    await tester.pumpAndSettle();
    expect(find.text('添加第一项'), findsOneWidget);
    await tester.tap(find.text('添加第一项'));
    await tester.pumpAndSettle();
    expect(applied.last.acpi.acpiPatchItems, hasLength(1));
    expect(find.text('添加第一项'), findsNothing);

    for (final label in ['引导器', '设备属性', '内核', '杂项', 'NVRAM', '平台信息', 'UEFI']) {
      await tester.tap(find.text(label).first);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: '切换到 $label 时不应布局异常');
    }

    document.dispose();
  });

  testWidgets('ACPI 快速添加与字段说明可见', (tester) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final document = AdvancedConfigDocument(
      source: ConfigModel(),
      onApply: (model, {notify = false}) {},
    );
    addTearDown(document.dispose);

    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppMaterialTheme(
          accent: Colors.blue,
          brightness: Brightness.light,
        ),
        home: Scaffold(body: AdvancedConfigView(document: document)),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('快速添加'), findsWidgets);
    await tester.tap(find.text('快速添加').first);
    await tester.pumpAndSettle();
    expect(find.text('SSDT-EC-USBX-DESKTOP'), findsOneWidget);
    await tester.tap(find.text('SSDT-EC-USBX-DESKTOP'));
    await tester.pumpAndSettle();
    final addItems = document.valueAt(['acpi', 'acpiAddItems']);
    expect(addItems, isA<List>());
    expect((addItems as List).length, 1);
    expect((addItems.first as Map)['Path'], 'SSDT-EC-USBX-DESKTOP.aml');

    await tester.tap(find.text('平台信息').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('机型信息').first);
    await tester.pumpAndSettle();
    expect(find.textContaining('SMBIOS 机型标识'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('高级配置在窄窗口下可切换分区', (tester) async {
    tester.view.physicalSize = const Size(900, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final document = AdvancedConfigDocument(
      source: ConfigModel(),
      onApply: (model, {notify = false}) {},
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppMaterialTheme(
          accent: Colors.blue,
          brightness: Brightness.dark,
        ),
        home: Scaffold(
          body: AdvancedConfigView(document: document),
        ),
      ),
    );
    await tester.pumpAndSettle();

    for (final label in ['引导器', '内核', 'NVRAM', 'UEFI', 'ACPI']) {
      await tester.tap(find.text(label).first);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: '窄窗口切换到 $label 时不应布局异常');
    }

    document.dispose();
  });

  testWidgets('分区导航是顶部 Tab：不再占用左侧栏，内容区从左侧留白起始', (tester) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final document = AdvancedConfigDocument(
      source: ConfigModel(),
      onApply: (model, {notify = false}) {},
    );
    addTearDown(document.dispose);

    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppMaterialTheme(
          accent: Colors.blue,
          brightness: Brightness.light,
        ),
        home: Scaffold(body: AdvancedConfigView(document: document)),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(TabBar), findsOneWidget);
    expect(find.text('平台信息'), findsOneWidget);

    // 分区 Tab 在页面上方，而不是紧贴左边缘的竖向侧栏。
    final tabRect = tester.getRect(find.text('平台信息'));
    final aclTabRect = tester.getRect(find.text('ACPI').first);
    expect(tabRect.top, closeTo(aclTabRect.top, 1), reason: '所有分区应在同一行');
    expect(tabRect.left, greaterThan(aclTabRect.right));

    // 与设置向导一致：内容最大宽度 960 并居中。
    final contentBox = tester.getRect(find.byType(TabBar));
    expect(contentBox.width, lessThanOrEqualTo(960));
    expect(contentBox.left, greaterThan(100));
  });

  group('SMBIOS 五码', () {
    Future<(AdvancedConfigDocument, List<ConfigModel>)> pumpPlatform(
      WidgetTester tester, {
      required Size size,
      PlatformInfoGeneric? generic,
    }) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final model = ConfigModel();
      if (generic != null) model.platformInfo.generic = generic;
      final applied = <ConfigModel>[];
      final document = AdvancedConfigDocument(
        source: model,
        onApply: (next, {notify = false}) => applied.add(next),
      );
      addTearDown(document.dispose);

      await tester.pumpWidget(
        OKToast(
          child: MaterialApp(
            theme: buildAppMaterialTheme(
              accent: Colors.blue,
              brightness: Brightness.light,
            ),
            home: Scaffold(body: AdvancedConfigView(document: document)),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('平台信息').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('平台信息').first);
      await tester.pumpAndSettle();
      return (document, applied);
    }

    testWidgets('机型选择与一键生成是图标按钮，五码在普通行中编辑', (tester) async {
      await pumpPlatform(
        tester,
        size: const Size(1400, 900),
        generic: PlatformInfoGeneric(systemProductName: 'iMac20,1'),
      );

      expect(find.text('SMBIOS 机型'), findsOneWidget);
      expect(find.byTooltip('一键生成五码'), findsOneWidget);
      await tester.tap(find.text('机型信息').first);
      await tester.pumpAndSettle();
      expect(find.text('随机五码'), findsNothing);
      expect(find.text('读取当前机器 MAC'), findsNothing);
      expect(find.byTooltip('使用本机 MAC'), findsOneWidget);

      for (final label in ['机型', '序列号', '主板序列号', '系统 UUID', 'ROM']) {
        expect(find.text(label), findsWidgets, reason: '应显示 $label 的普通编辑行');
      }
      expect(tester.takeException(), isNull);
    });

    testWidgets('ROM 为字节列表时五码行仍顺序排布，不中断整组布局', (tester) async {
      // 生成五码后 ROM 是字节列表，走 _listField；标签块曾因无界宽度
      // 触发 RenderFlex 断言，导致整组行叠在同一位置。
      await pumpPlatform(
        tester,
        size: const Size(1400, 900),
        generic: PlatformInfoGeneric(
          systemProductName: 'iMac20,1',
          systemSerialNumber: 'C02XXXXXXXXX',
          mlb: 'C02223802GUPHC1JC',
          systemUUID: '5E0E6A2B-1111-4222-8333-0123456789AB',
          rom: Uint8List.fromList([0x11, 0x22, 0x33, 0x44, 0x55, 0x66]),
        ),
      );
      await tester.tap(find.text('机型信息').first);
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      final tops = [
        tester.getTopLeft(find.text('建议特性')).dy,
        tester.getTopLeft(find.text('主板序列号')).dy,
        tester.getTopLeft(find.text('最高 BIOS 版本')).dy,
        tester.getTopLeft(find.text('ROM')).dy,
      ];
      for (var i = 1; i < tops.length; i++) {
        expect(
          tops[i],
          greaterThan(tops[i - 1] + 20),
          reason: '机型信息各行应按顺序向下排布',
        );
      }
    });

    testWidgets('Generic 为空时打开平台信息会自动创建', (tester) async {
      final (document, _) = await pumpPlatform(
        tester,
        size: const Size(1400, 900),
      );

      expect(document.valueAt(['platformInfo', 'Generic']), isA<Map>());
      expect(find.text('SMBIOS 机型'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('窄窗口下 ROM 字节列表行不溢出', (tester) async {
      await pumpPlatform(
        tester,
        size: const Size(520, 900),
        generic: PlatformInfoGeneric(
          systemProductName: 'iMac20,1',
          rom: Uint8List.fromList([0x11, 0x22, 0x33, 0x44, 0x55, 0x66]),
        ),
      );
      await tester.tap(find.text('机型信息').first);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });

    testWidgets('窄窗口下机型行与五码编辑不溢出', (tester) async {
      await pumpPlatform(
        tester,
        size: const Size(520, 900),
        generic: PlatformInfoGeneric(
          systemProductName: 'iMac20,1',
          systemSerialNumber: 'C02XXXXXXXXX',
          mlb: 'C02XXXXXXXXXXXXXX',
          systemUUID: '5E0E6A2B-1111-4222-8333-0123456789AB',
        ),
      );
      expect(tester.takeException(), isNull);
      expect(find.text('SMBIOS 机型'), findsOneWidget);
      expect(find.byTooltip('一键生成五码'), findsOneWidget);
    });
  });
}
