import 'package:flutter/material.dart';
import 'package:quickefi/pages/shared/widgets/app_ui.dart';
import 'package:quickefi/utils/app_design.dart';
import 'package:quickefi/widgets/state_keep_container.dart';

import 'config_deck.dart';
import 'expander_card.dart';

class TitleCard extends StatefulWidget {
  const TitleCard(
      {super.key,
      required this.title,
      this.content,
      this.subTitle,
      this.expander,
      this.snippet,
      this.initiallyExpanded = false,
      this.keepAlive = true,
      this.stacked = false,
      this.inlineExpander = false});
  final String title;
  final String? subTitle;
  final Widget? content;
  final Widget? expander;
  final String? snippet;
  final bool initiallyExpanded;
  final bool keepAlive;

  /// 为 true 时内容放在标题下方并占满整行，适合较长的选项列表。
  final bool stacked;

  /// 在 [ConfigDeck] 内也把 [expander] 直接铺在行下方，而不是收进信息弹窗。
  ///
  /// 主题色板、字体列表这类需要常驻可见的内容使用此模式。
  final bool inlineExpander;
  @override
  State<TitleCard> createState() => _TitleCardState();
}

class _TitleCardState extends State<TitleCard> {
  @override
  Widget build(BuildContext context) {
    final card = ConfigDeckScope.of(context)
        ? _buildDeckRow(context)
        : _buildCard(context);
    if (widget.keepAlive) {
      return StateKeepContainer(child: card);
    }
    return card;
  }

  Widget _buildCard(BuildContext context) {
    return ExpanderCard(
      expander: widget.expander,
      snippet: null,
      initiallyExpanded: widget.initiallyExpanded,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final compact = constraints.maxWidth < 520 || widget.stacked;
          final titleSection = _buildTitle(context);
          final content = widget.content == null
              ? null
              : Material(
                  color: Colors.transparent,
                  child: widget.content!,
                );

          if (content == null) return titleSection;

          if (compact) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                titleSection,
                const SizedBox(height: AppSpacing.md),
                content,
              ],
            );
          }

          return Row(
            children: [
              Expanded(flex: 4, child: titleSection),
              const SizedBox(width: AppSpacing.lg),
              Flexible(
                flex: 6,
                child: Align(
                  alignment: Alignment.centerRight,
                  child: content,
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  /// 面板内的一行：标签 + 控件；说明收进行尾的信息图标。
  Widget _buildDeckRow(BuildContext context) {
    final hasSnippet =
        widget.snippet != null && widget.snippet!.trim().isNotEmpty;
    final hasInlineExpander = widget.inlineExpander && widget.expander != null;
    final hasInfo =
        hasSnippet || (widget.expander != null && !hasInlineExpander);
    final inlineInfo = hasInfo
        ? (hasSnippet
            ? InfoDot(message: widget.snippet!, size: 14)
            : _buildExpanderInfo(context))
        : null;
    final colors = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Material(
      color: Colors.transparent,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.lg + 2,
          vertical: AppSpacing.md + 1,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            LayoutBuilder(
              builder: (context, constraints) {
                final compact = constraints.maxWidth < 520 || widget.stacked;
                final label = _buildDeckLabel(context);
                final control = widget.content;

                if (compact) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(child: label),
                          if (inlineInfo != null) inlineInfo,
                        ],
                      ),
                      if (control != null) ...[
                        const SizedBox(height: AppSpacing.sm + 2),
                        control,
                      ],
                    ],
                  );
                }

                return Row(
                  children: [
                    SizedBox(
                      width: AppLayout.settingLabelWidth,
                      child: label,
                    ),
                    const SizedBox(width: AppSpacing.md),
                    Expanded(
                      child: Align(
                        alignment: Alignment.centerRight,
                        child: control ?? const SizedBox.shrink(),
                      ),
                    ),
                    if (inlineInfo != null) ...[
                      const SizedBox(width: AppSpacing.xs),
                      inlineInfo,
                    ],
                  ],
                );
              },
            ),
            if (hasInlineExpander) ...[
              const SizedBox(height: AppSpacing.sm + 2),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(AppSpacing.sm + 2),
                decoration: BoxDecoration(
                  color: colors.surfaceContainerHighest.withValues(
                    alpha: isDark ? 0.22 : 0.32,
                  ),
                  borderRadius: BorderRadius.circular(AppRadius.sm),
                ),
                child: widget.expander!,
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildExpanderInfo(BuildContext context) {
    final color = Theme.of(context).colorScheme.onSurfaceVariant;
    return Tooltip(
      message: '查看说明',
      waitDuration: const Duration(milliseconds: 300),
      child: InkResponse(
        onTap: () => showDialog<void>(
          context: context,
          builder: (dialogContext) => Dialog(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 760, maxHeight: 620),
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.lg),
                child: widget.expander!,
              ),
            ),
          ),
        ),
        radius: 14,
        child: Padding(
          padding: const EdgeInsets.all(3),
          child: Icon(
            Icons.info_outline_rounded,
            size: 14,
            color: color.withValues(alpha: 0.75),
          ),
        ),
      ),
    );
  }

  Widget _buildDeckLabel(BuildContext context) {
    final theme = Theme.of(context);
    final title = widget.title.replaceFirst(RegExp(r'[:：]\s*$'), '');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.titleSmall?.copyWith(
            fontSize: 13.5,
            fontWeight: FontWeight.w600,
            height: 1.3,
          ),
        ),
        if (widget.subTitle != null && widget.subTitle!.trim().isNotEmpty) ...[
          const SizedBox(height: 2),
          Text(
            widget.subTitle!,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodySmall?.copyWith(
              fontSize: 11.5,
              color: theme.colorScheme.onSurfaceVariant,
              height: 1.35,
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildTitle(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);
    final title = widget.title.replaceFirst(RegExp(r'[:：]\s*$'), '');

    return Row(
      children: [
        Container(
          width: 3,
          height: 15,
          decoration: BoxDecoration(
            color: palette.accent,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        const SizedBox(width: AppSpacing.sm + 2),
        Flexible(
          child: Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.titleMedium,
          ),
        ),
        if (widget.subTitle != null && widget.subTitle!.isNotEmpty) ...[
          const SizedBox(width: AppSpacing.sm),
          Flexible(
            child: Text(
              widget.subTitle!,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        ],
        if (widget.snippet != null && widget.snippet!.trim().isNotEmpty) ...[
          const SizedBox(width: 4),
          InfoDot(message: widget.snippet!, size: 13),
        ],
      ],
    );
  }
}
