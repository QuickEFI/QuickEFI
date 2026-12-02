/// 内核 Quirks 的中文说明。
///
/// 说明按 OpenCore 官方文档的语义整理，供内核页在选项下方直接展示；
/// 键名与 `KernelQuirks.toQuirksMap()` 保持一致。
const Map<String, String> kernelQuirkNotes = {
  'AppleCpuPmCfgLock':
      '旧平台使用 AppleIntelCPUPowerManagement 时解锁 MSR 0xE2（CFG Lock）。'
      'BIOS 无法关闭 CFG Lock 且使用 macOS 10.10 及更早系统时必须开启，'
      '否则会在启动早期内核崩溃；新平台优先用 AppleXcpmCfgLock，'
      '能在 BIOS 关闭 CFG Lock 时不要勾选。',
  'AppleXcpmCfgLock':
      '为 XCPM 电源管理解锁 MSR 0xE2（CFG Lock）。'
      '主板 BIOS 没有 CFG Lock 选项时开启，否则内核写入 MSR 失败会直接崩溃；'
      '能在 BIOS 中关闭 CFG Lock 时应保持关闭。',
  'AppleXcpmExtraMsrs':
      '为缺少原生 XCPM 支持的 CPU 放开额外的 MSR 访问限制，'
      '通常与 Emulate 一起用于 Haswell-E、Broadwell-E、Skylake-SP 等 HEDT / 至强平台；'
      '普通桌面和笔记本不要开启。',
  'AppleXcpmForceBoost':
      '强制 XCPM 始终使用最高倍频（写入 MSR 0x199 = 0xFF00），'
      '可提升持续负载性能，但会明显增加功耗、温度与噪音，'
      '仅建议科学计算、媒体渲染等专用机器使用。',
  'CustomSMBIOSGuid':
      '配合 UpdateSMBIOSMode = Custom 对 SMBIOS GUID 打补丁，'
      '常见于 Dell 笔记本等 OEM 机器；普通主板使用 Create 模式时无需开启。',
  'CustomPciSerialDevice':
      '把内核串口的 PMIO 基址从默认 COM1 0x3F8 改为指定 PCI 串口设备的 BAR 地址，'
      '用于没有内置串口的机器调试；需同时配置 Misc → Serial → Custom 并启用 serial=3，'
      '普通用户无需开启。',
  'DisableIoMapper':
      '在 XNU 中禁用 IOMapper（VT-d），解决固件 IOMMU 配置错误导致的启动卡死、'
      '网卡反复掉线或 Wi-Fi 扫描不到网络。优先在 BIOS 关闭 VT-d；'
      '必须保留 VT-d 时再开启此项，AMD 平台不需要。',
  'DisableIoMapperMapping':
      '只禁止 IOMMU 映射 PCI 桥设备内存，保留 VT-d 的其它功能。'
      '用于 macOS 13.3+ 开启 AppleVTD、DMAR 表含 Reserved Memory Region '
      '且内存大于 16GB 时出现的 Wi-Fi、以太网或雷电兼容问题；'
      '需要干净的 DMAR 或 SSDT-DMAR，AMD 平台不需要。',
  'DisableLinkeditJettison':
      '禁止内核丢弃 __LINKEDIT 段，让 Lilu 等依赖符号的 kext 在 Big Sur 及更高版本'
      '保持最佳性能，无需再添加 keepsyms=1 启动参数；'
      'Tahoe 上配合 SimpleHDA 时也需要开启。',
  'DisableRtcChecksum':
      '禁止 AppleRTC 写入主校验和（0x58–0x59），避免部分主板因 RTC 校验被改写'
      '而重置 BIOS 设置或时间；它不会保护其它 RTC 区域，'
      '需要更细控制时改用 RTCMemoryFixup。',
  'ExtendBTFeatureFlags':
      '把蓝牙控制器的 FeatureFlags 设为 0x0F，启用完整功能（含 Continuity），'
      '用于替代在 Big Sur 上失效的 BT4LEContinuityFixup.kext；'
      '仅蓝牙功能异常时尝试。',
  'ExternalDiskIcons':
      '给 AppleAHCIPort 打图标补丁，把所有 AHCI 磁盘显示为内置磁盘图标。'
      '仅在硬盘被误判为外置（黄色图标）时开启，现代主板通常不需要。',
  'ForceAquantiaEthernet':
      '启用 Aquantia AQtion 系列万兆网卡支持（10.15.4 起系统不再原生支持）。'
      '使用时需在 BIOS 开启 VT-d、保留 DMAR 表并关闭 DisableIoMapper；'
      '主要在 AQC-107 等网卡上验证。',
  'ForceSecureBootScheme':
      '强制 IMG4 校验使用 x86 安全启动方案。'
      '仅在使用 SecureBootModel ≠ x86legacy 的虚拟机中需要，真机通常保持关闭。',
  'IncreasePciBarSize':
      '允许 IOPCIFamily 以 2GB PCI BAR 启动（默认限制 1GB），'
      '用于大 BAR 显卡或 Resizable BAR 场景；'
      '部分显卡开启后无法启动，非必要不要开启。',
  'LapicKernelPanic':
      '在 LAPIC 中断出错时不再触发内核崩溃（panic），'
      '用于老平台绕过本地 APIC 兼容问题；'
      '可能掩盖真实硬件故障，非排错不要开启。',
  'LegacyCommpage':
      '用不依赖 SSSE3 的实现替换 64 位 commpage bcopy，'
      '避免老 CPU 在 10.4–10.6 上出现 commpage 崩溃；'
      '新系统和新平台无需开启。',
  'PanicNoKextDump':
      '内核崩溃时不打印已加载的 kext 列表，避免 panic 日志被大量 kext 信息淹没；'
      '排错阶段应关闭以保留完整信息，日常可开启。',
  'PowerTimeoutKernelPanic':
      '关闭 setPowerState 超时导致的 kernel panic（10.15+ 新增的安全检查）。'
      '数字音频等设备唤醒超时引发崩溃时可开启；'
      '调试内核可用 setpowerstate_panic=0 代替。',
  'ProvideCurrentCpuInfo':
      '向内核提供当前 CPU 信息：为 Hyper-V 修正 TSC/FSB 并关闭拓扑校验，'
      '为 KVM 提供 MSR 0x35 预计算值，为 Alder Lake 等大小核 CPU 修正核心/线程数。'
      '虚拟机、大小核或 AMD 平台按需开启。',
  'ThirdPartyDrives':
      '给 IOAHCIBlockStorage 打厂商补丁，为第三方 SATA SSD 启用 TRIM'
      '（10.15+ 也影响休眠）；NVMe 不需要，现代系统也可用 trimforce 代替。',
  'XhciPortLimit':
      '解除 AppleUSBXHCI / IOUSBHostFamily 的 15 个 USB 端口限制。'
      '仅在安装阶段或端口确实超过 15 个时临时开启，'
      '装好后应改用 UTBMap / USBPorts 定制并关闭，否则新系统可能不稳定。',
};
