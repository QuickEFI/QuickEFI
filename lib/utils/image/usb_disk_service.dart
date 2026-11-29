import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:rapidefi/utils/device_util.dart';
import 'package:rapidefi/utils/log/log.dart';

/// 可写入的 USB 磁盘（整盘，不是分区）。
class UsbDisk {
  const UsbDisk({
    required this.number,
    required this.name,
    required this.sizeBytes,
    required this.serial,
    required this.busType,
    this.devicePath = '',
    this.systemDisk = false,
  });

  final int number;
  final String name;
  final int sizeBytes;
  final String serial;
  final String busType;

  /// macOS / Linux 的整盘设备路径，如 `/dev/disk2`、`/dev/sdb`。
  final String devicePath;

  final bool systemDisk;

  String get id => devicePath.isNotEmpty ? devicePath : 'disk$number';

  String get sizeText {
    if (sizeBytes <= 0) return '未知';
    const units = ['B', 'KB', 'MB', 'GB', 'TB'];
    var value = sizeBytes.toDouble();
    var unit = 0;
    while (value >= 1024 && unit < units.length - 1) {
      value /= 1024;
      unit++;
    }
    return '${value.toStringAsFixed(unit >= 3 ? 1 : 0)} ${units[unit]}';
  }

  String get displayName => '$name · $sizeText · $id';

  factory UsbDisk.fromJson(Map<String, dynamic> json) {
    return UsbDisk(
      number: (json['Number'] as num?)?.toInt() ?? 0,
      name: json['Name']?.toString() ?? 'USB 磁盘',
      sizeBytes: (json['Size'] as num?)?.toInt() ?? 0,
      serial: json['Serial']?.toString() ?? '',
      busType: json['BusType']?.toString() ?? 'USB',
      devicePath: json['DevicePath']?.toString() ?? '',
      systemDisk: json['IsSystem'] == true || json['IsSystem'] == 'true',
    );
  }

  /// 只保留可写磁盘：排除系统盘、排除容量为 0。
  static bool isWritable({
    required bool systemDisk,
    required int sizeBytes,
    required String busType,
  }) {
    if (systemDisk || sizeBytes <= 0) return false;
    final bus = busType.toLowerCase();
    return bus.contains('usb');
  }
}

class UsbDiskService {
  const UsbDiskService._();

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

  static Future<List<UsbDisk>> list() async {
    if (Device.isWindows) return _listWindows();
    if (Device.isMacOS) return _listMacOS();
    return const [];
  }

  static Future<List<UsbDisk>> _listWindows() async {
    const script = r'''
$ErrorActionPreference = 'SilentlyContinue'
$rows = Get-Disk | Where-Object { $_.BusType -eq 'USB' } | ForEach-Object {
  [pscustomobject]@{
    Number   = [int]$_.Number
    Name     = [string]$_.FriendlyName
    Size     = [int64]$_.Size
    Serial   = [string]$_.SerialNumber
    BusType  = [string]$_.BusType
    IsSystem = [bool]$_.IsSystem
  }
}
ConvertTo-Json -InputObject @($rows) -Depth 3 -Compress
''';
    try {
      final result = await Process.run(_powershell, [
        '-NoLogo',
        '-NoProfile',
        '-NonInteractive',
        '-ExecutionPolicy',
        'Bypass',
        '-Command',
        script,
      ]);
      final text = result.stdout.toString().trim();
      if (text.isEmpty) return const [];
      final decoded = jsonDecode(text);
      final rows = decoded is List ? decoded : [decoded];
      return rows
          .whereType<Map>()
          .map((item) => UsbDisk.fromJson(Map<String, dynamic>.from(item)))
          .where((disk) => UsbDisk.isWritable(
                systemDisk: disk.systemDisk,
                sizeBytes: disk.sizeBytes,
                busType: disk.busType,
              ))
          .toList()
        ..sort((a, b) => a.number.compareTo(b.number));
    } catch (error) {
      Log('枚举 USB 磁盘失败: $error');
      return const [];
    }
  }

  static Future<List<UsbDisk>> _listMacOS() async {
    try {
      final result = await Process.run(
        'diskutil',
        ['list', 'external', 'physical'],
      );
      if (result.exitCode != 0) return const [];
      final disks = <UsbDisk>[];
      for (final line in result.stdout.toString().split(RegExp(r'\r?\n'))) {
        final match = RegExp(r'^/dev/(disk\d+)\s+\(external, physical\)')
            .firstMatch(line.trim());
        if (match == null) continue;
        final id = match.group(1)!;
        final info = await Process.run('diskutil', ['info', id]);
        final output = info.stdout.toString();
        final sizeMatch =
            RegExp(r'Disk Size:\s+[\d.]+ [A-Za-z]+ \(([\d]+) Bytes\)')
                .firstMatch(output);
        final nameMatch =
            RegExp(r'Device / Media Name:\s*(.+)').firstMatch(output);
        final size = int.tryParse(sizeMatch?.group(1) ?? '') ?? 0;
        disks.add(
          UsbDisk(
            number: 0,
            name: nameMatch?.group(1)?.trim() ?? 'USB 磁盘 $id',
            sizeBytes: size,
            serial: '',
            busType: 'USB',
            devicePath: '/dev/$id',
          ),
        );
      }
      return disks;
    } catch (error) {
      Log('枚举 USB 磁盘失败: $error');
      return const [];
    }
  }
}
