import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:quickefi/utils/hardware/hardware_info.dart';
import 'package:quickefi/utils/usb/usb_mapping_models.dart';

/// 扫描本机 USB 控制器与端口，并生成 UTBMap.kext。
///
/// 端口发现依赖 Windows PnP 属性（LocationInformation / Parent），
/// 只能看到当前插有设备的端口；空端口可在界面里手动添加。
class UsbMappingService {
  const UsbMappingService._();

  static const String _scanScript = r'''
$ErrorActionPreference = 'SilentlyContinue'
$devices = @(Get-PnpDevice -PresentOnly | Where-Object { $_.InstanceId -like 'USB\*' -or $_.Class -eq 'USB' })
$rows = foreach ($d in $devices) {
  $loc = $null
  $parent = $null
  try {
    $loc = (Get-PnpDeviceProperty -InstanceId $d.InstanceId -KeyName 'DEVPKEY_Device_LocationInfo' -ErrorAction SilentlyContinue).Data
    $parent = (Get-PnpDeviceProperty -InstanceId $d.InstanceId -KeyName 'DEVPKEY_Device_Parent' -ErrorAction SilentlyContinue).Data
  } catch {
    $loc = $null
    $parent = $null
  }
  [pscustomobject]@{
    name = $d.FriendlyName
    id = $d.InstanceId
    loc = $loc
    parent = $parent
  }
}
try {
  $json = ConvertTo-Json -InputObject @($rows) -Depth 3 -Compress
} catch {
  $json = '[]'
}
if ([string]::IsNullOrWhiteSpace($json)) { $json = '[]' }
$out = $env:RAPIDEFI_USB_OUT
if ([string]::IsNullOrEmpty($out)) { $out = Join-Path $env:TEMP 'quickefi_usb_scan.json' }
[System.IO.File]::WriteAllText($out, $json, (New-Object System.Text.UTF8Encoding($false)))
exit 0
''';

  static bool get canScan => Platform.isWindows;

  /// 返回按控制器分组的端口；优先 PnP，失败时退回硬件报告。
  static Future<List<UsbControllerMapping>> scan() async {
    if (!canScan) return const [];

    Object? pnpError;
    var pnp = const <UsbControllerMapping>[];
    try {
      pnp = await _scanFromPnp();
    } catch (error) {
      pnpError = error;
    }

    if (pnp.isEmpty) {
      await refreshHardwareReport();
    }
    final hardware = await scanFromHardware();
    if (hardware.isNotEmpty) {
      final byPci = {for (final item in hardware) item.pciId: item};
      for (final controller in pnp) {
        final existing = byPci[controller.pciId];
        if (existing == null) {
          hardware.add(controller);
        } else {
          for (final port in controller.ports) {
            existing.addPort(port);
          }
        }
      }
      return hardware;
    }
    if (pnp.isNotEmpty) return pnp;
    if (pnpError != null) {
      throw StateError(
        'USB 扫描失败（$pnpError）。已尝试从硬件报告读取端口但仍为空，'
        '请先在硬件信息页重新扫描，或手动添加端口。',
      );
    }
    return const [];
  }

  /// 快速读取 USB 设备及其端口位置签名，用于识别“插入/换口”。
  static Future<Map<String, String>> quickDeviceSignatures() async {
    if (!canScan) return const {};
    final systemRoot = Platform.environment['SystemRoot'] ?? r'C:\Windows';
    final powershell = p.join(
      systemRoot,
      'System32',
      'WindowsPowerShell',
      'v1.0',
      'powershell.exe',
    );
    const script = r'''
$ErrorActionPreference = 'SilentlyContinue'
$root = 'HKLM:\SYSTEM\CurrentControlSet\Enum\USB'
Get-ChildItem $root | ForEach-Object {
  $vid = $_.PSChildName
  Get-ChildItem $_.PSPath | ForEach-Object {
    $location = (Get-ItemProperty $_.PSPath -Name LocationInformation -ErrorAction SilentlyContinue).LocationInformation
    if (-not [string]::IsNullOrEmpty($location)) {
      "$vid|$($_.PSChildName)|$location"
    }
  }
}
exit 0
''';
    final result = await Process.run(
      powershell,
      const [
        '-NoLogo',
        '-NoProfile',
        '-Sta',
        '-ExecutionPolicy',
        'Bypass',
        '-Command',
        script,
      ],
    ).timeout(const Duration(seconds: 15));
    final map = <String, String>{};
    for (final line in result.stdout.toString().split(RegExp(r'\r?\n'))) {
      final parts = line.trim().split('|');
      if (parts.length < 3) continue;
      final id = '${parts[0]}\\${parts[1]}';
      map[id] = parts.sublist(2).join('|');
    }
    return map;
  }

