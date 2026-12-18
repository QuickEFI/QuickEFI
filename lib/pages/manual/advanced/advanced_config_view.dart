import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:oktoast/oktoast.dart';
import 'package:quickefi/pages/shared/widgets/app_ui.dart';
import 'package:quickefi/pages/shared/widgets/setting_controls.dart';
import 'package:quickefi/utils/app_design.dart';
import 'package:quickefi/utils/config/advanced/advanced_config_document.dart';
import 'package:quickefi/utils/config/advanced/advanced_config_labels.dart';
import 'package:quickefi/utils/config/models/kernel/kernel_emulate.dart';
import 'package:quickefi/utils/config/models/kernel/kernel_kext.dart';
import 'package:quickefi/utils/config/models/nvram/nvram_add_item.dart';
import 'package:quickefi/utils/config/models/platform_info/pi_generic.dart';
import 'package:quickefi/utils/config/presets/patches/acpi_patch.dart';
import 'package:quickefi/utils/config/presets/sections/config_kernel.dart';
import 'package:quickefi/utils/config/presets/sections/config_nvram.dart';
import 'package:quickefi/utils/hardware/ssdt/ssdt_edit_service.dart';
import 'package:quickefi/utils/ssdttool/table.dart';
import 'package:quickefi/utils/config/support/smbios_code_service.dart';
import 'package:quickefi/utils/config/support/smbios_util.dart';

/// 高级配置视图：以 OpenCore 的八个顶层分区为骨架，
/// 分区内再按数据结构分组，列表项可展开编辑，兼顾覆盖面与层次。
class AdvancedConfigView extends StatefulWidget {
  const AdvancedConfigView({
    super.key,
    required this.document,
    this.showTitle = true,
  });

  final AdvancedConfigDocument document;

  /// 独立页面已有标题时关闭视图内的标题与说明。
  final bool showTitle;

  @override
  State<AdvancedConfigView> createState() => _AdvancedConfigViewState();
}

