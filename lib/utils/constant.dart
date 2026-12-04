class Constant {
  ///应用程序例如版本号
  static const String appVersionKey = 'appVersionKey';

  static const String openCoreVersionKey = 'openCoreVersionKey';

  ///应用程序名称
  static const String appName = 'QuickEFI';

  ///主题相关

  static const String theme = 'AppTheme';
  static const String themeMode = 'themeMode';

  static const String appFontFamily = 'appFontFamily';

  /// 窗口透明（亚克力/云母）效果
  static const String acrylicEnabled = 'acrylicEnabled';

  /// 亚克力界面不透明度（15–100，单位 %）
  static const String glassOpacity = 'glassOpacity';

  /// 透明模式的自定义背景图片路径（空表示使用系统亚克力）
  static const String backgroundImagePath = 'backgroundImagePath';

  /// 界面语言，如 zh / zh_Hant / en
  static const String appLocale = 'appLocale';

  /// 侧边栏是否折叠
  static const String paneCollapsed = 'paneCollapsed';

  static const String historyConfigModel = 'historyConfigModel';

  /// 上次使用的 EFI 输出目录
  static const String outputDirectoryKey = 'outputDirectoryKey';

  /// GitHub API Token（提高 OCLP/KDK 发布列表获取成功率）
  static const String githubApiToken = 'githubApiToken';

  /// 非 macOS 系统是否隐藏 OCLP 页面
  static const String hideOclpNonMac = 'hideOclpNonMac';

  /// 是否允许在无核显平台上编辑显示接口（仅用于测试）
  static const String allowUnsupportedDisplayInterfaces =
      'allowUnsupportedDisplayInterfaces';

  /// 显示当前平台不支持的功能（OCLP / 无核显时的显示接口）
  static const String showUnsupportedFeatures = 'showUnsupportedFeatures';

  /// OC / KEXT 更新使用的下载镜像
  static const String updateMirrorKey = 'updateMirrorKey';

  ///偏好设置

  static const String zipEFI = 'zipEFI';

  static const String outConfigModel = 'outConfigModel';

  /// 是否带主题
  static const String configOpenCoreTheme = 'configOpenCoreTheme';

  /// 资源源（设置页可改）
  static const String themeIndexUrl = 'themeIndexUrl';
  static const String imageIndexUrl = 'imageIndexUrl';
  static const String oclpIndexUrl = 'oclpIndexUrl';
  static const String githubProxyPrefix = 'githubProxyPrefix';

  /// 生成引导中当前应用的主题 id（重启后恢复）
  static const String guideThemeId = 'guideThemeId';

  /// 已应用的 UTBMap.kext 路径（重启后恢复）
  static const String utbMapPath = 'utbMapPath';

  /// UTBMap 是否仍处于勾选应用状态（重启后恢复）
  static const String utbMapSelected = 'utbMapSelected';

  /// Reims-Go 可执行文件路径（空表示使用 QuickEFI 内置安装目录）
  static const String reimsGoExePath = 'reimsGoExePath';

  /// Reims-Go 数据目录（运行时、镜像与安装包）
  static const String reimsGoDataRoot = 'reimsGoDataRoot';

  /// 本地 MCP 服务：是否随应用启动
  static const String mcpServerEnabled = 'mcpServerEnabled';

  /// 本地 MCP 服务监听端口
  static const String mcpServerPort = 'mcpServerPort';
}
