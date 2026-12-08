import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:quickefi/application/guide/guide_session.dart';
import 'package:quickefi/utils/config/advanced/advanced_overrides.dart';
import 'package:quickefi/utils/config/build/efi_build_options.dart';
import 'package:quickefi/utils/config/build/efi_build_pipeline.dart';
import 'package:quickefi/utils/config/presets/platform_profiles/platform_configs.dart';
import 'package:quickefi/utils/config/presets/platform_profiles/platform_profile.dart';
import 'package:quickefi/utils/config/models/enums/config_enums.dart';
import 'package:quickefi/utils/config/config_model.dart';
import 'package:quickefi/utils/config/models/device_properties/device_property_item.dart';
import 'package:quickefi/utils/config/models/device_properties/igpu_model.dart';
import 'package:quickefi/utils/config/presets/sections/config_device_properties.dart';
import 'package:quickefi/utils/config/models/platform_info/pi_generic.dart';
import 'package:quickefi/utils/config/services/apple_alc_resolver.dart';
import 'package:quickefi/utils/config/services/config_model_editor.dart';
import 'package:quickefi/utils/config/services/config_service.dart';
import 'package:quickefi/utils/config/services/config_session.dart';
import 'package:quickefi/utils/config/support/intel_igpu_memory_policy.dart';
import 'package:quickefi/utils/config/support/platform_properties.dart';
import 'package:quickefi/utils/config/support/smbios_compatibility.dart';
import 'package:quickefi/utils/hardware/config/hardware_config_auto_service.dart';
import 'package:quickefi/utils/device_util.dart';
import 'package:quickefi/utils/file_util.dart';

class ManualConfigController extends ChangeNotifier {
  ManualConfigController({GuideSession? guideSession})
      : _guideSession = guideSession;

  /// “生成引导”耦合层：平台/系统版本变化后同步 SSDT 基础项等计划。
  final GuideSession? _guideSession;

  final ConfigService _configService = ConfigService();
  late final ConfigModelEditor _editor = ConfigModelEditor(_configService);
  ConfigModelMode _mode = ConfigModelMode.manual;

  bool _isLoading = true;
  bool _isDisposed = false;

  int _platformBaseRevision = 0;
  int _smbiosRevision = 0;
  int _connectivityRevision = 0;
  int _igpuRevision = 0;
  int _sipRevision = 0;
  int _uefiSupportRevision = 0;
  int _normalRevision = 0;
  int _platformSelectionRevision = 0;

  List<DevicePropertyItem>? _igpuAdvancedItems;
  String? _igpuSourceDeviceId;

  PlatformModel? _cachedPlatformModel;
  CpuType? _cachedPlatformCpuType;
  PlatformType? _cachedPlatformType;

  bool get isLoading => _isLoading;

  int get platformBaseRevision => _platformBaseRevision;
  int get smbiosRevision => _smbiosRevision;
  int get connectivityRevision => _connectivityRevision;
  int get igpuRevision => _igpuRevision;
  int get sipRevision => _sipRevision;
  int get uefiSupportRevision => _uefiSupportRevision;
  int get normalRevision => _normalRevision;

  ConfigService get configService => _configService;
  ConfigModelEditor get editor => _editor;
  ConfigModel get model {
    activateSession();
    return _configService.configModel;
  }

  /// 高级编辑器的路径写回：只更新一个字段，并记录为高级覆盖。
  void applyAdvancedPath(
    List<Object> path,
    Object? value,
    List<AdvancedListItemAnchor?> anchors, {
    bool structural = false,
  }) {
    activateSession();
    _configService.applyAdvancedEdit(
      path: path,
      value: value,
      anchors: anchors,
      structural: structural,
      mode: _configService.configModelMode,
    );
    _configService.normalizeRuntimeConfigModel();
    _guideSession?.onModelChanged();
    if (!_isDisposed) {
      _normalRevision++;
      notifyListeners();
    }
  }

