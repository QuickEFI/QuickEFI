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
import 'package:quickefi/pages/shared/widgets/app_ui.dart';
import 'package:quickefi/pages/ssdt/ssdt_source_editor.dart';
import 'package:quickefi/utils/app_design.dart';
import 'package:quickefi/utils/asset_util.dart';
import 'package:quickefi/utils/config/build/config_rule_engine.dart';
import 'package:quickefi/utils/config/models/acpi/acpi_add_item.dart';
import 'package:quickefi/utils/config/services/config_service.dart';
import 'package:quickefi/utils/file_util.dart';
import 'package:quickefi/utils/hardware/ssdt/ssdt_edit_service.dart';
import 'package:quickefi/utils/hardware/ssdt/ssdt_generation_service.dart';
import 'package:quickefi/utils/hardware/ssdt/ssdt_platform_catalog.dart';
import 'package:quickefi/utils/hardware/ssdt/ssdt_selection.dart';
import 'package:quickefi/utils/ssdttool/config.dart';
import 'package:quickefi/utils/ssdttool/manager.dart';

/// 定制 SSDT：基础（平台自动选择）/ 提取（本机 ACPI 表）/ 可用（预置与导入）。
class SsdtPage extends StatefulWidget {
  const SsdtPage({super.key});

  @override
  State<SsdtPage> createState() => _SsdtPageState();
}

