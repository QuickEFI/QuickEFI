import 'dart:io';

import 'package:flutter/material.dart';
import 'package:oktoast/oktoast.dart';
import 'package:quickefi/pages/shared/widgets/app_ui.dart';
import 'package:quickefi/pages/shared/widgets/setting_controls.dart';
import 'package:quickefi/utils/app_design.dart';
import 'package:quickefi/utils/update/github_releases.dart';
import 'package:quickefi/utils/update/nvidia_driver_catalog.dart';
import 'package:quickefi/utils/update/nvidia_driver_service.dart';

enum _NvidiaMode {
  none('不驱动', '不注入任何 NVIDIA 驱动参数；独显会被忽略或交给 WhateverGreen 处理。'),
  kepler('开普勒免驱', 'Kepler（GT 6xx / 7xx）在 macOS 11 及以下原生免驱，更高版本需 OCLP 补丁；不写入额外参数。'),
  webDriver('Web Driver', 'Fermi / Maxwell / Pascal 使用 NVIDIA Web Driver，最高 macOS 10.13；写入旧架构兼容参数。'),
  nullMoth('NullMoth', 'GTX 16 / RTX 20-50（Turing 及更新）使用 NullMoth 驱动，需要按下方按钮写入 OpenCore 配置并下载对应驱动。');

  const _NvidiaMode(this.label, this.description);

  final String label;
  final String description;
}

class NvidiaGPU extends StatefulWidget {
  const NvidiaGPU({
    super.key,
    this.selected = false,
    this.onChanged,
    this.onApplyDriverConfig,
    this.darwinMajorVersion = 0,
  });

  final bool selected;
  final ValueChanged<bool>? onChanged;
  final ValueChanged<bool>? onApplyDriverConfig;

  /// 当前目标的 Darwin 主版本，用来挑选主驱动包还是旧系统套件。
  final int darwinMajorVersion;

  @override
  State<NvidiaGPU> createState() => _NvidiaGPUState();
}

class _NvidiaGPUState extends State<NvidiaGPU> {
  late _NvidiaMode _mode =
      widget.selected ? _NvidiaMode.webDriver : _NvidiaMode.none;

  static const String _tip = '''
  Nvidia 支持的显卡系列：
  · Tesla（8000 - 300 系列）：原生最高 High Sierra 10.13.x，更高需 OCLP，不支持 Metal。
  · Kepler（600 - 800 系列）：原生最高 Big Sur 11.x，更高需 OCLP，支持 Metal。
  · Fermi / Maxwell / Pascal：Webdriver 最高 High Sierra 10.13.x，更新系统需兼容参数 + OCLP。

  不支持的系列：GTX 16 系列、RTX 20/30/40/50 系列（Turing 及更新请使用 NullMoth 驱动）。
  OCLP 补丁仅用于旧架构，Apple Silicon 与 NVIDIA 新卡不在支持范围。
  ''';

  void _select(_NvidiaMode mode) {
    setState(() => _mode = mode);
    switch (mode) {
      case _NvidiaMode.webDriver:
        widget.onChanged?.call(true);
      case _NvidiaMode.none:
      case _NvidiaMode.kepler:
      case _NvidiaMode.nullMoth:
        widget.onChanged?.call(false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(12, 6, 12, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.memory_rounded, size: 16, color: palette.warning),
              const SizedBox(width: 6),
              Text(
                'NVIDIA 驱动方式',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(width: 3),
              const InfoDot(message: _tip, size: 13),
            ],
          ),
          const SizedBox(height: 6),
          Container(
            decoration: BoxDecoration(
              color: theme.colorScheme.surface,
              borderRadius: BorderRadius.circular(AppRadius.md),
              border: Border.all(color: palette.hairline),
            ),
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                for (var i = 0; i < _NvidiaMode.values.length; i++) ...[
                  if (i > 0) Divider(height: 1, color: palette.hairline),
                  AppRadioRow(
                    title: _NvidiaMode.values[i].label,
                    description: _NvidiaMode.values[i].description,
                    selected: _mode == _NvidiaMode.values[i],
                    onTap: () => _select(_NvidiaMode.values[i]),
                    ),
                ],
              ],
            ),
          ),
          if (_mode == _NvidiaMode.nullMoth) ...[
            const SizedBox(height: 10),
            _NullMothNvidiaCard(
              onApply: widget.onApplyDriverConfig,
              darwinMajorVersion: widget.darwinMajorVersion,
            ),
          ],
        ],
      ),
    );
  }
}

