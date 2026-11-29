import 'package:flutter/material.dart';
import 'package:rapidefi/pages/shared/widgets/title_card.dart';
import 'package:rapidefi/utils/app_design.dart';

class OutputWidget extends StatefulWidget {
  final ValueChanged onChanged;
  final String directoryPath;
  final Future<String> Function(String currentDirectory)? onPickDirectory;

  const OutputWidget(
      {super.key,
      required this.onChanged,
      required this.directoryPath,
      this.onPickDirectory});

  @override
  State<OutputWidget> createState() => _OutputWidgetState();
}

class _OutputWidgetState extends State<OutputWidget> {
  late String outputDirectory = widget.directoryPath;

  @override
  void didUpdateWidget(covariant OutputWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.directoryPath != widget.directoryPath) {
      outputDirectory = widget.directoryPath;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return TitleCard(
      title: "输出目录",
      content: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: SelectableText(
              outputDirectory,
              maxLines: 1,
              style: monoStyle(context, fontSize: 11).copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          const SizedBox(width: AppSpacing.md),
          OutlinedButton.icon(
            onPressed: _pickDirectory,
            icon: const Icon(Icons.folder_open_outlined, size: 16),
            label: const Text('选择文件夹'),
          ),
        ],
      ),
    );
  }

  Future<void> _pickDirectory() async {
    final picker = widget.onPickDirectory;
    if (picker == null) return;
    final selected = await picker(outputDirectory);
    if (!mounted || selected.isEmpty) return;
    setState(() => outputDirectory = selected);
    widget.onChanged.call(selected);
  }
}
