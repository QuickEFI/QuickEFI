import 'package:quickefi/utils/config/config_model.dart';
import 'package:quickefi/utils/config/models/device_properties/device_property_item.dart';
import 'package:quickefi/utils/config/models/enums/config_enums.dart';
import 'package:quickefi/utils/config/models/kernel/kernel_block_item.dart';
import 'package:quickefi/utils/config/models/kernel/kernel_kext.dart';
import 'package:quickefi/utils/config/models/nvram/nvram_add_item.dart';
import 'package:quickefi/utils/config/models/nvram/nvram_delete_item.dart';
import 'package:quickefi/utils/config/presets/sections/config_kernel.dart';
import 'package:quickefi/utils/config/presets/sections/config_nvram.dart';
import 'package:quickefi/utils/hardware/analysis/hardware_utils.dart';
import 'package:quickefi/utils/hardware/hardware_info.dart';
import 'package:quickefi/utils/update/nvidia_driver_catalog.dart';

/// NullMoth NVIDIA（Turing/RTX）驱动所需的 OpenCore 配置。
///
/// 逐条对齐 1401 的 `p1401/nullmoth.py` 与 `p1401/legacy.py`：
/// - macOS 15.5 及以上 / macOS 26：显示与加速驱动，需要 AMFI 参数与 AMFIPass；
/// - macOS 10.13 ~ 14（旧系统套件）：只启动显示驱动，`nvaccel=1` 必须移除，等桌面确认后再手动加回；
/// - 两种目标都要写入的：SIP `430A0000`、SecureBootModel Disabled、移除会隐藏显卡的参数；
/// - 仅安装在系统内时屏蔽 IONDRVSupport（装系统阶段不屏蔽，安装器要靠固件帧缓冲出画面）；
/// - 笔记本独显补 `acpi-wake-type=1`，否则 ACPI 会把独显断电导致驱动起不来。
class NullMothNvidiaSupport {
  const NullMothNvidiaSupport._();

  /// macOS 15.5 及以上 / macOS 26 的完整参数。
  static const List<String> bootArgs = [
    'nvfb=1',
    'nvaccel=1',
    'nvfbheads=4',
    '-nvkmsnosmooth',
    'amfi_get_out_of_my_way=0x1',
    'amfi=0x80',
    'ipc_control_port_options=0',
  ];

  /// 旧系统套件：只启动显示驱动。
  static const List<String> legacyBootArgs = [
    'nvfb=1',
    'nvfbheads=4',
    '-nvkmsnosmooth',
  ];

  static const List<String> _removedBootArgs = [
    'nv_disable=1',
    '-wegnoegpu',
    'agdpmod=pikera',
  ];

  static const String blockIdentifier = 'com.apple.iokit.IONDRVSupport';
  static const String csrValue = '430A0000';

  /// 主驱动包覆盖的最低 Darwin（macOS 15.5）。
  static const int mainMinDarwin = nvidiaMainMinDarwin;

  static bool isLegacyTarget(ConfigModel model) =>
      model.darwinMajorVersion < mainMinDarwin;

  /// [installerBar]：为「装系统」准备的 EFI，用固件帧缓冲出画面，因此不屏蔽 IONDRVSupport，
  /// 并使用安装器安全的小 BAR（与 1401 的说明一致）。
  static void apply(ConfigModel model, {bool installerBar = false}) {
    final legacy = isLegacyTarget(model);

    if (legacy) {
      BootArgsAccessor.remove(model, 'nvaccel=1');
      for (final arg in legacyBootArgs) {
        BootArgsAccessor.add(model, arg);
      }
      // 10.10 靠 kext-dev-mode=1 加载未签名 kext；10.7/10.8 的内核默认可能是 32 位。
      if (model.darwinMajorVersion == 14) {
        BootArgsAccessor.add(model, 'kext-dev-mode=1');
      }
      if (model.darwinMajorVersion <= 11) {
        BootArgsAccessor.add(model, 'arch=x86_64');
      }
    } else {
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
    }

    for (final arg in _removedBootArgs) {
      BootArgsAccessor.remove(model, arg);
    }

    // WhateverGreen 的启动画面拷贝会在 NVIDIA 显示驱动接管时读到已释放的内存；
    // gfxrst=4 关掉这次拷贝，驱动自己画启动画面。已存在的 gfxrst 保持原值。
    if (_hasEnabledWhateverGreen(model) &&
        !BootArgsAccessor.containsPrefix(model, 'gfxrst=')) {
      BootArgsAccessor.add(model, 'gfxrst=4');
    }

    _prepareKexts(model);

    model.misc.miscSecurity.secureBootModel = 'Disabled';
    if (installerBar) {
      model.booter.booterQuirks.resizeAppleGpuBars = 0;
      model.uefi.uefiQuirks.resizeGpuBars = -1;
    }

    _applyBlock(model, installerBar: installerBar, legacy: legacy);
    _awakeLaptopGpu(model);

    _setCsr(model);
    _ensureDelete(model, ConfigNvram.csr_active_config.key!);
    _ensureDelete(model, 'boot-args');
  }

