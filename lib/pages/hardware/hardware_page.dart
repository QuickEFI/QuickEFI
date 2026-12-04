import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:oktoast/oktoast.dart';
import 'package:quickefi/pages/shared/widgets/app_ui.dart';
import 'package:quickefi/pages/shared/widgets/guide_step_bar.dart';
import 'package:quickefi/utils/app_design.dart';
import 'package:quickefi/utils/file_util.dart';
import 'package:quickefi/utils/i18n.dart';
import 'package:quickefi/utils/hardware/analysis/hardware_utils.dart';
import 'package:quickefi/utils/hardware/hardware_info.dart';
import 'package:quickefi/widgets/app_drop_target.dart';
import 'widgets/hardware_status_bar.dart';
import 'widgets/hardware_dashboard.dart';
import 'widgets/hardware_export.dart';
import 'hardware_page_controller.dart';
import 'hardware_usage_sampler.dart';

class HardwarePage extends StatefulWidget {
  const HardwarePage({super.key});

  @override
  State<HardwarePage> createState() => _HardwarePageState();
}

class _HardwarePageState extends State<HardwarePage> {
  final HardwarePageController _controller = HardwarePageController();
  final HardwareUsageSampler _usageSampler = HardwareUsageSampler();
  final GlobalKey _captureKey = GlobalKey();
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
    _usageSampler.start();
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
  }

  @override
  void dispose() {
    _controller.removeListener(_onControllerChanged);
    _controller.dispose();
    _usageSampler.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(children: [
      _buildPageHeader(),
      Expanded(child: _buildContent()),
      _buildStatusBar(),
      GuideStepBar(
        summary: [
          if (_controller.rawInfo != null)
            AppPill(
              _hardwareSummaryLabel(),
              tone: AppTone.neutral,
              icon: Icons.developer_board_rounded,
            ),
        ],
        hint: '下一步到设置向导读取本机配置',
        onNext: () => context.go('/guide/wizard'),
        nextLabel: L10n.t('hardware.nextWizard'),
      ),
    ]);
  }

  String _hardwareSummaryLabel() {
    final data = _controller.rawInfo ?? const <String, dynamic>{};
    final cpu = safeList(data['CPU']);
    final name = cpu.isEmpty ? '' : safeStr(safeMap(cpu.first)['Name']);
    final board = safeMap(data['Motherboard']);
    final boardName = safeStr(
      board['Product'],
      fallback: safeStr(board['Model']),
    );
    return [name, boardName].where((item) => item.isNotEmpty).join('  ·  ');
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
            ? L10n.t('hardware.scanning')
            : hasData
                ? L10n.t('hardware.ready')
                : L10n.t('hardware.waiting');

        return Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: AppLayout.widePageMaxWidth,
            ),
            child: AppPageHeader(
              title: L10n.t('hardware.title'),
              leading: const AppIconBadge(icon: Icons.monitor_heart_outlined),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  AppPill(
                    label,
                    tone: tone,
                    icon: isLoading
                        ? Icons.hourglass_top_rounded
                        : hasData
                            ? Icons.check_circle_outline_rounded
                            : Icons.search_rounded,
                  ),
                  const SizedBox(width: AppSpacing.md),
                  TextButton.icon(
                    onPressed: hasData ? _copyHardwareInfo : null,
                    icon: const Icon(Icons.content_copy_rounded, size: 16),
                    label: Text(L10n.t('common.copy')),
                  ),
                  PopupMenuButton<String>(
                    tooltip: '导出硬件信息',
                    enabled: hasData,
                    onSelected: (value) {
                      switch (value) {
                        case 'image':
                          _exportHardwareImage();
                          break;
                        case 'text':
                          _exportHardwareText();
                          break;
                      }
                    },
                    itemBuilder: (context) => [
                      PopupMenuItem(
                        value: 'image',
                        child: _HeaderMenuRow(
                          icon: Icons.image_outlined,
                          label: L10n.t('common.exportPng'),
                        ),
                      ),
                      PopupMenuItem(
                        value: 'text',
                        child: _HeaderMenuRow(
                          icon: Icons.text_snippet_outlined,
                          label: L10n.t('common.exportTxt'),
                        ),
                      ),
                    ],
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.sm,
                        vertical: AppSpacing.xs + 2,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            '导出',
                            style: TextStyle(
                              fontSize: 14,
                              color: hasData
                                  ? Theme.of(context).colorScheme.primary
                                  : Theme.of(context).disabledColor,
                            ),
                          ),
                          Icon(
                            Icons.arrow_drop_down_rounded,
                            size: 18,
                            color: hasData
                                ? Theme.of(context).colorScheme.primary
                                : Theme.of(context).disabledColor,
                          ),
                        ],
                      ),
                    ),
                  ),
                  SizedBox(width: AppSpacing.xs),
                  OutlinedButton.icon(
                    onPressed: _importHardwareMaterials,
                    icon: const Icon(Icons.file_open_outlined, size: 17),
                    label: Text(L10n.t('hardware.import')),
                  ),
                  if (_controller.hasImportedHardware)
                    Padding(
                      padding: const EdgeInsets.only(left: AppSpacing.sm),
                      child: Tooltip(
                        message: _controller.hasImportedAcpiTables
                            ? '当前使用导入的硬件报告：${_controller.importedHardwarePath}'
                            : '当前使用导入的硬件报告：${_controller.importedHardwarePath}\n未导入 ACPI 表，定制 SSDT 不可用。',
                        child: const AppPill(
                          '外部报告',
                          tone: AppTone.warning,
                          icon: Icons.upload_file_rounded,
                        ),
                      ),
                    ),
                  if (Platform.isWindows)
                    IconButton(
                      tooltip: L10n.t('common.refresh'),
                      onPressed: isLoading
                          ? null
                          : () {
                              _resetHardwareDerivedOptions();
                              _controller.refreshHardwareInfo(clearCache: true);
                            },
                      icon: isLoading
                          ? const SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.refresh_rounded, size: 18),
                    ),
                  if (Platform.isWindows ||
                      Platform.isMacOS ||
                      Platform.isLinux)
                    PopupMenuButton<String>(
                      tooltip: L10n.t('common.more'),
                      icon: const Icon(Icons.more_horiz_rounded, size: 18),
                      onSelected: (value) {
                        switch (value) {
                          case 'refresh':
                            _resetHardwareDerivedOptions();
                            _controller.refreshHardwareInfo(clearCache: true);
                            break;
                          case 'export':
                            _controller.exportHardwareInfo();
                            break;
                          case 'exportAcpi':
                            _exportLocalAcpiTables();
                            break;
                        }
                      },
                      itemBuilder: (context) => [
                        if (Platform.isWindows)
                          const PopupMenuItem(
                            value: 'refresh',
                            child: _HeaderMenuRow(
                              icon: Icons.refresh_rounded,
                              label: '重新扫描硬件信息',
                            ),
                          ),
                        if (Platform.isWindows &&
                            _controller.importedHardwarePath.isEmpty)
                          const PopupMenuItem(
                            value: 'export',
                            child: _HeaderMenuRow(
                              icon: Icons.file_download_outlined,
                              label: '导出硬件报告',
                            ),
                          ),
                        if (Platform.isMacOS || Platform.isLinux)
                          const PopupMenuItem(
                            value: 'exportAcpi',
                            child: _HeaderMenuRow(
                              icon: Icons.table_chart_outlined,
                              label: '导出 ACPI 表',
                            ),
                          ),
                      ],
                    ),
                ],
              ),
            ),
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
            message:
                '当前使用外部硬件报告，但没有导入 ACPI 表目录。将回退到预制 / 原始 SSDT；如需定制，请重新导入并选择 ACPI 表目录。',
            tone: AppTone.warning,
            icon: Icons.warning_amber_rounded,
          ),
        ),
      Expanded(child: _buildHardwareBody()),
    ]);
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
          label: Text(L10n.t('hardware.import')),
        ),
      ],
    );
  }

  Widget _buildStatusBar() {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        // 空闲且用本机扫描时，状态由标题右侧的胶囊表示，不再占一条底栏。
        final hasImported = _controller.hasImportedHardware;
        if (!_controller.isLoading && !hasImported) {
          return const SizedBox.shrink();
        }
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
    return LayoutBuilder(
      builder: (context, constraints) {
        // 内容不足一屏时让卡片行撑高，避免窗口下方整块留白。
        final minHeight =
            (constraints.maxHeight - AppSpacing.xs - AppSpacing.lg)
                .clamp(0.0, double.infinity)
                .toDouble();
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
              constraints: const BoxConstraints(maxWidth: 1560),
              child: RepaintBoundary(
                key: _captureKey,
                child: ValueListenableBuilder<HardwareUsage?>(
                  valueListenable: _usageSampler,
                  builder: (context, usage, _) => HardwareDashboard(
                    data: data,
                    usage: _controller.hasImportedHardware ? null : usage,
                    minHeight: minHeight,
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  HardwareUsage? get _currentUsage =>
      _controller.hasImportedHardware ? null : _usageSampler.value;

  Future<void> _copyHardwareInfo() async {
    final data = _controller.rawInfo;
    if (data == null) return;
    final text = buildHardwareText(data, usage: _currentUsage);
    await Clipboard.setData(ClipboardData(text: text));
    if (mounted) showToast(L10n.t('hardware.copyDone'));
  }

  Future<String> _hardwareExportDirectory() async {
    final base = _controller.outputDirectory.isNotEmpty
        ? _controller.outputDirectory
        : await FileUtils.getDefaultOutputDirectory();
    final target = Directory(
      '$base${Platform.pathSeparator}QuickEFI-HardwareInfo',
    );
    if (!await target.exists()) {
      await target.create(recursive: true);
    }
    return target.path;
  }

  String _exportFileName(String extension) {
    final now = DateTime.now();
    String pad(int value) => value.toString().padLeft(2, '0');
    final stamp = '${now.year}${pad(now.month)}${pad(now.day)}-'
        '${pad(now.hour)}${pad(now.minute)}${pad(now.second)}';
    return 'QuickEFI-硬件信息-$stamp.$extension';
  }

  Future<void> _exportHardwareText() async {
    final data = _controller.rawInfo;
    if (data == null) return;
    try {
      final directory = await _hardwareExportDirectory();
      final fileName = _exportFileName('txt');
      await FileUtils.saveToFile(
        content: buildHardwareText(data, usage: _currentUsage),
        fileName: fileName,
        directoryPath: directory,
      );
      if (!mounted) return;
      showToast('已导出：$directory${Platform.pathSeparator}$fileName');
      FileUtils.revealInFileExplorer(directory);
    } catch (error) {
      if (mounted) showToast('导出失败：$error');
    }
  }

  Future<void> _exportHardwareImage() async {
    if (_controller.rawInfo == null) return;
    try {
      final boundary = _captureKey.currentContext?.findRenderObject()
          as RenderRepaintBoundary?;
      final image = await boundary?.toImage(pixelRatio: 2);
      final bytes = await image?.toByteData(format: ui.ImageByteFormat.png);
      if (bytes == null) {
        if (mounted) showToast('截图失败，请重试');
        return;
      }
      final directory = await _hardwareExportDirectory();
      final path =
          '$directory${Platform.pathSeparator}${_exportFileName('png')}';
      await File(path).writeAsBytes(bytes.buffer.asUint8List());
      if (!mounted) return;
      showToast('已导出图片：$path');
      FileUtils.revealInFileExplorer(directory);
    } catch (error) {
      if (mounted) showToast('导出图片失败：$error');
    }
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

/// 标题栏「更多」菜单里的一行。
class _HeaderMenuRow extends StatelessWidget {
  const _HeaderMenuRow({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(
          icon,
          size: 16,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
        const SizedBox(width: AppSpacing.sm),
        Text(label),
      ],
    );
  }
}
