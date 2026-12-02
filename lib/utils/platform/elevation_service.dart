import 'dart:io';

import 'package:quickefi/utils/storage/partition_service.dart';

/// 按需提权：Windows 弹出 UAC，macOS 使用 osascript，Linux 使用 pkexec。
///
/// 提权后会以新的进程重新启动 QuickEFI；原进程退出，避免半提权状态。
class ElevationService {
  const ElevationService._();

  static Future<bool> isElevated() async {
    if (Platform.isWindows) return PartitionService.isElevated();
    try {
      final result = await Process.run('id', ['-u']);
      return result.exitCode == 0 && result.stdout.toString().trim() == '0';
    } catch (_) {
      return false;
    }
  }

  static Future<bool> relaunchElevated() async {
    if (await isElevated()) return false;
    final exe = Platform.resolvedExecutable;
    try {
      if (Platform.isWindows) {
        await Process.start(
          'powershell.exe',
          [
            '-NoProfile',
            '-Command',
            "Start-Process -FilePath '$exe' -Verb RunAs",
          ],
          mode: ProcessStartMode.detached,
        );
      } else if (Platform.isMacOS) {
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
    } catch (_) {
      return false;
    }
  }

  /// 特权操作前的统一入口：已提权返回 true；否则请求提权并退出原进程。
  static Future<bool> ensureElevated() async {
    if (await isElevated()) return true;
    await relaunchElevated();
    return false;
  }
}
