import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_acrylic/flutter_acrylic.dart';
import 'package:path/path.dart' as p;
import 'package:quickefi/application/app.dart';
import 'package:quickefi/utils/app_info.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:quickefi/utils/app_paths.dart';
import 'package:quickefi/utils/log/log.dart';
import 'package:quickefi/utils/platform/elevation_service.dart';
import 'package:quickefi/utils/platform/quickefi_path_provider.dart';
import 'package:quickefi/utils/hardware/hardware_info.dart';
import 'package:quickefi/utils/mcp/mcp_server_service.dart';
import 'package:quickefi/utils/update/oc_version_notifier.dart';
import 'package:quickefi/utils/update/runtime_asset_store.dart';
import 'package:quickefi/utils/window_layout.dart';
import 'package:screen_retriever/screen_retriever.dart';
import 'package:sp_util/sp_util.dart';
import 'package:window_manager/window_manager.dart';
import 'utils/constant.dart';
import 'utils/device_util.dart';
import 'utils/file_util.dart';
import 'utils/theme.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await _bootstrap();
  runApp(const QuickEFIApp());
}

Future<void> _bootstrap() async {
  await AppPaths.migrateOnce();
  await _logElevationState();
  if (Device.isDesktop) {
    PathProviderPlatform.instance = QuickEfiPathProvider();
  }
  await SpUtil.getInstance();
  await _initializeRuntimeAssets();
  await _cacheAppVersions();
  await _restoreGuideTheme();
  await _restoreMcpServer();
  await _configurePlatformWindow();
  _configureAndroidSystemUi();
}

/// 记录启动时的权限状态，便于排查特权操作失败。
Future<void> _logElevationState() async {
  if (!Device.isWindows) return;
  final elevated = await ElevationService.isElevated();
  Log('管理员权限: ${elevated ? '已启用' : '未启用'}');
}

Future<void> _initializeRuntimeAssets() async {
  try {
    await RuntimeAssetStore.instance.loadFromRoot(
      p.join(await AppPaths.root(), 'runtime_assets'),
    );
  } catch (_) {
    // 资源覆盖层不可用时继续使用内置资源。
  }
}

Future<void> _restoreGuideTheme() async {
  try {
    await appGuideSession.restoreTheme();
  } catch (_) {
    // 主题恢复失败不影响启动。
  }
}

/// 按上次保存的开关恢复本地 MCP 服务；端口占用等失败不阻塞启动。
Future<void> _restoreMcpServer() async {
  try {
    await McpServerService.instance.restore();
  } catch (_) {
    // 失败状态会在设置页展示，并提供手动重试。
  }
}

Future<void> _cacheAppVersions() async {
  final appVersion = await AppInfo.version;
  SpUtil.putString(Constant.appVersionKey, appVersion);

  final ocVersion = await FileUtils.getOCVerion();
  SpUtil.putString(Constant.openCoreVersionKey, ocVersion);
  openCoreVersionNotifier.value = ocVersion;
}

Future<void> _configurePlatformWindow() async {
  if (!Device.isDesktop) return;

  HardwareInfo.prefetch();
  await windowManager.ensureInitialized();
  await _initializeWindowEffect();

  final size = await _resolveWindowSize();

  final windowOptions = WindowOptions(
    title: Constant.appName,
    size: size,
    center: true,
    minimumSize: computeMinimumWindowSize(size),
    skipTaskbar: false,
    titleBarStyle: TitleBarStyle.hidden,
    windowButtonVisibility: false,
  );
  windowManager.waitUntilReadyToShow(windowOptions, () async {
    await windowManager.show();
    await windowManager.focus();
    await _applySavedWindowEffect();
  });
}

/// 透明效果需要先初始化 DWM 扩展。
Future<void> _initializeWindowEffect() async {
  try {
    await Window.initialize();
  } catch (_) {
    // 平台不支持时忽略。
  }
}

/// 启动时恢复窗口材质。
///
/// Windows 11 22H2 起的 DWM 亚克力只在窗口第一次合成时采样壁纸，运行中
/// 切换材质会退化成纯灰色，所以这里必须在 [runApp] 之前把材质建立好；
/// 即使透明开关是关闭的，也由 [AppTheme.applyWindowMaterial] 保持材质常开，
/// 界面层是否半透明由主题单独决定。
Future<void> _applySavedWindowEffect() async {
  final enabled =
      SpUtil.getBool(Constant.acrylicEnabled, defValue: false) ?? false;
  // 亚克力底色跟随保存的主题：深色模式下必须让系统使用深色模糊，
  // 否则深色界面的浅色文字会落在亮色毛玻璃上。
  final modeName =
      SpUtil.getString(Constant.themeMode, defValue: ThemeMode.system.name) ??
          ThemeMode.system.name;
  final systemDark =
      WidgetsBinding.instance.platformDispatcher.platformBrightness ==
          Brightness.dark;
  final dark = modeName == ThemeMode.dark.name ||
      (modeName == ThemeMode.system.name && systemDark);
  await AppTheme.applyWindowMaterial(enabled: enabled, dark: dark);
}

/// 优先用主屏工作区（含任务栏位置）计算，取不到时退回设计尺寸。
Future<Size> _resolveWindowSize() async {
  try {
    final display = await screenRetriever.getPrimaryDisplay();
    final workArea = display.visibleSize ?? display.size;
    return computeWindowSize(workArea);
  } catch (_) {
    return kDesignWindowSize;
  }
}

void _configureAndroidSystemUi() {
  if (!Device.isAndroid) return;
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(statusBarColor: Colors.transparent),
  );
}
