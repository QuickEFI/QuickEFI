import 'dart:io';

import 'package:fluent_ui/fluent_ui.dart' as fluent;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quickefi/pages/tools/hyperv_page.dart';
import 'package:quickefi/pages/tools/vmware_page.dart';
import 'package:quickefi/utils/app_design.dart';
import 'package:quickefi/utils/hyperv/hyperv_service.dart';
import 'package:quickefi/utils/update/github_releases.dart';
import 'package:quickefi/utils/vmware/vmware_service.dart';

class _FakeHyperVService extends HyperVService {
  _FakeHyperVService() : super(root: 'D:/quickefi-test/hyperv');

  @override
  Future<HyperVEnvironment> environment() async {
    return const HyperVEnvironment(
      elevated: true,
      featureState: 1,
      vmms: 'Running',
      moduleAvailable: true,
      switches: ['Default Switch', 'nat'],
      logicalCpus: 20,
      totalRamMb: 65536,
      os: 'Windows 11 Pro 10.0.26100',
    );
  }

  @override
  Future<List<HyperVVmInfo>> listVms() async {
    return const [
      HyperVVmInfo(
        name: 'macos-sequoia',
        id: 'a',
        state: 'Running',
        cpus: 8,
        generation: 2,
        memoryStartupMb: 16384,
        memoryAssignedMb: 16384,
        path: r'D:\vms\macos-sequoia',
        uptime: '00:10:00',
        notes: '',
        version: '10.0',
        status: 'OK',
      ),
      HyperVVmInfo(
        name: 'macos-sonoma',
        id: 'b',
        state: 'Off',
        cpus: 4,
        generation: 2,
        memoryStartupMb: 8192,
        memoryAssignedMb: 0,
        path: r'D:\vms\macos-sonoma',
        uptime: '',
        notes: '',
        version: '10.0',
        status: 'OK',
      ),
    ];
  }

  @override
  Future<HyperVEfiInstall?> installedEfi() async {
    return const HyperVEfiInstall(
      tag: '0.4.0',
      version: '0.4.0',
      directory: r'D:\quickefi\hyperv\efi\0.4.0',
      installedAt: '2026-02-25T16:01:40Z',
    );
  }

  @override
  Future<List<HyperVRecoveryMedia>> cachedRecoveries() async {
    return const [
      HyperVRecoveryMedia(
        label: 'macOS_Sequoia',
        directory: r'D:\quickefi\hyperv\recovery\macOS_Sequoia',
        sizeBytes: 700 * 1024 * 1024,
      ),
    ];
  }

  @override
  Future<List<File>> cachedIsos() async => const [];

  @override
  Future<HyperVEfiRelease> latestEfiRelease({bool refresh = false}) async {
    return const HyperVEfiRelease(
      tag: '0.4.0',
      name: 'v0.4.0',
      asset: GithubReleaseAsset(
        name: 'EFI-0.4.0-64-bit-RELEASE.zip',
        downloadUrl: 'https://example.com/efi.zip',
        size: 14408392,
      ),
    );
  }

  @override
  Future<HyperVVmSettings> settings(String name) async {
    return const HyperVVmSettings(
      vm: HyperVVmInfo(
        name: 'macos-sequoia',
        id: 'a',
        state: 'Off',
        cpus: 8,
        generation: 2,
        memoryStartupMb: 16384,
        memoryAssignedMb: 0,
        path: r'D:\vms\macos-sequoia',
        uptime: '',
        notes: '',
        version: '10.0',
        status: 'OK',
      ),
      cpus: 8,
      memoryMb: 16384,
      dynamicMemory: false,
      secureBoot: false,
      checkpointsEnabled: false,
      autoStart: 'Nothing',
      autoStop: 'TurnOff',
      disks: [
        HyperVDiskInfo(
          path: r'D:\vms\macos-sequoia\EFI.vhdx',
          controllerType: 'SCSI',
          controllerNumber: 0,
          controllerLocation: 0,
        ),
        HyperVDiskInfo(
          path: r'D:\vms\macos-sequoia\macos-sequoia.vhdx',
          controllerType: 'SCSI',
          controllerNumber: 0,
          controllerLocation: 1,
        ),
      ],
      adapters: [
        HyperVNetworkAdapter(
          name: 'Network Adapter',
          switchName: 'Default Switch',
          macAddress: '00155D000001',
          status: 'OK',
        ),
      ],
      dvdPath: '',
      snapshots: [],
      integration: [],
    );
  }
}

class _FakeVmwareService extends VmwareService {
  _FakeVmwareService() : super(root: 'D:/quickefi-test/vmware');

