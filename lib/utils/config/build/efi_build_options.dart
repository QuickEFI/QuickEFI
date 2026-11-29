import 'package:rapidefi/utils/config/build/config_draft.dart';

class EfiBuildOptions {
  const EfiBuildOptions({
    this.outDirectory,
    this.efiNameOverride,
    this.acpiSourceDirectory,
    this.saveHistory = true,
    this.saveConfigModel,
    this.zipEfi,
    this.afterConfigWritten,
    this.excludedAcpiPaths = const <String>{},
    this.themeOverlayResources,
  });

  final String? outDirectory;
  final String? efiNameOverride;
  final String? acpiSourceDirectory;
  final bool saveHistory;
  final bool? saveConfigModel;
  final bool? zipEfi;
  final EfiBuildHook? afterConfigWritten;
  final Set<String> excludedAcpiPaths;

  /// 选中主题的 `Resources/` 目录（含 Image/Font/Audio/Label），
  /// 导出时叠加在 `assets/theme/Resources.zip` 之上。
  final String? themeOverlayResources;
}
