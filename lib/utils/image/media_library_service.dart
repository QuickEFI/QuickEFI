import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:quickefi/utils/app_paths.dart';
import 'package:quickefi/utils/image/image_download_service.dart';

/// 镜像来源，用于在管理页区分是谁下载/导入的。
enum MediaLibrarySource {
  imageManager('镜像管理'),
  recovery('在线恢复'),
  vmware('VMware'),
  hyperv('Hyper-V'),
  stela('StelaMod'),
  reims('Reims-Go');

  const MediaLibrarySource(this.label);

  final String label;
}

/// 本地镜像库中的一项：文件或目录（REC / RDR 目录）。
class LibraryMediaEntry {
  const LibraryMediaEntry({
    required this.name,
    required this.path,
    required this.format,
    required this.size,
    required this.modified,
    required this.source,
    required this.isDirectory,
  });

  final String name;
  final String path;
  final String format;
  final int size;
  final DateTime modified;
  final MediaLibrarySource source;
  final bool isDirectory;

  String get sizeText => formatBytes(size);

  static String formatBytes(int bytes) {
    if (bytes <= 0) return '0 B';
    const units = ['B', 'KB', 'MB', 'GB', 'TB'];
    var value = bytes.toDouble();
    var unit = 0;
    while (value >= 1024 && unit < units.length - 1) {
      value /= 1024;
      unit++;
    }
    return '${value.toStringAsFixed(unit >= 3 ? 1 : 0)} ${units[unit]}';
  }
}

/// 汇总 QuickEFI 与各虚拟化平台目录里的本地镜像。
///
/// 所有平台共用同一份清单，删除/转换后各页面刷新即可看到。
class MediaLibraryService {
  const MediaLibraryService._();

  static const Set<String> _mediaExtensions = {
    '.pkg',
    '.dmg',
    '.iso',
    '.cdr',
    '.rdr',
    '.img',
    '.ipsw',
  };

  static Future<List<LibraryMediaEntry>> list() async {
    final imagesRoot = (await ImageDownloadService.root()).path;
    final roots = <String, MediaLibrarySource>{
      imagesRoot: MediaLibrarySource.imageManager,
      await AppPaths.sub('recovery'): MediaLibrarySource.recovery,
      await AppPaths.sub(p.join('vmware', 'media')): MediaLibrarySource.vmware,
      await AppPaths.sub(p.join('hyperv', 'media')): MediaLibrarySource.hyperv,
      await AppPaths.sub(p.join('stelamod', 'cache')): MediaLibrarySource.stela,
      for (final base in <String>[
        await AppPaths.sub(p.join('reims_go', 'data')),
        if (Platform.environment['APPDATA'] != null)
          p.join(Platform.environment['APPDATA']!, 'reims-go'),
      ])
        for (final sub in const ['reims-ctl/installers', 'installers'])
          p.join(base, sub): MediaLibrarySource.reims,
    };

    final entries = <LibraryMediaEntry>[];
    final coveredDirectories = <String>[];

    // REC 目录
    final recoveryRoot = Directory(roots.entries
        .firstWhere((entry) => entry.value == MediaLibrarySource.recovery)
        .key);
    if (await recoveryRoot.exists()) {
      await for (final entity in recoveryRoot.list()) {
        if (entity is Directory) {
          coveredDirectories.add(entity.path);
          final isBootDir =
              p.basename(entity.path) == 'com.apple.recovery.boot';
          final boot = Directory(
            p.join(entity.path, 'com.apple.recovery.boot'),
          );
          final hasBaseSystem = await File(
            p.join(entity.path, 'BaseSystem.dmg'),
          ).exists();
          if (!isBootDir && !hasBaseSystem && !await boot.exists()) {
            // 只下载了一半或已被其它平台移走的空目录，不当作可用镜像。
            continue;
          }
          entries.add(
            LibraryMediaEntry(
              name: p.basename(entity.path),
              path: entity.path,
              format: 'REC',
              size: await _directorySize(entity),
              modified: (await entity.stat()).modified,
              source: MediaLibrarySource.recovery,
              isDirectory: true,
            ),
          );
        }
      }
    }

    // RDR 分卷目录（解压后的 .rdr 在目录内）
    final rdrRoot = Directory(p.join(imagesRoot, 'rdr'));
    if (await rdrRoot.exists()) {
      await for (final entity in rdrRoot.list()) {
        if (entity is Directory) {
          coveredDirectories.add(entity.path);
          if (!await _containsRdr(entity)) {
            // 只有 rar 分卷、尚未解压出 .rdr 的不算可用恢复版。
            continue;
          }
          entries.add(
            LibraryMediaEntry(
              name: p.basename(entity.path),
              path: entity.path,
              format: 'RDR',
              size: await _directorySize(entity),
              modified: (await entity.stat()).modified,
              source: MediaLibrarySource.imageManager,
              isDirectory: true,
            ),
          );
        }
      }
    }

    for (final root in roots.entries) {
      final directory = Directory(root.key);
      if (!await directory.exists()) continue;
      await for (final entity in directory.list(recursive: true)) {
        if (entity is! File) continue;
        final extension = p.extension(entity.path).toLowerCase();
        if (!_mediaExtensions.contains(extension)) continue;
        if (coveredDirectories.any((path) => entity.path.startsWith(path))) {
          continue;
        }
        final stat = await entity.stat();
        entries.add(
          LibraryMediaEntry(
            name: p.basename(entity.path),
            path: entity.path,
            format: extension.replaceFirst('.', '').toUpperCase(),
            size: stat.size,
            modified: stat.modified,
            source: root.value,
            isDirectory: false,
          ),
        );
      }
    }

    entries.sort((a, b) => b.modified.compareTo(a.modified));
    return entries;
  }

  static Future<bool> _containsRdr(Directory directory) async {
    try {
      await for (final entity in directory.list(recursive: true)) {
        if (entity is File && entity.path.toLowerCase().endsWith('.rdr')) {
          return true;
        }
      }
    } catch (_) {}
    return false;
  }

  static Future<int> _directorySize(Directory directory) async {
    var total = 0;
    try {
      await for (final file in directory.list(recursive: true)) {
        if (file is File) total += await file.length();
      }
    } catch (_) {}
    return total;
  }

  static Future<void> delete(LibraryMediaEntry entry) async {
    if (entry.isDirectory) {
      final directory = Directory(entry.path);
      if (await directory.exists()) {
        await directory.delete(recursive: true);
      }
      return;
    }
    final file = File(entry.path);
    if (await file.exists()) await file.delete();
  }

  static Future<bool> reveal(LibraryMediaEntry entry) async {
    try {
      if (Platform.isWindows) {
        await Process.run('explorer.exe', ['/select,${entry.path}']);
        return true;
      }
      if (Platform.isMacOS) {
        await Process.run('open', ['-R', entry.path]);
        return true;
      }
      await Process.run('xdg-open', [p.dirname(entry.path)]);
      return true;
    } catch (_) {
      return false;
    }
  }
}