  /// 高级编辑器的写回入口；文本输入会静默写回，结构变化时再通知界面刷新。
  void applyAdvancedModel(ConfigModel model, {bool notify = false}) {
    _editor.applyAdvancedModel(model);
    _guideSession?.onModelChanged();
    if (notify && !_isDisposed) {
      _normalRevision++;
      notifyListeners();
    }
  }

  PlatformModel get platformModel {
    activateSession();
    final current = _configService.configModel;

    if (_cachedPlatformModel != null &&
        _cachedPlatformCpuType == current.cpuType &&
        _cachedPlatformType == current.platformType) {
      return _cachedPlatformModel!;
    }

    _cachedPlatformCpuType = current.cpuType;
    _cachedPlatformType = current.platformType;
    _cachedPlatformModel = Configs().configsRepository.getPlatformModel(
          current.cpuType,
          current.platformType,
        )!;

    return _cachedPlatformModel!;
  }

  Future<void> initialize(
    ConfigModel? initialModel, {
    ConfigModelMode mode = ConfigModelMode.manual,
  }) async {
    _setLoading(true);

    try {
      _mode = mode;
      _igpuAdvancedItems = null;
      _igpuSourceDeviceId = null;
      activateSession();
      if (initialModel != null) {
        _editor.setConfigModel(initialModel);
      } else {
        ConfigModel? recommended;
        try {
          recommended = await HardwareConfigAutoService.buildRecommended();
        } catch (_) {
          recommended = null;
        }
        _editor.setConfigModel(recommended ?? _defaultConfigModel());
      }
      _configService.normalizeRuntimeConfigModel();
      _configService.reapplyAdvancedOverrides();
      await Future.wait([
        _configService.getPlatformInfos(),
        _configService.ensureBluetoothNvramCatalog(),
        _configService.ensureEfiDriverCatalog(),
        AppleALCResolver.initialize(),
      ]);
      _ensureDefaultSmbios();
      _bumpAllVisible(notify: false);
      _guideSession?.onModelChanged();
    } finally {
      _setLoading(false);
    }
  }

  /// 重新读取本机硬件并覆盖当前配置，用于手动修改后的重置。
  Future<bool> resetFromHardware() async {
    _setLoading(true);
    try {
      final model = await HardwareConfigAutoService.buildRecommended(
        forceRefresh: true,
      );
      if (model == null) return false;
      _editor.setConfigModel(model);
      _configService.normalizeRuntimeConfigModel();
      _configService.reapplyAdvancedOverrides();
      _ensureDefaultSmbios();
      _bumpAllVisible(notify: false);
      _guideSession?.onModelChanged();
      return true;
    } catch (_) {
      return false;
    } finally {
      _setLoading(false);
    }
  }

  void activateSession() {
    if (_configService.configModelMode != _mode) {
      _configService.setConfigModelMode(_mode);
    }
  }

  void selectCpuType(CpuType cpuType) {
    activateSession();
    final current = _configService.configModel;

    if (current.cpuType == cpuType) {
      return;
    }

    final platformType = current.platformType;
    final defaultIndex = _configService.getDefaultPlatformInfoIndex(
      cpuType,
      platformType,
    );
    _selectPlatform(
      cpuType: cpuType,
      platformType: platformType,
      platformIndex: defaultIndex,
    );
  }

  void selectPlatformType(PlatformType platformType) {
    activateSession();
    final current = _configService.configModel;

    if (current.platformType == platformType) {
      return;
    }

    final cpuType = current.cpuType;
    final defaultIndex = _configService.getDefaultPlatformInfoIndex(
      cpuType,
      platformType,
    );
    _selectPlatform(
      cpuType: cpuType,
      platformType: platformType,
      platformIndex: defaultIndex,
    );
  }