class _AdvancedConfigViewState extends State<AdvancedConfigView>
    with SingleTickerProviderStateMixin {
  /// 与设置向导保持一致的内容宽度。
  static const double _contentMaxWidth = AppLayout.pageMaxWidth;

  static const List<_SectionSpec> _sections = [
    // 分区名统一用中文；ACPI / NVRAM / UEFI 是 OpenCore 文档里的固定缩写，保留原文。
    _SectionSpec('acpi', 'ACPI', Icons.description_outlined,
        'ACPI 表的添加、删除、重命名与补丁，影响电源、USB、EC 等底层行为。'),
    _SectionSpec('booter', '引导器', Icons.memory_rounded,
        '引导阶段内存修复与 MMIO 白名单，通常由简化配置自动设置。'),
    _SectionSpec('deviceProperties', '设备属性', Icons.tune_rounded,
        '按 PCI 路径注入显卡、声卡等设备属性。'),
    _SectionSpec('kernel', '内核', Icons.extension_rounded,
        'Kext 加载顺序、阻止/强制加载、内核补丁与 CPU 仿冒。'),
    _SectionSpec('misc', '杂项', Icons.dashboard_customize_outlined,
        '启动菜单、调试、安全策略与内置工具。'),
    _SectionSpec('nvram', 'NVRAM', Icons.storage_rounded,
        '启动参数与固件变量，boot-args 在「添加变量」中。'),
    _SectionSpec('platformInfo', '平台信息', Icons.computer_rounded,
        'SMBIOS 机型、序列号与内存信息。'),
    _SectionSpec('uefi', 'UEFI', Icons.settings_suggest_rounded,
        '驱动、协议、输入输出与 UEFI 开关。'),
  ];

  final TextEditingController _searchController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final Set<String> _expanded = <String>{};
  late final TabController _tabController = TabController(
    length: _sections.length,
    vsync: this,
  );
  String _sectionKey = 'acpi';
  String? _groupKey;
  String _query = '';
  bool _readingMac = false;
  bool _generatingSmbios = false;
  bool _platformDefaultsEnsured = false;

  AdvancedConfigDocument get _doc => widget.document;

  _SectionSpec get _activeSection {
    return _sections.firstWhere(
      (spec) => spec.key == _sectionKey,
      orElse: () => _sections.first,
    );
  }

  @override
  void dispose() {
    _tabController.dispose();
    _searchController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Map<String, dynamic> get _sectionMap {
    final value = _doc.root[_sectionKey];
    return value is Map<String, dynamic> ? value : <String, dynamic>{};
  }

  List<_GroupSpec> get _groups {
    final map = _sectionMap;
    final scalars = <String, dynamic>{};
    final groups = <_GroupSpec>[];
    for (final entry in map.entries) {
      if (_isScalar(entry.value)) {
        scalars[entry.key] = entry.value;
      } else {
        groups.add(
          _GroupSpec(
            entry.key,
            advancedKeyLabel(entry.key),
            entry.value,
            isBasic: false,
          ),
        );
      }
    }
    if (scalars.isNotEmpty) {
      groups.insert(
        0,
        _GroupSpec('__basic__', '基本', scalars, isBasic: true),
      );
    }
    return groups;
  }

  _GroupSpec? get _activeGroup {
    final groups = _groups;
    if (groups.isEmpty) return null;
    for (final group in groups) {
      if (group.key == _groupKey) return group;
    }
    return groups.first;
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _doc,
      builder: (context, _) {
        final theme = Theme.of(context);
        final showSmbios = _sectionKey == 'platformInfo' && _query.isEmpty;
        return Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.pageGutter,
            AppSpacing.xs,
            AppSpacing.pageGutter,
            AppSpacing.lg,
          ),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: _contentMaxWidth),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (widget.showTitle) ...[
                    _buildTitleRow(context, theme),
                    const SizedBox(height: AppSpacing.sm),
                  ],
                  _buildNavBar(context, theme),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.xs,
                      AppSpacing.sm,
                      0,
                      AppSpacing.md,
                    ),
                    child: Text(
                      _query.isEmpty
                          ? _activeSection.description
                          : '在全部分区中搜索',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                  if (_doc.error != null) ...[
                    AppInfoBanner(
                      message: _doc.error!,
                      tone: AppTone.danger,
                      icon: Icons.error_outline_rounded,
                    ),
                    const SizedBox(height: AppSpacing.sm),
                  ],
                  if (showSmbios) ...[
                    _buildSmbiosHeader(context, theme),
                    const SizedBox(height: AppSpacing.md),
                  ],
                  Expanded(child: _buildContent(context, theme)),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  /// 嵌入其它页面时才显示的标题行（独立页面已有标题）。
  Widget _buildTitleRow(BuildContext context, ThemeData theme) {
    return Row(
      children: [
        Text(
          '高级配置',
          style: theme.textTheme.titleSmall?.copyWith(
            fontSize: 14,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(width: 6),
        const InfoDot(
          message: '高级模式直接编辑当前配置的每个 OpenCore 字段，修改会自动写回配置；'
              '简化模式中的平台、SMBIOS、Kext 等推荐逻辑不会自动覆盖这里的手工值。',
          size: 14,
        ),
        const SizedBox(width: AppSpacing.md),
        const AppPill(
          '自动写回',
          tone: AppTone.neutral,
          icon: Icons.bolt_rounded,
        ),
      ],
    );
  }

  /// 顶部分区 Tab + 搜索，样式与设置向导的分类 Tab 保持一致。
  Widget _buildNavBar(BuildContext context, ThemeData theme) {
    final palette = AppPalette.of(context);
    final tabBar = SizedBox(
      height: 46,
      child: TabBar(
        controller: _tabController,
        isScrollable: true,
        tabAlignment: TabAlignment.start,
        dividerHeight: 0,
        indicatorSize: TabBarIndicatorSize.label,
        indicatorWeight: 2,
        labelPadding: const EdgeInsets.symmetric(horizontal: 14),
        labelColor: theme.colorScheme.onSurface,
        unselectedLabelColor: theme.colorScheme.onSurfaceVariant,
        labelStyle: theme.textTheme.labelLarge?.copyWith(
          fontSize: 13.5,
          fontWeight: FontWeight.w600,
        ),
        unselectedLabelStyle: theme.textTheme.labelLarge?.copyWith(
          fontSize: 13.5,
          fontWeight: FontWeight.w400,
        ),
        splashFactory: NoSplash.splashFactory,
        overlayColor: WidgetStatePropertyAll(
          theme.colorScheme.onSurface.withValues(alpha: 0.035),
        ),
        onTap: (index) => _selectSection(_sections[index].key),
        tabs: [
          for (final spec in _sections) Tab(text: spec.label),
        ],
      ),
    );
    final underline = BoxDecoration(
      border: Border(bottom: BorderSide(color: palette.hairline)),
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        // 八个 Tab 约需 560px，加搜索框 248px：不足 840 时搜索框换到下一行，
        // 避免 Tab 在常见窗口宽度下被挤成需要横向滚动。
        if (constraints.maxWidth < 840) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              DecoratedBox(decoration: underline, child: tabBar),
              const SizedBox(height: AppSpacing.sm),
              _buildSearchField(theme),
            ],
          );
        }
        return DecoratedBox(
          decoration: underline,
          child: Row(
            children: [
              Expanded(child: tabBar),
              const SizedBox(width: AppSpacing.md),
              SizedBox(width: 248, child: _buildSearchField(theme)),
            ],
          ),
        );
      },
    );
  }

  Widget _buildSearchField(ThemeData theme) {
    return SizedBox(
      height: 36,
      child: TextField(
        controller: _searchController,
        style: theme.textTheme.bodyMedium,
        decoration: InputDecoration(
          isDense: true,
          hintText: '搜索 ${_countAllFields()} 个字段…',
          prefixIcon: const Icon(Icons.search_rounded, size: 18),
          prefixIconConstraints:
              const BoxConstraints(minWidth: 36, minHeight: 36),
          contentPadding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.sm,
            vertical: 8,
          ),
          suffixIcon: _query.isEmpty
              ? null
              : InkResponse(
                  onTap: _clearSearch,
                  child: const Padding(
                    padding: EdgeInsets.all(8),
                    child: Icon(Icons.close_rounded, size: 16),
                  ),
                ),
          suffixIconConstraints:
              const BoxConstraints(minWidth: 32, minHeight: 32),
        ),
        onChanged: (value) => setState(() => _query = value.trim()),
      ),
    );
  }

  void _clearSearch() {
    _searchController.clear();
    setState(() => _query = '');
  }

  Future<void> _addNvramGuid() async {
    final controller = TextEditingController();
    final value = await showDialog<String>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('添加 NVRAM GUID'),
          content: SizedBox(
            width: 460,
            child: TextField(
              controller: controller,
              autofocus: true,
              decoration: const InputDecoration(
                labelText: 'GUID',
                hintText: '例如 7C436110-AB2A-4BBB-A880-FE41995C9F82',
                helperText: '添加后可继续用「快速添加」选择常用变量。',
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () =>
                  Navigator.of(dialogContext).pop(controller.text.trim()),
              child: const Text('添加'),
            ),
          ],
        );
      },
    );
    controller.dispose();
    if (value == null || value.isEmpty) return;
    final normalized = value.toUpperCase();
    if (!RegExp(
      r'^[0-9A-F]{8}-[0-9A-F]{4}-[0-9A-F]{4}-[0-9A-F]{4}-[0-9A-F]{12}$',
    ).hasMatch(normalized)) {
      showToast('GUID 格式不正确');
      return;
    }
    _doc.addMapKey(
      ['nvram', 'Add'],
      normalized,
      {'addList': <dynamic>[]},
    );
  }

  static const Set<String> _ssdtAssetNames = {
    'SSDT-ALS0',
    'SSDT-AWAC',
    'SSDT-CPUR',
    'SSDT-EC-DESKTOP',
    'SSDT-EC-LAPTOP',
    'SSDT-EC-USBX-DESKTOP',
    'SSDT-EC-USBX-LAPTOP',
    'SSDT-GPRW',
    'SSDT-IMEI',
    'SSDT-PLUG-ALT',
    'SSDT-PLUG',
    'SSDT-PMC',
    'SSDT-PNLF',
    'SSDT-RHUB',
    'SSDT-RMNE',
    'SSDT-RTC0-RANGE',
    'SSDT-SURFACE',
    'SSDT-UNC',
    'SSDT-UPRW',
    'SSDT-XOSI',
  };

  List<_QuickEntry> _quickEntriesFor(
    String listKey,
    String parentKey,
    List<Object> path,
  ) {
    if (_sectionKey == 'acpi') {
      if (listKey == 'acpiAddItems') {
        return [
          for (final table in ACPITable.all)
            if (_ssdtAssetNames.contains(table.name))
              _QuickEntry(
              title: table.name,
              subtitle: (table['remark'] ?? '').toString(),
              value: {
                'Comment': table.name,
                'Enabled': true,
                'Path': '${table.name}.aml',
              },
            ),
        ];
      }
      if (listKey == 'acpiDeleteItems') {
        return [
          _QuickEntry(
            title: '删除 CpuPm',
            subtitle: '删除 OEM CPU 电源管理 SSDT，常见于 Sandy/Ivy Bridge',
            value: AcpiPatch.deleteCpuPm.toJson(),
          ),
          _QuickEntry(
            title: '删除 Cpu0Ist',
            subtitle: '删除 OEM CPU0Ist SSDT，配合 CpuPm 使用',
            value: AcpiPatch.deleteCpu0Ist.toJson(),
          ),
        ];
      }
      if (listKey == 'acpiPatchItems') {
        final patches = [
          AcpiPatch.osiToXOSI,
          AcpiPatch.fixHPET,
          AcpiPatch.rename_GPRW_To_XPRW,
          AcpiPatch.rename_UPRW_To_XPRW,
          AcpiPatch.rtcFixHPPostError,
          AcpiPatch.surfacePatch,
          AcpiPatch.ACPI_PCHA_Z890,
        ];
        return [
          for (final patch in patches)
            _QuickEntry(
              title: patch.comment,
              subtitle: patch.note.isEmpty ? 'ACPI 补丁' : patch.note,
              value: patch.toJson(),
            ),
        ];
      }
    }

    if (_sectionKey == 'deviceProperties' && listKey == 'addList') {
      final devices = SsdtEditService.pciDevices();
      return [
        for (final device in devices)
          if (device.pciPath.trim().isNotEmpty)
            _QuickEntry(
            title: '${device.name} · ${device.type}',
            subtitle: device.pciPath,
            value: {
              'pciPath': device.pciPath,
              'propertyItems': <dynamic>[],
            },
          ),
      ];
    }

    if (_sectionKey == 'nvram' && listKey == 'addList') {
      final guid = path.length >= 2
          ? path[path.length - 2].toString().toUpperCase()
          : '';
      final presets = _nvramPresets(guid);
      return [
        for (final item in presets)
          _QuickEntry(
            title: item.key ?? '',
            subtitle:
                '${item.dataType ?? 'string'} · ${item.value?.isEmpty == true ? '（空值）' : item.value}',
            value: item.toJson(),
          ),
      ];
    }
    return const [];
  }

  List<NvramAddItem> _nvramPresets(String guid) {
    final defaults = ConfigNvram.createAddList();
    final items = <NvramAddItem>[
      ...?defaults[guid],
      if (guid == ConfigNvram.UUID_7C436110_AB2A_4BBB_A880_FE41995C9F82) ...[
        ConfigNvram.revcpu,
        ConfigNvram.revcpuname,
        ConfigNvram.bluetoothExternalDongleFailed,
        ConfigNvram.bluetoothInternalControllerInfo,
      ],
      if (guid == ConfigNvram.UUID_4D1EDE05_38C7_4A6A_9CC6_4BCCA8B38C14)
        ConfigNvram.ui_scale,
    ];
    final seen = <String>{};
    return items.where((item) => seen.add(item.key ?? '')).toList();
  }

  Future<void> _quickAdd(
    List<Object> path,
    List<_QuickEntry> entries,
  ) async {
    if (entries.isEmpty) return;
    final value = await _pickQuick('快速添加', entries);
    if (value == null) return;
    _doc.addItemValue(path, value);
  }

  /// 内置 KEXT 选择器：从当前软件自带的 Kext 中挑选并加入 Kernel -> Add。
  Future<void> _pickBuiltinKexts(List<Object> path) async {
    final existing = <String>{};
    final current = _doc.valueAt(path);
    if (current is List) {
      for (final item in current) {
        if (item is Map) {
          final bundlePath = item['BundlePath']?.toString().trim() ?? '';
          if (bundlePath.isNotEmpty) existing.add(bundlePath);
        }
      }
    }

    final kexts = <KernelKext>[];
    final seen = <String>{};
    for (final kext in ConfigKernel.sortKernelKexts) {
      if (kext.bundlePath.isEmpty) continue;
      if (seen.add(kext.bundlePath)) kexts.add(kext);
    }

    final selected = await showDialog<List<KernelKext>>(
      context: context,
      builder: (dialogContext) => _BuiltinKextPickerDialog(
        kexts: kexts,
        existingBundlePaths: existing,
      ),
    );
    if (!mounted || selected == null || selected.isEmpty) return;
    for (final kext in selected) {
      _doc.addItemValue(path, kext.toJson());
    }
    showToast('已添加 ${selected.length} 个内置 KEXT');
    setState(() {});
  }

  List<(String, String, KernelEmulate)> _cpuSpoofPresets() => [
        (
          '不仿冒（清除 CPUID）',
          '保留当前 CPU 的真实信息',
          KernelEmulate(),
        ),
        (
          'Haswell 家族（0x0306A0）',
          'Ivy Bridge / Haswell / Broadwell 常用仿冒',
          ConfigKernel.kernelEmulate_IvyBridge,
        ),
        (
          'Haswell HEDT（0x0306C3）',
          'X99 / X299 等 HEDT 平台',
          ConfigKernel.kernelEmulate_Haswell_HEDT,
        ),
        (
          'Broadwell HEDT（0x0306D4）',
          'Broadwell-E / 服务器平台',
          ConfigKernel.kernelEmulate_Broadwell_HEDT,
        ),
        (
          'Comet Lake U62（0x0806EC）',
          '部分 Comet Lake 笔记本 / NUC',
          ConfigKernel.kernelEmulate_CometLake_U62,
        ),
        (
          '11 代 Rocket Lake → 10 代 Comet Lake',
          '0x0A0655，常用于 11–15 代桌面平台',
          ConfigKernel.kernelEmulate_RocketLake_Later,
        ),
        (
          '11 代 Tiger Lake → 10 代',
          '0x0706E5，常用于 11 代笔记本 / NUC',
          ConfigKernel.kernelEmulate_TigerLake_Later,
        ),
      ];

  Future<void> _quickCpuSpoof() async {
    final entries = [
      for (final preset in _cpuSpoofPresets())
        _QuickEntry(
          title: preset.$1,
          subtitle: preset.$2,
          value: _emulateValue(preset.$3),
        ),
    ];
    final value = await _pickQuick('CPU 仿冒预设', entries);
    if (value == null) return;
    _doc.setValueNow(
      ['kernel', 'kernelEmulate', 'Cpuid1Data'],
      value['data'],
    );
    _doc.setValueNow(
      ['kernel', 'kernelEmulate', 'Cpuid1Mask'],
      value['mask'],
    );
    _doc.setValueNow(
      ['kernel', 'kernelEmulate', 'DummyPowerManagement'],
      value['dummy'],
    );
  }

  Map<String, dynamic> _emulateValue(KernelEmulate emulate) {
    return {
      'data': emulate.cpuid1Data?.toList() ?? <int>[],
      'mask': emulate.cpuid1Mask?.toList() ?? <int>[],
      'dummy': emulate.dummyPowerManagement,
    };
  }

  String _cpuSpoofSummary() {
    final value = _doc.valueAt(['kernel', 'kernelEmulate']);
    if (value is! Map) return '未设置';
    final data = value['Cpuid1Data'];
    final bytes = data is List
        ? data.whereType<num>().map((item) => item.toInt()).toList()
        : const <int>[];
    if (bytes.isEmpty || bytes.every((byte) => byte == 0)) {
      return '未仿冒';
    }
    for (final preset in _cpuSpoofPresets()) {
      final expected = preset.$3.cpuid1Data;
      if (expected != null &&
          expected.length == bytes.length &&
          List.generate(expected.length, (i) => expected[i] == bytes[i])
              .every((same) => same)) {
        return preset.$1;
      }
    }
    final hex = bytes
        .take(4)
        .map((byte) => byte.toRadixString(16).padLeft(2, '0'))
        .join()
        .toUpperCase();
    return '自定义仿冒 0x$hex';
  }

  Future<Map<String, dynamic>?> _pickQuick(
    String title,
    List<_QuickEntry> entries,
  ) {
    return showDialog<Map<String, dynamic>>(
      context: context,
      builder: (dialogContext) {
        final theme = Theme.of(dialogContext);
        return AlertDialog(
          title: Text(title),
          content: SizedBox(
            width: 560,
            height: 420,
            child: entries.isEmpty
                ? Center(
                    child: Text(
                      '没有可用的预设',
                      style: theme.textTheme.bodySmall,
                    ),
                  )
                : ListView.separated(
                    itemCount: entries.length,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (context, index) {
                      final entry = entries[index];
                      return ListTile(
                        dense: true,
                        title: Text(entry.title),
                        subtitle: entry.subtitle.isEmpty
                            ? null
                            : Text(
                                entry.subtitle,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                        onTap: () =>
                            Navigator.of(dialogContext).pop(entry.value),
                      );
                    },
                  ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('取消'),
            ),
          ],
        );
      },
    );
  }

  /// 平台信息顶部：选择机型 + 一键生成五码（图标按钮）。
  Widget _buildSmbiosHeader(BuildContext context, ThemeData theme) {
    final current = _currentGeneric();
    final currentName = current.systemProductName.trim();
    final models = <String>{
      ...SmbiosCodeService.productNames,
      if (currentName.isNotEmpty) currentName,
    }.toList();
    final selected = models.contains(currentName) ? currentName : models.first;

    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: AppSpacing.sm,
      runSpacing: AppSpacing.xs,
      children: [
        Text(
          'SMBIOS 机型',
          style: theme.textTheme.labelLarge?.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
        const InfoDot(
          message: '选择机型后点击右侧图标，会立即生成序列号、MLB、UUID，'
              '并优先把本机有线网卡 MAC 写入 ROM。'
              '五个字段都在下方「机型信息」中直接编辑，不再单独显示只读副本。',
          size: 13,
        ),
        SizedBox(
          width: 240,
          child: AppDropdown<String>(
            value: selected,
            items: models,
            labelBuilder: (name) => name,
            onChanged: (name) {
              if (name == null) return;
              _ensureGeneric();
              _doc.setValueNow(
                ['platformInfo', 'Generic', 'SystemProductName'],
                name,
              );
            },
          ),
        ),
        IconButton(
          tooltip: '一键生成五码',
          onPressed: _generatingSmbios ? null : _generateSmbiosCodes,
          icon: _generatingSmbios
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.auto_fix_high_rounded, size: 20),
        ),
      ],
    );
  }

  PlatformInfoGeneric _currentGeneric() {
    final value = _doc.valueAt(['platformInfo', 'Generic']);
    if (value is Map) {
      return PlatformInfoGeneric.fromJson(Map<String, dynamic>.from(value));
    }
    return PlatformInfoGeneric();
  }

  Future<void> _generateSmbiosCodes() async {
    if (_generatingSmbios) return;
    setState(() => _generatingSmbios = true);
    try {
      _ensureGeneric();
      final current = _currentGeneric();
      final product = current.systemProductName.trim().isEmpty
          ? SmbiosCodeService.productNames.first
          : current.systemProductName.trim();
      final generated = await SMBIOSUtils.generate(
        current.copyWith(systemProductName: product),
      );
      _writeGeneric(generated);
      if (mounted) showToast('已生成 SMBIOS 五码');
    } catch (error) {
      if (mounted) showToast('生成失败：$error');
    } finally {
      if (mounted) setState(() => _generatingSmbios = false);
    }
  }

  void _writeGeneric(PlatformInfoGeneric value) {
    _doc.setValueNow(
      ['platformInfo', 'Generic', 'SystemProductName'],
      value.systemProductName,
    );
    _doc.setValueNow(
      ['platformInfo', 'Generic', 'SystemSerialNumber'],
      value.systemSerialNumber,
    );
    _doc.setValueNow(['platformInfo', 'Generic', 'MLB'], value.mlb);
    _doc.setValueNow(
      ['platformInfo', 'Generic', 'SystemUUID'],
      value.systemUUID,
    );
    _doc.setValueNow(['platformInfo', 'Generic', 'ROM'], value.rom);
  }

  Future<void> _ensurePlatformDefaults() async {
    if (_doc.valueAt(['platformInfo', 'Generic']) is! Map) {
      _doc.setValueNow(
        ['platformInfo', 'Generic'],
        advancedMapSeedFor('Generic'),
      );
    }
    final current = _doc.valueAt(['platformInfo', 'Generic']);
    if (current is! Map) return;
    final parsed = PlatformInfoGeneric.fromJson(
      Map<String, dynamic>.from(current),
    );
    if (parsed.systemProductName.trim().isEmpty) {
      parsed.systemProductName = SmbiosCodeService.productNames.first;
      _doc.setValueNow(
        ['platformInfo', 'Generic', 'SystemProductName'],
        parsed.systemProductName,
      );
    }
    if (Platform.environment['FLUTTER_TEST'] == 'true') return;
    final missingCodes = parsed.systemSerialNumber.trim().isEmpty ||
        parsed.mlb.trim().isEmpty ||
        parsed.systemUUID.trim().isEmpty;
    if (missingCodes) {
      final generated = await SMBIOSUtils.generate(parsed);
      if (!mounted) return;
      _writeGeneric(generated);
      return;
    }
    final rom = current['ROM'];
    final bytes = rom is List
        ? rom.whereType<num>().map((item) => item.toInt()).toList()
        : null;
    if (!SmbiosCodeService.isDefaultRom(bytes)) return;
    final mac = await SmbiosCodeService.readWiredMac();
    if (!mounted || mac == null) return;
    _doc.setValueNow(['platformInfo', 'Generic', 'ROM'], mac);
  }

  /// 平台信息里的 Generic 为空时，先补全结构，避免写入被静默丢弃。
  void _ensureGeneric() {
    if (_doc.valueAt(['platformInfo', 'Generic']) is Map) return;
    _doc.setValueNow(
      ['platformInfo', 'Generic'],
      advancedMapSeedFor('Generic'),
    );
  }

  Future<void> _readWiredMac() async {
    if (_readingMac) return;
    setState(() => _readingMac = true);
    final mac = await SmbiosCodeService.readWiredMac();
    if (!mounted) return;
    setState(() => _readingMac = false);
    if (mac == null) {
      showToast('未读取到有线网卡 MAC');
      return;
    }
    _ensureGeneric();
    _doc.setValueNow(['platformInfo', 'Generic', 'ROM'], mac);
    showToast('已把有线网卡 MAC 写入 ROM：${_formatRom(mac)}');
  }

  static String _formatRom(Object? value) {
    if (value is! List || value.isEmpty) return '';
    return value
        .map((byte) => (byte is num ? byte.toInt() : 0)
            .toRadixString(16)
            .padLeft(2, '0')
            .toUpperCase())
        .join(':');
  }

  Widget _buildContent(BuildContext context, ThemeData theme) {
    if (_query.isNotEmpty) {
      return _buildSearchResults(context, theme);
    }

    final group = _activeGroup;
    if (group == null) {
      return const AppEmptyState(
        icon: Icons.inbox_outlined,
        title: '这个分区没有可编辑内容',
      );
    }

    return Container(
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: AppPalette.of(context).hairline),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.md + 2,
              AppSpacing.sm + 2,
              AppSpacing.sm,
              AppSpacing.sm,
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final item in _groups)
                        _GroupPill(
                          label: item.label,
                          badge: _groupBadge(item),
                          selected: item.key == group.key,
                          onTap: () => setState(() {
                            _groupKey = item.key;
                            if (_scrollController.hasClients) {
                              _scrollController.jumpTo(0);
                            }
                          }),
                        ),
                    ],
                  ),
                ),
                if (_sectionKey == 'nvram' && group.key == 'Add')
                  _HeaderAction(
                    icon: Icons.add_rounded,
                    label: '添加 GUID',
                    onTap: _addNvramGuid,
                  ),
                if (group.value is List)
                  _HeaderAction(
                    icon: Icons.unfold_more_rounded,
                    label: '展开全部',
                    onTap: () => _setExpandedForGroup(group, true),
                  ),
                if (group.value is List)
                  _HeaderAction(
                    icon: Icons.unfold_less_rounded,
                    label: '收起全部',
                    onTap: () => _setExpandedForGroup(group, false),
                  ),
              ],
            ),
          ),
          Divider(
            height: 1,
            thickness: 1,
            color: AppPalette.of(context).hairline,
          ),
          Expanded(
            child: Scrollbar(
              controller: _scrollController,
              child: SingleChildScrollView(
                controller: _scrollController,
                padding: const EdgeInsets.only(bottom: AppSpacing.lg),
                child: group.isBasic
                    ? _buildBasicGroup(group)
                    : _node(
                        key: group.key,
                        value: group.value,
                        path: <Object>[_sectionKey, group.key],
                        parentKey: _sectionKey,
                        depth: 0,
                        showHeader: false,
                        listKey: group.key,
                      ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBasicGroup(_GroupSpec group) {
    final map = group.value as Map<String, dynamic>;
    final entries = map.entries.toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < entries.length; i++) ...[
          if (i > 0)
            Divider(
              height: 1,
              thickness: 1,
              color: AppPalette.of(context).hairline.withValues(alpha: 0.6),
            ),
          _scalarField(
            key: entries[i].key,
            value: entries[i].value,
            path: <Object>[_sectionKey, entries[i].key],
            depth: 0,
          ),
        ],
      ],
    );
  }

  Widget _buildSearchResults(BuildContext context, ThemeData theme) {
    final hits = <_SearchHit>[];
    for (final spec in _sections) {
      final value = _doc.root[spec.key];
      if (value is Map<String, dynamic>) {
        _collectHits(
          value,
          <Object>[spec.key],
          hits,
          limit: 200,
        );
      }
    }

    return Container(
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: AppPalette.of(context).hairline),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.md,
              vertical: AppSpacing.sm,
            ),
            child: Text(
              hits.isEmpty ? '没有匹配的字段' : '匹配到 ${hits.length} 个字段',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          Divider(height: 1, color: AppPalette.of(context).hairline),
          Expanded(
            child: ListView.separated(
              padding: const EdgeInsets.only(bottom: AppSpacing.lg),
              itemCount: hits.length,
              separatorBuilder: (_, __) => Divider(
                height: 1,
                color: AppPalette.of(context).hairline.withValues(alpha: 0.55),
              ),
              itemBuilder: (context, index) {
                final hit = hits[index];
                return _searchHitRow(hit);
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _searchHitRow(_SearchHit hit) {
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);
    return InkWell(
      onTap: () {
        _searchController.clear();
        setState(() {
          _query = '';
          _groupKey = hit.groupKey;
        });
        _selectSection(hit.sectionKey, groupKey: hit.groupKey);
      },
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.md,
          AppSpacing.sm,
          AppSpacing.md,
          AppSpacing.sm,
        ),
        child: Row(
          children: [
            Expanded(
              flex: 3,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    hit.label,
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    hit.breadcrumb,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: monoStyle(context, fontSize: 11).copyWith(
                      color: palette.accentStrong.withValues(alpha: 0.8),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: AppSpacing.lg),
            Expanded(
              flex: 4,
              child: Align(
                alignment: Alignment.centerRight,
                child: _primitiveControl(
                  hit.key,
                  hit.value,
                  hit.path,
                ),
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            Icon(
              Icons.arrow_forward_rounded,
              size: 14,
              color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.6),
            ),
          ],
        ),
      ),
    );
  }

  void _collectHits(
    Map<String, dynamic> map,
    List<Object> path,
    List<_SearchHit> hits, {
    required int limit,
  }) {
    for (final entry in map.entries) {
      if (hits.length >= limit) return;
      final value = entry.value;
      final childPath = <Object>[...path, entry.key];
      final label = advancedKeyLabel(entry.key);

      if (_isScalar(value) || _isPrimitiveList(value)) {
        final breadcrumb = _breadcrumb(childPath);
        final matchText =
            '$label ${entry.key} $breadcrumb ${_matchValue(value)}';
        if (_matches(matchText)) {
          hits.add(
            _SearchHit(
              sectionKey: _sectionKeyForPath(childPath),
              groupKey: _groupKeyForPath(childPath),
              path: childPath,
              key: entry.key,
              value: value,
              label: label,
              breadcrumb: breadcrumb,
            ),
          );
        }
      } else if (value is Map<String, dynamic>) {
        _collectHits(value, childPath, hits, limit: limit);
      } else if (value is List) {
        for (var i = 0; i < value.length; i++) {
          if (hits.length >= limit) return;
          final item = value[i];
          if (item is Map<String, dynamic>) {
            _collectHits(
              item,
              <Object>[...childPath, i],
              hits,
              limit: limit,
            );
          }
        }
      }
    }
  }

  bool _matches(String text) {
    return text.toLowerCase().contains(_query.toLowerCase());
  }

  String _matchValue(Object? value) {
    if (value is List) return value.take(8).join(' ');
    return value?.toString() ?? '';
  }

  String _breadcrumb(List<Object> path) {
    return path.map((segment) {
      if (segment is int) return '#${segment + 1}';
      return advancedKeyLabel(segment.toString());
    }).join(' / ');
  }

  String _sectionKeyForPath(List<Object> path) {
    return path.isNotEmpty ? path.first.toString() : _sectionKey;
  }

  String _groupKeyForPath(List<Object> path) {
    if (path.length < 2) return '__basic__';
    final section = _doc.root[path.first.toString()];
    if (section is Map) {
      final value = section[path[1].toString()];
      if (value is Map || value is List) return path[1].toString();
    }
    return '__basic__';
  }

  Widget _node({
    required String key,
    required Object? value,
    required List<Object> path,
    required String parentKey,
    required int depth,
    bool showHeader = true,
    String listKey = '',
  }) {
    if (value is Map<String, dynamic>) {
      final entries = value.entries.toList();
      return Padding(
        padding: EdgeInsets.only(left: depth * 10.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (showHeader)
              _subHeader(
                key: key,
                trailing: _sectionKey == 'kernel' && key == 'kernelEmulate'
                    ? _cpuSpoofSummary()
                    : '${entries.length} 项',
                info: path.map((e) => e.toString()).join(' / '),
                actions: _sectionKey == 'kernel' && key == 'kernelEmulate'
                    ? [
                        _HeaderAction(
                          icon: Icons.memory_rounded,
                          label: 'CPU 仿冒预设',
                          onTap: _quickCpuSpoof,
                        ),
                      ]
                    : const [],
              ),
            if (entries.isEmpty)
              Padding(
                padding: const EdgeInsets.all(AppSpacing.md),
                child: Text(
                  '暂无内容',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                ),
              )
            else
              for (var i = 0; i < entries.length; i++) ...[
                if (i > 0)
                  Divider(
                    height: 1,
                    thickness: 1,
                    color: AppPalette.of(context)
                        .hairline
                        .withValues(alpha: 0.55),
                  ),
                _mapEntry(
                  key: entries[i].key,
                  value: entries[i].value,
                  path: <Object>[...path, entries[i].key],
                  parentKey: key,
                  depth: depth,
                ),
              ],
          ],
        ),
      );
    }

    if (value is List) {
      return Padding(
        padding: EdgeInsets.only(left: depth * 10.0),
        child: _buildList(
          key: key,
          list: value,
          path: path,
          parentKey: parentKey,
          showHeader: showHeader,
        ),
      );
    }

    return _scalarField(
      key: key,
      value: value,
      path: path,
      depth: depth,
    );
  }

  Widget _mapEntry({
    required String key,
    required Object? value,
    required List<Object> path,
    required String parentKey,
    required int depth,
  }) {
    if (value is Map<String, dynamic> ||
        (value is List && value.any((item) => item is Map))) {
      return _node(
        key: key,
        value: value,
        path: path,
        parentKey: parentKey,
        depth: depth,
        showHeader: true,
        listKey: key,
      );
    }
    if (value is List && _isPrimitiveList(value)) {
      return _listField(
        key: key,
        list: value,
        path: path,
        parentKey: parentKey,
      );
    }
    if (value is List) {
      return _node(
        key: key,
        value: value,
        path: path,
        parentKey: parentKey,
        depth: depth,
        showHeader: true,
        listKey: key,
      );
    }
    return _scalarField(key: key, value: value, path: path, depth: depth);
  }

  Widget _buildList({
    required String key,
    required List<dynamic> list,
    required List<Object> path,
    required String parentKey,
    required bool showHeader,
  }) {
    final mapItems = list.whereType<Map>().toList();
    if (mapItems.isNotEmpty) {
      final expansionKey = _pathKey(path);
      final allExpanded = list.isNotEmpty &&
          list.asMap().keys.every(
                (index) => _expanded.contains('$expansionKey/$index'),
              );
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (showHeader)
            _subHeader(
              key: key,
              trailing: '${list.length} 项',
              info: advancedKeyLabel(key),
              actions: [
                if (key == 'kernelKexts')
                  _HeaderAction(
                    icon: Icons.widgets_outlined,
                    label: '添加内置KEXT',
                    onTap: () => _pickBuiltinKexts(path),
                  ),
                if (_quickEntriesFor(key, parentKey, path).isNotEmpty)
                  _HeaderAction(
                    icon: Icons.auto_awesome_rounded,
                    label: '快速添加',
                    onTap: () => _quickAdd(
                      path,
                      _quickEntriesFor(key, parentKey, path),
                    ),
                  ),
                _HeaderAction(
                  icon: Icons.add_rounded,
                  label: '添加',
                  onTap: () => _doc.addItem(
                    path,
                    listKey: key,
                    parentKey: parentKey,
                  ),
                ),
                _HeaderAction(
                  icon: Icons.unfold_more_rounded,
                  label: '展开',
                  onTap: () {
                    setState(() {
                      for (var i = 0; i < list.length; i++) {
                        _expanded.add('$expansionKey/$i');
                      }
                    });
                  },
                ),
                _HeaderAction(
                  icon: Icons.unfold_less_rounded,
                  label: '收起',
                  onTap: () {
                    setState(() {
                      _expanded.removeWhere(
                        (item) => item.startsWith('$expansionKey/'),
                      );
                    });
                  },
                ),
              ],
            ),
          if (list.isEmpty)
            Padding(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: () => _doc.addItem(
                    path,
                    listKey: key,
                    parentKey: parentKey,
                  ),
                  icon: const Icon(Icons.add_rounded, size: 15),
                  label: const Text('添加第一项'),
                ),
              ),
            )
          else
            for (var index = 0; index < list.length; index++) ...[
              if (index > 0)
                Divider(
                  height: 1,
                  thickness: 1,
                  color: AppPalette.of(context).hairline.withValues(
                    alpha: 0.55,
                  ),
                ),
              _listItem(
                listKey: key,
                parentKey: parentKey,
                listPath: path,
                index: index,
                canMoveDown: index < list.length - 1,
                item: list[index],
                expansionKey: '$expansionKey/$index',
              ),
            ],
          if (list.isNotEmpty && !allExpanded)
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.md,
                AppSpacing.xs,
                AppSpacing.md,
                AppSpacing.sm,
              ),
              child: Wrap(
                spacing: AppSpacing.sm,
                runSpacing: 2,
                children: [
                  if (key == 'kernelKexts')
                    TextButton.icon(
                      onPressed: () => _pickBuiltinKexts(path),
                      icon: const Icon(Icons.widgets_outlined, size: 15),
                      label: const Text('添加内置KEXT'),
                    ),
                  if (_quickEntriesFor(key, parentKey, path).isNotEmpty)
                    TextButton.icon(
                      onPressed: () => _quickAdd(
                        path,
                        _quickEntriesFor(key, parentKey, path),
                      ),
                      icon: const Icon(Icons.auto_awesome_rounded, size: 15),
                      label: const Text('快速添加'),
                    ),
                  TextButton.icon(
                    onPressed: () => _doc.addItem(
                      path,
                      listKey: key,
                      parentKey: parentKey,
                    ),
                    icon: const Icon(Icons.add_rounded, size: 15),
                    label: const Text('添加一项'),
                  ),
                ],
              ),
            ),
        ],
      );
    }

    if (list.isEmpty) {
      if (advancedIsMapListKey(key, parentKey)) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (showHeader)
              _subHeader(
                key: key,
                trailing: '0 项',
                actions: [
                  if (key == 'kernelKexts')
                    _HeaderAction(
                      icon: Icons.widgets_outlined,
                      label: '添加内置KEXT',
                      onTap: () => _pickBuiltinKexts(path),
                    ),
                  if (_quickEntriesFor(key, parentKey, path).isNotEmpty)
                    _HeaderAction(
                      icon: Icons.auto_awesome_rounded,
                      label: '快速添加',
                      onTap: () => _quickAdd(
                        path,
                        _quickEntriesFor(key, parentKey, path),
                      ),
                    ),
                  _HeaderAction(
                    icon: Icons.add_rounded,
                    label: '添加',
                    onTap: () => _doc.addItem(
                      path,
                      listKey: key,
                      parentKey: parentKey,
                    ),
                  ),
                ],
              ),
            Padding(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Wrap(
                spacing: AppSpacing.sm,
                runSpacing: 2,
                children: [
                  if (key == 'kernelKexts')
                    TextButton.icon(
                      onPressed: () => _pickBuiltinKexts(path),
                      icon: const Icon(Icons.widgets_outlined, size: 15),
                      label: const Text('添加内置KEXT'),
                    ),
                  if (_quickEntriesFor(key, parentKey, path).isNotEmpty)
                    TextButton.icon(
                      onPressed: () => _quickAdd(
                        path,
                        _quickEntriesFor(key, parentKey, path),
                      ),
                      icon: const Icon(Icons.auto_awesome_rounded, size: 15),
                      label: const Text('快速添加'),
                    ),
                  TextButton.icon(
                    onPressed: () => _doc.addItem(
                      path,
                      listKey: key,
                      parentKey: parentKey,
                    ),
                    icon: const Icon(Icons.add_rounded, size: 15),
                    label: const Text('添加第一项'),
                  ),
                ],
              ),
            ),
          ],
        );
      }
      return _scalarField(
        key: key,
        value: list,
        path: path,
        depth: 0,
      );
    }

    return _listField(
      key: key,
      list: list,
      path: path,
      parentKey: parentKey,
    );
  }

  Widget _listItem({
    required String listKey,
    required String parentKey,
    required List<Object> listPath,
    required int index,
    required bool canMoveDown,
    required Object? item,
    required String expansionKey,
  }) {
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);
    final expanded = _expanded.contains(expansionKey);
    final map = item is Map<String, dynamic> ? item : null;
    final enabled = map?['Enabled'];
    final summary = _itemSummary(map, index);
    final itemPath = <Object>[...listPath, index];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        InkWell(
          onTap: () {
            setState(() {
              if (expanded) {
                _expanded.remove(expansionKey);
              } else {
                _expanded.add(expansionKey);
              }
            });
          },
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.md,
              AppSpacing.sm,
              AppSpacing.sm,
              AppSpacing.sm,
            ),
            child: Row(
              children: [
                if (map != null)
                  SizedBox(
                    width: 34,
                    height: 24,
                    child: Transform.scale(
                      scale: 0.7,
                      child: Switch(
                        value: enabled == true,
                        onChanged: (value) {
                          _doc.setValueNow(<Object>[...itemPath, 'Enabled'], value);
                        },
                      ),
                    ),
                  )
                else
                  const SizedBox(width: 34),
                const SizedBox(width: AppSpacing.sm),
                Text(
                  '${index + 1}'.padLeft(2, '0'),
                  style: monoStyle(context, fontSize: 11).copyWith(
                    color: theme.colorScheme.onSurfaceVariant.withValues(
                      alpha: 0.7,
                    ),
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Text(
                    summary,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      color: enabled == false
                          ? theme.colorScheme.onSurfaceVariant
                          : theme.colorScheme.onSurface,
                    ),
                  ),
                ),
                if (enabled == false)
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: Text(
                      '已禁用',
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontSize: 11,
                        color: palette.warning,
                      ),
                    ),
                  ),
                _MiniIconButton(
                  icon: Icons.keyboard_arrow_up_rounded,
                  tooltip: '上移',
                  onTap: index == 0
                      ? null
                      : () => _doc.moveItem(listPath, index, -1),
                ),
                _MiniIconButton(
                  icon: Icons.keyboard_arrow_down_rounded,
                  tooltip: '下移',
                  onTap: canMoveDown
                      ? () => _doc.moveItem(listPath, index, 1)
                      : null,
                ),
                _MiniIconButton(
                  icon: Icons.delete_outline_rounded,
                  tooltip: '删除',
                  onTap: () => _confirmRemove(listPath, index, summary),
                ),
                Padding(
                  padding: const EdgeInsets.only(left: 2),
                  child: Icon(
                    expanded
                        ? Icons.expand_less_rounded
                        : Icons.expand_more_rounded,
                    size: 18,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ),
        if (expanded && map != null)
          Container(
            color: palette.surfaceMuted.withValues(
              alpha: palette.isDark ? 0.55 : 0.45,
            ),
            padding: const EdgeInsets.only(bottom: AppSpacing.sm),
            child: _node(
              key: listKey,
              value: map,
              path: itemPath,
              parentKey: parentKey,
              depth: 0,
              showHeader: false,
              listKey: listKey,
            ),
          ),
        if (expanded && map == null)
          Padding(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: _primitiveControl(listKey, item, itemPath),
          ),
      ],
    );
  }

  Widget _listField({
    required String key,
    required List<dynamic> list,
    required List<Object> path,
    required String parentKey,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.sm,
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          // 标签块内部用 Expanded 对齐信息图标，必须放在有界宽度里；
          // 直接作为 Row 的非弹性子项会拿到无界宽度并中断整组行布局。
          final label = _labelBlock(key, path);
          final control = _primitiveListEditor(key, list, path);
          if (constraints.maxWidth < 560) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                label,
                const SizedBox(height: AppSpacing.sm),
                Row(
                  children: [Flexible(child: control)],
                ),
              ],
            );
          }
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 210,
                child: label,
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Align(
                  alignment: Alignment.centerRight,
                  child: control,
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _scalarField({
    required String key,
    required Object? value,
    required List<Object> path,
    required int depth,
  }) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        AppSpacing.md + depth * 10.0,
        AppSpacing.sm,
        AppSpacing.md,
        AppSpacing.sm,
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final compact = constraints.maxWidth < 560;
          final label = _labelBlock(key, path);
          final control = _primitiveControl(key, value, path);
          final trailing = _trailingFor(key);
          if (compact) {
            final description = advancedKeyDescription(key);
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                label,
                const SizedBox(height: AppSpacing.sm),
                Row(
                  children: [
                    Flexible(child: control),
                    if (trailing != null) ...[
                      const SizedBox(width: AppSpacing.xs),
                      trailing,
                    ],
                  ],
                ),
                if (description != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    description,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: Theme.of(context)
                              .colorScheme
                              .onSurfaceVariant
                              .withValues(alpha: 0.85),
                        ),
                  ),
                ],
              ],
            );
          }
          final field = Row(
            children: [
              SizedBox(width: 210, child: label),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Align(
                  alignment: Alignment.centerRight,
                  child: control,
                ),
              ),
              if (trailing != null) ...[
                const SizedBox(width: AppSpacing.xs),
                trailing,
              ],
            ],
          );
          final description = advancedKeyDescription(key);
          if (description == null) return field;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              field,
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  210 + AppSpacing.md,
                  2,
                  AppSpacing.md,
                  0,
                ),
                child: Text(
                  description,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: Theme.of(context)
                            .colorScheme
                            .onSurfaceVariant
                            .withValues(alpha: 0.85),
                      ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget? _trailingFor(String key) {
    if (_sectionKey != 'platformInfo' || key != 'ROM') return null;
    return IconButton(
      tooltip: '使用本机 MAC',
      onPressed: _readingMac ? null : _readWiredMac,
      icon: _readingMac
          ? const SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : const Icon(Icons.lan_rounded, size: 18),
    );
  }

  Widget _labelBlock(String key, List<Object> path) {
    final theme = Theme.of(context);
    final raw = path.map((e) => e.toString()).join(' / ');
    final description = advancedKeyDescription(key);
    return Tooltip(
      message: description ?? raw,
      waitDuration: const Duration(milliseconds: 500),
      child: Row(
        children: [
          Expanded(
            child: Text(
              advancedKeyLabel(key),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(
                fontSize: 13,
                color: theme.colorScheme.onSurface,
              ),
            ),
          ),
          if (description != null) ...[
            const SizedBox(width: 2),
            InfoDot(message: description, size: 12),
          ],
        ],
      ),
    );
  }

  Widget _subHeader({
    required String key,
    required String trailing,
    String? info,
    List<Widget> actions = const [],
  }) {
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        AppSpacing.sm + 2,
        AppSpacing.sm,
        AppSpacing.xs,
      ),
      child: Row(
        children: [
          Text(
            advancedKeyLabel(key),
            style: theme.textTheme.labelMedium?.copyWith(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: palette.accentStrong,
            ),
          ),
          const SizedBox(width: 6),
          Text(
            trailing,
            style: monoStyle(context, fontSize: 11).copyWith(
              color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.7),
            ),
          ),
          if (info != null) ...[
            const SizedBox(width: 2),
            InfoDot(message: info, size: 12),
          ],
          const Spacer(),
          ...actions,
        ],
      ),
    );
  }

  Widget _primitiveControl(String key, Object? value, List<Object> path) {
    if (value == null) {
      final seed = advancedNullSeedFor(key);
      return _NullValueControl(
        seed: seed,
        onSet: () {
          switch (seed) {
            case AdvancedNullSeed.map:
              _doc.setValueNow(path, advancedMapSeedFor(key));
              break;
            case AdvancedNullSeed.bytes:
              _doc.setValueNow(path, <int>[]);
              break;
            case AdvancedNullSeed.text:
              _doc.setValueNow(path, '');
              break;
          }
        },
      );
    }
    if (value is bool) {
      return Switch(
        value: value,
        onChanged: (next) => _doc.setValueNow(path, next),
      );
    }
    if (value is int || value is double) {
      return _NumberInput(
        key: ValueKey<String>(_pathKey(path)),
        value: value,
        onChanged: (next) => _doc.setValue(path, next),
        onCommit: _doc.flush,
      );
    }
    if (value is List &&
        (value is List<int> ||
            advancedNullSeedFor(key) == AdvancedNullSeed.bytes ||
            (value.isNotEmpty &&
                value.every((item) => item is num)))) {
      final bytes = value
          .whereType<num>()
          .map((item) => item.toInt())
          .toList();
      return _HexBytesInput(
        key: ValueKey<String>(_pathKey(path)),
        bytes: bytes,
        onChanged: (next) => _doc.setValue(path, next),
        onCommit: _doc.flush,
      );
    }
    if (value is List) {
      return _primitiveListEditor(key, value, path);
    }

    final text = value.toString();
    final options = advancedValueOptions(key);
    if (options != null && options.isNotEmpty) {
      return _EnumInput(
        value: text,
        options: options,
        onChanged: (next) => _doc.setValueNow(path, next),
      );
    }

    return _ConfigTextInput(
      key: ValueKey<String>(_pathKey(path)),
      value: text,
      monospace: _isTechnicalKey(key),
      onChanged: (next) => _doc.setValue(path, next),
      onCommit: _doc.flush,
    );
  }

  Widget _primitiveListEditor(
    String key,
    List<dynamic> list,
    List<Object> path,
  ) {
    return _PrimitiveListEditor(
      values: list,
      onAdd: (value) => _doc.addPrimitive(path, value),
      onRemove: (index) => _doc.removeItem(path, index),
    );
  }

  Future<void> _confirmRemove(
    List<Object> listPath,
    int index,
    String summary,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('删除条目'),
        content: Text('确定删除「$summary」吗？此操作只影响当前编辑中的配置。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('删除'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      _doc.removeItem(listPath, index);
    }
  }

  void _selectSection(String key, {String? groupKey}) {
    final index = _sections.indexWhere((spec) => spec.key == key);
    if (index >= 0 && _tabController.index != index) {
      _tabController.animateTo(index);
    }
    setState(() {
      _sectionKey = key;
      _groupKey = groupKey;
    });
    if (_scrollController.hasClients) _scrollController.jumpTo(0);
    if (key == 'platformInfo' && !_platformDefaultsEnsured) {
      _platformDefaultsEnsured = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _ensurePlatformDefaults();
      });
    }
  }

  void _setExpandedForGroup(_GroupSpec group, bool expand) {
    if (group.value is! List) return;
    final list = group.value as List;
    final listPath = group.isBasic
        ? <Object>[_sectionKey]
        : <Object>[_sectionKey, group.key];
    setState(() {
      final key = _pathKey(listPath);
      if (expand) {
        for (var i = 0; i < list.length; i++) {
          _expanded.add('$key/$i');
        }
      } else {
        _expanded.removeWhere((item) => item.startsWith('$key/'));
      }
    });
  }

  int _groupBadge(_GroupSpec group) {
    final value = group.value;
    if (value is List) return value.length;
    if (value is Map) return value.length;
    return 0;
  }

  int _countAllFields() {
    var total = 0;
    for (final spec in _sections) {
      final value = _doc.root[spec.key];
      if (value is Map) {
        total += _countLeaves(value);
      }
    }
    return total;
  }

  int _countLeaves(Object? value) {
    if (value is Map) {
      return value.values.fold(0, (sum, item) => sum + _countLeaves(item));
    }
    if (value is List) {
      return value.fold(0, (sum, item) => sum + _countLeaves(item));
    }
    return 1;
  }

  static bool _isScalar(Object? value) {
    return value == null ||
        value is bool ||
        value is num ||
        value is String ||
        (value is List && _isPrimitiveList(value));
  }

  static bool _isPrimitiveList(Object? value) {
    if (value is! List || value.isEmpty) return false;
    return value.every(
      (item) =>
          item == null ||
          item is bool ||
          item is num ||
          item is String,
    );
  }

  static bool _isTechnicalKey(String key) {
    const technical = {
      'Path',
      'BundlePath',
      'ExecutablePath',
      'PlistPath',
      'pciPath',
      'Find',
      'Replace',
      'Mask',
      'ReplaceMask',
      'TableSignature',
      'OemTableId',
      'ROM',
      'Cpuid1Data',
      'Cpuid1Mask',
      'SystemUUID',
      'MLB',
      'SystemSerialNumber',
      'AudioDevice',
    };
    return technical.contains(key);
  }

  static String _pathKey(List<Object> path) {
    return path.map((segment) => segment.toString()).join('/');
  }

  static String _itemSummary(Map<String, dynamic>? item, int index) {
    if (item == null) return '条目 ${index + 1}';
    const keys = [
      'Name',
      'Path',
      'BundlePath',
      'pciPath',
      'key',
      'Identifier',
      'Comment',
      'Address',
    ];
    for (final key in keys) {
      final value = item[key];
      if (value != null && value.toString().trim().isNotEmpty) {
        return value.toString();
      }
    }
    return '条目 ${index + 1}';
  }
}

