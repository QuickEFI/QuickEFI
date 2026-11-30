import 'dart:convert';
import 'dart:io';

import 'package:desktop_drop/desktop_drop.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:oktoast/oktoast.dart';
import 'package:quickefi/pages/shared/widgets/app_ui.dart';
import 'package:quickefi/utils/app_design.dart';
import 'package:quickefi/utils/config/config_model.dart';
import 'package:quickefi/utils/config/services/config_apply_inbox.dart';
import 'package:quickefi/utils/file_util.dart';
import 'package:quickefi/utils/hardware/config/hardware_config_build_context.dart';
import 'package:quickefi/utils/hardware/config/hardware_config_model_builder.dart';
import 'package:quickefi/utils/hardware/config/hardware_config_options.dart';
import 'package:quickefi/utils/hardware/config/hardware_gpu_topology.dart';
import 'package:quickefi/utils/hardware/config/hardware_platform_recommendation.dart';
import 'package:quickefi/utils/hardware/config/hardware_platform_resolver.dart';
import 'package:quickefi/utils/hardware/hardware_info.dart';
import 'package:quickefi/utils/hardware/model/allinfo.dart';
import 'package:quickefi/utils/hardware/ssdt/ssdt_selection.dart';
import 'widgets/hardware_toolbar.dart';
import 'widgets/hardware_status_bar.dart';
import 'widgets/hardware_dashboard.dart';
import 'widgets/personalized_efi_dialog.dart';
import 'hardware_page_controller.dart';

class HardwarePage extends StatefulWidget {
  const HardwarePage({super.key, this.onApplyConfig});

  /// 把根据硬件生成的推荐配置交给父级，用于填充「创建配置」。
  final ValueChanged<ConfigModel>? onApplyConfig;

  @override
  State<HardwarePage> createState() => _HardwarePageState();
}

