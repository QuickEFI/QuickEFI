import 'package:flutter/material.dart';
import 'package:quickefi/pages/shared/widgets/setting_controls.dart';
import 'package:quickefi/utils/app_design.dart';
import 'package:quickefi/utils/config/models/enums/processor_type_enum.dart';

class RenameCPUNameWidget extends StatefulWidget {
  const RenameCPUNameWidget({
    super.key,
    required this.onChanged,
    this.processorType = ProcessorType.none,
    this.cpuName,
  });

  final Function(ProcessorType, String?) onChanged;
  final ProcessorType processorType;
  final String? cpuName;

  @override
  State<RenameCPUNameWidget> createState() => _RenameCPUNameWidgetState();
}

class _RenameCPUNameWidgetState extends State<RenameCPUNameWidget> {
  late ProcessorType processorType = widget.processorType;
  late String? cpuName = widget.cpuName;
  late final TextEditingController _controller =
      TextEditingController(text: cpuName ?? '');

  @override
  void didUpdateWidget(covariant RenameCPUNameWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.processorType != widget.processorType ||
        oldWidget.cpuName != widget.cpuName) {
      processorType = widget.processorType;
      cpuName = widget.cpuName;
      if (_controller.text != (cpuName ?? '')) {
        _controller.text = cpuName ?? '';
      }
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final options = ProcessorType.values
        .where((element) => element != ProcessorType.none)
        .toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.md,
      children: [
        AppDropdownRow<ProcessorType>(
          title: 'CPU 名称类型',
          description: '选择后在「关于本机」里显示对应名称；不设置则显示 Windows 下的名称',
          value: processorType == ProcessorType.none ? null : processorType,
          items: options,
          labelBuilder: (item) => item.text.description,
          onChanged: (value) {
            final next = value ?? ProcessorType.none;
            setState(() {
              processorType = next;
              if (next == ProcessorType.none) {
                cpuName = '';
                _controller.text = '';
              }
            });
            widget.onChanged.call(processorType, cpuName);
          },
        ),
        AppTextFieldRow(
          title: '自定义 CPU 名称',
          description: '留空则显示 Windows 下读取到的 CPU 名称',
          controller: _controller,
          hint: '在此输入 CPU 名称',
          width: 220,
          onChanged: (value) {
            cpuName = value;
            widget.onChanged.call(processorType, cpuName);
          },
        ),
      ],
    );
  }
}
