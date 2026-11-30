import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:quickefi/utils/config/models/kernel/kernel_kext.dart';
import 'package:quickefi/utils/config/presets/sections/config_kernel.dart';
import 'package:quickefi/utils/config/services/apple_alc_resolver.dart';
import 'package:quickefi/widgets/flutter_picker/flutter_picker.dart';
import 'package:quickefi/widgets/number_input.dart';

import 'package:quickefi/pages/shared/widgets/app_ui.dart';
import 'package:quickefi/pages/shared/widgets/custom_textfield.dart';
import 'package:quickefi/pages/shared/widgets/kext_select_dropdown.dart';
import 'package:quickefi/pages/shared/widgets/tip_switch.dart';

class SoundWidget extends StatefulWidget {
  final Function(KernelKext?, String, List<Object>?)? onChanged;
  final List<Object>? alcidPickerSelection;
  final KernelKext? soundDriverType;
  final String? hpet;
  final bool isTahoeOrNewer;
  final bool simpleHdaEnabled;
  final bool tglDmicSelected;
  final bool showTglDmic;
  final ValueChanged<bool>? onSimpleHdaChanged;
  final ValueChanged<bool>? onTglDmicChanged;

  const SoundWidget({
    super.key,
    this.onChanged,
    this.alcidPickerSelection,
    this.hpet,
    this.soundDriverType,
    this.isTahoeOrNewer = false,
    this.simpleHdaEnabled = true,
    this.tglDmicSelected = false,
    this.showTglDmic = false,
    this.onSimpleHdaChanged,
    this.onTglDmicChanged,
  });

  @override
  State<SoundWidget> createState() => _SoundWidgetState();
}

class _SoundWidgetState extends State<SoundWidget> {
  static const String _defaultHpetPath = r'\_SB.PCI0.LPCB.HPET';

  late KernelKext? soundDriverType = widget.soundDriverType;
  late String hpet = widget.hpet ?? '';
  late final TextEditingController _controller = TextEditingController(
    text: hpet.isEmpty ? _defaultHpetPath : hpet,
  );
  final FocusNode _focusNode = FocusNode();
  List<Object>? _lastPickerSelection;

  final String tip = r'''
  常见HPET路径:
  \_SB.PCI0.LPCB.HPET
  \_SB.PCI0.LPC.HPET
  \_SB.PCI0.HPET
  此选项用于修复部分声卡IRQ问题!注意:如果你的声卡没有IRQ问题,请不要使用此功能!!!
  ''';

  @override
  void initState() {
    super.initState();
    _lastPickerSelection = widget.alcidPickerSelection;
    _focusNode.addListener(() {
      if (!_focusNode.hasFocus) {
        _emitChanged();
      }
    });
  }

  @override
  void didUpdateWidget(covariant SoundWidget oldWidget) {
    super.didUpdateWidget(oldWidget);

    if (oldWidget.soundDriverType != widget.soundDriverType) {
      soundDriverType = widget.soundDriverType;
    }

    if (oldWidget.alcidPickerSelection != widget.alcidPickerSelection) {
      _lastPickerSelection = widget.alcidPickerSelection;
    }

    if (oldWidget.hpet != widget.hpet) {
      hpet = widget.hpet ?? '';
      final text = hpet.isEmpty ? _defaultHpetPath : hpet;
      if (_controller.text != text) {
        _controller.text = text;
      }
    }
  }

  @override
  void dispose() {
    _focusNode.dispose();
    _controller.dispose();
    super.dispose();
  }

  int get _selectedLayoutId {
    final selection = _lastPickerSelection;
    if (selection != null && selection.length >= 3) {
      final value = selection[2];
      if (value is int) return value;
      if (value is num) return value.toInt();
      final parsed = int.tryParse(value.toString());
      if (parsed != null) return parsed;
    }
    return 1;
  }

  bool get _enableHpetPatch => hpet.trim().isNotEmpty;

  List<Object> _selectionWithLayoutId(int layoutId) {
    final selection = _lastPickerSelection;
    if (selection != null && selection.length == 3) {
      return [selection[0], selection[1], layoutId];
    }
    return ['', '', layoutId];
  }

  void _emitChanged() {
    widget.onChanged?.call(
      soundDriverType,
      _enableHpetPatch ? hpet : '',
      _lastPickerSelection,
    );
  }

