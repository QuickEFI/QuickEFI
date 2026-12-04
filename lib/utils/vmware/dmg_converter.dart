import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:path/path.dart' as p;
import 'package:quickefi/utils/log/log.dart';
import 'package:xml/xml.dart';

/// DMG 解析或转换失败。
class DmgException implements Exception {
  const DmgException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// UDIF（.dmg）尾部 `koly` 块中的关键字段。
class DmgTrailer {
  const DmgTrailer({
    required this.dataForkOffset,
    required this.dataForkLength,
    required this.xmlOffset,
    required this.xmlLength,
    required this.sectorCount,
  });

  final int dataForkOffset;
  final int dataForkLength;
  final int xmlOffset;
  final int xmlLength;
  final int sectorCount;

  int get virtualSize => sectorCount * 512;
}

/// `blkx` 中的一段数据（run）。
class DmgRun {
  const DmgRun({
    required this.type,
    required this.sectorNumber,
    required this.sectorCount,
    required this.offset,
    required this.length,
  });

  final int type;
  final int sectorNumber;
  final int sectorCount;
  final int offset;
  final int length;

  bool get isZero => type == 0x00000000;

  bool get isRaw => type == 0x00000001;

  bool get isIgnore => type == 0x00000002;

  bool get isComment => type == 0x7FFFFFFE;

  bool get isTerminator => type == 0xFFFFFFFF;

  bool get isZlib => type == 0x80000005;

  bool get isBzip2 => type == 0x80000006;

  bool get isAdc => type == 0x80000004;

  int get bytes => sectorCount * 512;
}

/// 一个 `blkx` 分区表：描述磁盘中某段扇区如何从数据区还原。
class DmgBlockTable {
  const DmgBlockTable({
    required this.sectorNumber,
    required this.sectorCount,
    required this.dataOffset,
    required this.runs,
  });

  final int sectorNumber;
  final int sectorCount;
  final int dataOffset;
  final List<DmgRun> runs;
}

/// 把 Apple UDIF 磁盘镜像（.dmg）转换为 VMware 可直接使用的 flat VMDK。
///
/// macOS 恢复镜像（`BaseSystem.dmg`）就是一份完整的 GPT 磁盘镜像，只是按
/// zlib/bzip2 分块压缩。还原为裸扇区后再写一个 monolithicFlat 描述文件，
/// VMware 就能把它当作普通硬盘启动。
class DmgConverter {
  const DmgConverter._();

  /// 读取 DMG 尾部 512 字节的 `koly` 结构。
  static DmgTrailer parseTrailer(Uint8List trailer) {
    if (trailer.length < 512) {
      throw const DmgException('DMG 文件过小，无法读取尾部信息');
    }
    if (String.fromCharCodes(trailer.sublist(0, 4)) != 'koly') {
      throw const DmgException('不是有效的 DMG 镜像（缺少 koly 标记）');
    }
    final bytes = ByteData.sublistView(trailer);
    return DmgTrailer(
      dataForkOffset: _u64(bytes, 24),
      dataForkLength: _u64(bytes, 32),
      xmlOffset: _u64(bytes, 216),
      xmlLength: _u64(bytes, 224),
      sectorCount: _u64(bytes, 492),
    );
  }

  /// 从 DMG 的属性列表（resource-fork/blkx）中解析所有分区表。
  static List<DmgBlockTable> parseBlockTables(String xmlText) {
    final XmlDocument document;
    try {
      document = XmlDocument.parse(xmlText);
    } catch (error) {
      throw DmgException('DMG 属性列表解析失败：$error');
    }
    final root = document.rootElement.childElements
        .where((element) => element.name.local == 'dict')
        .toList();
    if (root.isEmpty) throw const DmgException('DMG 属性列表缺少根字典');
    final resourceFork = _dictValue(root.first, 'resource-fork');
    if (resourceFork == null) throw const DmgException('DMG 缺少 resource-fork');
    final blkx = _dictValue(resourceFork, 'blkx');
    if (blkx == null) throw const DmgException('DMG 缺少 blkx 分区表');

    final result = <DmgBlockTable>[];
    for (final entry in blkx.childElements) {
      if (entry.name.local != 'dict') continue;
      final data = _dictValue(entry, 'Data');
      if (data == null) continue;
      final raw = data.innerText.replaceAll(RegExp(r'\s+'), '');
      if (raw.isEmpty) continue;
      try {
        result.add(parseBlockTable(base64Decode(raw)));
      } catch (error) {
        Log('跳过无法解析的 DMG blkx: $error');
      }
    }
    if (result.isEmpty) throw const DmgException('DMG 中没有可用的分区表');
    return result;
  }

