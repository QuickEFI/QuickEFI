import 'package:flutter/material.dart';
import 'package:quickefi/pages/shared/widgets/app_ui.dart';
import 'package:quickefi/pages/shared/widgets/choice_chip_tile.dart';
import 'package:quickefi/utils/app_design.dart';

/// 选项的排布方式。
///
/// - [wrap]：紧凑胶囊（适合选项很短、数量很少的场景）。
/// - [list]：整行复选/单选列表（向导内的配置项统一使用）。
enum ChoiceListLayout { wrap, list }

class ChoiceList<T> extends StatefulWidget {
  final List<String>? tips; // 可选
  final List<String>? tooltips; // 可选，悬停显示
  final List<T> choices;
  final List<T> selectedChoices;
  final bool isMultipleSelection;
  final bool allowToggle;
  final String title;
  final String subTitle;
  final Widget header;
  final Widget footer;
  final double width;
  final List<String> tiplist;
  final bool showTip;
  final bool initiallyExpanded;
  final String? expandTitle;
  final bool alwaysShowTitle;
  final bool showBorder;
  final ChoiceListLayout layout;
  final String Function(T choice)? labelBuilder;
  final ValueChanged<List<T>>? onChanged;

  const ChoiceList({
    super.key,
    required this.choices,
    this.onChanged,
    this.tips,
    this.tooltips,
    this.selectedChoices = const [],
    this.isMultipleSelection = false,
    this.allowToggle = true,
    this.showBorder = false,
    this.labelBuilder,
    this.title = '',
    this.subTitle = '',
    this.header = const SizedBox.shrink(),
    this.footer = const SizedBox.shrink(),
    this.width = double.infinity,
    this.tiplist = const [],
    this.showTip = false,
    this.initiallyExpanded = false,
    this.alwaysShowTitle = true,
    this.expandTitle,
    this.layout = ChoiceListLayout.wrap,
  }) : assert(
          tips == null || tips.length == choices.length,
          'tips 长度必须和 choices 一致',
        );

  @override
  State createState() => _ChoiceListState<T>();
}

class _ChoiceListState<T> extends State<ChoiceList<T>> {
  late List<T> _selectedChoices;
  bool _isExpanded = false;

  @override
  void initState() {
    super.initState();
    _selectedChoices = _normalizeSelectedChoices(widget.selectedChoices);
    _isExpanded = widget.initiallyExpanded;
  }

  @override
  void didUpdateWidget(covariant ChoiceList<T> oldWidget) {
    super.didUpdateWidget(oldWidget);

    final choicesChanged = !_listEqualsByValue(
      oldWidget.choices,
      widget.choices,
    );

    final selectedChanged = !_listEqualsByValue(
      oldWidget.selectedChoices,
      widget.selectedChoices,
    );
    final normalizedSelectedChoices =
        _normalizeSelectedChoices(widget.selectedChoices);
    final internalSelectedOutOfSync = !_listEqualsByValue(
      _selectedChoices,
      normalizedSelectedChoices,
    );

    final expandedChanged =
        oldWidget.initiallyExpanded != widget.initiallyExpanded;

    if (choicesChanged || selectedChanged || internalSelectedOutOfSync) {
      _selectedChoices = normalizedSelectedChoices;
    }

    if (expandedChanged) {
      _isExpanded = widget.initiallyExpanded;
    }
  }

  List<T> _normalizeSelectedChoices(List<T> source) {
    return source.where((item) => widget.choices.contains(item)).toList();
  }

