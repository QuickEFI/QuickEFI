import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:quickefi/utils/usb/usb_mapping_models.dart';
import 'package:quickefi/utils/usb/usb_mapping_store.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sp_util/sp_util.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory temp;

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await SpUtil.getInstance();
    temp = Directory.systemTemp.createTempSync('quickefi_usb_store_');
    UsbMappingStore.debugDirectoryOverride = temp.path;
  });

  tearDown(() {
    UsbMappingStore.debugDirectoryOverride = null;
    if (temp.existsSync()) temp.deleteSync(recursive: true);
  });

  test('端口勾选与类型保存到应用数据区并可恢复', () {
    final controllers = <UsbControllerMapping>[
      UsbControllerMapping(
        name: 'XHCI Controller',
        pciId: '0x8086',
        instanceId: r'PCI\VEN_8086',
        ports: <UsbPortMapping>[
          UsbPortMapping(number: 1, name: 'Keyboard', enabled: true),
          UsbPortMapping(
            number: 2,
            name: '',
            enabled: false,
            connected: false,
            type: UsbConnectorType.internal,
          ),
        ],
      ),
    ];

    UsbMappingStore.saveApplied(
      UsbMappingStore.kextPath,
      controllers: controllers,
    );

    final restored = UsbMappingStore.loadControllers();
    expect(restored, hasLength(1));
    expect(restored.first.pciId, '0x8086');
    expect(restored.first.ports[0].enabled, isTrue);
    expect(restored.first.ports[0].type, UsbConnectorType.typeA);
    expect(restored.first.ports[1].enabled, isFalse);
    expect(restored.first.ports[1].type, UsbConnectorType.internal);
    expect(UsbMappingStore.loadSelected(), isTrue);
    expect(File(UsbMappingStore.recordPath).existsSync(), isTrue);
  });

  test('生成的 kext 会复制到应用数据区', () {
    final source = Directory(p.join(temp.path, 'picked', 'UTBMap.kext'));
    Directory(p.join(source.path, 'Contents')).createSync(recursive: true);
    File(
      p.join(source.path, 'Contents', 'Info.plist'),
    ).writeAsStringSync('<plist/>');

    final stored = UsbMappingStore.persistKext(source.path);

    expect(stored, UsbMappingStore.kextPath);
    final info = File(p.join(stored, 'Contents', 'Info.plist'));
    expect(info.existsSync(), isTrue);
    expect(info.readAsStringSync(), '<plist/>');
  });

  test('清除后不再恢复', () {
    UsbMappingStore.saveApplied(
      UsbMappingStore.kextPath,
      controllers: <UsbControllerMapping>[
        UsbControllerMapping(name: 'X', pciId: '1', instanceId: '1'),
      ],
    );

    UsbMappingStore.clear();

    expect(UsbMappingStore.loadControllers(), isEmpty);
    expect(UsbMappingStore.loadSelected(), isFalse);
    expect(UsbMappingStore.loadUtbMapPath(), isNull);
  });
}