  Widget configalcid() {
    final isDarkMode = Theme.of(context).brightness == Brightness.dark;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'ALC布局ID:',
                ),
                IncrementalInput(
                  number: _selectedLayoutId,
                  onChanged: (number) {
                    _lastPickerSelection = _selectionWithLayoutId(number);
                    _emitChanged();
                  },
                ),
                const SizedBox(
                  width: 10,
                ),
                ActionChip(
                  backgroundColor:
                      isDarkMode ? Colors.grey[850] : Colors.grey[50],
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  label: const Text(
                    "查询布局ID",
                  ),
                  onPressed: () {
                    showPickerModal(context);
                  },
                ),
              ],
            ),
            const SizedBox(height: 6),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'HPET 路径:',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                ),
                const SizedBox(width: 2),
                InfoDot(message: tip, size: 13),
              ],
            ),
            const SizedBox(height: 4),
            Row(
              children: [
                SizedBox(
                  width: 290,
                  child: CustomTextField(
                    controller: _controller,
                    focusNode: _focusNode,
                    minWidth: 260,
                    maxWidth: 360,
                    expandWidth: true,
                    adaptiveWidth: false,
                    style: const TextStyle(fontSize: 12),
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(
                        RegExp(r'[a-zA-Z0-9_\\.]'),
                      ),
                    ],
                    keyboardType: TextInputType.text,
                    enabled: _enableHpetPatch,
                    onChanged: (value, _) {
                      hpet = value;
                    },
                  ),
                ),
                const SizedBox(width: 10),
                TipSwitch(
                  tip: tip,
                  title: '修复IRQ',
                  checked: _enableHpetPatch,
                  onChanged: (value) {
                    setState(() {
                      if (value) {
                        hpet = _controller.text.trim().isEmpty
                            ? _defaultHpetPath
                            : _controller.text.trim();
                        _controller.text = hpet;
                      } else {
                        hpet = '';
                        _controller.text = _defaultHpetPath;
                      }
                    });
                    _emitChanged();
                  },
                ),
              ],
            ),
          ],
        ),
      );
  }

  void showPickerModal(BuildContext context) {
    final isDarkMode = Theme.of(context).brightness == Brightness.dark;
    final selecteds = AppleALCResolver.findAlcidPositionBySelection(
      _lastPickerSelection,
      _selectedLayoutId,
    );
    final data = AppleALCResolver.loadPickerData();
    Picker(
      containerColor: Colors.transparent,
      title: Column(
        spacing: 5,
        children: [
          Text(
            "选择声卡布局ID(数据库:${AppleALCResolver.published} v${AppleALCResolver.version})",
            style: TextStyle(
              fontSize: 20,
              color: Theme.of(context).colorScheme.primary,
            ),
          ),
          Text(
            "(鼠标滑轮选择后,点击确定即可)",
            style: TextStyle(
              fontSize: 14,
              color: Colors.grey[600],
            ),
          ),
        ],
      ),
      adapter: PickerDataAdapter(pickerData: data),
      selecteds: selecteds,
      changeToFirst: true,
      hideHeader: true,
      textScaler: const TextScaler.linear(0.6),
      columnFlex: const [2, 2, 1],
      onConfirm: (Picker picker, List value) {
        final values = picker.getSelectedValues();
        _lastPickerSelection = AppleALCResolver.selectionFromPickerValues(
          values,
        );
        setState(() {});
        _emitChanged();
      },
    ).showDialog(
      this.context,
      barrierDismissible: false,
      backgroundColor: isDarkMode ? Colors.grey[900] : Colors.grey[50],
      builder: (context, pickerWidget) {
        return pickerWidget;
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final soundChoices = [ConfigKernel.AppleALC, ConfigKernel.VoodooHDA];
    final isAppleALC =
        soundDriverType?.bundlePath == ConfigKernel.AppleALC.bundlePath;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 10,
      children: [
        KextSelectDropdown(
          label: '声卡驱动',
          options: soundChoices,
          selected: soundDriverType,
          allowNone: true,
          info: 'AppleALC：仿冒内置声卡，优先选择，需要匹配的 ALC 布局 ID。\n'
              'VoodooHDA：万能声卡，仅引导加载；Big Sur 11.2.3 以下可直接使用，'
              '更高版本需注入系统内核扩展。',
          labelBuilder: (kext) =>
              kext.bundlePath == ConfigKernel.AppleALC.bundlePath
                  ? 'AppleALC（仿冒内置声卡）'
                  : kext.bundlePath == ConfigKernel.VoodooHDA.bundlePath
                      ? 'VoodooHDA（万能声卡）'
                      : kext.bundlePath,
          onChanged: (kext) {
            setState(() => soundDriverType = kext);
            _emitChanged();
          },
        ),
        if (isAppleALC) configalcid(),
        if (isAppleALC && widget.isTahoeOrNewer)
          _buildSupplementCard(
            context,
            children: [
              _buildToggleRow(
                context,
                title: '使用 SimpleHDA 恢复原版 AppleHDA',
                subtitle: 'Tahoe 已移除 AppleHDA，开启后自动加载 SimpleHDA.kext；'
                    '需要开启 DisableLinkeditJettison 并移除 OCLP 音频根补丁。',
                value: widget.simpleHdaEnabled,
                onChanged: widget.onSimpleHdaChanged,
              ),
            ],
          ),
        if (widget.showTglDmic)
          _buildSupplementCard(
            context,
            children: [
              _buildToggleRow(
                context,
                title: '内建麦克风 (TGLDmic)',
                subtitle: '适用于 Intel 10/11 代笔记本的内置数字麦克风；'
                    '自动添加 -tgldmiclilu，需要 Lilu 与 AppleALC（Tahoe 还需 SimpleHDA）。',
                value: widget.tglDmicSelected,
                onChanged: widget.onTglDmicChanged,
              ),
            ],
          ),
      ],
    );
  }

  Widget _buildSupplementCard(
    BuildContext context, {
    required List<Widget> children,
  }) {
    final theme = Theme.of(context);
    return Container(
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: theme.dividerColor.withValues(alpha: 0.5)),
      ),
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            '附加驱动',
            style: theme.textTheme.labelMedium?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 6),
          ...children,
        ],
      ),
    );
  }

  Widget _buildToggleRow(
    BuildContext context, {
    required String title,
    required String subtitle,
    required bool value,
    required ValueChanged<bool>? onChanged,
  }) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Switch(
            value: value,
            onChanged: onChanged,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        title,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    const SizedBox(width: 3),
                    InfoDot(message: subtitle, size: 13),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
