import 'package:fluent_ui/fluent_ui.dart';
import 'package:quickefi/utils/i18n.dart';
import 'package:quickefi/utils/theme.dart';

/// 侧栏分区：主区、生成引导、虚拟平台、实用工具、底部。
enum NavSection { main, guide, virtualization, tools, footer }

/// 侧栏可点击叶子项（一个路径对应一个 go_router branch）。
class NavEntry {
  const NavEntry({
    required this.path,
    required this.title,
    required this.icon,
    required this.section,
    this.shortTitle,
    this.visible,
  });

  final String path;
  final String title;
  final IconData icon;
  final NavSection section;

  /// 侧边栏折叠成窄栏时显示的 2 个字，仅一级项需要。
  final String? shortTitle;

  /// 运行期可见性；为空表示始终可见。
  final bool Function()? visible;

  bool get isVisible => visible?.call() ?? true;

  /// 侧栏与标题栏使用的本地化标题。
  String get localizedTitle => L10n.s(title);

  /// 折叠态使用的本地化短标题。
  String? get localizedShortTitle {
    final short = shortTitle;
    return short == null ? null : L10n.s(short);
  }
}

/// 一级分组（用 `PaneItemExpander` 呈现，本身不可导航）。
class NavGroup {
  const NavGroup({
    required this.title,
    required this.icon,
    required this.section,
    required this.entries,
    this.shortTitle,
  });

  final String title;
  final IconData icon;
  final NavSection section;
  final List<NavEntry> entries;
  final String? shortTitle;

  List<NavEntry> get visibleEntries =>
      entries.where((entry) => entry.isVisible).toList();

  bool get hasVisibleEntries => visibleEntries.isNotEmpty;

  /// 侧栏使用的本地化分组标题。
  String get localizedTitle => L10n.s(title);

  /// 折叠态使用的本地化短标题。
  String? get localizedShortTitle {
    final short = shortTitle;
    return short == null ? null : L10n.s(short);
  }
}

/// 侧栏标题最大显示宽度：中文 2、其它 1（要求 ≤ 8）。
const int navTitleMaxWidth = 8;

/// 计算侧栏标题的显示宽度。
int navTitleWidth(String title) {
  var width = 0;
  for (final rune in title.runes) {
    width += rune <= 0x7f ? 1 : 2;
  }
  return width;
}

bool isNavTitleValid(String title) => navTitleWidth(title) <= navTitleMaxWidth;

// ---------------------------------------------------------------------------
// 导航定义（路径 / 标题 / 图标的唯一来源）
// ---------------------------------------------------------------------------

const NavEntry hardwareNav = NavEntry(
  path: '/hardware',
  title: '硬件信息',
  icon: FluentIcons.devices2,
  section: NavSection.main,
  shortTitle: '硬件',
);

const NavGroup guideNavGroup = NavGroup(
  title: '生成引导',
  icon: FluentIcons.system,
  shortTitle: '引导',
  section: NavSection.guide,
  entries: [
    NavEntry(
      path: '/guide/wizard',
      title: '设置向导',
      icon: FluentIcons.edit,
      section: NavSection.guide,
      shortTitle: '向导',
    ),
    NavEntry(
      path: '/guide/ssdt',
      title: '定制SSDT',
      icon: FluentIcons.developer_tools,
      section: NavSection.guide,
      shortTitle: 'SSDT',
    ),
    NavEntry(
      path: '/guide/usb',
      title: '定制XHCI',
      icon: FluentIcons.usb,
      section: NavSection.guide,
      shortTitle: 'XHCI',
    ),
    NavEntry(
      path: '/guide/edid',
      title: '显示接口',
      icon: FluentIcons.photo,
      section: NavSection.guide,
      shortTitle: '显示',
      visible: displayInterfacesPageAvailable,
    ),
    NavEntry(
      path: '/guide/theme',
      title: '主题管理',
      icon: FluentIcons.color,
      section: NavSection.guide,
      shortTitle: '主题',
    ),
    NavEntry(
      path: '/guide/advanced',
      title: '高级配置',
      icon: FluentIcons.settings,
      section: NavSection.guide,
      shortTitle: '高级',
    ),
    NavEntry(
      path: '/guide/generate',
      title: '生成引导',
      icon: FluentIcons.install_to_drive,
      section: NavSection.guide,
      shortTitle: '生成',
    ),
  ],
);

const NavGroup virtualNavGroup = NavGroup(
  title: '虚拟平台',
  icon: FluentIcons.devices3,
  shortTitle: '虚拟',
  section: NavSection.virtualization,
  entries: [
    NavEntry(
      path: '/tools/reims',
      title: 'ReimsApp',
      icon: FluentIcons.virtual_network,
      section: NavSection.virtualization,
      shortTitle: 'Reims',
      visible: reimsGoPageAvailable,
    ),
    NavEntry(
      path: '/tools/stela',
      title: 'StelaMod',
      icon: FluentIcons.rocket,
      section: NavSection.virtualization,
      shortTitle: 'Stela',
      visible: stelaPageAvailable,
    ),
    NavEntry(
      path: '/tools/hyperv',
      title: 'HyperMac',
      icon: FluentIcons.server,
      section: NavSection.virtualization,
      shortTitle: 'Hyper',
      visible: hyperMacPageAvailable,
    ),
    NavEntry(
      path: '/tools/vmware',
      title: 'VMwareOS',
      icon: FluentIcons.desktop_screenshot,
      section: NavSection.virtualization,
      shortTitle: 'VMware',
      visible: vmwareOsPageAvailable,
    ),
  ],
);

