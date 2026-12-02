import 'package:flutter/material.dart';
import 'package:quickefi/pages/shared/widgets/choice_list.dart';
import 'package:quickefi/pages/shared/widgets/kext_group_choice_list.dart';
import 'package:quickefi/utils/config/models/kernel/kext_group.dart';
import 'package:quickefi/utils/config/models/kernel/kernel_kext.dart';
import 'package:quickefi/utils/config/presets/sections/config_kext_groups.dart';

class BrcmWifi extends StatelessWidget {
  final ValueChanged<List<KernelKext>>? onChanged;
  final List<KernelKext> selectedKexts;

  const BrcmWifi({
    super.key,
    this.onChanged,
    this.selectedKexts = const [],
  });

  static final List<KextGroup> choices = ConfigKextGroups.brcmWifiGroups;
  static final List<KernelKext> removableKexts = KextGroup.expand(choices);

  @override
  Widget build(BuildContext context) {
    return KextGroupChoiceList(
      choices: choices,
      selectedKexts: selectedKexts,
      isMultipleSelection: false,
      allowToggle: true,
      layout: ChoiceListLayout.list,
      labelBuilder: (group) => group.title,
      tooltips: choices.map((group) => group.description).toList(),
      onChanged: (value) {
        onChanged?.call(value);
      },
    );
  }
}
