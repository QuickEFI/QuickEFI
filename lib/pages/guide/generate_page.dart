import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:oktoast/oktoast.dart';
import 'package:path/path.dart' as p;
import 'package:quickefi/utils/app_paths.dart';
import 'package:provider/provider.dart';
import 'package:quickefi/application/guide/guide_session.dart';
import 'package:quickefi/pages/guide/widgets/guide_step_footer.dart';
import 'package:quickefi/pages/history/history_page.dart';
import 'package:quickefi/pages/shared/widgets/app_tabs.dart';
import 'package:quickefi/pages/hardware/widgets/efi_build_progress_dialog.dart';
import 'package:quickefi/pages/shared/widgets/app_card.dart';
import 'package:quickefi/pages/shared/widgets/app_frame.dart';
import 'package:quickefi/pages/shared/widgets/app_ui.dart';
import 'package:quickefi/pages/shared/widgets/setting_controls.dart';
import 'package:quickefi/utils/app_design.dart';
import 'package:quickefi/utils/config/accessors/device_properties_accessor.dart';
import 'package:quickefi/utils/config/build/efi_build_pipeline.dart';
import 'package:quickefi/utils/config/services/config_model_editor.dart';
import 'package:quickefi/utils/config/services/config_service.dart';
import 'package:quickefi/utils/config/services/config_session.dart';
import 'package:quickefi/utils/config/support/macos_version.dart';
import 'package:quickefi/utils/device_util.dart';
import 'package:quickefi/utils/file_util.dart';
import 'package:quickefi/utils/platform/elevation_service.dart';
import 'package:quickefi/utils/theme/oc_theme_service.dart';
import 'package:quickefi/utils/storage/partition_service.dart';

enum _TargetKind { directory, esp }

/// 生成引导：汇总 A~F 的选择，输出到目录或直接写入 ESP。
class GeneratePage extends StatefulWidget {
  const GeneratePage({super.key});

  @override
  State<GeneratePage> createState() => _GeneratePageState();
}

class _GeneratePageState extends State<GeneratePage>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 2, vsync: this);
  int _tabIndex = 0;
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
    _tabs.addListener(() {
      if (mounted && _tabIndex != _tabs.index) {
        setState(() => _tabIndex = _tabs.index);
      }
    });
    // 生成引导使用向导维护的 manual 配置，高级覆盖同样写在这个会话里。
    _configService.setConfigModelMode(ConfigModelMode.manual);
    if (Device.isWindows) {
      _elevated = false;
      _checkElevated();
      _loadPartitions();
    }
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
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
    _configService.setConfigModelMode(ConfigModelMode.manual);
    if (_target == _TargetKind.directory &&
        _configService.outputDirectory.trim().isEmpty) {
      await _pickOutputDirectory();
      if (_configService.outputDirectory.trim().isEmpty) return;
    }
    if (_target == _TargetKind.esp && _partition == null) {
      showToast('请先选择 ESP/EFI 分区');
      return;
    }
    if (_target == _TargetKind.esp &&
        !await ElevationService.ensureElevated()) {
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
        final support = await AppPaths.sub('guide_staging');
        buildOutput = p.join(support, 'EFI');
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
    final model = _configService.configModelFor(ConfigModelMode.manual);
    final edidCount = DevicePropertiesAccessor.getEdidOverrides(model)
        .values
        .where((value) => value.trim().isNotEmpty)
        .length;
    final ssdtCount = _session.ownedFiles.length;
    final advancedCount = _configService
        .advancedOverridesFor(ConfigModelMode.manual)
        .length;
    final generic = model.platformInfo.generic;
    final productName = generic?.systemProductName.trim() ?? '';
    final hasCodes = (generic?.systemSerialNumber.trim().isNotEmpty ?? false) &&
        (generic?.mlb.trim().isNotEmpty ?? false) &&
        (generic?.systemUUID.trim().isNotEmpty ?? false);
    final kextCount = model.kernel.kernelKexts
        .where((kext) => kext.enabled)
        .length;
    final themeLabel = _session.themeId == OcThemeService.builtInId
        ? '内置 GoldenGate'
        : (_session.themeVariant.trim().isEmpty
            ? '内置 GoldenGate'
            : _session.themeVariant);

    return AppPageShell(
      title: '生成引导',
      icon: Icons.install_desktop_rounded,
      trailing: AppPill(
        _configService.platformInfoFor(model),
        tone: AppTone.neutral,
      ),
      tabs: AppTabs(
        variant: AppTabVariant.underline,
        controller: _tabs,
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.pageGutter),
        tabs: const [
          Tab(text: '生成'),
          Tab(text: '历史记录'),
        ],
      ),
      bottomBar: _tabIndex == 0
          ? GuideStepFooter(
        onBack: () => context.go('/guide/advanced'),
        backLabel: '上一步',
        onPrimary: _busy ? null : _generate,
        primaryLabel: _target == _TargetKind.directory ? '确认生成' : '确认写入 ESP',
        primaryBusy: _busy,
        extraSummary: [
          AppPill(
            _target == _TargetKind.directory ? '输出到目录' : '写入 ESP',
            tone: AppTone.neutral,
            icon: _target == _TargetKind.directory
                ? Icons.folder_outlined
                : Icons.storage_rounded,
          ),
        ],
        hint: '生成时会应用平台配置、SSDT、UTBMap、EDID 与主题',
      )
          : null,
      body: TabBarView(
        controller: _tabs,
        children: [
          ListView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.pageGutter,
          0,
          AppSpacing.pageGutter,
          AppSpacing.xxl,
        ),
        children: [
          const SizedBox(height: AppSpacing.md),
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: AppLayout.pageMaxWidth),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  AppSectionLabel('本次选择'),
                  _summaryCard(context, {
                    '平台': _configService.platformInfoFor(model),
                    'macOS':
                        model.macOSVersion.isEmpty ? '未选择' : model.macOSVersion,
                    'OpenCore': _configService.ocVersion,
                    'SSDT': ssdtCount == 0 ? '未加入自定义文件' : '$ssdtCount 个文件已加入',
                    'USB': (_configService.utbMapPath ?? '').trim().isEmpty
                        ? '未定制'
                        : '已应用 UTBMap',
                    'EDID': edidCount == 0 ? '未注入' : '$edidCount 个接口已注入',
                    '机型': productName.isEmpty ? '未设置' : productName,
                    'SMBIOS': productName.isEmpty
                        ? '未设置机型'
                        : '$productName · ${hasCodes ? '五码已生成' : '五码未生成'}',
                    'KEXT': '$kextCount 个启用',
                    '主题': themeLabel,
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
                            style: monoStyle(context),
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
                              AppCheckRow(
                                title: '写入完成后卸载分区',
                                value: _unmountAfter,
                                onChanged: (value) => setState(
                                  () => _unmountAfter = value,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: AppSpacing.lg),
                ],
              ),
            ),
          ),
        ],
      ),
          const HistoryPage(embedded: true),
        ],
      ),
    );
  }

  Widget _summaryCard(BuildContext context, Map<String, String> rows) {
    return AppCard(
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          for (final entry in rows.entries)
            AppControlRow(
              title: entry.key,
              control: SizedBox(
                width: 420,
                child: Text(
                  entry.value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.right,
                ),
              ),
            ),
        ],
      ),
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
    return AppRadioRow(
      title: title,
      description: subtitle,
      selected: groupValue == value,
      enabled: enabled,
      onTap: () => onChanged(value),
    );
  }

  Widget _card(BuildContext context, {required List<Widget> children}) {
    return AppCard(
      padding: EdgeInsets.zero,
      child: Column(children: children),
    );
  }
}
