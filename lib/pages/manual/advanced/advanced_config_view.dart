import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:oktoast/oktoast.dart';
import 'package:quickefi/pages/shared/widgets/app_ui.dart';
import 'package:quickefi/utils/app_design.dart';
import 'package:quickefi/utils/config/advanced/advanced_config_document.dart';
import 'package:quickefi/utils/config/advanced/advanced_config_labels.dart';
import 'package:quickefi/utils/config/models/platform_info/pi_generic.dart';
import 'package:quickefi/utils/config/support/smbios_code_service.dart';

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
  static const double _contentMaxWidth = 960;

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
                    _buildSmbiosCard(context, theme),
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

  /// SMBIOS 五码操作卡：随机生成 / 读取本机 MAC，固定在平台信息分区顶部。
  Widget _buildSmbiosCard(BuildContext context, ThemeData theme) {
    final palette = AppPalette.of(context);
    final generic = _doc.valueAt(['platformInfo', 'Generic']);
    final fields = generic is Map ? generic : const <Object?, Object?>{};
    String text(String key) => (fields[key] ?? '').toString().trim();

    final codes = <(String, String)>[
      ('机型', text('SystemProductName')),
      ('序列号', text('SystemSerialNumber')),
      ('MLB', text('MLB')),
      ('UUID', text('SystemUUID')),
      ('ROM', _formatRom(fields['ROM'])),
    ];

    final randomButton = FilledButton.icon(
      onPressed: _randomizeSmbios,
      icon: const Icon(Icons.casino_rounded, size: 18),
      label: const Text('随机五码'),
      style: const ButtonStyle(
        minimumSize: WidgetStatePropertyAll(Size(132, 40)),
      ),
    );
    final macButton = FilledButton.tonalIcon(
      onPressed: _readingMac ? null : _readWiredMac,
      icon: _readingMac
          ? const SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : const Icon(Icons.lan_rounded, size: 18),
      label: Text(_readingMac ? '读取中…' : '读取当前机器 MAC'),
      style: ButtonStyle(
        minimumSize: const WidgetStatePropertyAll(Size(0, 40)),
        side: WidgetStatePropertyAll(
          BorderSide(color: palette.accent.withValues(alpha: 0.45)),
        ),
      ),
    );

    final title = Row(
      children: [
        const AppIconBadge(icon: Icons.fingerprint_rounded, size: 36),
        const SizedBox(width: AppSpacing.md),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text(
                    'SMBIOS 五码',
                    style: theme.textTheme.titleSmall?.copyWith(fontSize: 14),
                  ),
                  const SizedBox(width: 4),
                  const InfoDot(
                    message: '随机五码会一次生成机型、序列号、MLB、UUID 与 ROM；'
                        '「读取当前机器 MAC」读取本机有线网卡的 MAC 并写入 ROM。'
                        '请勿使用真实 Apple 设备的序列号。',
                    size: 14,
                  ),
                ],
              ),
              const SizedBox(height: 2),
              Text(
                '一键生成机型与序列号，或把有线网卡 MAC 写入 ROM',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ],
    );

    return Container(
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: palette.soft(palette.accent),
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: palette.accent.withValues(alpha: 0.28)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LayoutBuilder(
            builder: (context, constraints) {
              if (constraints.maxWidth < 700) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    title,
                    const SizedBox(height: AppSpacing.md),
                    Wrap(
                      spacing: AppSpacing.sm,
                      runSpacing: AppSpacing.sm,
                      children: [randomButton, macButton],
                    ),
                  ],
                );
              }
              return Row(
                children: [
                  Expanded(child: title),
                  const SizedBox(width: AppSpacing.lg),
                  randomButton,
                  const SizedBox(width: AppSpacing.sm),
                  macButton,
                ],
              );
            },
          ),
          const SizedBox(height: AppSpacing.md),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: [
              for (final code in codes) _CodeChip(label: code.$1, value: code.$2),
            ],
          ),
        ],
      ),
    );
  }

  /// 平台信息里的 Generic 为空时，先补全结构，避免写入被静默丢弃。
  void _ensureGeneric() {
    if (_doc.valueAt(['platformInfo', 'Generic']) is Map) return;
    _doc.setValueNow(
      ['platformInfo', 'Generic'],
      advancedMapSeedFor('Generic'),
    );
  }

  void _randomizeSmbios() {
    _ensureGeneric();
    final value = _doc.valueAt(['platformInfo', 'Generic']);
    final current = value is Map
        ? PlatformInfoGeneric.fromJson(Map<String, dynamic>.from(value))
        : PlatformInfoGeneric();
    final next = SmbiosCodeService.randomize(current);
    _doc.setValueNow(
      ['platformInfo', 'Generic', 'SystemProductName'],
      next.systemProductName,
    );
    _doc.setValueNow(
      ['platformInfo', 'Generic', 'SystemSerialNumber'],
      next.systemSerialNumber,
    );
    _doc.setValueNow(['platformInfo', 'Generic', 'MLB'], next.mlb);
    _doc.setValueNow(
      ['platformInfo', 'Generic', 'SystemUUID'],
      next.systemUUID,
    );
    _doc.setValueNow(['platformInfo', 'Generic', 'ROM'], next.rom);
    showToast('已随机生成 SMBIOS 五码');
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
                trailing: '${entries.length} 项',
                info: path.map((e) => e.toString()).join(' / '),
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
          if (showHeader && list.isNotEmpty && !allExpanded)
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.md,
                AppSpacing.xs,
                AppSpacing.md,
                AppSpacing.sm,
              ),
              child: Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: () => _doc.addItem(
                    path,
                    listKey: key,
                    parentKey: parentKey,
                  ),
                  icon: const Icon(Icons.add_rounded, size: 15),
                  label: const Text('添加一项'),
                ),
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
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _labelBlock(key, path),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Align(
              alignment: Alignment.centerRight,
              child: _primitiveListEditor(key, list, path),
            ),
          ),
        ],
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
          if (compact) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                label,
                const SizedBox(height: AppSpacing.sm),
                Align(alignment: Alignment.centerLeft, child: control),
              ],
            );
          }
          return Row(
            children: [
              SizedBox(width: 210, child: label),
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

  Widget _labelBlock(String key, List<Object> path) {
    final theme = Theme.of(context);
    final raw = path.map((e) => e.toString()).join(' / ');
    return Tooltip(
      message: raw,
      waitDuration: const Duration(milliseconds: 500),
      child: Text(
        advancedKeyLabel(key),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: theme.textTheme.bodySmall?.copyWith(
          fontSize: 13,
          color: theme.colorScheme.onSurface,
        ),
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
    if (value is List<int>) {
      return _HexBytesInput(
        key: ValueKey<String>(_pathKey(path)),
        bytes: value,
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

class _CodeChip extends StatelessWidget {
  const _CodeChip({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);
    final empty = value.isEmpty;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: palette.surface.withValues(alpha: palette.isDark ? 0.6 : 0.78),
        borderRadius: BorderRadius.circular(AppRadius.sm),
        border: Border.all(color: palette.hairline),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(width: 8),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 280),
            child: Text(
              empty ? '未设置' : value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: empty
                  ? theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant.withValues(
                        alpha: 0.7,
                      ),
                    )
                  : monoStyle(context, fontSize: 12),
            ),
          ),
        ],
      ),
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
