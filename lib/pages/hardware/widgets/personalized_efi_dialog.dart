import 'dart:async';

import 'package:fluent_ui/fluent_ui.dart' as fluent;
import 'package:flutter/material.dart';
import 'package:quickefi/pages/manual/widgets/platform/os_version.dart';
import 'package:quickefi/pages/manual/widgets/platform/smbios.dart';
import 'package:quickefi/pages/shared/widgets/choice_chip_tile.dart';
import 'package:quickefi/pages/shared/widgets/title_card.dart';
import 'package:quickefi/utils/config/models/enums/config_enums.dart';
import 'package:quickefi/utils/config/models/platform_info/pi_generic.dart';
import 'package:quickefi/utils/config/services/config_service.dart';
import 'package:quickefi/utils/config/support/macos_version.dart';
import 'package:quickefi/utils/config/support/smbios_compatibility.dart';
import 'package:quickefi/utils/hardware/analysis/hardware_analysis.dart';
import 'package:quickefi/utils/hardware/config/hardware_config_build_context.dart';
import 'package:quickefi/utils/hardware/config/hardware_config_options.dart';
import 'package:quickefi/utils/hardware/config/hardware_gpu_topology.dart';
import 'package:quickefi/utils/hardware/config/hardware_platform_resolver.dart';
import 'package:quickefi/utils/hardware/config/hardware_platform_recommendation.dart';
import 'package:quickefi/utils/hardware/model/allinfo.dart';
import 'package:quickefi/utils/hardware/ssdt/ssdt_platform_catalog.dart';
import 'package:quickefi/utils/hardware/ssdt/ssdt_selection.dart';
import 'package:quickefi/utils/ssdttool/table.dart';
import 'package:quickefi/widgets/button_segment_widget.dart';
import 'package:quickefi/widgets/checkbox_title.dart';
import 'package:quickefi/widgets/radio_option_group.dart';

class PersonalizedEfiResult {
  final String macOSVersion;
  final int? alcLayoutId;
  final bool? enableNpci;
  final PlatformInfoGeneric? platformInfoGeneric;
  final CpuType? cpuType;
  final PlatformType? platformType;
  final String? platformCode;
  final SsdtBuildMode ssdtBuildMode;
  final SsdtSelection? ssdtSelection;

  const PersonalizedEfiResult({
    required this.macOSVersion,
    this.alcLayoutId,
    this.enableNpci,
    this.platformInfoGeneric,
    this.cpuType,
    this.platformType,
    this.platformCode,
    this.ssdtBuildMode = SsdtBuildMode.custom,
    this.ssdtSelection,
  });
}

class PersonalizedEfiDialog extends StatefulWidget {
  final HardwareAllInfo? hardwareInfo;
  final Map<String, dynamic>? rawInfo;
  final int? initialAlcLayoutId;
  final bool? initialEnableNpci;
  final String? initialMacOSVersion;
  final PlatformInfoGeneric? initialPlatformInfoGeneric;
  final CpuType? initialCpuType;
  final PlatformType? initialPlatformType;
  final String? initialPlatformCode;
  final SsdtBuildMode initialSsdtBuildMode;
  final SsdtSelection? initialSsdtSelection;
  final bool customSsdtAvailable;
  final String? customSsdtUnavailableReason;

  const PersonalizedEfiDialog({
    super.key,
    required this.hardwareInfo,
    required this.rawInfo,
    this.initialAlcLayoutId,
    this.initialEnableNpci,
    this.initialMacOSVersion,
    this.initialPlatformInfoGeneric,
    this.initialCpuType,
    this.initialPlatformType,
    this.initialPlatformCode,
    this.initialSsdtBuildMode = SsdtBuildMode.custom,
    this.initialSsdtSelection,
    this.customSsdtAvailable = true,
    this.customSsdtUnavailableReason,
  });

