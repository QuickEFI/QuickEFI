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
      body: Column(
        children: [
          AppPageHeader(
            title: '设置向导',
            subtitle: '按平台与驱动逐步确认后生成 EFI；需要逐项微调时使用左侧「高级配置」，'
                '那里的修改不会被这里的简化流程覆盖。',
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.pageGutter,
              AppSpacing.xl,
              AppSpacing.pageGutter,
              AppSpacing.sm,
            ),
          ),
          Expanded(
            child: ManualPage(
              key: ValueKey('manual-$_manualRevision'),
              configModel: _manualConfig,
              guideSession: context.read<GuideSession>(),
              showAdvancedEditor: false,
              onNextStep: () => context.go('/guide/ssdt'),
            ),
          ),
        ],
      ),
    );
  }
}
