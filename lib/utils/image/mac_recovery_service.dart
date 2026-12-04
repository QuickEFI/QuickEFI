import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:quickefi/utils/app_paths.dart';
import 'package:quickefi/utils/file_util.dart';
import 'package:quickefi/utils/storage/partition_service.dart';
import 'package:quickefi/utils/update/update_http.dart';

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

  String get displayLabel => diagnostics
      ? '$label · 诊断'
      : '$label · ${osType == 'latest' ? '最新' : '默认'}';
}

/// 通过 OpenCore 自带 macrecovery.py 下载恢复镜像，并写入 FAT32/ESP 分区。
class MacRecoveryService {
  const MacRecoveryService._();

  static const String _scriptAsset =
      'assets/OpenCore/Utilities/macrecovery/macrecovery.py';
  static const String _urlsAsset =
      'assets/OpenCore/Utilities/macrecovery/recovery_urls.txt';

  /// 内置的 macOS 版本列表：不依赖 assets 是否打包成功，
  /// 保证 REC 下拉框始终可用。
  static const List<MacRecoveryEntry> _builtinEntries = <MacRecoveryEntry>[
    MacRecoveryEntry(
      label: 'macOS High Sierra',
      boardId: 'Mac-7BA5B2D9E42DDD94',
      mlb: '00000000000J80300',
      osType: 'default',
      diagnostics: false,
    ),
    MacRecoveryEntry(
      label: 'macOS Mojave',
      boardId: 'Mac-7BA5B2DFE22DDD8C',
      mlb: '00000000000KXPG00',
      osType: 'default',
      diagnostics: false,
    ),
    MacRecoveryEntry(
      label: 'macOS Catalina',
      boardId: 'Mac-CFF7D910A743CAAF',
      mlb: '00000000000PHCD00',
      osType: 'default',
      diagnostics: false,
    ),
    MacRecoveryEntry(
      label: 'macOS Big Sur',
      boardId: 'Mac-2BD1B31983FE1663',
      mlb: '00000000000000000',
      osType: 'default',
      diagnostics: false,
    ),
    MacRecoveryEntry(
      label: 'macOS Monterey',
      boardId: 'Mac-E43C1C25D4880AD6',
      mlb: '00000000000000000',
      osType: 'default',
      diagnostics: false,
    ),
    MacRecoveryEntry(
      label: 'macOS Ventura',
      boardId: 'Mac-B4831CEBD52A0C4C',
      mlb: '00000000000000000',
      osType: 'default',
      diagnostics: false,
    ),
    MacRecoveryEntry(
      label: 'macOS Sonoma',
      boardId: 'Mac-827FAC58A8FDFA22',
      mlb: '00000000000000000',
      osType: 'default',
      diagnostics: false,
    ),
    MacRecoveryEntry(
      label: 'macOS Sequoia',
      boardId: 'Mac-7BA5B2D9E42DDD94',
      mlb: '00000000000000000',
      osType: 'default',
      diagnostics: false,
    ),
    MacRecoveryEntry(
      label: 'macOS Tahoe',
      boardId: 'Mac-CFF7D910A743CAAF',
      mlb: '00000000000000000',
      osType: 'latest',
      diagnostics: false,
    ),
    MacRecoveryEntry(
      label: 'macOS 恢复诊断',
      boardId: 'Mac-7BA5B2D9E42DDD94',
      mlb: '00000000000000000',
      osType: 'default',
      diagnostics: true,
    ),
  ];

  static Future<List<MacRecoveryEntry>> loadEntries() async {
    final entries = <MacRecoveryEntry>[];
    try {
      final text = await rootBundle.loadString(_urlsAsset);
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
    } catch (_) {
      // assets 缺失时回退到内置列表。
    }
    return entries.isEmpty ? _builtinEntries : entries;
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
    void Function(int received, int total)? onProgress,
    DownloadCancelToken? cancelToken,
  }) async {
    cancelToken?.throwIfCancelled();
    final root = Directory(await AppPaths.sub('recovery'));
    final target = Directory(p.join(root.path, _safe(entry.label)));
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
        cancelToken?.throwIfCancelled();
        final process = await Process.start(
          executable,
          args,
          workingDirectory: target.path,
        );
        void killProcess() {
          try {
            process.kill();
          } catch (_) {}
        }

        cancelToken?.addCancelListener(killProcess);
        final log = StringBuffer();
        var tail = '';
        void handleOutput(String chunk) {
          log.write(chunk);
          _reportStage(chunk, onStage);
          tail = (tail + chunk);
          if (tail.length > 512) tail = tail.substring(tail.length - 512);
          _reportProgress(tail, onProgress);
        }

        final stdoutDone = process.stdout
            .transform(const Utf8Decoder(allowMalformed: true))
            .forEach(handleOutput);
        final stderrDone = process.stderr
            .transform(const Utf8Decoder(allowMalformed: true))
            .forEach(handleOutput);
        final exitCode = await process.exitCode;
        await Future.wait([stdoutDone, stderrDone]);
        cancelToken?.removeCancelListener(killProcess);
        if (cancelToken?.isCancelled ?? false) {
          await _deleteQuietly(target);
          throw const DownloadCancelledException();
        }

        if (exitCode == 0) {
          final output = Directory(
            p.join(target.path, 'com.apple.recovery.boot'),
          );
          if (await output.exists()) {
            onStage?.call('恢复镜像下载完成');
            return output;
          }
          throw StateError('macrecovery 未生成 com.apple.recovery.boot');
        }
        lastError = log.toString().trim();
      } on DownloadCancelledException {
        await _deleteQuietly(target);
        rethrow;
      } catch (error) {
        lastError = error;
      }
    }
    throw StateError('无法运行 macrecovery：$lastError');
  }

  static Future<void> _deleteQuietly(Directory directory) async {
    try {
      if (await directory.exists()) await directory.delete(recursive: true);
    } catch (_) {}
  }

  static final RegExp _progressPattern = RegExp(
    r'(\d+(?:\.\d+)?)/(\d+(?:\.\d+)?) MB',
  );

  static void _reportStage(
    String chunk,
    void Function(String stage)? onStage,
  ) {
    if (onStage == null) return;
    if (chunk.contains('Verifying image with chunklist')) {
      onStage('正在校验恢复镜像…');
    } else if (chunk.contains('Download complete')) {
      onStage('下载完成，正在校验…');
    } else if (chunk.contains('Downloading ')) {
      onStage('正在从 Apple 下载恢复镜像…');
    }
  }

  /// 解析 macrecovery 的 `12.3/456.7 MB` 输出，换算成字节进度。
  static void _reportProgress(
    String text,
    void Function(int received, int total)? onProgress,
  ) {
    if (onProgress == null) return;
    final match = _progressPattern.allMatches(text).lastOrNull;
    if (match == null) return;
    final receivedMb = double.tryParse(match.group(1) ?? '');
    final totalMb = double.tryParse(match.group(2) ?? '');
    if (receivedMb == null || totalMb == null || totalMb <= 0) return;
    onProgress(
      (receivedMb * 1024 * 1024).round(),
      (totalMb * 1024 * 1024).round(),
    );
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
