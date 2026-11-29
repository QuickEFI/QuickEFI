import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/material.dart' show Theme;
import 'package:rapidefi/pages/manual/widgets/connectivity/bluetooth_widget.dart';
import 'package:rapidefi/pages/manual/widgets/connectivity/brcm_wifi.dart';
import 'package:rapidefi/pages/shared/widgets/kext_group_choice_list.dart';
import 'package:rapidefi/pages/shared/widgets/scrollable_choice_list_panel.dart';
import 'package:rapidefi/pages/manual/widgets/connectivity/usb_wifi.dart';
import 'package:rapidefi/pages/manual/widgets/connectivity/wifi_type.dart';
import 'package:rapidefi/pages/shared/widgets/app_ui.dart';
import 'package:rapidefi/pages/shared/widgets/kext_select_dropdown.dart';
import 'package:rapidefi/utils/config/catalogs/bluetooth_nvram/bluetooth_nvram_option.dart';
import 'package:rapidefi/utils/config/models/kernel/kext_group.dart';
import 'package:rapidefi/utils/config/models/kernel/kernel_kext.dart';
import 'package:rapidefi/utils/config/models/nvram/nvram_add.dart';
import 'package:rapidefi/utils/config/presets/sections/config_kext_groups.dart';
import 'package:rapidefi/utils/config/presets/sections/config_kernel.dart';
import 'package:rapidefi/utils/config/config_model.dart';
import 'package:rapidefi/widgets/state_keep_container.dart';

class WifiCard extends StatefulWidget {
  final ValueChanged<List<KernelKext>> onChanged;
  final List<KernelKext>? choices;
  final ConfigModel configModel;
  final ValueChanged? onUSBWiFiChange;
  final ValueChanged? onBluetoothNramOptionChange;
  final NvramAdd? nvramAdd;
  final List<BluetoothNvramOption> bluetoothNvramOptions;
  final BluetoothNvramOption? selectedBluetoothNvramOption;
  const WifiCard({
    super.key,
    required this.configModel,
    required this.onChanged,
    this.choices,
    this.onUSBWiFiChange,
    this.onBluetoothNramOptionChange,
    this.nvramAdd,
    this.bluetoothNvramOptions = const [],
    this.selectedBluetoothNvramOption,
  });

  static final removableKexts = [
    ConfigKernel.AirportItlwm_Tahoe,
    ConfigKernel.AirportItlwm_Sequoia,
    ConfigKernel.AirportItlwm_Sonoma_14_4,
    ConfigKernel.AirportItlwm_Sonoma,
    ConfigKernel.AirportItlwm_Ventura,
    ConfigKernel.AirportItlwm_Monterey,
    ConfigKernel.AirportItlwm_BigSur,
    ConfigKernel.AirportItlwm_Catalina,
    ConfigKernel.AirportItlwm_Mojave,
    ConfigKernel.AirportItlwm_HighSierra,
    ConfigKernel.itlwm,
    ConfigKernel.SimpleBCM,
    ConfigKernel.AirportBrcmFixup,
    ConfigKernel.IO80211ElCap_AirPortBrcm4331,
    ConfigKernel.IO80211ElCap_AppleAirPortBrcm43224,
    ...BrcmWifi.removableKexts,
    ...ConfigKextGroups.atherosWifiModels.kexts,
    ...ConfigKextGroups.atherosWifiLegacySupport.kexts,
    ...ConfigKextGroups.atherosWifiModernSupport.kexts,
    ...ConfigKextGroups.wtlWireless.kexts,
  ];

  @override
  State<WifiCard> createState() => _WifiCardState();
}

class _WifiCardState extends State<WifiCard> {
  int currentIndex = 0;
  List<Tab>? tabs;
  late List<KernelKext> choices = widget.choices ?? [];

  late final List<KernelKext> intelAirportOptions = [
    ConfigKernel.AirportItlwm_Tahoe,
    ConfigKernel.AirportItlwm_Sequoia,
    ConfigKernel.AirportItlwm_Sonoma_14_4,
    ConfigKernel.AirportItlwm_Sonoma,
    ConfigKernel.AirportItlwm_Ventura,
    ConfigKernel.AirportItlwm_Monterey,
    ConfigKernel.AirportItlwm_BigSur,
    ConfigKernel.AirportItlwm_Catalina,
    ConfigKernel.AirportItlwm_Mojave,
    ConfigKernel.AirportItlwm_HighSierra,
  ];
  late final KernelKext intelItlwmOption = ConfigKernel.itlwm;
  late final List<KernelKext> bcmOptions = [
    ConfigKernel.SimpleBCM,
    ConfigKernel.AirportBrcmFixup,
    ConfigKernel.IO80211ElCap_AirPortBrcm4331,
    ConfigKernel.IO80211ElCap_AppleAirPortBrcm43224,
  ];
  late final List<KernelKext> atherosOptions =
      ConfigKextGroups.atherosWifiModels.kexts;
  late final List<KernelKext> mediatekOptions =
      KextGroup.expand(ConfigKextGroups.mediatekWifiGroups);

