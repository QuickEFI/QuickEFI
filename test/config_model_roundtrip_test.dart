import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:rapidefi/utils/config/config_model.dart';
import 'package:rapidefi/utils/config/models/acpi/acpi_add_item.dart';
import 'package:rapidefi/utils/config/models/kernel/kernel_kext.dart';
import 'package:rapidefi/utils/config/models/uefi/uefi_drivers_item.dart';

void main() {
  test('ConfigModel JSON 往返保持字段并趋于稳定', () {
    final model = ConfigModel();
    model.darwinMajorVersion = 24;
    model.acpi.acpiAddItems = [
      AcpiAddItem(path: 'SSDT-TEST.aml', enabled: true, comment: 'test'),
    ];
    model.kernel.kernelKexts = [
      KernelKext(
        name: 'Lilu',
        bundlePath: 'Lilu.kext',
        executablePath: 'Contents/MacOS/Lilu',
        plistPath: 'Contents/Info.plist',
        enabled: true,
        minKernel: '20.0.0',
      ),
    ];
    model.uefi.uefiDriversItems = [
      UefiDriversItem(path: 'HfsPlus.efi', enabled: true),
    ];

    final first = jsonEncode(model.toJson());
    final restored = ConfigModel.fromJson(
      jsonDecode(first) as Map<String, dynamic>,
    );

    // 首次解析会补齐 NVRAM boot-args 等运行时默认值，这是预期行为；
    // 再次往返必须完全稳定，高级编辑器依赖这一性质。
    final secondJson = restored.toJson();
    final stable = ConfigModel.fromJson(
      jsonDecode(jsonEncode(secondJson)) as Map<String, dynamic>,
    );

    expect(jsonEncode(stable.toJson()), jsonEncode(secondJson));
    expect(stable.acpi.acpiAddItems.single.path, 'SSDT-TEST.aml');
    expect(stable.kernel.kernelKexts.single.bundlePath, 'Lilu.kext');
    expect(stable.uefi.uefiDriversItems.single.path, 'HfsPlus.efi');
  });
}
