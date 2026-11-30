//  update_check.dart
//  Created by JeoJay127
//
import 'package:flutter/material.dart';
import 'package:oktoast/oktoast.dart';
import 'package:quickefi/pages/shared/widgets/app_ui.dart';
import 'package:quickefi/pages/shared/widgets/link_button_row.dart';
import 'package:quickefi/pages/shared/widgets/markdown_viewer.dart';
import 'package:quickefi/utils/app_design.dart';
import 'package:quickefi/utils/app_info.dart';
import 'package:quickefi/utils/log/log.dart';
import 'package:quickefi/utils/update/repo_config.dart';
import 'package:quickefi/utils/update/repo_context.dart';
import 'package:quickefi/utils/update/repo_sevice.dart';

class UpdateDialog extends StatelessWidget {
  const UpdateDialog._(this._ctx);
  final RepoContext _ctx;

  static Future<void> checkLatestRelease(
    BuildContext context, {
    bool silent = true,
    RepoConfig? config,
  }) async {
    final currentVersion = await AppInfo.version;
    await RepoService.instance.checkLatestRelease(
      currentVersion: currentVersion,
      config: config ?? RepoConfig.defaultConfig,
      silent: silent,
      onUpdateFound: (ctx, info) {
        if (!context.mounted) return;
        Log.info(info);
        _show(context, ctx);
      },
      onInfo: (info) {
        Log.info(info);
        if (!silent) showToast(info);
      },
      onError: (error) {
        Log.error(error);
        if (!silent) showToast(error);
      },
    );
  }

  static void _show(BuildContext context, RepoContext ctx) {
    showDialog(
      context: context,
      barrierDismissible: false,
      barrierColor: Colors.black26,
      builder: (_) => UpdateDialog._(ctx),
    );
  }

  @override
  Widget build(BuildContext context) {
    final release = _ctx.release;
    final asset = release.assetForCurrentPlatform();
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);

    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520, maxHeight: 520),
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.xl),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const AppIconBadge(
                    icon: Icons.system_update_alt_rounded,
                    size: 38,
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('发现新版本', style: theme.textTheme.titleMedium),
                        const SizedBox(height: 2),
                        Text(
                          '${_ctx.repoConfig.repo} · ${release.tag}',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(
                '发布时间：${release.publishedAt}',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              Expanded(
                child: Container(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(AppRadius.sm),
                    border: Border.all(color: palette.hairline),
                  ),
                  child: MarkdownViewer(
                    data: release.body,
                    fontSize: 12,
                    codeFontSize: 11,
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                spacing: AppSpacing.sm,
                children: [
                  Flexible(
                    child: LinkButtonRow(
                      spacing: 8,
                      items: [
                        LinkButtonItem(
                          url: _ctx.repoConfig.releasesUrl,
                          buttonText: '访问 GitHub',
                        ),
                        if (asset != null)
                          LinkButtonItem(
                            url: asset.downloadUrl,
                            buttonText: '立即下载',
                          ),
                      ],
                    ),
                  ),
                  OutlinedButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('关闭'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
