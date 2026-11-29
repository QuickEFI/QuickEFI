/// 高级配置编辑器的中文标签与分组信息。
///
/// 说明：OpenCore 的字段非常多，这里只对高频字段提供中文标签；
/// 未收录的字段会退化为可读的英文键名，保证完整可编辑性。
library;

const Map<String, String> _keyLabels = {
  // 顶层分区
  'acpi': 'ACPI',
  'booter': 'Booter',
  'deviceProperties': '设备属性',
  'kernel': '内核',
  'misc': '杂项',
  'nvram': 'NVRAM',
  'platformInfo': '平台信息',
  'uefi': 'UEFI',
  // ACPI
  'acpiAddItems': '添加表',
  'acpiDeleteItems': '删除表',
  'acpiPatchItems': '重命名补丁',
  'acpiQuirks': 'ACPI 开关',
  // Booter
  'booterMmioWhitelistItems': 'MMIO 白名单',
  'booterPatchItems': '内存补丁',
  'booterQuirks': 'Booter 开关',
  // DeviceProperties
  'addList': '条目',
  'deleteList': '条目',
  'pciPath': 'PCI 路径',
  'sourceDeviceId': '来源设备',
  'propertyItems': '属性条目',
  'display': '用于显示输出',
  // Kernel
  'kernelKexts': '内核扩展',
  'kernelBlockItems': '阻止加载',
  'kernelForceItems': '强制加载',
  'kernelPatchItems': '内核补丁',
  'kernelEmulate': 'CPU 仿冒',
  'kernelQuirks': '内核开关',
  'kernelScheme': '内核方案',
  // Misc
  'MiscBoot': '引导菜单',
  'MiscDebug': '调试',
  'MiscSecurity': '安全',
  'MiscToolsItems': '工具',
  'miscBoot': '引导菜单',
  'miscDebug': '调试',
  'miscSecurity': '安全',
  'miscToolsItems': '工具',
  // NVRAM
  'Add': '添加变量',
  'Delete': '删除变量',
  'LegacySchema': '旧版变量',
  // PlatformInfo
  'Generic': '机型信息',
  'Memory': '内存信息',
  'SMBIOS': 'SMBIOS',
  'DataHub': 'DataHub',
  'SerialInfo': '序列号信息',
  'PlatformNVRAM': '平台 NVRAM',
  // UEFI
  'uefiDriversItems': '驱动列表',
  'uefiQuirks': 'UEFI 开关',
  'uefiProtocolOverrides': '协议覆盖',
  'uefiReservedMemory': '保留内存',
  'ReservedMemory': '保留内存表',
  'uefiApfs': 'APFS',
  'uefiAppleInput': 'Apple 输入',
  'uefiAudio': '音频',
  'uefiInput': '输入',
  'uefiOutput': '输出',
  // 通用条目字段
  'Enabled': '启用',
  'Path': '路径',
  'Comment': '备注',
  'Arguments': '参数',
  'LoadEarly': '提前加载',
  'BundlePath': 'Bundle 路径',
  'ExecutablePath': '可执行文件',
  'PlistPath': 'Info.plist 路径',
  'MinKernel': '最低内核',
  'MaxKernel': '最高内核',
  'Arch': '架构',
  'Name': '名称',
  'Key': '键',
  'key': '键',
  'Value': '值',
  'value': '值',
  'Type': '类型',
  'type': '类型',
  'dataType': '数据类型',
  'All': '全部',
  'TableSignature': '表签名',
  'OemTableId': 'OEM 表 ID',
  'TableLength': '表长度',
  'Count': '数量',
  'Base': '基址',
  'BaseSkip': '起始跳过',
  'Find': '查找',
  'Replace': '替换',
  'Mask': '掩码',
  'ReplaceMask': '替换掩码',
  'Limit': '限制',
  'Skip': '跳过',
  'Address': '地址',
  'Size': '大小',
  'Strategy': '策略',
  'Identifier': '标识符',
  'Auxiliary': '辅助项',
  'Flavour': '图标风格',
  'FullNvramAccess': '完整 NVRAM 访问',
  'RealPath': '真实路径',
  'TextMode': '文本模式',
  // 常见开关字段
  'AllowRelocationBlock': '允许重定位块',
  'AvoidRuntimeDefrag': '避免运行时碎片整理',
  'ClearTaskSwitchBit': '清除任务切换位',
  'DevirtualiseMmio': '解虚拟化 MMIO',
  'DisableSingleUser': '禁用单用户模式',
  'DisableVariableWrite': '禁用变量写入',
  'DiscardHibernateMap': '丢弃休眠内存映射',
  'EnableSafeModeSlide': '启用安全模式 Slide',
  'EnableWriteUnprotector': '启用写保护解除',
  'FixupAppleEfiImages': '修复 Apple EFI 镜像',
  'ForceBooterSignature': '强制 Booter 签名',
  'ForceExitBootServices': '强制退出启动服务',
  'ProtectMemoryRegions': '保护内存区域',
  'ProtectSecureBoot': '保护安全启动',
  'ProtectUefiServices': '保护 UEFI 服务',
  'ProvideCustomSlide': '提供自定义 Slide',
  'ProvideMaxSlide': '最大 Slide',
  'RebuildAppleMemoryMap': '重建 Apple 内存映射',
  'ResizeAppleGpuBars': '调整 Apple GPU BAR',
  'SetupVirtualMap': '建立虚拟内存映射',
  'SignalAppleOS': '标记 Apple 系统',
  'SyncRuntimePermissions': '同步运行时权限',
  // 平台信息
  'Automatic': '自动',
  'CustomMemory': '自定义内存',
  'UpdateDataHub': '更新 DataHub',
  'UpdateNVRAM': '更新 NVRAM',
  'UpdateSMBIOS': '更新 SMBIOS',
  'UseRawUuidEncoding': '原始 UUID 编码',
  'UpdateSMBIOSMode': 'SMBIOS 更新方式',
  'SystemProductName': '机型',
  'SystemSerialNumber': '序列号',
  'MLB': '主板序列号',
  'SystemUUID': '系统 UUID',
  'ROM': 'ROM',
  'ProcessorType': '处理器类型',
  'SystemMemoryStatus': '内存状态',
  'AdviseFeatures': '建议特性',
  'MaxBIOSVersion': '最高 BIOS 版本',
  'SpoofVendor': '伪装厂商',
  'SystemProductNameRelatedCPU': '机型对应 CPU',
  // 引导菜单
  'Timeout': '等待时间',
  'ShowPicker': '显示选择器',
  'HideAuxiliary': '隐藏辅助项',
  'PickerMode': '选择器模式',
  'PickerAttributes': '选择器属性',
  'PickerVariant': '选择器主题',
  'PickerAudioAssist': '选择器语音辅助',
  'PollAppleHotKeys': '轮询 Apple 热键',
  'TakeoffDelay': '启动延迟',
  'HibernateMode': '休眠模式',
  'HibernateSkipsPicker': '休眠跳过选择器',
  'LauncherOption': '启动项选项',
  'LauncherPath': '启动项路径',
  'InstanceIdentifier': '实例标识',
  'ConsoleAttributes': '控制台属性',
  // 调试
  'AppleDebug': 'Apple 调试',
  'ApplePanic': 'Apple 崩溃日志',
  'DisableWatchDog': '禁用看门狗',
  'DisplayDelay': '显示延迟',
  'DisplayLevel': '显示等级',
  'LogModules': '日志模块',
  'SysReport': '系统报告',
  'Target': '目标',
  // 安全
  'AllowSetDefault': '允许设为默认启动',
  'ApECID': 'ApECID',
  'AuthRestart': '授权重启',
  'BlacklistAppleUpdate': '屏蔽 Apple 更新',
  'DmgLoading': 'DMG 加载策略',
  'EnablePassword': '启用密码',
  'ExposeSensitiveData': '暴露敏感数据',
  'HaltLevel': '停机等级',
  'PasswordHash': '密码哈希',
  'PasswordSalt': '密码盐',
  'ScanPolicy': '扫描策略',
  'SecureBootModel': '安全启动机型',
  'Vault': 'Vault',
  // UEFI
  'ConnectDrivers': '连接驱动',
  'ActivateHpetSupport': '启用 HPET',
  'DisableSecurityPolicy': '禁用安全策略',
  'EnableVectorAcceleration': '启用向量加速',
  'EnableVmx': '启用 VMX',
  'ExitBootServicesDelay': '退出启动服务延迟',
  'ForceOcWriteFlash': '强制 OC 写 Flash',
  'ForgeUefiSupport': '伪造 UEFI 支持',
  'IgnoreInvalidFlexRatio': '忽略无效 Flex Ratio',
  'ReleaseUsbOwnership': '释放 USB 控制权',
  'ReloadOptionRoms': '重载 Option ROM',
  'RequestBootVarRouting': '请求启动变量路由',
  'ResizeGpuBars': '调整 GPU BAR',
  'ResizeUsePciRbIo': '使用 PCI RB IO 调整',
  'ShimRetainProtocol': 'Shim 保留协议',
  'TscSyncTimeout': 'TSC 同步超时',
  'UnblockFsConnect': '解除文件系统连接阻塞',
  'EnableJumpstart': '启用 Jumpstart',
  'GlobalConnect': '全局连接',
  'HideVerbose': '隐藏详细输出',
  'JumpstartHotPlug': '热插拔 Jumpstart',
  'MinDate': '最早日期',
  'MinVersion': '最低版本',
  'Resolution': '分辨率',
  'ConsoleMode': '控制台模式',
  'TextRenderer': '文本渲染器',
  'UIScale': '界面缩放',
  'ProvideConsoleGop': '提供 Console GOP',
  'DirectGopRendering': '直接 GOP 渲染',
  'ForceResolution': '强制分辨率',
  'GopBurstMode': 'GOP 突发模式',
  'GopPassThrough': 'GOP 直通',
  'IgnoreTextInGraphics': '忽略图形中的文本',
  'InitialMode': '初始模式',
  'ReconnectGraphicsOnConnect': '连接时重连显卡',
  'ReconnectOnResChange': '分辨率变化时重连',
  'ReplaceTabWithSpace': '用空格替换 Tab',
  'SanitiseClearScreen': '清理清屏',
  'UgaPassThrough': 'UGA 直通',
  'AppleEvent': 'Apple 事件',
  'CustomDelays': '自定义延迟',
  'GraphicsInputMirroring': '图形输入镜像',
  'KeyInitialDelay': '按键初始延迟',
  'KeySubsequentDelay': '按键后续延迟',
  'PointerDwellClickTimeout': '指针悬停点击超时',
  'PointerDwellDoubleClickTimeout': '指针悬停双击超时',
  'PointerDwellRadius': '指针悬停半径',
  'PointerPollMask': '指针轮询掩码',
  'PointerPollMax': '指针最大轮询',
  'PointerPollMin': '指针最小轮询',
  'PointerSpeedDiv': '指针速度除数',
  'PointerSpeedMul': '指针速度乘数',
  'KeyFiltering': '按键过滤',
  'KeyForgetThreshold': '按键遗忘阈值',
  'KeySupport': '按键支持',
  'KeySupportMode': '按键支持模式',
  'KeySwap': '交换按键',
  'PointerSupport': '指针支持',
  'PointerSupportMode': '指针支持模式',
  'TimerResolution': '定时器分辨率',
  'AudioCodec': '音频 Codec',
  'AudioDevice': '音频设备',
  'AudioOutMask': '音频输出掩码',
  'AudioSupport': '音频支持',
  'DisconnectHda': '断开 HDA',
  'MaximumGain': '最大增益',
  'MinimumAssistGain': '最小辅助增益',
  'MinimumAudibleGain': '最小可听增益',
  'PlayChime': '播放启动音',
  'ResetTrafficClass': '重置流量类别',
  'SetupDelay': '设置延迟',
  // 内核
  'AppleCpuPmCfgLock': 'AppleCpuPmCfgLock',
  'AppleXcpmCfgLock': 'AppleXcpmCfgLock',
  'AppleXcpmExtraMsrs': '额外 XCPM MSR',
  'AppleXcpmForceBoost': '强制 XCPM 加速',
  'CustomSMBIOSGuid': '自定义 SMBIOS GUID',
  'CustomPciSerialDevice': '自定义 PCI 序列号',
  'DisableIoMapper': '禁用 IOMMU 映射',
  'DisableIoMapperMapping': '禁用 IOMMU 映射表',
  'DisableLinkeditJettison': '禁用 Linkedit Jettison',
  'DisableRtcChecksum': '禁用 RTC 校验',
  'ExtendBTFeatureFlags': '扩展蓝牙特性',
  'ExternalDiskIcons': '外置磁盘图标',
  'ForceAquantiaEthernet': '强制 Aquantia 网卡',
  'ForceSecureBootScheme': '强制安全启动方案',
  'IncreasePciBarSize': '增大 PCI BAR',
  'LapicKernelPanic': 'LAPIC 内核崩溃',
  'LegacyCommpage': '旧版 Commpage',
  'PanicNoKextDump': '崩溃时不导出 Kext',
  'PowerTimeoutKernelPanic': '电源超时内核崩溃',
  'ProvideCurrentCpuInfo': '提供当前 CPU 信息',
  'SetApfsTrimTimeout': 'APFS Trim 超时',
  'ThirdPartyDrives': '第三方硬盘',
  'XhciPortLimit': '解除 XHCI 端口限制',
  'Cpuid1Data': 'CPUID1 数据',
  'Cpuid1Mask': 'CPUID1 掩码',
  'DummyPowerManagement': '模拟电源管理',
  'CustomKernel': '自定义内核',
  'FuzzyMatch': '模糊匹配',
  'KernelArch': '内核架构',
  'KernelCache': '内核缓存',
  // ACPI 开关
  'FadtEnableReset': 'FADT 启用重启',
  'NormalizeHeaders': '规范化表头',
  'RebaseRegions': '重定位区域',
  'ResetHwSig': '重置硬件签名',
  'ResetLogoStatus': '重置 Logo 状态',
  'SyncTableIds': '同步表 ID',
  // 驱动
  'FirmwareVolume': '固件卷',
  'DeviceProperties': '设备属性',
  'HashServices': '哈希服务',
  'OSInfo': 'OS 信息',
  'PciIo': 'PciIo',
  'UnicodeCollation': 'Unicode 排序',
};

