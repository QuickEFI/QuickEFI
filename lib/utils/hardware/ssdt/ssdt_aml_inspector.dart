import 'dart:io';
import 'dart:typed_data';

import 'package:quickefi/utils/hardware/ssdt/ssdt_catalog_metadata.dart';

class SsdtAmlHeader {
  const SsdtAmlHeader({
    required this.signature,
    required this.length,
    required this.revision,
    required this.oemId,
    required this.oemTableId,
    required this.oemRevision,
    required this.creatorId,
  });

  final String signature;
  final int length;
  final int revision;
  final String oemId;
  final String oemTableId;
  final int oemRevision;
  final String creatorId;

  bool get isSsdt => signature == 'SSDT';
}

class SsdtInspection {
  const SsdtInspection({
    required this.header,
    required this.typeLabel,
    required this.category,
    required this.featureKeys,
    required this.evidence,
  });

  final SsdtAmlHeader? header;
  final String typeLabel;
  final SsdtCategory category;

  /// 用于与基础 SSDT 的名称特征求交集。
  final Set<String> featureKeys;

  /// 命中的关键字，便于用户判断检测依据。
  final String evidence;

  bool get isKnownType => !typeLabel.startsWith('通用 SSDT');
}

/// 只读 AML 头部与内嵌字符串，快速判断提取表的用途。
///
/// 不做完整反编译：OEM 表里的设备名、_HID 和方法名会以 ASCII 字符串
/// 保留在 AML 中，足以识别 EC、USBX、PLUG、PNLF 等常见冲突类型。
class SsdtAmlInspector {
  const SsdtAmlInspector._();

  static SsdtInspection inspectFile(File file) {
    try {
      return inspectBytes(file.readAsBytesSync());
    } catch (_) {
      return const SsdtInspection(
        header: null,
        typeLabel: '无法读取',
        category: SsdtCategory.other,
        featureKeys: <String>{},
        evidence: '',
      );
    }
  }

  static SsdtInspection inspectBytes(Uint8List bytes) {
    final header = _readHeader(bytes);
    final text = _printableStrings(bytes);
    final keys = <String>{};
    final hits = <String>[];
    void hit(String key, String token) {
      if (keys.add(key)) hits.add(token);
    }

    bool has(String token) => text.contains(token);
    bool matches(RegExp pattern) => pattern.hasMatch(text);

    if (has('ACID0001') ||
        has('PNP0C09') ||
        matches(RegExp(r'DEVICE\s*\(\s*EC'))) {
      hit('ec', 'EC');
    }
    if (has('USBX') || has('KUSBSLEEPPOWERSUPPLY')) {
      hit('usbx', 'USBX');
    }
    if (has('PLUGINTYPE') || has('PLUGIN-TYPE') || has('CPUPLUG')) {
      hit('plug', 'plugin-type');
    }
    if (has('AWAC')) {
      hit('awac', 'AWAC');
    }
    if (matches(RegExp(r'DEVICE\s*\(\s*RTC')) ||
        has('RTC0') ||
        has('RTCRANGE')) {
      hit('rtc', 'RTC');
    }
    if (has('GPRW')) hit('gprw', 'GPRW');
    if (has('UPRW')) hit('uprw', 'UPRW');
    if (has('HPET')) hit('hpet', 'HPET');
    if (has('RHUB')) hit('rhub', 'RHUB');
    if (has('PNLF')) hit('pnlf', 'PNLF');
    if (has('XOSI')) hit('xosi', 'XOSI');
    if (has('DMAR')) hit('dmar', 'DMAR');
    if (has('IMEI') || has('HECI')) hit('imei', 'IMEI');
    if (has('PNP0C0A') || has('B1B2') || has('BAT0')) hit('bat', '电池');
    if (has('PNP0C0D') || has('LID0')) hit('lid', 'LID');
    if (has('PNP0C0E') || has('SLPB')) hit('slpb', 'SLPB');
    if (has('PNP0C0C') || has('PWRB')) hit('pwrb', 'PWRB');
    if (has('SBUS') || has('MCHC')) hit('sbus', 'SMBus');
    if (has('MEM2')) hit('mem2', 'MEM2');
    if (has('ALS0') || has('ALSD')) hit('als0', 'ALS0');
    if (has('GPI0')) hit('gpi0', 'GPI0');
    if (has('UNC0') || has('UNC1') || matches(RegExp(r'DEVICE\s*\(\s*UNC'))) {
      hit('unc', 'UNC');
    }
    if (has('DTGP')) hit('dtgp', 'DTGP');
    if (has('BRIDGE') || matches(RegExp(r'DEVICE\s*\(\s*BRIDGE'))) {
      hit('bridge', 'Bridge');
    }
    if (has('SURFACE')) hit('surface', 'Surface');

    final oemTable = (header?.oemTableId ?? '').toUpperCase();
    final isCpuTable = oemTable.contains('CPUSS') ||
        oemTable.contains('CPUP') ||
        oemTable.contains('CPU0IST') ||
        oemTable.contains('CPU1IST') ||
        oemTable.contains('CPUPM') ||
        oemTable == 'SSDTPR';
    if (isCpuTable) {
      hit('cpu', 'CPU');
      hit('plug', 'CPU');
    }

    final type = _typeFor(
      keys: keys,
      header: header,
    );
    return SsdtInspection(
      header: header,
      typeLabel: type.label,
      category: type.category,
      featureKeys: keys,
      evidence: hits.join('、'),
    );
  }

