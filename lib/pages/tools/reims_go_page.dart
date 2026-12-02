import 'dart:async';

import 'package:flutter/material.dart';
import 'package:oktoast/oktoast.dart';
import 'package:quickefi/pages/shared/widgets/app_frame.dart';
import 'package:quickefi/pages/shared/widgets/app_tabs.dart';
import 'package:quickefi/pages/shared/widgets/app_ui.dart';
import 'package:quickefi/pages/tools/reims_go_about_tab.dart';
import 'package:quickefi/pages/tools/reims_go_images_tab.dart';
import 'package:quickefi/pages/tools/reims_go_install_tab.dart';
import 'package:quickefi/utils/app_design.dart';
import 'package:quickefi/utils/reims/reims_go_service.dart';

/// Reims-Go 页面：镜像管理、安装部署、项目介绍。
class ReimsGoPage extends StatefulWidget {
  const ReimsGoPage({super.key, this.controller});

  /// 测试或嵌入时可注入现成状态；为空时页面自行创建。
  final ReimsGoController? controller;

  @override
  State<ReimsGoPage> createState() => _ReimsGoPageState();
}

class _ReimsGoPageState extends State<ReimsGoPage>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 3, vsync: this);
  late final bool _ownsController = widget.controller == null;
  late final ReimsGoController _controller =
      widget.controller ?? ReimsGoController();

  @override
  void initState() {
    super.initState();
    _controller.refresh();
  }

  @override
  void dispose() {
    _tabs.dispose();
    if (_ownsController) _controller.dispose();
    super.dispose();
  }

  void _openInstallTab() {
    _tabs.animateTo(1);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _controller,
      builder: (context, _) {
        final ready = _controller.ready;
        return AppPageShell(
          title: 'Reims-Go',
          icon: Icons.desktop_windows_rounded,
          trailing: AppPill(
            ready ? '组件已就绪' : '未安装组件',
            tone: ready ? AppTone.success : AppTone.warning,
            icon: ready ? Icons.check_circle_outline : Icons.info_outline,
          ),
          tabs: AppTabs(
            controller: _tabs,
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.pageGutter,
            ),
            tabs: const [
              Tab(text: '镜像管理'),
              Tab(text: '安装部署'),
              Tab(text: '关于 Reims-Go'),
            ],
          ),
          body: TabBarView(
            controller: _tabs,
            children: [
              ReimsGoImagesTab(
                controller: _controller,
                onOpenInstall: _openInstallTab,
              ),
              ReimsGoInstallTab(controller: _controller),
              const ReimsGoAboutTab(),
            ],
          ),
        );
      },
    );
  }
}

/// Reims-Go 页面状态：客户端、运行时、镜像与环境检查。
class ReimsGoController extends ChangeNotifier {
  ReimsGoController({ReimsGoService? service})
      : service = service ?? ReimsGoService.instance;

  final ReimsGoService service;

  bool loading = true;
  bool _refreshing = false;

  String? clientVersion;
  List<ReimsInstalledRuntime> runtimes = const [];
  List<ReimsVmInfo> vms = const [];

  ReimsDoctorReport? doctor;
  bool checkingDoctor = false;

  List<ReimsRuntimeRelease> availableRuntimes = const [];
  bool loadingAvailable = false;

  /// 是否已经尝试读取过在线版本（用于区分「还没读」和「确实没有」）。
  bool availableLoaded = false;
  bool alphaChannel = false;

  String? latestTag;
  bool checkingUpdate = false;

  ReimsDownloadMirror mirror = ReimsDownloadMirror.options.first;

  bool busy = false;
  String? busyLabel;
  String? vmAction;
  String? lastError;
  String? notice;
  String? log;
  double? progress;

  /// 客户端下载 / 运行时安装中，用于只在对应卡片显示进度。
  bool clientInstalling = false;
  bool runtimeInstalling = false;

  /// 单独记录列表读取失败，避免整页只显示一个错误。
  String? runtimeError;
  String? vmError;

  bool get hasClient => service.isClientInstalled;
  bool get hasRuntime => runtimes.isNotEmpty;
  bool get ready => hasClient && hasRuntime;
  bool get hasCustomExe => !service.usesManagedExe;

