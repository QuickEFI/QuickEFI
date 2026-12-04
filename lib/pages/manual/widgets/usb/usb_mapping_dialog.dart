import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:oktoast/oktoast.dart';
import 'package:quickefi/utils/app_design.dart';
import 'package:quickefi/utils/usb/usb_mapping_models.dart';
import 'package:quickefi/utils/usb/usb_mapping_service.dart';
import 'package:quickefi/utils/usb/usb_mapping_store.dart';

/// USB 端口映射：扫描本机端口、设置类型并生成 UTBMap.kext。
class UsbMappingDialog extends StatefulWidget {
  const UsbMappingDialog({
    super.key,
    this.initialDirectory = '',
    this.embedded = false,
    this.autoScan = true,
    this.defaultOutputDirectory = '',
    this.title = 'USB 定制',
    this.onApplied,
  });

  final String initialDirectory;

  /// 嵌入页面时不再套 Dialog，直接铺满可用高度。
  final bool embedded;

  /// 挂载后是否立即扫描本机端口。
  final bool autoScan;

  /// 未手动选择目录时使用的默认输出目录，避免每次生成都弹保存框。
  final String defaultOutputDirectory;

  final String title;

  /// 嵌入模式生成完成后回调（不再通过 Navigator.pop 返回）。
  final ValueChanged<String>? onApplied;

  static Future<String?> show(
    BuildContext context, {
    String initialDirectory = '',
  }) {
    return showDialog<String>(
      context: context,
      builder: (_) => UsbMappingDialog(initialDirectory: initialDirectory),
    );
  }

  @override
  State<UsbMappingDialog> createState() => _UsbMappingDialogState();
}

class _UsbMappingDialogState extends State<UsbMappingDialog> {
  List<UsbControllerMapping> _controllers = [];
  String _outputDirectory = '';
  String? _error;
  bool _loading = false;
  bool _generating = false;
  bool _identifying = false;
  String? _identifyHint;
  String? _identifiedPort;

  @override
  void initState() {
    super.initState();
    _outputDirectory = widget.initialDirectory.trim();
    // 先恢复上次的端口勾选，扫描结果再在此基础上合并。
    final restored = UsbMappingStore.loadControllers();
    if (restored.isNotEmpty) {
      _controllers = restored;
      _fillEmptyPorts();
    }
    if (widget.autoScan) _scan();
  }

  @override
  void dispose() {
    _persistControllers();
    super.dispose();
  }

  Future<void> _scan() async {
    if (!UsbMappingService.canScan) {
      setState(() {
        _error = '当前平台不支持本机扫描，可手动添加端口。';
      });
      return;
    }

    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final scanned = await UsbMappingService.scan();
      if (!mounted) return;

      final existing = {
        for (final item in _controllers)
          (item.pciId.isNotEmpty ? item.pciId : item.key): item,
      };
      setState(() {
        final merged = <UsbControllerMapping>[];
        for (final controller in scanned) {
          final key =
              controller.pciId.isNotEmpty ? controller.pciId : controller.key;
          final old = existing.remove(key);
          if (old != null) {
            for (final port in controller.ports) {
              port.connected = true;
              final previous = old.ports
                  .where((item) => item.number == port.number)
                  .firstOrNull;
              if (previous != null) {
                port.type = previous.type;
                // 保留上次的勾选，即使该端口当时未连接。
                port.enabled = previous.enabled;
              } else {
                port.enabled = true;
              }
            }
            for (final previous in old.ports) {
              if (!controller.ports
                  .any((item) => item.number == previous.number)) {
                previous
                  ..connected = false
                  ..name = '';
                controller.ports.add(previous);
              }
            }
            controller.ports.sort((a, b) => a.number.compareTo(b.number));
          }
          merged.add(controller);
        }
        // 本次扫描未出现的控制器也保留，避免临时拔掉设备后丢失定制。
        for (final old in existing.values) {
          for (final port in old.ports) {
            port
              ..connected = false
              ..name = '';
          }
          merged.add(old);
        }
        _controllers = merged;
        _fillEmptyPorts();
      });
      _persistControllers();
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = '$error'.replaceFirst('Bad state: ', ''));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _fillEmptyPorts() {
    for (final controller in _controllers) {
      final numbers = controller.ports.map((port) => port.number).toSet();
      final highest =
          numbers.isEmpty ? 16 : numbers.reduce((a, b) => a > b ? a : b);
      final count = highest < 16 ? 16 : highest;
      for (var number = 1; number <= count; number++) {
        if (numbers.contains(number)) continue;
        controller.addPort(
          UsbPortMapping(
            number: number,
            name: '',
            enabled: false,
            connected: false,
          ),
        );
      }
      controller.ports.sort((a, b) => a.number.compareTo(b.number));
    }
  }