  /// 解析单个 `mish` 分区表。
  ///
  /// 表头固定 204 字节（校验和之后还有一个 4 字节块大小字段），
  /// 随后是每条 40 字节的 run 描述符。
  static DmgBlockTable parseBlockTable(List<int> data) {
    if (data.length < 204) throw const DmgException('blkx 分区表过短');
    final bytes = Uint8List.fromList(data);
    if (String.fromCharCodes(bytes.sublist(0, 4)) != 'mish') {
      throw const DmgException('blkx 分区表缺少 mish 标记');
    }
    final view = ByteData.sublistView(bytes);
    final sectorNumber = _u64(view, 8);
    final sectorCount = _u64(view, 16);
    final dataOffset = _u64(view, 24);
    final count = view.getUint32(36, Endian.big);

    final runs = <DmgRun>[];
    for (var index = 0; index < count; index++) {
      final offset = 204 + index * 40;
      if (offset + 40 > bytes.length) break;
      runs.add(
        DmgRun(
          type: view.getUint32(offset, Endian.big),
          sectorNumber: _u64(view, offset + 8),
          sectorCount: _u64(view, offset + 16),
          offset: _u64(view, offset + 24),
          length: _u64(view, offset + 32),
        ),
      );
    }
    return DmgBlockTable(
      sectorNumber: sectorNumber,
      sectorCount: sectorCount,
      dataOffset: dataOffset,
      runs: runs,
    );
  }

  /// 还原 DMG 并写出 `<descriptor>` + `<descriptor>-flat.vmdk`。
  ///
  /// [descriptorPath] 是 VMware 使用的 .vmdk 描述文件路径。
  static Future<File> toFlatVmdk({
    required File dmg,
    required String descriptorPath,
    void Function(double fraction, String stage)? onProgress,
  }) async {
    if (!await dmg.exists()) {
      throw DmgException('DMG 文件不存在：${dmg.path}');
    }
    final totalSize = await dmg.length();
    if (totalSize < 512) throw const DmgException('DMG 文件不完整');

    final input = await dmg.open();
    try {
      final trailerBytes = await _readAt(input, totalSize - 512, 512);
      final trailer = parseTrailer(trailerBytes);
      if (trailer.xmlLength <= 0 || trailer.xmlOffset <= 0) {
        throw const DmgException('DMG 缺少属性列表，无法还原');
      }
      final xmlBytes = await _readAt(
        input,
        trailer.xmlOffset,
        trailer.xmlLength,
      );
      final tables = parseBlockTables(utf8.decode(xmlBytes, allowMalformed: true));
      final virtualSize = trailer.virtualSize;
      if (virtualSize <= 0) throw const DmgException('DMG 虚拟磁盘大小无效');

      final flat = File(
        p.join(
          p.dirname(descriptorPath),
          '${p.basenameWithoutExtension(descriptorPath)}-flat.vmdk',
        ),
      );
      await flat.parent.create(recursive: true);
      if (await flat.exists()) await flat.delete();

      final output = await flat.open(mode: FileMode.write);
      try {
        await output.truncate(virtualSize);
        var processed = 0;
        for (final table in tables) {
          for (final run in table.runs) {
            if (run.isTerminator || run.isComment || run.isIgnore) continue;
            final target =
                (table.sectorNumber + run.sectorNumber) * 512;
            final length = run.isRaw
                ? (run.bytes > 0 ? run.bytes : run.length)
                : run.bytes;
            if (target < 0 || target + length > virtualSize) {
              // 超出虚拟磁盘范围的元数据块直接跳过。
              continue;
            }
            if (run.isZero) {
              processed += length;
              continue;
            }
            final sourceOffset =
                trailer.dataForkOffset + table.dataOffset + run.offset;
            if (sourceOffset + run.length > totalSize) {
              throw const DmgException('DMG 数据区被截断，文件可能不完整');
            }
            final chunk = await _readAt(input, sourceOffset, run.length);
            final decoded = _decode(run, chunk, length);
            await output.setPosition(target);
            await output.writeFrom(decoded);
            processed += decoded.length;
            final fraction = processed / virtualSize;
            onProgress?.call(
              fraction.clamp(0, 1).toDouble(),
              '还原磁盘 ${(fraction * 100).toStringAsFixed(1)}%',
            );
          }
        }
      } finally {
        await output.close();
      }

      final descriptor = File(descriptorPath);
      await descriptor.writeAsString(
        _descriptor(sectorCount: trailer.sectorCount, flat: flat),
        flush: true,
      );
      onProgress?.call(1, '安装盘已就绪');
      return descriptor;
    } finally {
      await input.close();
    }
  }

