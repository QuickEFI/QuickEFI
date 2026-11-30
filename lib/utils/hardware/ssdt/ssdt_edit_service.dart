import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:quickefi/utils/hardware/hardware_info.dart';
import 'package:quickefi/utils/ssdttool/tool.dart';

class SsdtPciDevice {
  const SsdtPciDevice({
    required this.type,
    required this.name,
    required this.acpiPath,
    required this.pciPath,
  });

  final String type;
  final String name;
  final String acpiPath;
  final String pciPath;

  String get displayPath =>
      acpiPath.trim().isNotEmpty ? acpiPath.trim() : pciPath.trim();
}

class SsdtEditService {
  const SsdtEditService._();

  static Future<String> _iaslPath() async {
    final tool = ACPITool();
    await tool.initialize();
    if (tool.iasl.isEmpty || !File(tool.iasl).existsSync()) {
      throw StateError('iasl 工具不可用，请检查 assets/tools 是否完整');
    }
    return tool.iasl;
  }

  static Future<String> decompile(File aml) async {
    final iasl = await _iaslPath();
    final dir = await Directory.systemTemp.createTemp('quickefi_dsl_');
    try {
      final copy = File(p.join(dir.path, p.basename(aml.path)));
      await aml.copy(copy.path);
      final result = await Process.run(iasl, ['-d', copy.path]);
      final dsl = File(
        p.join(dir.path, '${p.basenameWithoutExtension(aml.path)}.dsl'),
      );
      if (!dsl.existsSync()) {
        throw StateError(
          '反编译失败：${result.stdout}\n${result.stderr}',
        );
      }
      return dsl.readAsString();
    } finally {
      try {
        await dir.delete(recursive: true);
      } catch (_) {}
    }
  }

  static Future<File> compile(String dsl, File target) async {
    final iasl = await _iaslPath();
    final dir = await Directory.systemTemp.createTemp('quickefi_aml_');
    try {
      final source = File(p.join(dir.path, 'CustomSSDT.dsl'));
      await source.writeAsString(dsl, flush: true);
      final result = await Process.run(iasl, [source.path]);
      final output = File(p.join(dir.path, 'CustomSSDT.aml'));
      if (!output.existsSync()) {
        throw StateError(
          '编译失败：${result.stdout}\n${result.stderr}',
        );
      }
      await target.parent.create(recursive: true);
      await output.copy(target.path);
      return target;
    } finally {
      try {
        await dir.delete(recursive: true);
      } catch (_) {}
    }
  }

  static List<SsdtPciDevice> pciDevices() {
    final raw = HardwareInfo.rawInfo;
    if (raw == null) return const [];
    final result = <SsdtPciDevice>[];
    void collect(String type, Object? value) {
      final map = value is Map ? value : const {};
      for (final entry in map.entries) {
        final device = entry.value is Map
            ? Map<String, dynamic>.from(entry.value as Map)
            : <String, dynamic>{};
        final acpiPath = (device['ACPI Path'] ?? '').toString();
        final pciPath = (device['PCI Path'] ?? '').toString();
        if (acpiPath.isEmpty && pciPath.isEmpty) continue;
        result.add(
          SsdtPciDevice(
            type: type,
            name: entry.key.toString(),
            acpiPath: acpiPath,
            pciPath: pciPath,
          ),
        );
      }
    }

    collect('显卡', raw['GPU']);
    collect('网卡', raw['Network']);
    collect('存储', raw['Disk'] ?? raw['Storage Controllers']);
    collect('USB', raw['USB Controllers']);
    collect('音频', raw['Audio']);
    collect('其它', raw['Others']);
    return result;
  }

  static const Map<String, String> templates = {
    '基础 SSDT':
        'DefinitionBlock ("", "SSDT", 2, "RAPID", "CUSTOM", 0x00000000)\n'
            '{\n'
            '    External (_SB_.PCI0, DeviceObj)\n'
            '\n'
            '    Scope (_SB.PCI0)\n'
            '    {\n'
            '        Device (RPDT)\n'
            '        {\n'
            '            Name (_HID, "RAPID0001")\n'
            '            Name (_STA, 0x0B)\n'
            '        }\n'
            '    }\n'
            '}\n',
    'EC 仿冒':
        'DefinitionBlock ("", "SSDT", 2, "RAPID", "EC", 0x00000000)\n'
            '{\n'
            '    External (_SB_.PCI0.LPCB, DeviceObj)\n'
            '\n'
            '    Scope (_SB.PCI0.LPCB)\n'
            '    {\n'
            '        Device (EC)\n'
            '        {\n'
            '            Name (_HID, "ACID0001")\n'
            '            Method (_STA, 0, NotSerialized) { Return (0x0F) }\n'
            '        }\n'
            '    }\n'
            '}\n',
    'USB 电源属性':
        'DefinitionBlock ("", "SSDT", 2, "RAPID", "USBX", 0x00000000)\n'
            '{\n'
            '    External (_SB_.PCI0, DeviceObj)\n'
            '\n'
            '    Scope (_SB.PCI0)\n'
            '    {\n'
            '        Device (USBX)\n'
            '        {\n'
            '            Name (_ADR, 0x0D)\n'
            '            Method (_DSM, 4, NotSerialized)\n'
            '            {\n'
            '                Return (Package (0x08)\n'
            '                {\n'
            '                    "kUSBHostConnectorProperties",\n'
            '                    Buffer (0x04) { 0x01, 0x00, 0x00, 0x00 },\n'
            '                    "kUSBSleepPowerSupply",\n'
            '                    0x13EC,\n'
            '                    "kUSBSleepPortCurrentLimit",\n'
            '                    0x0834,\n'
            '                    "kUSBWakePortCurrentLimit",\n'
            '                    0x0834\n'
            '                })\n'
            '            }\n'
            '        }\n'
            '    }\n'
            '}\n',
  };
}
