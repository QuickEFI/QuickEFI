import 'package:flutter/foundation.dart';
import 'package:quickefi/utils/config/config_model.dart';

/// 生成推荐配置后，把模型交给设置向导（ManualPage）接管。
class ConfigApplyInbox {
  const ConfigApplyInbox._();

  static final ValueNotifier<ConfigModel?> pending = ValueNotifier(null);

  static void push(ConfigModel model) {
    pending.value = model;
  }

  static ConfigModel? take() {
    final model = pending.value;
    if (model != null) {
      pending.value = null;
    }
    return model;
  }
}
