import 'dart:io';

import 'package:archive/archive.dart';
import 'package:path/path.dart' as p;

/// 与 UI/网络无关的 Kext 包处理，便于独立测试。
class KextPackageTools {
  const KextPackageTools._();

  static Future<void> extractZip(File zipFile, Directory target) async {
    final archive = ZipDecoder().decodeBytes(await zipFile.readAsBytes());
    await target.create(recursive: true);
    for (final entry in archive) {
      if (entry.name.startsWith('__MACOSX')) continue;
      final outputPath = safeOutputPath(target.path, entry.name);
      if (outputPath == null) continue;

      if (entry.isFile) {
        final file = File(outputPath);
        await file.parent.create(recursive: true);
        await file.writeAsBytes(entry.content, flush: true);
      } else {
        await Directory(outputPath).create(recursive: true);
      }
    }
  }

  static String? safeOutputPath(String root, String entryName) {
    final normalized = p.normalize(entryName.replaceAll('\\', '/'));
    if (p.isAbsolute(normalized) ||
        normalized == '..' ||
        normalized.startsWith('../')) {
      return null;
    }
    final output = p.normalize(p.join(root, normalized));
    final rootNormalized = p.normalize(root);
    if (!p.isWithin(rootNormalized, output) && output != rootNormalized) {
      return null;
    }
    return output;
  }

  /// 在解压目录中查找目标 Kext；优先顶层 Bundle，嵌套插件作为兜底。
  static Map<String, Directory> collectKextDirectories(
    List<Directory> roots,
    List<String> bundles,
  ) {
    final wanted = bundles.map((bundle) => '$bundle.kext').toSet();
    final candidates = <String, List<Directory>>{};

    for (final root in roots) {
      if (!root.existsSync()) continue;
      for (final entity in root.listSync(recursive: true)) {
        if (entity is! Directory) continue;
        final name = p.basename(entity.path);
        if (!wanted.contains(name)) continue;
        candidates.putIfAbsent(name, () => []).add(entity);
      }
    }

    final result = <String, Directory>{};
    for (final bundle in bundles) {
      final list = candidates['$bundle.kext'];
      if (list == null || list.isEmpty) continue;
      list.sort((a, b) {
        final aNested = a.path.contains(
          '${p.separator}Contents${p.separator}',
        );
        final bNested = b.path.contains(
          '${p.separator}Contents${p.separator}',
        );
        if (aNested == bNested) {
          return a.path.length.compareTo(b.path.length);
        }
        return aNested ? 1 : -1;
      });
      result[bundle] = list.first;
    }
    return result;
  }

  /// 把 Kext Bundle 重新打包为 EFI/OC/Kexts 可直接解压的 zip：
  /// 压缩包根目录必须保留 `Bundle.kext/`。
  static Future<void> zipKextDirectory(
    Directory directory,
    String bundle,
    String outputPath,
  ) async {
    final archive = Archive();
    final files = directory
        .listSync(recursive: true)
        .whereType<File>()
        .toList();
    for (final file in files) {
      final relative = p
          .relative(file.path, from: directory.path)
          .replaceAll('\\', '/');
      final bytes = await file.readAsBytes();
      archive.addFile(
        ArchiveFile('$bundle.kext/$relative', bytes.length, bytes),
      );
    }
    final data = ZipEncoder().encode(archive);
    final output = File(outputPath);
    await output.parent.create(recursive: true);
    await output.writeAsBytes(data, flush: true);
  }
}
