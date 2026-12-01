import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:oktoast/oktoast.dart';
import 'package:provider/provider.dart';
import 'package:quickefi/application/guide/guide_session.dart';
import 'package:quickefi/pages/guide/widgets/edid_details_view.dart';
import 'package:quickefi/pages/guide/widgets/edid_mode_tags.dart';
import 'package:quickefi/pages/guide/widgets/guide_step_footer.dart';
import 'package:quickefi/pages/shared/widgets/app_ui.dart';
import 'package:quickefi/utils/app_design.dart';
import 'package:quickefi/utils/config/accessors/device_properties_accessor.dart';
import 'package:quickefi/utils/config/models/enums/platform_type_enum.dart';
import 'package:quickefi/utils/config/services/config_service.dart';
import 'package:quickefi/utils/config/support/edid_utils.dart';
import 'package:quickefi/utils/config/support/intel_connector_patch.dart';
import 'package:quickefi/utils/constant.dart';
import 'package:quickefi/utils/device_util.dart';
import 'package:quickefi/utils/hardware/hardware_info.dart';
import 'package:quickefi/utils/hardware/model/monitor.dart';
import 'package:quickefi/utils/theme.dart';
import 'package:sp_util/sp_util.dart';

/// 显示接口：左侧三个 Intel 核显接口，右侧显示器列表。
///
/// - 接口可绑定显示器（AAPL0x,override-no-connect）；
/// - 接口可设置接口 ID / 总线 ID / 类型（WhateverGreen framebuffer-conX-*）；
/// - 显示器可开关 EDID 中声明的分辨率/刷新率，并新增/删除自定义模式。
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
    required this.refreshRate,
    required this.sizeInch,
    required this.edid,
    required this.details,
  });

  final String key;
  final String label;
  final String connector;
  final String resolution;
  final String refreshRate;
  final double? sizeInch;
  final String edid;
  final EdidDetails? details;

  bool get hasEdid => EdidUtils.isValid(edid);

  String get identityKey => details?.summary.identityKey ?? '';

  String get modeLabel {
    final size = resolution.trim();
    if (size.isEmpty) return '';
    final rate = refreshRate.trim();
    return rate.isEmpty ? size : '$size @ $rate Hz';
  }

  String get summaryLine {
    final parts = <String>[
      if (connector.trim().isNotEmpty) connector,
      if (modeLabel.isNotEmpty) modeLabel,
      if (sizeInch != null) '${sizeInch!.toStringAsFixed(1)} 英寸',
      hasEdid ? '${edid.length ~/ 2} 字节' : '无 EDID',
    ];
    return parts.join(' · ');
  }

  EdidTiming? get preferredTiming {
    final parsed = details;
    if (parsed == null) return null;
    final preferred = parsed.preferredTimings;
    if (preferred.isNotEmpty) return preferred.first;
    return parsed.timings.isEmpty ? null : parsed.timings.first;
  }
}

class _EdidPageState extends State<EdidPage> {
  late final ConfigService _configService = ConfigService();
  late final GuideSession _session = context.read<GuideSession>();

  List<_MonitorEntry> _monitors = const [];
  bool _loading = false;
  final Set<int> _expandedInterfaces = <int>{};

  /// 用户新增的模式，按显示器身份保存；即使暂时关闭也留在标签列表中。
  final Map<String, List<EdidTiming>> _customModes =
      <String, List<EdidTiming>>{};

  static const List<int> _connectorIndexes = [0, 1, 2];

  @override
  void initState() {
    super.initState();
    _loadMonitors();
  }

  bool get _hasIgpu => _configService.showIGPU;

  bool get _forceMode =>
      SpUtil.getBool(
        Constant.allowUnsupportedDisplayInterfaces,
        defValue: false,
      ) ??
      false;

  bool get _canEdit => _hasIgpu || _forceMode;

  Map<int, String> get _overrides =>
      DevicePropertiesAccessor.getEdidOverrides(_configService.configModel);

