import 'package:flutter/material.dart';
import 'package:oktoast/oktoast.dart';
import 'package:rapidefi/utils/config/models/device_properties/device_property_item.dart';
import 'package:rapidefi/utils/config/models/device_properties/igpu_model.dart';
import 'package:rapidefi/utils/config/models/device_properties/iigpufb_model.dart';
import 'package:rapidefi/utils/config/presets/sections/config_device_properties.dart';
import 'package:rapidefi/utils/config/support/iigpufb_service.dart';
import 'package:rapidefi/pages/shared/widgets/app_ui.dart';

/// 核显基础配置
class IgpuBase extends StatefulWidget {
  final ValueChanged onChanged;

  /// 高级属性变更回调（与 IgpuAdvance 共用同一 callback）
  final Function(Set<DevicePropertyItem>)? onDevicePropertiesChanged;

  /// 当前已选中的高级属性集合，用于合并新增条目时不覆盖已有设置
  final Set<DevicePropertyItem>? selectedDevicePropertyItems;

  final List<List<IgpuPropertyModel>> igpuModels;
  final List<IgpuPropertyModel>? selectedigpuModel;

  const IgpuBase({
    super.key,
    required this.onChanged,
    required this.igpuModels,
    this.selectedigpuModel,
    this.onDevicePropertiesChanged,
    this.selectedDevicePropertyItems,
  });

  @override
  State<IgpuBase> createState() => _IgpuBaseState();
}

class _IgpuBaseState extends State<IgpuBase> {
  // ── 模式 ───────────────────────────────────────────────────────
  bool _cpuMode = false;

  // ── 原有状态 ───────────────────────────────────────────────────
  late List<List<IgpuPropertyModel>> igpuModels = widget.igpuModels;
  late List<IgpuPropertyModel>? selectedModel = widget.selectedigpuModel;

  // ── iigpufb 状态 ───────────────────────────────────────────────
  List<IigpufbGeneration> _generations = [];
  bool _fbLoading = true;

  String? _selectedGeneration;
  IigpufbCpuEntry? _selectedCpu;

  /// 勾选的属性索引集合（对应 _selectedCpu.properties 的下标）
  Set<int> _checkedIndices = {};

  @override
  void initState() {
    super.initState();
    _loadFbData();
  }

  Future<void> _loadFbData() async {
    final gens = await IigpufbService.instance.load();
    if (mounted) {
      setState(() {
        _generations = gens;
        _fbLoading = false;
      });
    }
  }

  @override
  void didUpdateWidget(covariant IgpuBase oldWidget) {
    super.didUpdateWidget(oldWidget);
    igpuModels = widget.igpuModels;
    selectedModel = widget.selectedigpuModel;
  }

  // ── 切换模式 ───────────────────────────────────────────────────
  void _switchMode(bool cpuMode) {
    if (cpuMode == _cpuMode) return;
    setState(() {
      _cpuMode = cpuMode;
      if (!cpuMode) {
        _selectedGeneration = null;
        _selectedCpu = null;
        _checkedIndices = {};
      } else {
        selectedModel = null;
        widget.onChanged.call(null);
      }
    });
  }

  // ── 选代数 ─────────────────────────────────────────────────────
  void _onGenerationChanged(String? gen) {
    setState(() {
      _selectedGeneration = gen;
      _selectedCpu = null;
      _checkedIndices = {};
    });
  }

  // ── 选 CPU 型号 ────────────────────────────────────────────────
  void _onCpuChanged(IigpufbCpuEntry? cpu) {
    if (cpu == null) return;
    setState(() {
      _selectedCpu = cpu;
      // 默认全部勾选
      _checkedIndices =
          Set<int>.from(List.generate(cpu.properties.length, (i) => i));
    });
    // 选中 CPU 后立即应用，并提示
    _applySelected();
  }

  // ── 全选 / 全不选 ──────────────────────────────────────────────
  void _toggleAll(bool selectAll) {
    if (_selectedCpu == null) return;
    setState(() {
      _checkedIndices = selectAll
          ? Set<int>.from(
              List.generate(_selectedCpu!.properties.length, (i) => i))
          : {};
    });
    _applySelected(silent: true);
  }

