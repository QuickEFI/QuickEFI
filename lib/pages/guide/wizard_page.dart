import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:oktoast/oktoast.dart';
import 'package:provider/provider.dart';
import 'package:rapidefi/application/guide/guide_session.dart';
import 'package:rapidefi/pages/manual/manual_page.dart';
import 'package:rapidefi/pages/shared/widgets/app_ui.dart';
import 'package:rapidefi/utils/app_design.dart';
import 'package:rapidefi/utils/config/config_model.dart';
import 'package:rapidefi/utils/config/services/config_apply_inbox.dart';

import 'package:rapidefi/pages/update_check.dart';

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
            subtitle: '按平台与驱动逐步确认后生成 EFI；需要自动匹配时从左侧「硬件信息」生成配置。',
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
              onNextStep: () => context.go('/guide/ssdt'),
            ),
          ),
        ],
      ),
    );
  }
}