  static List<int> _decode(DmgRun run, Uint8List chunk, int expected) {
    if (run.isRaw) return chunk;
    if (run.isZlib) {
      try {
        final result = ZLibCodec().decode(chunk);
        return _trim(result, expected);
      } catch (error) {
        throw DmgException('zlib 解压失败：$error');
      }
    }
    if (run.isBzip2) {
      final result = BZip2Decoder().decodeBytes(chunk);
      return _trim(result, expected);
    }
    if (run.isAdc) {
      throw const DmgException('该 DMG 使用 ADC 压缩（旧版镜像），暂不支持自动转换');
    }
    throw DmgException(
      '不支持的 DMG 数据块类型：0x${run.type.toRadixString(16).toUpperCase()}',
    );
  }

  static List<int> _trim(List<int> data, int expected) {
    if (expected <= 0 || data.length == expected) return data;
    if (data.length > expected) return data.sublist(0, expected);
    final padded = Uint8List(expected)..setRange(0, data.length, data);
    return padded;
  }

  static Future<Uint8List> _readAt(
    RandomAccessFile file,
    int offset,
    int length,
  ) async {
    await file.setPosition(offset);
    final buffer = BytesBuilder(copy: false);
    var remaining = length;
    while (remaining > 0) {
      final chunk = await file.read(remaining);
      if (chunk.isEmpty) break;
      buffer.add(chunk);
      remaining -= chunk.length;
    }
    final bytes = buffer.takeBytes();
    if (bytes.length < length) {
      throw const DmgException('DMG 读取越界，文件可能不完整');
    }
    return bytes;
  }

  static int _u64(ByteData view, int offset) =>
      view.getUint64(offset, Endian.big);

  static XmlElement? _dictValue(XmlElement dict, String key) {
    final children = dict.childElements.toList();
    for (var index = 0; index < children.length; index++) {
      final element = children[index];
      if (element.name.local != 'key' || element.innerText.trim() != key) {
        continue;
      }
      if (index + 1 >= children.length) return null;
      return children[index + 1];
    }
    return null;
  }

  static String _descriptor({
    required int sectorCount,
    required File flat,
  }) {
    const heads = 255;
    const sectors = 63;
    final cylinders = (sectorCount / (heads * sectors)).ceil();
    return '''
# Disk DescriptorFile
version=1
encoding="UTF-8"
CID=fffffffe
parentCID=ffffffff
createType="monolithicFlat"

# Extent description
RW $sectorCount FLAT "${p.basename(flat.path)}" 0

# The Disk Data Base
#DDB

ddb.adapterType = "lsilogic"
ddb.geometry.cylinders = "${cylinders < 1 ? 1 : cylinders}"
ddb.geometry.heads = "$heads"
ddb.geometry.sectors = "$sectors"
ddb.virtualHWVersion = "19"
''';
  }
}
