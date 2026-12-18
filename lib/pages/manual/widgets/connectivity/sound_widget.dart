import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:quickefi/utils/app_design.dart';
import 'package:quickefi/utils/config/models/kernel/kernel_kext.dart';
import 'package:quickefi/utils/config/presets/sections/config_kernel.dart';
import 'package:quickefi/utils/config/services/apple_alc_resolver.dart';
import 'package:quickefi/widgets/flutter_picker/flutter_picker.dart';
import 'package:quickefi/widgets/number_input.dart';

import 'package:quickefi/pages/shared/widgets/app_card.dart';
import 'package:quickefi/pages/shared/widgets/custom_textfield.dart';
import 'package:quickefi/pages/shared/widgets/setting_controls.dart';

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

  List<int> _inlineLayouts() {
    final selection = _lastPickerSelection;
    if (selection == null || selection.length != 3) return const [];
    final codec = selection[1];
    if (codec is! String || codec.trim().isEmpty) return const [];
    try {
      return AppleALCResolver.findLayoutsByCodecSync(codec);
    } catch (_) {
      return const [];
    }
  }

  Widget _buildInlineLayoutDropdown() {
    final layouts = _inlineLayouts();
    if (layouts.isEmpty) return const SizedBox.shrink();
    final selection = _lastPickerSelection!;
    final value = layouts.contains(_selectedLayoutId)
        ? _selectedLayoutId
        : null;
    return SizedBox(
      width: 112,
      child: DropdownButtonFormField<int>(
        initialValue: value,
        isDense: true,
        decoration: const InputDecoration(
          labelText: '布局',
          isDense: true,
          contentPadding: EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        ),
        items: [
          for (final id in layouts)
            DropdownMenuItem<int>(value: id, child: Text('$id')),
        ],
        onChanged: (id) {
          if (id == null) return;
          _lastPickerSelection = [
            selection[0],
            selection[1],
            id,
          ];
          setState(() {});
          _emitChanged();
        },
      ),
    );
  }

  Widget configalcid() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppControlRow(
          title: 'ALC 布局 ID',
          description: '按声卡芯片选择对应布局；不确定时可用右侧查询',
          info: '不同布局 ID 对应不同输出端口组合，选错可能出现无声或插孔失效。',
          control: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _buildInlineLayoutDropdown(),
              const SizedBox(width: AppSpacing.sm),
              IncrementalInput(
                number: _selectedLayoutId,
                onChanged: (number) {
                  _lastPickerSelection = _selectionWithLayoutId(number);
                  _emitChanged();
                },
              ),
              const SizedBox(width: AppSpacing.sm),
              OutlinedButton.icon(
                onPressed: () => showPickerModal(context),
                icon: const Icon(Icons.search_rounded, size: 16),
                label: const Text('查询布局ID'),
              ),
            ],
          ),
        ),
        AppSwitchRow(
          title: '修复IRQ',
          description: '部分声卡需要指定 HPET 路径修复 IRQ；没有 IRQ 问题不要开启',
          info: tip,
          value: _enableHpetPatch,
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
        AppControlRow(
          title: 'HPET 路径',
          info: tip,
          enabled: _enableHpetPatch,
          control: SizedBox(
            width: 290,
            child: CustomTextField(
              controller: _controller,
              focusNode: _focusNode,
              minWidth: 260,
              maxWidth: 360,
              expandWidth: true,
              adaptiveWidth: false,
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
        ),
      ],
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
            style: Theme.of(context).textTheme.titleLarge?.copyWith(
              color: Theme.of(context).colorScheme.primary,
            ),
          ),
          Text(
            "(鼠标滑轮选择后,点击确定即可)",
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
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
    final soundChoices = [
      ConfigKernel.AppleALC,
      ConfigKernel.VoodooHDA,
      ConfigKernel.OpenHDA,
    ];
    final isAppleALC =
        soundDriverType?.bundlePath == ConfigKernel.AppleALC.bundlePath;
    final isOpenHDA =
        soundDriverType?.bundlePath == ConfigKernel.OpenHDA.bundlePath;
    final supplements = <Widget>[
      if (isAppleALC && widget.isTahoeOrNewer)
        AppSwitchRow(
          title: '使用 SimpleHDA 恢复原版 AppleHDA',
          description: 'Tahoe 已移除 AppleHDA；需开启 DisableLinkeditJettison 并移除 OCLP 音频根补丁',
          value: widget.simpleHdaEnabled,
          onChanged: widget.onSimpleHdaChanged,
        ),
      if (widget.showTglDmic && !isOpenHDA)
        AppSwitchRow(
          title: '内建麦克风（TGLDmic）',
          description: 'Intel 10/11 代笔记本内置数字麦克风；自动添加 -tgldmiclilu，需 Lilu 与 AppleALC',
          value: widget.tglDmicSelected,
          onChanged: widget.onTglDmicChanged,
        ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.sm,
      children: [
        AppDropdownRow<KernelKext>(
          title: '声卡驱动',
          description: 'AppleALC 仿冒内置声卡；VoodooHDA 万能声卡仅引导加载；OpenHDA 为 Tahoe 原生替代方案',
          info: 'AppleALC：仿冒内置声卡，优先选择，需要匹配的 ALC 布局 ID。\n'
              'VoodooHDA：万能声卡，仅引导加载；Big Sur 11.2.3 以下可直接使用，'
              '更高版本需注入系统内核扩展。\n'
              'OpenHDA：纯 IOAudioFamily 通用 HD Audio 驱动，仅适用于 macOS 26 (Tahoe) x86_64，'
              '无需 Lilu/AppleALC，与 AppleALC/VoodooHDA/SimpleHDA/TGLDmic 互斥。',
          hint: '不添加',
          value: soundDriverType,
          items: soundChoices,
          labelBuilder: (kext) {
            if (kext.bundlePath == ConfigKernel.AppleALC.bundlePath) {
              return 'AppleALC（仿冒内置声卡）';
            }
            if (kext.bundlePath == ConfigKernel.OpenHDA.bundlePath) {
              return 'OpenHDA（通用 HD Audio，Tahoe）';
            }
            return 'VoodooHDA（万能声卡）';
          },
          onChanged: (kext) {
            setState(() => soundDriverType = kext);
            _emitChanged();
          },
        ),
        if (isAppleALC) configalcid(),
        if (supplements.isNotEmpty)
          AppSubPanel(
            padding: EdgeInsets.zero,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppLayout.rowHorizontalPadding,
                    AppSpacing.sm + 2,
                    AppLayout.rowHorizontalPadding,
                    0,
                  ),
                  child: Text(
                    '附加驱动',
                    style: Theme.of(context).textTheme.labelMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                  ),
                ),
                ...supplements,
                const SizedBox(height: AppSpacing.xs),
              ],
            ),
          ),
      ],
    );
  }
}
