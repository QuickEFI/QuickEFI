/// EDID 解析与校验（用于“定制 EDID”页面与 iGPU 注入）。
///
/// 只读取基础字段：制造商、产品码、序列号、生产年份、首选分辨率与显示名。
/// 数据来自本机显示器报告、导入的 .bin 或粘贴的十六进制。
class EdidSummary {
  const EdidSummary({
    required this.manufacturer,
    required this.productCode,
    required this.serial,
    required this.year,
    required this.width,
    required this.height,
    required this.displayName,
  });

  final String manufacturer;
  final String productCode;
  final int serial;
  final int year;
  final int width;
  final int height;
  final String displayName;

  bool get hasResolution => width > 0 && height > 0;

  String get resolution => hasResolution ? '$width × $height' : '未知';

  String get label {
    final name = displayName.trim();
    final maker = manufacturer.trim();
    if (name.isNotEmpty && maker.isNotEmpty) return '$maker $name';
    if (name.isNotEmpty) return name;
    if (maker.isNotEmpty) return '$maker $productCode';
    return productCode;
  }

  String get description {
    final parts = <String>[
      if (manufacturer.trim().isNotEmpty) manufacturer,
      if (displayName.trim().isNotEmpty) displayName,
      if (productCode.trim().isNotEmpty) '产品码 $productCode',
      if (serial != 0) '序列号 $serial',
      if (year > 1990) '年份 $year',
      resolution,
    ];
    return parts.join(' · ');
  }
}

class EdidUtils {
  const EdidUtils._();

  static const int minHexLength = 256;
  static const int maxHexLength = 512;

  /// 去掉空白与分隔符并转大写。
  static String normalize(String raw) {
    return raw.replaceAll(RegExp(r'[\s,，;；:：-]+'), '').toUpperCase();
  }

  /// 校验并返回错误文案；合法时返回 null。
  static String? validate(String raw) {
    final value = normalize(raw);
    if (value.isEmpty) return null;
    if (!RegExp(r'^[0-9A-F]+$').hasMatch(value)) {
      return 'EDID 只能包含十六进制字符';
    }
    if (value.length != minHexLength && value.length != maxHexLength) {
      return 'EDID 长度应为 $minHexLength 或 $maxHexLength 位，当前 ${value.length} 位';
    }
    return null;
  }

  static bool isValid(String raw) {
    final value = normalize(raw);
    return value.length >= minHexLength &&
        value.length <= maxHexLength * 2 &&
        value.length.isEven &&
        RegExp(r'^[0-9A-F]+$').hasMatch(value);
  }

  /// 从二进制 EDID（128 字节的整数倍）转成十六进制串。
  static String fromBytes(List<int> bytes) {
    final buffer = StringBuffer();
    for (final byte in bytes) {
      buffer.write(byte.toRadixString(16).padLeft(2, '0'));
    }
    return buffer.toString().toUpperCase();
  }

  static EdidSummary? parse(String raw) {
    final value = normalize(raw);
    if (!isValid(value)) return null;
    final bytes = <int>[];
    for (var i = 0; i + 1 < value.length; i += 2) {
      bytes.add(int.parse(value.substring(i, i + 2), radix: 16));
    }
    if (bytes.length < 128) return null;
    if (bytes[0] != 0x00 ||
        bytes[1] != 0xFF ||
        bytes[2] != 0xFF ||
        bytes[3] != 0xFF ||
        bytes[7] != 0x00) {
      return null;
    }

    final manufacturer = _manufacturerId(bytes[8], bytes[9]);
    final productCode = _hex4(bytes[10] | (bytes[11] << 8));
    final serial =
        bytes[12] | (bytes[13] << 8) | (bytes[14] << 16) | (bytes[15] << 24);
    final year = 1990 + bytes[17];

    var width = 0;
    var height = 0;
    if (bytes.length >= 72) {
      final pixelClock = bytes[54] | (bytes[55] << 8);
      if (pixelClock != 0) {
        width = bytes[56] | ((bytes[58] & 0xF0) << 4);
        height = bytes[59] | ((bytes[61] & 0xF0) << 4);
      }
    }

    final displayName = _displayName(bytes);

    return EdidSummary(
      manufacturer: manufacturer,
      productCode: productCode,
      serial: serial,
      year: year,
      width: width,
      height: height,
      displayName: displayName,
    );
  }

  static String _manufacturerId(int high, int low) {
    final value = (high << 8) | low;
    final first = (value >> 10) & 0x1F;
    final second = (value >> 5) & 0x1F;
    final third = value & 0x1F;
    if (first < 1 || second < 1 || third < 1) return '';
    return String.fromCharCodes([
      0x40 + first,
      0x40 + second,
      0x40 + third,
    ]);
  }

  static String _hex4(int value) {
    return value.toRadixString(16).toUpperCase().padLeft(4, '0');
  }

  static String _displayName(List<int> bytes) {
    for (final offset in const [54, 72, 90, 108]) {
      if (bytes.length < offset + 18) break;
      final isMonitorDescriptor =
          bytes[offset] == 0x00 && bytes[offset + 1] == 0x00;
      if (!isMonitorDescriptor) continue;
      if (bytes[offset + 3] != 0xFC) continue;
      final codes = <int>[];
      for (var i = offset + 5; i < offset + 18; i++) {
        final byte = bytes[i];
        if (byte == 0x0A || byte == 0x00) break;
        if (byte >= 0x20 && byte <= 0x7E) codes.add(byte);
      }
      return String.fromCharCodes(codes).trim();
    }
    return '';
  }
}
