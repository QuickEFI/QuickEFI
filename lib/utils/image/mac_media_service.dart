import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:quickefi/utils/file_util.dart';
import 'package:quickefi/utils/image/image_download_service.dart';
import 'package:quickefi/utils/image/image_market.dart';
import 'package:quickefi/utils/image/mac_os_index.dart';
import 'package:quickefi/utils/image/mac_recovery_service.dart';
import 'package:quickefi/utils/image/usb_disk_service.dart';
import 'package:quickefi/utils/log/log.dart';
import 'package:quickefi/utils/storage/disk_layout_service.dart';
import 'package:quickefi/utils/storage/partition_service.dart';
import 'package:quickefi/utils/update/update_http.dart';

/// 压缩包解压器缺失（恢复版需要解压 .rar 分卷）。
class RarExtractorMissingException implements Exception {
  const RarExtractorMissingException();

  @override
  String toString() => '未找到 7-Zip / WinRAR / unar，无法解压恢复版分卷。\n'
      '请安装 7-Zip 后重试，或手动解压得到 .rdr 再用「镜像烧录」还原。';
}

enum _RarFormat { sevenZip, unrar, bsdtar, unar }

class _RarExtractor {
  const _RarExtractor(this.path, this.format);

  final String path;
  final _RarFormat format;
}

/// 三类 macOS 安装介质的下载与制作：
/// - 在线恢复：macrecovery 生成 com.apple.recovery.boot；
/// - 离线安装：Apple PKG/DMG 原样下载，Windows 上做成 FAT32 + ExFAT 双分区盘；
/// - 恢复版：pika 的 .rar 分卷，解压出 .rdr 后交给 R-Drive 还原。
class MacMediaService {
  const MacMediaService._();

  static Future<Directory> downloadRecoveryBoot({
    required MacOnlineSource source,
    required String label,
    void Function(String stage)? onStage,
    void Function(int received, int total)? onProgress,
    DownloadCancelToken? cancelToken,
  }) async {
    if (source.boardId.trim().isEmpty || source.mlb.trim().isEmpty) {
      throw StateError('该版本缺少 boardId / mlb，无法使用在线恢复');
    }
    final entry = MacRecoveryEntry(
      label: label,
      boardId: source.boardId,
      mlb: source.mlb,
      osType: source.osType,
      diagnostics: false,
    );
    try {
      return await MacRecoveryService.download(
        entry,
        onStage: onStage,
        onProgress: onProgress,
        cancelToken: cancelToken,
      );
    } on DownloadCancelledException {
      rethrow;
    } catch (error) {
      throw StateError('macrecovery 下载失败：$error');
    }
  }

  static Future<File> downloadOffline(
    MacOfflineSource source, {
    required String label,
    bool force = false,
    void Function(double? fraction, int received, int total)? onProgress,
    DownloadCancelToken? cancelToken,
  }) async {
    if (source.url.trim().isEmpty) {
      throw StateError('离线安装包没有下载地址');
    }
    final dir = source.kind == MacInstallKind.pkg
        ? Directory(
            p.join(
              (await ImageDownloadService.root()).path,
              'macos',
              _safe(label),
            ),
          )
        : await ImageDownloadService.folderFor(ImageKind.dmg);
    await dir.create(recursive: true);
    final name = offlineFileName(source);
    final target = File(p.join(dir.path, name));
    try {
      await File('${target.path}.label').writeAsString(label, flush: true);
    } catch (_) {}
    if (!force &&
        await target.exists() &&
        source.size > 0 &&
        await target.length() == source.size) {
      onProgress?.call(1, source.size, source.size);
      return target;
    }
    await UpdateHttp.download(
      source.urls,
      target,
      expectedBytes: source.size,
      onProgress: onProgress,
      cancelToken: cancelToken,
    );
    return target;
  }

  /// 离线包的展示名（下载时写入同目录的 `.label` 文件）。
  static Future<String> offlineLabel(File pkg) async {
    try {
      final meta = File('${pkg.path}.label');
      if (await meta.exists()) {
        final text = (await meta.readAsString()).trim();
        if (text.isNotEmpty) return text;
      }
    } catch (_) {}
    return p.basename(pkg.parent.path).replaceAll('_', ' ');
  }

