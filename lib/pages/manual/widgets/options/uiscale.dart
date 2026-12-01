import 'package:quickefi/utils/config/models/enums/uiscale_enum.dart';
import 'package:flutter/material.dart';
import 'package:quickefi/pages/shared/widgets/setting_controls.dart';
import 'package:quickefi/utils/app_design.dart';

class UIScaleWidget extends StatefulWidget {
  final ValueChanged onChanged;
  final UIScale uiScale;
  const UIScaleWidget(
      {super.key, required this.onChanged, this.uiScale = UIScale.scale00});

  @override
  State<UIScaleWidget> createState() => _UIScaleWidgetState();
}

class _UIScaleWidgetState extends State<UIScaleWidget> {
  late UIScale uiScale = widget.uiScale;

  @override
  void didUpdateWidget(covariant UIScaleWidget oldWidget) {
    super.didUpdateWidget(oldWidget);

    if (oldWidget.uiScale != widget.uiScale) {
      uiScale = widget.uiScale;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);
    return Container(
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: palette.hairline),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.md,
              AppSpacing.sm + 2,
              AppSpacing.md,
              2,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '引导界面缩放',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '调整 OpenCore 引导菜单的 UI 缩放比例；按显示器分辨率选择即可。',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    height: 1.5,
                  ),
                ),
              ],
            ),
          ),
          for (var i = 0; i < UIScale.values.length; i++) ...[
            if (i > 0) Divider(height: 1, color: palette.hairline),
            AppRadioRow(
              title: UIScale.values[i].text.description,
              selected: uiScale == UIScale.values[i],
              onTap: () {
                setState(() => uiScale = UIScale.values[i]);
                widget.onChanged.call(uiScale);
              },
            ),
          ],
        ],
      ),
    );
  }
}
