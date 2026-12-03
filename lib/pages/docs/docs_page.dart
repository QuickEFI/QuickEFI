import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:quickefi/application/nav_registry.dart';
import 'package:quickefi/pages/shared/widgets/app_frame.dart';
import 'package:quickefi/utils/app_design.dart';
import 'package:url_launcher/url_launcher.dart';

class _DocEntry {
  const _DocEntry(this.key, this.title, this.asset);

  final String key;
  final String title;
  final String asset;
}

const List<_DocEntry> _guideDocs = [
  _DocEntry('guide/index', '指南总览', 'assets/docs/guide/index.md'),
  _DocEntry('guide/quick-start', '快速开始', 'assets/docs/guide/quick-start.md'),
  _DocEntry('guide/workflow', '完整工作流', 'assets/docs/guide/workflow.md'),
  _DocEntry('guide/hardware', '硬件信息', 'assets/docs/guide/hardware.md'),
  _DocEntry('guide/wizard', '设置向导', 'assets/docs/guide/wizard.md'),
  _DocEntry('guide/ssdt', '定制 SSDT', 'assets/docs/guide/ssdt.md'),
  _DocEntry('guide/usb', '定制 USB', 'assets/docs/guide/usb.md'),
  _DocEntry('guide/edid', '定制 EDID', 'assets/docs/guide/edid.md'),
  _DocEntry('guide/generate', '生成引导', 'assets/docs/guide/generate.md'),
  _DocEntry('guide/history', '历史记录', 'assets/docs/guide/history.md'),
  _DocEntry('guide/theme', '主题管理', 'assets/docs/guide/theme.md'),
  _DocEntry('guide/images', '镜像管理', 'assets/docs/guide/images.md'),
  _DocEntry('guide/oclp', 'OCLP 补丁', 'assets/docs/guide/oclp.md'),
  _DocEntry('guide/resources', '资源更新', 'assets/docs/guide/resources.md'),
  _DocEntry('guide/mount', '分区挂载', 'assets/docs/guide/mount.md'),
  _DocEntry('guide/boot', '引导管理', 'assets/docs/guide/boot.md'),
  _DocEntry('guide/faq', '常见问题', 'assets/docs/guide/faq.md'),
];

const List<_DocEntry> _referenceDocs = [
  _DocEntry(
    'reference/index-format',
    '资源源与索引格式',
    'assets/docs/reference/index-format.md',
  ),
  _DocEntry('reference/build', '源码构建', 'assets/docs/reference/build.md'),
  _DocEntry('reference/notes', '注意事项', 'assets/docs/reference/notes.md'),
  _DocEntry('about', '关于 QuickEFI', 'assets/docs/about.md'),
  _DocEntry('changelog', '更新日志', 'assets/docs/changelog.md'),
];

final Map<String, _DocEntry> _docIndex = {
  for (final entry in [..._guideDocs, ..._referenceDocs]) entry.key: entry,
};

/// 应用内使用文档：直接读取随包内置的 Markdown，不依赖浏览器。
class DocsPage extends StatefulWidget {
  const DocsPage({super.key});

  @override
  State<DocsPage> createState() => _DocsPageState();
}

