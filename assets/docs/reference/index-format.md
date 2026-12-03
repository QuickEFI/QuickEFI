# 资源源与索引格式

主题与 OCLP 自定义源通过偏好设置 →「资源源」中的 URL 获取；镜像索引有内置默认地址（`efires.opkg.cn`），也可以自定义。格式统一为 JSON，`schema` 当前为 `1`。每一项都可以在应用内直接「测试」连接与格式。

## 通用规则

- 索引必须是 UTF-8 编码的 JSON 对象；
- 顶层 `schema` 为 `1`；
- 下载地址支持 `https://`；需要 GitHub 加速时可配置加速前缀；
- 带 `sha256` 的条目会在下载后校验，校验失败不会安装；
- 数组字段允许多个下载地址时，按顺序回退。

## 主题索引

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

| 字段 | 必需 | 说明 |
| --- | --- | --- |
| `id` | 是 | 唯一标识 |
| `name` | 是 | 显示名称 |
| `author` | 否 | 作者 |
| `version` | 否 | 版本号 |
| `description` | 否 | 简介 |
| `preview` | 否 | 预览图地址 |
| `download` | 是 | 主题 zip 下载地址 |
| `mirrors` | 否 | 备用下载地址 |
| `sha256` | 否 | 文件校验值 |
| `size` | 否 | 文件大小（字节） |
| `variant` | 是 | 写入 `PickerVariant` 的值，通常为 `Vendor\Name` |
| `tags` | 否 | 分类标签 |

主题 zip 解压后需包含 `Resources/Image/<Vendor>/<Name>/*.icns`（也接受 `.png`），可选 `Resources/Font`、`Resources/Audio`、`Resources/Label`。

## 镜像索引

镜像管理使用 `releases` 结构，与资源站 `https://efires.opkg.cn/data/releases.json` 同源。未填写自定义地址时，客户端依次尝试资源站、GitHub raw、本地缓存，最后回退到内置索引。

```json
{
  "schema": 1,
  "updated": "2026-12-03T16:14:13.115Z",
  "releases": [
    {
      "id": "tahoe",
      "name": "macOS Tahoe",
      "major": "26",
      "accent": "#3a0ca3",
      "legacyRecovery": true,
      "online": {
        "boardId": "Mac-CFF7D910A743CAAF",
        "mlb": "00000000000000000",
        "osType": "latest"
      },
      "versions": [
        {
          "id": "26.7.3",
          "version": "26.7.3",
          "build": "25G342",
          "date": "2026-11-09",
          "latest": true,
          "offline": {
            "kind": "pkg",
            "url": "https://swcdn.apple.com/…/InstallAssistant.pkg",
            "size": 18388869343
          },
          "recovery": {
            "parts": [
              {
                "name": "macOS Tahoe 26.4 恢复版.part1.rar",
                "url": "https://shared.pika.net.cn/…/part1.rar",
                "size": 8588886016
              }
            ]
          },
          "note": "可选备注"
        }
      ]
    }
  ]
}
```

| 字段 | 必需 | 说明 |
| --- | --- | --- |
| `releases[].id` | 是 | 主版本标识 |
| `releases[].name` | 是 | 显示名称 |
| `releases[].major` | 是 | 主版本号，字符串（`10.7`、`26`），避免浮点精度问题 |
| `releases[].accent` | 否 | 主版本徽标颜色，`#RRGGBB` |
| `releases[].legacyRecovery` | 否 | 为 `true` 时离线盘改用 Monterey Recovery 引导（Sonoma 及以后） |
| `releases[].online` | 否 | macrecovery 参数：`boardId`、`mlb`、`osType`（`default` / `latest`） |
| `releases[].versions[]` | 是 | 子版本列表，`latest: true` 为默认选中项 |
| `versions[].offline` | 否 | `kind`（`pkg` / `dmg`）、`url`、`size` |
| `versions[].recovery` | 否 | `parts[]`：`name`、`url`、`size` |
| `versions[].note` | 否 | 备注 |

全部直链使用 `https://`；`size` 为字节数，用于显示与下载校验。旧版 `images[]` 索引已不再被镜像页读取。

## OCLP 自定义索引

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

## 校验与调试

1. 在偏好设置中填入 URL；
2. 点击「测试」，确认连接与 JSON 格式正确；
3. 检查 `schema` 是否为 `1`，必需字段是否齐全；
4. 本地可以用任意 JSON 校验工具检查语法；
5. 下载后如果 `sha256` 不匹配，先更换镜像地址，再考虑更新索引。

::: tip 自建索引
把 JSON 放在任意 HTTPS 静态服务器即可。主题 zip 与镜像文件可以放在同一域名下；跨域下载通常不受限制，但需要服务器允许直接访问。
:::
