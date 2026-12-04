import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:oktoast/oktoast.dart';
import 'package:quickefi/pages/shared/widgets/app_frame.dart';
import 'package:quickefi/pages/shared/widgets/app_tabs.dart';
import 'package:quickefi/pages/shared/widgets/app_ui.dart';
import 'package:quickefi/pages/tools/hyperv_tabs.dart';
import 'package:quickefi/pages/tools/vm_common.dart';
import 'package:quickefi/utils/app_design.dart';
import 'package:quickefi/utils/hyperv/hyperv_service.dart';
import 'package:quickefi/utils/image/mac_recovery_service.dart';
import 'package:quickefi/utils/platform/elevation_service.dart';

/// HyperMac：在 Windows Hyper-V 上创建并维护 macOS 虚拟机。
///
/// 创建流程参考 OSX-Hyper-V（OpenCore EFI + MacHyperVSupport）：
/// 第二代虚拟机 + 关闭 Secure Boot + EFI 启动盘（含 com.apple.recovery.boot）+
/// SCSI 数据盘，系统安装完成后在 macOS 里运行 EFI 盘上的 post-install.sh。
class HyperMacPage extends StatefulWidget {
  const HyperMacPage({super.key, this.controller});

  /// 测试或嵌入时可注入现成状态；为空时页面自行创建。
  final HyperMacController? controller;

  @override
  State<HyperMacPage> createState() => _HyperMacPageState();
}

class _HyperMacPageState extends State<HyperMacPage>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 3, vsync: this);
  late final bool _ownsController = widget.controller == null;
  late final HyperMacController _controller =
      widget.controller ?? HyperMacController();

  @override
  void initState() {
    super.initState();
    _controller.refresh();
    if (_ownsController) _controller.startAutoRefresh();
  }

  @override
  void dispose() {
    if (_ownsController) {
      _controller.stopAutoRefresh();
      _controller.dispose();
    }
    _tabs.dispose();
    super.dispose();
  }

  void _openSetupTab() => _tabs.animateTo(1);

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _controller,
      builder: (context, _) {
        final env = _controller.env;
        final ready = env?.ready == true;
        return AppPageShell(
          title: 'HyperMac',
          icon: Icons.hub_rounded,
          trailing: AppPill(
            ready ? 'Hyper-V 已就绪' : '环境未就绪',
            tone: ready ? AppTone.success : AppTone.warning,
            icon: ready ? Icons.check_circle_outline : Icons.info_outline,
          ),
          tabs: AppTabs(
            controller: _tabs,
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.pageGutter,
            ),
            tabs: const [
              Tab(text: '虚拟机'),
              Tab(text: '环境与安装介质'),
              Tab(text: '关于 HyperMac'),
            ],
          ),
          body: TabBarView(
            controller: _tabs,
            children: [
              HyperMacVmsTab(
                controller: _controller,
                onOpenSetup: _openSetupTab,
              ),
              HyperMacSetupTab(controller: _controller),
              const HyperMacAboutTab(),
            ],
          ),
        );
      },
    );
  }
}

/// HyperMac 页面状态：Hyper-V 环境、EFI 组件、安装介质与虚拟机。
class HyperMacController extends ChangeNotifier {
  HyperMacController({HyperVService? service, this.autoRefresh = true})
      : service = service ?? HyperVService.instance;

  final HyperVService service;

  /// 测试中可关闭自动轮询，避免启动 PowerShell。
  final bool autoRefresh;

  bool loading = true;
  HyperVEnvironment? env;
  List<HyperVVmInfo> vms = const [];

  HyperVEfiInstall? efi;
  HyperVEfiRelease? availableEfi;
  bool checkingEfi = false;
  bool downloadingEfi = false;
  double? efiProgress;
  String efiStage = '';

  List<MacRecoveryEntry> recoveryEntries = const [];
  List<HyperVRecoveryMedia> recoveries = const [];
  List<File> isos = const [];
  bool loadingMedia = false;
  bool downloadingRecovery = false;
  String recoveryStage = '';
  String? recoveryName;