const Map<String, List<String>> _valueOptions = {
  'PickerMode': ['Builtin', 'External', 'Apple'],
  'PickerVariant': ['Auto', 'Acidanthera', 'AcidantheraGoldenGate'],
  'HibernateMode': ['None', 'Auto', 'Shadow', 'RTC'],
  'LauncherOption': ['Disabled', 'Full', 'Short'],
  'SecureBootModel': ['Disabled', 'Default', 'j137', 'j185', 'j213', 'j223', 'j230', 'j236'],
  'Vault': ['Secure', 'Auto', 'Optional'],
  'DmgLoading': ['Signed', 'Any'],
  'UpdateSMBIOSMode': ['Create', 'Custom', 'Overwrite'],
  'KernelArch': ['Auto', 'i386', 'x86_64'],
  'KernelCache': ['Auto', 'Cache', 'None'],
  'Arch': ['Any', 'i386', 'x86_64'],
  'TextRenderer': ['BuiltinGraphics', 'BuiltinText', 'SystemGraphics', 'SystemText', 'SystemGeneric'],
  'GopPassThrough': ['Disabled', 'Enabled', 'Apple'],
  'AppleEvent': ['Auto', 'Builtin', 'OEM'],
  'PlayChime': ['Auto', 'Enabled', 'Disabled'],
  'Strategy': ['Disable', 'Link', 'None'],
  'SystemMemoryStatus': ['Auto', 'Upgradeable', 'Soldered'],
};

