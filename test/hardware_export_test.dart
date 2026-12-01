import 'package:flutter_test/flutter_test.dart';
import 'package:quickefi/pages/hardware/hardware_usage_sampler.dart';
import 'package:quickefi/pages/hardware/widgets/hardware_export.dart';

void main() {
  final data = <String, dynamic>{
    'System': {
      'Caption': 'Windows 11 专业版',
      'CSName': 'DESKTOP-TEST',
      'OSArchitecture': '64',
      'BuildNumber': '26200',
    },
    'Motherboard': {'Manufacturer': 'ASUS', 'Product': 'ROG STRIX B760'},
    'CPU': [
      {
        'Name': 'Intel(R) Core(TM) Ultra 7 265KF',
        'NumberOfCores': 20,
        'NumberOfLogicalProcessors': 20,
        'MaxClockSpeed': 5500,
        'SocketDesignation': 'LGA1851',
      },
    ],
    'Memory': [
      {
        'Capacity': 34359738368,
        'Speed': 4400,
        'SMBIOSMemoryType': 34,
        'DeviceLocator': 'DIMMA1',
      },
    ],
    'Disk': [
      {'Model': 'Lexar SSD ARES 4TB', 'Size': 4000000000000, 'BusType': 'NVMe'},
    ],
    'GPU': {
      'AMD Radeon RX 580': {'Device ID': '1002-67DF', 'Device Type': '独立显卡'},
    },
    'Monitor': {
      'DELL U2720Q': {'Resolution': '3840x2160', 'Connector Type': 'HDMI'},
    },
    'BIOS': {
      'Version': '1.B10',
      'Secure Boot': false,
      'CSM': false,
      'AHCI': true,
      'Resizable BAR': false,
      'Above 4G Decoding': true,
    },
  };

  test('导出的纯文本包含主要硬件信息', () {
    final text = buildHardwareText(
      data,
      usage: const HardwareUsage(
        cpu: 0.11,
        memoryUsed: 1,
        memoryTotal: 4,
        diskUsed: 1,
        diskTotal: 2,
        gpu: 0.5,
      ),
    );

    expect(text, contains('系统：Windows 11 专业版'));
    expect(text, contains('Build 26200'));
    expect(text, contains('主机：DESKTOP-TEST'));
    expect(text, contains('ROG STRIX B760'));
    expect(text, contains('BIOS：1.B10'));
    expect(text, contains('20 核 / 20 线程'));
    expect(text, contains('5.50 GHz'));
    expect(text, contains('内存：32G'));
    expect(text, contains('DIMMA1'));
    expect(text, contains('AMD Radeon RX 580'));
    expect(text, contains('Lexar SSD ARES 4TB'));
    expect(text, contains('DELL U2720Q'));
    expect(text, contains('安全启动 关'));
    expect(text, contains('当前使用率：CPU 11%'));
    expect(text, contains('显卡 50%'));
  });

  test('没有使用率时不输出使用率行', () {
    final text = buildHardwareText(data);
    expect(text, isNot(contains('当前使用率')));
  });
}