  bool _listEqualsByValue(List<T> a, List<T> b) {
    if (identical(a, b)) return true;

    if (a.length != b.length) return false;

    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) {
        return false;
      }
    }

    return true;
  }

  bool get _isAllSelected {
    return widget.choices.isNotEmpty &&
        _selectedChoices.length == widget.choices.length;
  }

  bool get _isNoneSelected => _selectedChoices.isEmpty;

  void _toggleAllSelection() {
    setState(() {
      if (_isAllSelected) {
        _selectedChoices.clear();
      } else {
        _selectedChoices = List<T>.from(widget.choices);
      }
    });

    widget.onChanged?.call(List<T>.from(_selectedChoices));
  }

  void _handleChipSelection(T choice, bool isSelected) {
    setState(() {
      if (widget.isMultipleSelection) {
        if (isSelected) {
          if (!_selectedChoices.contains(choice)) {
            _selectedChoices.add(choice);
          }
        } else {
          _selectedChoices.remove(choice);
        }
      } else {
        if (!widget.allowToggle && _selectedChoices.contains(choice)) {
          return;
        }

        _selectedChoices = isSelected ? [choice] : [];
      }
    });

    widget.onChanged?.call(List<T>.from(_selectedChoices));
  }

  @override
  Widget build(BuildContext context) {
    final subWidgets = widget.choices.asMap().entries.map((entry) {
      final index = entry.key;
      final choice = entry.value;
      final label = widget.labelBuilder?.call(choice) ?? choice.toString();
      final tip = widget.tips?[index];
      final isSelected = _selectedChoices.contains(choice);

      return Padding(
        padding: const EdgeInsets.all(4.0),
        child: ChoiceChipTile(
          tip: tip,
          label: label,
          selected: isSelected,
          radio: !widget.isMultipleSelection,
          showBorder: widget.showBorder,
          onChanged: (value) => _handleChipSelection(choice, value),
          tooltip: widget.tooltips?[index] ??
              (widget.showTip && widget.tiplist.isNotEmpty
                  ? widget.tiplist[index]
                  : ""),
        ),
      );
    }).toList();

    final listLayout = widget.layout == ChoiceListLayout.list;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        widget.header,
        if (widget.title.isNotEmpty || widget.subTitle.isNotEmpty)
          _buildTitle(),
        if (listLayout) _buildListLayout() else ...[
          if (widget.expandTitle != null && widget.expandTitle!.isNotEmpty)
            _buildExpandableContent(subWidgets)
          else
            Wrap(children: subWidgets),
        ],
        widget.footer,
      ],
    );
  }

  /// 整行列表：复选框/单选 + 标题 + 说明 + 信息点。
  ///
  /// 与设置页的 AppCheckRow 同源，避免同一向导里一半胶囊一半开关。
  Widget _buildListLayout() {
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);
    final rows = <Widget>[];

    if (widget.expandTitle != null && widget.expandTitle!.isNotEmpty) {
      rows.add(
        InkWell(
          onTap: widget.isMultipleSelection ? _toggleAllSelection : null,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.xxs,
              AppSpacing.xs,
              AppSpacing.xxs,
              AppSpacing.sm,
            ),
            child: Row(
              children: [
                if (widget.isMultipleSelection) ...[
                  Checkbox(
                    tristate: true,
                    value: _isAllSelected
                        ? true
                        : _isNoneSelected
                            ? false
                            : null,
                    onChanged: (_) => _toggleAllSelection(),
                    visualDensity: VisualDensity.compact,
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  const SizedBox(width: AppSpacing.sm),
                ],
                Expanded(
                  child: Text(
                    widget.expandTitle!,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
      rows.add(
        Divider(
          height: 1,
          thickness: 1,
          color: palette.hairline.withValues(alpha: 0.55),
        ),
      );
    }

    for (var index = 0; index < widget.choices.length; index++) {
      final choice = widget.choices[index];
      final label = widget.labelBuilder?.call(choice) ?? choice.toString();
      final tip = widget.tips?[index] ?? '';
      final tooltip = widget.tooltips?[index] ??
          (widget.showTip && widget.tiplist.isNotEmpty
              ? widget.tiplist[index]
              : '');
      final selected = _selectedChoices.contains(choice);
      final description = tip.trim().isNotEmpty
          ? tip.trim()
          : _firstLine(tooltip);

      if (index > 0) {
        rows.add(
          Divider(
            height: 1,
            thickness: 1,
            color: palette.hairline.withValues(alpha: 0.55),
          ),
        );
      }

      rows.add(
        InkWell(
          onTap: () => _handleChipSelection(choice, !selected),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.xs,
              vertical: AppSpacing.sm,
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 1),
                  child: widget.isMultipleSelection
                      ? Checkbox(
                          value: selected,
                          onChanged: (value) =>
                              _handleChipSelection(choice, value ?? false),
                          visualDensity: VisualDensity.compact,
                          materialTapTargetSize:
                              MaterialTapTargetSize.shrinkWrap,
                        )
                      : Icon(
                          selected
                              ? Icons.radio_button_checked_rounded
                              : Icons.radio_button_unchecked_rounded,
                          size: 18,
                          color: selected
                              ? palette.accent
                              : theme.colorScheme.onSurfaceVariant
                                  .withValues(alpha: 0.6),
                        ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        label,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight:
                              selected ? FontWeight.w600 : FontWeight.w400,
                          color: selected
                              ? palette.accentStrong
                              : theme.colorScheme.onSurface,
                        ),
                      ),
                      if (description.isNotEmpty) ...[
                        const SizedBox(height: 1),
                        Text(
                          description,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                if (tooltip.trim().isNotEmpty) ...[
                  const SizedBox(width: AppSpacing.xs),
                  InfoDot(message: tooltip, size: 13),
                ],
              ],
            ),
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: rows,
    );
  }

  String _firstLine(String text) {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return '';
    return trimmed.split(RegExp(r'[\n。；]')).first.trim();
  }

  Widget _buildTitle() {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 10, bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Flexible(
            child: Text(
              widget.title,
              style: theme.textTheme.titleMedium,
            ),
          ),
          if (widget.subTitle.isNotEmpty) const SizedBox(width: 5),
          if (widget.subTitle.isNotEmpty)
            Flexible(
              child: Text(
                widget.subTitle,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildExpandableContent(List<Widget> subWidgets) {
    final expansionContent = Wrap(children: subWidgets);

    return widget.alwaysShowTitle
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildExpandableTitle(),
              expansionContent,
            ],
          )
        : ExpansionTile(
            childrenPadding: EdgeInsets.zero,
            collapsedBackgroundColor: Theme.of(context)
                .colorScheme
                .surfaceContainerHighest
                .withValues(alpha: 0.35),
            initiallyExpanded: widget.initiallyExpanded,
            title: _buildExpandableTitle(),
            onExpansionChanged: (expanded) {
              setState(() {
                _isExpanded = expanded;
              });
            },
            children: _isExpanded ? [expansionContent] : [],
          );
  }

  Widget _buildExpandableTitle() {
    final colorScheme = Theme.of(context).colorScheme;
    final selectedColor = AppPalette.of(context).accentStrong;
    final textColor = _isAllSelected
        ? selectedColor
        : Theme.of(context).textTheme.bodyLarge!.color;

    return InkWell(
      onTap: _toggleAllSelection,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Checkbox(
              tristate: true,
              checkColor: colorScheme.onPrimary,
              value: _isAllSelected
                  ? true
                  : _isNoneSelected
                      ? false
                      : null,
              onChanged: (_) => _toggleAllSelection(),
            ),
            const SizedBox(width: 5),
            Flexible(
              child: Text(
                widget.expandTitle!,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: textColor,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
