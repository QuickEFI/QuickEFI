import 'package:flutter/material.dart';
import 'package:oktoast/oktoast.dart';
import 'package:quickefi/pages/shared/widgets/app_frame.dart';
import 'package:quickefi/pages/shared/widgets/app_ui.dart';
import 'package:quickefi/pages/shared/widgets/config_deck.dart';
import 'package:quickefi/utils/app_design.dart';
import 'package:quickefi/utils/config/services/config_service.dart';
import 'package:quickefi/utils/constant.dart';
import 'package:quickefi/utils/file_util.dart';
import 'package:quickefi/utils/i18n.dart';
import 'package:quickefi/utils/update/kext_update_catalog.dart';
import 'package:quickefi/utils/update/kext_version_reader.dart';
import 'package:quickefi/utils/update/oc_kext_update_service.dart';
import 'package:quickefi/utils/update/oc_version_notifier.dart';
import 'package:quickefi/utils/update/runtime_asset_store.dart';
import 'package:quickefi/utils/update/update_mirror.dart';
import 'package:quickefi/utils/update/update_release.dart';
import 'package:sp_util/sp_util.dart';

class UpdateCenterPage extends StatefulWidget {
  const UpdateCenterPage({super.key});

  @override
  State<UpdateCenterPage> createState() => _UpdateCenterPageState();
}

class _UpdateCenterPageState extends State<UpdateCenterPage> {
  final RuntimeAssetStore _store = RuntimeAssetStore.instance;
  final OcKextUpdateService _service = OcKextUpdateService();
  final TextEditingController _searchController = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  UpdateMirror _mirror = UpdateMirror.auto;
  bool _loadingLocal = true;
  bool _checking = false;
  bool _busy = false;
  String? _error;
  String? _status;
  String? _taskLabel;
  double? _progress;
  String? _installingEntry;

  List<UpdateRelease> _ocReleases = const [];
  String? _selectedOcVersion;
  final Map<String, UpdateRelease?> _latestKexts = {};
  final Map<String, String> _bundledVersions = {};
  final Map<String, String> _installedVersions = {};
  String _bundledOcVersion = '';
  String _selectedGroup = '全部';
  String _query = '';

