import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quickefi/pages/manual/widgets/connectivity/usb_widget.dart';
import 'package:quickefi/utils/app_design.dart';
import 'package:quickefi/utils/config/presets/sections/config_kernel.dart';
import 'package:quickefi/utils/config/models/uefi/uefi_quirks.dart';

void main() {
  testWidgets('USB 定制入口在 USB 页可见', (tester) async {
    tester.view.physicalSize = const Size(1100, 800);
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
            padding: const EdgeInsets.all(24),
            child: USBWidget(
              onChanged: (_) {},
              usbDriverType: ConfigKernel.USBToolBox,
              uefiQuirks: UefiQuirks(),
              utbMapPath: '/tmp/UTBMap.kext',
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('USB 定制'), findsOneWidget);
    expect(find.text('打开 USB 定制'), findsOneWidget);
    expect(find.text('USB 注入方式'), findsOneWidget);
    expect(find.text('/tmp/UTBMap.kext'), findsWidgets);
    expect(tester.takeException(), isNull);
  });
}
