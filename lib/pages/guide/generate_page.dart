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

  /// 输出目录输入框：可直接编辑，失焦或回车时写回配置。
  late final TextEditingController _outputDirectoryController;
  late final FocusNode _outputFocus;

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
    _outputDirectoryController = TextEditingController(
      text: _configService.outputDirectory,
    );
    _outputFocus = FocusNode()
      ..addListener(() {
        if (!_outputFocus.hasFocus) {
          _commitOutputDirectory(_outputDirectoryController.text);
        }
      });
    if (Device.isWindows) {
      _elevated = false;
      _checkElevated();
      _loadPartitions();
    }
  }

  @override
  void dispose() {
    _tabs.dispose();
    _outputFocus.dispose();
    _outputDirectoryController.dispose();
    super.dispose();
  }

  /// 把输入框里的目录写回配置；空字符串表示未设置。
  void _commitOutputDirectory(String value) {
    final path = value.trim();
    if (_outputDirectoryController.text != path) {
      _outputDirectoryController.text = path;
    }
    if (path == _configService.outputDirectory) return;
    ConfigModelEditor(_configService).setOutputDirectory(path);
    if (mounted) setState(() {});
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
    final current = _configService.outputDirectory.trim();
    final selected = await FilePicker.platform.getDirectoryPath(
      dialogTitle: '选择 EFI 输出目录',
      initialDirectory:
          current.isEmpty || !Directory(current).existsSync() ? null : current,
    );
    if (selected == null || selected.isEmpty || !mounted) return;
    ConfigModelEditor(_configService).setOutputDirectory(selected);
    _outputDirectoryController.text = selected;
    setState(() {});
  }

  /// 打开输出目录；路径不存在时给出提示，避免资源管理器弹到错误位置。
  void _revealOutputDirectory() {
    final path = _configService.outputDirectory.trim();
    if (path.isEmpty) return;
    if (!Directory(path).existsSync()) {
      showToast('目录不存在：$path');
      return;
    }
    FileUtils.revealInFileExplorer(path);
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
    if (!_session.usbCustomized) {
      showToast('尚未定制 USB：请先在「定制XHCI」中生成并勾选 UTBMap.kext');
      return;
    }
    // 输入框里刚输入但还没失焦的目录也要生效。
    _commitOutputDirectory(_outputDirectoryController.text);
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
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);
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
    final usbReady = _session.usbCustomized;
    final platformLabel = _configService.platformInfoFor(model);
    final driverCount = model.uefi.uefiDriversItems.length;
    final summaryTiles = <Widget>[
      _summaryTile(
        context,
        icon: Icons.developer_board_rounded,
        label: '平台',
        value: platformLabel.isEmpty ? '未选择' : platformLabel,
        hint: '平台代码：${model.platformCode}',
        tone: AppTone.accent,
      ),
      _summaryTile(
        context,
        icon: Icons.laptop_mac_rounded,
        label: 'macOS 版本',
        value: model.macOSVersion.isEmpty ? '未选择' : model.macOSVersion,
        tone: model.macOSVersion.isEmpty ? AppTone.warning : AppTone.neutral,
      ),
      _summaryTile(
        context,
        icon: Icons.settings_suggest_rounded,
        label: 'OpenCore',
        value: _configService.ocVersion.isEmpty
            ? '未检测'
            : _configService.ocVersion,
      ),
      _summaryTile(
        context,
        icon: Icons.memory_rounded,
        label: 'SMBIOS 机型',
        value: productName.isEmpty ? '未设置' : productName,
        hint: productName.isEmpty ? '在设置向导中生成机型' : productName,
      ),
      _summaryTile(
        context,
        icon: Icons.key_rounded,
        label: '五码状态',
        value: productName.isEmpty
            ? '未设置机型'
            : (hasCodes ? '已生成' : '未生成'),
        tone: hasCodes ? AppTone.success : AppTone.warning,
      ),
      _summaryTile(
        context,
        icon: Icons.code_rounded,
        label: 'SSDT 定制',
        value: ssdtCount == 0 ? '未加入自定义文件' : '$ssdtCount 个文件已加入',
        tone: ssdtCount == 0 ? AppTone.neutral : AppTone.success,
      ),
      _summaryTile(
        context,
        icon: Icons.usb_rounded,
        label: 'USB 定制',
        value: usbReady ? '已应用 UTBMap' : '未定制',
        tone: usbReady ? AppTone.success : AppTone.warning,
      ),
      _summaryTile(
        context,
        icon: Icons.photo_size_select_actual_rounded,
        label: 'EDID 注入',
        value: edidCount == 0 ? '未注入' : '$edidCount 个接口已注入',
        tone: edidCount == 0 ? AppTone.neutral : AppTone.success,
      ),
      _summaryTile(
        context,
        icon: Icons.extension_rounded,
        label: '内置 KEXT',
        value: '$kextCount 个启用',
      ),
      _summaryTile(
        context,
        icon: Icons.settings_input_component_rounded,
        label: 'UEFI 驱动',
        value: '$driverCount 个加载',
      ),
      _summaryTile(
        context,
        icon: Icons.palette_rounded,
        label: '主题',
        value: themeLabel,
      ),
      _summaryTile(
        context,
        icon: Icons.tune_rounded,
        label: '高级配置',
        value: advancedCount == 0 ? '未做手工修改' : '$advancedCount 处覆盖',
        tone: advancedCount == 0 ? AppTone.neutral : AppTone.accent,
      ),
    ];

    return AppPageShell(
      title: '生成引导',
      icon: Icons.install_desktop_rounded,
      trailing: AppPill(
        platformLabel,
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
        primaryEnabled: usbReady,
        extraSummary: [
          AppPill(
            _target == _TargetKind.directory ? '输出到目录' : '写入 ESP',
            tone: AppTone.neutral,
            icon: _target == _TargetKind.directory
                ? Icons.folder_outlined
                : Icons.storage_rounded,
          ),
          if (!usbReady)
            TextButton.icon(
              onPressed: () => context.go('/guide/usb'),
              icon: const Icon(Icons.usb_rounded, size: 15),
              label: const Text('前往定制'),
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.sm,
                ),
                minimumSize: const Size(0, 28),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                visualDensity: VisualDensity.compact,
              ),
            ),
        ],
        hint: usbReady
            ? '生成时会应用平台配置、SSDT、UTBMap、EDID 与主题'
            : '尚未定制 USB：需先生成并勾选 UTBMap.kext',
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
                  if (!usbReady) ...[
                    AppInfoBanner(
                      title: '尚未定制 USB',
                      message: '当前没有可用的 UTBMap.kext，生成 EFI 前请先完成 USB 端口定制。',
                      tone: AppTone.warning,
                      icon: Icons.usb_rounded,
                      action: OutlinedButton.icon(
                        onPressed: () => context.go('/guide/usb'),
                        icon: const Icon(Icons.arrow_forward_rounded, size: 16),
                        label: const Text('前往定制'),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.md),
                  ],
                  AppSectionLabel('本次选择'),
                  _buildSummaryCard(context, tiles: summaryTiles),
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
                        Padding(
                          padding: const EdgeInsets.fromLTRB(
                            AppLayout.rowHorizontalPadding,
                            0,
                            AppLayout.rowHorizontalPadding,
                            AppSpacing.sm + 2,
                          ),
                          child: Row(
                            children: [
                              Icon(
                                Icons.folder_outlined,
                                size: 17,
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                              const SizedBox(width: AppSpacing.sm),
                              Expanded(
                                child: TextField(
                                  controller: _outputDirectoryController,
                                  focusNode: _outputFocus,
                                  style: monoStyle(context),
                                  decoration: InputDecoration(
                                    hintText: '输入输出目录，或点击右侧按钮选择',
                                    isDense: true,
                                    contentPadding:
                                        const EdgeInsets.symmetric(
                                      horizontal: AppSpacing.sm + 2,
                                      vertical: 9,
                                    ),
                                    border: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(
                                        AppRadius.sm,
                                      ),
                                    ),
                                    enabledBorder: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(
                                        AppRadius.sm,
                                      ),
                                      borderSide: BorderSide(
                                        color: palette.hairline,
                                      ),
                                    ),
                                    focusedBorder: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(
                                        AppRadius.sm,
                                      ),
                                      borderSide: BorderSide(
                                        color: palette.accent,
                                      ),
                                    ),
                                  ),
                                  onSubmitted: _commitOutputDirectory,
                                  onTapOutside: (_) => _commitOutputDirectory(
                                    _outputDirectoryController.text,
                                  ),
                                ),
                              ),
                              const SizedBox(width: AppSpacing.sm),
                              OutlinedButton.icon(
                                onPressed: _pickOutputDirectory,
                                icon: const Icon(
                                  Icons.folder_open_rounded,
                                  size: 16,
                                ),
                                label: const Text('选择目录'),
                                style: OutlinedButton.styleFrom(
                                  minimumSize: const Size(0, 36),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: AppSpacing.sm + 2,
                                  ),
                                  tapTargetSize:
                                      MaterialTapTargetSize.shrinkWrap,
                                ),
                              ),
                              if (_configService.outputDirectory
                                  .trim()
                                  .isNotEmpty) ...[
                                const SizedBox(width: 2),
                                IconButton(
                                  tooltip: '打开目录',
                                  visualDensity: VisualDensity.compact,
                                  onPressed: _revealOutputDirectory,
                                  icon: const Icon(
                                    Icons.open_in_new_rounded,
                                    size: 16,
                                  ),
                                ),
                              ],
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

  /// 生成摘要：头部说明 + 自适应列数的信息网格。
  ///
  /// 之前是 11 行左右对齐的纯文本，宽屏下每行只用到两侧，留白过多；
  /// 改成带图标的小卡片网格，一屏能看到全部关键状态。
  Widget _buildSummaryCard(
    BuildContext context, {
    required List<Widget> tiles,
  }) {
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);

    return AppCard(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.md,
              AppSpacing.md,
              AppSpacing.md,
              AppSpacing.sm + 2,
            ),
            child: Row(
              children: [
                const AppIconBadge(
                  icon: Icons.fact_check_rounded,
                  size: 34,
                ),
                const SizedBox(width: AppSpacing.sm + 2),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '生成摘要',
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 1),
                      Text(
                        '以下内容会写入 EFI/OC/config.plist',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Divider(
            height: 1,
            thickness: 1,
            color: palette.hairline.withValues(
              alpha: palette.isDark ? 0.5 : 0.62,
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final width = constraints.maxWidth;
                final columns = width >= 1000
                    ? 4
                    : width >= 720
                        ? 3
                        : width >= 470
                            ? 2
                            : 1;
                const gap = AppSpacing.sm;
                final tileWidth =
                    (width - gap * (columns - 1)) / columns;
                return Wrap(
                  spacing: gap,
                  runSpacing: gap,
                  children: [
                    for (final tile in tiles)
                      SizedBox(width: tileWidth, child: tile),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  /// 摘要网格里的单项：图标 + 标签 + 值。
  Widget _summaryTile(
    BuildContext context, {
    required IconData icon,
    required String label,
    required String value,
    String? hint,
    AppTone tone = AppTone.neutral,
  }) {
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);
    final color = appToneColor(context, tone);

    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.sm + 2,
        vertical: AppSpacing.sm + 1,
      ),
      decoration: BoxDecoration(
        color: palette.surfaceMuted.withValues(alpha: 0.4),
        borderRadius: BorderRadius.circular(AppRadius.sm),
        border: Border.all(color: palette.hairline),
      ),
      child: Row(
        children: [
          Container(
            width: 30,
            height: 30,
            decoration: BoxDecoration(
              color: palette.soft(color),
              borderRadius: BorderRadius.circular(AppRadius.sm),
            ),
            child: Icon(icon, size: 16, color: color),
          ),
          const SizedBox(width: AppSpacing.sm + 2),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 1),
                Tooltip(
                  message: hint ?? value,
                  child: Text(
                    value,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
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
