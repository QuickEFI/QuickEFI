import 'dart:io';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:oktoast/oktoast.dart';
import 'package:provider/provider.dart';
import 'package:quickefi/pages/guide/widgets/guide_step_footer.dart';
import 'package:quickefi/pages/manual/widgets/connectivity/usb_widget.dart';
import 'package:quickefi/pages/manual/widgets/usb/usb_mapping_dialog.dart';
import 'package:quickefi/pages/shared/widgets/app_card.dart';
import 'package:quickefi/pages/shared/widgets/app_frame.dart';
import 'package:quickefi/pages/shared/widgets/app_tabs.dart';
import 'package:quickefi/pages/shared/widgets/app_ui.dart';
import 'package:quickefi/utils/app_design.dart';
import 'package:quickefi/utils/config/presets/sections/config_kernel.dart';
import 'package:quickefi/utils/config/services/config_apply_inbox.dart';
import 'package:quickefi/utils/config/services/config_model_editor.dart';
import 'package:quickefi/utils/config/services/config_service.dart';
import 'package:quickefi/utils/file_util.dart';
import 'package:quickefi/utils/theme.dart';
import 'package:quickefi/utils/usb/usb_mapping_service.dart';

/// 定制 XHCI：先选择端口并生成 UTBMap，再在结果页确认自动选中的 KEXT。
class UsbPage extends StatefulWidget {
  const UsbPage({super.key, this.autoScan = true});

  /// 进入页面时自动扫描本机端口；测试或预览时可关闭。
  final bool autoScan;

  @override
  State<UsbPage> createState() => _UsbPageState();
}

