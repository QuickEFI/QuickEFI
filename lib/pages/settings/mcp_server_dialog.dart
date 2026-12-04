import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:oktoast/oktoast.dart';
import 'package:quickefi/pages/shared/widgets/app_card.dart';
import 'package:quickefi/pages/shared/widgets/app_ui.dart';
import 'package:quickefi/utils/app_design.dart';
import 'package:quickefi/utils/i18n.dart';
import 'package:quickefi/utils/mcp/mcp_config.dart';
import 'package:quickefi/utils/mcp/mcp_server_service.dart';
import 'package:quickefi/utils/mcp/mcp_tool_registry.dart';

/// 打开「MCP 服务」配置弹窗（设置 → 系统）。
Future<void> showMcpServerDialog(BuildContext context) {
  return showDialog<void>(
    context: context,
    builder: (_) => const McpServerDialog(),
  );
}

class McpServerDialog extends StatefulWidget {
  const McpServerDialog({super.key});

  @override
  State<McpServerDialog> createState() => _McpServerDialogState();
}

class _McpServerDialogState extends State<McpServerDialog> {
  final McpServerService _service = McpServerService.instance;
  late final TextEditingController _portController =
      TextEditingController(text: '${_service.port}');
  bool _busy = false;

  @override
  void dispose() {
    _portController.dispose();
    super.dispose();
  }

  Future<void> _toggle(bool value) async {
    setState(() => _busy = true);
    try {
      await _service.setEnabled(value);
      if (value && _service.status == McpServerStatus.error) {
        showToast(_failureMessage());
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _applyPort() async {
    final value = int.tryParse(_portController.text.trim());
    if (value == null ||
        value < McpConfig.minPort ||
        value > McpConfig.maxPort) {
      showToast(
        L10n.sp('端口需在 {min}–{max} 之间', {
          'min': '${McpConfig.minPort}',
          'max': '${McpConfig.maxPort}',
        }),
      );
      return;
    }
    setState(() => _busy = true);
    try {
      await _service.setPort(value);
      if (_service.status == McpServerStatus.error) {
        showToast(_failureMessage());
      } else {
        showToast(L10n.s('已保存'));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _failureMessage() => L10n.sp('启动失败：{error}', {
        'error': _service.lastError ?? '',
      });

  Future<void> _copy(String text, String message) async {
    await Clipboard.setData(ClipboardData(text: text));
    showToast(message);
  }

  String _statusLabel(McpServerStatus status) => switch (status) {
        McpServerStatus.running => L10n.s('运行中'),
        McpServerStatus.starting => L10n.s('启动中…'),
        McpServerStatus.error => L10n.s('启动失败'),
        McpServerStatus.stopped => L10n.s('已停止'),
      };

  AppTone _statusTone(McpServerStatus status) => switch (status) {
        McpServerStatus.running => AppTone.success,
        McpServerStatus.starting => AppTone.warning,
        McpServerStatus.error => AppTone.danger,
        McpServerStatus.stopped => AppTone.neutral,
      };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);

    return AlertDialog(
      titlePadding: const EdgeInsets.fromLTRB(20, 18, 20, 0),
      contentPadding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
      title: Row(
        children: [
          const AppIconBadge(icon: Icons.hub_outlined, size: 36),
          const SizedBox(width: AppSpacing.md),
          Expanded(child: Text(L10n.s('MCP 服务'))),
        ],
      ),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: SingleChildScrollView(
          child: AnimatedBuilder(
            animation: _service,
            builder: (context, _) {
              final running = _service.isRunning;
              final error = _service.status == McpServerStatus.error;
              return Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      AppPill(
                        _statusLabel(_service.status),
                        tone: _statusTone(_service.status),
                        icon: running
                            ? Icons.check_circle_outline
                            : error
                                ? Icons.error_outline
                                : Icons.pause_circle_outline,
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(
                        child: SelectableText(
                          _service.endpoint,
                          maxLines: 1,
                          style: monoStyle(context).copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: L10n.t('common.copy'),
                        visualDensity: VisualDensity.compact,
                        onPressed: () =>
                            _copy(_service.endpoint, L10n.s('已复制')),
                        icon: const Icon(Icons.copy_rounded, size: 16),
                      ),
                    ],
                  ),
                  if (error) ...[
                    const SizedBox(height: AppSpacing.sm),
                    AppInfoBanner(
                      message: _failureMessage(),
                      tone: AppTone.danger,
                      icon: Icons.error_outline_rounded,
                    ),
                  ],
                  const SizedBox(height: AppSpacing.sm),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    value: _service.enabled,
                    onChanged: _busy ? null : _toggle,
                    title: Text(
                      L10n.s('启用本地 MCP 服务'),
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    subtitle: Text(
                      L10n.s('允许 AI 客户端通过本机 HTTP 读取硬件信息、兼容性结论与内置文档。'),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                        height: 1.45,
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Row(
                    children: [
                      Text(L10n.s('端口'), style: theme.textTheme.bodyMedium),
                      const SizedBox(width: AppSpacing.md),
                      SizedBox(
                        width: 120,
                        child: TextField(
                          controller: _portController,
                          keyboardType: TextInputType.number,
                          inputFormatters: <TextInputFormatter>[
                            FilteringTextInputFormatter.digitsOnly,
                          ],
                          decoration: const InputDecoration(isDense: true),
                          onSubmitted: (_) => _applyPort(),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      OutlinedButton(
                        onPressed: _busy ? null : _applyPort,
                        child: Text(L10n.s('应用')),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  Text(
                    L10n.s('客户端配置'),
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  AppSubPanel(
                    child: SelectableText(
                      _service.clientConfigJson,
                      style: monoStyle(context).copyWith(
                        height: 1.5,
                        color: theme.colorScheme.onSurface,
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Align(
                    alignment: AlignmentDirectional.centerEnd,
                    child: FilledButton.icon(
                      onPressed: () => _copy(
                        _service.clientConfigJson,
                        L10n.s('客户端配置已复制'),
                      ),
                      icon: const Icon(Icons.content_copy_rounded, size: 16),
                      label: Text(L10n.s('复制客户端配置')),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  Text(
                    L10n.sp('已注册 {count} 个工具', {
                      'count': '${McpToolRegistry.tools.length}',
                    }),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Wrap(
                    spacing: AppSpacing.xs + 2,
                    runSpacing: AppSpacing.xs + 2,
                    children: [
                      for (final tool in McpToolRegistry.tools)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.sm,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: palette.soft(palette.accent),
                            borderRadius: BorderRadius.circular(AppRadius.pill),
                          ),
                          child: Text(
                            tool.name,
                            style: monoStyle(context).copyWith(
                              color: palette.accentStrong,
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.md),
                  AppInfoBanner(
                    message: L10n.s(
                      '仅监听 127.0.0.1，局域网无法访问；所有工具均为只读。',
                    ),
                    tone: AppTone.success,
                    icon: Icons.shield_outlined,
                  ),
                ],
              );
            },
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(L10n.s('关闭')),
        ),
      ],
    );
  }
}
