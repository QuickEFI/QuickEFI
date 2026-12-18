import 'package:flutter/material.dart';
import 'package:quickefi/pages/manual/widgets/connectivity/bluetooth_widget.dart';
import 'package:quickefi/pages/manual/widgets/connectivity/brcm_wifi.dart';
import 'package:quickefi/pages/shared/widgets/categorized_tab_view.dart';
import 'package:quickefi/pages/shared/widgets/choice_list.dart';
import 'package:quickefi/pages/shared/widgets/kext_group_choice_list.dart';
import 'package:quickefi/pages/shared/widgets/scrollable_choice_list_panel.dart';
import 'package:quickefi/pages/manual/widgets/connectivity/usb_wifi.dart';
import 'package:quickefi/pages/manual/widgets/connectivity/wifi_type.dart';
import 'package:quickefi/pages/shared/widgets/app_ui.dart';
import 'package:quickefi/utils/config/catalogs/bluetooth_nvram/bluetooth_nvram_option.dart';
import 'package:quickefi/utils/config/models/kernel/kext_group.dart';
import 'package:quickefi/utils/config/models/kernel/kernel_kext.dart';
import 'package:quickefi/utils/config/models/nvram/nvram_add.dart';
import 'package:quickefi/utils/config/presets/sections/config_kext_groups.dart';
import 'package:quickefi/utils/config/presets/sections/config_kernel.dart';
import 'package:quickefi/utils/config/config_model.dart';
import 'package:quickefi/widgets/state_keep_container.dart';

class WifiCard extends StatefulWidget {
  final ValueChanged<List<KernelKext>> onChanged;
  final List<KernelKext>? choices;
  final ConfigModel configModel;
  final ValueChanged? onUSBWiFiChange;
  final ValueChanged? onBluetoothNramOptionChange;
  final ValueChanged<List<KernelKext>>? onBluetoothKextsChanged;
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
    this.onBluetoothKextsChanged,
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
    ...ConfigKextGroups.airlinkGroups.expand((group) => group.kexts),
  ];

  @override
  State<WifiCard> createState() => _WifiCardState();
}