/// NullMoth NVIDIA（Turing/RTX）驱动：写入 OpenCore 必需项 + 驱动镜像列表。
class _NullMothNvidiaCard extends StatefulWidget {
  const _NullMothNvidiaCard({this.onApply, this.darwinMajorVersion = 0});

  final ValueChanged<bool>? onApply;
  final int darwinMajorVersion;

  @override
  State<_NullMothNvidiaCard> createState() => _NullMothNvidiaCardState();
}

class _NullMothNvidiaCardState extends State<_NullMothNvidiaCard> {
  static const String _info = '''
  支持 GTX 16 / RTX 20/30/40/50、TITAN RTX、Quadro RTX 等 Turing 及更新显卡。
  · 主驱动包：macOS 15.5 Sequoia 及以上、macOS 26 Tahoe。
  · 旧系统套件：macOS 10.13 ~ 14，每个系统一个包，实验性。

  驱动装到 /Library/Extensions，加载进 Auxiliary Kernel Collection，不要注入 EFI/OC/Kexts，
  因此不随程序内置。下面的镜像列表按发布提供一键下载，默认走 NullMoth 官方镜像加速，
  并对照发布里的 SHA256SUMS.txt 校验。

  写入配置按 1401 的做法设置：
  · boot-args：nvfb=1 nvaccel=1 nvfbheads=4 -nvkmsnosmooth amfi_get_out_of_my_way=0x1 amfi=0x80 ipc_control_port_options=0
  · 目标为 macOS 10.13 ~ 14 时只写显示驱动：nvfb=1 nvfbheads=4 -nvkmsnosmooth，并移除 nvaccel=1
  · csr-active-config = 430A0000、SecureBootModel = Disabled
  · Kernel → Block：com.apple.iokit.IONDRVSupport（Exclude，仅系统内使用时；装系统阶段不屏蔽）
  · Lilu + AMFIPass（目标为 10.13 时只加 Lilu），Lilu 置顶
  · 移除 nv_disable=1、-wegnoegpu、agdpmod=pikera
  · 若已启用 WhateverGreen，追加 gfxrst=4
  · 笔记本：独显 PCI 路径补 acpi-wake-type=1，避免 ACPI 掉电
  ''';

  NvidiaDriverCatalog? _catalog;
  bool _loading = true;
  String? _error;
  bool _showAllImages = false;
  NvidiaDownloadSource _source = NvidiaDownloadSource.auto;

