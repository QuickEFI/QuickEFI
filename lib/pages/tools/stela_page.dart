import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:oktoast/oktoast.dart';
import 'package:path/path.dart' as p;
import 'package:url_launcher/url_launcher.dart';

import 'package:quickefi/pages/shared/widgets/app_card.dart';
import 'package:quickefi/pages/shared/widgets/app_frame.dart';
import 'package:quickefi/pages/shared/widgets/app_ui.dart';
import 'package:quickefi/utils/app_design.dart';
import 'package:quickefi/utils/app_paths.dart';
import 'package:quickefi/utils/device_util.dart';
import 'package:quickefi/utils/file_util.dart';
import 'package:quickefi/utils/image/usb_disk_service.dart';
import 'package:quickefi/utils/platform/elevation_service.dart';
import 'package:quickefi/utils/stela/stela_mod_service.dart';

/// StelaMod：在 x86 PC 上创建并维护启动 macOS 的 USB 安装盘。
///
/// 核心写入逻辑由 Stela 官方 `stela` 二进制完成；本页把它的命令行流程
/// （选盘、选安装介质、确认、查看日志、维护）做成桌面 GUI。
class StelaModPage extends StatefulWidget {
  const StelaModPage({super.key});

  @override
  State<StelaModPage> createState() => _StelaModPageState();
}

class _StelaModPageState extends State<StelaModPage> {
  static const _macosOptions = <(String, String)>[
    ('latest', '最新测试版'),
    ('27.2', 'macOS 27.2（26B123）'),
    ('27.0.1', 'macOS 27.0.1（26A434）'),
  ];

  StelaModInstall? _install;
  StelaModRelease? _latest;
  bool _checkingRelease = false;
  String? _releaseError;
  bool _downloading = false;
  double? _downloadProgress;
  int _downloadReceived = 0;
  int _downloadTotal = 0;
  String _downloadStage = '';

  List<UsbDisk> _disks = const [];
  UsbDisk? _disk;
  bool _loadingDisks = false;

  String _installer = 'offline';
  String _macos = 'latest';

  bool _useWifi = false;
  final TextEditingController _wifiSsid = TextEditingController();
  final TextEditingController _wifiPass = TextEditingController();

  bool _elevated = true;

  bool _running = false;
  String _runTitle = '';
  String _runStage = '';
  int? _lastExitCode;
  StelaModRun? _run;
  final List<String> _log = [];
  final ScrollController _logScroll = ScrollController();
  bool _disposed = false;

  @override
  void initState() {
    super.initState();
    _init();
  }

  @override
  void dispose() {
    _disposed = true;
    _logScroll.dispose();
    _wifiSsid.dispose();
    _wifiPass.dispose();
    super.dispose();
  }

  Future<void> _init() async {
    await _checkElevated();
    await _loadInstalled();
    if (StelaModService.isSupported) await _loadDisks();
    await _refreshRelease(silent: true);
  }

  Future<void> _checkElevated() async {
    final elevated = await ElevationService.isElevated();
    if (mounted) setState(() => _elevated = elevated);
  }

  Future<void> _loadInstalled() async {
    final install = await StelaModService.installed();
    if (!mounted) return;
    setState(() => _install = install);
  }

  Future<void> _refreshRelease({bool silent = false}) async {
    if (_checkingRelease || !StelaModService.isSupported) return;
    if (!silent) setState(() => _releaseError = null);
    setState(() => _checkingRelease = true);
    try {
      final release = await StelaModService.fetchLatest();
      if (!mounted) return;
      setState(() {
        _latest = release;
        _releaseError = null;
      });
    } catch (error) {
      if (!mounted) return;
      if (!silent) setState(() => _releaseError = '$error');
    } finally {
      if (mounted) setState(() => _checkingRelease = false);
    }
  }

