import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:quickefi/application/guide/guide_session.dart';
import 'package:quickefi/pages/guide/widgets/guide_step_footer.dart';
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
  String _syncedSignature = '';
  bool _disposed = false;
  GuideSession? _session;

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
    // 高级配置固定编辑生成引导使用的 manual 配置。
    const mode = ConfigModelMode.manual;
    final signature = '${mode.name}:'
        '${_configService.advancedModelRevisionFor(mode)}';
    final current = _document;
    if (current != null && signature == _syncedSignature) return current;

    final next = AdvancedConfigDocument(
      source: _configService.configModelFor(mode),
      onPathEdited: _handlePathEdited,
    );
    _document = next;
    _syncedSignature = signature;
    if (current != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => current.dispose());
    }
    return next;
  }

  void _reloadFromModel() {
    _document?.flush();
    setState(() => _syncedSignature = '');
  }

  void _handlePathEdited(
    List<Object> path,
    Object? value,
    List<AdvancedListItemAnchor?> anchors, {
    bool structural = false,
  }) {
    _configService.applyAdvancedEdit(
      path: path,
      value: value,
      anchors: anchors,
      structural: structural,
      mode: ConfigModelMode.manual,
    );
    if (!_disposed) {
      _session?.notifyModelEdited();
      if (mounted) setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    final document = _ensureDocument();
    final overrideCount = _configService
        .advancedOverridesFor(ConfigModelMode.manual)
        .length;

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Column(
        children: [
          AppPageHeader(
            title: '高级配置',
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.pageGutter,
              AppSpacing.xl,
              AppSpacing.pageGutter,
              AppSpacing.sm,
            ),
            leading: const AppIconBadge(icon: Icons.tune_rounded),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Tooltip(
                  message: '重新载入当前配置',
                  child: IconButton(
                    onPressed: _reloadFromModel,
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.refresh_rounded, size: 18),
                  ),
                ),
                const SizedBox(width: AppSpacing.xs),
                AppPill(
                  overrideCount == 0 ? '尚未手工修改' : '$overrideCount 处高级覆盖',
                  tone: overrideCount == 0 ? AppTone.neutral : AppTone.success,
                  icon: overrideCount == 0
                      ? Icons.edit_note_rounded
                      : Icons.verified_user_outlined,
                ),
              ],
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
      bottomNavigationBar: GuideStepFooter(
        onBack: () => context.go('/guide/theme'),
        backLabel: '上一步',
        onNext: () {
          // 先提交尚未落盘的输入，再进入生成页。
          _document?.flush();
          context.go('/guide/generate');
        },
        nextLabel: '下一步：生成引导',
        extraSummary: [
          AppPill(
            overrideCount == 0 ? '无高级覆盖' : '$overrideCount 处高级覆盖',
            tone: overrideCount == 0 ? AppTone.neutral : AppTone.success,
            icon: Icons.edit_note_rounded,
          ),
        ],
      ),
    );
  }
}
