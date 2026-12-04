import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:quickefi/utils/app_paths.dart';
import 'package:quickefi/utils/config/build/efi_build_options.dart';
import 'package:quickefi/utils/config/models/acpi/acpi_add_item.dart';
import 'package:quickefi/utils/config/services/config_service.dart';
import 'package:quickefi/utils/constant.dart';
import 'package:quickefi/utils/hardware/ssdt/ssdt_platform_catalog.dart';
import 'package:quickefi/utils/theme/oc_theme_service.dart';
import 'package:sp_util/sp_util.dart';

/// “生成引导”各步骤的共享计划与耦合层。
///
/// [ConfigService] 的 [ConfigModel] 仍是唯一事实源；这里只保存模型之外的
/// 产物（生成的 AML、UTBMap 路径、EDID 分配、主题选择、部署目标）并负责联动：
/// - 平台变化后刷新 SSDT 基础项，同时保留用户已选内容；
/// - 生成 EFI 时把各步骤的选择合并进 [EfiBuildOptions]。
class GuideSession extends ChangeNotifier {
  GuideSession({ConfigService? configService})
      : _configService = configService ?? ConfigService() {
    _platformSignature = _signatureOfModel();
    _reselectCatalog();
  }

  final ConfigService _configService;

  ConfigService get configService => _configService;

  // --- 平台联动 -------------------------------------------------------------

  String _platformSignature = '';

  String get platformSignature => _platformSignature;

  String _signatureOfModel() {
    final model = _configService.configModel;
    return '${model.cpuType.name}|${model.platformType.name}|'
        '${model.platformCode}|${model.darwinMajorVersion}';
  }

  /// 配置模型被修改后调用；只有平台/系统版本变化时才重算 SSDT 基础项。
  void onModelChanged() {
    final signature = _signatureOfModel();
    final platformChanged = signature != _platformSignature;
    if (platformChanged) {
      _platformSignature = signature;
      _reselectCatalog();
    }
    // 平台之外（SMBIOS、Kext、主题等）的修改也要让汇总页实时刷新。
    notifyListeners();
  }

  /// 高级配置直接写入模型后调用：只刷新界面，不重算 SSDT 计划。
  void notifyModelEdited() => notifyListeners();

  // --- SSDT ----------------------------------------------------------------

  /// 平台自动追加的预置 SSDT 中，被用户取消的路径。
  final Set<String> _excludedBasePaths = <String>{};

  /// 由本会话生成/导入并写入模型与 staging 的 AML 文件名。
  final Set<String> _ownedFiles = <String>{};

  /// 目录页可见的 SSDT 选项中，用户勾选的 key。
  Set<String> _selectedCatalogKeys = <String>{};

  /// 合并列表里勾选的内置预置文件（含 `.aml`）。
  final Set<String> _selectedAssetNames = <String>{};

  /// 用户提供的 ACPI 表目录（acpidump 输出或手工选择）；空表示本机提取。
  String _acpiSourceDirectory = '';

  String _stagingDirectory = '';

  Set<String> get excludedBasePaths => Set.unmodifiable(_excludedBasePaths);

  Set<String> get selectedCatalogKeys => Set.unmodifiable(_selectedCatalogKeys);

  Set<String> get selectedAssetNames => Set.unmodifiable(_selectedAssetNames);

  Set<String> get ownedFiles => Set.unmodifiable(_ownedFiles);

  String get acpiSourceDirectory => _acpiSourceDirectory;

  set acpiSourceDirectory(String value) {
    final trimmed = value.trim();
    if (trimmed == _acpiSourceDirectory) return;
    _acpiSourceDirectory = trimmed;
    notifyListeners();
  }

  /// 统一输出目录：所有生成/提取/导入的 AML 都落在这里，
  /// 生成 EFI 时作为唯一 `acpiSourceDirectory`。
  String get stagingDirectory => _stagingDirectory;