  @override
  void initState() {
    super.initState();
    _mirror = UpdateMirror.fromName(
      SpUtil.getString(Constant.updateMirrorKey),
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadLocalVersions();
      _refreshOpenCore();
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _loadLocalVersions() async {
    final bundledOc = (await FileUtils.getBundledOCVersion())
        .replaceFirst(RegExp(r'^[vV]'), '');
    final bundled = <String, String>{};
    final installed = <String, String>{};

    for (final entry in KextUpdateCatalog.entries) {
      bundled[entry.id] = await KextVersionReader.bundledVersion(
        entry.bundles.first,
      );
      installed[entry.id] = _installedForEntry(entry);
    }

    if (!mounted) return;
    setState(() {
      _bundledOcVersion = bundledOc;
      _bundledVersions
        ..clear()
        ..addAll(bundled);
      _installedVersions
        ..clear()
        ..addAll(installed);
      _loadingLocal = false;
    });
  }

  String _installedForEntry(KextUpdateEntry entry) {
    final versions = entry.bundles
        .map((bundle) => _store.installedKextVersion(bundle) ?? '')
        .where((version) => version.isNotEmpty)
        .toSet();
    if (versions.isEmpty) return '';
    if (versions.length == 1) return versions.first;
    return '混合';
  }

  Future<void> _refreshOpenCore() async {
    if (_checking) return;
    setState(() {
      _checking = true;
      _error = null;
    });
    try {
      final releases = await _service.fetchOpenCoreReleases(_mirror);
      if (!mounted) return;
      setState(() {
        _ocReleases = releases;
        if (releases.isNotEmpty) {
          final versions = releases.map((item) => item.version).toList();
          if (_selectedOcVersion == null ||
              !versions.contains(_selectedOcVersion)) {
            _selectedOcVersion = versions.first;
          }
        }
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  Future<void> _checkKexts({bool force = false}) async {
    if (_checking) return;
    final targets = KextUpdateCatalog.entries
        .where((entry) => force || !_latestKexts.containsKey(entry.id))
        .toList();
    if (targets.isEmpty) return;

    setState(() {
      _checking = true;
      _error = null;
      _status = L10n.sp('正在检查 {index}/{total}', {
        'index': '0',
        'total': '${targets.length}',
      });
    });

    var index = 0;
    Object? lastError;
    Future<void> worker() async {
      while (index < targets.length) {
        final entry = targets[index++];
        try {
          final release = await _service.fetchLatestKextRelease(entry, _mirror);
          if (!mounted) return;
          setState(() {
            _latestKexts[entry.id] = release;
            _status = L10n.sp('正在检查 {index}/{total}', {
              'index': '$index',
              'total': '${targets.length}',
            });
          });
        } catch (error) {
          lastError = error;
        }
      }
    }

    await Future.wait(List.generate(3, (_) => worker()));
    if (!mounted) return;
    setState(() {
      _checking = false;
      _status = null;
      if (lastError != null) _error = lastError.toString();
    });
  }

  Future<void> _setMirror(UpdateMirror? mirror) async {
    if (mirror == null || mirror == _mirror) return;
    setState(() {
      _mirror = mirror;
      _latestKexts.clear();
      _ocReleases = const [];
      _selectedOcVersion = null;
      _error = null;
    });
    await SpUtil.putString(Constant.updateMirrorKey, mirror.name);
    await _refreshOpenCore();
  }

  Future<void> _installOpenCore(UpdateRelease release) async {
    await _runBusy('OpenCore', () async {
      await _service.installOpenCore(
        release: release,
        mirror: _mirror,
        onProgress: _onProgress,
      );
      await _publishOpenCoreVersion(release.version);
      await _loadLocalVersions();
      if (!mounted) return;
      showToast(
        L10n.sp('OpenCore 已更新到 {version}', {'version': release.version}),
      );
    });
  }

  Future<void> _restoreOpenCore() async {
    await _runBusy('OpenCore', () async {
      await _store.restoreOpenCore();
      final version = await FileUtils.getOCVerion();
      await _publishOpenCoreVersion(version);
      await _loadLocalVersions();
      if (!mounted) return;
      showToast(
        L10n.sp('已恢复内置 OpenCore {version}', {'version': version}),
      );
    });
  }

  Future<void> _publishOpenCoreVersion(String version) async {
    SpUtil.putString(Constant.openCoreVersionKey, version);
    openCoreVersionNotifier.value = version;
    ConfigService().ocVersion = 'OpenCore-$version';
  }

  Future<void> _installKext(
    KextUpdateEntry entry,
    UpdateRelease release,
  ) async {
    await _runBusy(entry.id, () async {
      _installingEntry = entry.id;
      await _service.installKext(
        entry: entry,
        release: release,
        mirror: _mirror,
        onProgress: _onProgress,
      );
      await _loadLocalVersions();
      if (!mounted) return;
      showToast(
        L10n.sp('{name} 已更新到 {version}', {
          'name': entry.id,
          'version': release.version,
        }),
      );
    });
    if (mounted) setState(() => _installingEntry = null);
  }

  Future<void> _restoreKext(KextUpdateEntry entry) async {
    await _runBusy(entry.id, () async {
      for (final bundle in entry.bundles) {
        await _store.restoreKext(bundle);
      }
      await _loadLocalVersions();
      if (!mounted) return;
      showToast(L10n.sp('{name} 已恢复内置版本', {'name': entry.id}));
    });
  }

  Future<void> _updateAll() async {
    final targets = _updatableEntries;
    if (targets.isEmpty || _busy) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(L10n.s('更新全部 Kext')),
        content: Text(
          L10n.sp(
            '将下载并安装 {count} 组 Kext 的最新版本。\n'
            '更新只写入应用数据目录，不影响本次已生成的 EFI。',
            {'count': '${targets.length}'},
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(L10n.s('取消')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(L10n.s('开始更新')),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    await _runBusy(L10n.s('全部 Kext'), () async {
      var success = 0;
      final failed = <String>[];
      for (var i = 0; i < targets.length; i++) {
        if (!mounted) return;
        final entry = targets[i];
        final release = _latestKexts[entry.id];
        if (release == null) continue;
        setState(() => _installingEntry = entry.id);
        setState(() {
          _taskLabel = L10n.sp('更新 {name} ({index}/{total})', {
            'name': entry.id,
            'index': '${i + 1}',
            'total': '${targets.length}',
          });
          _progress = i / targets.length;
        });
        try {
          await _service.installKext(
            entry: entry,
            release: release,
            mirror: _mirror,
            onProgress: _onProgress,
          );
          success++;
        } catch (_) {
          failed.add(entry.id);
        }
      }
      if (mounted) setState(() => _installingEntry = null);
      await _loadLocalVersions();
      if (!mounted) return;
      showToast(
        failed.isEmpty
            ? L10n.sp('已更新 {count} 组 Kext', {'count': '$success'})
            : L10n.sp('更新完成：成功 {success}，失败 {failed}（{names}）', {
                'success': '$success',
                'failed': '${failed.length}',
                'names': failed.take(3).join('、'),
              }),
      );
    });
  }

  Future<void> _runBusy(
    String label,
    Future<void> Function() task,
  ) async {
    if (_busy || !mounted) return;
    setState(() {
      _busy = true;
      _error = null;
      _taskLabel = label;
      _progress = null;
    });
    try {
      await task();
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _taskLabel = null;
          _progress = null;
        });
      }
    }
  }

  void _onProgress(UpdateTaskProgress progress) {
    if (!mounted) return;
    setState(() {
      _taskLabel = progress.label;
      _progress = progress.fraction;
    });
  }

  List<KextUpdateEntry> get _filteredEntries {
    return KextUpdateCatalog.entries.where((entry) {
      if (_selectedGroup != '全部' && entry.group != _selectedGroup) {
        return false;
      }
      if (_query.isEmpty) return true;
      final text = '${entry.id} ${entry.repoLabel} ${entry.bundles.join(' ')}'
          .toLowerCase();
      return text.contains(_query.toLowerCase());
    }).toList();
  }

  List<KextUpdateEntry> get _updatableEntries {
    return KextUpdateCatalog.entries.where((entry) {
      final latest = _latestKexts[entry.id];
      if (latest == null) return false;
      final current = _installedVersions[entry.id]?.isNotEmpty == true
          ? _installedVersions[entry.id]!
          : _bundledVersions[entry.id] ?? '';
      // 滚动构建（nightly 包）没有可比版本号，装过同一标记后就不再提示更新。
      if (entry.isRolling) return current != latest.version;
      if (current.isEmpty || current == '混合') return true;
      return _compareVersions(latest.version, current) > 0;
    }).toList();
  }

  String? get _installedOcVersion => _store.installedOpenCoreVersion;
  String get _latestOcVersion =>
      _ocReleases.isEmpty ? '' : _ocReleases.first.version;

  @override
  Widget build(BuildContext context) {
    return AppPageShell(
      title: L10n.s('资源更新'),
      icon: Icons.cloud_download_outlined,
      toolbar: _buildToolbar(context),
      body: Column(
        children: [
          if (_busy || _progress != null) _buildProgress(context),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.pageGutter,
                0,
                AppSpacing.pageGutter,
                AppSpacing.sm,
              ),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1080),
                  child: AppInfoBanner(
                    title: L10n.s('更新失败'),
                    message: _error!,
                    tone: AppTone.danger,
                    icon: Icons.error_outline_rounded,
                    action: TextButton(
                      onPressed: _busy
                          ? null
                          : () {
                              setState(() => _error = null);
                              _refreshOpenCore();
                            },
                      child: Text(L10n.s('重试')),
                    ),
                  ),
                ),
              ),
            ),
          Expanded(
            child: Scrollbar(
              controller: _scrollController,
              child: SingleChildScrollView(
                controller: _scrollController,
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.pageGutter,
                  AppSpacing.xs,
                  AppSpacing.pageGutter,
                  AppSpacing.xxl,
                ),
                child: Center(
                  child: ConstrainedBox(
                    constraints:
                        const BoxConstraints(maxWidth: AppLayout.pageMaxWidth),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _buildOpenCorePanel(context),
                        const SizedBox(height: AppSpacing.lg),
                        _buildKextPanel(context),
                      ],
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

  Widget _buildToolbar(BuildContext context) {
    final theme = Theme.of(context);
    final updatable = _updatableEntries.length;

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.pageGutter,
        AppSpacing.sm,
        AppSpacing.pageGutter,
        AppSpacing.sm,
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1080),
          child: Row(
            children: [
              SizedBox(
                width: 210,
                height: 34,
                child: DropdownButtonFormField<UpdateMirror>(
                  initialValue: _mirror,
                  isExpanded: true,
                  decoration: InputDecoration(
                    isDense: true,
                    labelText: L10n.s('下载镜像'),
                    contentPadding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  ),
                  style: theme.textTheme.bodySmall,
                  items: [
                    for (final mirror in UpdateMirror.values)
                      DropdownMenuItem<UpdateMirror>(
                        value: mirror,
                        child: Text(mirror.label),
                      ),
                  ],
                  onChanged: _busy ? null : _setMirror,
                ),
              ),
              const SizedBox(width: 4),
              InfoDot(
                message: L10n.s(
                  '自动模式优先走 gh-proxy，失败后回退 GitHub 直连与 kkgithub；'
                  '下载资源会走 gh-proxy / ghfast 加速。',
                ),
                size: 14,
              ),
              const SizedBox(width: AppSpacing.md),
              if (_status != null)
                Text(
                  _status!,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              const Spacer(),
              OutlinedButton.icon(
                onPressed: _busy || _checking
                    ? null
                    : () async {
                        await _refreshOpenCore();
                        await _checkKexts(force: true);
                      },
                icon: _checking
                    ? const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.refresh_rounded, size: 16),
                label: Text(_checking ? L10n.s('检查中') : L10n.s('检查更新')),
              ),
              const SizedBox(width: AppSpacing.sm),
              FilledButton.icon(
                onPressed: _busy || updatable == 0 ? null : _updateAll,
                icon: const Icon(Icons.system_update_alt_rounded, size: 16),
                label: Text(
                  updatable == 0
                      ? L10n.s('全部更新')
                      : L10n.sp('全部更新 ({count})', {'count': '$updatable'}),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildProgress(BuildContext context) {
    final theme = Theme.of(context);
    final percent = _progress == null
        ? ''
        : '${(_progress! * 100).clamp(0, 100).toStringAsFixed(0)}%';

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.pageGutter,
        0,
        AppSpacing.pageGutter,
        AppSpacing.sm,
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1080),
          child: Container(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.md,
              vertical: AppSpacing.sm,
            ),
            decoration: BoxDecoration(
              color: AppPalette.of(context).surfaceMuted,
              borderRadius: BorderRadius.circular(AppRadius.sm),
              border: Border.all(color: AppPalette.of(context).hairline),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        _taskLabel ?? L10n.s('正在处理…'),
                        style: theme.textTheme.bodySmall,
                      ),
                    ),
                    Text(
                      percent,
                      style: monoStyle(context),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                LinearProgressIndicator(
                  value: _progress,
                  minHeight: 2,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildOpenCorePanel(BuildContext context) {
    final installed = _installedOcVersion;
    final latest = _latestOcVersion;
    UpdateRelease? selected;
    for (final release in _ocReleases) {
      if (release.version == _selectedOcVersion) {
        selected = release;
        break;
      }
    }
    selected ??= _ocReleases.isEmpty ? null : _ocReleases.first;
    final release = selected;
    final isBundledLatest = installed == null &&
        release != null &&
        release.version == _bundledOcVersion;

    final versionPills = <Widget>[
      _versionPill(L10n.s('内建'), _bundledOcVersion),
      const SizedBox(width: 4),
      _versionPill(
        L10n.s('已安装'),
        installed ?? L10n.s('内置'),
        tone: installed == null ? AppTone.neutral : AppTone.accent,
      ),
      if (latest.isNotEmpty) ...[
        const SizedBox(width: 4),
        _versionPill(L10n.s('最新'), latest, tone: AppTone.success),
      ],
      const SizedBox(width: 4),
      InfoDot(
        message: L10n.s(
          '安装后替换 BOOTx64.efi、OpenCore.efi、Drivers、Tools 与官方 Sample.plist 模板；'
          '不会改动已生成的 config.plist 与 Resources 主题。',
        ),
        size: 13,
      ),
    ];

    if (_ocReleases.isEmpty) {
      return _UpdatePanel(
        index: '01',
        title: 'OpenCore',
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.md,
              vertical: AppSpacing.sm + 2,
            ),
            child: Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.xs,
              children: [
                Text(
                  L10n.s('发布版本'),
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                ),
                ...versionPills,
                Text(
                  _checking ? L10n.s('正在获取…') : L10n.s('尚未获取发布列表'),
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                ),
                TextButton(
                  onPressed: _checking ? null : _refreshOpenCore,
                  child: Text(L10n.s('获取')),
                ),
              ],
            ),
          ),
        ],
      );
    }

    return _UpdatePanel(
      index: '01',
      title: 'OpenCore',
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: AppSpacing.sm,
          ),
          child: Row(
            children: [
              Text(
                L10n.s('发布版本'),
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
              ),
              const SizedBox(width: AppSpacing.sm),
              ...versionPills,
              const Spacer(),
              SizedBox(
                width: 160,
                height: 32,
                child: DropdownButtonFormField<String>(
                  initialValue: release?.version,
                  hint: Text(L10n.s('选择版本')),
                  isDense: true,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    isDense: true,
                    contentPadding:
                        EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  ),
                  items: [
                    for (final item in _ocReleases)
                      DropdownMenuItem<String>(
                        value: item.version,
                        child: Text('v${item.version}'),
                      ),
                  ],
                  onChanged: _busy
                      ? null
                      : (value) => setState(() => _selectedOcVersion = value),
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              FilledButton(
                onPressed: _busy ||
                        release == null ||
                        release.version == installed ||
                        isBundledLatest
                    ? null
                    : () => _installOpenCore(release),
                child: Text(
                  release == null
                      ? L10n.s('未获取')
                      : release.version == installed
                          ? L10n.s('已安装')
                          : isBundledLatest
                              ? L10n.s('内置已最新')
                              : L10n.s('安装'),
                ),
              ),
              if (installed != null) ...[
                const SizedBox(width: AppSpacing.sm),
                TextButton(
                  onPressed: _busy ? null : _restoreOpenCore,
                  child: Text(L10n.s('恢复内置')),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildKextPanel(BuildContext context) {
    final theme = Theme.of(context);
    final entries = _filteredEntries;
    final groups = <String>[
      '全部',
      ...KextUpdateCatalog.groups,
    ];
    final checkedCount = _latestKexts.length;

    return _UpdatePanel(
      index: '02',
      title: 'Kext',
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            checkedCount == 0
                ? L10n.s('尚未检查')
                : L10n.sp('已检查 {count} 项', {'count': '$checkedCount'}),
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(width: 4),
          InfoDot(
            message: L10n.s(
              '只替换 EFI/OC/Kexts 中实际启用的 Kext；列表中的版本来自各项目最新发布。',
            ),
            size: 13,
          ),
        ],
      ),
      header: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.md,
          AppSpacing.sm,
          AppSpacing.md,
          AppSpacing.sm,
        ),
        child: Row(
          children: [
            Expanded(
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (final group in groups)
                      Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: _FilterPill(
                          label: L10n.s(group),
                          selected: _selectedGroup == group,
                          onTap: () => setState(() => _selectedGroup = group),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            SizedBox(
              width: 200,
              height: 30,
              child: TextField(
                controller: _searchController,
                style: theme.textTheme.bodySmall,
                decoration: InputDecoration(
                  isDense: true,
                  hintText: L10n.s('搜索 Kext…'),
                  prefixIcon: const Icon(Icons.search_rounded, size: 15),
                  prefixIconConstraints:
                      const BoxConstraints(minWidth: 30, minHeight: 30),
                  contentPadding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                ),
                onChanged: (value) => setState(() => _query = value.trim()),
              ),
            ),
          ],
        ),
      ),
      children: [
        if (_loadingLocal && entries.isEmpty)
          const Padding(
            padding: EdgeInsets.all(AppSpacing.xl),
            child: Center(
              child: SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ),
          )
        else
          for (final group in KextUpdateCatalog.groups) ...[
            ..._buildGroupRows(group, entries),
          ],
      ],
    );
  }

  List<Widget> _buildGroupRows(
    String group,
    List<KextUpdateEntry> entries,
  ) {
    final groupEntries =
        entries.where((entry) => entry.group == group).toList();
    if (groupEntries.isEmpty) return const [];

    return [
      Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.md,
          AppSpacing.sm,
          AppSpacing.md,
          AppSpacing.xs,
        ),
        child: Row(
          children: [
            Text(
              L10n.s(group),
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: AppPalette.of(context).accentStrong,
                    fontWeight: FontWeight.w600,
                  ),
            ),
            const SizedBox(width: 6),
            Text(
              '${groupEntries.length}',
              style: monoStyle(context).copyWith(
                color: Theme.of(context)
                    .colorScheme
                    .onSurfaceVariant
                    .withValues(alpha: 0.7),
              ),
            ),
          ],
        ),
      ),
      for (final entry in groupEntries) _buildKextRow(entry),
    ];
  }

  Widget _buildKextRow(KextUpdateEntry entry) {
    final latest = _latestKexts[entry.id];
    final installed = _installedVersions[entry.id] ?? '';
    final bundled = _bundledVersions[entry.id] ?? '';
    final current = installed.isNotEmpty ? installed : bundled;
    final hasUpdate = latest != null &&
        (entry.isRolling
            ? current != latest.version
            : current.isEmpty || _compareVersions(latest.version, current) > 0);
    final isInstalling = _installingEntry == entry.id;

    return _UpdateRow(
      label: entry.id,
      subtitle: entry.repoLabel,
      info: entry.bundles.map((bundle) => '$bundle.kext').join('\n'),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final compact = constraints.maxWidth < 640;
          final badges = Wrap(
            spacing: 4,
            runSpacing: 4,
            alignment: WrapAlignment.end,
            children: [
              if (bundled.isNotEmpty) _versionPill(L10n.s('内置'), bundled),
              if (installed.isNotEmpty)
                _versionPill(
                  L10n.s('已装'),
                  installed == '混合' ? L10n.s('混合') : installed,
                  tone: AppTone.accent,
                ),
              if (latest != null)
                _versionPill(
                  L10n.s('发布'),
                  latest.version,
                  tone: hasUpdate ? AppTone.success : AppTone.neutral,
                )
              else if (!_checking)
                Text(
                  _latestKexts.containsKey(entry.id)
                      ? L10n.s('无发布')
                      : L10n.s('未检查'),
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: Theme.of(context)
                            .colorScheme
                            .onSurfaceVariant
                            .withValues(alpha: 0.65),
                      ),
                ),
            ],
          );

          final action = _buildKextAction(
            entry: entry,
            latest: latest,
            current: current,
            installed: installed,
            isInstalling: isInstalling,
          );

          if (compact) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                badges,
                const SizedBox(height: 4),
                action,
              ],
            );
          }

          return Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              badges,
              const SizedBox(width: AppSpacing.sm),
              action,
            ],
          );
        },
      ),
    );
  }

  Widget _buildKextAction({
    required KextUpdateEntry entry,
    required UpdateRelease? latest,
    required String current,
    required String installed,
    required bool isInstalling,
  }) {
    if (isInstalling) {
      return const SizedBox(
        width: 20,
        height: 20,
        child: CircularProgressIndicator(strokeWidth: 2),
      );
    }

    if (latest == null) {
      return IconButton(
        tooltip: L10n.s('检查此项'),
        onPressed: _checking ? null : () => _checkSingle(entry),
        icon: const Icon(Icons.refresh_rounded, size: 16),
      );
    }
    final release = latest;
    final comparison = current.isEmpty || current == '混合'
        ? 1
        : _compareVersions(release.version, current);
    final isInstalled = installed.isNotEmpty;
    final restoreButton = isInstalled
        ? IconButton(
            tooltip: L10n.s('恢复内置版本'),
            onPressed: _busy ? null : () => _restoreKext(entry),
            icon: const Icon(Icons.restore_rounded, size: 16),
          )
        : null;

    if (entry.isRolling) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          FilledButton(
            onPressed: _busy ? null : () => _installKext(entry, release),
            style: FilledButton.styleFrom(
              minimumSize: const Size(0, 30),
              padding: const EdgeInsets.symmetric(horizontal: 12),
            ),
            child: Text(isInstalled ? L10n.s('重装') : L10n.s('安装')),
          ),
          if (restoreButton != null) restoreButton,
        ],
      );
    }

