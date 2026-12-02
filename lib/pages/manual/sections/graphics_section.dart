import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:quickefi/pages/manual/manual_config_controller.dart';
import 'package:quickefi/pages/manual/widgets/graphics/dgpu.dart';
import 'package:quickefi/pages/manual/widgets/graphics/igpu.dart';
import 'package:quickefi/pages/shared/widgets/choice_list.dart';
import 'package:quickefi/pages/shared/widgets/kext_group_choice_list.dart';
import 'package:quickefi/pages/shared/widgets/title_card.dart';
import 'package:quickefi/utils/app_design.dart';
import 'package:quickefi/utils/hardware/analysis/hardware_analysis.dart';
import 'package:quickefi/utils/hardware/hardware_info.dart';
import 'package:quickefi/utils/config/config_model.dart';
import 'package:quickefi/utils/config/models/kernel/kernel_kext.dart';
import 'package:quickefi/utils/config/presets/sections/config_kext_groups.dart';
import 'package:quickefi/utils/config/presets/sections/config_kernel.dart';
import 'package:quickefi/utils/config/presets/sections/config_nvram.dart';
import 'package:quickefi/utils/config/support/intel_igpu_memory_policy.dart';
import 'package:quickefi/utils/config/support/nullmoth_nvidia_support.dart';
import 'package:quickefi/widgets/link_button.dart';

class IgpuSectionView extends StatefulWidget {
  const IgpuSectionView({super.key, this.embedded = false});

  final bool embedded;

  @override
  State<IgpuSectionView> createState() => _IgpuSectionViewState();
}

class _IgpuSectionViewState extends State<IgpuSectionView> {
  /// 未检测到核显时，用户主动「仍要编辑」才会展开编辑区。
  bool _forceEdit = false;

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

        if (configService.isAMD && !configService.isHEDT) {
          return RepaintBoundary(
            child: _AmdApuCard(
              selectedKexts: configService.selectedKexts(model),
              onChanged: (selected) {
                controller.updateIgpu((editor) {
                  editor.setUsesRyzenGpu(selected.isNotEmpty);
                  if (selected.isNotEmpty) {
                    editor.replaceKexts(
                      [
                        ConfigKernel.WhateverGreen,
                        ConfigKernel.NootRX,
                        ConfigKernel.GarnetPCIBarCompat,
                      ],
                      const [],
                    );
                    editor.addKexts([ConfigKernel.Lilu]);
                  }
                });
              },
            ),
          );
        }

        if (!configService.showIGPU) {
          if (!showWhateverXe) {
            if (!_forceEdit) {
              return _MissingDeviceNotice(
                title: '未检测到核显',
                message: '当前平台没有可用的 Intel 核显信息，默认不会写入核显参数。'
                    '确实需要手动配置时，可直接编辑，但驱动方式默认保持「不驱动」，'
                    '需要你自行改成对应型号才会写入配置。',
                onForceEdit: () => setState(() => _forceEdit = true),
              );
            }
            return RepaintBoundary(
              child: _buildIgpuEditor(
                controller: controller,
                model: model,
                platformModel: platformModel,
              ),
            );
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
          child: _buildIgpuEditor(
            controller: controller,
            model: model,
            platformModel: platformModel,
          ),
        );
      },
    );
  }

  Widget _buildIgpuEditor({
    required ManualConfigController controller,
    required ConfigModel model,
    required dynamic platformModel,
  }) {
    return IgpuWidget(
      embedded: widget.embedded,
      platformCode: model.platformCode,
      igpuModels: platformModel.platforms[model.platformCode]?.igpuModes ?? [],
      selectedigpuModel: model.deviceProperties.addList,
      selectedDevicePropertyItems:
          controller.editor.selectedIGPUDeviceProperties(),
      onDevicePropertiesChanged: (deviceProperties) {
        controller.updateIgpu((editor) {
          if (IntelIgpuMemoryPolicy.hasManualDisplay(editor.configModel) ||
              IntelIgpuMemoryPolicy.hasDisplayProperties(deviceProperties)) {
            editor.updateIGPUDeviceProperties(deviceProperties);
          }
        });
      },
      onChanged: (value) {
        controller.selectIgpuMode(value);
      },
    );
  }
}

/// 未检测到设备时的提示 + 「仍要编辑」。
class _MissingDeviceNotice extends StatelessWidget {
  const _MissingDeviceNotice({
    required this.title,
    required this.message,
    required this.onForceEdit,
  });