  /// 快速读取当前 USB 设备 ID，用于“插入新设备”识别轮询。
  static Future<Set<String>> quickDeviceIds() async {
    if (!canScan) return const {};
    final systemRoot = Platform.environment['SystemRoot'] ?? r'C:\Windows';
    final powershell = p.join(
      systemRoot,
      'System32',
      'WindowsPowerShell',
      'v1.0',
      'powershell.exe',
    );
    const script = r'''
$ErrorActionPreference = 'SilentlyContinue'
$ids = @(Get-PnpDevice -PresentOnly -Class USB | Select-Object -ExpandProperty InstanceId)
if ($ids.Count -eq 0) {
  $ids = @(Get-CimInstance Win32_PnPEntity | Where-Object { $_.PNPDeviceID -like 'USB*' } | Select-Object -ExpandProperty PNPDeviceID)
}
$ids
exit 0
''';
    final result = await Process.run(
      powershell,
      const [
        '-NoLogo',
        '-NoProfile',
        '-Sta',
        '-ExecutionPolicy',
        'Bypass',
        '-Command',
        script,
      ],
    ).timeout(const Duration(seconds: 15));
    return result.stdout
        .toString()
        .split(RegExp(r'\r?\n'))
        .map((line) => line.trim())
        .where((line) => line.isNotEmpty)
        .toSet();
  }

  /// 刷新硬件报告，确保备用扫描能看到刚插入的设备。
  static Future<void> refreshHardwareReport() async {
    if (!Platform.isWindows) return;
    try {
      await HardwareInfo.initWindowsInfo(
        taskId: 'all',
        requiredValues: [WindowsSystemInfoType.ALL],
        simple: false,
      );
    } catch (_) {
      // 刷新失败时继续使用缓存。
    }
  }

