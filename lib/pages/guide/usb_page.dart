import 'dart:io';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:oktoast/oktoast.dart';
import 'package:provider/provider.dart';
import 'package:quickefi/pages/guide/widgets/guide_step_footer.dart';
import 'package:quickefi/pages/manual/widgets/connectivity/usb_widget.dart';
import 'package:quickefi/pages/manual/widgets/usb/usb_mapping_dialog.dart';
import 'package:quickefi/pages/shared/widgets/app_ui.dart';
import 'package:quickefi/utils/app_design.dart';
import 'package:quickefi/utils/config/presets/sections/config_kernel.dart';
import 'package:quickefi/utils/config/services/config_apply_inbox.dart';
import 'package:quickefi/utils/config/services/config_model_editor.dart';
import 'package:quickefi/utils/config/services/config_service.dart';
import 'package:quickefi/utils/file_util.dart';
import 'package:quickefi/utils/theme.dart';
import 'package:quickefi/utils/usb/usb_mapping_service.dart';

/// 定制 XHCI：列表直接内嵌，勾选端口后生成 UTBMap.kext 并写入当前配置。
class UsbPage extends StatefulWidget {
  const UsbPage({super.key});

  @override
  State<UsbPage> createState() => _UsbPageState();
}

class _UsbPageState extends State<UsbPage> {
  late String? _utbMapPath = ConfigService().utbMapPath;

  @override
  Widget build(BuildContext context) {
    // 强制模式开关会影响「下一步」是否跳过显示接口页。
    context.watch<AppTheme>();
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);
    final canScan = UsbMappingService.canScan;
    final displayInterfacesAvailable = displayInterfacesPageAvailable();

    return Scaffold(
      backgroundColor: Colors.transparent,
      bottomNavigationBar: GuideStepFooter(
        onBack: () => context.go('/guide/ssdt'),
        backLabel: '上一步',
        onNext: () => context.go(
          displayInterfacesAvailable ? '/guide/edid' : '/guide/theme',
        ),
        nextLabel: displayInterfacesAvailable ? '下一步：显示接口' : '下一步：主题管理',
        extraSummary: [
          AppPill(
            (_utbMapPath ?? '').trim().isEmpty ? 'USB 未定制' : '已应用 UTBMap',
            tone: (_utbMapPath ?? '').trim().isEmpty
                ? AppTone.neutral
                : AppTone.success,
            icon: Icons.usb_rounded,
          ),
        ],
      ),
      body: Column(
        children: [
          AppPageHeader(
            title: '定制XHCI',
            leading: const AppIconBadge(icon: Icons.usb_rounded),
            trailing: AppPill(
              canScan ? '支持本机扫描' : '需手动添加端口',
              tone: canScan ? AppTone.success : AppTone.warning,
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.pageGutter,
              0,
              AppSpacing.pageGutter,
              AppSpacing.sm,
            ),
            child: Row(
              children: [
                OutlinedButton.icon(
                  onPressed: _pickExisting,
                  icon: const Icon(Icons.folder_open_rounded, size: 17),
                  label: const Text('选择已有 UTBMap'),
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Text(
                    '只扫描当前接有设备的端口；空端口可插入设备识别或手动添加。',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (_utbMapPath != null && _utbMapPath!.trim().isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.pageGutter,
                0,
                AppSpacing.pageGutter,
                AppSpacing.sm,
              ),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.sm + 2,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: palette.surfaceMuted.withValues(alpha: 0.45),
                  borderRadius: BorderRadius.circular(AppRadius.sm),
                  border: Border.all(color: palette.hairline),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.check_circle_outline_rounded,
                      size: 15,
                      color: palette.success,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Tooltip(
                        message: _utbMapPath!,
                        child: Text(
                          _utbMapPath!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: monoStyle(context, fontSize: 11).copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ),
                    TextButton(
                      onPressed: _clear,
                      child: const Text('移除'),
                    ),
                  ],
                ),
              ),
            ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.pageGutter,
                0,
                AppSpacing.pageGutter,
                AppSpacing.sm,
              ),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1000),
                  child: Container(
                    decoration: BoxDecoration(
                      color: theme.colorScheme.surface,
                      borderRadius: BorderRadius.circular(AppRadius.lg),
                      border: Border.all(color: palette.hairline),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: UsbMappingDialog(
                      embedded: true,
                      title: '端口列表',
                      initialDirectory: _initialDirectory(),
                      onApplied: _apply,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  String _initialDirectory() {
    final path = _utbMapPath?.trim() ?? '';
    if (path.isEmpty) return '';
    final parent = File(path).parent.path;
    return parent == path ? '' : parent;
  }

  Future<void> _pickExisting() async {
    final path = await FileUtils.openFileExplorer(_initialDirectory());
    if (!mounted || path.isEmpty) return;
    if (!path.endsWith('UTBMap.kext')) {
      showToast('请选择 UTBMap.kext');
      return;
    }
    _apply(path);
  }

  void _apply(String path) {
    final service = ConfigService();
    service.utbMapPath = path;
    final editor = ConfigModelEditor(service);
    editor.replaceKexts(
      USBWidget.choices,
      [ConfigKernel.USBToolBox],
    );
    editor.addKexts([ConfigKernel.UTBMap]);
    ConfigApplyInbox.push(service.configModel);

    setState(() => _utbMapPath = path);
    showToast('已应用 UTBMap，并启用 USBToolBox 驱动');
  }

  void _clear() {
    final service = ConfigService();
    service.utbMapPath = null;
    final editor = ConfigModelEditor(service);
    editor.removeKexts([ConfigKernel.UTBMap]);
    ConfigApplyInbox.push(service.configModel);
    setState(() => _utbMapPath = null);
    showToast('已移除 UTBMap');
  }
}
