import 'package:provider/provider.dart';
import 'package:quickefi/utils/config/models/kernel/kext_group.dart';
import 'package:quickefi/utils/config/models/kernel/kernel_kext.dart';
import 'package:quickefi/utils/config/presets/sections/config_kext_groups.dart';
import 'package:quickefi/utils/config/presets/sections/config_kernel.dart';
import 'package:quickefi/utils/config/services/config_option_provider.dart';
import 'package:flutter/material.dart';

import 'package:quickefi/pages/shared/widgets/categorized_choice_list_card.dart';
import 'package:quickefi/pages/shared/widgets/choice_list.dart';

class OptionalKextWidget extends StatefulWidget {
  const OptionalKextWidget({super.key, this.revision = 0});

  final int revision;

  @override
  State<OptionalKextWidget> createState() => _OptionalKextWidgetState();
}

class _OptionalKextWidgetState extends State<OptionalKextWidget>
    with TickerProviderStateMixin {
  late final TabController _tabController;
  late final List<_KextCategory> _categories;

  @override
  void initState() {
    super.initState();
    _categories = [
      _KextCategory(
        name: '显卡',
        options: [
          KextGroup.single(ConfigKernel.WhateverGreen),
          ConfigKextGroups.whateverXe,
          ConfigKextGroups.wtlIntelGfx,
          KextGroup.single(ConfigKernel.FakePCIID),
          KextGroup.single(ConfigKernel.NootRX),
          ConfigKextGroups.garnet,
          KextGroup.single(ConfigKernel.RadeonBoost),
          KextGroup.single(ConfigKernel.RadeonSensor),
          KextGroup.single(ConfigKernel.SMCRadeonGPU),
        ],
      ),
      _KextCategory(
        name: '电源管理',
        options: [
          KextGroup.single(ConfigKernel.AMDRyzenCPUPowerManagement),
          KextGroup.single(ConfigKernel.NullCPUPowerManagement),
          ConfigKextGroups.appleIntelCpuPowerManagement,
        ],
      ),
      _KextCategory(
        name: '声卡',
        options: [
          KextGroup.single(ConfigKernel.OpenHDA),
        ],
      ),
      _KextCategory(
        name: '睡眠',
        options: [
          KextGroup.single(ConfigKernel.HibernationFixup),
          KextGroup.single(ConfigKernel.RTCMemoryFixup),
          KextGroup.single(ConfigKernel.PCIeASPMWakeFix),
        ],
      ),
      _KextCategory(
        name: '磁盘',
        options: [
          KextGroup.single(ConfigKernel.NVMeFix),
          KextGroup.single(ConfigKernel.Innie),
          KextGroup.single(ConfigKernel.SATAUnsupported),
          KextGroup.single(ConfigKernel.CtlnaAHCIPort),
          KextGroup.single(ConfigKernel.HTPGSATADriver),
        ],
      ),
      _KextCategory(
        name: 'CPU相关',
        options: [
          ConfigKextGroups.cpuFriend,
          KextGroup.single(ConfigKernel.CpuTopologyRebuild),
          KextGroup.single(ConfigKernel.CpuTscSync),
          KextGroup.single(ConfigKernel.ForgedInvariant),
          KextGroup.single(ConfigKernel.VoodooTSCSync),
        ],
      ),
      _KextCategory(
        name: 'AMD平台',
        options: [
          KextGroup.single(ConfigKernel.SMCAMDProcessor),
          KextGroup.single(ConfigKernel.AmdTscSync),
          KextGroup.single(ConfigKernel.BFixup),
          KextGroup.single(ConfigKernel.IntelMKLFixup),
        ],
      ),
      _KextCategory(
        name: 'USB相关',
        options: [
          KextGroup.single(ConfigKernel.OpenUSB4),
          KextGroup.single(ConfigKernel.XHCIUnsupported),
          KextGroup.single(ConfigKernel.GenericUSBXHCI),
          KextGroup.single(ConfigKernel.XLNCUSBFix),
          KextGroup.single(ConfigKernel.DummyUSBEHCIPCI),
          KextGroup.single(ConfigKernel.DummyUSBXHCIPCI),
          KextGroup.single(ConfigKernel.HoRNDIS),
        ],
      ),
      _KextCategory(
        name: '蓝牙',
        singleSelect: true,
        options: [
          KextGroup.single(ConfigKernel.ARallBluetooth),
          KextGroup.single(ConfigKernel.MTKallBluetooth),
        ],
      ),
      _KextCategory(
        name: '触控板',
        options: [
          ConfigKextGroups.elanI2c,
        ],
      ),
      _KextCategory(
        name: 'SD卡',
        options: [
          ConfigKextGroups.realtekCardReader,
          KextGroup.single(ConfigKernel.EmeraldSDHC),
        ],
      ),
      _KextCategory(
        name: '其他',
        options: [
          KextGroup.single(ConfigKernel.AMFIPass),
          KextGroup.single(ConfigKernel.BlueToolFixup),
          KextGroup.single(ConfigKernel.NullEthernet),
          KextGroup.single(ConfigKernel.FeatureUnlock),
          ConfigKextGroups.voodooPS2KeyboardAndMouse,
          KextGroup.single(ConfigKernel.NoTouchID),
        ],
      ),
    ];
    _tabController = TabController(vsync: this, length: _categories.length);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  ChoiceListCategory<KextGroup> _buildChoiceListCategory(
    _KextCategory category,
    ConfigOptionProvider provider,
  ) {
    return ChoiceListCategory<KextGroup>(
      name: category.name,
      // 行内显示驱动用途，信息点里补充完整说明与包含的 kext。
      tips: category.options.map(_groupDescription).toList(),
      tooltips: category.options.map(_groupTooltip).toList(),
      choices: category.options,
      selectedChoices:
          KextGroup.selectedByAny(category.options, provider.selectedKexts),
      labelBuilder: _groupShortLabel,
      onChanged: (List<KextGroup> value) {
        var normalized = value;
        if (category.singleSelect && value.length > 1) {
          final previousGroups = KextGroup.selectedByAny(
            category.options,
            provider.selectedKexts,
          ).toSet();
          final newlySelected = value
              .where((group) => !previousGroups.contains(group))
              .toList();
          normalized = [
            newlySelected.isEmpty ? value.last : newlySelected.last,
          ];
        }
        final selectedKexts = KextGroup.expand(normalized);
        final beforePaths =
            provider.selectedKexts.map((kext) => kext.bundlePath).toSet();
        final addedPaths = selectedKexts
            .map((kext) => kext.bundlePath)
            .where((path) => !beforePaths.contains(path))
            .toSet();
        final removable = <KernelKext>[
          ...KextGroup.expand(category.options),
        ];
        if (addedPaths.contains(ConfigKernel.OpenHDA.bundlePath)) {
          removable.addAll(ConfigKextGroups.audioDriverKexts);
        }
        if (addedPaths.contains(ConfigKernel.ARallBluetooth.bundlePath) ||
            addedPaths.contains(ConfigKernel.MTKallBluetooth.bundlePath)) {
          removable.addAll(ConfigKextGroups.bluetoothConflictKexts);
        }
        if (addedPaths.contains(ConfigKernel.HTPGSATADriver.bundlePath)) {
          removable.addAll(ConfigKextGroups.ahciDriverKexts);
        }
        if (addedPaths.contains(ConfigKernel.ElanI2C.bundlePath)) {
          removable.addAll(KextGroup.expand(ConfigKextGroups.touchPadGroups));
        }
        provider.updateKexts(removable, selectedKexts);
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<ConfigOptionProvider>(builder: (context, provider, child) {
      return CategorizedChoiceListCard<KextGroup>(
        title: "可选Kexts驱动:",
        subTitle: "(可选驱动,非必要不添加)",
        showHeader: false,
        height: 520,
        layout: ChoiceListLayout.list,
        controller: _tabController,
        categories: _categories
            .map((category) => _buildChoiceListCategory(category, provider))
            .toList(),
      );
    });
  }
}

class _KextCategory {
  const _KextCategory({
    required this.name,
    required this.options,
    this.singleSelect = false,
  });

  final String name;
  final List<KextGroup> options;
  final bool singleSelect;
}

String _groupShortLabel(KextGroup group) {
  if (group.kexts.length == 1) {
    final bundle = group.kexts.first.bundlePath;
    return bundle.endsWith('.kext')
        ? bundle.substring(0, bundle.length - 5)
        : bundle;
  }
  return group.title;
}

String _groupDescription(KextGroup group) {
  if (group.kexts.length == 1) {
    final kext = group.kexts.first;
    final note = kext.note
        .map((item) => item.trim())
        .where((item) => item.isNotEmpty)
        .toList();
    if (note.isNotEmpty) return note.join('；');
    return kext.function.trim();
  }
  return group.description.trim();
}

String _groupTooltip(KextGroup group) {
  final description = _groupDescription(group);
  final bundleNames = group.bundleNames.join(', ');
  if (bundleNames.isEmpty) return description;
  if (description.isEmpty) return bundleNames;
  return '$bundleNames\n$description';
}
