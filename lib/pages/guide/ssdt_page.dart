import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:oktoast/oktoast.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';
import 'package:quickefi/application/guide/guide_session.dart';
import 'package:quickefi/pages/guide/widgets/guide_step_footer.dart';
import 'package:quickefi/pages/shared/widgets/app_card.dart';
import 'package:quickefi/pages/shared/widgets/app_frame.dart';
import 'package:quickefi/pages/shared/widgets/app_tabs.dart';
import 'package:quickefi/pages/shared/widgets/app_ui.dart';
import 'package:quickefi/pages/shared/widgets/setting_controls.dart';
import 'package:quickefi/pages/ssdt/ssdt_source_editor.dart';
import 'package:quickefi/utils/app_design.dart';
import 'package:quickefi/utils/asset_util.dart';
import 'package:quickefi/utils/config/build/config_rule_engine.dart';
import 'package:quickefi/utils/config/models/acpi/acpi_add_item.dart';
import 'package:quickefi/utils/config/services/config_service.dart';
import 'package:quickefi/utils/file_util.dart';
import 'package:quickefi/utils/hardware/ssdt/ssdt_aml_inspector.dart';
import 'package:quickefi/utils/hardware/ssdt/ssdt_catalog_metadata.dart';
import 'package:quickefi/utils/hardware/ssdt/ssdt_edit_service.dart';
import 'package:quickefi/utils/hardware/ssdt/ssdt_generation_service.dart';
import 'package:quickefi/utils/hardware/ssdt/ssdt_platform_catalog.dart';
import 'package:quickefi/utils/hardware/ssdt/ssdt_selection.dart';
import 'package:quickefi/utils/ssdttool/config.dart';
import 'package:quickefi/utils/ssdttool/manager.dart';

/// 定制 SSDT：平台目录与内置预置合并为按用途分类的 SSDT 库，
/// 提取页负责识别 OEM 表类型并提示与基础项的冲突。
class SsdtPage extends StatefulWidget {
  const SsdtPage({super.key});

  @override
  State<SsdtPage> createState() => _SsdtPageState();
}

