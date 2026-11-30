import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:quickefi/utils/usb/usb_mapping_models.dart';
import 'package:quickefi/utils/usb/usb_mapping_service.dart';

void main() {
  test('扫描本机 USB 端口', () async {
    final controllers = await UsbMappingService.scan();
    // 允许无 USB 设备的环境返回空列表。
    expect(controllers, isA<List<UsbControllerMapping>>());
  }, timeout: const Timeout(Duration(minutes: 2)));

  test('USB 设备端口签名可读取', () async {
    final signatures = await UsbMappingService.quickDeviceSignatures();
    expect(signatures, isA<Map<String, String>>());
  }, timeout: const Timeout(Duration(minutes: 1)));

  test('硬件报告备用扫描', () async {
    final controllers = await UsbMappingService.scanFromHardware();
    expect(controllers, isA<List<UsbControllerMapping>>());
  }, timeout: const Timeout(Duration(minutes: 2)));

  test('生成 USBToolBox 格式的 UTBMap.kext', () {
    final root = Directory.systemTemp.createTempSync('quickefi_usb_');
    final controller = UsbControllerMapping(
      name: 'USB xHCI',
      pciId: '0x7F6E8086',
      instanceId: 'PCI\\VEN_8086&DEV_7F6E',
      ports: [
        UsbPortMapping(
          number: 1,
          name: 'Type-A',
          type: UsbConnectorType.typeA,
        ),
        UsbPortMapping(
          number: 9,
          name: 'USB3 Type-A',
          type: UsbConnectorType.usb3TypeA,
        ),
        UsbPortMapping(
          number: 3,
          name: 'Internal',
          type: UsbConnectorType.internal,
          enabled: false,
        ),
      ],
    );

    final path = UsbMappingService.generateUtbMap(
      controllers: [controller],
      outputDirectory: root.path,
    );
    final plist = File(p.join(path, 'Contents', 'Info.plist'));
    expect(plist.existsSync(), isTrue);

    final text = plist.readAsStringSync();
    expect(text, contains('com.dhinakg.USBToolBox.map'));
    expect(text, contains('0x7F6E8086'));
    expect(text, contains('<key>port-count</key>'));
    expect(text, contains('<integer>0</integer>')); // USB2 Type-A
    expect(text, contains('<integer>3</integer>')); // USB3 Type-A

    root.deleteSync(recursive: true);
  });
}
