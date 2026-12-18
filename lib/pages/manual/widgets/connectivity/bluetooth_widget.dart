import 'package:quickefi/utils/config/catalogs/bluetooth_nvram/bluetooth_nvram_option.dart';
import 'package:flutter/material.dart';
import 'package:quickefi/utils/config/models/kernel/kernel_kext.dart';
import 'package:quickefi/utils/config/models/nvram/nvram_add.dart';
import 'package:quickefi/utils/config/presets/sections/config_kernel.dart';
import 'package:quickefi/pages/shared/widgets/choice_list.dart';
import 'package:quickefi/pages/shared/widgets/app_ui.dart';
import 'package:quickefi/pages/shared/widgets/kext_choice_list.dart';
import 'package:quickefi/pages/shared/widgets/scrollable_choice_list_panel.dart';

class BluetoothWidget extends StatefulWidget {
  final ValueChanged<String?>? onChanged;
  final NvramAdd? nvramAdd;
  final List<BluetoothNvramOption> nvramOptions;
  final BluetoothNvramOption? selectedNvramOption;
  final List<KernelKext> selectedKexts;
  final ValueChanged<List<KernelKext>>? onKextsChanged;

  const BluetoothWidget({
    super.key,
    this.onChanged,
    this.nvramAdd,
    this.nvramOptions = const [],
    this.selectedNvramOption,
    this.selectedKexts = const [],
    this.onKextsChanged,
  });

  /// 蓝牙页可手动选择的第三方蓝牙驱动（与 Wi-Fi 方案自动添加的蓝牙驱动互斥）。
  static final List<KernelKext> kextChoices = [
    ConfigKernel.ARallBluetooth,
    ConfigKernel.MTKallBluetooth,
  ];

  @override
  State<BluetoothWidget> createState() => _BluetoothWidgetState();
}

class _BluetoothWidgetState extends State<BluetoothWidget> {
  String tip = r'''
  蓝牙驱动说明：
  1. 当勾选Intel WiFi时，会根据macOS版本自动添加Intel蓝牙驱动，无需手动勾选！！！
  2. 当勾选Broadcom WiFi时，会根据macOS版本自动添加Broadcom蓝牙驱动，无需手动勾选！！！
  3. 当勾选Atheros WiFi时，会自动添加Atheros蓝牙驱动,无需手动勾选！！！
  4. 没有勾选WiFi型号时或者未做说明的蓝牙型号,需要手动勾选！！！
  5. 由于蓝牙走USB通道,如果添加驱动和补丁仍然不正常,请确保USB定制良好！！！
  6. ARallBluetooth / MTKallBluetooth 为独立仿冒方案,请勿与 Intel/Broadcom/Atheros 自动蓝牙驱动混用!!!
  ''';

  @override
  Widget build(BuildContext context) {
    final nvramOptions = widget.nvramOptions;
    final selectedNvramOption = widget.selectedNvramOption;
    final selectedBluetoothKexts = BluetoothWidget.kextChoices
        .where(widget.selectedKexts.contains)
        .toList();
    return ScrollableChoiceListPanel(
      children: [
        Row(
          children: [
            Text('蓝牙驱动说明',
                style: Theme.of(context).textTheme.labelMedium),
            const SizedBox(width: 3),
            InfoDot(message: tip, size: 13),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Text(
              '第三方蓝牙驱动',
              style: Theme.of(context).textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
            ),
            const SizedBox(width: 3),
            const InfoDot(
              message: 'ARallBluetooth 适用于 AR 系列(Intel 全系)蓝牙,MTKallBluetooth 适用于 MediaTek 全系蓝牙;'
                  '两者均为仿冒方案,只能二选一,且会与 Intel/Broadcom/Atheros 自动蓝牙驱动互斥。',
              size: 13,
            ),
          ],
        ),
        KextChoiceList(
          choices: BluetoothWidget.kextChoices,
          selectedChoices: selectedBluetoothKexts,
          isMultipleSelection: false,
          allowToggle: true,
          layout: ChoiceListLayout.list,
          showTip: true,
          tips: BluetoothWidget.kextChoices
              .map((kext) => kext.note.join('；'))
              .toList(),
          tiplist: BluetoothWidget.kextChoices
              .map((kext) => kext.note.join('\n'))
              .toList(),
          labelBuilder: (kext) => kext.bundlePath.replaceAll('.kext', ''),
          onChanged: (List<KernelKext> value) {
            widget.onKextsChanged?.call(value);
          },
        ),
        const SizedBox(height: 8),
        ChoiceList(
          subTitle: '蓝牙NVRAM参数:',
          choices: nvramOptions.map((option) => option.title).toList(),
          selectedChoices: [
            if (selectedNvramOption != null) selectedNvramOption.title
          ],
          allowToggle: true,
          layout: ChoiceListLayout.list,
          onChanged: (value) {
            final title = value.firstOrNull;
            final option = nvramOptions
                .where((option) => option.title == title)
                .firstOrNull;
            widget.onChanged?.call(option?.id);
          },
        )
      ],
    );
  }
}
