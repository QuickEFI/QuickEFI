import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rapidefi/pages/manual/advanced/advanced_config_view.dart';
import 'package:rapidefi/utils/app_design.dart';
import 'package:rapidefi/utils/config/advanced/advanced_config_document.dart';
import 'package:rapidefi/utils/config/config_model.dart';
import 'package:rapidefi/utils/config/models/acpi/acpi_add_item.dart';
import 'package:rapidefi/utils/config/models/kernel/kernel_kext.dart';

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

    for (final label in ['Booter', '设备属性', '内核', '杂项', 'NVRAM', '平台信息', 'UEFI']) {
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

    for (final label in ['Booter', '内核', 'NVRAM', 'UEFI', 'ACPI']) {
      await tester.tap(find.text(label).first);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: '窄窗口切换到 $label 时不应布局异常');
    }

    document.dispose();
  });
}
