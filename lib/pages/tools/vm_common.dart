import 'package:flutter/material.dart';
import 'package:quickefi/pages/shared/widgets/app_card.dart';
import 'package:quickefi/pages/shared/widgets/app_ui.dart';
import 'package:quickefi/utils/app_design.dart';

/// 虚拟机列表的展示方式（HyperMac 与 VMwareOS 共用）。
enum VmLayoutView { cards, list }

/// 卡片 / 列表视图切换按钮组。
class VmViewToggle extends StatelessWidget {
  const VmViewToggle({
    super.key,
    required this.view,
    required this.onChanged,
  });

  final VmLayoutView view;
  final ValueChanged<VmLayoutView> onChanged;

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppRadius.sm),
        border: Border.all(color: palette.hairline),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _ViewButton(
            icon: Icons.grid_view_rounded,
            tooltip: '卡片视图',
            selected: view == VmLayoutView.cards,
            onPressed: () => onChanged(VmLayoutView.cards),
          ),
          _ViewButton(
            icon: Icons.view_list_rounded,
            tooltip: '列表视图',
            selected: view == VmLayoutView.list,
            onPressed: () => onChanged(VmLayoutView.list),
          ),
        ],
      ),
    );
  }
}

class _ViewButton extends StatelessWidget {
  const _ViewButton({
    required this.icon,
    required this.tooltip,
    required this.selected,
    required this.onPressed,
  });

  final IconData icon;
  final String tooltip;
  final bool selected;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(AppRadius.sm),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          color: selected ? palette.accentStrong.withValues(alpha: 0.12) : null,
          child: Icon(
            icon,
            size: 17,
            color: selected
                ? palette.accentStrong
                : Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
      ),
    );
  }
}

/// 虚拟机画面区域：有截图时显示截图，否则显示状态图标与提示文字。
class VmPreviewSurface extends StatelessWidget {
  const VmPreviewSurface({
    super.key,
    required this.height,
    required this.running,
    required this.stateLabel,
    this.image,
    this.placeholderIcon = Icons.desktop_windows_outlined,
    this.placeholderText,
    this.compact = false,
    this.overlay,
  });

  final double height;
  final bool running;
  final String stateLabel;
  final ImageProvider? image;
  final IconData placeholderIcon;
  final String? placeholderText;
  final bool compact;
  final Widget? overlay;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);

    return SizedBox(
      height: height,
      child: Stack(
        fit: StackFit.expand,
        children: [
          Container(
            color: theme.colorScheme.surfaceContainerHighest.withValues(
              alpha: palette.isDark ? 0.22 : 0.32,
            ),
          ),
          if (image != null)
            Image(
              image: image!,
              fit: BoxFit.cover,
              gaplessPlayback: true,
              filterQuality: FilterQuality.medium,
              errorBuilder: (_, __, ___) => const SizedBox.shrink(),
            )
          else
            Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    running ? Icons.monitor_heart_outlined : placeholderIcon,
                    size: compact ? 20 : 28,
                    color:
                        theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.7),
                  ),
                  if (!compact) ...[
                    const SizedBox(height: 6),
                    Text(
                      placeholderText ??
                          (running ? '正在获取画面…' : '虚拟机未运行'),
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          Positioned(
            left: 8,
            top: 8,
            child: AppPill(
              stateLabel,
              tone: running ? AppTone.success : AppTone.neutral,
              icon: running
                  ? Icons.play_circle_outline
                  : Icons.pause_circle_outline,
            ),
          ),
          if (overlay != null)
            Positioned(
              right: 6,
              top: 6,
              child: overlay!,
            ),
        ],
      ),
    );
  }
}

/// 画面右上角的小图标按钮。
class VmOverlayButton extends StatelessWidget {
  const VmOverlayButton({
    super.key,
    required this.tooltip,
    required this.icon,
    required this.onPressed,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(AppRadius.xs),
        child: Container(
          padding: const EdgeInsets.all(5),
          decoration: BoxDecoration(
            color: theme.colorScheme.surface.withValues(alpha: 0.72),
            borderRadius: BorderRadius.circular(AppRadius.xs),
          ),
          child: Icon(icon, size: 15, color: theme.colorScheme.onSurface),
        ),
      ),
    );
  }
}

