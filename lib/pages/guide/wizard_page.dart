import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:oktoast/oktoast.dart';
import 'package:provider/provider.dart';
import 'package:quickefi/application/guide/guide_session.dart';
import 'package:quickefi/pages/manual/manual_page.dart';
import 'package:quickefi/pages/shared/widgets/app_ui.dart';
import 'package:quickefi/utils/app_design.dart';
import 'package:quickefi/utils/config/config_model.dart';
import 'package:quickefi/utils/config/services/config_apply_inbox.dart';

import 'package:quickefi/pages/update_check.dart';

class WizardPage extends StatefulWidget {
  const WizardPage({super.key});

  @override
  State<WizardPage> createState() => _WizardPageState();
}

class _WizardPageState extends State<WizardPage> {
  ConfigModel? _manualConfig;
  int _manualRevision = 0;

  @override
  void initState() {
    super.initState();
    ConfigApplyInbox.pending.addListener(_onPendingConfig);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      UpdateDialog.checkLatestRelease(context);
    });
  }

  @override
  void dispose() {
    ConfigApplyInbox.pending.removeListener(_onPendingConfig);
    super.dispose();
  }

  void _onPendingConfig() {
    final model = ConfigApplyInbox.take();
    if (model == null || !mounted) return;
    setState(() {
      _manualConfig = model;
      _manualRevision++;
    });
    showToast('已应用推荐配置，可继续手动调整');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: ManualPage(
        key: ValueKey('manual-$_manualRevision'),
        configModel: _manualConfig,
        guideSession: context.read<GuideSession>(),
        showAdvancedEditor: false,
        onNextStep: () => context.go('/guide/ssdt'),
        onPreviousStep: () => context.go('/hardware'),
        nextStepLabel: '下一步：定制 SSDT',
        headerBuilder: _buildHeader,
      ),
    );
  }

  /// 页面头：与其它页面一致带图标，不再放说明文字，
  /// 「读取本机配置」与标题同一行。
  Widget _buildHeader(BuildContext context, ManualHeaderActions actions) {
    return WizardPageHeader(
      resetting: actions.resetting,
      onReset: actions.onReset,
    );
  }
}

/// 设置向导的页面头。
///
/// 独立成组件便于测试：标题行带图标、不放说明文字，
/// 「读取本机配置」与标题同一行。
class WizardPageHeader extends StatelessWidget {
  const WizardPageHeader({
    super.key,
    required this.resetting,
    required this.onReset,
  });

  final bool resetting;
  final VoidCallback? onReset;

  @override
  Widget build(BuildContext context) {
    return AppPageHeader(
      title: '设置向导',
      leading: const AppIconBadge(icon: Icons.edit_rounded),
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.pageGutter,
        AppSpacing.xl,
        AppSpacing.pageGutter,
        AppSpacing.sm,
      ),
      trailing: OutlinedButton.icon(
        onPressed: onReset,
        icon: resetting
            ? const SizedBox(
                width: 14,
                height: 14,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : const Icon(Icons.auto_fix_high_rounded, size: 16),
        label: Text(resetting ? '读取中…' : '读取本机配置'),
      ),
    );
  }
}
