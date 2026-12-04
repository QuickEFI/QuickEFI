import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oktoast/oktoast.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';
import 'package:quickefi/application/guide/guide_session.dart';
import 'package:quickefi/pages/guide/usb_page.dart';
import 'package:quickefi/utils/app_design.dart';
import 'package:quickefi/utils/config/presets/sections/config_kernel.dart';
import 'package:quickefi/utils/config/services/config_service.dart';
import 'package:quickefi/utils/theme.dart';

Future<void> _pumpPage(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1300, 1000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<AppTheme>(create: (_) => AppTheme()),
        ChangeNotifierProvider<GuideSession>(create: (_) => GuideSession()),
      ],
      child: OKToast(
        child: MaterialApp(
          theme: buildAppMaterialTheme(
            accent: const Color(0xFF2F6BFF),
            brightness: Brightness.light,
          ),
          home: const UsbPage(autoScan: false),
        ),
      ),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
}

void main() {
  testWidgets('定制 XHCI 分为端口选择与生成结果两个 Tab', (tester) async {
    await _pumpPage(tester);

    expect(find.text('选择端口'), findsOneWidget);
    expect(find.text('生成的 KEXT'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('生成的 KEXT'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.textContaining('还没有生成 UTBMap.kext'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('生成结果页自动选中 UTBMap 与 USBToolBox', (tester) async {
    final service = ConfigService();
    final previous = service.utbMapPath;
    final previousKexts = service.configModel.kernel.kernelKexts
        .map((kext) => kext.copyWith())
        .toList();
    final directory = Directory.systemTemp.createTempSync('quickefi_usb_');
    final kext = Directory(p.join(directory.path, 'UTBMap.kext'))
      ..createSync(recursive: true);
    service.utbMapPath = kext.path;
    service.addKexts([ConfigKernel.USBToolBox, ConfigKernel.UTBMap]);
    addTearDown(() {
      service.utbMapPath = previous;
      service.configModel.kernel.kernelKexts = previousKexts;
      if (directory.existsSync()) directory.deleteSync(recursive: true);
    });

    await _pumpPage(tester);
    await tester.tap(find.textContaining('生成的 KEXT').first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('已选中的 KEXT'), findsOneWidget);
    expect(find.text('UTBMap.kext'), findsOneWidget);
    expect(find.text('USBToolBox.kext'), findsOneWidget);
    expect(find.text('已选中'), findsNWidgets(2));
    expect(_footerNextButton(tester).onPressed, isNotNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('未选择 USBToolBox 时可原地切换，下一步保持置灰', (tester) async {
    final service = ConfigService();
    final previousPath = service.utbMapPath;
    final previousKexts = service.configModel.kernel.kernelKexts
        .map((kext) => kext.copyWith())
        .toList();
    service.utbMapPath = null;
    service.removeKexts([ConfigKernel.USBToolBox, ConfigKernel.UTBMap]);
    addTearDown(() {
      service.utbMapPath = previousPath;
      service.configModel.kernel.kernelKexts = previousKexts;
    });

    await _pumpPage(tester);

    expect(find.text('切换 USB Tool Box'), findsOneWidget);
    expect(find.text('前往设置向导选择 USB 驱动'), findsNothing);
    expect(_footerNextButton(tester).onPressed, isNull);

    await tester.tap(find.text('切换 USB Tool Box'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(service.hasKext(ConfigKernel.USBToolBox), isTrue);
    expect(find.text('切换 USB Tool Box'), findsNothing);
    // 切换驱动不会自动生成 UTBMap，仍不能进入下一步。
    expect(_footerNextButton(tester).onPressed, isNull);
    // 等 Toast 自动关闭，避免留下未完成的定时器。
    await tester.pump(const Duration(seconds: 3));
    expect(tester.takeException(), isNull);
  });

  test('USB 定制完成需要 UTBMap 路径与两个 KEXT', () {
    final service = ConfigService();
    final previousPath = service.utbMapPath;
    final previousKexts = service.configModel.kernel.kernelKexts
        .map((kext) => kext.copyWith())
        .toList();
    addTearDown(() {
      service.utbMapPath = previousPath;
      service.configModel.kernel.kernelKexts = previousKexts;
    });

    service.utbMapPath = '/tmp/UTBMap.kext';
    service.removeKexts([ConfigKernel.USBToolBox, ConfigKernel.UTBMap]);
    expect(service.isUsbCustomized(), isFalse);

    service.addKexts([ConfigKernel.USBToolBox]);
    expect(service.isUsbCustomized(), isFalse);

    service.addKexts([ConfigKernel.UTBMap]);
    expect(service.isUsbCustomized(), isTrue);

    service.utbMapPath = null;
    expect(service.isUsbCustomized(), isFalse);
  });
}

ButtonStyleButton _footerNextButton(WidgetTester tester) {
  final finder = find
      .ancestor(
        of: find.textContaining('下一步'),
        matching: find.byWidgetPredicate((widget) => widget is FilledButton),
      )
      .first;
  return tester.widget<ButtonStyleButton>(finder);
}
