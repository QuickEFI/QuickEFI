import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:oktoast/oktoast.dart';
import 'package:quickefi/pages/shared/widgets/app_ui.dart';
import 'package:quickefi/utils/app_design.dart';
import 'package:url_launcher/url_launcher.dart';

class _FaqItem {
  const _FaqItem({required this.question, required this.answer});

  final String question;
  final String answer;
}

class _FaqSection {
  const _FaqSection({required this.title, required this.items});

  final String title;
  final List<_FaqItem> items;
}

/// 常见问题：从 assets/data/faq.json 读取，支持搜索与全部展开。
class FaqPage extends StatefulWidget {
  const FaqPage({super.key});

  @override
  State<FaqPage> createState() => _FaqPageState();
}

class _FaqPageState extends State<FaqPage> {
  static const _fullFaqUrl =
      'https://coding.pika.net.cn/index.php/archives/531/';

  List<_FaqSection> _sections = const [];
  String _query = '';
  bool _loading = true;
  bool _expandAll = false;
  int _revision = 0;

  @override
  void initState() {
    super.initState();
    _load();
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
                ),
              );
            }
          }
          sections.add(
            _FaqSection(
              title: section['title']?.toString() ?? '未分类',
              items: items,
            ),
          );
        }
      }
      if (!mounted) return;
      setState(() {
        _sections = sections;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _loading = false);
      showToast('读取常见问题失败：$error');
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
    final total =
        sections.fold<int>(0, (sum, section) => sum + section.items.length);

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Column(
        children: [
          AppPageHeader(
            title: '常见问题',
            subtitle: '安装、BIOS、显卡、网卡、USB、SSDT、OCLP 与本软件流程的高频问题。',
            leading: const AppIconBadge(icon: Icons.help_outline_rounded),
            trailing: TextButton.icon(
              onPressed: () => launchUrl(
                Uri.parse(_fullFaqUrl),
                mode: LaunchMode.externalApplication,
              ),
              icon: const Icon(Icons.open_in_new_rounded, size: 15),
              label: const Text('完整 FAQ'),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.pageGutter,
              0,
              AppSpacing.pageGutter,
              AppSpacing.sm,
            ),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 960),
                child: Row(
                  children: [
                    SizedBox(
                      width: 320,
                      child: TextField(
                        decoration: const InputDecoration(
                          isDense: true,
                          hintText: '搜索问题或关键词',
                          prefixIcon: Icon(Icons.search_rounded, size: 17),
                          border: OutlineInputBorder(),
                        ),
                        onChanged: (value) => setState(() => _query = value),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    AppPill('$total 条', tone: AppTone.neutral),
                    const Spacer(),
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
                      label: Text(_expandAll ? '全部收起' : '全部展开'),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.pageGutter,
                      AppSpacing.sm,
                      AppSpacing.pageGutter,
                      AppSpacing.xxl,
                    ),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 960),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            if (sections.isEmpty)
                              AppEmptyState(
                                icon: Icons.search_off_rounded,
                                title: '没有匹配的问答',
                                message: '换个关键词试试，或点右上角查看完整 FAQ。',
                              )
                            else
                              for (final section in sections) ...[
                                AppSectionLabel(
                                  '${section.title}（${section.items.length}）',
                                ),
                                Container(
                                  decoration: BoxDecoration(
                                    color: theme.colorScheme.surface,
                                    borderRadius:
                                        BorderRadius.circular(AppRadius.md),
                                    border: Border.all(color: palette.hairline),
                                  ),
                                  clipBehavior: Clip.antiAlias,
                                  child: Column(
                                    children: [
                                      for (var i = 0;
                                          i < section.items.length;
                                          i++) ...[
                                        if (i > 0)
                                          Divider(
                                            height: 1,
                                            color: palette.hairline,
                                          ),
                                        ExpansionTile(
                                          key: ValueKey(
                                            'faq-$_revision-${section.title}-$i',
                                          ),
                                          initiallyExpanded: _expandAll,
                                          tilePadding:
                                              const EdgeInsets.symmetric(
                                            horizontal: AppSpacing.md,
                                            vertical: 2,
                                          ),
                                          childrenPadding:
                                              const EdgeInsets.fromLTRB(
                                            AppSpacing.md,
                                            0,
                                            AppSpacing.md,
                                            AppSpacing.md,
                                          ),
                                          title: Text(
                                            section.items[i].question,
                                            style: theme.textTheme.bodyMedium
                                                ?.copyWith(
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                          children: [
                                            Align(
                                              alignment: Alignment.centerLeft,
                                              child: SelectableText(
                                                section.items[i].answer,
                                                style: theme.textTheme.bodySmall
                                                    ?.copyWith(
                                                  color: theme.colorScheme
                                                      .onSurfaceVariant,
                                                  height: 1.7,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                                const SizedBox(height: AppSpacing.md),
                              ],
                          ],
                        ),
                      ),
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}
