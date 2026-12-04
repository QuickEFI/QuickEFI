/// 应用内置资源源默认值。
///
/// 这些地址会作为设置页的默认值显示；用户仍可在「资源源」里覆盖。
class ResourceDefaults {
  const ResourceDefaults._();

  static const String siteBase = 'https://efires.opkg.cn';

  static const String themeIndexUrl = '$siteBase/data/themes.json';

  static const String imageIndexUrl = '$siteBase/data/releases.json';

  static const String oclpIndexUrl = '$siteBase/data/oclp.json';

  static const String githubProxyPrefix = 'https://ghproxy.net/';
}
