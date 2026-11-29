import 'dart:io';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:rapidefi/utils/update/kext_package_tools.dart';
import 'package:rapidefi/utils/update/update_release.dart';

void main() {
  test('Kext 重新打包保留 Bundle 根目录并可解压识别', () async {
    final root = await Directory.systemTemp.createTemp('rapidefi_kext_');
    final bundleDir = Directory(p.join(root.path, 'work', 'Lilu.kext'));
    await Directory(p.join(bundleDir.path, 'Contents', 'MacOS'))
        .create(recursive: true);
    await File(p.join(bundleDir.path, 'Contents', 'Info.plist'))
        .writeAsString('<plist><dict/></plist>');
    await File(p.join(bundleDir.path, 'Contents', 'MacOS', 'Lilu'))
        .writeAsBytes([0xCA, 0xFE]);

    final zipPath = p.join(root.path, 'out', 'Lilu.kext.zip');
    await KextPackageTools.zipKextDirectory(bundleDir, 'Lilu', zipPath);

    final archive = ZipDecoder().decodeBytes(
      await File(zipPath).readAsBytes(),
    );
    final names = archive
        .where((file) => file.isFile)
        .map((file) => file.name.replaceAll('\\', '/'))
        .toList();
    expect(names, contains('Lilu.kext/Contents/Info.plist'));
    expect(names, contains('Lilu.kext/Contents/MacOS/Lilu'));

    final extractDir = Directory(p.join(root.path, 'extract'));
    await KextPackageTools.extractZip(File(zipPath), extractDir);
    final found = KextPackageTools.collectKextDirectories(
      [extractDir],
      ['Lilu'],
    );
    expect(found['Lilu'], isNotNull);
    expect(
      File(p.join(found['Lilu']!.path, 'Contents', 'Info.plist')).existsSync(),
      isTrue,
    );

    expect(KextPackageTools.safeOutputPath(root.path, '../evil.txt'), isNull);

    await root.delete(recursive: true);
  });

  test('OpenCore 发布资产选择排除 DEBUG/IA32，Kext 资产排除 DEBUG', () {
    final release = UpdateRelease(
      tag: 'v1.0.8',
      name: 'OpenCore 1.0.8',
      publishedAt: '',
      assets: const [
        UpdateAsset(
          name: 'OpenCore-1.0.8-DEBUG.zip',
          downloadUrl: 'https://example/debug.zip',
          size: 100,
        ),
        UpdateAsset(
          name: 'OpenCore-1.0.8-RELEASE.zip',
          downloadUrl: 'https://example/release.zip',
          size: 200,
        ),
        UpdateAsset(
          name: 'OpenCore-1.0.8-IA32.zip',
          downloadUrl: 'https://example/ia32.zip',
          size: 90,
        ),
      ],
    );

    expect(release.version, '1.0.8');
    expect(release.openCoreAsset?.name, 'OpenCore-1.0.8-RELEASE.zip');

    final kextRelease = UpdateRelease(
      tag: '1.7.4',
      name: 'Lilu 1.7.4',
      publishedAt: '',
      assets: const [
        UpdateAsset(
          name: 'Lilu-1.7.4-RELEASE.zip',
          downloadUrl: 'https://example/lilu.zip',
          size: 100,
        ),
        UpdateAsset(
          name: 'Lilu-1.7.4-DEBUG.zip',
          downloadUrl: 'https://example/lilu-debug.zip',
          size: 120,
        ),
      ],
    );
    expect(kextRelease.kextAssets.map((asset) => asset.name), ['Lilu-1.7.4-RELEASE.zip']);
  });
}