  bool get hasActiveRuntime => runtimes.any((runtime) => runtime.active);

  bool _disposed = false;

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  @override
  void notifyListeners() {
    if (_disposed) return;
    super.notifyListeners();
  }

  Future<void> refresh({bool includeDoctor = false}) async {
    if (_refreshing) return;
    _refreshing = true;
    loading = true;
    lastError = null;
    runtimeError = null;
    vmError = null;
    notifyListeners();
    try {
      if (!service.isClientInstalled) {
        clientVersion = null;
        runtimes = const [];
        vms = const [];
        return;
      }
      clientVersion = await service.clientVersion();
      try {
        runtimes = await service.installedRuntimes();
      } catch (error) {
        runtimes = const [];
        runtimeError = '$error';
      }
      try {
        vms = _sortVms(await service.listVms());
      } catch (error) {
        vms = const [];
        vmError = '$error';
      }
      if (includeDoctor) {
        doctor = await service.doctor();
      }
    } catch (error) {
      lastError = '$error';
    } finally {
      loading = false;
      _refreshing = false;
      notifyListeners();
    }
  }

  List<ReimsVmInfo> _sortVms(List<ReimsVmInfo> items) {
    final sorted = [...items];
    sorted.sort((a, b) {
      if (a.isRunning != b.isRunning) return a.isRunning ? -1 : 1;
      return a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });
    return sorted;
  }

  Future<void> loadLatestRelease({bool refresh = false}) async {
    if (!hasClient) return;
    checkingUpdate = true;
    notifyListeners();
    try {
      final release = await service.latestRelease(refresh: refresh);
      latestTag = release.tag;
    } catch (error) {
      lastError = '$error';
    } finally {
      checkingUpdate = false;
      notifyListeners();
    }
  }

  Future<void> loadAvailableRuntimes() async {
    if (!hasClient || loadingAvailable) return;
    loadingAvailable = true;
    availableRuntimes = const [];
    availableLoaded = false;
    notifyListeners();
    try {
      availableRuntimes = await service.availableRuntimes(alpha: alphaChannel);
    } catch (error) {
      lastError = '$error';
    } finally {
      loadingAvailable = false;
      availableLoaded = true;
      notifyListeners();
    }
  }

  Future<void> setAlphaChannel(bool value) async {
    if (alphaChannel == value) return;
    alphaChannel = value;
    availableRuntimes = const [];
    availableLoaded = false;
    notifyListeners();
    await loadAvailableRuntimes();
  }

  Future<void> refreshDoctor() async {
    if (!hasClient || checkingDoctor) return;
    checkingDoctor = true;
    notifyListeners();
    try {
      doctor = await service.doctor();
    } catch (error) {
      lastError = '$error';
    } finally {
      checkingDoctor = false;
      notifyListeners();
    }
  }

  Future<void> installClient() async {
    clientInstalling = true;
    notifyListeners();
    try {
      await _run('下载并安装 Reims-Go 客户端', () async {
        final release = await service.latestRelease(refresh: true);
        latestTag = release.tag;
        final asset = ReimsGoService.pickClientAsset(release);
        if (asset == null) {
          throw const ReimsGoException('发布列表中没有 Windows x64 安装包');
        }
        await service.downloadClient(
          release: release,
          asset: asset,
          mirror: mirror,
          onProgress: (fraction, received, total) {
            progress = fraction;
            notice = total > 0
                ? '已下载 ${_formatBytes(received)} / ${_formatBytes(total)}'
                : '已下载 ${_formatBytes(received)}';
            notifyListeners();
          },
        );
      });
    } finally {
      clientInstalling = false;
      notifyListeners();
    }
  }

  Future<void> installRuntime({String? commit}) async {
    runtimeInstalling = true;
    notifyListeners();
    try {
      await _run('安装 QEMU 运行时', () async {
        await service.installRuntime(
          commit: commit,
          alpha: commit == null && alphaChannel,
          mirror: mirror,
          onLine: _handleLine,
        );
        doctor = null;
      }, includeDoctor: true);
      // 已安装状态变化，旧列表里的「已安装」标记需要重新读取。
      availableRuntimes = const [];
    } finally {
      runtimeInstalling = false;
      notifyListeners();
    }
  }