  static _DetectedType _typeFor({
    required Set<String> keys,
    required SsdtAmlHeader? header,
  }) {
    if (keys.contains('pnlf')) {
      return const _DetectedType('显示背光（PNLF）', SsdtCategory.display);
    }
    if (keys.contains('ec') && keys.contains('usbx')) {
      return const _DetectedType('EC 仿冒 + USBX', SsdtCategory.core);
    }
    if (keys.contains('ec')) {
      return const _DetectedType('EC 仿冒', SsdtCategory.core);
    }
    if (keys.contains('usbx')) {
      return const _DetectedType('USB 电源属性（USBX）', SsdtCategory.usb);
    }
    if (keys.contains('plug') || keys.contains('cpu')) {
      return const _DetectedType('CPU 电源管理（PLUG）', SsdtCategory.core);
    }
    if (keys.contains('awac')) {
      return const _DetectedType('AWAC / RTC 计时器', SsdtCategory.core);
    }
    if (keys.contains('gprw') || keys.contains('uprw')) {
      return const _DetectedType('睡眠唤醒（GPRW / UPRW）', SsdtCategory.power);
    }
    if (keys.contains('hpet')) {
      return const _DetectedType('HPET / IRQ 修复', SsdtCategory.audio);
    }
    if (keys.contains('rhub')) {
      return const _DetectedType('USB 控制器重置（RHUB）', SsdtCategory.usb);
    }
    if (keys.contains('xosi')) {
      return const _DetectedType('操作系统伪装（XOSI）', SsdtCategory.usb);
    }
    if (keys.contains('dmar')) {
      return const _DetectedType('DMAR / VT-d', SsdtCategory.pci);
    }
    if (keys.contains('imei')) {
      return const _DetectedType('IMEI / HECI', SsdtCategory.pci);
    }
    if (keys.contains('bat')) {
      return const _DetectedType('电池热补丁', SsdtCategory.laptop);
    }
    if (keys.contains('lid')) {
      return const _DetectedType('屏幕盖睡眠（LID）', SsdtCategory.power);
    }
    if (keys.contains('slpb')) {
      return const _DetectedType('睡眠按钮（SLPB）', SsdtCategory.power);
    }
    if (keys.contains('pwrb')) {
      return const _DetectedType('电源按钮（PWRB）', SsdtCategory.power);
    }
    if (keys.contains('sbus')) {
      return const _DetectedType('SMBus / MCHC', SsdtCategory.pci);
    }
    if (keys.contains('mem2')) {
      return const _DetectedType('核显内存（MEM2）', SsdtCategory.display);
    }
    if (keys.contains('als0')) {
      return const _DetectedType('光线传感器（ALS0）', SsdtCategory.display);
    }
    if (keys.contains('gpi0')) {
      return const _DetectedType('I2C 触摸板（GPI0）', SsdtCategory.laptop);
    }
    if (keys.contains('unc')) {
      return const _DetectedType('未使用 PCI 设备（UNC）', SsdtCategory.pci);
    }
    if (keys.contains('surface')) {
      return const _DetectedType('Surface 传感器', SsdtCategory.laptop);
    }

    final oem = (header?.oemTableId ?? '').toUpperCase();
    if (oem.contains('SATA')) {
      return const _DetectedType('SATA 控制器', SsdtCategory.pci);
    }
    if (oem.contains('PCI')) {
      return const _DetectedType('PCI 配置', SsdtCategory.pci);
    }
    if (oem.contains('THERM')) {
      return const _DetectedType('温度控制', SsdtCategory.power);
    }

    final label = header?.oemTableId.isNotEmpty == true
        ? '通用 SSDT（${header!.oemTableId}）'
        : '通用 SSDT';
    return _DetectedType(label, SsdtCategory.other);
  }

