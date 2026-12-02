/// 可自动更新的 Kext 目录。
///
/// 只收录本项目中实际存在的 Kext Bundle，避免出现“列表里有、安装时找不到”的空条目。
class KextUpdateEntry {
  const KextUpdateEntry({
    required this.id,
    required this.owner,
    required this.repo,
    required this.bundles,
    required this.group,
    this.note = '',
    this.host = githubHost,
    this.packageUrl,
    this.packageVersion = 'nightly',
  });

  /// 默认更新源。非 GitHub 的实例（如 Gitea）需显式指定 [host]。
  static const String githubHost = 'https://github.com';

  final String id;
  final String owner;
  final String repo;
  final List<String> bundles;
  final String group;
  final String note;

  /// 仓库所在站点，例如 `https://git.chefkiss.dev`。
  final String host;

  /// 没有 Release、只提供 Generic 包时，直接指定包的下载地址。
  final String? packageUrl;

  /// Generic 包的版本标识（本身通常不带版本号，统一标记为 nightly）。
  final String packageVersion;

  bool get isGithub => host == githubHost;

  /// 滚动构建：没有语义化版本，每次检查都可重新安装。
  bool get isRolling => packageUrl != null;

  String get repoLabel {
    if (isGithub) return '$owner/$repo';
    final hostName = Uri.tryParse(host)?.host ?? host;
    return '$owner/$repo · $hostName';
  }

  String get webBase => '$host/$owner/$repo';

  String get releasesUrl => '$webBase/releases';
}

class KextUpdateCatalog {
  const KextUpdateCatalog._();

  static const String groupCore = '核心';
  static const String groupNetwork = '网络与蓝牙';
  static const String groupInputStorage = '输入与存储';
  static const String groupOther = '其他';

  static const List<String> groups = [
    groupCore,
    groupNetwork,
    groupInputStorage,
    groupOther,
  ];

