import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:oktoast/oktoast.dart';
import 'package:provider/provider.dart';
import 'package:quickefi/application/guide/guide_session.dart';
import 'package:quickefi/pages/shared/widgets/app_ui.dart';
import 'package:quickefi/utils/app_design.dart';
import 'package:quickefi/utils/config/accessors/device_properties_accessor.dart';
import 'package:quickefi/utils/config/services/config_service.dart';
import 'package:quickefi/utils/config/support/edid_utils.dart';
import 'package:quickefi/utils/device_util.dart';
import 'package:quickefi/utils/hardware/hardware_info.dart';
import 'package:quickefi/utils/hardware/model/monitor.dart';

/// 定制 EDID：把显示器 EDID 注入 Intel 核显的三个接口
/// （WhateverGreen 的 `AAPL0x,override-no-connect`）。
class EdidPage extends StatefulWidget {
  const EdidPage({super.key});

  @override
  State<EdidPage> createState() => _EdidPageState();
}

class _MonitorEntry {
  const _MonitorEntry({
    required this.key,
    required this.label,
    required this.connector,
    required this.resolution,
    required this.edid,
  });

  final String key;
  final String label;
  final String connector;
  final String resolution;
  final String edid;

  bool get hasEdid => EdidUtils.isValid(edid);

  String get subtitle {
    final parts = <String>[
      if (connector.trim().isNotEmpty) connector,
      if (resolution.trim().isNotEmpty) resolution,
      hasEdid ? '${edid.length ~/ 2} 字节' : '无 EDID',
    ];
    return parts.join(' · ');
  }
}

class _EdidPageState extends State<EdidPage> {
  late final ConfigService _configService = ConfigService();
  late final GuideSession _session = context.read<GuideSession>();

  List<_MonitorEntry> _monitors = const [];
  bool _loading = false;

  static const List<int> _connectorIndexes = [0, 1, 2];

  @override
  void initState() {
    super.initState();
    _loadMonitors();
  }

  bool get _hasIgpu => _configService.showIGPU;

  Map<int, String> get _overrides =>
      DevicePropertiesAccessor.getEdidOverrides(_configService.configModel);

  void _loadMonitors() {
    final entries = <_MonitorEntry>[];
    final monitorMap = HardwareInfo.rawInfo?['Monitor'];
    if (monitorMap is Map) {
      var index = 0;
      for (final item in monitorMap.entries) {
        final data = item.value;
        if (data is! Map) continue;
        final json = <String, dynamic>{
          for (final entry in data.entries) entry.key.toString(): entry.value,
        };
        final monitor = Monitor.fromJson(json);
        final edid = EdidUtils.normalize(monitor.edid ?? '');
        final summary = EdidUtils.parse(edid);
        entries.add(
          _MonitorEntry(
            key: item.key.toString(),
            label: summary != null && summary.label.isNotEmpty
                ? summary.label
                : '显示器 ${index + 1}',
            connector: monitor.connectorType ?? '',
            resolution: monitor.resolution ?? '',
            edid: edid,
          ),
        );
        index++;
      }
    }
    if (mounted) setState(() => _monitors = entries);
  }

