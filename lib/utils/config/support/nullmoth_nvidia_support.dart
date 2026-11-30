import 'package:quickefi/utils/config/config_model.dart';
import 'package:quickefi/utils/config/models/kernel/kernel_block_item.dart';
import 'package:quickefi/utils/config/models/kernel/kernel_kext.dart';
import 'package:quickefi/utils/config/models/nvram/nvram_add_item.dart';
import 'package:quickefi/utils/config/models/nvram/nvram_delete_item.dart';
import 'package:quickefi/utils/config/presets/sections/config_kernel.dart';
import 'package:quickefi/utils/config/presets/sections/config_nvram.dart';

/// NullMoth NVIDIA（Turing/RTX）驱动所需的 OpenCore 配置。
class NullMothNvidiaSupport {
  const NullMothNvidiaSupport._();

  static const List<String> bootArgs = [
    'nvfb=1',
    'nvaccel=1',
    'nvfbheads=4',
    '-nvkmsnosmooth',
    'amfi_get_out_of_my_way=0x1',
    'amfi=0x80',
    'ipc_control_port_options=0',
  ];

  static const String blockIdentifier = 'com.apple.iokit.IONDRVSupport';
  static const String csrValue = '430A0000';

  static void apply(ConfigModel model, {bool installerBar = false}) {
    for (final arg in bootArgs) {
      BootArgsAccessor.add(model, arg);
    }
    BootArgsAccessor.replaceByPrefix(
      model,
      'amfi_get_out_of_my_way=',
      'amfi_get_out_of_my_way=0x1',
    );
    BootArgsAccessor.replaceByPrefix(model, 'amfi=', 'amfi=0x80');
    BootArgsAccessor.replaceByPrefix(
      model,
      'ipc_control_port_options=',
      'ipc_control_port_options=0',
    );
    BootArgsAccessor.remove(model, 'nv_disable=1');
    BootArgsAccessor.remove(model, '-wegnoegpu');
    BootArgsAccessor.remove(model, 'agdpmod=pikera');

    final hasWhateverGreen = KextAccessor.hasBundlePath(
      model,
      ConfigKernel.WhateverGreen.bundlePath,
    );
    if (hasWhateverGreen) {
      BootArgsAccessor.add(model, 'gfxrst=4');
    }

    KextAccessor.addKexts(model, [
      ConfigKernel.Lilu,
      ConfigKernel.AMFIPass,
    ]);
    final kexts = List<KernelKext>.from(model.kernel.kernelKexts);
    final liluIndex = kexts.indexWhere(
      (kext) => kext.bundlePath == ConfigKernel.Lilu.bundlePath,
    );
    if (liluIndex > 0) {
      final lilu = kexts.removeAt(liluIndex);
      kexts.insert(0, lilu);
      model.kernel.kernelKexts = kexts;
    }

    model.misc.miscSecurity.secureBootModel = 'Disabled';
    if (installerBar) {
      model.booter.booterQuirks.resizeAppleGpuBars = 0;
      model.uefi.uefiQuirks.resizeGpuBars = -1;
    }

    final blocks = List<KernelBlockItem>.from(
      model.kernel.kernelBlockItems ?? const [],
    );
    final blockIndex = blocks.indexWhere(
      (item) => item.identifier == blockIdentifier,
    );
    if (blockIndex >= 0) {
      blocks[blockIndex] = blocks[blockIndex].copyWith(
        enabled: true,
        strategy: 'Exclude',
      );
    } else {
      blocks.add(
        KernelBlockItem(
          identifier: blockIdentifier,
          comment: 'NullMoth NVIDIA framebuffer',
          enabled: true,
          strategy: 'Exclude',
        ),
      );
    }
    model.kernel.kernelBlockItems = blocks;

    _setCsr(model);
    _ensureDelete(model, ConfigNvram.csr_active_config.key!);
    _ensureDelete(model, 'boot-args');
  }

  static void _setCsr(ConfigModel model) {
    const guid = ConfigNvram.UUID_7C436110_AB2A_4BBB_A880_FE41995C9F82;
    final addList = model.nvram.nvramAdd.addList ??= {};
    final items = addList[guid] ??= [];
    final existing = items.where(
      (item) => item.key == ConfigNvram.csr_active_config.key,
    );
    if (existing.isNotEmpty) {
      existing.first.value = csrValue;
      existing.first.dataType = 'data';
    } else {
      items.add(
        NvramAddItem(
          key: ConfigNvram.csr_active_config.key,
          dataType: 'data',
          value: csrValue,
        ),
      );
    }
  }

  static void _ensureDelete(ConfigModel model, String key) {
    const guid = ConfigNvram.UUID_7C436110_AB2A_4BBB_A880_FE41995C9F82;
    final deleteList = model.nvram.nvramDelete.deleteList ??= {};
    final items = deleteList[guid] ??= [];
    if (!items.any((item) => item.value == key)) {
      items.add(NvramDeleteItem(value: key));
    }
  }
}
