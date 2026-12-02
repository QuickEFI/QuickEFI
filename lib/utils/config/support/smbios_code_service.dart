import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:quickefi/utils/config/models/platform_info/pi_generic.dart';

/// 五码随机生成与物理网卡 MAC 读取。
class SmbiosCodeService {
  const SmbiosCodeService._();

  static const List<String> productNames = [
    'iMac20,1',
    'iMac19,1',
    'iMacPro1,1',
    'MacPro7,1',
    'Macmini8,1',
    'MacBookPro16,1',
  ];

  static final Random _random = Random.secure();

  static PlatformInfoGeneric randomize(PlatformInfoGeneric current) {
    final product = productNames[_random.nextInt(productNames.length)];
    return current.copyWith(
      systemProductName: product,
      systemSerialNumber: _randomCode(12),
      mlb: _randomCode(17),
      systemUUID: _randomUuid(),
      rom: Uint8List.fromList(
        List<int>.generate(6, (_) => _random.nextInt(256)),
      ),
    );
  }

  /// 本机有线网卡 MAC；读取失败时返回随机 MAC，保证 ROM 始终有值。
  static Future<Uint8List> localMacOrRandom() async {
    final mac = await readWiredMac();
    if (mac != null && mac.length == 6) return mac;
    return Uint8List.fromList(
      List<int>.generate(6, (_) => _random.nextInt(256)),
    );
  }

  /// 补齐缺失的五码：macserial 不可用时也能得到可用占位值。
  static Future<PlatformInfoGeneric> completeCodes(
    PlatformInfoGeneric current,
  ) async {
    final result = current.copyWith();
    if (result.systemSerialNumber.trim().isEmpty) {
      result.systemSerialNumber = _randomCode(12);
    }
    if (result.mlb.trim().isEmpty) {
      result.mlb = _randomCode(17);
    }
    if (result.systemUUID.trim().isEmpty) {
      result.systemUUID = _randomUuid();
    }
    if (isDefaultRom(result.rom)) {
      result.rom = await localMacOrRandom();
    }
    return result;
  }

  /// 默认占位 ROM（全 0x66 / 全 0 / 空）尚未写入真实 MAC。
  static bool isDefaultRom(List<int>? rom) {
    if (rom == null || rom.isEmpty) return true;
    return rom.every((byte) => byte == 0x66) ||
        rom.every((byte) => byte == 0x00);
  }

  static String _randomCode(int length) {
    const chars = 'ABCDEFGHJKLMNPQRSTUVWXYZ0123456789';
    return List<String>.generate(
      length,
      (_) => chars[_random.nextInt(chars.length)],
    ).join();
  }

  static String _randomUuid() {
    final bytes = List<int>.generate(16, (_) => _random.nextInt(256));
    bytes[6] = (bytes[6] & 0x0f) | 0x40;
    bytes[8] = (bytes[8] & 0x3f) | 0x80;
    String hex(int value) => value.toRadixString(16).padLeft(2, '0');
    final value = bytes.map(hex).join().toUpperCase();
    return '${value.substring(0, 8)}-${value.substring(8, 12)}-'
        '${value.substring(12, 16)}-${value.substring(16, 20)}-'
        '${value.substring(20)}';
  }

  /// 返回有线物理网卡的 6 字节 MAC。
  static Future<Uint8List?> readWiredMac() async {
    try {
      if (Platform.isWindows) return await _readWindowsMac();
      if (Platform.isMacOS) return await _readMacOsMac();
      if (Platform.isLinux) return _readLinuxMac();
    } catch (_) {
      return null;
    }
    return null;
  }

  static Future<Uint8List?> _readWindowsMac() async {
    final result = await Process.run(
      'powershell.exe',
      [
        '-NoProfile',
        '-NonInteractive',
        '-Command',
        r"Get-NetAdapter -Physical | Where-Object {$_.Status -eq 'Up'} | "
            r'Select-Object Name,MacAddress,InterfaceDescription | '
            r'ConvertTo-Json -Compress',
      ],
    );
    if (result.exitCode != 0) return null;
    final text = result.stdout.toString().trim();
    if (text.isEmpty) return null;

    final decoded = jsonDecode(text);
    final adapters = decoded is List
        ? decoded.whereType<Map>().toList()
        : (decoded is Map ? [decoded] : const <Map>[]);
    if (adapters.isEmpty) return null;

    final wired = adapters.where((adapter) {
      final description =
          (adapter['InterfaceDescription'] ?? '').toString().toLowerCase();
      return !description.contains('wi-fi') &&
          !description.contains('wifi') &&
          !description.contains('wireless') &&
          !description.contains('802.11') &&
          !description.contains('bluetooth');
    }).toList();
    final chosen = wired.isNotEmpty ? wired.first : adapters.first;
    return _parseMac((chosen['MacAddress'] ?? '').toString());
  }

  static Future<Uint8List?> _readMacOsMac() async {
    final ports = await Process.run(
      'networksetup',
      ['-listallhardwareports'],
    );
    if (ports.exitCode != 0) return null;
    final text = ports.stdout.toString();
    final blocks = text.split('\n\n');
    String? device;
    for (final block in blocks) {
      final lower = block.toLowerCase();
      if (lower.contains('hardware port: ethernet') ||
          lower.contains('hardware port: lan')) {
        final match = RegExp(r'Device:\s*(\S+)').firstMatch(block);
        device = match?.group(1);
        if (device != null) break;
      }
    }
    device ??= 'en0';
    final result = await Process.run(
      'networksetup',
      ['-getmacaddress', device],
    );
    if (result.exitCode != 0) return null;
    final match = RegExp(
      r'([0-9A-Fa-f]{2}[:-]){5}[0-9A-Fa-f]{2}',
    ).firstMatch(result.stdout.toString());
    return match == null ? null : _parseMac(match.group(0)!);
  }

  static Uint8List? _readLinuxMac() {
    final dir = Directory('/sys/class/net');
    if (!dir.existsSync()) return null;
    for (final entity in dir.listSync()) {
      final name = entity.path.split(RegExp(r'[/\\]')).last;
      if (name == 'lo' || name.startsWith('wl') || name.startsWith('docker')) {
        continue;
      }
      final address = File('${entity.path}/address');
      if (!address.existsSync()) continue;
      final mac = _parseMac(address.readAsStringSync().trim());
      if (mac != null) return mac;
    }
    return null;
  }

  static Uint8List? _parseMac(String value) {
    final parts = value
        .trim()
        .split(RegExp(r'[:-]'))
        .where((part) => part.isNotEmpty)
        .toList();
    if (parts.length != 6) return null;
    final bytes = <int>[];
    for (final part in parts) {
      final byte = int.tryParse(part, radix: 16);
      if (byte == null || byte < 0 || byte > 255) return null;
      bytes.add(byte);
    }
    return Uint8List.fromList(bytes);
  }
}
