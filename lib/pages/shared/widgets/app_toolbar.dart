import 'package:flutter/material.dart';
import 'package:quickefi/utils/app_design.dart';

/// 页面工具栏：搜索 + 筛选 + 右侧动作的统一容器。
///
/// 宽屏一行排开，窄屏自动换行；替代各页面自己堆 Row/Wrap 的做法。
class AppToolbar extends StatelessWidget {
  const AppToolbar({
    super.key,
    this.search,
    this.filters = const <Widget>[],
    this.actions = const <Widget>[],
    this.padding = const EdgeInsets.only(bottom: AppSpacing.sm + 2),
    this.searchWidth = 320,
  });

  /// 已经配置好样式的搜索输入框。
  final Widget? search;

  final List<Widget> filters;
  final List<Widget> actions;
  final EdgeInsetsGeometry padding;
  final double searchWidth;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: padding,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final leading = <Widget>[
            if (search != null) SizedBox(width: searchWidth, child: search),
            ...filters,
          ];
          if (constraints.maxWidth < 720) {
            return Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.sm,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [...leading, ...actions],
            );
          }
          return Row(
            children: [
              ...leading,
              const Spacer(),
              ...actions,
            ],
          );
        },
      ),
    );
  }
}