  bool busy = false;
  String? busyLabel;
  String? vmAction;
  String? lastError;
  String? vmError;
  String? mediaError;
  String? notice;

  List<String> log = const [];
  bool logRunning = false;
  bool logFailed = false;
  String? logTitle;

  VmLayoutView view = VmLayoutView.cards;

  Timer? _timer;
  bool _ticking = false;
  bool _refreshing = false;
  bool _disposed = false;

  bool get hasEnv => env != null;

  bool get ready => env?.ready == true;

  bool get elevated => env?.elevated == true;

  bool get hasEfi => efi != null;

  @override
  void dispose() {
    _disposed = true;
    stopAutoRefresh();
    super.dispose();
  }

  @override
  void notifyListeners() {
    if (_disposed) return;
    super.notifyListeners();
  }

  Future<void> refresh() async {
    if (_refreshing) return;
    _refreshing = true;
    loading = true;
    lastError = null;
    vmError = null;
    mediaError = null;
    notifyListeners();
    try {
      final environment = await service.environment();
      env = environment;
      if (environment.moduleAvailable) {
        try {
          vms = _sortVms(await service.listVms());
        } catch (error) {
          vms = const [];
          vmError = '$error';
        }
      } else {
        vms = const [];
      }
      try {
        efi = await service.installedEfi();
      } catch (error) {
        efi = null;
        mediaError = '$error';
      }
      try {
        recoveries = await service.cachedRecoveries();
        isos = await service.cachedIsos();
      } catch (error) {
        mediaError = '$error';
      }
    } catch (error) {
      lastError = '$error';
    } finally {
      loading = false;
      _refreshing = false;
      notifyListeners();
    }
  }

  List<HyperVVmInfo> _sortVms(List<HyperVVmInfo> items) {
    final sorted = [...items];
    sorted.sort((a, b) {
      if (a.isRunning != b.isRunning) return a.isRunning ? -1 : 1;
      return a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });
    return sorted;
  }

  // --- 环境 ---------------------------------------------------------------

  /// 需要管理员权限时请求提权；返回 false 表示已请求提权、当前进程即将退出。
  Future<bool> ensureElevated() async {
    if (elevated) return true;
    final ok = await ElevationService.ensureElevated();
    if (ok) {
      env = null;
      await refresh();
    }
    return ok;
  }

  Future<void> enableFeature() async {
    if (!await ensureElevated()) return;
    await _run('启用 Hyper-V 功能', () async {
      await service.enableFeature(onLine: _handleLine);
      notice = 'Hyper-V 功能已启用，请重启 Windows 后再创建虚拟机';
    });
  }

  // --- EFI ----------------------------------------------------------------

  Future<void> loadAvailableEfi({bool refresh = false}) async {
    if (checkingEfi) return;
    checkingEfi = true;
    notifyListeners();
    try {
      availableEfi = await service.latestEfiRelease(refresh: refresh);
    } catch (error) {
      lastError = '$error';
    } finally {
      checkingEfi = false;
      notifyListeners();
    }
  }

  Future<void> downloadEfi() async {
    if (downloadingEfi) return;
    downloadingEfi = true;
    efiProgress = null;
    efiStage = '读取发布信息';
    lastError = null;
    notifyListeners();
    try {
      final release = availableEfi ?? await service.latestEfiRelease();
      availableEfi = release;
      efiStage = '下载 ${release.asset.name}';
      notifyListeners();
      efi = await service.downloadEfi(
        release,
        onStage: (stage) {
          efiStage = stage;
          notifyListeners();
        },
        onProgress: (fraction, received, total) {
          efiProgress = fraction;
          efiStage = total > 0
              ? '下载中 ${formatVmBytes(received)} / ${formatVmBytes(total)}'
              : '下载中 ${formatVmBytes(received)}';
          notifyListeners();
        },
      );
      notice = 'OpenCore EFI ${release.tag} 已就绪';
    } catch (error) {
      lastError = '$error';
    } finally {
      downloadingEfi = false;
      efiProgress = null;
      efiStage = '';
      notifyListeners();
    }
  }

