import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:quickefi/pages/manual/manual_config_controller.dart';
import 'package:quickefi/pages/manual/widgets/graphics/dgpu.dart';
import 'package:quickefi/pages/manual/widgets/graphics/igpu.dart';
import 'package:quickefi/pages/shared/widgets/kext_group_choice_list.dart';
import 'package:quickefi/pages/shared/widgets/title_card.dart';
import 'package:quickefi/utils/config/config_model.dart';
import 'package:quickefi/utils/config/models/enums/platform_type_enum.dart';
import 'package:quickefi/utils/config/models/kernel/kernel_kext.dart';
import 'package:quickefi/utils/config/presets/sections/config_kext_groups.dart';
import 'package:quickefi/utils/config/presets/sections/config_kernel.dart';
import 'package:quickefi/utils/config/presets/sections/config_nvram.dart';
import 'package:quickefi/utils/config/support/intel_igpu_memory_policy.dart';
import 'package:quickefi/utils/config/support/nullmoth_nvidia_support.dart';
import 'package:quickefi/widgets/link_button.dart';

class IgpuSectionView extends StatelessWidget {
  const IgpuSectionView({super.key, this.embedded = false});

  final bool embedded;

  @override
  Widget build(BuildContext context) {
    return Selector<ManualConfigController, int>(
      selector: (_, controller) => controller.igpuRevision,
      builder: (context, _, __) {
        final controller = context.read<ManualConfigController>();
        final configService = controller.configService;
        final model = controller.model;
        final platformModel = controller.platformModel;

        final showWhateverXe = configService.isIntel &&
            !configService.isHEDT &&
            const {
              'rocket_lake',
              'tiger_lake',
              'alder_lake',
              'raptor_lake',
              'raptor_lake_refresh',
            }.contains(model.platformCode);

        if (!configService.showIGPU) {
          if (!showWhateverXe) {
            return const SizedBox.shrink();
          }
          return RepaintBoundary(
            child: _WhateverXeCard(
              selectedKexts: controller.configService.selectedKexts(model),
              onChanged: (selected) {
                controller.updateIgpu((editor) {
                  editor.replaceKexts(
                    [
                      ConfigKernel.WhateverGreen,
                      ...ConfigKextGroups.whateverXe.kexts,
                    ],
                    selected,
                  );
                  if (selected.isNotEmpty) {
                    editor.addKexts([ConfigKernel.Lilu]);
                  }
                });
              },
            ),
          );
        }

        return RepaintBoundary(
          child: IgpuWidget(
            embedded: embedded,
            platformCode: model.platformCode,
            igPlatformId: DevicePropertiesAccessor.getIntelIgPlatformId(model),
            preferExternalConnectors: model.platformType != PlatformType.laptop,
            igpuModels:
                platformModel.platforms[model.platformCode]?.igpuModes ?? [],
            edid: model.edid,
            connectorAllData:
                DevicePropertiesAccessor.getIntelConnectorAllData(model),
            selectedigpuModel: model.deviceProperties.addList,
            selectedDevicePropertyItems:
                controller.editor.selectedIGPUDeviceProperties(),
            onDevicePropertiesChanged: (deviceProperties) {
              controller.updateIgpu((editor) {
                if (IntelIgpuMemoryPolicy.hasManualDisplay(
                        editor.configModel) ||
                    IntelIgpuMemoryPolicy.hasDisplayProperties(
                        deviceProperties)) {
                  editor.updateIGPUDeviceProperties(deviceProperties);
                }
              });
            },
            onConnectorAllDataChanged: (connectorIndex, value) {
              controller.updateIgpu((editor) {
                editor.updateIntelConnectorAllData(connectorIndex, value);
              });
            },
            onChanged: (value) {
              controller.selectIgpuMode(value);
            },
            onEdidChanged: (value) {
              controller.updateIgpu((editor) {
                editor.setEdid(value);
              });
            },
          ),
        );
      },
    );
  }
}

class DgpuSectionView extends StatelessWidget {
  const DgpuSectionView({super.key, this.embedded = false});

  final bool embedded;

  @override
  Widget build(BuildContext context) {
    return Selector<ManualConfigController, int>(
      selector: (_, controller) =>
          controller.igpuRevision + controller.normalRevision,
      builder: (context, _, __) {
        final controller = context.read<ManualConfigController>();
        final model = controller.model;

        return RepaintBoundary(
          child: DgpuWidget(
            embedded: embedded,
            nootRXSelected: controller.configService.useNootRXKext,
            nvidiaSelected: BootArgsAccessor.contains(
              model,
              ConfigNvram.ngfxcompat_ngfxgl_nvda_drv_vrl.arg,
            ),
            onApplyNvidiaDriver: (installerBar) {
              controller.update((editor) {
                NullMothNvidiaSupport.apply(
                  editor.configModel,
                  installerBar: installerBar,
                );
              });
            },
            onNvidiaChanged: (selected) {
              controller.update((editor) {
                final model = editor.configModel;
                if (selected) {
                  BootArgsAccessor.add(
                    model,
                    ConfigNvram.ngfxcompat_ngfxgl_nvda_drv_vrl.arg,
                  );
                } else {
                  BootArgsAccessor.remove(
                    model,
                    ConfigNvram.ngfxcompat_ngfxgl_nvda_drv_vrl.arg,
                  );
                }
              });
            },
            onNootRXChanged: (selected) {
              controller.update((editor) {
                editor.replaceKexts(
                  [ConfigKernel.NootRX],
                  selected ? [ConfigKernel.NootRX] : [],
                );
              });
            },
            onFakeGPUChanged: (dgpuPath, dgpuFakeID) {
              controller.update((editor) {
                editor.configFakeDGPU(dgpuPath, dgpuFakeID);
              });
            },
          ),
        );
      },
    );
  }
}

/// 11 代及以上 Intel 核显：WhateverXe（原生 TGL 驱动适配）。
class _WhateverXeCard extends StatelessWidget {
  const _WhateverXeCard({
    required this.selectedKexts,
    required this.onChanged,
  });

  final List<KernelKext> selectedKexts;
  final ValueChanged<List<KernelKext>> onChanged;

  @override
  Widget build(BuildContext context) {
    return TitleCard(
      title: '核显驱动:',
      subTitle: '(11代及以上 Intel 核显)',
      initiallyExpanded: true,
      content: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: CustomLinkButton(
          url: 'https://github.com/b00t0x/WhateverXe-Graphics/releases',
          buttonText: '获取 WhateverXe Graphics',
          icon: Icons.open_in_new_rounded,
        ),
      ),
      expander: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 0, 10, 8),
            child: Text(
              'WhateverXe 通过适配 Apple 原生 TGL 驱动，为 Tiger Lake/Alder Lake/Raptor Lake 等 Xe-LP 核显提供显示与加速. '
              '它与 WhateverGreen 互斥，选中后会自动移除 WhateverGreen，并写入 -allow3d、-disablegfxfirmware '
              '与 csr-active-config=03080000. 安装系统后还需手动安装 WhateverXe Graphics 显卡包。'
              'Rocket Lake-S 的显示控制目前仍需额外支持。',
              style: TextStyle(
                fontSize: 12,
                color: Colors.grey[600],
                height: 1.4,
              ),
            ),
          ),
          KextGroupChoiceList(
            choices: [ConfigKextGroups.whateverXe],
            selectedKexts: selectedKexts,
            isMultipleSelection: false,
            onChanged: onChanged,
          ),
        ],
      ),
    );
  }
}
