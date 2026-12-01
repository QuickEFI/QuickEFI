import 'package:flutter_test/flutter_test.dart';
import 'package:quickefi/utils/config/support/platform_properties.dart';

void main() {
  test('按平台过滤核显高级属性', () {
    final all = selectableIGPUDevicePropertyOptions();

    final haswell = selectableIGPUDevicePropertyOptionsForPlatform('haswell');
    expect(
      haswell.any((option) => option.category == igpuCategoryHaswell),
      isTrue,
    );

    final coffeeLake =
        selectableIGPUDevicePropertyOptionsForPlatform('coffee_lake');
    expect(
      coffeeLake.any((option) => option.category == igpuCategoryHaswell),
      isFalse,
    );
    expect(
      coffeeLake.any((option) => option.category == igpuCategoryCommon),
      isTrue,
    );

    // 未识别的平台不裁剪，避免把选项藏没。
    final unknown = selectableIGPUDevicePropertyOptionsForPlatform('');
    expect(unknown.length, all.length);
  });
}