  static SsdtAmlHeader? _readHeader(Uint8List bytes) {
    if (bytes.length < 36) return null;
    final signature = _ascii(bytes, 0, 4);
    if (signature.length != 4) return null;
    final data = ByteData.sublistView(bytes);
    return SsdtAmlHeader(
      signature: signature,
      length: data.getUint32(4, Endian.little),
      revision: bytes[8],
      oemId: _ascii(bytes, 10, 6),
      oemTableId: _ascii(bytes, 16, 8),
      oemRevision: data.getUint32(24, Endian.little),
      creatorId: _ascii(bytes, 28, 4),
    );
  }

  static String _ascii(Uint8List bytes, int offset, int length) {
    final end = (offset + length).clamp(0, bytes.length);
    if (offset >= end) return '';
    final buffer = StringBuffer();
    for (var i = offset; i < end; i++) {
      final value = bytes[i];
      if (value >= 0x20 && value <= 0x7E) {
        buffer.writeCharCode(value);
      }
    }
    return buffer.toString().trim();
  }

  static String _printableStrings(Uint8List bytes) {
    final buffer = StringBuffer();
    final run = StringBuffer();
    for (final value in bytes) {
      if (value >= 0x20 && value <= 0x7E) {
        run.writeCharCode(value);
      } else if (run.isNotEmpty) {
        if (run.length >= 3) buffer.writeln(run);
        run.clear();
      }
    }
    if (run.length >= 3) buffer.writeln(run);
    return buffer.toString().toUpperCase();
  }
}

class _DetectedType {
  const _DetectedType(this.label, this.category);

  final String label;
  final SsdtCategory category;
}

/// 提取表与已选基础项是否有重叠特征。
Set<String> conflictingBaseNames({
  required Iterable<String> baseNames,
  required SsdtInspection inspection,
}) {
  if (inspection.featureKeys.isEmpty) return const {};
  final conflicts = <String>{};
  for (final name in baseNames) {
    final keys = SsdtCatalogMetadata.featureKeysOf(name);
    if (keys.intersection(inspection.featureKeys).isNotEmpty) {
      conflicts.add(SsdtCatalogMetadata.normalizeName(name));
    }
  }
  return conflicts;
}

String ssdtByteSize(int size) {
  if (size < 1024) return '$size B';
  return '${(size / 1024).toStringAsFixed(1)} KB';
}