  static const List<KextUpdateEntry> entries = [
    KextUpdateEntry(
      id: 'Lilu',
      owner: 'acidanthera',
      repo: 'Lilu',
      bundles: ['Lilu'],
      group: groupCore,
      note: '多数 Kext 的前置依赖',
    ),
    KextUpdateEntry(
      id: 'VirtualSMC',
      owner: 'acidanthera',
      repo: 'VirtualSMC',
      bundles: [
        'VirtualSMC',
        'SMCProcessor',
        'SMCSuperIO',
        'SMCBatteryManager',
        'SMCLightSensor',
        'SMCDellSensors',
      ],
      group: groupCore,
    ),
    KextUpdateEntry(
      id: 'WhateverGreen',
      owner: 'acidanthera',
      repo: 'WhateverGreen',
      bundles: ['WhateverGreen'],
      group: groupCore,
      note: '显卡补丁',
    ),
    KextUpdateEntry(
      id: 'AppleALC',
      owner: 'acidanthera',
      repo: 'AppleALC',
      bundles: ['AppleALC'],
      group: groupCore,
      note: '声卡驱动',
    ),
    KextUpdateEntry(
      id: 'RestrictEvents',
      owner: 'acidanthera',
      repo: 'RestrictEvents',
      bundles: ['RestrictEvents'],
      group: groupCore,
    ),
    KextUpdateEntry(
      id: 'NVMeFix',
      owner: 'acidanthera',
      repo: 'NVMeFix',
      bundles: ['NVMeFix'],
      group: groupCore,
    ),
    KextUpdateEntry(
      id: 'CPUFriend',
      owner: 'acidanthera',
      repo: 'CPUFriend',
      bundles: ['CPUFriend', 'CPUFriendDataProvider'],
      group: groupCore,
    ),
    KextUpdateEntry(
      id: 'CryptexFixup',
      owner: 'acidanthera',
      repo: 'CryptexFixup',
      bundles: ['CryptexFixup'],
      group: groupCore,
    ),
    KextUpdateEntry(
      id: 'FeatureUnlock',
      owner: 'acidanthera',
      repo: 'FeatureUnlock',
      bundles: ['FeatureUnlock'],
      group: groupCore,
    ),
    KextUpdateEntry(
      id: 'BrightnessKeys',
      owner: 'acidanthera',
      repo: 'BrightnessKeys',
      bundles: ['BrightnessKeys'],
      group: groupCore,
    ),
    KextUpdateEntry(
      id: 'HibernationFixup',
      owner: 'acidanthera',
      repo: 'HibernationFixup',
      bundles: ['HibernationFixup'],
      group: groupCore,
    ),
    KextUpdateEntry(
      id: 'CpuTscSync',
      owner: 'acidanthera',
      repo: 'CpuTscSync',
      bundles: ['CpuTscSync'],
      group: groupCore,
    ),
    KextUpdateEntry(
      id: 'CpuTopologyRebuild',
      owner: 'b00t0x',
      repo: 'CpuTopologyRebuild',
      bundles: ['CpuTopologyRebuild'],
      group: groupCore,
    ),
    KextUpdateEntry(
      id: 'AppleMCEReporterDisabler',
      owner: 'acidanthera',
      repo: 'AppleMCEReporterDisabler',
      bundles: ['AppleMCEReporterDisabler'],
      group: groupCore,
    ),
    KextUpdateEntry(
      id: 'IntelMausi',
      owner: 'acidanthera',
      repo: 'IntelMausi',
      bundles: ['IntelMausi'],
      group: groupNetwork,
      note: 'Intel 有线网卡',
    ),
    KextUpdateEntry(
      id: 'RealtekRTL8111',
      owner: 'Mieze',
      repo: 'RTL8111_driver_for_OS_X',
      bundles: ['RealtekRTL8111'],
      group: groupNetwork,
    ),
    KextUpdateEntry(
      id: 'LucyRTL8125Ethernet',
      owner: 'Mieze',
      repo: 'LucyRTL8125Ethernet',
      bundles: ['LucyRTL8125Ethernet'],
      group: groupNetwork,
      note: '2.5G 有线网卡',
    ),
    KextUpdateEntry(
      id: 'AtherosE2200Ethernet',
      owner: 'Mieze',
      repo: 'AtherosE2200Ethernet',
      bundles: ['AtherosE2200Ethernet'],
      group: groupNetwork,
    ),
    KextUpdateEntry(
      id: 'AirportBrcmFixup',
      owner: 'acidanthera',
      repo: 'AirportBrcmFixup',
      bundles: ['AirportBrcmFixup'],
      group: groupNetwork,
      note: '博通无线网卡',
    ),
    KextUpdateEntry(
      id: 'BrcmPatchRAM',
      owner: 'acidanthera',
      repo: 'BrcmPatchRAM',
      bundles: [
        'BlueToolFixup',
        'BrcmFirmwareData',
        'BrcmFirmwareRepo',
        'BrcmPatchRAM3',
        'BrcmPatchRAM2',
        'BrcmNonPatchRAM2',
        'BrcmBluetoothInjector',
      ],
      group: groupNetwork,
      note: '博通蓝牙',
    ),
    KextUpdateEntry(
      id: 'IntelBluetoothFirmware',
      owner: 'OpenIntelWireless',
      repo: 'IntelBluetoothFirmware',
      bundles: [
        'IntelBluetoothFirmware',
        'IntelBTPatcher',
        'IntelBluetoothInjector',
      ],
      group: groupNetwork,
      note: 'Intel 蓝牙',
    ),
    KextUpdateEntry(
      id: 'itlwm',
      owner: 'OpenIntelWireless',
      repo: 'itlwm',
      bundles: ['itlwm'],
      group: groupNetwork,
      note: 'Intel 无线网卡（非 AirportItlwm 分支）',
    ),
    KextUpdateEntry(
      id: 'USBToolBox',
      owner: 'USBToolBox',
      repo: 'kext',
      bundles: ['USBToolBox'],
      group: groupInputStorage,
      note: '配合 UTBMap.kext 使用',
    ),
    KextUpdateEntry(
      id: 'VoodooPS2',
      owner: 'acidanthera',
      repo: 'VoodooPS2',
      bundles: ['VoodooPS2Controller'],
      group: groupInputStorage,
      note: 'PS/2 键盘触控板',
    ),
    KextUpdateEntry(
      id: 'VoodooI2C',
      owner: 'VoodooI2C',
      repo: 'VoodooI2C',
      bundles: [
        'VoodooI2C',
        'VoodooI2CHID',
        'VoodooI2CSynaptics',
        'VoodooI2CELAN',
        'VoodooI2CFTE',
        'VoodooI2CAtmelMXT',
        'VoodooInput',
      ],
      group: groupInputStorage,
      note: 'I2C 触控板',
    ),
    KextUpdateEntry(
      id: 'RealtekCardReader',
      owner: '0xFireWolf',
      repo: 'RealtekCardReader',
      bundles: ['RealtekCardReader', 'RealtekCardReaderFriend'],
      group: groupInputStorage,
      note: '读卡器',
    ),
    KextUpdateEntry(
      id: 'NootRX',
      owner: 'AppleHax',
      repo: 'NootRX',
      host: 'https://git.chefkiss.dev',
      packageUrl:
          'https://git.chefkiss.dev/api/packages/AppleHax/generic/NootRX/nightly/Artifacts.zip',
      bundles: ['NootRX'],
      group: groupOther,
      note: 'AMD RX 显卡（ChefKiss nightly 包）',
    ),
    KextUpdateEntry(
      id: 'NootedRed',
      owner: 'AppleHax',
      repo: 'NootedRed',
      host: 'https://git.chefkiss.dev',
      bundles: ['NootedRed'],
      group: groupOther,
      note: 'AMD APU 核显（ChefKiss 发布）',
    ),
    KextUpdateEntry(
      id: 'SMCAMDProcessor',
      owner: 'trulyspinach',
      repo: 'SMCAMDProcessor',
      bundles: ['SMCAMDProcessor', 'AMDRyzenCPUPowerManagement'],
      group: groupOther,
      note: 'AMD CPU 传感器与电源管理',
    ),
    KextUpdateEntry(
      id: 'AsusSMC',
      owner: 'hieplpvip',
      repo: 'AsusSMC',
      bundles: ['AsusSMC'],
      group: groupOther,
      note: '华硕笔记本功能键',
    ),
    KextUpdateEntry(
      id: 'YogaSMC',
      owner: 'zhen-zen',
      repo: 'YogaSMC',
      bundles: ['YogaSMC'],
      group: groupOther,
      note: '联想 Yoga 功能键',
    ),
    KextUpdateEntry(
      id: 'SimpleHDA',
      owner: 'laobamac',
      repo: 'SimpleHDA',
      bundles: ['SimpleHDA'],
      group: groupOther,
    ),
    KextUpdateEntry(
      id: 'AMFIAnchor',
      owner: 'b00t0x',
      repo: 'AMFIAnchor',
      bundles: ['AMFIAnchor', 'AMFIAnchorInjector'],
      group: groupOther,
      note: '禁用 AMFI 场景使用',
    ),
  ];
}