  Future<void> deleteEfi() async {
    await _run('删除 EFI 组件', () async {
      await service.deleteEfi();
      efi = null;
      notice = '已删除本地 EFI 组件';
    });
  }

  // --- 安装介质 -----------------------------------------------------------

  Future<void> loadMedia({bool refreshEntries = false}) async {
    if (loadingMedia) return;
    loadingMedia = true;
    notifyListeners();
    try {
      recoveries = await service.cachedRecoveries();
      isos = await service.cachedIsos();
      if (refreshEntries || recoveryEntries.isEmpty) {
        recoveryEntries = await MacRecoveryService.loadEntries();
      }
    } catch (error) {
      mediaError = '$error';
    } finally {
      loadingMedia = false;
      notifyListeners();
    }
  }

  Future<void> downloadRecovery(MacRecoveryEntry entry) async {
    if (downloadingRecovery) return;
    downloadingRecovery = true;
    recoveryName = entry.label;
    recoveryStage = '准备下载 ${entry.label}';
    mediaError = null;
    notifyListeners();
    try {
      final media = await service.downloadRecovery(
        entry,
        onStage: (stage) {
          recoveryStage = stage;
          notifyListeners();
        },
      );
      recoveries = await service.cachedRecoveries();
      notice = '${media.displayName} 已下载，可在新建虚拟机时选择';
    } catch (error) {
      mediaError = '$error';
    } finally {
      downloadingRecovery = false;
      recoveryName = null;
      recoveryStage = '';
      notifyListeners();
    }
  }

  Future<void> importRecoveryDmg(File dmg) async {
    if (downloadingRecovery) return;
    downloadingRecovery = true;
    recoveryName = dmg.path;
    recoveryStage = '复制 DMG';
    mediaError = null;
    notifyListeners();
    try {
      final media = await service.importRecoveryDmg(dmg);
      recoveries = await service.cachedRecoveries();
      notice = '${media.displayName} 已导入';
    } catch (error) {
      mediaError = '$error';
    } finally {
      downloadingRecovery = false;
      recoveryName = null;
      recoveryStage = '';
      notifyListeners();
    }
  }

  Future<void> deleteRecovery(String label) async {
    await _run('删除恢复介质', () async {
      await service.deleteRecovery(label);
      recoveries = await service.cachedRecoveries();
      notice = '已删除 $label';
    });
  }

  Future<void> importIso(File iso) async {
    await _run('导入 ISO', () async {
      await service.importIso(iso);
      isos = await service.cachedIsos();
      notice = '${_fileName(iso.path)} 已导入';
    });
  }

  Future<void> deleteIso(File iso) async {
    await _run('删除 ISO', () async {
      if (await iso.exists()) await iso.delete();
      isos = await service.cachedIsos();
      notice = '已删除 ${_fileName(iso.path)}';
    });
  }

  static String _fileName(String path) =>
      path.split(RegExp(r'[\\/]')).last;

  // --- 虚拟机 -------------------------------------------------------------

  Future<void> createVm({
    required String name,
    required int cpus,
    required int memoryMb,
    required int diskGb,
    required String switchName,
    String? recoveryDirectory,
    String? isoPath,
    String? directory,
    bool dynamicMemory = false,
    bool checkpoints = false,
    bool startAfterCreate = true,
  }) async {
    final install = efi;
    if (install == null) {
      throw const HyperVException('请先下载 OpenCore EFI 组件');
    }
    if (!await ensureElevated()) return;
    await _run('创建虚拟机', () async {
      await service.createVm(
        name: name,
        cpus: cpus,
        memoryMb: memoryMb,
        diskGb: diskGb,
        efiDirectory: install.directory,
        recoveryDirectory: recoveryDirectory,
        switchName: switchName,
        directory: directory,
        dynamicMemory: dynamicMemory,
        checkpoints: checkpoints,
        startAfterCreate: startAfterCreate,
        onLine: _handleLine,
      );
      notice = '虚拟机 $name 已创建';
    });
    if (isoPath != null && isoPath.isNotEmpty) {
      try {
        await service.attachDvd(name, isoPath);
        await refresh();
      } catch (error) {
        lastError = '挂载 ISO 失败：$error';
        notifyListeners();
      }
    }
  }