class _HardwarePageState extends State<HardwarePage> {
  final HardwarePageController _controller = HardwarePageController();
  bool detailed = false;
  int? _selectedAlcLayout;
  PersonalizedEfiResult? _personalizedResult;
  Map<String, dynamic>? _lastRawInfo;
  bool _lastBodyLoading = false;
  bool _bodyDragging = false;
  int _lastContentRevision = 0;
  final ScrollController _scrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    _controller.addListener(_onControllerChanged);
    _controller.init();
  }

  void _onControllerChanged() {
    if (!mounted) return;
    final rawInfo = _controller.rawInfo;
    final hardwareChanged = !identical(_lastRawInfo, rawInfo);
    final contentChanged = _lastContentRevision != _controller.contentRevision;
    final loadingChangedForEmptyBody =
        rawInfo == null && _lastBodyLoading != _controller.isLoading;
    if (!hardwareChanged && !contentChanged && !loadingChangedForEmptyBody) {
      return;
    }

    setState(() {
      _lastContentRevision = _controller.contentRevision;
      _lastBodyLoading = _controller.isLoading;
      if (hardwareChanged) {
        _lastRawInfo = rawInfo;
        if (rawInfo != null) {
          _resetHardwareDerivedOptions(updateRawInfoMarker: false);
        }
      }
    });
  }

  void _resetHardwareDerivedOptions({bool updateRawInfoMarker = true}) {
    if (updateRawInfoMarker) {
      _lastRawInfo = null;
    }
    _selectedAlcLayout = null;
    _personalizedResult = null;
  }

  @override
  void dispose() {
    _controller.removeListener(_onControllerChanged);
    _controller.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _applyToManual() async {
    final info = _controller.allInfo;
    if (info == null) {
      showToast('请先扫描或导入硬件信息');
      return;
    }

    final ssdtBuildMode = _controller.customSsdtAvailable
        ? (_personalizedResult?.ssdtBuildMode ?? SsdtBuildMode.custom)
        : SsdtBuildMode.original;
    final seed = _personalizedResult ??
        await _recommendedPersonalizedResult(info, ssdtBuildMode);
    if (!mounted) return;

    final result = await PersonalizedEfiDialog.show(
      context,
      info,
      _controller.rawInfo,
      initialAlcLayoutId: seed.alcLayoutId,
      initialEnableNpci: seed.enableNpci,
      initialMacOSVersion: seed.macOSVersion,
      initialPlatformInfoGeneric: seed.platformInfoGeneric,
      initialCpuType: seed.cpuType,
      initialPlatformType: seed.platformType,
      initialPlatformCode: seed.platformCode,
      initialSsdtBuildMode: ssdtBuildMode,
      initialSsdtSelection: seed.ssdtSelection,
      customSsdtAvailable: _controller.customSsdtAvailable,
      customSsdtUnavailableReason: _controller.customSsdtAvailable
          ? null
          : '已导入外部硬件报告，但未提供 ACPI 表目录，不能定制 SSDT。',
    );
    if (result == null || !mounted) return;

    showToast('正在生成推荐配置…');
    final model = await HardwareConfigModelBuilder(
      hardwareInfo: info,
      rawInfo: _controller.rawInfo,
    ).buildAsync(
      options: HardwareConfigOptions(
        macOSVersion: result.macOSVersion,
        alcLayoutId: result.alcLayoutId,
        enableNpci: result.enableNpci,
        platformInfoGeneric: result.platformInfoGeneric,
        cpuType: result.cpuType,
        platformType: result.platformType,
        platformCode: result.platformCode,
      ),
    );
    if (!mounted) return;

    setState(() {
      _personalizedResult = result;
      _selectedAlcLayout = result.alcLayoutId;
    });

    final apply = widget.onApplyConfig;
    if (apply != null) {
      apply(model);
      return;
    }
    ConfigApplyInbox.push(model);
    if (mounted) context.go('/guide/wizard');
  }

  Future<PersonalizedEfiResult> _recommendedPersonalizedResult(
    HardwareAllInfo info,
    SsdtBuildMode ssdtBuildMode,
  ) async {
    try {
      final selection = const HardwarePlatformResolver().resolve(
        HardwareConfigBuildContext(
          hardwareInfo: info,
          rawInfo: _controller.rawInfo,
          options: const HardwareConfigOptions(),
        ),
      );
      final recommendation =
          await const HardwarePlatformRecommendationResolver().resolve(
        selection,
      );
      return PersonalizedEfiResult(
        macOSVersion: recommendation.macOSVersion,
        alcLayoutId: _selectedAlcLayout,
        enableNpci: HardwareGpuTopology.shouldDefaultEnableNpci(
          _controller.rawInfo,
        ),
        platformInfoGeneric: recommendation.smbios,
        cpuType: selection.cpuType,
        platformType: selection.platformType,
        platformCode: selection.platformCode,
        ssdtBuildMode: ssdtBuildMode,
      );
    } catch (_) {
      return PersonalizedEfiResult(
        macOSVersion: MacOSVersions.byDarwinMajor(
          MacOSVersions.defaultDarwinMajor,
        ).label,
        alcLayoutId: _selectedAlcLayout,
        enableNpci: false,
        ssdtBuildMode: ssdtBuildMode,
      );
    }
  }

  Future<void> _openPersonalizedEfi() async {
    final result = await PersonalizedEfiDialog.show(
      context,
      _controller.allInfo,
      _controller.rawInfo,
      initialAlcLayoutId: _selectedAlcLayout,
      initialEnableNpci: _personalizedResult?.enableNpci,
      initialMacOSVersion: _personalizedResult?.macOSVersion,
      initialPlatformInfoGeneric: _personalizedResult?.platformInfoGeneric,
      initialCpuType: _personalizedResult?.cpuType,
      initialPlatformType: _personalizedResult?.platformType,
      initialPlatformCode: _personalizedResult?.platformCode,
      initialSsdtBuildMode: _controller.customSsdtAvailable
          ? (_personalizedResult?.ssdtBuildMode ?? SsdtBuildMode.custom)
          : SsdtBuildMode.original,
      initialSsdtSelection: _personalizedResult?.ssdtSelection,
      customSsdtAvailable: _controller.customSsdtAvailable,
      customSsdtUnavailableReason: _controller.customSsdtAvailable
          ? null
          : '已导入外部硬件报告，但未提供 ACPI 表目录，不能定制 SSDT。',
    );
    if (result != null) {
      setState(() {
        _personalizedResult = result;
        _selectedAlcLayout = result.alcLayoutId;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(children: [
      _buildPageHeader(),
      Expanded(child: _buildContent()),
      _buildStatusBar(),
    ]);
  }

  Widget _buildPageHeader() {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final hasData = _controller.rawInfo != null;
        final isLoading = _controller.isLoading;
        final tone = isLoading
            ? AppTone.accent
            : hasData
                ? AppTone.success
                : AppTone.neutral;
        final label = isLoading
            ? '正在扫描'
            : hasData
                ? '硬件已就绪'
                : '等待扫描';

        return AppPageHeader(
          title: '硬件信息',
          subtitle: '查看本机硬件与兼容性；生成推荐配置后可直接应用到「创建配置」。',
          leading: const AppIconBadge(icon: Icons.monitor_heart_outlined),
          trailing: AppPill(
            label,
            tone: tone,
            icon: isLoading
                ? Icons.hourglass_top_rounded
                : hasData
                    ? Icons.check_circle_outline_rounded
                    : Icons.search_rounded,
          ),
        );
      },
    );
  }

  Widget _buildContent() {
    final showAcpiWarning = _controller.hasImportedHardware &&
        !_controller.hasImportedAcpiTables &&
        _controller.rawInfo != null;

    return Column(children: [
      _buildToolbar(),
      if (showAcpiWarning)
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.pageGutter,
            0,
            AppSpacing.pageGutter,
            AppSpacing.sm,
          ),
          child: const AppInfoBanner(
            title: '定制 SSDT 不可用',
            message: '当前使用外部硬件报告，但没有导入 ACPI 表目录。将回退到预制 / 原始 SSDT；如需定制，请重新导入并选择 ACPI 表目录。',
            tone: AppTone.warning,
            icon: Icons.warning_amber_rounded,
          ),
        ),
      Expanded(child: _buildHardwareBody()),
    ]);
  }

  Widget _buildToolbar() {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        return HardwareToolbar(
          isLoading: _controller.isLoading,
          detailed: detailed,
          onRefresh: () {
            setState(() => _resetHardwareDerivedOptions());
            _controller.refreshHardwareInfo(clearCache: true);
          },
          onImport: _importHardwareMaterials,
          onExport: _controller.exportHardwareInfo,
          onExportAcpi: _exportLocalAcpiTables,
          onOutputEfi: _applyToManual,
          onPersonalizedEfi: _openPersonalizedEfi,
          onDetailedChanged: (v) => setState(() => detailed = v),
          importedHardwarePath: _controller.importedHardwarePath,
          importedAcpiTablesPath: _controller.importedAcpiTablesPath,
          showHardwareActions: Platform.isWindows,
          showAcpiExportAction: Platform.isMacOS || Platform.isLinux,
          hasHardwareInfo: _controller.rawInfo != null,
          outputDirectory: _controller.outputDirectory,
        );
      },
    );
  }

  Future<void> _exportLocalAcpiTables() async {
    await _controller.exportLocalAcpiTables(
      onRequestSudoPassword:
          Platform.isLinux ? () => _requestSudoPasswordForAcpiExport() : null,
    );
  }

  Future<String?> _requestSudoPasswordForAcpiExport() async {
    final password = await _requestSudoPassword();
    if (password != null && password.trim().isNotEmpty) {
      showToast('正在验证管理员密码...');
    }
    return password;
  }

  Future<String?> _requestSudoPassword() async {
    String password = '';
    return showDialog<String>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('需要管理员权限'),
          content: TextField(
            autofocus: true,
            obscureText: true,
            decoration: const InputDecoration(labelText: '请输入电脑开机密码'),
            onChanged: (value) => password = value,
            onSubmitted: (value) => Navigator.pop(context, value),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, password),
              child: const Text('确定'),
            ),
          ],
        );
      },
    );
  }

  Future<void> _importHardwareMaterials() async {
    final result = await _HardwareImportDialog.show(
      context,
      initialDirectory: _controller.outputDirectory,
      initialHardwareReportPath: _controller.importedHardwarePath,
      initialAcpiTablesPath: _controller.importedAcpiTablesPath,
    );
    if (result == null || result.hardwareReportPath.isEmpty) return;
    setState(() => _resetHardwareDerivedOptions());
    await _controller.importHardwareInfo(
      filePath: result.hardwareReportPath,
      acpiTablesPath: result.acpiTablesPath,
    );
  }

  Widget _buildHardwareBody() {
    final data = _controller.rawInfo;
    return DropTarget(
      onDragDone: _handleHardwareBodyDragDone,
      onDragEntered: (_) {
        if (!_isHardwareDragTargetActive(context)) return;
        setState(() => _bodyDragging = true);
      },
      onDragExited: (_) {
        if (!_isHardwareDragTargetActive(context)) return;
        setState(() => _bodyDragging = false);
      },
      child: Stack(
        fit: StackFit.expand,
        children: [
          data != null
              ? Scrollbar(
                  controller: _scrollController,
                  child: _buildHardwareBodyContent(data),
                )
              : _buildHardwareBodyContent(data),
          if (_bodyDragging)
            Positioned.fill(
              left: 20,
              top: 10,
              right: 20,
              bottom: 10,
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: Theme.of(context)
                        .colorScheme
                        .primary
                        .withValues(alpha: 0.07),
                    borderRadius: BorderRadius.circular(AppRadius.md),
                    border: Border.all(
                      color: Theme.of(context).colorScheme.primary,
                      width: 1.2,
                    ),
                  ),
                  child: Center(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: Theme.of(context)
                            .colorScheme
                            .surface
                            .withValues(alpha: 0.96),
                        borderRadius: BorderRadius.circular(AppRadius.md),
                        border: Border.all(
                          color: Theme.of(context).colorScheme.outlineVariant,
                        ),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 22,
                          vertical: 14,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.upload_file_rounded,
                              size: 18,
                              color: Theme.of(context).colorScheme.primary,
                            ),
                            const SizedBox(width: 8),
                            Text(
                              '释放后自动识别硬件报告和 ACPI 表',
                              style: Theme.of(context)
                                  .textTheme
                                  .bodyMedium
                                  ?.copyWith(fontWeight: FontWeight.w600),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildHardwareBodyContent(Map<String, dynamic>? data) {
    if (data == null && _controller.isLoading) {
      return const _HardwareLoadingState();
    }
    if (data != null) {
      return _buildSections(data);
    }
    return _buildEmptyState();
  }

  Widget _buildEmptyState() {
    final canScan = Platform.isWindows;
    return AppEmptyState(
      icon: Icons.developer_board_rounded,
      title: '还没有硬件信息',
      message: canScan
          ? '直接扫描本机，或拖入 QuickEFI 导出的硬件报告文件夹。\n导入 ACPI 表目录后还可以定制 SSDT。'
          : '当前平台不支持本机扫描。\n请导入硬件报告与 ACPI 表目录后继续。',
      actions: [
        if (canScan)
          FilledButton.icon(
            onPressed: _controller.isLoading
                ? null
                : () {
                    setState(() => _resetHardwareDerivedOptions());
                    _controller.refreshHardwareInfo(clearCache: true);
                  },
            icon: const Icon(Icons.search_rounded, size: 18),
            label: const Text('扫描本机硬件'),
          ),
        OutlinedButton.icon(
          onPressed: _importHardwareMaterials,
          icon: const Icon(Icons.folder_open_outlined, size: 17),
          label: const Text('导入硬件资料'),
        ),
      ],
    );
  }

  Widget _buildStatusBar() {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        return HardwareStatusBar(
          status: _controller.loadStatus,
          isLoading: _controller.isLoading,
          progress: _controller.loadProgress,
          elapsedMs: _controller.elapsedMilliseconds,
          importedHardwarePath: _controller.importedHardwarePath,
          importedAcpiTablesPath: _controller.importedAcpiTablesPath,
          showProgressDetails: Platform.isWindows,
        );
      },
    );
  }

  bool _isHardwareDragTargetActive(BuildContext context) {
    return TickerMode.valuesOf(context).enabled;
  }

  Future<void> _handleHardwareBodyDragDone(DropDoneDetails details) async {
    if (!_isHardwareDragTargetActive(context)) {
      if (_bodyDragging) setState(() => _bodyDragging = false);
      return;
    }

    final droppedPath = details.files.isEmpty ? '' : details.files.first.path;
    final reportFile = _resolveDroppedReportFile(droppedPath);
    final directory = _resolveDroppedDirectory(droppedPath, reportFile);
    if (reportFile == null || directory == null) {
      setState(() => _bodyDragging = false);
      showToast('未识别到有效硬件报告文件');
      return;
    }

    setState(() {
      _bodyDragging = false;
      _resetHardwareDerivedOptions();
    });
    await _controller.importHardwareInfo(
      filePath: reportFile.path,
      acpiTablesPath: _findAcpiDirectory(directory),
    );
  }

  Widget _buildSections(Map<String, dynamic> data) {
    return SingleChildScrollView(
      controller: _scrollController,
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.pageGutter,
        AppSpacing.xs,
        AppSpacing.pageGutter,
        AppSpacing.lg,
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1280),
          child: HardwareDashboard(data: data, detailed: detailed),
        ),
      ),
    );
  }
}

