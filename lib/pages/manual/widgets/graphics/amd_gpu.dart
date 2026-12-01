import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:quickefi/utils/config/models/nvram/boot_arg_model.dart';
import 'package:quickefi/utils/config/presets/sections/config_kernel.dart';
import 'package:quickefi/utils/config/presets/sections/config_nvram.dart';
import 'package:quickefi/utils/config/services/config_option_provider.dart';
import 'package:quickefi/pages/shared/widgets/boot_arg_choice_list.dart';
import 'package:quickefi/utils/app_design.dart';
import 'package:quickefi/pages/shared/widgets/setting_controls.dart';

class AMDGPU extends StatefulWidget {
  const AMDGPU({
    super.key,
    this.onNootRXChanged,
    this.nootRXSelected = false,
  });
  final ValueChanged<bool>? onNootRXChanged;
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

      return ListView(
        padding: const EdgeInsets.fromLTRB(4, 0, 4, 16),
        children: [
          for (var i = 0; i < _bootArgOptions.length; i++) ...[
            if (i > 0) Divider(height: 1, color: AppPalette.of(context).hairline),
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
            description: 'AMD Navi 核心（RX 5000 / 6000 系列）驱动，与 WhateverGreen 的独显参数可共存。',
            value: nootRXSelected,
            onChanged: (value) {
              provider.updateKexts(
                [ConfigKernel.NootRX],
                value ? [ConfigKernel.NootRX] : [],
              );
              widget.onNootRXChanged?.call(value);
            },
          ),
        ],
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
