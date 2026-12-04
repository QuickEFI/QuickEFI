import 'package:flutter/material.dart';
import 'package:quickefi/pages/shared/widgets/app_ui.dart';
import 'package:quickefi/utils/app_design.dart';

/// 设置页统一控件。
///
/// 全部行控件共享同一套布局：
/// 标题 + 说明（最多 2 行）+ 信息点 + 右侧/左侧控件，
/// 窄窗口（< 560px）自动改成上下堆叠。
///
/// 语义约定（全局唯一）：
/// - 单个功能开/关 → [AppSwitchRow]
/// - 多个可同时开启 → [AppCheckRow]
/// - 互斥选项（2–4 个）→ [AppSegmentedControl]
/// - 互斥选项（更多）→ [AppDropdownRow]
/// - 文本/路径/数值 → [AppTextFieldRow]
class _AppSettingRowBase extends StatelessWidget {
  const _AppSettingRowBase({
    required this.title,
    this.control,
    this.description,
    this.info,
    this.leading,
    this.onTap,
    this.enabled = true,
  });

  final String title;
  final String? description;
  final String? info;
  final Widget? leading;
  final Widget? control;
  final VoidCallback? onTap;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    final textColumn = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          title,
          style: theme.textTheme.bodyMedium?.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
        if ((description ?? '').trim().isNotEmpty) ...[
          const SizedBox(height: 2),
          Text(
            description!,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
              height: 1.45,
            ),
          ),
        ],
      ],
    );

    final infoDot = (info ?? '').trim().isEmpty
        ? null
        : Padding(
            padding: const EdgeInsets.only(left: AppSpacing.xs, top: 2),
            child: InfoDot(message: info!, size: 13),
          );

    return Opacity(
      opacity: enabled ? 1 : 0.55,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppLayout.rowHorizontalPadding,
            vertical: 10,
          ),
          child: LayoutBuilder(
            builder: (context, constraints) {
              if (constraints.maxWidth < 460) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (leading != null) ...[
                          leading!,
                          const SizedBox(width: AppSpacing.sm),
                        ],
                        Expanded(
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(child: textColumn),
                              if (infoDot != null) infoDot,
                            ],
                          ),
                        ),
                      ],
                    ),
                    if (control != null) ...[
                      const SizedBox(height: AppSpacing.sm + 2),
                      Align(alignment: Alignment.centerLeft, child: control),
                    ],
                  ],
                );
              }

              return Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  if (leading != null) ...[
                    leading!,
                    const SizedBox(width: AppSpacing.sm),
                  ],
                  Expanded(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: textColumn),
                        if (infoDot != null) infoDot,
                      ],
                    ),
                  ),
                  if (control != null) ...[
                    const SizedBox(width: AppSpacing.md),
                    Flexible(
                      child: Align(
                        alignment: Alignment.centerRight,
                        child: control,
                      ),
                    ),
                  ],
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

/// 任意自定义控件挂到统一设置行上（组合控件时使用）。
class AppControlRow extends StatelessWidget {
  const AppControlRow({
    super.key,
    required this.title,
    required this.control,
    this.description,
    this.info,
    this.enabled = true,
    this.onTap,
  });

  final String title;
  final Widget control;
  final String? description;
  final String? info;
  final bool enabled;

  /// 点击整行时触发，用于打开详细设置。
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return _AppSettingRowBase(
      title: title,
      description: description,
      info: info,
      control: control,
      enabled: enabled,
      onTap: onTap,
    );
  }
}

/// 单个功能开/关。
class AppSwitchRow extends StatelessWidget {
  const AppSwitchRow({
    super.key,
    required this.title,
    required this.value,
    required this.onChanged,
    this.description,
    this.info,
    this.enabled = true,
  });

  final String title;
  final String? description;
  final String? info;
  final bool value;
  final ValueChanged<bool>? onChanged;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return _AppSettingRowBase(
      title: title,
      description: description,
      info: info,
      enabled: enabled,
      control: Switch(
        value: value,
        onChanged: enabled ? onChanged : null,
      ),
    );
  }
}