  Future<void> _downloadEngine() async {
    if (_downloading) return;
    setState(() {
      _downloading = true;
      _releaseError = null;
      _downloadProgress = null;
      _downloadReceived = 0;
      _downloadTotal = 0;
      _downloadStage = '读取发布信息';
    });
    try {
      final release = _latest ?? await StelaModService.fetchLatest();
      if (!mounted) return;
      setState(() {
        _latest = release;
        _downloadStage = '下载 ${release.assetName}';
      });
      await StelaModService.download(
        release,
        onProgress: (fraction, received, total) {
          if (!mounted) return;
          setState(() {
            _downloadProgress = fraction;
            _downloadReceived = received;
            _downloadTotal = total;
          });
        },
        onStage: (stage) {
          if (mounted) setState(() => _downloadStage = stage);
        },
      );
      await _loadInstalled();
      if (mounted) showToast('StelaMod ${release.version} 已就绪');
    } catch (error) {
      if (mounted) {
        setState(() => _releaseError = '下载失败：$error');
        showToast('StelaMod 引擎下载失败');
      }
    } finally {
      if (mounted) {
        setState(() {
          _downloading = false;
          _downloadProgress = null;
          _downloadStage = '';
        });
      }
    }
  }

  Future<void> _loadDisks() async {
    if (_loadingDisks) return;
    setState(() => _loadingDisks = true);
    try {
      final disks = await UsbDiskService.list();
      if (!mounted) return;
      setState(() {
        _disks = disks;
        _disk = disks.where((item) => item.id == _disk?.id).firstOrNull;
        _disk ??= disks.firstOrNull;
      });
    } finally {
      if (mounted) setState(() => _loadingDisks = false);
    }
  }

  Future<bool> _ensureElevated() async {
    final ok = await ElevationService.ensureElevated();
    if (mounted) setState(() => _elevated = ok);
    return ok;
  }

  File? get _executable {
    final install = _install;
    if (install == null) return null;
    final file = File(install.path);
    return file.existsSync() ? file : null;
  }

  Future<bool> _prepareWifi() async {
    if (!_useWifi) return true;
    if (_wifiSsid.text.trim().isEmpty) {
      showToast('请填写 Wi-Fi 名称，或取消勾选使用 Wi-Fi');
      return false;
    }
    if (_wifiPass.text.isEmpty) {
      showToast('请填写 Wi-Fi 密码');
      return false;
    }
    return true;
  }

  Future<String?> _writeWifiPassphrase() async {
    if (!_useWifi) return null;
    final dir = await AppPaths.sub(p.join('stelamod', 'tmp'));
    final file = File(
      p.join(dir, 'wifi-${DateTime.now().millisecondsSinceEpoch}.txt'),
    );
    await file.writeAsString(_wifiPass.text, flush: true);
    return file.path;
  }

  Future<void> _create() async {
    if (_running) return;
    final disk = _disk;
    if (disk == null) {
      showToast('请先插入并选择 U 盘');
      return;
    }
    if (_executable == null) {
      showToast('请先下载 StelaMod 引擎');
      return;
    }
    if (_installer == 'offline' &&
        disk.sizeBytes > 0 &&
        disk.sizeBytes < StelaModService.offlineMinBytes) {
      showToast('离线安装需要 32 GB 以上的 U 盘，请改用在线安装');
      return;
    }
    if (!await _ensureElevated()) return;
    if (!mounted) return;
    if (!await _prepareWifi()) return;

    final confirmed = await _confirmCreate(disk);
    if (confirmed != true || !mounted) return;

    final cache = await StelaModService.cacheDir();
    String? passFile;
    try {
      passFile = await _writeWifiPassphrase();
      final args = StelaModService.createArgs(
        disk: disk,
        installer: _installer,
        macos: _macos,
        downloadDir: cache.path,
        wifiSsid: _useWifi ? _wifiSsid.text : null,
        wifiPassphraseFile: passFile,
      );
      await _runCommand('创建 StelaMod 安装 U 盘', args);
    } finally {
      if (passFile != null) {
        try {
          await File(passFile).delete();
        } catch (_) {}
      }
    }
  }