class _HardwareLoadingState extends StatelessWidget {
  const _HardwareLoadingState();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(
            width: 22,
            height: 22,
            child: CircularProgressIndicator(strokeWidth: 2.4),
          ),
          const SizedBox(height: AppSpacing.md),
          Text(
            '正在读取硬件信息…',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

File? _resolveDroppedReportFile(String droppedPath) {
  if (droppedPath.isEmpty) return null;
  final file = File(droppedPath);
  if (file.existsSync()) {
    return _isReportFile(file) ? file : null;
  }

  final directory = Directory(droppedPath);
  if (directory.existsSync()) {
    final reportPath = _findReportPath(directory);
    return reportPath.isEmpty ? null : File(reportPath);
  }
  return null;
}

Directory? _resolveDroppedDirectory(String droppedPath, File? reportFile) {
  if (droppedPath.isEmpty) return null;
  final directory = Directory(droppedPath);
  if (directory.existsSync()) return directory;
  return reportFile?.parent;
}

String _findReportPath(Directory directory) {
  final namedCandidates = <File>[];
  for (final name in const ['sysInfo.txt', 'sysInfo.json']) {
    namedCandidates.add(
      File('${directory.path}${Platform.pathSeparator}$name'),
    );
  }
  for (final file in namedCandidates) {
    if (_isReportFile(file)) return file.path;
  }

  for (final entity in directory.listSync(followLinks: false)) {
    if (entity is! File) continue;
    final name = entity.path.split(Platform.pathSeparator).last;
    final lowerName = name.toLowerCase();
    if (lowerName.contains('sysinfo') && _isReportFile(entity)) {
      return entity.path;
    }
  }

  for (final entity in directory.listSync(followLinks: false)) {
    if (entity is! File) continue;
    if (_isReportFile(entity)) return entity.path;
  }
  return '';
}

bool _isReportFile(File file) {
  if (!file.existsSync()) return false;
  final lowerPath = file.path.toLowerCase();
  if (!lowerPath.endsWith('.txt') && !lowerPath.endsWith('.json')) {
    return false;
  }

  try {
    return jsonDecode(HardwareInfo.readHardwareReportFileSync(file.path))
        is Map;
  } catch (_) {
    return false;
  }
}

String _findAcpiDirectory(Directory directory) {
  if (_hasAcpiTableFiles(directory)) return directory.path;

  for (final candidate in _preferredAcpiDirectoryCandidates(directory)) {
    if (_hasAcpiTableFiles(candidate)) return candidate.path;
  }
  for (final candidate in _acpiDirectoryCandidates(directory)) {
    if (_hasAcpiTableFiles(candidate)) return candidate.path;
  }
  return '';
}

List<Directory> _preferredAcpiDirectoryCandidates(Directory directory) {
  try {
    return directory.listSync(followLinks: false).whereType<Directory>().where(
      (entity) {
        final name = entity.path.split(Platform.pathSeparator).last;
        final lowerName = name.toLowerCase();
        return lowerName == 'acpi' || lowerName == 'acpis';
      },
    ).toList();
  } catch (_) {
    return const <Directory>[];
  }
}

List<Directory> _acpiDirectoryCandidates(Directory directory) {
  final candidates = <Directory>[];
  void collect(Directory current, int depth) {
    if (depth > 3) return;
    List<FileSystemEntity> entities;
    try {
      entities = current.listSync(followLinks: false);
    } catch (_) {
      return;
    }
    for (final entity in entities) {
      if (entity is! Directory) continue;
      final name = entity.path.split(Platform.pathSeparator).last;
      if (name.toLowerCase().contains('acpi')) {
        candidates.add(entity);
      }
      collect(entity, depth + 1);
    }
  }

  collect(directory, 0);
  return candidates;
}

bool _hasAcpiTableFiles(Directory directory) {
  try {
    return directory.listSync(followLinks: false).whereType<File>().any((file) {
      final lowerPath = file.path.toLowerCase();
      return lowerPath.endsWith('.aml') || lowerPath.endsWith('.dat');
    });
  } catch (_) {
    return false;
  }
}

class _HardwareImportResult {
  const _HardwareImportResult({
    required this.hardwareReportPath,
    required this.acpiTablesPath,
  });

  final String hardwareReportPath;
  final String acpiTablesPath;
}

class _HardwareImportDialog extends StatefulWidget {
  const _HardwareImportDialog({
    required this.initialDirectory,
    this.initialHardwareReportPath = '',
    this.initialAcpiTablesPath = '',
  });

  final String initialDirectory;
  final String initialHardwareReportPath;
  final String initialAcpiTablesPath;

  static Future<_HardwareImportResult?> show(
    BuildContext context, {
    required String initialDirectory,
    String initialHardwareReportPath = '',
    String initialAcpiTablesPath = '',
  }) {
    return showDialog<_HardwareImportResult>(
      context: context,
      builder: (_) => _HardwareImportDialog(
        initialDirectory: initialDirectory,
        initialHardwareReportPath: initialHardwareReportPath,
        initialAcpiTablesPath: initialAcpiTablesPath,
      ),
    );
  }

  @override
  State<_HardwareImportDialog> createState() => _HardwareImportDialogState();
}

class _HardwareImportDialogState extends State<_HardwareImportDialog> {
  String _hardwareReportPath = '';
  String _acpiTablesPath = '';

  @override
  void initState() {
    super.initState();
    _hardwareReportPath = widget.initialHardwareReportPath;
    _acpiTablesPath = widget.initialAcpiTablesPath;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AlertDialog(
      title: const Text('导入硬件资料'),
      content: SizedBox(
        width: 560,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '硬件报告可在 QuickEFI 的“自动配置”页导出；ACPI 表目录可选，用于定制 SSDT。',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
                height: 1.5,
              ),
            ),
            const SizedBox(height: 14),
            _buildPickRow(
              title: '硬件报告',
              pathText: _hardwareReportPath,
              buttonText: '选择文件',
              onTap: _pickHardwareReport,
            ),
            const SizedBox(height: 10),
            _buildPickRow(
              title: 'ACPI 表目录',
              pathText: _acpiTablesPath,
              buttonText: '选择目录',
              onTap: _pickAcpiTables,
              optional: true,
            ),
            const SizedBox(height: 10),
            Text(
              _acpiTablesPath.isEmpty
                  ? '未选择 ACPI 表目录时，导入外部硬件报告后只能使用预制/原始 SSDT。'
                  : '将使用所选 ACPI 表目录进行定制 SSDT。',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: _hardwareReportPath.isEmpty
              ? null
              : () => Navigator.pop(
                    context,
                    _HardwareImportResult(
                      hardwareReportPath: _hardwareReportPath,
                      acpiTablesPath: _acpiTablesPath,
                    ),
                  ),
          child: const Text('导入'),
        ),
      ],
    );
  }