/// 连续数值（界面不透明度、缩放等）。
class AppSliderRow extends StatelessWidget {
  const AppSliderRow({
    super.key,
    required this.title,
    required this.value,
    required this.onChanged,
    this.description,
    this.info,
    this.min = 0.15,
    this.max = 1.0,
    this.divisions = 17,
    this.valueLabel,
    this.enabled = true,
  });

  final String title;
  final String? description;
  final String? info;
  final double value;
  final ValueChanged<double>? onChanged;
  final double min;
  final double max;
  final int divisions;
  final String Function(double value)? valueLabel;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final clamped = value.clamp(min, max).toDouble();
    final label = valueLabel?.call(clamped) ?? '${(clamped * 100).round()}%';

    return _AppSettingRowBase(
      title: title,
      description: description,
      info: info,
      enabled: enabled,
      control: SizedBox(
        width: 300,
        child: Row(
          children: [
            Expanded(
              child: SliderTheme(
                data: SliderTheme.of(context).copyWith(
                  trackHeight: 3,
                  thumbShape:
                      const RoundSliderThumbShape(enabledThumbRadius: 7),
                  overlayShape:
                      const RoundSliderOverlayShape(overlayRadius: 14),
                  showValueIndicator: ShowValueIndicator.onlyForDiscrete,
                ),
                child: Slider(
                  value: clamped,
                  min: min,
                  max: max,
                  divisions: divisions,
                  label: label,
                  onChanged: enabled ? onChanged : null,
                ),
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            SizedBox(
              width: 44,
              child: Text(
                label,
                textAlign: TextAlign.end,
                style: theme.textTheme.labelMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 多个可同时开启的选项。
class AppCheckRow extends StatelessWidget {
  const AppCheckRow({
    super.key,
    required this.title,
    required this.value,
    required this.onChanged,
    this.description,
    this.info,
    this.enabled = true,
  });

  final String title;
  final String? description;
  final String? info;
  final bool value;
  final ValueChanged<bool>? onChanged;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return _AppSettingRowBase(
      title: title,
      description: description,
      info: info,
      enabled: enabled,
      leading: Checkbox(
        value: value,
        onChanged:
            enabled ? (checked) => onChanged?.call(checked ?? false) : null,
        visualDensity: VisualDensity.compact,
        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
      control: null,
      onTap: enabled ? () => onChanged?.call(!value) : null,
    );
  }
}

/// 互斥选项的整行单选（行数较少时使用）。
class AppRadioRow extends StatelessWidget {
  const AppRadioRow({
    super.key,
    required this.title,
    required this.selected,
    required this.onTap,
    this.description,
    this.info,
    this.enabled = true,
  });

  final String title;
  final String? description;
  final String? info;
  final bool selected;
  final VoidCallback onTap;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);
    return _AppSettingRowBase(
      title: title,
      description: description,
      info: info,
      enabled: enabled,
      leading: Padding(
        padding: const EdgeInsets.only(top: 2),
        child: Icon(
          selected
              ? Icons.radio_button_checked_rounded
              : Icons.radio_button_unchecked_rounded,
          size: 18,
          color: selected
              ? palette.accent
              : theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.6),
        ),
      ),
      control: null,
      onTap: enabled ? onTap : null,
    );
  }
}

/// 2–4 个互斥选项的胶囊分段。
///
/// 超过 4 个选项请改用 [AppDropdownRow]。
class AppSegmentedControl<T> extends StatelessWidget {
  const AppSegmentedControl({
    super.key,
    required this.options,
    required this.selected,
    required this.onChanged,
    this.enabled = true,
  });

  final List<AppSegmentOption<T>> options;
  final T selected;
  final ValueChanged<T> onChanged;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: SegmentedButton<T>(
        showSelectedIcon: false,
        segments: [
          for (final option in options)
            ButtonSegment<T>(
              value: option.value,
              label: Text(option.label),
            ),
        ],
        selected: {selected},
        onSelectionChanged: enabled
            ? (selection) {
                if (selection.isNotEmpty) onChanged(selection.first);
              }
            : null,
      ),
    );
  }
}

/// 分段选项数据。
class AppSegmentOption<T> {
  const AppSegmentOption(this.value, this.label);

  final T value;
  final String label;
}

/// 2–4 个互斥选项的胶囊分段 + 行标题/说明。
class AppSegmentedRow<T> extends StatelessWidget {
  const AppSegmentedRow({
    super.key,
    required this.title,
    required this.options,
    required this.selected,
    required this.onChanged,
    this.description,
    this.info,
    this.enabled = true,
  });

  final String title;
  final List<AppSegmentOption<T>> options;
  final T selected;
  final ValueChanged<T> onChanged;
  final String? description;
  final String? info;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return _AppSettingRowBase(
      title: title,
      description: description,
      info: info,
      enabled: enabled,
      control: AppSegmentedControl<T>(
        options: options,
        selected: selected,
        onChanged: onChanged,
        enabled: enabled,
      ),
    );
  }
}

/// 统一的下拉控件：36px 高、发丝边框、圆角 8。
///
/// 配置行（[AppDropdownRow]）与卡片行（TitleCard content）共用。
class AppDropdown<T> extends StatelessWidget {
  const AppDropdown({
    super.key,
    required this.value,
    required this.items,
    required this.labelBuilder,
    this.onChanged,
    this.hint = '请选择',
    this.width = 260,
    this.enabled = true,
  });

  final T? value;
  final List<T> items;
  final String Function(T item) labelBuilder;
  final ValueChanged<T?>? onChanged;
  final String hint;
  final double width;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);
    final effectiveValue = items.contains(value) ? value : null;

    return Container(
      width: width,
      height: AppLayout.controlHeight,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(AppRadius.sm),
        border: Border.all(color: palette.hairline),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<T>(
          value: effectiveValue,
          isExpanded: true,
          hint: Text(
            hint,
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
          items: [
            for (final item in items)
              DropdownMenuItem<T>(
                value: item,
                child: Text(
                  labelBuilder(item),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
          ],
          onChanged: enabled ? onChanged : null,
        ),
      ),
    );
  }
}

/// 互斥选项较多的下拉行。
class AppDropdownRow<T> extends StatelessWidget {
  const AppDropdownRow({
    super.key,
    required this.title,
    required this.value,
    required this.items,
    required this.labelBuilder,
    this.onChanged,
    this.description,
    this.info,
    this.hint,
    this.width = 260,
    this.enabled = true,
  });

  final String title;
  final T? value;
  final List<T> items;
  final String Function(T item) labelBuilder;
  final ValueChanged<T?>? onChanged;
  final String? description;
  final String? info;
  final String? hint;
  final double width;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return _AppSettingRowBase(
      title: title,
      description: description,
      info: info,
      enabled: enabled,
      control: AppDropdown<T>(
        value: value,
        items: items,
        labelBuilder: labelBuilder,
        onChanged: onChanged,
        hint: hint ?? '请选择',
        width: width,
        enabled: enabled,
      ),
    );
  }
}

/// 文本/路径/数值输入行。
class AppTextFieldRow extends StatelessWidget {
  const AppTextFieldRow({
    super.key,
    required this.title,
    required this.controller,
    this.description,
    this.info,
    this.hint,
    this.width = 260,
    this.obscureText = false,
    this.onChanged,
    this.enabled = true,
  });

  final String title;
  final TextEditingController controller;
  final String? description;
  final String? info;
  final String? hint;
  final double width;
  final bool obscureText;
  final ValueChanged<String>? onChanged;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final field = SizedBox(
      width: width,
      child: TextField(
        controller: controller,
        obscureText: obscureText,
        enabled: enabled,
        onChanged: onChanged,
        decoration: InputDecoration(
          isDense: true,
          hintText: hint,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 10,
            vertical: 8,
          ),
        ),
      ),
    );

    return _AppSettingRowBase(
      title: title,
      description: description,
      info: info,
      enabled: enabled,
      control: field,
    );
  }
}