  // ── 切换单个属性勾选 ───────────────────────────────────────────
  void _toggleIndex(int idx) {
    setState(() {
      if (_checkedIndices.contains(idx)) {
        _checkedIndices.remove(idx);
      } else {
        _checkedIndices.add(idx);
      }
    });
    _applySelected(silent: true);
  }

  // ── 应用选中条目 ───────────────────────────────────────────────
  void _applySelected({bool silent = false}) {
    final cpu = _selectedCpu;
    if (cpu == null || _checkedIndices.isEmpty) return;

    // 以现有高级属性为基础，按 key 做 Map 便于合并
    final merged = <String, DevicePropertyItem>{
      for (final item in widget.selectedDevicePropertyItems ?? {})
        if (item.key != null) item.key!: item,
    };

    // 将勾选的属性写入（同 key 覆盖，新 key 追加）
    for (final idx in _checkedIndices) {
      final prop = cpu.properties[idx];
      merged[prop.key] = DevicePropertyItem(
        key: prop.key,
        dataType: prop.dataType,
        value: prop.value,
        comment: '来自 ${cpu.cpuModel} (${cpu.igpuName})',
        display: true,
      );
    }

    widget.onDevicePropertiesChanged?.call(merged.values.toSet());

    if (!silent) {
      showToast(
        '已从 ${cpu.cpuModel} 加载 ${cpu.igpuName} 核显配置，写入 ${_checkedIndices.length} 项属性',
        duration: const Duration(seconds: 3),
      );
    }
  }

