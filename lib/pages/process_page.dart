import 'dart:io';

import 'package:desktop_drop/desktop_drop.dart';
import 'package:flutter/material.dart';
import 'package:oktoast/oktoast.dart';
import 'package:path/path.dart' as path;
import 'package:quickefi/pages/shared/widgets/app_ui.dart';
import 'package:quickefi/utils/app_design.dart';
import 'package:quickefi/utils/config/models/acpi/acpi.dart';
import 'package:quickefi/utils/config/models/acpi/acpi_add_item.dart';
import 'package:quickefi/utils/config/models/acpi/acpi_delete_item.dart';
import 'package:quickefi/utils/config/models/acpi/acpi_patch_item.dart';
import 'package:quickefi/utils/config/models/acpi/acpi_quirks.dart';
import 'package:quickefi/utils/config/presets/platform_profiles/platform_configs.dart';
import 'package:quickefi/utils/file_util.dart';
import 'package:quickefi/utils/ssdttool/parser.dart';

import '../utils/config/config_model.dart';
import '../utils/config/services/config_session.dart';
import 'package:quickefi/pages/manual/manual_page.dart';

class ProcessPage extends StatefulWidget {
  const ProcessPage({super.key});

  @override
  State<ProcessPage> createState() => _ProcessPageState();
}

class _ProcessPageState extends State<ProcessPage> {
  ConfigModel? _configModel;
  String? _acpiSourceDirectory;

  bool _highlighted = false;
  bool _importing = false;
  int _configRevision = 0;