/// 统一的多选/单选列表数据。
class AppOption<T> {
  const AppOption({
    required this.value,
    required this.title,
    this.description = '',
    this.info = '',
  });

  final T value;
  final String title;
  final String description;
  final String info;
}

/// 统一的多选/单选选项列表：复选框/单选框 + 标题 + 说明 + 信息点。
///
/// 全项目的「选项清单」只允许通过本组件渲染。
class AppOptionList<T> extends StatelessWidget {
  const AppOptionList({
    super.key,
    required this.options,
    required this.selected,
    required this.onChanged,
    this.multiple = true,
    this.allowToggle = true,
    this.showDividers = true,
  });

  final List<AppOption<T>> options;
  final Set<T> selected;
  final ValueChanged<Set<T>> onChanged;
  final bool multiple;

  /// 单选时是否允许再次点击取消选择。
  final bool allowToggle;
  final bool showDividers;

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    final rows = <Widget>[];
    for (var i = 0; i < options.length; i++) {
      final option = options[i];
      final isSelected = selected.contains(option.value);

      if (showDividers && i > 0) {
        rows.add(
          Divider(
            height: 1,
            thickness: 1,
            color: palette.hairline.withValues(alpha: 0.55),
          ),
        );
      }

      if (multiple) {
        rows.add(
          AppCheckRow(
            title: option.title,
            description: option.description,
            info: option.info,
            value: isSelected,
            onChanged: (checked) {
              final next = Set<T>.from(selected);
              if (checked) {
                next.add(option.value);
              } else {
                next.remove(option.value);
              }
              onChanged(next);
            },
          ),
        );
      } else {
        rows.add(
          AppRadioRow(
            title: option.title,
            description: option.description,
            info: option.info,
            selected: isSelected,
            onTap: () {
              if (isSelected) {
                if (allowToggle) onChanged(<T>{});
                return;
              }
              onChanged(<T>{option.value});
            },
          ),
        );
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: rows,
    );
  }
}

