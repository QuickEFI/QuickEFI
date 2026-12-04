import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:oktoast/oktoast.dart';
import 'package:path/path.dart' as p;
import 'package:quickefi/pages/shared/widgets/app_frame.dart';
import 'package:quickefi/pages/shared/widgets/app_tabs.dart';
import 'package:quickefi/pages/shared/widgets/app_ui.dart';
import 'package:quickefi/pages/tools/vm_common.dart';
import 'package:quickefi/pages/tools/vmware_tabs.dart';
import 'package:quickefi/utils/app_design.dart';
import 'package:quickefi/utils/image/mac_recovery_service.dart';
import 'package:quickefi/utils/log/log.dart';
import 'package:quickefi/utils/platform/elevation_service.dart';
import 'package:quickefi/utils/vmware/vmware_service.dart';

/// VMwareOS：在 Windows 上用 VMware Workstation/Player 创建 macOS 虚拟机。
///
/// 解锁逻辑来自 DrDonk/unlocker：应用内下载官方 unlock/relock/check 工具并
/// 在提权后调用，随后按 Unlocker 的 macOS 模板生成 .vmx 与虚拟磁盘。
class VMwareOsPage extends StatefulWidget {
  const VMwareOsPage({super.key, this.controller});

  /// 测试或嵌入时可注入现成状态；为空时页面自行创建。
  final VMwareOsController? controller;

  @override
  State<VMwareOsPage> createState() => _VMwareOsPageState();
}

class _VMwareOsPageState extends State<VMwareOsPage>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 3, vsync: this);
  late final bool _ownsController = widget.controller == null;
  late final VMwareOsController _controller =
      widget.controller ?? VMwareOsController();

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
        final install = _controller.install;
        final patched = _controller.status.patched;
        return AppPageShell(
          title: 'VMwareOS',
          icon: Icons.desktop_windows_rounded,
          trailing: AppPill(
            install == null
                ? '未检测到 VMware'
                : (patched ? '已解锁 macOS' : '尚未解锁'),
            tone: install == null
                ? AppTone.warning
                : (patched ? AppTone.success : AppTone.warning),
            icon: install == null
                ? Icons.info_outline
                : (patched
                    ? Icons.check_circle_outline
                    : Icons.lock_open_rounded),
          ),
          tabs: AppTabs(
            controller: _tabs,
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.pageGutter,
            ),
            tabs: const [
              Tab(text: '虚拟机'),
              Tab(text: '解锁与环境'),
              Tab(text: '关于 VMwareOS'),
            ],
          ),
          body: TabBarView(
            controller: _tabs,
            children: [
              VMwareOsVmsTab(
                controller: _controller,
                onOpenSetup: _openSetupTab,
              ),
              VMwareOsSetupTab(controller: _controller),
              const VMwareOsAboutTab(),
            ],
          ),
        );
      },
    );
  }
}

/// VMwareOS 页面状态：VMware 检测、Unlocker、安装镜像与虚拟机。
class VMwareOsController extends ChangeNotifier {
  VMwareOsController({VmwareService? service, this.autoRefresh = true})
      : service = service ?? VmwareService.instance;

  final VmwareService service;

  /// 测试中可关闭自动轮询，避免启动 vmrun。
  final bool autoRefresh;

  bool loading = true;
  VmwareInstall? install;
  UnlockerInstall? unlocker;
  UnlockerRelease? availableUnlocker;
  UnlockerStatus status = const UnlockerStatus.unknown();
  bool checkingUnlocker = false;
  bool downloadingUnlocker = false;
  double? unlockerProgress;
  String unlockerStage = '';
  bool patching = false;
  List<String> patchLog = const [];

  List<VmwareVmInfo> vms = const [];
  final Map<String, Uint8List> screenshots = {};
  final Map<String, DateTime> _screenshotAt = {};

  List<MacRecoveryEntry> recoveryEntries = const [];
  List<File> images = const [];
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
  int _tickCount = 0;
  bool _refreshing = false;
  bool _disposed = false;

  bool get ready => install != null;