class _SsdtPageState extends State<SsdtPage>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 2, vsync: this);
  late final ConfigService _configService = ConfigService();
  late final GuideSession _session = context.read<GuideSession>();

  List<SsdtItem> _catalogItems = const [];
  List<AcpiAddItem> _autoItems = const [];
  List<SsdtCatalogEntry> _entries = const [];
  List<File> _extractedFiles = const [];
  List<String> _availableAssets = const [];
  Map<String, SsdtInspection> _inspections = const {};
  String _catalogSignature = '';

  bool _generating = false;
  bool _extracting = false;
  bool _assetsLoading = false;

  @override
  void initState() {
    super.initState();
    _session.addListener(_onSessionChanged);
    _reloadCatalog();
    final source = _session.acpiSourceDirectory;
    if (source.isNotEmpty) {
      _extractedFiles = _listAcpiTables(Directory(source));
      _inspectExtractedFiles();
    }
    _loadAvailableAssets();
  }

  @override
  void dispose() {
    _session.removeListener(_onSessionChanged);
    _tabs.dispose();
    super.dispose();
  }

  void _onSessionChanged() {
    if (!mounted) return;
    _reloadCatalog(force: false);
    setState(() {});
  }

  String _signature() {
    final model = _configService.configModel;
    return '${model.cpuType.name}|${model.platformType.name}|'
        '${model.platformCode}';
  }

  void _reloadCatalog({bool force = true}) {
    final signature = _signature();
    if (!force && signature == _catalogSignature) return;
    _catalogSignature = signature;
    final model = _configService.configModel;
    _catalogItems = SsdtPlatformCatalog.items(
      model.cpuType,
      model.platformType,
      model.platformCode,
    );
    _autoItems = ConfigRuleEngine(_configService).addOtherSSDTs();
    _rebuildEntries();
  }

  void _rebuildEntries() {
    _entries = SsdtCatalogMetadata.build(
      catalogItems: _catalogItems,
      autoItems: _autoItems,
      assetNames: _availableAssets,
    );
  }

  // --- SSDT 库 --------------------------------------------------------------

  bool _isEntrySelected(SsdtCatalogEntry entry) {
    if (entry.isAuto) return !_session.isBaseExcluded(entry.autoItem!.path);
    final catalogItem = entry.catalogItem;
    if (catalogItem != null) {
      return _session.selectedCatalogKeys.contains(catalogItem.key);
    }
    final assetName = entry.assetName;
    return assetName != null && _session.selectedAssetNames.contains(assetName);
  }

  void _toggleEntry(SsdtCatalogEntry entry, bool selected) {
    if (entry.isAuto) {
      _session.setBaseExcluded(entry.autoItem!.path, !selected);
      return;
    }
    final catalogItem = entry.catalogItem;
    if (catalogItem != null) {
      _session.toggleCatalogKey(catalogItem.key, selected);
      return;
    }
    final assetName = entry.assetName;
    if (assetName != null) {
      _session.toggleAssetName(assetName, selected);
    }
  }

  int get _selectedEntryCount => _entries.where(_isEntrySelected).length;

  bool _entryOwned(SsdtCatalogEntry entry) {
    final staging = _session.stagingDirectory;
    if (staging.isEmpty) return false;
    final target = entry.name.toUpperCase();
    for (final name in _session.ownedFiles) {
      final base = p.basenameWithoutExtension(name).toUpperCase();
      if (base == target || base.startsWith('$target-')) {
        return true;
      }
    }
    return false;
  }

  String _entrySourceLabel(SsdtCatalogEntry entry) {
    if (entry.isAuto) return '平台自动';
    final catalogItem = entry.catalogItem;
    if (catalogItem != null) {
      return switch (catalogItem.group) {
        SsdtItemGroup.basic => '基础',
        SsdtItemGroup.recommend => '推荐',
        SsdtItemGroup.optional => '可选',
      };
    }
    return '内置预置';
  }

  Future<List<File>> _generateItems(List<SsdtItem> items) async {
    final staging = await _session.ensureStaging();
    final model = _configService.configModel;
    final files = await SsdtGenerationService.generate(
      selection: SsdtSelection(
        cpuType: model.cpuType,
        platformType: model.platformType,
        platformCode: model.platformCode,
        items: items,
      ),
      outputDirectory: staging,
      acpiTablesPath: _session.acpiSourceDirectory,
    );
    await _session.registerAmlFiles(files);
    return files;
  }

  Future<File?> _copyAssetToStaging(String assetName) async {
    final staging = await _session.ensureStaging();
    final copied = await AssetUtils.copyAssetsToDirectory(
      'assets/acpi/$assetName',
      staging,
      replaceExisting: true,
    );
    return copied ? File(p.join(staging, assetName)) : null;
  }

  Future<void> _applySelection() async {
    if (_generating) return;
    final catalogItems = <SsdtItem>[];
    final assetNames = <String>[];
    for (final entry in _entries) {
      if (entry.isAuto) continue;
      final catalogItem = entry.catalogItem;
      if (catalogItem != null) {
        if (_session.selectedCatalogKeys.contains(catalogItem.key)) {
          catalogItems.add(catalogItem);
        }
        continue;
      }
      final assetName = entry.assetName;
      if (assetName != null &&
          _session.selectedAssetNames.contains(assetName)) {
        assetNames.add(assetName);
      }
    }
    if (catalogItems.isEmpty && assetNames.isEmpty) {
      showToast('请勾选平台生成或内置预置项（自动项无需应用）');
      return;
    }

    setState(() => _generating = true);
    var generated = 0;
    var copied = 0;
    String? error;
    try {
      if (catalogItems.isNotEmpty) {
        try {
          final files = await _generateItems(catalogItems);
          generated = files.length;
        } catch (e) {
          error = '$e';
        }
      }
      if (assetNames.isNotEmpty) {
        try {
          final files = <File>[];
          for (final name in assetNames) {
            final file = await _copyAssetToStaging(name);
            if (file != null) files.add(file);
          }
          await _session.registerAmlFiles(files);
          copied = files.length;
        } catch (e) {
          error ??= '$e';
        }
      }
      if (!mounted) return;
      if (error == null) {
        showToast('已生成 $generated 个、加入 $copied 个 SSDT');
      } else {
        showToast('部分完成：生成 $generated 个、加入 $copied 个；$error');
      }
    } finally {
      if (mounted) setState(() => _generating = false);
    }
  }

  Future<File?> _findOwnedFile(SsdtCatalogEntry entry) async {
    final staging = _session.stagingDirectory;
    if (staging.isEmpty) return null;
    final target = entry.name.toUpperCase();
    for (final name in _session.ownedFiles) {
      final base = p.basenameWithoutExtension(name).toUpperCase();
      if (base == target || base.startsWith('$target-')) {
        final file = File(p.join(staging, name));
        if (file.existsSync()) return file;
      }
    }
    return null;
  }

  Future<void> _openSourceEditor(File file) async {
    final source = await SsdtEditService.decompile(file);
    if (!mounted) return;
    final edited = await SsdtSourceEditor.show(
      context,
      title: '${p.basename(file.path)} 源码',
      source: source,
    );
    if (edited == null || edited.trim().isEmpty) return;
    await SsdtEditService.compile(edited, file);
    await _session.registerAmlFiles([file]);
    if (mounted) showToast('已编译并保存 ${p.basename(file.path)}');
  }

  Future<void> _editEntry(SsdtCatalogEntry entry) async {
    if (_generating) return;
    setState(() => _generating = true);
    try {
      var file = await _findOwnedFile(entry);
      if (file == null && entry.catalogItem != null && !entry.isAuto) {
        try {
          final files = await _generateItems([entry.catalogItem!]);
          if (files.isNotEmpty) file = files.first;
        } catch (_) {
          // 生成失败时回退到内置预置，保证仍可查看/编辑源码。
        }
      }
      if (file == null && entry.assetName != null) {
        file = await _copyAssetToStaging(entry.assetName!);
      }
      if (file == null) {
        throw StateError('该 SSDT 需要先生成或加入 EFI 后才能编辑');
      }
      if (!mounted) return;
      await _openSourceEditor(file);
    } catch (error) {
      if (mounted) showToast('编辑失败：$error');
    } finally {
      if (mounted) setState(() => _generating = false);
    }
  }

  Future<void> _addCustomSsdt() async {
    final staging = await _session.ensureStaging();
    if (!mounted) return;
    final source = await SsdtSourceEditor.show(
      context,
      title: '新增自定义 SSDT',
      source: SsdtEditService.templates['基础 SSDT']!,
    );
    if (source == null || source.trim().isEmpty) return;
    setState(() => _generating = true);
    try {
      final target = File(p.join(staging, 'SSDT-CUSTOM.aml'));
      await SsdtEditService.compile(source, target);
      await _session.registerAmlFiles([target]);
      if (mounted) showToast('已保存自定义 SSDT');
    } catch (error) {
      if (mounted) showToast('编译失败：$error');
    } finally {
      if (mounted) setState(() => _generating = false);
    }
  }

  Future<void> _loadAvailableAssets() async {
    if (_assetsLoading) return;
    _assetsLoading = true;
    try {
      final manifest = await AssetManifest.loadFromAssetBundle(rootBundle);
      final names = manifest
          .listAssets()
          .where((path) =>
              path.startsWith('assets/acpi/') && path.endsWith('.aml'))
          .map((path) => p.basename(path))
          .toList()
        ..sort();
      if (!mounted) return;
      setState(() {
        _availableAssets = names;
        _rebuildEntries();
      });
    } catch (error) {
      if (mounted) showToast('读取预置 SSDT 失败：$error');
    } finally {
      _assetsLoading = false;
    }
  }

  Future<void> _importLocalFiles() async {
    final result = await FilePicker.platform.pickFiles(
      dialogTitle: '选择 AML / DSL 文件',
      allowMultiple: true,
      type: FileType.custom,
      allowedExtensions: const ['aml', 'dsl'],
    );
    final paths =
        result?.files.map((file) => file.path).whereType<String>().toList() ??
            const [];
    if (paths.isEmpty) return;
    setState(() => _generating = true);
    try {
      final staging = await _session.ensureStaging();
      final files = <File>[];
      for (final path in paths) {
        final source = File(path);
        if (path.toLowerCase().endsWith('.dsl')) {
          final target = File(
            p.join(staging, '${p.basenameWithoutExtension(path)}.aml'),
          );
          await SsdtEditService.compile(await source.readAsString(), target);
          files.add(target);
        } else {
          final target = File(p.join(staging, p.basename(path)));
          await source.copy(target.path);
          files.add(target);
        }
      }
      await _session.registerAmlFiles(files);
      if (mounted) showToast('已导入 ${files.length} 个 SSDT');
    } catch (error) {
      if (mounted) showToast('导入失败：$error');
    } finally {
      if (mounted) setState(() => _generating = false);
    }
  }

  // --- 提取 SSDT ------------------------------------------------------------

  Future<void> _dumpFromLocal() async {
    if (_extracting) return;
    setState(() => _extracting = true);
    try {
      final directory = await Directory.systemTemp.createTemp('quickefi_acpi_');
      final manager = ACPIToolManager(
        acpiConfig: AcpiConfig(
          outputDirectory: directory.path,
          acpiDirectory: directory.path,
          overwriteEFI: false,
        ),
      );
      final path = await manager.dumpTables(directory.path);
      if (path == null || path.isEmpty) {
        throw StateError('ACPI 提取失败，请以管理员身份运行或手动选择 ACPI 目录');
      }
      _session.acpiSourceDirectory = path;
      final files = _listAcpiTables(Directory(path));
      if (!mounted) return;
      setState(() {
        _extractedFiles = files;
        _inspectExtractedFiles();
      });
      showToast(files.isEmpty ? '未找到 SSDT 表' : '已提取 ${files.length} 个 SSDT 表');
    } catch (error) {
      if (mounted) showToast('$error');
    } finally {
      if (mounted) setState(() => _extracting = false);
    }
  }

  Future<void> _pickAcpiDirectory() async {
    final selected = await FilePicker.platform.getDirectoryPath(
      dialogTitle: '选择已提取的 ACPI 表目录',
    );
    if (selected == null || selected.isEmpty || !mounted) return;
    _session.acpiSourceDirectory = selected;
    final files = _listAcpiTables(Directory(selected));
    setState(() {
      _extractedFiles = files;
      _inspectExtractedFiles();
    });
    showToast(files.isEmpty ? '该目录没有 SSDT 表' : '找到 ${files.length} 个 SSDT 表');
  }

  void _refreshExtracted() {
    final directory = _session.acpiSourceDirectory;
    if (directory.isEmpty) return;
    setState(() {
      _extractedFiles = _listAcpiTables(Directory(directory));
      _inspectExtractedFiles();
    });
  }

  void _inspectExtractedFiles() {
    _inspections = {
      for (final file in _extractedFiles)
        p.basename(file.path): SsdtAmlInspector.inspectFile(file),
    };
  }

  List<File> _listAcpiTables(Directory directory) {
    if (!directory.existsSync()) return const [];
    return directory.listSync().whereType<File>().where((file) {
      final name = p.basename(file.path).toUpperCase();
      if (!name.startsWith('SSDT')) return false;
      return name.endsWith('.AML') || name.endsWith('.DAT');
    }).toList()
      ..sort((a, b) => p.basename(a.path).compareTo(p.basename(b.path)));
  }

  Future<void> _addExtracted(List<File> files) async {
    if (files.isEmpty) return;
    final baseNames = _activeBaseNames();
    final conflicts = <String>{};
    for (final file in files) {
      final inspection = _inspections[p.basename(file.path)];
      if (inspection == null) continue;
      conflicts.addAll(
        conflictingBaseNames(baseNames: baseNames, inspection: inspection),
      );
    }
    if (conflicts.isNotEmpty) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('检测到 SSDT 冲突'),
          content: Text(
            '以下 SSDT 库项目与将要加入的提取表冲突：\n'
            '${conflicts.join('、')}\n\n'
            '是否加入提取表，并关闭 SSDT 库中的冲突项？',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('关闭冲突项并加入'),
            ),
          ],
        ),
      );
      if (confirmed != true) return;
      for (final entry in _entries) {
        if (!conflicts.contains(entry.name)) continue;
        if (entry.isAuto) {
          _session.setBaseExcluded(entry.autoItem!.path, true);
        } else if (entry.catalogItem != null) {
          _session.toggleCatalogKey(entry.catalogItem!.key, false);
        } else if (entry.assetName != null) {
          _session.toggleAssetName(entry.assetName!, false);
        }
      }
    }
    setState(() => _generating = true);
    try {
      final staging = await _session.ensureStaging();
      final copied = <File>[];
      for (final file in files) {
        final target = File(p.join(staging, p.basename(file.path)));
        if (p.equals(file.path, target.path)) {
          copied.add(target);
        } else {
          await file.copy(target.path);
          copied.add(target);
        }
      }
      await _session.registerAmlFiles(copied);
      if (mounted) showToast('已加入 ${copied.length} 个 SSDT');
    } catch (error) {
      if (mounted) showToast('加入失败：$error');
    } finally {
      if (mounted) setState(() => _generating = false);
    }
  }

  Future<void> _editExtracted(File file) async {
    if (_generating) return;
    setState(() => _generating = true);
    try {
      final staging = await _session.ensureStaging();
      final target = File(p.join(staging, p.basename(file.path)));
      await file.copy(target.path);
      await _openSourceEditor(target);
    } catch (error) {
      if (mounted) showToast('编辑失败：$error');
    } finally {
      if (mounted) setState(() => _generating = false);
    }
  }

  Set<String> _activeBaseNames() {
    final names = <String>{};
    for (final auto in _autoItems) {
      if (!_session.isBaseExcluded(auto.path)) {
        names.add(p.basenameWithoutExtension(auto.path));
      }
    }
    for (final entry in _entries) {
      if (entry.isAuto) continue;
      final catalogItem = entry.catalogItem;
      if (catalogItem != null &&
          _session.selectedCatalogKeys.contains(catalogItem.key)) {
        names.add(entry.name);
        continue;
      }
      final assetName = entry.assetName;
      if (assetName != null &&
          _session.selectedAssetNames.contains(assetName)) {
        names.add(entry.name);
      }
    }
    return names;
  }

  // --- 页面 -----------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final model = _configService.configModel;

    return AppPageShell(
      title: '定制SSDT',
      icon: Icons.developer_board_outlined,
      trailing: AppPill(
        '${model.cpuType.name.toUpperCase()} · ${model.platformCode}',
        tone: AppTone.neutral,
      ),
      bottomBar: GuideStepFooter(
        onBack: () => context.go('/guide/wizard'),
        backLabel: '上一步',
        onNext: () => context.go('/guide/usb'),
        nextLabel: '下一步：定制 XHCI',
        extraSummary: [
          AppPill(
            _session.ownedFiles.isEmpty
                ? '未加入自定义 SSDT'
                : '${_session.ownedFiles.length} 个 SSDT',
            tone:
                _session.ownedFiles.isEmpty ? AppTone.neutral : AppTone.success,
            icon: Icons.description_outlined,
          ),
        ],
      ),
      tabs: AppTabs(
        variant: AppTabVariant.underline,
        controller: _tabs,
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.pageGutter,
        ),
        tabs: [
          Tab(text: 'SSDT 库（${_entries.length}）'),
          Tab(
            text: '提取 SSDT'
                '${_extractedFiles.isEmpty ? '' : '（${_extractedFiles.length}）'}',
          ),
        ],
      ),
      body: TabBarView(
        controller: _tabs,
        children: [
          _buildLibraryTab(context),
          _buildExtractTab(context),
        ],
      ),
    );
  }

  Widget _buildLibraryTab(BuildContext context) {
    final theme = Theme.of(context);
    return ListView(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.pageGutter,
        AppSpacing.md,
        AppSpacing.pageGutter,
        AppSpacing.xxl,
      ),
      children: [
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: AppLayout.pageMaxWidth),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        '平台基础、推荐项与内置预置已合并，按用途分类；'
                        '勾选后统一生成或加入 EFI。',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    OutlinedButton.icon(
                      onPressed: _generating ? null : _importLocalFiles,
                      icon: const Icon(Icons.file_upload_outlined, size: 17),
                      label: const Text('导入本地文件'),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.md),
                _buildLibraryActionBar(context),
                for (final category in SsdtCategory.values)
                  ..._buildCategorySection(context, category),
                const SizedBox(height: AppSpacing.md),
                _buildOwnedList(context),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildLibraryActionBar(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        Text(
          '已选 $_selectedEntryCount 项',
          style: theme.textTheme.labelSmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const Spacer(),
        OutlinedButton.icon(
          onPressed: _generating ? null : _addCustomSsdt,
          icon: const Icon(Icons.post_add_rounded, size: 17),
          label: const Text('自定义 SSDT'),
        ),
        const SizedBox(width: AppSpacing.sm),
        FilledButton.icon(
          onPressed: _generating ? null : _applySelection,
          icon: _generating
              ? const SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.playlist_add_check_rounded, size: 18),
          label: Text(_generating ? '正在处理…' : '应用所选'),
        ),
      ],
    );
  }

  Iterable<Widget> _buildCategorySection(
    BuildContext context,
    SsdtCategory category,
  ) sync* {
    final entries =
        _entries.where((entry) => entry.category == category).toList();
    if (entries.isEmpty) return;
    final selected = entries.where(_isEntrySelected).length;

    yield AppSectionLabel(
      category.label,
      trailing: Text(
        '$selected/${entries.length}',
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
      ),
    );
    yield AppCard(
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          for (var i = 0; i < entries.length; i++) ...[
            if (i > 0)
              Divider(
                height: 1,
                thickness: 1,
                color: AppPalette.of(context).hairline.withValues(alpha: 0.55),
              ),
            _buildEntryRow(context, entries[i]),
          ],
        ],
      ),
    );
  }

  ({String label, AppTone tone})? _libraryConflictLabel(
    SsdtCatalogEntry entry,
  ) {
    final entryKeys = SsdtCatalogMetadata.featureKeysOf(entry.name);
    if (entryKeys.isEmpty) return null;
    final added = <SsdtInspection>[];
    final pending = <SsdtInspection>[];
    for (final file in _extractedFiles) {
      final name = p.basename(file.path);
      final inspection = _inspections[name];
      if (inspection == null) continue;
      if (inspection.featureKeys.intersection(entryKeys).isEmpty) continue;
      if (_session.ownedFiles.contains(name)) {
        added.add(inspection);
      } else {
        pending.add(inspection);
      }
    }
    if (added.isEmpty && pending.isEmpty) return null;
    final selected = _isEntrySelected(entry);
    if (selected && added.isNotEmpty) {
      return (label: '与提取 SSDT 冲突', tone: AppTone.danger);
    }
    if (selected && pending.isNotEmpty) {
      return (label: '提取表可能冲突', tone: AppTone.warning);
    }
    if (!selected && (added.isNotEmpty || pending.isNotEmpty)) {
      return (label: '提取表待确认', tone: AppTone.neutral);
    }
    return null;
  }

  Widget _buildEntryRow(BuildContext context, SsdtCatalogEntry entry) {
    final owned = _entryOwned(entry);
    final description = [
      _entrySourceLabel(entry),
      if (entry.assetName != null && entry.catalogItem != null) '含预置',
      if (owned) '已加入 EFI',
      entry.remark,
    ].where((text) => text.trim().isNotEmpty).join(' · ');

    return Row(
      children: [
        Expanded(
          child: AppCheckRow(
            title: entry.name,
            description: description,
            info: entry.note,
            value: _isEntrySelected(entry),
            enabled: !_generating,
            onChanged: (selected) => _toggleEntry(entry, selected),
          ),
        ),
        if (_libraryConflictLabel(entry) != null)
          Padding(
            padding: const EdgeInsets.only(right: AppSpacing.xs),
            child: AppPill(
              _libraryConflictLabel(entry)!.label,
              tone: _libraryConflictLabel(entry)!.tone,
            ),
          ),
        Padding(
          padding: const EdgeInsets.only(right: AppSpacing.sm),
          child: IconButton(
            tooltip: '编辑 AML 源码',
            onPressed: _generating ? null : () => _editEntry(entry),
            icon: const Icon(Icons.code_rounded, size: 18),
          ),
        ),
      ],
    );
  }

  String _ownedFileLabel(String name) {
    final staging = _session.stagingDirectory;
    if (staging.isEmpty) return '待生成';
    final file = File(p.join(staging, name));
    if (!file.existsSync()) return '文件缺失';
    return ssdtByteSize(file.lengthSync());
  }

  Widget _buildOwnedList(BuildContext context) {
    final staging = _session.stagingDirectory;
    final extractedNames = {
      for (final file in _extractedFiles) p.basename(file.path),
    };
    final owned = _session.ownedFiles
        .where((name) => !extractedNames.contains(name))
        .toList()
      ..sort();
    if (owned.isEmpty) {
      return const AppInfoBanner(
        title: '尚未加入文件',
        message: '勾选 SSDT 后点击「应用所选」，生成或复制的文件会显示在这里，并随 EFI 一起输出。',
        tone: AppTone.neutral,
      );
    }
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppSectionLabel(
          '已加入 EFI（${owned.length}）',
          trailing: TextButton(
            onPressed: staging.isEmpty
                ? null
                : () => FileUtils.revealInFileExplorer(staging),
            style: TextButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 6),
            ),
            child: const Text('打开目录'),
          ),
        ),
        AppCard(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              for (var i = 0; i < owned.length; i++) ...[
                if (i > 0)
                  Divider(
                    height: 1,
                    thickness: 1,
                    color:
                        AppPalette.of(context).hairline.withValues(alpha: 0.55),
                  ),
                ListTile(
                  dense: true,
                  leading: const Icon(Icons.description_outlined, size: 18),
                  title: Text(owned[i]),
                  subtitle: Text(
                    _ownedFileLabel(owned[i]),
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        tooltip: '编辑反编译源码',
                        onPressed: () async {
                          final file = File(p.join(staging, owned[i]));
                          if (!file.existsSync()) {
                            showToast('文件不存在，请重新生成');
                            return;
                          }
                          setState(() => _generating = true);
                          try {
                            await _openSourceEditor(file);
                          } catch (error) {
                            if (mounted) showToast('编辑失败：$error');
                          } finally {
                            if (mounted) setState(() => _generating = false);
                          }
                        },
                        icon: const Icon(Icons.edit_note_rounded, size: 18),
                      ),
                      IconButton(
                        tooltip: '移除',
                        onPressed: () =>
                            _session.unregisterAmlFiles([owned[i]]),
                        icon:
                            const Icon(Icons.delete_outline_rounded, size: 18),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  // --- 提取页 ---------------------------------------------------------------

  Widget _buildExtractTab(BuildContext context) {
    final source = _session.acpiSourceDirectory;
    final owned = _session.ownedFiles;
    final baseNames = _activeBaseNames();
    final conflicts = <String, Set<String>>{
      for (final file in _extractedFiles)
        p.basename(file.path): conflictingBaseNames(
          baseNames: baseNames,
          inspection: _inspections[p.basename(file.path)] ??
              const SsdtInspection(
                header: null,
                typeLabel: '通用 SSDT',
                category: SsdtCategory.other,
                featureKeys: <String>{},
                evidence: '',
              ),
        ),
    };
    final conflictCount =
        conflicts.values.where((set) => set.isNotEmpty).length;

    return ListView(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.pageGutter,
        AppSpacing.md,
        AppSpacing.pageGutter,
        AppSpacing.xxl,
      ),
      children: [
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: AppLayout.pageMaxWidth),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                AppCard(
                  padding: EdgeInsets.zero,
                  child: ListTile(
                    dense: true,
                    leading: const Icon(Icons.folder_open_rounded, size: 18),
                    title: Text(
                      source.isEmpty ? 'ACPI 表：尚未提取' : source,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: monoStyle(context),
                    ),
                    trailing: Wrap(
                      spacing: AppSpacing.xs,
                      children: [
                        TextButton(
                          onPressed: _extracting ? null : _dumpFromLocal,
                          child: Text(_extracting ? '正在提取…' : '从本机提取'),
                        ),
                        TextButton(
                          onPressed: _extracting ? null : _pickAcpiDirectory,
                          child: const Text('选择目录'),
                        ),
                        if (source.isNotEmpty)
                          IconButton(
                            tooltip: '刷新',
                            onPressed: _refreshExtracted,
                            icon: const Icon(Icons.refresh_rounded, size: 18),
                          ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                const AppInfoBanner(
                  title: '加载 OEM 表有风险',
                  message: '提取出来的 SSDT 是主板原厂表，直接加载可能与既有表冲突；'
                      '工具会读取 AML 头部与内嵌字符串判断用途，并标出与已选基础项重叠的表。',
                  tone: AppTone.warning,
                  icon: Icons.warning_amber_rounded,
                ),
                if (conflictCount > 0) ...[
                  const SizedBox(height: AppSpacing.sm),
                  AppInfoBanner(
                    title: '检测到 $conflictCount 个提取表与基础项冲突',
                    message: '这些表与已选的平台 SSDT 定义了相同功能，'
                        '同时加载可能导致重复设备或启动失败。',
                    tone: AppTone.warning,
                    icon: Icons.report_gmailerrorred_rounded,
                    action: TextButton(
                      onPressed: _generating
                          ? null
                          : () => _addExtracted(
                                _extractedFiles
                                    .where((file) =>
                                        (conflicts[p.basename(file.path)] ??
                                                const <String>{})
                                            .isEmpty)
                                    .toList(),
                              ),
                      child: const Text('仅加入未冲突项'),
                    ),
                  ),
                ],
                const SizedBox(height: AppSpacing.md),
                if (_extractedFiles.isEmpty)
                  AppEmptyState(
                    icon: Icons.table_rows_outlined,
                    title: '没有可用的 ACPI 表',
                    message: '先「从本机提取」或选择一个已导出的 ACPI 目录。',
                    actions: [
                      FilledButton.icon(
                        onPressed: _extracting ? null : _dumpFromLocal,
                        icon: const Icon(Icons.download_rounded, size: 18),
                        label: const Text('提取本机 ACPI'),
                      ),
                    ],
                  )
                else ...[
                  AppSectionLabel('SSDT 表（${_extractedFiles.length}）'),
                  AppCard(
                    padding: EdgeInsets.zero,
                    child: Column(
                      children: [
                        for (var i = 0; i < _extractedFiles.length; i++) ...[
                          if (i > 0)
                            Divider(
                              height: 1,
                              thickness: 1,
                              color: AppPalette.of(context)
                                  .hairline
                                  .withValues(alpha: 0.55),
                            ),
                          _ExtractRow(
                            file: _extractedFiles[i],
                            inspection: _inspections[
                                p.basename(_extractedFiles[i].path)],
                            conflicts: conflicts[
                                    p.basename(_extractedFiles[i].path)] ??
                                const <String>{},
                            added: owned
                                .contains(p.basename(_extractedFiles[i].path)),
                            busy: _generating,
                            onAdd: () => _addExtracted([_extractedFiles[i]]),
                            onRemove: () => _session.unregisterAmlFiles(
                              [p.basename(_extractedFiles[i].path)],
                            ),
                            onEdit: () => _editExtracted(_extractedFiles[i]),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  Align(
                    alignment: Alignment.centerRight,
                    child: FilledButton.icon(
                      onPressed: _generating
                          ? null
                          : () => _addExtracted(
                                _extractedFiles
                                    .where((file) =>
                                        !owned.contains(p.basename(file.path)))
                                    .toList(),
                              ),
                      icon: const Icon(Icons.playlist_add_rounded, size: 18),
                      label: const Text('全部加入 EFI'),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _ExtractRow extends StatelessWidget {
  const _ExtractRow({
    required this.file,
    required this.inspection,
    required this.conflicts,
    required this.added,
    required this.busy,
    required this.onAdd,
    required this.onRemove,
    required this.onEdit,
  });

  final File file;
  final SsdtInspection? inspection;
  final Set<String> conflicts;
  final bool added;
  final bool busy;
  final VoidCallback onAdd;
  final VoidCallback onRemove;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final size = file.existsSync() ? file.lengthSync() : 0;
    final type = inspection?.typeLabel ?? '正在检测';
    final header = inspection?.header;
    final meta = [
      type,
      ssdtByteSize(size),
      if (header != null && header.oemTableId.isNotEmpty)
        'OEM: ${header.oemTableId}',
    ].join(' · ');

    return ListTile(
      dense: true,
      isThreeLine: true,
      leading: Icon(
        added ? Icons.check_circle_outline_rounded : Icons.description_outlined,
        size: 18,
        color: added ? AppPalette.of(context).success : null,
      ),
      title: Text(p.basename(file.path)),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            meta,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),

        ],
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (conflicts.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(right: AppSpacing.xs),
              child: AppPill(
                added ? '冲突·已启用' : '可能冲突',
                tone: added ? AppTone.danger : AppTone.warning,
              ),
            ),
          IconButton(
            tooltip: '编辑 AML 源码',
            onPressed: onEdit,
            icon: const Icon(Icons.code_rounded, size: 18),
          ),
          Switch(
            value: added,
            onChanged: busy
                ? null
                : (value) {
                    if (value) {
                      onAdd();
                    } else {
                      onRemove();
                    }
                  },
          ),
        ],
      ),
    );
  }
}
