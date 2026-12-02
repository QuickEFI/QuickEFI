import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';
import 'package:quickefi/application/guide/guide_session.dart';
import 'package:quickefi/pages/guide/usb_page.dart';
import 'package:quickefi/utils/app_design.dart';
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
      child: MaterialApp(
        theme: buildAppMaterialTheme(
          accent: const Color(0xFF2F6BFF),
          brightness: Brightness.light,
        ),
        home: const UsbPage(autoScan: false),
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
    final directory = Directory.systemTemp.createTempSync('quickefi_usb_');
    final kext = Directory(p.join(directory.path, 'UTBMap.kext'))
      ..createSync(recursive: true);
    service.utbMapPath = kext.path;
    addTearDown(() {
      service.utbMapPath = previous;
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
    expect(tester.takeException(), isNull);
  });
}
