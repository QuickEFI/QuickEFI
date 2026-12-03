import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:quickefi/pages/history/model/history_model.dart';
import 'package:quickefi/pages/shared/widgets/app_ui.dart';
import 'package:quickefi/utils/app_design.dart';
import 'package:quickefi/utils/config/config_model.dart';
import 'package:quickefi/utils/config/models/enums/config_enums.dart';
import 'package:quickefi/utils/hardware/hardware_info.dart';

const List<MapEntry<String, String>> _driverStatusOptions = [
  MapEntry('ok', '正常'),
  MapEntry('partial', '部分可用'),
  MapEntry('none', '未驱动'),
  MapEntry('unused', '未使用'),
];

/// 收集上传前需要用户确认的设备驱动状态、备注与真实性声明。
class EfiUploadDialog extends StatefulWidget {
  const EfiUploadDialog({
    super.key,
    required this.config,
    required this.history,
  });

  final ConfigModel config;
  final HistoryModel history;

  @override
  State<EfiUploadDialog> createState() => _EfiUploadDialogState();
}

class _EfiUploadDialogState extends State<EfiUploadDialog> {
  final Map<String, String> _statuses = {};
  final TextEditingController _notes = TextEditingController();
  bool _agree = false;

  Map<String, dynamic>? get _raw => HardwareInfo.rawInfo;

  @override
  void initState() {
    super.initState();
    for (final name in [
      ..._deviceNames('GPU'),
      ..._deviceNames('Audio'),
      ..._deviceNames('Network'),
    ]) {
      _statuses[name] = 'ok';
    }
  }

  @override
  void dispose() {
    _notes.dispose();
    super.dispose();
  }

  List<String> _deviceNames(String section) {
    final value = _raw?[section];
    if (value is Map) {
      return value.keys.map((key) => key.toString()).where((name) {
        return name.trim().isNotEmpty;
      }).toList();
    }
    return const [];
  }

  Map<String, dynamic>? get _motherboard {
    final value = _raw?['Motherboard'];
    return value is Map ? Map<String, dynamic>.from(value) : null;
  }

  String get _boardModel {
    final board = _motherboard;
    for (final key in const ['Model', 'Product', 'Name']) {
      final value = board?[key]?.toString().trim() ?? '';
      if (value.isNotEmpty) return value;
    }
    return widget.history.smbios;
  }

  String get _vendor => _motherboard?['Manufacturer']?.toString().trim() ?? '';

  String get _chipset {
    final chipset = _motherboard?['Chipset']?.toString().trim() ?? '';
    if (chipset.isNotEmpty) return chipset;
    final match = RegExp(r'[ZXBHAQ]\d{2,3}[A-Z]?', caseSensitive: false)
        .firstMatch(_boardModel);
    return match?.group(0)?.toUpperCase() ?? '';
  }

  String get _cpuName {
    final value = _raw?['CPU'];
    if (value is Map && value.isNotEmpty) {
      return value.keys.first.toString();
    }
    return widget.config.cpuType == CpuType.amd ? 'AMD' : 'Intel';
  }

  String get _platform =>
      widget.config.cpuType == CpuType.amd ? 'AMD' : 'Intel';

  String get _osVersion => 'macOS ${widget.config.darwinMajorVersion}';

  List<String> get _gpuNames => _deviceNames('GPU');

  String get _igpu => _gpuNames
      .firstWhere(
        (name) => name.toLowerCase().contains('intel'),
        orElse: () => '',
      )
      .trim();

  String get _dgpu => _gpuNames
      .firstWhere(
        (name) => !name.toLowerCase().contains('intel'),
        orElse: () => '',
      )
      .trim();

  String get _audio => _deviceNames('Audio').join(' / ');