class _QuickEntry {
  const _QuickEntry({
    required this.title,
    required this.subtitle,
    required this.value,
  });

  final String title;
  final String subtitle;
  final Map<String, dynamic> value;
}

class _SectionSpec {
  const _SectionSpec(this.key, this.label, this.icon, this.description);

  final String key;
  final String label;
  final IconData icon;
  final String description;
}

class _GroupSpec {
  const _GroupSpec(
    this.key,
    this.label,
    this.value, {
    required this.isBasic,
  });

  final String key;
  final String label;
  final Object? value;
  final bool isBasic;
}

class _SearchHit {
  const _SearchHit({
    required this.sectionKey,
    required this.groupKey,
    required this.path,
    required this.key,
    required this.value,
    required this.label,
    required this.breadcrumb,
  });

  final String sectionKey;
  final String groupKey;
  final List<Object> path;
  final String key;
  final Object? value;
  final String label;
  final String breadcrumb;
}

/// 内置 KEXT 选择对话框：搜索、多选当前软件自带的 Kext。
class _BuiltinKextPickerDialog extends StatefulWidget {
  const _BuiltinKextPickerDialog({
    required this.kexts,
    required this.existingBundlePaths,
  });

  final List<KernelKext> kexts;
  final Set<String> existingBundlePaths;