  @override
  Future<VmwareInstall?> detectInstall() async {
    return const VmwareInstall(
      product: 'Workstation',
      version: '25.0.1',
      build: '25219725',
      installDir: r'C:\Program Files (x86)\VMware\VMware Workstation',
      cpuVendor: 'GenuineIntel',
      cpuName: 'Intel Core i7-9700K',
    );
  }

  @override
  Future<UnlockerInstall?> installedUnlocker() async => null;

  @override
  Future<UnlockerRelease> latestUnlockerRelease({bool refresh = false}) async {
    return const UnlockerRelease(
      tag: 'v4.2.8',
      name: 'Unlocker 4.2.8',
      asset: GithubReleaseAsset(
        name: 'unlocker428.zip',
        downloadUrl: 'https://example.com/unlocker.zip',
        size: 24748614,
      ),
    );
  }

  @override
  Future<List<VmwareVmInfo>> listVms({VmwareInstall? install}) async {
    return const [
      VmwareVmInfo(
        name: 'macos-sequoia',
        vmxPath: r'D:\vms\macos-sequoia\macos-sequoia.vmx',
        directory: r'D:\vms\macos-sequoia',
        state: 'stopped',
        guestOs: 'darwin24-64',
        model: 'MacBookPro15,1',
        boardId: 'Mac-937A206F2EE63C01',
        cpus: 6,
        coresPerSocket: 2,
        memoryMb: 12288,
        diskFile: r'D:\vms\macos-sequoia\macos-sequoia.vmdk',
        diskSizeGb: 80,
        networkType: 'nat',
        hasSound: true,
        hasUsb: true,
        syncTime: true,
        installerFile: 'installer.vmdk',
        installerIsCdrom: false,
        toolsFile: '',
        hardwareVersion: '19',
        modified: null,
      ),
    ];
  }

  @override
  Future<List<File>> cachedImages() async => const [];
}

void main() {
  Future<void> pumpPage(
    WidgetTester tester,
    Widget page, {
    Size size = const Size(1400, 1000),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      fluent.FluentApp(
        home: Theme(
          data: buildAppMaterialTheme(
            accent: const Color(0xFF2F6BFF),
            brightness: Brightness.light,
          ),
          child: page,
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(tester.takeException(), isNull);
  }

  testWidgets('HyperMac 页面在 800/1400 宽度下无溢出', (tester) async {
    final controller = HyperMacController(
      service: _FakeHyperVService(),
      autoRefresh: false,
    );
    addTearDown(controller.dispose);

    for (final size in const [Size(800, 1000), Size(1400, 1000)]) {
      await pumpPage(
        tester,
        HyperMacPage(controller: controller),
        size: size,
      );

      await tester.tap(find.text('环境与安装介质'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      await tester.tap(find.text('关于 HyperMac'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      await tester.tap(find.text('虚拟机'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('HyperMac 新建与设置对话框可打开', (tester) async {
    for (final size in const [Size(800, 1000), Size(1400, 1000)]) {
      final controller = HyperMacController(
        service: _FakeHyperVService(),
        autoRefresh: false,
      );
      addTearDown(controller.dispose);
      await pumpPage(
        tester,
        HyperMacPage(controller: controller),
        size: size,
      );

      await tester.tap(find.text('新建虚拟机').first);
      await tester.pumpAndSettle();
      expect(find.text('新建 Hyper-V 虚拟机'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('取消').last);
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('设置').first);
      await tester.pumpAndSettle();
      expect(find.textContaining('设置'), findsWidgets);
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('关闭').last);
      await tester.pumpAndSettle();
    }
  });

  testWidgets('VMwareOS 页面在 800/1400 宽度下无溢出', (tester) async {
    final controller = VMwareOsController(
      service: _FakeVmwareService(),
      autoRefresh: false,
    );
    addTearDown(controller.dispose);

    for (final size in const [Size(800, 1000), Size(1400, 1000)]) {
      await pumpPage(
        tester,
        VMwareOsPage(controller: controller),
        size: size,
      );

      await tester.tap(find.text('解锁与环境'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      await tester.tap(find.text('关于 VMwareOS'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      await tester.tap(find.text('虚拟机'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('VMwareOS 新建与设置对话框可打开', (tester) async {
    for (final size in const [Size(800, 1000), Size(1400, 1000)]) {
      final controller = VMwareOsController(
        service: _FakeVmwareService(),
        autoRefresh: false,
      );
      addTearDown(controller.dispose);
      await pumpPage(
        tester,
        VMwareOsPage(controller: controller),
        size: size,
      );

      await tester.tap(find.text('新建虚拟机').first);
      await tester.pumpAndSettle();
      expect(find.text('新建 VMware macOS 虚拟机'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('取消').last);
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('设置').first);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('关闭').last);
      await tester.pumpAndSettle();
    }
  });
}