  static Future<List<UsbControllerMapping>> _scanFromPnp() async {
    if (!canScan) return const [];

    final tempFile = File(
      p.join(
        Directory.systemTemp.path,
        'quickefi_usb_scan_${pid}_${DateTime.now().microsecondsSinceEpoch}.json',
      ),
    );

    String output = '';
    try {
      Object? lastError;
      final systemRoot = Platform.environment['SystemRoot'] ?? r'C:\Windows';
      final powershell = p.join(
        systemRoot,
        'System32',
        'WindowsPowerShell',
        'v1.0',
        'powershell.exe',
      );
      for (var attempt = 0; attempt < 2; attempt++) {
        if (tempFile.existsSync()) tempFile.deleteSync();
        final result = await Process.run(
          powershell,
          const [
            '-NoLogo',
            '-NoProfile',
            '-Sta',
            '-ExecutionPolicy',
            'Bypass',
            '-Command',
            _scanScript,
          ],
          environment: {'RAPIDEFI_USB_OUT': tempFile.path},
        ).timeout(const Duration(seconds: 90));

        // 以输出文件为准：PowerShell 可能因个别属性不可读返回非零，
        // 但 JSON 已经完整写出，不应因此误报失败。
        if (tempFile.existsSync()) {
          output = tempFile.readAsStringSync().trim();
          if (output.isNotEmpty) break;
        }
        final message = '${result.stderr}'.trim();
        lastError = StateError(
          'USB 扫描失败（退出码 ${result.exitCode}）'
          '${message.isEmpty ? '' : '：$message'}',
        );
        if (attempt == 0) {
          await Future<void>.delayed(const Duration(milliseconds: 400));
        }
      }
      if (output.isEmpty && lastError != null) throw lastError;
    } finally {
      if (tempFile.existsSync()) {
        try {
          tempFile.deleteSync();
        } catch (_) {
          // 忽略临时文件清理失败。
        }
      }
    }

    if (output.isEmpty) return const [];

    final decoded = jsonDecode(output);
    final rawRows = decoded is List ? decoded : [decoded];
    final rows = rawRows
        .whereType<Map>()
        .map((row) => row.cast<String, dynamic>())
        .toList();

    final byId = <String, Map<String, dynamic>>{
      for (final row in rows)
        if ((row['id'] ?? '').toString().isNotEmpty)
          row['id'].toString().toLowerCase(): row,
    };

    final controllers = <String, UsbControllerMapping>{};

    for (final row in rows) {
      final id = (row['id'] ?? '').toString();
      if (id.isEmpty || _isRootHub(id) || id.toLowerCase().startsWith('pci\\')) {
        continue;
      }

      final parent = _lookup(byId, row['parent']);
      if (parent == null || !_isRootHub((parent['id'] ?? '').toString())) {
        // 只统计直连根集线器的端口；外接集线器上的设备需要手工添加。
        continue;
      }

      final controllerId = (parent['parent'] ?? '').toString();
      if (!controllerId.toLowerCase().startsWith('pci\\')) {
        // 虚拟根集线器（例如 usbip）没有 PCI 匹配键，跳过。
        continue;
      }

      final portNumber = _parsePortNumber(row['loc']);
      if (portNumber == null) continue;

      final controllerRow = _lookup(byId, controllerId);
      final pciId = _pciMatchKey(controllerId);
      final key = controllerId.toLowerCase();

      final controller = controllers.putIfAbsent(
        key,
        () => UsbControllerMapping(
          name: (controllerRow?['name'] ?? 'USB 控制器').toString(),
          pciId: pciId,
          instanceId: controllerId,
        ),
      );

      final name = (row['name'] ?? '').toString().trim();
      controller.addPort(
        UsbPortMapping(
          number: portNumber,
          name: name.isEmpty ? _fallbackName(id) : name,
          type: _guessType(name),
        ),
      );
    }

    final list = controllers.values.toList()
      ..sort((a, b) => a.name.compareTo(b.name));
    return list;
  }

  /// 从本机硬件报告解析 USB 控制器与 ACPI 端口（PnP 不可用时的备用方案）。
  static Future<List<UsbControllerMapping>> scanFromHardware() async {
    final loaded = await HardwareInfo.loadCachedInfo('all');
    if (!loaded) return const [];
    final raw = HardwareInfo.rawInfo;
    final usb = raw?['USB Controllers'];
    if (usb is! Map) return const [];

    final controllers = <String, UsbControllerMapping>{};
    final byPciPath = <String, UsbControllerMapping>{};
    final devices = <MapEntry<String, Map<String, dynamic>>>[];

    for (final entry in usb.entries) {
      final value = entry.value;
      if (value is! Map) continue;
      final device = Map<String, dynamic>.from(value);
      if ((device['Bus Type'] ?? '').toString() == 'PCI') {
        final id = _hardwarePciId((device['Device ID'] ?? '').toString());
        if (id.isEmpty) continue;
        final controller = UsbControllerMapping(
          name: entry.key.toString(),
          pciId: id,
          instanceId: id,
        );
        controllers[id] = controller;
        final pciPath = (device['PCI Path'] ?? '').toString();
        if (pciPath.isNotEmpty) byPciPath[pciPath] = controller;
      } else {
        devices.add(MapEntry(entry.key.toString(), device));
      }
    }

    for (final entry in devices) {
      final device = entry.value;
      final acpi = (device['ACPI Path'] ?? '').toString();
      final pciPath = (device['PCI Path'] ?? '').toString();
      final match = RegExp(
        r'\.(HS|SS)(\d+)',
        caseSensitive: false,
      ).firstMatch(acpi);
      if (match == null) continue;
      final port = int.tryParse(match.group(2)!);
      if (port == null || port <= 0) continue;

      final controller = byPciPath[pciPath] ?? controllers.values.firstOrNull;
      if (controller == null) continue;

      final type = match.group(1)!.toUpperCase() == 'SS'
          ? UsbConnectorType.usb3TypeA
          : UsbConnectorType.typeA;
      controller.addPort(
        UsbPortMapping(
          number: port,
          name: entry.key,
          type: type,
        ),
      );
    }

    final list = controllers.values.toList()
      ..sort((a, b) => a.name.compareTo(b.name));
    return list;
  }

