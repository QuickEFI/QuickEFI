import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:oktoast/oktoast.dart';
import 'package:quickefi/pages/shared/widgets/app_card.dart';
import 'package:quickefi/pages/shared/widgets/app_frame.dart';
import 'package:quickefi/pages/shared/widgets/app_ui.dart';
import 'package:quickefi/pages/update_check.dart';
import 'package:quickefi/utils/app_design.dart';
import 'package:quickefi/utils/app_info.dart';
import 'package:quickefi/utils/i18n.dart';
import 'package:quickefi/utils/image_util.dart';
import 'package:url_launcher/url_launcher.dart';

String get _copyrightNotice => L10n.s('''
版权所有（C）2024 JeoJay（上游 RapidEFI）

QuickEFI 是 RapidEFI 的 fork，按 GNU Affero 通用公共许可证第 3 版（AGPL-3.0）发布。

你可以自由使用、修改和再分发本程序，但必须：
1. 保留原始版权与许可声明；
2. 以 AGPL-3.0 分发修改后的源代码；
3. 不额外增加限制性条款。

上游项目：https://github.com/JeoJay127/RapidEFI-Tool
免责声明：本程序按“原样”提供，不提供任何明示或暗示的担保。
''');

class AboutPage extends StatefulWidget {
  const AboutPage({super.key});

  @override
  State<AboutPage> createState() => _AboutPageState();
}

class _AboutPageState extends State<AboutPage> {
  bool _checkingUpdate = false;
  bool _licenseExpanded = false;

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

