import 'package:flutter/material.dart';
import 'package:quickefi/pages/manual/widgets/usb/usb_mapping_dialog.dart';
import 'package:quickefi/pages/shared/widgets/app_ui.dart';
import 'package:quickefi/pages/shared/widgets/kext_select_dropdown.dart';
import 'package:quickefi/utils/app_design.dart';
import 'package:quickefi/utils/config/models/kernel/kernel_kext.dart';
import 'package:quickefi/utils/config/models/uefi/uefi_quirks.dart';
import 'package:quickefi/utils/config/presets/sections/config_kernel.dart';
import 'package:quickefi/utils/device_util.dart';
import 'package:quickefi/widgets/choose_file.dart';

class USBWidget extends StatefulWidget {
  final ValueChanged onChanged;
  final ValueChanged<bool>? onUEFIQuirksChanged;
  final ValueChanged? onUTBMapPathChanged;
  final KernelKext? usbDriverType;
  final UefiQuirks? uefiQuirks;
  final String? utbMapPath;
  static final choices = [ConfigKernel.USBInjectAll, ConfigKernel.USBToolBox];

  const USBWidget({
    super.key,
    required this.onChanged,
    this.onUEFIQuirksChanged,
    this.onUTBMapPathChanged,
    this.usbDriverType,
    this.uefiQuirks,
    this.utbMapPath,
  });

  @override
  State createState() => _USBWidgetState();
}

class _USBWidgetState extends State<USBWidget> {
  late KernelKext? usbDriverType = widget.usbDriverType;
  late UefiQuirks uefiQuirks = widget.uefiQuirks ?? UefiQuirks();
  late String? utbMapPath = widget.utbMapPath;

  Widget _buildUtbMapPicker() {
    return ChooseFileWidget(
      buttonText: '选择已有 UTBMap',
      onValid: (filePath) async => filePath.endsWith('UTBMap.kext'),
      onChanged: (filePath) {
        setState(() {
          utbMapPath = filePath;
          usbDriverType = ConfigKernel.USBToolBox;
        });
        widget.onUTBMapPathChanged?.call(filePath);
        widget.onChanged.call(ConfigKernel.USBToolBox);
      },
      directoryPath: '',
      hintText: utbMapPath ?? '选择 USBToolBox 生成的 UTBMap.kext',
      allowedExtensions: Device.isMacOS ? null : const ['kext'],
      openFile: Device.isMacOS ? true : !Device.isWindows,
    );
  }

  Future<void> _openUsbMapping() async {
    final path = await UsbMappingDialog.show(
      context,
      initialDirectory: _defaultUtbOutput(),
    );
    if (!mounted || path == null || path.isEmpty) return;

    setState(() {
      utbMapPath = path;
      usbDriverType = ConfigKernel.USBToolBox;
    });
    widget.onUTBMapPathChanged?.call(path);
    widget.onChanged.call(ConfigKernel.USBToolBox);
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
        KextSelectDropdown(
          label: 'USB 注入方式',
          options: USBWidget.choices,
          selected: usbDriverType,
          allowNone: true,
          info: 'USBInjectAll：传统端口注入，适合旧平台。\n'
              'USBToolBox：配合 UTBMap.kext 使用，推荐在下方“USB 定制”中扫描生成。',
          labelBuilder: (kext) =>
              kext.bundlePath == ConfigKernel.USBToolBox.bundlePath
                  ? 'USBToolBox（推荐，配合 UTBMap）'
                  : kext.bundlePath == ConfigKernel.USBInjectAll.bundlePath
                      ? 'USBInjectAll（传统注入）'
                      : kext.bundlePath,
          onChanged: (kext) {
            setState(() => usbDriverType = kext);
            widget.onChanged.call(kext);
          },
        ),
        if (isToolBox) ...[
          const SizedBox(height: AppSpacing.md),
          _buildUsbMappingPanel(context),
        ],
        _buildReleaseOwnershipRow(context),
      ],
    );
  }

  Widget _buildUsbMappingPanel(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);
    final hasPath = utbMapPath != null && utbMapPath!.trim().isNotEmpty;

    return Container(
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: palette.hairline),
      ),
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
                        fontSize: 14,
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
          if (hasPath)
            Container(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.sm + 2,
                vertical: 7,
              ),
              decoration: BoxDecoration(
                color: palette.surfaceMuted.withValues(alpha: 0.5),
                borderRadius: BorderRadius.circular(AppRadius.sm),
                border: Border.all(color: palette.hairline),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.check_circle_outline_rounded,
                    size: 14,
                    color: palette.success,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Tooltip(
                      message: utbMapPath!,
                      child: Text(
                        utbMapPath!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: monoStyle(context, fontSize: 10.5).copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            )
          else
            Text(
              '尚未生成或选择 UTBMap.kext',
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          const SizedBox(height: AppSpacing.sm + 2),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              FilledButton.icon(
                onPressed: _openUsbMapping,
                icon: const Icon(Icons.usb_rounded, size: 17),
                label: const Text('打开 USB 定制'),
              ),
              _buildUtbMapPicker(),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildReleaseOwnershipRow(BuildContext context) {
    final theme = Theme.of(context);
    final owner = uefiQuirks.releaseUsbOwnership;

    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: Row(
        children: [
          Expanded(
            child: Row(
              children: [
                Flexible(
                  child: Text(
                    'ReleaseUsbOwnership',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontSize: 12,
                    ),
                  ),
                ),
                const SizedBox(width: 2),
                const InfoDot(
                  message: '部分 OEM 主板（如部分 H110/B150/B250、联想 Q270）需要释放 USB 控制器所有权，'
                      '否则可能在启动 macOS 时卡住或键鼠失效。非必要不建议开启。',
                  size: 13,
                ),
              ],
            ),
          ),
          Switch(
            value: owner,
            onChanged: (value) {
              setState(() => uefiQuirks.releaseUsbOwnership = value);
              widget.onUEFIQuirksChanged?.call(value);
            },
          ),
        ],
      ),
    );
  }
}
