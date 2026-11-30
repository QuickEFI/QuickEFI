import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quickefi/pages/hardware/widgets/hardware_dashboard.dart';
import 'package:quickefi/utils/app_design.dart';

void main() {
  final data = <String, dynamic>{
    'System': {
      'Caption': 'Windows 11 专业版',
      'CSName': 'DESKTOP-TEST',
      'OSArchitecture': '64 位',
    },
    'Motherboard': {
      'Manufacturer': 'ASUS',
      'Product': 'ROG STRIX B760',
      'Platform': 'Desktop',
    },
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
        'DeviceLocator': 'DIMMA1',
      },
      {
        'Capacity': 34359738368,
        'Speed': 4400,
        'DeviceLocator': 'DIMMB1',
      },
    ],
    'Disk': [
      {
        'Model': 'Lexar SSD ARES 4TB',
        'Size': 4000000000000,
        'MediaType': 'SSD',
      },
      {
        'Model': 'ZHITAI Ti600 2TB',
        'Size': 2000000000000,
        'MediaType': 'SSD',
      },
    ],
    'GPU': [
      {
        'Name': 'AMD Radeon RX 580',
        'Device ID': '1002-67DF',
        'Device Type': '独立显卡',
      },
    ],
    'Monitor': {
      'Built-in Display': {
        'Resolution': '1920x1080',
        'Connector Type': 'eDP',
      },
    },
    'Network': <dynamic>[],
    'Audio': <dynamic>[],
    'Bluetooth': <dynamic>[],
    'BIOS': {
      'Secure Boot': false,
      'CSM': false,
      'AHCI': true,
      'Resizable BAR': false,
      'Above 4G Decoding': true,
    },
  };

  testWidgets('硬件仪表盘在多种宽度下不溢出', (tester) async {
    for (final size in [
      const Size(1400, 1000),
      const Size(900, 900),
      const Size(620, 900),
    ]) {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MaterialApp(
          theme: buildAppMaterialTheme(
            accent: Colors.blue,
            brightness: Brightness.light,
          ),
          home: Scaffold(
            body: SingleChildScrollView(
              child: HardwareDashboard(data: data),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        tester.takeException(),
        isNull,
        reason: '宽度 ${size.width} 时不应出现布局溢出',
      );
    }
  });
}