const Set<String> _mapLikeNullKeys = {
  'Generic',
  'Memory',
  'SMBIOS',
  'DataHub',
  'SerialInfo',
  'PlatformNVRAM',
};

const Set<String> _byteListNullKeys = {
  'ROM',
  'Cpuid1Data',
  'Cpuid1Mask',
  'Find',
  'Replace',
  'Mask',
  'ReplaceMask',
  'OemTableId',
  'TableSignature',
};

/// 空值首次填写时的数据结构。
enum AdvancedNullSeed { map, bytes, text }

AdvancedNullSeed advancedNullSeedFor(String key) {
  if (_byteListNullKeys.contains(key)) return AdvancedNullSeed.bytes;
  if (_mapLikeNullKeys.contains(key)) return AdvancedNullSeed.map;
  return AdvancedNullSeed.text;
}

/// 结构体为空时的初始字段，避免出现“空对象没有任何可编辑项”。
Map<String, dynamic> advancedMapSeedFor(String key) {
  if (key == 'Generic') {
    return <String, dynamic>{
      'AdviseFeatures': false,
      'MLB': '',
      'MaxBIOSVersion': false,
      'ProcessorType': 0,
      'ROM': null,
      'SpoofVendor': true,
      'SystemMemoryStatus': 'Auto',
      'SystemProductName': '',
      'SystemSerialNumber': '',
      'SystemUUID': '',
      'comment': '',
      'systemProductNameRelatedCPU': '',
    };
  }
  return <String, dynamic>{};
}

