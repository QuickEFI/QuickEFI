import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:rapidefi/utils/update/runtime_asset_store.dart';

void main() {
  test('运行时资源覆盖层可持久化与恢复', () async {
    final root = await Directory.systemTemp.createTemp('rapidefi_store_');
    final store = RuntimeAssetStore.instance;
    await store.loadFromRoot(root.path);

    final ocFile = File(p.join(root.path, 'source', 'OpenCore.efi'));
    await ocFile.parent.create(recursive: true);
    await ocFile.writeAsBytes([1, 2, 3, 4]);

    await store.registerOpenCore(
      version: '9.9.9',
      files: {
        'assets/OpenCore/X64/EFI/OC/OpenCore.efi': ocFile.path,
      },
    );
    expect(store.installedOpenCoreVersion, '9.9.9');
    expect(
      store.resolve('assets/OpenCore/X64/EFI/OC/OpenCore.efi'),
      ocFile.path,
    );

    final kextZip = File(p.join(root.path, 'kexts-src', 'Lilu.kext.zip'));
    await kextZip.parent.create(recursive: true);
    await kextZip.writeAsBytes([5, 6, 7]);
    await store.registerKext(
      bundle: 'Lilu',
      version: '1.7.4',
      archivePath: kextZip.path,
    );
    expect(store.installedKextVersion('Lilu'), '1.7.4');
    expect(store.resolve('assets/kexts/Lilu.kext.zip'), kextZip.path);

    // 重新加载清单，模拟重启。
    await store.loadFromRoot(root.path);
    expect(store.installedOpenCoreVersion, '9.9.9');
    expect(store.installedKextVersion('Lilu'), '1.7.4');

    await store.restoreOpenCore();
    expect(store.installedOpenCoreVersion, isNull);
    expect(store.resolve('assets/OpenCore/X64/EFI/OC/OpenCore.efi'), isNull);

    await store.restoreKext('Lilu');
    expect(store.installedKextVersion('Lilu'), isNull);
    expect(store.resolve('assets/kexts/Lilu.kext.zip'), isNull);

    await store.loadFromRoot(root.path);
    expect(store.installedOpenCoreVersion, isNull);
    expect(store.installedKextVersion('Lilu'), isNull);

    await root.delete(recursive: true);
  });
}
