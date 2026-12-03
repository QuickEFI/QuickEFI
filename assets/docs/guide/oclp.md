# OCLP 补丁

OpenCore Legacy Patcher（OCLP）用于让旧机型或不受支持的新硬件在较新的 macOS 上恢复功能。QuickEFI 负责准备 OCLP 相关资源与配置，补丁本身需要在 macOS 中运行 OCLP 完成。

## 页面能做什么

- 列出 OCLP 各分支与对应的 KDK 版本；
- 配置自定义 OCLP 索引；
- 配置 GitHub 加速前缀；
- 查看版本说明与下载入口。

## 什么时候需要 OCLP

- 旧 Intel 核显在新系统上失去硬件加速；
- 部分 Broadcom/Intel 无线网卡需要根补丁恢复功能；
- 旧机型需要跳过机型检查或恢复显卡驱动；
- 使用 OCLP 的 KDK 方案处理 Metal 相关能力。

设置向导中选择需要 OCLP 的 WiFi 方案时，会联动相关驱动、SIP、AMFI、启动参数与内核阻止项。这些配置只是为补丁做准备，不会代替 OCLP 本身。

## 推荐流程

1. 在 QuickEFI 中完成平台与 WiFi/显卡相关配置，生成 EFI；
2. 安装 macOS，确认系统可以启动；
3. 在 macOS 中下载并运行对应版本的 OCLP；
4. 按 OCLP 指引安装根补丁；
5. 重启后验证显卡加速、WiFi、蓝牙等功能。

::: warning 先能启动，再打补丁
不要在没有可启动 EFI 的情况下先打 OCLP 补丁。补丁会修改系统卷，出问题时需要能回退或重装。
:::

## 自定义索引

偏好设置 →「资源源」中可以配置 OCLP 索引 URL，格式为 JSON（`schema = 1`）：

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

也接受 `oclp` / `items` 数组，以及 `url` / `downloadUrl` 字段。条目会与 GitHub 发布列表一起显示。

## 相关链接

- [OpenCore-Legacy-Patcher](https://github.com/dortania/OpenCore-Legacy-Patcher)
- [OCLP 文档](https://dortania.github.io/OpenCore-Legacy-Patcher/)
