import 'package:flutter/material.dart';
import 'package:quickefi/pages/manual/widgets/platform/battery.dart';
import 'package:quickefi/pages/manual/widgets/platform/laptop_other.dart';
import 'package:quickefi/pages/manual/widgets/platform/sensor.dart';
import 'package:quickefi/pages/shared/widgets/categorized_tab_view.dart';
import 'package:quickefi/pages/shared/widgets/title_card.dart';
import 'package:quickefi/pages/manual/widgets/platform/touchpad.dart';
import 'package:quickefi/utils/config/models/kernel/kext_group.dart';
import 'package:quickefi/utils/config/models/kernel/kernel_kext.dart';
import 'package:quickefi/utils/config/presets/sections/config_kext_groups.dart';
import 'package:quickefi/utils/config/presets/sections/config_kernel.dart';
import 'package:quickefi/widgets/state_keep_container.dart';

// 笔记本特有驱动
class LaptopWidget extends StatefulWidget {
  const LaptopWidget({
    super.key,
    this.onChanged,
    this.selectedKexts = const [],
  });

  final List<KernelKext> selectedKexts;
  final ValueChanged<List<KernelKext>>? onChanged;

  static final List<KernelKext> removableKexts = KextGroup.uniqueKexts([
    ...TouchPad.removableKexts,
    ...Battery.choices,
    ...Sensor.choices,
    ...LaptopOther.choices,
  ]);

  @override
  State<LaptopWidget> createState() => _LaptopWidgetState();
}

class _LaptopWidgetState extends State<LaptopWidget>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController = TabController(length: 4, vsync: this);

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  void _emitMergedSelection({
    required List<KernelKext> sectionRemovableKexts,
    required List<KernelKext> sectionSelectedKexts,
  }) {
    final merged = <KernelKext>[];
    for (final kext in widget.selectedKexts) {
      final isLaptopKext = LaptopWidget.removableKexts.contains(kext);
      final isCurrentSectionKext = sectionRemovableKexts.contains(kext);
      if (isLaptopKext && !isCurrentSectionKext && !merged.contains(kext)) {
        merged.add(kext);
      }
    }
    for (final kext in sectionSelectedKexts) {
      if (!merged.contains(kext)) merged.add(kext);
    }
    if (ConfigKextGroups.bigSurface.kexts.any(merged.contains)) {
      merged.remove(ConfigKernel.BrightnessKeys);
    }
    widget.onChanged?.call(merged);
  }

  @override
  Widget build(BuildContext context) {
    return TitleCard(
      title: '笔记本相关驱动',
      subTitle: '（主要用于笔记本）',
      inlineExpander: true,
      expander: SizedBox(
        height: 380,
        child: CategorizedTabView(
          controller: _tabController,
          padding: EdgeInsets.zero,
          tabs: const [
            Tab(text: '键盘触摸板'),
            Tab(text: '电池驱动'),
            Tab(text: '传感器驱动'),
            Tab(text: '其他修复'),
          ],
          children: [
            StateKeepContainer(
              child: SingleChildScrollView(
                child: TouchPad(
                  selectedKexts: widget.selectedKexts,
                  onChanged: (selectedKexts) => _emitMergedSelection(
                    sectionRemovableKexts: TouchPad.removableKexts,
                    sectionSelectedKexts: selectedKexts,
                  ),
                ),
              ),
            ),
            StateKeepContainer(
              child: Battery(
                selectedKexts: widget.selectedKexts,
                onChanged: (selectedKexts) => _emitMergedSelection(
                  sectionRemovableKexts: Battery.choices,
                  sectionSelectedKexts: selectedKexts,
                ),
              ),
            ),
            StateKeepContainer(
              child: Sensor(
                selectedKexts: widget.selectedKexts,
                onChanged: (selectedKexts) => _emitMergedSelection(
                  sectionRemovableKexts: Sensor.choices,
                  sectionSelectedKexts: selectedKexts,
                ),
              ),
            ),
            StateKeepContainer(
              child: LaptopOther(
                selectedKexts: widget.selectedKexts,
                onChanged: (selectedKexts) => _emitMergedSelection(
                  sectionRemovableKexts: LaptopOther.choices,
                  sectionSelectedKexts: selectedKexts,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
