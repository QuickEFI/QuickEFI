import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:quickefi/utils/image/image_download_service.dart';
import 'package:quickefi/utils/image/image_writer_service.dart';
import 'package:quickefi/utils/image/media_library_service.dart';

enum ImageConvertFormat {
  iso('ISO', '可直接给虚拟机/写盘工具使用'),
  cdr('CDR', 'macOS 的 DVD/CD 母盘格式'),
  img('IMG', 'DMG 还原出的裸磁盘镜像');

  const ImageConvertFormat(this.label, this.description);

  final String label;
  final String description;
}

/// 本地镜像格式转换：尽量使用系统自带工具。
class ImageConvertService {
  const ImageConvertService._();

  static List<ImageConvertFormat> targetsFor(LibraryMediaEntry entry) {
    final format = entry.format.toLowerCase();
    if (format == 'dmg') {
      if (Platform.isMacOS) {
        return const [ImageConvertFormat.iso, ImageConvertFormat.cdr];
      }
      if (Platform.isWindows) return const [ImageConvertFormat.img];
      return const [];
    }
    if (format == 'iso') return const [ImageConvertFormat.cdr];
    if (format == 'cdr') return const [ImageConvertFormat.iso];
    return const [];
  }

  static Future<File> convert(
    LibraryMediaEntry entry,
    ImageConvertFormat target, {
    void Function(String stage)? onStage,
  }) async {
    final source = File(entry.path);
    if (!await source.exists()) {
      throw StateError('源镜像不存在');
    }
    final folder = Directory(
      p.join((await ImageDownloadService.root()).path, 'converted'),
    );
    await folder.create(recursive: true);
    final base = p.basenameWithoutExtension(source.path);
    final output = File(_uniquePath(folder.path, base, target));

    switch (target) {
      case ImageConvertFormat.iso:
        if (entry.format.toLowerCase() == 'cdr') {
          onStage?.call('正在复制 CDR 为 ISO…');
          await source.copy(output.path);
          return output;
        }
        if (!Platform.isMacOS) {
          throw StateError('当前平台需要 hdiutil 才能把 DMG 转换为 ISO');
        }
        onStage?.call('正在用 hdiutil 转换为 ISO…');
        await _hdiutil(source, output, onStage);
        return output;
      case ImageConvertFormat.cdr:
        if (entry.format.toLowerCase() == 'iso') {
          onStage?.call('正在复制 ISO 为 CDR…');
          await source.copy(output.path);
          return output;
        }
        if (!Platform.isMacOS) {
          throw StateError('当前平台需要 hdiutil 才能转换为 CDR');
        }
        onStage?.call('正在用 hdiutil 转换为 CDR…');
        await _hdiutil(source, output, onStage);
        return output;
      case ImageConvertFormat.img:
        onStage?.call('正在用 dmg2img 还原 DMG…');
        final raw = await ImageWriterService.convertDmgToRaw(
          source,
          onStage: onStage,
        );
        await raw.copy(output.path);
        return output;
    }
  }

  static Future<void> _hdiutil(
    File source,
    File output,
    void Function(String stage)? onStage,
  ) async {
    final tempBase = '${output.path}.converting';
    final result = await Process.run(
      'hdiutil',
      ['convert', '-format', 'UDTO', '-o', tempBase, source.path],
    );
    if (result.exitCode != 0) {
      throw StateError('hdiutil 转换失败：${result.stderr.toString().trim()}');
    }
    final produced = File('$tempBase.cdr');
    if (!await produced.exists()) {
      throw StateError('hdiutil 未生成输出文件');
    }
    await produced.copy(output.path);
    await produced.delete();
    onStage?.call('转换完成');
  }

  static String _uniquePath(
    String folder,
    String base,
    ImageConvertFormat target,
  ) {
    var name = '$base.${target.name}';
    var index = 1;
    while (File(p.join(folder, name)).existsSync()) {
      name = '$base-${index++}.${target.name}';
    }
    return p.join(folder, name);
  }
}
