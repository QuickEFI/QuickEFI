import 'package:flutter/material.dart';
import 'package:quickefi/utils/hardware/analysis/hardware_compatibility.dart';
import 'package:quickefi/pages/hardware/models/hardware_models.dart';
import 'package:quickefi/utils/hardware/analysis/hardware_utils.dart';
import 'package:quickefi/pages/hardware/widgets/hardware_shared.dart';

class StorageSection extends StatelessWidget {
  final Map<String, dynamic> rawInfo;
  final bool detailed;

  const StorageSection(this.rawInfo, {super.key, this.detailed = false});

  @override
  Widget build(BuildContext context) {
    return Column(children: [
      HardwareSection('硬盘', _diskLines(context),
          note: diskCompatibility(rawInfo)),
      if (detailed) ...[
        const SizedBox(height: 6),
        _storageSection(context),
      ],
    ]);
  }

  List<Widget> _diskLines(BuildContext context) {
    final unsupportedIds = unsupportedDiskControllerIds(rawInfo);
    return safeList(rawInfo['Disk']).map((item) {
      final disk = safeMap(item);
      final cap = fmtDiskCap(disk);
      final color = isUnsupportedDisk(disk, unsupportedIds)
          ? CompatibilityNote.unsupported('').colorFor(context)
          : null;
      return HardwareLine([
        safeStr(disk['Model']),
        '类型: ${safeStr(disk['MediaType'], fallback: 'Unknown')}',
        if (cap.isNotEmpty) '容量: $cap',
        '接口: ${safeStr(disk['BusType'])}',
      ], color: color);
    }).toList();
  }

  Widget _storageSection(BuildContext context) {
    final lines = storageControllerEntries(rawInfo).map((entry) {
      final color = entry.compatibility.level == CompatibilityLevel.supported
          ? null
          : entry.compatibility.colorFor(context);
      return HardwareDeviceBlock([
        HardwareLine([entry.name, '设备ID: ${entry.deviceId}'], color: color),
        HardwarePathLine(entry.rawDevice, color: color),
      ]);
    }).toList();
    if (lines.isEmpty) return const SizedBox.shrink();
    return HardwareSection('存储\n控制器', lines,
        note: storageCompatibility(rawInfo));
  }
}
