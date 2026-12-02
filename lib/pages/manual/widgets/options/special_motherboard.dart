import 'package:flutter/material.dart';
import 'package:quickefi/pages/shared/widgets/title_card.dart';
import 'package:quickefi/utils/app_design.dart';
import 'package:quickefi/utils/config/models/enums/motherboard_enum.dart';

/// 特殊主板型号：作为设备身份里的一行，使用下拉选择。
///
/// 只有列出的芯片组需要额外处理，收起时显示型号，展开后再看完整说明。
class SpecialMotherBoardWidget extends StatefulWidget {
  const SpecialMotherBoardWidget({
    super.key,
    required this.onChanged,
    this.specialMotherBoard = SpecialMotherboard.none,
  });

  final ValueChanged onChanged;
  final SpecialMotherboard specialMotherBoard;

  @override
  State<SpecialMotherBoardWidget> createState() =>
      _MotherBoardWidgetState();
}

class _MotherBoardWidgetState extends State<SpecialMotherBoardWidget> {
  late SpecialMotherboard specialMotherBoard = widget.specialMotherBoard;

  @override
  void didUpdateWidget(covariant SpecialMotherBoardWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    specialMotherBoard = widget.specialMotherBoard;
  }

  @override
  Widget build(BuildContext context) {
    final options = SpecialMotherboard.values
        .where(
          (element) =>
              element != SpecialMotherboard.none &&
              element.vendor == MotherboardVendor.intel,
        )
        .toList();

    return TitleCard(
      title: '特殊主板',
      subTitle: '仅列出的芯片组需要额外处理',
      content: SizedBox(
        width: 280,
        child: _SpecialBoardDropdown(
          value: specialMotherBoard == SpecialMotherboard.none
              ? null
              : specialMotherBoard,
          options: options,
          onChanged: (value) {
            specialMotherBoard = value ?? SpecialMotherboard.none;
            setState(() {});
            widget.onChanged.call(specialMotherBoard);
          },
        ),
      ),
    );
  }
}

class _SpecialBoardDropdown extends StatelessWidget {
  const _SpecialBoardDropdown({
    required this.value,
    required this.options,
    required this.onChanged,
  });

  final SpecialMotherboard? value;
  final List<SpecialMotherboard> options;
  final ValueChanged<SpecialMotherboard?> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);
    // AMD 平台会保留自己的特殊主板值；这里只负责 Intel 列表，
    // 值不在列表里时按“未设置”展示，避免 DropdownButton 断言。
    final effectiveValue =
        value != null && options.contains(value) ? value : null;

    return Container(
      height: 36,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(AppRadius.sm),
        border: Border.all(color: palette.hairline),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<SpecialMotherboard>(
          value: effectiveValue,
          isExpanded: true,
          itemHeight: 56,
          hint: Text(
            '无特殊主板',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          icon: Icon(
            Icons.expand_more_rounded,
            size: 18,
            color: theme.colorScheme.onSurfaceVariant,
          ),
          style: theme.textTheme.bodyMedium,
          selectedItemBuilder: (context) => [
            for (final option in options)
              Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  option.text.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyMedium,
                ),
              ),
          ],
          items: [
            for (final option in options)
              DropdownMenuItem<SpecialMotherboard>(
                value: option,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(option.text.title),
                    if (option.text.description.trim().isNotEmpty)
                      Text(
                        option.text.description,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                  ],
                ),
              ),
          ],
          onChanged: (board) {
            if (board == null) return;
            onChanged(board == value ? null : board);
          },
        ),
      ),
    );
  }
}
