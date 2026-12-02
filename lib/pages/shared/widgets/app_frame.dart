import 'package:flutter/material.dart';
import 'package:quickefi/pages/shared/widgets/app_ui.dart';
import 'package:quickefi/utils/app_design.dart';

/// 页面宽度档位：标准 1180 / 宽版 1560（硬件仪表盘）。
enum AppPageWidth { standard, wide }

double appPageMaxWidth(AppPageWidth width) => switch (width) {
      AppPageWidth.standard => AppLayout.pageMaxWidth,
      AppPageWidth.wide => AppLayout.widePageMaxWidth,
    };

/// 全局统一的页面骨架。
///
/// 标题、可选主 Tab、内容与底部操作栏全部对齐到同一内容宽度，
/// 避免各页面出现「标题贴左、内容居中」的错位。
///
/// 用法：
/// ```dart
/// AppPageShell(
///   title: '常见问题',
///   icon: Icons.help_outline_rounded,
///   trailing: ...,
///   tabs: AppTabs(controller: ..., tabs: [...]), // 可选
///   bottomBar: GuideStepBar(...),                 // 可选
///   body: AppPageContent(child: ...),
/// )
/// ```
class AppPageShell extends StatelessWidget {
  const AppPageShell({
    super.key,
    required this.title,
    required this.body,
    this.icon,
    this.trailing,
    this.tabs,
    this.toolbar,
    this.bottomBar,
    this.width = AppPageWidth.standard,
    this.headerPadding = const EdgeInsets.fromLTRB(
      AppSpacing.pageGutter,
      AppSpacing.xl,
      AppSpacing.pageGutter,
      AppSpacing.sm,
    ),
    this.headerLeading,
    this.showHeader = true,
  });

  final String title;
  final IconData? icon;
  final Widget? headerLeading;
  final Widget? trailing;

  /// 主 Tab 条（位于标题下方）。
  final Widget? tabs;

  /// 标题与 Tab 之间的工具栏（搜索/筛选）。
  final Widget? toolbar;
  final Widget body;
  final Widget? bottomBar;
  final AppPageWidth width;
  final EdgeInsetsGeometry headerPadding;

  /// 嵌入其它页面时只保留内容，不渲染页面标题。
  final bool showHeader;

  @override
  Widget build(BuildContext context) {
    final maxWidth = appPageMaxWidth(width);

    return Scaffold(
      backgroundColor: Colors.transparent,
      bottomNavigationBar: bottomBar,
      body: Column(
        children: [
          if (showHeader)
            Center(
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: maxWidth),
                child: AppPageHeader(
                  title: title,
                  leading: headerLeading ??
                      (icon == null ? null : AppIconBadge(icon: icon!)),
                  trailing: trailing,
                  padding: headerPadding,
                ),
              ),
            ),
          if (toolbar != null)
            Center(
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: maxWidth),
                child: toolbar!,
              ),
            ),
          if (tabs != null)
            Center(
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: maxWidth),
                child: tabs!,
              ),
            ),
          Expanded(child: body),
        ],
      ),
    );
  }
}

/// 页面内容容器：统一滚动、留白与最大宽度。
class AppPageContent extends StatelessWidget {
  const AppPageContent({
    super.key,
    required this.child,
    this.width = AppPageWidth.standard,
    this.padding = const EdgeInsets.fromLTRB(
      AppSpacing.pageGutter,
      AppSpacing.xs,
      AppSpacing.pageGutter,
      AppSpacing.xxl,
    ),
    this.scrollable = true,
    this.controller,
  });

  final Widget child;
  final AppPageWidth width;
  final EdgeInsetsGeometry padding;
  final bool scrollable;
  final ScrollController? controller;

  @override
  Widget build(BuildContext context) {
    final inner = Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: appPageMaxWidth(width)),
        child: child,
      ),
    );

    if (!scrollable) {
      return Padding(padding: padding, child: inner);
    }

    return Scrollbar(
      controller: controller,
      child: SingleChildScrollView(
        controller: controller,
        padding: padding,
        child: inner,
      ),
    );
  }
}
