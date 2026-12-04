import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:oktoast/oktoast.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';
import 'package:quickefi/application/guide/guide_session.dart';
import 'package:quickefi/pages/guide/widgets/guide_step_footer.dart';
import 'package:quickefi/pages/manual/widgets/connectivity/usb_widget.dart';
import 'package:quickefi/pages/manual/widgets/usb/usb_mapping_dialog.dart';
import 'package:quickefi/pages/shared/widgets/app_card.dart';
import 'package:quickefi/pages/shared/widgets/app_frame.dart';
import 'package:quickefi/pages/shared/widgets/app_tabs.dart';
import 'package:quickefi/pages/shared/widgets/app_ui.dart';
import 'package:quickefi/utils/app_paths.dart';
import 'package:quickefi/utils/app_design.dart';
import 'package:quickefi/utils/config/presets/sections/config_kernel.dart';
import 'package:quickefi/utils/config/services/config_apply_inbox.dart';
import 'package:quickefi/utils/config/services/config_model_editor.dart';
import 'package:quickefi/utils/config/services/config_service.dart';
import 'package:quickefi/utils/file_util.dart';
import 'package:quickefi/utils/theme.dart';
import 'package:quickefi/utils/usb/usb_mapping_service.dart';
import 'package:quickefi/utils/usb/usb_mapping_store.dart';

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

  ConfigService get _service => ConfigService();

  String? get _utbMapPath => _service.utbMapPath;

  bool get _hasUtbMap => (_utbMapPath ?? '').trim().isNotEmpty;

  /// UTBMap 已加入内核（结果页勾选）才允许进入下一步。
  bool get _utbMapSelected =>
      _hasUtbMap &&
      _service.selectedKexts().any(
            (kext) => kext.bundlePath == ConfigKernel.UTBMap.bundlePath,
          );

  bool get _usbDriverReady =>
      _hasUtbMap ||
      _service.selectedKexts().any(
            (kext) => kext.bundlePath == ConfigKernel.USBToolBox.bundlePath,
          );

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance
        .addPostFrameCallback((_) => _restoreAppliedUtbMap());
  }

  /// 重启后恢复上次应用的 UTBMap（路径与内核勾选状态）。
  void _restoreAppliedUtbMap() {
    if (!mounted) return;
    final service = _service;
    final path = service.utbMapPath?.trim() ?? '';
    if (path.isEmpty || !Directory(path).existsSync()) return;
    if (!UsbMappingStore.loadSelected()) return;
    if (_utbMapSelected && _usbDriverReady) return;

    final editor = ConfigModelEditor(service);
    editor.replaceKexts(
      USBWidget.choices,
      [ConfigKernel.USBToolBox],
    );
    editor.addKexts([ConfigKernel.UTBMap]);
    ConfigApplyInbox.push(service.configModel);
    context.read<GuideSession>().onModelChanged();
    setState(() {});
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // 强制模式开关会影响「下一步」是否跳过显示接口页。
    context.watch<AppTheme>();
    context.watch<GuideSession>();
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
        nextEnabled: _utbMapSelected,
        nextLabel: displayInterfacesAvailable ? '下一步：显示接口' : '下一步：主题管理',
        hint: _utbMapSelected ? null : '需先勾选 UTBMap.kext 才能继续',
        extraSummary: [
          AppPill(
            _utbMapSelected ? '已应用 UTBMap' : 'USB 未定制',
            tone: _utbMapSelected ? AppTone.success : AppTone.neutral,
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
                  child: _usbDriverReady
                      ? UsbMappingDialog(
                          embedded: true,
                          autoScan: widget.autoScan,
                          title: '选择 USB 端口',
                          defaultOutputDirectory:
                              p.join(AppPaths.rootSync(), 'UTBMap'),
                          initialDirectory: _initialDirectory(),
                          onApplied: _apply,
                        )
                      : AppEmptyState(
                          icon: Icons.usb_off_rounded,
                          title: '尚未选择 USBToolBox',
                          message: '定制 XHCI 需要使用 USBToolBox 驱动。'
                              '点击下方按钮即可直接切换，无需跳转到设置向导；'
                              '也可以选择一个已有的 UTBMap.kext。',
                          actions: [
                            FilledButton.icon(
                              onPressed: _switchToToolBox,
                              icon: const Icon(
                                Icons.swap_horiz_rounded,
                                size: 18,
                              ),
                              label: const Text('切换 USB Tool Box'),
                            ),
                          ],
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
                AppInfoBanner(
                  title: _utbMapSelected
                      ? 'UTBMap.kext 已生成并自动选中'
                      : 'UTBMap.kext 未选中',
                  message: _utbMapSelected
                      ? '生成的映射文件已加入 EFI，并自动启用 USBToolBox 驱动。'
                          '确认无误后点击下一步继续。'
                      : '勾选 UTBMap.kext 后才会写入 EFI，下一步按钮也会恢复可用。',
                  tone: _utbMapSelected ? AppTone.success : AppTone.warning,
                  icon: _utbMapSelected
                      ? Icons.check_circle_outline_rounded
                      : Icons.warning_amber_rounded,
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
                        selected: _utbMapSelected,
                        onSelectedChanged: _setUtbMapSelected,
                        onOpen: () => FileUtils.revealInFileExplorer(
                          File(_utbMapPath!).parent.path,
                        ),
                        onSaveAs: _saveUtbMapAs,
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
                      onPressed: _utbMapSelected ? _goNext : null,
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
    final service = _service;
    // 导入的外部 UTBMap 也复制到应用数据区，重启后仍能恢复。
    final storedPath = UsbMappingStore.persistKext(path);
    service.utbMapPath = storedPath;
    final editor = ConfigModelEditor(service);
    editor.replaceKexts(
      USBWidget.choices,
      [ConfigKernel.USBToolBox],
    );
    editor.addKexts([ConfigKernel.UTBMap]);
    UsbMappingStore.saveApplied(storedPath);
    _publishChanges(service);

    if (_tabs.index != 1) {
      _tabs.animateTo(1);
    }
    showToast('已应用 UTBMap，并自动选中 USBToolBox 与 UTBMap');
  }

  void _clear() {
    final service = _service;
    service.utbMapPath = null;
    UsbMappingStore.clear();
    final editor = ConfigModelEditor(service);
    editor.removeKexts([ConfigKernel.UTBMap]);
    _publishChanges(service);
    if (_tabs.index != 0) {
      _tabs.animateTo(0);
    }
    showToast('已移除 UTBMap');
  }

  void _setUtbMapSelected(bool selected) {
    if (!_hasUtbMap) return;
    final service = _service;
    final editor = ConfigModelEditor(service);
    if (selected) {
      service.utbMapPath = _utbMapPath;
      editor.replaceKexts(
        USBWidget.choices,
        [ConfigKernel.USBToolBox],
      );
      editor.addKexts([ConfigKernel.UTBMap]);
    } else {
      // 只取消勾选，保留已生成的文件，方便再次选中。
      editor.removeKexts([ConfigKernel.UTBMap]);
    }
    UsbMappingStore.saveSelected(selected);
    _publishChanges(service);
    showToast(selected ? '已选中 UTBMap.kext' : '已取消 UTBMap.kext');
  }

  /// 就地切换为 USBToolBox，不跳转到设置向导。
  void _switchToToolBox() {
    final service = _service;
    final editor = ConfigModelEditor(service);
    editor.replaceKexts(
      USBWidget.choices,
      [ConfigKernel.USBToolBox],
    );
    _publishChanges(service);
    showToast('已切换为 USBToolBox，可开始定制 USB');
  }

  /// 同步给向导与其它生成步骤，避免切回页面后仍显示旧状态。
  void _publishChanges(ConfigService service) {
    ConfigApplyInbox.push(service.configModel);
    context.read<GuideSession>().onModelChanged();
    if (mounted) setState(() {});
  }

  Future<void> _saveUtbMapAs() async {
    final path = _utbMapPath?.trim() ?? '';
    if (path.isEmpty) return;
    final directory = await FilePicker.platform.getDirectoryPath(
      dialogTitle: '选择 UTBMap.kext 保存目录',
    );
    if (directory == null || directory.isEmpty || !mounted) return;
    try {
      final source = Directory(path);
      final target = Directory(p.join(directory, 'UTBMap.kext'));
      if (await target.exists()) {
        await target.delete(recursive: true);
      }
      await FileUtils.copyDirectory(source, target);
      if (mounted) {
        showToast('已另存为 ${target.path}');
        FileUtils.revealInFileExplorer(target.path);
      }
    } catch (error) {
      if (mounted) showToast('另存为失败：$error');
    }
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
    this.selected = true,
    this.onSelectedChanged,
    this.onOpen,
    this.onSaveAs,
    this.onRemove,
  });

  final String name;
  final String description;
  final bool mono;
  final bool selected;
  final ValueChanged<bool>? onSelectedChanged;
  final VoidCallback? onOpen;
  final VoidCallback? onSaveAs;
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
      leading: onSelectedChanged != null
          ? Checkbox(
              value: selected,
              onChanged: (value) => onSelectedChanged!(value ?? false),
            )
          : Icon(
              selected
                  ? Icons.check_box_rounded
                  : Icons.check_box_outline_blank,
              size: 20,
              color: selected
                  ? AppPalette.of(context).success
                  : theme.colorScheme.onSurfaceVariant,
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
          if (onSaveAs != null)
            IconButton(
              tooltip: '另存为',
              onPressed: onSaveAs,
              icon: const Icon(Icons.save_alt_rounded, size: 18),
            ),
          if (onRemove != null)
            IconButton(
              tooltip: '移除 UTBMap',
              onPressed: onRemove,
              icon: const Icon(Icons.delete_outline_rounded, size: 18),
            ),
          AppPill(
            selected ? '已选中' : '未选中',
            tone: selected ? AppTone.success : AppTone.neutral,
            icon: selected ? Icons.check_rounded : Icons.remove_rounded,
          ),
        ],
      ),
    );
  }
}
