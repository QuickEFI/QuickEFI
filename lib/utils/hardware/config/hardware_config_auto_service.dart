import 'dart:io';

import 'package:quickefi/utils/config/config_model.dart';
import 'package:quickefi/utils/config/services/apple_alc_resolver.dart';
import 'package:quickefi/utils/hardware/config/hardware_config_model_builder.dart';
import 'package:quickefi/utils/hardware/hardware_info.dart';
import 'package:quickefi/utils/log/log.dart';

/// 读取当前系统硬件并生成推荐配置。
class HardwareConfigAutoService {
  const HardwareConfigAutoService._();

  static Future<ConfigModel?> buildRecommended({
    bool forceRefresh = false,
  }) async {
    if (!Platform.isWindows) return null;

    if (forceRefresh) {
      HardwareInfo.clearInfo('all');
    }
    var hasInfo = await HardwareInfo.loadCachedInfo('all');
    if (!hasInfo) {
      await HardwareInfo.initWindowsInfo(
        taskId: 'all',
        requiredValues: [WindowsSystemInfoType.ALL],
        simple: false,
      );
      hasInfo = HardwareInfo.getHardwareInfoForPage('all') != null;
    }
    if (!hasInfo) {
      Log.warning('自动配置：没有可用的硬件信息');
      return null;
    }

    final hardwareInfo = HardwareInfo.getHardwareInfoForPage('all');
    final rawInfo = HardwareInfo.rawInfo;
    if (hardwareInfo == null || rawInfo == null) {
      Log.warning('自动配置：硬件模型为空');
      return null;
    }

    try {
      await AppleALCResolver.initialize();
      final model = await HardwareConfigModelBuilder(
        hardwareInfo: hardwareInfo,
        rawInfo: rawInfo,
      ).buildAsync();
      Log('自动配置：已生成 ${model.platformCode} / ${model.cpuType.name}');
      return model;
    } catch (error, stackTrace) {
      Log.warning('自动配置生成失败: $error');
      Log.warning(stackTrace.toString());
      return null;
    }
  }
}
