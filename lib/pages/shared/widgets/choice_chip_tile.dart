import 'package:flutter/material.dart';
import 'package:rapidefi/utils/app_design.dart';

class ChoiceChipTile extends StatelessWidget {
  final String label;
  final bool selected;
  final ValueChanged<bool> onChanged;
  final String tooltip;
  final String? tip;
  final bool showBorder;
  final bool radio;
  final TextStyle? labelStyle;
  final TextStyle? tipStyle;

  const ChoiceChipTile({
    super.key,
    required this.label,
    required this.selected,
    required this.onChanged,
    this.tooltip = '',
    this.tip,
    this.showBorder = false,
    this.radio = false,
    this.labelStyle,
    this.tipStyle,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final palette = AppPalette.of(context);
    final radius = BorderRadius.circular(AppRadius.sm);

    final borderColor = selected
        ? scheme.primary.withValues(alpha: 0.5)
        : (showBorder
            ? scheme.onSurface.withValues(alpha: 0.2)
            : palette.hairline);
    final backgroundColor = selected
        ? scheme.primary.withValues(alpha: palette.isDark ? 0.18 : 0.08)
        : Colors.transparent;

    return Tooltip(
      message: tooltip,
      child: Material(
        color: Colors.transparent,
        borderRadius: radius,
        child: InkWell(
          onTap: () => onChanged(!selected),
          borderRadius: radius,
          child: AnimatedContainer(
            duration: AppMotion.fast,
            curve: AppMotion.curve,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: backgroundColor,
              border: Border.all(color: borderColor),
              borderRadius: radius,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                AnimatedContainer(
                  duration: AppMotion.fast,
                  curve: AppMotion.curve,
                  width: 16,
                  height: 16,
                  decoration: BoxDecoration(
                    color: selected ? scheme.primary : Colors.transparent,
                    shape: radio ? BoxShape.circle : BoxShape.rectangle,
                    borderRadius: radio ? null : BorderRadius.circular(AppRadius.xs),
                    border: Border.all(
                      color: selected
                          ? scheme.primary
                          : scheme.onSurfaceVariant.withValues(alpha: 0.55),
                      width: 1.2,
                    ),
                  ),
                  child: selected
                      ? Icon(
                          radio ? Icons.circle : Icons.check_rounded,
                          size: radio ? 7 : 12,
                          color: scheme.onPrimary,
                        )
                      : null,
                ),
                const SizedBox(width: 7),
                Flexible(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (tip != null && tip!.isNotEmpty) ...[
                        Text(
                          tip!,
                          style: tipStyle ??
                              theme.textTheme.labelSmall?.copyWith(
                                color: scheme.onSurfaceVariant,
                              ),
                        ),
                        const SizedBox(height: 2),
                      ],
                      Text(
                        label,
                        softWrap: true,
                        style: labelStyle ??
                            theme.textTheme.bodyMedium?.copyWith(
                              color: selected
                                  ? palette.accentStrong
                                  : scheme.onSurface.withValues(alpha: 0.88),
                              fontWeight:
                                  selected ? FontWeight.w600 : FontWeight.w400,
                            ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