  static Future<PersonalizedEfiResult?> show(
    BuildContext context,
    HardwareAllInfo? hardwareInfo,
    Map<String, dynamic>? rawInfo, {
    int? initialAlcLayoutId,
    bool? initialEnableNpci,
    String? initialMacOSVersion,
    PlatformInfoGeneric? initialPlatformInfoGeneric,
    CpuType? initialCpuType,
    PlatformType? initialPlatformType,
    String? initialPlatformCode,
    SsdtBuildMode initialSsdtBuildMode = SsdtBuildMode.custom,
    SsdtSelection? initialSsdtSelection,
    bool customSsdtAvailable = true,
    String? customSsdtUnavailableReason,
  }) {
    return showDialog<PersonalizedEfiResult>(
      context: context,
      builder: (_) => PersonalizedEfiDialog(
        hardwareInfo: hardwareInfo,
        rawInfo: rawInfo,
        initialAlcLayoutId: initialAlcLayoutId,
        initialEnableNpci: initialEnableNpci,
        initialMacOSVersion: initialMacOSVersion,
        initialPlatformInfoGeneric: initialPlatformInfoGeneric,
        initialCpuType: initialCpuType,
        initialPlatformType: initialPlatformType,
        initialPlatformCode: initialPlatformCode,
        initialSsdtBuildMode: initialSsdtBuildMode,
        initialSsdtSelection: initialSsdtSelection,
        customSsdtAvailable: customSsdtAvailable,
        customSsdtUnavailableReason: customSsdtUnavailableReason,
      ),
    );
  }

  @override
  State<PersonalizedEfiDialog> createState() => _PersonalizedEfiDialogState();
}

class _PersonalizedEfiDialogState extends State<PersonalizedEfiDialog> {
  static const _basicColor = Color(0xFFFF3B30);
  static const _recommendColor = Color(0xFF2196F3);
  static const _optionalColor = Color(0xFFFFB000);

  late String _selectedVersion;
  late CpuType _selectedCpuType;
  late PlatformType _selectedPlatformType;
  late String _selectedPlatformCode;
  late SsdtBuildMode _selectedSsdtBuildMode;

  int? _selectedAlcLayout;
  bool _enableNpci = false;
  PlatformInfoGeneric? _selectedPlatformInfoGeneric;
  String? _alcModel;
  List<int> _alcLayouts = [];
  Set<String> _selectedSsdtKeys = {};
  int _platformRecommendationRevision = 0;
  bool _isLoadingPlatformRecommendation = false;

  bool get _onlyIntegratedGraphics =>
      HardwareGpuTopology.hasOnlyIntegratedGraphics(widget.rawInfo);

  int get _selectedDarwinMajor =>
      MacOSVersions.darwinMajorFromLabel(_selectedVersion);

  List<PlatformInfoGeneric> get _platformInfoGenerics {
    return SsdtPlatformCatalog.platformModel(
          _selectedCpuType,
          _selectedPlatformType,
        )?.platforms[_selectedPlatformCode]?.smbiosOptions ??
        const <PlatformInfoGeneric>[];
  }

  List<PlatformInfoGeneric> get _supportedPlatformInfoGenerics {
    return SMBIOSCompatibility.supportedByDarwinMajor(
      _platformInfoGenerics,
      _selectedDarwinMajor,
    );
  }

  List<SsdtItem> get _ssdtItems => SsdtPlatformCatalog.items(
        _selectedCpuType,
        _selectedPlatformType,
        _selectedPlatformCode,
      );

  @override
  void initState() {
    super.initState();
    final initialVersion = widget.initialMacOSVersion?.trim();
    _selectedVersion = initialVersion != null && initialVersion.isNotEmpty
        ? initialVersion
        : MacOSVersions.byDarwinMajor(
            MacOSVersions.defaultDarwinMajor,
          ).label;
    _selectedSsdtBuildMode = widget.customSsdtAvailable
        ? widget.initialSsdtBuildMode
        : SsdtBuildMode.original;
    _initPlatform();
    _parseHardware();
    if (initialVersion != null && initialVersion.isNotEmpty) {
      _syncPlatformInfoGeneric(
        current: widget.initialPlatformInfoGeneric,
        preferCurrent: true,
      );
    } else {
      unawaited(_applyPlatformRecommendation());
    }
    _selectedSsdtKeys =
        widget.initialSsdtSelection?.items.map((item) => item.key).toSet() ??
            _defaultSelectedSsdtKeys();
  }

