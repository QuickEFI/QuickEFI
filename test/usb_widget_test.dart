import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quickefi/pages/manual/widgets/connectivity/usb_widget.dart';
import 'package:quickefi/utils/app_design.dart';
import 'package:quickefi/utils/config/presets/platform_profiles/platform_code_registry.dart';
import 'package:quickefi/utils/config/presets/platform_profiles/platform_configs.dart';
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

  test('各平台预设默认注入 USBToolBox', () {
    for (final entry in PlatformCodeRegistry.codesByPlatform.entries) {
      for (final platform in entry.value.entries) {
        final codes = platform.value;
        if (codes.isEmpty) continue;
        final model = Configs().configsRepository.createWithPlatformCode(
              cpuType: entry.key,
              platformType: platform.key,
              platformCode: codes.first,
            );
        final bundlePaths =
            model.kernel.kernelKexts.map((kext) => kext.bundlePath).toSet();
        final label = '${entry.key.name}/${platform.key.name}';
        expect(
          bundlePaths,
          contains(ConfigKernel.USBToolBox.bundlePath),
          reason: '$label 默认未注入 USBToolBox',
        );
        expect(
          bundlePaths,
          isNot(contains(ConfigKernel.USBInjectAll.bundlePath)),
          reason: '$label 仍默认注入 USBInjectAll',
        );
      }
    }
  });
}
