import 'dart:io';

import 'package:flutter/material.dart';
import 'package:oktoast/oktoast.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:quickefi/pages/shared/widgets/app_ui.dart';
import 'package:quickefi/utils/app_design.dart';
import 'package:quickefi/utils/device_util.dart';
import 'package:quickefi/utils/file_util.dart';
import 'package:quickefi/utils/log/log.dart';
import 'package:quickefi/utils/storage/partition_service.dart';

/// UEFI 启动项（Windows `bcdedit /enum firmware`）。
class UefiBootEntry {
  const UefiBootEntry({required this.id, required this.description});

  final String id;
  final String description;

  bool get isOpenCore =>
      description.toLowerCase().contains('opencore') ||
      description.toLowerCase().contains('oc');
}

class UefiBootService {
  const UefiBootService._();

  static bool get isSupported => Device.isWindows;

  static Future<List<UefiBootEntry>> list() async {
    if (!isSupported) return const [];
    try {
      final result = await Process.run('bcdedit', ['/enum', 'firmware']);
      if (result.exitCode != 0) {
        Log('bcdedit 枚举失败: ${result.stderr}');
        return const [];
      }
      final entries = <UefiBootEntry>[];
      String? id;
      String? description;
      void flush() {
        final currentId = id;
        if (currentId == null) return;
        final lower = currentId.toLowerCase();
        if (!lower.contains('fwbootmgr') && !lower.contains('bootmgr')) {
          final text = (description ?? '').trim();
          entries.add(
            UefiBootEntry(
              id: currentId,
              description: text.isEmpty ? currentId : text,
            ),
          );
        }
        id = null;
        description = null;
      }

      for (final line in result.stdout.toString().split(RegExp(r'\r?\n'))) {
        final trimmed = line.trim();
        if (trimmed.startsWith('identifier')) {
          flush();
          final parts = trimmed.split(RegExp(r'\s+'));
          if (parts.length >= 2) id = parts.sublist(1).join(' ');
        } else if (trimmed.startsWith('description')) {
          final index = trimmed.indexOf('description');
          description = trimmed.substring(index + 'description'.length).trim();
        }
      }
      flush();
      return entries;
    } catch (error) {
      Log('枚举 UEFI 启动项失败: $error');
      return const [];
    }
  }

  static Future<bool> setFirst(String id) async {
    if (!isSupported) return false;
    final result = await Process.run(
      'bcdedit',
      ['/set', '{fwbootmgr}', 'displayorder', id, '/addfirst'],
    );
    return result.exitCode == 0;
  }
}

/// 引导管理：检视 ESP 内的 EFI 目录，备份/删除 EFI/OC，管理 UEFI 启动项。
class BootPage extends StatefulWidget {
  const BootPage({super.key});

  @override
  State<BootPage> createState() => _BootPageState();
}

class _BootPageState extends State<BootPage> {
  List<DiskPartition> _partitions = const [];
  DiskPartition? _partition;
  String? _mountPath;
  bool _loading = false;
  bool _busy = false;
  List<String> _efiFolders = const [];
  List<UefiBootEntry> _uefiEntries = const [];

  @override
  void initState() {
    super.initState();
    _loadPartitions();
    _loadUefi();
  }

