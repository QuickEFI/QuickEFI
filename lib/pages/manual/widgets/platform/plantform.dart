import 'package:flutter/material.dart';
import 'package:quickefi/pages/shared/widgets/setting_controls.dart';
import 'package:quickefi/pages/shared/widgets/title_card.dart';
import 'package:quickefi/utils/config/models/enums/platform_type_enum.dart';

class PlantformWidget extends StatefulWidget {
  const PlantformWidget({
    super.key,
    required this.onChanged,
    this.platformType = PlatformType.desktop,
  });

  final ValueChanged onChanged;
  final PlatformType platformType;

  @override
  State<PlantformWidget> createState() => _PlantformWidgetState();
}

class _PlantformWidgetState extends State<PlantformWidget> {
  late PlatformType platformType = widget.platformType;

  @override
  void didUpdateWidget(covariant PlantformWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.platformType != widget.platformType) {
      platformType = widget.platformType;
    }
  }

  @override
  Widget build(BuildContext context) {
    return TitleCard(
      title: '平台选择',
      content: AppSegmentedControl<PlatformType>(
        options: [
          for (final type in PlatformType.values)
            AppSegmentOption<PlatformType>(type, type.value),
        ],
        selected: platformType,
        onChanged: (value) {
          if (platformType == value) return;
          setState(() => platformType = value);
          widget.onChanged.call(platformType);
        },
      ),
    );
  }
}
