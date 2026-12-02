import 'package:flutter/material.dart' show Theme;
import 'package:fluent_ui/fluent_ui.dart';
import 'package:quickefi/pages/shared/widgets/app_ui.dart';
import 'package:quickefi/pages/shared/widgets/choice_list.dart';
import 'package:quickefi/pages/shared/widgets/link_button_row.dart';
import 'package:quickefi/pages/shared/widgets/scrollable_choice_list_panel.dart';

class USBWiFi extends StatefulWidget {
  final bool enableUSBWiFi;
  final ValueChanged? onChanged;
  const USBWiFi({super.key, this.enableUSBWiFi = false, this.onChanged});
  @override
  State<USBWiFi> createState() => _USBWiFiState();
}

class _USBWiFiState extends State<USBWiFi> {
  late bool enableUSBWiFi = widget.enableUSBWiFi;
  final String usbWiFiText = 'USB WiFi 驱动';
  final String usbWiFiDetails =
      '添加 USB WiFi 所需 Kexts。除勾选驱动外，还需要在 macOS 中安装配套的 Wireless USB Big Sur Adapter 客户端；'
      '若不生效，建议重启一次电脑。';
  final String tip = r'''
  支持macOS版本:
    •	Wireless USB Big Sur Adapter-V18版本支持macOS Catalina 10.15.x ~ macOS Tahoe 26.x (需要OCLP USB补丁)
    •	Wireless USB Big Sur Adapter-V15版本支持OS X Mavericks 10.9 ~ macOS Catalina 10.15.x
  支持的USB WiFi如下:
    •	主要芯片为瑞昱Realtek 802.11n and 802.11ac USB Wi-Fi Adapter,更多具体型号可以参考作者说明
  ''';

  @override
  Widget build(BuildContext context) {
    return ScrollableChoiceListPanel(
      child: ChoiceList(
        header: Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 5,
            children: [
              LinkButtonRow(
                items: [
                  LinkButtonItem(
                    url:
                        'https://github.com/chris1111/Wireless-USB-Big-Sur-Adapter',
                    buttonText: '访问作者chris1111的仓库',
                    icon: FluentIcons.open_source,
                  ),
                ],
              ),
              Row(
                children: [
                  Text('支持范围',
                      style: Theme.of(context).textTheme.labelMedium),
                  const SizedBox(width: 3),
                  InfoDot(message: '$tip\n$usbWiFiDetails', size: 13),
                ],
              ),
            ],
          ),
        ),
        choices: [
          usbWiFiText,
        ],
        selectedChoices: [enableUSBWiFi ? usbWiFiText : ''],
        isMultipleSelection: true,
        allowToggle: true,
        layout: ChoiceListLayout.list,
        onChanged: (List<String> value) {
          final validValues = value.where((item) => item.isNotEmpty).toList();
          enableUSBWiFi = validValues.isNotEmpty;
          widget.onChanged?.call(enableUSBWiFi);
        },
      ),
    );
  }
}
