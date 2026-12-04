<div align="center">
  <img src="./assets/branding/quickefi-logo.svg" width="112" height="112" alt="QuickEFI" />

  <h1>QuickEFI</h1>

  <p><em>OpenCore EFI 配置、引导生成与维护工具</em></p>

  <p>
    <a href="./LICENSE"><img src="https://img.shields.io/badge/license-AGPL--3.0-3DA639" alt="License" /></a>
    <img src="https://img.shields.io/badge/Flutter-3.41-02569B?logo=flutter&logoColor=white" alt="Flutter" />
    <img src="https://img.shields.io/badge/Windows-x64-0078D6?logo=windows&logoColor=white" alt="Windows" />
    <img src="https://img.shields.io/badge/macOS-universal-000000?logo=apple&logoColor=white" alt="macOS" />
  </p>

  <p>
    <a href="#项目简介">项目简介</a> ·
    <a href="#功能一览">功能</a> ·
    <a href="#工作流">工作流</a> ·
    <a href="#快速开始">快速开始</a> ·
    <a href="#索引格式">索引格式</a> ·
    <a href="#注意事项">注意事项</a> ·
    <a href="#上游与许可">许可</a>
  </p>
</div>

## 项目简介

QuickEFI 是一个面向普通用户的 OpenCore 引导配置工具：从硬件识别开始，按向导选择平台与驱动，定制 SSDT、USB 与 EDID，最后把 EFI 输出到目录或直接写入 ESP 分区。

