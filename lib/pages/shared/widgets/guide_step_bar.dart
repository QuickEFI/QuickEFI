import 'package:flutter/material.dart';
import 'package:quickefi/pages/shared/widgets/app_ui.dart';
import 'package:quickefi/utils/app_design.dart';

/// 引导流程统一的底部栏：左侧当前配置摘要，右侧「上一步 / 下一步」。
///
/// 约定：
/// - 中间步骤只放「上一步」和「下一步」，不再放生成按钮与输出目录；
/// - 最后一步（生成引导）只放「上一步」和「确认生成」，由 [primaryLabel] 指定。
class GuideStepBar extends StatelessWidget {
  const GuideStepBar({
    super.key,
    this.summary = const <Widget>[],
    this.hint,
    this.onBack,
    this.backLabel = '上一步',
    this.onNext,
    this.nextLabel = '下一步',
    this.nextEnabled = true,
    this.onPrimary,
    this.primaryLabel = '确认生成',
    this.primaryBusy = false,
    this.primaryEnabled = true,
    this.primaryIcon = Icons.bolt_rounded,
  });

  /// 当前配置摘要，通常是若干 [AppPill]。
  final List<Widget> summary;

  /// 摘要右侧的补充说明，窄窗口不显示。
  final String? hint;

  final VoidCallback? onBack;
  final String backLabel;

  final VoidCallback? onNext;
  final String nextLabel;

  /// 「下一步」是否可点击；false 时按钮保留但置灰。
  final bool nextEnabled;

  /// 最后一步的主操作；设置后不再显示 [onNext]。
  final VoidCallback? onPrimary;
  final String primaryLabel;
  final bool primaryBusy;
  final bool primaryEnabled;
  final IconData primaryIcon;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);

    return Material(
      color: theme.colorScheme.surface,
      child: Container(
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: palette.hairline)),
        ),
        child: SafeArea(
          top: false,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final showSummary = constraints.maxWidth >= 760;
              final hintText = hint;

              return Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.pageGutter,
                  AppSpacing.sm + 2,
                  AppSpacing.pageGutter,
                  AppSpacing.sm + 2,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: showSummary && summary.isNotEmpty
                          ? Wrap(
                              spacing: 6,
                              runSpacing: 4,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                ...summary,
                                if (hintText != null && hintText.isNotEmpty)
                                  Text(
                                    hintText,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      color: theme.colorScheme.onSurfaceVariant,
                                    ),
                                  ),
                              ],
                            )
                          : const SizedBox.shrink(),
                    ),
                    if (showSummary && summary.isNotEmpty)
                      const SizedBox(width: AppSpacing.lg),
                    if (onBack != null) ...[
                      OutlinedButton.icon(
                        onPressed: onBack,
                        icon: const Icon(Icons.arrow_back_rounded, size: 17),
                        label: Text(backLabel),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                    ],
                    if (onPrimary != null)
                      FilledButton.icon(
                        onPressed:
                            primaryBusy || !primaryEnabled ? null : onPrimary,
                        icon: primaryBusy
                            ? SizedBox(
                                width: 14,
                                height: 14,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: theme.colorScheme.onPrimary,
                                ),
                              )
                            : Icon(primaryIcon, size: 18),
                        label: Text(primaryBusy ? '正在生成…' : primaryLabel),
                        style: const ButtonStyle(
                          minimumSize: WidgetStatePropertyAll(Size(132, 40)),
                        ),
                      )
                    else if (onNext != null)
                      FilledButton.icon(
                        onPressed: nextEnabled ? onNext : null,
                        icon: const Icon(Icons.arrow_forward_rounded, size: 17),
                        label: Text(nextLabel),
                        style: const ButtonStyle(
                          minimumSize: WidgetStatePropertyAll(Size(120, 40)),
                        ),
                      ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}
