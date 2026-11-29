import 'package:flutter/material.dart';
import 'package:path/path.dart' as path;
import 'package:rapidefi/pages/hardware/models/hardware_models.dart';
import 'package:rapidefi/utils/app_design.dart';

class HardwareStatusBar extends StatelessWidget {
  final String status;
  final bool isLoading;
  final double progress;
  final int elapsedMs;
  final String importedHardwarePath;
  final String importedAcpiTablesPath;
  final bool showProgressDetails;

  const HardwareStatusBar({
    super.key,
    required this.status,
    required this.isLoading,
    required this.progress,
    required this.elapsedMs,
    this.importedHardwarePath = '',
    this.importedAcpiTablesPath = '',
    this.showProgressDetails = false,
  });

  String get _elapsedSecs => (elapsedMs / 1000).toStringAsFixed(1);

  String get _statusText {
    if (importedHardwarePath.isEmpty) return status;
    final reportName = path.basename(importedHardwarePath);
    final acpiName = importedAcpiTablesPath.isEmpty
        ? '未导入 ACPI'
        : path.basename(importedAcpiTablesPath);
    return '硬件信息: $reportName / $acpiName';
  }

  @override
  Widget build(BuildContext context) {
    final colors = hardwareThemeColors(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final muted = theme.textTheme.labelSmall?.copyWith(
      color: scheme.onSurfaceVariant,
    );

    return Container(
      height: 34,
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.pageGutter),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: colors.borderColor)),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final showLegend = constraints.maxWidth >= 920;
          return Row(
            children: [
              Container(
                width: 6,
                height: 6,
                decoration: BoxDecoration(
                  color: isLoading
                      ? scheme.primary
                      : colors.noteColor.withValues(alpha: 0.55),
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 6),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 360),
                child: Text(
                  _statusText,
                  style: muted,
                  maxLines: 1,
                  softWrap: false,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (showProgressDetails || isLoading) ...[
                const SizedBox(width: 10),
                SizedBox(
                  width: 110,
                  height: 4,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(2),
                    child: _bar(context, colors),
                  ),
                ),
                const SizedBox(width: 8),
                Text('耗时 $_elapsedSecs 秒', style: muted),
              ],
              const Spacer(),
              if (showLegend) const _Legend(),
            ],
          );
        },
      ),
    );
  }

  Widget _bar(BuildContext context, HardwareThemeColors colors) {
    final scheme = Theme.of(context).colorScheme;
    final value = isLoading ? progress : (progress == 0 ? 0.0 : 1.0);
    return Stack(fit: StackFit.expand, children: [
      ColoredBox(color: colors.progressTrack),
      FractionallySizedBox(
        alignment: Alignment.centerLeft,
        widthFactor: value.clamp(0.0, 1.0),
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [scheme.primary, scheme.primary.withValues(alpha: 0.6)],
            ),
          ),
        ),
      ),
    ]);
  }
}

class _Legend extends StatelessWidget {
  const _Legend();

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);

    return Wrap(
      spacing: 12,
      children: [
        _LegendItem(color: palette.success, label: '支持最新系统'),
        _LegendItem(color: palette.warning, label: '支持部分系统'),
        _LegendItem(color: palette.danger, label: '完全不兼容'),
      ],
    );
  }
}

class _LegendItem extends StatelessWidget {
  const _LegendItem({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 6,
          height: 6,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 4),
        Text(
          label,
          style: theme.textTheme.labelSmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}
