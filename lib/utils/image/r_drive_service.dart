import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:rapidefi/utils/device_util.dart';
import 'package:rapidefi/utils/image/usb_disk_service.dart';
import 'package:rapidefi/utils/log/log.dart';

/// R-Drive Image（.rdr）写入支持。
///
/// RDR 是 R-TT 的商业格式，只有本机安装了 R-Drive Image 才能还原。
/// 这里调用其命令行 `r-driveimagecl restore`，并保留失败输出供用户排查。
class RDriveService {
  const RDriveService._();

  static bool get isSupported => Device.isWindows;

  static Future<String?> findExecutable() async {
    if (!isSupported) return null;
    final candidates = <String>[
      r'C:\Program Files\R-Drive Image\r-driveimagecl.exe',
      r'C:\Program Files (x86)\R-Drive Image\r-driveimagecl.exe',
      r'C:\Program Files\R-TT\R-Drive Image\r-driveimagecl.exe',
      r'C:\Program Files (x86)\R-TT\R-Drive Image\r-driveimagecl.exe',
    ];
    for (final path in candidates) {
      if (File(path).existsSync()) return path;
    }
    for (final root in const [
      r'C:\Program Files',
      r'C:\Program Files (x86)',
    ]) {
      final dir = Directory(root);
      if (!dir.existsSync()) continue;
      for (final entity in dir.listSync()) {
        if (entity is! Directory) continue;
        if (!p.basename(entity.path).toLowerCase().contains('r-drive')) {
          continue;
        }
        final exe = File(p.join(entity.path, 'r-driveimagecl.exe'));
        if (exe.existsSync()) return exe.path;
        final nested = Directory(entity.path)
            .listSync()
            .whereType<Directory>()
            .where((item) =>
                p.basename(item.path).toLowerCase().contains('r-drive'))
            .toList();
        for (final inner in nested) {
          final innerExe = File(p.join(inner.path, 'r-driveimagecl.exe'));
          if (innerExe.existsSync()) return innerExe.path;
        }
      }
    }
    return null;
  }

  /// 还原 .rdr 到整盘。
  ///
  /// [sourcePartition] 形如 `1:1`（镜像内第 1 块磁盘的第 1 个分区），
  /// 具体取值可用 `r-driveimagecl list` 或 R-Drive Image 查看。
  static Future<void> restore({
    required String imagePath,
    required UsbDisk disk,
    required String sourcePartition,
  }) async {
    final exe = await findExecutable();
    if (exe == null) {
      throw const RDriveNotInstalledException();
    }
    if (!UsbDisk.isWritable(
      systemDisk: disk.systemDisk,
      sizeBytes: disk.sizeBytes,
      busType: disk.busType,
    )) {
      throw Exception('目标不是可写的 USB 磁盘');
    }
    final args = <String>[
      '/a',
      '/o',
      'restore',
      '-s=$sourcePartition',
      '-d=${disk.number}',
      '-a=$imagePath',
    ];
    Log('R-Drive restore: $exe ${args.join(' ')}');
    final result = await Process.run(exe, args);
    if (result.exitCode != 0) {
      throw Exception(
        'R-Drive 还原失败（退出码 ${result.exitCode}）：'
        '${result.stderr.toString().trim().isEmpty ? result.stdout.toString().trim() : result.stderr.toString().trim()}',
      );
    }
  }

  /// 直接打开 R-Drive Image 图形界面（找不到命令行时的后备）。
  static Future<bool> launchGui() async {
    if (!isSupported) return false;
    for (final path in const [
      r'C:\Program Files\R-Drive Image\r-driveimage.exe',
      r'C:\Program Files (x86)\R-Drive Image\r-driveimage.exe',
    ]) {
      if (File(path).existsSync()) {
        await Process.start(path, const [], mode: ProcessStartMode.detached);
        return true;
      }
    }
    return false;
  }
}

class RDriveNotInstalledException implements Exception {
  const RDriveNotInstalledException();

  @override
  String toString() => '未找到 R-Drive Image 命令行（r-driveimagecl.exe）。'
      '请先安装 R-Drive Image，或改用 iso/img 镜像写入。';
}
