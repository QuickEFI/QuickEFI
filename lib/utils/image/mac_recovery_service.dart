import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:quickefi/utils/app_paths.dart';
import 'package:quickefi/utils/file_util.dart';
import 'package:quickefi/utils/storage/partition_service.dart';

class MacRecoveryEntry {
  const MacRecoveryEntry({
    required this.label,
    required this.boardId,
    required this.mlb,
    required this.osType,
    required this.diagnostics,
  });

  final String label;
  final String boardId;
  final String mlb;
  final String osType;
  final bool diagnostics;

  String get displayLabel =>
      diagnostics ? '$label · 诊断' : '$label · ${osType == 'latest' ? '最新' : '默认'}';
}

/// 通过 OpenCore 自带 macrecovery.py 下载恢复镜像，并写入 FAT32/ESP 分区。
class MacRecoveryService {
  const MacRecoveryService._();

  static const String _scriptAsset =
      'assets/OpenCore/Utilities/macrecovery/macrecovery.py';
  static const String _urlsAsset =
      'assets/OpenCore/Utilities/macrecovery/recovery_urls.txt';

  static Future<List<MacRecoveryEntry>> loadEntries() async {
    final text = await rootBundle.loadString(_urlsAsset);
    final entries = <MacRecoveryEntry>[];
    String label = '';
    for (final raw in text.split(RegExp(r'\r?\n'))) {
      final line = raw.trim();
      if (line.isEmpty) continue;
      if (!line.startsWith('./macrecovery.py')) {
        if (!line.startsWith('-') && !line.startsWith('Usage')) {
          label = line.replaceAll(':', '').trim();
        }
        continue;
      }
      final board = _argValue(line, '-b');
      final mlb = _argValue(line, '-m');
      if (board.isEmpty || mlb.isEmpty) continue;
      if (mlb.contains('<') || mlb.contains('real')) continue;
      entries.add(
        MacRecoveryEntry(
          label: label.isEmpty ? 'macOS' : label,
          boardId: board,
          mlb: mlb,
          osType: line.contains('-os latest') ? 'latest' : 'default',
          diagnostics: line.contains('-diag'),
        ),
      );
    }
    return entries;
  }

  static String _argValue(String line, String flag) {
    final index = line.indexOf('$flag ');
    if (index < 0) return '';
    final rest = line.substring(index + flag.length + 1).trim();
    return rest.split(RegExp(r'\s+')).first;
  }

  static Future<Directory> download(
    MacRecoveryEntry entry, {
    void Function(String stage)? onStage,
  }) async {
    final root = Directory(await AppPaths.sub('recovery'));
    final target = Directory(
      p.join(root.path, _safe('${entry.label}_${entry.boardId}')),
    );
    if (await target.exists()) {
      await target.delete(recursive: true);
    }
    await target.create(recursive: true);

    final script = File(p.join(target.path, 'macrecovery.py'));
    await script.writeAsString(
      await rootBundle.loadString(_scriptAsset),
      flush: true,
    );

    onStage?.call('正在连接 Apple 恢复服务器…');
    final args = <String>[
      script.path,
      '-b',
      entry.boardId,
      '-m',
      entry.mlb,
      if (entry.osType == 'latest') ...['-os', 'latest'],
      if (entry.diagnostics) '-diag',
      'download',
    ];
    final executables = Platform.isWindows
        ? const ['python', 'py', 'python3']
        : const ['python3', 'python'];
    Object? lastError;
    for (final executable in executables) {
      try {
        final result = await Process.run(
          executable,
          args,
          workingDirectory: target.path,
        );
        if (result.exitCode == 0) {
          final output = Directory(
            p.join(target.path, 'com.apple.recovery.boot'),
          );
          if (await output.exists()) return output;
          throw StateError('macrecovery 未生成 com.apple.recovery.boot');
        }
        lastError = result.stderr.toString().trim();
      } catch (error) {
        lastError = error;
      }
    }
    throw StateError('无法运行 macrecovery：$lastError');
  }

  static Future<bool> writeToPartition(
    Directory recovery,
    DiskPartition partition, {
    void Function(String stage)? onStage,
  }) async {
    var mountPath = partition.mountPath;
    var mountedByUs = false;
    if (mountPath.isEmpty) {
      onStage?.call('正在挂载目标分区…');
      mountPath = await PartitionService.mount(partition);
      mountedByUs = true;
    }
    if (mountPath.isEmpty) {
      throw StateError('分区挂载失败，请确认已获得管理员权限');
    }
    try {
      onStage?.call('正在复制恢复镜像…');
      final target = Directory(p.join(mountPath, 'com.apple.recovery.boot'));
      if (await target.exists()) {
        await target.delete(recursive: true);
      }
      await FileUtils.copyDirectory(recovery, target);
      return true;
    } finally {
      if (mountedByUs) {
        await PartitionService.unmount(partition);
      }
    }
  }

  static String _safe(String value) {
    return value.replaceAll(RegExp(r'[^0-9A-Za-z._-]+'), '_');
  }
}