  void _initPlatform() {
    final detected = _detectPlatform();
    _selectedCpuType = widget.initialCpuType ?? detected.cpuType;
    _selectedPlatformType = widget.initialPlatformType ?? detected.platformType;
    _selectedPlatformCode = _validPlatformCode(
      widget.initialPlatformCode ?? detected.platformCode,
    );
  }

  HardwarePlatformSelection _detectPlatform() {
    final info = widget.hardwareInfo;
    if (info != null) {
      try {
        return const HardwarePlatformResolver().resolve(
          HardwareConfigBuildContext(
            hardwareInfo: info,
            rawInfo: widget.rawInfo,
            options: const HardwareConfigOptions(),
          ),
        );
      } catch (_) {}
    }

    return HardwarePlatformSelection(
      cpuType: CpuType.intel,
      platformType: PlatformType.desktop,
      platformCode: _defaultPlatformCode(
        CpuType.intel,
        PlatformType.desktop,
      ),
    );
  }

  int _defaultPlatformIndex(CpuType cpuType, PlatformType platformType) {
    if (cpuType == CpuType.intel) {
      return platformType == PlatformType.hedt ? 3 : 4;
    }
    if (cpuType == CpuType.amd) {
      return platformType == PlatformType.hedt ? 0 : 1;
    }
    return 0;
  }

  String _defaultPlatformCode(CpuType cpuType, PlatformType platformType) {
    final codes = SsdtPlatformCatalog.platformCodes(cpuType, platformType);
    if (codes.isEmpty) return '';
    final index = _defaultPlatformIndex(cpuType, platformType);
    return codes[index.clamp(0, codes.length - 1)];
  }

  String _validPlatformCode(String? platformCode) {
    final codes = SsdtPlatformCatalog.platformCodes(
      _selectedCpuType,
      _selectedPlatformType,
    );
    if (codes.isEmpty) return '';
    if (platformCode != null && codes.contains(platformCode)) {
      return platformCode;
    }
    return _defaultPlatformCode(_selectedCpuType, _selectedPlatformType);
  }

  void _parseHardware() {
    final data = widget.rawInfo;
    if (data == null) {
      _enableNpci = widget.initialEnableNpci ?? false;
      return;
    }

    final audioLayout = audioLayoutAnalysis(
      data,
      preferredLayout: widget.initialAlcLayoutId,
    );
    if (audioLayout != null) {
      _alcModel = audioLayout.model;
      _alcLayouts = audioLayout.layouts;
      _selectedAlcLayout = audioLayout.selectedLayout;
    }

    _enableNpci = widget.initialEnableNpci ??
        HardwareGpuTopology.shouldDefaultEnableNpci(data);
  }

  void _changePlatform({
    CpuType? cpuType,
    PlatformType? platformType,
    String? platformCode,
  }) {
    setState(() {
      _selectedCpuType = cpuType ?? _selectedCpuType;
      _selectedPlatformType = platformType ?? _selectedPlatformType;
      _selectedPlatformCode = platformCode == null
          ? _defaultPlatformCode(_selectedCpuType, _selectedPlatformType)
          : _validPlatformCode(platformCode);
      _selectedSsdtKeys = _defaultSelectedSsdtKeys();
    });
    unawaited(_applyPlatformRecommendation());
  }

  Future<void> _applyPlatformRecommendation() async {
    final revision = ++_platformRecommendationRevision;
    _isLoadingPlatformRecommendation = true;
    final selection = HardwarePlatformSelection(
      cpuType: _selectedCpuType,
      platformType: _selectedPlatformType,
      platformCode: _selectedPlatformCode,
    );
    try {
      final recommendation =
          await const HardwarePlatformRecommendationResolver().resolve(
        selection,
      );
      if (!mounted || revision != _platformRecommendationRevision) return;
      setState(() {
        _isLoadingPlatformRecommendation = false;
        _selectedVersion = recommendation.macOSVersion;
        _selectedPlatformInfoGeneric = recommendation.smbios;
      });
    } catch (_) {
      if (!mounted || revision != _platformRecommendationRevision) return;
      setState(() {
        _isLoadingPlatformRecommendation = false;
        _syncPlatformInfoGeneric();
      });
    }
  }

