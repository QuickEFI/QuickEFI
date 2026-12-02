import 'package:flutter/material.dart';
import 'package:quickefi/pages/manual/model/platform_entity.dart';
import 'package:quickefi/pages/shared/widgets/hackintosh_info_widget.dart';
import 'package:quickefi/pages/shared/widgets/setting_controls.dart';
import 'package:quickefi/pages/shared/widgets/title_card.dart';
import 'package:quickefi/utils/app_design.dart';

class PlantFormInfoWidget extends StatefulWidget {
  const PlantFormInfoWidget({
    super.key,
    required this.infos,
    required this.platformEntity,
    required this.onChanged,
    this.onCometLakeChange,
    this.selectedIndex = 0,
    this.isMobileCometLake = false,
    this.showMobileComet = false,
  });

  final List<String> infos;
  final int selectedIndex;
  final bool isMobileCometLake;
  final bool showMobileComet;
  final PlatformEntity platformEntity;
  final Function(String?, int) onChanged;
  final ValueChanged? onCometLakeChange;

  @override
  State<PlantFormInfoWidget> createState() => _PlantFormInfoWidgetState();
}

class _PlantFormInfoWidgetState extends State<PlantFormInfoWidget> {
  late int selectedIndex = _safeIndex(widget.selectedIndex);
  late bool isMobileCometLake = widget.isMobileCometLake;

  int _safeIndex(int index) {
    if (widget.infos.isEmpty) return 0;
    if (index < 0) return 0;
    if (index >= widget.infos.length) return widget.infos.length - 1;
    return index;
  }

  @override
  void didUpdateWidget(covariant PlantFormInfoWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    final infosChanged = oldWidget.infos.length != widget.infos.length ||
        oldWidget.infos.join('|') != widget.infos.join('|');
    final selectedIndexChanged =
        oldWidget.selectedIndex != widget.selectedIndex;
    final mobileCometChanged =
        oldWidget.isMobileCometLake != widget.isMobileCometLake;

    if (infosChanged || selectedIndexChanged) {
      selectedIndex = _safeIndex(widget.selectedIndex);
    }
    if (mobileCometChanged) {
      isMobileCometLake = widget.isMobileCometLake;
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    final hasInfos = widget.infos.isNotEmpty;
    final currentValue = hasInfos ? widget.infos[selectedIndex] : null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TitleCard(
          title: '平台信息',
          content: AppDropdown<String>(
            width: 280,
            value: currentValue,
            items: widget.infos,
            labelBuilder: (e) => e,
            onChanged: (info) {
              if (info == null) return;
              final nextIndex = widget.infos.indexOf(info);
              if (nextIndex < 0 || nextIndex == selectedIndex) return;
              setState(() => selectedIndex = nextIndex);
              widget.onChanged.call(info, selectedIndex);
            },
          ),
          expander: HackintoshInfoWidget(
            key: ValueKey(widget.platformEntity.hashCode),
            platformEntity: widget.platformEntity,
          ),
        ),
        if (widget.showMobileComet) ...[
          Divider(
            height: 1,
            thickness: 1,
            color: palette.hairline.withValues(
              alpha: palette.isDark ? 0.5 : 0.62,
            ),
          ),
          TitleCard(
            title: 'U62 类型 CPU',
            snippet: '10代Comet Lake架构的U62 CPU(例如: i3-10110U,i5-10210U,i5-10310U,\n'
                'i7-10510U,i7-10610U,i7-10710U,i7-10810U),请务必勾选!!!',
            content: Switch(
              value: isMobileCometLake,
              onChanged: (value) {
                setState(() => isMobileCometLake = value);
                widget.onCometLakeChange?.call(isMobileCometLake);
              },
            ),
          ),
        ],
      ],
    );
  }
}
