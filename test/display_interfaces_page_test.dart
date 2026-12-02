import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oktoast/oktoast.dart';
import 'package:provider/provider.dart';
import 'package:quickefi/application/guide/guide_session.dart';
import 'package:quickefi/application/nav_registry.dart';
import 'package:quickefi/pages/guide/edid_page.dart';
import 'package:quickefi/utils/app_design.dart';
import 'package:quickefi/utils/config/config_model.dart';
import 'package:quickefi/utils/config/models/device_properties/device_property_item.dart';
import 'package:quickefi/utils/config/models/enums/cpu_type_enum.dart';
import 'package:quickefi/utils/config/models/enums/platform_type_enum.dart';
import 'package:quickefi/utils/config/presets/sections/config_device_properties.dart';
import 'package:quickefi/utils/config/services/config_service.dart';
import 'package:quickefi/utils/config/support/edid_utils.dart';
import 'package:quickefi/utils/config/support/intel_connector_patch.dart';
import 'package:quickefi/utils/constant.dart';
import 'package:quickefi/utils/hardware/hardware_info.dart';
import 'package:quickefi/utils/theme.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sp_util/sp_util.dart';

String _sampleEdid() {
  final bytes = List<int>.filled(128, 0);
  bytes[1] = 0xFF;
  bytes[2] = 0xFF;
  bytes[3] = 0xFF;
  bytes[4] = 0xFF;
  bytes[5] = 0xFF;
  bytes[6] = 0xFF;
  final manufacturer = (4 << 10) | (5 << 5) | 12;
  bytes[8] = (manufacturer >> 8) & 0xFF;
  bytes[9] = manufacturer & 0xFF;
  bytes[10] = 0xB8;
  bytes[11] = 0x40;
  bytes[12] = 0x34;
  bytes[16] = 1;
  bytes[17] = 30;
  bytes[18] = 1;
  bytes[19] = 4;
  bytes[20] = 0xA5;
  bytes[21] = 60;
  bytes[22] = 34;
  bytes[23] = 0x78;
  bytes[24] = 0x06;
  bytes[54] = 0x02;
  bytes[55] = 0x3A;
  bytes[56] = 0x80;
  bytes[57] = 0x18;
  bytes[58] = 0x71;
  bytes[59] = 0x38;
  bytes[60] = 0x2D;
  bytes[61] = 0x40;
  bytes[71] = 0x1A;
  // 标准时序 1280 × 1024 @ 75 Hz（5:4），用于模式开关测试。
  bytes[38] = 0x81;
  bytes[39] = 0x8F;
  bytes[72] = 0x00;
  bytes[73] = 0x00;
  bytes[74] = 0x00;
  bytes[75] = 0xFC;
  const name = 'TESTMON';
  for (var i = 0; i < name.length; i++) {
    bytes[77 + i] = name.codeUnitAt(i);
  }
  bytes[77 + name.length] = 0x0A;
  return EdidUtils.fromBytes(bytes);
}

Future<String> _loadMonitor() async {
  final edid = _sampleEdid();
  await HardwareInfo.importRawInfo('display-page-test', {
    'Monitor': {
      'DEL TESTMON': {
        'Connector Type': 'DP',
        'Resolution': '1920 × 1080',
        'CurrentRefreshRate': '60',
        'Size': 27.0,
        'EDID': edid,
      },
    },
  });
  return edid;
}

Future<ConfigService> _pumpPage(
  WidgetTester tester, {
  ConfigModel? model,
  Size size = const Size(1400, 1200),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  final service = ConfigService();
  service.setConfigModel(model ?? ConfigModel(platformCode: 'coffee_lake_8th'));
  if (model == null) {
    DevicePropertiesAccessor.setProperty(
      service.configModel,
      ConfigDp.pciPath,
      DevicePropertyItem(
        key: 'AAPL,ig-platform-id',
        value: '07009B3E',
        dataType: 'data',
      ),
    );
  }

  final session = GuideSession(configService: service);
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<GuideSession>.value(value: session),
        ChangeNotifierProvider<AppTheme>(create: (_) => AppTheme()),
      ],
      child: OKToast(
        child: MaterialApp(
          theme: buildAppMaterialTheme(
            accent: Colors.blue,
            brightness: Brightness.light,
          ),
          home: const EdidPage(),
        ),
      ),
    ),
  );
  await tester.pump(const Duration(milliseconds: 400));
  return service;
}

