import 'package:flutter_test/flutter_test.dart';
import 'package:quickefi/utils/config/config_model.dart';
import 'package:quickefi/utils/config/models/platform_info/pi_generic.dart';
import 'package:quickefi/utils/config/models/kernel/kernel_kext.dart';
import 'package:quickefi/utils/config/presets/sections/config_kernel.dart';
import 'package:quickefi/utils/config/presets/sections/config_nvram.dart';
import 'package:quickefi/utils/config/support/nullmoth_nvidia_support.dart';
import 'package:quickefi/utils/config/support/smbios_code_service.dart';
import 'package:quickefi/utils/hardware/ssdt/ssdt_edit_service.dart';
import 'package:quickefi/utils/update/github_releases.dart';
import 'package:quickefi/utils/update/nvidia_driver_catalog.dart';
import 'package:quickefi/utils/update/oclp_download_service.dart';

void main() {
  test('SMBIOS 五码随机生成', () {
    final next = SmbiosCodeService.randomize(PlatformInfoGeneric());
    expect(next.systemProductName, isNotEmpty);
    expect(next.systemSerialNumber, hasLength(12));
    expect(next.mlb, hasLength(17));
    expect(next.systemUUID, hasLength(36));
    expect(next.rom, hasLength(6));
  });

  test('OCLP 资产优先选择 pkg 并排除 debug/sha', () {
    final release = GithubReleaseInfo(
      tag: '2.0.0',
      name: 'OCLP',
      publishedAt: '',
      assets: const [
        GithubReleaseAsset(
          name: 'OCLP-DEBUG.zip',
          downloadUrl: 'https://example/debug.zip',
          size: 1,
        ),
        GithubReleaseAsset(
          name: 'OCLP.zip',
          downloadUrl: 'https://example/oclp.zip',
          size: 2,
        ),
        GithubReleaseAsset(
          name: 'OCLP.pkg',
          downloadUrl: 'https://example/oclp.pkg',
          size: 3,
        ),
        GithubReleaseAsset(
          name: 'OCLP.pkg.sha256',
          downloadUrl: 'https://example/sha',
          size: 4,
        ),
      ],
    );
    expect(OclpDownloadService.pickAsset(release)?.name, 'OCLP.pkg');
    expect(OclpAcceleration.options.length, greaterThan(1));
  });

  test('读取有线网卡 MAC（Windows）', () async {
    final mac = await SmbiosCodeService.readWiredMac();
    // 允许虚拟机/无有线网卡环境返回 null。
    if (mac != null) {
      expect(mac, hasLength(6));
    }
  });

  test('NullMoth NVIDIA 配置写入必需项', () {
    final model = ConfigModel();
    model.kernel.kernelKexts = [
      ConfigKernel.WhateverGreen,
      KernelKext(bundlePath: 'SomeOther.kext'),
    ];
    model.nvram.nvramAdd.addList = {
      ConfigNvram.UUID_7C436110_AB2A_4BBB_A880_FE41995C9F82: [
        ConfigNvram.csr_active_config.copyWith(value: '00000000'),
      ],
    };
    NullMothNvidiaSupport.apply(model);

    final args = model.nvram.nvramAdd
        .addList![ConfigNvram.UUID_7C436110_AB2A_4BBB_A880_FE41995C9F82]!
        .firstWhere((item) => item.key == 'boot-args')
        .value!;
    expect(args, contains('nvfb=1'));
    expect(args, contains('amfi=0x80'));
    expect(args, contains('gfxrst=4'));
    expect(args, isNot(contains('agdpmod=pikera')));
    expect(
      model.kernel.kernelKexts.first.bundlePath,
      ConfigKernel.Lilu.bundlePath,
    );
    expect(
      model.kernel.kernelKexts.any(
        (kext) => kext.bundlePath == ConfigKernel.AMFIPass.bundlePath,
      ),
      isTrue,
    );
    expect(
      model.kernel.kernelBlockItems!.any(
        (item) =>
            item.identifier == 'com.apple.iokit.IONDRVSupport' && item.enabled,
      ),
      isTrue,
    );
    expect(model.misc.miscSecurity.secureBootModel, 'Disabled');

    NullMothNvidiaSupport.apply(model, installerBar: true);
    expect(model.booter.booterQuirks.resizeAppleGpuBars, 0);
    expect(model.uefi.uefiQuirks.resizeGpuBars, -1);
  });

  test('1401 安装器资产优先选择 dmg', () {
    final release = GithubReleaseInfo(
      tag: 'v3.1',
      name: '1401',
      publishedAt: '',
      assets: const [
        GithubReleaseAsset(
          name: '1401-Mac-3.1.zip',
          downloadUrl: 'https://example/1401.zip',
          size: 1,
        ),
        GithubReleaseAsset(
          name: '1401-Mac-3.1.dmg',
          downloadUrl: 'https://example/1401.dmg',
          size: 2,
        ),
        GithubReleaseAsset(
          name: '1401-Mac-3.1.zip.sig',
          downloadUrl: 'https://example/1401.sig',
          size: 3,
        ),
      ],
    );
    final catalog = NvidiaDriverCatalog.fromRelease(release);
    expect(catalog?.companion?.name, '1401-Mac-3.1.dmg');
  });

  test('SSDT 内置模板可用', () {
    expect(SsdtEditService.templates, isNotEmpty);
    expect(
      SsdtEditService.templates.values.every(
        (source) => source.contains('DefinitionBlock'),
      ),
      isTrue,
    );
  });
}