  /// 端口勾选/类型变化后立即写入应用数据区，重启后可恢复。
  void _persistControllers() {
    if (_controllers.isEmpty) return;
    UsbMappingStore.saveControllers(_controllers);
  }

  String _portKey(UsbControllerMapping controller, UsbPortMapping port) =>
      '${controller.pciId}#${port.number}';

  Set<String> _connectedPortKeys() {
    return {
      for (final controller in _controllers)
        for (final port in controller.ports)
          if (port.connected) _portKey(controller, port),
    };
  }

  Future<void> _identifyNewDevice() async {
    if (_identifying) {
      setState(() {
        _identifying = false;
        _identifyHint = '已停止监听';
      });
      return;
    }
    if (!UsbMappingService.canScan) return;

    setState(() {
      _identifying = true;
      _identifiedPort = null;
      _identifyHint = '请把 USB 设备插入要识别的端口，正在监听…';
    });

    try {
      final baseline = await UsbMappingService.quickDeviceSignatures();
      for (var i = 0; i < 45 && _identifying; i++) {
        await Future<void>.delayed(const Duration(seconds: 1));
        if (!mounted || !_identifying) return;
        final current = await UsbMappingService.quickDeviceSignatures();
        final changed = current.keys.any(
              (id) => !baseline.containsKey(id),
            ) ||
            current.entries.any(
              (entry) => baseline[entry.key] != entry.value,
            );
        if (!changed) continue;

        final before = _connectedPortKeys();
        setState(() => _identifyHint = '检测到新设备，正在读取端口…');
        await _scan();
        if (!mounted) return;
        final added = _connectedPortKeys().difference(before);
        setState(() {
          _identifying = false;
          _identifiedPort = added.isNotEmpty ? added.first : null;
          _identifyHint = added.isEmpty
              ? '检测到新设备，已刷新端口列表'
              : '已识别到端口 ${added.first.split('#').last}';
        });
        if (added.isNotEmpty) {
          showToast('识别到端口 ${added.first.split('#').last}');
        }
        return;
      }
      if (!mounted) return;
      setState(() {
        _identifying = false;
        _identifyHint = '监听结束，未检测到新设备';
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _identifying = false;
        _identifyHint = '识别失败：$error';
      });
    }
  }

  Future<void> _pickOutputDirectory() async {
    final selected = await FilePicker.platform.getDirectoryPath(
      dialogTitle: '选择 UTBMap.kext 输出目录',
    );
    if (selected == null || selected.isEmpty || !mounted) return;
    setState(() => _outputDirectory = selected);
  }

  Future<void> _addPort() async {
    if (_controllers.isEmpty && !UsbMappingService.canScan) {
      setState(() => _error = '没有可用控制器，请先扫描或手动添加控制器。');
      return;
    }

    final result = await showDialog<_AddPortResult>(
      context: context,
      builder: (_) => _AddPortDialog(controllers: _controllers),
    );
    if (result == null || !mounted) return;

    setState(() {
      _error = null;
      final controller = _controllers.firstWhere(
        (item) => item.key == result.controllerKey,
        orElse: () => _controllers.first,
      );
      controller.addPort(result.port);
    });
    _persistControllers();
  }

  Future<void> _generate() async {
    if (_generating) return;
    final enabled = _controllers.fold<int>(
      0,
      (sum, controller) => sum + controller.enabledPortCount,
    );
    if (enabled == 0) {
      setState(() => _error = '请至少勾选一个端口。');
      return;
    }

    var directory = _outputDirectory.trim();
    if (directory.isEmpty) {
      directory = widget.defaultOutputDirectory.trim();
      if (directory.isNotEmpty) {
        await Directory(directory).create(recursive: true);
        setState(() => _outputDirectory = directory);
      }
    }
    if (directory.isEmpty) {
      await _pickOutputDirectory();
      directory = _outputDirectory.trim();
      if (directory.isEmpty) return;
    }

    setState(() {
      _generating = true;
      _error = null;
    });

    try {
      final path = UsbMappingService.generateUtbMap(
        controllers: _controllers,
        outputDirectory: directory,
      );
      // 统一复制到应用数据区，避免临时目录或自定义目录被清理后丢失。
      final storedPath = UsbMappingStore.persistKext(path);
      UsbMappingStore.saveApplied(storedPath, controllers: _controllers);
      if (!mounted) return;
      if (widget.embedded) {
        setState(() => _generating = false);
        widget.onApplied?.call(storedPath);
        showToast('已生成 UTBMap.kext');
        return;
      }
      Navigator.of(context).pop(storedPath);
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = '$error'.replaceFirst('Bad state: ', ''));
    } finally {
      if (mounted) setState(() => _generating = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);
    final totalPorts = _controllers.fold<int>(
      0,
      (sum, controller) => sum + controller.ports.length,
    );
    final connectedPorts = _controllers.fold<int>(
      0,
      (sum, controller) =>
          sum + controller.ports.where((port) => port.connected).length,
    );

    final content = ConstrainedBox(
      constraints: widget.embedded
          ? const BoxConstraints()
          : const BoxConstraints(maxWidth: 920, maxHeight: 720),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.xl,
              AppSpacing.lg,
              AppSpacing.md,
              AppSpacing.md,
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.title,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        '扫描本机端口、显示空端口；可把设备插入不同端口识别。',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                if (!widget.embedded)
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded, size: 18),
                  ),
              ],
            ),
          ),
          Container(height: 1, color: palette.hairline),
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.xl,
              vertical: AppSpacing.sm + 2,
            ),
            child: Row(
              children: [
                OutlinedButton.icon(
                  onPressed: _loading ? null : _scan,
                  icon: _loading
                      ? const SizedBox(
                          width: 13,
                          height: 13,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.usb_rounded, size: 17),
                  label: const Text('扫描本机端口'),
                ),
                const SizedBox(width: AppSpacing.sm),
                OutlinedButton.icon(
                  onPressed: _addPort,
                  icon: const Icon(Icons.add_rounded, size: 17),
                  label: const Text('添加端口'),
                ),
                const SizedBox(width: AppSpacing.sm),
                OutlinedButton.icon(
                  onPressed: _loading ? null : _identifyNewDevice,
                  icon: _identifying
                      ? const SizedBox(
                          width: 13,
                          height: 13,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.usb_rounded, size: 17),
                  label: Text(_identifying ? '监听中…' : '识别新设备'),
                ),
                const Spacer(),
                Text(
                  '$connectedPorts 已连接 / $totalPorts 端口',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: Column(
              children: [
                if (_identifyHint != null)
                  Container(
                    width: double.infinity,
                    margin: const EdgeInsets.fromLTRB(
                      AppSpacing.xl,
                      0,
                      AppSpacing.xl,
                      AppSpacing.sm,
                    ),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: palette.soft(palette.info),
                      borderRadius: BorderRadius.circular(AppRadius.sm),
                    ),
                    child: Text(
                      _identifyHint!,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: palette.info,
                      ),
                    ),
                  ),
                Expanded(
                  child: _loading && _controllers.isEmpty
                      ? Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              ),
                              const SizedBox(height: AppSpacing.md),
                              Text(
                                '正在扫描 USB 控制器与端口…',
                                style: theme.textTheme.bodySmall,
                              ),
                              const SizedBox(height: 3),
                              Text(
                                '首次扫描约需 10–30 秒',
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        )
                      : _buildBody(context),
                ),
              ],
            ),
          ),
          Container(height: 1, color: palette.hairline),
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.xl,
              AppSpacing.md,
              AppSpacing.xl,
              AppSpacing.md,
            ),
            child: Row(
              children: [
                Icon(
                  Icons.folder_outlined,
                  size: 15,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Tooltip(
                    message: _outputDirectory.isEmpty
                        ? '尚未选择输出目录'
                        : _outputDirectory,
                    child: Text(
                      _outputDirectory.isEmpty
                          ? '输出目录：默认（生成时选择）'
                          : _outputDirectory,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: monoStyle(context, fontSize: 11).copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ),
                TextButton(
                  onPressed: _pickOutputDirectory,
                  child: const Text('选择目录'),
                ),
                const SizedBox(width: AppSpacing.sm),
                FilledButton.icon(
                  onPressed: _generating ? null : _generate,
                  icon: _generating
                      ? const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.build_rounded, size: 18),
                  label: const Text('生成 UTBMap.kext'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
    if (widget.embedded) return content;
    return Dialog(
      insetPadding: const EdgeInsets.all(AppSpacing.xl),
      child: content,
    );
  }

  Widget _buildBody(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);

    if (_controllers.isEmpty) {
      if (_error != null) {
        return SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpacing.xl),
          child: Column(
            children: [
              Icon(Icons.error_outline_rounded,
                  size: 28, color: palette.warning),
              const SizedBox(height: AppSpacing.sm),
              Text(
                _error!,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        );
      }

      return Center(
        child: Text(
          UsbMappingService.canScan
              ? '还没有端口信息，点击「扫描本机端口」或手动添加。'
              : '当前平台不支持扫描，请手动添加端口。',
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.xl,
        AppSpacing.sm,
        AppSpacing.xl,
        AppSpacing.lg,
      ),
      itemCount: _controllers.length,
      separatorBuilder: (_, __) => const SizedBox(height: AppSpacing.md),
      itemBuilder: (context, index) => _buildControllerCard(
        context,
        _controllers[index],
      ),
    );
  }

  Widget _buildControllerCard(
    BuildContext context,
    UsbControllerMapping controller,
  ) {
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);
    final scheme = theme.colorScheme;

    return Container(
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: palette.hairline),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.md + 2,
              vertical: AppSpacing.sm + 2,
            ),
            color: scheme.surfaceContainerHighest.withValues(
              alpha: palette.isDark ? 0.22 : 0.4,
            ),
            child: Row(
              children: [
                Icon(Icons.memory_rounded,
                    size: 15, color: palette.accentStrong),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    controller.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall?.copyWith(fontSize: 13),
                  ),
                ),
                Text(
                  controller.pciId.isEmpty ? '无 PCI 匹配键' : controller.pciId,
                  style: monoStyle(context, fontSize: 10.5).copyWith(
                    color: controller.pciId.isEmpty
                        ? palette.danger
                        : scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          for (var index = 0; index < controller.ports.length; index++) ...[
            if (index > 0)
              Divider(height: 1, thickness: 1, color: palette.hairline),
            _buildPortRow(context, controller, controller.ports[index]),
          ],
        ],
      ),
    );
  }

  Widget _buildPortRow(
    BuildContext context,
    UsbControllerMapping controller,
    UsbPortMapping port,
  ) {
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);

    final highlighted = _identifiedPort == _portKey(controller, port);
    return Container(
      color: highlighted ? palette.soft(palette.success) : null,
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.sm,
        vertical: 4,
      ),
      child: Row(
        children: [
          Checkbox(
            value: port.enabled,
            onChanged: (value) {
              setState(() => port.enabled = value ?? false);
              _persistControllers();
            },
          ),
          SizedBox(
            width: 62,
            child: Text(
              '端口 ${port.number.toString().padLeft(2, '0')}',
              style: monoStyle(context, fontSize: 11).copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(
              color: port.connected ? palette.success : palette.hairline,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              port.displayName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(
                color: port.connected
                    ? theme.colorScheme.onSurface
                    : theme.colorScheme.onSurfaceVariant,
                fontStyle: port.connected ? FontStyle.normal : FontStyle.italic,
              ),
            ),
          ),
          SizedBox(
            width: 176,
            child: DropdownButtonHideUnderline(
              child: DropdownButton<UsbConnectorType>(
                value: port.type,
                isDense: true,
                isExpanded: true,
                style: theme.textTheme.bodySmall,
                items: [
                  for (final type in UsbConnectorType.values)
                    DropdownMenuItem(
                      value: type,
                      child: Text(type.label, overflow: TextOverflow.ellipsis),
                    ),
                ],
                onChanged: (value) {
                  if (value == null) return;
                  setState(() => port.type = value);
                  _persistControllers();
                },
              ),
            ),
          ),
          IconButton(
            onPressed: () {
              setState(() => controller.ports.remove(port));
              _persistControllers();
            },
            tooltip: '删除端口',
            icon: Icon(
              Icons.remove_circle_outline_rounded,
              size: 17,
              color: palette.danger.withValues(alpha: 0.8),
            ),
          ),
        ],
      ),
    );
  }
}

