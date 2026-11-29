import 'dart:io';

import 'package:flutter/material.dart';
import 'package:oktoast/oktoast.dart';
import 'package:rapidefi/pages/shared/widgets/app_ui.dart';
import 'package:rapidefi/utils/app_design.dart';
import 'package:rapidefi/utils/config/presets/sections/config_nvram.dart';
import 'package:rapidefi/utils/update/github_releases.dart';
import 'package:rapidefi/utils/update/nvidia_driver_service.dart';
import 'package:rapidefi/utils/update/oclp_download_service.dart';

class NvidiaGPU extends StatelessWidget {
  const NvidiaGPU({
    super.key,
    this.selected = false,
    this.onChanged,
    this.onApplyDriverConfig,
  });

  final bool selected;
  final ValueChanged<bool>? onChanged;
  final ValueChanged<bool>? onApplyDriverConfig;

  static const String _tip = '''
  Nvidia 支持的显卡系列：
  · Tesla（8000 - 300 系列）：原生最高 High Sierra 10.13.x，更高需 OCLP，不支持 Metal。
  · Kepler（600 - 800 系列）：原生最高 Big Sur 11.x，更高需 OCLP，支持 Metal。
  · Fermi / Maxwell / Pascal：Webdriver 最高 High Sierra 10.13.x，更新系统需兼容参数 + OCLP。

  不支持的系列：GTX 16 系列、RTX 20/30/40/50 系列（Turing 及更新请使用下方 NullMoth 驱动）。
  OCLP 补丁仅用于旧架构，Apple Silicon 与 NVIDIA 新卡不在支持范围。
  ''';

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);
    final option = ConfigNvram.ngfxcompat_ngfxgl_nvda_drv_vrl;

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
                'NVIDIA 旧架构（Fermi / Maxwell / Pascal）',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(width: 3),
              const InfoDot(message: _tip, size: 13),
            ],
          ),
          const SizedBox(height: 6),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: theme.colorScheme.surfaceContainerLowest,
              borderRadius: BorderRadius.circular(AppRadius.sm),
              border: Border.all(color: palette.hairline),
            ),
            child: Row(
              children: [
                Switch(
                  value: selected,
                  onChanged: (value) => onChanged?.call(value),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '启用旧架构兼容参数',
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Text(
                        option.arg,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: monoStyle(context, fontSize: 10.5).copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                InfoDot(message: option.comment, size: 13),
              ],
            ),
          ),
          const SizedBox(height: 10),
          _NullMothNvidiaCard(onApply: onApplyDriverConfig),
        ],
      ),
    );
  }
}

/// NullMoth NVIDIA（Turing/RTX）驱动：下载 1401、写入 OpenCore 必需项。
class _NullMothNvidiaCard extends StatefulWidget {
  const _NullMothNvidiaCard({this.onApply});

  final ValueChanged<bool>? onApply;

  @override
  State<_NullMothNvidiaCard> createState() => _NullMothNvidiaCardState();
}

class _NullMothNvidiaCardState extends State<_NullMothNvidiaCard> {
  static const String _info = '''
  支持 GTX 16 / RTX 20/30/40/50、TITAN RTX、Quadro RTX 等 Turing 及更新显卡；
  macOS 15.5 Sequoia 或 26 Tahoe（x86_64）。

  安装方式：驱动安装到 /Library/Extensions，加载到 Auxiliary Kernel Collection，
  不要注入 EFI/OC/Kexts。写入配置会设置：
  · boot-args：nvfb=1 nvaccel=1 nvfbheads=4 -nvkmsnosmooth amfi_get_out_of_my_way=0x1 amfi=0x80 ipc_control_port_options=0
  · csr-active-config = 430A0000
  · SecureBootModel = Disabled
  · Kernel → Block：com.apple.iokit.IONDRVSupport（Exclude）
  · Lilu + AMFIPass
  · 移除 nv_disable=1、-wegnoegpu、agdpmod=pikera
  · 若已启用 WhateverGreen，追加 gfxrst=4
  ''';