  void _selectPlatform({
    required CpuType cpuType,
    required PlatformType platformType,
    required int platformIndex,
  }) {
    final revision = ++_platformSelectionRevision;
    final isCached = _configService
        .getCachedPlatformInfos(
          cpuType: cpuType,
          platformType: platformType,
        )
        .isNotEmpty;

    // 未缓存时等详情到达后一次刷新，避免卡片短暂消失造成布局抖动。
    _replacePlatformConfig(
      cpuType: cpuType,
      platformType: platformType,
      platformIndex: platformIndex,
      notify: isCached,
    );
    if (!isCached) {
      unawaited(_loadPlatformInfos(cpuType, platformType, revision));
    }
  }

  Future<void> _loadPlatformInfos(
    CpuType cpuType,
    PlatformType platformType,
    int revision,
  ) async {
    await _configService.getPlatformInfos(
      cpuType: cpuType,
      platformType: platformType,
    );

    if (_isDisposed || revision != _platformSelectionRevision) {
      return;
    }

    notifyListeners();
  }

  void selectPlatformInfo(int index) {
    activateSession();
    final current = _configService.configModel;
    final platformCode = Configs()
        .configsRepository
        .getPlatformModel(current.cpuType, current.platformType)!
        .codeAt(index);

    if (current.platformCode == platformCode) {
      return;
    }

    _replacePlatformConfig(
      cpuType: current.cpuType,
      platformType: current.platformType,
      platformIndex: index,
    );
  }

  void _replacePlatformConfig({
    required CpuType cpuType,
    required PlatformType platformType,
    required int platformIndex,
    bool notify = true,
  }) {
    final previousGeneric = _configService.configModel.platformInfo.generic;
    _igpuAdvancedItems = null;
    _igpuSourceDeviceId = null;
    _editor.setConfigModel(
      _configFor(
        cpuType,
        platformType,
        platformIndex,
      ),
    );
    _applyPlatformContextDefaults(previousGeneric);

    _clearPlatformModelCache();
    _configService.normalizeRuntimeConfigModel();
    // 平台联动会重设 SMBIOS 等字段，最后再把高级手工值写回。
    _configService.reapplyAdvancedOverrides();
    _guideSession?.onModelChanged();

    // 只刷新明确联动的板块：

    _bumpPlatformLinkedSections(notify: notify);
  }

  void _applyPlatformContextDefaults(PlatformInfoGeneric? previousGeneric) {
    final current = _configService.configModel;
    final platformEntry = Configs()
        .configsRepository
        .getPlatformModel(current.cpuType, current.platformType)
        ?.platforms[current.platformCode];

    final recommended = SMBIOSCompatibility.recommendForDarwinMajor(
      platformEntry?.smbiosOptions ?? const [],
      current.darwinMajorVersion,
      current: previousGeneric,
    );

    if (recommended != null) {
      current.platformInfo.generic = recommended.copyWith(
        processorType: current.platformInfo.generic?.processorType ?? 0,
      );
    }
    KextAccessor.applyCpuFriendRecommendation(current);
  }

  /// 首次进入/重置后，模型里的 SMBIOS 可能为空。
  ///
  /// 平台页会把首个候选项显示为已选，但不会写回模型；若不补上，
  /// 底部摘要没有 SMBIOS，直接生成 EFI 也会缺少机型信息。
  void _ensureDefaultSmbios() {
    final current = _configService.configModel;
    final existing = current.platformInfo.generic;
    if (existing != null && existing.systemProductName.trim().isNotEmpty) {
      return;
    }

    final platformEntry = Configs()
        .configsRepository
        .getPlatformModel(current.cpuType, current.platformType)
        ?.platforms[current.platformCode];
    final recommended = SMBIOSCompatibility.recommendForDarwinMajor(
      platformEntry?.smbiosOptions ?? const [],
      current.darwinMajorVersion,
      current: existing,
    );
    if (recommended == null) return;

    current.platformInfo.generic = recommended.copyWith(
      processorType: existing?.processorType ?? 0,
    );
    KextAccessor.applyCpuFriendRecommendation(current);
  }