/// 下拉选择：标签在左、控件在右，保留旧调用方式。
///
/// 新代码请使用 [AppDropdownRow]。
class AppSettingDropdown<T> extends StatelessWidget {
  const AppSettingDropdown({
    super.key,
    required this.label,
    required this.value,
    required this.items,
    required this.onChanged,
    this.labelBuilder,
    this.description,
    this.labelWidth = AppLayout.settingLabelWidth,
  });

  final String label;
  final T? value;
  final List<T> items;
  final ValueChanged<T?>? onChanged;
  final String Function(T item)? labelBuilder;
  final String? description;
  final double labelWidth;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);
    final effectiveValue = items.contains(value) ? value : null;

    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppLayout.rowHorizontalPadding,
        vertical: 8,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              SizedBox(
                width: labelWidth,
                child: Text(
                  label,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              Expanded(
                child: Container(
                  height: AppLayout.controlHeight,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(AppRadius.sm),
                    border: Border.all(color: palette.hairline),
                  ),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<T>(
                      value: effectiveValue,
                      isExpanded: true,
                      hint: Text(
                        '未选择',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                      items: [
                        for (final item in items)
                          DropdownMenuItem<T>(
                            value: item,
                            child: Text(
                              labelBuilder?.call(item) ?? item.toString(),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodyMedium,
                            ),
                          ),
                      ],
                      onChanged: onChanged,
                    ),
                  ),
                ),
              ),
            ],
          ),
          if ((description ?? '').isNotEmpty) ...[
            const SizedBox(height: 4),
            Padding(
              padding: EdgeInsets.only(left: labelWidth),
              child: Text(
                description!,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                  height: 1.5,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
