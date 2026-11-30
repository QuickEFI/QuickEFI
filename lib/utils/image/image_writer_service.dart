import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:quickefi/utils/device_util.dart';
import 'package:quickefi/utils/image/usb_disk_service.dart';
import 'package:quickefi/utils/log/log.dart';
import 'package:quickefi/utils/storage/partition_service.dart';

class ImageWriteException implements Exception {
  const ImageWriteException(this.message);

  final String message;

  @override
  String toString() => message;
}

class ImageWriteProgress {
  const ImageWriteProgress({
    required this.written,
    required this.total,
    required this.stage,
  });

  final int written;
  final int total;
  final String stage;

  double? get fraction => total > 0 ? written / total : null;

  String get speedText {
    final mb = written / (1024 * 1024);
    return '${mb.toStringAsFixed(0)} MB';
  }
}

/// 把镜像写入整盘 USB 设备。
///
/// 危险操作：调用方必须先做二次确认，并保证目标是可移动磁盘。
class ImageWriterService {
  const ImageWriterService._();

  static bool get canWriteRaw => Device.isWindows || Device.isMacOS;

  static String get _powershell {
    final systemRoot = Platform.environment['SystemRoot'] ?? r'C:\Windows';
    return p.join(
      systemRoot,
      'System32',
      'WindowsPowerShell',
      'v1.0',
      'powershell.exe',
    );
  }

  static Future<bool> isElevated() => PartitionService.isElevated();

  /// 把 DMG 转成可写入的原始镜像；返回转换后的文件。
  ///
  /// Windows 需要 `dmg2img.exe`（放在程序目录或 PATH）；
  /// macOS 使用系统自带 `hdiutil`。
  static Future<File> convertDmgToRaw(
    File dmg, {
    void Function(String message)? onStage,
  }) async {
    final targetPath = p.join(
      p.dirname(dmg.path),
      '${p.basenameWithoutExtension(dmg.path)}.raw.img',
    );
    final target = File(targetPath);
    if (await target.exists()) return target;

    if (Device.isWindows) {
      final tool = await _findDmg2Img();
      if (tool == null) {
        throw const ImageWriteException(
          '缺少 dmg2img.exe：请把它放到程序目录（或加入 PATH）后再写入 DMG，'
          '也可以先自行转换为 .img / .iso。',
        );
      }
      onStage?.call('正在用 dmg2img 转换 DMG…');
      final result = await Process.run(
        tool,
        [dmg.path, target.path],
      );
      if (result.exitCode != 0 || !await target.exists()) {
        throw ImageWriteException(
          'DMG 转换失败：${result.stderr.toString().trim()}',
        );
      }
      return target;
    }

    if (Device.isMacOS) {
      onStage?.call('正在用 hdiutil 转换 DMG…');
      final outputBase = p.join(
        p.dirname(dmg.path),
        p.basenameWithoutExtension(dmg.path),
      );
      final result = await Process.run(
        'hdiutil',
        ['convert', '-format', 'UDRW', '-o', outputBase, dmg.path],
      );
      final converted = File('$outputBase.dmg');
      if (result.exitCode != 0 || !await converted.exists()) {
        throw ImageWriteException(
          'hdiutil 转换失败：${result.stderr.toString().trim()}',
        );
      }
      return converted;
    }

    throw const ImageWriteException('当前系统不支持 DMG 转换');
  }

  static Future<String?> _findDmg2Img() async {
    final exeDir = File(Platform.resolvedExecutable).parent.path;
    for (final candidate in [
      p.join(exeDir, 'dmg2img.exe'),
      p.join(exeDir, 'tools', 'dmg2img.exe'),
      p.join(Directory.current.path, 'dmg2img.exe'),
    ]) {
      if (File(candidate).existsSync()) return candidate;
    }
    try {
      final result = await Process.run('where', ['dmg2img.exe']);
      if (result.exitCode == 0) {
        final first = result.stdout.toString().split(RegExp(r'\r?\n')).first;
        if (first.trim().isNotEmpty) return first.trim();
      }
    } catch (_) {}
    return null;
  }

