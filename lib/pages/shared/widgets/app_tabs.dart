import 'package:flutter/material.dart';
import 'package:quickefi/utils/app_design.dart';

/// 全局统一的 Tab 视觉。
///
/// - [AppTabVariant.underline]：页面级主 Tab（44px、发丝分割线、下划线指示）。
/// - [AppTabVariant.segmented]：卡片内子 Tab / 单选分段（胶囊容器 + 选中色块）。
///
/// 全项目只允许通过本组件渲染 Tab，禁止裸写 `TabBar`。
enum AppTabVariant { underline, segmented }

class AppTabs extends StatelessWidget {
  const AppTabs({
    super.key,
    required this.controller,
    required this.tabs,
    this.variant = AppTabVariant.underline,
    this.onTap,
    this.padding = EdgeInsets.zero,
    this.height,
    this.labelPadding,
    this.labelStyle,
    this.unselectedLabelStyle,
  });

  final TabController controller;
  final List<Widget> tabs;
  final AppTabVariant variant;
  final ValueChanged<int>? onTap;

  /// 组件外部的边距；[CategorizedTabView] 通过它维持旧 API。
  final EdgeInsetsGeometry padding;

  /// 覆盖默认高度（underline 44 / segmented 36）。
  final double? height;

  final EdgeInsetsGeometry? labelPadding;

  /// 覆盖默认文字样式（页面级只允许用 textTheme 角色）。
  final TextStyle? labelStyle;
  final TextStyle? unselectedLabelStyle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final palette = AppPalette.of(context);

    final resolvedHeight = height ??
        (variant == AppTabVariant.underline
            ? AppLayout.primaryTabHeight
            : AppLayout.secondaryTabHeight);

    return Padding(
      padding: padding,
      child: switch (variant) {
        AppTabVariant.underline => SizedBox(
            height: resolvedHeight,
            child: TabBar(
              controller: controller,
              isScrollable: true,
              tabAlignment: TabAlignment.start,
              dividerHeight: 1,
              dividerColor: palette.hairline,
              indicatorSize: TabBarIndicatorSize.label,
              indicatorWeight: 2,
              indicatorColor: scheme.primary,
              labelPadding: labelPadding ??
                  const EdgeInsets.symmetric(horizontal: 14),
              labelColor: theme.colorScheme.onSurface,
              unselectedLabelColor: theme.colorScheme.onSurfaceVariant,
              labelStyle: labelStyle ??
                  theme.textTheme.labelLarge?.copyWith(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                  ),
              unselectedLabelStyle: unselectedLabelStyle ??
                  theme.textTheme.labelLarge?.copyWith(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w400,
                  ),
              splashFactory: NoSplash.splashFactory,
              overlayColor: WidgetStatePropertyAll(
                theme.colorScheme.onSurface.withValues(alpha: 0.035),
              ),
              tabs: tabs,
              onTap: onTap,
            ),
          ),
        AppTabVariant.segmented => Container(
            height: resolvedHeight,
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: scheme.surfaceContainerHighest.withValues(
                alpha: palette.isDark ? 0.28 : 0.5,
              ),
              borderRadius: BorderRadius.circular(AppRadius.md - 2),
              border: Border.all(color: palette.hairline),
            ),
            child: TabBar(
              controller: controller,
              isScrollable: true,
              tabAlignment: TabAlignment.start,
              dividerHeight: 0,
              indicator: BoxDecoration(
                color: scheme.primary.withValues(
                  alpha: palette.isDark ? 0.22 : 0.13,
                ),
                borderRadius: BorderRadius.circular(AppRadius.sm),
              ),
              indicatorSize: TabBarIndicatorSize.tab,
              indicatorWeight: 0,
              labelPadding: labelPadding ??
                  const EdgeInsets.symmetric(horizontal: 12),
              labelColor: palette.accentStrong,
              unselectedLabelColor: scheme.onSurfaceVariant,
              labelStyle: labelStyle ??
                  theme.textTheme.labelLarge?.copyWith(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                  ),
              unselectedLabelStyle: unselectedLabelStyle ??
                  theme.textTheme.bodyMedium?.copyWith(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w500,
                  ),
              splashFactory: NoSplash.splashFactory,
              overlayColor: WidgetStatePropertyAll(
                theme.colorScheme.onSurface.withValues(alpha: 0.035),
              ),
              tabs: tabs,
              onTap: onTap,
            ),
          ),
      },
    );
  }
}

/// [AppTabs] + [TabBarView] 的组合，页面级主 Tab 与卡片内子 Tab 通用。
class AppTabView extends StatelessWidget {
  const AppTabView({
    super.key,
    required this.controller,
    required this.tabs,
    required this.children,
    this.variant = AppTabVariant.underline,
    this.onTap,
    this.padding = EdgeInsets.zero,
    this.tabHeight,
  });

  final TabController controller;
  final List<Widget> tabs;
  final List<Widget> children;
  final AppTabVariant variant;
  final ValueChanged<int>? onTap;
  final EdgeInsetsGeometry padding;
  final double? tabHeight;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppTabs(
          controller: controller,
          tabs: tabs,
          variant: variant,
          onTap: onTap,
          padding: padding,
          height: tabHeight,
        ),
        Expanded(
          child: TabBarView(controller: controller, children: children),
        ),
      ],
    );
  }
}