    return AppPageShell(
      title: L10n.s('关于项目'),
      icon: Icons.info_outline_rounded,
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.pageGutter,
          AppSpacing.sm,
          AppSpacing.pageGutter,
          AppSpacing.xxl,
        ),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: AppLayout.pageMaxWidth),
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
                              'QuickEFI',
                              style: theme.textTheme.titleLarge?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 2),
                            FutureBuilder<String>(
                              future: AppInfo.version,
                              builder: (context, snapshot) {
                                return Text(
                                  L10n.sp(
                                    '版本 {version}',
                                    {'version': snapshot.data ?? '--'},
                                  ),
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                );
                              },
                            ),
                            const SizedBox(height: AppSpacing.sm),
                            Wrap(
                              spacing: 5,
                              runSpacing: 5,
                              children: [
                                AppPill(
                                  L10n.s('开源'),
                                  tone: AppTone.accent,
                                ),
                                AppPill(
                                  L10n.s('免费'),
                                  tone: AppTone.success,
                                ),
                                AppPill(
                                  L10n.s('离线运行'),
                                  tone: AppTone.neutral,
                                ),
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
                          _checkingUpdate ? L10n.s('检测中…') : L10n.s('检测更新'),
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
                      _panelTitle(theme, L10n.s('项目与帮助')),
                      const SizedBox(height: AppSpacing.sm + 2),
                      Text(
                        L10n.s(
                          '遇到问题可以先看「常见问题」；仍未解决时进 QQ 群交流，'
                          '提问请附上硬件信息（可直接在硬件信息页点「复制」）。',
                        ),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                          height: 1.6,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.md),
                      Wrap(
                        spacing: AppSpacing.sm,
                        runSpacing: AppSpacing.sm,
                        children: [
                          FilledButton.icon(
                            onPressed: () => context.go('/docs'),
                            icon: const Icon(
                              Icons.menu_book_rounded,
                              size: 17,
                            ),
                            label: Text(L10n.s('使用文档')),
                          ),
                          OutlinedButton.icon(
                            onPressed: () => _open(
                              'https://efires.opkg.cn/downloads',
                            ),
                            icon: const Icon(
                              Icons.inventory_2_outlined,
                              size: 17,
                            ),
                            label: Text(L10n.s('资源站')),
                          ),
                          OutlinedButton.icon(
                            onPressed: () => _open(
                              'https://github.com/QuickEFI/QuickEFI',
                            ),
                            icon: const Icon(Icons.code_rounded, size: 17),
                            label: const Text('GitHub'),
                          ),
                          OutlinedButton.icon(
                            onPressed: () => _open(
                              'https://github.com/JeoJay127/RapidEFI-Tool',
                            ),
                            icon: const Icon(
                              Icons.history_edu_rounded,
                              size: 17,
                            ),
                            label: Text(L10n.s('上游 RapidEFI')),
                          ),
                          OutlinedButton.icon(
                            onPressed: () => _open(
                              'https://www.bilibili.com/video/BV1Li421h7FZ',
                            ),
                            icon: const Icon(
                              Icons.play_circle_outline_rounded,
                              size: 17,
                            ),
                            label: Text(L10n.s('B 站')),
                          ),
                          OutlinedButton.icon(
                            onPressed: () => _open(
                              'https://github.com/QuickEFI/QuickEFI/blob/main/docs/成功案例.md',
                            ),
                            icon: const Icon(
                              Icons.verified_outlined,
                              size: 17,
                            ),
                            label: Text(L10n.s('成功案例')),
                          ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.md),
                      Wrap(
                        spacing: AppSpacing.sm,
                        runSpacing: AppSpacing.sm,
                        children: [
                          _contactChip(
                            context,
                            Icons.groups_rounded,
                            L10n.sp('QQ 群 {id}（一群）', {'id': '773762093'}),
                            copyText: '773762093',
                          ),
                          _contactChip(
                            context,
                            Icons.groups_rounded,
                            L10n.sp('QQ 群 {id}（二群）', {'id': '747320154'}),
                            copyText: '747320154',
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
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _panelTitle(theme, L10n.s('参考项目与致谢')),
                      const SizedBox(height: AppSpacing.sm),
                      Text(
                        L10n.s(
                          'QuickEFI 的实现离不开以下项目与文档，'
                          '感谢所有维护者与社区贡献者：',
                        ),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                          height: 1.6,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      Wrap(
                        spacing: AppSpacing.sm,
                        runSpacing: AppSpacing.sm,
                        children: [
                          for (final item in const [
                            (
                              'OpenCore',
                              'https://github.com/acidanthera/OpenCorePkg'
                            ),
                            ('Lilu', 'https://github.com/acidanthera/Lilu'),
                            (
                              'WhateverGreen',
                              'https://github.com/acidanthera/WhateverGreen'
                            ),
                            (
                              'AppleALC',
                              'https://github.com/acidanthera/AppleALC'
                            ),
                            (
                              'VirtualSMC',
                              'https://github.com/acidanthera/VirtualSMC'
                            ),
                            (
                              'OCAT',
                              'https://github.com/ic005k/OCAuxiliaryTools'
                            ),
                            ('国光黑苹果教程', 'https://apple.sqlsec.com/'),
                          ])
                            OutlinedButton(
                              onPressed: () => _open(item.$2),
                              child: Text(L10n.s(item.$1)),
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
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Icon(
                            Icons.gavel_rounded,
                            size: 18,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                          const SizedBox(width: AppSpacing.sm),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                _panelTitle(theme, L10n.s('许可证')),
                                const SizedBox(height: 2),
                                Text(
                                  'GNU Affero 通用公共许可证第 3 版（AGPL-3.0）',
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          TextButton.icon(
                            onPressed: () => setState(
                              () => _licenseExpanded = !_licenseExpanded,
                            ),
                            icon: Icon(
                              _licenseExpanded
                                  ? Icons.expand_less_rounded
                                  : Icons.expand_more_rounded,
                              size: 16,
                            ),
                            label: Text(
                              _licenseExpanded ? L10n.s('收起') : L10n.s('展开'),
                            ),
                          ),
                          OutlinedButton.icon(
                            onPressed: () => _showLicense(context),
                            icon: const Icon(
                              Icons.article_outlined,
                              size: 16,
                            ),
                            label: Text(L10n.s('查看完整许可证')),
                          ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      Text(
                        L10n.s(
                          'QuickEFI 是 RapidEFI 的 fork，按 AGPL-3.0 发布。'
                          '你可以自由使用、修改和再分发，但修改后的源代码必须以 '
                          'AGPL-3.0 公开，并保留原始版权与许可声明。'
                          '本程序按“原样”提供，不提供任何明示或暗示的担保。',
                        ),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                          height: 1.6,
                        ),
                      ),
                      if (_licenseExpanded) ...[
                        const SizedBox(height: AppSpacing.sm),
                        Text(
                          _copyrightNotice,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                            height: 1.6,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      '© 2024 JeoJay · AGPL-3.0',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(width: 4),
                    InfoDot(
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
    );
  }

  Widget _panel(
    ThemeData theme,
    AppPalette palette, {
    required Widget child,
  }) {
    return AppCard(child: child);
  }

  Widget _panelTitle(ThemeData theme, String text) {
    return Text(
      text,
      style: theme.textTheme.titleSmall?.copyWith(
        fontWeight: FontWeight.w600,
      ),
    );
  }

  Widget _contactChip(
    BuildContext context,
    IconData icon,
    String text, {
    String? copyText,
  }) {
    final theme = Theme.of(context);
    return InkWell(
      borderRadius: BorderRadius.circular(AppRadius.pill),
      onTap: copyText == null
          ? null
          : () async {
              await Clipboard.setData(ClipboardData(text: copyText));
              if (context.mounted) {
                showToast(
                  L10n.sp('已复制 QQ 群号 {id}', {'id': copyText}),
                );
              }
            },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color:
              theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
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
            if (copyText != null) ...[
              const SizedBox(width: 4),
              Icon(
                Icons.copy_rounded,
                size: 12,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ],
          ],
        ),
      ),
    );
  }

  /// 弹出完整 AGPL-3.0 许可证正文（来自 assets/licenses/AGPL-3.0.txt）。
  Future<void> _showLicense(BuildContext context) async {
    var text = '';
    try {
      text = await rootBundle.loadString('assets/licenses/AGPL-3.0.txt');
    } catch (_) {
      text = L10n.s('许可证文件缺失，请查看仓库根目录的 LICENSE 文件。');
    }
    if (!context.mounted) return;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) {
        final theme = Theme.of(dialogContext);
        return AlertDialog(
          title: Text(L10n.s('GNU AGPL-3.0 许可证')),
          content: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720, maxHeight: 520),
            child: Scrollbar(
              thumbVisibility: true,
              child: SingleChildScrollView(
                child: SelectableText(
                  text,
                  style: theme.textTheme.bodySmall?.copyWith(
                    height: 1.6,
                    fontFamily: 'MapleMono-SC-NF',
                  ),
                ),
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: Text(L10n.s('关闭')),
            ),
          ],
        );
      },
    );
  }
}