  Future<String> ensureStaging() async {
    if (_stagingDirectory.isNotEmpty) {
      await Directory(_stagingDirectory).create(recursive: true);
      return _stagingDirectory;
    }
    final support = await AppPaths.sub('guide_staging');
    _stagingDirectory = p.join(support, 'ACPI');
    await Directory(_stagingDirectory).create(recursive: true);
    return _stagingDirectory;
  }

  void _reselectCatalog() {
    final model = _configService.configModel;
    final items = SsdtPlatformCatalog.items(
      model.cpuType,
      model.platformType,
      model.platformCode,
    );
    final available = items.map((item) => item.key).toSet();
    final defaults = SsdtPlatformCatalog.defaultSelectedKeys(
      model.cpuType,
      model.platformType,
      model.platformCode,
    );
    _selectedCatalogKeys = <String>{
      ..._selectedCatalogKeys.where(available.contains),
      ...defaults,
    };
  }

  /// 同步基础项勾选状态；返回 true 表示选择发生变化。
  bool toggleCatalogKey(String key, bool selected) {
    if (selected) {
      if (!_selectedCatalogKeys.add(key)) return false;
    } else {
      if (!_selectedCatalogKeys.remove(key)) return false;
    }
    notifyListeners();
    return true;
  }

  void selectAllCatalogKeys(Iterable<String> keys) {
    final before = _selectedCatalogKeys.length;
    _selectedCatalogKeys.addAll(keys);
    if (_selectedCatalogKeys.length != before) notifyListeners();
  }

  void clearCatalogKeys() {
    if (_selectedCatalogKeys.isEmpty) return;
    _selectedCatalogKeys.clear();
    notifyListeners();
  }

  /// 同步内置预置项的勾选状态；返回 true 表示选择发生变化。
  bool toggleAssetName(String name, bool selected) {
    if (selected) {
      if (!_selectedAssetNames.add(name)) return false;
    } else {
      if (!_selectedAssetNames.remove(name)) return false;
    }
    notifyListeners();
    return true;
  }

  void clearSelectedAssetNames() {
    if (_selectedAssetNames.isEmpty) return;
    _selectedAssetNames.clear();
    notifyListeners();
  }

  /// 取消某个平台自动追加的预置 SSDT。
  void setBaseExcluded(String path, bool excluded) {
    final changed = excluded
        ? _excludedBasePaths.add(path)
        : _excludedBasePaths.remove(path);
    if (changed) notifyListeners();
  }

  bool isBaseExcluded(String path) => _excludedBasePaths.contains(path);

  /// 记录已写入 staging 的 AML（生成/提取/导入），并同步到配置模型。
  Future<void> registerAmlFiles(Iterable<File> files) async {
    final model = _configService.configModel;
    final existing = model.acpi.acpiAddItems.map((item) => item.path).toSet();
    final added = <AcpiAddItem>[];
    for (final file in files) {
      final name = p.basename(file.path);
      _ownedFiles.add(name);
      if (existing.contains(name)) continue;
      added.add(
        AcpiAddItem(
          path: name,
          enabled: true,
          comment: name.replaceAll('.aml', ''),
        ),
      );
    }
    if (added.isNotEmpty) {
      model.acpi.acpiAddItems = [...model.acpi.acpiAddItems, ...added];
    }
    await ensureStaging();
    _configService.ssdtSourceDirectory = _stagingDirectory;
    notifyListeners();
  }

  /// 移除本会话添加的 AML（同时删掉 staging 里的文件与模型条目）。
  Future<void> unregisterAmlFiles(Iterable<String> names) async {
    final removed = <String>{};
    for (final name in names) {
      if (_ownedFiles.remove(name)) removed.add(name);
    }
    if (removed.isEmpty) return;
    final model = _configService.configModel;
    model.acpi.acpiAddItems = model.acpi.acpiAddItems
        .where((item) => !removed.contains(item.path))
        .toList();
    if (_stagingDirectory.isNotEmpty) {
      for (final name in removed) {
        final file = File(p.join(_stagingDirectory, name));
        if (await file.exists()) {
          await file.delete();
        }
      }
    }
    notifyListeners();
  }

