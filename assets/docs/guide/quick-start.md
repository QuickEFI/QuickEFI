# 快速开始

本页帮助你在十分钟内准备好 QuickEFI、确认 BIOS 设置，并生成第一份 EFI。

## 系统要求

| 平台 | 支持情况 | 说明 |
| --- | --- | --- |
| Windows 10/11 x64 | 主要目标，验证最完整 | 支持硬件扫描、ESP 挂载、镜像烧录与 UEFI 启动项管理 |
| macOS | 可用 | 部分 Windows 专属操作会按平台隐藏或提示 |
| Linux | 可用 | 应用内不提供镜像写入；分区操作未全量验证 |

从源码构建需要 Flutter 3.41.x（CI 固定 3.41.9），详见[源码构建](../reference/build.md)。

## 下载

- [最新发布](https://github.com/QuickEFI/QuickEFI/releases/latest)
- Windows：`QuickEFI-Windows-x64.zip`
- macOS：`QuickEFI-macOS-universal.zip`
- Linux：`QuickEFI-Linux-x64.tar.gz`

Windows 解压后直接运行 `quickefi.exe`。如果提示缺少运行库，可将发布包中的 `dll` 目录（`msvcp140.dll`、`vcruntime140.dll`、`vcruntime140_1.dll`）与程序放在同一目录，或安装 Microsoft Visual C++ Redistributable。

## 首次启动前

### 1. 检查 BIOS

建议先确认以下设置，不同主板的名称可能略有差异：

- **Secure Boot**：关闭
- **CSM / 兼容性支持模块**：关闭（部分老平台或特定显卡需要开启，见下文）
- **启动模式**：UEFI only
- **SATA 模式**：AHCI
- **Above 4G Decoding**：开启
- **Fast Boot**：关闭

老平台（4 代及以下）或部分 RX 400/500 系列显卡可能需要开启 CSM，否则可能花屏或无法启动。硬件信息页会给出当前平台与显卡的提示，可结合[设置向导](./wizard.md)一起判断。

### 2. 准备安装介质

在「镜像管理」中下载 macOS 镜像并写入 U 盘，或使用已有的安装介质。镜像写入会清空整盘，请先确认目标设备。详见[镜像管理](./images.md)。

### 3. 准备可恢复的 EFI

如果这台机器已有可用的 EFI，先备份到 U 盘或其它分区。QuickEFI 写入 ESP 时可以选择「备份后覆盖」，但多一份外部备份更稳妥。

## 运行与权限

- 硬件识别不需要管理员权限。
- 以下操作需要以管理员身份运行：枚举/挂载 ESP、写入磁盘、读取本机 ACPI 表。
- 未提权时相关按钮会提示，不会静默失败。

## 生成第一份 EFI

1. 打开**硬件信息**，确认 CPU、主板、显卡、网卡等识别结果。给本机做 EFI 时先点「刷新硬件信息」。
2. 进入**设置向导**，依次选择 CPU 平台、平台类型、平台代号、macOS 版本与 SMBIOS 机型。
3. 按需调整核显/独显、声卡、网卡、WiFi/OCLP、启动参数与 UEFI 驱动。
4. 进入**定制 SSDT**，确认基础补丁；需要时提取或加入额外 SSDT。
5. 需要 USB 定制时进入**定制 USB**，扫描并勾选实际使用的端口。
6. 进入**生成引导**，检查汇总，**先输出到目录**。
7. 用备用 U 盘启动测试；确认可以进入安装器或系统后，再考虑写入 ESP。

::: warning 先验证，再写入
首次生成不要直接覆盖本机 ESP。输出到目录后，用备用 U 盘或另一块磁盘验证，确认无误再写入。
:::

## 下一步

- 了解每一步的作用：[完整工作流](./workflow.md)
- 确认硬件与兼容性：[硬件信息](./hardware.md)
- 遇到问题：[常见问题](./faq.md)
- 从源码运行：[源码构建](../reference/build.md)
