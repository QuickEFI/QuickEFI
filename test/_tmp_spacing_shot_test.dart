import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quickefi/pages/hardware/widgets/hardware_dashboard.dart';
import 'package:quickefi/utils/app_design.dart';

void main() {
  final data = <String, dynamic>{
    'System': {
      'Caption': 'Windows 11 专业版',
      'BuildNumber': '26200',
      'CSName': 'PIKACHUREN-PC0',
      'OSArchitecture': '64 位',
    },
    'Motherboard': {
      'Manufacturer': 'Micro-Star International Co., Ltd.',
      'Product': 'PRO B860M-A WIFI6E (MS-7E42)',
      'Platform': 'Desktop',
    },
    'CPU': [
      {
        'Name': 'Intel(R) Core(TM) Ultra 7 265KF',
        'NumberOfCores': 20,
        'NumberOfLogicalProcessors': 20,
        'MaxClockSpeed': 5500,
      },
    ],
    'Memory': [
      {
        'Capacity': 68719476736,
        'Speed': 4400,
        'SMBIOSMemoryType': 34,
        'DeviceLocator': 'DIMMA1',
      },
      {
        'Capacity': 68719476736,
        'Speed': 4400,
        'SMBIOSMemoryType': 34,
        'DeviceLocator': 'DIMMB1',
      },
    ],
    'Disk': [
      {'Model': 'Lexar SSD ARES 4TB', 'Size': 4000000000000},
    ],
    'GPU': [
      {'Name': 'AMD Radeon RX 580', 'Device ID': '1002-67DF', 'Device Type': '独立显卡'},
      {'Name': 'Intel(R) UHD Graphics 770', 'Device ID': '8086-4680', 'Device Type': '核心显卡'},
    ],
    'Monitor': {
      'DELL U2720Q': {'Resolution': '3840x2160', 'Connector Type': 'HDMI'},
    },
    'Network': <dynamic>[],
    'Audio': <dynamic>[],
    'Bluetooth': <dynamic>[],
    'BIOS': {
      'Version': '1.810',
      'Release Date': '03/06/2026',
      'Firmware Type': 'UEFI',
      'Secure Boot': false,
      'CSM': false,
      'AHCI': true,
      'Resizable BAR': false,
      'Above 4G Decoding': true,
    },
  };

  setUpAll(() async {
    final bytes = await File(
      'assets/fonts/MapleMono-SC-NF-Regular.ttf',
    ).readAsBytes();
    final loader = FontLoader('MapleMono-SC-NF')
      ..addFont(Future.value(ByteData.view(Uint8List.fromList(bytes).buffer)));
    await loader.load();
  });

  testWidgets('身份卡间距截图', (tester) async {
    tester.view.physicalSize = const Size(760, 1500);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppMaterialTheme(
          accent: Colors.blue,
          brightness: Brightness.light,
          fontFamily: 'MapleMono-SC-NF',
        ),
        home: Scaffold(
          backgroundColor: Colors.white,
          body: Center(
            child: SizedBox(
              width: 700,
              child: HardwareDashboard(data: data),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    await expectLater(
      find.byType(HardwareDashboard),
      matchesGoldenFile('goldens/_tmp_spacing.png'),
    );
  });
}