  // ============================================================
  //  UI 构建
  // ============================================================

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildSchemeSelector(context),
        if (_cpuMode) ...[
          const SizedBox(height: 10),
          _buildCpuSelectorSection(context),
        ],
      ],
    );
  }

  // ── 核显方案下拉 ──────────────────────────────────────────────
  Widget _buildSchemeSelector(BuildContext context) {
    final choices = igpuModels
        .map((e) => e.first.propertyItems.first.comment ?? '')
        .toList();
    final selectedChoice = _selectedPresetChoice();
    final items = <String, String>{};
    for (var i = 0; i < choices.length; i++) {
      items[choices[i]] = _presetLabel(igpuModels[i]);
    }

    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: DropdownButtonFormField<String>(
            key: ValueKey('${_cpuMode}_$selectedChoice'),
            initialValue: _cpuMode
                ? '__cpu__'
                : (items.containsKey(selectedChoice) ? selectedChoice : null),
            isExpanded: true,
            decoration: const InputDecoration(
              labelText: '核显方案',
              isDense: true,
              border: OutlineInputBorder(),
              contentPadding:
                  EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            ),
            hint: const Text('选择与平台对应的核显方案'),
            items: [
              for (final entry in items.entries)
                DropdownMenuItem<String>(
                  value: entry.key,
                  child: Text(
                    entry.value,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              const DropdownMenuItem<String>(
                value: '__cpu__',
                child: Text('按 CPU 型号加载…'),
              ),
            ],
            onChanged: (value) {
              if (value == null) return;
              if (value == '__cpu__') {
                _switchMode(true);
                return;
              }
              _switchMode(false);
              final selected = igpuModels.firstWhere(
                (e) => e.first.propertyItems.first.comment == value,
                orElse: () => const [],
              );
              setState(() => selectedModel = selected.isEmpty ? null : selected);
              widget.onChanged.call(selectedModel);
            },
          ),
        ),
        const SizedBox(width: 6),
        const InfoDot(
          message: '选择与你的核显平台 ID 对应的方案；选择后会自动写入 DeviceProperties。'
              '需要更细的属性、接口或 EDID 时，使用下方的按钮。',
          size: 14,
        ),
      ],
    );
  }

  String _presetLabel(List<IgpuPropertyModel> model) {
    final comment = model.first.propertyItems.first.comment ?? '';
    final lines = comment
        .split('\n')
        .map((line) => line.trim())
        .where((line) => line.isNotEmpty)
        .toList();
    if (lines.isEmpty) return '未命名方案';
    final first = lines.first;
    final second = lines.length > 1 ? lines[1] : '';
    return second.isEmpty ? first : '$first · $second';
  }

  String _selectedPresetChoice() {
    final selected = selectedModel;
    if (selected == null || selected.isEmpty) return '';

    for (final mode in igpuModels) {
      final matches = mode.every((expectedDevice) => selected.any(
            (device) =>
                (device.pciPath == expectedDevice.pciPath ||
                    expectedDevice.pciPath == ConfigDp.pciPath) &&
                expectedDevice.propertyItems.every((expected) =>
                    device.propertyItems.any((item) =>
                        item.key == expected.key &&
                        item.dataType == expected.dataType &&
                        item.value?.toUpperCase() ==
                            expected.value?.toUpperCase())),
          ));
      if (matches) return mode.first.propertyItems.first.comment ?? '';
    }
    return '';
  }

  // ── CPU 选择面板 ──────────────────────────────────────────────
  Widget _buildCpuSelectorSection(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: colorScheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  '按 CPU 型号加载核显配置',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                ),
              ),
              TextButton(
                onPressed: () => _switchMode(false),
                child: const Text('返回预设'),
              ),
            ],
          ),
          if (_selectedCpu != null)
            Text(
              '已选：${_selectedCpu!.cpuModel}  ${_selectedCpu!.igpuName}',
              style: TextStyle(fontSize: 12, color: colorScheme.primary),
            )
          else
            Text(
              '选择 CPU 代数和型号，再勾选要应用的属性',
              style: TextStyle(
                fontSize: 12,
                color: colorScheme.onSurfaceVariant,
              ),
            ),
          const SizedBox(height: 6),
          if (_fbLoading)
            const Padding(
              padding: EdgeInsets.all(16),
              child: Center(child: CircularProgressIndicator()),
            )
          else ...[
            _buildDropdownRow(context),
            if (_selectedCpu != null) ...[
              const SizedBox(height: 8),
              _buildPreviewRow(context),
              const SizedBox(height: 8),
              _buildPropertyChecklist(context),
            ],
          ],
        ],
      ),
    );
  }

  // ── 两个下拉 ──────────────────────────────────────────────────
  Widget _buildDropdownRow(BuildContext context) {
    final genNames = _generations.map((g) => g.name).toList();
    final currentGen =
        _generations.where((g) => g.name == _selectedGeneration).firstOrNull;
    final cpuList = currentGen?.cpus ?? <IigpufbCpuEntry>[];

    return Wrap(
      spacing: 12,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        // CPU 代数
        SizedBox(
          width: 230,
          child: DropdownButtonFormField<String>(
            initialValue: _selectedGeneration,
            isExpanded: true,
            decoration: const InputDecoration(
              labelText: 'CPU 代数',
              border: OutlineInputBorder(),
              contentPadding:
                  EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              isDense: true,
            ),
            hint: const Text('选择代数'),
            items: genNames
                .map((g) => DropdownMenuItem(value: g, child: Text(g)))
                .toList(),
            onChanged: _onGenerationChanged,
          ),
        ),
        // CPU 型号
        SizedBox(
          width: 260,
          child: DropdownButtonFormField<IigpufbCpuEntry>(
            initialValue: _selectedCpu,
            isExpanded: true,
            decoration: InputDecoration(
              labelText: 'CPU 型号',
              border: const OutlineInputBorder(),
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              isDense: true,
              enabled: cpuList.isNotEmpty,
            ),
            hint: const Text('选择 CPU'),
            items: cpuList
                .map((cpu) => DropdownMenuItem(
                      value: cpu,
                      child: Text(
                        cpu.cpuModel,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ))
                .toList(),
            onChanged: cpuList.isEmpty ? null : _onCpuChanged,
          ),
        ),
      ],
    );
  }

  // ── 关键信息预览行 ─────────────────────────────────────────────
  Widget _buildPreviewRow(BuildContext context) {
    final cpu = _selectedCpu!;
    final colorScheme = Theme.of(context).colorScheme;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.4),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Wrap(
        spacing: 24,
        runSpacing: 4,
        children: [
          _previewItem('核显', cpu.igpuName, colorScheme),
          if (cpu.platformId != null)
            _previewItem(
              cpu.platformIdKey ?? 'platform-id',
              cpu.platformId!,
              colorScheme,
            ),
          _previewItem('型号', cpu.modelName, colorScheme),
          if (cpu.note != null)
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '备注',
                  style: TextStyle(
                    fontSize: 12,
                    color: colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(width: 2),
                InfoDot(message: cpu.note!, size: 13),
              ],
            ),
        ],
      ),
    );
  }

  Widget _previewItem(
    String label,
    String value,
    ColorScheme cs, {
    Color? valueColor,
  }) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          '$label: ',
          style: TextStyle(
            fontSize: 12,
            color: cs.onSurfaceVariant,
            fontWeight: FontWeight.w500,
          ),
        ),
        Text(
          value,
          style: TextStyle(
            fontSize: 12,
            color: valueColor ?? cs.primary,
            fontFamily: 'monospace',
          ),
        ),
      ],
    );
  }

  // ── 属性勾选列表 ──────────────────────────────────────────────
  Widget _buildPropertyChecklist(BuildContext context) {
    final cpu = _selectedCpu!;
    final props = cpu.properties;
    final allSelected = _checkedIndices.length == props.length;
    final noneSelected = _checkedIndices.isEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // 全选 / 全不选 标题行
        InkWell(
          onTap: () => _toggleAll(!allSelected),
          borderRadius: BorderRadius.circular(4),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Row(
              children: [
                Checkbox(
                  tristate: true,
                  value: allSelected
                      ? true
                      : noneSelected
                          ? false
                          : null,
                  onChanged: (v) => _toggleAll(v == true),
                ),
                const Text(
                  '选择要应用的属性',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                ),
                const SizedBox(width: 8),
                Text(
                  '(${_checkedIndices.length}/${props.length} 已选)',
                  style: const TextStyle(fontSize: 12, color: Colors.grey),
                ),
              ],
            ),
          ),
        ),
        const Divider(height: 4),
        // 属性条目
        ...props.asMap().entries.map((entry) {
          final idx = entry.key;
          final prop = entry.value;
          return _buildPropertyRow(
              idx, prop, _checkedIndices.contains(idx), context);
        }),
      ],
    );
  }

  Widget _buildPropertyRow(
    int idx,
    IigpufbProperty prop,
    bool checked,
    BuildContext context,
  ) {
    final colorScheme = Theme.of(context).colorScheme;
    final isData = prop.dataType == 'data';

    return InkWell(
      onTap: () => _toggleIndex(idx),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
        decoration: BoxDecoration(
          color: checked
              ? colorScheme.primaryContainer.withValues(alpha: 0.25)
              : null,
          borderRadius: BorderRadius.circular(4),
        ),
        child: Row(
          children: [
            Checkbox(
              value: checked,
              onChanged: (_) => _toggleIndex(idx),
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              visualDensity: VisualDensity.compact,
            ),
            // key 名
            SizedBox(
              width: 220,
              child: Text(
                prop.key,
                style: TextStyle(
                  fontSize: 12,
                  fontFamily: 'monospace',
                  color: checked ? colorScheme.primary : colorScheme.onSurface,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            // 类型徽章
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
              decoration: BoxDecoration(
                color: isData
                    ? Colors.blue.withValues(alpha: 0.15)
                    : Colors.green.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(3),
              ),
              child: Text(
                prop.dataType.toUpperCase(),
                style: TextStyle(
                  fontSize: 10,
                  color: isData ? Colors.blue : Colors.green,
                ),
              ),
            ),
            const SizedBox(width: 8),
            // 值
            Expanded(
              child: Text(
                prop.value,
                style: const TextStyle(fontSize: 12, fontFamily: 'monospace'),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
