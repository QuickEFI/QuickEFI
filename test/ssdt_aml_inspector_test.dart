import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:quickefi/utils/config/models/acpi/acpi_add_item.dart';
import 'package:quickefi/utils/hardware/ssdt/ssdt_aml_inspector.dart';
import 'package:quickefi/utils/hardware/ssdt/ssdt_catalog_metadata.dart';
import 'package:quickefi/utils/hardware/ssdt/ssdt_selection.dart';

Uint8List _aml(String oemTableId, String body) {
  final bodyBytes = Uint8List.fromList(body.codeUnits);
  final total = 36 + bodyBytes.length;
  final data = Uint8List(total);
  void writeAscii(int offset, String value, int length) {
    final bytes = latin1.encode(value);
    for (var i = 0; i < length; i++) {
      data[offset + i] = i < bytes.length && bytes[i] < 0x80 ? bytes[i] : 0x20;
    }
  }

  writeAscii(0, 'SSDT', 4);
  final view = ByteData.sublistView(data);
  view.setUint32(4, total, Endian.little);
  data[8] = 2;
  data[9] = 0;
  writeAscii(10, 'RAPID', 6);
  writeAscii(16, oemTableId, 8);
  view.setUint32(24, 1, Endian.little);
  writeAscii(28, 'INTL', 4);
  view.setUint32(32, 1, Endian.little);
  data.setRange(36, total, bodyBytes);
  return data;
}

void main() {
  group('SsdtAmlInspector', () {
    test('识别 PNLF 背光表', () {
      final inspection = SsdtAmlInspector.inspectBytes(
        _aml('PnlfTabl', 'Device (PNLF) { Name (_HID, "APP0002") }'),
      );

      expect(inspection.typeLabel, contains('PNLF'));
      expect(inspection.featureKeys, contains('pnlf'));
      expect(inspection.category, SsdtCategory.display);
    });

    test('识别 EC 与 USBX 组合表', () {
      final inspection = SsdtAmlInspector.inspectBytes(
        _aml('EcUsbx', 'Device (EC) { Name (_HID, "ACID0001") } USBX'),
      );

      expect(inspection.typeLabel, contains('EC'));
      expect(inspection.featureKeys, containsAll(['ec', 'usbx']));
    });

    test('识别 GPRW 睡眠补丁', () {
      final inspection = SsdtAmlInspector.inspectBytes(
        _aml(
            'GprwTabl', 'Method (GPRW, 2) { Return (Package () { 0x6D, 0 }) }'),
      );

      expect(inspection.featureKeys, contains('gprw'));
      expect(inspection.category, SsdtCategory.power);
    });

    test('根据 OEM Table ID 识别 CPU 电源管理表', () {
      final inspection = SsdtAmlInspector.inspectBytes(
        _aml('CpuSsdt', 'Processor (CPU0, 0x01, 0x00000410, 0x06) {}'),
      );

      expect(inspection.typeLabel, contains('CPU'));
      expect(inspection.featureKeys, containsAll(['cpu', 'plug']));
    });

    test('提取表与已选基础项冲突检测', () {
      final inspection = SsdtAmlInspector.inspectBytes(
        _aml('EcTable', 'Device (EC) { Name (_HID, "ACID0001") }'),
      );

      final conflicts = conflictingBaseNames(
        baseNames: const [
          'SSDT-EC-USBX-DESKTOP',
          'SSDT-PLUG',
          'SSDT-PNLF',
        ],
        inspection: inspection,
      );

      expect(conflicts, {'SSDT-EC-USBX-DESKTOP'});
    });

    test('名称特征可识别组合表', () {
      expect(
        SsdtCatalogMetadata.featureKeysOf('SSDT-EC-USBX-DESKTOP'),
        containsAll(['ec', 'usbx']),
      );
      expect(
        SsdtCatalogMetadata.featureKeysOf('SSDT-PLUG-ALT.aml'),
        contains('plug'),
      );
    });
  });

  group('SsdtCatalogMetadata', () {
    test('合并目录、自动项与预置并去重', () {
      final entries = SsdtCatalogMetadata.build(
        catalogItems: const [
          SsdtItem(
            name: 'SSDT-PLUG',
            remark: 'CPU 电源管理',
            group: SsdtItemGroup.basic,
          ),
        ],
        autoItems: [
          AcpiAddItem(path: 'SSDT-RMNE.aml', enabled: true),
        ],
        assetNames: const [
          'SSDT-PLUG.aml',
          'SSDT-PNLF.aml',
          'SSDT-RMNE.aml',
        ],
      );

      final names = entries.map((entry) => entry.name).toList();
      expect(names.where((name) => name == 'SSDT-PLUG'), hasLength(1));
      expect(names.where((name) => name == 'SSDT-RMNE'), hasLength(1));
      expect(names, contains('SSDT-PNLF'));

      final plug = entries.firstWhere((entry) => entry.name == 'SSDT-PLUG');
      expect(plug.catalogItem, isNotNull);
      expect(plug.assetName, 'SSDT-PLUG.aml');
      expect(plug.source, SsdtEntrySource.generated);

      final rmne = entries.firstWhere((entry) => entry.name == 'SSDT-RMNE');
      expect(rmne.isAuto, isTrue);
      expect(rmne.assetName, 'SSDT-RMNE.aml');

      final pnlf = entries.firstWhere((entry) => entry.name == 'SSDT-PNLF');
      expect(pnlf.source, SsdtEntrySource.prebuilt);
      expect(pnlf.category, SsdtCategory.display);
    });
  });
}