  void setMirror(ReimsDownloadMirror value) {
    mirror = value;
    notifyListeners();
  }

  Future<void> activateRuntime(String commit) async {
    await _run('切换活动运行时', () async {
      await service.activateRuntime(commit);
    });
  }

  Future<void> createVm({
    required String name,
    required String macos,
    required int cpus,
    required String memory,
    required String diskSize,
    required String guestLang,
    bool startAfterCreate = false,
  }) async {
    await _run('创建镜像', () async {
      await service.createVm(
        name: name,
        macos: macos,
        cpus: cpus,
        memory: memory,
        diskSize: diskSize,
        guestLang: guestLang,
        onLine: _handleLine,
      );
    });
    if (startAfterCreate) {
      await startVm(name);
    }
  }

  Future<void> startVm(String name) async {
    await _runVm(name, '启动镜像', () async {
      await service.startVm(name, onLine: _handleLine);
      await _pollVm(name, running: true);
    });
  }

  Future<void> stopVm(String name) async {
    await _runVm(name, '停止镜像', () async {
      await service.stopVm(name);
      await _pollVm(name, running: false);
    });
  }

  Future<void> suspendVm(String name) async {
    await _runVm(name, '挂起镜像', () async {
      await service.suspendVm(name);
    });
  }

  Future<void> resumeVm(String name) async {
    await _runVm(name, '恢复镜像', () async {
      await service.resumeVm(name);
      await _pollVm(name, running: true);
    });
  }

  Future<void> deleteVm(String name) async {
    await _runVm(name, '删除镜像', () async {
      await service.deleteVm(name);
    });
  }

  Future<void> applyDataRoot(String? path) async {
    await service.setDataRoot(path);
    runtimes = const [];
    vms = const [];
    availableRuntimes = const [];
    doctor = null;
    await refresh();
  }

  Future<void> applyExePath(String? path) async {
    await service.setExePath(path);
    runtimes = const [];
    vms = const [];
    clientVersion = null;
    await refresh();
  }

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
          notice = running ? '镜像已启动' : '镜像已停止';
          return;
        }
      } catch (_) {
        // 状态查询失败不覆盖启动/停止结果，下一轮继续。
      }
    }
    if (running) {
      notice = '启动命令已发出，但暂时未检测到运行状态，请稍后刷新。';
    }
  }

  Future<void> _run(
    String label,
    Future<void> Function() action, {
    bool includeDoctor = false,
  }) async {
    if (busy) return;
    busy = true;
    busyLabel = label;
    lastError = null;
    notice = null;
    log = null;
    progress = null;
    notifyListeners();
    try {
      await action();
      await refresh(includeDoctor: includeDoctor);
    } catch (error) {
      lastError = '$error';
      rethrow;
    } finally {
      busy = false;
      busyLabel = null;
      progress = null;
      notifyListeners();
    }
  }

  Future<void> _runVm(
    String name,
    String label,
    Future<void> Function() action,
  ) async {
    if (busy || vmAction != null) return;
    vmAction = name;
    lastError = null;
    notice = null;
    log = null;
    notifyListeners();
    try {
      await action();
      await refresh();
    } catch (error) {
      lastError = '$error';
      rethrow;
    } finally {
      vmAction = null;
      notifyListeners();
    }
  }

  void _handleLine(String line) {
    final next = '${log ?? ''}$line\n';
    log = next.length > 12000 ? next.substring(next.length - 12000) : next;
    final matches = RegExp(r'(\d+(?:\.\d+)?)\s*%').allMatches(line).toList();
    if (matches.isNotEmpty) {
      final value = double.tryParse(matches.last.group(1) ?? '');
      if (value != null) progress = (value / 100).clamp(0, 1);
    }
    notifyListeners();
  }

  static String _formatBytes(int bytes) {
    if (bytes <= 0) return '0 MB';
    final mb = bytes / (1024 * 1024);
    if (mb >= 1024) return '${(mb / 1024).toStringAsFixed(1)} GB';
    return '${mb.toStringAsFixed(0)} MB';
  }
}

/// 页面内统一处理动作异常并提示。
///
/// 返回是否执行成功，成功提示由调用方决定。
Future<bool> runReimsAction(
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