  @override
  State<_BuiltinKextPickerDialog> createState() =>
      _BuiltinKextPickerDialogState();
}

class _BuiltinKextPickerDialogState extends State<_BuiltinKextPickerDialog> {
  final TextEditingController _searchController = TextEditingController();
  final Set<String> _selected = <String>{};
  String _query = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<KernelKext> get _filtered {
    final query = _query.trim().toLowerCase();
    if (query.isEmpty) return widget.kexts;
    return widget.kexts.where((kext) {
      final haystack = <String>[
        kext.name,
        kext.bundlePath,
        kext.function,
        kext.comment,
        ...kext.note,
      ].join('\n').toLowerCase();
      return haystack.contains(query);
    }).toList();
  }

  List<KernelKext> get _selectedKexts {
    final result = <KernelKext>[];
    for (final kext in widget.kexts) {
      if (_selected.contains(kext.bundlePath) &&
          !widget.existingBundlePaths.contains(kext.bundlePath)) {
        result.add(kext);
      }
    }
    return result;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);
    final filtered = _filtered;
    final selectedCount = _selectedKexts.length;

    return AlertDialog(
      title: Row(
        children: [
          const Expanded(child: Text('添加内置 KEXT')),
          if (selectedCount > 0)
            Padding(
              padding: const EdgeInsets.only(left: AppSpacing.sm),
              child: Text(
                '已选 $selectedCount 个',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: palette.accentStrong,
                ),
              ),
            ),
        ],
      ),
      content: SizedBox(
        width: 620,
        height: 500,
        child: Column(
          children: [
            TextField(
              controller: _searchController,
              decoration: InputDecoration(
                isDense: true,
                prefixIcon: const Icon(Icons.search_rounded, size: 18),
                hintText: '搜索名称、BundlePath 或功能说明',
                border: const OutlineInputBorder(),
                suffixIcon: _query.isEmpty
                    ? null
                    : IconButton(
                        tooltip: '清除搜索',
                        icon: const Icon(Icons.close_rounded, size: 18),
                        onPressed: () {
                          _searchController.clear();
                          setState(() => _query = '');
                        },
                      ),
              ),
              onChanged: (value) => setState(() => _query = value),
            ),
            const SizedBox(height: AppSpacing.sm),
            Expanded(
              child: filtered.isEmpty
                  ? Center(
                      child: Text(
                        '没有匹配的内置 KEXT',
                        style: theme.textTheme.bodySmall,
                      ),
                    )
                  : ListView.separated(
                      itemCount: filtered.length,
                      separatorBuilder: (_, __) => const Divider(height: 1),
                      itemBuilder: (context, index) {
                        final kext = filtered[index];
                        final existing = widget.existingBundlePaths
                            .contains(kext.bundlePath);
                        final checked = _selected.contains(kext.bundlePath);
                        final description = kext.function.isNotEmpty
                            ? kext.function
                            : kext.comment;
                        return CheckboxListTile(
                          dense: true,
                          controlAffinity: ListTileControlAffinity.leading,
                          value: existing ? true : checked,
                          onChanged: existing
                              ? null
                              : (value) {
                                  setState(() {
                                    if (value == true) {
                                      _selected.add(kext.bundlePath);
                                    } else {
                                      _selected.remove(kext.bundlePath);
                                    }
                                  });
                                },
                          title: Text(
                            kext.name.isNotEmpty ? kext.name : kext.bundlePath,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              fontWeight: FontWeight.w500,
                              color: existing
                                  ? theme.colorScheme.onSurfaceVariant
                                  : null,
                            ),
                          ),
                          subtitle: Text(
                            existing
                                ? '${kext.bundlePath} · 已存在于当前配置'
                                : [
                                    kext.bundlePath,
                                    if (description.isNotEmpty) description,
                                  ].join('\n'),
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: selectedCount == 0
              ? null
              : () => Navigator.of(context).pop(_selectedKexts),
          child: Text(selectedCount == 0 ? '添加' : '添加 ($selectedCount)'),
        ),
      ],
    );
  }
}

class _GroupPill extends StatelessWidget {
  const _GroupPill({
    required this.label,
    required this.selected,
    required this.onTap,
    this.badge,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final int? badge;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);
    return InkWell(
      borderRadius: BorderRadius.circular(AppRadius.sm),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: selected ? palette.soft(palette.accent) : Colors.transparent,
          borderRadius: BorderRadius.circular(AppRadius.sm),
          border: Border.all(
            color: selected
                ? palette.accent.withValues(alpha: 0.3)
                : palette.hairline,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: theme.textTheme.bodySmall?.copyWith(
                fontSize: 13,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                color: selected
                    ? palette.accentStrong
                    : theme.colorScheme.onSurfaceVariant,
              ),
            ),
            if (badge != null)
              Padding(
                padding: const EdgeInsets.only(left: 5),
                child: Text(
                  '$badge',
                  style: monoStyle(context, fontSize: 11).copyWith(
                    color: theme.colorScheme.onSurfaceVariant.withValues(
                      alpha: 0.7,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _HeaderAction extends StatelessWidget {
  const _HeaderAction({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Tooltip(
      message: label,
      child: InkResponse(
        onTap: onTap,
        radius: 15,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 4),
          child: Icon(
            icon,
            size: 18,
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ),
    );
  }
}

class _MiniIconButton extends StatelessWidget {
  const _MiniIconButton({
    required this.icon,
    required this.tooltip,
    this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Tooltip(
      message: tooltip,
      child: InkResponse(
        onTap: onTap,
        radius: 14,
        child: Padding(
          padding: const EdgeInsets.all(4),
          child: Icon(
            icon,
            size: 17,
            color: onTap == null
                ? theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.25)
                : theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.8),
          ),
        ),
      ),
    );
  }
}

class _NullValueControl extends StatelessWidget {
  const _NullValueControl({
    required this.seed,
    required this.onSet,
  });

  final AdvancedNullSeed seed;
  final VoidCallback onSet;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final label = switch (seed) {
      AdvancedNullSeed.map => '创建',
      AdvancedNullSeed.bytes => '填写字节',
      AdvancedNullSeed.text => '填写',
    };
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          '未设置',
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.75),
          ),
        ),
        const SizedBox(width: AppSpacing.sm),
        TextButton(
          onPressed: onSet,
          style: TextButton.styleFrom(
            minimumSize: const Size(0, 28),
            padding: const EdgeInsets.symmetric(horizontal: 8),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
          child: Text(label),
        ),
      ],
    );
  }
}

class _EnumInput extends StatelessWidget {
  const _EnumInput({
    required this.value,
    required this.options,
    required this.onChanged,
  });

  final String value;
  final List<String> options;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final items = <String>{...options, value}.toList();
    return SizedBox(
      width: 200,
      height: 32,
      child: DropdownButtonFormField<String>(
        initialValue: value,
        isDense: true,
        isExpanded: true,
        decoration: const InputDecoration(
          isDense: true,
          contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        ),
        style: Theme.of(context).textTheme.bodySmall,
        items: [
          for (final item in items)
            DropdownMenuItem<String>(
              value: item,
              child: Text(item, overflow: TextOverflow.ellipsis),
            ),
        ],
        onChanged: (next) {
          if (next != null) onChanged(next);
        },
      ),
    );
  }
}

class _NumberInput extends StatefulWidget {
  const _NumberInput({
    super.key,
    required this.value,
    required this.onChanged,
    required this.onCommit,
  });

  final Object value;
  final ValueChanged<num> onChanged;
  final VoidCallback onCommit;

  @override
  State<_NumberInput> createState() => _NumberInputState();
}

class _NumberInputState extends State<_NumberInput> {
  late final TextEditingController _controller =
      TextEditingController(text: widget.value.toString());
  late final FocusNode _focusNode = FocusNode();

  @override
  void initState() {
    super.initState();
    _focusNode.addListener(() {
      if (!_focusNode.hasFocus) _commit();
    });
  }

  @override
  void didUpdateWidget(_NumberInput oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_focusNode.hasFocus && widget.value.toString() != _controller.text) {
      _controller.text = widget.value.toString();
    }
  }

  @override
  void dispose() {
    _focusNode.dispose();
    _controller.dispose();
    super.dispose();
  }

  void _commit() {
    final text = _controller.text.trim();
    if (text.isEmpty || text == '-') {
      _controller.text = widget.value.toString();
      return;
    }
    if (widget.value is int) {
      final parsed = int.tryParse(text);
      if (parsed == null) {
        _controller.text = widget.value.toString();
        return;
      }
      widget.onChanged(parsed);
    } else {
      final parsed = double.tryParse(text);
      if (parsed == null) {
        _controller.text = widget.value.toString();
        return;
      }
      widget.onChanged(parsed);
    }
    widget.onCommit();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 150,
      height: 32,
      child: TextField(
        controller: _controller,
        focusNode: _focusNode,
        textAlign: TextAlign.right,
        style: monoStyle(context, fontSize: 12),
        keyboardType: const TextInputType.numberWithOptions(
          signed: true,
          decimal: true,
        ),
        decoration: const InputDecoration(
          isDense: true,
          contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        ),
        onChanged: (text) {
          if (text.trim().isEmpty || text.trim() == '-') return;
          if (widget.value is int) {
            final parsed = int.tryParse(text.trim());
            if (parsed != null) widget.onChanged(parsed);
          } else {
            final parsed = double.tryParse(text.trim());
            if (parsed != null) widget.onChanged(parsed);
          }
        },
        onSubmitted: (_) => _commit(),
      ),
    );
  }
}

class _ConfigTextInput extends StatefulWidget {
  const _ConfigTextInput({
    super.key,
    required this.value,
    required this.onChanged,
    required this.onCommit,
    this.monospace = false,
  });

  final String value;
  final ValueChanged<String> onChanged;
  final VoidCallback onCommit;
  final bool monospace;

  @override
  State<_ConfigTextInput> createState() => _ConfigTextInputState();
}

class _ConfigTextInputState extends State<_ConfigTextInput> {
  late final TextEditingController _controller =
      TextEditingController(text: widget.value);
  late final FocusNode _focusNode = FocusNode();

  @override
  void initState() {
    super.initState();
    _focusNode.addListener(() {
      if (!_focusNode.hasFocus) widget.onCommit();
    });
  }

  @override
  void didUpdateWidget(_ConfigTextInput oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_focusNode.hasFocus && widget.value != _controller.text) {
      _controller.text = widget.value;
    }
  }

  @override
  void dispose() {
    _focusNode.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: const BoxConstraints(minWidth: 160, maxWidth: 360),
      child: SizedBox(
        height: 32,
        child: TextField(
          controller: _controller,
          focusNode: _focusNode,
          style: widget.monospace
              ? monoStyle(context, fontSize: 12)
              : Theme.of(context).textTheme.bodySmall,
          decoration: const InputDecoration(
            isDense: true,
            contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          ),
          onChanged: widget.onChanged,
          onSubmitted: (_) => widget.onCommit(),
        ),
      ),
    );
  }
}