/// 把字段键转成可读标签；未收录时拆分驼峰。
String advancedKeyLabel(String key) {
  final mapped = _keyLabels[key];
  if (mapped != null) return mapped;

  final buffer = StringBuffer();
  for (var i = 0; i < key.length; i++) {
    final char = key[i];
    if (i > 0 && char.toUpperCase() == char && char.toLowerCase() != char) {
      final prev = key[i - 1];
      if (prev.toLowerCase() == prev) buffer.write(' ');
    }
    buffer.write(char);
  }
  final text = buffer.toString().replaceAll('_', ' ').trim();
  if (text.isEmpty) return key;
  return text[0].toUpperCase() + text.substring(1);
}

/// 已知枚举字段的可选值。
List<String>? advancedValueOptions(String key) => _valueOptions[key];

/// 判断某个键是否承载“对象列表”（空列表也应显示添加入口）。
bool advancedIsMapListKey(String key, String parentKey) {
  if (advancedItemTemplate(key).isNotEmpty) return true;
  return parentKey == 'addList' ||
      parentKey == 'deleteList' ||
      parentKey == 'propertyItems';
}

/// 列表新增时的默认模板。
Map<String, dynamic> advancedItemTemplate(String listKey) {
  switch (listKey) {
    case 'acpiAddItems':
      return {'Comment': '', 'Enabled': true, 'Path': ''};
    case 'acpiDeleteItems':
      return {
        'All': false,
        'Comment': '',
        'Enabled': true,
        'OemTableId': null,
        'TableLength': 0,
        'TableSignature': null,
      };
    case 'acpiPatchItems':
      return {
        'Base': '',
        'BaseSkip': 0,
        'Comment': '',
        'Count': 0,
        'Enabled': true,
        'Find': null,
        'Limit': 0,
        'Mask': null,
        'OemTableId': null,
        'Replace': null,
        'ReplaceMask': null,
        'Skip': 0,
        'TableLength': 0,
        'TableSignature': null,
      };
    case 'booterMmioWhitelistItems':
      return {'Address': 0, 'Comment': '', 'Enabled': true};
    case 'booterPatchItems':
      return {
        'Arch': 'Any',
        'Comment': '',
        'Count': 0,
        'Enabled': true,
        'Find': null,
        'Identifier': '',
        'Limit': 0,
        'Mask': null,
        'MaxKernel': '',
        'MinKernel': '',
        'Replace': null,
        'ReplaceMask': null,
        'Skip': 0,
      };
    case 'kernelKexts':
      return {
        'BundlePath': '',
        'Comment': '',
        'Enabled': true,
        'ExecutablePath': '',
        'PlistPath': '',
        'MinKernel': '',
        'MaxKernel': '',
        'Arch': 'Any',
      };
    case 'kernelBlockItems':
      return {
        'Arch': 'Any',
        'Comment': '',
        'Enabled': true,
        'Identifier': '',
        'MaxKernel': '',
        'MinKernel': '',
        'Strategy': 'Disable',
      };
    case 'kernelForceItems':
      return {
        'Arch': 'Any',
        'BundlePath': '',
        'Comment': '',
        'Enabled': true,
        'ExecutablePath': '',
        'Identifier': '',
        'MaxKernel': '',
        'MinKernel': '',
        'PlistPath': '',
      };
    case 'kernelPatchItems':
      return {
        'Arch': 'Any',
        'Base': '',
        'Comment': '',
        'Count': 0,
        'Enabled': true,
        'Find': null,
        'Identifier': '',
        'Limit': 0,
        'Mask': null,
        'MaxKernel': '',
        'MinKernel': '',
        'Replace': null,
        'ReplaceMask': null,
        'Skip': 0,
      };
    case 'uefiDriversItems':
      return {
        'Arguments': '',
        'Comment': '',
        'Enabled': true,
        'LoadEarly': false,
        'Path': '',
      };
    case 'MiscToolsItems':
    case 'miscToolsItems':
      return {
        'Arguments': '',
        'Auxiliary': false,
        'Comment': '',
        'Enabled': true,
        'Flavour': '',
        'FullNvramAccess': false,
        'Name': '',
        'Path': '',
        'RealPath': false,
        'TextMode': false,
      };
    case 'ReservedMemory':
      return {'Address': 0, 'Comment': '', 'Enabled': true, 'Size': 0, 'Type': ''};
    case 'propertyItems':
      return {
        'key': '',
        'dataType': 'string',
        'value': '',
        'comment': '',
        'display': true,
      };
    case 'addList':
      return {
        'pciPath': '',
        'propertyItems': <dynamic>[],
      };
    case 'deleteList':
      return {
        'pciPath': '',
        'propertyItems': <dynamic>[],
      };
    default:
      return <String, dynamic>{};
  }
}

/// 根据已有条目推导模板：首个条目的键，值按类型归零。
Map<String, dynamic> advancedItemTemplateFromExisting(
  Map<String, dynamic> sample,
  String listKey,
) {
  final explicit = advancedItemTemplate(listKey);
  if (explicit.isNotEmpty) return explicit;

  final result = <String, dynamic>{};
  for (final entry in sample.entries) {
    final value = entry.value;
    if (value is bool) {
      result[entry.key] = false;
    } else if (value is int) {
      result[entry.key] = 0;
    } else if (value is double) {
      result[entry.key] = 0.0;
    } else if (value is List) {
      result[entry.key] = <dynamic>[];
    } else if (value is Map) {
      result[entry.key] = <String, dynamic>{};
    } else {
      result[entry.key] = '';
    }
  }
  if (result.containsKey('Enabled')) result['Enabled'] = true;
  return result;
}
