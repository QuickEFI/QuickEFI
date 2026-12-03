# 引导管理

引导管理用于维护已挂载 ESP 中的 EFI，以及调整 UEFI 启动顺序。

## 检视 EFI

挂载 ESP 后，页面会列出 `EFI` 目录结构：

- `EFI/BOOT/BOOTx64.efi`：默认引导入口；
- `EFI/OC/`：OpenCore 配置、驱动、ACPI 与资源；
- `EFI/Microsoft/`：Windows 引导目录（如果存在）。

可以在页面中打开目录，或直接备份整个 `EFI` 目录。

## 备份与删除 EFI/OC

- **备份**：把当前 `EFI/OC` 复制到指定位置，或按时间戳生成备份；
- **删除**：移除 `EFI/OC`，用于清理损坏的配置。

::: danger 删除前先备份
删除 `EFI/OC` 后，OpenCore 将无法启动。确保你有可恢复的备份或可启动的 U 盘。
:::

## UEFI 启动项

Windows 下通过 `bcdedit` 列出 UEFI 启动项，可以把 OpenCore 设为首选：

1. 打开**引导管理**；
2. 查看当前启动项列表；
3. 选择包含 OpenCore 的条目，设为首选；
4. 重启验证。

也可以直接使用 Windows 的 `bcdedit /enum firmware` 查看原始条目。不同主板的启动项名称可能不同，通常包含 `OpenCore`、`EFI` 或磁盘型号。

## 双系统注意

- 只覆盖 `EFI/BOOT` 与 `EFI/OC`，不要删除 `EFI/Microsoft`；
- 如果 Windows 启动项丢失，可以在 Windows 中运行启动修复，或重新创建 UEFI 启动项；
- 调整启动顺序后，如果 OpenCore 无法启动，可以在 BIOS 启动菜单中临时选择 Windows。

## 相关页面

- [分区挂载](./mount.md)：先挂载 ESP。
- [生成引导](./generate.md)：重新写入 EFI。
- [常见问题](./faq.md)：启动项与引导排查。