  Future<void> startVm(String name) async {
    await _runVm(name, '启动虚拟机', () async {
      await service.startVm(name, onLine: _handleLine);
      await _pollVm(name, running: true);
    });
  }

  Future<void> stopVm(String name, {bool force = false}) async {
    await _runVm(name, '停止虚拟机', () async {
      await service.stopVm(name, force: force, onLine: _handleLine);
      await _pollVm(name, running: false);
    });
  }

  Future<void> restartVm(String name, {bool force = false}) async {
    await _runVm(name, '重启虚拟机', () async {
      await service.restartVm(name, force: force, onLine: _handleLine);
      await _pollVm(name, running: true);
    });
  }

  Future<void> suspendVm(String name) async {
    await _runVm(name, '挂起虚拟机', () async {
      await service.suspendVm(name, onLine: _handleLine);
      await _pollVm(name, running: false);
    });
  }

  Future<void> resumeVm(String name) async {
    await _runVm(name, '继续运行虚拟机', () async {
      await service.resumeVm(name, onLine: _handleLine);
      await _pollVm(name, running: true);
    });
  }

  Future<void> saveVm(String name) async {
    await _runVm(name, '保存虚拟机状态', () async {
      await service.saveVm(name, onLine: _handleLine);
      await _pollVm(name, running: false);
    });
  }

  Future<void> deleteVm(String name) async {
    await _runVm(name, '删除虚拟机', () async {
      await service.deleteVm(name, onLine: _handleLine);
      notice = '虚拟机 $name 已删除';
    });
  }

  Future<HyperVVmSettings> loadSettings(String name) {
    return service.settings(name);
  }

  Future<void> updateVmSettings(
    String name, {
    int? cpus,
    int? memoryMb,
    bool? dynamicMemory,
    String? switchName,
    bool? checkpointsEnabled,
    String? autoStart,
    String? autoStop,
  }) async {
    await _runVm(name, '保存虚拟机设置', () async {
      await service.updateVm(
        name,
        cpus: cpus,
        memoryMb: memoryMb,
        dynamicMemory: dynamicMemory,
        switchName: switchName,
        checkpointsEnabled: checkpointsEnabled,
        autoStart: autoStart,
        autoStop: autoStop,
        onLine: _handleLine,
      );
      notice = '设置已保存';
    });
  }

  Future<void> resizeVm(String name, String diskPath, int sizeGb) async {
    await _runVm(name, '扩容磁盘', () async {
      await service.resizeDisk(
        name,
        diskPath: diskPath,
        sizeGb: sizeGb,
        onLine: _handleLine,
      );
      notice = '磁盘已扩容到 $sizeGb GB，请在 macOS 磁盘工具中扩展分区';
    });
  }

  Future<void> attachDvd(String name, String isoPath) async {
    await _runVm(name, '挂载 ISO', () async {
      await service.attachDvd(name, isoPath);
      notice = '已挂载 ${isoPath.split(RegExp(r'[\\/]')).last}';
    });
  }

  Future<void> ejectDvd(String name) async {
    await _runVm(name, '弹出光驱', () async {
      await service.ejectDvd(name);
      notice = '已弹出虚拟光驱';
    });
  }

  Future<void> createCheckpoint(String name, String snapshot) async {
    await _runVm(name, '创建检查点', () async {
      await service.createCheckpoint(name, snapshot);
      notice = '检查点 $snapshot 已创建';
    });
  }

  Future<void> restoreCheckpoint(String name, String snapshot) async {
    await _runVm(name, '恢复检查点', () async {
      await service.restoreCheckpoint(name, snapshot);
      notice = '已恢复到 $snapshot';
    });
  }