  late List<KernelKext> intelSelectedChoices = List.of(
    _selectedKexts.where((kext) => intelAirportOptions.contains(kext)),
  );
  late List<KernelKext> bcmSelectedChoices = List.of(
    _selectedKexts.where((kext) => bcmOptions.contains(kext)),
  );
  late List<KernelKext> atherosSelectedChoices = List.of(
    _selectedKexts.where((kext) => atherosOptions.contains(kext)),
  );
  late List<KernelKext> mediatekSelectedChoices = List.of(
    _selectedKexts.where((kext) => mediatekOptions.contains(kext)),
  );

  TabWidthBehavior tabWidthBehavior = TabWidthBehavior.sizeToContent;
  CloseButtonVisibilityMode closeButtonVisibilityMode =
      CloseButtonVisibilityMode.never;
  bool showScrollButtons = true;
  List<String> titles = [
    "英特尔(Intel)",
    "博通(Brcm)",
    "联发科(MediaTek)",
    "高通(Atheros)",
    "USB Wi-Fi",
    "蓝牙驱动"
  ];

  List<IconData> iconDatas = [
    FluentIcons.wifi,
    FluentIcons.wifi,
    FluentIcons.wifi,
    FluentIcons.wifi,
    FluentIcons.usb,
    FluentIcons.bluetooth,
  ];

  List<KernelKext> get _selectedKexts => widget.configModel.kernel.kernelKexts;

  bool get itlwmSelected => _selectedKexts.contains(intelItlwmOption);