  Future<bool?> _confirmCreate(UsbDisk disk) {
    final controller = TextEditingController();
    final sizeText = StelaModService.sizeText(disk.sizeBytes);
    final modeLabel =
        _installer == 'offline' ? '离线安装（复制完整 macOS）' : '在线安装（安装时下载 macOS）';
    final macosLabel = _macosOptions
        .firstWhere(
          (item) => item.$1 == _macos,
          orElse: () => ('latest', '最新测试版'),
        )
        .$2;
    return showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        var acknowledged = false;
        return StatefulBuilder(
          builder: (context, setDialogState) {
            final confirmed = acknowledged &&
                StelaModService.confirmsDisk(disk, controller.text);
            return AlertDialog(
              title: const Text('创建 StelaMod 安装 U 盘（会清空整个磁盘）'),
              content: SizedBox(
                width: 500,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('目标：${disk.displayName}'),
                    const SizedBox(height: 4),
                    Text('标识：${StelaModService.wholeDiskId(disk)} · $sizeText'),
                    Text('介质：$modeLabel · $macosLabel'),
                    const SizedBox(height: AppSpacing.sm),
                    const Text(
                      '该 U 盘上的所有分区与数据都会被清除，且不可恢复。'
                      '创建过程需要下载 macOS 安装文件，耗时较长。',
                      style: TextStyle(color: Colors.redAccent),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    CheckboxListTile(
                      value: acknowledged,
                      onChanged: (value) => setDialogState(
                        () => acknowledged = value ?? false,
                      ),
                      title: const Text('我已确认目标 U 盘正确'),
                      controlAffinity: ListTileControlAffinity.leading,
                      dense: true,
                    ),
                    TextField(
                      controller: controller,
                      decoration: InputDecoration(
                        labelText: '键入 U 盘型号或容量以继续（如 $sizeText）',
                        border: const OutlineInputBorder(),
                        isDense: true,
                      ),
                      onChanged: (_) => setDialogState(() {}),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(false),
                  child: const Text('取消'),
                ),
                FilledButton(
                  onPressed: confirmed
                      ? () => Navigator.of(dialogContext).pop(true)
                      : null,
                  child: const Text('开始创建'),
                ),
              ],
            );
          },
        );
      },
    ).whenComplete(controller.dispose);
  }

  Future<bool?> _confirmDanger(String title, String message) {
    return showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(title),
        content: SizedBox(
          width: 460,
          child: Text(message),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('继续'),
          ),
        ],
      ),
    );
  }

  void _appendLog(String line) {
    if (_disposed || !mounted) return;
    final clean = StelaModService.cleanLine(line);
    if (clean.isEmpty) return;
    setState(() {
      if (_log.length >= 500) {
        _log.removeRange(0, _log.length - 499);
      }
      _log.add(clean);
      if (_running) {
        _runStage = clean.length > 160 ? '${clean.substring(0, 160)}…' : clean;
      }
    });
    _scrollLogToEnd();
  }

  void _scrollLogToEnd() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_disposed || !mounted || !_logScroll.hasClients) return;
      _logScroll.jumpTo(_logScroll.position.maxScrollExtent);
    });
  }

  Future<void> _runCommand(String title, List<String> args) async {
    final exe = _executable;
    if (exe == null) {
      showToast('StelaMod 引擎不可用，请重新下载');
      return;
    }
    setState(() {
      _running = true;
      _runTitle = title;
      _runStage = '启动中…';
      _lastExitCode = null;
      _log.clear();
    });
    _scrollLogToEnd();
    try {
      await Directory(_cachePathHint).create(recursive: true);
      final run = await StelaModService.start(
        exe,
        args,
        onLine: _appendLog,
      );
      _run = run;
      final code = await run.exitCode;
      if (!mounted) return;
      setState(() {
        _lastExitCode = code;
        _runStage = code == 0 ? '已完成' : '已停止（退出码 $code）';
      });
      showToast(code == 0 ? '$title 完成' : '$title 未成功，请查看日志');
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _lastExitCode = -1;
        _runStage = '启动失败：$error';
      });
      _appendLog('启动失败：$error');
    } finally {
      if (mounted) {
        setState(() {
          _running = false;
          _run = null;
        });
      }
    }
  }

  Future<void> _stop() async {
    if (!_running) return;
    final confirmed = await _confirmDanger(
      '停止当前任务？',
      '强制停止可能让 U 盘停在写入中途，之后需要重新创建或修复。确定停止吗？',
    );
    if (confirmed != true) return;
    _run?.stop();
    setState(() => _runStage = '正在停止…');
  }

  Future<void> _maintenance({
    required String title,
    required List<String> Function(String stick) args,
    required bool needsDisk,
    String? confirmMessage,
  }) async {
    if (_running) return;
    if (_executable == null) {
      showToast('请先下载 StelaMod 引擎');
      return;
    }
    final disk = _disk;
    if (needsDisk && disk == null) {
      showToast('请先选择 U 盘');
      return;
    }
    if (!await _ensureElevated()) return;
    if (confirmMessage != null) {
      final confirmed = await _confirmDanger(title, confirmMessage);
      if (confirmed != true) return;
    }
    await _runCommand(
      title,
      args(disk == null ? '' : StelaModService.wholeDiskId(disk)),
    );
  }

  Future<void> _saveBootLog() async {
    if (_running) return;
    if (!await _ensureElevated()) return;
    final path = await FilePicker.platform.saveFile(
      dialogTitle: '保存 StelaMod 启动日志',
      fileName: 'stela-log.txt',
      type: FileType.custom,
      allowedExtensions: const ['txt'],
    );
    if (path == null || path.isEmpty) return;
    await _runCommand(
      '保存 StelaMod 启动日志',
      StelaModService.logArgs(null, path),
    );
  }

  Future<void> _openReleasesPage() async {
    await launchUrl(
      Uri.parse(StelaModService.releasesPage),
      mode: LaunchMode.externalApplication,
    );
  }

  Future<void> _openToolsDir() async {
    final dir = await StelaModService.rootDir();
    await FileUtils.revealInFileExplorer(dir.path);
  }

  @override
  @override
  Widget build(BuildContext context) {
    final install = _install;
    final updateAvailable = install != null &&
        _latest != null &&
        _latest!.tag.isNotEmpty &&
        _latest!.version != install.version;
    final supported = StelaModService.isSupported;
    final primary = _primaryColumn(context, install, updateAvailable);
    final side = _sideColumn(context, install, updateAvailable);

    return AppPageShell(
      title: 'StelaMod',
      icon: Icons.rocket_launch_rounded,
      trailing: AppPill(
        install == null ? '未安装引擎' : '引擎 ${install.version}',
        tone: install == null ? AppTone.warning : AppTone.success,
      ),
      body: LayoutBuilder(
        builder: (context, constraints) {
          final wide = constraints.maxWidth >= 1040;
          return SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.pageGutter,
              AppSpacing.sm,
              AppSpacing.pageGutter,
              AppSpacing.xxl,
            ),
            child: Center(
              child: ConstrainedBox(
                constraints:
                    const BoxConstraints(maxWidth: AppLayout.pageMaxWidth),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (!supported) ...[
                      const AppInfoBanner(
                        title: '当前系统不支持',
                        message: 'StelaMod 只在 Windows 与 macOS 上提供 U 盘创建与维护；'
                            'Linux 请直接使用官方的 stela 命令行。',
                        tone: AppTone.warning,
                        icon: Icons.info_outline_rounded,
                      ),
                      const SizedBox(height: AppSpacing.md),
                    ] else if (!_elevated) ...[
                      AppInfoBanner(
                        title: '需要管理员权限',
                        message: Device.isWindows
                            ? '写入 U 盘与读取 EFI 分区需要管理员权限；点击操作后会弹出 UAC，'
                                '本程序将以管理员身份重新启动。'
                            : '写入 U 盘需要 root 权限；点击操作后会请求授权并重新启动本程序。',
                        tone: AppTone.warning,
                        icon: Icons.shield_outlined,
                      ),
                      const SizedBox(height: AppSpacing.md),
                    ],
                    _statusStrip(context, install),
                    const SizedBox(height: AppSpacing.md),
                    if (wide)
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            flex: 3,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: primary,
                            ),
                          ),
                          const SizedBox(width: AppSpacing.md),
                          Expanded(
                            flex: 2,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: side,
                            ),
                          ),
                        ],
                      )
                    else ...[
                      ...primary,
                      const SizedBox(height: AppSpacing.md),
                      ...side,
                    ],
                    if (_running ||
                        _log.isNotEmpty ||
                        _lastExitCode != null) ...[
                      const SizedBox(height: AppSpacing.md),
                      _logCard(context),
                    ],
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _statusStrip(BuildContext context, StelaModInstall? install) {
    final disk = _disk;
    return AppCard(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.sm,
      ),
      child: Wrap(
        spacing: AppSpacing.sm,
        runSpacing: AppSpacing.xs,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          AppPill(
            install == null ? '引擎未安装' : '引擎 ${install.version}',
            tone: install == null ? AppTone.warning : AppTone.success,
            icon: Icons.memory_rounded,
          ),
          AppPill(
            disk == null ? '未选择 U 盘' : disk.displayName,
            tone: disk == null ? AppTone.neutral : AppTone.accent,
            icon: Icons.usb_rounded,
          ),
          AppPill(
            _installer == 'offline' ? '离线安装' : '在线安装',
            tone: AppTone.neutral,
            icon: _installer == 'offline'
                ? Icons.inventory_2_outlined
                : Icons.cloud_outlined,
          ),
          AppPill(
            _elevated ? '管理员权限' : '需要提权',
            tone: _elevated ? AppTone.success : AppTone.warning,
            icon: Icons.admin_panel_settings_outlined,
          ),
          const InfoDot(
            message: 'StelaMod 通过翻译层在 x86 PC 上运行 macOS，目前仅支持 GTX 16 与 '
                'RTX 20–50 系列显卡（GTX 10 / Pascal 不支持）。安装与启动都可能失败，'
                '建议先阅读作者的测试说明。',
          ),
          TextButton.icon(
            onPressed: _openReleasesPage,
            icon: const Icon(Icons.open_in_new_rounded, size: 15),
            label: const Text('发布页'),
          ),
        ],
      ),
    );
  }

  List<Widget> _primaryColumn(
    BuildContext context,
    StelaModInstall? install,
    bool updateAvailable,
  ) {
    final theme = Theme.of(context);
    final disk = _disk;
    final tooSmall = _installer == 'offline' &&
        disk != null &&
        disk.sizeBytes > 0 &&
        disk.sizeBytes < StelaModService.offlineMinBytes;

    return [
      const AppSectionLabel('创建安装 U 盘'),
      AppCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: _disks.isEmpty
                      ? Text(
                          '没有检测到 USB 磁盘，请插入 U 盘后刷新。',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        )
                      : DropdownButtonHideUnderline(
                          child: DropdownButton<String>(
                            value: disk?.id,
                            isExpanded: true,
                            hint: const Text('选择 U 盘（会清空整个磁盘）'),
                            items: [
                              for (final item in _disks)
                                DropdownMenuItem(
                                  value: item.id,
                                  child: Text(
                                    item.displayName,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                            ],
                            onChanged: _running
                                ? null
                                : (value) {
                                    setState(() {
                                      _disk = _disks
                                          .where((item) => item.id == value)
                                          .firstOrNull;
                                    });
                                  },
                          ),
                        ),
                ),
                const SizedBox(width: AppSpacing.sm),
                IconButton(
                  tooltip: '刷新磁盘',
                  onPressed: _loadingDisks ? null : _loadDisks,
                  icon: _loadingDisks
                      ? const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.refresh_rounded, size: 18),
                ),
              ],
            ),
            if (disk != null) ...[
              const SizedBox(height: 4),
              Text(
                'stela 标识：${StelaModService.wholeDiskId(disk)} · '
                '容量 ${StelaModService.sizeText(disk.sizeBytes)}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: monoStyle(context).copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
            const Divider(height: AppSpacing.xl),
            Wrap(
              spacing: AppSpacing.xs,
              runSpacing: AppSpacing.xs,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                ChoiceChip(
                  label: const Text('离线安装'),
                  selected: _installer == 'offline',
                  onSelected: _running
                      ? null
                      : (_) => setState(() => _installer = 'offline'),
                ),
                ChoiceChip(
                  label: const Text('在线安装'),
                  selected: _installer == 'online',
                  onSelected: _running
                      ? null
                      : (_) => setState(() => _installer = 'online'),
                ),
                const SizedBox(width: AppSpacing.xs),
                Text(
                  _installer == 'offline'
                      ? 'U 盘 ≥ 32 GB，安装时无需联网'
                      : 'U 盘 ≥ 8 GB，安装时从 Apple 下载',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const InfoDot(
                  message: '离线安装把完整 macOS 复制到 U 盘；在线安装只写入启动文件，'
                      '安装 macOS 时再从 Apple 服务器下载。',
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            Row(
              children: [
                SizedBox(
                  width: 96,
                  child: Text(
                    'macOS 版本',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
                Expanded(
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<String>(
                      value: _macos,
                      isExpanded: true,
                      items: [
                        for (final option in _macosOptions)
                          DropdownMenuItem(
                            value: option.$1,
                            child: Text(option.$2),
                          ),
                      ],
                      onChanged: _running
                          ? null
                          : (value) =>
                              setState(() => _macos = value ?? 'latest'),
                    ),
                  ),
                ),
              ],
            ),
            CheckboxListTile(
              value: _useWifi,
              onChanged: _running
                  ? null
                  : (value) => setState(() => _useWifi = value ?? false),
              title: const Text('安装时使用 Wi-Fi'),
              subtitle: const Text('不勾选时使用有线网络；密码会以明文写入 U 盘。'),
              controlAffinity: ListTileControlAffinity.leading,
              dense: true,
              contentPadding: EdgeInsets.zero,
            ),
            if (_useWifi) ...[
              const SizedBox(height: AppSpacing.xs),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _wifiSsid,
                      enabled: !_running,
                      decoration: const InputDecoration(
                        labelText: 'Wi-Fi 名称（SSID）',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: TextField(
                      controller: _wifiPass,
                      enabled: !_running,
                      obscureText: true,
                      decoration: const InputDecoration(
                        labelText: 'Wi-Fi 密码',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                    ),
                  ),
                ],
              ),
            ],
            if (tooSmall) ...[
              const SizedBox(height: AppSpacing.sm),
              const AppInfoBanner(
                title: 'U 盘容量不足',
                message: '离线安装需要 32 GB 以上的 U 盘，请改用在线安装或更换 U 盘。',
                tone: AppTone.warning,
                icon: Icons.sd_card_alert_outlined,
              ),
            ],
            const SizedBox(height: AppSpacing.md),
            FilledButton.icon(
              onPressed: _running ||
                      !StelaModService.isSupported ||
                      disk == null ||
                      _downloading
                  ? null
                  : _create,
              icon: _running
                  ? const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.playlist_add_rounded, size: 18),
              label: Text(_running ? '正在写入 U 盘…' : '创建安装 U 盘'),
              style: const ButtonStyle(
                minimumSize: WidgetStatePropertyAll(Size.fromHeight(42)),
              ),
            ),
            if (_running && _runStage.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.xs),
              Text(
                _runTitle.isEmpty ? _runStage : '$_runTitle · $_runStage',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ],
        ),
      ),
    ];
  }

  List<Widget> _sideColumn(
    BuildContext context,
    StelaModInstall? install,
    bool updateAvailable,
  ) {
    return [
      const AppSectionLabel('引擎'),
      _engineCard(context, install, updateAvailable),
      const SizedBox(height: AppSpacing.md),
      const AppSectionLabel('维护'),
      _maintenanceCard(context),
    ];
  }

  Widget _engineCard(
    BuildContext context,
    StelaModInstall? install,
    bool updateAvailable,
  ) {
    final theme = Theme.of(context);
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      install == null
                          ? '尚未下载引擎'
                          : 'StelaMod ${install.version}',
                      style: theme.textTheme.titleSmall,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      _engineSubtitle(install, updateAvailable),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              FilledButton.icon(
                onPressed: _downloading || !StelaModService.isSupported
                    ? null
                    : _downloadEngine,
                icon: _downloading
                    ? const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.download_rounded, size: 17),
                label: Text(
                  _downloading
                      ? '下载中…'
                      : install == null
                          ? '下载引擎'
                          : updateAvailable
                              ? '更新'
                              : '重新下载',
                ),
              ),
            ],
          ),
          if (_latest != null) ...[
            const SizedBox(height: 6),
            Text(
              '最新发布：${_latest!.tag}'
              '${_latest!.title.isEmpty ? '' : ' · ${_latest!.title}'}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
          if (_downloading) ...[
            const SizedBox(height: AppSpacing.sm),
            LinearProgressIndicator(value: _downloadProgress),
            const SizedBox(height: 4),
            Text(
              _downloadTotal > 0
                  ? '$_downloadStage · ${_formatBytes(_downloadReceived)} / ${_formatBytes(_downloadTotal)}'
                  : _downloadStage,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
          if (_releaseError != null) ...[
            const SizedBox(height: AppSpacing.sm),
            AppInfoBanner(
              message: _releaseError!,
              tone: AppTone.danger,
              icon: Icons.error_outline_rounded,
            ),
          ],
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.xs,
            children: [
              TextButton.icon(
                onPressed: _checkingRelease || _downloading
                    ? null
                    : () => _refreshRelease(),
                icon: _checkingRelease
                    ? const SizedBox(
                        width: 12,
                        height: 12,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.sync_rounded, size: 16),
                label: Text(_checkingRelease ? '读取中…' : '检查更新'),
              ),
              TextButton.icon(
                onPressed: _openToolsDir,
                icon: const Icon(Icons.folder_open_rounded, size: 16),
                label: const Text('工具目录'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _maintenanceCard(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            '针对当前选择的 U 盘操作，不会影响已安装的 macOS。',
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: [
              OutlinedButton.icon(
                onPressed: _running
                    ? null
                    : () => _maintenance(
                          title: '检查 StelaMod U 盘状态',
                          needsDisk: true,
                          args: StelaModService.statusArgs,
                        ),
                icon: const Icon(Icons.fact_check_outlined, size: 16),
                label: const Text('检查状态'),
              ),
              OutlinedButton.icon(
                onPressed: _running
                    ? null
                    : () => _maintenance(
                          title: '更新 U 盘上的 Stela',
                          needsDisk: true,
                          args: (stick) => StelaModService.updateArgs(
                            stick,
                            _cachePathHint,
                          ),
                          confirmMessage: '将用当前引擎替换 U 盘上的 Stela，'
                              '并按需重新准备启动文件。已安装的 macOS 不会改动。',
                        ),
                icon: const Icon(Icons.system_update_rounded, size: 16),
                label: const Text('更新'),
              ),
              OutlinedButton.icon(
                onPressed: _running
                    ? null
                    : () => _maintenance(
                          title: '修复 StelaMod U 盘',
                          needsDisk: true,
                          args: (stick) => StelaModService.repairArgs(
                            stick,
                            _cachePathHint,
                          ),
                          confirmMessage: '检查 U 盘并补回缺失或损坏的启动文件；'
                              '会写入这块 U 盘，但不会重新格式化。',
                        ),
                icon: const Icon(Icons.build_outlined, size: 16),
                label: const Text('修复'),
              ),
              OutlinedButton.icon(
                onPressed: _running ? null : _saveBootLog,
                icon: const Icon(Icons.description_outlined, size: 16),
                label: const Text('保存日志'),
              ),
              OutlinedButton.icon(
                onPressed: () => context.go('/tools/images'),
                icon: const Icon(Icons.inventory_2_outlined, size: 16),
                label: const Text('镜像管理'),
              ),
              OutlinedButton.icon(
                style:
                    OutlinedButton.styleFrom(foregroundColor: palette.danger),
                onPressed: _running
                    ? null
                    : () => _maintenance(
                          title: '移除 U 盘上的 Stela',
                          needsDisk: true,
                          args: StelaModService.uninstallArgs,
                          confirmMessage: '移除 Stela 写入 U 盘的所有内容（不会重新格式化）。'
                              '之后需要重新创建才能启动。',
                        ),
                icon: const Icon(Icons.delete_outline_rounded, size: 16),
                label: const Text('移除'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _logCard(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              if (_running)
                const SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              else
                Icon(
                  _lastExitCode == 0
                      ? Icons.check_circle_outline_rounded
                      : Icons.error_outline_rounded,
                  size: 16,
                  color: _lastExitCode == 0 ? palette.success : palette.danger,
                ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  '${_runTitle.isEmpty ? 'StelaMod' : _runTitle}'
                  '${_runStage.isEmpty ? '' : ' · $_runStage'}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelMedium,
                ),
              ),
              if (_running)
                TextButton(
                  onPressed: _stop,
                  child: const Text('停止'),
                ),
            ],
          ),
          if (_running) ...[
            const SizedBox(height: AppSpacing.xs),
            const LinearProgressIndicator(),
          ],
          const SizedBox(height: AppSpacing.sm),
          Container(
            height: 200,
            padding: const EdgeInsets.all(AppSpacing.sm),
            decoration: BoxDecoration(
              color: palette.surfaceMuted.withValues(alpha: 0.4),
              borderRadius: BorderRadius.circular(AppRadius.sm),
              border: Border.all(color: palette.hairline),
            ),
            child: _log.isEmpty
                ? Center(
                    child: Text(
                      '暂无输出',
                      style: theme.textTheme.labelSmall,
                    ),
                  )
                : ListView.builder(
                    controller: _logScroll,
                    itemCount: _log.length,
                    itemBuilder: (context, index) => Text(
                      _log[index],
                      style: monoStyle(context),
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  String get _cachePathHint => p.join(AppPaths.rootSync(), 'stelamod', 'cache');

  String _engineSubtitle(StelaModInstall? install, bool updateAvailable) {
    if (install == null) {
      return '需要从 GitHub Releases 下载 stela 引擎（内嵌 stela.efi）。';
    }
    final parts = <String>['已安装'];
    if (install.title.isNotEmpty) parts.add(install.title);
    if (install.repo.isNotEmpty) parts.add(install.repo);
    if (updateAvailable) parts.add('可更新到 ${_latest!.tag}');
    return parts.join(' · ');
  }

  String _formatBytes(int bytes) {
    if (bytes <= 0) return '0 B';
    const units = ['B', 'KB', 'MB', 'GB'];
    var value = bytes.toDouble();
    var unit = 0;
    while (value >= 1024 && unit < units.length - 1) {
      value /= 1024;
      unit++;
    }
    return '${value.toStringAsFixed(unit >= 2 ? 1 : 0)} ${units[unit]}';
  }
}