class _WifiCardState extends State<WifiCard>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController = TabController(
    length: 7,
    vsync: this,
  );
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
  late final List<KextGroup> mediatekWifiChoices = [
    ...ConfigKextGroups.mediatekWifiGroups,
    ConfigKextGroups.airlinkMtk,
  ];
  late final List<KernelKext> airlinkOptions =
      KextGroup.expand(ConfigKextGroups.airlinkGroups);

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
  late List<KernelKext> airlinkSelectedChoices = List.of(
    _selectedKexts.where((kext) => airlinkOptions.contains(kext)),
  );

  List<String> titles = [
    "英特尔(Intel)",
    "博通(Brcm)",
    "联发科(MediaTek)",
    "瑞昱(Realtek)",
    "高通(Atheros)",
    "USB Wi-Fi",
    "蓝牙驱动"
  ];

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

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
      airlinkSelectedChoices = List.of(
        _selectedKexts.where(airlinkOptions.contains),
      );
    }
  }

  void _selectOnly(List<KernelKext> selected) {
    setState(() {
      intelSelectedChoices = selected
          .where(
            (kext) =>
                intelAirportOptions.contains(kext) || kext == intelItlwmOption,
          )
          .toList();
      bcmSelectedChoices =
          selected.where(BrcmWifi.removableKexts.contains).toList();
      atherosSelectedChoices =
          selected.where(atherosOptions.contains).toList();
      mediatekSelectedChoices =
          selected.where(mediatekOptions.contains).toList();
      airlinkSelectedChoices =
          selected.where(airlinkOptions.contains).toList();
    });
    _updateOverallSelection();
  }

  void _handleIntelSelectionChange(List<KernelKext> selected) {
    if (selected.isEmpty) {
      _selectOnly([]);
      return;
    }
    // AirportItlwm 与 itlwm 二选一：按「新加进来的那个」决定保留哪一组。
    final hasItlwm = selected.contains(intelItlwmOption);
    final airports = selected
        .where((kext) => intelAirportOptions.contains(kext))
        .toList();
    var result = selected;
    if (hasItlwm && airports.isNotEmpty) {
      final hadItlwm = intelSelectedChoices.contains(intelItlwmOption);
      result = hadItlwm ? airports : [intelItlwmOption];
    }
    _selectOnly(result);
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

  void _handleAirlinkSelectionChange(List<KernelKext> selected) {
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
      ...airlinkSelectedChoices,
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
              choices: [...intelAirportOptions, intelItlwmOption],
              selectedChoices: [
                ...intelSelectedChoices,
                if (itlwmSelected) intelItlwmOption,
              ],
              isMultipleSelection: true,
              expandTitle: 'Intel 无线网卡驱动',
              initiallyExpanded: true,
              onChanged: _handleIntelSelectionChange,
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 14, 10, 0),
              child: Row(
                children: [
                  Text('AirLink (Intel Wi-Fi + 隔空投送)',
                      style: Theme.of(context).textTheme.labelMedium),
                  const SizedBox(width: 3),
                  InfoDot(
                    message: ConfigKextGroups.airlinkIntel.description,
                    size: 13,
                  ),
                ],
              ),
            ),
            KextGroupChoiceList(
              choices: [ConfigKextGroups.airlinkIntel],
              selectedKexts: _selectedKexts,
              isMultipleSelection: false,
              allowToggle: true,
              layout: ChoiceListLayout.list,
              labelBuilder: (group) => 'AirLink + IntelAirLink（原生 Wi-Fi / 隔空投送）',
              tooltips: [ConfigKextGroups.airlinkIntel.description],
              onChanged: _handleAirlinkSelectionChange,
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
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 8, 10, 0),
              child: Row(
                children: [
                  Text('MediaTek Wi-Fi 驱动',
                      style: Theme.of(context).textTheme.labelMedium),
                  const SizedBox(width: 3),
                  InfoDot(
                    message: 'WTLWireless 适用于 MediaTek MT7925 / AMD RZ717：Sequoia 15 下会显示为以太网口，'
                        'Tahoe 26.7.x 才有原生 Wi-Fi 菜单；蓝牙需 BlueToolFixup，Tahoe 额外加载 LegionBtFix。\n'
                        'AirLink (MediaTek) 适用于 MT7922/MT7902/MT7921/MT7925/MT7927 等，支持 macOS 15/26 原生 Wi-Fi 与隔空投送。',
                    size: 13,
                  ),
                ],
              ),
            ),
            KextGroupChoiceList(
              choices: mediatekWifiChoices,
              selectedKexts: _selectedKexts,
              isMultipleSelection: false,
              layout: ChoiceListLayout.list,
              labelBuilder: (group) => group.title,
              tooltips: mediatekWifiChoices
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
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 8, 10, 0),
              child: Row(
                children: [
                  Text('AirLink (Realtek Wi-Fi + 隔空投送)',
                      style: Theme.of(context).textTheme.labelMedium),
                  const SizedBox(width: 3),
                  InfoDot(
                    message: ConfigKextGroups.airlinkRtl.description,
                    size: 13,
                  ),
                ],
              ),
            ),
            KextGroupChoiceList(
              choices: [ConfigKextGroups.airlinkRtl],
              selectedKexts: _selectedKexts,
              isMultipleSelection: false,
              allowToggle: true,
              layout: ChoiceListLayout.list,
              labelBuilder: (group) => 'AirLink + RTLAirLink（原生 Wi-Fi / 隔空投送）',
              tooltips: [ConfigKextGroups.airlinkRtl.description],
              onChanged: _handleAirlinkSelectionChange,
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
          selectedKexts: _selectedKexts,
          onChanged: (value) {
            widget.onBluetoothNramOptionChange?.call(value);
          },
          onKextsChanged: widget.onBluetoothKextsChanged,
        ),
      ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Text(
              '无线方案',
              style: Theme.of(context).textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
            ),
            const SizedBox(width: 3),
            const InfoDot(
              message: '无线方案互斥：Intel、Broadcom、MediaTek、Realtek、Atheros、AirLink、USB Wi-Fi 只能保留一种；'
                  '切换方案会自动清除其他驱动。蓝牙可独立配置。',
              size: 13,
            ),
          ],
        ),
        const SizedBox(height: 8),
        SizedBox(
          height:
              (MediaQuery.sizeOf(context).height * 0.58).clamp(420.0, 720.0),
          child: CategorizedTabView(
            controller: _tabController,
            padding: EdgeInsets.zero,
            tabs: [for (final title in titles) Tab(text: title)],
            children: subviews,
          ),
        ),
      ],
    );
  }
}