  /// 写入原始镜像（.img / .iso / .cdr / 已转换的 DMG）。
  static Future<void> writeRaw({
    required File image,
    required UsbDisk disk,
    required void Function(ImageWriteProgress progress) onProgress,
    bool Function()? isCancelled,
  }) async {
    if (!UsbDisk.isWritable(
      systemDisk: disk.systemDisk,
      sizeBytes: disk.sizeBytes,
      busType: disk.busType,
    )) {
      throw const ImageWriteException('目标不是可写的 USB 磁盘');
    }
    if (disk.sizeBytes > 0 && await image.length() > disk.sizeBytes) {
      throw const ImageWriteException('镜像大于目标磁盘容量');
    }

    if (Device.isWindows) {
      await _writeWindows(
        image: image,
        disk: disk,
        onProgress: onProgress,
        isCancelled: isCancelled,
      );
      return;
    }
    if (Device.isMacOS) {
      await _writeMacOS(
        image: image,
        disk: disk,
        onProgress: onProgress,
        isCancelled: isCancelled,
      );
      return;
    }
    throw const ImageWriteException('当前系统不支持写入');
  }

  static Future<void> _writeWindows({
    required File image,
    required UsbDisk disk,
    required void Function(ImageWriteProgress progress) onProgress,
    bool Function()? isCancelled,
  }) async {
    if (!await isElevated()) {
      throw const ImageWriteException('需要管理员权限才能写入磁盘');
    }

    onProgress(
      ImageWriteProgress(
          written: 0, total: await image.length(), stage: '正在清理目标磁盘…'),
    );
    final clean = await Process.run(_powershell, [
      '-NoLogo',
      '-NoProfile',
      '-NonInteractive',
      '-ExecutionPolicy',
      'Bypass',
      '-Command',
      'Clear-Disk -Number ${disk.number} -RemoveData -RemoveOEM '
          '-Confirm:\$false -ErrorAction SilentlyContinue; exit 0',
    ]);
    if (clean.exitCode != 0) {
      Log('清理磁盘返回 ${clean.exitCode}: ${clean.stderr}');
    }

    final total = await image.length();
    RandomAccessFile? handle;
    try {
      handle = File(r'\\.\PhysicalDrive${disk.number}').openSync(
        mode: FileMode.writeOnly,
      );
      final input = image.openSync();
      try {
        const chunkSize = 4 * 1024 * 1024;
        var written = 0;
        while (true) {
          if (isCancelled?.call() == true) {
            throw const ImageWriteException('已取消写入');
          }
          final chunk = input.readSync(chunkSize);
          if (chunk.isEmpty) break;
          handle.writeFromSync(chunk);
          written += chunk.length;
          onProgress(
            ImageWriteProgress(
              written: written,
              total: total,
              stage: '正在写入…',
            ),
          );
        }
        handle.flushSync();
      } finally {
        input.closeSync();
      }
    } on ImageWriteException {
      rethrow;
    } catch (error) {
      throw ImageWriteException('写入失败：$error');
    } finally {
      try {
        handle?.closeSync();
      } catch (_) {}
    }
  }

  static Future<void> _writeMacOS({
    required File image,
    required UsbDisk disk,
    required void Function(ImageWriteProgress progress) onProgress,
    bool Function()? isCancelled,
  }) async {
    final device = disk.devicePath.replaceFirst('/dev/', '/dev/r');
    onProgress(
      ImageWriteProgress(
        written: 0,
        total: await image.length(),
        stage: '正在卸载磁盘…',
      ),
    );
    await Process.run('diskutil', ['unmountDisk', 'force', disk.devicePath]);
    onProgress(
      ImageWriteProgress(
        written: 0,
        total: await image.length(),
        stage: '正在写入（可能需要数分钟）…',
      ),
    );
    final process = await Process.start(
      'sudo',
      ['-n', 'dd', 'if=${image.path}', 'of=$device', 'bs=4m'],
    );
    final stderrBuffer = StringBuffer();
    process.stderr
        .listen((data) => stderrBuffer.write(String.fromCharCodes(data)));
    final exitCode = await process.exitCode;
    if (isCancelled?.call() == true) {
      process.kill();
      throw const ImageWriteException('已取消写入');
    }
    if (exitCode != 0) {
      throw ImageWriteException(
        'dd 写入失败（需要 sudo 权限）：${stderrBuffer.toString().trim()}',
      );
    }
    onProgress(
      ImageWriteProgress(
        written: await image.length(),
        total: await image.length(),
        stage: '写入完成',
      ),
    );
    await Process.run('sync', const []);
  }
}
