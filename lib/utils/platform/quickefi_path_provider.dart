import 'dart:io';

import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:quickefi/utils/app_paths.dart';

/// 把 path_provider 的桌面目录统一指向 QuickEFI 数据根目录。
///
/// `shared_preferences` 等插件内部也会调用 path_provider，因此设置本实现后
/// 设置文件同样落到 `%APPDATA%\Quickefi` / `~/.quickefi`。
class QuickEfiPathProvider extends PathProviderPlatform {
  @override
  Future<String?> getTemporaryPath() async => Directory.systemTemp.path;

  @override
  Future<String?> getApplicationSupportPath() => AppPaths.root();

  @override
  Future<String?> getApplicationDocumentsPath() => AppPaths.root();

  @override
  Future<String?> getApplicationCachePath() => AppPaths.sub('cache');

  @override
  Future<String?> getLibraryPath() => AppPaths.root();

  @override
  Future<String?> getDownloadsPath() => AppPaths.sub('downloads');

  @override
  Future<String?> getExternalStoragePath() => AppPaths.root();

  @override
  Future<List<String>?> getExternalCachePaths() async => [await AppPaths.sub('cache')];

  @override
  Future<List<String>?> getExternalStoragePaths({
    StorageDirectory? type,
  }) async =>
      [await AppPaths.root()];
}
