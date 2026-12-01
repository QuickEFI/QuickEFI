import 'package:quickefi/utils/hardware/analysis/hardware_analysis_models.dart';
import 'package:quickefi/utils/hardware/analysis/hardware_utils.dart';

/// 其他设备的类别：触摸板、触控屏、麦克风、摄像头、其他输入设备。
enum OtherDeviceKind {
  touchpad('触摸板'),
  touchscreen('触控屏'),
  microphone('麦克风'),
  camera('摄像头'),
  input('输入设备'),
  other('其他设备');

  const OtherDeviceKind(this.label);

  final String label;
}

/// 「其他设备」里的一条：来自 sysInfo 的 Input / Camera / Others 等分组。
class OtherDeviceEntry {
  const OtherDeviceEntry({
    required this.name,
    required this.kind,
    required this.busType,
    required this.deviceId,
    this.note,
  });

  final String name;
  final OtherDeviceKind kind;
  final String busType;
  final String deviceId;

  /// 为空表示无法判断，界面只展示设备本身。
  final CompatibilityNote? note;
}

/// 汇总触摸板、触控屏、麦克风、摄像头等 macOS 侧容易缺驱动的设备。
///
/// 数据来源是 sysInfo 的 `Input`（HID / USB 输入设备）、`Camera`、
/// `Others` 与 `Biometric` 分组；同一设备只保留一条。
List<OtherDeviceEntry> otherDeviceEntries(Map<String, dynamic> data) {
  final result = <OtherDeviceEntry>[];
  final seen = <String>{};

  void add(
    String rawName,
    Map<String, dynamic> device, {
    OtherDeviceKind? forcedKind,
  }) {
    final name = safeStr(rawName, fallback: deviceDisplayName('', device));
    if (name.isEmpty) return;
    final kind = forcedKind ?? _classify(name, device);
    // 只保留 macOS 侧需要额外驱动、或本来就受限的设备；
    // 普通 USB / HID 输入设备不展示，避免「其他设备」变成设备清单。
    if (kind == OtherDeviceKind.input || kind == OtherDeviceKind.other) return;
    final key = name.toLowerCase();
    if (!seen.add(key)) return;
    result.add(
      OtherDeviceEntry(
        name: name,
        kind: kind,
        busType: safeStr(device['Bus Type']),
        deviceId: safeStr(device['Device ID']),
        note: _noteFor(kind, name, device),
      ),
    );
  }

  for (final entry in hardwareDevices(data['Camera'])) {
    add(entry.key, safeMap(entry.value), forcedKind: OtherDeviceKind.camera);
  }
  for (final entry in hardwareDevices(data['Input'])) {
    add(entry.key, safeMap(entry.value));
  }
  for (final entry in hardwareDevices(data['Biometric'])) {
    add(entry.key, safeMap(entry.value));
  }
  for (final entry in hardwareDevices(data['Others'])) {
    add(entry.key, safeMap(entry.value));
  }

  result.sort((a, b) {
    final byKind = a.kind.index.compareTo(b.kind.index);
    return byKind != 0 ? byKind : a.name.compareTo(b.name);
  });
  return result;
}

const _touchpadKeywords = [
  'touchpad',
  'trackpad',
  'touch pad',
  '触摸板',
  '触控板',
  'elan',
  'synaptics',
  'precision touchpad',
  'i2c hid',
];

const _touchscreenKeywords = [
  'touch screen',
  'touchscreen',
  'touchscreen',
  '触摸屏',
  '触控屏',
  'digitizer',
  'pen input',
  'wacom',
];

const _microphoneKeywords = [
  'microphone',
  '麦克风',
  'mic array',
  'internal mic',
  'digital microphone',
];

const _cameraKeywords = [
  'camera',
  'webcam',
  '摄像头',
  '摄像',
  'integrated camera',
];

OtherDeviceKind _classify(String name, Map<String, dynamic> device) {
  final lower = name.toLowerCase();
  bool matches(List<String> keys) => keys.any(lower.contains);

  if (matches(_touchscreenKeywords)) return OtherDeviceKind.touchscreen;
  if (matches(_touchpadKeywords)) return OtherDeviceKind.touchpad;
  if (matches(_cameraKeywords)) return OtherDeviceKind.camera;
  if (matches(_microphoneKeywords)) return OtherDeviceKind.microphone;
  if (safeStr(device['Device Type']).toUpperCase() == 'USB' ||
      safeStr(device['Bus Type']).toUpperCase() == 'HID') {
    return OtherDeviceKind.input;
  }
  return OtherDeviceKind.other;
}

CompatibilityNote? _noteFor(
  OtherDeviceKind kind,
  String name,
  Map<String, dynamic> device,
) {
  switch (kind) {
    case OtherDeviceKind.touchpad:
      final lower = name.toLowerCase();
      final isI2c = lower.contains('i2c') ||
          safeStr(device['Bus Type']).toUpperCase() == 'I2C';
      return CompatibilityNote.limited(
        isI2c ? '有限兼容\n需要 VoodooI2C 与对应触摸板插件' : '有限兼容\n需要 VoodooPS2 或 VoodooI2C 驱动',
      );
    case OtherDeviceKind.touchscreen:
      return CompatibilityNote.limited(
        '有限兼容\nmacOS 不支持触控屏操作，仅能识别为指针设备',
      );
    case OtherDeviceKind.camera:
      return CompatibilityNote.limited(
        '有限兼容\nUVC 摄像头可能可用，多数内置摄像头不可用',
      );
    case OtherDeviceKind.microphone:
      return CompatibilityNote.limited(
        '有限兼容\n需要 AppleALC 正确布局，内置麦克风常不可用',
      );
    case OtherDeviceKind.input:
    case OtherDeviceKind.other:
      return null;
  }
}
