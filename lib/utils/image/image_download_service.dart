import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:rapidefi/utils/image/image_market.dart';
import 'package:rapidefi/utils/update/update_http.dart';

class _DigestSink implements Sink<Digest> {
  Digest? value;

  @override
  void add(Digest data) => value = data;

  @override
  void close() {}
}

/// 镜像下载、校验与本地列表。
class ImageDownloadService {
  const ImageDownloadService._();

  static Future<Directory> root() async {
    final support = await getApplicationSupportDirectory();
    final dir = Directory(p.join(support.path, 'images'));
    await dir.create(recursive: true);
    return dir;
  }

  static Future<Directory> folderFor(ImageKind kind) async {
    final base = await root();
    final dir = Directory(p.join(base.path, kind.name));
    await dir.create(recursive: true);
    return dir;
  }

  /// 已下载镜像（按类型分目录）。
  static Future<List<File>> listDownloaded() async {
    final base = await root();
    final files = <File>[];
    for (final kind in ImageKind.values) {
      final dir = Directory(p.join(base.path, kind.name));
      if (!dir.existsSync()) continue;
      files.addAll(
        dir.listSync().whereType<File>().where((file) {
          final name = file.path.toLowerCase();
          return name.endsWith('.${kind.extension}') ||
              name.endsWith('.img') ||
              name.endsWith('.iso');
        }),
      );
    }
    files.sort(
      (a, b) => b.statSync().modified.compareTo(a.statSync().modified),
    );
    return files;
  }

  static Future<File> download(
    ImageMarketEntry entry, {
    void Function(double? fraction, int received, int total)? onProgress,
  }) async {
    final folder = await folderFor(entry.kind);
    final target = File(p.join(folder.path, entry.fileName));
    await UpdateHttp.download(
      entry.urls,
      target,
      onProgress: onProgress,
    );
    return target;
  }

  static Future<String> sha256Of(File file) async {
    final sink = _DigestSink();
    final input = sha256.startChunkedConversion(sink);
    await for (final chunk in file.openRead()) {
      input.add(chunk);
    }
    input.close();
    final digest = sink.value;
    return digest?.toString() ?? '';
  }

  /// 校验下载结果；索引未提供 sha256 时返回 true。
  static Future<bool> verify(File file, String expected) async {
    final target = expected.trim().toLowerCase();
    if (target.isEmpty) return true;
    final actual = await sha256Of(file);
    return actual.toLowerCase() == target;
  }

  /// 从扩展名推断类型（用于本地文件烧录）。
  static ImageKind kindOf(String path) {
    final lower = path.toLowerCase();
    if (lower.endsWith('.rdr')) return ImageKind.rdr;
    if (lower.endsWith('.cdr')) return ImageKind.cdr;
    if (lower.endsWith('.iso') || lower.endsWith('.img')) {
      return ImageKind.iso;
    }
    return ImageKind.dmg;
  }
}