  static Future<File> downloadRecovery(
    MacRecoverySource source, {
    required String label,
    bool force = false,
    void Function(String stage)? onStage,
    void Function(double? fraction, int received, int total)? onProgress,
    DownloadCancelToken? cancelToken,
  }) async {
    if (source.parts.isEmpty) {
      throw StateError('恢复版没有分卷地址');
    }
    final dir = Directory(
      p.join((await ImageDownloadService.root()).path, 'rdr', _safe(label)),
    );
    await dir.create(recursive: true);

    final total = source.totalSize;
    var done = 0;
    final files = <File>[];
    for (var index = 0; index < source.parts.length; index++) {
      cancelToken?.throwIfCancelled();
      final part = source.parts[index];
      if (part.url.trim().isEmpty) {
        throw StateError('第 ${index + 1} 个分卷缺少下载地址');
      }
      final target = File(
        p.join(
          dir.path,
          part.name.isNotEmpty
              ? part.name
              : _fileNameOf(
                  part.origin.isNotEmpty ? part.origin : part.url,
                  'part${index + 1}.rar',
                ),
        ),
      );
      files.add(target);
      onStage?.call(
        '正在下载分卷 ${index + 1}/${source.parts.length}：${p.basename(target.path)}',
      );
      var downloaded = 0;
      if (!force &&
          await target.exists() &&
          part.size > 0 &&
          await target.length() == part.size) {
        downloaded = part.size;
      } else {
        await UpdateHttp.download(
          part.urls,
          target,
          expectedBytes: part.size,
          cancelToken: cancelToken,
          onProgress: (fraction, received, size) {
            final current = size > 0 ? received : downloaded;
            downloaded = current;
            onProgress?.call(fraction, done + current, total);
          },
        );
        downloaded = await target.length();
      }
      done += part.size > 0 ? part.size : downloaded;
      if (total > 0) {
        onProgress?.call(
          (done / total).clamp(0.0, 1.0).toDouble(),
          done,
          total,
        );
      }
    }

    final first = files.first;
    if (!await first.exists()) {
      throw StateError('分卷下载不完整：${p.basename(first.path)} 不存在');
    }
    return _extractRdr(first, dir, onStage);
  }

  /// 在 Windows 上把离线 PKG 做成「FAT32 引导 + ExFAT 数据」双分区安装盘。
  ///
  /// [efi] 是已经生成好的 OpenCore EFI（可直接选包含 `EFI` 的父目录）。
  /// [recoveryBoot] 为可选的 com.apple.recovery.boot。
  static Future<MacInstallLayout> createOfflineMedia({
    required UsbDisk disk,
    required File pkg,
    Directory? efi,
    Directory? recoveryBoot,
    void Function(String stage, double? fraction)? onProgress,
  }) async {
    if (!Platform.isWindows) {
      throw const DiskLayoutException(
        '双分区离线盘目前只能在 Windows 上创建；macOS/Linux 请参考资源站脚本。',
      );
    }
    if (!await pkg.exists()) {
      throw StateError('离线安装包不存在：${pkg.path}');
    }
    if (!UsbDisk.isWritable(
      systemDisk: disk.systemDisk,
      sizeBytes: disk.sizeBytes,
      busType: disk.busType,
    )) {
      throw StateError('目标不是可写的 USB 磁盘');
    }

    Directory? efiRoot;
    if (efi != null) {
      final direct = Directory(p.join(efi.path, 'EFI'));
      efiRoot = await direct.exists() ? direct : efi;
      if (!await Directory(p.join(efiRoot.path, 'BOOT')).exists()) {
        throw StateError('所选目录不是 OpenCore EFI（缺少 BOOT 文件夹）');
      }
    }

    onProgress?.call('正在重建分区（会清空整个 U 盘）…', null);
    final layout = await DiskLayoutService.createMacInstallLayout(
      diskNumber: disk.number,
      onStage: (stage) => onProgress?.call(stage, null),
    );

    final bootPath = await _ensureMounted(layout.boot);
    final dataPath = await _ensureMounted(layout.data);
    if (bootPath.isEmpty || dataPath.isEmpty) {
      throw StateError('新分区挂载失败，请拔插 U 盘后重试');
    }

    if (efiRoot != null) {
      onProgress?.call('正在写入 OpenCore EFI…', 0.5);
      await FileUtils.copyDirectory(
        efiRoot,
        Directory(p.join(bootPath, 'EFI')),
      );
    }

    if (recoveryBoot != null && await recoveryBoot.exists()) {
      onProgress?.call('正在写入恢复环境…', 0.65);
      final target = Directory(p.join(bootPath, 'com.apple.recovery.boot'));
      if (await target.exists()) await target.delete(recursive: true);
      await FileUtils.copyDirectory(recoveryBoot, target);
    }

    onProgress?.call('正在复制安装包（${_sizeText(await pkg.length())}）…', 0.7);
    final targetPkg = File(p.join(dataPath, p.basename(pkg.path)));
    await _copyFile(
      pkg,
      targetPkg,
      onProgress: (fraction) => onProgress?.call(
        '正在复制安装包…',
        fraction == null ? null : 0.7 + fraction * 0.3,
      ),
    );
    onProgress?.call('制作完成', 1);
    Log('离线安装盘完成：${disk.displayName} -> $bootPath / $dataPath');
    return layout;
  }

  static Future<List<File>> listOfflinePackages() async {
    final dir = Directory(
      p.join((await ImageDownloadService.root()).path, 'macos'),
    );
    if (!await dir.exists()) return const [];
    final files = <File>[];
    await for (final entity in dir.list(recursive: true)) {
      if (entity is File && entity.path.toLowerCase().endsWith('.pkg')) {
        files.add(entity);
      }
    }
    files.sort(
      (a, b) => b.statSync().modified.compareTo(a.statSync().modified),
    );
    return files;
  }

