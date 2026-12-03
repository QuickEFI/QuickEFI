# 关于 QuickEFI

QuickEFI 是一个免费、离线的 OpenCore 引导配置工具，目标是让普通用户也能完成从硬件识别到 EFI 生成的完整流程。

它 fork 自 [RapidEFI](https://github.com/JeoJay127/RapidEFI-Tool)，沿用其配置规则与 OpenCore/Dortania 推荐流程，并把功能重组为三个栏目：

- **硬件信息**：CPU、主板、显卡、声卡、网卡、WiFi、蓝牙、磁盘、USB 控制器与显示器；
- **生成引导**：设置向导、定制 SSDT、定制 USB、定制 EDID、生成引导、主题管理、历史记录；
- **实用工具**：镜像管理、OCLP 补丁、资源更新、分区挂载、引导管理、常见问题。

## 项目链接

- [QuickEFI 主仓库](https://github.com/QuickEFI/QuickEFI)
- [最新发布](https://github.com/QuickEFI/QuickEFI/releases/latest)
- [问题反馈](https://github.com/QuickEFI/QuickEFI/issues)
- [文档仓库](https://github.com/QuickEFI/QuickEFI-DOC)

## 上游与许可

QuickEFI 的配置规则与历史版本来自 [JeoJay127/RapidEFI-Tool](https://github.com/JeoJay127/RapidEFI-Tool)，原项目版权归 © 2024 JeoJay 所有。

本项目按 [GNU Affero 通用公共许可证第 3 版（AGPL-3.0）](https://github.com/QuickEFI/QuickEFI-DOC/blob/main/LICENSE) 发布：

- 你可以自由使用、修改和再分发；
- 必须保留原始版权与许可声明；
- 修改后的版本需要以相同许可证提供源代码。

如果只想使用上游版本，请访问 [RapidEFI](https://github.com/JeoJay127/RapidEFI-Tool)。

## 相关项目

- [OpenCorePkg](https://github.com/acidanthera/OpenCorePkg)：引导与配置规范
- [Dortania OpenCore Install Guide](https://dortania.github.io/OpenCore-Install-Guide/)：安装与排错指南
- [USBToolBox](https://github.com/USBToolBox/tool)：USB 端口映射与 UTBMap
- [WhateverGreen](https://github.com/acidanthera/WhateverGreen)：核显接口与 EDID 注入
- [OpenCore-Legacy-Patcher](https://github.com/dortania/OpenCore-Legacy-Patcher)：旧机型补丁

## 文档站

本站使用 [VitePress](https://vitepress.dev/) 构建，源码位于 [QuickEFI-DOC](https://github.com/QuickEFI/QuickEFI-DOC)，推送到 `main` 后由 GitHub Actions 自动部署。

如果发现文档错误或希望补充案例，欢迎在文档仓库提交 Issue 或 Pull Request。

::: warning 免责声明
黑苹果安装存在风险，可能导致数据丢失或系统无法启动。请自行备份数据并承担相应风险。QuickEFI 不保证任何硬件组合都能成功启动 macOS。
:::
