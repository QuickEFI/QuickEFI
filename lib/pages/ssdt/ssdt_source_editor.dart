import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:quickefi/pages/shared/widgets/app_ui.dart';
import 'package:quickefi/utils/app_design.dart';
import 'package:quickefi/utils/hardware/ssdt/ssdt_edit_service.dart';

class SsdtSourceEditor extends StatefulWidget {
  const SsdtSourceEditor({
    super.key,
    required this.title,
    required this.source,
  });

  final String title;
  final String source;

  static Future<String?> show(
    BuildContext context, {
    required String title,
    required String source,
  }) {
    return showDialog<String>(
      context: context,
      builder: (_) => SsdtSourceEditor(title: title, source: source),
    );
  }

  @override
  State<SsdtSourceEditor> createState() => _SsdtSourceEditorState();
}

class _SsdtSourceEditorState extends State<SsdtSourceEditor> {
  late final TextEditingController _controller =
      TextEditingController(text: widget.source);
  final FocusNode _focusNode = FocusNode();

  @override
  void dispose() {
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _insert(String text) {
    final selection = _controller.selection;
    final start = selection.isValid ? selection.start : _controller.text.length;
    final end = selection.isValid ? selection.end : start;
    final next = _controller.text.replaceRange(start, end, text);
    _controller.value = TextEditingValue(
      text: next,
      selection: TextSelection.collapsed(offset: start + text.length),
    );
    _focusNode.requestFocus();
  }

  Future<void> _pickPciDevice() async {
    final device = await showDialog<SsdtPciDevice>(
      context: context,
      builder: (_) => const _PciDevicePicker(),
    );
    if (device == null) return;
    final path = device.displayPath;
    if (path.isEmpty) return;
    _insert(path);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);

    return Dialog(
      insetPadding: const EdgeInsets.all(AppSpacing.xl),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1040, maxHeight: 780),
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.lg,
                AppSpacing.md,
                AppSpacing.sm,
                AppSpacing.sm,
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
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          '编辑反编译后的 DSL 源码，保存时用 iasl 重新编译为 .aml',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  PopupMenuButton<String>(
                    tooltip: '插入内置模板',
                    onSelected: (name) {
                      final template = SsdtEditService.templates[name];
                      if (template != null) _insert(template);
                    },
                    itemBuilder: (context) => [
                      for (final name in SsdtEditService.templates.keys)
                        PopupMenuItem(value: name, child: Text(name)),
                    ],
                    child: const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 8),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.dashboard_customize_outlined, size: 16),
                          SizedBox(width: 4),
                          Text('内置模板'),
                          Icon(Icons.arrow_drop_down, size: 16),
                        ],
                      ),
                    ),
                  ),
                  TextButton.icon(
                    onPressed: _pickPciDevice,
                    icon: const Icon(Icons.account_tree_outlined, size: 16),
                    label: const Text('插入设备路径'),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded, size: 18),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.md),
                child: TextField(
                  controller: _controller,
                  focusNode: _focusNode,
                  maxLines: null,
                  expands: true,
                  textAlignVertical: TextAlignVertical.top,
                  style: monoStyle(context, fontSize: 12.5),
                  inputFormatters: [
                    FilteringTextInputFormatter.deny(RegExp(r'\t')),
                  ],
                  decoration: InputDecoration(
                    filled: true,
                    fillColor: theme.colorScheme.surfaceContainerLowest,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(AppRadius.sm),
                      borderSide: BorderSide(color: palette.hairline),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(AppRadius.sm),
                      borderSide: BorderSide(color: palette.hairline),
                    ),
                    contentPadding: const EdgeInsets.all(12),
                    hintText: 'DefinitionBlock ("", "SSDT", ...)',
                  ),
                ),
              ),
            ),
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Row(
                children: [
                  const InfoDot(
                    message: '保存后会写入输出目录并加入 ACPI → Add。设备路径可从本机硬件中选择，'
                        '支持按显卡/网卡/存储/USB/音频过滤。',
                    size: 13,
                  ),
                  const Spacer(),
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('取消'),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  FilledButton.icon(
                    onPressed: () =>
                        Navigator.of(context).pop(_controller.text),
                    icon: const Icon(Icons.build_rounded, size: 17),
                    label: const Text('编译并保存'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PciDevicePicker extends StatefulWidget {
  const _PciDevicePicker();

  @override
  State<_PciDevicePicker> createState() => _PciDevicePickerState();
}

class _PciDevicePickerState extends State<_PciDevicePicker> {
  late final List<SsdtPciDevice> _devices = SsdtEditService.pciDevices();
  String _filter = '全部';

  @override
  Widget build(BuildContext context) {
    final types = ['全部', ...{for (final device in _devices) device.type}];
    final visible = _filter == '全部'
        ? _devices
        : _devices.where((device) => device.type == _filter).toList();

    return AlertDialog(
      title: const Text('选择当前系统 PCI 设备'),
      content: SizedBox(
        width: 720,
        height: 480,
        child: Column(
          children: [
            Row(
              children: [
                const Text('类型过滤：'),
                const SizedBox(width: 8),
                DropdownButton<String>(
                  value: _filter,
                  items: [
                    for (final type in types)
                      DropdownMenuItem(value: type, child: Text(type)),
                  ],
                  onChanged: (value) =>
                      setState(() => _filter = value ?? '全部'),
                ),
                const Spacer(),
                Text(
                  '${visible.length} 个设备',
                  style: Theme.of(context).textTheme.labelSmall,
                ),
              ],
            ),
            const SizedBox(height: 8),
            Expanded(
              child: visible.isEmpty
                  ? const Center(child: Text('未读取到硬件信息，请先在硬件信息页扫描'))
                  : ListView.separated(
                      itemCount: visible.length,
                      separatorBuilder: (_, __) => const Divider(height: 1),
                      itemBuilder: (context, index) {
                        final device = visible[index];
                        return ListTile(
                          dense: true,
                          title: Text(
                            device.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          subtitle: Text(
                            device.displayPath,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: monoStyle(context, fontSize: 10.5),
                          ),
                          trailing: AppPill(device.type, tone: AppTone.neutral),
                          onTap: () => Navigator.of(context).pop(device),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
