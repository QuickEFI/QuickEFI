import 'package:flutter/material.dart';
import 'package:oktoast/oktoast.dart';
import 'package:quickefi/pages/manual/widgets/usb/usb_mapping_dialog.dart';
import 'package:quickefi/pages/shared/widgets/app_card.dart';
import 'package:quickefi/pages/shared/widgets/app_ui.dart';
import 'package:quickefi/pages/shared/widgets/setting_controls.dart';
import 'package:quickefi/utils/app_design.dart';
import 'package:quickefi/utils/config/models/kernel/kernel_kext.dart';
import 'package:quickefi/utils/config/models/uefi/uefi_quirks.dart';
import 'package:quickefi/utils/config/presets/sections/config_kernel.dart';
import 'package:quickefi/utils/device_util.dart';
import 'package:quickefi/utils/file_util.dart';
import 'package:quickefi/utils/usb/usb_mapping_store.dart';

class USBWidget extends StatefulWidget {
  final ValueChanged onChanged;
  final ValueChanged<bool>? onUEFIQuirksChanged;
  final ValueChanged? onUTBMapPathChanged;
  final KernelKext? usbDriverType;
  final UefiQuirks? uefiQuirks;
  final String? utbMapPath;
  final bool openUsb4Selected;
  final ValueChanged<bool>? onOpenUsb4Changed;
  static final choices = [ConfigKernel.USBInjectAll, ConfigKernel.USBToolBox];

  const USBWidget({
    super.key,
    required this.onChanged,
    this.onUEFIQuirksChanged,
    this.onUTBMapPathChanged,
    this.usbDriverType,
    this.uefiQuirks,
    this.utbMapPath,
    this.openUsb4Selected = false,
    this.onOpenUsb4Changed,
  });

  @override
  State createState() => _USBWidgetState();
}

class _USBWidgetState extends State<USBWidget> {
  late KernelKext? usbDriverType = widget.usbDriverType;
  late UefiQuirks uefiQuirks = widget.uefiQuirks ?? UefiQuirks();
  late String? utbMapPath = widget.utbMapPath;
  late bool openUsb4Selected = widget.openUsb4Selected;

