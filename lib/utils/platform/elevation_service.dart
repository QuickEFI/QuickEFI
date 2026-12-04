import 'dart:io';

import 'package:flutter/services.dart';
import 'package:quickefi/utils/device_util.dart';
import 'package:quickefi/utils/log/log.dart';
import 'package:quickefi/utils/storage/partition_service.dart';

/// 提权状态与特权操作入口。
///
/// Windows 版本通过应用清单（requireAdministrator）在启动时直接取得管理员
/// 权限：授权只发生一次，运行中的特权操作不再重启进程，unlocker、Hyper-V
/// 等外部命令的输出可以像普通进程一样实时显示。
///
/// macOS / Linux 保留按需提权重启的旧行为。
class ElevationService {
  const ElevationService._();

  /// 与 windows/runner/elevation_channel.cpp 保持一致。
  static const MethodChannel _channel = MethodChannel('quickefi/elevation');

  /// Windows 原生通道是否可用；不可用时回退到 PowerShell 查询。
  static bool? _nativeChannelAvailable;

  static Future<bool> isElevated() async {
    if (Device.isWindows) {
      final native = await _nativeIsElevated();
      if (native != null) return native;
      return PartitionService.isElevated();
    }
    try {
      final result = await Process.run('id', ['-u']);
      return result.exitCode == 0 && result.stdout.toString().trim() == '0';
    } catch (_) {
      return false;
    }
  }

  /// 特权操作前的统一入口：返回当前进程是否具备管理员权限。
  ///
  /// Windows 清单已保证启动即管理员，这里只做状态确认；若被非正常方式
  /// 降权运行，则直接返回 false，由调用方提示失败，而不是重启应用。
  static Future<bool> ensureElevated() async {
    if (await isElevated()) return true;
    if (Device.isWindows) {
      Log.warning('当前进程没有管理员权限，特权操作已取消');
      return false;
    }
    return _relaunchElevatedOnUnix();
  }

  static Future<bool> _relaunchElevatedOnUnix() async {
    final exe = Platform.resolvedExecutable;
    try {
      if (Platform.isMacOS) {
        await Process.run('osascript', [
          '-e',
          'do shell script "open -n \\"$exe\\"" with administrator privileges',
        ]);
      } else if (Platform.isLinux) {
        await Process.run('pkexec', [exe]);
      } else {
        return false;
      }
      exit(0);
    } catch (error) {
      Log.warning('请求管理员权限失败: $error');
      return false;
    }
  }

  static Future<bool?> _nativeIsElevated() async {
    if (_nativeChannelAvailable == false) return null;
    try {
      final elevated = await _channel.invokeMethod<bool>('isElevated');
      _nativeChannelAvailable = true;
      return elevated ?? false;
    } on MissingPluginException {
      _nativeChannelAvailable = false;
      return null;
    } catch (error) {
      _nativeChannelAvailable = false;
      Log.warning('原生权限检测失败，回退 PowerShell: $error');
      return null;
    }
  }
}
