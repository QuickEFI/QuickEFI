import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quickefi/pages/hardware/hardware_usage_sampler.dart';
import 'package:quickefi/pages/hardware/widgets/hardware_dashboard.dart';
import 'package:quickefi/utils/app_design.dart';
import 'package:quickefi/utils/i18n.dart';

void main() {
  // 固定中文，避免测试跟随系统语言导致文案断言失败。
  setUp(() => L10n.setLanguage(AppLanguage.zh, persist: false));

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

  // 真实报告的形态：GPU / Monitor / Network 为「名称 -> 设备」的 Map，
  // 且设备较多、名称较长，用来验证等高布局不会溢出、显卡不会被吞掉。
  final realShapeData = <String, dynamic>{
    ...data,
    'CPU': [
      {
        'Name': 'Intel(R) Core(TM) i9-14900KF CPU @ 3.20GHz 超长型号名称用于测试换行',
        'NumberOfCores': 24,
        'NumberOfLogicalProcessors': 32,
        'MaxClockSpeed': 6000,
        'SocketDesignation': 'LGA1700',
        'SIMD Features': 'SSE4 AVX2 AVX512',
        'Codename': 'Raptor Lake',
      },
    ],
    'Memory': [
      for (var i = 0; i < 5; i++)
        {
          'Capacity': 17179869184,
          'Speed': 6000,
          'DeviceLocator': 'ChannelA-DIMM$i-Very-Long-Locator-Name',
        },
    ],
    'GPU': {
      'Intel(R) UHD Graphics 630': {
        'Device ID': '8086-3E9B',
        'Device Type': '核心显卡',
      },
      'NVIDIA GeForce GTX 1650': {
        'Device ID': '10DE-1F99',
        'Device Type': '独立显卡',
      },
      'AMD Radeon RX 580 Series Extra Long Marketing Name Edition': {
        'Device ID': '1002-67DF',
        'Device Type': '独立显卡',
      },
    },
    'Monitor': {
      'Built-in Display': {'Resolution': '1920x1080', 'Connector Type': 'eDP'},
      'DELL U2720Q': {'Resolution': '3840x2160', 'Connector Type': 'HDMI'},
      'Monitor 3': {'Resolution': '2560x1440', 'Connector Type': 'DP'},
      'Monitor 4': {'Resolution': '2560x1440', 'Connector Type': 'DP'},
      'Monitor 5': {'Resolution': '2560x1440', 'Connector Type': 'DP'},
    },
    'Network': {
      'Intel I219-V': {
        'Bus Type': 'PCI',
        'Device ID': '8086-15B8',
        'DeviceDesc': 'Intel(R) Ethernet Connection (7) I219-V',
      },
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

  testWidgets('真实数据形态下显卡与显示器按设备展示且不溢出', (tester) async {
    for (final size in [
      const Size(1400, 1000),
      const Size(900, 900),
      const Size(620, 900),
      const Size(420, 900),
    ]) {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      for (final usage in <HardwareUsage?>[
        null,
        const HardwareUsage(
          cpu: 0.42,
          memoryUsed: 20000000000,
          memoryTotal: 68719476736,
          diskUsed: 2400000000000,
          diskTotal: 6000000000000,
          gpu: 0.95,
        ),
      ]) {
        await tester.pumpWidget(
          MaterialApp(
            theme: buildAppMaterialTheme(
              accent: Colors.blue,
              brightness: Brightness.dark,
            ),
            home: Scaffold(
              body: SingleChildScrollView(
                child: HardwareDashboard(
                  data: realShapeData,
                  usage: usage,
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          tester.takeException(),
          isNull,
          reason: '宽度 ${size.width}、使用率=${usage != null} 时不应出现布局溢出',
        );
        expect(
          find.text('使用率'),
          usage == null ? findsNothing : findsNWidgets(4),
        );
        expect(find.text('NVIDIA GeForce GTX 1650'), findsOneWidget);
        expect(find.text('未知显卡'), findsNothing);
        expect(find.text('另有 1 项未显示'), findsNWidgets(2));
      }
    }
  });

  testWidgets('给定可视高度时指标卡行会撑满', (tester) async {
    tester.view.physicalSize = const Size(1400, 1200);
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
            child: HardwareDashboard(data: data, minHeight: 960),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(
      tester.getSize(find.byType(HardwareDashboard)).height,
      greaterThan(900),
    );
  });
}