  Future<void> _refresh() async {
    if (_loading) return;
    setState(() => _loading = true);
    try {
      if (Device.isWindows) {
        try {
          await HardwareInfo.initWindowsInfo(
            taskId: 'edid-page',
            requiredValues: const [WindowsSystemInfoType.Monitor],
          );
        } catch (_) {
          // 硬件报告不可用时继续用缓存/导入数据。
        }
      }
      _loadMonitors();
      if (mounted && _monitors.isEmpty) {
        showToast('没有读到显示器，可导入 .bin 或粘贴 EDID');
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _apply(int connectorIndex, String edid, {bool toast = true}) {
    final model = _configService.configModel;
    DevicePropertiesAccessor.setEdidOverride(
      model,
      connectorIndex,
      edid.trim().toUpperCase(),
    );
    _session.onModelChanged();
    if (mounted) setState(() {});
    if (toast) {
      showToast(edid.trim().isEmpty
          ? '已清除 AAPL0$connectorIndex 的 EDID'
          : '已写入 AAPL0$connectorIndex，生成 EFI 时生效');
    }
  }

  Future<void> _pasteFor(int connectorIndex) async {
    final controller = TextEditingController(
      text: _overrides[connectorIndex] ?? '',
    );
    final result = await showDialog<String>(
      context: context,
      builder: (dialogContext) {
        String? error;
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: Text('粘贴 AAPL0$connectorIndex 的 EDID'),
              content: SizedBox(
                width: 520,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      '支持 256 / 512 位十六进制，自动忽略空格、换行与逗号。',
                      style: TextStyle(fontSize: 12),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: controller,
                      maxLines: 4,
                      decoration: InputDecoration(
                        border: const OutlineInputBorder(),
                        errorText: error,
                        hintText: '00FFFFFFFFFFFF00…',
                      ),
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
                  onPressed: () {
                    final value = EdidUtils.normalize(controller.text);
                    final message = EdidUtils.validate(value);
                    if (message != null) {
                      setDialogState(() => error = message);
                      return;
                    }
                    Navigator.of(dialogContext).pop(value);
                  },
                  child: const Text('应用'),
                ),
              ],
            );
          },
        );
      },
    );
    controller.dispose();
    if (result == null) return;
    _apply(connectorIndex, result);
  }

  Future<void> _importFor(int connectorIndex) async {
    final result = await FilePicker.platform.pickFiles(
      dialogTitle: '选择 EDID 文件',
      type: FileType.custom,
      allowedExtensions: const ['bin', 'dat', 'hex', 'txt', 'edid'],
    );
    final path = result?.files.single.path;
    if (path == null || path.isEmpty) return;
    try {
      final bytes = await File(path).readAsBytes();
      var hex = EdidUtils.fromBytes(bytes);
      if (EdidUtils.validate(hex) != null) {
        final asText = utf8.decode(bytes, allowMalformed: true);
        final cleaned = EdidUtils.normalize(asText);
        if (EdidUtils.validate(cleaned) == null && cleaned.isNotEmpty) {
          hex = cleaned;
        }
      }
      final error = EdidUtils.validate(hex);
      if (error != null) {
        showToast(error);
        return;
      }
      _apply(connectorIndex, hex);
    } catch (error) {
      if (mounted) showToast('读取失败：$error');
    }
  }

  void _autoAssign() {
    final candidates =
        _monitors.where((monitor) => monitor.hasEdid).toList(growable: false);
    if (candidates.isEmpty) {
      showToast('没有可用的 EDID，请先导入或粘贴');
      return;
    }
    final used = <int>{};
    for (final monitor in candidates) {
      final type = monitor.connector.toUpperCase();
      final preferred = type.contains('HDMI')
          ? 1
          : (type.contains('DP') || type.contains('DISPLAYPORT'))
              ? 2
              : 0;
      var index = used.contains(preferred)
          ? _connectorIndexes.firstWhere(
              (candidate) => !used.contains(candidate),
              orElse: () => -1,
            )
          : preferred;
      if (index < 0) break;
      used.add(index);
      _apply(index, monitor.edid, toast: false);
    }
    if (used.isEmpty) {
      showToast('三个接口都已占用，请先清除');
      return;
    }
    showToast('已按连接类型分配 ${used.length} 个接口');
  }

  @override
  Widget build(BuildContext context) {
    // 平台变化后重新判断是否有核显，及时启用/禁用注入。
    context.watch<GuideSession>();
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);
    final overrides = _overrides;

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
            title: '定制EDID',
            subtitle: '把显示器 EDID 注入核显接口，修复 HDMI/DP 黑屏、花屏与分辨率异常。',
            leading: const AppIconBadge(icon: Icons.monitor_heart_outlined),
            trailing: AppPill(
              _hasIgpu ? 'Intel 核显' : '当前平台无核显',
              tone: _hasIgpu ? AppTone.success : AppTone.warning,
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1000),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (!_hasIgpu)
                    const AppInfoBanner(
                      title: '仅对 Intel 核显生效',
                      message: '当前平台没有可用核显（或为 HEDT / AMD / 独显输出），'
                          '注入接口 EDID 不会被使用。仍可查看或准备 EDID。',
                      tone: AppTone.warning,
                      icon: Icons.info_outline_rounded,
                    ),
                  if (!_hasIgpu) const SizedBox(height: AppSpacing.md),
                  AppSectionLabel(
                    '接口（AAPL00 / AAPL01 / AAPL02）',
                    trailing: TextButton(
                      onPressed: _hasIgpu ? _autoAssign : null,
                      child: const Text('按连接类型自动分配'),
                    ),
                  ),
                  Wrap(
                    spacing: AppSpacing.md,
                    runSpacing: AppSpacing.md,
                    children: [
                      for (final index in _connectorIndexes)
                        SizedBox(
                          width: 306,
                          child: _buildConnectorCard(
                            context,
                            index,
                            overrides[index] ?? '',
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Text(
                    '接口编号与 WhateverGreen 的 framebuffer 端口一一对应；'
                    '常见约定为 AAPL00=VGA/DVI、AAPL01=HDMI、AAPL02=DP。',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  AppSectionLabel(
                    '显示器（${_monitors.length}）',
                    trailing: TextButton.icon(
                      onPressed: _loading ? null : _refresh,
                      icon: _loading
                          ? const SizedBox(
                              width: 12,
                              height: 12,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.refresh_rounded, size: 16),
                      label: Text(_loading ? '读取中…' : '刷新显示器'),
                    ),
                  ),
                  if (_monitors.isEmpty)
                    AppEmptyState(
                      icon: Icons.monitor_outlined,
                      title: '还没有显示器信息',
                      message: '刷新本机显示器，或在任一接口卡片里导入 .bin / 粘贴 EDID。',
                      actions: [
                        FilledButton.icon(
                          onPressed: _loading ? null : _refresh,
                          icon: const Icon(Icons.refresh_rounded, size: 18),
                          label: const Text('读取显示器'),
                        ),
                      ],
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
                          for (final monitor in _monitors)
                            ListTile(
                              dense: true,
                              leading: Icon(
                                Icons.monitor_outlined,
                                size: 18,
                                color: monitor.hasEdid
                                    ? palette.accent
                                    : theme.colorScheme.onSurfaceVariant,
                              ),
                              title: Text(monitor.label),
                              subtitle: Text(monitor.subtitle),
                              trailing: monitor.hasEdid
                                  ? Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        InfoDot(
                                          message: EdidUtils.parse(monitor.edid)
                                                  ?.description ??
                                              'EDID 已读取',
                                          size: 15,
                                        ),
                                        TextButton(
                                          onPressed: () => _pickConnectorFor(
                                            monitor.edid,
                                          ),
                                          child: const Text('分配'),
                                        ),
                                      ],
                                    )
                                  : Text(
                                      '无 EDID',
                                      style:
                                          theme.textTheme.labelSmall?.copyWith(
                                        color:
                                            theme.colorScheme.onSurfaceVariant,
                                      ),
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

  Future<void> _pickConnectorFor(String edid) async {
    final index = await showDialog<int>(
      context: context,
      builder: (dialogContext) => SimpleDialog(
        title: const Text('选择写入哪个接口'),
        children: [
          for (final candidate in _connectorIndexes)
            SimpleDialogOption(
              onPressed: () => Navigator.of(dialogContext).pop(candidate),
              child: Text(
                'AAPL0$candidate'
                '（${(_overrides[candidate] ?? '').isEmpty ? '空' : '已有 EDID'}）',
              ),
            ),
        ],
      ),
    );
    if (index == null) return;
    _apply(index, edid);
  }

  Widget _buildConnectorCard(
    BuildContext context,
    int connectorIndex,
    String currentEdid,
  ) {
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);
    final summary = EdidUtils.parse(currentEdid);
    final matchingMonitor = _monitors
        .where(
            (monitor) => monitor.edid.isNotEmpty && monitor.edid == currentEdid)
        .firstOrNull;

    final dropdownItems = <DropdownMenuItem<String>>[
      const DropdownMenuItem(value: '', child: Text('不注入')),
      for (final monitor in _monitors.where((item) => item.hasEdid))
        DropdownMenuItem(
          value: monitor.edid,
          child: Text(
            monitor.label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      if (currentEdid.isNotEmpty && matchingMonitor == null)
        const DropdownMenuItem(
          value: '__manual__',
          child: Text('手动 / 导入的 EDID'),
        ),
    ];
    final dropdownValue = currentEdid.isEmpty
        ? ''
        : (matchingMonitor != null ? currentEdid : '__manual__');

    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(
          color: currentEdid.isEmpty ? palette.hairline : palette.accent,
          width: currentEdid.isEmpty ? 1 : 1.4,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'AAPL0$connectorIndex',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      'override-no-connect',
                      style: monoStyle(context, fontSize: 10).copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              if (currentEdid.isNotEmpty)
                IconButton(
                  tooltip: '清除',
                  onPressed: _hasIgpu ? () => _apply(connectorIndex, '') : null,
                  icon: const Icon(Icons.backspace_outlined, size: 17),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          DropdownButtonFormField<String>(
            initialValue: dropdownValue,
            isDense: true,
            decoration: const InputDecoration(
              border: OutlineInputBorder(),
              isDense: true,
              contentPadding: EdgeInsets.symmetric(
                horizontal: 10,
                vertical: 10,
              ),
            ),
            items: dropdownItems,
            onChanged: _hasIgpu
                ? (value) {
                    if (value == null) return;
                    if (value == '__manual__') return;
                    _apply(connectorIndex, value);
                  }
                : null,
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            currentEdid.isEmpty
                ? '未注入'
                : (summary?.description ??
                    '${currentEdid.length ~/ 2} 字节 EDID'),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          Wrap(
            spacing: AppSpacing.xs,
            children: [
              TextButton(
                onPressed: _hasIgpu ? () => _pasteFor(connectorIndex) : null,
                child: const Text('粘贴'),
              ),
              TextButton(
                onPressed: _hasIgpu ? () => _importFor(connectorIndex) : null,
                child: const Text('导入文件'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