    if (comparison < 0) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          OutlinedButton(
            onPressed: null,
            style: OutlinedButton.styleFrom(
              minimumSize: const Size(0, 30),
              padding: const EdgeInsets.symmetric(horizontal: 12),
            ),
            child: Text(L10n.s('已是最新')),
          ),
          if (restoreButton != null) restoreButton,
        ],
      );
    }

    if (comparison == 0 && !isInstalled) {
      return OutlinedButton(
        onPressed: null,
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(0, 30),
          padding: const EdgeInsets.symmetric(horizontal: 12),
        ),
        child: Text(L10n.s('内置已最新')),
      );
    }

    final isReinstall = comparison == 0 && isInstalled;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (isReinstall)
          OutlinedButton(
            onPressed: _busy ? null : () => _installKext(entry, release),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size(0, 30),
              padding: const EdgeInsets.symmetric(horizontal: 12),
            ),
            child: Text(L10n.s('重装')),
          )
        else
          FilledButton(
            onPressed: _busy ? null : () => _installKext(entry, release),
            style: FilledButton.styleFrom(
              minimumSize: const Size(0, 30),
              padding: const EdgeInsets.symmetric(horizontal: 12),
            ),
            child: Text(isInstalled ? L10n.s('更新') : L10n.s('安装')),
          ),
        if (restoreButton != null) restoreButton,
      ],
    );
  }

  Future<void> _checkSingle(KextUpdateEntry entry) async {
    if (_checking) return;
    setState(() => _checking = true);
    try {
      final release = await _service.fetchLatestKextRelease(entry, _mirror);
      if (!mounted) return;
      setState(() => _latestKexts[entry.id] = release);
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  static int _compareVersions(String a, String b) {
    List<int> parts(String value) {
      return RegExp(r'\d+')
          .allMatches(value)
          .map((match) => int.tryParse(match.group(0)!) ?? 0)
          .toList();
    }

    final left = parts(a);
    final right = parts(b);
    final length = left.length > right.length ? left.length : right.length;
    for (var i = 0; i < length; i++) {
      final l = i < left.length ? left[i] : 0;
      final r = i < right.length ? right[i] : 0;
      if (l != r) return l.compareTo(r);
    }
    return 0;
  }
}

class _UpdatePanel extends StatelessWidget {
  const _UpdatePanel({
    required this.index,
    required this.title,
    required this.children,
    this.trailing,
    this.header,
  });

  final String index;
  final String title;
  final List<Widget> children;
  final Widget? trailing;
  final Widget? header;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);
    final rows = <Widget>[];
    for (var i = 0; i < children.length; i++) {
      if (i > 0 || header != null) {
        rows.add(
          Divider(
            height: 1,
            thickness: 1,
            color: palette.hairline.withValues(alpha: 0.6),
          ),
        );
      }
      rows.add(children[i]);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ConfigSectionIntro(
          index: index,
          title: title,
          trailing: trailing,
        ),
        Container(
          decoration: BoxDecoration(
            color: theme.colorScheme.surface,
            borderRadius: BorderRadius.circular(AppRadius.md),
            border: Border.all(color: palette.hairline),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (header != null) header!,
              ...rows,
            ],
          ),
        ),
      ],
    );
  }
}

