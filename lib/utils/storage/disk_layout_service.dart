import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:quickefi/utils/device_util.dart';
import 'package:quickefi/utils/log/log.dart';
import 'package:quickefi/utils/storage/partition_service.dart';

/// 离线安装盘的分区布局：FAT32（引导 + Recovery）+ ExFAT（安装包）。
class MacInstallLayout {
  const MacInstallLayout({required this.boot, required this.data});

  /// FAT32 分区，存放 OpenCore EFI 与 com.apple.recovery.boot。
  final DiskPartition boot;

  /// ExFAT 分区，存放 InstallAssistant.pkg。
  final DiskPartition data;

  String get bootPath => boot.mountPath;

  String get dataPath => data.mountPath;
}

class DiskLayoutException implements Exception {
  const DiskLayoutException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// 整盘重建分区（仅 Windows）。
///
/// 与 Dortania「UnPlugged」离线盘一致：GPT + 2GB FAT32 + 剩余容量 ExFAT。
/// 调用前必须已经拿到管理员权限，UI 层还要再做一次二次确认。
class DiskLayoutService {
  const DiskLayoutService._();

  static bool get isSupported => Device.isWindows;

  static Future<MacInstallLayout> createMacInstallLayout({
    required int diskNumber,
    int bootSizeMb = 2048,
    void Function(String stage)? onStage,
  }) async {
    if (!isSupported) {
      throw const DiskLayoutException('双分区离线盘目前只能在 Windows 上创建。');
    }
    if (!await PartitionService.isElevated()) {
      throw const DiskLayoutException('重建分区需要管理员权限。');
    }
    if (bootSizeMb < 512) {
      throw const DiskLayoutException('引导分区至少需要 512MB。');
    }

    onStage?.call('正在重建 GPT 分区表…');
    final script = StringBuffer()
      ..writeln('select disk $diskNumber')
      ..writeln('clean')
      ..writeln('convert gpt')
      ..writeln('create partition efi size=$bootSizeMb')
      ..writeln('format quick fs=fat32 label="OPENCORE"')
      ..writeln('assign')
      ..writeln('create partition primary')
      ..writeln('format quick fs=exfat label="UNPLUGGED" unit=1024')
      ..writeln('assign');

    final output = await _runDiskpart(script.toString());
    final lower = output.toLowerCase();
    if (lower.contains('error') ||
        lower.contains('失败') ||
        lower.contains('参数错误')) {
      throw DiskLayoutException('重建分区失败：${_tail(output)}');
    }

    onStage?.call('正在等待系统识别新分区…');
    return _locate(diskNumber);
  }

  static Future<String> _runDiskpart(String script) async {
    final temp = await Directory.systemTemp.createTemp('quickefi-diskpart');
    final file = File(p.join(temp.path, 'layout.txt'));
    try {
      await file.writeAsString(
        script.replaceAll('\r\n', '\n').replaceAll('\n', '\r\n'),
        flush: true,
      );
      final result = await Process.run('diskpart', ['/s', file.path]);
      final output = '${result.stdout}\n${result.stderr}'.trim();
      Log('diskpart layout:\n$output');
      if (result.exitCode != 0 && output.isEmpty) {
        throw DiskLayoutException('diskpart 退出码 ${result.exitCode}');
      }
      return output;
    } finally {
      try {
        await temp.delete(recursive: true);
      } catch (_) {}
    }
  }

  /// diskpart 结束后卷不会立刻出现，这里轮询到两个卷都可见为止。
  static Future<MacInstallLayout> _locate(int diskNumber) async {
    for (var attempt = 0; attempt < 15; attempt++) {
      final partitions = (await PartitionService.list(espOnly: false))
          .where((item) => item.diskNumber == diskNumber)
          .toList();
      DiskPartition? boot;
      DiskPartition? data;
      for (final partition in partitions) {
        final fs = partition.fileSystem.toUpperCase().replaceAll(' ', '');
        if (fs == 'FAT32' && boot == null) boot = partition;
        if ((fs == 'EXFAT' || fs == 'EX-FAT') && data == null) {
          data = partition;
        }
      }
      if (boot != null && data != null) {
        return MacInstallLayout(boot: boot, data: data);
      }
      await Future<void>.delayed(const Duration(milliseconds: 600));
    }
    throw const DiskLayoutException(
      '分区已创建，但系统没有在预期时间内挂载 FAT32 / ExFAT 卷，'
      '请拔插 U 盘后重试。',
    );
  }

  static String _tail(String output) {
    final text = output.trim();
    if (text.length <= 400) return text;
    return text.substring(text.length - 400);
  }
}