/// 添加端口：选择控制器、端口号与连接器类型。
class _AddPortDialog extends StatefulWidget {
  const _AddPortDialog({required this.controllers});

  final List<UsbControllerMapping> controllers;

  @override
  State<_AddPortDialog> createState() => _AddPortDialogState();
}

class _AddPortDialogState extends State<_AddPortDialog> {
  late String _controllerKey =
      widget.controllers.isEmpty ? '' : widget.controllers.first.key;
  final TextEditingController _portController = TextEditingController();
  UsbConnectorType _type = UsbConnectorType.typeA;
  String? _error;

  @override
  void dispose() {
    _portController.dispose();
    super.dispose();
  }

  void _submit() {
    final number = int.tryParse(_portController.text.trim());
    if (number == null || number <= 0 || number > 255) {
      setState(() => _error = '请输入 1–255 的端口号');
      return;
    }
    if (_controllerKey.isEmpty) {
      setState(() => _error = '请先选择控制器');
      return;
    }

    Navigator.of(context).pop(_AddPortResult(
      controllerKey: _controllerKey,
      port: UsbPortMapping(number: number, name: '', type: _type),
    ));
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('添加端口'),
      content: SizedBox(
        width: 360,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            DropdownButtonFormField<String>(
              initialValue: _controllerKey,
              decoration: const InputDecoration(labelText: '控制器'),
              items: [
                for (final controller in widget.controllers)
                  DropdownMenuItem(
                    value: controller.key,
                    child: Text(
                      controller.name,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
              ],
              onChanged: (value) {
                if (value == null) return;
                setState(() => _controllerKey = value);
              },
            ),
            const SizedBox(height: AppSpacing.md),
            TextField(
              controller: _portController,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                labelText: '端口号',
                hintText: '例如 1、8、20',
                errorText: _error,
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            DropdownButtonFormField<UsbConnectorType>(
              initialValue: _type,
              decoration: const InputDecoration(labelText: '连接器类型'),
              items: [
                for (final type in UsbConnectorType.values)
                  DropdownMenuItem(value: type, child: Text(type.label)),
              ],
              onChanged: (value) {
                if (value == null) return;
                setState(() => _type = value);
              },
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        FilledButton(onPressed: _submit, child: const Text('添加')),
      ],
    );
  }
}

/// 内部结果类型，携带目标控制器。
class _AddPortResult {
  const _AddPortResult({required this.controllerKey, required this.port});

  final String controllerKey;
  final UsbPortMapping port;
}