  @override
  void didUpdateWidget(covariant WifiCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.configModel != widget.configModel) {
      intelSelectedChoices = List.of(
        _selectedKexts.where(intelAirportOptions.contains),
      );
      bcmSelectedChoices = List.of(
        _selectedKexts.where(BrcmWifi.removableKexts.contains),
      );
      atherosSelectedChoices = List.of(
        _selectedKexts.where(atherosOptions.contains),
      );
      mediatekSelectedChoices = List.of(
        _selectedKexts.where(mediatekOptions.contains),
      );
    }
  }

  void _selectOnly(List<KernelKext> selected) {
    setState(() {
      intelSelectedChoices = selected
          .where(intelAirportOptions.contains)
          .toList();
      bcmSelectedChoices =
          selected.where(BrcmWifi.removableKexts.contains).toList();
      atherosSelectedChoices =
          selected.where(atherosOptions.contains).toList();
      mediatekSelectedChoices =
          selected.where(mediatekOptions.contains).toList();
    });
    _updateOverallSelection();
  }

  void _handleIntelSelectionChange(List<KernelKext> selected) {
    if (selected.isEmpty) {
      _selectOnly([]);
      return;
    }
    _selectOnly(selected);
    widget.onUSBWiFiChange?.call(false);
  }

  void _handleBcmSelectionChange(List<KernelKext> selected) {
    if (selected.isEmpty) {
      _selectOnly([]);
      return;
    }
    _selectOnly(selected);
    widget.onUSBWiFiChange?.call(false);
  }

  void _handleAtherosSelectionChange(List<KernelKext> selected) {
    if (selected.isEmpty) {
      _selectOnly([]);
      return;
    }
    _selectOnly(selected);
    widget.onUSBWiFiChange?.call(false);
  }

  void _handleMediaTekSelectionChange(List<KernelKext> selected) {
    if (selected.isEmpty) {
      _selectOnly([]);
      return;
    }
    _selectOnly(selected);
    widget.onUSBWiFiChange?.call(false);
  }

  void _updateOverallSelection() {
    final overallSelected = <KernelKext>[
      ...intelSelectedChoices,
      ...bcmSelectedChoices,
      ...atherosSelectedChoices,
      ...mediatekSelectedChoices,
    ];
    widget.onChanged(overallSelected);
  }

  @override
  Widget build(BuildContext context) {
    final subviews = [
      StateKeepContainer(
        child: ScrollableChoiceListPanel(
          children: [
            WifiTypeWidget(
              choices: intelAirportOptions,
              selectedChoices: intelSelectedChoices,
              isMultipleSelection: false,
              expandTitle: 'AirportItlwm 版本',
              initiallyExpanded: true,
              onChanged: _handleIntelSelectionChange,
            ),
            const SizedBox(height: 8),
            KextSelectDropdown(
              label: 'itlwm（HeliPort）',
              options: [intelItlwmOption],
              selected: itlwmSelected ? intelItlwmOption : null,
              allowNone: true,
              info: '与 AirportItlwm 互斥；需要配合 HeliPort 客户端使用。',
              onChanged: (kext) {
                setState(() {
                  intelSelectedChoices = [];
                  bcmSelectedChoices = [];
                  atherosSelectedChoices = [];
                  mediatekSelectedChoices = [];
                });
                if (kext != null) {
                  widget.onChanged([kext]);
                  widget.onUSBWiFiChange?.call(false);
                } else {
                  widget.onChanged(const <KernelKext>[]);
                }
              },
            ),
          ],
        ),
      ),
      StateKeepContainer(
        child: ScrollableChoiceListPanel(
          child: BrcmWifi(
            onChanged: (k) {
              _handleBcmSelectionChange(k);
            },
            selectedKexts: widget.configModel.kernel.kernelKexts,
          ),
        ),
      ),
      StateKeepContainer(
        child: ScrollableChoiceListPanel(
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(10, 8, 10, 0),
              child: Row(
                children: [
                  Text('WTLWireless', style: TextStyle(fontSize: 12)),
                  SizedBox(width: 3),
                  InfoDot(
                    message: '适用于 MediaTek MT7925 / AMD RZ717。Sequoia 15 下会显示为以太网口，'
                        'Tahoe 26.7.x 才有原生 Wi-Fi 菜单；蓝牙需 BlueToolFixup，'
                        'Tahoe 额外加载 LegionBtFix。',
                    size: 13,
                  ),
                ],
              ),
            ),
            KextGroupChoiceList(
              choices: ConfigKextGroups.mediatekWifiGroups,
              selectedKexts: _selectedKexts,
              isMultipleSelection: false,
              labelBuilder: (group) => group.title,
              tooltips: ConfigKextGroups.mediatekWifiGroups
                  .map((group) => group.description)
                  .toList(),
              onChanged: _handleMediaTekSelectionChange,
            ),
          ],
        ),
      ),
      StateKeepContainer(
        child: ScrollableChoiceListPanel(
          children: [
            WifiTypeWidget(
              choices: atherosOptions,
              selectedChoices: atherosSelectedChoices,
              onChanged: _handleAtherosSelectionChange,
            )
          ],
        ),
      ),
      StateKeepContainer(
          child: USBWiFi(
        enableUSBWiFi: widget.configModel.enableUSBWiFi,
        onChanged: (value) {
          if (value == true) {
            _selectOnly([]);
            widget.onChanged(const <KernelKext>[]);
          }
          widget.onUSBWiFiChange?.call(value);
        },
      )),
      StateKeepContainer(
        child: BluetoothWidget(
          nvramAdd: widget.nvramAdd,
          nvramOptions: widget.bluetoothNvramOptions,
          selectedNvramOption: widget.selectedBluetoothNvramOption,
          onChanged: (value) {
            widget.onBluetoothNramOptionChange?.call(value);
          },
        ),
      ),
    ];

    tabs = List.generate(titles.length, (index) {
      return Tab(
        text: Text(titles[index]),
        icon: Icon(iconDatas[index]),
        body: subviews[index],
      );
    });

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(10, 6, 10, 4),
          child: Row(
            children: [
              Text(
                '无线方案',
                style: Theme.of(context).textTheme.labelMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
              ),
              const SizedBox(width: 3),
              const InfoDot(
                message: '无线方案互斥：Intel、Broadcom、MediaTek、Atheros、USB Wi-Fi 只能保留一种；'
                    '切换方案会自动清除其他驱动。蓝牙可独立配置。',
                size: 13,
              ),
            ],
          ),
        ),
        SizedBox(
          height: 330,
          child: TabView(
            tabs: tabs!,
            currentIndex: currentIndex,
            onChanged: (index) => setState(() => currentIndex = index),
            tabWidthBehavior: tabWidthBehavior,
            closeButtonVisibility: closeButtonVisibilityMode,
            showScrollButtons: showScrollButtons,
          ),
        ),
      ],
    );
  }
}
