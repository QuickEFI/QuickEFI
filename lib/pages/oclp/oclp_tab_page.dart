import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:oktoast/oktoast.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';
import 'package:quickefi/pages/shared/widgets/app_ui.dart';
import 'package:quickefi/utils/app_design.dart';
import 'package:quickefi/utils/file_util.dart';
import 'package:quickefi/utils/remote/remote_index_service.dart';
import 'package:quickefi/utils/theme.dart';
import 'package:quickefi/utils/update/github_releases.dart';
import 'package:quickefi/utils/update/oclp_download_service.dart';
import 'package:quickefi/utils/update/update_http.dart';
import 'package:url_launcher/url_launcher.dart';

/// OCLP 三个分支与 KDK 下载列表（只提供下载，补丁在 macOS 内完成）。
class OCLPTabPage extends StatefulWidget {
  const OCLPTabPage({super.key});

  @override
  State<OCLPTabPage> createState() => _OCLPTabPageState();
}

class _OCLPTabPageState extends State<OCLPTabPage> {
  static const _tools = [
    (
      'OpenCore Legacy Patcher',
      '官方原版',
      'dortania/OpenCore-Legacy-Patcher',
      Icons.verified_user_outlined,
    ),
    (
      'OCLP-Mod',
      '中文本地化 / Intel Wi-Fi',
      'laobamac/OCLP-Mod',
      Icons.auto_fix_high_outlined,
    ),
    (
      'OCLP-X',
      'Tahoe / 新硬件增强',
      'JeoJay127/OCLP-X',
      Icons.science_outlined,
    ),
  ];

  List<GithubReleaseInfo> _kdkReleases = const [];
  bool _loadingKdk = true;
  String? _kdkError;
  final Map<String, GithubReleaseInfo?> _toolReleases = {};
  final Map<String, String?> _toolErrors = {};
  bool _loadingTools = true;

  @override
  void initState() {
    super.initState();
    _loadTools();
    _loadKdk();
  }

  Future<void> _loadTools() async {
    setState(() => _loadingTools = true);
    for (final tool in _tools) {
      try {
        final releases = await GithubReleasesService.fetch(tool.$3, perPage: 3);
        if (!mounted) return;
        setState(() {
          _toolReleases[tool.$3] = releases.isEmpty ? null : releases.first;
          _toolErrors[tool.$3] = null;
        });
      } catch (error) {
        if (!mounted) return;
        setState(() => _toolErrors[tool.$3] = '$error');
      }
    }
    if (mounted) setState(() => _loadingTools = false);
  }

  Future<void> _loadKdk() async {
    setState(() {
      _loadingKdk = true;
      _kdkError = null;
    });
    try {
      final releases = await GithubReleasesService.fetch(
        'dortania/KdkSupportPkg',
        perPage: 15,
      );
      final withDmg = releases
          .where((release) =>
              release.assets.any((asset) => asset.name.endsWith('.dmg')))
          .toList();
      if (!mounted) return;
      setState(() => _kdkReleases = withDmg);
    } catch (error) {
      if (!mounted) return;
      setState(() => _kdkError = '$error');
    } finally {
      if (mounted) setState(() => _loadingKdk = false);
    }
  }

