/// 内置使用文档清单：文档页与本地 MCP 服务共用同一份索引。
class AppDocEntry {
  const AppDocEntry(this.key, this.title, this.asset);

  /// 文档 id，例如 `guide/wizard`；MCP 工具用它定位文档。
  final String key;

  /// 目录里显示的中文标题。
  final String title;

  /// 随包内置的 Markdown 资源路径。
  final String asset;
}

const List<AppDocEntry> guideDocs = [
  AppDocEntry('guide/index', '指南总览', 'assets/docs/guide/index.md'),
  AppDocEntry('guide/quick-start', '快速开始', 'assets/docs/guide/quick-start.md'),
  AppDocEntry('guide/workflow', '完整流程', 'assets/docs/guide/workflow.md'),
  AppDocEntry('guide/hardware', '硬件信息', 'assets/docs/guide/hardware.md'),
  AppDocEntry('guide/wizard', '设置向导', 'assets/docs/guide/wizard.md'),
  AppDocEntry('guide/ssdt', '定制SSDT', 'assets/docs/guide/ssdt.md'),
  AppDocEntry('guide/usb', '定制USB', 'assets/docs/guide/usb.md'),
  AppDocEntry('guide/edid', '定制EDID', 'assets/docs/guide/edid.md'),
  AppDocEntry('guide/generate', '生成引导', 'assets/docs/guide/generate.md'),
  AppDocEntry('guide/history', '历史记录', 'assets/docs/guide/history.md'),
  AppDocEntry('guide/theme', '主题管理', 'assets/docs/guide/theme.md'),
  AppDocEntry('guide/images', '镜像管理', 'assets/docs/guide/images.md'),
  AppDocEntry('guide/oclp', 'OCLP补丁', 'assets/docs/guide/oclp.md'),
  AppDocEntry('guide/resources', '资源更新', 'assets/docs/guide/resources.md'),
  AppDocEntry('guide/mount', '分区挂载', 'assets/docs/guide/mount.md'),
  AppDocEntry('guide/boot', '引导管理', 'assets/docs/guide/boot.md'),
  AppDocEntry('guide/faq', '常见问题', 'assets/docs/guide/faq.md'),
];

const List<AppDocEntry> referenceDocs = [
  AppDocEntry(
    'reference/index-format',
    '索引格式',
    'assets/docs/reference/index-format.md',
  ),
  AppDocEntry('reference/build', '源码构建', 'assets/docs/reference/build.md'),
  AppDocEntry('reference/notes', '注意事项', 'assets/docs/reference/notes.md'),
  AppDocEntry('about', '关于应用', 'assets/docs/about.md'),
  AppDocEntry('changelog', '更新日志', 'assets/docs/changelog.md'),
];

final Map<String, AppDocEntry> appDocIndex = {
  for (final entry in [...guideDocs, ...referenceDocs]) entry.key: entry,
};

/// 去掉 Markdown 头部的 front matter 与 VitePress 容器标记。
String prepareDocMarkdown(String raw) {
  var text = raw;
  if (text.startsWith('---')) {
    final end = text.indexOf('\n---', 3);
    if (end != -1) {
      text = text.substring(end + 4);
    }
  }
  text = text.replaceAll(RegExp(r'^:::\s*[A-Za-z]*.*$', multiLine: true), '');
  return text.trim();
}