class _UpdateRow extends StatelessWidget {
  const _UpdateRow({
    required this.label,
    required this.child,
    this.subtitle,
    this.info,
  });

  final String label;
  final String? subtitle;
  final String? info;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.sm + 2,
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final compact = constraints.maxWidth < 560;
          final labelWidget = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    label,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (info != null) ...[
                    const SizedBox(width: 2),
                    InfoDot(message: info!, size: 12),
                  ],
                ],
              ),
              if (subtitle != null && subtitle!.isNotEmpty)
                Text(
                  subtitle!,
                  style: monoStyle(context).copyWith(
                    color: theme.colorScheme.onSurfaceVariant.withValues(
                      alpha: 0.7,
                    ),
                  ),
                ),
            ],
          );

          if (compact) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                labelWidget,
                const SizedBox(height: AppSpacing.sm),
                child,
              ],
            );
          }
          return Row(
            children: [
              SizedBox(width: 190, child: labelWidget),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Align(
                  alignment: Alignment.centerRight,
                  child: child,
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _FilterPill extends StatelessWidget {
  const _FilterPill({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);
    return InkWell(
      borderRadius: BorderRadius.circular(AppRadius.sm),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
        decoration: BoxDecoration(
          color: selected ? palette.soft(palette.accent) : Colors.transparent,
          borderRadius: BorderRadius.circular(AppRadius.sm),
          border: Border.all(
            color: selected
                ? palette.accent.withValues(alpha: 0.3)
                : palette.hairline,
          ),
        ),
        child: Text(
          label,
          style: theme.textTheme.labelSmall?.copyWith(
            color: selected
                ? palette.accentStrong
                : theme.colorScheme.onSurfaceVariant,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
          ),
        ),
      ),
    );
  }
}

Widget _versionPill(String label, String version,
    {AppTone tone = AppTone.neutral}) {
  return AppPill(
    '$label $version',
    tone: tone,
  );
}
