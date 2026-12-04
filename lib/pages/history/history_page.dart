import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:oktoast/oktoast.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';
import 'package:quickefi/extension/int_extension.dart';
import 'package:quickefi/pages/hardware/widgets/efi_build_progress_dialog.dart';
import 'package:quickefi/pages/manual/manual_page.dart';
import 'package:quickefi/pages/history/efi_upload_dialog.dart';
import 'package:quickefi/pages/history/history_event_notifier.dart';
import 'package:quickefi/pages/history/model/history_model.dart';
import 'package:quickefi/pages/shared/widgets/app_card.dart';
import 'package:quickefi/pages/shared/widgets/app_frame.dart';
import 'package:quickefi/pages/shared/widgets/app_ui.dart';
import 'package:quickefi/utils/app_design.dart';
import 'package:quickefi/utils/config/build/efi_build_options.dart';
import 'package:quickefi/utils/config/build/efi_build_pipeline.dart';
import 'package:quickefi/utils/config/config_model.dart';
import 'package:quickefi/utils/config/services/config_apply_inbox.dart';
import 'package:quickefi/utils/config/services/config_service.dart';
import 'package:quickefi/utils/config/services/config_session.dart';
import 'package:quickefi/utils/community/efi_upload_service.dart';
import 'package:quickefi/utils/constant.dart';
import 'package:quickefi/utils/file_util.dart';
import 'package:quickefi/utils/theme.dart';
import 'package:sp_util/sp_util.dart';

/// 历史记录
class HistoryPage extends StatefulWidget {
  const HistoryPage({super.key, this.embedded = false});

  /// 嵌入到生成引导的第二个 Tab 时不再套页面骨架。
  final bool embedded;

  @override
  State<HistoryPage> createState() => HistoryPageState();
}

class HistoryPageState extends State<HistoryPage> {
  final ScrollController _historyScrollController = ScrollController();
  final TextEditingController _searchController = TextEditingController();

  List<HistoryModel> historyModels = <HistoryModel>[];

  bool _loading = true;
  bool _openingManualPage = false;
  bool _exporting = false;
  bool _deletingAll = false;
  bool _importingEfi = false;
  bool _uploadingEfi = false;
  bool _newestFirst = true;
  String _query = '';
  ConfigModel? _editingConfigModel;
  late final HistoryEventNotifier _historyEventNotifier;

  @override
  void initState() {
    super.initState();
    _historyEventNotifier = HistoryEventNotifier.instance;
    _historyEventNotifier.addListener(_handleHistoryChanged);
    loadHistoryModels();
  }