  final Map<String, File> _files = {};
  final Map<String, bool> _verified = {};
  final Map<String, double?> _progress = {};
  String? _downloading;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final releases = await GithubReleasesService.fetch(
        NvidiaDriverService.repo,
        perPage: 3,
      );
      if (!mounted) return;
      final release = releases.isEmpty ? null : releases.first;
      if (release == null) {
        setState(() => _catalog = null);
        return;
      }
      final sums = await NvidiaDriverService.fetchSums(release);
      final catalog = NvidiaDriverCatalog.fromRelease(release, sums: sums);
      final files = <String, File>{};
      if (catalog != null) {
        for (final image in catalog.images) {
          final file = await NvidiaDriverService.downloaded(image, catalog.tag);
          if (file != null) files[image.name] = file;
        }
      }
      if (!mounted) return;
      setState(() {
        _catalog = catalog;
        _files
          ..clear()
          ..addAll(files);
      });
    } catch (error) {
      if (mounted) setState(() => _error = '$error');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  bool get _isLegacyTarget =>
      widget.darwinMajorVersion > 0 &&
      widget.darwinMajorVersion < nvidiaMainMinDarwin;

  Future<void> _download(NvidiaDriverImage image) async {
    final catalog = _catalog;
    if (catalog == null || _downloading != null) return;
    setState(() {
      _downloading = image.name;
      _progress[image.name] = null;
    });
    try {
      final file = await NvidiaDriverService.download(
        image: image,
        tag: catalog.tag,
        source: _source,
        onProgress: (fraction) {
          if (mounted) setState(() => _progress[image.name] = fraction);
        },
      );
      final verified = image.sha256.isEmpty
          ? null
          : await NvidiaDriverService.verify(file, image.sha256);
      if (!mounted) return;
      if (verified == false) {
        // 不留下校验不过的文件，避免下次直接点「安装」。
        try {
          await file.delete();
        } catch (_) {}
        if (mounted) showToast('下载完成但 SHA-256 不符，已删除该文件，请重试');
        return;
      }
      setState(() {
        _files[image.name] = file;
        if (verified != null) _verified[image.name] = verified;
      });
      if (verified == true) {
        showToast('已下载并通过 SHA-256 校验：${image.name}');
      } else {
        showToast('已下载 ${image.name}（未取得 SHA256SUMS，未校验）');
      }
    } catch (error) {
      if (mounted) showToast('下载失败：$error');
    } finally {
      if (mounted) {
        setState(() {
          _downloading = null;
          _progress.remove(image.name);
        });
      }
    }
  }

  Future<void> _open(NvidiaDriverImage image) async {
    final file = _files[image.name];
    if (file == null) return;

    try {
      if (image.isCompanion) {
        final ok = await NvidiaDriverService.launch(file);
        if (!mounted) return;
        if (!ok) {
          showToast(Platform.isMacOS ? '启动失败' : '1401 安装器仅能在 macOS 运行');
        }
        return;
      }

      if (!Platform.isMacOS) {
        await NvidiaDriverService.reveal(file);
        if (!mounted) return;
        showToast('驱动需要在 macOS 内安装，已打开所在文件夹');
        return;
      }

      if (image.sha256.isNotEmpty) {
        final ok = await NvidiaDriverService.verify(file, image.sha256);
        if (!mounted) return;
        if (!ok) {
          showToast('SHA-256 与发布不一致，已停止安装');
          return;
        }
      }
      final ok = await NvidiaDriverService.installOnMac(file);
      if (!mounted) return;
      showToast(ok ? '已在终端中打开安装脚本' : '安装脚本启动失败');
    } catch (error) {
      if (mounted) showToast('操作失败：$error');
    }
  }

  Future<void> _reveal(NvidiaDriverImage image) async {
    final file = _files[image.name];
    if (file == null) return;
    await NvidiaDriverService.reveal(file);
  }

  Future<void> _apply() async {
    final legacy = _isLegacyTarget;
    var installerBar = false;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('应用 1401 的 EFI 修改'),
          content: SizedBox(
            width: 560,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '将直接修改当前 OpenCore 配置，不依赖 1401 安装器：',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(height: 8),
                Text(
                  legacy
                      ? '· 只写显示驱动参数（nvfb=1 nvfbheads=4 -nvkmsnosmooth），移除 nvaccel=1\n'
                          '· csr-active-config 430A0000 + SecureBootModel Disabled\n'
                          '· 移除 nv_disable=1 / -wegnoegpu / agdpmod=pikera\n'
                          '· WhateverGreen 存在时追加 gfxrst=4\n'
                          '· 旧系统套件不屏蔽 IONDRVSupport'
                      : '· boot-args + SIP 430A0000 + SecureBootModel Disabled\n'
                          '· Lilu / AMFIPass，Lilu 置顶\n'
                          '· Kernel Block：com.apple.iokit.IONDRVSupport（Exclude）\n'
                          '· 移除 nv_disable=1 / -wegnoegpu / agdpmod=pikera\n'
                          '· WhateverGreen 存在时追加 gfxrst=4\n'
                          '· 笔记本独显补 acpi-wake-type=1',
                  style: Theme.of(context)
                      .textTheme
                      .labelSmall
                      ?.copyWith(height: 1.6),
                ),
                const SizedBox(height: 10),
                CheckboxListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  value: installerBar,
                  onChanged: (value) =>
                      setDialogState(() => installerBar = value ?? false),
                  title: Text(
                    '安装阶段：使用小 BAR',
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                  subtitle: Text(
                    'ResizeAppleGpuBars=0、ResizeGpuBars=-1，且不屏蔽 IONDRVSupport；'
                    '系统装好后应改回原值并关掉本项',
                    style: Theme.of(context).textTheme.labelSmall,
                  ),
                  controlAffinity: ListTileControlAffinity.leading,
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('应用'),
            ),
          ],
        ),
      ),
    );
    if (confirmed != true) return;
    widget.onApply?.call(installerBar);
    showToast('已应用 1401 的 EFI 修改');
  }

  List<NvidiaDriverImage> _visibleImages(NvidiaDriverCatalog catalog) {
    final images = <NvidiaDriverImage>[];
    final main = catalog.main;
    final recommended = catalog.recommendedFor(widget.darwinMajorVersion);
    final recommendedKit =
        recommended != null && recommended.kind == NvidiaImageKind.legacy
            ? recommended
            : null;

    // 目标系统较旧时，把对应的旧系统套件放在最前。
    if (recommendedKit != null) images.add(recommendedKit);
    if (main != null) images.add(main);

    if (_showAllImages) {
      for (final kit in catalog.legacyKits) {
        if (!images.any((image) => image.name == kit.name)) images.add(kit);
      }
      final companion = catalog.companion;
      if (companion != null) images.add(companion);
    }
    return images;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);
    final catalog = _catalog;

    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: palette.hairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(
                  color: palette.soft(palette.success),
                  borderRadius: BorderRadius.circular(AppRadius.sm),
                ),
                child: Icon(
                  Icons.memory_rounded,
                  size: 17,
                  color: palette.success,
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          'Turing / RTX 驱动',
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(width: 4),
                        const InfoDot(message: _info, size: 13),
                        if (catalog != null) ...[
                          const SizedBox(width: 6),
                          AppPill(catalog.tag, tone: AppTone.success),
                        ],
                      ],
                    ),
                    Text(
                      'NullMoth · GTX 16 / RTX 20-50 · 驱动装在 /Library/Extensions',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          FilledButton.icon(
            onPressed: widget.onApply == null ? null : _apply,
            icon: const Icon(Icons.auto_fix_high_rounded, size: 17),
            label: const Text('应用 1401 EFI 逻辑'),
          ),
          if (_isLegacyTarget) ...[
            const SizedBox(height: 6),
            Text(
              '当前目标系统较旧：只会写入显示驱动参数，驱动请使用对应版本的旧系统套件；'
              '桌面确认后再手动把 nvaccel=1 加回 boot-args。',
              style: theme.textTheme.labelSmall?.copyWith(
                color: palette.warning,
                height: 1.5,
              ),
            ),
          ],
          const SizedBox(height: AppSpacing.md),
          _buildImages(theme, palette),
        ],
      ),
    );
  }

  Widget _buildImages(ThemeData theme, AppPalette palette) {
    if (_loading) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: AppSpacing.md),
        child: Center(
          child: SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        ),
      );
    }

    if (_error != null) {
      return Row(
        children: [
          Expanded(
            child: Text(
              '获取驱动镜像失败',
              style: theme.textTheme.labelSmall?.copyWith(color: palette.warning),
            ),
          ),
          TextButton(onPressed: _load, child: const Text('重试')),
        ],
      );
    }

    final catalog = _catalog;
    if (catalog == null) {
      return Row(
        children: [
          Expanded(
            child: Text(
              '未找到可下载的驱动镜像',
              style: theme.textTheme.labelSmall?.copyWith(color: palette.warning),
            ),
          ),
          TextButton(onPressed: _load, child: const Text('重试')),
        ],
      );
    }

    final images = _visibleImages(catalog);
    final recommended = catalog.recommendedFor(widget.darwinMajorVersion);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Text(
              '驱动镜像',
              style: theme.textTheme.labelSmall?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                'v${catalog.version} · 共 ${catalog.images.length} 个文件',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
            PopupMenuButton<NvidiaDownloadSource>(
              tooltip: '下载加速',
              initialValue: _source,
              onSelected: (value) => setState(() => _source = value),
              itemBuilder: (context) => [
                for (final option in NvidiaDownloadSource.values)
                  PopupMenuItem(
                    value: option,
                    child: Text(option.label),
                  ),
              ],
              child: Container(
                height: 30,
                padding: const EdgeInsets.symmetric(horizontal: 7),
                decoration: BoxDecoration(
                  border: Border.all(color: palette.hairline),
                  borderRadius: BorderRadius.circular(AppRadius.sm),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(_source.label, style: theme.textTheme.labelSmall),
                    const Icon(Icons.arrow_drop_down, size: 16),
                  ],
                ),
              ),
            ),
            IconButton(
              onPressed: _downloading == null ? _load : null,
              tooltip: '刷新列表',
              visualDensity: VisualDensity.compact,
              icon: const Icon(Icons.refresh_rounded, size: 17),
            ),
          ],
        ),
        const SizedBox(height: 2),
        for (final image in images)
          _DriverImageRow(
            image: image,
            recommended: recommended?.name == image.name,
            file: _files[image.name],
            verified: _verified[image.name],
            downloading: _downloading == image.name,
            progress: _progress[image.name],
            onDownload: () => _download(image),
            onOpen: () => _open(image),
            onReveal: () => _reveal(image),
          ),
        const SizedBox(height: 4),
        Row(
          children: [
            TextButton.icon(
              onPressed: () =>
                  setState(() => _showAllImages = !_showAllImages),
              icon: Icon(
                _showAllImages
                    ? Icons.expand_less_rounded
                    : Icons.expand_more_rounded,
                size: 17,
              ),
              label: Text(
                _showAllImages ? '收起镜像列表' : '全部镜像（10.7–14 套件与 1401 安装器）',
              ),
            ),
          ],
        ),
        Text(
          '驱动本体装在 macOS 内，不写入 EFI，所以程序不内置这些文件。'
          'Windows 上可以先下载，进入 macOS 后安装（或直接用 1401 安装器）。',
          style: theme.textTheme.labelSmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
            height: 1.5,
          ),
        ),
      ],
    );
  }
}