  Future<void> deleteCheckpoint(String name, String snapshot) async {
    await _runVm(name, '删除检查点', () async {
      await service.deleteCheckpoint(name, snapshot);
      notice = '检查点 $snapshot 已删除';
    });
  }

  Future<void> openConsole(String name) async {
    try {
      await service.openConsole(name);
    } catch (error) {
      lastError = '$error';
      notifyListeners();
      rethrow;
    }
  }

  Future<void> openVmFolder(String path) => service.revealFolder(path);

  Future<void> _pollVm(String name, {required bool running}) async {
    for (var attempt = 0; attempt < 8; attempt++) {
      await Future<void>.delayed(const Duration(seconds: 2));
      try {
        final list = _sortVms(await service.listVms());
        vms = list;
        notifyListeners();
        final match = list.where((vm) => vm.name == name);
        if (match.isEmpty) {
          if (!running) return;
          continue;
        }
        if (match.first.isRunning == running) {
          notice = running ? '虚拟机已启动' : '虚拟机已停止';
          return;
        }
      } catch (_) {
        // 状态查询失败不覆盖操作结果，下一轮继续。
      }
    }
    if (running) {
      notice = '启动命令已发出，但暂时未检测到运行状态，请稍后刷新。';
    }
  }

  // --- 自动刷新 -----------------------------------------------------------

  void startAutoRefresh() {
    if (!autoRefresh) return;
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 8), (_) {
      unawaited(_autoTick());
    });
  }

  void stopAutoRefresh() {
    _timer?.cancel();
    _timer = null;
  }

  Future<void> _autoTick() async {
    if (_disposed || _ticking || busy || vmAction != null) return;
    if (env?.ready != true) return;
    _ticking = true;
    try {
      final list = _sortVms(await service.listVms());
      var changed = list.length != vms.length;
      for (var index = 0; index < list.length && !changed; index++) {
        if (index >= vms.length ||
            list[index].name != vms[index].name ||
            list[index].state != vms[index].state) {
          changed = true;
        }
      }
      vms = list;
      if (changed) notifyListeners();
    } catch (_) {
      // 轮询失败保持现状。
    } finally {
      _ticking = false;
    }
  }

  void setView(VmLayoutView value) {
    if (view == value) return;
    view = value;
    notifyListeners();
  }

  // --- 执行 ---------------------------------------------------------------

  Future<void> _run(
    String title,
    Future<void> Function() action, {
    bool includeRefresh = true,
  }) async {
    if (busy) return;
    busy = true;
    busyLabel = title;
    lastError = null;
    notice = null;
    log = const [];
    logRunning = true;
    logFailed = false;
    logTitle = title;
    notifyListeners();
    try {
      await action();
      if (includeRefresh) await refresh();
    } catch (error) {
      lastError = '$error';
      logFailed = true;
      rethrow;
    } finally {
      busy = false;
      busyLabel = null;
      logRunning = false;
      notifyListeners();
    }
  }

  Future<void> _runVm(
    String name,
    String title,
    Future<void> Function() action,
  ) async {
    if (busy || vmAction != null) return;
    if (!await ensureElevated()) return;
    vmAction = name;
    lastError = null;
    notice = null;
    log = const [];
    logRunning = true;
    logFailed = false;
    logTitle = '$title · $name';
    notifyListeners();
    try {
      await action();
      await refresh();
    } catch (error) {
      lastError = '$error';
      logFailed = true;
      rethrow;
    } finally {
      vmAction = null;
      logRunning = false;
      logTitle = null;
      notifyListeners();
    }
  }

  void _handleLine(String line) {
    final next = [...log, line];
    log = next.length > 400 ? next.sublist(next.length - 400) : next;
    notifyListeners();
  }
}

/// 页面内统一处理动作异常并提示。
Future<bool> runHyperMacAction(
  BuildContext context,
  Future<void> Function() action,
) async {
  try {
    await action();
    return true;
  } catch (error) {
    if (context.mounted) showToast('$error');
    return false;
  }
}
