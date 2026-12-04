import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:quickefi/utils/update/github_releases.dart';
import 'package:quickefi/utils/vmware/vmware_service.dart';

void main() {
  group('VMX 解析与生成', () {
    test('解析注释、引号与多余空白', () {
      const text = '''
# comment
.encoding = "UTF-8"
displayName = "macOS 15"
memsize = "8192"
sata0:0.fileName = "macos.vmdk"
sound.present = "TRUE"
''';
      final keys = VmwareService.parseVmx(text);
      expect(keys['.encoding'], 'UTF-8');
      expect(keys['displayName'], 'macOS 15');
      expect(keys['memsize'], '8192');
      expect(keys['sata0:0.fileName'], 'macos.vmdk');
      expect(keys['sound.present'], 'TRUE');
      expect(keys.containsKey('# comment'), isFalse);
    });

    test('buildVmxKeys 写入解锁模板必需项', () {
      final keys = VmwareService.buildVmxKeys(
        name: 'macos',
        guestOs: 'darwin24-64',
        model: 'MacBookPro15,1',
        boardId: 'Mac-937A206F2EE63C01',
        cpus: 8,
        coresPerSocket: 2,
        memoryMb: 16384,
        diskFileName: 'macos.vmdk',
        network: 'nat',
        sound: true,
        usb: true,
        syncTime: true,
        amdHost: false,
        installerName: 'installer.vmdk',
        installerCdrom: false,
        toolsIso: r'D:\Quickefi\vmware\unlocker\current\iso\darwin.iso',
      );
      expect(keys['guestOS'], 'darwin24-64');
      expect(keys['hw.model'], 'MacBookPro15,1');
      expect(keys['board-id'], 'Mac-937A206F2EE63C01');
      expect(keys['smc.present'], 'TRUE');
      expect(keys['firmware'], 'efi');
      expect(keys['numvcpus'], '8');
      expect(keys['cpuid.coresPerSocket'], '2');
      expect(keys['sata0:0.fileName'], 'macos.vmdk');
      expect(keys['sata0:1.fileName'], 'installer.vmdk');
      expect(keys['sata0:1.deviceType'], 'disk');
      expect(keys['sata0:2.deviceType'], 'cdrom-image');
      expect(keys['ethernet0.virtualDev'], 'vmxnet3');
      expect(keys['featMask.vm.cpuid.AVX2'], 'Min:1');
      expect(keys.containsKey('cpuid.0.0.ebx'), isFalse);
    });

    test('AMD 主机写入 CPUID 伪装，旧系统不限制 AVX2', () {
      final keys = VmwareService.buildVmxKeys(
        name: 'macos',
        guestOs: 'darwin19-64',
        model: 'MacBookPro15,1',
        boardId: 'Mac-937A206F2EE63C01',
        cpus: 4,
        coresPerSocket: 2,
        memoryMb: 8192,
        diskFileName: 'macos.vmdk',
        network: 'bridged',
        sound: false,
        usb: false,
        syncTime: false,
        amdHost: true,
        installerName: '',
        installerCdrom: false,
        toolsIso: '',
      );
      expect(keys['cpuid.0.0.ebx'], isNotEmpty);
      expect(keys['featMask.vm.cpuid.FAMILY'], 'Val:0x6');
      expect(keys.containsKey('featMask.vm.cpuid.AVX2'), isFalse);
      expect(keys['sound.present'], 'FALSE');
      expect(keys['usb_xhci.present'], 'FALSE');
      expect(keys['ethernet0.connectionType'], 'bridged');
      expect(keys.containsKey('sata0:1.present'), isFalse);
      expect(keys.containsKey('sata0:2.present'), isFalse);
    });

    test('renderVmx 生成可再次解析的文本', () {
      final keys = {
        '.encoding': 'UTF-8',
        'displayName': 'macOS 15',
        'memsize': '8192',
      };
      final text = VmwareService.renderVmx(keys);
      expect(text, contains('displayName = "macOS 15"'));
      expect(VmwareService.parseVmx(text)['memsize'], '8192');
    });
  });

  group('读取虚拟机', () {
    test('解析 VMX、磁盘容量与运行状态', () async {
      final temp = Directory.systemTemp.createTempSync('quickefi-vmw-test');
      addTearDown(() => temp.deleteSync(recursive: true));
      final service = VmwareService(root: temp.path);
      final dir = Directory(p.join(temp.path, 'vms', 'macos-sequoia'));
      await dir.create(recursive: true);
      final vmx = File(p.join(dir.path, 'macos-sequoia.vmx'));
      await vmx.writeAsString('''
.encoding = "UTF-8"
displayName = "macOS Sequoia"
guestOS = "darwin24-64"
hw.model = "MacBookPro15,1"
board-id = "Mac-937A206F2EE63C01"
numvcpus = "6"
cpuid.coresPerSocket = "2"
memsize = "12288"
sata0:0.fileName = "macos-sequoia.vmdk"
sata0:1.fileName = "installer.vmdk"
sata0:1.deviceType = "disk"
sata0:2.fileName = "darwin.iso"
sata0:2.deviceType = "cdrom-image"
ethernet0.present = "TRUE"
ethernet0.connectionType = "nat"
sound.present = "TRUE"
usb_xhci.present = "FALSE"
tools.syncTime = "FALSE"
virtualHW.version = "19"
''');
      // 16,777,216 sectors * 512 = 8 GiB
      await File(p.join(dir.path, 'macos-sequoia.vmdk')).writeAsString(
        '# Disk DescriptorFile\nRW 16777216 SPARSE "macos-sequoia.vmdk"\n',
      );

      final stopped = await service.readVm(vmx.path);
      expect(stopped, isNotNull);
      expect(stopped!.name, 'macOS Sequoia');
      expect(stopped.cpus, 6);
      expect(stopped.memoryMb, 12288);
      expect(stopped.memoryLabel, '12 GB');
      expect(stopped.diskSizeGb, 8);
      expect(stopped.guestLabel, 'macOS 15 Sequoia');
      expect(stopped.installerIsCdrom, isFalse);
      expect(stopped.toolsFile, 'darwin.iso');
      expect(stopped.hasSound, isTrue);
      expect(stopped.hasUsb, isFalse);
      expect(stopped.syncTime, isFalse);
      expect(stopped.isRunning, isFalse);

      final running = await service.readVm(
        vmx.path,
        running: {p.normalize(vmx.path).toLowerCase()},
      );
      expect(running!.isRunning, isTrue);
      expect(running.stateLabel, '运行中');
    });
  });

  test('pickAsset 选择 unlocker zip', () {
    final release = GithubReleaseInfo(
      tag: 'v4.2.8',
      name: 'Unlocker 4.2.8',
      publishedAt: null,
      assets: const [
        GithubReleaseAsset(
          name: 'unlocker428.tgz',
          downloadUrl: 'https://example.com/a.tgz',
          size: 1,
        ),
        GithubReleaseAsset(
          name: 'unlocker428.zip',
          downloadUrl: 'https://example.com/b.zip',
          size: 2,
        ),
      ],
    );
    expect(VmwareService.pickAsset(release)?.name, 'unlocker428.zip');
  });

  test('VmwareInstall 识别 AMD 主机与可执行文件路径', () {
    final install = VmwareInstall.fromJson({
      'product': 'Workstation',
      'version': '25.0.1',
      'build': '25219725',
      'path': r'C:\Program Files (x86)\VMware\VMware Workstation',
      'cpuVendor': 'AuthenticAMD',
      'cpuName': 'AMD Ryzen 9 9900X',
    });
    expect(install.valid, isTrue);
    expect(install.isPlayer, isFalse);
    expect(install.isAmdHost, isTrue);
    expect(install.vmrunPath, contains('vmrun.exe'));
    expect(install.label, 'Workstation 25.0.1');
  });

  test('cachedImages 收集 dmg 与 iso', () async {
    final temp = Directory.systemTemp.createTempSync('quickefi-vmw-media');
    addTearDown(() => temp.deleteSync(recursive: true));
    final service = VmwareService(root: temp.path);
    final media = Directory(p.join(temp.path, 'media'));
    await media.create(recursive: true);
    await File(p.join(media.path, 'BaseSystem.dmg')).writeAsBytes([1]);
    await File(p.join(media.path, 'tools.iso')).writeAsBytes([2]);
    await File(p.join(media.path, 'readme.txt')).writeAsString('x');

    final images = await service.cachedImages();
    expect(images.map((file) => p.basename(file.path)), [
      'BaseSystem.dmg',
      'tools.iso',
    ]);
  });

  test('importVmx 记录外部虚拟机并去重', () async {
    final temp = Directory.systemTemp.createTempSync('quickefi-vmw-import');
    addTearDown(() => temp.deleteSync(recursive: true));
    final service = VmwareService(root: temp.path);
    final external = File(p.join(temp.path, 'external', 'other.vmx'));
    await external.parent.create(recursive: true);
    await external.writeAsString('displayName = "other"\n');

    await service.importVmx(external.path);
    await service.importVmx(external.path);
    final vms = await service.listVms();
    expect(vms.length, 1);
    expect(vms.single.name, 'other');
  });
}