  @override
  void dispose() {
    _historyEventNotifier.removeListener(_handleHistoryChanged);
    _historyScrollController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  void _handleHistoryChanged() {
    if (!mounted) return;
    loadHistoryModels();
  }

  /// 获取本地历史记录
  Future<void> loadHistoryModels({bool showLoading = false}) async {
    if (showLoading && mounted) {
      setState(() {
        _loading = true;
      });
    }

    var models = <HistoryModel>[];

    try {
      models = SpUtil.getObjList(
            Constant.historyConfigModel,
            (value) => HistoryModel.fromJson(value as Map<String, dynamic>),
          ) ??
          <HistoryModel>[];

      // SpUtil 可能返回不可变列表，排序前先复制一份。
      models = List<HistoryModel>.of(models)
        ..sort((a, b) => b.timestamp.compareTo(a.timestamp));
    } catch (error, stackTrace) {
      debugPrint('loadHistoryModels failed: $error');
      debugPrintStack(stackTrace: stackTrace);
    }

    if (!mounted) return;

    setState(() {
      historyModels = models;
      _loading = false;
    });
  }

  Future<ConfigModel> loadConfigModel(HistoryModel historyModel) {
    return FileUtils.readFromFile(
      directoryPath: _historyStorageName(historyModel),
    );
  }

  Future<void> produceEFIWithConfigModel(
    ConfigModel configModel,
    HistoryModel historyModel,
  ) async {
    if (!mounted) return;

    final progress = EfiBuildProgressDialog.show(context);
    progress.addLine('正在载入历史配置...');
    try {
      final result = await EfiBuildPipeline(ConfigService()).buildResult(
        configModel: configModel,
        mode: ConfigModelMode.history,
        options: EfiBuildOptions(
          efiNameOverride: historyModel.name,
          saveHistory: false,
        ),
      );
      progress.complete(
        success: result.success,
        outputPath: result.efiRootPath,
        message: result.success
            ? 'EFI 已重新生成。原历史记录保持不变。'
            : '生成失败，请确认输出目录可写，并在 EFI 目录未被占用时重试。',
      );
    } catch (error, stackTrace) {
      debugPrint('produceEFIWithConfigModel failed: $error');
      debugPrintStack(stackTrace: stackTrace);
      progress.addLine('生成失败: $error');
      progress.complete(
        success: false,
        outputPath: '',
        message: '配置 EFI 发生错误：$error',
      );
    }
  }

  Future<void> exportEFI(HistoryModel historyModel) async {
    if (_exporting) return;

    _exporting = true;

    try {
      final configModel = await loadConfigModel(historyModel);

      if (!mounted) return;

      await produceEFIWithConfigModel(configModel, historyModel);
    } catch (error, stackTrace) {
      debugPrint('exportEFI failed: $error');
      debugPrintStack(stackTrace: stackTrace);
    } finally {
      _exporting = false;
    }
  }

  /// 生成 EFI 压缩包并上传到社区审核。
  Future<void> uploadEfi(HistoryModel historyModel) async {
    if (_uploadingEfi) return;
    final configModel = await loadConfigModel(historyModel);
    if (!mounted) return;
    final request = await showDialog<EfiUploadRequest>(
      context: context,
      barrierDismissible: false,
      builder: (_) => EfiUploadDialog(
        config: configModel,
        history: historyModel,
      ),
    );
    if (request == null || !mounted) return;

    setState(() => _uploadingEfi = true);
    final progress = EfiBuildProgressDialog.show(context);
    Directory? temp;
    try {
      progress.addLine('正在生成 EFI…');
      final result = await EfiBuildPipeline(ConfigService()).buildResult(
        configModel: configModel,
        mode: ConfigModelMode.history,
        options: EfiBuildOptions(
          efiNameOverride: historyModel.name,
          saveHistory: false,
        ),
      );
      if (!result.success || result.efiRootPath.isEmpty) {
        progress.complete(
          success: false,
          outputPath: '',
          message: 'EFI 生成失败，请先生成一次 EFI 再上传。',
        );
        return;
      }

      progress.addLine('正在压缩 EFI…');
      temp = await Directory.systemTemp.createTemp('quickefi-upload');
      final zipped = await FileUtils.compressFileOrFolder(
        result.efiRootPath,
        outputPath: temp.path,
      );
      final zip = File(
        p.join(temp.path, '${p.basename(result.efiRootPath)}.zip'),
      );
      if (!zipped || !await zip.exists()) {
        progress.complete(
          success: false,
          outputPath: '',
          message: 'EFI 压缩失败。',
        );
        return;
      }

      progress.addLine('正在上传到社区…');
      final response = await EfiUploadService.submit(
        efiZip: zip,
        fields: {
          'platform': request.platform,
          'os_version': request.osVersion,
          'board_model': request.boardModel,
          'chipset': request.chipset,
          'cpu': request.cpu,
          'igpu': request.igpu,
          'dgpu_model': request.dgpu,
          'audio_model': request.audio,
          'eth': request.network,
          'vendor': request.vendor,
          'generation': request.generation,
          'notes': request.notes,
          'device_status': request.deviceStatus,
          'hardware_report': request.hardwareReport,
          'agree': 'true',
        },
      );
      progress.complete(
        success: response.success,
        outputPath: response.id,
        message: response.message,
      );
    } catch (error, stackTrace) {
      debugPrint('uploadEfi failed: $error');
      debugPrintStack(stackTrace: stackTrace);
      progress.complete(
        success: false,
        outputPath: '',
        message: '上传失败：$error',
      );
    } finally {
      if (temp != null) {
        try {
          await temp.delete(recursive: true);
        } catch (_) {}
      }
      if (mounted) setState(() => _uploadingEfi = false);
    }
  }

  /// 更新某个历史记录
  Future<void> updateHistoryModel(HistoryModel historyModel) async {
    final models = List<HistoryModel>.from(historyModels)
      ..sort((a, b) => b.timestamp.compareTo(a.timestamp));

    _saveHistoryModels(models);

    if (!mounted) return;

    setState(() {
      historyModels = models;
    });
  }

  /// 删除某个历史记录
  Future<void> deleteHistory(HistoryModel historyModel) async {
    final targetKey = _historyStorageName(historyModel);
    final historyDirectory = await FileUtils.getHistoryDirectory();
    final historyFile = p.join(historyDirectory, targetKey);

    try {
      await FileUtils.deleteFile(historyFile);
    } catch (error, stackTrace) {
      debugPrint('deleteHistory file failed: $error');
      debugPrintStack(stackTrace: stackTrace);
    }

    final models = historyModels
        .where((item) => _historyStorageName(item) != targetKey)
        .toList()
      ..sort((a, b) => b.timestamp.compareTo(a.timestamp));

    _saveHistoryModels(models);

    if (!mounted) return;

    setState(() {
      historyModels = models;
    });
  }

  /// 删除所有历史记录
  Future<void> deleteAllHistories() async {
    if (_deletingAll || historyModels.isEmpty) return;

    setState(() => _deletingAll = true);

    try {
      final historyDirectory = await FileUtils.getHistoryDirectory();
      await FileUtils.deleteFilesAndDirectories(historyDirectory);

      _saveHistoryModels(<HistoryModel>[]);

      if (!mounted) return;

      setState(() {
        historyModels = <HistoryModel>[];
      });
    } catch (error, stackTrace) {
      debugPrint('deleteAllHistories failed: $error');
      debugPrintStack(stackTrace: stackTrace);
    } finally {
      if (mounted) setState(() => _deletingAll = false);
    }
  }

  /// 进入编辑页面。
  ///
  /// 注意：这里不要再用 Navigator.push。
  /// rootNavigator: true 会覆盖整个 UI；
  /// rootNavigator: false 会重新触发 NavigationView / StatefulShellRoute 内部布局冲突。
  ///
  /// 这里改为 HistoryPage 内部状态切换，既能附着在右侧内容区，
  /// 又能避开 branch Navigator push/pop 的偶发崩溃。
  Future<void> gotoManualPage(HistoryModel historyModel) async {
    if (_openingManualPage) return;

    _openingManualPage = true;

    try {
      final configModel = await loadConfigModel(historyModel);

      if (!mounted) return;

      // 把历史配置直接应用到现在的主编辑器。
      ConfigApplyInbox.push(configModel);
      context.go('/guide/wizard');
    } catch (error, stackTrace) {
      debugPrint('gotoManualPage failed: $error');
      debugPrintStack(stackTrace: stackTrace);
      showToast('历史配置载入失败');
    } finally {
      _openingManualPage = false;
    }
  }

  void _exitManualPage() {
    if (_editingConfigModel == null) return;

    setState(() {
      _editingConfigModel = null;
    });

    _reloadHistoryAfterExitManualPage();
  }

  void _reloadHistoryAfterExitManualPage() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      loadHistoryModels();
    });
  }

  void _saveHistoryModels(List<HistoryModel> models) {
    SpUtil.putObjectList(
      Constant.historyConfigModel,
      models.map((item) => item.toJson()).toList(),
    );
  }

  String _historyStorageName(HistoryModel historyModel) {
    return '${historyModel.path}-${historyModel.timestamp.yyyy_MM_dd_HH_mm_ss()}';
  }

  List<HistoryModel> get _visibleModels {
    final query = _query.trim().toLowerCase();
    final models = historyModels.where((model) {
      if (query.isEmpty) return true;
      final title = model.name.isEmpty ? model.fileName : model.name;
      return title.toLowerCase().contains(query) ||
          model.fileName.toLowerCase().contains(query);
    }).toList();

    models.sort((a, b) => _newestFirst
        ? b.timestamp.compareTo(a.timestamp)
        : a.timestamp.compareTo(b.timestamp));
    return models;
  }

  @override
  Widget build(BuildContext context) {
    // 保留主题监听，主题变化时页面会跟随刷新。
    context.watch<AppTheme>();

    final editingConfigModel = _editingConfigModel;

    if (editingConfigModel != null) {
      return _HistoryManualPage(
        configModel: editingConfigModel,
        onBack: _exitManualPage,
      );
    }

    if (widget.embedded) {
      return Column(
        children: [
          Center(
            child: ConstrainedBox(
              constraints:
                  const BoxConstraints(maxWidth: AppLayout.pageMaxWidth),
              child: _buildToolbar(),
            ),
          ),
          Expanded(
            child: Center(
              child: ConstrainedBox(
                constraints:
                    const BoxConstraints(maxWidth: AppLayout.pageMaxWidth),
                child: _buildBody(),
              ),
            ),
          ),
        ],
      );
    }

    return AppPageShell(
      title: '历史记录',
      icon: Icons.history_rounded,
      trailing: _buildClearAllAction(),
      toolbar: _buildToolbar(),
      body: _buildBody(),
    );
  }

  Widget _buildClearAllAction() {
    final palette = AppPalette.of(context);
    final disabled = historyModels.isEmpty || _deletingAll;

    return TextButton.icon(
      onPressed: disabled ? null : _confirmDeleteAll,
      icon: const Icon(Icons.delete_sweep_outlined, size: 16),
      label: Text(_deletingAll ? '正在清空…' : '清空记录'),
      style: ButtonStyle(
        foregroundColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.disabled)) {
            return Theme.of(context)
                .colorScheme
                .onSurface
                .withValues(alpha: 0.38);
          }
          return palette.danger;
        }),
      ),
    );
  }

  Future<void> _confirmDeleteAll() async {
    if (historyModels.isEmpty || _deletingAll) return;
    final palette = AppPalette.of(context);

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('清空所有历史记录？'),
          content: Text(
            '将删除本机保存的 ${historyModels.length} 条 EFI 配置备份，此操作不可撤销。'
            '已输出的 EFI 文件夹不受影响。',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              style: FilledButton.styleFrom(
                backgroundColor: palette.danger,
                foregroundColor: palette.isDark ? Colors.black87 : Colors.white,
              ),
              child: const Text('清空'),
            ),
          ],
        );
      },
    );

    if (confirmed == true) {
      await deleteAllHistories();
    }
  }

  /// 导入外部 configModel / EFI 配置，写入历史并直接载入编辑器。
  Future<void> _importEfi() async {
    if (_importingEfi) return;
    setState(() => _importingEfi = true);
    try {
      final selected = await FileUtils.openFile('');
      if (selected.isEmpty || !mounted) return;
      await _importEfiFromPath(selected);
    } catch (error) {
      showToast('导入失败：$error');
    } finally {
      if (mounted) setState(() => _importingEfi = false);
    }
  }

  Future<void> _importEfiFromPath(String selected) async {
    final model = await FileUtils.readFromFile(directoryPath: selected);
    final rawName = p.basename(selected);
    final displayName = rawName == 'configModel' ? '导入的 EFI' : rawName;
    final timestamp = DateTime.now().millisecondsSinceEpoch;
    final historyDirectory = await FileUtils.getHistoryDirectory();
    final fileName = '$displayName-${timestamp.yyyy_MM_dd_HH_mm_ss()}';
    await FileUtils.saveToFile(
      content: jsonEncode(model.toJson()),
      directoryPath: historyDirectory,
      fileName: fileName,
    );

    final historyModel = HistoryModel(
      path: p.join(historyDirectory, displayName),
      name: displayName,
      fileName: displayName,
      timestamp: timestamp,
    );
    _saveHistoryModels([...historyModels, historyModel]);
    await loadHistoryModels();

    ConfigApplyInbox.push(model);
    if (!mounted) return;
    context.go('/guide/wizard');
    showToast('已导入并载入编辑器');
  }

  Widget _buildToolbar() {
    final theme = Theme.of(context);
    final visibleCount = _visibleModels.length;

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.pageGutter,
        0,
        AppSpacing.pageGutter,
        AppSpacing.md,
      ),
      // 工具条在 Center/ConstrainedBox 里若按内容宽度收缩会被居中，
      // 左侧留出一大片空白；定宽铺满后与下方列表左对齐。
      child: SizedBox(
        width: double.infinity,
        child: Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.sm,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            FilledButton.icon(
              onPressed: _importingEfi ? null : _importEfi,
              icon: _importingEfi
                  ? const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.upload_file_rounded, size: 17),
              label: Text(_importingEfi ? '导入中…' : '导入 EFI'),
            ),
            SizedBox(
              width: 300,
              child: TextField(
                controller: _searchController,
                onChanged: (value) => setState(() => _query = value),
                decoration: InputDecoration(
                  hintText: '搜索名称或文件名',
                  prefixIcon: const Icon(Icons.search_rounded, size: 18),
                  suffixIcon: _query.isEmpty
                      ? null
                      : IconButton(
                          tooltip: '清除搜索',
                          icon: const Icon(Icons.close_rounded, size: 16),
                          onPressed: () {
                            _searchController.clear();
                            setState(() => _query = '');
                          },
                        ),
                ),
              ),
            ),
            OutlinedButton.icon(
              onPressed: () => setState(() => _newestFirst = !_newestFirst),
              icon: const Icon(Icons.swap_vert_rounded, size: 16),
              label: Text(_newestFirst ? '最新优先' : '最早优先'),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Text(
                historyModels.isEmpty
                    ? ''
                    : '$visibleCount / ${historyModels.length} 条',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _exportConfigModel(HistoryModel historyModel) async {
    final ConfigModel model;
    try {
      model = await loadConfigModel(historyModel);
    } catch (_) {
      if (mounted) showToast('无法读取该历史配置');
      return;
    }
    final safeName = p.basename(historyModel.name).replaceAll('.', '_');
    final path = await FilePicker.platform.saveFile(
      dialogTitle: '导出 configModel',
      fileName: '$safeName.json',
      type: FileType.custom,
      allowedExtensions: const ['json'],
    );
    if (path == null || path.isEmpty) return;
    await File(path).writeAsString(
      const JsonEncoder.withIndent('  ').convert(model.toJson()),
      flush: true,
    );
    if (mounted) showToast('已导出到 $path');
  }

  Widget _buildBody() {
    if (_loading) {
      return const Center(
        child: SizedBox(
          width: 22,
          height: 22,
          child: CircularProgressIndicator(strokeWidth: 2.4),
        ),
      );
    }

    if (historyModels.isEmpty) {
      return AppEmptyState(
        icon: Icons.history_toggle_off_rounded,
        title: '还没有历史记录',
        message: '每次成功生成 EFI 后，配置会自动备份到这里，方便随时回到旧版本。',
        actions: [
          FilledButton.icon(
            onPressed: () => context.go('/guide/wizard'),
            icon: const Icon(Icons.add_rounded, size: 18),
            label: const Text('打开设置向导'),
          ),
        ],
      );
    }

    final models = _visibleModels;

    if (models.isEmpty) {
      return AppEmptyState(
        compact: true,
        icon: Icons.search_off_rounded,
        title: '没有匹配的记录',
        message: '换个关键词，或切换排序方式再试试。',
      );
    }

    return Scrollbar(
      controller: _historyScrollController,
      child: ListView.separated(
        controller: _historyScrollController,
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.pageGutter,
          2,
          AppSpacing.pageGutter,
          AppSpacing.xl,
        ),
        itemCount: models.length,
        separatorBuilder: (_, __) => const SizedBox(height: AppSpacing.sm),
        itemBuilder: (context, index) {
          final historyModel = models[index];
          return KeyedSubtree(
            key: ValueKey(_historyStorageName(historyModel)),
            child: _HistoryListRow(
              historyModel: historyModel,
              onContinue: () => gotoManualPage(historyModel),
              onRegenerate: () => exportEFI(historyModel),
              onUpload: () => uploadEfi(historyModel),
              onExportConfig: () => _exportConfigModel(historyModel),
              onDelete: () => deleteHistory(historyModel),
            ),
          );
        },
      ),
    );
  }
}

