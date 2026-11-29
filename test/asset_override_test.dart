import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:rapidefi/utils/asset_util.dart';
import 'package:rapidefi/utils/update/runtime_asset_store.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('AssetUtils 优先读取运行时覆盖文件', () async {
    final root = await Directory.systemTemp.createTemp('rapidefi_override_');
    final store = RuntimeAssetStore.instance;
    await store.loadFromRoot(root.path);

    final fakeOpenCore = File(p.join(root.path, 'src', 'OpenCore.efi'));
    await fakeOpenCore.parent.create(recursive: true);
    await fakeOpenCore.writeAsBytes([0xDE, 0xAD, 0xBE, 0xEF]);
    final fakeSample = File(p.join(root.path, 'src', 'Sample.plist'));
    await fakeSample.writeAsString('<plist>override-template</plist>');
    await store.registerOpenCore(
      version: 'test',
      files: {
        'assets/OpenCore/X64/EFI/OC/OpenCore.efi': fakeOpenCore.path,
        'assets/OpenCore/Docs/Sample.plist': fakeSample.path,
      },
    );

    final bytes = await AssetUtils.loadAssetAsBytes(
      'assets/OpenCore/X64/EFI/OC/OpenCore.efi',
    );
    expect(bytes, [0xDE, 0xAD, 0xBE, 0xEF]);
    final sample = await AssetUtils.loadAssetAsString(
      'assets/OpenCore/Docs/Sample.plist',
    );
    expect(sample, contains('override-template'));

    final fakeKext = File(p.join(root.path, 'src', 'Lilu.kext.zip'));
    await fakeKext.writeAsBytes([1, 2, 3, 4, 5]);
    await store.registerKext(
      bundle: 'Lilu',
      version: 'test',
      archivePath: fakeKext.path,
    );
    final kextBytes = await AssetUtils.loadAssetAsBytes(
      'assets/kexts/Lilu.kext.zip',
    );
    expect(kextBytes, [1, 2, 3, 4, 5]);

    await store.restoreOpenCore();
    await store.restoreKext('Lilu');
    await root.delete(recursive: true);
  });
}