它是 [RapidEFI](https://github.com/JeoJay127/RapidEFI-Tool) 的 fork，沿用其配置规则与 OpenCore/Dortania 推荐流程，并把原本并列的功能页重组为三个栏目：

- **硬件信息**：CPU、主板、显卡、声卡、网卡、WiFi、蓝牙、磁盘、USB 控制器与显示器；
- **生成引导**：设置向导、定制 SSDT、定制 USB、显示接口、生成引导、主题管理、历史记录；
- **实用工具**：镜像管理、OCLP 补丁、资源更新、分区挂载、引导管理、常见问题。

QuickEFI 免费、离线、无广告，核心能力全部在本地完成。

> 它不能保证所有硬件一次成功启动 macOS。目标是把复杂的 OpenCore 配置整理成可检查、可继续调整的步骤，生成结果仍需在真机上验证。

## 功能一览

| 模块 | 能力 |
| --- | --- |
| **硬件信息** | 本机硬件采集、macOS 兼容性提示、硬件报告与 ACPI 表导入导出、一键生成推荐配置 |
| **设置向导** | 简化/高级两种模式；平台、SMBIOS、核显、独显、声卡、网卡、WiFi/OCLP、启动参数、UEFI 驱动 |
| **定制 SSDT** | 基础（按平台自动选择）、提取（本机 ACPI 表）、可用（内置预置表与本地导入）三个 TAB |
| **定制 USB** | 页面内嵌端口列表：扫描控制器、勾选端口、设置 USB2/USB3/Type-C/内置、识别新设备、生成 UTBMap.kext |
| **显示接口** | 左侧三个核显接口、右侧显示器列表；绑定 EDID、查看完整 EDID、开关/新增分辨率与刷新率；接口可设置接口 ID、总线 ID 与类型（WhateverGreen `framebuffer-conX-*`） |
| **生成引导** | 汇总前面所有选择，输出到目录或直接写入 ESP；可备份后覆盖或合并，只覆盖 EFI/BOOT 与 EFI/OC |
| **主题管理** | 选择已下载主题、主题市场（JSON 索引 + sha256 + 镜像回退）、以 GoldenGate 为模板制作主题 |
| **镜像管理** | 下载 DMG/ISO/RDR/CDR 并按类型筛选；把镜像写入 U 盘，写入前强确认并排除系统盘 |
| **实用工具** | OCLP 自定义源、OpenCore/Kext 资源更新、ESP 分区挂载、EFI/OC 备份与 UEFI 启动项、常见问题 |

<details>
<summary><strong>生成引导的耦合规则</strong>（点击展开）</summary>

- 平台、平台代号或 macOS 版本变化后，基础 SSDT 列表会自动重算，保留仍可用的勾选并补上该平台的新默认项。
- SSDT 生成/提取/导入的文件统一落在应用数据目录的 `guide_staging/ACPI`，生成 EFI 时作为唯一 ACPI 源目录。
- USB 勾选后生成 `UTBMap.kext` 并写入配置，自动启用 USBToolBox + UTBMap。
- EDID 写入 `DeviceProperties` 的 `AAPL0x,override-no-connect`；接口 ID/类型写入 `framebuffer-conX-alldata` 并自动打开 `framebuffer-patch-enable`。
- 主题会把 `PickerVariant` 写入 `config.plist`，并在导出时把主题 `Resources` 叠加到 `EFI/OC/Resources`。
- 向导里的「生成 EFI」与生成引导页共用同一个出口，避免两套流程产生不同结果。

</details>

## 工作流

1. **硬件信息**：刷新本机硬件；为其他电脑制作时导入硬件报告与 ACPI 表目录。
2. **设置向导**：确认 CPU 平台、平台代号、macOS 版本与机型，按需调整显卡、声卡、网络与启动参数。
3. **定制 SSDT**：确认基础补丁；需要时提取本机 ACPI 表，或加入内置预置表/本地 AML。
4. **定制 USB**：扫描端口，勾选实际使用的接口并设置类型，生成 UTBMap.kext。
5. **显示接口**（可选）：左侧接口选择右侧显示器，查看完整 EDID；点亮/关闭已有分辨率与刷新率，或新增自定义模式；按需设置接口 ID、总线 ID 与类型，修复 HDMI/DP 黑屏。
6. **主题管理**（可选）：选择或制作 OpenCore 引导主题。
7. **生成引导**：检查汇总，输出到目录或写入 ESP；首次建议先输出到目录并用备用 U 盘验证。

## 快速开始

### 下载

- [最新发布](https://github.com/QuickEFI/QuickEFI/releases/latest)
- Windows：`QuickEFI-Windows-x64.zip`
- macOS：`QuickEFI-macOS-universal.zip`
- Linux：`QuickEFI-Linux-x64.tar.gz`

### 源码构建

要求 Flutter 3.41.x（CI 固定 3.41.9）。桌面端为主要目标：

```bash
git clone https://github.com/QuickEFI/QuickEFI.git
cd QuickEFI
flutter pub get

# 运行
flutter run -d windows        # 或 macos / linux

# 发布构建
flutter build windows --release
flutter build macos --release
flutter build linux --release
```

Windows 若未安装 Visual Studio 的“使用 C++ 的桌面开发”工作负载，可直接使用仓库脚本（NMake + 便携 CMake）：

```powershell
powershell -ExecutionPolicy Bypass -File tool\run_windows_debug.ps1 -BuildOnly
```

验证：

```bash
flutter analyze
flutter test
```

### 首次使用建议

1. 先确认 BIOS：Secure Boot 关、CSM 关、UEFI only、SATA=AHCI、Above 4G 开、Fast Boot 关。
2. 生成到目录，用备用 U 盘启动测试，确认无误后再写入 ESP。
3. 写入 ESP 需要管理员权限；勾选“备份后覆盖”会在同分区生成 `EFI-backup-时间戳`。

## 索引格式

主题、镜像与 OCLP 自定义源都通过偏好设置 →「资源源」中的 URL 获取，格式统一为 JSON，`schema` 当前为 `1`。

<details>
<summary><strong>主题索引</strong></summary>

```json
{
  "schema": 1,
  "updated": "2026-11-30T00:00:00Z",
  "themes": [
    {
      "id": "vendor.dark",
      "name": "Dark",
      "author": "vendor",
      "version": "1.0.0",
      "description": "深色引导主题",
      "preview": "https://example.com/dark.png",
      "download": "https://example.com/dark.zip",
      "mirrors": ["https://mirror.example.com/dark.zip"],
      "sha256": "<sha256>",
      "size": 1234567,
      "variant": "Vendor\\Dark",
      "tags": ["dark"]
    }
  ]
}
```

主题 zip 解压后需包含 `Resources/Image/<Vendor>/<Name>/*.icns`（也接受 `.png`），可选 `Resources/Font`、`Resources/Audio`、`Resources/Label`。

</details>

<details>
<summary><strong>镜像索引</strong></summary>

```json
{
  "schema": 1,
  "images": [
    {
      "id": "macos-sonoma-14.7",
      "name": "macOS Sonoma 14.7",
      "type": "dmg",
      "version": "14.7",
      "size": 734003200,
      "sha256": "<sha256>",
      "urls": ["https://example.com/sonoma.dmg"],
      "notes": "完整安装镜像"
    }
  ]
}
```

`type` 取 `dmg` / `iso` / `rdr` / `cdr`；`urls` 支持多个回退地址，下载后按 `sha256` 校验。

</details>

<details>
<summary><strong>OCLP 自定义索引</strong></summary>

```json
{
  "schema": 1,
  "tools": [
    {
      "name": "OpenCore-Legacy-Patcher",
      "version": "2.4.1",
      "download": "https://example.com/oclp.zip",
      "notes": "自建镜像"
    }
  ]
}
```

也接受 `oclp` / `items` 数组，以及 `url` / `downloadUrl` 字段；条目会与 GitHub 发布列表一起显示。

</details>

## 目录结构

```text
lib/
├─ application/        应用壳、导航注册表、生成引导共享状态
│  ├─ nav_registry.dart
│  └─ guide/guide_session.dart
├─ pages/
│  ├─ guide/           设置向导、SSDT、USB、EDID、生成引导、主题
│  ├─ tools/           镜像管理、分区挂载、引导管理
│  ├─ manual/          EFI 配置项与高级编辑器
│  ├─ hardware/        硬件信息与兼容性界面
│  └─ shared/          统一 UI 组件
├─ utils/
│  ├─ config/          配置模型、规则引擎、导出管线
│  ├─ hardware/        硬件采集、SSDT 生成与编辑
│  ├─ image/           镜像索引、下载、USB 枚举与写入
│  ├─ storage/         ESP 枚举/挂载与 EFI 部署
│  ├─ theme/           OpenCore 主题安装与制作
│  └─ update/          OpenCore/Kext/OCLP 与运行时资源
assets/
├─ acpi/               内置预置 SSDT
├─ kexts/              Kext 压缩包
├─ OpenCore/           引导基础文件
├─ branding/           品牌 Logo（SVG/PNG）
└─ data/               平台模板、兼容性数据、FAQ
tool/
├─ run_windows_debug.ps1
└─ generate_branding.py
```

## 注意事项

<details>
<summary>点击展开</summary>

- **权限**：Windows 版启动时即申请管理员权限（应用清单为 `requireAdministrator`），枚举/挂载 ESP、写入磁盘、读取本机 ACPI 表等操作都在同一进程内完成；拒绝 UAC 将无法启动。
- **写入风险**：写入 U 盘或 ESP 前请确认目标设备；镜像写入会清空整盘，ESP 写入只覆盖 `EFI/BOOT` 与 `EFI/OC`。
- **DMG**：Windows 需要 `dmg2img.exe`（放在程序目录或 PATH），macOS 使用系统自带 `hdiutil`。
- **RDR**：需要本机安装 R-Drive Image，命令行入口为 `r-driveimagecl.exe`；源分区参数默认 `1:1`，可按实际镜像调整。
- **USB 扫描**：当前只在 Windows 提供本机端口扫描；macOS/Linux 可手动添加端口。
- **平台差异**：桌面端在 Windows 上验证最完整；macOS/Linux 的构建、图标与分区操作未做全量实机验证。
- **不保证成功**：硬件差异很大，生成结果只是可检查的起点，请保留恢复手段并提前备份数据。

</details>

## 上游与许可

QuickEFI fork 自 [JeoJay127/RapidEFI-Tool](https://github.com/JeoJay127/RapidEFI-Tool)，原项目版权归 © 2024 JeoJay 所有。

本项目按 [GNU Affero 通用公共许可证第 3 版（AGPL-3.0）](./LICENSE) 发布：你可以自由使用、修改和再分发，但必须保留原始版权与许可声明，并以相同许可证提供修改后的源代码。

如果只想使用上游版本，请访问 [RapidEFI](https://github.com/JeoJay127/RapidEFI-Tool)。

## 相关项目

- [OpenCorePkg](https://github.com/acidanthera/OpenCorePkg)：引导与配置规范
- [Dortania OpenCore Install Guide](https://dortania.github.io/OpenCore-Install-Guide/)：安装与排错指南
- [USBToolBox](https://github.com/USBToolBox/tool)：USB 端口映射与 UTBMap
- [WhateverGreen](https://github.com/acidanthera/WhateverGreen)：核显接口与 EDID 注入
- [OpenCore-Legacy-Patcher](https://github.com/dortania/OpenCore-Legacy-Patcher)：旧机型补丁