/// 单行文本输入对话框（扩容、快照名、输入文本等）。
class VmTextPromptDialog extends StatefulWidget {
  const VmTextPromptDialog({
    super.key,
    required this.title,
    required this.label,
    this.initialValue = '',
    this.hint,
    this.confirmLabel = '确定',
    this.multiline = false,
    this.validator,
  });

  final String title;
  final String label;
  final String initialValue;
  final String? hint;
  final String confirmLabel;
  final bool multiline;
  final String? Function(String value)? validator;

  @override
  State<VmTextPromptDialog> createState() => _VmTextPromptDialogState();
}

class _VmTextPromptDialogState extends State<VmTextPromptDialog> {
  late final TextEditingController _controller =
      TextEditingController(text: widget.initialValue);
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final text = _controller.text.trim();
    final error = widget.validator?.call(text);
    if (error != null) {
      setState(() => _error = error);
      return;
    }
    Navigator.of(context).pop(text);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AlertDialog(
      title: Text(widget.title),
      content: SizedBox(
        width: 440,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: _controller,
              autofocus: true,
              minLines: widget.multiline ? 3 : 1,
              maxLines: widget.multiline ? 8 : 1,
              decoration: InputDecoration(
                labelText: widget.label,
                errorText: _error,
              ),
              onSubmitted: widget.multiline ? null : (_) => _submit(),
            ),
            if (widget.hint != null) ...[
              const SizedBox(height: AppSpacing.sm),
              Text(
                widget.hint!,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        FilledButton(onPressed: _submit, child: Text(widget.confirmLabel)),
      ],
    );
  }
}

/// 危险操作确认对话框。
Future<bool> confirmVmAction(
  BuildContext context, {
  required String title,
  required String message,
  String confirmLabel = '继续',
  bool danger = false,
}) async {
  final palette = AppPalette.of(context);
  final result = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text(title),
      content: SizedBox(width: 480, child: Text(message)),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(false),
          child: const Text('取消'),
        ),
        FilledButton(
          style: danger
              ? FilledButton.styleFrom(backgroundColor: palette.danger)
              : null,
          onPressed: () => Navigator.of(dialogContext).pop(true),
          child: Text(confirmLabel),
        ),
      ],
    ),
  );
  return result ?? false;
}

/// 运行日志面板（创建、解锁等长任务共用）。
class VmLogPanel extends StatelessWidget {
  const VmLogPanel({
    super.key,
    required this.lines,
    this.title,
    this.running = false,
    this.onStop,
    this.failed = false,
    this.emptyText = '暂无输出',
    this.height = 220,
  });

  final List<String> lines;
  final String? title;
  final bool running;
  final VoidCallback? onStop;
  final bool failed;
  final String emptyText;
  final double height;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              if (running)
                const SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              else
                Icon(
                  failed
                      ? Icons.error_outline_rounded
                      : Icons.check_circle_outline_rounded,
                  size: 16,
                  color: failed ? palette.danger : palette.success,
                ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  title ?? '运行日志',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelMedium,
                ),
              ),
              if (running && onStop != null)
                TextButton(onPressed: onStop, child: const Text('停止')),
            ],
          ),
          if (running) ...[
            const SizedBox(height: AppSpacing.xs),
            const LinearProgressIndicator(),
          ],
          const SizedBox(height: AppSpacing.sm),
          Container(
            height: height,
            padding: const EdgeInsets.all(AppSpacing.sm),
            decoration: BoxDecoration(
              color: palette.surfaceMuted.withValues(alpha: 0.4),
              borderRadius: BorderRadius.circular(AppRadius.sm),
              border: Border.all(color: palette.hairline),
            ),
            child: lines.isEmpty
                ? Center(
                    child: Text(emptyText, style: theme.textTheme.labelSmall),
                  )
                : ListView.builder(
                    itemCount: lines.length,
                    itemBuilder: (context, index) => Text(
                      lines[index],
                      style: monoStyle(context),
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

/// 字节数格式化为 MB/GB（与 Reims/Stela 页面一致）。
String formatVmBytes(int bytes) {
  if (bytes <= 0) return '0 B';
  const units = ['B', 'KB', 'MB', 'GB', 'TB'];
  var value = bytes.toDouble();
  var unit = 0;
  while (value >= 1024 && unit < units.length - 1) {
    value /= 1024;
    unit++;
  }
  return '${value.toStringAsFixed(unit >= 2 ? 1 : 0)} ${units[unit]}';
}