  Set<String> _defaultSelectedSsdtKeys() {
    final keys = SsdtPlatformCatalog.defaultSelectedKeys(
      _selectedCpuType,
      _selectedPlatformType,
      _selectedPlatformCode,
    );
    if (_shouldDefaultSelectGpi0()) {
      for (final item in _ssdtItems) {
        if (item.name == ACPITable.ssdtGPI0.name) {
          keys.add(item.key);
          break;
        }
      }
    }
    return keys;
  }

  bool _shouldDefaultSelectGpi0() {
    if (_selectedPlatformType != PlatformType.laptop) return false;
    final info = widget.hardwareInfo;
    if (info == null) return false;
    return HardwareConfigBuildContext(
      hardwareInfo: info,
      rawInfo: widget.rawInfo,
      options: const HardwareConfigOptions(),
    ).hasI2cInputDevice;
  }

  void _syncPlatformInfoGeneric({
    PlatformInfoGeneric? current,
    bool preferCurrent = false,
  }) {
    final candidates = _platformInfoGenerics;
    final preferred = preferCurrent
        ? current ?? _selectedPlatformInfoGeneric
        : _selectedPlatformInfoGeneric;
    if (preferred != null &&
        candidates.any(
          (candidate) =>
              candidate.systemProductName == preferred.systemProductName,
        ) &&
        SMBIOSCompatibility.supportsDarwinMajor(
          preferred,
          _selectedDarwinMajor,
        )) {
      _selectedPlatformInfoGeneric = candidates.firstWhere(
        (candidate) =>
            candidate.systemProductName == preferred.systemProductName,
      );
      return;
    }
    _selectedPlatformInfoGeneric =
        SMBIOSCompatibility.recommendClosestForDarwinMajor(
      candidates,
      _selectedDarwinMajor,
    );
  }

