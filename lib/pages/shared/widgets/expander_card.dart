import 'package:flutter/material.dart' as material;
import 'package:flutter/widgets.dart';
import 'package:quickefi/utils/app_design.dart';

import 'config_deck.dart';

/// 卡片容器。
///
/// 手动配置页要求“所有内容默认展开”，因此这里不再提供折叠交互：
/// [expander] / [snippet] 存在时始终渲染。
class ExpanderCard extends StatefulWidget {
  const ExpanderCard(
      {super.key,
      this.header,
      this.expander,
      required this.child,
      this.backgroundColor,
      this.snippet,
      this.initiallyExpanded = false});

  final Widget? header;
  final Widget? expander;
  final String? snippet;
  final Widget child;
  final Color? backgroundColor;

  /// 保留参数以兼容旧调用；当前始终展开。
  final bool initiallyExpanded;

  @override
  State<ExpanderCard> createState() => _ExpanderCardState();
}

class _ExpanderCardState extends State<ExpanderCard> {
  @override
  Widget build(BuildContext context) {
    final materialTheme = material.Theme.of(context);
    final colors = materialTheme.colorScheme;
    final palette = AppPalette.of(context);
    final radius = BorderRadius.circular(AppRadius.md);
    final hasExpander = widget.expander != null ||
        (widget.snippet != null && widget.snippet!.isNotEmpty);

    if (ConfigDeckScope.of(context)) {
      return material.Material(
        color: material.Colors.transparent,
        child: material.Column(
          crossAxisAlignment: material.CrossAxisAlignment.stretch,
          children: [
            material.Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.lg + 2,
                vertical: AppSpacing.md + 1,
              ),
              child: widget.child,
            ),
            if (hasExpander)
              material.Container(
                width: double.infinity,
                color: colors.surfaceContainerHighest.withValues(
                  alpha: palette.isDark ? 0.16 : 0.24,
                ),
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.lg + 2,
                  AppSpacing.sm + 2,
                  AppSpacing.lg + 2,
                  AppSpacing.md + 2,
                ),
                child: widget.expander ?? material.Text(widget.snippet!),
              ),
          ],
        ),
      );
    }

    return material.Container(
      decoration: material.BoxDecoration(
        // 顶层卡片统一用 surface，不再出现发灰的 surfaceContainerLow。
        color: widget.backgroundColor ?? colors.surface,
        borderRadius: radius,
        border: material.Border.all(color: palette.hairline),
      ),
      child: material.ClipRRect(
        borderRadius: radius,
        child: material.Column(
          mainAxisSize: material.MainAxisSize.min,
          children: [
            material.Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.lg,
                AppSpacing.md + 2,
                AppSpacing.lg,
                AppSpacing.md + 2,
              ),
              child: widget.child,
            ),
            if (hasExpander) ...[
              material.Container(
                height: 1,
                color: palette.hairline,
              ),
              material.Container(
                width: double.infinity,
                color: colors.surfaceContainerHighest.withValues(
                  alpha: palette.isDark ? 0.24 : 0.36,
                ),
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.lg,
                  AppSpacing.md,
                  AppSpacing.lg,
                  AppSpacing.lg,
                ),
                child: widget.expander ?? material.Text(widget.snippet!),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