  Future<void> _open(String url) {
    return launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Column(
        children: [
          AppPageHeader(
            title: 'OCLP补丁',
            subtitle: '三种分支与 KDK 下载。补丁需要在 macOS 中运行 OCLP 完成。',
            leading: const AppIconBadge(icon: Icons.healing_outlined),
            trailing: IconButton(
              onPressed: _loadingKdk ? null : _loadKdk,
              tooltip: '刷新 KDK 列表',
              icon: const Icon(Icons.refresh_rounded, size: 18),
            ),
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.pageGutter,
                AppSpacing.sm,
                AppSpacing.pageGutter,
                AppSpacing.xxl,
              ),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1100),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      LayoutBuilder(
                        builder: (context, constraints) {
                          final width = constraints.maxWidth;
                          final columns = width >= 900 ? 3 : 1;
                          final gap = AppSpacing.md;
                          final cardWidth = columns == 1
                              ? width
                              : (width - gap * (columns - 1)) / columns;
                          return Wrap(
                            spacing: gap,
                            runSpacing: gap,
                            children: [
                              for (final tool in _tools)
                                SizedBox(
                                  width: cardWidth,
                                  child: _ToolCard(
                                    name: tool.$1,
                                    tagline: tool.$2,
                                    repo: tool.$3,
                                    icon: tool.$4,
                                    release: _toolReleases[tool.$3],
                                    loading: _loadingTools &&
                                        !_toolReleases.containsKey(tool.$3),
                                    error: _toolErrors[tool.$3],
                                    onRefresh: _loadTools,
                                  ),
                                ),
                            ],
                          );
                        },
                      ),
                      const SizedBox(height: AppSpacing.xl),
                      Row(
                        children: [
                          Text(
                            'KDK 下载',
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontSize: 15,
                            ),
                          ),
                          const SizedBox(width: AppSpacing.sm),
                          Text(
                            '${_kdkReleases.length} 个版本',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                          const Spacer(),
                          TextButton.icon(
                            onPressed: () => _open(
                              'https://github.com/dortania/KdkSupportPkg/releases',
                            ),
                            icon: const Icon(Icons.open_in_new_rounded, size: 15),
                            label: const Text('全部版本'),
                          ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      if (_loadingKdk)
                        const Padding(
                          padding: EdgeInsets.all(AppSpacing.xxl),
                          child: Center(child: CircularProgressIndicator()),
                        )
                      else if (_kdkError != null)
                        _KdkErrorCard(
                          onRetry: _loadKdk,
                          onOpen: _open,
                        )
                      else
                        _KdkList(releases: _kdkReleases, onOpen: _open),
                      const SizedBox(height: AppSpacing.xl),
                      const _OclpCustomSource(),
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

class _ToolCard extends StatefulWidget {
  const _ToolCard({
    required this.name,
    required this.tagline,
    required this.repo,
    required this.icon,
    required this.release,
    required this.loading,
    required this.error,
    required this.onRefresh,
  });

  final String name;
  final String tagline;
  final String repo;
  final IconData icon;
  final GithubReleaseInfo? release;
  final bool loading;
  final String? error;
  final Future<void> Function() onRefresh;

  @override
  State<_ToolCard> createState() => _ToolCardState();
}

class _ToolCardState extends State<_ToolCard> {
  OclpAcceleration _acceleration = OclpAcceleration.options[1];
  File? _localFile;
  bool _downloading = false;
  double? _progress;

  GithubReleaseAsset? get _asset {
    final release = widget.release;
    return release == null ? null : OclpDownloadService.pickAsset(release);
  }

  @override
  void initState() {
    super.initState();
    _resolveLocal();
  }

  @override
  void didUpdateWidget(covariant _ToolCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.release != widget.release) _resolveLocal();
  }

  Future<void> _resolveLocal() async {
    final release = widget.release;
    if (release == null) return;
    final file = await OclpDownloadService.downloaded(widget.repo, release);
    if (mounted) setState(() => _localFile = file);
  }

  Future<void> _download() async {
    final release = widget.release;
    final asset = _asset;
    if (release == null || asset == null || _downloading) return;
    setState(() {
      _downloading = true;
      _progress = null;
    });
    try {
      final file = await OclpDownloadService.download(
        repo: widget.repo,
        release: release,
        asset: asset,
        acceleration: _acceleration,
        onProgress: (fraction, received, total) {
          if (mounted) setState(() => _progress = fraction);
        },
      );
      if (!mounted) return;
      setState(() => _localFile = file);
      showToast('已下载 ${asset.name}');
    } catch (error) {
      if (mounted) showToast('下载失败：$error');
    } finally {
      if (mounted) {
        setState(() {
          _downloading = false;
          _progress = null;
        });
      }
    }
  }

  Future<void> _launch() async {
    final file = _localFile;
    if (file == null) return;
    final ok = await OclpDownloadService.launch(file);
    if (!ok && mounted) {
      showToast(Platform.isMacOS ? '启动失败' : '仅 macOS 可以启动 OCLP');
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);
    final release = widget.release;
    final asset = _asset;
    final downloaded = _localFile != null;

    return Container(
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: palette.hairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              AppIconBadge(icon: widget.icon, size: 38),
              const Spacer(),
              if (release != null)
                AppPill(
                  release.tag,
                  tone: downloaded ? AppTone.success : AppTone.neutral,
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          Text(
            widget.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.titleSmall?.copyWith(fontSize: 14),
          ),
          const SizedBox(height: 2),
          Text(
            widget.tagline,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          if (widget.loading)
            const Center(
              child: SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            )
          else if (widget.error != null || release == null || asset == null)
            Row(
              children: [
                Expanded(
                  child: Text(
                    widget.error == null ? '未找到可下载资产' : '获取失败',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: palette.warning,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: widget.onRefresh,
                  child: const Text('重试'),
                ),
              ],
            )
          else ...[
            Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    onPressed: _downloading
                        ? null
                        : (downloaded
                            ? (Platform.isMacOS ? _launch : null)
                            : _download),
                    icon: _downloading
                        ? const SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : Icon(
                            downloaded ? Icons.play_arrow_rounded : Icons.download_rounded,
                            size: 17,
                          ),
                    label: Text(
                      _downloading
                          ? (_progress == null
                              ? '下载中…'
                              : '${(_progress! * 100).round()}%')
                          : downloaded
                              ? (Platform.isMacOS ? '启动' : '已下载')
                              : '下载',
                    ),
                  ),
                ),
                const SizedBox(width: 4),
                PopupMenuButton<OclpAcceleration>(
                  tooltip: '下载加速',
                  initialValue: _acceleration,
                  onSelected: (value) => setState(() => _acceleration = value),
                  itemBuilder: (context) => [
                    for (final option in OclpAcceleration.options)
                      PopupMenuItem(
                        value: option,
                        child: Text(option.label),
                      ),
                  ],
                  child: Container(
                    height: 38,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    decoration: BoxDecoration(
                      border: Border.all(color: palette.hairline),
                      borderRadius: BorderRadius.circular(AppRadius.sm),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          _acceleration.label,
                          style: theme.textTheme.labelSmall,
                        ),
                        const Icon(Icons.arrow_drop_down, size: 16),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            if (downloaded) ...[
              const SizedBox(height: 4),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton.icon(
                  onPressed: () => OclpDownloadService.reveal(_localFile!),
                  icon: const Icon(Icons.folder_open_rounded, size: 14),
                  label: const Text('打开所在文件夹'),
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }
}

class _KdkList extends StatelessWidget {
  const _KdkList({required this.releases, required this.onOpen});

  final List<GithubReleaseInfo> releases;
  final Future<void> Function(String) onOpen;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);

    return Container(
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: palette.hairline),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          for (var index = 0; index < releases.length; index++) ...[
            if (index > 0)
              Divider(height: 1, thickness: 1, color: palette.hairline),
            Builder(
              builder: (context) {
                final release = releases[index];
                final dmg = release.assets
                    .where((asset) => asset.name.endsWith('.dmg'))
                    .toList();
                final asset = dmg.isEmpty ? null : dmg.first;
                return Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.lg,
                    vertical: AppSpacing.sm + 2,
                  ),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 150,
                        child: Text(
                          release.tag,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: monoStyle(context, fontSize: 11.5).copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      Expanded(
                        child: Text(
                          asset == null ? '无 DMG' : asset.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                      if (asset != null) ...[
                        SizedBox(
                          width: 80,
                          child: Text(
                            _formatSize(asset.size),
                            textAlign: TextAlign.right,
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                        const SizedBox(width: AppSpacing.md),
                        IconButton(
                          tooltip: 'GitHub 下载',
                          onPressed: () => onOpen(asset.downloadUrl),
                          icon: const Icon(Icons.download_rounded, size: 17),
                        ),
                        IconButton(
                          tooltip: '加速下载',
                          onPressed: () => onOpen(
                            GithubReleasesService.proxied(asset.downloadUrl),
                          ),
                          icon: const Icon(Icons.bolt_rounded, size: 17),
                        ),
                      ],
                    ],
                  ),
                );
              },
            ),
          ],
        ],
      ),
    );
  }

  String _formatSize(int bytes) {
    if (bytes <= 0) return '-';
    final mb = bytes / (1024 * 1024);
    if (mb >= 1024) return '${(mb / 1024).toStringAsFixed(1)} GB';
    return '${mb.toStringAsFixed(0)} MB';
  }
}

class _KdkErrorCard extends StatelessWidget {
  const _KdkErrorCard({
    required this.onRetry,
    required this.onOpen,
  });

  final VoidCallback onRetry;
  final Future<void> Function(String) onOpen;

  @override
  Widget build(BuildContext context) {
    return AppInfoBanner(
      title: 'KDK 列表获取失败',
      message: '可以重试，或直接打开 KDKSupportPkg 的发布页选择版本。',
      tone: AppTone.warning,
      icon: Icons.cloud_off_rounded,
      action: Wrap(
        spacing: AppSpacing.sm,
        children: [
          TextButton(onPressed: onRetry, child: const Text('重试')),
          TextButton(
            onPressed: () => onOpen(
              'https://github.com/dortania/KdkSupportPkg/releases',
            ),
            child: const Text('打开发布页'),
          ),
        ],
      ),
    );
  }
}


/// 自定义 OCLP 索引：读取偏好设置里的「OCLP 自定义索引 URL」。
class _OclpCustomSource extends StatefulWidget {
  const _OclpCustomSource();

  @override
  State<_OclpCustomSource> createState() => _OclpCustomSourceState();
}

class _OclpCustomSourceState extends State<_OclpCustomSource> {
  List<Map<String, dynamic>> _entries = const [];
  bool _loading = false;
  String? _error;
  String? _downloading;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _load();
    });
  }

  String get _url {
    try {
      return context.read<AppTheme>().oclpIndexUrl.trim();
    } catch (_) {
      return '';
    }
  }

  Future<void> _load() async {
    final url = _url;
    if (url.isEmpty || _loading) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final body = await RemoteIndexService.fetchText(url);
      final decoded = jsonDecode(body);
      final dynamic list = decoded is Map
          ? (decoded['tools'] ?? decoded['oclp'] ?? decoded['items'])
          : (decoded is List ? decoded : null);
      final entries = list is List
          ? list
              .whereType<Map>()
              .map((item) => Map<String, dynamic>.from(item))
              .where((item) =>
                  (item['download'] ?? item['url'] ?? item['downloadUrl'])
                      ?.toString()
                      .isNotEmpty ==
                  true)
              .toList()
          : <Map<String, dynamic>>[];
      if (!mounted) return;
      setState(() => _entries = entries);
    } catch (error) {
      if (mounted) setState(() => _error = '$error');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  String _downloadUrlOf(Map<String, dynamic> entry) {
    final raw = (entry['download'] ??
            entry['url'] ??
            entry['downloadUrl'] ??
            '')
        .toString();
    final prefix = context.read<AppTheme>().githubProxyPrefix.trim();
    if (prefix.isNotEmpty && raw.startsWith('http')) {
      return '$prefix$raw';
    }
    return raw;
  }

  Future<void> _download(Map<String, dynamic> entry) async {
    final url = _downloadUrlOf(entry);
    if (url.isEmpty) return;
    final name = entry['name']?.toString() ?? 'oclp';
    final fileName = url.split('/').last.split('?').first;
    setState(() => _downloading = name);
    try {
      final support = await getApplicationSupportDirectory();
      final target = File(
        p.join(support.path, 'oclp', 'custom', fileName.isEmpty ? '$name.zip' : fileName),
      );
      await UpdateHttp.download([url], target);
      if (!mounted) return;
      showToast('已下载到 ${target.path}');
      FileUtils.revealInFileExplorer(target.path);
    } catch (error) {
      if (mounted) showToast('下载失败：$error');
    } finally {
      if (mounted) setState(() => _downloading = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);
    final url = _url;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Text(
              '自定义 OCLP 源',
              style: theme.textTheme.titleSmall?.copyWith(fontSize: 15),
            ),
            const SizedBox(width: AppSpacing.sm),
            if (url.isNotEmpty)
              Text(
                url,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: monoStyle(context, fontSize: 10.5).copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            const Spacer(),
            TextButton.icon(
              onPressed: _loading ? null : _load,
              icon: _loading
                  ? const SizedBox(
                      width: 12,
                      height: 12,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.refresh_rounded, size: 15),
              label: const Text('刷新'),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
        if (url.isEmpty)
          AppInfoBanner(
            title: '未配置自定义源',
            message: '在偏好设置的「资源源」里填写 OCLP 自定义索引 URL，'
                '即可在此处列出你自己的安装包或镜像。',
            tone: AppTone.neutral,
            icon: Icons.info_outline_rounded,
            action: TextButton(
              onPressed: () => context.go('/settings'),
              child: const Text('去设置'),
            ),
          )
        else if (_error != null)
          AppInfoBanner(
            title: '读取失败',
            message: _error!,
            tone: AppTone.danger,
            icon: Icons.error_outline_rounded,
          )
        else if (_entries.isEmpty)
          AppInfoBanner(
            title: _loading ? '正在读取…' : '索引里没有可用条目',
            message: '索引需包含 tools / oclp / items 数组，每项至少含 download 或 url。',
            tone: AppTone.neutral,
            icon: Icons.info_outline_rounded,
          )
        else
          Container(
            decoration: BoxDecoration(
              color: theme.colorScheme.surface,
              borderRadius: BorderRadius.circular(AppRadius.md),
              border: Border.all(color: palette.hairline),
            ),
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                for (final entry in _entries)
                  ListTile(
                    dense: true,
                    leading: const Icon(Icons.archive_outlined, size: 18),
                    title: Text(
                      entry['name']?.toString() ?? 'OCLP',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: Text(
                      [
                        if ((entry['version']?.toString() ?? '').isNotEmpty)
                          'v${entry['version']}',
                        if ((entry['notes']?.toString() ?? '').isNotEmpty)
                          entry['notes'].toString(),
                      ].join(' · '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    trailing: FilledButton(
                      onPressed: _downloading != null
                          ? null
                          : () => _download(entry),
                      child: Text(
                        _downloading == entry['name'] ? '下载中…' : '下载',
                      ),
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}