  SsdtSelection? _buildSsdtSelection() {
    if (!widget.customSsdtAvailable) return null;
    if (_selectedSsdtBuildMode == SsdtBuildMode.original) return null;
    final selectedItems = _ssdtItems
        .where((item) => item.isBasic || _selectedSsdtKeys.contains(item.key))
        .toList();
    return SsdtSelection(
      cpuType: _selectedCpuType,
      platformType: _selectedPlatformType,
      platformCode: _selectedPlatformCode,
      items: selectedItems,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    return AlertDialog(
      titlePadding: const EdgeInsets.fromLTRB(20, 18, 20, 0),
      contentPadding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
      actionsPadding: const EdgeInsets.fromLTRB(20, 6, 20, 16),
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('EFI 设置'),
          const SizedBox(height: 4),
          Text(
            '此处的调整只影响本次输出，不会修改历史记录。',
            style: theme.textTheme.bodySmall?.copyWith(
              color: colorScheme.onSurfaceVariant,
              fontWeight: FontWeight.w400,
            ),
          ),
        ],
      ),
      content: SizedBox(
        width: 900,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          spacing: 8,
          children: [
            ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.of(context).size.height * 0.66,
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 10,
                children: [
                  Expanded(flex: 1, child: _buildSsdtPanel()),
                  Expanded(flex: 1, child: _buildLeftOptions()),
                ],
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: _isLoadingPlatformRecommendation
              ? null
              : () => Navigator.pop(
                    context,
                    PersonalizedEfiResult(
                      macOSVersion: _selectedVersion,
                      alcLayoutId: _selectedAlcLayout,
                      enableNpci: _enableNpci,
                      platformInfoGeneric: _selectedPlatformInfoGeneric,
                      cpuType: _selectedCpuType,
                      platformType: _selectedPlatformType,
                      platformCode: _selectedPlatformCode,
                      ssdtBuildMode: _selectedSsdtBuildMode,
                      ssdtSelection: _buildSsdtSelection(),
                    ),
                  ),
          child: Text(
            _isLoadingPlatformRecommendation ? '正在匹配平台…' : '应用设置',
          ),
        ),
      ],
    );
  }

  Widget _buildLeftOptions() {
    final hasAlc = _alcModel != null;
    return SingleChildScrollView(
      child: Column(
        spacing: 8,
        mainAxisSize: MainAxisSize.min,
        children: [
          OSVersionWidget(
            verions: ConfigService().macOSVeriosnName,
            macOSVersion: _selectedVersion,
            onChanged: (info) => setState(() {
              _platformRecommendationRevision++;
              _isLoadingPlatformRecommendation = false;
              _selectedVersion = info;
              _syncPlatformInfoGeneric(preferCurrent: true);
            }),
          ),
          if (_supportedPlatformInfoGenerics.isNotEmpty)
            SMBiosWidget(
              platformInfoGenerics: _supportedPlatformInfoGenerics,
              selectedChoice: _selectedPlatformInfoGeneric,
              onChanged: (platformInfoGeneric) => setState(() {
                _platformRecommendationRevision++;
                _isLoadingPlatformRecommendation = false;
                final darwinMajor =
                    SMBIOSCompatibility.recommendDarwinMajorForSMBIOS(
                  platformInfoGeneric,
                  _selectedDarwinMajor,
                );
                _selectedVersion =
                    MacOSVersions.byDarwinMajor(darwinMajor).label;
                _selectedPlatformInfoGeneric = platformInfoGeneric;
              }),
            ),
          if (hasAlc)
            TitleCard(
              title: '声卡布局 ID:',
              subTitle: _alcModel,
              content: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: fluent.ComboBox<String>(
                  isExpanded: false,
                  value: _selectedAlcLayout?.toString() ??
                      _alcLayouts.first.toString(),
                  items: _alcLayouts
                      .map(
                        (e) => fluent.ComboBoxItem(
                          value: e.toString(),
                          child: Text(e.toString()),
                        ),
                      )
                      .toList(),
                  onChanged: (v) =>
                      setState(() => _selectedAlcLayout = int.tryParse(v!)),
                ),
              ),
              snippet: 'AppleALC 支持多个布局 ID，不同 ID 可能影响音频接口可用性。',
            ),
          TitleCard(
            title: 'Above 4G Decoding 设置',
            content: ChoiceChipTile(
              label: '添加 npci=0x2000 启动参数',
              selected: _enableNpci,
              onChanged: (bo) => setState(() => _enableNpci = bo),
            ),
            snippet: _onlyIntegratedGraphics
                ? '当前识别为仅核显平台。仅核显通常不需要使用 npci 参数。只有在启动卡在 ACPI Configuration Begin，或确认存在 PCI 资源分配错误时再手动尝试。若 BIOS 已开启 Above 4G Decoding，请勿同时添加 npci 参数。'
                : 'npci=0x2000 主要用于 BIOS 没有 Above 4G Decoding 选项或该选项关闭，并且启动时确实发生 PCI 资源分配问题的情况，常见于部分老旧工作站、服务器、AMD 平台或带多块独显的配置。优先在 BIOS 中开启 Above 4G Decoding；BIOS 选项与 npci 参数二选一，不要同时启用。没有相关启动故障时通常不需要添加。',
          ),
        ],
      ),
    );
  }

  Widget _buildSsdtPanel() {
    final colorScheme = Theme.of(context).colorScheme;
    final panelColor = colorScheme.surfaceContainerLow;
    final onPanelColor = colorScheme.onSurface;
    final panelBorderColor = colorScheme.outlineVariant.withValues(alpha: 0.7);
    final customSsdt = _selectedSsdtBuildMode == SsdtBuildMode.custom;
    final customEnabled = customSsdt && widget.customSsdtAvailable;
    final platformCodes = SsdtPlatformCatalog.platformCodes(
      _selectedCpuType,
      _selectedPlatformType,
    );

    return Container(
      decoration: BoxDecoration(
        color: panelColor,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: panelBorderColor),
      ),
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 8),
      child: DefaultTextStyle(
        style: TextStyle(color: onPanelColor, fontSize: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '当前 CPU 类型、平台类型和平台信息来自硬件信息识别结果；如果识别有误，可以在下方手动微调。',
              style: TextStyle(
                color: colorScheme.onSurfaceVariant,
                fontSize: 12,
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                SizedBox(
                  width: 64,
                  child: Text(
                    'SSDT类型:',
                    style: TextStyle(
                      color: onPanelColor,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                RadioOptionGroup(
                  groupValue: _selectedSsdtBuildMode.name,
                  direction: RadioGroupDirection.row,
                  radioScale: 0.78,
                  options: const [
                    RadioOptionData(
                      value: 'custom',
                      label: '定制SSDT',
                    ),
                    RadioOptionData(
                      value: 'original',
                      label: '预制SSDT',
                    ),
                  ],
                  onChanged: (value) => setState(() {
                    if (value == SsdtBuildMode.custom.name &&
                        !widget.customSsdtAvailable) {
                      return;
                    }
                    _selectedSsdtBuildMode = SsdtBuildMode.values.firstWhere(
                      (mode) => mode.name == value,
                      orElse: () => SsdtBuildMode.custom,
                    );
                  }),
                ),
              ],
            ),
            if (!widget.customSsdtAvailable &&
                widget.customSsdtUnavailableReason != null) ...[
              const SizedBox(height: 6),
              Text(
                widget.customSsdtUnavailableReason!,
                style: TextStyle(
                  color: colorScheme.error,
                  fontSize: 12,
                ),
              ),
            ],
            const SizedBox(height: 10),
            _buildSegmentRow<CpuType>(
              label: 'CPU类型:',
              values: const [CpuType.intel, CpuType.amd],
              selected: _selectedCpuType,
              textOf: (value) => value == CpuType.intel ? 'Intel' : 'AMD',
              onChanged: (value) => _changePlatform(cpuType: value),
            ),
            const SizedBox(height: 10),
            _buildSegmentRow<PlatformType>(
              label: '平台类型:',
              values: PlatformType.values,
              selected: _selectedPlatformType,
              textOf: _platformTypeLabel,
              onChanged: (value) => _changePlatform(platformType: value),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                SizedBox(
                  width: 64,
                  child: Text(
                    '平台信息:',
                    style: TextStyle(
                      color: onPanelColor,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                Expanded(
                  child: fluent.ComboBox<String>(
                    isExpanded: true,
                    value: _selectedPlatformCode.isEmpty
                        ? null
                        : _selectedPlatformCode,
                    items: platformCodes
                        .map(
                          (code) => fluent.ComboBoxItem(
                            value: code,
                            child: Text(
                              SsdtPlatformCatalog.platformLabel(
                                _selectedCpuType,
                                _selectedPlatformType,
                                code,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        )
                        .toList(),
                    onChanged: (value) {
                      if (value == null || value == _selectedPlatformCode) {
                        return;
                      }
                      _changePlatform(platformCode: value);
                    },
                  ),
                ),
                const SizedBox(width: 8),
                IgnorePointer(
                  ignoring: !customEnabled,
                  child: Opacity(
                    opacity: customEnabled ? 1 : 0.56,
                    child: CheckboxTile(
                      label: '勾选所有',
                      selected: _ssdtItems.isNotEmpty &&
                          _selectedSsdtKeys.length == _ssdtItems.length,
                      onChanged: _toggleAllSsdt,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Expanded(
              child: IgnorePointer(
                ignoring: !customEnabled,
                child: Opacity(
                  opacity: customEnabled ? 1 : 0.56,
                  child: _buildSsdtList(enabled: customEnabled),
                ),
              ),
            ),
            const SizedBox(height: 8),
            _buildLegend(),
          ],
        ),
      ),
    );
  }

  Widget _buildSegmentRow<T>({
    required String label,
    required List<T> values,
    required T selected,
    required String Function(T value) textOf,
    required ValueChanged<T> onChanged,
  }) {
    final colorScheme = Theme.of(context).colorScheme;
    final onPanelColor = colorScheme.onSurface;
    final labels = values.map(textOf).toList();
    final selectedLabel = textOf(selected);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        SizedBox(
          width: 64,
          child: Text(
            label,
            style: TextStyle(
              color: onPanelColor,
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: ButtonSegmentWidget(
            key: ValueKey('$label:$selectedLabel:${labels.join('|')}'),
            labels: labels,
            segmentHeight: 32,
            horizontalPadding: 16,
            initialSelection: {selectedLabel},
            onSelectionChanged: (selection) {
              if (selection.isEmpty) return;
              final selectedValue = selection.first;
              final index = labels.indexOf(selectedValue);
              if (index < 0) return;
              onChanged(values[index]);
            },
          ),
        ),
      ],
    );
  }

  Widget _buildSsdtList({required bool enabled}) {
    final colorScheme = Theme.of(context).colorScheme;
    final mutedColor = colorScheme.onSurfaceVariant;
    final selectedColor = colorScheme.primary;
    return ListView.builder(
      itemCount: _ssdtItems.length,
      itemBuilder: (context, index) {
        final item = _ssdtItems[index];
        final selected = item.isBasic || _selectedSsdtKeys.contains(item.key);
        return InkWell(
          borderRadius: BorderRadius.circular(6),
          onTap: !enabled || item.isBasic ? null : () => _toggleSsdt(item),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
            child: Row(
              children: [
                SizedBox(
                  width: 18,
                  child: Text(
                    '*',
                    style: TextStyle(
                      color: _groupColor(item.group),
                      fontSize: 16,
                    ),
                  ),
                ),
                SizedBox(
                  width: 30,
                  child: Checkbox(
                    value: selected,
                    onChanged: !enabled || item.isBasic
                        ? null
                        : (_) => _toggleSsdt(item),
                    visualDensity: VisualDensity.compact,
                    side: BorderSide(color: mutedColor),
                    activeColor: selectedColor,
                  ),
                ),
                Expanded(
                  flex: 4,
                  child: Text(
                    item.name,
                    style:
                        TextStyle(color: colorScheme.onSurface, fontSize: 12),
                  ),
                ),
                Expanded(
                  flex: 5,
                  child: Text(
                    item.remark,
                    style:
                        TextStyle(color: colorScheme.onSurface, fontSize: 12),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildLegend() {
    return Center(
      child: Wrap(
        spacing: 8,
        children: const [
          _LegendText(
            text: '* 核心(官方推荐)',
            color: _PersonalizedEfiDialogState._basicColor,
          ),
          _LegendText(
            text: '* 推荐(功能修复)',
            color: _PersonalizedEfiDialogState._recommendColor,
          ),
          _LegendText(
            text: '* 可选(功能完善)',
            color: _PersonalizedEfiDialogState._optionalColor,
          ),
        ],
      ),
    );
  }

  void _toggleSsdt(SsdtItem item) {
    setState(() {
      final next = Set<String>.from(_selectedSsdtKeys);
      if (next.contains(item.key)) {
        next.remove(item.key);
      } else {
        next.add(item.key);
      }
      _selectedSsdtKeys = next;
    });
  }

  void _toggleAllSsdt(bool? selected) {
    setState(() {
      if (selected == true) {
        _selectedSsdtKeys = _ssdtItems.map((item) => item.key).toSet();
      } else {
        _selectedSsdtKeys = _ssdtItems
            .where((item) => item.isBasic)
            .map((item) => item.key)
            .toSet();
      }
    });
  }

  Color _groupColor(SsdtItemGroup group) {
    switch (group) {
      case SsdtItemGroup.basic:
        return _basicColor;
      case SsdtItemGroup.recommend:
        return _recommendColor;
      case SsdtItemGroup.optional:
        return _optionalColor;
    }
  }

  String _platformTypeLabel(PlatformType platformType) {
    switch (platformType) {
      case PlatformType.desktop:
        return '台式机';
      case PlatformType.laptop:
        return '笔记本';
      case PlatformType.nuc:
        return '迷你主机';
      case PlatformType.hedt:
        return '服务器';
    }
  }
}

class _LegendText extends StatelessWidget {
  const _LegendText({required this.text, required this.color});

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.bold),
    );
  }
}
