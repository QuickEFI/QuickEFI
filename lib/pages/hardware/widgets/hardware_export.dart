import 'package:quickefi/pages/hardware/hardware_usage_sampler.dart';
import 'package:quickefi/pages/hardware/widgets/gpu_display_name.dart';
import 'package:quickefi/utils/hardware/analysis/hardware_analysis.dart';

/// 把硬件信息拼成可直接粘贴 / 保存的纯文本，字段与仪表盘一致。
String buildHardwareText(
  Map<String, dynamic> data, {
  HardwareUsage? usage,
}) {
  final buffer = StringBuffer('QuickEFI 硬件信息\n');
  final system = safeMap(data['System']);
  final board = safeMap(data['Motherboard']);
  final bios = safeMap(data['BIOS']);

  void line(String label, String value) {
    final text = value.trim();
    if (text.isEmpty) return;
    buffer.writeln('$label：$text');
  }

  line(
    '系统',
    _joinDot([
      safeStr(system['Caption'], fallback: '未知系统'),
      safeStr(system['BuildNumber']).isEmpty
          ? ''
          : 'Build ${safeStr(system['BuildNumber'])}',
      safeStr(system['OSArchitecture']).isEmpty
          ? ''
          : '${safeStr(system['OSArchitecture'])} 位',
    ]),
  );
  line('主机', safeStr(system['CSName']));
  line(
    '主板',
    _joinDot([
      safeStr(board['Manufacturer']),
      safeStr(board['Product'], fallback: safeStr(board['Model'])),
    ]),
  );
  line(
    'BIOS',
    _joinDot([
      safeStr(bios['Version'], fallback: safeStr(bios['Name'])),
      safeStr(bios['Release Date']),
      safeStr(bios['Firmware Type']),
    ]),
  );

  final cpu = safeList(data['CPU']).isEmpty
      ? <String, dynamic>{}
      : safeMap(safeList(data['CPU']).first);
  final cores = _intValue(cpu['NumberOfCores']);
  final threads = _intValue(cpu['NumberOfLogicalProcessors']);
  final clock = _intValue(cpu['MaxClockSpeed']);
  line(
    '处理器',
    _joinDot([
      safeStr(cpu['Name'], fallback: '未知处理器'),
      cores > 0 ? '$cores 核 / $threads 线程' : '',
      clock > 0 ? _formatClock(clock) : '',
      safeStr(cpu['SocketDesignation']),
      safeStr(cpu['Codename']),
      _noteText(cpuCompatibility(data)),
    ]),
  );

  final modules = safeList(data['Memory']);
  if (modules.isNotEmpty) {
    final total = modules.fold<int>(
      0,
      (sum, item) => sum + _intValue(safeMap(item)['Capacity']),
    );
    final first = safeMap(modules.first);
    final type = memType(first['SMBIOSMemoryType'] ?? first['MemoryType']);
    line(
      '内存',
      _joinDot([
        fmtMem(total),
        '${modules.length} 条',
        type == 'Unknown' ? '' : type,
        _memorySpeed(first).isEmpty ? '' : '${_memorySpeed(first)} MHz',
      ]),
    );
    for (var i = 0; i < modules.length; i++) {
      final module = safeMap(modules[i]);
      buffer.writeln(
        '  · ${safeStr(module['DeviceLocator'], fallback: '内存 ${i + 1}')}'
        ' ${fmtMem(_intValue(module['Capacity']))}',
      );
    }
  }

  final gpus = _gpuEntries(data);
  _multiLine(
    buffer,
    '显卡',
    [
      for (final gpu in gpus)
        _joinDot([
          gpu['name'] as String,
          safeStr(gpu['type']).isEmpty ? '' : '（${gpu['type']}）',
          safeStr(gpu['id']),
          _noteText(gpu['note'] as CompatibilityNote?),
        ]),
    ],
  );

  final disks = safeList(data['Disk']);
  _multiLine(
    buffer,
    '存储',
    [
      for (final disk in disks.map(safeMap))
        _joinDot([
          safeStr(disk['Model'], fallback: '未知硬盘'),
          '（${_joinDot([
            safeStr(disk['BusType']),
            safeStr(disk['MediaType']),
            fmtDiskCap(disk),
          ])}）',
        ]),
    ],
  );

  _multiLine(
    buffer,
    '网络',
    [
      for (final entry in networkEntries(data))
        _joinDot([
          entry.name,
          entry.displayType,
          entry.kext,
          entry.deviceId,
          _noteText(entry.compatibility),
        ]),
    ],
  );

  _multiLine(
    buffer,
    '音频',
    [
      for (final entry in audioEntries(data))
        _joinDot([
          entry.name,
          entry.model.isEmpty ? '' : 'Codec ${entry.model}',
          entry.deviceId,
          _noteText(audioEntryCompatibility(entry)),
        ]),
    ],
  );

  _multiLine(
    buffer,
    '蓝牙',
    [
      for (final entry in bluetoothEntries(data))
        _joinDot([
          entry.name,
          entry.busType,
          entry.deviceId,
          _noteText(entry.compatibility),
        ]),
    ],
  );

  final monitors = hardwareDevices(data['Monitor']).toList();
  _multiLine(
    buffer,
    '显示器',
    [
      for (final monitor in monitors)
        _joinDot([
          monitor.key,
          safeStr(safeMap(monitor.value)['Resolution']),
          safeStr(safeMap(monitor.value)['Connector Type']),
        ]),
    ],
  );

  _multiLine(
    buffer,
    '其他设备',
    [
      for (final device in otherDeviceEntries(data))
        _joinDot([
          device.name,
          device.kind.label,
          device.busType,
          device.deviceId,
          _noteText(device.note),
        ]),
    ],
  );

  final biosSettings = <String>[
    for (final item in _biosItems(bios))
      if (item.known) '${item.label} ${item.labelValue}${item.ok ? '' : '（需调整）'}',
  ];
  if (biosSettings.isNotEmpty) line('BIOS 设置', biosSettings.join('  ·  '));

  final usageText = _usageText(usage);
  if (usageText.isNotEmpty) line('当前使用率', usageText);

  buffer.writeln('由 QuickEFI 生成');
  return buffer.toString().trimRight();
}