class _HexBytesInput extends StatefulWidget {
  const _HexBytesInput({
    super.key,
    required this.bytes,
    required this.onChanged,
    required this.onCommit,
  });

  final List<int> bytes;
  final ValueChanged<List<int>> onChanged;
  final VoidCallback onCommit;

  @override
  State<_HexBytesInput> createState() => _HexBytesInputState();
}

class _HexBytesInputState extends State<_HexBytesInput> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.bytes
        .map((byte) => byte.toRadixString(16).padLeft(2, '0'))
        .join(' '),
  );
  late final FocusNode _focusNode = FocusNode();

  @override
  void initState() {
    super.initState();
    _focusNode.addListener(() {
      if (!_focusNode.hasFocus) widget.onCommit();
    });
  }

  @override
  void didUpdateWidget(_HexBytesInput oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_focusNode.hasFocus && widget.bytes != oldWidget.bytes) {
      _controller.text = widget.bytes
          .map((byte) => byte.toRadixString(16).padLeft(2, '0'))
          .join(' ');
    }
  }

  @override
  void dispose() {
    _focusNode.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: const BoxConstraints(minWidth: 180, maxWidth: 360),
      child: SizedBox(
        height: 32,
        child: TextField(
          controller: _controller,
          focusNode: _focusNode,
          style: monoStyle(context, fontSize: 12),
          decoration: const InputDecoration(
            isDense: true,
            hintText: '十六进制字节，空格分隔',
            contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          ),
          inputFormatters: [
            FilteringTextInputFormatter.allow(RegExp(r'[0-9a-fA-F\s]')),
          ],
          onChanged: (text) {
            final compact = text.replaceAll(RegExp(r'\s'), '');
            if (compact.length.isOdd) return;
            if (!RegExp(r'^[0-9a-fA-F]*$').hasMatch(compact)) return;
            final result = <int>[];
            for (var i = 0; i < compact.length; i += 2) {
              result.add(int.parse(compact.substring(i, i + 2), radix: 16));
            }
            widget.onChanged(result);
          },
          onSubmitted: (_) => widget.onCommit(),
        ),
      ),
    );
  }
}

