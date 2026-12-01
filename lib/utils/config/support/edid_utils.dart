import 'dart:math' as math;

/// EDID 解析与校验（用于“显示接口”页面与 iGPU 注入）。
///
/// 基础字段来自本机显示器报告、导入的 .bin 或粘贴的十六进制；
/// [EdidUtils.parseDetails] 会进一步读取时序、刷新率范围与 CTA-861 扩展。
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

  /// 显示器身份：用于把编辑过的 EDID 仍对应回同一台显示器。
  String get identityKey =>
      '${manufacturer.trim()}-${productCode.trim()}-$serial-$year';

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

/// EDID 中声明的一种显示模式。
class EdidTiming {
  const EdidTiming({
    required this.width,
    required this.height,
    required this.refresh,
    required this.source,
    this.preferred = false,
    this.interlaced = false,
    this.detailedBytes,
    this.standardBytes,
    this.vic,
    this.establishedIndex,
  });

  final int width;
  final int height;
  final double refresh;

  /// 来源：详细时序 / 标准时序 / 已建立时序 / CTA VIC 16 / 自定义。
  final String source;
  final bool preferred;
  final bool interlaced;

  /// 原始 18 字节详细时序（可用于原样保留或改刷新率）。
  final List<int>? detailedBytes;

  /// 原始 2 字节标准时序。
  final List<int>? standardBytes;

  /// CTA-861 的 VIC 编号。
  final int? vic;

  /// 已建立时序表中的下标。
  final int? establishedIndex;

  String get resolution => interlaced ? '$width × ${height}i' : '$width × $height';

  String get refreshLabel {
    final rounded = refresh.roundToDouble();
    if ((refresh - rounded).abs() < 0.06) return rounded.toInt().toString();
    return refresh.toStringAsFixed(1);
  }

  String get label => '$resolution@$refreshLabel';

  /// 用于去重与模式开关的稳定标识。
  String get signature =>
      '$width x $height @ ${refresh.round()}${interlaced ? 'i' : 'p'}';

  String get tooltip => '$label · $source${preferred ? ' · 首选时序' : ''}';
}

/// EDID 重建结果。
class EdidRebuildResult {
  const EdidRebuildResult({
    required this.hex,
    required this.encoded,
    required this.dropped,
    this.note,
  });

  final String hex;
  final int encoded;
  final List<String> dropped;
  final String? note;
}

/// EDID 的完整信息（在 [EdidSummary] 之上补充信号、时序与扩展块）。
class EdidDetails {
  const EdidDetails({
    required this.summary,
    required this.versionMajor,
    required this.versionMinor,
    required this.digital,
    required this.bitDepth,
    required this.interfaceLabel,
    required this.manufactureWeek,
    required this.widthCm,
    required this.heightCm,
    required this.diagonalInch,
    required this.gamma,
    required this.srgb,
    required this.preferredTiming,
    required this.continuousFrequency,
    required this.colorFormat,
    required this.minVerticalRate,
    required this.maxVerticalRate,
    required this.minHorizontalRate,
    required this.maxHorizontalRate,
    required this.maxPixelClockMhz,
    required this.timings,
    required this.extensionBlocks,
    required this.ctaExtension,
    required this.hdr,
    required this.serialText,
  });

  final EdidSummary summary;
  final int versionMajor;
  final int versionMinor;
  final bool digital;
  final int? bitDepth;

  /// 数字输入接口：DisplayPort / HDMI / DVI / 未知。
  final String interfaceLabel;
  final int manufactureWeek;
  final double widthCm;
  final double heightCm;
  final double? diagonalInch;
  final double? gamma;
  final bool srgb;
  final bool preferredTiming;
  final bool continuousFrequency;
  final String colorFormat;
  final int? minVerticalRate;
  final int? maxVerticalRate;
  final int? minHorizontalRate;
  final int? maxHorizontalRate;
  final int? maxPixelClockMhz;
  final List<EdidTiming> timings;
  final int extensionBlocks;
  final bool ctaExtension;
  final bool hdr;
  final String serialText;

  String get versionLabel => '$versionMajor.$versionMinor';

  String get sizeLabel {
    if (widthCm <= 0 || heightCm <= 0) return '';
    final base =
        '${widthCm.toStringAsFixed(0)} × ${heightCm.toStringAsFixed(0)} cm';
    final inch = diagonalInch;
    return inch == null ? base : '$base（${inch.toStringAsFixed(1)} 英寸）';
  }