class _HistoryListRow extends StatelessWidget {
  const _HistoryListRow({
    required this.historyModel,
    required this.onContinue,
    required this.onRegenerate,
    required this.onUpload,
    required this.onExportConfig,
    required this.onDelete,
  });

  final HistoryModel historyModel;
  final VoidCallback onContinue;
  final VoidCallback onRegenerate;
  final VoidCallback onUpload;
  final VoidCallback onExportConfig;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);
    final meta = [
      if (historyModel.platform.trim().isNotEmpty) historyModel.platform,
      if (historyModel.smbios.trim().isNotEmpty) '机型 ${historyModel.smbios}',
      if (historyModel.kextCount > 0) '${historyModel.kextCount} 个 KEXT',
    ].join(' · ');
    return AppCard(
      padding: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: palette.soft(palette.accent),
                borderRadius: BorderRadius.circular(AppRadius.sm),
              ),
              child: Icon(
                Icons.history_rounded,
                size: 20,
                color: palette.accentStrong,
              ),
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    historyModel.name.isEmpty
                        ? historyModel.fileName
                        : historyModel.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    meta.isEmpty ? '旧版记录' : meta,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    historyModel.timestamp == 0
                        ? '时间未知'
                        : historyModel.timestamp.yyyy_MM_dd_HHmmss(),
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  if (historyModel.note.trim().isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      historyModel.note,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelSmall,
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: AppSpacing.md),
            Wrap(
              spacing: AppSpacing.xs,
              runSpacing: AppSpacing.xs,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                TextButton.icon(
                  onPressed: onContinue,
                  icon: const Icon(Icons.edit_outlined, size: 16),
                  label: const Text('继续编辑'),
                ),
                OutlinedButton.icon(
                  onPressed: onRegenerate,
                  icon: const Icon(Icons.refresh_rounded, size: 16),
                  label: const Text('重新生成'),
                ),
                TextButton.icon(
                  onPressed: onUpload,
                  icon: const Icon(Icons.cloud_upload_rounded, size: 16),
                  label: const Text('上传社区'),
                ),
                TextButton.icon(
                  onPressed: onExportConfig,
                  icon: const Icon(Icons.file_download_outlined, size: 16),
                  label: const Text('导出'),
                ),
                IconButton(
                  tooltip: '删除记录',
                  onPressed: onDelete,
                  icon: const Icon(Icons.delete_outline_rounded, size: 18),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _HistoryManualPage extends StatelessWidget {
  const _HistoryManualPage({
    required this.configModel,
    required this.onBack,
  });

  final ConfigModel configModel;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    return AppPageShell(
      title: '编辑 EFI 配置',
      headerLeading: IconButton(
        tooltip: '返回历史记录',
        onPressed: onBack,
        icon: const Icon(Icons.arrow_back_rounded, size: 18),
      ),
      trailing: const AppPill(
        '历史版本',
        tone: AppTone.neutral,
        icon: Icons.history_rounded,
      ),
      body: ManualPage(
        configModel: configModel,
        configModelMode: ConfigModelMode.history,
      ),
    );
  }
}