class _SsdtPageState extends State<SsdtPage>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 3, vsync: this);
  late final ConfigService _configService = ConfigService();
  late final GuideSession _session = context.read<GuideSession>();

  List<SsdtItem> _catalogItems = const [];
  List<AcpiAddItem> _autoItems = const [];
  List<File> _extractedFiles = const [];
  List<String> _availableAssets = const [];
  String _catalogSignature = '';

  bool _generating = false;
  bool _extracting = false;
  bool _assetsRequested = false;
  bool _assetsLoading = false;

  @override
  void initState() {
    super.initState();
    _session.addListener(_onSessionChanged);
    _reloadCatalog();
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
  }

  // --- 基础 SSDT ------------------------------------------------------------

  Future<void> _generateSelected() async {
    if (_generating) return;
    final selected = _catalogItems
        .where((item) => _session.selectedCatalogKeys.contains(item.key))
        .toList();
    if (selected.isEmpty) {
      showToast('请至少勾选一个 SSDT');
      return;
    }
    setState(() => _generating = true);
    try {
      final staging = await _session.ensureStaging();
      final model = _configService.configModel;
      final files = await SsdtGenerationService.generate(
        selection: SsdtSelection(
          cpuType: model.cpuType,
          platformType: model.platformType,
          platformCode: model.platformCode,
          items: selected,
        ),
        outputDirectory: staging,
        acpiTablesPath: _session.acpiSourceDirectory,
      );
      await _session.registerAmlFiles(files);
      if (!mounted) return;
      setState(() {});
      showToast('已生成 ${files.length} 个 SSDT，生成 EFI 时会自动复制');
    } catch (error) {
      if (mounted) showToast('生成失败：$error');
    } finally {
      if (mounted) setState(() => _generating = false);
    }
  }

  Future<void> _editOwned(String name) async {
    final staging = _session.stagingDirectory;
    if (staging.isEmpty) return;
    final aml = File(p.join(staging, name));
    if (!await aml.exists()) {
      showToast('文件不存在，请重新生成');
      return;
    }
    try {
      final source = await SsdtEditService.decompile(aml);
      if (!mounted) return;
      final edited = await SsdtSourceEditor.show(
        context,
        title: '$name 源码',
        source: source,
      );
      if (edited == null || edited.trim().isEmpty) return;
      await SsdtEditService.compile(edited, aml);
      if (mounted) showToast('已编译并保存 $name');
    } catch (error) {
      if (mounted) showToast('编辑失败：$error');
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
      setState(() => _extractedFiles = files);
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
    setState(() => _extractedFiles = files);
    showToast(files.isEmpty ? '该目录没有 SSDT 表' : '找到 ${files.length} 个 SSDT 表');
  }

  void _refreshExtracted() {
    final directory = _session.acpiSourceDirectory;
    if (directory.isEmpty) return;
    setState(() => _extractedFiles = _listAcpiTables(Directory(directory)));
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

  Future<void> _previewAml(File file) async {
    final source = await SsdtEditService.decompile(file);
    if (!mounted) return;
    await SsdtSourceEditor.show(
      context,
      title: '${p.basename(file.path)} 源码',
      source: source,
    );
  }

  // --- 可用 SSDT ------------------------------------------------------------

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
      setState(() => _availableAssets = names);
    } catch (error) {
      if (mounted) showToast('读取预置 SSDT 失败：$error');
    } finally {
      _assetsLoading = false;
    }
  }

  Future<void> _addAssets(List<String> names) async {
    if (names.isEmpty) return;
    setState(() => _generating = true);
    try {
      final staging = await _session.ensureStaging();
      final files = <File>[];
      for (final name in names) {
        final copied = await AssetUtils.copyAssetsToDirectory(
          'assets/acpi/$name',
          staging,
          replaceExisting: true,
        );
        if (copied) files.add(File(p.join(staging, name)));
      }
      await _session.registerAmlFiles(files);
      if (mounted) showToast('已加入 ${files.length} 个预置 SSDT');
    } catch (error) {
      if (mounted) showToast('加入失败：$error');
    } finally {
      if (mounted) setState(() => _generating = false);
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

  @override
  Widget build(BuildContext context) {
    final model = _configService.configModel;

    return Scaffold(
      backgroundColor: Colors.transparent,
      bottomNavigationBar: GuideStepFooter(
        onBack: () => context.go('/guide/wizard'),
        backLabel: '上一步',
        onNext: () => context.go('/guide/usb'),
        nextLabel: '下一步：定制 XHCI',
        extraSummary: [
          AppPill(
            _session.ownedFiles.isEmpty
                ? '未加入自定义 SSDT'
                : '${_session.ownedFiles.length} 个 SSDT',
            tone: _session.ownedFiles.isEmpty ? AppTone.neutral : AppTone.success,
            icon: Icons.description_outlined,
          ),
        ],
      ),
      body: Column(
        children: [
          AppPageHeader(
            title: '定制SSDT',
            leading: const AppIconBadge(icon: Icons.developer_board_outlined),
            trailing: AppPill(
              '${model.cpuType.name.toUpperCase()} · ${model.platformCode}',
              tone: AppTone.neutral,
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.pageGutter,
            ),
            child: Align(
              alignment: Alignment.centerLeft,
              child: TabBar(
                controller: _tabs,
                isScrollable: true,
                tabAlignment: TabAlignment.start,
                labelColor: Theme.of(context).colorScheme.primary,
                unselectedLabelColor:
                    Theme.of(context).colorScheme.onSurfaceVariant,
                indicatorSize: TabBarIndicatorSize.tab,
                tabs: [
                  Tab(text: '基础 SSDT（${_session.selectedCatalogKeys.length}）'),
                  Tab(
                    text: '提取 SSDT'
                        '${_extractedFiles.isEmpty ? '' : '（${_extractedFiles.length}）'}',
                  ),
                  Tab(
                    text: '可用 SSDT'
                        '${_availableAssets.isEmpty ? '' : '（${_availableAssets.length}）'}',
                  ),
                ],
              ),
            ),
          ),
          Expanded(
            child: TabBarView(
              controller: _tabs,
              children: [
                _buildBasicTab(context),
                _buildExtractTab(context),
                _buildAvailableTab(context),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // --- TAB 1 ----------------------------------------------------------------

  Widget _buildBasicTab(BuildContext context) {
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
            constraints: const BoxConstraints(maxWidth: 960),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (_autoItems.isNotEmpty) ...[
                  const AppSectionLabel('平台自动附加'),
                  _card(
                    context,
                    children: [
                      for (final item in _autoItems)
                        SwitchListTile(
                          value: !_session.isBaseExcluded(item.path),
                          onChanged: (value) =>
                              _session.setBaseExcluded(item.path, !value),
                          title: Text(item.path),
                          subtitle: const Text('由平台/驱动条件自动追加'),
                          dense: true,
                        ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.sm),
                ],
                for (final group in SsdtItemGroup.values)
                  _buildGroup(context, group),
                const SizedBox(height: AppSpacing.md),
                _buildActionBar(context),
                const SizedBox(height: AppSpacing.md),
                _buildOwnedList(context),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildGroup(BuildContext context, SsdtItemGroup group) {
    final items = _catalogItems.where((item) => item.group == group).toList();
    if (items.isEmpty) return const SizedBox.shrink();
    final label = switch (group) {
      SsdtItemGroup.basic => '基础（建议全选）',
      SsdtItemGroup.recommend => '推荐',
      SsdtItemGroup.optional => '可选',
    };
    final selectedCount = items
        .where((item) => _session.selectedCatalogKeys.contains(item.key))
        .length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppSectionLabel(
          label,
          trailing: Text(
            '$selectedCount/${items.length}',
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
          ),
        ),
        _card(
          context,
          children: [
            for (final item in items)
              CheckboxListTile(
                dense: true,
                value: _session.selectedCatalogKeys.contains(item.key),
                onChanged: (value) =>
                    _session.toggleCatalogKey(item.key, value == true),
                title: Row(
                  children: [
                    Expanded(child: Text(item.name)),
                    if (item.note != null && item.note!.isNotEmpty)
                      InfoDot(message: item.note!, size: 14),
                  ],
                ),
                subtitle: Text(
                  item.remark,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                controlAffinity: ListTileControlAffinity.leading,
              ),
          ],
        ),
      ],
    );
  }

  Widget _buildActionBar(BuildContext context) {
    final theme = Theme.of(context);
    final count = _session.selectedCatalogKeys.length;

    return Row(
      children: [
        Text(
          '已选 $count 项',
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
          onPressed: _generating ? null : _generateSelected,
          icon: _generating
              ? const SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.build_rounded, size: 18),
          label: Text(_generating ? '正在生成…' : '生成到 EFI'),
        ),
      ],
    );
  }

  String _ownedFileLabel(String name) {
    final staging = _session.stagingDirectory;
    if (staging.isEmpty) return '待生成';
    final file = File(p.join(staging, name));
    if (!file.existsSync()) return '文件缺失';
    final size = file.lengthSync();
    return size < 1024 ? '$size B' : '${(size / 1024).toStringAsFixed(1)} KB';
  }

  Widget _buildOwnedList(BuildContext context) {
    final staging = _session.stagingDirectory;
    final owned = _session.ownedFiles.toList()..sort();
    if (owned.isEmpty) {
      return const AppInfoBanner(
        title: '尚未加入文件',
        message: '生成基础补丁、提取或导入的 SSDT 会显示在这里，并随 EFI 一起输出。',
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
        _card(
          context,
          children: [
            for (final name in owned)
              ListTile(
                dense: true,
                leading: const Icon(Icons.description_outlined, size: 18),
                title: Text(name),
                subtitle: Text(
                  _ownedFileLabel(name),
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      tooltip: '编辑反编译源码',
                      onPressed: () => _editOwned(name),
                      icon: const Icon(Icons.edit_note_rounded, size: 18),
                    ),
                    IconButton(
                      tooltip: '移除',
                      onPressed: () => _session.unregisterAmlFiles([name]),
                      icon: const Icon(Icons.delete_outline_rounded, size: 18),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ],
    );
  }

  // --- TAB 2 ----------------------------------------------------------------

  Widget _buildExtractTab(BuildContext context) {
    final source = _session.acpiSourceDirectory;
    final owned = _session.ownedFiles;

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
            constraints: const BoxConstraints(maxWidth: 960),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _card(
                  context,
                  children: [
                    ListTile(
                      dense: true,
                      leading: const Icon(Icons.folder_open_rounded, size: 18),
                      title: Text(
                        source.isEmpty ? 'ACPI 表：尚未提取' : source,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: monoStyle(context, fontSize: 11.5),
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
                  ],
                ),
                const SizedBox(height: AppSpacing.sm),
                const AppInfoBanner(
                  title: '加载 OEM 表有风险',
                  message: '提取出来的 SSDT 是主板原厂表，直接加载可能与既有表冲突；'
                      '通常只勾选为修复特定问题而重写的表，或先反编译确认内容。',
                  tone: AppTone.warning,
                  icon: Icons.warning_amber_rounded,
                ),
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
                  _card(
                    context,
                    children: [
                      for (final file in _extractedFiles)
                        _ExtractRow(
                          file: file,
                          added: owned.contains(p.basename(file.path)),
                          busy: _generating,
                          onAdd: () => _addExtracted([file]),
                          onEdit: () => _previewAml(file),
                        ),
                    ],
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

  // --- TAB 3 ----------------------------------------------------------------

  Widget _buildAvailableTab(BuildContext context) {
    if (!_assetsRequested) {
      _assetsRequested = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _loadAvailableAssets();
      });
    }
    final managed = _autoItems.map((item) => item.path).toSet();
    final owned = _session.ownedFiles;
    final candidates = _availableAssets
        .where((name) => !managed.contains(name) && !owned.contains(name))
        .toList();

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
            constraints: const BoxConstraints(maxWidth: 960),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const Expanded(
                      child: Text('内置预置表，可单独加入 EFI；也可导入本地 AML/DSL。'),
                    ),
                    OutlinedButton.icon(
                      onPressed: _generating ? null : _importLocalFiles,
                      icon: const Icon(Icons.file_upload_outlined, size: 17),
                      label: const Text('导入本地文件'),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.md),
                if (_availableAssets.isEmpty)
                  AppInfoBanner(
                    title: _assetsLoading ? '正在读取预置表…' : '没有可用的预置表',
                    message: _assetsLoading
                        ? '稍候即可选择要加入的预置 SSDT。'
                        : 'assets/acpi 内没有可用的 AML，也可以直接导入本地文件。',
                    tone: AppTone.neutral,
                    icon: Icons.info_outline_rounded,
                    action: TextButton(
                      onPressed: _assetsLoading
                          ? null
                          : () {
                              _assetsRequested = true;
                              _loadAvailableAssets();
                            },
                      child: const Text('重试'),
                    ),
                  )
                else if (candidates.isEmpty)
                  const AppInfoBanner(
                    title: '预置表都已使用',
                    message: '平台自动附加与已加入的 SSDT 已覆盖全部内置预置表。',
                    tone: AppTone.success,
                    icon: Icons.check_circle_outline_rounded,
                  )
                else
                  _AvailableList(names: candidates, onAdd: _addAssets),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _card(BuildContext context, {required List<Widget> children}) {
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);
    return Container(
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: palette.hairline),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(children: children),
    );
  }
}

class _ExtractRow extends StatelessWidget {
  const _ExtractRow({
    required this.file,
    required this.added,
    required this.busy,
    required this.onAdd,
    required this.onEdit,
  });

  final File file;
  final bool added;
  final bool busy;
  final VoidCallback onAdd;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final size = file.existsSync() ? file.lengthSync() : 0;
    final sizeText =
        size < 1024 ? '$size B' : '${(size / 1024).toStringAsFixed(1)} KB';
    return ListTile(
      dense: true,
      leading: Icon(
        added ? Icons.check_circle_outline_rounded : Icons.description_outlined,
        size: 18,
        color: added ? AppPalette.of(context).success : null,
      ),
      title: Text(p.basename(file.path)),
      subtitle: Text(sizeText),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            tooltip: '反编译查看',
            onPressed: onEdit,
            icon: const Icon(Icons.code_rounded, size: 18),
          ),
          TextButton(
            onPressed: added || busy ? null : onAdd,
            child: Text(added ? '已加入' : '加入'),
          ),
        ],
      ),
    );
  }
}

class _AvailableList extends StatefulWidget {
  const _AvailableList({required this.names, required this.onAdd});

  final List<String> names;
  final Future<void> Function(List<String>) onAdd;

  @override
  State<_AvailableList> createState() => _AvailableListState();
}

class _AvailableListState extends State<_AvailableList> {
  final Set<String> _checked = <String>{};

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          decoration: BoxDecoration(
            color: theme.colorScheme.surface,
            borderRadius: BorderRadius.circular(AppRadius.md),
            border: Border.all(color: AppPalette.of(context).hairline),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              for (final name in widget.names)
                CheckboxListTile(
                  dense: true,
                  value: _checked.contains(name),
                  onChanged: (value) {
                    setState(() {
                      if (value == true) {
                        _checked.add(name);
                      } else {
                        _checked.remove(name);
                      }
                    });
                  },
                  title: Text(name),
                  controlAffinity: ListTileControlAffinity.leading,
                ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        Align(
          alignment: Alignment.centerRight,
          child: FilledButton.icon(
            onPressed: _checked.isEmpty
                ? null
                : () async {
                    final selected = _checked.toList();
                    setState(_checked.clear);
                    await widget.onAdd(selected);
                  },
            icon: const Icon(Icons.playlist_add_rounded, size: 18),
            label: Text('加入所选（${_checked.length}）'),
          ),
        ),
      ],
    );
  }
}