  String get inputLabel {
    final depth = bitDepth == null ? '' : ' · $bitDepth bpc';
    return digital
        ? '数字输入${interfaceLabel.isEmpty ? '' : ' · $interfaceLabel'}$depth'
        : '模拟输入';
  }

  String get manufactureLabel {
    final year = summary.year;
    if (year <= 1990) return '';
    return manufactureWeek > 0 && manufactureWeek < 54
        ? '$year 年第 $manufactureWeek 周'
        : '$year 年';
  }

  bool get hasVerticalRange => minVerticalRate != null && maxVerticalRate != null;

  String get verticalRangeLabel {
    if (!hasVerticalRange) return '';
    return '$minVerticalRate – $maxVerticalRate Hz';
  }

  bool get hasHorizontalRange =>
      minHorizontalRate != null && maxHorizontalRate != null;

  String get horizontalRangeLabel {
    if (!hasHorizontalRange) return '';
    return '$minHorizontalRate – $maxHorizontalRate kHz';
  }

  String get pixelClockLabel =>
      maxPixelClockMhz == null ? '' : '$maxPixelClockMhz MHz';

  List<EdidTiming> get preferredTimings =>
      timings.where((timing) => timing.preferred).toList(growable: false);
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

  /// 每个 128 字节块的校验和是否都为 0。
  static bool hasValidChecksum(String raw) {
    final bytes = _toBytes(raw);
    if (bytes == null || bytes.length % 128 != 0) return false;
    for (var offset = 0; offset + 128 <= bytes.length; offset += 128) {
      var sum = 0;
      for (var i = offset; i < offset + 128; i++) {
        sum += bytes[i];
      }
      if (sum % 256 != 0) return false;
    }
    return true;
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
    final bytes = _toBytes(raw);
    if (bytes == null) return null;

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

  /// 解析完整 EDID：信号类型、物理尺寸、刷新率范围与所有声明时序。
  static EdidDetails? parseDetails(String raw) {
    final bytes = _toBytes(raw);
    if (bytes == null) return null;
    final summary = parse(raw);
    if (summary == null) return null;

    final versionMajor = bytes[18];
    final versionMinor = bytes[19];
    final videoInput = bytes[20];
    final digital = (videoInput & 0x80) != 0;
    final features = bytes[24];
    final gammaRaw = bytes[23];
    final widthCm = bytes[21];
    final heightCm = bytes[22];
    final diagonal = widthCm > 0 && heightCm > 0
        ? math.sqrt(widthCm * widthCm + heightCm * heightCm) / 2.54
        : null;

    final timings = <EdidTiming>[];
    _addEstablishedTimings(bytes, timings);
    _addStandardTimings(bytes, timings);

    int? minVertical;
    int? maxVertical;
    int? minHorizontal;
    int? maxHorizontal;
    int? maxPixelClock;
    var serialText = '';
    var detailedIndex = 0;

    for (final offset in const [54, 72, 90, 108]) {
      if (offset + 18 > bytes.length) break;
      if (bytes[offset] == 0 && bytes[offset + 1] == 0) {
        final tag = bytes[offset + 3];
        if (tag == 0xFD) {
          final minV = bytes[offset + 5];
          final maxV = bytes[offset + 6];
          if (minV > 0 && maxV >= minV) {
            minVertical = minV;
            maxVertical = maxV;
          }
          final minH = bytes[offset + 7];
          final maxH = bytes[offset + 8];
          if (minH > 0 && maxH >= minH) {
            minHorizontal = minH;
            maxHorizontal = maxH;
          }
          final clock = bytes[offset + 9];
          if (clock > 0) maxPixelClock = clock * 10;
        } else if (tag == 0xFF && serialText.isEmpty) {
          serialText = _descriptorText(bytes, offset);
        }
        continue;
      }
      final timing = _detailedTiming(
        bytes,
        offset,
        preferred: detailedIndex == 0 && (features & 0x02) != 0,
      );
      if (timing != null) timings.add(timing);
      detailedIndex++;
    }

    final extensionCount = bytes[126];
    var ctaExtension = false;
    var hdr = false;
    final availableBlocks = math.max(0, (bytes.length - 128) ~/ 128);
    for (var block = 0; block < math.min(extensionCount, availableBlocks); block++) {
      final offset = 128 + block * 128;
      if (bytes[offset] != 0x02) continue;
      ctaExtension = true;
      if (_readCtaBlock(bytes, offset, timings)) hdr = true;
    }

    return EdidDetails(
      summary: summary,
      versionMajor: versionMajor,
      versionMinor: versionMinor,
      digital: digital,
      bitDepth: digital ? _bitDepth(videoInput) : null,
      interfaceLabel: _inputInterfaceLabel(
        videoInput,
        digital,
        versionMajor,
        versionMinor,
      ),
      manufactureWeek: bytes[16],
      widthCm: widthCm.toDouble(),
      heightCm: heightCm.toDouble(),
      diagonalInch: diagonal,
      gamma: gammaRaw == 0xFF ? null : (gammaRaw + 100) / 100,
      srgb: (features & 0x04) != 0,
      preferredTiming: (features & 0x02) != 0,
      continuousFrequency: (features & 0x01) != 0,
      colorFormat: _colorFormat((features >> 3) & 0x03),
      minVerticalRate: minVertical,
      maxVerticalRate: maxVertical,
      minHorizontalRate: minHorizontal,
      maxHorizontalRate: maxHorizontal,
      maxPixelClockMhz: maxPixelClock,
      timings: _mergeTimings(timings),
      extensionBlocks: extensionCount,
      ctaExtension: ctaExtension,
      hdr: hdr,
      serialText: serialText,
    );
  }

  static List<int>? _toBytes(String raw) {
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
    return bytes;
  }

  static void _addEstablishedTimings(List<int> bytes, List<EdidTiming> out) {
    if (bytes.length < 38) return;
    for (var index = 0; index < _establishedTimingTable.length; index++) {
      final byte = bytes[35 + index ~/ 8];
      final mask = 1 << (7 - index % 8);
      if ((byte & mask) == 0) continue;
      final timing = _establishedTimingTable[index];
      out.add(
        EdidTiming(
          width: timing.$1,
          height: timing.$2,
          refresh: timing.$3,
          source: '已建立时序',
          interlaced: timing.$4,
          establishedIndex: index,
        ),
      );
    }
  }

  static void _addStandardTimings(List<int> bytes, List<EdidTiming> out) {
    for (var index = 0; index < 8; index++) {
      final offset = 38 + index * 2;
      if (offset + 1 >= bytes.length) break;
      final first = bytes[offset];
      final second = bytes[offset + 1];
      if (first == 0x01 && second == 0x01) continue;
      if (first < 0x10) continue;
      final width = (first + 31) * 8;
      final height = _aspectHeight(width, second >> 6);
      if (height <= 0) continue;
      out.add(
        EdidTiming(
          width: width,
          height: height,
          refresh: (second & 0x3F) + 60.0,
          source: '标准时序',
          standardBytes: [first, second],
        ),
      );
    }
  }

  static int _aspectHeight(int width, int aspect) {
    return switch (aspect) {
      0 => (width * 10 / 16).round(),
      1 => (width * 3 / 4).round(),
      2 => (width * 4 / 5).round(),
      _ => (width * 9 / 16).round(),
    };
  }

  static EdidTiming? _detailedTiming(
    List<int> bytes,
    int offset, {
    required bool preferred,
  }) {
    if (offset + 18 > bytes.length) return null;
    final pixelClock = bytes[offset] | (bytes[offset + 1] << 8);
    if (pixelClock == 0) return null;
    final hActive = bytes[offset + 2] | ((bytes[offset + 4] & 0xF0) << 4);
    final hBlank = bytes[offset + 3] | ((bytes[offset + 4] & 0x0F) << 8);
    final vActive = bytes[offset + 5] | ((bytes[offset + 7] & 0xF0) << 4);
    final vBlank = bytes[offset + 6] | ((bytes[offset + 7] & 0x0F) << 8);
    if (hActive == 0 || vActive == 0) return null;
    final totalPixels = (hActive + hBlank) * (vActive + vBlank);
    if (totalPixels <= 0) return null;
    final interlaced = (bytes[offset + 17] & 0x80) != 0;
    return EdidTiming(
      width: hActive,
      height: interlaced ? vActive * 2 : vActive,
      refresh: pixelClock * 10000 / totalPixels,
      source: '详细时序',
      preferred: preferred,
      interlaced: interlaced,
      detailedBytes: bytes.sublist(offset, offset + 18),
    );
  }

  /// 读取 CTA-861 扩展块中的 VIC 与 HDR 标记，返回是否声明 HDR。
  static bool _readCtaBlock(
    List<int> bytes,
    int blockOffset,
    List<EdidTiming> out,
  ) {
    final end = math.min(blockOffset + 128, bytes.length);
    final dtdStart = bytes[blockOffset + 2];
    var index = blockOffset + 4;
    var hdr = false;
    while (index < blockOffset + dtdStart && index < end) {
      final header = bytes[index];
      if (header == 0) break;
      final tag = header >> 5;
      final length = header & 0x1F;
      final next = index + 1 + length;
      if (next > end) break;
      if (tag == 0x02) {
        for (var i = index + 1; i < next; i++) {
          final vic = bytes[i] & 0x7F;
          final timing = _ctaTimings[vic];
          if (timing == null) continue;
          out.add(
            EdidTiming(
              width: timing.$1,
              height: timing.$2,
              refresh: timing.$3.toDouble(),
              source: 'CTA VIC $vic',
              interlaced: timing.$4,
              vic: vic,
            ),
          );
        }
      } else if (tag == 0x07 && length > 0 && bytes[index + 1] == 0x06) {
        hdr = true;
      }
      index = next;
    }

    if (dtdStart >= 4 && blockOffset + dtdStart < end) {
      for (var offset = blockOffset + dtdStart;
          offset + 18 <= blockOffset + 127;
          offset += 18) {
        final timing = _detailedTiming(bytes, offset, preferred: false);
        if (timing != null) out.add(timing);
      }
    }
    return hdr;
  }

  static List<EdidTiming> _mergeTimings(Iterable<EdidTiming> timings) {
    final merged = <String, EdidTiming>{};
    for (final timing in timings) {
      final existing = merged[timing.signature];
      if (existing == null ||
          (timing.preferred && !existing.preferred) ||
          (_rawPriority(timing) > _rawPriority(existing) &&
              !(existing.preferred && !timing.preferred))) {
        merged[timing.signature] = timing;
      }
    }
    final result = merged.values.toList()
      ..sort((left, right) {
        if (left.preferred != right.preferred) {
          return left.preferred ? -1 : 1;
        }
        final area = left.width * left.height;
        final otherArea = right.width * right.height;
        if (area != otherArea) return otherArea.compareTo(area);
        return right.refresh.compareTo(left.refresh);
      });
    return result;
  }

  /// 原始时序数据的保真度：详细时序 > VIC > 标准时序 > 已建立时序。
  static int _rawPriority(EdidTiming timing) {
    if (timing.detailedBytes != null) return 3;
    if (timing.vic != null) return 2;
    if (timing.standardBytes != null) return 1;
    if (timing.establishedIndex != null) return 0;
    return -1;
  }

  /// 按选中的模式重建 EDID。
  ///
  /// - 保留制造商、产品码、序列号、输入类型、色度与显示名；
  /// - 重建已建立时序、标准时序、详细时序；
  /// - 原 EDID 含 CTA-861 时保留音频/HDR 等非视频数据块，并重建视频数据块；
  /// - 重新计算基础块与扩展块校验和。
  static EdidRebuildResult? rebuild(
    String raw, {
    required Iterable<EdidTiming> modes,
  }) {
    final bytes = _toBytes(raw);
    if (bytes == null) return null;
    final details = parseDetails(raw);
    if (details == null) return null;

    final unique = <String, EdidTiming>{};
    for (final mode in modes) {
      if (mode.width < 320 || mode.height < 200) continue;
      if (mode.refresh < 20 || mode.refresh > 480) continue;
      unique.putIfAbsent(mode.signature, () => mode);
    }
    if (unique.isEmpty) return null;
    final sorted = unique.values.toList()..sort(_modePriority);

    final nameDescriptor = _descriptorByTag(bytes, 0xFC);
    final maxBaseDtds = nameDescriptor == null ? 4 : 3;
    final originalCta = _ctaInfo(bytes);

    EdidTiming? preferred;
    List<int>? preferredDtd;
    for (final mode in sorted) {
      final dtd = _dtdBytesFor(mode, details, sorted);
      if (dtd == null) continue;
      preferred = mode;
      preferredDtd = dtd;
      break;
    }
    if (preferred == null || preferredDtd == null) return null;

    final vics = <EdidTiming>[];
    final standards = <EdidTiming>[];
    final pending = <EdidTiming>[];
    for (final mode in sorted) {
      if (identical(mode, preferred)) continue;
      if (originalCta != null &&
          mode.vic != null &&
          _ctaTimings.containsKey(mode.vic) &&
          vics.length < 31) {
        vics.add(mode);
        continue;
      }
      if (_establishedIndex(mode) != null) continue;
      if (_encodeStandardTiming(mode) != null && standards.length < 8) {
        standards.add(mode);
        continue;
      }
      pending.add(mode);
    }

    final baseDtds = <EdidTiming>[preferred];
    final overflow = <EdidTiming>[];
    for (final mode in pending) {
      if (baseDtds.length < maxBaseDtds &&
          _dtdBytesFor(mode, details, sorted) != null) {
        baseDtds.add(mode);
      } else {
        overflow.add(mode);
      }
    }

    final nonVideo = <List<int>>[...?originalCta?.nonVideoBlocks];
    var nonVideoLength =
        nonVideo.fold<int>(0, (sum, block) => sum + block.length);
    final videoLength = vics.isEmpty ? 0 : 1 + vics.length;
    var trimmedDataBlocks = false;
    while (4 + videoLength + nonVideoLength > 123 &&
        nonVideo.isNotEmpty) {
      final removed = nonVideo.removeLast();
      nonVideoLength -= removed.length;
      trimmedDataBlocks = true;
    }
    final dtdStart = 4 + videoLength + nonVideoLength;
    final ctaCapacity = math.max(0, (127 - dtdStart) ~/ 18);
    final ctaDtds = <EdidTiming>[];
    final dropped = <String>[];
    for (final mode in overflow) {
      if (ctaDtds.length >= ctaCapacity ||
          _dtdBytesFor(mode, details, sorted) == null) {
        dropped.add(mode.label);
        continue;
      }
      ctaDtds.add(mode);
    }
    final needCta = ctaDtds.isNotEmpty ||
        (originalCta != null && (vics.isNotEmpty || nonVideo.isNotEmpty));

    final out = List<int>.from(bytes.sublist(0, 128));
    out[24] = out[24] | 0x02;
    out[35] = 0;
    out[36] = 0;
    out[37] = 0;
    for (final mode in sorted) {
      final index = _establishedIndex(mode);
      if (index == null) continue;
      out[35 + index ~/ 8] |= 1 << (7 - index % 8);
    }

    for (var i = 0; i < 8; i++) {
      final slot = i < standards.length
          ? _encodeStandardTiming(standards[i])
          : null;
      out[38 + i * 2] = slot?[0] ?? 0x01;
      out[39 + i * 2] = slot?[1] ?? 0x01;
    }

    final descriptors = <List<int>>[preferredDtd];
    if (nameDescriptor != null) descriptors.add(nameDescriptor);
    for (final mode in baseDtds.skip(1)) {
      if (descriptors.length >= 4) break;
      descriptors.add(_dtdBytesFor(mode, details, sorted)!);
    }
    while (descriptors.length < 4) {
      descriptors.add(_emptyDescriptor());
    }
    for (var i = 0; i < 4; i++) {
      out.setRange(54 + i * 18, 54 + i * 18 + 18, descriptors[i]);
    }

    out[126] = needCta ? 1 : 0;
    out[127] = _checksum(out.sublist(0, 127));

    final resultBytes = List<int>.from(out);
    if (needCta) {
      final cta = List<int>.filled(128, 0);
      cta[0] = 0x02;
      cta[1] = math.max(0x03, originalCta?.revision ?? 0x03);
      final data = <int>[];
      if (vics.isNotEmpty) {
        data.add(0x40 | vics.length);
        data.addAll(vics.map((mode) => mode.vic!));
      }
      for (final block in nonVideo) {
        data.addAll(block);
      }
      cta[2] = 4 + data.length;
      cta[3] = 0;
      var offset = 4;
      for (final byte in data) {
        cta[offset++] = byte;
      }
      for (final mode in ctaDtds) {
        cta.setRange(
          offset,
          offset + 18,
          _dtdBytesFor(mode, details, sorted)!,
        );
        offset += 18;
      }
      cta[127] = _checksum(cta.sublist(0, 127));
      resultBytes.addAll(cta);
    }

    String? note;
    if (bytes.length > 256) {
      note = '原 EDID 的额外扩展块已丢弃';
    } else if (bytes.length > 128 && originalCta == null) {
      note = '原 EDID 的非 CTA 扩展块已丢弃';
    } else if (trimmedDataBlocks) {
      note = 'CTA 数据块过多，部分已丢弃';
    }

    return EdidRebuildResult(
      hex: fromBytes(resultBytes),
      encoded: sorted.length - dropped.length,
      dropped: dropped,
      note: note,
    );
  }

  static int _modePriority(EdidTiming left, EdidTiming right) {
    if (left.preferred != right.preferred) {
      return left.preferred ? -1 : 1;
    }
    final area = left.width * left.height;
    final otherArea = right.width * right.height;
    if (area != otherArea) return otherArea.compareTo(area);
    return right.refresh.compareTo(left.refresh);
  }

  static List<int>? _dtdBytesFor(
    EdidTiming mode,
    EdidDetails details,
    Iterable<EdidTiming> pool,
  ) {
    if (mode.detailedBytes != null && mode.detailedBytes!.length == 18) {
      return _retimeDtd(mode.detailedBytes!, mode.refresh, mode.interlaced);
    }
    for (final other in pool) {
      if (other.detailedBytes == null ||
          other.width != mode.width ||
          other.height != mode.height ||
          other.interlaced != mode.interlaced) {
        continue;
      }
      return _retimeDtd(other.detailedBytes!, mode.refresh, mode.interlaced);
    }
    return _generateCvtRb(mode, details);
  }

  static List<int>? _retimeDtd(
    List<int> dtd,
    double refresh,
    bool interlaced,
  ) {
    if (dtd.length != 18) return null;
    final hActive = dtd[2] | ((dtd[4] & 0xF0) << 4);
    final hBlank = dtd[3] | ((dtd[4] & 0x0F) << 8);
    final vActive = dtd[5] | ((dtd[7] & 0xF0) << 4);
    final vBlank = dtd[6] | ((dtd[7] & 0x0F) << 8);
    final total = (hActive + hBlank) * (vActive + vBlank);
    if (total <= 0) return null;
    final clock = (total * refresh / 10000).round();
    if (clock <= 0 || clock > 0xFFFF) return null;
    final out = List<int>.from(dtd);
    out[0] = clock & 0xFF;
    out[1] = (clock >> 8) & 0xFF;
    if (interlaced) {
      out[17] |= 0x80;
    } else {
      out[17] &= 0x7F;
    }
    return out;
  }

  /// 生成 CVT-RB 详细时序，用于新增任意分辨率/刷新率。
  static List<int>? _generateCvtRb(EdidTiming mode, EdidDetails details) {
    final vActive = mode.interlaced ? mode.height ~/ 2 : mode.height;
    if (mode.width < 320 || vActive < 200) return null;
    if (mode.refresh < 20 || mode.refresh > 480) return null;
    final hTotal = mode.width + 160;
    final vTotal =
        (vActive / (1 - 0.00046 * mode.refresh)).ceil();
    if (hTotal > 4095 || vTotal > 4095 || vTotal <= vActive) return null;
    final clock = (hTotal * vTotal * mode.refresh / 10000).round();
    if (clock <= 0 || clock > 0xFFFF) return null;

    const hBlank = 160;
    const hSyncOffset = 48;
    const hSyncWidth = 32;
    const vSyncOffset = 3;
    const vSyncWidth = 6;
    final vBlank = vTotal - vActive;
    final hMm = (details.widthCm * 10).round().clamp(0, 4095);
    final vMm = (details.heightCm * 10).round().clamp(0, 4095);

    final out = List<int>.filled(18, 0);
    out[0] = clock & 0xFF;
    out[1] = (clock >> 8) & 0xFF;
    out[2] = mode.width & 0xFF;
    out[3] = hBlank & 0xFF;
    out[4] = ((mode.width >> 8) & 0x0F) << 4 | ((hBlank >> 8) & 0x0F);
    out[5] = vActive & 0xFF;
    out[6] = vBlank & 0xFF;
    out[7] = ((vActive >> 8) & 0x0F) << 4 | ((vBlank >> 8) & 0x0F);
    out[8] = hSyncOffset & 0xFF;
    out[9] = hSyncWidth & 0xFF;
    out[10] = ((vSyncOffset & 0x0F) << 4) | (vSyncWidth & 0x0F);
    out[11] = ((hSyncOffset >> 8) & 0x03) << 6 |
        ((hSyncWidth >> 8) & 0x03) << 4 |
        ((vSyncOffset >> 4) & 0x03) << 2 |
        ((vSyncWidth >> 4) & 0x03);
    out[12] = hMm & 0xFF;
    out[13] = vMm & 0xFF;
    out[14] = ((hMm >> 8) & 0x0F) << 4 | ((vMm >> 8) & 0x0F);
    out[17] = mode.interlaced ? 0x9A : 0x1A;
    return out;
  }

  static List<int>? _encodeStandardTiming(EdidTiming mode) {
    if (mode.interlaced) return null;
    if (mode.width % 8 != 0) return null;
    if (mode.width < 248 || mode.width > 2288) return null;
    final aspect = _aspectBits(mode.width, mode.height);
    if (aspect == null) return null;
    final refresh = mode.refresh.round();
    if ((mode.refresh - refresh).abs() > 0.2) return null;
    if (refresh < 60 || refresh > 123) return null;
    final first = mode.width ~/ 8 - 31;
    if (first < 0x10 || first > 0xFF) return null;
    return [first, (aspect << 6) | (refresh - 60)];
  }

  static int? _aspectBits(int width, int height) {
    if (height * 16 == width * 10) return 0;
    if (height * 4 == width * 3) return 1;
    if (height * 5 == width * 4) return 2;
    if (height * 16 == width * 9) return 3;
    return null;
  }

  static int? _establishedIndex(EdidTiming mode) {
    for (var index = 0; index < _establishedTimingTable.length; index++) {
      final entry = _establishedTimingTable[index];
      if (entry.$1 != mode.width || entry.$2 != mode.height) continue;
      if (entry.$4 != mode.interlaced) continue;
      if ((entry.$3 - mode.refresh).abs() > 0.6) continue;
      return index;
    }
    return null;
  }

  static List<int>? _descriptorByTag(List<int> bytes, int tag) {
    for (final offset in const [54, 72, 90, 108]) {
      if (offset + 18 > bytes.length) break;
      if (bytes[offset] != 0 || bytes[offset + 1] != 0) continue;
      if (bytes[offset + 3] != tag) continue;
      return bytes.sublist(offset, offset + 18);
    }
    return null;
  }

  static List<int> _emptyDescriptor() {
    return List<int>.filled(18, 0)..[3] = 0x10;
  }

  static _CtaInfo? _ctaInfo(List<int> bytes) {
    if (bytes.length < 256 || bytes[128] != 0x02) return null;
    final dtdStart = bytes[130];
    final end = math.min(256, bytes.length);
    final blocks = <List<int>>[];
    var index = 132;
    while (index < 128 + dtdStart && index < end) {
      final header = bytes[index];
      if (header == 0) break;
      final tag = header >> 5;
      final length = header & 0x1F;
      final next = index + 1 + length;
      if (next > end) break;
      if (tag != 0x02) {
        blocks.add(bytes.sublist(index, next));
      }
      index = next;
    }
    return _CtaInfo(revision: bytes[129], nonVideoBlocks: blocks);
  }

  static int _checksum(List<int> bytes) {
    var sum = 0;
    for (final byte in bytes) {
      sum += byte;
    }
    return (256 - sum % 256) % 256;
  }

  static int? _bitDepth(int videoInput) {
    return switch ((videoInput >> 4) & 0x07) {
      1 => 6,
      2 => 8,
      3 => 10,
      4 => 12,
      5 => 14,
      6 => 16,
      _ => null,
    };
  }

  static String _inputInterfaceLabel(
    int videoInput,
    bool digital,
    int versionMajor,
    int versionMinor,
  ) {
    if (!digital) return '';
    final supportsInterfaceBits =
        versionMajor > 1 || (versionMajor == 1 && versionMinor >= 4);
    if (!supportsInterfaceBits) return '';
    return switch (videoInput & 0x0F) {
      1 => 'DVI',
      2 => 'HDMI',
      3 => 'HDMI',
      5 => 'DisplayPort',
      _ => '',
    };
  }

  static String _colorFormat(int bits) {
    return switch (bits) {
      0 => 'RGB 4:4:4',
      1 => 'RGB 4:2:2',
      2 => 'RGB 4:4:4 / 4:2:2',
      _ => '未定义',
    };
  }

  static String _descriptorText(List<int> bytes, int offset) {
    final codes = <int>[];
    for (var i = offset + 5; i < offset + 18; i++) {
      final byte = bytes[i];
      if (byte == 0x0A || byte == 0x00) break;
      if (byte >= 0x20 && byte <= 0x7E) codes.add(byte);
    }
    return String.fromCharCodes(codes).trim();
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
      return _descriptorText(bytes, offset);
    }
    return '';
  }
}

