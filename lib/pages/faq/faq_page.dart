import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:oktoast/oktoast.dart';
import 'package:quickefi/pages/shared/widgets/app_frame.dart';
import 'package:quickefi/pages/shared/widgets/app_toolbar.dart';
import 'package:quickefi/pages/shared/widgets/app_ui.dart';
import 'package:quickefi/utils/app_design.dart';
import 'package:quickefi/utils/i18n.dart';
import 'package:url_launcher/url_launcher.dart';

class _FaqItem {
  const _FaqItem({required this.question, required this.answer, this.url});

  final String question;
  final String answer;

  /// 可选：延伸阅读 / 教程链接。
  final String? url;
}

class _FaqSection {
  const _FaqSection({required this.title, required this.items});

  final String title;
  final List<_FaqItem> items;
}

/// 常见问题：按分类 Tab 展示，支持搜索、全部展开与外部教程链接。
class FaqPage extends StatefulWidget {
  const FaqPage({super.key});

  @override
  State<FaqPage> createState() => _FaqPageState();
}

class _FaqPageState extends State<FaqPage> with SingleTickerProviderStateMixin {
  static const _fullFaqUrl =
      'https://coding.pika.net.cn/index.php/archives/531/';

  List<_FaqSection> _sections = const [];
  TabController? _tabs;
  String _query = '';
  bool _loading = true;
  bool _expandAll = false;
  int _revision = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _tabs?.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final raw = await rootBundle.loadString('assets/data/faq.json');
      final decoded = jsonDecode(raw);
      final sections = <_FaqSection>[];
      if (decoded is Map && decoded['sections'] is List) {
        for (final section in decoded['sections'] as List) {
          if (section is! Map) continue;
          final items = <_FaqItem>[];
          final list = section['items'];
          if (list is List) {
            for (final item in list) {
              if (item is! Map) continue;
              items.add(
                _FaqItem(
                  question: item['q']?.toString() ?? '',
                  answer: item['a']?.toString() ?? '',
                  url: item['url']?.toString(),
                ),
              );
            }
          }
          sections.add(
            _FaqSection(
              title: section['title']?.toString() ?? L10n.s('未分类'),
              items: items,
            ),
          );
        }
      }
      if (!mounted) return;
      setState(() {
        _sections = sections;
        _loading = false;
        _tabs?.dispose();
        _tabs = TabController(length: sections.length, vsync: this);
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _loading = false);
      showToast(L10n.sp('读取常见问题失败：{error}', {'error': '$error'}));
    }
  }

  List<_FaqSection> get _filtered {
    final query = _query.trim().toLowerCase();
    if (query.isEmpty) return _sections;
    final result = <_FaqSection>[];
    for (final section in _sections) {
      final items = section.items
          .where(
            (item) =>
                item.question.toLowerCase().contains(query) ||
                item.answer.toLowerCase().contains(query),
          )
          .toList();
      if (items.isNotEmpty) {
        result.add(_FaqSection(title: section.title, items: items));
      }
    }
    return result;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);
    final sections = _filtered;
    final searching = _query.trim().isNotEmpty;
    final total =
        sections.fold<int>(0, (sum, section) => sum + section.items.length);

    return AppPageShell(
      title: L10n.s('常见问题'),
      icon: Icons.help_outline_rounded,
      trailing: TextButton.icon(
        onPressed: () => launchUrl(
          Uri.parse(_fullFaqUrl),
          mode: LaunchMode.externalApplication,
        ),
        icon: const Icon(Icons.open_in_new_rounded, size: 15),
        label: Text(L10n.s('完整 FAQ')),
      ),
      toolbar: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.pageGutter,
          0,
          AppSpacing.pageGutter,
          AppSpacing.sm,
        ),
        child: AppToolbar(
          padding: EdgeInsets.zero,
          search: TextField(
            decoration: InputDecoration(
              isDense: true,
              hintText: L10n.s('搜索问题或关键词'),
              prefixIcon: const Icon(Icons.search_rounded, size: 17),
              border: const OutlineInputBorder(),
            ),
            onChanged: (value) => setState(() => _query = value),
          ),
          filters: [
            AppPill(
              L10n.sp('{count} 条', {'count': '$total'}),
              tone: AppTone.neutral,
            ),
          ],
          actions: [
            TextButton.icon(
              onPressed: () => setState(() {
                _expandAll = !_expandAll;
                _revision++;
              }),
              icon: Icon(
                _expandAll
                    ? Icons.unfold_less_rounded
                    : Icons.unfold_more_rounded,
                size: 16,
              ),
              label: Text(_expandAll ? L10n.s('全部收起') : L10n.s('全部展开')),
            ),
          ],
        ),
      ),
      tabs: (!_loading && !searching) ? _buildTabs(context, palette) : null,
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : searching || _tabs == null
              ? _buildSearchResult(context, theme, palette, sections)
              : TabBarView(
                  controller: _tabs,
                  children: [
                    for (final section in _sections)
                      _FaqList(
                        section: section,
                        expandAll: _expandAll,
                        revision: _revision,
                      ),
                  ],
                ),
    );
  }

  Widget _buildTabs(BuildContext context, AppPalette palette) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.pageGutter,
        AppSpacing.xs,
        AppSpacing.pageGutter,
        AppSpacing.sm,
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: AppLayout.pageMaxWidth),
          // Wrap 在松约束下会收缩到内容宽度并被 Center 居中，
          // 左侧就空出一块；铺满内容宽度才能和搜索框、列表左对齐。
          child: SizedBox(
            width: double.infinity,
            child: AnimatedBuilder(
              animation: _tabs!,
              builder: (context, _) {
                return Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (var i = 0; i < _sections.length; i++)
                      InkWell(
                        borderRadius: BorderRadius.circular(AppRadius.pill),
                        onTap: () => _tabs!.animateTo(i),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 11,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: _tabs!.index == i
                                ? palette.soft(palette.accent)
                                : theme.colorScheme.surface,
                            borderRadius: BorderRadius.circular(AppRadius.pill),
                            border: Border.all(
                              color: _tabs!.index == i
                                  ? palette.accent.withValues(alpha: 0.35)
                                  : palette.hairline,
                            ),
                          ),
                          child: Text(
                            '${_sections[i].title} ${_sections[i].items.length}',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: _tabs!.index == i
                                  ? palette.accentStrong
                                  : theme.colorScheme.onSurfaceVariant,
                              fontWeight: _tabs!.index == i
                                  ? FontWeight.w600
                                  : FontWeight.w400,
                            ),
                          ),
                        ),
                      ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSearchResult(
    BuildContext context,
    ThemeData theme,
    AppPalette palette,
    List<_FaqSection> sections,
  ) {
    if (sections.isEmpty) {
      return Center(
        child: AppEmptyState(
          icon: Icons.search_off_rounded,
          title: L10n.s('没有匹配的问答'),
          message: L10n.s('换个关键词试试，或点右上角查看完整 FAQ。'),
        ),
      );
    }
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.pageGutter,
        AppSpacing.sm,
        AppSpacing.pageGutter,
        AppSpacing.xxl,
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: AppLayout.pageMaxWidth),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final section in sections) ...[
                AppSectionLabel(
                  L10n.sp('{title}（{count}）', {
                    'title': section.title,
                    'count': '${section.items.length}',
                  }),
                ),
                _FaqList(
                  section: section,
                  expandAll: _expandAll,
                  revision: _revision,
                  showTitle: false,
                ),
                const SizedBox(height: AppSpacing.md),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// 单个分类的问答列表。
class _FaqList extends StatelessWidget {
  const _FaqList({
    required this.section,
    required this.expandAll,
    required this.revision,
    this.showTitle = false,
  });

  final _FaqSection section;
  final bool expandAll;
  final int revision;
  final bool showTitle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.pageGutter,
        AppSpacing.sm,
        AppSpacing.pageGutter,
        AppSpacing.xxl,
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: AppLayout.pageMaxWidth),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (showTitle) AppSectionLabel(section.title),
              Container(
                decoration: BoxDecoration(
                  color: theme.colorScheme.surface,
                  borderRadius: BorderRadius.circular(AppRadius.md),
                  border: Border.all(color: palette.hairline),
                ),
                clipBehavior: Clip.antiAlias,
                child: Column(
                  children: [
                    for (var i = 0; i < section.items.length; i++) ...[
                      if (i > 0) Divider(height: 1, color: palette.hairline),
                      ExpansionTile(
                        key: ValueKey(
                          'faq-$revision-${section.title}-$i',
                        ),
                        initiallyExpanded: expandAll,
                        tilePadding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.md,
                          vertical: 2,
                        ),
                        childrenPadding: const EdgeInsets.fromLTRB(
                          AppSpacing.md,
                          0,
                          AppSpacing.md,
                          AppSpacing.md,
                        ),
                        title: Text(
                          section.items[i].question,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        children: [
                          Align(
                            alignment: Alignment.centerLeft,
                            child: SelectableText(
                              section.items[i].answer,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                                height: 1.7,
                              ),
                            ),
                          ),
                          if ((section.items[i].url ?? '').isNotEmpty) ...[
                            const SizedBox(height: AppSpacing.sm),
                            Align(
                              alignment: Alignment.centerLeft,
                              child: TextButton.icon(
                                onPressed: () => launchUrl(
                                  Uri.parse(section.items[i].url!),
                                  mode: LaunchMode.externalApplication,
                                ),
                                icon: const Icon(
                                  Icons.open_in_new_rounded,
                                  size: 15,
                                ),
                                label: Text(L10n.s('打开链接')),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
