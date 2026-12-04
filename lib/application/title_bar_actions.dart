import 'package:fluent_ui/fluent_ui.dart';
import 'package:quickefi/utils/i18n.dart';

/// 标题栏右侧动作：侧边栏折叠 / 展开、深色切换、窗口按钮。
///
/// 只接收当前状态与回调，状态本身仍由 `AppTheme` 持有；
/// 这样折叠按钮可以和深色切换放在同一行，也便于测试。
class AppTitleBarActions extends StatelessWidget {
  const AppTitleBarActions({
    super.key,
    required this.paneCollapsed,
    required this.onTogglePane,
    required this.darkMode,
    required this.onDarkModeChanged,
    this.windowButtons,
  });

  /// 侧边栏当前是否折叠。
  final bool paneCollapsed;

  /// 折叠 / 展开侧边栏。
  final VoidCallback onTogglePane;

  final bool darkMode;
  final ValueChanged<bool> onDarkModeChanged;

  /// 桌面端的最小化 / 最大化 / 关闭按钮；为空时不显示。
  final Widget? windowButtons;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Tooltip(
          message: paneCollapsed ? L10n.s('展开侧边栏') : L10n.s('折叠侧边栏'),
          child: IconButton(
            onPressed: onTogglePane,
            icon: Icon(
              paneCollapsed
                  ? FluentIcons.double_chevron_right
                  : FluentIcons.double_chevron_left,
              size: 14,
            ),
          ),
        ),
        const SizedBox(width: 2),
        Padding(
          padding: const EdgeInsetsDirectional.only(end: 6.0),
          child: ToggleSwitch(
            content: Text(L10n.s('深色'), style: const TextStyle(fontSize: 12)),
            checked: darkMode,
            onChanged: onDarkModeChanged,
          ),
        ),
        if (windowButtons != null) windowButtons!,
      ],
    );
  }
}