  static String _hardwarePciId(String value) {
    final match = RegExp(
      r'([0-9A-Fa-f]{4})-([0-9A-Fa-f]{4})',
    ).firstMatch(value);
    if (match == null) return '';
    return '0x${match.group(2)!.toUpperCase()}${match.group(1)!.toUpperCase()}';
  }

  static bool _isRootHub(String id) =>
      id.toLowerCase().startsWith('usb\\root_hub');

  static Map<String, dynamic>? _lookup(
    Map<String, Map<String, dynamic>> byId,
    Object? id,
  ) {
    final key = (id ?? '').toString().toLowerCase();
    if (key.isEmpty) return null;
    return byId[key];
  }

  static int? _parsePortNumber(Object? location) {
    final text = (location ?? '').toString();
    final match = RegExp(r'Port_#0*(\d+)', caseSensitive: false).firstMatch(text);
    if (match == null) return null;
    final value = int.tryParse(match.group(1)!);
    if (value == null || value <= 0 || value > 255) return null;
    return value;
  }

  static String _pciMatchKey(String instanceId) {
    final match = RegExp(
      r'VEN_([0-9A-Fa-f]{4}).*?DEV_([0-9A-Fa-f]{4})',
      caseSensitive: false,
    ).firstMatch(instanceId);
    if (match == null) return '';
    final vendor = match.group(1)!.toUpperCase();
    final device = match.group(2)!.toUpperCase();
    return '0x$device$vendor';
  }

  static String _fallbackName(String instanceId) {
    final match = RegExp(
      r'VID_([0-9A-Fa-f]{4})&PID_([0-9A-Fa-f]{4})',
      caseSensitive: false,
    ).firstMatch(instanceId);
    if (match == null) return '未知设备';
    return 'USB 设备 ${match.group(1)!.toUpperCase()}:${match.group(2)!.toUpperCase()}';
  }

  /// 仅根据设备名做保守猜测：SuperSpeed 设备默认按 USB3 Type-A 处理。
  static UsbConnectorType _guessType(String name) {
    final lower = name.toLowerCase();
    if (lower.contains('superspeed') || lower.contains('usb 3')) {
      return UsbConnectorType.usb3TypeA;
    }
    return UsbConnectorType.typeA;
  }

  /// 生成 UTBMap.kext，返回 kext 目录路径。
  static String generateUtbMap({
    required List<UsbControllerMapping> controllers,
    required String outputDirectory,
  }) {
    final usable = controllers
        .where((controller) =>
            controller.pciId.isNotEmpty && controller.enabledPortCount > 0)
        .toList();

    if (usable.isEmpty) {
      throw StateError('没有可生成的端口：请至少启用一个端口，且控制器需要能识别 PCI 匹配键。');
    }

    final kextDir = Directory(p.join(outputDirectory, 'UTBMap.kext'));
    if (kextDir.existsSync()) {
      kextDir.deleteSync(recursive: true);
    }
    final contentsDir = Directory(p.join(kextDir.path, 'Contents'))
      ..createSync(recursive: true);

    File(p.join(contentsDir.path, 'Info.plist'))
        .writeAsStringSync(_buildPlist(usable), flush: true);

    return kextDir.path;
  }

