import 'package:flutter/material.dart';
import 'package:rapidefi/pages/shared/widgets/app_ui.dart';
import 'package:rapidefi/pages/update_check.dart';
import 'package:rapidefi/utils/app_design.dart';
import 'package:rapidefi/utils/app_info.dart';
import 'package:rapidefi/utils/image_util.dart';
import 'package:url_launcher/url_launcher.dart';

const String _copyrightNotice = '''
版权所有（C）2024 JeoJay

使用许可

允许个人或组织在以下条件下使用：

1. 非商业用途：本软件完全免费且开源，仅限非商业用途，禁止售卖。
2. 注明出处：转载、引用或第三方使用必须注明本软件由 JeoJay 开发。
3. 不得修改版权声明：转载或使用本软件内容时，不得删除原始版权信息。

免责声明：本软件按“原样”提供，不提供任何明示或暗示的担保。版权所有人不对使用本软件产生的任何直接或间接损害承担责任。
''';

class AboutPage extends StatefulWidget {
  const AboutPage({super.key});

  @override
  State<AboutPage> createState() => _AboutPageState();
}

class _AboutPageState extends State<AboutPage> {
  bool _checkingUpdate = false;

  Future<void> _open(String url) {
    return launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
  }

  Future<void> _checkUpdate() async {
    setState(() => _checkingUpdate = true);
    try {
      await UpdateDialog.checkLatestRelease(context, silent: false);
    } finally {
      if (mounted) setState(() => _checkingUpdate = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Column(
        children: [
          const AppPageHeader(
            title: '关于项目',
            subtitle: 'RapidEFI 是免费、开源、离线的 OpenCore EFI 配置工具。',
            leading: AppIconBadge(icon: Icons.info_outline_rounded),
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.pageGutter,
                AppSpacing.sm,
                AppSpacing.pageGutter,
                AppSpacing.xxl,
              ),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 880),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _panel(
                        theme,
                        palette,
                        child: Row(
                          children: [
                            const LoadAssetsImage(
                              'Icon-App-60x60',
                              format: ImageFormat.png,
                              width: 52,
                              height: 52,
                            ),
                            const SizedBox(width: AppSpacing.md),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'RapidEFI',
                                    style: theme.textTheme.titleLarge?.copyWith(
                                      fontSize: 20,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  FutureBuilder<String>(
                                    future: AppInfo.version,
                                    builder: (context, snapshot) {
                                      return Text(
                                        '版本 ${snapshot.data ?? '--'}',
                                        style: theme.textTheme.labelSmall
                                            ?.copyWith(
                                          color:
                                              theme.colorScheme.onSurfaceVariant,
                                        ),
                                      );
                                    },
                                  ),
                                  const SizedBox(height: AppSpacing.sm),
                                  const Wrap(
                                    spacing: 5,
                                    runSpacing: 5,
                                    children: [
                                      AppPill('开源', tone: AppTone.accent),
                                      AppPill('免费', tone: AppTone.success),
                                      AppPill('离线运行', tone: AppTone.neutral),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: AppSpacing.md),
                            OutlinedButton.icon(
                              onPressed: _checkingUpdate ? null : _checkUpdate,
                              icon: _checkingUpdate
                                  ? const SizedBox(
                                      width: 14,
                                      height: 14,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    )
                                  : const Icon(
                                      Icons.system_update_alt_rounded,
                                      size: 16,
                                    ),
                              label: Text(
                                _checkingUpdate ? '检测中…' : '检测更新',
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: AppSpacing.md),
                      _panel(
                        theme,
                        palette,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _panelTitle(theme, '项目链接'),
                            const SizedBox(height: AppSpacing.sm + 2),
                            Wrap(
                              spacing: AppSpacing.sm,
                              runSpacing: AppSpacing.sm,
                              children: [
                                OutlinedButton.icon(
                                  onPressed: () => _open(
                                    'https://github.com/JeoJay127/RapidEFI-Tool',
                                  ),
                                  icon: const Icon(Icons.code_rounded, size: 17),
                                  label: const Text('GitHub'),
                                ),
                                OutlinedButton.icon(
                                  onPressed: () => _open(
                                    'https://www.bilibili.com/video/BV1Li421h7FZ',
                                  ),
                                  icon: const Icon(
                                    Icons.play_circle_outline_rounded,
                                    size: 17,
                                  ),
                                  label: const Text('B 站'),
                                ),
                                OutlinedButton.icon(
                                  onPressed: () => _open(
                                    'https://github.com/JeoJay127/RapidEFI-Tool/blob/main/docs/成功案例.md',
                                  ),
                                  icon: const Icon(
                                    Icons.verified_outlined,
                                    size: 17,
                                  ),
                                  label: const Text('成功案例'),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: AppSpacing.md),
                      _panel(
                        theme,
                        palette,
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      _panelTitle(theme, '支持项目'),
                                      const SizedBox(width: 4),
                                      const InfoDot(
                                        message: '整理规则、适配新硬件、测试与修复都需要持续的业余时间。'
                                            '金额不重要，认可本身就能让项目继续。',
                                        size: 13,
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: AppSpacing.sm),
                                  Text(
                                    '如果 RapidEFI 帮到了你，可以请开发者喝杯奶茶。',
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color:
                                          theme.colorScheme.onSurfaceVariant,
                                    ),
                                  ),
                                  const SizedBox(height: AppSpacing.md),
                                  Wrap(
                                    spacing: AppSpacing.sm,
                                    runSpacing: AppSpacing.sm,
                                    children: [
                                      _contactChip(
                                        context,
                                        Icons.chat_bubble_outline_rounded,
                                        'QQ 766264141',
                                      ),
                                      _contactChip(
                                        context,
                                        Icons.wechat_rounded,
                                        '微信 JeoJay127',
                                      ),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 8,
                                          vertical: 5,
                                        ),
                                        decoration: BoxDecoration(
                                          borderRadius: BorderRadius.circular(
                                            AppRadius.pill,
                                          ),
                                          border: Border.all(
                                            color: palette.hairline,
                                          ),
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Icon(
                                              Icons.warning_amber_rounded,
                                              size: 13,
                                              color: palette.warning,
                                            ),
                                            const SizedBox(width: 4),
                                            Text(
                                              '仅以上两种收款方式',
                                              style: theme.textTheme.labelSmall
                                                  ?.copyWith(
                                                color: theme.colorScheme
                                                    .onSurfaceVariant,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: AppSpacing.xl),
                            Row(
                              children: [
                                _qr(context, 'donate_alipay', '支付宝'),
                                const SizedBox(width: AppSpacing.md),
                                _qr(context, 'donate_wechat', '微信'),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: AppSpacing.md),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            '© 2024 JeoJay · 非商业使用',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(width: 4),
                          const InfoDot(
                            message: _copyrightNotice,
                            size: 12,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _panel(
    ThemeData theme,
    AppPalette palette, {
    required Widget child,
  }) {
    return Container(
      padding: const EdgeInsets.all(AppSpacing.lg + 2),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: palette.hairline),
      ),
      child: child,
    );
  }

  Widget _panelTitle(ThemeData theme, String text) {
    return Text(
      text,
      style: theme.textTheme.titleSmall?.copyWith(
        fontSize: 14,
        fontWeight: FontWeight.w600,
      ),
    );
  }

  Widget _contactChip(BuildContext context, IconData icon, String text) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(AppRadius.pill),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: theme.colorScheme.onSurfaceVariant),
          const SizedBox(width: 5),
          Text(
            text,
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }

  Widget _qr(BuildContext context, String asset, String label) {
    final theme = Theme.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(AppRadius.sm),
            border: Border.all(color: AppPalette.of(context).hairline),
          ),
          child: LoadAssetsImage(
            asset,
            format: ImageFormat.png,
            width: 118,
            height: 156,
          ),
        ),
        const SizedBox(height: 5),
        Text(
          label,
          style: theme.textTheme.labelSmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}