  bool get _hasConfigModel => _configModel != null;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Column(
        children: [
          AppPageHeader(
            title: '加工 EFI',
            subtitle: '导入此前生成的 configModel，继续调整选项并重新输出，无需从头配置。',
            leading: const AppIconBadge(icon: Icons.tune_rounded),
            trailing: FilledButton.icon(
              onPressed: _importing ? null : _pickAndImportConfigModel,
              icon: _importing
                  ? const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.file_open_outlined, size: 17),
              label: Text(_importing ? '正在导入…' : '导入 configModel'),
            ),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.pageGutter,
                0,
                AppSpacing.pageGutter,
                AppSpacing.lg,
              ),
              child: _buildContent(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildContent() {
    final configModel = _configModel;
    return Column(
      children: [
        if (configModel != null) _buildLoadedBar(),
        Expanded(
          child: DropTarget(
            onDragDone: _handleDragDone,
            onDragEntered: (_) => _setHighlighted(true),
            onDragExited: (_) => _setHighlighted(false),
            child: _buildDropTargetBody(),
          ),
        ),
      ],
    );
  }

  Widget _buildLoadedBar() {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: Row(
        children: [
          const AppPill(
            '已加载配置',
            tone: AppTone.success,
            icon: Icons.check_circle_outline_rounded,
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Text(
              '可修改任意选项后重新生成；拖动新的 configModel 可直接替换。',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          TextButton.icon(
            onPressed: _importing ? null : _clearConfigModel,
            icon: const Icon(Icons.restart_alt_rounded, size: 16),
            label: const Text('清除当前配置'),
          ),
        ],
      ),
    );
  }

  Widget _buildDropTargetBody() {
    final configModel = _configModel;

    if (configModel != null) {
      return Stack(
        children: [
          Positioned.fill(
            child: _buildManualPage(configModel),
          ),
          if (_highlighted || _importing)
            Positioned.fill(
              child: IgnorePointer(
                child: AnimatedContainer(
                  duration: AppMotion.fast,
                  curve: AppMotion.curve,
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(AppRadius.md),
                    border: Border.all(
                      color: Theme.of(context).colorScheme.primary,
                      width: 1.5,
                    ),
                  ),
                  child: Center(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: Theme.of(context).colorScheme.surface,
                        borderRadius: BorderRadius.circular(AppRadius.md),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.12),
                            blurRadius: 12,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 18,
                          vertical: 12,
                        ),
                        child: Text(
                          _importing ? '正在导入 configModel…' : '松开鼠标替换当前配置',
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      );
    }

    return _buildEmptyDropArea();
  }

  Widget _buildManualPage(ConfigModel configModel) {
    return ManualPage(
      key: ValueKey<int>(_configRevision),
      configModel: configModel,
      configModelMode: ConfigModelMode.process,
      acpiSourceDirectory: _acpiSourceDirectory,
    );
  }

  Widget _buildEmptyDropArea() {
    final palette = AppPalette.of(context);
    final scheme = Theme.of(context).colorScheme;

    return AnimatedContainer(
      duration: AppMotion.fast,
      curve: AppMotion.curve,
      decoration: BoxDecoration(
        color: _highlighted
            ? scheme.primary.withValues(alpha: 0.06)
            : Colors.transparent,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(
          color: _highlighted ? scheme.primary : palette.hairline,
          width: _highlighted ? 1.4 : 1,
        ),
      ),
      child: AppEmptyState(
        icon: Icons.upload_file_rounded,
        title: _importing ? '正在导入 configModel…' : '拖入 configModel 文件',
        message: '文件位于 QuickEFI 输出的 EFI 文件夹根部。\n也可以点击下方按钮选择，或直接拖拽到窗口任意位置。',
        actions: [
          FilledButton.icon(
            onPressed: _importing ? null : _pickAndImportConfigModel,
            icon: const Icon(Icons.folder_open_outlined, size: 18),
            label: const Text('选择文件'),
          ),
        ],
      ),
    );
  }

  Future<void> _handleDragDone(DropDoneDetails detail) async {
    if (detail.files.isEmpty) return;

    final filePath = detail.files.last.path;
    if (!_isConfigModelFile(filePath)) {
      _setHighlighted(false);
      return;
    }

    await _readConfigModelFromPath(filePath);
  }

  Future<void> _pickAndImportConfigModel() async {
    if (_importing) return;

    final selectPath = await FileUtils.openFile('');

    if (selectPath.isEmpty) return;

    await _readConfigModelFromPath(selectPath);
  }

  Future<void> _readConfigModelFromPath(String filePath) async {
    if (_importing) return;

    _setImporting(true);

    try {
      final configModel = await FileUtils.readFromFile(
        directoryPath: filePath,
      );
      _validateImportedConfigModel(configModel);
      _syncAcpiFromSourceConfig(configModel, filePath);
      final acpiSourceDirectory = _findAcpiSourceDirectory(filePath);

      if (!mounted) return;

      setState(() {
        _configModel = configModel;
        _acpiSourceDirectory = acpiSourceDirectory;
        _highlighted = false;
        _configRevision++;
      });
    } catch (error, stackTrace) {
      debugPrint('read configModel failed: $error');
      debugPrintStack(stackTrace: stackTrace);

      if (!mounted) return;

      setState(() {
        _configModel = null;
        _acpiSourceDirectory = null;
        _highlighted = false;
        _configRevision++;
      });
      showToast('导入的配置数据不符合要求，请重新导入 configModel 文件');
    } finally {
      _setImporting(false);
    }
  }

  bool _isConfigModelFile(String filePath) {
    if (filePath.isEmpty) return false;
    final file = File(filePath);
    if (!file.existsSync()) return false;
    return file.uri.pathSegments.last == 'configModel';
  }

  void _validateImportedConfigModel(ConfigModel configModel) {
    final platformModel = Configs().configsRepository.getPlatformModel(
          configModel.cpuType,
          configModel.platformType,
        );

    if (platformModel == null ||
        !platformModel.platforms.containsKey(configModel.platformCode) ||
        configModel.platformInfo.generic == null) {
      throw const FormatException('Invalid imported configModel data');
    }
  }

  String? _findAcpiSourceDirectory(String configModelPath) {
    final acpiDirectory = Directory(
      path.join(path.dirname(configModelPath), 'EFI', 'OC', 'ACPI'),
    );
    if (!acpiDirectory.existsSync()) return null;
    return acpiDirectory.path;
  }

  void _syncAcpiFromSourceConfig(
    ConfigModel configModel,
    String configModelPath,
  ) {
    final configPlist = File(
      path.join(path.dirname(configModelPath), 'EFI', 'OC', 'config.plist'),
    );
    if (!configPlist.existsSync()) return;

    final result = PlistParser().loadPlist(configPlist.path);
    if (result.status != PlistParseStatus.success) return;

    final acpi = _asMap(result.data?['ACPI']);
    if (acpi.isEmpty) return;

    configModel.acpi = Acpi(
      acpiAddItems: _parseList(acpi['Add'], AcpiAddItem.fromJson),
      acpiDeleteItems: _parseList(acpi['Delete'], AcpiDeleteItem.fromJson),
      acpiPatchItems: _parseList(acpi['Patch'], AcpiPatchItem.fromJson),
      acpiQuirks: acpi['Quirks'] is Map
          ? AcpiQuirks.fromJson(_asMap(acpi['Quirks']))
          : configModel.acpi.acpiQuirks,
    );
  }

  List<T> _parseList<T>(
    Object? raw,
    T Function(Map<String, dynamic>) fromJson,
  ) {
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map((item) => fromJson(_asMap(item)))
        .toList();
  }

  Map<String, dynamic> _asMap(Object? raw) {
    if (raw is! Map) return {};
    return raw.map((key, value) => MapEntry(key.toString(), value));
  }

  void _clearConfigModel() {
    if (!_hasConfigModel || _importing) return;

    setState(() {
      _configModel = null;
      _acpiSourceDirectory = null;
      _highlighted = false;
      _configRevision++;
    });
  }

  void _setHighlighted(bool value) {
    if (_highlighted == value || _importing) return;

    setState(() {
      _highlighted = value;
    });
  }

  void _setImporting(bool value) {
    if (!mounted || _importing == value) return;

    setState(() {
      _importing = value;
    });
  }
}
