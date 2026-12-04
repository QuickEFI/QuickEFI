import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:quickefi/utils/hyperv/hyperv_service.dart';
import 'package:quickefi/utils/update/github_releases.dart';

void main() {
  group('HyperVEnvironment', () {
    test('解析环境 JSON 并计算默认交换机', () {
      final env = HyperVEnvironment.fromJson({
        'elevated': true,
        'feature': 1,
        'vmms': 'Running',
        'module': true,
        'switches': ['nat', 'Default Switch'],
        'cpus': 20,
        'ramMb': 65536,
        'os': 'Windows 11 Pro 10.0.26100',
      });
      expect(env.elevated, isTrue);
      expect(env.featureEnabled, isTrue);
      expect(env.ready, isTrue);
      expect(env.defaultSwitch, 'Default Switch');
      expect(env.featureLabel, '已启用');
    });

    test('功能缺失时就绪判断为 false', () {
      final env = HyperVEnvironment.fromJson({
        'feature': 3,
        'vmms': 'missing',
        'module': false,
        'switches': const <String>[],
      });
      expect(env.featureAbsent, isTrue);
      expect(env.vmmsRunning, isFalse);
      expect(env.ready, isFalse);
      expect(env.defaultSwitch, '');
    });
  });

  group('HyperVVmInfo', () {
    test('解析 Get-VM 摘要并生成中文状态', () {
      final vm = HyperVVmInfo.fromJson({
        'name': 'macos-sequoia',
        'id': '7f3a',
        'state': 'Running',
        'cpus': 8,
        'generation': 2,
        'memoryStartupMb': 8192,
        'memoryAssignedMb': 0,
        'path': r'D:\VMs\macos-sequoia',
        'uptime': '01:02:03',
        'notes': '',
        'version': '10.0',
        'status': 'Operating normally',
      });
      expect(vm.name, 'macos-sequoia');
      expect(vm.isRunning, isTrue);
      expect(vm.stateLabel, '运行中');
      expect(vm.memoryLabel, '8 GB');
      expect(vm.generation, 2);
    });

    test('已保存状态与内存显示', () {
      final vm = HyperVVmInfo.fromJson({
        'name': 'old',
        'state': 'Saved',
        'memoryStartupMb': 6144,
      });
      expect(vm.isSaved, isTrue);
      expect(vm.stateLabel, '已保存');
      expect(vm.memoryLabel, '6 GB');
    });
  });

  test('parseVmList 忽略无效条目', () {
    final vms = HyperVService.parseVmList({
      'ok': true,
      'vms': [
        {'name': 'a', 'state': 'Off'},
        {'name': ''},
        {'state': 'Off'},
      ],
    });
    expect(vms.length, 1);
    expect(vms.first.name, 'a');
    expect(vms.first.isRunning, isFalse);
  });

  test('HyperVVmSettings 解析磁盘与检查点', () {
    final settings = HyperVVmSettings.fromJson({
      'vm': {'name': 'macos', 'state': 'Off', 'cpus': 4},
      'cpus': 6,
      'memoryMb': 12288,
      'dynamicMemory': false,
      'secureBoot': 'Off',
      'checkpoints': true,
      'autoStart': 'Nothing',
      'autoStop': 'TurnOff',
      'disks': [
        {'path': r'D:\vms\macos\EFI.vhdx', 'controllerType': 'SCSI'},
        {'path': r'D:\vms\macos\macos.vhdx', 'controllerType': 'SCSI'},
      ],
      'adapters': [
        {'name': 'Network Adapter', 'switch': 'Default Switch'},
      ],
      'dvdPath': r'D:\iso\installer.iso',
      'snapshots': [
        {'name': 'clean', 'type': 'Standard'},
      ],
      'integration': [
        {'name': 'Heartbeat', 'enabled': true, 'status': 'OK'},
      ],
    });
    expect(settings.cpus, 6);
    expect(settings.memoryMb, 12288);
    expect(settings.secureBoot, isFalse);
    expect(settings.checkpointsEnabled, isTrue);
    expect(settings.efiDisk?.fileName, 'EFI.vhdx');
    expect(settings.dataDisk?.fileName, 'macos.vhdx');
    expect(settings.switchName, 'Default Switch');
    expect(settings.snapshots.single.name, 'clean');
    expect(settings.integration.single.enabled, isTrue);
  });

  group('EFI 发布选择', () {
    GithubReleaseInfo release(List<String> names, {String tag = '0.4.0'}) {
      return GithubReleaseInfo(
        tag: tag,
        name: 'v$tag',
        publishedAt: '2026-02-25T16:01:40Z',
        assets: [
          for (final name in names)
            GithubReleaseAsset(
              name: name,
              downloadUrl: 'https://example.com/$name',
              size: 1024,
            ),
        ],
      );
    }

    test('优先正式 64 位包，跳过 legacy/32 位', () {
      final asset = HyperVService.pickEfiAsset(
        release([
          'EFI-0.4.0-legacy-32-bit-RELEASE.zip',
          'EFI-0.4.0-64-bit-DEBUG.zip',
          'EFI-0.4.0-64-bit-RELEASE.zip',
        ]),
      );
      expect(asset?.name, 'EFI-0.4.0-64-bit-RELEASE.zip');
    });

    test('只有 DEBUG 包时回退到 DEBUG', () {
      final asset = HyperVService.pickEfiAsset(
        release(['EFI-0.4.0-64-bit-DEBUG.zip']),
      );
      expect(asset?.name, 'EFI-0.4.0-64-bit-DEBUG.zip');
    });

    test('没有 64 位包时返回 null', () {
      final asset = HyperVService.pickEfiAsset(
        release(['EFI-0.4.0-legacy-32-bit-RELEASE.zip']),
      );
      expect(asset, isNull);
    });
  });

  test('downloadCandidates 去重并保留直连', () {
    final urls = HyperVService.downloadCandidates(
      'https://github.com/x/y.zip',
    );
    expect(urls.first, 'https://github.com/x/y.zip');
    expect(urls.toSet().length, urls.length);
    expect(urls.length, greaterThan(1));
  });

  test('formatBytes 使用 MB/GB', () {
    expect(HyperVService.formatBytes(0), '0 MB');
    expect(HyperVService.formatBytes(512 * 1024), '1 MB');
    expect(HyperVService.formatBytes(2 * 1024 * 1024 * 1024), '2.0 GB');
  });

  test('installedEfi 在缺少 EFI 结构时返回 null', () async {
    final temp = Directory.systemTemp.createTempSync('quickefi-hv-test');
    addTearDown(() => temp.deleteSync(recursive: true));
    final service = HyperVService(root: temp.path);
    expect(await service.installedEfi(), isNull);

    final efiDir = Directory(p.join(temp.path, 'efi', '0.4.0'));
    await Directory(p.join(efiDir.path, 'EFI', 'BOOT')).create(recursive: true);
    await File(p.join(efiDir.path, 'EFI', 'BOOT', 'BOOTx64.efi'))
        .writeAsBytes([0]);
    final install = await service.installedEfi();
    expect(install, isNotNull);
    expect(install!.tag, '0.4.0');
  });

  test('importRecoveryDmg 复制 BaseSystem.dmg 与 chunklist', () async {
    final temp = Directory.systemTemp.createTempSync('quickefi-hv-dmg');
    addTearDown(() => temp.deleteSync(recursive: true));
    final service = HyperVService(root: temp.path);
    final dmg = File(p.join(temp.path, 'BaseSystem.dmg'));
    await dmg.writeAsBytes(List<int>.filled(64, 7));
    await File('${dmg.path}.chunklist').writeAsString('chunk');

    final media = await service.importRecoveryDmg(dmg, label: 'test-recovery');
    expect(await File(p.join(media.directory, 'BaseSystem.dmg')).exists(),
        isTrue);
    expect(
      await File(p.join(media.directory, 'BaseSystem.chunklist')).exists(),
      isTrue,
    );
    final cached = await service.cachedRecoveries();
    expect(cached.single.label, 'test-recovery');
    expect(cached.single.sizeBytes, greaterThan(0));
  });

  test('importIso 复制到媒体目录并去重', () async {
    final temp = Directory.systemTemp.createTempSync('quickefi-hv-iso');
    addTearDown(() => temp.deleteSync(recursive: true));
    final service = HyperVService(root: temp.path);
    final iso = File(p.join(temp.path, 'tools.iso'));
    await iso.writeAsBytes(utf8.encode('iso-data'));

    final imported = await service.importIso(iso);
    expect(imported.path, p.join(temp.path, 'media', 'tools.iso'));
    expect(await imported.readAsString(), 'iso-data');
    expect((await service.cachedIsos()).single.path, imported.path);
  });
}
