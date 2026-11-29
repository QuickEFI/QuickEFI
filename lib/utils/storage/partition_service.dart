import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:rapidefi/utils/device_util.dart';
import 'package:rapidefi/utils/file_util.dart';
import 'package:rapidefi/utils/log/log.dart';

/// 磁盘分区（当前主要用于 ESP/EFI）。
class DiskPartition {
  const DiskPartition({
    required this.diskNumber,
    required this.partitionNumber,
    required this.driveLetter,
    required this.sizeBytes,
    required this.type,
    required this.gptType,
    required this.label,
    required this.fileSystem,
    required this.isEsp,
    this.devicePath = '',
  });

  final int diskNumber;
  final int partitionNumber;

  /// Windows 盘符（单个字母）；其它系统为空。
  final String driveLetter;

  final int sizeBytes;
  final String type;
  final String gptType;
  final String label;
  final String fileSystem;

  /// 是否为 ESP/EFI 分区。
  final bool isEsp;

  /// macOS / Linux 的设备路径，如 `/dev/disk0s1`、`/dev/sdb1`。
  final String devicePath;

  String get id => devicePath.isNotEmpty
      ? devicePath
      : 'disk$diskNumber-part$partitionNumber';

  bool get mounted => driveLetter.trim().isNotEmpty;

  String get mountPath =>
      driveLetter.trim().isEmpty ? '' : '${driveLetter.trim()}:\\';

  String get sizeText {
    if (sizeBytes <= 0) return '未知';
    const units = ['B', 'KB', 'MB', 'GB', 'TB'];
    var value = sizeBytes.toDouble();
    var unit = 0;
    while (value >= 1024 && unit < units.length - 1) {
      value /= 1024;
      unit++;
    }
    return '${value.toStringAsFixed(value >= 100 || unit == 0 ? 0 : 1)} '
        '${units[unit]}';
  }

  String get displayName {
    final name = label.trim().isEmpty ? type : label.trim();
    final fs = fileSystem.trim().isEmpty ? '' : ' · $fileSystem';
    return '$name$fs · $sizeText · ${devicePath.isNotEmpty ? devicePath : '磁盘 $diskNumber 分区 $partitionNumber'}';
  }

  factory DiskPartition.fromJson(Map<String, dynamic> json) {
    final diskNumber = _intOf(json['DiskNumber']);
    final partitionNumber = _intOf(json['PartitionNumber']);
    final type = _stringOf(json['Type']);
    final gptType = _stringOf(json['GptType']);
    final label = _stringOf(json['Label']);
    final fileSystem = _stringOf(json['FileSystem']);
    final devicePath = _stringOf(json['DevicePath']);
    return DiskPartition(
      diskNumber: diskNumber,
      partitionNumber: partitionNumber,
      driveLetter: _stringOf(json['DriveLetter']).trim(),
      sizeBytes: _intOf(json['Size']),
      type: type,
      gptType: gptType,
      label: label,
      fileSystem: fileSystem,
      isEsp: json.containsKey('IsEsp')
          ? json['IsEsp'] == true || json['IsEsp'] == 'true'
          : looksLikeEsp(
              type: type,
              gptType: gptType,
              label: label,
              fileSystem: fileSystem,
            ),
      devicePath: devicePath,
    );
  }

  /// ESP 判定：GPT 类型、分区类型或卷标任一命中即可。
  static bool looksLikeEsp({
    required String type,
    required String gptType,
    required String label,
    required String fileSystem,
  }) {
    final gpt =
        gptType.toLowerCase().replaceAll('{', '').replaceAll('}', '').trim();
    if (gpt == 'c12a7328-f81f-11d2-ba4b-00a0c93ec93b') return true;

    final normalizedType = type.toLowerCase().trim();
    if (normalizedType == 'system' ||
        normalizedType == 'efi' ||
        normalizedType == 'esp') {
      return true;
    }

    final normalizedLabel = label.toLowerCase().trim();
    if (normalizedLabel == 'efi' ||
        normalizedLabel == 'esp' ||
        normalizedLabel.startsWith('efi ') ||
        normalizedLabel.startsWith('esp ')) {
      return true;
    }

    final fs = fileSystem.toLowerCase().trim();
    return fs == 'fat32' && normalizedLabel.contains('efi');
  }

  static int _intOf(Object? value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse(value?.toString() ?? '') ?? 0;
  }

  static String _stringOf(Object? value) => value?.toString() ?? '';
}

enum EspOverwriteMode {
  /// 先复制一份同分区备份，再覆盖 EFI/BOOT 与 EFI/OC。
  backup,

  /// 直接合并覆盖，不额外留备份。
  merge,
}

class EspDeployResult {
  const EspDeployResult({
    required this.success,
    required this.targetPath,
    this.backupPath,
    this.message,
  });

  final bool success;
  final String targetPath;
  final String? backupPath;
  final String? message;
}

/// 分区枚举与挂载（Windows 优先，macOS / Linux 走系统命令）。
class PartitionService {
  const PartitionService._();

  static bool get isSupported => Device.isWindows || Device.isMacOS;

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

