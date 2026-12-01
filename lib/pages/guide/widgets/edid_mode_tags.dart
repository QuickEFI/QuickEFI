import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:quickefi/utils/app_design.dart';
import 'package:quickefi/utils/config/support/edid_utils.dart';

/// 一个可编辑的显示模式（EDID 时序）。
class EdidModeOption {
  const EdidModeOption({required this.timing, required this.custom});

  final EdidTiming timing;

  /// 用户新增的模式，才允许删除。
  final bool custom;
}

/// EDID 模式标签：点亮表示写入 EDID，支持新增与删除自定义模式。
class EdidModeTags extends StatelessWidget {
  const EdidModeTags({
    super.key,
    required this.options,
    required this.enabled,
    required this.editable,
    required this.onToggle,
    required this.onAdd,
    required this.onDelete,
  });

  final List<EdidModeOption> options;
  final Set<String> enabled;
  final bool editable;
  final ValueChanged<EdidModeOption> onToggle;
  final void Function(int width, int height, double refresh) onAdd;
  final ValueChanged<EdidModeOption> onDelete;

  Future<void> _showAddDialog(BuildContext context) async {
    final result = await showDialog<(int, int, double)>(
      context: context,
      builder: (dialogContext) => const _AddModeDialog(),
    );
    if (result == null) return;
    onAdd(result.$1, result.$2, result.$3);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);

    return Wrap(
      spacing: 6,
      runSpacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        for (final option in options)
          _buildTag(context, theme, palette, option),
        if (editable)
          InkWell(
            onTap: () => _showAddDialog(context),
            borderRadius: BorderRadius.circular(AppRadius.xs),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(AppRadius.xs),
                border: Border.all(
                  color: palette.hairline,
                  style: BorderStyle.solid,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.add_rounded,
                    size: 12,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: 3),
                  Text(
                    '新增',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildTag(
    BuildContext context,
    ThemeData theme,
    AppPalette palette,
    EdidModeOption option,
  ) {
    final timing = option.timing;
    final isOn = enabled.contains(timing.signature);
    final color =
        isOn ? palette.accentStrong : theme.colorScheme.onSurfaceVariant;

    return Tooltip(
      message: timing.tooltip,
      waitDuration: const Duration(milliseconds: 400),
      child: InkWell(
        onTap: editable ? () => onToggle(option) : null,
        borderRadius: BorderRadius.circular(AppRadius.xs),
        child: Container(
          padding: EdgeInsets.fromLTRB(
            8,
            4,
            option.custom && editable ? 3 : 8,
            4,
          ),
          decoration: BoxDecoration(
            color: isOn
                ? palette.soft(palette.accent)
                : palette.surfaceMuted.withValues(
                    alpha: palette.isDark ? 0.45 : 0.35,
                  ),
            borderRadius: BorderRadius.circular(AppRadius.xs),
            border: Border.all(
              color: isOn
                  ? palette.accent.withValues(alpha: 0.42)
                  : palette.hairline,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (isOn) ...[
                Icon(Icons.check_rounded, size: 11, color: color),
                const SizedBox(width: 3),
              ],
              if (timing.preferred) ...[
                Icon(Icons.star_rounded, size: 11, color: color),
                const SizedBox(width: 2),
              ],
              Text(
                timing.label,
                style: monoStyle(context, fontSize: 11).copyWith(
                  color: isOn ? color : theme.colorScheme.onSurfaceVariant,
                ),
              ),
              if (option.custom && editable) ...[
                const SizedBox(width: 2),
                InkResponse(
                  onTap: () => onDelete(option),
                  radius: 10,
                  child: Padding(
                    padding: const EdgeInsets.all(2),
                    child: Icon(
                      Icons.close_rounded,
                      size: 12,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _AddModeDialog extends StatefulWidget {
  const _AddModeDialog();

  @override
  State<_AddModeDialog> createState() => _AddModeDialogState();
}

class _AddModeDialogState extends State<_AddModeDialog> {
  final TextEditingController _widthController = TextEditingController();
  final TextEditingController _heightController = TextEditingController();
  final TextEditingController _refreshController =
      TextEditingController(text: '60');
  String? _error;

  @override
  void dispose() {
    _widthController.dispose();
    _heightController.dispose();
    _refreshController.dispose();
    super.dispose();
  }

  void _submit() {
    final width = int.tryParse(_widthController.text.trim());
    final height = int.tryParse(_heightController.text.trim());
    final refresh = double.tryParse(_refreshController.text.trim());
    final message = _validate(width, height, refresh);
    if (message != null) {
      setState(() => _error = message);
      return;
    }
    Navigator.of(context).pop((width!, height!, refresh!));
  }

  static String? _validate(int? width, int? height, double? refresh) {
    if (width == null || height == null) return '请填写宽度与高度';
    if (width < 320 || width > 8192) return '宽度需在 320–8192 之间';
    if (height < 200 || height > 8192) return '高度需在 200–8192 之间';
    if (refresh == null) return '请填写刷新率';
    if (refresh < 24 || refresh > 480) return '刷新率需在 24–480 Hz 之间';
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AlertDialog(
      scrollable: true,
      title: const Text('新增显示模式'),
      content: SizedBox(
        width: 380,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _widthController,
                    keyboardType: TextInputType.number,
                    inputFormatters: [
                      FilteringTextInputFormatter.digitsOnly,
                    ],
                    decoration: const InputDecoration(
                      labelText: '宽度（像素）',
                      hintText: '2560',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                  ),
                ),
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 8),
                  child: Text('×'),
                ),
                Expanded(
                  child: TextField(
                    controller: _heightController,
                    keyboardType: TextInputType.number,
                    inputFormatters: [
                      FilteringTextInputFormatter.digitsOnly,
                    ],
                    decoration: const InputDecoration(
                      labelText: '高度（像素）',
                      hintText: '1440',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            TextField(
              controller: _refreshController,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: InputDecoration(
                labelText: '刷新率（Hz）',
                hintText: '60',
                border: const OutlineInputBorder(),
                isDense: true,
                errorText: _error,
              ),
              onSubmitted: (_) => _submit(),
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(
              '写入时会生成 CVT-RB 详细时序；若该模式能表示为标准时序，则优先使用标准时序。',
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: _submit,
          child: const Text('添加'),
        ),
      ],
    );
  }
}
