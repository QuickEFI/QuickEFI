# 源码构建

QuickEFI 使用 Flutter 编写，桌面端为主要目标。CI 固定 Flutter **3.41.9**（stable），本地开发建议使用相同版本。

## 环境要求

| 项目 | 要求 |
| --- | --- |
| Flutter | 3.41.x（CI 使用 3.41.9） |
| Dart SDK | 随 Flutter 提供，`pubspec.yaml` 要求 `>=3.2.3 <4.0.0` |
| Windows | Visual Studio 2022，勾选「使用 C++ 的桌面开发」 |
| macOS | Xcode 与 CocoaPods |
| Linux | 对应发行版的 GTK/Clang 构建依赖 |

## 克隆与运行

```bash
git clone https://github.com/QuickEFI/QuickEFI.git
cd QuickEFI
flutter pub get

# 运行
flutter run -d windows   # 或 macos / linux
```

## 发布构建

```bash
flutter build windows --release
flutter build macos --release
flutter build linux --release
```

产物位置：

- Windows：`build/windows/x64/runner/Release/`
- macOS：`build/macos/Build/Products/Release/`
- Linux：`build/linux/x64/release/bundle/`

## Windows 无 Visual Studio 工具链

如果未安装 Visual Studio 的「使用 C++ 的桌面开发」工作负载，可以使用仓库脚本（NMake + 便携 CMake）：

```powershell
powershell -ExecutionPolicy Bypass -File tool\run_windows_debug.ps1 -BuildOnly
```

执行 `flutter clean` 后，需要先跑一次 `flutter build windows --debug` 生成 `windows/flutter/ephemeral/generated_config.cmake`，再使用脚本构建。

## 验证

```bash
flutter analyze
flutter test
```

提交前至少保证 analyze 与相关测试通过；涉及 Windows 桌面改动的，还应完成一次 Debug 构建并实际启动检查。

## 目录结构

```text
lib/
├─ application/        应用壳、导航注册表、生成引导共享状态
│  ├─ nav_registry.dart
│  └─ guide/guide_session.dart
├─ pages/
│  ├─ guide/           设置向导、SSDT、USB、EDID、生成引导、主题
│  ├─ tools/           镜像管理、分区挂载、引导管理
│  ├─ manual/          EFI 配置项与高级编辑器
│  ├─ hardware/        硬件信息与兼容性界面
│  └─ shared/          统一 UI 组件
├─ utils/
│  ├─ config/          配置模型、规则引擎、导出管线
│  ├─ hardware/        硬件采集、SSDT 生成与编辑
│  ├─ image/           镜像索引、下载、USB 枚举与写入
│  ├─ storage/         ESP 枚举/挂载与 EFI 部署
│  ├─ theme/           OpenCore 主题安装与制作
│  └─ update/          OpenCore/Kext/OCLP 与运行时资源
assets/
├─ acpi/               内置预置 SSDT
├─ kexts/              Kext 压缩包
├─ OpenCore/           引导基础文件
├─ branding/           品牌 Logo（SVG/PNG）
└─ data/               平台模板、兼容性数据、FAQ
tool/
├─ run_windows_debug.ps1
└─ generate_branding.py
```

## 文档站

本文档站使用 VitePress，单独存放在 [QuickEFI/QuickEFI-DOC](https://github.com/QuickEFI/QuickEFI-DOC)：

```bash
git clone https://github.com/QuickEFI/QuickEFI-DOC.git
cd QuickEFI-DOC
npm install
npm run docs:dev      # 本地预览
npm run docs:build    # 生成静态站点
```

推送到 `main` 后由 GitHub Actions 构建并部署到 GitHub Pages。