  static Future<ProcessResult> _run(List<String> args) {
    return Process.run(_powershell, args);
  }

  static List<String> _psArgs(String script) => [
        '-NoLogo',
        '-NoProfile',
        '-NonInteractive',
        '-ExecutionPolicy',
        'Bypass',
        '-Command',
        script,
      ];

  static Future<bool> isElevated() async {
    if (!Device.isWindows) return true;
    try {
      final result = await _run(
        _psArgs(
          '([Security.Principal.WindowsPrincipal]'
          '[Security.Principal.WindowsIdentity]::GetCurrent())'
          '.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)',
        ),
      );
      return result.stdout.toString().trim().toLowerCase() == 'true';
    } catch (_) {
      return false;
    }
  }

  /// 列出分区；[espOnly] 为真时只返回 ESP/EFI。
  static Future<List<DiskPartition>> list({bool espOnly = true}) async {
    if (Device.isWindows) return _listWindows(espOnly: espOnly);
    if (Device.isMacOS) return _listMacOS(espOnly: espOnly);
    return const [];
  }

  static Future<List<DiskPartition>> _listWindows({
    required bool espOnly,
  }) async {
    const script = r'''
$ErrorActionPreference = 'SilentlyContinue'
$rows = Get-Partition | ForEach-Object {
  $vol = Get-Volume -Partition $_ -ErrorAction SilentlyContinue
  [pscustomobject]@{
    DiskNumber      = [int]$_.DiskNumber
    PartitionNumber = [int]$_.PartitionNumber
    DriveLetter     = if ($_.DriveLetter) { [string]$_.DriveLetter } else { '' }
    Size            = [int64]$_.Size
    Type            = [string]$_.Type
    GptType         = [string]$_.GptType
    Label           = if ($vol) { [string]$vol.FileSystemLabel } else { '' }
    FileSystem      = if ($vol) { [string]$vol.FileSystem } else { '' }
  }
}
ConvertTo-Json -InputObject @($rows) -Depth 3 -Compress
''';
    try {
      final result = await _run(_psArgs(script));
      final decoded = _decodeJson(result.stdout.toString());
      final partitions = decoded
          .map(DiskPartition.fromJson)
          .where((partition) => !espOnly || partition.isEsp)
          .toList()
        ..sort((a, b) {
          final disk = a.diskNumber.compareTo(b.diskNumber);
          return disk != 0
              ? disk
              : a.partitionNumber.compareTo(b.partitionNumber);
        });
      return partitions;
    } catch (error) {
      Log('枚举分区失败: $error');
      return const [];
    }
  }

  static List<Map<String, dynamic>> _decodeJson(String raw) {
    final text = raw.trim();
    if (text.isEmpty) return const [];
    final decoded = jsonDecode(text);
    if (decoded is List) {
      return decoded
          .whereType<Map>()
          .map((item) => Map<String, dynamic>.from(item))
          .toList();
    }
    if (decoded is Map) {
      return [Map<String, dynamic>.from(decoded)];
    }
    return const [];
  }

  /// 挂载分区并返回挂载路径；失败返回空串。
  static Future<String> mount(DiskPartition partition) async {
    if (partition.mounted && partition.mountPath.isNotEmpty) {
      return partition.mountPath;
    }
    if (Device.isWindows) {
      final script = r'''
$ErrorActionPreference = 'Stop'
try {
  $used = @(Get-Volume | Where-Object { $_.DriveLetter } | ForEach-Object { [string]$_.DriveLetter })
  $letter = @('E','F','G','H','I','J','K','L','M','N','O','P','Q','R','S','T','U','V','W','X','Y','Z') |
    Where-Object { $used -notcontains $_ } | Select-Object -First 1
  if (-not $letter) { throw '没有可用盘符' }
  Add-PartitionAccessPath -DiskNumber __DISK__ -PartitionNumber __PART__ -AccessPath "$letter`:\"
  Write-Output "$letter`:\"
} catch {
  Write-Error $_.Exception.Message
  exit 1
}
''';
      final prepared = script
          .replaceAll('__DISK__', '${partition.diskNumber}')
          .replaceAll('__PART__', '${partition.partitionNumber}');
      try {
        final result = await _run(_psArgs(prepared));
        if (result.exitCode != 0) {
          Log('挂载分区失败: ${result.stderr}');
          return '';
        }
        return result.stdout.toString().trim();
      } catch (error) {
        Log('挂载分区异常: $error');
        return '';
      }
    }

    if (Device.isMacOS) {
      final info = await Process.run('diskutil', ['mount', partition.id]);
      if (info.exitCode != 0) return '';
      final mountPoint = await _macMountPoint(partition.id);
      return mountPoint;
    }
    return '';
  }

