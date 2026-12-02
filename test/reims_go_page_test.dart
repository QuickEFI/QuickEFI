import 'dart:io';

import 'package:fluent_ui/fluent_ui.dart' as f;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quickefi/pages/tools/reims_go_page.dart';
import 'package:quickefi/utils/app_design.dart';
import 'package:quickefi/utils/reims/reims_go_service.dart';

class _FakeController extends ReimsGoController {
  _FakeController({required super.service});

  @override
  Future<void> refresh({bool includeDoctor = false}) async {
    loading = false;
    notifyListeners();
  }

  @override
  Future<void> loadLatestRelease({bool refresh = false}) async {}
}

void main() {
  testWidgets('Reims-Go 三个 Tab 在 800/1400 宽度下无溢出', (tester) async {
    final controller = ReimsGoController(
      service: ReimsGoService(
        exePath: 'D:/quickefi-test/not-installed/reims-go.exe',
        dataRoot: 'D:/quickefi-test/not-installed/data',
      ),
    );
    addTearDown(controller.dispose);

    for (final size in const [Size(800, 1000), Size(1400, 1000)]) {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        f.FluentApp(
          home: Theme(
            data: buildAppMaterialTheme(
              accent: const Color(0xFF2F6BFF),
              brightness: Brightness.light,
            ),
            child: ReimsGoPage(controller: controller),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(tester.takeException(), isNull);

      await tester.tap(find.text('安装部署'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      await tester.tap(find.text('关于 Reims-Go'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('已安装状态下镜像与安装页无溢出', (tester) async {
    final temp = Directory.systemTemp.createTempSync('quickefi-reims-test');
    addTearDown(() => temp.deleteSync(recursive: true));
    final exe = File('${temp.path}${Platform.pathSeparator}reims-go.exe')
      ..writeAsBytesSync([0]);
    final controller = _FakeController(
      service: ReimsGoService(
        exePath: exe.path,
        dataRoot: '${temp.path}${Platform.pathSeparator}data',
      ),
    );
    addTearDown(controller.dispose);
    controller
      ..clientVersion = '0.2.11'
      ..runtimes = const [
        ReimsInstalledRuntime(
          commit: '3731afd-p3',
          kind: 'reims-vgpu',
          qemuVersion: '10.0.2',
          directory: 'D:/reims/runtimes/3731afd-p3',
          active: true,
        ),
      ]
      ..vms = const [
        ReimsVmInfo(
          name: 'macos-tahoe',
          driverId: 'builtin.driver.reims-macos',
          state: 'running',
          cpus: 8,
          memory: '16G',
          diskSummary: '128G',
          directory: 'D:/reims/vms/macos-tahoe',
          pid: 1234,
          sshPort: 2222,
        ),
        ReimsVmInfo(
          name: 'macos-sequoia',
          driverId: 'builtin.driver.reims-macos',
          state: 'stopped',
          cpus: 4,
          memory: '8G',
          diskSummary: '64G',
          directory: 'D:/reims/vms/macos-sequoia',
          pid: null,
          sshPort: 0,
        ),
      ]
      ..availableRuntimes = const [
        ReimsRuntimeRelease(
          commit: '3731afd-p4',
          channel: 'alpha',
          publishedAt: '2026-12-01',
          size: '1.3 GB',
          installed: false,
        ),
      ]
      ..doctor = const ReimsDoctorReport(
        os: 'windows',
        arch: 'amd64',
        logicalCpus: 20,
        physicalCores: 12,
        totalRamGb: 64,
        availRamGb: 48,
        freeDiskGb: 260.5,
        whpx: 'ready',
        gpus: [
          ReimsGpuInfo(
            name: 'NVIDIA GeForce RTX 5060',
            kind: 'discrete',
            compatibility: 'supported',
            driverVersion: '32.0.1692',
            vulkanVersion: '1.4.351',
          ),
        ],
        dataRoot: 'D:/reims',
        runtimeCommit: '3731afd-p3',
      );

    for (final size in const [Size(800, 1000), Size(1400, 1000)]) {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        f.FluentApp(
          home: Theme(
            data: buildAppMaterialTheme(
              accent: const Color(0xFF2F6BFF),
              brightness: Brightness.light,
            ),
            child: ReimsGoPage(controller: controller),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(tester.takeException(), isNull);

      await tester.tap(find.text('安装部署'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }
  });
}