  void update(void Function(ConfigModelEditor editor) action) {
    activateSession();
    final previousJson = _configService.configModel.toJson();
    action(_editor);
    _configService.clearAdvancedOverridesForChanges(previousJson);
    _configService.normalizeRuntimeConfigModel();
    _guideSession?.onModelChanged();
    _bumpNormal();
  }

  void updateIgpu(void Function(ConfigModelEditor editor) action) {
    activateSession();
    final previousJson = _configService.configModel.toJson();
    final previousIgpu = DevicePropertiesAccessor.getModel(
      _configService.configModel,
      ConfigDp.pciPath,
    );
    action(_editor);
    final igpu = DevicePropertiesAccessor.getModel(
      _configService.configModel,
      ConfigDp.pciPath,
    );
    if (igpu != null &&
        (igpu.sourceDeviceId.isEmpty || !identical(previousIgpu, igpu)) &&
        igpu.sourceDeviceId != _igpuSourceDeviceId &&
        (_igpuSourceDeviceId?.isNotEmpty ?? false)) {
      // 从预设切到 CPU 配置时节点会重建，恢复原始身份后再判断默认项。
      igpu.sourceDeviceId = _igpuSourceDeviceId!;
      IntelIgpuMemoryPolicy.applyDisplayDefaults(_configService.configModel);
    }
    _configService.clearAdvancedOverridesForChanges(previousJson);
    _configService.normalizeRuntimeConfigModel();
    _igpuRevision++;
    notifyListeners();
  }

  void selectIgpuMode(List<IgpuPropertyModel>? addList) {
    updateIgpu((editor) {
      final model = editor.configModel;
      var currentIgpu =
          DevicePropertiesAccessor.getModel(model, ConfigDp.pciPath);
      for (final device in model.deviceProperties.addList ?? []) {
        if (device.sourceDeviceId.isNotEmpty &&
            device.propertyItems.any((item) =>
                item.key?.toLowerCase() == 'aapl,ig-platform-id' ||
                item.key?.toLowerCase() == 'aapl,snb-platform-id')) {
          currentIgpu = device;
        }
      }
      if (currentIgpu != null) {
        DevicePropertiesAccessor.rememberIntelDeviceId(currentIgpu);
        if (currentIgpu.sourceDeviceId.isNotEmpty) {
          _igpuSourceDeviceId = currentIgpu.sourceDeviceId;
        }
      }
      if (IntelIgpuMemoryPolicy.hasManualDisplay(model)) {
        final keys =
            selectableIGPUDeviceProperties().map((item) => item.key).toSet();
        _igpuAdvancedItems = DevicePropertiesAccessor.getModel(
              model,
              ConfigDp.pciPath,
            )
                ?.propertyItems
                .where((item) => keys.contains(item.key))
                .map((item) => item.copyWith())
                .toList() ??
            [];
      }

      editor.updateDeviceProperties(
        addList
            ?.map((item) => item.copyWith(
                  sourceDeviceId: item.pciPath == ConfigDp.pciPath &&
                          item.sourceDeviceId.isEmpty
                      ? _igpuSourceDeviceId
                      : item.sourceDeviceId,
                ))
            .toList(),
      );
      IntelIgpuMemoryPolicy.applyManualDefault(model);
      if (IntelIgpuMemoryPolicy.hasManualDisplay(model) &&
          _igpuAdvancedItems != null) {
        DevicePropertiesAccessor.replaceIGPUProperties(model, {});
        DevicePropertiesAccessor.addIGPUProperties(model, _igpuAdvancedItems!);
      }
      IntelIgpuMemoryPolicy.applyDisplayDefaults(model);
    });
  }

  void updatePlatformBase(void Function(ConfigModelEditor editor) action) {
    activateSession();
    final previousJson = _configService.configModel.toJson();
    action(_editor);
    _editor.syncWifiOclpSupportForCurrentSelection();
    _configService.clearAdvancedOverridesForChanges(previousJson);
    _configService.normalizeRuntimeConfigModel();
    _platformBaseRevision++;
    _smbiosRevision++;
    _igpuRevision++;
    _sipRevision++;
    _uefiSupportRevision++;
    notifyListeners();
  }

