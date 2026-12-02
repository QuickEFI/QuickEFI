import 'package:flutter/material.dart';
import 'package:oktoast/oktoast.dart';
import 'package:quickefi/utils/app_design.dart';
import 'package:quickefi/utils/config/models/motherboard/mbconf_model.dart';
import 'package:quickefi/utils/config/support/mbconf_service.dart';

/// 主板型号选择 + 可勾选条目应用。
///
/// 作为「预设」页的内容直接放在页面统一卡片里，不再自己套一层卡片：
/// 四个下拉在顶部一行，下面用可换行的分类标签切换要查看的配置项。
class MotherboardSelectorWidget extends StatefulWidget {
  const MotherboardSelectorWidget({super.key, this.onApply});

  final Function(List<MbConfSelectableItem> selected)? onApply;

  @override
  State<MotherboardSelectorWidget> createState() =>
      _MotherboardSelectorWidgetState();
}

class _MotherboardSelectorWidgetState extends State<MotherboardSelectorWidget> {
  List<MbConfPlatform> _platforms = [];
  bool _navLoading = true;

  String? _cpuVendor;
  String? _selPlatform;
  String? _selVendor;
  String? _selModel;

  MbConfEntry? _entry;
  bool _entryLoading = false;
  Set<int> _checked = {};
  MbItemCategory? _category;

  @override
  void initState() {
    super.initState();
    _loadNav();
  }

  Future<void> _loadNav() async {
    final nav = await MbConfService.instance.loadNav();
    if (mounted) {
      setState(() {
        _platforms = nav;
        _navLoading = false;
      });
    }
  }

  Future<void> _loadEntry() async {
    if (_selPlatform == null || _selVendor == null || _selModel == null) return;
    setState(() => _entryLoading = true);
    final entry = await MbConfService.instance
        .getEntry(_selPlatform!, _selVendor!, _selModel!);
    if (mounted) {
      final categories = _categoriesOf(entry);
      setState(() {
        _entry = entry;
        _entryLoading = false;
        _checked = Set<int>.from(
          List.generate(entry?.items.length ?? 0, (i) => i),
        );
        _category = categories.firstOrNull;
      });
    }
  }

  List<MbItemCategory> _categoriesOf(MbConfEntry? entry) {
    if (entry == null) return const [];
    final seen = <MbItemCategory>{};
    final result = <MbItemCategory>[];
    for (final item in entry.items) {
      if (seen.add(item.category)) result.add(item.category);
    }
    return result;
  }

  List<MbConfPlatform> get _filteredPlatforms => _cpuVendor == null
      ? _platforms
      : _platforms
          .where(
            (p) => p.name.toLowerCase().startsWith(
                  _cpuVendor == 'AMD' ? 'amd' : 'intel',
                ),
          )
          .toList();

  void _onCpuVendorChanged(String? v) {
    setState(() {
      _cpuVendor = v;
      _selPlatform = null;
      _selVendor = null;
      _selModel = null;
      _entry = null;
      _checked = {};
      _category = null;
    });
  }

  void _onPlatformChanged(String? v) {
    setState(() {
      _selPlatform = v;
      _selVendor = null;
      _selModel = null;
      _entry = null;
      _checked = {};
      _category = null;
    });
    // 该平台没有预设时给出提示，避免品牌/型号区域一片空白。
    final platform = _platforms.where((item) => item.name == v).firstOrNull;
    if (platform == null || platform.vendors.isEmpty) {
      showToast('该平台暂无主板预设，可直接使用平台默认配置');
    }
  }

  void _onVendorChanged(String? v) => setState(() {
        _selVendor = v;
        _selModel = null;
        _entry = null;
        _checked = {};
        _category = null;
      });

  void _onModelChanged(String? v) {
    setState(() {
      _selModel = v;
      _entry = null;
      _checked = {};
      _category = null;
    });
    if (v != null) _loadEntry();
  }

  void _toggleAll(bool select) {
    if (_entry == null) return;
    setState(() {
      _checked = select
          ? Set<int>.from(List.generate(_entry!.items.length, (i) => i))
          : {};
    });
  }

  void _apply() {
    if (_entry == null || _checked.isEmpty) return;
    final selected = _checked.map((i) => _entry!.items[i]).toList();
    widget.onApply?.call(selected);
    showToast(
      '已从 $_selModel 应用 ${selected.length} 项配置',
      duration: const Duration(seconds: 3),
    );
  }