Future<void> _openFirstInterfaceEditor(WidgetTester tester) async {
  if (find.text('编辑').evaluate().isEmpty) return;
  await tester.ensureVisible(find.text('编辑').first);
  await tester.tap(find.text('编辑').first);
  await tester.pumpAndSettle();
}

Future<void> _bindFirstMonitor(WidgetTester tester) async {
  await _openFirstInterfaceEditor(tester);
  final picker = tester.widget<DropdownButton<String>>(
    find
        .byWidgetPredicate(
          (widget) => widget is DropdownButton<String> && widget.isExpanded,
        )
        .first,
  );
  picker.onChanged?.call('DEL TESTMON');
  await tester.pumpAndSettle();
}

Future<void> _openMonitorsTab(WidgetTester tester) async {
  await tester.tap(find.textContaining('显示器（').first);
  await tester.pumpAndSettle();
}

void main() {
  late String edid;

  setUp(() async {
    edid = await _loadMonitor();
  });

  testWidgets('显示接口页展示显示器清单与完整 EDID 详情', (tester) async {
    await _pumpPage(tester);

    expect(find.text('显示接口'), findsOneWidget);
    expect(find.text('接口'), findsOneWidget);
    expect(find.textContaining('显示器（1）'), findsWidgets);
    expect(find.text('接口 1'), findsOneWidget);
    expect(find.text('接口 2'), findsOneWidget);
    expect(find.text('接口 3'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await _openMonitorsTab(tester);
    expect(find.text('DEL TESTMON'), findsWidgets);
    expect(find.text('详细信息'), findsOneWidget);

    await tester.tap(find.text('详细信息'));
    await tester.pumpAndSettle();
    expect(find.text('身份'), findsOneWidget);
    expect(find.text('支持的模式'), findsOneWidget);
    expect(find.textContaining('1920 × 1080@60'), findsWidgets);
    expect(find.text('收起'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('在接口卡片中选择显示器会写入 EDID 覆盖', (tester) async {
    final service = await _pumpPage(tester);
    final model = service.configModel;
    expect(DevicePropertiesAccessor.getEdidOverrides(model), isEmpty);

    await _openFirstInterfaceEditor(tester);
    final picker = tester.widget<DropdownButton<String>>(
      find
          .byWidgetPredicate(
            (widget) => widget is DropdownButton<String> && widget.isExpanded,
          )
          .first,
    );
    picker.onChanged?.call('DEL TESTMON');
    await tester.pumpAndSettle();

    expect(DevicePropertiesAccessor.getEdidOverrides(model)[0], edid);
    expect(find.text('已注入'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
  });

  testWidgets('接口类型下拉写入 framebuffer-conX-alldata', (tester) async {
    final service = await _pumpPage(tester);
    final model = service.configModel;

    await _openFirstInterfaceEditor(tester);
    final dropdown = find.byType(DropdownButton<IntelConnectorType>).first;
    await tester.ensureVisible(dropdown);
    await tester.tap(dropdown);
    await tester.pumpAndSettle();
    await tester.tap(find.text('HDMI').last);
    await tester.pumpAndSettle();

    final allData = DevicePropertiesAccessor.getIntelConnectorAllData(model)[0];
    expect(allData, isNotNull);
    expect(allData, endsWith('00080000C7030000'));
    expect(
      DevicePropertiesAccessor.getProperty(
        model,
        ConfigDp.pciPath,
        'framebuffer-patch-enable',
      )?.value,
      '01000000',
    );
    expect(tester.takeException(), isNull);

    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
  });

  testWidgets('显示器模式标签可以关闭并重建 EDID', (tester) async {
    final service = await _pumpPage(tester);
    final model = service.configModel;
    await _bindFirstMonitor(tester);
    await _openMonitorsTab(tester);

    expect(find.text('1280 × 1024@75'), findsOneWidget);
    await tester.ensureVisible(find.text('1280 × 1024@75'));
    await tester.tap(find.text('1280 × 1024@75'));
    await tester.pumpAndSettle();

    final override = DevicePropertiesAccessor.getEdidOverrides(model)[0];
    expect(override, isNotNull);
    expect(override, isNot(edid));
    final details = EdidUtils.parseDetails(override!);
    expect(details, isNotNull);
    expect(details!.summary.displayName, 'TESTMON');
    expect(
      details.timings.any((timing) => timing.label == '1280 × 1024@75'),
      isFalse,
    );
    expect(
      details.timings.any((timing) => timing.label == '1920 × 1080@60'),
      isTrue,
    );
    expect(EdidUtils.hasValidChecksum(override), isTrue);

    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
  });

  testWidgets('可以新增自定义分辨率与刷新率', (tester) async {
    final service = await _pumpPage(tester);
    final model = service.configModel;
    await _bindFirstMonitor(tester);
    await _openMonitorsTab(tester);

    await tester.tap(find.text('新增'));
    await tester.pumpAndSettle();
    final fields = find.byType(TextField);
    expect(fields, findsNWidgets(3));
    await tester.enterText(fields.at(0), '2560');
    await tester.enterText(fields.at(1), '1440');
    await tester.enterText(fields.at(2), '120');
    await tester.tap(find.widgetWithText(FilledButton, '添加'));
    await tester.pumpAndSettle();

    final override = DevicePropertiesAccessor.getEdidOverrides(model)[0];
    expect(override, isNotNull);
    final details = EdidUtils.parseDetails(override!);
    expect(details, isNotNull);
    final custom = details!.timings.where(
      (timing) => timing.width == 2560 && timing.height == 1440,
    );
    expect(custom, isNotEmpty);
    expect(custom.first.refresh, closeTo(120, 1));
    expect(find.textContaining('2560 × 1440'), findsWidgets);

    await tester.tap(find.byIcon(Icons.close_rounded).first);
    await tester.pumpAndSettle();
    final after = DevicePropertiesAccessor.getEdidOverrides(model)[0];
    expect(after, isNotNull);
    expect(
      EdidUtils.parseDetails(after!)!.timings.any(
            (timing) => timing.width == 2560 && timing.height == 1440,
          ),
      isFalse,
    );
    expect(find.textContaining('2560 × 1440'), findsNothing);

    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
  });

  testWidgets('窄窗口下双 Tab 均不溢出', (tester) async {
    await _pumpPage(tester, size: const Size(760, 1000));

    expect(find.text('接口'), findsOneWidget);
    expect(find.textContaining('显示器（1）'), findsWidgets);
    expect(tester.takeException(), isNull);

    await _openMonitorsTab(tester);
    expect(find.text('DEL TESTMON'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('强制模式允许无核显平台编辑接口', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await SpUtil.getInstance();
    await SpUtil.putBool(Constant.allowUnsupportedDisplayInterfaces, true);
    addTearDown(() {
      SpUtil.putBool(Constant.allowUnsupportedDisplayInterfaces, false);
    });

    final service = await _pumpPage(
      tester,
      model: ConfigModel(
        cpuType: CpuType.amd,
        platformType: PlatformType.desktop,
      ),
    );
    expect(find.text('强制模式'), findsOneWidget);
    expect(find.text('强制模式已开启'), findsOneWidget);
    expect(find.text('通用接口模板 · 未检测到核显 Framebuffer'), findsWidgets);
    expect(
      visibleNavEntries().any((entry) => entry.path == '/guide/edid'),
      isTrue,
    );

    await _bindFirstMonitor(tester);
    expect(
      DevicePropertiesAccessor.getEdidOverrides(service.configModel)[0],
      edid,
    );

    await _openMonitorsTab(tester);
    await tester.ensureVisible(find.text('1280 × 1024@75'));
    await tester.tap(find.text('1280 × 1024@75'));
    await tester.pumpAndSettle();
    final override =
        DevicePropertiesAccessor.getEdidOverrides(service.configModel)[0];
    expect(override, isNot(edid));
    expect(EdidUtils.hasValidChecksum(override!), isTrue);

    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
  });

  testWidgets('无核显且未开启强制模式时隐藏显示接口页', (tester) async {
    final service = ConfigService();
    service.setConfigModel(
      ConfigModel(cpuType: CpuType.amd, platformType: PlatformType.desktop),
    );
    expect(displayInterfacesPageAvailable(), isFalse);
    expect(
      visibleNavEntries().any((entry) => entry.path == '/guide/edid'),
      isFalse,
    );
    service.setConfigModel(ConfigModel(platformCode: 'coffee_lake_8th'));
  });
}
