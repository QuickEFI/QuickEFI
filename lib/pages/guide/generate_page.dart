import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:oktoast/oktoast.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';
import 'package:quickefi/application/guide/guide_session.dart';
import 'package:quickefi/pages/hardware/widgets/efi_build_progress_dialog.dart';
import 'package:quickefi/pages/shared/widgets/app_ui.dart';
import 'package:quickefi/utils/app_design.dart';
import 'package:quickefi/utils/config/accessors/device_properties_accessor.dart';
import 'package:quickefi/utils/config/build/efi_build_pipeline.dart';
import 'package:quickefi/utils/config/services/config_model_editor.dart';
import 'package:quickefi/utils/config/services/config_service.dart';
import 'package:quickefi/utils/config/services/config_session.dart';
import 'package:quickefi/utils/config/support/macos_version.dart';
import 'package:quickefi/utils/device_util.dart';
import 'package:quickefi/utils/file_util.dart';
import 'package:quickefi/utils/storage/partition_service.dart';

enum _TargetKind { directory, esp }

/// 生成引导：汇总 A~F 的选择，输出到目录或直接写入 ESP。
class GeneratePage extends StatefulWidget {
  const GeneratePage({super.key});

  @override
  State<GeneratePage> createState() => _GeneratePageState();
}

class _GeneratePageState extends State<GeneratePage> {
  late final ConfigService _configService = ConfigService();
  late final GuideSession _session = context.read<GuideSession>();

  _TargetKind _target = _TargetKind.directory;
  EspOverwriteMode _mode = EspOverwriteMode.backup;
  List<DiskPartition> _partitions = const [];
  DiskPartition? _partition;
  String? _mountedPath;
  bool _loadingPartitions = false;
  bool _busy = false;
  bool _elevated = true;
  bool _unmountAfter = false;

  @override
  void initState() {
    super.initState();
    // 生成引导使用向导维护的 manual 配置，高级覆盖同样写在这个会话里。
    _configService.setConfigModelMode(ConfigModelMode.manual);
    if (Device.isWindows) {
      _elevated = false;
      _checkElevated();
      _loadPartitions();
    }
  }

  Future<void> _checkElevated() async {
    final elevated = await PartitionService.isElevated();
    if (mounted) setState(() => _elevated = elevated);
  }

  Future<void> _loadPartitions() async {
    if (_loadingPartitions) return;
    setState(() => _loadingPartitions = true);
    try {
      final partitions = await PartitionService.list();
      if (!mounted) return;
      setState(() {
        _partitions = partitions;
        _partition =
            partitions.where((item) => item.id == _partition?.id).firstOrNull;
        _partition ??= partitions.firstOrNull;
      });
    } finally {
      if (mounted) setState(() => _loadingPartitions = false);
    }
  }

  Future<void> _pickOutputDirectory() async {
    final selected = await FilePicker.platform.getDirectoryPath(
      dialogTitle: '选择 EFI 输出目录',
    );
    if (selected == null || selected.isEmpty || !mounted) return;
    ConfigModelEditor(_configService).setOutputDirectory(selected);
    setState(() {});
  }

  Future<void> _mountSelected() async {
    final partition = _partition;
    if (partition == null) return;
    final path = await PartitionService.mount(partition);
    if (!mounted) return;
    if (path.isEmpty) {
      showToast('挂载失败，请确认以管理员身份运行');
      return;
    }
    setState(() => _mountedPath = path);
    showToast('已挂载到 $path');
  }

