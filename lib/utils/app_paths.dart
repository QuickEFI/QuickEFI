import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// QuickEFI 用户数据根目录。
///
/// - Windows: `%APPDATA%\Quickefi`
/// - macOS / Linux: `~/.quickefi`
/// - 其它平台回退到 path_provider 的 application support。
class AppPaths {
  const AppPaths._();

  static String? _root;

  static String rootSync() {
    final cached = _root;
    if (cached != null) return cached;

    if (Platform.isWindows) {
      final appData = Platform.environment['APPDATA']?.trim() ?? '';
      if (appData.isNotEmpty) {
        _root = p.join(appData, 'Quickefi');
        return _root!;
      }
    }
    if (Platform.isMacOS || Platform.isLinux) {
      final home = Platform.environment['HOME']?.trim() ?? '';
      if (home.isNotEmpty) {
        _root = p.join(home, '.quickefi');
        return _root!;
      }
    }
    _root = p.join(Directory.systemTemp.path, 'quickefi');
    return _root!;
  }

  static Future<String> root() async {
    final path = rootSync();
    final directory = Directory(path);
    if (!await directory.exists()) {
      await directory.create(recursive: true);
    }
    return path;
  }

  static Future<String> sub(String name) async {
    final path = p.join(await root(), name);
    final directory = Directory(path);
    if (!await directory.exists()) {
      await directory.create(recursive: true);
    }
    return path;
  }

  /// 旧版本使用的 application support 目录，用于一次性迁移。
  static Future<String> legacySupportRoot() async {
    try {
      return (await getApplicationSupportDirectory()).path;
    } catch (_) {
      return '';
    }
  }

  /// 首次启动时把旧目录中的文件型数据移动到新根目录。
  ///
  /// SharedPreferences 由插件管理，仍在旧 support 目录；本方法只处理
  /// QuickEFI 自己创建的文件与下载缓存。
  static Future<void> migrateOnce() async {
    final marker = File(p.join(rootSync(), '.migrated_v1'));
    if (await marker.exists()) return;
    final legacy = await legacySupportRoot();
    if (legacy.isEmpty || p.equals(legacy, rootSync())) return;

    const names = <String>[
      'runtime_assets',
      'images',
      'oclp',
      'nvidia_driver',
      'themes',
      'guide_staging',
      'efi_backups',
      'history_config',
      'log',
      'tools',
    ];
    final oldPrefs = File(p.join(legacy, 'shared_preferences.json'));
    final newPrefs = File(p.join(rootSync(), 'shared_preferences.json'));
    if (await oldPrefs.exists() && !await newPrefs.exists()) {
      try {
        await oldPrefs.copy(newPrefs.path);
      } catch (_) {}
    }

    for (final name in names) {
      final source = Directory(p.join(legacy, name));
      if (!await source.exists()) continue;
      final target = Directory(p.join(await root(), name));
      if (await target.exists()) continue;
      try {
        await _moveDirectory(source, target);
      } catch (_) {
        // 迁移失败不阻塞启动，保留旧目录继续使用。
      }
    }
    await marker.parent.create(recursive: true);
    await marker.writeAsString('1', flush: true);
  }

  static Future<void> _moveDirectory(
    Directory source,
    Directory target,
  ) async {
    await target.parent.create(recursive: true);
    try {
      await source.rename(target.path);
    } on FileSystemException {
      await _copyDirectory(source, target);
      await source.delete(recursive: true);
    }
  }

  static Future<void> _copyDirectory(
    Directory source,
    Directory target,
  ) async {
    await target.create(recursive: true);
    await for (final entity in source.list(recursive: true)) {
      final relative = p.relative(entity.path, from: source.path);
      final destination = p.join(target.path, relative);
      if (entity is Directory) {
        await Directory(destination).create(recursive: true);
      } else if (entity is File) {
        await Directory(p.dirname(destination)).create(recursive: true);
        await entity.copy(destination);
      }
    }
  }
}
