# 定制 EDID

EDID 注入用于修复 Intel 核显在 HDMI/DP 接口上的黑屏、分辨率异常或刷新率受限。QuickEFI 把显示器 EDID 写入核显的 `DeviceProperties`，随 EFI 一起生效。

::: info 适用范围
EDID 定制针对 Intel 核显的三个接口：`AAPL00`、`AAPL01`、`AAPL02`，对应 WhateverGreen 的 `override-no-connect`。无核显平台会禁用此功能。
:::

## 获取 EDID

有三种方式：

1. **读取本机显示器**：工具列出当前连接的显示器与 EDID；
2. **导入文件**：选择 `.bin` 格式的 EDID；
3. **粘贴十六进制**：从其它工具复制 128/256 字节的 EDID 内容。

## 分配接口

每个核显接口可以选择一台显示器，也可以按连接类型自动分配：

- **HDMI**：常见于电视与部分显示器；
- **DP**：DisplayPort 接口；
- **VGA**：老显示器或转接场景。

自动分配会按当前接口的连接类型匹配显示器。若接口编号与物理端口不一致，可以手动调整。

## 写入位置

生成 EFI 时，EDID 会写入 `config.plist` 的 `DeviceProperties`：

```text
PciRoot(0x0)/Pci(0x2,0x0)
└── AAPL00,override-no-connect = <EDID 数据>
```

接口与生成 EFI 时选中的核显接口保持一致。重新生成 EFI 会覆盖之前的注入值。

## 注意事项

- 接口编号与 framebuffer 端口的对应关系因平台而异，不能只看主板丝印。
- 注入错误显示器的 EDID 可能导致黑屏或分辨率异常；建议一次只改一个接口。
- 如果使用独显输出，通常不需要核显 EDID 注入。
- 修改后先用备用 U 盘验证，确认显示正常再写入 ESP。

## 常见问题

::: details 注入后仍然黑屏
确认显示器连接的是核显对应的接口，并检查 framebuffer 配置是否已启用该端口。部分平台需要同时设置 `framebuffer-conX-enable` 与接口类型。
:::

::: details 如何恢复
删除 `DeviceProperties` 中对应的 `AAPL0x,override-no-connect` 条目，或从历史记录重新生成一份未注入 EDID 的配置。
:::

## 下一步

- [生成引导](./generate.md)：把 EDID 注入汇入最终 EFI。
- [常见问题](./faq.md)：显示与接口相关的排查。
