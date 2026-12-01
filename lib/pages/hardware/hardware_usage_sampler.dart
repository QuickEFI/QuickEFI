import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

/// 本机实时使用率（0~1）。字段为 null 表示该项无法采集，界面上不显示饼图。
@immutable
class HardwareUsage {
  const HardwareUsage({
    this.cpu,
    this.memoryUsed,
    this.memoryTotal,
    this.diskUsed,
    this.diskTotal,
    this.gpu,
  });

  final double? cpu;
  final int? memoryUsed;
  final int? memoryTotal;
  final int? diskUsed;
  final int? diskTotal;
  final double? gpu;

  double? get memory => _ratio(memoryUsed, memoryTotal);

  double? get disk => _ratio(diskUsed, diskTotal);

  static double? _ratio(int? used, int? total) {
    if (used == null || total == null || total <= 0) return null;
    return (used / total).clamp(0.0, 1.0);
  }

  static HardwareUsage? fromJson(Map<String, dynamic> json) {
    double? percent(Object? value) {
      if (value is! num) return null;
      return (value / 100).clamp(0.0, 1.0).toDouble();
    }

    int? bytes(Object? value) => value is num ? value.toInt() : null;

    final memTotal = bytes(json['memTotal']);
    final memFree = bytes(json['memFree']);
    final diskTotal = bytes(json['diskSize']);
    final diskFree = bytes(json['diskFree']);
    final usage = HardwareUsage(
      cpu: percent(json['cpu']),
      memoryTotal: memTotal,
      memoryUsed:
          memTotal != null && memFree != null ? memTotal - memFree : null,
      diskTotal: diskTotal,
      diskUsed:
          diskTotal != null && diskFree != null ? diskTotal - diskFree : null,
      gpu: percent(json['gpu']),
    );
    final empty = usage.cpu == null &&
        usage.memory == null &&
        usage.disk == null &&
        usage.gpu == null;
    return empty ? null : usage;
  }
}

/// 用一个常驻 PowerShell 进程周期性采集 CPU / 内存 / 硬盘 / 显卡使用率。
///
/// 仅 Windows 可用；进程随 [stop] / [dispose] 结束，宿主进程退出后脚本也会自行退出。
class HardwareUsageSampler extends ValueNotifier<HardwareUsage?> {
  HardwareUsageSampler() : super(null);

  static const int _intervalSeconds = 2;

  Process? _process;
  StreamSubscription<String>? _stdout;
  bool _disposed = false;

  bool get isRunning => _process != null;

  Future<void> start() async {
    if (_disposed || _process != null || !Platform.isWindows) return;
    try {
      final process = await Process.start(
        'powershell',
        [
          '-NoProfile',
          '-NonInteractive',
          '-ExecutionPolicy',
          'Bypass',
          '-EncodedCommand',
          _encode(_script(pid)),
        ],
      );
      if (_disposed) {
        process.kill();
        return;
      }
      _process = process;
      _stdout = process.stdout
          .transform(const SystemEncoding().decoder)
          .transform(const LineSplitter())
          .listen(_onLine);
      process.stderr.drain<void>();
      unawaited(process.exitCode.then((_) {
        if (identical(_process, process)) {
          _process = null;
          _stdout?.cancel();
          _stdout = null;
        }
      }));
    } catch (error) {
      debugPrint('使用率采集启动失败: $error');
    }
  }

  void stop() {
    _stdout?.cancel();
    _stdout = null;
    _process?.kill();
    _process = null;
  }

  void _onLine(String line) {
    if (_disposed) return;
    final text = line.trim();
    if (!text.startsWith('{')) return;
    try {
      final decoded = jsonDecode(text);
      if (decoded is Map<String, dynamic>) {
        value = HardwareUsage.fromJson(decoded);
      }
    } catch (_) {
      // 单次采样解析失败时保留上一次的数据。
    }
  }

  @override
  void dispose() {
    _disposed = true;
    stop();
    super.dispose();
  }

  static String _encode(String script) {
    final units = script.codeUnits;
    final bytes = Uint8List(units.length * 2);
    for (var i = 0; i < units.length; i++) {
      bytes[i * 2] = units[i] & 0xFF;
      bytes[i * 2 + 1] = units[i] >> 8;
    }
    return base64.encode(bytes);
  }

  static String _script(int parentPid) => r'''
$ErrorActionPreference = 'SilentlyContinue'
while ($true) {
  if (-not (Get-Process -Id PARENT_PID)) { break }
  $cpu = (Get-CimInstance Win32_PerfFormattedData_PerfOS_Processor -Filter "Name='_Total'").PercentProcessorTime
  $os = Get-CimInstance Win32_OperatingSystem -Property TotalVisibleMemorySize,FreePhysicalMemory
  $disks = @(Get-CimInstance Win32_LogicalDisk -Filter 'DriveType=3' -Property Size,FreeSpace)
  $engines = @(Get-CimInstance Win32_PerfFormattedData_GPUPerformanceCounters_GPUEngine -Property Name,UtilizationPercentage | Where-Object { $_.Name -like '*engtype_3D' })
  $gpu = $null
  if ($engines.Count -gt 0) {
    $gpu = ($engines | Group-Object { ($_.Name -split '_phys')[0] -replace '^pid_\d+_', '' } | ForEach-Object { ($_.Group | Measure-Object UtilizationPercentage -Sum).Sum } | Measure-Object -Maximum).Maximum
  }
  $sample = [ordered]@{
    cpu = $cpu
    memTotal = if ($os) { [int64]$os.TotalVisibleMemorySize * 1024 } else { $null }
    memFree = if ($os) { [int64]$os.FreePhysicalMemory * 1024 } else { $null }
    diskSize = if ($disks.Count) { [int64]($disks | Measure-Object Size -Sum).Sum } else { $null }
    diskFree = if ($disks.Count) { [int64]($disks | Measure-Object FreeSpace -Sum).Sum } else { $null }
    gpu = $gpu
  }
  [Console]::Out.WriteLine(($sample | ConvertTo-Json -Compress))
  [Console]::Out.Flush()
  Start-Sleep -Seconds INTERVAL
}
'''
      .replaceAll('PARENT_PID', '$parentPid')
      .replaceAll('INTERVAL', '$_intervalSeconds');
}
