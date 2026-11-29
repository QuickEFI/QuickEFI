/// USB 端口映射的数据模型。
///
/// 映射结果写成 UTBMap.kext（USBToolBox 方案），端口类型编号遵循
/// https://github.com/USBToolBox/tool/blob/master/TYPES.md
library;

enum UsbConnectorType {
  typeA(0, 'USB 2.0 Type-A'),
  usb3TypeA(3, 'USB 3.0 Type-A'),
  typeCUsb2(8, 'Type-C（仅 USB2）'),
  typeCWithSwitch(9, 'Type-C（带切换）'),
  typeCNoSwitch(10, 'Type-C（无切换）'),
  internal(255, '内置设备');

  const UsbConnectorType(this.value, this.label);

  final int value;
  final String label;

  bool get isUsb3 =>
      this == UsbConnectorType.usb3TypeA ||
      this == UsbConnectorType.typeCWithSwitch ||
      this == UsbConnectorType.typeCNoSwitch;

  static UsbConnectorType fromValue(int value) {
    return UsbConnectorType.values.firstWhere(
      (type) => type.value == value,
      orElse: () => UsbConnectorType.typeA,
    );
  }
}

class UsbPortMapping {
  UsbPortMapping({
    required this.number,
    required this.name,
    this.type = UsbConnectorType.typeA,
    this.enabled = true,
    this.connected = true,
  });

  /// 控制器上的物理端口号（1 起）。
  final int number;

  /// 当前连接在该端口上的设备名，可为空。
  String name;

  UsbConnectorType type;
  bool enabled;
  bool connected;

  String get displayName =>
      !connected || name.trim().isEmpty ? '未连接（可插入设备识别）' : name;
}

class UsbControllerMapping {
  UsbControllerMapping({
    required this.name,
    required this.pciId,
    required this.instanceId,
    List<UsbPortMapping>? ports,
  }) : ports = ports ?? <UsbPortMapping>[];

  String name;

  /// IOPCIPrimaryMatch 用的 `0xDEVICEVENDOR`，无法识别时为空。
  final String pciId;
  final String instanceId;
  final List<UsbPortMapping> ports;

  String get key => instanceId.isEmpty ? name : instanceId;

  int get enabledPortCount => ports.where((port) => port.enabled).length;

  void addPort(UsbPortMapping port) {
    final index = ports.indexWhere((item) => item.number == port.number);
    if (index >= 0) {
      ports[index] = port;
    } else {
      ports.add(port);
      ports.sort((a, b) => a.number.compareTo(b.number));
    }
  }
}