  static String _buildPlist(List<UsbControllerMapping> controllers) {
    final buffer = StringBuffer()
      ..writeln('<?xml version="1.0" encoding="UTF-8"?>')
      ..writeln(
        '<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" '
        '"http://www.apple.com/DTDs/PropertyList-1.0.dtd">',
      )
      ..writeln('<plist version="1.0">')
      ..writeln('<dict>')
      ..writeln('  <key>CFBundleDevelopmentRegion</key>')
      ..writeln('  <string>English</string>')
      ..writeln('  <key>CFBundleIdentifier</key>')
      ..writeln('  <string>com.dhinakg.USBToolBox.map</string>')
      ..writeln('  <key>CFBundleInfoDictionaryVersion</key>')
      ..writeln('  <string>6.0</string>')
      ..writeln('  <key>CFBundleName</key>')
      ..writeln('  <string>UTBMap</string>')
      ..writeln('  <key>CFBundlePackageType</key>')
      ..writeln('  <string>KEXT</string>')
      ..writeln('  <key>CFBundleShortVersionString</key>')
      ..writeln('  <string>1.1</string>')
      ..writeln('  <key>CFBundleVersion</key>')
      ..writeln('  <string>1.1</string>')
      ..writeln('  <key>IOKitPersonalities</key>')
      ..writeln('  <dict>');

    for (var index = 0; index < controllers.length; index++) {
      final controller = controllers[index];
      final ports = controller.ports.where((port) => port.enabled).toList()
        ..sort((a, b) => a.number.compareTo(b.number));
      final highest = ports
          .map((port) => port.number)
          .reduce((left, right) => left > right ? left : right);

      buffer
        ..writeln('    <key>${_escape(_personalityName(controller, index))}</key>')
        ..writeln('    <dict>')
        ..writeln('      <key>CFBundleIdentifier</key>')
        ..writeln('      <string>com.dhinakg.USBToolBox.kext</string>')
        ..writeln('      <key>IOClass</key>')
        ..writeln('      <string>USBToolBox</string>')
        ..writeln('      <key>IOMatchCategory</key>')
        ..writeln('      <string>USBToolBox</string>')
        ..writeln('      <key>IOProviderClass</key>')
        ..writeln('      <string>IOPCIDevice</string>')
        ..writeln('      <key>IOPCIPrimaryMatch</key>')
        ..writeln('      <string>${controller.pciId}</string>')
        ..writeln('      <key>IOProviderMergeProperties</key>')
        ..writeln('      <dict>')
        ..writeln('        <key>port-count</key>')
        ..writeln('        <data>${_portData(highest)}</data>')
        ..writeln('        <key>ports</key>')
        ..writeln('        <dict>');

      var ssIndex = 0;
      var hsIndex = 0;
      for (final port in ports) {
        final name = port.type.isUsb3
            ? 'SS${(++ssIndex).toString().padLeft(4, '0')}'
            : 'HS${(++hsIndex).toString().padLeft(4, '0')}';

        buffer
          ..writeln('          <key>$name</key>')
          ..writeln('          <dict>')
          ..writeln('            <key>UsbConnector</key>')
          ..writeln('            <integer>${port.type.value}</integer>');
        if (port.name.trim().isNotEmpty) {
          buffer
            ..writeln('            <key>#comment</key>')
            ..writeln('            <string>${_escape(port.name)}</string>');
        }
        buffer
          ..writeln('            <key>port</key>')
          ..writeln('            <data>${_portData(port.number)}</data>')
          ..writeln('          </dict>');
      }

      buffer
        ..writeln('        </dict>')
        ..writeln('      </dict>')
        ..writeln('    </dict>');
    }

    buffer
      ..writeln('  </dict>')
      ..writeln('  <key>OSBundleLibraries</key>')
      ..writeln('  <dict>')
      ..writeln('    <key>com.dhinakg.USBToolBox.kext</key>')
      ..writeln('    <string>1.0.0</string>')
      ..writeln('  </dict>')
      ..writeln('  <key>OSBundleRequired</key>')
      ..writeln('  <string>Root</string>')
      ..writeln('</dict>')
      ..writeln('</plist>');

    return buffer.toString();
  }

  static String _personalityName(UsbControllerMapping controller, int index) {
    final base = controller.name.replaceAll(RegExp(r'[\r\n\t]'), ' ').trim();
    final name = base.isEmpty ? 'USB Controller' : base;
    return '$name ${index + 1}';
  }

  /// 端口号写成 4 字节大端 data。
  static String _portData(int port) {
    final bytes = <int>[
      (port >> 24) & 0xFF,
      (port >> 16) & 0xFF,
      (port >> 8) & 0xFF,
      port & 0xFF,
    ];
    return base64Encode(bytes);
  }

  static String _escape(String value) {
    return value
        .replaceAll('&', '&amp;')
        .replaceAll('<', '&lt;')
        .replaceAll('>', '&gt;')
        .replaceAll('"', '&quot;')
        .replaceAll("'", '&apos;');
  }
}
