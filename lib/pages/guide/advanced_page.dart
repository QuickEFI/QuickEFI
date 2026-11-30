import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:quickefi/application/guide/guide_session.dart';
import 'package:quickefi/pages/manual/advanced/advanced_config_view.dart';
import 'package:quickefi/pages/shared/widgets/app_ui.dart';
import 'package:quickefi/utils/app_design.dart';
import 'package:quickefi/utils/config/advanced/advanced_config_document.dart';
import 'package:quickefi/utils/config/advanced/advanced_overrides.dart';
import 'package:quickefi/utils/config/services/config_service.dart';
import 'package:quickefi/utils/config/services/config_session.dart';

/// 高级配置：直接编辑 OpenCore 的全部字段。
///
/// 修改立即写回当前配置并记录为“高级覆盖”，简化流程重新生成配置时
/// 会优先保留这些值；生成 EFI 时随模型写入 config.plist。
class AdvancedPage extends StatefulWidget {
  const AdvancedPage({super.key});

  @override
  State<AdvancedPage> createState() => _AdvancedPageState();
}

class _AdvancedPageState extends State<AdvancedPage> {
  final ConfigService _configService = ConfigService();

  AdvancedConfigDocument? _document;
  int _syncedRevision = -1;
  bool _disposed = false;
  GuideSession? _session;

  @override
  void initState() {
    super.initState();
    _configService.setConfigModelMode(ConfigModelMode.manual);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _session ??= context.read<GuideSession>();
  }

  @override
  void dispose() {
    _disposed = true;
    _document?.dispose();
    super.dispose();
  }

  /// 简化流程整体替换配置后（平台切换、读取本机配置等），
  /// 重新载入最新模型，避免编辑树停留在旧快照上。
  AdvancedConfigDocument _ensureDocument() {
    final revision = _configService.advancedModelRevision;
    final current = _document;
    if (current != null && revision == _syncedRevision) return current;

    final next = AdvancedConfigDocument(
      source: _configService.configModel,
      onPathEdited: _handlePathEdited,
    );
    _document = next;
    _syncedRevision = revision;
    if (current != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => current.dispose());
    }
    return next;
  }

  void _handlePathEdited(
    List<Object> path,
    Object? value,
    List<AdvancedListItemAnchor?> anchors,
  ) {
    _configService.applyAdvancedEdit(
      path: path,
      value: value,
      anchors: anchors,
    );
    _session?.notifyModelEdited();
    if (!_disposed && mounted) {
      setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);
    final document = _ensureDocument();
    final overrideCount = _configService.advancedOverrides.length;

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Column(
        children: [
          AppPageHeader(
            title: '高级配置',
            subtitle: '直接编辑 OpenCore 的全部字段。这里的修改优先级最高：'
                '简化流程重新生成配置时不会被覆盖，生成 EFI 时也会写入 config.plist。',
            leading: const AppIconBadge(icon: Icons.tune_rounded),
            trailing: AppPill(
              overrideCount == 0 ? '尚未手工修改' : '$overrideCount 处高级覆盖',
              tone: overrideCount == 0 ? AppTone.neutral : AppTone.success,
              icon: overrideCount == 0
                  ? Icons.edit_note_rounded
                  : Icons.verified_user_outlined,
            ),
          ),
          Expanded(
            child: AdvancedConfigView(
              document: document,
              showTitle: false,
            ),
          ),
        ],
      ),
      bottomNavigationBar: Material(
        color: theme.colorScheme.surface,
        child: Container(
          decoration: BoxDecoration(
            border: Border(top: BorderSide(color: palette.hairline)),
          ),
          child: SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.pageGutter,
                AppSpacing.sm + 2,
                AppSpacing.pageGutter,
                AppSpacing.sm + 2,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      '高级修改已写回当前配置，生成 EFI 时会一并写入。',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                  FilledButton.icon(
                    onPressed: () => context.go('/guide/generate'),
                    icon: const Icon(Icons.bolt_rounded, size: 18),
                    label: const Text('去生成 EFI'),
                    style: const ButtonStyle(
                      minimumSize: WidgetStatePropertyAll(Size(132, 40)),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
