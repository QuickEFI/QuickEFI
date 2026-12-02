import 'package:flutter/material.dart';
import 'package:quickefi/pages/shared/widgets/setting_controls.dart';
import 'package:quickefi/utils/app_design.dart';
import 'package:quickefi/utils/config/models/kernel/kernel.dart';
import 'package:quickefi/utils/config/models/kernel/kernel_quirk_notes.dart';
import 'package:quickefi/utils/config/models/kernel/kernel_quirks.dart';
import 'package:quickefi/utils/config/presets/patches/kernel_patch.dart';
import 'package:quickefi/utils/config/presets/sections/config_kernel.dart';

/// 内核设置的分组：内核页只放 Patch/Quirks，电源与 Trim 归到「其它」。
enum KernelSection { all, kernelOnly, powerTrimOnly }

/// 内核选项：短标题 + 说明 + 信息点，不再把整段说明做成选项标签。
class KernelWidget extends StatefulWidget {
  const KernelWidget({
    super.key,
    required this.kernel,
    required this.onChanged,
    this.section = KernelSection.all,
  });

  final Kernel kernel;
  final ValueChanged onChanged;
  final KernelSection section;

  @override
  State<KernelWidget> createState() => _KernelWidgetState();
}

class _KernelWidgetState extends State<KernelWidget> {
  late List<String> choices;
  late List<String> selectedChoices;
  bool dummyPowerManagement = false;
  bool rtcWakeFix = false;

  static const String powerManagementText =
      '禁用电源管理(DummyPowerManagement),修复CPU电源管理导致的重启问题(表现为出现AppleIntelCPUPowerManagement内核崩溃日志,或卡开机Logo,或刚进入系统就重启等问题).对于4代及以上平台,是NullCpuPowerManagement.kext的首选替代品';

  static String rtcWake = KernelPatch.fixRTCWakeScheduling.note;

  @override
  void initState() {
    super.initState();
    initializeChoices();
  }

  @override
  void didUpdateWidget(covariant KernelWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.kernel != widget.kernel) {
      initializeChoices();
    }
  }

  void initializeChoices() {
    dummyPowerManagement = widget.kernel.kernelEmulate.dummyPowerManagement;
    rtcWakeFix = widget.kernel.kernelPatchItems != null &&
        widget.kernel.kernelPatchItems!
            .any((e) => e.comment == KernelPatch.fixRTCWakeScheduling.comment);
    final quirksMap = widget.kernel.kernelQuirks.toQuirksMap();
    choices = quirksMap.keys
        .where((key) => quirksMap[key].runtimeType == bool)
        .map((e) => e.toString())
        .toList();
    selectedChoices = quirksMap.entries
        .where((entry) => entry.value.runtimeType == bool && entry.value)
        .map((entry) => entry.key.toString())
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    final children = <Widget>[
      if (widget.section != KernelSection.powerTrimOnly)
        _buildKernelPatchRow(),
      if (widget.section != KernelSection.kernelOnly) _buildPowerSwitch(),
      if (widget.section != KernelSection.kernelOnly) _buildTrimRow(),
      if (widget.section != KernelSection.powerTrimOnly) _buildQuirksList(),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.md,
      children: children,
    );
  }

  Widget _buildPowerSwitch() {
    return AppSwitchRow(
      title: '禁用电源管理（DummyPowerManagement）',
      description: '修复 CPU 电源管理导致的重启；4 代及以上平台优先用 NullCPUPowerManagement.kext',
      info: powerManagementText,
      value: dummyPowerManagement,
      onChanged: (enabled) {
        setState(() => dummyPowerManagement = enabled);
        widget.onChanged.call(
          widget.kernel.kernelEmulate
              .copyWith(dummyPowerManagement: enabled),
        );
      },
    );
  }

  Widget _buildTrimRow() {
    final trims = ConfigKernel.kernelTrims;
    return AppSegmentedRow<int>(
      title: 'SSD Trim 策略',
      description: '默认保持 -1；仅在确认 SSD 与 TRIM 不兼容时改为 0',
      options: [
        for (final trim in trims)
          AppSegmentOption<int>(trim.value, trim.title),
      ],
      selected: widget.kernel.kernelQuirks.setApfsTrimTimeout,
      onChanged: (value) => widget.onChanged.call(value),
      info: trims
          .map((trim) => '${trim.title}\n${trim.note.join('\n')}')
          .join('\n\n'),
    );
  }

  Widget _buildKernelPatchRow() {
    return AppCheckRow(
      title: 'RTC 唤醒调度修复',
      description: '修复部分主板因 RTC 唤醒计划导致的启动问题',
      info: rtcWake,
      value: rtcWakeFix,
      onChanged: (enabled) {
        setState(() => rtcWakeFix = enabled);
        final patches = widget.kernel.kernelPatchItems ?? [];
        if (enabled) {
          if (!patches.any(
              (e) => e.comment == KernelPatch.fixRTCWakeScheduling.comment)) {
            patches.add(KernelPatch.fixRTCWakeScheduling);
          }
        } else {
          patches.removeWhere(
              (e) => e.comment == KernelPatch.fixRTCWakeScheduling.comment);
        }
        widget.onChanged
            .call(widget.kernel.copyWith(kernelPatchItems: patches));
      },
    );
  }

  Widget _buildQuirksList() {
    return AppOptionList<String>(
      options: [
        for (final key in choices)
          AppOption<String>(
            value: key,
            title: key,
            description: kernelQuirkNotes[key] ?? '',
            info: kernelQuirkNotes[key] ?? '',
          ),
      ],
      selected: selectedChoices.toSet(),
      multiple: true,
      onChanged: (selected) {
        setState(() => selectedChoices = selected.toList());
        final quirksMap = {
          for (final property in choices) property: selected.contains(property),
        };
        widget.onChanged.call(KernelQuirks.fromJson(quirksMap));
      },
    );
  }
}