  IntelConnectorPlatformTemplate get _template {
    final model = _configService.configModel;
    final template = IntelConnectorPlatformTemplate.forConfig(
      platformCode: model.platformCode,
      igPlatformId: DevicePropertiesAccessor.getIntelIgPlatformId(model),
      preferExternalConnectors: model.platformType != PlatformType.laptop,
    );
    if (template.supported) return template;
    return IntelConnectorPlatformTemplate.manual(
      connectorCount: _connectorIndexes.length,
    );
  }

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
        final details = edid.isEmpty ? null : EdidUtils.parseDetails(edid);
        final summary = details?.summary ?? EdidUtils.parse(edid);
        entries.add(
          _MonitorEntry(
            key: item.key.toString(),
            label: summary != null && summary.label.trim().isNotEmpty
                ? summary.label
                : '显示器 ${index + 1}',
            connector: monitor.connectorType ?? '',
            resolution: monitor.resolution ?? '',
            refreshRate: monitor.currentRefreshRate ?? '',
            sizeInch: monitor.size,
            edid: edid,
            details: details,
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
    final value = edid.trim().toUpperCase();
    DevicePropertiesAccessor.setEdidOverride(
      _configService.configModel,
      connectorIndex,
      value,
    );
    _session.onModelChanged();
    if (mounted) setState(() {});
    if (toast) {
      showToast(value.isEmpty
          ? '已清除接口 ${connectorIndex + 1} 的 EDID'
          : '已绑定到接口 ${connectorIndex + 1}，生成 EFI 时生效');
    }
  }

  void _writeConnectorPatch(
    int connectorIndex,
    IntelConnectorPlatformTemplate template,
    IntelConnectorPatchValue? current, {
    String? indexHex,
    String? busIdHex,
    IntelConnectorType? type,
  }) {
    final base = current ??
        (template.supported &&
                template.connectorIndexes.contains(connectorIndex)
            ? template.defaultValue(connectorIndex)
            : null);
    if (base == null) return;
    final next = base.copyWith(
      indexHex: indexHex,
      busIdHex: busIdHex,
      type: type,
    );
    DevicePropertiesAccessor.setIntelConnectorAllData(
      _configService.configModel,
      connectorIndex,
      next.allData,
    );
    _session.onModelChanged();
    if (mounted) setState(() {});
    showToast('已更新接口 ${connectorIndex + 1} 的定制');
  }

  void _clearConnectorPatch(int connectorIndex) {
    DevicePropertiesAccessor.setIntelConnectorAllData(
      _configService.configModel,
      connectorIndex,
      '',
    );
    _session.onModelChanged();
    if (mounted) setState(() {});
    showToast('已清除接口 ${connectorIndex + 1} 的定制');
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
              title: Text('粘贴接口 ${connectorIndex + 1} 的 EDID'),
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

  _MonitorEntry? _boundMonitor(String edid) {
    final value = edid.trim().toUpperCase();
    if (value.isEmpty) return null;
    final identity = _identityOf(value);
    for (final monitor in _monitors) {
      if (monitor.edid == value) return monitor;
      if (identity.isNotEmpty && monitor.identityKey == identity) {
        return monitor;
      }
    }
    return null;
  }

  String _identityOf(String edid) {
    if (edid.trim().isEmpty) return '';
    return EdidUtils.parseDetails(edid)?.summary.identityKey ?? '';
  }

  List<int> _boundInterfaces(_MonitorEntry monitor) {
    final overrides = _overrides;
    return _connectorIndexes.where((index) {
      final value = (overrides[index] ?? '').trim();
      if (value.isEmpty) return false;
      if (value == monitor.edid) return true;
      final identity = _identityOf(value);
      return identity.isNotEmpty && identity == monitor.identityKey;
    }).toList();
  }

  String _currentEdidFor(_MonitorEntry monitor) {
    for (final index in _boundInterfaces(monitor)) {
      final value = (_overrides[index] ?? '').trim();
      if (value.isNotEmpty) return value;
    }
    return monitor.edid;
  }

  String _bindingEdidFor(_MonitorEntry monitor) {
    for (final index in _boundInterfaces(monitor)) {
      final value = (_overrides[index] ?? '').trim();
      if (value.isNotEmpty) return value;
    }
    return monitor.edid;
  }

  bool _isEdited(_MonitorEntry monitor) {
    final bound = _boundInterfaces(monitor);
    if (bound.isEmpty) return false;
    return _currentEdidFor(monitor).trim().toUpperCase() !=
        monitor.edid.trim().toUpperCase();
  }

  List<EdidModeOption> _modeOptions(_MonitorEntry monitor) {
    final source = monitor.details?.timings ?? const <EdidTiming>[];
    final sourceSignatures =
        source.map((timing) => timing.signature).toSet();
    final options = <String, EdidModeOption>{};
    for (final timing in source) {
      options[timing.signature] =
          EdidModeOption(timing: timing, custom: false);
    }

    final bound = _boundInterfaces(monitor);
    final current = bound.isEmpty
        ? const <EdidTiming>[]
        : (EdidUtils.parseDetails(_currentEdidFor(monitor))?.timings ??
            const <EdidTiming>[]);
    for (final timing in current) {
      options[timing.signature] = EdidModeOption(
        timing: timing,
        custom: !sourceSignatures.contains(timing.signature),
      );
    }
    for (final timing in _customModes[monitor.identityKey] ?? const []) {
      options.putIfAbsent(
        timing.signature,
        () => EdidModeOption(timing: timing, custom: true),
      );
    }

    return options.values.toList()..sort(_compareModeOptions);
  }

  Set<String> _enabledSignatures(_MonitorEntry monitor) {
    final bound = _boundInterfaces(monitor);
    if (bound.isEmpty) {
      return monitor.details?.timings
              .map((timing) => timing.signature)
              .toSet() ??
          <String>{};
    }
    final details = EdidUtils.parseDetails(_currentEdidFor(monitor));
    return details?.timings.map((timing) => timing.signature).toSet() ??
        <String>{};
  }

  int _compareModeOptions(EdidModeOption left, EdidModeOption right) {
    final a = left.timing;
    final b = right.timing;
    if (a.preferred != b.preferred) return a.preferred ? -1 : 1;
    final area = a.width * a.height;
    final other = b.width * b.height;
    if (area != other) return other.compareTo(area);
    return b.refresh.compareTo(a.refresh);
  }

  bool _rebuildModes(_MonitorEntry monitor, Set<String> enabled) {
    if (enabled.isEmpty) {
      showToast('至少保留一个显示模式');
      return false;
    }
    final options = _modeOptions(monitor);
    final bySignature = <String, EdidTiming>{
      for (final option in options) option.timing.signature: option.timing,
    };
    final modes = <EdidTiming>[
      for (final signature in enabled)
        if (bySignature[signature] != null) bySignature[signature]!,
    ];
    final result = EdidUtils.rebuild(monitor.edid, modes: modes);
    if (result == null) {
      showToast('无法重建 EDID：模式超出 EDID 可表达范围');
      return false;
    }
    final bound = _boundInterfaces(monitor);
    if (bound.isEmpty) {
      showToast('请先在左侧接口绑定该显示器');
      return false;
    }
    for (final index in bound) {
      DevicePropertiesAccessor.setEdidOverride(
        _configService.configModel,
        index,
        result.hex,
      );
    }
    _session.onModelChanged();
    if (mounted) setState(() {});
    if (result.dropped.isNotEmpty) {
      showToast(
        '已写入 ${result.encoded} 个模式，${result.dropped.length} 个超出 EDID 容量',
      );
    } else if (result.note != null) {
      showToast(result.note!);
    } else {
      showToast('已更新 ${bound.length} 个接口的 EDID');
    }
    return true;
  }

  void _toggleMode(_MonitorEntry monitor, EdidModeOption option) {
    if (!_canEdit) return;
    if (_boundInterfaces(monitor).isEmpty) {
      showToast('请先在左侧接口绑定该显示器');
      return;
    }
    final enabled = _enabledSignatures(monitor);
    if (!enabled.remove(option.timing.signature)) {
      enabled.add(option.timing.signature);
    }
    _rebuildModes(monitor, enabled);
  }

  void _addMode(_MonitorEntry monitor, int width, int height, double refresh) {
    if (!_canEdit) return;
    if (_boundInterfaces(monitor).isEmpty) {
      showToast('请先在左侧接口绑定该显示器');
      return;
    }
    final timing = EdidTiming(
      width: width,
      height: height,
      refresh: refresh,
      source: '自定义',
    );
    final existing = _modeOptions(monitor).where(
      (option) => option.timing.signature == timing.signature,
    );
    final enabled = _enabledSignatures(monitor);
    if (existing.isNotEmpty) {
      if (enabled.contains(timing.signature)) {
        showToast('该模式已启用');
        return;
      }
      enabled.add(timing.signature);
      _rebuildModes(monitor, enabled);
      return;
    }

    final identity = monitor.identityKey;
    final custom = _customModes.putIfAbsent(identity, () => <EdidTiming>[]);
    custom.removeWhere((item) => item.signature == timing.signature);
    custom.add(timing);
    enabled.add(timing.signature);
    final success = _rebuildModes(monitor, enabled);
    if (!success) {
      custom.removeWhere((item) => item.signature == timing.signature);
      if (mounted) setState(() {});
    }
  }

  void _deleteMode(_MonitorEntry monitor, EdidModeOption option) {
    if (!_canEdit || !option.custom) return;
    final identity = monitor.identityKey;
    _customModes[identity]?.removeWhere(
      (timing) => timing.signature == option.timing.signature,
    );
    final enabled = _enabledSignatures(monitor);
    if (enabled.remove(option.timing.signature)) {
      _rebuildModes(monitor, enabled);
    } else if (mounted) {
      setState(() {});
    }
  }

  void _resetModes(_MonitorEntry monitor) {
    _customModes.remove(monitor.identityKey);
    final bound = _boundInterfaces(monitor);
    if (bound.isEmpty) return;
    for (final index in bound) {
      DevicePropertiesAccessor.setEdidOverride(
        _configService.configModel,
        index,
        monitor.edid,
      );
    }
    _session.onModelChanged();
    if (mounted) setState(() {});
    showToast('已恢复显示器原始 EDID');
  }

  void _autoAssign() {
    final candidates =
        _monitors.where((monitor) => monitor.hasEdid).toList(growable: false);
    if (candidates.isEmpty) {
      showToast('没有可用的 EDID，请先导入或粘贴');
      return;
    }

    final overrides = _overrides;
    final bound = <int>{};
    for (final entry in overrides.entries) {
      final value = entry.value.trim();
      if (value.isEmpty) continue;
      final identity = _identityOf(value);
      if (candidates.any((monitor) => monitor.identityKey == identity)) {
        bound.add(entry.key);
      }
    }

    var assigned = 0;
    for (final monitor in candidates) {
      final alreadyBound = overrides.entries.any(
        (entry) => _identityOf(entry.value) == monitor.identityKey,
      );
      if (alreadyBound) continue;

      final type = monitor.connector.toUpperCase();
      final preferred = type.contains('HDMI')
          ? 1
          : (type.contains('DP') || type.contains('DISPLAYPORT'))
              ? 2
              : 0;
      final index = !bound.contains(preferred)
          ? preferred
          : _connectorIndexes.firstWhere(
              (candidate) => !bound.contains(candidate),
              orElse: () => -1,
            );
      if (index < 0) break;
      bound.add(index);
      _apply(index, monitor.edid, toast: false);
      assigned++;
    }

    if (assigned == 0) {
      showToast(_connectorIndexes.every(bound.contains)
          ? '三个接口都已占用，请先清除'
          : '检测到的显示器都已绑定');
      return;
    }
    showToast('已按连接类型绑定 $assigned 台显示器');
  }

  void _toggleDetails(int connectorIndex) {
    setState(() {
      if (!_expandedInterfaces.remove(connectorIndex)) {
        _expandedInterfaces.add(connectorIndex);
      }
    });
  }

  Future<void> _showMonitorDetails(_MonitorEntry monitor) async {
    final bound = _boundInterfaces(monitor);
    final edid = bound.isEmpty ? monitor.edid : _currentEdidFor(monitor);
    final details = EdidUtils.parseDetails(edid) ?? monitor.details;
    final edited = _isEdited(monitor);

    await showDialog<void>(
      context: context,
      builder: (dialogContext) {
        final theme = Theme.of(dialogContext);
        return AlertDialog(
          title: Row(
            children: [
              const Icon(Icons.monitor_rounded, size: 18),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(monitor.label, overflow: TextOverflow.ellipsis),
              ),
              if (edited)
                const AppPill(
                  '已修改',
                  tone: AppTone.accent,
                  icon: Icons.edit_rounded,
                ),
            ],
          ),
          content: SizedBox(
            width: math.max(
              280,
              math.min(680, MediaQuery.sizeOf(dialogContext).width - 160),
            ),
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    monitor.summaryLine,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  if (details != null)
                    EdidDetailsView(
                      details: details,
                      hex: edid,
                      showRaw: true,
                    )
                  else
                    Text(
                      monitor.hasEdid
                          ? 'EDID 结构不完整，无法解析详细信息。'
                          : '该显示器没有提供 EDID，可导入 .bin 或粘贴数据。',
                      style: theme.textTheme.bodySmall,
                    ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('关闭'),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    // 平台变化后重新判断是否有核显；偏好里的强制模式切换也要立即生效。
    context.watch<AppTheme>();
    context.watch<GuideSession>();
    final theme = Theme.of(context);
    final overrides = _overrides;
    final template = _template;
    final injected = overrides.values
        .where((value) => value.trim().isNotEmpty)
        .length;

    return Scaffold(
      backgroundColor: Colors.transparent,
      bottomNavigationBar: GuideStepFooter(
        onBack: () => context.go('/guide/usb'),
        backLabel: '上一步',
        onNext: () => context.go('/guide/theme'),
        nextLabel: '下一步：主题管理',
        extraSummary: [
          AppPill(
            injected == 0 ? 'EDID 未注入' : '$injected 个接口已注入',
            tone: injected == 0 ? AppTone.neutral : AppTone.success,
            icon: Icons.monitor_rounded,
          ),
          AppPill(
            '检测到 ${_monitors.length} 台显示器',
            tone: AppTone.neutral,
            icon: Icons.desktop_windows_rounded,
          ),
        ],
      ),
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
            title: '显示接口',
            leading: const AppIconBadge(icon: Icons.monitor_heart_outlined),
            trailing: AppPill(
              _hasIgpu ? 'Intel 核显' : (_forceMode ? '强制模式' : '当前平台无核显'),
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
                  if (!_hasIgpu && _forceMode)
                    const AppInfoBanner(
                      title: '强制模式已开启',
                      message: '当前平台没有可用核显，接口 ID/总线/类型与 EDID 修改仅用于测试；'
                          '生成 EFI 后是否生效取决于实际核显。',
                      tone: AppTone.warning,
                      icon: Icons.warning_amber_rounded,
                    )
                  else if (!_hasIgpu)
                    const AppInfoBanner(
                      title: '仅对 Intel 核显生效',
                      message: '当前平台没有可用核显（或为 HEDT / AMD / 独显输出），'
                          '接口 EDID 与接口定制不会被使用。可在偏好设置中开启强制模式进行测试。',
                      tone: AppTone.warning,
                      icon: Icons.info_outline_rounded,
                    ),
                  if (!_hasIgpu) const SizedBox(height: AppSpacing.md),
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final interfaces = _buildInterfacesColumn(
                        template,
                        overrides,
                      );
                      final monitors = _buildMonitorsColumn(theme);
                      if (constraints.maxWidth < 700) {
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            interfaces,
                            const SizedBox(height: AppSpacing.lg),
                            monitors,
                          ],
                        );
                      }
                      return Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(flex: 3, child: interfaces),
                          const SizedBox(width: AppSpacing.md),
                          Expanded(flex: 2, child: monitors),
                        ],
                      );
                    },
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Text(
                    'EDID 写入 AAPL0x,override-no-connect；接口 ID / 总线 ID / 类型按 '
                    'WhateverGreen 规则合并为 framebuffer-conX-alldata。',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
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

  Widget _buildInterfacesColumn(
    IntelConnectorPlatformTemplate template,
    Map<int, String> overrides,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppSectionLabel(
          '接口（AAPL00–02）',
          trailing: TextButton.icon(
            onPressed: _canEdit ? _autoAssign : null,
            icon: const Icon(Icons.auto_fix_high_rounded, size: 16),
            label: const Text('自动绑定'),
          ),
        ),
        for (var i = 0; i < _connectorIndexes.length; i++) ...[
          _buildInterfaceCard(
            _connectorIndexes[i],
            overrides[_connectorIndexes[i]] ?? '',
            template,
          ),
          if (i != _connectorIndexes.length - 1)
            const SizedBox(height: AppSpacing.md),
        ],
      ],
    );
  }

  Widget _buildMonitorsColumn(ThemeData theme) {
    final palette = AppPalette.of(context);
    final content = <Widget>[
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
          label: Text(_loading ? '读取中…' : '刷新'),
        ),
      ),
    ];

    if (_monitors.isEmpty) {
      content.add(
        Container(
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
                  Icon(
                    Icons.monitor_outlined,
                    size: 18,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Text(
                      '还没有显示器信息',
                      style: theme.textTheme.bodyMedium,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(
                '点击刷新读取本机显示器；也可在左侧接口里粘贴或导入 EDID。',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              FilledButton.icon(
                onPressed: _loading ? null : _refresh,
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: const Text('读取显示器'),
              ),
            ],
          ),
        ),
      );
    } else {
      for (var i = 0; i < _monitors.length; i++) {
        content.add(_buildMonitorTile(_monitors[i]));
        if (i != _monitors.length - 1) {
          content.add(const SizedBox(height: AppSpacing.sm));
        }
      }
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: content,
    );
  }

  Widget _buildMonitorTile(_MonitorEntry monitor) {
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);
    final bound = _boundInterfaces(monitor);
    final details = bound.isEmpty
        ? monitor.details
        : (EdidUtils.parseDetails(_currentEdidFor(monitor)) ?? monitor.details);
    final edited = _isEdited(monitor);
    final options = _modeOptions(monitor);
    final enabled = _enabledSignatures(monitor);
    final editable = _canEdit && bound.isNotEmpty && details != null;

    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(
          color: bound.isEmpty ? palette.hairline : palette.accent,
          width: bound.isEmpty ? 1 : 1.2,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(
                Icons.monitor_rounded,
                size: 16,
                color: monitor.hasEdid
                    ? palette.accentStrong
                    : theme.colorScheme.onSurfaceVariant,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  monitor.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (edited)
                const Padding(
                  padding: EdgeInsets.only(right: 2),
                  child: AppPill(
                    '已修改',
                    tone: AppTone.accent,
                    icon: Icons.edit_rounded,
                  ),
                ),
              if (details != null)
                TextButton(
                  onPressed: () => _showMonitorDetails(monitor),
                  style: TextButton.styleFrom(
                    minimumSize: const Size(0, 28),
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  child: const Text('详情'),
                ),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            monitor.summaryLine,
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          if (bound.isNotEmpty) ...[
            const SizedBox(height: 3),
            Text(
              '已绑定接口 ${bound.map((index) => index + 1).join(' / ')}',
              style: theme.textTheme.labelSmall?.copyWith(
                color: palette.accentStrong,
              ),
            ),
          ],
          if (details == null) ...[
            const SizedBox(height: AppSpacing.sm),
            Text(
              monitor.hasEdid
                  ? 'EDID 结构不完整，无法解析模式。'
                  : '无 EDID，无法编辑分辨率/刷新率。',
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ] else ...[
            const SizedBox(height: AppSpacing.sm),
            Row(
              children: [
                Text(
                  '支持模式 · ${options.length}',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const Spacer(),
                if (edited)
                  TextButton(
                    onPressed: _canEdit ? () => _resetModes(monitor) : null,
                    style: TextButton.styleFrom(
                      minimumSize: const Size(0, 26),
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    child: const Text('恢复原始'),
                  ),
              ],
            ),
            const SizedBox(height: 4),
            EdidModeTags(
              options: options,
              enabled: enabled,
              editable: editable,
              onToggle: (option) => _toggleMode(monitor, option),
              onAdd: (width, height, refresh) =>
                  _addMode(monitor, width, height, refresh),
              onDelete: (option) => _deleteMode(monitor, option),
            ),
            if (!editable && _canEdit && bound.isEmpty) ...[
              const SizedBox(height: 4),
              Text(
                '在左侧接口中选择此显示器后即可编辑模式。',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant.withValues(
                    alpha: 0.85,
                  ),
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }

  Widget _buildInterfaceCard(
    int connectorIndex,
    String edid,
    IntelConnectorPlatformTemplate template,
  ) {
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);
    final monitor = _boundMonitor(edid);
    final details = edid.isEmpty ? null : EdidUtils.parseDetails(edid);
    final expanded = _expandedInterfaces.contains(connectorIndex);
    final rawPatch = DevicePropertiesAccessor.getIntelConnectorAllData(
      _configService.configModel,
    )[connectorIndex] ??
        '';
    final patch =
        rawPatch.isEmpty ? null : template.parse(connectorIndex, rawPatch);
    final hasPatch = rawPatch.isNotEmpty;
    final statusLabel =
        edid.isNotEmpty ? '已注入' : (hasPatch ? '已定制' : '未注入');
    final statusTone = edid.isNotEmpty
        ? AppTone.success
        : (hasPatch ? AppTone.accent : AppTone.neutral);
    final manualTemplate = template.framebufferId.isEmpty;

    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(
          color: edid.isEmpty && !hasPatch ? palette.hairline : palette.accent,
          width: edid.isEmpty && !hasPatch ? 1 : 1.4,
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
                    Row(
                      children: [
                        Text(
                          '接口 ${connectorIndex + 1}',
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        AppPill(
                          statusLabel,
                          tone: statusTone,
                          icon: edid.isNotEmpty
                              ? Icons.check_circle_rounded
                              : (hasPatch
                                  ? Icons.tune_rounded
                                  : Icons.radio_button_unchecked_rounded),
                        ),
                      ],
                    ),
                    Text(
                      'AAPL0$connectorIndex · con$connectorIndex · '
                      'override-no-connect',
                      style: monoStyle(context, fontSize: 10).copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              if (edid.isNotEmpty)
                IconButton(
                  tooltip: '清除 EDID',
                  visualDensity: VisualDensity.compact,
                  onPressed:
                      _canEdit ? () => _apply(connectorIndex, '') : null,
                  icon: const Icon(Icons.backspace_outlined, size: 17),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            manualTemplate
                ? '通用接口模板 · 未检测到核显 Framebuffer'
                : 'Framebuffer ${template.framebufferId}',
            style: theme.textTheme.labelSmall?.copyWith(
              color: manualTemplate
                  ? palette.warning
                  : theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          _buildPatchEditor(connectorIndex, template, patch, rawPatch),
          const SizedBox(height: AppSpacing.sm),
          _buildMonitorPicker(connectorIndex, edid),
          const SizedBox(height: AppSpacing.sm),
          _buildBindingSummary(monitor, edid, details),
          const SizedBox(height: AppSpacing.xs),
          Wrap(
            spacing: AppSpacing.xs,
            children: [
              if (details != null)
                TextButton.icon(
                  onPressed: () => _toggleDetails(connectorIndex),
                  icon: Icon(
                    expanded
                        ? Icons.expand_less_rounded
                        : Icons.expand_more_rounded,
                    size: 16,
                  ),
                  label: Text(expanded ? '收起详情' : 'EDID 详情'),
                ),
              TextButton(
                onPressed: _canEdit ? () => _pasteFor(connectorIndex) : null,
                child: const Text('粘贴'),
              ),
              TextButton(
                onPressed: _canEdit ? () => _importFor(connectorIndex) : null,
                child: const Text('导入文件'),
              ),
            ],
          ),
          if (expanded && details != null)
            Container(
              margin: const EdgeInsets.only(top: AppSpacing.xs),
              padding: const EdgeInsets.all(AppSpacing.md),
              decoration: BoxDecoration(
                color: palette.surfaceMuted.withValues(
                  alpha: palette.isDark ? 0.45 : 0.35,
                ),
                borderRadius: BorderRadius.circular(AppRadius.sm),
                border: Border.all(color: palette.hairline),
              ),
              child: EdidDetailsView(
                details: details,
                hex: edid,
                showRaw: true,
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildPatchEditor(
    int connectorIndex,
    IntelConnectorPlatformTemplate template,
    IntelConnectorPatchValue? patch,
    String rawPatch,
  ) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.labelSmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );

    if (!template.supported ||
        !template.connectorIndexes.contains(connectorIndex)) {
      return Row(
        children: [
          Text('接口定制', style: muted),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              '当前 Framebuffer 不支持该接口的结构化定制',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelSmall?.copyWith(
                color: AppPalette.of(context).warning,
              ),
            ),
          ),
        ],
      );
    }

    final indexOptions = <String>{
      ...template.portIndexes,
      if (patch != null) patch.indexHex,
    }.toList();
    final busIdOptions = <String>{
      ...template.busIds,
      // 官方推荐值只是一个起点；接口不亮时需要遍历 01–06（Ice Lake 为 00–0C）。
      ...(template.format == IntelConnectorPatchFormat.iceLake
          ? IntelConnectorPlatformTemplate.iceLakeBusIds
          : IntelConnectorPlatformTemplate.standardBusIds),
      if (patch != null) patch.busIdHex,
    }.toList()
      ..sort();
    final recommendation = patch == null
        ? template.defaultValue(connectorIndex)
        : null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Text('接口定制', style: muted),
            const InfoDot(
              message: '接口 ID = framebuffer-conX-index，总线 ID = '
                  'framebuffer-conX-busid，类型 = framebuffer-conX-type。'
                  '修改后会写入 framebuffer-conX-alldata 并自动打开 '
                  'framebuffer-patch-enable。\n\n'
                  '总线 ID 不能重复；如果 HDMI/DP 不亮，通常需要逐个总线 ID '
                  '重启测试（01–06）。',
              size: 13,
            ),
            const Spacer(),
            if (rawPatch.isNotEmpty)
              TextButton(
                onPressed: _canEdit
                    ? () => _clearConnectorPatch(connectorIndex)
                    : null,
                style: TextButton.styleFrom(
                  minimumSize: const Size(0, 28),
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: const Text('清除定制'),
              ),
          ],
        ),
        const SizedBox(height: 2),
        Wrap(
          spacing: AppSpacing.md,
          runSpacing: AppSpacing.xs,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            _buildPatchField<String>(
              label: '接口ID',
              value: patch?.indexHex,
              items: indexOptions,
              labelOf: (value) => value,
              onChanged: (value) => _writeConnectorPatch(
                connectorIndex,
                template,
                patch,
                indexHex: value,
              ),
            ),
            _buildPatchField<String>(
              label: '总线ID',
              value: patch?.busIdHex,
              items: busIdOptions,
              labelOf: (value) => value,
              onChanged: (value) => _writeConnectorPatch(
                connectorIndex,
                template,
                patch,
                busIdHex: value,
              ),
            ),
            _buildPatchField<IntelConnectorType>(
              label: '类型',
              value: patch?.type,
              items: IntelConnectorType.values,
              labelOf: (type) =>
                  type.recommended ? type.label : '${type.label}（旧）',
              onChanged: (value) => _writeConnectorPatch(
                connectorIndex,
                template,
                patch,
                type: value,
              ),
            ),
          ],
        ),
        const SizedBox(height: 2),
        Text(
          rawPatch.isNotEmpty && patch == null
              ? '已有自定义 alldata（无法解析），可清除后重新设置。'
              : patch != null
                  ? 'con${patch.connectorIndex} · alldata = ${patch.allData}'
                  : recommendation == null
                      ? '未定制时沿用 WhateverGreen 默认连接器表。'
                      : '未定制；推荐 ${recommendation.type.label} · '
                          'ID ${recommendation.indexHex} · 总线 '
                          '${recommendation.busIdHex}',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: monoStyle(context, fontSize: 10).copyWith(
            color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.85),
          ),
        ),
      ],
    );
  }

  Widget _buildPatchField<T>({
    required String label,
    required T? value,
    required List<T> items,
    required String Function(T value) labelOf,
    required ValueChanged<T> onChanged,
  }) {
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          style: theme.textTheme.labelSmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(width: 6),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          decoration: BoxDecoration(
            color: theme.colorScheme.surface,
            borderRadius: BorderRadius.circular(AppRadius.xs),
            border: Border.all(color: palette.hairline),
          ),
          child: DropdownButtonHideUnderline(
            child: DropdownButton<T>(
              value: value,
              hint: Text('未定制', style: theme.textTheme.bodySmall),
              isDense: true,
              style: theme.textTheme.bodySmall,
              items: [
                for (final item in items)
                  DropdownMenuItem<T>(
                    value: item,
                    child: Text(
                      labelOf(item),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
              ],
              onChanged: _canEdit
                  ? (next) {
                      if (next != null) onChanged(next);
                    }
                  : null,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildMonitorPicker(int connectorIndex, String edid) {
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);
    final current = edid.trim().toUpperCase();
    final bound = _boundMonitor(current);

    final options = _monitors.where((monitor) => monitor.hasEdid).toList();
    final value = current.isEmpty
        ? ''
        : (bound != null ? bound.key : '__manual__');

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(AppRadius.sm),
        border: Border.all(color: palette.hairline),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: value,
          isExpanded: true,
          isDense: true,
          hint: Text('选择要绑定的显示器', style: theme.textTheme.bodySmall),
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurface,
          ),
          items: [
            const DropdownMenuItem<String>(
              value: '',
              child: Text('不注入'),
            ),
            for (final monitor in options)
              DropdownMenuItem<String>(
                value: monitor.key,
                child: Text(
                  '${monitor.label} · '
                  '${monitor.connector.isEmpty ? monitor.modeLabel : monitor.connector}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            if (bound == null && current.isNotEmpty)
              const DropdownMenuItem<String>(
                value: '__manual__',
                child: Text('手动 / 导入的 EDID'),
              ),
          ],
          onChanged: _canEdit
              ? (next) {
                  if (next == null || next == '__manual__') return;
                  if (next.isEmpty) {
                    _apply(connectorIndex, '');
                    return;
                  }
                  final monitor = options.where((item) => item.key == next);
                  if (monitor.isEmpty) return;
                  final target = monitor.first;
                  final nextEdid = _bindingEdidFor(target);
                  if (nextEdid.toUpperCase() == current) return;
                  _apply(connectorIndex, nextEdid);
                }
              : null,
        ),
      ),
    );
  }

  Widget _buildBindingSummary(
    _MonitorEntry? monitor,
    String edid,
    EdidDetails? details,
  ) {
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);

    if (edid.isEmpty) {
      return Row(
        children: [
          Icon(
            Icons.link_off_rounded,
            size: 14,
            color: theme.colorScheme.onSurfaceVariant,
          ),
          const SizedBox(width: 5),
          Expanded(
            child: Text(
              '未绑定显示器 · 从上方选择，或粘贴 / 导入 EDID',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        ],
      );
    }

    final summary = details?.summary ?? EdidUtils.parse(edid);
    final title = monitor?.label ??
        (summary != null && summary.label.trim().isNotEmpty
            ? summary.label
            : '手动 / 导入的 EDID');
    final timing = (details == null
            ? null
            : (details.preferredTimings.isNotEmpty
                ? details.preferredTimings.first
                : (details.timings.isEmpty ? null : details.timings.first))) ??
        monitor?.preferredTiming;
    final edited = monitor != null && _isEdited(monitor);
    final parts = <String>[
      if (monitor != null && monitor.connector.isNotEmpty) monitor.connector,
      if (timing != null)
        timing.label
      else if (summary != null && summary.hasResolution)
        summary.resolution,
      if (monitor?.sizeInch != null)
        '${monitor!.sizeInch!.toStringAsFixed(1)} 英寸',
      '${edid.length ~/ 2} 字节',
    ];

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 1),
          child: Icon(
            Icons.monitor_rounded,
            size: 14,
            color: palette.accentStrong,
          ),
        ),
        const SizedBox(width: 5),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  if (edited)
                    const AppPill(
                      '已修改',
                      tone: AppTone.accent,
                      icon: Icons.edit_rounded,
                    ),
                ],
              ),
              const SizedBox(height: 1),
              Text(
                parts.join(' · '),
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
    );
  }
}