  Future<void> _generate() async {
    if (_busy) return;
    if (_target == _TargetKind.directory &&
        _configService.outputDirectory.trim().isEmpty) {
      await _pickOutputDirectory();
      if (_configService.outputDirectory.trim().isEmpty) return;
    }
    if (_target == _TargetKind.esp && _partition == null) {
      showToast('请先选择 ESP/EFI 分区');
      return;
    }
    if (!mounted) return;

    setState(() => _busy = true);
    final progress = EfiBuildProgressDialog.show(context);
    progress.addLine('正在准备配置数据…');

    try {
      _session.applyToModel();
      await _session.ensureStaging();

      String buildOutput;
      if (_target == _TargetKind.directory) {
        buildOutput = _configService.outputDirectory;
      } else {
        final support = await getApplicationSupportDirectory();
        buildOutput = p.join(support.path, 'guide_staging', 'EFI');
        await Directory(buildOutput).create(recursive: true);
      }

      _configService.outputDirectory = buildOutput;
      progress.addLine('正在生成 EFI（平台：${_configService.plantformInfo}）');
      final result = await EfiBuildPipeline(_configService).buildResult(
        configModel: _configService.configModel,
        mode: ConfigModelMode.manual,
        options: _session.buildOptions(),
      );

      if (!result.success) {
        progress.complete(
          success: false,
          outputPath: result.efiRootPath,
          message: '生成失败，请确认输出目录可写，且 EFI 目录未被占用。',
        );
        return;
      }

      if (_target == _TargetKind.directory) {
        progress.complete(
          success: true,
          outputPath: result.efiRootPath,
          message: 'EFI 已生成到目录。',
        );
        return;
      }

      progress.addLine('正在写入 ESP：${_partition!.displayName}');
      var mountPath = _mountedPath ?? '';
      final mountedByUs = mountPath.isEmpty;
      if (mountedByUs) {
        mountPath = await PartitionService.mount(_partition!);
      }
      if (mountPath.isEmpty) {
        progress.complete(
          success: false,
          outputPath: result.efiRootPath,
          message: 'ESP 挂载失败，请以管理员身份运行后重试。',
        );
        return;
      }
      if (mounted) setState(() => _mountedPath = mountPath);

      final deploy = await PartitionService.deployEfi(
        sourceEfiRoot: result.efiRootPath,
        espMountPath: mountPath,
        mode: _mode,
      );

      if (deploy.success && _unmountAfter && mountedByUs) {
        progress.addLine('正在卸载分区…');
        await PartitionService.unmount(_partition!);
        if (mounted) setState(() => _mountedPath = null);
      }

      progress.complete(
        success: deploy.success,
        outputPath: deploy.success ? deploy.targetPath : result.efiRootPath,
        message: deploy.success
            ? '已写入 ${deploy.targetPath}'
                '${deploy.backupPath == null ? '' : '，原 EFI 备份在 ${deploy.backupPath}'}'
            : deploy.message,
      );
    } catch (error, stackTrace) {
      debugPrint('guide generate failed: $error');
      debugPrintStack(stackTrace: stackTrace);
      progress.addLine('生成失败：$error');
      progress.complete(
        success: false,
        outputPath: '',
        message: '生成引导发生错误：$error',
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    // SSDT / USB / 主题变化后刷新汇总卡。
    context.watch<GuideSession>();
    final model = _configService.configModel;
    final edidCount = DevicePropertiesAccessor.getEdidOverrides(model)
        .values
        .where((value) => value.trim().isNotEmpty)
        .length;
    final ssdtCount = _session.ownedFiles.length;
    final advancedCount = _configService.advancedOverrides.length;

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: ListView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.pageGutter,
          0,
          AppSpacing.pageGutter,
          AppSpacing.xxl,
        ),
        children: [
          AppPageHeader(
            padding: const EdgeInsets.fromLTRB(0, AppSpacing.xl, 0, 0),
            title: '生成引导',
            subtitle: '汇总前面各步骤的选择，生成 EFI 并写入目录或 ESP 分区。',
            leading: const AppIconBadge(icon: Icons.install_desktop_rounded),
            trailing: AppPill(
              _configService.plantformInfo,
              tone: AppTone.neutral,
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 960),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  AppSectionLabel('本次选择'),
                  _summaryCard(context, {
                    '平台': _configService.plantformInfo,
                    'macOS':
                        model.macOSVersion.isEmpty ? '未选择' : model.macOSVersion,
                    'OpenCore': _configService.ocVersion,
                    'SSDT': ssdtCount == 0 ? '未加入自定义文件' : '$ssdtCount 个文件已加入',
                    'USB': (_configService.utbMapPath ?? '').trim().isEmpty
                        ? '未定制'
                        : '已应用 UTBMap',
                    'EDID': edidCount == 0 ? '未注入' : '$edidCount 个接口已注入',
                    '高级配置': advancedCount == 0
                        ? '未做手工修改'
                        : '$advancedCount 处覆盖将写入',
                  }),
                  AppSectionLabel('输出目标'),
                  _card(
                    context,
                    children: [
                      _radioTile<_TargetKind>(
                        value: _TargetKind.directory,
                        groupValue: _target,
                        onChanged: (value) => setState(() => _target = value),
                        title: '输出到目录',
                        subtitle: '生成完整 EFI 文件夹，稍后自行复制到 ESP',
                      ),
                      if (_target == _TargetKind.directory)
                        ListTile(
                          dense: true,
                          leading: const Icon(
                            Icons.folder_outlined,
                            size: 18,
                          ),
                          title: Text(
                            _configService.outputDirectory.isEmpty
                                ? '尚未选择输出目录'
                                : _configService.outputDirectory,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: monoStyle(context, fontSize: 11.5),
                          ),
                          trailing: Wrap(
                            spacing: AppSpacing.xs,
                            children: [
                              TextButton(
                                onPressed: _pickOutputDirectory,
                                child: const Text('选择目录'),
                              ),
                              if (_configService.outputDirectory.isNotEmpty)
                                IconButton(
                                  tooltip: '打开目录',
                                  onPressed: () =>
                                      FileUtils.revealInFileExplorer(
                                    _configService.outputDirectory,
                                  ),
                                  icon: const Icon(
                                    Icons.open_in_new_rounded,
                                    size: 17,
                                  ),
                                ),
                            ],
                          ),
                        ),
                      _radioTile<_TargetKind>(
                        value: _TargetKind.esp,
                        groupValue: _target,
                        onChanged: (value) => setState(() => _target = value),
                        title: '直接写入 ESP / EFI 分区',
                        subtitle: PartitionService.isSupported
                            ? '只覆盖 EFI/BOOT 与 EFI/OC，保留其它厂商目录'
                            : '当前系统不支持分区操作',
                        enabled: PartitionService.isSupported,
                      ),
                      if (_target == _TargetKind.esp) ...[
                        const Divider(height: 1),
                        Padding(
                          padding: const EdgeInsets.all(AppSpacing.md),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: DropdownButtonFormField<String>(
                                      initialValue: _partition?.id,
                                      isDense: true,
                                      decoration: const InputDecoration(
                                        labelText: 'ESP / EFI 分区',
                                        border: OutlineInputBorder(),
                                        isDense: true,
                                      ),
                                      items: [
                                        for (final partition in _partitions)
                                          DropdownMenuItem(
                                            value: partition.id,
                                            child: Text(
                                              partition.displayName,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ),
                                      ],
                                      onChanged: (value) {
                                        setState(() {
                                          _partition = _partitions
                                              .where((item) => item.id == value)
                                              .firstOrNull;
                                          _mountedPath = null;
                                        });
                                      },
                                    ),
                                  ),
                                  const SizedBox(width: AppSpacing.sm),
                                  IconButton(
                                    tooltip: '刷新分区',
                                    onPressed: _loadingPartitions
                                        ? null
                                        : _loadPartitions,
                                    icon: _loadingPartitions
                                        ? const SizedBox(
                                            width: 14,
                                            height: 14,
                                            child: CircularProgressIndicator(
                                              strokeWidth: 2,
                                            ),
                                          )
                                        : const Icon(Icons.refresh_rounded),
                                  ),
                                  TextButton(
                                    onPressed: _partition == null
                                        ? null
                                        : _mountSelected,
                                    child: Text(
                                      _mountedPath == null ? '挂载' : '已挂载',
                                    ),
                                  ),
                                ],
                              ),
                              if (_partitions.isEmpty) ...[
                                const SizedBox(height: AppSpacing.sm),
                                const AppInfoBanner(
                                  title: '没有找到 ESP 分区',
                                  message: '确认磁盘为 GPT 且存在 EFI 系统分区；'
                                      '也可以先输出到目录，再用分区挂载页处理。',
                                  tone: AppTone.warning,
                                  icon: Icons.info_outline_rounded,
                                ),
                              ],
                              if (!_elevated && Device.isWindows) ...[
                                const SizedBox(height: AppSpacing.sm),
                                const AppInfoBanner(
                                  title: '需要管理员权限',
                                  message: '挂载与写入 ESP 需要管理员权限，请以管理员身份重新启动本程序。',
                                  tone: AppTone.warning,
                                  icon: Icons.shield_outlined,
                                ),
                              ],
                              const SizedBox(height: AppSpacing.sm),
                              Text(
                                '已有 EFI 时',
                                style: Theme.of(context)
                                    .textTheme
                                    .labelMedium
                                    ?.copyWith(
                                      color: Theme.of(context)
                                          .colorScheme
                                          .onSurfaceVariant,
                                    ),
                              ),
                              _radioTile<EspOverwriteMode>(
                                value: EspOverwriteMode.backup,
                                groupValue: _mode,
                                onChanged: (value) =>
                                    setState(() => _mode = value),
                                title: '备份后覆盖（推荐）',
                                subtitle: '在同分区生成 EFI-backup-时间戳 副本',
                              ),
                              _radioTile<EspOverwriteMode>(
                                value: EspOverwriteMode.merge,
                                groupValue: _mode,
                                onChanged: (value) =>
                                    setState(() => _mode = value),
                                title: '直接合并覆盖',
                                subtitle: '不保留备份，占用空间更小',
                              ),
                              CheckboxListTile(
                                value: _unmountAfter,
                                onChanged: (value) => setState(
                                  () => _unmountAfter = value ?? false,
                                ),
                                title: const Text('写入完成后卸载分区'),
                                dense: true,
                                controlAffinity:
                                    ListTileControlAffinity.leading,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          '生成时会应用：平台配置、SSDT 计划、UTBMap、EDID 与主题选择。',
                          style:
                              Theme.of(context).textTheme.labelSmall?.copyWith(
                                    color: Theme.of(context)
                                        .colorScheme
                                        .onSurfaceVariant,
                                  ),
                        ),
                      ),
                      FilledButton.icon(
                        onPressed: _busy ? null : _generate,
                        icon: _busy
                            ? const SizedBox(
                                width: 14,
                                height: 14,
                                child:
                                    CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Icon(Icons.bolt_rounded, size: 18),
                        label: Text(
                          _busy
                              ? '正在生成…'
                              : _target == _TargetKind.directory
                                  ? '生成到目录'
                                  : '生成并写入 ESP',
                        ),
                        style: const ButtonStyle(
                          minimumSize: WidgetStatePropertyAll(Size(160, 40)),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _summaryCard(BuildContext context, Map<String, String> rows) {
    final theme = Theme.of(context);
    return _card(
      context,
      children: [
        for (final entry in rows.entries)
          ListTile(
            dense: true,
            title: Text(
              entry.key,
              style: theme.textTheme.labelMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            trailing: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Text(
                entry.value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall,
              ),
            ),
          ),
      ],
    );
  }

  Widget _radioTile<T>({
    required T value,
    required T groupValue,
    required ValueChanged<T> onChanged,
    required String title,
    String? subtitle,
    bool enabled = true,
  }) {
    return RadioGroup<T>(
      groupValue: groupValue,
      onChanged: (selected) {
        if (selected != null) onChanged(selected);
      },
      child: RadioListTile<T>(
        value: value,
        title: Text(title),
        subtitle: subtitle == null ? null : Text(subtitle),
        dense: true,
        enabled: enabled,
      ),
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