  final String title;
  final String message;
  final VoidCallback onForceEdit;

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.info_outline_rounded, color: palette.warning, size: 20),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  message,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    height: 1.6,
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                OutlinedButton.icon(
                  onPressed: onForceEdit,
                  icon: const Icon(Icons.edit_outlined, size: 16),
                  label: const Text('仍要编辑'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class DgpuSectionView extends StatefulWidget {
  const DgpuSectionView({super.key, this.embedded = false});

  final bool embedded;

  @override
  State<DgpuSectionView> createState() => _DgpuSectionViewState();
}

class _DgpuSectionViewState extends State<DgpuSectionView> {
  /// 未检测到独显时，用户主动「仍要编辑」才会展开编辑区。
  bool _forceEdit = false;

  @override
  Widget build(BuildContext context) {
    return Selector<ManualConfigController, int>(
      selector: (_, controller) =>
          controller.igpuRevision + controller.normalRevision,
      builder: (context, _, __) {
        final controller = context.read<ManualConfigController>();
        final model = controller.model;

        if (!_hasDiscreteGpu() && !_forceEdit) {
          return _MissingDeviceNotice(
            title: '未检测到独立显卡',
            message: '当前硬件报告里没有独立显卡，默认不会写入独显参数与驱动。'
                '如果确实要手动配置（例如显卡未插好或换了卡），可以直接编辑，'
                '驱动方式默认保持「不驱动」，需要你自行选择才会生效。',
            onForceEdit: () => setState(() => _forceEdit = true),
          );
        }

        return RepaintBoundary(
          child: DgpuWidget(
            embedded: widget.embedded,
            darwinMajorVersion: model.darwinMajorVersion,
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
            onGarnetChanged: (selected) {
              controller.update((editor) {
                editor.replaceKexts(
                  [
                    ConfigKernel.GarnetPCIBarCompat,
                    ConfigKernel.NootRX,
                    ConfigKernel.NootedRed,
                  ],
                  selected ? [ConfigKernel.GarnetPCIBarCompat] : [],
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

  /// 没有硬件报告时不做限制，交给用户自己判断。
  bool _hasDiscreteGpu() {
    final data = HardwareInfo.rawInfo;
    if (data == null) return true;
    final raw = data['GPU'];
    final entries = <Map<String, dynamic>>[];
    if (raw is Map) {
      for (final value in raw.values) {
        entries.add(safeMap(value));
      }
    } else if (raw is List) {
      for (final value in raw) {
        entries.add(safeMap(value));
      }
    }
    if (entries.isEmpty) return false;
    return entries.any((gpu) {
      final type = safeStr(gpu['Device Type']).toLowerCase();
      if (type.contains('discrete') || type.contains('独立')) return true;
      return type.isEmpty;
    });
  }
}

/// AMD Ryzen APU 核显：NootedRed。
class _AmdApuCard extends StatelessWidget {
  const _AmdApuCard({
    required this.selectedKexts,
    required this.onChanged,
  });

  final List<KernelKext> selectedKexts;
  final ValueChanged<List<KernelKext>> onChanged;

  @override
  Widget build(BuildContext context) {
    return TitleCard(
      title: '核显驱动:',
      subTitle: '(AMD Ryzen APU)',
      initiallyExpanded: true,
      content: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: CustomLinkButton(
          url: 'https://git.chefkiss.dev/AppleHax/NootedRed/releases',
          buttonText: '获取 NootedRed（ChefKiss）',
          icon: Icons.open_in_new_rounded,
        ),
      ),
      expander: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 0, 10, 8),
            child: Text(
              'NootedRed 为 AMD Ryzen APU 核显（Vega/Renoir/Cezanne/Rembrandt/Phoenix 等）提供图形加速与显示输出。'
              '选中后会自动加入 Lilu，并移除 WhateverGreen/NootRX/Garnet；安装阶段默认保持关闭，'
              '系统装好后由 EFI 目录下的 config-after-post.plist 启用，避免首次安装卡住。',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Colors.grey[600],
                    height: 1.4,
                  ),
            ),
          ),
          KextGroupChoiceList(
            choices: [ConfigKextGroups.nootedRed],
            selectedKexts: selectedKexts,
            isMultipleSelection: false,
            layout: ChoiceListLayout.list,
            onChanged: onChanged,
          ),
        ],
      ),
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
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Colors.grey[600],
                    height: 1.4,
                  ),
            ),
          ),
          KextGroupChoiceList(
            choices: [ConfigKextGroups.whateverXe],
            selectedKexts: selectedKexts,
            isMultipleSelection: false,
            layout: ChoiceListLayout.list,
            onChanged: onChanged,
          ),
        ],
      ),
    );
  }
}
