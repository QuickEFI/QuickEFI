import 'package:flutter/material.dart';
import 'package:rapidefi/extension/int_extension.dart';
import 'package:rapidefi/pages/history/model/history_model.dart';
import 'package:rapidefi/pages/shared/widgets/app_ui.dart';
import 'package:rapidefi/utils/app_design.dart';

class HistoryWidget extends StatefulWidget {
  final HistoryModel historyModel;
  final Function(HistoryModel)? onChanged;
  final Function(HistoryModel)? onUpdate;
  final Function(HistoryModel)? onDelete;
  final Function(HistoryModel)? onExport;

  const HistoryWidget({
    super.key,
    required this.historyModel,
    this.onUpdate,
    this.onDelete,
    this.onExport,
    this.onChanged,
  });

  @override
  State<HistoryWidget> createState() => _HistoryWidgetState();
}

class _HistoryWidgetState extends State<HistoryWidget> {
  bool _hovered = false;

  String get _title {
    final model = widget.historyModel;
    return model.name.isEmpty ? model.fileName : model.name;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final palette = AppPalette.of(context);

    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(AppRadius.md),
        child: InkWell(
          borderRadius: BorderRadius.circular(AppRadius.md),
          onTap: () => widget.onChanged?.call(widget.historyModel),
          child: AnimatedContainer(
            duration: AppMotion.fast,
            curve: AppMotion.curve,
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.md + 2,
              AppSpacing.md,
              AppSpacing.sm,
              AppSpacing.md,
            ),
            decoration: BoxDecoration(
              color: _hovered
                  ? scheme.primary.withValues(
                      alpha: palette.isDark ? 0.1 : 0.04,
                    )
                  : scheme.surfaceContainerLow,
              borderRadius: BorderRadius.circular(AppRadius.md),
              border: Border.all(
                color: _hovered
                    ? scheme.primary.withValues(alpha: 0.45)
                    : palette.hairline,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const AppIconBadge(
                      icon: Icons.developer_board_rounded,
                      size: 32,
                    ),
                    const SizedBox(width: AppSpacing.sm + 2),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text(
                          _title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodyLarge?.copyWith(
                            fontWeight: FontWeight.w600,
                            height: 1.35,
                          ),
                        ),
                      ),
                    ),
                    _buildMenu(context),
                  ],
                ),
                const Spacer(),
                Row(
                  children: [
                    Icon(
                      Icons.schedule_rounded,
                      size: 13,
                      color: scheme.onSurfaceVariant,
                    ),
                    const SizedBox(width: 5),
                    Expanded(
                      child: Text(
                        widget.historyModel.timestamp.yyyy_MM_dd_HHmmss(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: monoStyle(context, fontSize: 11).copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Text(
                      '继续编辑',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: palette.accentStrong,
                      ),
                    ),
                    Icon(
                      Icons.chevron_right_rounded,
                      size: 15,
                      color: palette.accentStrong,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildMenu(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return PopupMenuButton<String>(
      tooltip: '更多操作',
      icon: Icon(
        Icons.more_horiz_rounded,
        size: 18,
        color: scheme.onSurfaceVariant,
      ),
      padding: EdgeInsets.zero,
      onSelected: (value) {
        switch (value) {
          case 'rename':
            _rename(context);
            break;
          case 'export':
            widget.onExport?.call(widget.historyModel);
            break;
          case 'delete':
            widget.onDelete?.call(widget.historyModel);
            break;
        }
      },
      itemBuilder: (context) => const [
        PopupMenuItem(
          value: 'rename',
          child: _MenuRow(icon: Icons.edit_outlined, label: '重命名'),
        ),
        PopupMenuItem(
          value: 'export',
          child: _MenuRow(icon: Icons.bolt_outlined, label: '重新生成 EFI'),
        ),
        PopupMenuDivider(),
        PopupMenuItem(
          value: 'delete',
          child: _MenuRow(
            icon: Icons.delete_outline_rounded,
            label: '删除记录',
            danger: true,
          ),
        ),
      ],
    );
  }

  Future<void> _rename(BuildContext context) async {
    final controller = TextEditingController(text: widget.historyModel.name);
    final newName = await showDialog<String>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('重命名 EFI 记录'),
          content: SizedBox(
            width: 360,
            child: TextField(
              controller: controller,
              autofocus: true,
              decoration: InputDecoration(
                hintText: widget.historyModel.fileName,
                labelText: '记录名称',
              ),
              onSubmitted: (value) => Navigator.pop(context, value.trim()),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, controller.text.trim()),
              child: const Text('保存'),
            ),
          ],
        );
      },
    );
    // 等弹窗退出动画结束后再释放，避免 TextField 在动画中访问已释放的控制器。
    Future<void>.delayed(const Duration(milliseconds: 300), controller.dispose);
    if (!mounted) return;
    if (newName == null || newName.isEmpty) return;
    widget.historyModel.name = newName;
    widget.onUpdate?.call(widget.historyModel);
  }
}

class _MenuRow extends StatelessWidget {
  const _MenuRow({
    required this.icon,
    required this.label,
    this.danger = false,
  });

  final IconData icon;
  final String label;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = danger
        ? AppPalette.of(context).danger
        : theme.colorScheme.onSurface;

    return Row(
      children: [
        Icon(icon, size: 16, color: color),
        const SizedBox(width: AppSpacing.sm),
        Text(
          label,
          style: theme.textTheme.bodyMedium?.copyWith(color: color),
        ),
      ],
    );
  }
}
