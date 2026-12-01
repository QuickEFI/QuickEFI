import 'package:flutter_test/flutter_test.dart';
import 'package:quickefi/utils/config/advanced/advanced_config_document.dart';
import 'package:quickefi/utils/config/advanced/advanced_overrides.dart';
import 'package:quickefi/utils/config/config_model.dart';
import 'package:quickefi/utils/config/models/acpi/acpi_add_item.dart';
import 'package:quickefi/utils/config/models/kernel/kernel_kext.dart';

ConfigModel _kextModel() {
  final model = ConfigModel();
  model.kernel.kernelKexts = [
    KernelKext(name: 'Lilu', bundlePath: 'Lilu.kext', enabled: true),
    KernelKext(
      name: 'WhateverGreen',
      bundlePath: 'WhateverGreen.kext',
      enabled: true,
    ),
  ];
  return model;
}

void main() {
  test('高级覆盖在列表重排后仍写回同一个条目', () {
    final source = _kextModel();
    final path = <Object>['kernel', 'kernelKexts', 1, 'Enabled'];
    final anchors = AdvancedOverrideStore.captureAnchors(
      source.toJson(),
      path,
    );
    expect(anchors[2]?.field, 'BundlePath');
    expect(anchors[2]?.value, 'WhateverGreen.kext');

    final store = AdvancedOverrideStore();
    store.record(path: path, value: false, anchors: anchors);

    final rebuilt = ConfigModel();
    rebuilt.kernel.kernelKexts = [
      KernelKext(
        name: 'WhateverGreen',
        bundlePath: 'WhateverGreen.kext',
        enabled: true,
      ),
      KernelKext(name: 'Lilu', bundlePath: 'Lilu.kext', enabled: true),
    ];

    final merged = store.apply(rebuilt);
    expect(merged.kernel.kernelKexts.first.bundlePath, 'WhateverGreen.kext');
    expect(merged.kernel.kernelKexts.first.enabled, isFalse);
    expect(merged.kernel.kernelKexts.last.enabled, isTrue);
  });

  test('整表编辑（增删、排序）优先于简化流程重建的列表', () {
    final store = AdvancedOverrideStore();
    store.record(
      path: <Object>['acpi', 'acpiAddItems'],
      value: [
        AcpiAddItem(path: 'SSDT-ADVANCED.aml', enabled: true).toJson(),
      ],
    );

    final rebuilt = ConfigModel();
    rebuilt.acpi.acpiAddItems = [
      AcpiAddItem(path: 'SSDT-EC.aml', enabled: true),
    ];

    final merged = store.apply(rebuilt);
    expect(merged.acpi.acpiAddItems, hasLength(1));
    expect(merged.acpi.acpiAddItems.single.path, 'SSDT-ADVANCED.aml');
  });

  test('同一路径的覆盖会被新的值替换', () {
    final store = AdvancedOverrideStore();
    final path = <Object>['misc', 'MiscBoot', 'Timeout'];
    store.record(path: path, value: 3);
    store.record(path: path, value: 10);

    expect(store.length, 1);
    final merged = store.apply(ConfigModel());
    expect(merged.misc.miscBoot.timeout, 10);
  });

  test('按路径写回时只回调编辑过的字段', () {
    final source = _kextModel();
    final edits = <String>[];
    AdvancedConfigDocument(
      source: source,
      onPathEdited: (path, value, anchors, {structural = false}) {
        edits.add('${path.join('/')}=$value');
        expect(anchors.length, path.length);
      },
    )
      ..setValueNow(['kernel', 'kernelQuirks', 'PanicNoKextDump'], true)
      ..setValueNow(['kernel', 'kernelKexts', 1, 'Enabled'], false)
      ..dispose();

    expect(edits, [
      'kernel/kernelQuirks/PanicNoKextDump=true',
      'kernel/kernelKexts/1/Enabled=false',
    ]);
    expect(source.kernel.kernelQuirks.panicNoKextDump, isFalse);
  });
}
