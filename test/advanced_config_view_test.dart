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

  group('SMBIOS 五码操作', () {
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
      // 极窄窗口下 Tab 可横向滚动，先滚到可见再点击。
      await tester.ensureVisible(find.text('平台信息').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('平台信息').first);
      await tester.pumpAndSettle();
      return (document, applied);
    }

    testWidgets('随机五码与读取当前机器 MAC 是醒目的按钮，其它分区不出现', (tester) async {
      await pumpPlatform(
        tester,
        size: const Size(1400, 900),
        generic: PlatformInfoGeneric(systemProductName: 'iMac20,1'),
      );

      final randomButton = find.widgetWithText(FilledButton, '随机五码');
      final macButton = find.widgetWithText(FilledButton, '读取当前机器 MAC');
      expect(randomButton, findsOneWidget);
      expect(macButton, findsOneWidget);

      // 按钮足够大：高度不小于 40，而不是原来的 16px 小图标。
      expect(tester.getSize(randomButton).height, greaterThanOrEqualTo(40));
      expect(tester.getSize(macButton).height, greaterThanOrEqualTo(40));

      // 切换到「机型信息」分组按钮依然可见（原来只在该分组的表头里）。
      await tester.tap(find.text('机型信息').first);
      await tester.pumpAndSettle();
      expect(randomButton, findsOneWidget);
      expect(macButton, findsOneWidget);

      await tester.tap(find.text('UEFI').first);
      await tester.pumpAndSettle();
      expect(randomButton, findsNothing);
      expect(macButton, findsNothing);
    });

    testWidgets('点击随机五码会写入机型、序列号、MLB、UUID 与 ROM', (tester) async {
      final (document, applied) = await pumpPlatform(
        tester,
        size: const Size(1400, 900),
        generic: PlatformInfoGeneric(),
      );

      await tester.tap(find.widgetWithText(FilledButton, '随机五码'));
      await tester.pump();
      document.flush();
      await tester.pump(const Duration(seconds: 3));

      final generic = applied.last.platformInfo.generic!;
      expect(generic.systemProductName, isNotEmpty);
      expect(generic.systemSerialNumber, hasLength(12));
      expect(generic.mlb, hasLength(17));
      expect(generic.systemUUID, hasLength(36));
      expect(generic.rom, isNotNull);
      expect(generic.rom!, hasLength(6));

      // 卡片摘要同步显示新生成的机型。
      expect(find.text(generic.systemSerialNumber), findsOneWidget);
    });

    testWidgets('Generic 为空时随机五码也能写入', (tester) async {
      final (document, applied) = await pumpPlatform(
        tester,
        size: const Size(1400, 900),
      );
      expect(document.valueAt(['platformInfo', 'Generic']), isNull);

      await tester.tap(find.widgetWithText(FilledButton, '随机五码'));
      await tester.pump();
      document.flush();
      await tester.pump(const Duration(seconds: 3));

      expect(document.valueAt(['platformInfo', 'Generic']), isA<Map>());
      expect(applied.last.platformInfo.generic?.systemSerialNumber, hasLength(12));
    });

    testWidgets('窄窗口下两个按钮换行排列且不溢出', (tester) async {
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
      expect(find.widgetWithText(FilledButton, '随机五码'), findsOneWidget);
      expect(find.widgetWithText(FilledButton, '读取当前机器 MAC'), findsOneWidget);
    });
  });
}