  void notifyConfigChanged() {
    activateSession();
    _configService.normalizeRuntimeConfigModel();
    _bumpNormal();
  }

  void updateConnectivity(void Function(ConfigModelEditor editor) action) {
    activateSession();
    final previousJson = _configService.configModel.toJson();
    action(_editor);
    _configService.clearAdvancedOverridesForChanges(previousJson);
    _configService.normalizeRuntimeConfigModel();
    // USB 驱动/UTBMap 变化会影响后续生成步骤与「下一步」状态。
    _guideSession?.onModelChanged();
    _connectivityRevision++;
    _normalRevision++;
    notifyListeners();
  }

  void notifyConnectivityChanged() {
    activateSession();
    _configService.normalizeRuntimeConfigModel();
    _guideSession?.onModelChanged();
    _connectivityRevision++;
    _normalRevision++;
    notifyListeners();
  }

  void notifySmbiosChanged() {
    _smbiosRevision++;
    notifyListeners();
  }

  void notifyIgpuChanged() {
    _igpuRevision++;
    notifyListeners();
  }

  void notifySipChanged() {
    _sipRevision++;
    notifyListeners();
  }

  void notifyUefiSupportChanged() {
    _uefiSupportRevision++;
    notifyListeners();
  }

  Future<String> pickOutputDirectory(String currentDirectory) {
    if (Device.isWeb) return Future.value('');
    return FileUtils.openFileExplorer(currentDirectory);
  }

  Future<bool> exportEfi({
    EfiBuildOptions options = const EfiBuildOptions(),
  }) {
    activateSession();
    return EfiBuildPipeline(_configService).build(
      configModel: model,
      mode: _mode,
      options: options,
    );
  }

  /// 与 [exportEfi] 相同，但返回输出路径等信息，便于 UI 展示结果。
  Future<EfiBuildResult> exportEfiResult({
    EfiBuildOptions options = const EfiBuildOptions(),
  }) {
    activateSession();
    return EfiBuildPipeline(_configService).buildResult(
      configModel: model,
      mode: _mode,
      options: options,
    );
  }

  ConfigModel _defaultConfigModel() {
    return _configFor(
      CpuType.intel,
      PlatformType.desktop,
      _configService.getDefaultPlatformInfoIndex(
        CpuType.intel,
        PlatformType.desktop,
      ),
    );
  }

  ConfigModel _configFor(
    CpuType cpuType,
    PlatformType platformType,
    int platformIndex,
  ) {
    final model = Configs().configsRepository.createWithIndex(
          cpuType: cpuType,
          platformType: platformType,
          platformIndex: platformIndex,
        );
    IntelIgpuMemoryPolicy.applyManualDefault(model);
    IntelIgpuMemoryPolicy.applyDisplayDefaults(model);
    return model;
  }

  void _bumpPlatformLinkedSections({bool notify = true}) {
    _platformBaseRevision++;
    _smbiosRevision++;
    _igpuRevision++;
    _sipRevision++;
    _uefiSupportRevision++;
    if (notify) {
      notifyListeners();
    }
  }

  void _bumpNormal() {
    _normalRevision++;
    notifyListeners();
  }

  void _bumpAllVisible({bool notify = true}) {
    _platformBaseRevision++;
    _smbiosRevision++;
    _connectivityRevision++;
    _igpuRevision++;
    _sipRevision++;
    _uefiSupportRevision++;
    _normalRevision++;

    if (notify) {
      notifyListeners();
    }
  }

  void _setLoading(bool value) {
    if (_isLoading == value) {
      return;
    }

    _isLoading = value;
    notifyListeners();
  }

  void _clearPlatformModelCache() {
    _cachedPlatformModel = null;
    _cachedPlatformCpuType = null;
    _cachedPlatformType = null;
  }

  @override
  void dispose() {
    _isDisposed = true;
    super.dispose();
  }
}