  static bool _hasEnabledWhateverGreen(ConfigModel model) {
    return model.kernel.kernelKexts.any(
      (kext) =>
          kext.bundlePath == ConfigKernel.WhateverGreen.bundlePath &&
          kext.enabled,
    );
  }

  /// Lilu 必须最先加载；AMFIPass 让 WindowServer 能加载 Apple 没签名的 GPU bundle。
  static void _prepareKexts(ConfigModel model) {
    final kexts = <KernelKext>[ConfigKernel.Lilu];
    if (model.darwinMajorVersion >= 18) {
      kexts.add(ConfigKernel.AMFIPass);
    }
    KextAccessor.addKexts(model, kexts);

    final kernelKexts = List<KernelKext>.from(model.kernel.kernelKexts);
    final liluIndex = kernelKexts.indexWhere(
      (kext) => kext.bundlePath == ConfigKernel.Lilu.bundlePath,
    );
    if (liluIndex > 0) {
      final lilu = kernelKexts.removeAt(liluIndex);
      kernelKexts.insert(0, lilu);
      model.kernel.kernelKexts = kernelKexts;
    }
  }

  /// 屏蔽 IONDRVSupport，避免固件帧缓冲抢走 0 号显示位。
  ///
  /// 装系统阶段与旧系统套件都不屏蔽：前者要靠固件帧缓冲，后者是 1401 的实际做法。
  static void _applyBlock(
    ConfigModel model, {
    required bool installerBar,
    required bool legacy,
  }) {
    final enabled = !installerBar && !legacy;
    final blocks = List<KernelBlockItem>.from(
      model.kernel.kernelBlockItems ?? const [],
    );
    final index = blocks.indexWhere(
      (item) => item.identifier == blockIdentifier,
    );

    if (index >= 0) {
      blocks[index] = blocks[index].copyWith(
        enabled: enabled,
        strategy: 'Exclude',
      );
      model.kernel.kernelBlockItems = blocks;
      return;
    }
    if (!enabled) return;

    blocks.add(
      KernelBlockItem(
        identifier: blockIdentifier,
        comment: 'NullMoth NVIDIA framebuffer',
        enabled: true,
        strategy: 'Exclude',
      ),
    );
    model.kernel.kernelBlockItems = blocks;
  }

  static final RegExp _pciPathPattern = RegExp(
    r'^PciRoot\(0x[0-9A-Fa-f]+\)(/Pci\(0x[0-9A-Fa-f]+,0x[0-9A-Fa-f]+\))+$',
  );

  /// 笔记本：给独显的 PCI 路径写 `acpi-wake-type=1`，否则 ACPI 会在 macOS 下把独显断电。
  static void _awakeLaptopGpu(ConfigModel model) {
    if (model.platformType != PlatformType.laptop) return;
    final raw = HardwareInfo.rawInfo;
    if (raw == null) return;

    final gpus = safeMap(raw['GPU']);
    for (final value in gpus.values) {
      final gpu = safeMap(value);
      final deviceId = safeStr(gpu['Device ID']).toUpperCase();
      if (!deviceId.startsWith('10DE-')) continue;

      final type = safeStr(gpu['Device Type']).toLowerCase();
      if (type.isNotEmpty &&
          !type.contains('discrete') &&
          !type.contains('独立')) {
        continue;
      }

      final path = safeStr(gpu['PCI Path']);
      if (!_pciPathPattern.hasMatch(path)) continue;

      DevicePropertiesAccessor.setProperty(
        model,
        path,
        DevicePropertyItem(
          key: 'acpi-wake-type',
          dataType: 'integer',
          value: '1',
          comment: 'NullMoth 驱动：让笔记本独显保持供电，避免 ACPI 掉电',
        ),
      );
    }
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