String _usageText(HardwareUsage? usage) {
  if (usage == null) return '';
  String percent(double? value) =>
      value == null ? '' : '${(value * 100).round()}%';
  return _joinDot([
    percent(usage.cpu).isEmpty ? '' : 'CPU ${percent(usage.cpu)}',
    percent(usage.memory).isEmpty ? '' : '内存 ${percent(usage.memory)}',
    percent(usage.disk).isEmpty ? '' : '硬盘 ${percent(usage.disk)}',
    percent(usage.gpu).isEmpty ? '' : '显卡 ${percent(usage.gpu)}',
  ]);
}

List<Map<String, dynamic>> _gpuEntries(Map<String, dynamic> data) {
  final raw = data['GPU'];
  final entries = <MapEntry<String, Map<String, dynamic>>>[];
  if (raw is Map) {
    for (final entry in hardwareDevices(raw)) {
      entries.add(MapEntry(entry.key, safeMap(entry.value)));
    }
  } else if (raw is List) {
    for (final item in raw) {
      final gpu = safeMap(item);
      if (gpu.isEmpty) continue;
      entries.add(MapEntry(safeStr(gpu['Name'], fallback: '未知显卡'), gpu));
    }
  }
  return [
    for (final entry in entries)
      <String, dynamic>{
        'name': hardwareGpuDisplayName(entry.key, entry.value),
        'type': safeStr(entry.value['Device Type']),
        'id': safeStr(entry.value['Device ID']),
        'note': gpuEntryCompatibility(data, entry.key, entry.value),
      },
  ];
}

class _BiosItem {
  const _BiosItem(this.label, this.rawValue, {required this.goodWhen});

  final String label;
  final Object? rawValue;
  final bool goodWhen;

  String get labelValue {
    final value = _biosBool(rawValue);
    if (value == null) return '未知';
    return value ? '开' : '关';
  }

  bool get known => _biosBool(rawValue) != null;

  bool get ok {
    final value = _biosBool(rawValue);
    return value != null && value == goodWhen;
  }
}

List<_BiosItem> _biosItems(Map<String, dynamic> bios) {
  return [
    _BiosItem('安全启动', bios['Secure Boot'], goodWhen: false),
    _BiosItem('CSM', bios['CSM'], goodWhen: false),
    _BiosItem('AHCI', bios['AHCI'], goodWhen: true),
    _BiosItem('Resizable BAR', bios['Resizable BAR'], goodWhen: false),
    _BiosItem('Above 4G', bios['Above 4G Decoding'], goodWhen: true),
  ];
}

String _noteText(CompatibilityNote? note) {
  if (note == null) return '';
  final first = note.text.split('\n').first.trim();
  final detail = note.detailText.trim();
  if (detail.isEmpty || detail == first) return first;
  return '$first（$detail）';
}

/// 同类多设备：第一行带标签，后续行缩进对齐，便于粘贴后阅读。
void _multiLine(
  StringBuffer buffer,
  String label,
  List<String> items,
) {
  final visible = items.where((item) => item.trim().isNotEmpty).toList();
  if (visible.isEmpty) return;
  for (var i = 0; i < visible.length; i++) {
    buffer.writeln(i == 0 ? '$label：${visible[i]}' : '    ${visible[i]}');
  }
}

String _joinDot(List<String> parts) {
  return parts.where((item) => item.trim().isNotEmpty).join('  ·  ');
}

String _formatClock(int mhz) {
  if (mhz >= 1000) return '${(mhz / 1000).toStringAsFixed(2)} GHz';
  return '$mhz MHz';
}

String _memorySpeed(Map<String, dynamic> module) {
  return safeStr(
    module['Speed'],
    fallback: safeStr(module['ConfiguredClockSpeed']),
  );
}

bool? _biosBool(Object? value) {
  if (value is bool) return value;
  final text = value?.toString().trim().toLowerCase() ?? '';
  if (text == 'true' || text == 'enabled' || text == 'on' || text == '开') {
    return true;
  }
  if (text == 'false' || text == 'disabled' || text == 'off' || text == '关') {
    return false;
  }
  return null;
}

int _intValue(Object? value) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  return int.tryParse(value?.toString() ?? '') ?? 0;
}
