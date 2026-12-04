import 'package:flutter/material.dart';
import 'package:quickefi/pages/shared/widgets/app_ui.dart';
import 'package:quickefi/pages/shared/widgets/guide_step_bar.dart';
import 'package:quickefi/utils/config/config_model.dart';
import 'package:quickefi/utils/config/services/config_service.dart';
import 'package:quickefi/utils/config/services/config_session.dart';

/// 生成引导流程的底部栏：当前配置摘要 + 上一步 / 下一步。
///
/// 中间步骤只留「上一步 / 下一步」；最后一步传 [onPrimary] 改为「确认生成」。
class GuideStepFooter extends StatelessWidget {
  const GuideStepFooter({
    super.key,
    required this.onBack,
    required this.backLabel,
    this.onNext,
    this.nextLabel = '下一步',
    this.nextEnabled = true,
    this.onPrimary,
    this.primaryLabel = '确认生成',
    this.primaryBusy = false,
    this.primaryEnabled = true,
    this.extraSummary = const <Widget>[],
    this.hint,
  });

  final VoidCallback onBack;
  final String backLabel;
  final VoidCallback? onNext;
  final String nextLabel;
  final bool nextEnabled;
  final VoidCallback? onPrimary;
  final String primaryLabel;
  final bool primaryBusy;
  final bool primaryEnabled;
  final List<Widget> extraSummary;
  final String? hint;

  @override
  Widget build(BuildContext context) {
    final service = ConfigService();
    final model = service.configModelFor(ConfigModelMode.manual);
    final macOSVersion = model.macOSVersion.trim();
    final smbios = model.platformInfo.generic?.systemProductName ?? '';
    final platform = service.platformInfoFor(model);

    return GuideStepBar(
      summary: [
        if (macOSVersion.isNotEmpty)
          AppPill(
            macOSVersion,
            tone: AppTone.accent,
            icon: Icons.laptop_mac_rounded,
          ),
        if (smbios.isNotEmpty)
          AppPill(
            'SMBIOS $smbios',
            tone: AppTone.neutral,
            icon: Icons.memory_rounded,
          ),
        if (platform.isNotEmpty)
          AppPill(
            platform,
            tone: AppTone.neutral,
            icon: Icons.developer_board_rounded,
          ),
        ...extraSummary,
      ],
      hint: hint,
      onBack: onBack,
      backLabel: backLabel,
      onNext: onNext,
      nextLabel: nextLabel,
      nextEnabled: nextEnabled,
      onPrimary: onPrimary,
      primaryLabel: primaryLabel,
      primaryBusy: primaryBusy,
      primaryEnabled: primaryEnabled,
    );
  }
}
