import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:quickefi/utils/config/models/nvram/boot_arg_model.dart';
import 'package:quickefi/utils/config/presets/sections/config_kernel.dart';
import 'package:quickefi/utils/config/presets/sections/config_nvram.dart';
import 'package:quickefi/utils/config/services/config_option_provider.dart';
import 'package:quickefi/pages/shared/widgets/boot_arg_choice_list.dart';
import 'package:quickefi/utils/app_design.dart';
import 'package:quickefi/pages/shared/widgets/setting_controls.dart';
import 'package:quickefi/widgets/link_button.dart';

class AMDGPU extends StatefulWidget {
  const AMDGPU({
    super.key,
    this.onNootRXChanged,
    this.onGarnetChanged,
    this.nootRXSelected = false,
  });
  final ValueChanged<bool>? onNootRXChanged;
  final ValueChanged<bool>? onGarnetChanged;
  final bool nootRXSelected;
  @override
  State<AMDGPU> createState() => _AMDGPUState();
}

class _AMDGPUState extends State<AMDGPU> {
  static final List<BootArgModel> _bootArgOptions = [
    ConfigNvram.agdpmod_pikera,
    ConfigNvram.agdpmod_vit9696,
    ConfigNvram.agdpmod_ignore,
    ConfigNvram.radpg15,
    ConfigNvram.amd_no_dgpu_accel,
    ConfigNvram.raddvi,
    ConfigNvram.unfairgva,
    ConfigNvram.radcodec,
    ConfigNvram.applbkl,
  ];

  @override
  Widget build(BuildContext context) {
    return Consumer<ConfigOptionProvider>(builder: (context, provider, child) {
      final nootRXSelected =
          provider.selectedKexts.contains(ConfigKernel.NootRX);
      final garnetSelected =
          provider.selectedKexts.contains(ConfigKernel.GarnetPCIBarCompat);
      final selected = BootArgChoiceMapper.selectedChoices(
        options: _bootArgOptions,
        selectedBootArgs: provider.selectedBootArgs,
      ).toSet();

      void toggle(BootArgModel option, bool enabled) {
        final next = [...selected];
        if (enabled) {
          next.add(option.comment);
        } else {
          next.remove(option.comment);
        }
        provider.updateBootArgsForOptions(
          _bootArgOptions,
          BootArgChoiceMapper.selectedModels(
            options: _bootArgOptions,
            selectedChoices: next,
          ),
        );
      }

      return SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(4, 0, 4, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
          for (var i = 0; i < _bootArgOptions.length; i++) ...[
            if (i > 0)
              Divider(height: 1, color: AppPalette.of(context).hairline),
            AppSwitchRow(
              title: _bootArgOptions[i].arg,
              description: _summary(_bootArgOptions[i].comment),
              value: selected.contains(_bootArgOptions[i].comment),
              onChanged: (value) => toggle(_bootArgOptions[i], value),
            ),
          ],
          Divider(height: 1, color: AppPalette.of(context).hairline),
          AppCheckRow(
            title: 'NootRX.kext',
            description:
                'AMD Navi 独显（RX 6700/6750 等官方未支持的 RX 6000 与部分 RX 5000）驱动，需要 Lilu。'
                '与 WhateverGreen、NootedRed、Garnet 互斥，勾选后会自动移除。',
            value: nootRXSelected,
            onChanged: (value) {
              provider.updateKexts(
                [
                  ConfigKernel.NootRX,
                  ConfigKernel.GarnetPCIBarCompat,
                  ConfigKernel.NootedRed,
                ],
                value ? [ConfigKernel.NootRX, ConfigKernel.Lilu] : [],
              );
              widget.onNootRXChanged?.call(value);
            },
          ),
          Divider(height: 1, color: AppPalette.of(context).hairline),
          AppCheckRow(
            title: 'GarnetPCIBarCompat.kext',
            description:
                'AMD RX 9000（RDNA 4）· macOS 26 专用的 OpenCore Full-BAR 兼容驱动，'
                '只在 Garnet.app 里选择 Full-BAR 模式时勾选；驱动本体需用 Garnet.app 安装。',
            value: garnetSelected,
            onChanged: (value) {
              provider.updateKexts(
                [
                  ConfigKernel.GarnetPCIBarCompat,
                  ConfigKernel.NootRX,
                  ConfigKernel.NootedRed,
                ],
                value ? [ConfigKernel.GarnetPCIBarCompat] : [],
              );
              widget.onGarnetChanged?.call(value);
            },
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 8, 4, 0),
            child: Wrap(
              spacing: 12,
              runSpacing: 4,
              children: [
                CustomLinkButton(
                  url: 'https://github.com/ChefKissInc/NootRX',
                  buttonText: 'NootRX 上游仓库',
                  icon: Icons.open_in_new_rounded,
                  iconSize: 16,
                ),
                CustomLinkButton(
                  url: 'https://github.com/InSnh-Gd/Garnet/releases',
                  buttonText: '获取 Garnet.app（驱动本体）',
                  icon: Icons.open_in_new_rounded,
                  iconSize: 16,
                ),
              ],
            ),
          ),
          ],
        ),
      );
    });
  }

  /// 说明只取首句，长文留到需要时再展开。
  String _summary(String comment) {
    final text = comment.trim();
    if (text.isEmpty) return '';
    final cut = text.split(RegExp(r'[。；\n]')).first.trim();
    return cut.isEmpty ? text : cut;
  }
}
