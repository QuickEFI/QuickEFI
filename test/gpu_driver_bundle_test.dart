import 'dart:io';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:quickefi/utils/config/models/kernel/kernel_kext.dart';
import 'package:quickefi/utils/config/presets/sections/config_kext_groups.dart';
import 'package:quickefi/utils/config/presets/sections/config_kernel.dart';
import 'package:quickefi/utils/update/kext_update_catalog.dart';
import 'package:quickefi/utils/update/oc_kext_update_service.dart';
import 'package:quickefi/utils/update/update_mirror.dart';
import 'package:quickefi/utils/update/update_release.dart';

void main() {
  final amdDrivers = <String, KernelKext>{
    'GarnetPCIBarCompat': ConfigKernel.GarnetPCIBarCompat,
    'NootedRed': ConfigKernel.NootedRed,
    'NootRX': ConfigKernel.NootRX,
  };

  test('AMD 显卡驱动定义包含来源、用途与注意事项', () {
    for (final entry in amdDrivers.entries) {
      final kext = entry.value;
      expect(kext.bundlePath, '${entry.key}.kext');
      expect(kext.executablePath, isNotEmpty, reason: '${entry.key} 缺少可执行文件路径');
      expect(kext.url, isNotEmpty, reason: '${entry.key} 缺少来源地址');
      expect(kext.function, isNotEmpty, reason: '${entry.key} 缺少用途说明');
      expect(
        kext.note.where((note) => note.trim().isNotEmpty),
        isNotEmpty,
        reason: '${entry.key} 缺少注意事项',
      );
    }
  });

  test('Noot 系列驱动使用 GitHub 上游仓库地址', () {
    expect(
      ConfigKernel.NootRX.url,
      'https://github.com/ChefKissInc/NootRX',
    );
    expect(
      ConfigKernel.NootedRed.url,
      'https://github.com/ChefKissInc/NootedRed',
    );
  });

  test('Noot 系列驱动的更新源指向 GitHub，不再依赖需人机验证的站点', () async {
    for (final id in ['NootRX', 'NootedRed']) {
      final entry = KextUpdateCatalog.entries.firstWhere((e) => e.id == id);
      expect(entry.isGithub, isTrue, reason: '$id 应使用 GitHub 源');
      expect(entry.host, KextUpdateEntry.githubHost);
      expect(entry.owner, 'ChefKissInc');
      expect(entry.isRolling, isFalse);
      expect(entry.releasesUrl, startsWith('https://github.com/ChefKissInc/'));
    }

    final nootedRed = KextUpdateCatalog.entries.firstWhere(
      (entry) => entry.id == 'NootedRed',
    );
    expect(nootedRed.releasesUrl, contains('NootedRed/releases'));
  });

  test('Generic 包（rolling）仍可构造出 nightly 发布记录', () async {
    const rolling = KextUpdateEntry(
      id: 'RollingDemo',
      owner: 'owner',
      repo: 'demo',
      host: 'https://git.example.com',
      packageUrl:
          'https://git.example.com/api/packages/owner/generic/demo/nightly/Artifacts.zip',
      bundles: ['Demo'],
      group: KextUpdateCatalog.groupOther,
    );
    expect(rolling.isRolling, isTrue);

    final release =
        await OcKextUpdateService().fetchLatestKextRelease(rolling, UpdateMirror.auto);
    expect(release, isNotNull);
    expect(release!.version, 'nightly');
    expect(release.assets.single.name, 'Artifacts.zip');
    expect(release.assets.single.downloadUrl, rolling.packageUrl);
  });

  test('NootedRed 发布只选 RELEASE 包，排除 DEBUG 与 RESEARCH_RELEASE', () {
    final release = UpdateRelease.fromJson({
      'tag_name': 'v0.8.10',
      'assets': [
        {
          'name': 'NootedRed-0.8.10-DEBUG.zip',
          'browser_download_url': 'https://example.com/debug.zip',
          'size': 1056120,
        },
        {
          'name': 'NootedRed-0.8.10-RESEARCH_RELEASE.zip',
          'browser_download_url': 'https://example.com/research.zip',
          'size': 1027547,
        },
        {
          'name': 'NootedRed-0.8.10-RELEASE.zip',
          'browser_download_url': 'https://example.com/release.zip',
          'size': 1257970,
        },
      ],
    });

    final assets = release.kextAssets;
    expect(assets, hasLength(1));
    expect(assets.single.name, 'NootedRed-0.8.10-RELEASE.zip');
    expect(assets.single.downloadUrl, 'https://example.com/release.zip');
  });

  test('Garnet 兼容驱动只在 macOS 26 及以上加载', () {
    expect(ConfigKernel.GarnetPCIBarCompat.minKernel, '25.0.0');
    expect(
      ConfigKernel.GarnetPCIBarCompat.note.join(' '),
      contains('Full-BAR'),
    );
    expect(
      ConfigKernel.GarnetPCIBarCompat.note.join(' '),
      contains('Garnet.app'),
    );
  });

  test('Garnet 与 NootedRed 已注册到显卡驱动分组', () {
    expect(
      ConfigKextGroups.garnet.kexts.map((kext) => kext.bundlePath),
      contains(ConfigKernel.GarnetPCIBarCompat.bundlePath),
    );
    expect(
      ConfigKextGroups.nootedRed.kexts.map((kext) => kext.bundlePath),
      contains(ConfigKernel.NootedRed.bundlePath),
    );
    expect(ConfigKextGroups.graphicsGroups, contains(ConfigKextGroups.garnet));
  });

  test('三个驱动均已预制到 assets/kexts 且包含完整 Bundle', () async {
    for (final entry in amdDrivers.entries) {
      final kext = entry.value;
      final zipFile = File(p.join('assets', 'kexts', '${kext.bundlePath}.zip'));
      expect(zipFile.existsSync(), isTrue, reason: '缺少 ${zipFile.path}');

      final archive = ZipDecoder().decodeBytes(await zipFile.readAsBytes());
      final files = archive
          .where((file) => file.isFile)
          .map((file) => file.name.replaceAll('\\', '/'))
          .toList();

      expect(files, contains('${kext.bundlePath}/Contents/Info.plist'));
      expect(files, contains('${kext.bundlePath}/${kext.executablePath}'));

      if (entry.key == 'GarnetPCIBarCompat') continue;
      final infoFile = archive.files.firstWhere(
        (file) =>
            file.name.replaceAll('\\', '/') ==
            '${kext.bundlePath}/Contents/Info.plist',
      );
      final info = String.fromCharCodes(infoFile.content as List<int>);
      expect(
        info,
        contains('as.vit9696.Lilu'),
        reason: '${kext.bundlePath} 依赖 Lilu，配置生成时需要一并加入',
      );
    }
  });
}
