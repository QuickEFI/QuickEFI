import 'package:flutter/material.dart';
import 'package:quickefi/pages/shared/widgets/app_card.dart';
import 'package:quickefi/utils/app_design.dart';

/// 标记子树内的 [TitleCard] / [ExpanderCard] 使用“配置行”样式：
/// 不再各自绘制卡片，而是由 [ConfigDeck] 统一提供面板、分隔线与内边距。
class ConfigDeckScope extends InheritedWidget {
  const ConfigDeckScope({
    super.key,
    required super.child,
    this.enabled = true,
  });

  final bool enabled;

  static bool of(BuildContext context) {
    return context
            .dependOnInheritedWidgetOfExactType<ConfigDeckScope>()
            ?.enabled ??
        false;
  }

  @override
  bool updateShouldNotify(ConfigDeckScope oldWidget) {
    return oldWidget.enabled != enabled;
  }
}

/// 分组标题：序号 + 标题 + 说明，可选右侧操作。
///
/// 已统一到 [AppSectionHeader]，保留此类仅为兼容旧引用。
class ConfigSectionIntro extends StatelessWidget {
  const ConfigSectionIntro({
    super.key,
    this.index,
    required this.title,
    this.description,
    this.trailing,
    this.padding = const EdgeInsets.only(
      left: AppSpacing.xxs,
      bottom: AppSpacing.sm + 2,
    ),
  });

  final String? index;
  final String title;
  final String? description;
  final Widget? trailing;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: padding,
      child: AppSectionHeader(
        index: index,
        title: title,
        description: description,
        trailing: trailing,
      ),
    );
  }
}

/// 一个配置分组：标题 + 单一面板，面板内每行之间有 1px 发丝分隔线。
///
/// 面板内的 [TitleCard] 会自动切换为扁平配置行，避免出现“卡片套卡片”。
/// 卡片表面统一由 [AppCard] 提供。
class ConfigDeck extends StatelessWidget {
  const ConfigDeck({
    super.key,
    this.index,
    this.title,
    this.description,
    this.trailing,
    required this.children,
  });

  final String? index;
  final String? title;
  final String? description;
  final Widget? trailing;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);

    final rows = <Widget>[];
    for (var i = 0; i < children.length; i++) {
      if (i > 0) {
        rows.add(
          Divider(
            height: 1,
            thickness: 1,
            color: palette.hairline.withValues(
              alpha: palette.isDark ? 0.5 : 0.62,
            ),
          ),
        );
      }
      rows.add(children[i]);
    }

    final hasTitle = title != null && title!.isNotEmpty;

    return AppCard(
      padding: EdgeInsets.zero,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (hasTitle) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.lg + 2,
                AppSpacing.md + 2,
                AppSpacing.lg + 2,
                AppSpacing.md,
              ),
              child: AppSectionHeader(
                index: index,
                title: title!,
                description: description,
                trailing: trailing,
              ),
            ),
            Divider(
              height: 1,
              thickness: 1,
              color: palette.hairline.withValues(
                alpha: palette.isDark ? 0.5 : 0.62,
              ),
            ),
          ],
          ConfigDeckScope(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: rows,
            ),
          ),
        ],
      ),
    );
  }
}
