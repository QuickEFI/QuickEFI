import 'package:flutter/material.dart';
import 'package:quickefi/pages/shared/widgets/setting_controls.dart';
import 'package:quickefi/pages/shared/widgets/title_card.dart';
import 'package:quickefi/utils/config/models/platform_info/pi_generic.dart';
import 'package:quickefi/utils/config/support/smbios_compatibility.dart';

class SMBiosWidget extends StatefulWidget {
  const SMBiosWidget({
    super.key,
    required this.platformInfoGenerics,
    this.onChanged,
    this.selectedChoice,
  });

  final List<PlatformInfoGeneric> platformInfoGenerics;
  final PlatformInfoGeneric? selectedChoice;
  final Function(PlatformInfoGeneric)? onChanged;

  @override
  State<SMBiosWidget> createState() => _SMBiosWidgetState();
}

class _SMBiosWidgetState extends State<SMBiosWidget> {
  late PlatformInfoGeneric selectedChoice = _resolveSelectedChoice();

  PlatformInfoGeneric _resolveSelectedChoice() {
    if (widget.platformInfoGenerics.isEmpty) return PlatformInfoGeneric();
    final selected = widget.selectedChoice;
    if (selected != null && selected.systemProductName.isNotEmpty) {
      return widget.platformInfoGenerics.firstWhere(
        (e) => e.systemProductName == selected.systemProductName,
        orElse: () => widget.platformInfoGenerics.first,
      );
    }
    return widget.platformInfoGenerics.first;
  }

  @override
  void didUpdateWidget(covariant SMBiosWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    final oldSelectedName = oldWidget.selectedChoice?.systemProductName;
    final newSelectedName = widget.selectedChoice?.systemProductName;
    final listChanged = oldWidget.platformInfoGenerics.length !=
            widget.platformInfoGenerics.length ||
        oldWidget.platformInfoGenerics
                .map((e) => e.systemProductName)
                .join('|') !=
            widget.platformInfoGenerics
                .map((e) => e.systemProductName)
                .join('|');
    final selectedChanged = oldSelectedName != newSelectedName;
    if (listChanged || selectedChanged) {
      selectedChoice = _resolveSelectedChoice();
    }
  }

  @override
  Widget build(BuildContext context) {
    return TitleCard(
      title: 'SMBIOS 机型设置',
      snippet: SMBIOSCompatibility.supportSummary(selectedChoice),
      content: AppDropdown<String>(
        width: 300,
        value: selectedChoice.systemProductName,
        items: [
          for (final e in widget.platformInfoGenerics) e.systemProductName,
        ],
        labelBuilder: (name) {
          final related = widget.platformInfoGenerics
              .where((e) => e.systemProductName == name)
              .firstOrNull
              ?.systemProductNameRelatedCPU;
          return related == null || related.isEmpty
              ? name
              : '$name - $related';
        },
        onChanged: (info) {
          if (info == null) return;
          final nextChoice = widget.platformInfoGenerics.firstWhere(
            (e) => e.systemProductName == info,
            orElse: () => selectedChoice,
          );
          setState(() => selectedChoice = nextChoice);
          widget.onChanged?.call(selectedChoice);
        },
      ),
    );
  }
}
