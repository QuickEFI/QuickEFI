# 主题管理

主题管理控制 OpenCore 引导界面的外观。QuickEFI 支持选择已下载主题、从主题市场安装，以及以 GoldenGate 为模板制作主题。

## 三个 TAB

### 选择主题

- 管理已下载的主题与内置 GoldenGate；
- 应用后把主题名写入 `config.plist` 的 `PickerVariant`；
- 导出 EFI 时，主题的 `Resources` 会叠加到 `EFI/OC/Resources`。

### 主题市场

从偏好设置 →「资源源」中的主题列表 URL 获取索引：

1. 浏览主题列表，查看预览图、作者、版本与标签；
2. 下载主题包，按索引中的 `sha256` 校验；
3. 下载失败时按 `mirrors` 中的镜像地址回退；
4. 安装后可在「选择主题」中应用。

主题索引格式见[资源源与索引格式](../reference/index-format.md#主题索引)。

### 制作主题

以 GoldenGate 为模板，逐个替换图标、音频与字体槽位：

- 图标位于 `Resources/Image/<Vendor>/<Name>/`，支持 `.icns` 与 `.png`；
- 可选替换 `Resources/Font`、`Resources/Audio`、`Resources/Label`；
- 完成后导出 zip，可以自行分发或提交到主题索引。

## 主题包结构

主题 zip 解压后至少需要包含：

```text
Resources/
└── Image/
    └── <Vendor>/
        └── <Name>/
            ├── *.icns
            └── *.png
```

可选目录：

```text
Resources/
├── Font/
├── Audio/
└── Label/
```

`PickerVariant` 的取值是 `Vendor\Name`，需要与目录结构一致。

## 应用与导出

应用主题后：

- `config.plist` 的 `PickerVariant` 被设置为对应值；
- 导出 EFI 时，主题资源被复制到 `EFI/OC/Resources`；
- 如果启用了 OpenCanopy，引导界面会使用新主题。

::: tip 先备份原主题
覆盖 `EFI/OC/Resources` 前建议保留原目录，出现图标缺失或引导界面异常时可以直接回滚。
:::

## 常见问题

::: details 主题不生效
确认 `PickerVariant` 与主题目录名一致，并检查 OpenCanopy 驱动与 `Misc/Boot/PickerMode` 配置。部分主题还依赖 `Resources/Font` 中的字体文件。
:::

::: details 图标缺失
主题包可能只提供了部分图标。缺图时 OpenCore 会回退到默认图标；重新安装完整主题包，或补齐 `Resources/Image` 下的文件。
:::

::: details 下载校验失败
索引中的 `sha256` 与文件不一致，可能是镜像未同步。换一个 `mirrors` 地址重试，或联系索引维护者更新校验值。
:::