/// 单个驱动镜像：名称、目标系统、大小、状态与下载/安装动作。
class _DriverImageRow extends StatelessWidget {
  const _DriverImageRow({
    required this.image,
    required this.recommended,
    required this.file,
    required this.verified,
    required this.downloading,
    required this.progress,
    required this.onDownload,
    required this.onOpen,
    required this.onReveal,
  });

  final NvidiaDriverImage image;
  final bool recommended;
  final File? file;
  final bool? verified;
  final bool downloading;
  final double? progress;
  final VoidCallback onDownload;
  final VoidCallback onOpen;
  final VoidCallback onReveal;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);
    final downloaded = file != null;

    final String actionLabel;
    if (downloading) {
      actionLabel = progress == null
          ? '下载中'
          : '${(progress! * 100).round()}%';
    } else if (!downloaded) {
      actionLabel = '下载';
    } else if (image.isCompanion) {
      actionLabel = '启动';
    } else if (Platform.isMacOS) {
      actionLabel = '安装';
    } else {
      actionLabel = '打开';
    }

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Icon(
            image.isCompanion
                ? Icons.apps_rounded
                : (image.kind == NvidiaImageKind.legacy
                    ? Icons.history_rounded
                    : Icons.memory_rounded),
            size: 16,
            color: image.kind == NvidiaImageKind.driver
                ? palette.success
                : theme.colorScheme.onSurfaceVariant,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Tooltip(
              message:
                  '${image.targetLabel}\n${image.installNote}\n${image.name}',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        image.shortName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    if (recommended) ...[
                      const SizedBox(width: 4),
                      const AppPill('当前目标', tone: AppTone.accent),
                    ],
                    if (verified == true) ...[
                      const SizedBox(width: 4),
                      const AppPill('已校验', tone: AppTone.success),
                    ] else if (verified == false) ...[
                      const SizedBox(width: 4),
                      const AppPill('校验不符', tone: AppTone.danger),
                    ] else if (downloaded) ...[
                      const SizedBox(width: 4),
                      const AppPill('已下载', tone: AppTone.neutral),
                    ],
                  ],
                ),
                const SizedBox(height: 1),
                Text(
                  '${image.name} · ${image.sizeLabel}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 6),
          if (downloaded && !downloading)
            IconButton(
              onPressed: onReveal,
              tooltip: '在文件夹中显示',
              visualDensity: VisualDensity.compact,
              icon: const Icon(Icons.folder_open_rounded, size: 16),
            ),
          const SizedBox(width: 2),
          SizedBox(
            width: 84,
            child: FilledButton.tonal(
              onPressed: downloading
                  ? null
                  : (downloaded ? onOpen : onDownload),
              style: FilledButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                minimumSize: const Size(0, 32),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: Text(
                actionLabel,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelSmall,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