  static Future<String> _ensureMounted(DiskPartition partition) async {
    if (partition.mountPath.isNotEmpty) return partition.mountPath;
    return PartitionService.mount(partition);
  }

  static Future<void> _copyFile(
    File source,
    File target, {
    void Function(double? fraction)? onProgress,
  }) async {
    await target.parent.create(recursive: true);
    final total = await source.length();
    final sink = target.openWrite();
    var copied = 0;
    try {
      await for (final chunk in source.openRead()) {
        sink.add(chunk);
        copied += chunk.length;
        onProgress?.call(total <= 0 ? null : copied / total);
      }
    } finally {
      await sink.flush();
      await sink.close();
    }
  }

  static Future<File> _extractRdr(
    File archive,
    Directory workDir,
    void Function(String stage)? onStage,
  ) async {
    final extractor = await _findExtractor();
    if (extractor == null) throw const RarExtractorMissingException();

    final out = Directory(p.join(workDir.path, 'unpacked'));
    if (await out.exists()) await out.delete(recursive: true);
    await out.create(recursive: true);

    onStage?.call('正在解压 ${p.basename(archive.path)}…');
    final args = switch (extractor.format) {
      _RarFormat.sevenZip => ['x', '-y', '-o${out.path}', archive.path],
      _RarFormat.unrar => [
          'x',
          '-y',
          archive.path,
          '${out.path}${Platform.pathSeparator}',
        ],
      _RarFormat.bsdtar => ['-xf', archive.path, '-C', out.path],
      _RarFormat.unar => ['-o', out.path, archive.path],
    };
    final result = await Process.run(extractor.path, args);
    if (result.exitCode != 0) {
      final stderr = result.stderr.toString().trim();
      final stdout = result.stdout.toString().trim();
      throw StateError('解压失败：${stderr.isEmpty ? stdout : stderr}');
    }
    final rdr = await _findRdr(out);
    if (rdr == null) {
      throw StateError('压缩包里没有找到 .rdr 文件');
    }
    return rdr;
  }

  static Future<File?> _findRdr(Directory dir) async {
    await for (final entity in dir.list(recursive: true)) {
      if (entity is File && entity.path.toLowerCase().endsWith('.rdr')) {
        return entity;
      }
    }
    return null;
  }

  static Future<_RarExtractor?> _findExtractor() async {
    final roots = <String>[];
    for (final key in const [
      'ProgramFiles',
      'ProgramFiles(x86)',
      'ProgramW6432',
    ]) {
      final value = Platform.environment[key];
      if (value != null && value.trim().isNotEmpty) roots.add(value);
    }
    final candidates = <_RarExtractor>[
      for (final root in roots) ...[
        _RarExtractor(p.join(root, '7-Zip', '7z.exe'), _RarFormat.sevenZip),
        _RarExtractor(p.join(root, 'WinRAR', 'UnRAR.exe'), _RarFormat.unrar),
        _RarExtractor(p.join(root, 'WinRAR', 'Rar.exe'), _RarFormat.unrar),
      ],
    ];
    for (final candidate in candidates) {
      if (File(candidate.path).existsSync()) return candidate;
    }
    final names = Platform.isWindows
        ? const ['7z', 'unrar']
        : const ['7z', '7zz', 'unar', 'bsdtar'];
    for (final name in names) {
      if (!await _canRun(name)) continue;
      final format = switch (name) {
        '7z' || '7zz' => _RarFormat.sevenZip,
        'unrar' => _RarFormat.unrar,
        'unar' => _RarFormat.unar,
        _ => _RarFormat.bsdtar,
      };
      return _RarExtractor(name, format);
    }
    return null;
  }

  static Future<bool> _canRun(String executable) async {
    try {
      await Process.run(executable, const ['--help']);
      return true;
    } catch (_) {
      return false;
    }
  }

  static String _fileNameOf(String url, String fallback) {
    try {
      final uri = Uri.parse(url);
      if (uri.pathSegments.isEmpty) return fallback;
      final last = uri.pathSegments.last.trim();
      if (last.isEmpty) return fallback;
      return Uri.decodeComponent(last);
    } catch (_) {
      return fallback;
    }
  }

  /// 离线包下载后的文件名（供“已下载”判断复用）。
  static String offlineFileName(MacOfflineSource source) {
    return _fileNameOf(
      source.origin.isNotEmpty ? source.origin : source.url,
      'Install.${source.kind.name}',
    );
  }

  /// 离线包目录名（下载时按 label 分目录）。
  static String offlineFolderName(String label) => _safe(label);

  /// 在线恢复目录名；旧版本目录名带 boardId，作为回退匹配。
  static String recoveryFolderName(String label, [String boardId = '']) {
    return _safe(boardId.isEmpty ? label : '${label}_$boardId');
  }

  /// 恢复版分卷目录名。
  static String rdrFolderName(String label) => _safe(label);

  static String _safe(String value) {
    final cleaned = value.replaceAll(RegExp(r'[^0-9A-Za-z._\-]+'), '_');
    return cleaned.isEmpty ? 'macos' : cleaned;
  }

  static String _sizeText(int bytes) {
    if (bytes <= 0) return '未知大小';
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