  // ─────────────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    final vendorList =
        _platforms.where((p) => p.name == _selPlatform).firstOrNull?.vendors ??
            [];
    final modelList =
        vendorList.where((v) => v.name == _selVendor).firstOrNull?.models ?? [];
    final categories = _categoriesOf(_entry);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildSummaryRow(context),
        const SizedBox(height: AppSpacing.md),
        if (_navLoading)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: AppSpacing.xl),
            child: Center(
              child: SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ),
          )
        else
          Wrap(
            spacing: AppSpacing.md,
            runSpacing: AppSpacing.sm + 2,
            crossAxisAlignment: WrapCrossAlignment.end,
            children: [
              _PresetDropdown(
                label: 'CPU 厂商',
                width: 120,
                value: _cpuVendor,
                hint: '请选择',
                items: const ['Intel', 'AMD'],
                labelBuilder: (value) => value,
                onChanged: _onCpuVendorChanged,
              ),
              _PresetDropdown(
                label: '平台代数',
                width: 260,
                value: _selPlatform,
                hint: '请选择',
                items: _filteredPlatforms.map((p) => p.name).toList(),
                labelBuilder: (value) => value,
                onChanged:
                    _filteredPlatforms.isEmpty ? null : _onPlatformChanged,
              ),
              _PresetDropdown(
                label: '品牌',
                width: 150,
                value: _selVendor,
                hint: '请选择',
                items: vendorList.map((v) => v.name).toList(),
                labelBuilder: (value) => value,
                onChanged: vendorList.isEmpty ? null : _onVendorChanged,
              ),
              _PresetDropdown(
                label: '主板型号',
                width: 300,
                value: _selModel,
                hint: '请选择',
                items: modelList,
                labelBuilder: (value) => value,
                onChanged: modelList.isEmpty ? null : _onModelChanged,
              ),
            ],
          ),
        if (_entry != null || _entryLoading) ...[
          const SizedBox(height: AppSpacing.md),
          Divider(height: 1, color: AppPalette.of(context).hairline),
          const SizedBox(height: AppSpacing.md),
          if (_entryLoading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: AppSpacing.xl),
              child: Center(
                child: SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
            )
          else ...[
            _buildSelectAllRow(context),
            const SizedBox(height: AppSpacing.sm + 2),
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.sm,
              children: [
                for (final category in categories)
                  _CategoryChip(
                    label: _catLabel(category),
                    count: _entry!.items
                        .where((item) => item.category == category)
                        .length,
                    selected: _category == category,
                    onTap: () => setState(() => _category = category),
                  ),
              ],
            ),
            const SizedBox(height: AppSpacing.sm + 2),
            _buildItemList(context),
            const SizedBox(height: AppSpacing.md),
            _buildApplyBar(context),
          ],
        ],
      ],
    );
  }

  Widget _buildSummaryRow(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);
    return Row(
      children: [
        Icon(
          Icons.tune_rounded,
          size: 16,
          color: theme.colorScheme.onSurfaceVariant,
        ),
        const SizedBox(width: AppSpacing.sm),
        Expanded(
          child: Text(
            _selModel != null ? '已选：$_selModel' : '选择平台代数、品牌与主板型号',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodySmall?.copyWith(
              color: _selModel != null
                  ? palette.accentStrong
                  : theme.colorScheme.onSurfaceVariant,
              fontWeight: _selModel != null ? FontWeight.w600 : null,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildSelectAllRow(BuildContext context) {
    final theme = Theme.of(context);
    final items = _entry!.items;
    final allSelected = _checked.length == items.length;
    final noneSelected = _checked.isEmpty;

    return InkWell(
      onTap: () => _toggleAll(!allSelected),
      borderRadius: BorderRadius.circular(AppRadius.xs),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(
          children: [
            Checkbox(
              tristate: true,
              value: allSelected ? true : noneSelected ? false : null,
              onChanged: (value) => _toggleAll(value == true),
              visualDensity: VisualDensity.compact,
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            const SizedBox(width: AppSpacing.sm),
            Text(
              '全选 / 全不选',
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            Text(
              '(${_checked.length}/${items.length} 已选)',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildItemList(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);
    final indices = <int>[
      for (var i = 0; i < _entry!.items.length; i++)
        if (_entry!.items[i].category == _category) i,
    ];

    // 列表高度跟随窗口，让预设卡片基本填满页面，避免下方空一大截。
    final listHeight =
        (MediaQuery.sizeOf(context).height * 0.45).clamp(280.0, 520.0);

    return Container(
      height: listHeight,
      decoration: BoxDecoration(
        color: palette.surfaceMuted.withValues(
          alpha: palette.isDark ? 0.16 : 0.24,
        ),
        borderRadius: BorderRadius.circular(AppRadius.sm),
        border: Border.all(color: palette.hairline),
      ),
      clipBehavior: Clip.antiAlias,
      child: indices.isEmpty
          ? Center(
              child: Text(
                '该分类没有可应用的配置项',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            )
          : ListView.separated(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.sm + 2,
                vertical: AppSpacing.sm,
              ),
              itemCount: indices.length,
              separatorBuilder: (_, __) => Divider(
                height: 1,
                color: palette.hairline.withValues(alpha: 0.55),
              ),
              itemBuilder: (context, index) => _buildItemRow(indices[index]),
            ),
    );
  }

  Widget _buildItemRow(int index) {
    final theme = Theme.of(context);
    final item = _entry!.items[index];
    final checked = _checked.contains(index);

    return InkWell(
      onTap: () => setState(() {
        if (checked) {
          _checked.remove(index);
        } else {
          _checked.add(index);
        }
      }),
      borderRadius: BorderRadius.circular(AppRadius.xs),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.xs,
          vertical: 3,
        ),
        child: Row(
          children: [
            Checkbox(
              value: checked,
              onChanged: (value) => setState(() {
                if (value == true) {
                  _checked.add(index);
                } else {
                  _checked.remove(index);
                }
              }),
              visualDensity: VisualDensity.compact,
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: monoStyle(context, fontSize: 12).copyWith(
                      color: checked
                          ? theme.colorScheme.onSurface
                          : theme.colorScheme.onSurface.withValues(alpha: 0.7),
                    ),
                  ),
                  if (item.description.trim().isNotEmpty)
                    Text(
                      item.description.trim(),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontSize: 11,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildApplyBar(BuildContext context) {
    final theme = Theme.of(context);
    final total = _entry!.items.length;
    return Row(
      children: [
        Text(
          '${_checked.length}/$total 项已选',
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const Spacer(),
        OutlinedButton(
          onPressed: _checked.isEmpty ? null : () => _toggleAll(false),
          child: const Text('清空所选'),
        ),
        const SizedBox(width: AppSpacing.sm),
        FilledButton.icon(
          onPressed: _checked.isEmpty ? null : _apply,
          icon: const Icon(Icons.playlist_add_check_rounded, size: 17),
          label: Text('应用选中（${_checked.length} 项）'),
        ),
      ],
    );
  }

  // ── 辅助 ─────────────────────────────────────────────────────────────────
  String _catLabel(MbItemCategory cat) => switch (cat) {
        MbItemCategory.acpiAdd => 'ACPI',
        MbItemCategory.kextAdd => 'Kext',
        MbItemCategory.kernelPatch => 'Kernel.Patch',
        MbItemCategory.kernelQuirk => 'Kernel.Quirks',
        MbItemCategory.booterQuirk => 'Booter.Quirks',
        MbItemCategory.dpPath => 'DeviceProperties',
        MbItemCategory.miscBoot => 'Misc.Boot',
        MbItemCategory.miscSecurity => 'Misc.Security',
        MbItemCategory.nvramGuid => 'NVRAM',
        MbItemCategory.platformInfo => 'PlatformInfo',
        MbItemCategory.uefiQuirk => 'UEFI.Quirks',
      };
}

/// 顶部下拉：标签在上，控件在下，宽度固定，便于整行换行。
class _PresetDropdown extends StatelessWidget {
  const _PresetDropdown({
    required this.label,
    required this.width,
    required this.value,
    required this.hint,
    required this.items,
    required this.labelBuilder,
    required this.onChanged,
  });

  final String label;
  final double width;
  final String? value;
  final String hint;
  final List<String> items;
  final String Function(String value) labelBuilder;
  final ValueChanged<String?>? onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);
    final enabled = onChanged != null;
    final effectiveValue = items.contains(value) ? value : null;

    return SizedBox(
      width: width,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 4),
          Container(
            height: 36,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            decoration: BoxDecoration(
              color: theme.colorScheme.surface,
              borderRadius: BorderRadius.circular(AppRadius.sm),
              border: Border.all(color: palette.hairline),
            ),
            child: DropdownButtonHideUnderline(
              child: DropdownButton<String>(
                value: effectiveValue,
                isExpanded: true,
                hint: Text(
                  hint,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                icon: Icon(
                  Icons.expand_more_rounded,
                  size: 18,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                style: theme.textTheme.bodyMedium,
                items: [
                  for (final item in items)
                    DropdownMenuItem<String>(
                      value: item,
                      child: Text(
                        labelBuilder(item),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                onChanged: enabled ? onChanged : null,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 分类标签：可换行，所有分类始终可见，不再被横向裁切。
class _CategoryChip extends StatelessWidget {
  const _CategoryChip({
    required this.label,
    required this.count,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final int count;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);
    final accent = palette.accentStrong;

    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(AppRadius.sm),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.sm),
        child: AnimatedContainer(
          duration: AppMotion.fast,
          curve: AppMotion.curve,
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.sm + 2,
            vertical: 6,
          ),
          decoration: BoxDecoration(
            color: selected
                ? palette.accent.withValues(alpha: palette.isDark ? 0.22 : 0.12)
                : palette.surfaceMuted.withValues(
                    alpha: palette.isDark ? 0.16 : 0.35,
                  ),
            borderRadius: BorderRadius.circular(AppRadius.sm),
            border: Border.all(
              color: selected ? palette.accent.withValues(alpha: 0.38) : palette.hairline,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                style: theme.textTheme.labelMedium?.copyWith(
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                  color: selected
                      ? accent
                      : theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(width: 6),
              Text(
                '$count',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: selected
                      ? accent.withValues(alpha: 0.85)
                      : theme.colorScheme.onSurfaceVariant.withValues(
                          alpha: 0.75,
                        ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
