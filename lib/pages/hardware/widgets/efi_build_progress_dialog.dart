import 'package:flutter/material.dart';
import 'package:rapidefi/utils/app_design.dart';
import 'package:rapidefi/utils/file_util.dart';
import 'package:rapidefi/utils/log/logwidet.dart';

class EfiBuildProgressHandle {
  EfiBuildProgressHandle._(this._context);

  final BuildContext _context;
  final ValueNotifier<List<String>> _manualLines =
      ValueNotifier<List<String>>(<String>[]);
  final ValueNotifier<_EfiBuildProgressResult?> _result =
      ValueNotifier<_EfiBuildProgressResult?>(null);
  bool _closed = false;

  void addLine(String message) {
    if (_closed) return;
    _manualLines.value = [..._manualLines.value, message];
  }

  void complete({
    required bool success,
    required String outputPath,
    String? message,
  }) {
    if (_closed) return;
    _result.value = _EfiBuildProgressResult(
      success: success,
      outputPath: outputPath,
      message: message,
    );
  }

  void close() {
    _closed = true;
    if (Navigator.of(_context, rootNavigator: true).canPop()) {
      Navigator.of(_context, rootNavigator: true).pop();
    }
  }
}

class _EfiBuildProgressResult {
  const _EfiBuildProgressResult({
    required this.success,
    required this.outputPath,
    this.message,
  });

  final bool success;
  final String outputPath;
  final String? message;
}

class EfiBuildProgressDialog extends StatefulWidget {
  const EfiBuildProgressDialog({super.key, required this.handle});

  final EfiBuildProgressHandle handle;

  static EfiBuildProgressHandle show(BuildContext context) {
    final handle = EfiBuildProgressHandle._(context);
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => EfiBuildProgressDialog(handle: handle),
    );
    return handle;
  }

  @override
  State<EfiBuildProgressDialog> createState() => _EfiBuildProgressDialogState();
}

class _EfiBuildProgressDialogState extends State<EfiBuildProgressDialog> {
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final palette = AppPalette.of(context);

    return ValueListenableBuilder<_EfiBuildProgressResult?>(
      valueListenable: widget.handle._result,
      builder: (context, result, _) {
        final running = result == null;
        final success = result?.success == true;
        final tone = running
            ? palette.accent
            : success
                ? palette.success
                : palette.danger;
        final statusText = running
            ? '正在生成 EFI 与定制 SSDT，请稍后…'
            : result.message ??
                (success ? 'EFI 配置完成。' : 'EFI 配置失败，请检查输出路径或日志。');

        return AlertDialog(
          titlePadding: const EdgeInsets.fromLTRB(20, 18, 20, 0),
          contentPadding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
          actionsPadding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
          title: Text(
            running
                ? '正在配置 EFI'
                : (success ? '配置 EFI 成功' : '配置 EFI 失败'),
          ),
          content: SizedBox(
            width: 640,
            height: 400,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.md,
                    vertical: AppSpacing.sm + 2,
                  ),
                  decoration: BoxDecoration(
                    color: palette.soft(tone),
                    borderRadius: BorderRadius.circular(AppRadius.sm),
                    border: Border.all(color: tone.withValues(alpha: 0.25)),
                  ),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 20,
                        height: 20,
                        child: running
                            ? CircularProgressIndicator(
                                strokeWidth: 2.4,
                                color: tone,
                              )
                            : Icon(
                                success
                                    ? Icons.check_circle_outline_rounded
                                    : Icons.error_outline_rounded,
                                color: tone,
                                size: 20,
                              ),
                      ),
                      const SizedBox(width: AppSpacing.md),
                      Expanded(
                        child: Text(
                          statusText,
                          style: theme.textTheme.bodyMedium,
                        ),
                      ),
                    ],
                  ),
                ),
                if (result != null && result.outputPath.isNotEmpty) ...[
                  const SizedBox(height: AppSpacing.sm + 2),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.md,
                      vertical: AppSpacing.sm,
                    ),
                    decoration: BoxDecoration(
                      color: colorScheme.surfaceContainerHighest
                          .withValues(alpha: 0.45),
                      borderRadius: BorderRadius.circular(AppRadius.sm),
                      border: Border.all(color: palette.hairline),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.folder_outlined,
                          size: 14,
                          color: colorScheme.onSurfaceVariant,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: SelectableText(
                            result.outputPath,
                            maxLines: 2,
                            style: monoStyle(context, fontSize: 11).copyWith(
                              color: colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: AppSpacing.md),
                Expanded(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(AppRadius.sm),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: colorScheme.surfaceContainerLow,
                        borderRadius: BorderRadius.circular(AppRadius.sm),
                        border: Border.all(color: palette.hairline),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(2),
                        child: LogWidget(
                          showChannelTag: false,
                          allChannel: true,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            if (success && result != null && result.outputPath.isNotEmpty)
              FilledButton.icon(
                onPressed: () {
                  final outputPath = result.outputPath;
                  widget.handle.close();
                  FileUtils.revealInFileExplorer(outputPath);
                },
                icon: const Icon(Icons.folder_open_outlined, size: 17),
                label: const Text('打开 EFI 目录'),
              ),
            TextButton(
              onPressed: widget.handle.close,
              child: Text(running ? '关闭窗口' : '关闭'),
            ),
          ],
        );
      },
    );
  }
}