class _DocsPageState extends State<DocsPage> {
  final ScrollController _contentScroll = ScrollController();
  _DocEntry _current = _guideDocs.first;
  String _markdown = '';
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _open(_current);
  }

  @override
  void dispose() {
    _contentScroll.dispose();
    super.dispose();
  }

  Future<void> _open(_DocEntry entry) async {
    setState(() {
      _current = entry;
      _loading = true;
      _error = null;
    });
    try {
      final raw = await rootBundle.loadString(entry.asset);
      if (!mounted) return;
      setState(() {
        _markdown = _prepare(raw);
        _loading = false;
      });
      if (_contentScroll.hasClients) {
        _contentScroll.jumpTo(0);
      }
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = '文档读取失败：$error';
        _loading = false;
      });
    }
  }

  static String _prepare(String raw) {
    var text = raw;
    if (text.startsWith('---')) {
      final end = text.indexOf('\n---', 3);
      if (end != -1) {
        text = text.substring(end + 4);
      }
    }
    // VitePress 的 ::: tip / warning 容器在普通 Markdown 里去掉标记即可。
    text = text.replaceAll(RegExp(r'^:::\s*[A-Za-z]*.*$', multiLine: true), '');
    return text.trim();
  }

  void _handleLink(String? href) {
    if (href == null || href.isEmpty) return;
    final value = href.trim();
    if (value.startsWith('http://') || value.startsWith('https://')) {
      launchUrl(Uri.parse(value), mode: LaunchMode.externalApplication);
      return;
    }
    if (value.startsWith('#')) return;
    var path = value.split('#').first;
    path = path.replaceFirst(RegExp(r'^\.?/'), '');
    path = path.replaceFirst(RegExp(r'^\.\./'), '');
    if (path.endsWith('.md')) path = path.substring(0, path.length - 3);
    if (path.endsWith('/')) path = '${path}index';
    final entry = _docIndex[path] ??
        _docIndex[_guideDocs
            .map((item) => item.key)
            .firstWhere((key) => key.endsWith('/$path'), orElse: () => '')];
    if (entry != null) _open(entry);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);
    return AppPageShell(
      title: '使用文档',
      icon: Icons.menu_book_rounded,
      headerLeading: IconButton(
        tooltip: '返回',
        onPressed: () => Navigator.of(context).maybePop(),
        icon: const Icon(Icons.arrow_back_rounded, size: 18),
      ),
      trailing: OutlinedButton.icon(
        onPressed: () => launchUrl(
          Uri.parse(docsSiteUrl),
          mode: LaunchMode.externalApplication,
        ),
        icon: const Icon(Icons.open_in_new_rounded, size: 16),
        label: const Text('在线版'),
      ),
      body: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 236,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.pageGutter,
                AppSpacing.sm,
                AppSpacing.sm,
                AppSpacing.xl,
              ),
              children: [
                _sectionLabel(theme, '指南'),
                for (final entry in _guideDocs) _navItem(theme, palette, entry),
                const SizedBox(height: AppSpacing.md),
                _sectionLabel(theme, '参考'),
                for (final entry in _referenceDocs)
                  _navItem(theme, palette, entry),
              ],
            ),
          ),
          VerticalDivider(width: 1, color: palette.hairline),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _error != null
                    ? Center(
                        child: Text(
                          _error!,
                          style: theme.textTheme.bodySmall,
                        ),
                      )
                    : Scrollbar(
                        controller: _contentScroll,
                        child: SingleChildScrollView(
                          controller: _contentScroll,
                          padding: const EdgeInsets.fromLTRB(
                            AppSpacing.xl,
                            AppSpacing.sm,
                            AppSpacing.xl,
                            AppSpacing.xxl,
                          ),
                          child: MarkdownBody(
                            data: _markdown,
                            selectable: true,
                            onTapLink: (_, href, __) => _handleLink(href),
                            styleSheet:
                                MarkdownStyleSheet.fromTheme(theme).copyWith(
                              p: theme.textTheme.bodyMedium?.copyWith(
                                height: 1.7,
                              ),
                              h1: theme.textTheme.headlineSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                              h2: theme.textTheme.titleLarge?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                              h3: theme.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                              blockquoteDecoration: BoxDecoration(
                                color: theme.colorScheme.surfaceContainerLow,
                                borderRadius:
                                    BorderRadius.circular(AppRadius.sm),
                              ),
                              code: theme.textTheme.bodySmall?.copyWith(
                                fontFamily: 'Consolas',
                                backgroundColor:
                                    theme.colorScheme.surfaceContainerHigh,
                              ),
                            ),
                          ),
                        ),
                      ),
          ),
        ],
      ),
    );
  }

  Widget _sectionLabel(ThemeData theme, String text) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(AppSpacing.sm, 4, 4, 6),
      child: Text(
        text,
        style: theme.textTheme.labelSmall?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

  Widget _navItem(ThemeData theme, AppPalette palette, _DocEntry entry) {
    final active = entry.key == _current.key;
    return Padding(
      padding: const EdgeInsets.only(bottom: 2),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadius.sm),
        onTap: () => _open(entry),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          decoration: BoxDecoration(
            color: active ? palette.soft(palette.accent) : Colors.transparent,
            borderRadius: BorderRadius.circular(AppRadius.sm),
          ),
          child: Text(
            entry.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodySmall?.copyWith(
              color: active
                  ? palette.accentStrong
                  : theme.colorScheme.onSurfaceVariant,
              fontWeight: active ? FontWeight.w600 : FontWeight.w400,
            ),
          ),
        ),
      ),
    );
  }
}
