import 'package:flutter/material.dart';
import 'package:quickefi/pages/shared/widgets/app_card.dart';
import 'package:quickefi/pages/shared/widgets/app_frame.dart';
import 'package:quickefi/pages/shared/widgets/app_ui.dart';
import 'package:quickefi/utils/app_design.dart';
import 'package:quickefi/utils/reims/reims_go_service.dart';
import 'package:url_launcher/url_launcher.dart';

/// 第三个 Tab：Reims-Go 项目介绍。
class ReimsGoAboutTab extends StatelessWidget {
  const ReimsGoAboutTab({super.key});

  static const _features = <(IconData, String, String)>[
    (
      Icons.memory_rounded,
      'GPU 加速',
      'macOS 的 Metal 图形经 Vulkan 交给 Windows 独立显卡执行。',
    ),
    (
      Icons.download_for_offline_rounded,
      '装机不用敲命令',
      '安装包直接从 Apple 下载，在恢复模式里点一下就能开始安装。',
    ),
    (
      Icons.sync_alt_rounded,
      '与 Windows 互通',
      '剪贴板、共享文件夹、拖拽传文件和中文输入法都能直接用，也支持 SSH。',
    ),
    (
      Icons.terminal_rounded,
      '命令行管理',
      'QuickEFI 通过 reims-go 命令行创建和启停镜像，不需要打开图形窗口。',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    return AppPageContent(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _HeaderCard(),
          const SizedBox(height: AppSpacing.lg),
          const AppSectionLabel('功能'),
          LayoutBuilder(
            builder: (context, constraints) {
              const gap = AppSpacing.md;
              final columns = constraints.maxWidth >= 900 ? 2 : 1;
              final width = columns == 1
                  ? constraints.maxWidth
                  : (constraints.maxWidth - gap) / columns;
              return Wrap(
                spacing: gap,
                runSpacing: gap,
                children: [
                  for (final feature in _features)
                    SizedBox(
                      width: width,
                      child: AppCard(
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            AppIconBadge(icon: feature.$1, size: 34),
                            const SizedBox(width: AppSpacing.md),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    feature.$2,
                                    style: Theme.of(context)
                                        .textTheme
                                        .labelLarge
                                        ?.copyWith(
                                          fontWeight: FontWeight.w600,
                                        ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    feature.$3,
                                    style: Theme.of(context)
                                        .textTheme
                                        .bodySmall
                                        ?.copyWith(
                                          color: Theme.of(context)
                                              .colorScheme
                                              .onSurfaceVariant,
                                          height: 1.6,
                                        ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
          const AppSectionLabel('系统要求'),
          AppCard(
            child: Column(
              children: const [
                _RequirementRow(
                  icon: Icons.computer_rounded,
                  label: '操作系统',
                  value: '64 位 Windows 10 / 11，BIOS 中开启 CPU 虚拟化',
                ),
                _RequirementRow(
                  icon: Icons.speed_rounded,
                  label: '显卡',
                  value: '支持 Vulkan 的独立显卡，目前推荐 NVIDIA RTX',
                ),
                _RequirementRow(
                  icon: Icons.memory_rounded,
                  label: '内存',
                  value: '建议 16 GB 以上',
                ),
                _RequirementRow(
                  icon: Icons.storage_rounded,
                  label: '磁盘',
                  value: '建议 150 GB 以上非系统盘可用空间',
                ),
                _RequirementRow(
                  icon: Icons.security_rounded,
                  label: '虚拟化',
                  value: '需要启用 WHPX / Windows 虚拟机监控程序平台',
                ),
              ],
            ),
          ),
          const AppSectionLabel('许可与说明'),
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: AppSpacing.sm,
                  runSpacing: AppSpacing.xs,
                  children: const [
                    AppPill('Apache-2.0', tone: AppTone.neutral),
                    AppPill('Windows x64', tone: AppTone.neutral),
                    AppPill('社区项目', tone: AppTone.neutral),
                  ],
                ),
                const SizedBox(height: AppSpacing.md),
                Text(
                  'Reims-Go 是社区为 reims-vgpu 开发的 Windows 桌面客户端，'
                  '与 Apple Inc. 及上游项目均无隶属关系。macOS 的软件许可只允许在'
                  ' Apple 硬件上运行 macOS 虚拟机，请勿用于学习与研究之外的用途。',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                        height: 1.7,
                      ),
                ),
                const SizedBox(height: AppSpacing.sm),
                Text(
                  'QuickEFI 只提供安装与管理入口：客户端和运行时均从官方 GitHub '
                  '发布页下载，QuickEFI 不分发任何 Apple 文件，也不收集使用数据。',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                        height: 1.7,
                      ),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          Center(
            child: Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.xs,
              alignment: WrapAlignment.center,
              children: [
                TextButton.icon(
                  onPressed: () => _openUrl(
                      '${ReimsGoService.projectUrl}/blob/main/LICENSE'),
                  icon: const Icon(Icons.description_outlined, size: 15),
                  label: const Text('查看许可证'),
                ),
                TextButton.icon(
                  onPressed: () => _openUrl(
                      '${ReimsGoService.projectUrl}/blob/main/NOTICE.md'),
                  icon: const Icon(Icons.gavel_rounded, size: 15),
                  label: const Text('第三方组件声明'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  static Future<void> _openUrl(String url) async {
    await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
  }
}

class _HeaderCard extends StatelessWidget {
  const _HeaderCard();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);

    return AppCard(
      padding: const EdgeInsets.all(AppSpacing.xl),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final compact = constraints.maxWidth < 720;
          final logo = ClipRRect(
            borderRadius: BorderRadius.circular(AppRadius.md),
            child: Image.asset(
              'assets/reims/logo.png',
              width: 88,
              height: 88,
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => AppIconBadge(
                icon: Icons.desktop_windows_rounded,
                size: 88,
              ),
            ),
          );
          final info = Column(
            crossAxisAlignment:
                compact ? CrossAxisAlignment.center : CrossAxisAlignment.start,
            children: [
              Text(
                'Reims-Go',
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                '为 Windows 打造的 macOS 虚拟机 · 图形加速、开箱即用',
                textAlign: compact ? TextAlign.center : TextAlign.start,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              Wrap(
                spacing: AppSpacing.xs,
                runSpacing: AppSpacing.xs,
                alignment: compact ? WrapAlignment.center : WrapAlignment.start,
                children: const [
                  AppPill('GPU 加速', tone: AppTone.accent),
                  AppPill('WHPX', tone: AppTone.neutral),
                  AppPill('QEMU', tone: AppTone.neutral),
                  AppPill('reims-vgpu', tone: AppTone.neutral),
                ],
              ),
              const SizedBox(height: AppSpacing.md),
              Wrap(
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.xs,
                alignment: compact ? WrapAlignment.center : WrapAlignment.start,
                children: [
                  FilledButton.icon(
                    onPressed: () => ReimsGoAboutTab._openUrl(
                      ReimsGoService.projectUrl,
                    ),
                    icon: const Icon(Icons.open_in_new_rounded, size: 16),
                    label: const Text('打开项目地址'),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => ReimsGoAboutTab._openUrl(
                      ReimsGoService.releasesUrl,
                    ),
                    icon: const Icon(Icons.download_rounded, size: 16),
                    label: const Text('发布页'),
                  ),
                  TextButton.icon(
                    onPressed: () => ReimsGoAboutTab._openUrl(
                      '${ReimsGoService.projectUrl}/blob/main/CHANGELOG.md',
                    ),
                    icon: const Icon(Icons.history_rounded, size: 16),
                    label: const Text('更新日志'),
                  ),
                  TextButton.icon(
                    onPressed: () => ReimsGoAboutTab._openUrl(
                      '${ReimsGoService.projectUrl}/issues',
                    ),
                    icon: const Icon(Icons.bug_report_outlined, size: 16),
                    label: const Text('问题反馈'),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.sm),
              SelectableText(
                ReimsGoService.projectUrl,
                style: monoStyle(context).copyWith(
                  color: palette.accentStrong,
                ),
              ),
            ],
          );

          if (compact) {
            return Column(
              children: [
                logo,
                const SizedBox(height: AppSpacing.md),
                info,
              ],
            );
          }
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              logo,
              const SizedBox(width: AppSpacing.lg),
              Expanded(child: info),
            ],
          );
        },
      ),
    );
  }
}

class _RequirementRow extends StatelessWidget {
  const _RequirementRow({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = theme.colorScheme.onSurfaceVariant;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 17, color: color),
          const SizedBox(width: AppSpacing.sm),
          SizedBox(
            width: 76,
            child: Text(
              label,
              style: theme.textTheme.labelMedium?.copyWith(color: color),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: theme.textTheme.labelMedium?.copyWith(
                color: theme.colorScheme.onSurface,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
