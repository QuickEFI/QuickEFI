import 'package:flutter/material.dart';
import 'package:quickefi/pages/shared/widgets/setting_controls.dart';
import 'package:quickefi/pages/shared/widgets/title_card.dart';
import 'package:quickefi/utils/app_design.dart';
import 'package:quickefi/utils/config/models/enums/motherboard_enum.dart';

class AMDWidget extends StatefulWidget {
  const AMDWidget({
    super.key,
    this.specialMotherboard = SpecialMotherboard.amdNormal,
    required this.labels,
    this.onAPUChanged,
    this.onPrecastMMIOChanged,
    this.onChanged,
    this.showAMDSpecialMainboards = false,
    this.useRyzenGPU = false,
    this.usePrecastMMIO = false,
    this.showRyzenGPU = false,
    this.amdCore = '4',
  });

  final List<String> labels;
  final Function(SpecialMotherboard, String)? onChanged;
  final ValueChanged? onAPUChanged;
  final ValueChanged? onPrecastMMIOChanged;
  final SpecialMotherboard specialMotherboard;
  final bool showRyzenGPU;
  final bool useRyzenGPU;
  final bool usePrecastMMIO;
  final bool showAMDSpecialMainboards;
  final String amdCore;

  @override
  State<AMDWidget> createState() => _AMDWidgetState();
}

class _AMDWidgetState extends State<AMDWidget> {
  late String amdCore = widget.amdCore;
  late SpecialMotherboard specialMotherboard = widget.specialMotherboard;
  late bool showRyzenGPU = widget.showRyzenGPU;
  late bool useRyzenGPU = widget.useRyzenGPU;
  late bool usePrecastMMIO = widget.usePrecastMMIO;
  late bool showAMDSpecialMainboards = widget.showAMDSpecialMainboards;

  @override
  void didUpdateWidget(covariant AMDWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    amdCore = widget.amdCore;
    specialMotherboard = widget.specialMotherboard;
    showRyzenGPU = widget.showRyzenGPU;
    useRyzenGPU = widget.useRyzenGPU;
    usePrecastMMIO = widget.usePrecastMMIO;
    showAMDSpecialMainboards = widget.showAMDSpecialMainboards;
  }

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    final divider = Divider(
      height: 1,
      thickness: 1,
      color: palette.hairline.withValues(
        alpha: palette.isDark ? 0.5 : 0.62,
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TitleCard(
          title: 'AMD 核心数',
          content: AppDropdown<String>(
            width: 200,
            value: amdCore,
            items: widget.labels,
            labelBuilder: (e) => e,
            onChanged: (info) {
              if (info == null) return;
              setState(() => amdCore = info);
              widget.onChanged?.call(specialMotherboard, amdCore);
            },
          ),
        ),
        if (showRyzenGPU) ...[
          divider,
          TitleCard(
            title: '7000~9000 系 CPU',
            snippet: '部分 7000/8000/9000 系平台需要额外的 MMIO 处理，遇到引导卡住时开启。',
            content: Switch(
              value: usePrecastMMIO,
              onChanged: (value) {
                setState(() => usePrecastMMIO = value);
                widget.onPrecastMMIOChanged?.call(usePrecastMMIO);
              },
            ),
          ),
        ],
        if (showRyzenGPU) ...[
          divider,
          TitleCard(
            title: '使用 AMD 核显输出显示',
            snippet: '开启后写入 AMD APU 核显的显示驱动参数。',
            content: Switch(
              value: useRyzenGPU,
              onChanged: (value) {
                setState(() => useRyzenGPU = value);
                widget.onAPUChanged?.call(useRyzenGPU);
              },
            ),
          ),
        ],
        if (showAMDSpecialMainboards) ...[
          divider,
          TitleCard(
            title: '特殊主板',
            content: AppDropdown<SpecialMotherboard>(
              width: 320,
              value: specialMotherboard,
              items: SpecialMotherboard.values
                  .where((e) => e.vendor == MotherboardVendor.amd)
                  .toList(),
              labelBuilder: (e) => e.text.title,
              onChanged: (value) {
                if (value == null) return;
                setState(() => specialMotherboard = value);
                widget.onChanged?.call(specialMotherboard, amdCore);
              },
            ),
          ),
        ],
      ],
    );
  }
}