  // --- 主题 -----------------------------------------------------------------

  String _themeId = OcThemeService.builtInId;
  String? _themeOverlay;
  String _themeVariant = OcThemeService.builtInVariant;

  String get themeId => _themeId;

  String get themeVariant => _themeVariant;

  /// 选中主题的 `Resources/` 父目录；内置主题为 null。
  String? get themeOverlayResources => _themeOverlay;

  Future<void> applyTheme(OcThemeInfo theme) async {
    final previousJson = _configService.configModel.toJson();
    _themeId = theme.id;
    _themeOverlay = theme.builtIn ? null : theme.resourcesDirectory;
    _themeVariant = theme.variant.trim().isEmpty ? theme.id : theme.variant;
    _configService.configModel.misc.miscBoot.pickerVariant = _themeVariant;
    // 主题页的选择优先于高级配置里的旧 PickerVariant 覆盖。
    _configService.clearAdvancedOverridesForChanges(previousJson);
    SpUtil.putString(Constant.guideThemeId, theme.id);
    notifyListeners();
  }

  Future<void> clearTheme() => applyTheme(OcThemeService.builtInTheme);

  /// 启动时恢复上次选择的主题；主题已被删除则回落到内置。
  Future<void> restoreTheme() async {
    final id = SpUtil.getString(Constant.guideThemeId, defValue: '') ?? '';
    if (id.isEmpty || id == OcThemeService.builtInId) return;
    final theme = await OcThemeService.find(id);
    if (theme == null) {
      await clearTheme();
      return;
    }
    await applyTheme(theme);
  }

  // --- 生成出口 -------------------------------------------------------------

  /// 生成前把“模型之外”的选择写回模型：
  /// - 主题的 PickerVariant；
  /// - 已加入但可能因重新导入配置而丢失的 SSDT 条目。
  void applyToModel() {
    final model = _configService.configModel;
    if (_ownedFiles.isNotEmpty) {
      final existing = model.acpi.acpiAddItems.map((item) => item.path).toSet();
      final missing = _ownedFiles.where((name) => !existing.contains(name));
      if (missing.isNotEmpty) {
        model.acpi.acpiAddItems = [
          ...model.acpi.acpiAddItems,
          for (final name in missing)
            AcpiAddItem(
              path: name,
              enabled: true,
              comment: name.replaceAll('.aml', ''),
            ),
        ];
      }
    }
    final variant = _themeVariant.trim();
    if (variant.isNotEmpty) {
      model.misc.miscBoot.pickerVariant = variant;
    }
  }

  /// USB 是否已完成定制（UTBMap 已选中且 USBToolBox 就位）。
  bool get usbCustomized => _configService.isUsbCustomized();

  /// 生成 EFI 的统一选项。向导页、生成引导页都走这里，保证只有一条路径。
  EfiBuildOptions buildOptions() {
    final staging = _stagingDirectory.isNotEmpty ? _stagingDirectory : null;
    final legacy = _configService.ssdtSourceDirectory.trim();
    final source = staging ?? (legacy.isEmpty ? null : legacy);
    return EfiBuildOptions(
      acpiSourceDirectory: source,
      excludedAcpiPaths: Set.unmodifiable(_excludedBasePaths),
      themeOverlayResources: _themeOverlay,
    );
  }

  /// 当前选择摘要，用于“生成引导”页的汇总卡。
  Map<String, String> get summary => {
        '平台': _configService.plantformInfo,
        'SSDT': '${_selectedCatalogKeys.length} 项勾选'
            '${_selectedAssetNames.isEmpty ? '' : ' + ${_selectedAssetNames.length} 个预置'}'
            ' / ${_ownedFiles.length} 个文件',
        'USB': _configService.isUsbCustomized() ? '已应用 UTBMap' : '未定制',
        '主题': _themeId == OcThemeService.builtInId
            ? 'GoldenGate（内置）'
            : _themeVariant,
      };
}
