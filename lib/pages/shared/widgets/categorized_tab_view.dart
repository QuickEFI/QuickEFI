import 'package:flutter/material.dart';
import 'package:quickefi/pages/shared/widgets/app_tabs.dart';
import 'package:quickefi/utils/app_design.dart';

/// 卡片内的分类子 Tab（胶囊分段）。
///
/// 保留旧构造参数以兼容既有调用；实现已收敛到 [AppTabs]，
/// 全项目不要再出现第二种子 Tab 样式。
class CategorizedTabView extends StatelessWidget {
  const CategorizedTabView({
    super.key,
    required this.controller,
    required this.tabs,
    required this.children,
    this.onTap,
    this.crossAxisAlignment = CrossAxisAlignment.start,
    this.height = AppLayout.secondaryTabHeight,
    this.padding = const EdgeInsets.fromLTRB(
      AppSpacing.pageGutter,
      AppSpacing.xs,
      AppSpacing.pageGutter,
      0,
    ),
    this.isScrollable = true,
    this.labelPadding,
    this.labelStyle,
    this.unselectedLabelStyle,
  });

  final TabController controller;
  final List<Widget> tabs;
  final List<Widget> children;
  final void Function(int)? onTap;
  final CrossAxisAlignment crossAxisAlignment;
  final double height;
  final EdgeInsetsGeometry padding;

  /// 保留旧参数；分段样式始终可横向滚动。
  final bool isScrollable;
  final EdgeInsetsGeometry? labelPadding;
  final TextStyle? labelStyle;
  final TextStyle? unselectedLabelStyle;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: crossAxisAlignment,
      children: [
        AppTabs(
          variant: AppTabVariant.segmented,
          controller: controller,
          tabs: tabs,
          onTap: onTap,
          padding: padding,
          height: height,
          labelPadding: labelPadding,
          labelStyle: labelStyle,
          unselectedLabelStyle: unselectedLabelStyle,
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
