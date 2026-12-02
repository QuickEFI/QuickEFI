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

  test('Noot 系列驱动使用 ChefKiss 仓库地址', () {
    expect(
        ConfigKernel.NootRX.url, contains('git.chefkiss.dev/AppleHax/NootRX'));
    expect(
      ConfigKernel.NootedRed.url,
      contains('git.chefkiss.dev/AppleHax/NootedRed'),
    );
  });

  test('Noot 系列驱动的更新源指向 ChefKiss', () async {
    final nootRx = KextUpdateCatalog.entries.firstWhere(
      (entry) => entry.id == 'NootRX',
    );
    expect(nootRx.host, 'https://git.chefkiss.dev');
    expect(nootRx.owner, 'AppleHax');
    expect(nootRx.isRolling, isTrue);
    expect(nootRx.packageUrl, contains('/api/packages/AppleHax/generic/'));

    final release = await OcKextUpdateService()
        .fetchLatestKextRelease(nootRx, UpdateMirror.auto);
    expect(release, isNotNull);
    expect(release!.version, 'nightly');
    expect(release.assets.single.downloadUrl, nootRx.packageUrl);

    final nootedRed = KextUpdateCatalog.entries.firstWhere(
      (entry) => entry.id == 'NootedRed',
    );
    expect(nootedRed.host, 'https://git.chefkiss.dev');
    expect(nootedRed.isRolling, isFalse);
    expect(
        nootedRed.releasesUrl, contains('git.chefkiss.dev/AppleHax/NootedRed'));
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
