import 'package:flutter/material.dart';
import 'package:quickefi/pages/hardware/models/hardware_models.dart';
import 'package:quickefi/pages/hardware/widgets/hardware_shared.dart';
import 'package:quickefi/utils/app_design.dart';
import 'package:quickefi/utils/hardware/analysis/hardware_analysis.dart';

class BluetoothSection extends StatelessWidget {
  final Map<String, dynamic> rawInfo;
  final bool detailed;

  const BluetoothSection(this.rawInfo, {super.key, this.detailed = false});

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    final lines = bluetoothEntries(rawInfo).map((entry) {
      final color = entry.compatibility.level == CompatibilityLevel.supported
          ? null
          : entry.compatibility.colorFor(context);
      return HardwareDeviceBlock([
        Wrap(
          spacing: 18,
          runSpacing: 2,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            SelectableText(
              joinNonEmpty([
                entry.name,
                if (entry.deviceId.isNotEmpty) '设备ID: ${entry.deviceId}',
                entry.busType,
              ], '    '),
              style: TextStyle(fontSize: 13.5, height: 1.4, color: color),
            ),
            if (entry.supportedType.isNotEmpty)
              SelectableText(
                entry.supportedType,
                style: TextStyle(
                  color: palette.success,
                  fontSize: 12.5,
                ),
              ),
          ],
        ),
        if (detailed) HardwarePathLine(entry.rawDevice, color: color),
      ]);
    }).toList();
    if (lines.isEmpty) return const SizedBox.shrink();
    return HardwareSection(
      '蓝牙',
      lines,
      note: bluetoothCompatibility(rawInfo),
    );
  }
}