const NavGroup toolsNavGroup = NavGroup(
  title: '实用工具',
  icon: FluentIcons.repair,
  shortTitle: '工具',
  section: NavSection.tools,
  entries: [
    NavEntry(
      path: '/tools/images',
      title: '镜像管理',
      icon: FluentIcons.hard_drive,
      section: NavSection.tools,
      shortTitle: '镜像',
    ),
    NavEntry(
      path: '/tools/oclp',
      title: 'OCLP补丁',
      icon: FluentIcons.publish_course,
      section: NavSection.tools,
      shortTitle: 'OCLP',
      visible: oclpPageAvailable,
    ),
    NavEntry(
      path: '/tools/updates',
      title: '资源更新',
      icon: FluentIcons.cloud_download,
      section: NavSection.tools,
      shortTitle: '更新',
    ),
    NavEntry(
      path: '/tools/storage-boot',
      title: '磁盘引导',
      icon: FluentIcons.hard_drive_group,
      section: NavSection.tools,
      shortTitle: '磁盘',
    ),
    NavEntry(
      path: '/tools/faq',
      title: '常见问题',
      icon: FluentIcons.help,
      section: NavSection.tools,
      shortTitle: 'FAQ',
    ),
  ],
);

/// 在线文档站：侧边栏「使用文档」与关于页共用。
const String docsSiteUrl = 'https://efibox.opkg.cn/guide/';

const List<NavEntry> footerNavEntries = [
  NavEntry(
    path: '/docs',
    title: '使用文档',
    icon: FluentIcons.doc_library,
    section: NavSection.footer,
    shortTitle: '文档',
  ),
  NavEntry(
    path: '/settings',
    title: '偏好设置',
    icon: FluentIcons.settings,
    section: NavSection.footer,
    shortTitle: '设置',
  ),
  NavEntry(
    path: '/about',
    title: '关于项目',
    icon: FluentIcons.info,
    section: NavSection.footer,
    shortTitle: '关于',
  ),
];

/// 所有分组（主区以外的栏目）。
const List<NavGroup> navGroups = [
  guideNavGroup,
  virtualNavGroup,
  toolsNavGroup,
];

/// 用于单测：所有标题。
List<String> get allNavTitles => [
      hardwareNav.title,
      for (final group in navGroups) ...[
        group.title,
        for (final entry in group.entries) entry.title,
      ],
      for (final entry in footerNavEntries) entry.title,
    ];

/// 当前可见的叶子项，按侧栏显示顺序（主区 → 分组子项 → 底部）。
List<NavEntry> visibleNavEntries() => [
      if (hardwareNav.isVisible) hardwareNav,
      for (final group in navGroups)
        if (group.hasVisibleEntries) ...group.visibleEntries,
      for (final entry in footerNavEntries)
        if (entry.isVisible) entry,
    ];

/// 所有叶子项（不区分可见性），按 branch 固定顺序。
List<NavEntry> allNavEntries() => [
      hardwareNav,
      for (final group in navGroups) ...group.entries,
      ...footerNavEntries,
    ];

/// branch 下标（`StatefulShellBranch` 的顺序）。
int navBranchIndex(String path) {
  final index = allNavEntries().indexWhere((entry) => entry.path == path);
  return index < 0 ? 0 : index;
}

/// 路径对应的叶子项（不存在或隐藏时返回 null）。
NavEntry? navEntryForPath(String path) {
  for (final entry in allNavEntries()) {
    if (entry.path == path) {
      return entry.isVisible ? entry : null;
    }
  }
  return null;
}

/// 路径在“可见叶子列表”中的下标，用于 `NavigationPane.selected`。
///
/// fluent 的 `selected` 只统计带 `body` 的叶子项，分组项不计入；
/// 隐藏项（如非 macOS 的 OCLP）会让 branch 下标与侧栏下标错位，
/// 因此必须按可见列表计算。
int navSelectedIndex(String path) {
  final entries = visibleNavEntries();
  final index = entries.indexWhere((entry) => entry.path == path);
  return index < 0 ? -1 : index;
}

/// 路径所属分组（一级项返回 null）。
NavGroup? navGroupOf(String path) {
  for (final group in navGroups) {
    if (group.entries.any((entry) => entry.path == path)) return group;
  }
  return null;
}

/// 标题栏文案：分组子项显示“分组 · 页面”。
String navTitleBarLabel(String path) {
  final entry = allNavEntries().firstWhere(
    (item) => item.path == path,
    orElse: () => hardwareNav,
  );
  final group = navGroupOf(path);
  return group == null
      ? entry.localizedTitle
      : '${group.localizedTitle} · ${entry.localizedTitle}';
}