  GithubReleaseInfo? _release;
  bool _loading = true;
  String? _error;
  File? _file;
  bool _downloading = false;
  double? _progress;
  OclpAcceleration _acceleration = OclpAcceleration.options[1];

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
      File? file;
      if (release != null) {
        file = await NvidiaDriverService.downloaded(release);
      }
      if (!mounted) return;
      setState(() {
        _release = release;
        _file = file;
      });
    } catch (error) {
      if (mounted) setState(() => _error = '$error');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  GithubReleaseAsset? get _asset {
    final release = _release;
    return release == null ? null : NvidiaDriverService.pick1401Asset(release);
  }

  Future<void> _download() async {
    final release = _release;
    final asset = _asset;
    if (release == null || asset == null || _downloading) return;
    setState(() {
      _downloading = true;
      _progress = null;
    });
    try {
      final file = await NvidiaDriverService.download(
        release: release,
        asset: asset,
        acceleration: _acceleration,
        onProgress: (fraction) {
          if (mounted) setState(() => _progress = fraction);
        },
      );
      if (!mounted) return;
      setState(() => _file = file);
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
    final file = _file;
    if (file == null) return;
    final ok = await NvidiaDriverService.launch(file);
    if (!ok && mounted) {
      showToast(Platform.isMacOS ? '启动失败' : '1401 安装器仅能在 macOS 运行');
    }
  }

  Future<void> _apply() async {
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
                const Text(
                  '将直接修改当前 OpenCore 配置，不依赖 1401 安装器：',
                  style: TextStyle(fontSize: 12),
                ),
                const SizedBox(height: 8),
                const Text(
                  '· boot-args + SIP 430A0000 + SecureBootModel Disabled\n'
                  '· Lilu / AMFIPass，Lilu 置顶\n'
                  '· Kernel Block：com.apple.iokit.IONDRVSupport（Exclude）\n'
                  '· 移除 nv_disable=1 / -wegnoegpu / agdpmod=pikera\n'
                  '· WhateverGreen 存在时追加 gfxrst=4',
                  style: TextStyle(fontSize: 11.5, height: 1.6),
                ),
                const SizedBox(height: 10),
                CheckboxListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  value: installerBar,
                  onChanged: (value) =>
                      setDialogState(() => installerBar = value ?? false),
                  title: const Text(
                    '安装阶段：使用小 BAR',
                    style: TextStyle(fontSize: 12.5),
                  ),
                  subtitle: const Text(
                    'ResizeAppleGpuBars=0、ResizeGpuBars=-1；系统装好后应改回原值',
                    style: TextStyle(fontSize: 10.5),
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

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);
    final release = _release;
    final asset = _asset;
    final downloaded = _file != null;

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
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(width: 4),
                        const InfoDot(message: _info, size: 13),
                        if (release != null) ...[
                          const SizedBox(width: 6),
                          AppPill(release.tag, tone: AppTone.success),
                        ],
                      ],
                    ),
                    Text(
                      'NullMoth · GTX 16 / RTX 20-50 · macOS 15.5+ / 26',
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
          const SizedBox(height: 6),
          if (_loading)
            const Center(
              child: SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            )
          else if (_error != null || release == null || asset == null)
            Row(
              children: [
                Expanded(
                  child: Text(
                    _error == null ? '未找到 1401 安装器' : '获取失败',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: palette.warning,
                    ),
                  ),
                ),
                TextButton(onPressed: _load, child: const Text('重试')),
              ],
            )
          else ...[
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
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
                            downloaded
                                ? Icons.play_arrow_rounded
                                : Icons.download_rounded,
                            size: 17,
                          ),
                    label: Text(
                      _downloading
                          ? (_progress == null
                              ? '下载中…'
                              : '${(_progress! * 100).round()}%')
                          : downloaded
                              ? (Platform.isMacOS ? '启动 1401' : '已下载')
                              : '下载 1401（安装驱动）',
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
                    height: 36,
                    padding: const EdgeInsets.symmetric(horizontal: 7),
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
          ],
        ],
      ),
    );
  }
}