class _PrimitiveListEditor extends StatefulWidget {
  const _PrimitiveListEditor({
    required this.values,
    required this.onAdd,
    required this.onRemove,
  });

  final List<dynamic> values;
  final ValueChanged<String> onAdd;
  final ValueChanged<int> onRemove;

  @override
  State<_PrimitiveListEditor> createState() => _PrimitiveListEditorState();
}

class _PrimitiveListEditorState extends State<_PrimitiveListEditor> {
  final TextEditingController _controller = TextEditingController();
  final FocusNode _focusNode = FocusNode();

  @override
  void dispose() {
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _add() {
    final text = _controller.text.trim();
    if (text.isEmpty) return;
    widget.onAdd(text);
    _controller.clear();
    _focusNode.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Wrap(
          spacing: 4,
          runSpacing: 4,
          alignment: WrapAlignment.end,
          children: [
            for (var i = 0; i < widget.values.length; i++)
              Container(
                padding: const EdgeInsets.only(left: 7, right: 3),
                decoration: BoxDecoration(
                  color: palette.surfaceMuted,
                  borderRadius: BorderRadius.circular(AppRadius.sm),
                  border: Border.all(color: palette.hairline),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 220),
                      child: Text(
                        widget.values[i]?.toString() ?? 'null',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: monoStyle(context, fontSize: 11.5),
                      ),
                    ),
                    InkResponse(
                      onTap: () => widget.onRemove(i),
                      radius: 10,
                      child: Padding(
                        padding: const EdgeInsets.all(3),
                        child: Icon(
                          Icons.close_rounded,
                          size: 12,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
        const SizedBox(height: 4),
        SizedBox(
          width: 190,
          height: 30,
          child: TextField(
            controller: _controller,
            focusNode: _focusNode,
            style: Theme.of(context).textTheme.bodySmall,
            decoration: const InputDecoration(
              isDense: true,
              hintText: '输入后回车添加',
              contentPadding:
                  EdgeInsets.symmetric(horizontal: 8, vertical: 5),
            ),
            onSubmitted: (_) => _add(),
          ),
        ),
      ],
    );
  }
}
