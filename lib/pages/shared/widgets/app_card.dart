import 'package:flutter/material.dart';
import 'package:quickefi/utils/app_design.dart';

/// 应用内唯一的一级卡片表面：`surface` + 发丝边框 + 12px 圆角。
///
/// 所有页面与对话框的顶层卡片都使用它，禁止再各自写
/// `Container(decoration: BoxDecoration(...))` 模拟卡片。
class AppCard extends StatelessWidget {
  const AppCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(AppLayout.cardPadding),
    this.color,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;

  /// 覆盖表面色（默认 `colorScheme.surface`）。
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: color ?? theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: palette.hairline),
      ),
      clipBehavior: Clip.antiAlias,
      child: Padding(padding: padding, child: child),
    );
  }
}

/// 卡片内的子面板：更低的层级，用于「附加驱动」「高级属性」这类区块。
///
/// 不使用边框，靠略深的底色与父卡片区分。
class AppSubPanel extends StatelessWidget {
  const AppSubPanel({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(AppSpacing.md),
  });

  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest.withValues(
          alpha: palette.isDark ? 0.26 : 0.3,
        ),
        borderRadius: BorderRadius.circular(AppRadius.sm),
      ),
      clipBehavior: Clip.antiAlias,
      child: Padding(padding: padding, child: child),
    );
  }
}

/// 分组标题：序号 + 标题 + 一句说明 + 可选右侧操作。
class AppSectionHeader extends StatelessWidget {
  const AppSectionHeader({
    super.key,
    required this.title,
    this.index,
    this.description,
    this.trailing,
  });

  final String title;
  final String? index;
  final String? description;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);

    return Row(
      children: [
        if (index != null && index!.isNotEmpty) ...[
          Text(
            index!,
            style: monoStyle(context, fontSize: 11).copyWith(
              color: palette.accentStrong,
              fontWeight: FontWeight.w600,
              letterSpacing: 0.6,
              height: 1.2,
            ),
          ),
          const SizedBox(width: AppSpacing.sm + 2),
        ],
        Text(
          title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.titleSmall?.copyWith(
            fontSize: 15,
            fontWeight: FontWeight.w600,
            letterSpacing: -0.1,
          ),
        ),
        if (description != null && description!.trim().isNotEmpty) ...[
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Text(
              description!,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        ],
        if (trailing != null) ...[
          const SizedBox(width: AppSpacing.sm),
          trailing!,
        ],
      ],
    );
  }
}

/// 一个配置分组：标题行 + 单一 [AppCard]，行之间有 1px 分隔线。
///
/// [rows] 模式下自动插入分隔线；也可以直接传 [child] 完全自定义内容。
class AppSection extends StatelessWidget {
  const AppSection({
    super.key,
    required this.title,
    this.index,
    this.description,
    this.trailing,
    this.rows = const <Widget>[],
    this.child,
    this.cardPadding = const EdgeInsets.all(AppLayout.cardPadding),
    this.headerPadding = const EdgeInsets.only(
      left: AppSpacing.xxs,
      bottom: 10,
    ),
    this.expand = false,
  });

  final String title;
  final String? index;
  final String? description;
  final Widget? trailing;

  /// 卡片内等宽配置行；自动加分隔线。
  final List<Widget> rows;

  /// 完全自定义的卡片内容（与 [rows] 二选一）。
  final Widget? child;

  final EdgeInsetsGeometry cardPadding;
  final EdgeInsetsGeometry headerPadding;

  /// 在 IntrinsicHeight/Row 布局中让卡片撑满可用高度。
  final bool expand;

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);

    final cardRows = <Widget>[];
    for (var i = 0; i < rows.length; i++) {
      if (i > 0) {
        cardRows.add(
          Divider(
            height: 1,
            thickness: 1,
            color: palette.hairline.withValues(
              alpha: palette.isDark ? 0.5 : 0.62,
            ),
          ),
        );
      }
      cardRows.add(expand ? Expanded(child: rows[i]) : rows[i]);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: headerPadding,
          child: AppSectionHeader(
            index: index,
            title: title,
            description: description,
            trailing: trailing,
          ),
        ),
        if (expand)
          Expanded(
            child: AppCard(
              padding: cardPadding,
              child: child ??
                  Column(
                    mainAxisSize:
                        expand ? MainAxisSize.max : MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: cardRows,
                  ),
            ),
          )
        else
          AppCard(
            padding: cardPadding,
            child: child ??
                Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: cardRows,
                ),
          ),
      ],
    );
  }
}
