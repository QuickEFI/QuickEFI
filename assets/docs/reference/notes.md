# 注意事项

QuickEFI 会直接操作分区、磁盘与 EFI。使用前请了解以下限制与风险。

## 权限

以下操作需要管理员权限：

- 枚举/挂载 ESP 分区；
- 写入 ESP 或磁盘；
- 读取本机 ACPI 表。

未提权时相关按钮会提示，不会静默失败。给其他电脑做 EFI 时，导出硬件报告与 ACPI 表同样需要相应权限。

## 写入风险

- **写入 U 盘会清空整盘**，包括所有分区；
- **写入 ESP 只覆盖 `EFI/BOOT` 与 `EFI/OC`**，保留 Microsoft 等其它厂商目录；
- 写入前请确认目标设备，保留可启动的 EFI 备份与恢复介质；
- 首次生成建议输出到目录，用备用 U 盘验证后再写入。

## 平台差异

| 功能 | Windows | macOS | Linux |
| --- | --- | --- | --- |
| 硬件扫描 | 完整 | 部分 | 部分 |
| 本机 USB 端口扫描 | 支持 | 手动添加 | 手动添加 |
| ESP 挂载/写入 | 支持 | 支持 | 支持（未全量验证） |
| 镜像写入 | 支持 | 支持 | 不提供 |
| UEFI 启动项管理 | `bcdedit` | 不可用 | 不可用 |

桌面端在 Windows 上验证最完整；macOS/Linux 的构建、图标与分区操作尚未全量实机验证。

## 外部工具

- **DMG**：Windows 需要 `dmg2img.exe`，放在程序目录或 PATH；macOS 使用系统自带 `hdiutil`。
- **RDR**：需要本机安装 R-Drive Image，命令行入口为 `r-driveimagecl.exe`；源分区参数默认 `1:1`。
- **OCLP**：补丁需要在 macOS 中运行 OCLP 完成，QuickEFI 只准备相关配置与资源。
- **网络**：主题、镜像与 OCLP 索引通过 HTTPS 获取；自建源需要保证可访问与 JSON 格式正确。

## 不保证成功

黑苹果受硬件版本、BIOS、固件、macOS 版本与驱动组合影响很大。QuickEFI 生成的是可检查、可回退的配置起点：

- 兼容性提示不等于启动保证；
- 自动配置仍需要逐项检查；
- 遇到问题时优先用历史记录与 EFI 备份回退；
- 保留一个可启动的 U 盘，避免在无法启动时失去恢复手段。

## 许可与上游

QuickEFI fork 自 [JeoJay127/RapidEFI-Tool](https://github.com/JeoJay127/RapidEFI-Tool)，原项目版权归 © 2024 JeoJay 所有。本项目按 [AGPL-3.0](https://github.com/QuickEFI/QuickEFI-DOC/blob/main/LICENSE) 发布，必须保留原始版权与许可声明。
