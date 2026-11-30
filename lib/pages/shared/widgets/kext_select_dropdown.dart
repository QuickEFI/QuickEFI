import 'package:flutter/material.dart';
import 'package:quickefi/pages/shared/formatters/kext_label.dart';
import 'package:quickefi/pages/shared/widgets/app_ui.dart';
import 'package:quickefi/utils/config/models/kernel/kernel_kext.dart';

/// 互斥 Kext 的单选下拉：没有卡片标题，没有复选框。
class KextSelectDropdown extends StatelessWidget {
  const KextSelectDropdown({
    super.key,
    required this.label,
    required this.options,
    required this.selected,
    required this.onChanged,
    this.info,
    this.allowNone = true,
    this.noneLabel = '不添加',
    this.labelBuilder,
  });

  final String label;
  final List<KernelKext> options;
  final KernelKext? selected;
  final ValueChanged<KernelKext?> onChanged;
  final String? info;
  final bool allowNone;
  final String noneLabel;
  final String Function(KernelKext)? labelBuilder;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final selectedBundle = selected?.bundlePath ?? '';
    final unique = <String, KernelKext>{};
    for (final option in options) {
      unique.putIfAbsent(option.bundlePath, () => option);
    }

    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: DropdownButtonFormField<String>(
            key: ValueKey('$label::$selectedBundle'),
            initialValue:
                unique.containsKey(selectedBundle) ? selectedBundle : '',
            isExpanded: true,
            decoration: InputDecoration(
              labelText: label,
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 9,
              ),
              border: const OutlineInputBorder(),
            ),
            items: [
              if (allowNone)
                DropdownMenuItem<String>(
                  value: '',
                  child: Text(
                    noneLabel,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              for (final entry in unique.entries)
                DropdownMenuItem<String>(
                  value: entry.key,
                  child: Text(
                    _labelFor(entry.value),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
            ],
            onChanged: (value) {
              if (value == null) return;
              if (value.isEmpty) {
                onChanged(null);
                return;
              }
              onChanged(unique[value]);
            },
          ),
        ),
        if (info != null && info!.trim().isNotEmpty) ...[
          const SizedBox(width: 6),
          InfoDot(message: info!, size: 14),
        ],
      ],
    );
  }

  String _labelFor(KernelKext kext) {
    final custom = labelBuilder?.call(kext);
    if (custom != null && custom.trim().isNotEmpty) return custom;
    final title = kextTitleLabel(kext);
    if (title.isEmpty) return kext.name;
    return title.endsWith('.kext')
        ? title.substring(0, title.length - '.kext'.length)
        : title;
  }
}