  bool get unlocked => status.patched;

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
      install = await service.detectInstall();
      try {
        unlocker = await service.installedUnlocker();
      } catch (error) {
        unlocker = null;
        mediaError = '$error';
      }
      try {
        vms = await service.listVms(install: install);
      } catch (error) {
        vms = const [];
        vmError = '$error';
      }
      try {
        images = await service.cachedImages();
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
    // 恢复镜像列表只用于下拉框，单独异步加载，不阻塞页面首屏。
    if (recoveryEntries.isEmpty) {
      unawaited(_loadRecoveryEntries());
    }
  }

  Future<void> _loadRecoveryEntries() async {
    try {
      final entries = await MacRecoveryService.loadEntries();
      recoveryEntries = entries;
      notifyListeners();
    } catch (error) {
      Log('读取 macOS 恢复镜像列表失败: $error');
    }
  }

  // --- 解锁 ---------------------------------------------------------------

  Future<bool> ensureElevated() async {
    if (await ElevationService.isElevated()) return true;
    final ok = await ElevationService.ensureElevated();
    if (ok) await refresh();
    return ok;
  }

  Future<void> loadAvailableUnlocker({bool refresh = false}) async {
    if (checkingUnlocker) return;
    checkingUnlocker = true;
    notifyListeners();
    try {
      availableUnlocker =
          await service.latestUnlockerRelease(refresh: refresh);
    } catch (error) {
      lastError = '$error';
    } finally {
      checkingUnlocker = false;
      notifyListeners();
    }
  }

  Future<void> downloadUnlocker() async {
    if (downloadingUnlocker) return;
    downloadingUnlocker = true;
    unlockerProgress = null;
    unlockerStage = '读取发布信息';
    lastError = null;
    notifyListeners();
    try {
      final release =
          availableUnlocker ?? await service.latestUnlockerRelease();
      availableUnlocker = release;
      unlockerStage = '下载 ${release.asset.name}';
      notifyListeners();
      unlocker = await service.downloadUnlocker(
        release,
        onStage: (stage) {
          unlockerStage = stage;
          notifyListeners();
        },
        onProgress: (fraction, received, total) {
          unlockerProgress = fraction;
          unlockerStage = total > 0
              ? '下载中 ${formatVmBytes(received)} / ${formatVmBytes(total)}'
              : '下载中 ${formatVmBytes(received)}';
          notifyListeners();
        },
      );
      notice = 'Unlocker ${release.tag} 已就绪';
    } catch (error) {
      lastError = '$error';
    } finally {
      downloadingUnlocker = false;
      unlockerProgress = null;
      unlockerStage = '';
      notifyListeners();
    }
  }

  Future<void> checkPatch() async {
    final tool = unlocker;
    if (tool == null) {
      throw const VmwareException('请先下载 Unlocker 工具');
    }
    if (!await ensureElevated()) return;
    patching = true;
    patchLog = const [];
    lastError = null;
    notifyListeners();
    try {
      status = await service.checkStatus(tool);
      if (status.checked) {
        notice = status.patched ? 'VMware 已解锁 macOS' : 'VMware 尚未解锁';
      } else {
        lastError = '没有读取到补丁状态，请确认 VMware 已退出且应用以管理员身份运行';
      }
    } catch (error) {
      lastError = '$error';
      rethrow;
    } finally {
      patching = false;
      notifyListeners();
    }
  }

  Future<void> applyUnlock() async {
    final tool = unlocker;
    if (tool == null) {
      throw const VmwareException('请先下载 Unlocker 工具');
    }
    if (!await ensureElevated()) return;
    patching = true;
    patchLog = const [];
    lastError = null;
    notifyListeners();
    try {
      status = await service.unlock(
        tool,
        onLine: (line) {
          patchLog = [...patchLog, line];
          notifyListeners();
        },
      );
      notice = status.patched ? '解锁完成，可以创建 macOS 虚拟机了' : '解锁命令已执行，请查看日志';
      await refresh();
    } catch (error) {
      lastError = '$error';
      rethrow;
    } finally {
      patching = false;
      notifyListeners();
    }
  }