  @override
  void didUpdateWidget(covariant USBWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.openUsb4Selected != widget.openUsb4Selected) {
      openUsb4Selected = widget.openUsb4Selected;
    }
  }

  Future<void> _pickUtbMap() async {
    final initialDirectory = _defaultUtbOutput();
    final selected = Device.isMacOS
        ? await FileUtils.openFile(initialDirectory)
        : Device.isWindows
            ? await FileUtils.openFileExplorer(initialDirectory)
            : await FileUtils.openFile(
                initialDirectory,
                allowedExtensions: const ['kext'],
              );
    if (!mounted || selected.isEmpty) return;
    if (!selected.endsWith('UTBMap.kext')) {
      showToast('请选择 UTBMap.kext');
      return;
    }
    _applyUtbMap(selected);
  }

  void _applyUtbMap(String path) {
    // 统一存到应用数据区，重启后仍能恢复。
    final storedPath = UsbMappingStore.persistKext(path);
    setState(() {
      utbMapPath = storedPath;
      usbDriverType = ConfigKernel.USBToolBox;
    });
    widget.onUTBMapPathChanged?.call(storedPath);
    widget.onChanged.call(ConfigKernel.USBToolBox);
    UsbMappingStore.saveApplied(storedPath);
  }

  Future<void> _openUsbMapping() async {
    final path = await UsbMappingDialog.show(
      context,
      initialDirectory: _defaultUtbOutput(),
    );
    if (!mounted || path == null || path.isEmpty) return;
    _applyUtbMap(path);
  }

  String _defaultUtbOutput() {
    final path = utbMapPath?.trim() ?? '';
    if (path.isEmpty) return '';
    final index = path.lastIndexOf(RegExp(r'[/\\]'));
    return index > 0 ? path.substring(0, index) : '';
  }

  @override
  Widget build(BuildContext context) {
    // 先选注入方式，再决定要不要用 UTBMap。
    final isToolBox =
        usbDriverType?.bundlePath == ConfigKernel.USBToolBox.bundlePath;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppDropdownRow<KernelKext>(
          title: 'USB 注入方式',
          description: 'USBToolBox 配合 UTBMap 使用；旧平台可用 USBInjectAll',
          info: 'USBInjectAll：传统端口注入，适合旧平台。\n'
              'USBToolBox：配合 UTBMap.kext 使用，推荐在下方“USB 定制”中扫描生成。',
          hint: '不添加',
          value: usbDriverType,
          items: USBWidget.choices,
          labelBuilder: (kext) =>
              kext.bundlePath == ConfigKernel.USBToolBox.bundlePath
                  ? 'USBToolBox（推荐，配合 UTBMap）'
                  : 'USBInjectAll（传统注入）',
          onChanged: (kext) {
            setState(() => usbDriverType = kext);
            widget.onChanged.call(kext);
          },
        ),
        if (isToolBox) ...[
          const SizedBox(height: AppSpacing.md),
          _buildUsbMappingPanel(context),
        ],
        _buildOpenUsb4Row(context),
        _buildReleaseOwnershipRow(context),
      ],
    );
  }

  Widget _buildOpenUsb4Row(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.sm),
      child: AppSwitchRow(
        title: 'OpenUSB4（雷电 4 / USB4）',
        description: 'Intel 11 代至酷睿 Ultra 2/3 代集成雷电 4 / USB4 控制器的原生 SW CM 驱动；'
            '仅 macOS 15.5 及以上，可与系统原生 IOThunderboltFamily 共存。',
        info: ConfigKernel.OpenUSB4.note.join('\n'),
        value: openUsb4Selected,
        onChanged: (value) {
          setState(() => openUsb4Selected = value);
          widget.onOpenUsb4Changed?.call(value);
        },
      ),
    );
  }

  Widget _buildUsbMappingPanel(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);
    final hasPath = utbMapPath != null && utbMapPath!.trim().isNotEmpty;

    return AppSubPanel(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: palette.soft(palette.accent),
                  borderRadius: BorderRadius.circular(AppRadius.sm),
                ),
                child: Icon(
                  Icons.usb_rounded,
                  size: 17,
                  color: palette.accentStrong,
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'USB 定制',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      '按 USBToolBox 的 UTBMap 格式扫描端口并生成驱动',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const InfoDot(
                message: '仅能扫描当前接有设备的端口；USB3 端口在 macOS 下通常需要 HS 与 SS 两个伴随端口，'
                    '缺失的端口可在定制窗口中手动添加。生成后会写入 UTBMap.kext 并自动选择 USBToolBox 驱动。',
                size: 14,
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm + 2),
          Row(
            children: [
              FilledButton.icon(
                onPressed: _openUsbMapping,
                icon: const Icon(Icons.usb_rounded, size: 17),
                label: const Text('打开 USB 定制'),
              ),
              const SizedBox(width: AppSpacing.sm),
              OutlinedButton.icon(
                onPressed: _pickUtbMap,
                icon: const Icon(Icons.folder_open_rounded, size: 17),
                label: const Text('选择已有 UTBMap'),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(child: _buildUtbMapStatus(context, hasPath)),
            ],
          ),
        ],
      ),
    );
  }

  /// 与按钮同一行的 UTBMap 状态：已选择时显示路径，否则显示提示。
  Widget _buildUtbMapStatus(BuildContext context, bool hasPath) {
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);
    final path = utbMapPath?.trim() ?? '';

    return Container(
      height: 40,
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm + 2),
      alignment: Alignment.centerLeft,
      decoration: BoxDecoration(
        color: palette.surfaceMuted.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(AppRadius.sm),
        border: Border.all(color: palette.hairline),
      ),
      child: Row(
        children: [
          Icon(
            hasPath ? Icons.check_circle_outline_rounded : Icons.usb_rounded,
            size: 15,
            color:
                hasPath ? palette.success : theme.colorScheme.onSurfaceVariant,
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Tooltip(
              message: hasPath ? path : '选择 USBToolBox 生成的 UTBMap.kext',
              child: Text(
                hasPath ? path : '尚未生成或选择 UTBMap.kext',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style:
                    (hasPath ? monoStyle(context) : theme.textTheme.labelSmall)
                        ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildReleaseOwnershipRow(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm, top: AppSpacing.sm),
      child: AppSwitchRow(
        title: 'ReleaseUsbOwnership',
        description: '部分 OEM 主板（如部分 H110/B150/B250、联想 Q270）需要释放 USB 控制器所有权，'
            '否则可能在启动 macOS 时卡住或键鼠失效；非必要不建议开启。',
        value: uefiQuirks.releaseUsbOwnership,
        onChanged: (value) {
          setState(() => uefiQuirks.releaseUsbOwnership = value);
          widget.onUEFIQuirksChanged?.call(value);
        },
      ),
    );
  }
}
