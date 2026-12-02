import 'package:flutter/material.dart';
import 'package:quickefi/pages/shared/widgets/setting_controls.dart';
import 'package:quickefi/pages/shared/widgets/title_card.dart';
import 'package:quickefi/utils/app_design.dart';
import 'package:quickefi/utils/config/models/enums/cpu_type_enum.dart';

class CPUWidget extends StatefulWidget {
  const CPUWidget({
    super.key,
    required this.onChanged,
    this.cpuType = CpuType.intel,
    this.pentiumOrCeleron = false,
    this.onPentiumChanged,
  });

  final ValueChanged onChanged;
  final CpuType cpuType;
  final bool pentiumOrCeleron;
  final ValueChanged? onPentiumChanged;

  @override
  State<CPUWidget> createState() => _CPUWidgetState();
}

class _CPUWidgetState extends State<CPUWidget> {
  late CpuType cpuType = widget.cpuType;

  final choices = CpuType.values
      .where((e) => e != CpuType.unknown)
      .toList();

  @override
  void didUpdateWidget(covariant CPUWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.cpuType != widget.cpuType) {
      cpuType = widget.cpuType;
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TitleCard(
          title: 'CPU 选择',
          content: AppSegmentedControl<CpuType>(
            options: [
              for (final type in choices)
                AppSegmentOption<CpuType>(type, type.text.title),
            ],
            selected: cpuType,
            onChanged: (value) {
              if (cpuType == value) return;
              setState(() => cpuType = value);
              widget.onChanged.call(cpuType);
            },
          ),
        ),
        if (cpuType == CpuType.intel) ...[
          Divider(
            height: 1,
            thickness: 1,
            color: palette.hairline.withValues(
              alpha: palette.isDark ? 0.5 : 0.62,
            ),
          ),
          TitleCard(
            title: '奔腾/赛扬',
            snippet: '奔腾或赛扬处理器需要仿冒 CPU，请务必开启；\n注意：奔腾赛扬核显通常无法驱动。',
            content: Switch(
              value: widget.pentiumOrCeleron,
              onChanged: (value) => widget.onPentiumChanged?.call(value),
            ),
          ),
        ],
      ],
    );
  }
}
