# 常见问题

应用内置 **9 类 44 条**问答，支持搜索与全部展开，覆盖安装、BIOS、显卡/EDID、网卡、USB、SSDT、OCLP、镜像与本软件流程。本页列出最常见的几类问题，完整内容请在应用内「常见问题」查看。

## 安装前

::: details 需要什么样的 BIOS 设置？
Secure Boot 关闭、CSM 关闭、UEFI only、SATA=AHCI、Above 4G Decoding 开启、Fast Boot 关闭。老平台或部分 AMD 显卡可能需要开启 CSM，具体以硬件信息页提示为准。
:::

::: details 我的硬件能装吗？
先在[硬件信息](./hardware.md)页查看兼容性提示。绿色通常可用，黄色需要额外驱动或补丁，红色表示不兼容。提示只是辅助判断，不能保证一定启动。
:::

::: details 应该选哪个 macOS 版本？
优先选择你的硬件有成熟方案的版本。新系统对旧显卡与网卡的支持可能变差；旧平台也不必盲目追新。设置向导会按平台与机型筛选可用版本。
:::

## 启动与 OpenCore

::: details 开机没有 OpenCore 菜单
确认 BIOS 启动顺序中 OpenCore 所在磁盘排在首位，Secure Boot 已关闭，ESP 中存在 `EFI/BOOT/BOOTx64.efi`。也可以先在 BIOS 启动菜单中手动选择该磁盘。
:::

::: details 卡在 EB 或禁止符号
先检查启动参数与 Booter Quirks。设置向导提供了常见卡 EB 修复方案；同时确认 Kext 版本与目标 macOS 匹配。建议一次只改一个变量。
:::

::: details 修改配置后无法启动
使用[历史记录](./history.md)载入上一份可用配置，或用备用 U 盘启动后恢复 `EFI-backup-*`。不要在无法启动的机器上继续反复覆盖 ESP。
:::

## 显卡与显示

::: details HDMI/DP 黑屏
常见于 Intel 核显接口未正确映射。可以在[定制 EDID](./edid.md)中注入显示器 EDID，并检查 framebuffer 接口配置。独显输出通常不需要核显 EDID 注入。
:::

::: details 核显没有硬件加速
确认平台代号、核显型号与 framebuffer 方案匹配；部分新系统需要 OCLP 根补丁才能恢复旧核显加速。无核显平台会禁用相关选项。
:::

## 网络

::: details WiFi 无法使用
Intel、Broadcom、Atheros 与高通方案的支持方式不同。需要补丁时，设置向导会联动 OCLP、SIP、AMFI 与启动参数；补丁本身需在 macOS 中运行 OCLP 完成。详见[OCLP 补丁](./oclp.md)。
:::

::: details 蓝牙不可用
蓝牙通常接在内部 USB 端口上。确认[定制 USB](./usb.md)中对应端口已设为「内置」并保留勾选，同时检查蓝牙 Kext 与 USB 端口映射是否匹配。
:::

## USB 与外设

::: details USB 端口部分失效
重新扫描并勾选实际使用的端口，注意 USB3 接口会同时占用 USB2 与 USB3 端口。macOS 单个控制器通常最多识别 15 个端口，端口过多时需要精简。
:::

::: details 睡眠立即唤醒
把蓝牙、摄像头等内部端口设为「内置」，并移除未使用端口的映射。也可以检查 `USBWakeFixup` 等与睡眠相关的配置。
:::

## 镜像与磁盘

::: details 写入 U 盘失败
确认 U 盘没有被其它程序占用，目标盘容量足够，并以管理员身份运行。Windows 写入 DMG 需要 `dmg2img.exe`；RDR 需要安装 R-Drive Image。详见[镜像管理](./images.md)。
:::

::: details 写入 ESP 后 Windows 不见了
QuickEFI 只覆盖 `EFI/BOOT` 与 `EFI/OC`，不会删除 `EFI/Microsoft`。如果 Windows 启动项消失，可以在 BIOS 启动菜单中手动选择 Windows，或用 Windows 启动修复重建启动项。详见[引导管理](./boot.md)。
:::

## 其它

::: details 生成 EFI 需要管理员权限吗？
输出到目录不需要；写入 ESP、枚举/挂载分区、读取本机 ACPI 表需要管理员权限。未提权时相关按钮会提示。
:::

::: details 为什么不能保证一次成功？
黑苹果受具体硬件版本、BIOS、固件与系统版本影响很大。QuickEFI 提供的是可检查、可回退的配置起点，仍需要在真机上验证与调整。
:::
