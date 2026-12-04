import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:quickefi/application/nav_registry.dart';
import 'package:quickefi/pages/shared/widgets/app_frame.dart';
import 'package:quickefi/utils/app_design.dart';
import 'package:quickefi/utils/docs/docs_catalog.dart';
import 'package:url_launcher/url_launcher.dart';

/// 应用内使用文档：直接读取随包内置的 Markdown，不依赖浏览器。
class DocsPage extends StatefulWidget {
  const DocsPage({super.key});

  @override
  State<DocsPage> createState() => _DocsPageState();
}

class _DocsPageState extends State<DocsPage> {
  final ScrollController _contentScroll = ScrollController();
  final ScrollController _tocScroll = ScrollController();
  AppDocEntry _current = guideDocs.first;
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
    _tocScroll.dispose();
    super.dispose();
  }

  Future<void> _open(AppDocEntry entry) async {
    setState(() {
      _current = entry;
      _loading = true;
      _error = null;
    });
    try {
      final raw = await rootBundle.loadString(entry.asset);
      if (!mounted) return;
      setState(() {
        _markdown = prepareDocMarkdown(raw);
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
    final entry = appDocIndex[path] ??
        appDocIndex[guideDocs
            .map((item) => item.key)
            .firstWhere((key) => key.endsWith('/$path'), orElse: () => '')];
    if (entry != null) _open(entry);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);
    // 文档页作为应用内容区里的一页：目录与正文对齐页面内容网格，
    // 与标题、其它页面共用同一最大宽度和左右留白。
    return AppPageShell(
      title: '使用文档',
      icon: Icons.menu_book_rounded,
      trailing: OutlinedButton.icon(
        onPressed: () => launchUrl(
          Uri.parse(docsSiteUrl),
          mode: LaunchMode.externalApplication,
        ),
        icon: const Icon(Icons.open_in_new_rounded, size: 16),
        label: const Text('在线版'),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: AppLayout.pageMaxWidth),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.pageGutter,
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  width: 152,
                  child: Scrollbar(
                    controller: _tocScroll,
                    child: ListView(
                      controller: _tocScroll,
                      padding: const EdgeInsets.only(
                        top: AppSpacing.xs,
                        bottom: AppSpacing.xl,
                      ),
                      children: [
                        _sectionLabel(theme, '使用指南'),
                        for (final entry in guideDocs)
                          _navItem(theme, palette, entry),
                        const SizedBox(height: AppSpacing.md),
                        _sectionLabel(theme, '参考资料'),
                        for (final entry in referenceDocs)
                          _navItem(theme, palette, entry),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: AppSpacing.md),
                VerticalDivider(width: 1, color: palette.hairline),
                const SizedBox(width: AppSpacing.md),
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
                                  0,
                                  AppSpacing.xs,
                                  0,
                                  AppSpacing.xxl,
                                ),
                                child: MarkdownBody(
                                  data: _markdown,
                                  selectable: true,
                                  onTapLink: (_, href, __) => _handleLink(href),
                                  styleSheet: MarkdownStyleSheet.fromTheme(
                                    theme,
                                  ).copyWith(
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
                                      color:
                                          theme.colorScheme.surfaceContainerLow,
                                      borderRadius: BorderRadius.circular(
                                        AppRadius.sm,
                                      ),
                                    ),
                                    code: theme.textTheme.bodySmall?.copyWith(
                                      fontFamily: 'Consolas',
                                      backgroundColor: theme
                                          .colorScheme.surfaceContainerHigh,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                ),
              ],
            ),
          ),
        ),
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

  Widget _navItem(ThemeData theme, AppPalette palette, AppDocEntry entry) {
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