class _UsbPageState extends State<UsbPage> with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 2, vsync: this);
  late String? _utbMapPath = ConfigService().utbMapPath;

  bool get _hasUtbMap => (_utbMapPath ?? '').trim().isNotEmpty;

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // 强制模式开关会影响「下一步」是否跳过显示接口页。
    context.watch<AppTheme>();
    final canScan = UsbMappingService.canScan;
    final displayInterfacesAvailable = displayInterfacesPageAvailable();

    return AppPageShell(
      title: '定制XHCI',
      icon: Icons.usb_rounded,
      trailing: AppPill(
        canScan ? '支持本机扫描' : '需手动添加端口',
        tone: canScan ? AppTone.success : AppTone.warning,
      ),
      bottomBar: GuideStepFooter(
        onBack: () => context.go('/guide/ssdt'),
        backLabel: '上一步',
        onNext: _goNext,
        nextLabel: displayInterfacesAvailable ? '下一步：显示接口' : '下一步：主题管理',
        extraSummary: [
          AppPill(
            _hasUtbMap ? '已应用 UTBMap' : 'USB 未定制',
            tone: _hasUtbMap ? AppTone.success : AppTone.neutral,
            icon: Icons.usb_rounded,
          ),
        ],
      ),
      tabs: AppTabs(
        variant: AppTabVariant.underline,
        controller: _tabs,
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.pageGutter,
        ),
        tabs: [
          const Tab(text: '选择端口'),
          Tab(text: _hasUtbMap ? '生成的 KEXT（1）' : '生成的 KEXT'),
        ],
      ),
      body: TabBarView(
        controller: _tabs,
        children: [
          _buildPortsTab(context),
          _buildResultTab(context, displayInterfacesAvailable),
        ],
      ),
    );
  }

  Widget _buildPortsTab(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.pageGutter,
            AppSpacing.md,
            AppSpacing.pageGutter,
            AppSpacing.sm,
          ),
          child: Center(
            child: ConstrainedBox(
              constraints:
                  const BoxConstraints(maxWidth: AppLayout.pageMaxWidth),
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
                  if (_hasUtbMap) ...[
                    const SizedBox(width: AppSpacing.sm),
                    const AppPill(
                      '已有 UTBMap',
                      tone: AppTone.success,
                      icon: Icons.check_circle_outline_rounded,
                    ),
                  ],
                ],
              ),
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
                constraints:
                    const BoxConstraints(maxWidth: AppLayout.pageMaxWidth),
                child: AppCard(
                  padding: EdgeInsets.zero,
                  child: UsbMappingDialog(
                    embedded: true,
                    autoScan: widget.autoScan,
                    title: '选择 USB 端口',
                    initialDirectory: _initialDirectory(),
                    onApplied: _apply,
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildResultTab(
    BuildContext context,
    bool displayInterfacesAvailable,
  ) {
    final theme = Theme.of(context);
    final nextLabel = displayInterfacesAvailable ? '下一步：显示接口' : '下一步：主题管理';

    if (!_hasUtbMap) {
      return ListView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.pageGutter,
          AppSpacing.md,
          AppSpacing.pageGutter,
          AppSpacing.xxl,
        ),
        children: [
          Center(
            child: ConstrainedBox(
              constraints:
                  const BoxConstraints(maxWidth: AppLayout.pageMaxWidth),
              child: AppEmptyState(
                icon: Icons.usb_rounded,
                title: '还没有生成 UTBMap.kext',
                message: '先在「选择端口」中扫描并勾选端口，生成后会自动切换到本页。',
                actions: [
                  FilledButton.icon(
                    onPressed: () => _tabs.animateTo(0),
                    icon: const Icon(Icons.usb_rounded, size: 18),
                    label: const Text('去选择端口'),
                  ),
                ],
              ),
            ),
          ),
        ],
      );
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.pageGutter,
        AppSpacing.md,
        AppSpacing.pageGutter,
        AppSpacing.xxl,
      ),
      children: [
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: AppLayout.pageMaxWidth),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const AppInfoBanner(
                  title: 'UTBMap.kext 已生成并自动选中',
                  message: '生成的映射文件已加入 EFI，并自动启用 USBToolBox 驱动。'
                      '确认无误后点击下一步继续。',
                  tone: AppTone.success,
                  icon: Icons.check_circle_outline_rounded,
                ),
                const SizedBox(height: AppSpacing.md),
                AppSectionLabel('已选中的 KEXT'),
                AppCard(
                  padding: EdgeInsets.zero,
                  child: Column(
                    children: [
                      _KextResultRow(
                        name: 'UTBMap.kext',
                        description: _utbMapPath!,
                        mono: true,
                        onOpen: () => FileUtils.revealInFileExplorer(
                          File(_utbMapPath!).parent.path,
                        ),
                        onRemove: _clear,
                      ),
                      Divider(
                        height: 1,
                        thickness: 1,
                        color: AppPalette.of(context)
                            .hairline
                            .withValues(alpha: 0.55),
                      ),
                      const _KextResultRow(
                        name: 'USBToolBox.kext',
                        description: 'UTBMap 依赖的 USB 注入驱动',
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                Row(
                  children: [
                    OutlinedButton.icon(
                      onPressed: () => _tabs.animateTo(0),
                      icon: const Icon(Icons.edit_rounded, size: 17),
                      label: const Text('重新选择端口'),
                    ),
                    const Spacer(),
                    FilledButton.icon(
                      onPressed: _goNext,
                      icon: const Icon(Icons.arrow_forward_rounded, size: 18),
                      label: Text(nextLabel),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.sm),
                Text(
                  '也可以在底部直接点击「$nextLabel」继续。',
                  textAlign: TextAlign.end,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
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
    if (_tabs.index != 1) {
      _tabs.animateTo(1);
    }
    showToast('已应用 UTBMap，并自动选中 USBToolBox 与 UTBMap');
  }

  void _clear() {
    final service = ConfigService();
    service.utbMapPath = null;
    final editor = ConfigModelEditor(service);
    editor.removeKexts([ConfigKernel.UTBMap]);
    ConfigApplyInbox.push(service.configModel);
    setState(() => _utbMapPath = null);
    if (_tabs.index != 0) {
      _tabs.animateTo(0);
    }
    showToast('已移除 UTBMap');
  }

  void _goNext() {
    context.go(
      displayInterfacesPageAvailable() ? '/guide/edid' : '/guide/theme',
    );
  }
}

class _KextResultRow extends StatelessWidget {
  const _KextResultRow({
    required this.name,
    required this.description,
    this.mono = false,
    this.onOpen,
    this.onRemove,
  });

  final String name;
  final String description;
  final bool mono;
  final VoidCallback? onOpen;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final subtitleStyle = mono
        ? monoStyle(context).copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          )
        : theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          );
    return ListTile(
      dense: true,
      leading: Icon(
        Icons.check_box_rounded,
        size: 20,
        color: AppPalette.of(context).success,
      ),
      title: Text(name),
      subtitle: Text(
        description,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: subtitleStyle,
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (onOpen != null)
            IconButton(
              tooltip: '打开文件位置',
              onPressed: onOpen,
              icon: const Icon(Icons.folder_open_rounded, size: 18),
            ),
          if (onRemove != null)
            IconButton(
              tooltip: '移除 UTBMap',
              onPressed: onRemove,
              icon: const Icon(Icons.delete_outline_rounded, size: 18),
            ),
          const AppPill(
            '已选中',
            tone: AppTone.success,
            icon: Icons.check_rounded,
          ),
        ],
      ),
    );
  }
}