class _CtaInfo {
  const _CtaInfo({required this.revision, required this.nonVideoBlocks});

  final int revision;
  final List<List<int>> nonVideoBlocks;
}

/// EDID 已建立时序表：前 16 项位于字节 35–36，最后一项是字节 37 的 bit7。
const List<(int, int, double, bool)> _establishedTimingTable = [
  (720, 400, 70.0, false),
  (720, 400, 88.0, false),
  (640, 480, 60.0, false),
  (640, 480, 67.0, false),
  (640, 480, 72.0, false),
  (640, 480, 75.0, false),
  (800, 600, 56.0, false),
  (800, 600, 60.0, false),
  (800, 600, 72.0, false),
  (800, 600, 75.0, false),
  (832, 624, 75.0, false),
  (1024, 768, 87.0, true),
  (1024, 768, 60.0, false),
  (1024, 768, 70.0, false),
  (1024, 768, 75.0, false),
  (1280, 1024, 75.0, false),
  (1152, 870, 75.0, false),
];

/// CTA-861 VIC → (宽, 高, 刷新率, 是否隔行)。
///
/// 只收录常见的 1–38 与 60–64、93–102；未收录的 VIC 会被忽略，
/// 避免为不认识的值编造分辨率。
const Map<int, (int, int, int, bool)> _ctaTimings = {
  1: (640, 480, 60, false),
  2: (720, 480, 60, false),
  3: (720, 480, 60, false),
  4: (1280, 720, 60, false),
  5: (1920, 1080, 60, true),
  6: (1440, 480, 60, true),
  7: (1440, 480, 60, true),
  8: (1440, 240, 60, false),
  9: (1440, 240, 60, false),
  10: (2880, 480, 60, true),
  11: (2880, 480, 60, true),
  12: (2880, 240, 60, false),
  13: (2880, 240, 60, false),
  14: (1440, 480, 60, false),
  15: (1440, 480, 60, false),
  16: (1920, 1080, 60, false),
  17: (720, 576, 50, false),
  18: (720, 576, 50, false),
  19: (1280, 720, 50, false),
  20: (1920, 1080, 50, true),
  21: (1440, 576, 50, true),
  22: (1440, 576, 50, true),
  23: (1440, 288, 50, false),
  24: (1440, 288, 50, false),
  25: (2880, 576, 50, true),
  26: (2880, 576, 50, true),
  27: (2880, 288, 50, false),
  28: (2880, 288, 50, false),
  29: (1440, 576, 50, false),
  30: (1440, 576, 50, false),
  31: (1920, 1080, 50, false),
  32: (1920, 1080, 24, false),
  33: (1920, 1080, 25, false),
  34: (1920, 1080, 30, false),
  35: (2880, 480, 60, false),
  36: (2880, 576, 50, false),
  37: (2880, 480, 60, false),
  38: (2880, 576, 50, false),
  60: (1280, 720, 24, false),
  61: (1280, 720, 25, false),
  62: (1280, 720, 30, false),
  63: (1920, 1080, 120, false),
  64: (1920, 1080, 100, false),
  93: (3840, 2160, 24, false),
  94: (3840, 2160, 25, false),
  95: (3840, 2160, 30, false),
  96: (3840, 2160, 50, false),
  97: (3840, 2160, 60, false),
  98: (4096, 2160, 24, false),
  99: (4096, 2160, 25, false),
  100: (4096, 2160, 30, false),
  101: (4096, 2160, 50, false),
  102: (4096, 2160, 60, false),
};
