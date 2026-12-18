import 'package:quickefi/utils/config/models/kernel/kernel_kext.dart';
import 'package:quickefi/utils/config/presets/sections/config_kernel.dart';
import 'package:flutter/material.dart';

import 'package:quickefi/pages/shared/formatters/kext_label.dart';
import 'package:quickefi/pages/shared/widgets/app_ui.dart';
import 'package:quickefi/pages/shared/widgets/choice_list.dart';
import 'package:quickefi/pages/shared/widgets/kext_choice_list.dart';

class NicWidget extends StatefulWidget {
  final ValueChanged? onChanged;
  final List<KernelKext>? selectedKexts;
  const NicWidget({super.key, this.onChanged, this.selectedKexts});

  static final ethernetOptions = [
    ConfigKernel.RealtekRTL8100,
    ConfigKernel.AppleIntelE1000e,
    ConfigKernel.BCM5722D,
    ConfigKernel.AtherosL1cEthernet,
    ConfigKernel.RealtekRTL8111,
    ConfigKernel.AtherosE2200Ethernet,
    ConfigKernel.AppleIGC,
    ConfigKernel.AppleIGB,
    ConfigKernel.IntelMausi,
    ConfigKernel.LucyRTL8125Ethernet,
    ConfigKernel.RTL812xLucy,
    ConfigKernel.RTLWireDriver,
    ConfigKernel.SmallTreeIntel82576,
    ConfigKernel.IntelLucy,
  ];

  @override
  State<NicWidget> createState() => _NicWidgetState();
}

class _NicWidgetState extends State<NicWidget> {
  @override
  Widget build(BuildContext context) {
    final ethernetOptions = NicWidget.ethernetOptions;
    final selected = ethernetOptions
        .where((kext) => widget.selectedKexts?.contains(kext) ?? false)
        .toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Text(
              '有线网卡驱动（可多选）',
              style: Theme.of(context).textTheme.labelMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(width: 3),
            InfoDot(
              message: selected.isEmpty
                  ? '默认不添加；请按网卡芯片选择对应驱动，多网卡可同时选择。'
                  : selected.map((kext) => kext.note.join('\n')).join('\n\n'),
              size: 13,
            ),
          ],
        ),
        const SizedBox(height: 4),
        KextChoiceList(
          choices: ethernetOptions,
          selectedChoices: selected,
          isMultipleSelection: true,
          allowToggle: true,
          showTip: true,
          layout: ChoiceListLayout.list,
          // 行内展示完整说明，信息点里保留逐行原文。
          tips: ethernetOptions
              .map((kext) => kext.note.join('；'))
              .toList(),
          tiplist: ethernetOptions
              .map((kext) => kext.note.join('\n'))
              .toList(),
          labelBuilder: kextTitleLabel,
          onChanged: (List<KernelKext> value) {
            widget.onChanged?.call(value);
          },
        ),
      ],
    );
  }
}
