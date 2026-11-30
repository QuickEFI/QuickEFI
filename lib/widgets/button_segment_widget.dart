import 'package:flutter/material.dart';
import 'package:quickefi/utils/app_design.dart';

class ButtonSegmentWidget extends StatefulWidget {
  const ButtonSegmentWidget({
    super.key,
    required this.labels,
    this.onSelectionChanged,
    this.initialSelection,
    this.segmentHeight = 36,
    this.horizontalPadding = 16,
  });

  final List<String> labels;
  final ValueChanged<Set<String>>? onSelectionChanged;
  final Set<String>? initialSelection;
  final double segmentHeight;
  final double horizontalPadding;

  @override
  State<ButtonSegmentWidget> createState() => _ButtonSegmentWidgetState();
}

class _ButtonSegmentWidgetState extends State<ButtonSegmentWidget> {
  late Set<String> selected;

  @override
  void initState() {
    super.initState();
    selected = widget.initialSelection ?? {widget.labels.first};
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final palette = AppPalette.of(context);
    final radius = BorderRadius.circular(AppRadius.sm);

    return SizedBox(
      height: widget.segmentHeight,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Container(
          padding: const EdgeInsets.all(2),
          decoration: BoxDecoration(
            color: scheme.surfaceContainerHighest.withValues(
              alpha: palette.isDark ? 0.3 : 0.5,
            ),
            border: Border.all(color: palette.hairline),
            borderRadius: radius,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final label in widget.labels)
                _buildSegment(
                  context,
                  text: label,
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSegment(BuildContext context, {required String text}) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final palette = AppPalette.of(context);
    final isSelected = selected.contains(text);
    final radius = BorderRadius.circular(6);

    return Material(
      color: isSelected
          ? scheme.primary.withValues(alpha: 0.14)
          : Colors.transparent,
      borderRadius: radius,
      child: InkWell(
        borderRadius: radius,
        onTap: () {
          if (selected.length == 1 && selected.contains(text)) {
            return;
          }
          final newSelection = {text};
          setState(() => selected = newSelection);
          widget.onSelectionChanged?.call(newSelection);
        },
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: widget.horizontalPadding,
            vertical: 2,
          ),
          child: Center(
            child: Text(
              text,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: isSelected ? palette.accentStrong : scheme.onSurfaceVariant,
                fontWeight: isSelected ? FontWeight.w600 : FontWeight.w400,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