  Future<void> _loadPartitions() async {
    if (_loading) return;
    setState(() => _loading = true);
    try {
      final partitions = await PartitionService.list();
      if (!mounted) return;
      setState(() {
        _partitions = partitions;
        _partition =
            partitions.where((item) => item.id == _partition?.id).firstOrNull;
        _partition ??= partitions.firstOrNull;
        _mountPath =
            _partition?.mounted == true ? _partition?.mountPath : _mountPath;
      });
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _loadUefi() async {
    final entries = await UefiBootService.list();
    if (mounted) setState(() => _uefiEntries = entries);
  }

  Future<void> _mount() async {
    final partition = _partition;
    if (partition == null) return;
    final path = await PartitionService.mount(partition);
    if (!mounted) return;
    if (path.isEmpty) {
      showToast('挂载失败，请以管理员身份运行');
      return;
    }
    setState(() {
      _mountPath = path;
      _efiFolders = _listEfiFolders(path);
    });
  }

  List<String> _listEfiFolders(String mountPath) {
    final efi = Directory(p.join(mountPath, 'EFI'));
    if (!efi.existsSync()) return const [];
    return efi
        .listSync()
        .whereType<Directory>()
        .map((dir) => p.basename(dir.path))
        .toList()
      ..sort();
  }

  Future<void> _backupOc() async {
    final mount = _mountPath;
    if (mount == null || _busy) return;
    setState(() => _busy = true);
    try {
      final source = Directory(p.join(mount, 'EFI', 'OC'));
      if (!source.existsSync()) {
        showToast('ESP 内没有 EFI/OC');
        return;
      }
      final support = await getApplicationSupportDirectory();
      final stamp = DateTime.now()
          .toIso8601String()
          .replaceAll(':', '')
          .replaceAll('.', '-');
      final target = Directory(
        p.join(support.path, 'efi_backups', stamp, 'OC'),
      );
      await FileUtils.copyDirectory(source, target);
      if (mounted) {
        showToast('已备份到 ${target.path}');
        FileUtils.revealInFileExplorer(target.path);
      }
    } catch (error) {
      if (mounted) showToast('备份失败：$error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _deleteOc() async {
    final mount = _mountPath;
    if (mount == null || _busy) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('删除 EFI/OC？'),
        content: const Text('删除后该 ESP 将无法从 OpenCore 启动，建议先备份。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('删除'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _busy = true);
    try {
      final target = Directory(p.join(mount, 'EFI', 'OC'));
      if (await target.exists()) {
        await target.delete(recursive: true);
        if (mounted) {
          setState(() => _efiFolders = _listEfiFolders(mount));
          showToast('已删除 EFI/OC');
        }
      }
    } catch (error) {
      if (mounted) showToast('删除失败：$error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _setBootFirst(UefiBootEntry entry) async {
    final ok = await UefiBootService.setFirst(entry.id);
    if (!mounted) return;
    if (ok) {
      showToast('已把「${entry.description}」设为首选启动项');
      await _loadUefi();
    } else {
      showToast('设置失败，请以管理员身份运行');
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: ListView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.pageGutter,
          0,
          AppSpacing.pageGutter,
          AppSpacing.xxl,
        ),
        children: [
          AppPageHeader(
            padding: const EdgeInsets.fromLTRB(0, AppSpacing.xl, 0, 0),
            title: '引导管理',
            subtitle: '检视 ESP 内的引导目录，备份或清理 EFI/OC，并管理 UEFI 启动项。',
            leading: const AppIconBadge(icon: Icons.power_settings_new_rounded),
          ),
          const SizedBox(height: AppSpacing.md),
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 960),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (!Device.isWindows && !Device.isMacOS)
                    const AppInfoBanner(
                      title: '当前系统支持有限',
                      message: '引导目录检视需要 ESP 挂载；UEFI 启动项管理目前只在 Windows 提供。',
                      tone: AppTone.warning,
                      icon: Icons.info_outline_rounded,
                    ),
                  AppSectionLabel('ESP 引导目录'),
                  Container(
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
                            Expanded(
                              child: DropdownButtonFormField<String>(
                                initialValue: _partition?.id,
                                isDense: true,
                                decoration: const InputDecoration(
                                  labelText: 'ESP / EFI 分区',
                                  border: OutlineInputBorder(),
                                  isDense: true,
                                ),
                                items: [
                                  for (final partition in _partitions)
                                    DropdownMenuItem(
                                      value: partition.id,
                                      child: Text(
                                        partition.displayName,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                ],
                                onChanged: _busy
                                    ? null
                                    : (value) => setState(() {
                                          _partition = _partitions
                                              .where((item) => item.id == value)
                                              .firstOrNull;
                                          _mountPath = null;
                                          _efiFolders = const [];
                                        }),
                              ),
                            ),
                            const SizedBox(width: AppSpacing.sm),
                            IconButton(
                              tooltip: '刷新分区',
                              onPressed: _loading ? null : _loadPartitions,
                              icon: _loading
                                  ? const SizedBox(
                                      width: 14,
                                      height: 14,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    )
                                  : const Icon(Icons.refresh_rounded),
                            ),
                            TextButton(
                              onPressed: _partition == null ? null : _mount,
                              child: Text(
                                _mountPath == null ? '挂载并检视' : '重新检视',
                              ),
                            ),
                          ],
                        ),
                        if (_mountPath != null) ...[
                          const SizedBox(height: AppSpacing.sm),
                          Text(
                            'EFI 目录：${_efiFolders.isEmpty ? '（空）' : _efiFolders.join(' / ')}',
                            style: theme.textTheme.bodySmall,
                          ),
                          const SizedBox(height: AppSpacing.sm),
                          Wrap(
                            spacing: AppSpacing.sm,
                            children: [
                              OutlinedButton.icon(
                                onPressed: _busy ? null : _backupOc,
                                icon: const Icon(Icons.archive_outlined,
                                    size: 17),
                                label: const Text('备份 EFI/OC'),
                              ),
                              OutlinedButton.icon(
                                onPressed: _busy ? null : _deleteOc,
                                icon: const Icon(Icons.delete_outline_rounded,
                                    size: 17),
                                label: const Text('删除 EFI/OC'),
                              ),
                              OutlinedButton.icon(
                                onPressed: () => FileUtils.revealInFileExplorer(
                                  p.join(_mountPath!, 'EFI'),
                                ),
                                icon: const Icon(Icons.folder_open_rounded,
                                    size: 17),
                                label: const Text('打开 EFI 目录'),
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                  AppSectionLabel(
                    'UEFI 启动项（${_uefiEntries.length}）',
                    trailing: TextButton(
                      onPressed: _loadUefi,
                      child: const Text('刷新'),
                    ),
                  ),
                  if (!UefiBootService.isSupported)
                    const AppInfoBanner(
                      title: '仅 Windows 支持',
                      message: 'UEFI 启动项管理依赖 bcdedit；macOS 可用 bless，暂未接入。',
                      tone: AppTone.neutral,
                      icon: Icons.info_outline_rounded,
                    )
                  else if (_uefiEntries.isEmpty)
                    const AppInfoBanner(
                      title: '没有读到启动项',
                      message: '需要管理员权限执行 bcdedit /enum firmware。',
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
                          for (final entry in _uefiEntries)
                            ListTile(
                              dense: true,
                              leading: Icon(
                                entry.isOpenCore
                                    ? Icons.check_circle_outline_rounded
                                    : Icons.power_settings_new_rounded,
                                size: 18,
                                color: entry.isOpenCore ? palette.accent : null,
                              ),
                              title: Text(entry.description),
                              subtitle: Text(
                                entry.id,
                                style: monoStyle(context, fontSize: 10),
                              ),
                              trailing: TextButton(
                                onPressed: () => _setBootFirst(entry),
                                child: const Text('设为首选'),
                              ),
                            ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
