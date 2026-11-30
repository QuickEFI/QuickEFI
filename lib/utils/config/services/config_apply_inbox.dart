import 'package:flutter/foundation.dart';
import 'package:quickefi/utils/config/config_model.dart';

/// 硬件信息页生成配置后，把模型交给 EFI 编辑器。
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
