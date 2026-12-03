# 完整工作流

QuickEFI 把生成 EFI 拆成七个步骤。除 EDID 与主题外，其余步骤都会直接影响最终结果。本页说明每一步的输入、输出与前后依赖。

## 流程一览

| 步骤 | 必需 | 主要输出 |
| --- | --- | --- |
| [硬件信息](./hardware.md) | 建议 | 平台识别、兼容性提示、硬件报告与 ACPI 表 |
| [设置向导](./wizard.md) | 是 | 平台、机型、驱动、启动参数等配置模型 |
| [定制 SSDT](./ssdt.md) | 是 | `guide_staging/ACPI` 下的 AML 文件 |
| [定制 USB](./usb.md) | 按需 | `UTBMap.kext` 与 USBToolBox/UTBMap 配置 |
| [定制 EDID](./edid.md) | 可选 | `DeviceProperties` 中的 `AAPL0x,override-no-connect` |
| [主题管理](./theme.md) | 可选 | `PickerVariant` 与 `EFI/OC/Resources` |
| [生成引导](./generate.md) | 是 | 目录中的完整 EFI，或写入 ESP 的 EFI |

## 1. 硬件信息

打开硬件信息页，先刷新本机硬件。确认 CPU 平台、主板芯片组、显卡、网卡、WiFi、蓝牙、磁盘与显示器是否识别正确。

- 兼容性提示是辅助判断：绿色通常表示可用，黄色表示需要额外补丁或部分功能受限，红色表示不兼容或需要更换硬件。
- 给其他电脑做 EFI 时，导入目标机器的硬件报告与 ACPI 表目录。
- 确认无误后，可以一键生成推荐配置并跳到设置向导。

## 2. 设置向导

设置向导决定绝大部分配置：

- CPU 平台、平台类型（台式机/笔记本/迷你主机/服务器）、平台代号；
- 目标 macOS 版本与 SMBIOS 机型；
- 核显、独显、声卡布局、网卡、WiFi/OCLP、蓝牙；
- 启动参数、UEFI 驱动与 Booter Quirks。

简化模式按平台推荐值组织选项；高级模式可以编辑完整字段。平台或 macOS 版本变化后，基础 SSDT 会自动重算。

## 3. 定制 SSDT

三个 TAB 分别处理不同来源的 SSDT：

1. **基础 SSDT**：平台自动附加的补丁与按平台分组的可选项。
2. **提取 SSDT**：从本机导出 ACPI 表，或选择已有的 ACPI 目录。
3. **可用 SSDT**：内置预置表与本地导入的 `.aml` / `.dsl`。

加入的文件统一放在应用数据目录的 `guide_staging/ACPI`，生成 EFI 时作为唯一 ACPI 源目录。

## 4. 定制 USB

在页面内扫描控制器与端口，勾选实际使用的接口并设置类型（USB2 / USB3 / Type-C / 内置）。生成 `UTBMap.kext` 后会同时启用 USBToolBox + UTBMap。

当前本机端口扫描只在 Windows 提供；macOS/Linux 可以手动添加端口。

## 5. 定制 EDID（可选）

针对 Intel 核显的三个接口（`AAPL00` / `AAPL01` / `AAPL02`）注入显示器 EDID，用于修复 HDMI/DP 黑屏、分辨率异常等问题。

- 读取本机显示器 EDID，或导入 `.bin`、粘贴十六进制；
- 给每个接口选择显示器，或按连接类型自动分配；
- 写入 `DeviceProperties`，生成 EFI 时自动生效。

无核显平台会禁用注入。

## 6. 主题管理（可选）

选择已下载主题或从主题市场安装，应用后写入 `PickerVariant`；导出 EFI 时把主题 `Resources` 叠加到 `EFI/OC/Resources`。也可以 GoldenGate 为模板制作主题。

## 7. 生成引导

最后检查汇总，选择输出目标：

- **目录**：生成完整 EFI 文件夹，适合先验证。
- **ESP 分区**：挂载后直接写入，只覆盖 `EFI/BOOT` 与 `EFI/OC`。

已有 EFI 时选择「备份后覆盖」或「直接合并覆盖」。写入完成后会校验 `EFI/OC/config.plist`。

## 耦合规则

这些规则决定了为什么建议按顺序走完流程：

- 平台、平台代号或 macOS 版本变化后，基础 SSDT 自动重算，保留仍可用的勾选并补上该平台的新默认项。
- SSDT 生成/提取/导入的文件统一落在 `guide_staging/ACPI`，生成 EFI 时一起复制。
- USB 勾选后生成 `UTBMap.kext` 并写入配置，自动启用 USBToolBox + UTBMap。
- EDID 写入 `DeviceProperties` 的 `AAPL0x,override-no-connect`，与配置 EFI 时选中的接口一致。
- 主题会把 `PickerVariant` 写入 `config.plist`，并在导出时叠加 `Resources`。
- 向导里的「生成 EFI」与生成引导页共用同一个出口，避免两套流程产生不同结果。

## 生成之后

1. 用备用 U 盘启动，确认能进入 OpenCore 菜单与安装器。
2. 安装完成后，把 EFI 复制到系统盘 ESP；Windows 与 macOS 双系统时注意不要覆盖 Microsoft 目录。
3. 保留一份可启动的 EFI 备份；升级 OpenCore 或 Kext 前先备份当前 EFI。
4. 需要调整时，可以在[历史记录](./generate.md#历史记录)中重新载入配置，而不是从零开始。