  Widget _buildPickRow({
    required String title,
    required String pathText,
    required String buttonText,
    required VoidCallback onTap,
    bool optional = false,
  }) {
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        SizedBox(
          width: 88,
          child: Text(
            optional ? '$title（可选）' : title,
            style: theme.textTheme.bodyMedium,
          ),
        ),
        Expanded(
          child: Container(
            height: 34,
            alignment: Alignment.centerLeft,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            decoration: BoxDecoration(
              color: theme.colorScheme.surfaceContainerHighest.withValues(
                alpha: 0.45,
              ),
              border: Border.all(color: palette.hairline),
              borderRadius: BorderRadius.circular(AppRadius.sm),
            ),
            child: Text(
              pathText.isEmpty ? '未选择' : pathText,
              overflow: TextOverflow.ellipsis,
              style: monoStyle(context, fontSize: 11).copyWith(
                color: pathText.isEmpty
                    ? theme.colorScheme.onSurfaceVariant
                    : theme.colorScheme.onSurface,
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        SizedBox(
          width: 96,
          height: 34,
          child: OutlinedButton(
            onPressed: onTap,
            style: OutlinedButton.styleFrom(padding: EdgeInsets.zero),
            child: Text(buttonText),
          ),
        ),
      ],
    );
  }

  Future<void> _pickHardwareReport() async {
    final path = await FileUtils.openFile(
      widget.initialDirectory,
      allowedExtensions: const ['txt', 'json'],
    );
    if (path.isEmpty || !mounted) return;
    setState(() => _hardwareReportPath = path);
  }

  Future<void> _pickAcpiTables() async {
    final path = await FileUtils.openFileExplorer(widget.initialDirectory);
    if (path.isEmpty || !mounted) return;
    setState(() => _acpiTablesPath = path);
  }
}
