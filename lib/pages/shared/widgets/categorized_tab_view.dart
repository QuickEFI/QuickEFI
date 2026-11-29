import 'package:flutter/material.dart';
import 'package:rapidefi/utils/app_design.dart';

class CategorizedTabView extends StatelessWidget {
  const CategorizedTabView({
    super.key,
    required this.controller,
    required this.tabs,
    required this.children,
    this.onTap,
    this.crossAxisAlignment = CrossAxisAlignment.start,
    this.height = 40,
    this.indicatorSize = TabBarIndicatorSize.tab,
    this.indicatorWeight = 2,
    this.dividerHeight = 0,
    this.isScrollable = true,
    this.tabAlignment = TabAlignment.start,
    this.labelPadding = const EdgeInsets.symmetric(horizontal: 15),
    this.labelStyle,
    this.unselectedLabelStyle,
    this.labelColor,
    this.unselectedLabelColor,
    this.tabBarTheme,
    this.padding = const EdgeInsets.fromLTRB(
      AppSpacing.pageGutter,
      AppSpacing.sm,
      AppSpacing.pageGutter,
      0,
    ),
  });

  final TabController controller;
  final List<Widget> tabs;
  final List<Widget> children;
  final void Function(int)? onTap;
  final CrossAxisAlignment crossAxisAlignment;
  final double height;
  final TabBarIndicatorSize indicatorSize;
  final double indicatorWeight;
  final double? dividerHeight;
  final bool isScrollable;
  final TabAlignment? tabAlignment;
  final EdgeInsetsGeometry labelPadding;
  final TextStyle? labelStyle;
  final TextStyle? unselectedLabelStyle;
  final Color? labelColor;
  final Color? unselectedLabelColor;
  final TabBarThemeData? tabBarTheme;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final palette = AppPalette.of(context);
    final resolvedTheme =
        (tabBarTheme ?? theme.tabBarTheme).copyWith(
      labelColor: labelColor ?? palette.accentStrong,
      unselectedLabelColor: unselectedLabelColor ?? scheme.onSurfaceVariant,
      indicatorColor: scheme.primary,
      dividerColor: Colors.transparent,
      labelStyle: labelStyle ?? theme.textTheme.labelLarge,
      unselectedLabelStyle: unselectedLabelStyle ?? theme.textTheme.bodyMedium,
    );

    return Column(
      crossAxisAlignment: crossAxisAlignment,
      children: [
        Padding(
          padding: padding,
          child: Container(
            height: height,
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: scheme.surfaceContainerHighest.withValues(
                alpha: palette.isDark ? 0.28 : 0.5,
              ),
              borderRadius: BorderRadius.circular(AppRadius.md - 2),
              border: Border.all(color: palette.hairline),
            ),
            child: Theme(
              data: theme.copyWith(tabBarTheme: resolvedTheme),
              child: TabBar(
                controller: controller,
                indicatorSize: indicatorSize,
                indicatorWeight: indicatorWeight,
                indicator: BoxDecoration(
                  color: scheme.primary.withValues(
                    alpha: palette.isDark ? 0.22 : 0.13,
                  ),
                  borderRadius: BorderRadius.circular(AppRadius.sm),
                ),
                dividerHeight: 0,
                isScrollable: isScrollable,
                tabAlignment: isScrollable ? tabAlignment : null,
                labelPadding: labelPadding,
                labelStyle: labelStyle,
                unselectedLabelStyle: unselectedLabelStyle,
                labelColor: labelColor,
                unselectedLabelColor: unselectedLabelColor,
                tabs: tabs,
                onTap: onTap,
              ),
            ),
          ),
        ),
        Expanded(
          child: TabBarView(
            controller: controller,
            children: children,
          ),
        ),
      ],
    );
  }
}
