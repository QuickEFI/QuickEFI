import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:quickefi/pages/manual/manual_config_controller.dart';
import 'package:quickefi/pages/manual/widgets/connectivity/bluetooth_widget.dart';
import 'package:quickefi/pages/manual/widgets/connectivity/nic_widget.dart';
import 'package:quickefi/pages/manual/widgets/connectivity/sound_widget.dart';
import 'package:quickefi/pages/manual/widgets/connectivity/usb_widget.dart';
import 'package:quickefi/pages/manual/widgets/connectivity/wifi_card.dart';
import 'package:quickefi/utils/config/config_model.dart';
import 'package:quickefi/utils/config/models/kernel/kernel_kext.dart';
import 'package:quickefi/utils/config/presets/sections/config_kext_groups.dart';
import 'package:quickefi/utils/config/presets/sections/config_kernel.dart';

/// 声卡：驱动、ALC 布局 ID 与 IRQ 修复。
class SoundSectionView extends StatelessWidget {
  const SoundSectionView({super.key});

  @override
  Widget build(BuildContext context) {
    return Selector<ManualConfigController, int>(
      selector: (_, controller) => controller.connectivityRevision,
      builder: (context, _, __) {
        final controller = context.read<ManualConfigController>();
        final model = controller.model;
        final selectedKexts = controller.configService.selectedKexts(model);

        final audioKext = [
          ConfigKernel.AppleALC,
          ConfigKernel.VoodooHDA,
          ConfigKernel.OpenHDA,
        ].firstWhere(
          selectedKexts.contains,
          orElse: () => KernelKext(),
        );

        return SoundWidget(
          soundDriverType: audioKext.bundlePath.isEmpty ? null : audioKext,
          isTahoeOrNewer: model.darwinMajorVersion >= 25,
          simpleHdaEnabled: model.useSimpleHda,
          tglDmicSelected: selectedKexts.contains(ConfigKernel.TGLDmic),
          showTglDmic: controller.configService.isIntel,
          alcidPickerSelection: model.alcidPickerSelection ??
              ['', '', BootArgsAccessor.getAlcid(model) ?? 1],
          hpet: model.hpetPath,
          onSimpleHdaChanged: (enabled) {
            controller.updateConnectivity((editor) {
              editor.setUseSimpleHda(enabled);
            });
          },
          onTglDmicChanged: (enabled) {
            controller.updateConnectivity((editor) {
              editor.setTGLDmicEnabled(enabled);
            });
          },
          onChanged: (
            soundDriverType,
            hpet,
            alcidPickerSelection,
          ) {
            controller.updateConnectivity((editor) {
              editor.updateSoundDriverType(
                soundDriverType,
                hpet,
                alcidPickerSelection: alcidPickerSelection,
              );
            });
          },
        );
      },
    );
  }
}

/// 有线网卡。
class EthernetSectionView extends StatelessWidget {
  const EthernetSectionView({super.key});

  @override
  Widget build(BuildContext context) {
    return Selector<ManualConfigController, int>(
      selector: (_, controller) => controller.connectivityRevision,
      builder: (context, _, __) {
        final controller = context.read<ManualConfigController>();
        final model = controller.model;
        final selectedKexts = controller.configService.selectedKexts(model);

        return NicWidget(
          selectedKexts: selectedKexts,
          onChanged: (value) {
            controller.updateConnectivity((editor) {
              editor.replaceKexts(NicWidget.ethernetOptions, value);
            });
          },
        );
      },
    );
  }
}

/// 无线网卡与蓝牙。
class WifiSectionView extends StatelessWidget {
  const WifiSectionView({super.key});

  @override
  Widget build(BuildContext context) {
    return Selector<ManualConfigController, int>(
      selector: (_, controller) => controller.connectivityRevision,
      builder: (context, _, __) {
        final controller = context.read<ManualConfigController>();
        final model = controller.model;

        return WifiCard(
          configModel: model,
          bluetoothNvramOptions:
              controller.configService.bluetoothInternalControllerInfoOptions,
          selectedBluetoothNvramOption:
              controller.editor.selectedBluetoothNvramOption(),
          nvramAdd: model.nvram.nvramAdd,
          onChanged: (wifiIds) {
            controller.updateConnectivity((editor) {
              editor.replaceKexts(WifiCard.removableKexts, wifiIds);
              editor.updateWifiTypes(wifiIds);
            });
          },
          onUSBWiFiChange: (value) {
            controller.updateConnectivity((editor) {
              editor.updateUSBWiFiType(value);
            });
          },
          onBluetoothNramOptionChange: (value) {
            controller.updateConnectivity((editor) {
              editor.updateBluetoothNvramOption(value);
            });
          },
          onBluetoothKextsChanged: (kexts) {
            controller.updateConnectivity((editor) {
              if (kexts.isEmpty) {
                editor.removeKexts(BluetoothWidget.kextChoices);
              } else {
                editor.replaceKexts(
                  ConfigKextGroups.bluetoothConflictKexts,
                  kexts,
                );
              }
            });
          },
        );
      },
    );
  }
}

/// USB。
class UsbSectionView extends StatelessWidget {
  const UsbSectionView({super.key});

  @override
  Widget build(BuildContext context) {
    return Selector<ManualConfigController, int>(
      selector: (_, controller) => controller.connectivityRevision,
      builder: (context, _, __) {
        final controller = context.read<ManualConfigController>();
        final model = controller.model;
        final selectedKexts = controller.configService.selectedKexts(model);

        final usbDriverType = [
          ConfigKernel.USBInjectAll,
          ConfigKernel.USBToolBox,
        ].firstWhere(
          selectedKexts.contains,
          orElse: () => KernelKext(),
        );

        return USBWidget(
          usbDriverType: usbDriverType,
          uefiQuirks: model.uefi.uefiQuirks,
          utbMapPath: controller.configService.utbMapPath,
          openUsb4Selected: selectedKexts.contains(ConfigKernel.OpenUSB4),
          onOpenUsb4Changed: (enabled) {
            controller.updateConnectivity((editor) {
              editor.setOpenUsb4Enabled(enabled);
            });
          },
          onUTBMapPathChanged: (utbMapPath) {
            controller.updateConnectivity((editor) {
              editor.setUtbMapPath(utbMapPath);
              if (utbMapPath != null &&
                  utbMapPath.isNotEmpty &&
                  usbDriverType.bundlePath ==
                      ConfigKernel.USBToolBox.bundlePath) {
                editor.addKexts([ConfigKernel.UTBMap]);
              } else {
                editor.removeKexts([ConfigKernel.UTBMap]);
              }
            });
          },
          onUEFIQuirksChanged: (releaseUsbOwnership) {
            controller.updateConnectivity((editor) {
              editor.updateReleaseUsbOwnership(releaseUsbOwnership);
            });
          },
          onChanged: (usbKext) {
            controller.updateConnectivity((editor) {
              editor.replaceKexts(
                USBWidget.choices,
                usbKext == null ? [] : [usbKext],
              );
              if (usbKext?.bundlePath == ConfigKernel.USBToolBox.bundlePath &&
                  controller.configService.utbMapPath != null &&
                  controller.configService.utbMapPath!.isNotEmpty) {
                editor.addKexts([ConfigKernel.UTBMap]);
              } else {
                editor.removeKexts([ConfigKernel.UTBMap]);
              }
            });
          },
        );
      },
    );
  }
}
