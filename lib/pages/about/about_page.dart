import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:quickefi/pages/shared/widgets/app_ui.dart';
import 'package:quickefi/pages/update_check.dart';
import 'package:quickefi/utils/app_design.dart';
import 'package:quickefi/utils/app_info.dart';
import 'package:quickefi/utils/image_util.dart';
import 'package:url_launcher/url_launcher.dart';

const String _copyrightNotice = '''
版权所有（C）2024 JeoJay（上游 RapidEFI）

QuickEFI 是 RapidEFI 的 fork，按 GNU Affero 通用公共许可证第 3 版（AGPL-3.0）发布。

你可以自由使用、修改和再分发本程序，但必须：
1. 保留原始版权与许可声明；
2. 以 AGPL-3.0 分发修改后的源代码；
3. 不额外增加限制性条款。

上游项目：https://github.com/JeoJay127/RapidEFI-Tool
免责声明：本程序按“原样”提供，不提供任何明示或暗示的担保。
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
                                    'QuickEFI',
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
                                  label: const Text('上游 RapidEFI'),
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
                                    'https://github.com/QuickEFI/QuickEFI/blob/main/docs/成功案例.md',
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
                                  _panelTitle(theme, '帮助支持'),
                                  const SizedBox(height: AppSpacing.sm),
                                  Text(
                                    '遇到问题可以先看「常见问题」；仍未解决时进 QQ 群交流，'
                                    '提问请附上硬件信息（可直接在硬件信息页点「复制」）。',
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color:
                                          theme.colorScheme.onSurfaceVariant,
                                      height: 1.6,
                                    ),
                                  ),
                                  const SizedBox(height: AppSpacing.md),
                                  Wrap(
                                    spacing: AppSpacing.sm,
                                    runSpacing: AppSpacing.sm,
                                    children: [
                                      _contactChip(
                                        context,
                                        Icons.groups_rounded,
                                        'QQ 群 773762093（一群）',
                                      ),
                                      _contactChip(
                                        context,
                                        Icons.groups_rounded,
                                        'QQ 群 747320154（二群）',
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: AppSpacing.md),
                      _panel(
                        theme,
                        palette,
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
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
                                  _panelTitle(theme, '许可证'),
                                  const SizedBox(height: 2),
                                  Text(
                                    'GNU Affero 通用公共许可证第 3 版（AGPL-3.0）',
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color:
                                          theme.colorScheme.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            OutlinedButton.icon(
                              onPressed: () => _showLicense(context),
                              icon: const Icon(
                                Icons.article_outlined,
                                size: 16,
                              ),
                              label: const Text('查看许可证'),
                            ),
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

  /// 弹出完整 AGPL-3.0 许可证正文（来自 assets/licenses/AGPL-3.0.txt）。
  Future<void> _showLicense(BuildContext context) async {
    var text = '';
    try {
      text = await rootBundle.loadString('assets/licenses/AGPL-3.0.txt');
    } catch (_) {
      text = '许可证文件缺失，请查看仓库根目录的 LICENSE 文件。';
    }
    if (!context.mounted) return;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) {
        final theme = Theme.of(dialogContext);
        return AlertDialog(
          title: const Text('GNU AGPL-3.0 许可证'),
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
              child: const Text('关闭'),
            ),
          ],
        );
      },
    );
  }
}
