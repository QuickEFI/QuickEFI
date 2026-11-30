import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:quickefi/application/app.dart';
import 'package:quickefi/utils/app_info.dart';
import 'package:quickefi/utils/hardware/hardware_info.dart';
import 'package:quickefi/utils/update/oc_version_notifier.dart';
import 'package:quickefi/utils/update/runtime_asset_store.dart';
import 'package:sp_util/sp_util.dart';
import 'package:window_manager/window_manager.dart';
import 'utils/constant.dart';
import 'utils/device_util.dart';
import 'utils/file_util.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await _bootstrap();
  runApp(const QuickEFIApp());
}

Future<void> _bootstrap() async {
  await SpUtil.getInstance();
  await _initializeRuntimeAssets();
  await _cacheAppVersions();
  await _restoreGuideTheme();
  await _configurePlatformWindow();
  _configureAndroidSystemUi();
}

Future<void> _initializeRuntimeAssets() async {
  try {
    final support = await getApplicationSupportDirectory();
    await RuntimeAssetStore.instance.loadFromRoot(
      p.join(support.path, 'runtime_assets'),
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

  const windowOptions = WindowOptions(
    title: Constant.appName,
    size: Size(1200, 720),
    center: true,
    minimumSize: Size(900, 600),
    skipTaskbar: false,
    titleBarStyle: TitleBarStyle.hidden,
    windowButtonVisibility: false,
  );
  windowManager.waitUntilReadyToShow(windowOptions, () async {
    await windowManager.show();
    await windowManager.focus();
  });
}

void _configureAndroidSystemUi() {
  if (!Device.isAndroid) return;
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(statusBarColor: Colors.transparent),
  );
}
