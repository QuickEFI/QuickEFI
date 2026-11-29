import 'package:flutter/material.dart';
import 'package:rapidefi/pages/hardware/models/hardware_models.dart';
import 'package:rapidefi/pages/hardware/widgets/underline_copytext.dart';
import 'package:rapidefi/utils/app_design.dart';

class HardwareLine extends StatelessWidget {
  final List<String> items;
  final double spacing;
  final Color? color;

  const HardwareLine(this.items, {super.key, this.spacing = 15, this.color});

  @override
  Widget build(BuildContext context) {
    final visible = items.where((i) => i.trim().isNotEmpty).toList();
    if (visible.isEmpty) return const SizedBox.shrink();
    final colors = hardwareThemeColors(context);
    final sep = spacing <= 10 ? '  ' : '    ';
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 1),
      child: Text(visible.join(sep),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 13.5,
            height: 1.45,
            color: color ?? colors.textColor,
            fontFeatures: const [FontFeature.tabularFigures()],
          )),
    );
  }
}

class HardwareCopy extends StatelessWidget {
  final String label;
  final String value;
  final int max;
  final Color? color;

  const HardwareCopy(this.label, this.value,
      {super.key, this.max = 120, this.color});

  @override
  Widget build(BuildContext context) {
    if (value.isEmpty) return const SizedBox.shrink();
    final colors = hardwareThemeColors(context);
    final display =
        value.length > max ? '${value.substring(0, max)}...' : value;
    return Wrap(
        spacing: 6,
        runSpacing: 2,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          SelectableText(label,
              style: TextStyle(
                fontSize: 13,
                height: 1.45,
                color: color ?? colors.noteColor,
              )),
          UnderlineCopyText(
            text: display,
            copyText: value,
            style: TextStyle(
              fontSize: 13,
              height: 1.45,
              color: color ?? colors.textColor,
            ),
            underlineGap: 1,
            underlineHeight: 1,
            underlineExtraWidth: 8,
          ),
        ]);
  }
}

class HardwareHeaderCard extends StatelessWidget {
  final List<String> items;

  const HardwareHeaderCard(this.items, {super.key});

  @override
  Widget build(BuildContext context) {
    final values = items.where((i) => i.trim().isNotEmpty).toList();
    if (values.isEmpty) return const SizedBox.shrink();
    final colors = hardwareThemeColors(context);
    final scheme = Theme.of(context).colorScheme;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.lg,
        vertical: AppSpacing.md,
      ),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            scheme.primary.withValues(alpha: 0.08),
            scheme.primary.withValues(alpha: 0.02),
          ],
        ),
        border: Border.all(color: colors.borderColor),
        borderRadius: BorderRadius.circular(AppRadius.md),
      ),
      child: Column(
          children: values
              .map((i) => Text(i,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 13.5,
                    height: 1.5,
                    fontWeight: FontWeight.w500,
                    color: colors.textColor,
                  )))
              .toList()),
    );
  }
}

class HardwareDeviceBlock extends StatelessWidget {
  final List<Widget> children;
  const HardwareDeviceBlock(this.children, {super.key});

  @override
  Widget build(BuildContext context) {
    final visible = children.where((c) => c is! SizedBox).toList();
    if (visible.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Column(
          crossAxisAlignment: CrossAxisAlignment.start, children: visible),
    );
  }
}

class HardwarePathLine extends StatelessWidget {
  final Map<String, dynamic> device;
  final Color? color;

  const HardwarePathLine(this.device, {super.key, this.color});

  @override
  Widget build(BuildContext context) {
    final acpiPath = device['ACPI Path']?.toString() ?? '';
    final pciPath = device['PCI Path']?.toString() ?? '';
    final children = <Widget>[
      if (acpiPath.trim().isNotEmpty)
        HardwareCopy('ACPI Path:', acpiPath, max: 80, color: color),
      if (pciPath.trim().isNotEmpty)
        HardwareCopy('PCI Path:', pciPath, max: 90, color: color),
    ];
    if (children.isEmpty) return const SizedBox.shrink();
    return Wrap(spacing: 14, runSpacing: 2, children: children);
  }
}

class HardwareSection extends StatelessWidget {
  final String title;
  final List<Widget> content;
  final CompatibilityNote? note;
  final Widget? trailing;

  const HardwareSection(this.title, this.content,
      {super.key, this.note, this.trailing});

  @override
  Widget build(BuildContext context) {
    final visible = content.where((c) => c is! SizedBox).toList();
    if (visible.isEmpty) return const SizedBox.shrink();
    final colors = hardwareThemeColors(context);
    final noteColor = note?.colorFor(context);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.md + 2,
        AppSpacing.md,
        AppSpacing.md + 2,
        AppSpacing.md,
      ),
      decoration: BoxDecoration(
          color: colors.cardColor,
          border: Border.all(color: colors.borderColor),
          borderRadius: BorderRadius.circular(AppRadius.md)),
      child: IntrinsicHeight(
        child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
          SizedBox(
            width: 76,
            child: Align(
              alignment: Alignment.centerLeft,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    _sectionIcon(title),
                    size: 16,
                    color: colors.highlightColor,
                  ),
                  const SizedBox(height: 5),
                  Text(
                    title,
                    textAlign: TextAlign.left,
                    style: TextStyle(
                      color: colors.textColor,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      height: 1.3,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Align(
              alignment: Alignment.centerLeft,
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: visible),
            ),
          ),
          if (note != null || trailing != null)
            Container(
              width: 200,
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.md + 2,
                2,
                0,
                2,
              ),
              decoration: BoxDecoration(
                  border:
                      Border(left: BorderSide(color: colors.borderColor))),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (note != null)
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Container(
                            width: 6,
                            height: 6,
                            decoration: BoxDecoration(
                              color: noteColor,
                              shape: BoxShape.circle,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            note!.text,
                            style: TextStyle(
                                fontSize: 12,
                                height: 1.4,
                                color: noteColor,
                                fontWeight: FontWeight.w600),
                          ),
                        ),
                      ],
                    ),
                  if (trailing != null) ...[
                    const SizedBox(height: 6),
                    trailing!,
                  ],
                ],
              ),
            ),
        ]),
      ),
    );
  }

  IconData _sectionIcon(String title) {
    if (title.contains('CPU')) return Icons.memory_rounded;
    if (title.contains('主板')) return Icons.developer_board_rounded;
    if (title.contains('内存')) return Icons.dns_rounded;
    if (title.contains('显卡')) return Icons.display_settings_rounded;
    if (title.contains('显示器')) return Icons.monitor_rounded;
    if (title.contains('硬盘') || title.contains('存储')) {
      return Icons.storage_rounded;
    }
    if (title.contains('网卡')) return Icons.lan_outlined;
    if (title.contains('声卡')) return Icons.graphic_eq_rounded;
    if (title.contains('蓝牙')) return Icons.bluetooth_rounded;
    if (title.contains('输入')) return Icons.keyboard_rounded;
    if (title.contains('SD')) return Icons.sd_card_rounded;
    return Icons.info_outline_rounded;
  }
}