  Future<void> applyRelock() async {
    final tool = unlocker;
    if (tool == null) {
      throw const VmwareException('请先下载 Unlocker 工具');
    }
    if (!await ensureElevated()) return;
    patching = true;
    patchLog = const [];
    lastError = null;
    notifyListeners();
    try {
      status = await service.relock(
        tool,
        onLine: (line) {
          patchLog = [...patchLog, line];
          notifyListeners();
        },
      );
      notice = '已移除解锁补丁';
      await refresh();
    } catch (error) {
      lastError = '$error';
      rethrow;
    } finally {
      patching = false;
      notifyListeners();
    }
  }

  // --- 安装镜像 -----------------------------------------------------------

  Future<void> loadMedia() async {
    if (loadingMedia) return;
    loadingMedia = true;
    notifyListeners();
    try {
      images = await service.cachedImages();
      if (recoveryEntries.isEmpty) {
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
      final file = await service.downloadRecoveryDmg(
        entry,
        onStage: (stage) {
          recoveryStage = stage;
          notifyListeners();
        },
      );
      images = await service.cachedImages();
      notice = '${p.basename(file.path)} 已下载，可在新建虚拟机时选择';
    } catch (error) {
      mediaError = '$error';
    } finally {
      downloadingRecovery = false;
      recoveryName = null;
      recoveryStage = '';
      notifyListeners();
    }
  }

  Future<void> importImage(File file) async {
    await _run('导入安装镜像', () async {
      final imported = await service.importImage(file);
      images = await service.cachedImages();
      notice = '${p.basename(imported.path)} 已导入';
    });
  }

  Future<void> deleteImage(File file) async {
    await _run('删除安装镜像', () async {
      if (await file.exists()) await file.delete();
      images = await service.cachedImages();
      notice = '已删除 ${p.basename(file.path)}';
    });
  }

  // --- 虚拟机 -------------------------------------------------------------

  Future<void> createVm({
    required String name,
    required String guestOs,
    required String model,
    required String boardId,
    required int cpus,
    required int coresPerSocket,
    required int memoryMb,
    required int diskGb,
    required String network,
    required bool sound,
    required bool usb,
    required bool syncTime,
    String? directory,
    File? installerImage,
    bool startAfterCreate = true,
  }) async {
    final info = install;
    if (info == null) {
      throw const VmwareException('未检测到 VMware Workstation/Player');
    }
    final image = installerImage;
    final isIso = image != null && image.path.toLowerCase().endsWith('.iso');
    await _run('创建虚拟机', () async {
      await service.createVm(
        install: info,
        name: name,
        guestOs: guestOs,
        model: model,
        boardId: boardId,
        cpus: cpus,
        coresPerSocket: coresPerSocket,
        memoryMb: memoryMb,
        diskGb: diskGb,
        network: network,
        sound: sound,
        usb: usb,
        syncTime: syncTime,
        directory: directory,
        installerIso: isIso ? image.path : null,
        installerDmg: isIso ? null : image,
        startAfterCreate: startAfterCreate,
        onLine: _handleLine,
        onProgress: (fraction, stage) {
          if (stage.isNotEmpty) {
            final next = [...log, stage];
            log = next.length > 200 ? next.sublist(next.length - 200) : next;
            notifyListeners();
          }
        },
      );
      notice = '虚拟机 $name 已创建';
    });
  }

  Future<void> importVmx(File file) async {
    await _run('导入虚拟机', () async {
      await service.importVmx(file.path);
      vms = await service.listVms(install: install);
      notice = '${p.basename(file.path)} 已加入列表';
    });
  }

  Future<void> startVm(VmwareVmInfo vm) async {
    await _runVm(vm, '启动虚拟机', () async {
      await service.startVm(vm, install: install, onLine: _handleLine);
      await _pollVm(vm, running: true);
      await captureScreenshots(force: true);
    });
  }

  Future<void> stopVm(VmwareVmInfo vm, {bool force = false}) async {
    await _runVm(vm, '关闭虚拟机', () async {
      try {
        await service.stopVm(
          vm,
          install: install,
          force: force,
          onLine: _handleLine,
        );
      } catch (error) {
        if (force) rethrow;
        // 未安装 VMware Tools 时软关闭会失败，自动退回强制关机。
        await service.stopVm(
          vm,
          install: install,
          force: true,
          onLine: _handleLine,
        );
      }
      await _pollVm(vm, running: false);
    });
  }

  Future<void> resetVm(VmwareVmInfo vm) async {
    await _runVm(vm, '重启虚拟机', () async {
      await service.resetVm(vm, install: install, onLine: _handleLine);
    });
  }

  Future<void> suspendVm(VmwareVmInfo vm) async {
    await _runVm(vm, '挂起虚拟机', () async {
      await service.suspendVm(vm, install: install, onLine: _handleLine);
      await _pollVm(vm, running: false);
    });
  }

  Future<void> pauseVm(VmwareVmInfo vm) async {
    await _runVm(vm, '暂停虚拟机', () async {
      await service.pauseVm(vm, install: install);
      notice = '虚拟机已暂停';
    });
  }

  Future<void> unpauseVm(VmwareVmInfo vm) async {
    await _runVm(vm, '继续运行', () async {
      await service.unpauseVm(vm, install: install);
      notice = '虚拟机已继续运行';
    });
  }

  Future<void> deleteVm(VmwareVmInfo vm) async {
    await _runVm(vm, '删除虚拟机', () async {
      await service.deleteVm(vm, install: install, onLine: _handleLine);
      screenshots.remove(vm.name);
      notice = '虚拟机 ${vm.name} 已删除';
    });
  }

  Future<void> openConsole(VmwareVmInfo vm) async {
    try {
      await service.openConsole(vm, install: install);
    } catch (error) {
      lastError = '$error';
      notifyListeners();
      rethrow;
    }
  }

  Future<void> openFolder(VmwareVmInfo vm) async {
    try {
      await service.openFolder(vm);
    } catch (error) {
      lastError = '$error';
      notifyListeners();
    }
  }

  Future<void> updateVmSettings(
    VmwareVmInfo vm, {
    int? cpus,
    int? coresPerSocket,
    int? memoryMb,
    String? network,
    bool? sound,
    bool? usb,
    String? model,
    String? boardId,
    String? guestOs,
    bool? syncTime,
    String? installerIso,
    String? toolsIso,
  }) async {
    await _runVm(vm, '保存虚拟机设置', () async {
      await service.updateVm(
        vm,
        cpus: cpus,
        coresPerSocket: coresPerSocket,
        memoryMb: memoryMb,
        network: network,
        sound: sound,
        usb: usb,
        model: model,
        boardId: boardId,
        guestOs: guestOs,
        syncTime: syncTime,
        installerIso: installerIso,
        toolsIso: toolsIso,
        onLine: _handleLine,
      );
      notice = '设置已保存，下次启动生效';
    });
  }

  Future<void> attachTools(VmwareVmInfo vm) async {
    final tool = unlocker;
    final iso = tool == null ? '' : tool.toolsIso;
    if (iso.isEmpty || !await File(iso).exists()) {
      throw const VmwareException('缺少 darwin.iso，请重新下载 Unlocker');
    }
    await updateVmSettings(vm, toolsIso: iso);
  }

  Future<void> ejectTools(VmwareVmInfo vm) async {
    await updateVmSettings(vm, toolsIso: '');
  }

  Future<void> attachInstaller(VmwareVmInfo vm, String path) async {
    await _runVm(vm, '挂载安装镜像', () async {
      await service.attachInstallerImage(
        vm,
        path,
        onProgress: (fraction, stage) {
          if (stage.isEmpty) return;
          final next = [...log, stage];
          log = next.length > 200 ? next.sublist(next.length - 200) : next;
          notifyListeners();
        },
        onLine: _handleLine,
      );
      notice = '已挂载 ${p.basename(path)}';
    });
  }

  Future<void> ejectInstaller(VmwareVmInfo vm) async {
    await updateVmSettings(vm, installerIso: '');
  }

  Future<void> resizeVm(VmwareVmInfo vm, int sizeGb) async {
    await _runVm(vm, '扩容磁盘', () async {
      await service.resizeDisk(
        vm,
        sizeGb,
        install: install,
        onLine: _handleLine,
      );
      notice = '磁盘已扩容到 $sizeGb GB，请在 macOS 磁盘工具中扩展分区';
    });
  }

  Future<void> compactVm(VmwareVmInfo vm) async {
    await _runVm(vm, '压缩磁盘', () async {
      await service.compactDisk(vm, install: install, onLine: _handleLine);
      notice = '磁盘压缩完成';
    });
  }

  Future<List<VmwareSnapshot>> loadSnapshots(VmwareVmInfo vm) {
    return service.snapshots(vm, install: install);
  }

  Future<void> createSnapshot(VmwareVmInfo vm, String name) async {
    await _runVm(vm, '创建快照', () async {
      await service.createSnapshot(vm, name, install: install);
      notice = '快照 $name 已创建';
    });
  }

  Future<void> revertSnapshot(VmwareVmInfo vm, String name) async {
    await _runVm(vm, '恢复快照', () async {
      await service.revertSnapshot(vm, name, install: install);
      notice = '已恢复到 $name';
    });
  }

  Future<void> deleteSnapshot(VmwareVmInfo vm, String name) async {
    await _runVm(vm, '删除快照', () async {
      await service.deleteSnapshot(vm, name, install: install);
      notice = '快照 $name 已删除';
    });
  }

  Future<void> captureScreenshots({bool force = false}) async {
    final running = vms.where((vm) => vm.isRunning).toList();
    if (running.isEmpty) {
      if (screenshots.isNotEmpty) {
        screenshots.clear();
        _screenshotAt.clear();
        notifyListeners();
      }
      return;
    }
    var changed = false;
    for (final vm in running) {
      final last = _screenshotAt[vm.name];
      if (!force &&
          last != null &&
          DateTime.now().difference(last) < const Duration(seconds: 6)) {
        continue;
      }
      final png = await service.captureScreen(
        vm,
        install: install,
        targetPath: _screenshotPath(vm.name),
      );
      _screenshotAt[vm.name] = DateTime.now();
      if (png != null) {
        screenshots[vm.name] = png;
        changed = true;
      }
    }
    if (changed) notifyListeners();
  }

  String get _thumbsRoot => p.join(service.root, 'thumbs');

  String _screenshotPath(String name) => p.join(
        _thumbsRoot,
        '${name.replaceAll(RegExp(r'[^0-9A-Za-z._-]+'), '_')}.png',
      );

  Future<void> _pollVm(VmwareVmInfo vm, {required bool running}) async {
    for (var attempt = 0; attempt < 10; attempt++) {
      await Future<void>.delayed(const Duration(seconds: 2));
      try {
        final list = await service.listVms(install: install);
        vms = list;
        notifyListeners();
        final match = list.where((item) => item.vmxPath == vm.vmxPath);
        if (match.isEmpty) {
          if (!running) return;
          continue;
        }
        if (match.first.isRunning == running) {
          notice = running ? '虚拟机已启动' : '虚拟机已停止';
          return;
        }
      } catch (_) {
        // 状态查询失败不覆盖操作结果。
      }
    }
  }

  // --- 自动刷新 -----------------------------------------------------------

  void startAutoRefresh() {
    if (!autoRefresh) return;
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 7), (_) {
      unawaited(_autoTick());
    });
  }

  void stopAutoRefresh() {
    _timer?.cancel();
    _timer = null;
  }

  Future<void> _autoTick() async {
    if (_disposed || _ticking || busy || vmAction != null) return;
    if (install == null) return;
    _ticking = true;
    try {
      final list = await service.listVms(install: install);
      var changed = list.length != vms.length;
      for (var index = 0; index < list.length && !changed; index++) {
        if (index >= vms.length ||
            list[index].vmxPath != vms[index].vmxPath ||
            list[index].state != vms[index].state) {
          changed = true;
        }
      }
      vms = list;
      _tickCount++;
      if (_tickCount % 2 == 0) {
        await captureScreenshots();
      }
      if (changed) notifyListeners();
    } catch (error) {
      Log('VMware 轮询失败: $error');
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

  Future<void> _run(String title, Future<void> Function() action) async {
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
      await refresh();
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
    VmwareVmInfo vm,
    String title,
    Future<void> Function() action,
  ) async {
    if (busy || vmAction != null) return;
    vmAction = vm.name;
    lastError = null;
    notice = null;
    log = const [];
    logRunning = true;
    logFailed = false;
    logTitle = '$title · ${vm.name}';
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
Future<bool> runVmwareAction(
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