  String get _network => _deviceNames('Network').join(' / ');

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AlertDialog(
      title: const Text('上传 EFI 到社区'),
      content: SizedBox(
        width: 620,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '将上传 EFI 压缩包（含 config.plist）与整机硬件信息。'
                '管理员审核通过后会写入主板配置库，供其他人参考。',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                  height: 1.6,
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              _hardwareSummary(theme),
              if (_statuses.isNotEmpty) ...[
                const SizedBox(height: AppSpacing.md),
                const AppSectionLabel('设备驱动情况'),
                for (final section in const ['GPU', 'Audio', 'Network'])
                  ..._deviceSection(theme, section),
              ] else ...[
                const SizedBox(height: AppSpacing.sm),
                Text(
                  '未读取到硬件报告。请先在「硬件信息」页扫描，或仍可直接上传 EFI。',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
              const SizedBox(height: AppSpacing.md),
              TextField(
                controller: _notes,
                maxLines: 3,
                maxLength: 1000,
                decoration: const InputDecoration(
                  labelText: '备注（可选）',
                  hintText: '例如：睡眠正常、蓝牙需冷启动、独显屏蔽',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
              ),
              CheckboxListTile(
                value: _agree,
                onChanged: (value) => setState(() => _agree = value ?? false),
                controlAffinity: ListTileControlAffinity.leading,
                contentPadding: EdgeInsets.zero,
                dense: true,
                title: const Text('我确保上述信息真实，上传后管理员可以审核'),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        FilledButton.icon(
          onPressed: _agree
              ? () => Navigator.of(context).pop(
                    EfiUploadRequest(
                      notes: _notes.text.trim(),
                      deviceStatus: jsonEncode(_statuses),
                      boardModel: _boardModel,
                      vendor: _vendor,
                      chipset: _chipset,
                      cpu: _cpuName,
                      platform: _platform,
                      osVersion: _osVersion,
                      igpu: _igpu,
                      dgpu: _dgpu,
                      audio: _audio,
                      network: _network,
                      generation: widget.history.platform,
                      hardwareReport: HardwareInfo.rawReport ?? '',
                    ),
                  )
              : null,
          icon: const Icon(Icons.cloud_upload_rounded, size: 17),
          label: const Text('生成并上传'),
        ),
      ],
    );
  }

  Widget _hardwareSummary(ThemeData theme) {
    final rows = <MapEntry<String, String>>[
      if (_boardModel.isNotEmpty) MapEntry('主板', _boardModel),
      if (_chipset.isNotEmpty) MapEntry('芯片组', _chipset),
      if (_cpuName.isNotEmpty) MapEntry('CPU', _cpuName),
      if (_igpu.isNotEmpty) MapEntry('核显', _igpu),
      if (_dgpu.isNotEmpty) MapEntry('独显', _dgpu),
      if (_audio.isNotEmpty) MapEntry('声卡', _audio),
      if (_network.isNotEmpty) MapEntry('网卡', _network),
    ];
    if (rows.isEmpty) return const SizedBox.shrink();
    return Wrap(
      spacing: AppSpacing.sm,
      runSpacing: 4,
      children: [
        for (final row in rows)
          AppPill(
            '${row.key}：${row.value}',
            tone: AppTone.neutral,
          ),
      ],
    );
  }

  List<Widget> _deviceSection(ThemeData theme, String section) {
    final names = _deviceNames(section);
    if (names.isEmpty) return const [];
    final label = switch (section) {
      'GPU' => '显卡',
      'Audio' => '声卡',
      'Network' => '网卡',
      _ => section,
    };
    return [
      Padding(
        padding: const EdgeInsets.only(top: AppSpacing.sm, bottom: 4),
        child: Text(
          label,
          style: theme.textTheme.labelMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ),
      for (final name in names)
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall,
                ),
              ),
              SizedBox(
                width: 150,
                child: DropdownButtonFormField<String>(
                  initialValue: _statuses[name] ?? 'ok',
                  isDense: true,
                  decoration: const InputDecoration(
                    isDense: true,
                    border: OutlineInputBorder(),
                  ),
                  items: [
                    for (final option in _driverStatusOptions)
                      DropdownMenuItem(
                        value: option.key,
                        child: Text(option.value),
                      ),
                  ],
                  onChanged: (value) => setState(
                    () => _statuses[name] = value ?? 'ok',
                  ),
                ),
              ),
            ],
          ),
        ),
    ];
  }
}

class EfiUploadRequest {
  const EfiUploadRequest({
    required this.notes,
    required this.deviceStatus,
    required this.boardModel,
    required this.vendor,
    required this.chipset,
    required this.cpu,
    required this.platform,
    required this.osVersion,
    required this.igpu,
    required this.dgpu,
    required this.audio,
    required this.network,
    required this.generation,
    required this.hardwareReport,
  });

  final String notes;
  final String deviceStatus;
  final String boardModel;
  final String vendor;
  final String chipset;
  final String cpu;
  final String platform;
  final String osVersion;
  final String igpu;
  final String dgpu;
  final String audio;
  final String network;
  final String generation;
  final String hardwareReport;
}
