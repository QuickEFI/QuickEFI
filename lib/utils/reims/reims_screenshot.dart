import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;

/// 虚拟机画面抓取。
///
/// Reims-Go 在虚拟机目录里放了一个 QMP 套接字（`qmp.sock`），
/// 通过 `screendump` 可以取到当前帧（PPM）。这里把 PPM 解码后
/// 重新编码为 PNG，供页面直接显示。
///
/// 只在虚拟机**已经运行**时工作，不会启动或干扰虚拟机；
/// 失败一律返回 null，不影响页面其它功能。
class ReimsScreenshot {
  const ReimsScreenshot._();

  static const String socketName = 'qmp.sock';

  /// 抓取一帧并写入 [targetPath]，同时返回 PNG 字节；失败返回 null。
  static Future<Uint8List?> capture({
    required String vmDirectory,
    required String targetPath,
    Duration timeout = const Duration(seconds: 6),
  }) async {
    final socketFile = File(p.join(vmDirectory, socketName));
    if (!await socketFile.exists()) return null;
    final ppm = File('$targetPath.ppm');
    try {
      final dumped = await _screendump(socketFile.path, ppm.path, timeout);
      if (!dumped) return null;
      for (var attempt = 0; attempt < 10; attempt++) {
        if (await ppm.exists() && await ppm.length() > 16) break;
        await Future<void>.delayed(const Duration(milliseconds: 120));
      }
      if (!await ppm.exists()) return null;
      final frame = decodePpm(await ppm.readAsBytes());
      if (frame == null) return null;
      final png = encodePng(frame.width, frame.height, frame.rgb);
      final target = File(targetPath);
      await target.parent.create(recursive: true);
      await target.writeAsBytes(png, flush: true);
      return png;
    } catch (_) {
      return null;
    } finally {
      try {
        if (await ppm.exists()) await ppm.delete();
      } catch (_) {}
    }
  }

  static Future<bool> _screendump(
    String socketPath,
    String outPath,
    Duration timeout,
  ) async {
    Socket? socket;
    try {
      socket = await Socket.connect(
        InternetAddress(socketPath, type: InternetAddressType.unix),
        0,
        timeout: timeout,
      );
      final lines = _LineReader(
        socket.cast<List<int>>().transform(utf8.decoder).transform(
              const LineSplitter(),
            ),
      );
      // QMP 先发问候，再允许命令。
      await lines.next(timeout);
      socket.write('${jsonEncode({'execute': 'qmp_capabilities'})}\r\n');
      await lines.next(timeout);
      socket.write(
        '${jsonEncode({
              'execute': 'human-monitor-command',
              'arguments': {
                'command-line': 'screendump ${outPath.replaceAll('\\', '/')}',
              },
            })}\r\n',
      );
      final deadline = DateTime.now().add(timeout);
      while (DateTime.now().isBefore(deadline)) {
        final reply = await lines.next(timeout);
        if (reply.contains('"error"')) return false;
        if (reply.contains('"return"')) return true;
      }
      return false;
    } finally {
      socket?.destroy();
    }
  }

  /// 解析 QEMU 的 `screendump` 输出（二进制 PPM / P6）。
  static ({int width, int height, Uint8List rgb})? decodePpm(Uint8List bytes) {
    var index = 0;

    String? token() {
      while (index < bytes.length) {
        final byte = bytes[index];
        if (byte == 0x23) {
          while (index < bytes.length && bytes[index] != 0x0A) {
            index++;
          }
          continue;
        }
        if (byte == 0x20 || byte == 0x0A || byte == 0x0D || byte == 0x09) {
          index++;
          continue;
        }
        break;
      }
      final start = index;
      while (index < bytes.length) {
        final byte = bytes[index];
        if (byte == 0x20 || byte == 0x0A || byte == 0x0D || byte == 0x09) break;
        index++;
      }
      if (index <= start) return null;
      try {
        return ascii.decode(bytes.sublist(start, index));
      } catch (_) {
        return null;
      }
    }

    if (token() != 'P6') return null;
    final width = int.tryParse(token() ?? '');
    final height = int.tryParse(token() ?? '');
    final maxValue = int.tryParse(token() ?? '');
    if (width == null || height == null || maxValue != 255) return null;
    if (width <= 0 || height <= 0) return null;
    // 头部与二进制之间只允许一个空白字符。
    index++;
    final length = width * height * 3;
    if (index + length > bytes.length) return null;
    return (
      width: width,
      height: height,
      rgb: Uint8List.sublistView(bytes, index, index + length),
    );
  }

  /// 把 RGB 像素编码为 PNG（8 位真彩、无交错、filter 0）。
  static Uint8List encodePng(int width, int height, Uint8List rgb) {
    final expected = width * height * 3;
    final pixels = rgb.length == expected ? rgb : _pad(rgb, expected);
    final raw = BytesBuilder(copy: false);
    for (var row = 0; row < height; row++) {
      raw.addByte(0);
      raw.add(Uint8List.sublistView(
          pixels, row * width * 3, (row + 1) * width * 3));
    }
    final compressed = ZLibCodec(level: 6).encode(raw.takeBytes());

    final output = BytesBuilder(copy: false);
    output.add(const [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]);
    final header = ByteData(13)
      ..setUint32(0, width)
      ..setUint32(4, height)
      ..setUint8(8, 8)
      ..setUint8(9, 2)
      ..setUint8(10, 0)
      ..setUint8(11, 0)
      ..setUint8(12, 0);
    _writeChunk(output, 'IHDR', header.buffer.asUint8List());
    _writeChunk(output, 'IDAT', compressed);
    _writeChunk(output, 'IEND', Uint8List(0));
    return output.takeBytes();
  }

  static Uint8List _pad(Uint8List source, int length) {
    final result = Uint8List(length);
    result.setRange(0, source.length > length ? length : source.length, source);
    return result;
  }

  static void _writeChunk(BytesBuilder output, String type, List<int> data) {
    final typeBytes = ascii.encode(type);
    output.add(_u32(data.length));
    output.add(typeBytes);
    output.add(data);
    final crcInput = Uint8List(typeBytes.length + data.length)
      ..setRange(0, typeBytes.length, typeBytes)
      ..setRange(typeBytes.length, typeBytes.length + data.length, data);
    output.add(_u32(_crc32(crcInput)));
  }

  static Uint8List _u32(int value) => Uint8List(4)
    ..[0] = (value >> 24) & 0xFF
    ..[1] = (value >> 16) & 0xFF
    ..[2] = (value >> 8) & 0xFF
    ..[3] = value & 0xFF;

  static final Uint32List _crcTable = _buildCrcTable();

  static Uint32List _buildCrcTable() {
    final table = Uint32List(256);
    for (var n = 0; n < 256; n++) {
      var c = n;
      for (var k = 0; k < 8; k++) {
        c = (c & 1) == 1 ? 0xEDB88320 ^ (c >> 1) : c >> 1;
      }
      table[n] = c;
    }
    return table;
  }

  static int _crc32(List<int> data) {
    var crc = 0xFFFFFFFF;
    for (final byte in data) {
      crc = _crcTable[(crc ^ byte) & 0xFF] ^ (crc >> 8);
    }
    return (crc ^ 0xFFFFFFFF) & 0xFFFFFFFF;
  }
}

class _LineReader {
  _LineReader(Stream<String> stream)
      : _iterator = StreamIterator<String>(stream);

  final StreamIterator<String> _iterator;

  Future<String> next(Duration timeout) async {
    if (await _iterator.moveNext().timeout(timeout)) return _iterator.current;
    throw const SocketException('QMP 连接已关闭');
  }
}