  /// 卸载分区（Windows 仅移除临时访问路径，不 eject 磁盘）。
  static Future<bool> unmount(DiskPartition partition) async {
    if (Device.isWindows) {
      if (!partition.mounted) return true;
      final script = r'''
$ErrorActionPreference = 'Stop'
try {
  Remove-PartitionAccessPath -DiskNumber __DISK__ -PartitionNumber __PART__ -AccessPath "__PATH__"
  exit 0
} catch {
  Write-Error $_.Exception.Message
  exit 1
}
''';
      final prepared = script
          .replaceAll('__DISK__', '${partition.diskNumber}')
          .replaceAll('__PART__', '${partition.partitionNumber}')
          .replaceAll('__PATH__', partition.mountPath.replaceAll('\\', '/'));
      final result = await _run(_psArgs(prepared));
      return result.exitCode == 0;
    }
    if (Device.isMacOS) {
      final result = await Process.run('diskutil', ['unmount', partition.id]);
      return result.exitCode == 0;
    }
    return false;
  }

  static Future<List<DiskPartition>> _listMacOS({
    required bool espOnly,
  }) async {
    try {
      final result = await Process.run('diskutil', ['list']);
      if (result.exitCode != 0) return const [];
      final partitions = <DiskPartition>[];
      for (final line in result.stdout.toString().split(RegExp(r'\r?\n'))) {
        if (!line.toLowerCase().contains('efi')) continue;
        final match =
            RegExp(r'(\d+(?:\.\d+)?\s*[KMGTP]?B)\s+(\S+)$').firstMatch(
          line.trim(),
        );
        if (match == null) continue;
        final id = match.group(2)!;
        final size = _parseMacSize(match.group(1)!);
        partitions.add(
          DiskPartition(
            diskNumber: 0,
            partitionNumber: 0,
            driveLetter: '',
            sizeBytes: size,
            type: 'EFI',
            gptType: '',
            label: 'EFI',
            fileSystem: 'FAT32',
            isEsp: true,
            devicePath: id,
          ),
        );
      }
      if (espOnly) return partitions;
      return partitions;
    } catch (error) {
      Log('枚举分区失败: $error');
      return const [];
    }
  }

  static int _parseMacSize(String raw) {
    final match = RegExp(r'([\d.]+)\s*([KMGTP]?)B').firstMatch(raw);
    if (match == null) return 0;
    final value = double.tryParse(match.group(1)!) ?? 0;
    final unit = match.group(2) ?? '';
    const multipliers = {
      '': 1,
      'K': 1024,
      'M': 1024 * 1024,
      'G': 1024 * 1024 * 1024,
      'T': 1024 * 1024 * 1024 * 1024,
    };
    return (value * (multipliers[unit] ?? 1)).round();
  }

  static Future<String> _macMountPoint(String device) async {
    try {
      final info = await Process.run('diskutil', ['info', device]);
      final match = RegExp(r'Mount Point:\s*(.+)').firstMatch(
        info.stdout.toString(),
      );
      return match?.group(1)?.trim() ?? '';
    } catch (_) {
      return '';
    }
  }

  /// 把生成的 EFI 写入 ESP：只覆盖 EFI/BOOT 与 EFI/OC，保留其它厂商目录。
  static Future<EspDeployResult> deployEfi({
    required String sourceEfiRoot,
    required String espMountPath,
    required EspOverwriteMode mode,
  }) async {
    final source = Directory(p.join(sourceEfiRoot, 'EFI'));
    if (!await source.exists()) {
      return const EspDeployResult(
        success: false,
        targetPath: '',
        message: '生成结果里没有 EFI 目录',
      );
    }

    final targetEfi = Directory(p.join(espMountPath, 'EFI'));
    String? backupPath;
    if (await targetEfi.exists()) {
      if (mode == EspOverwriteMode.backup) {
        final stamp = _timestamp();
        final backup = Directory(p.join(espMountPath, 'EFI-backup-$stamp'));
        try {
          await FileUtils.copyDirectory(targetEfi, backup);
          backupPath = backup.path;
        } catch (error) {
          return EspDeployResult(
            success: false,
            targetPath: targetEfi.path,
            message: '备份现有 EFI 失败：$error',
          );
        }
      }
    } else {
      await targetEfi.create(recursive: true);
    }

    try {
      for (final name in const ['BOOT', 'OC']) {
        final from = Directory(p.join(source.path, name));
        if (!await from.exists()) continue;
        final to = Directory(p.join(targetEfi.path, name));
        await FileUtils.copyDirectory(from, to);
      }
    } catch (error) {
      return EspDeployResult(
        success: false,
        targetPath: targetEfi.path,
        backupPath: backupPath,
        message: '写入 ESP 失败：$error',
      );
    }

    final configFile = File(p.join(targetEfi.path, 'OC', 'config.plist'));
    if (!await configFile.exists()) {
      return EspDeployResult(
        success: false,
        targetPath: targetEfi.path,
        backupPath: backupPath,
        message: '写入后未找到 EFI/OC/config.plist',
      );
    }

    return EspDeployResult(
      success: true,
      targetPath: targetEfi.path,
      backupPath: backupPath,
    );
  }

  static String _timestamp() {
    final now = DateTime.now();
    String two(int value) => value.toString().padLeft(2, '0');
    return '${now.year}${two(now.month)}${two(now.day)}-'
        '${two(now.hour)}${two(now.minute)}${two(now.second)}';
  }
}
