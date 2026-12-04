import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:quickefi/utils/vmware/dmg_converter.dart';

void main() {
  test('parseTrailer 读取 koly 字段并拒绝非 DMG', () {
    final trailer = _koly(
      dataForkLength: 4096,
      xmlOffset: 4096,
      xmlLength: 512,
      sectorCount: 8,
    );
    final info = DmgConverter.parseTrailer(trailer);
    expect(info.dataForkOffset, 0);
    expect(info.dataForkLength, 4096);
    expect(info.xmlOffset, 4096);
    expect(info.xmlLength, 512);
    expect(info.sectorCount, 8);
    expect(info.virtualSize, 4096);

    expect(
      () => DmgConverter.parseTrailer(Uint8List(512)),
      throwsA(isA<DmgException>()),
    );
  });

  test('parseBlockTable 解析 204 字节表头与 run 描述符', () {
    final run = _blkx(
      sectorNumber: 40,
      sectorCount: 64,
      dataOffset: 123,
      runs: [_run(type: 0x80000005, sector: 0, count: 64, offset: 7, length: 99)],
    );
    final table = DmgConverter.parseBlockTable(run);
    expect(table.sectorNumber, 40);
    expect(table.sectorCount, 64);
    expect(table.dataOffset, 123);
    expect(table.runs.length, 1);
    expect(table.runs.single.isZlib, isTrue);
    expect(table.runs.single.bytes, 64 * 512);
    expect(table.runs.single.offset, 7);
    expect(table.runs.single.length, 99);
  });

  test('toFlatVmdk 还原原始扇区并生成 monolithicFlat 描述文件', () async {
    final temp = Directory.systemTemp.createTempSync('quickefi-dmg-test');
    addTearDown(() => temp.deleteSync(recursive: true));

    final gpt = Uint8List(512)..fillRange(0, 512, 0xAA);
    final payload = Uint8List(1024);
    for (var index = 0; index < payload.length; index++) {
      payload[index] = index % 251;
    }
    final gptChunk = ZLibCodec().encode(gpt);
    final payloadChunk = ZLibCodec().encode(payload);

    final table0 = _blkx(
      sectorNumber: 0,
      sectorCount: 1,
      dataOffset: 0,
      runs: [_run(type: 0x00000002, sector: 0, count: 1, offset: 0, length: 0)],
    );
    final table1 = _blkx(
      sectorNumber: 1,
      sectorCount: 1,
      dataOffset: 0,
      runs: [
        _run(
          type: 0x80000005,
          sector: 0,
          count: 1,
          offset: 0,
          length: gptChunk.length,
        ),
      ],
    );
    final table2 = _blkx(
      sectorNumber: 2,
      sectorCount: 2,
      dataOffset: gptChunk.length,
      runs: [
        _run(
          type: 0x80000005,
          sector: 0,
          count: 2,
          offset: 0,
          length: payloadChunk.length,
        ),
      ],
    );

    final xml = _plist([table0, table1, table2]);
    final dataFork = <int>[...gptChunk, ...payloadChunk];
    final xmlBytes = utf8.encode(xml);
    final fileBytes = <int>[
      ...dataFork,
      ...xmlBytes,
      ..._koly(
        dataForkLength: dataFork.length,
        xmlOffset: dataFork.length,
        xmlLength: xmlBytes.length,
        sectorCount: 4,
      ),
    ];

    final dmg = File(p.join(temp.path, 'BaseSystem.dmg'));
    await dmg.writeAsBytes(fileBytes, flush: true);

    double? progress;
    final descriptor = await DmgConverter.toFlatVmdk(
      dmg: dmg,
      descriptorPath: p.join(temp.path, 'installer.vmdk'),
      onProgress: (fraction, stage) => progress = fraction,
    );

    final flat = File(p.join(temp.path, 'installer-flat.vmdk'));
    expect(await flat.exists(), isTrue);
    final raw = await flat.readAsBytes();
    expect(raw.length, 4 * 512);
    expect(raw.sublist(0, 512).every((byte) => byte == 0), isTrue);
    expect(raw.sublist(512, 1024).every((byte) => byte == 0xAA), isTrue);
    expect(raw.sublist(1024), payload);
    expect(progress, 1);

    final text = await descriptor.readAsString();
    expect(text, contains('createType="monolithicFlat"'));
    expect(text, contains('RW 4 FLAT "installer-flat.vmdk" 0'));
    expect(text, contains('ddb.adapterType = "lsilogic"'));
  });

  test('不支持的压缩类型给出明确错误', () async {
    final temp = Directory.systemTemp.createTempSync('quickefi-dmg-adc');
    addTearDown(() => temp.deleteSync(recursive: true));
    final table = _blkx(
      sectorNumber: 0,
      sectorCount: 1,
      dataOffset: 0,
      runs: [_run(type: 0x80000004, sector: 0, count: 1, offset: 0, length: 4)],
    );
    final xml = _plist([table]);
    final xmlBytes = utf8.encode(xml);
    final dmg = File(p.join(temp.path, 'old.dmg'));
    await dmg.writeAsBytes([
      ...List<int>.filled(8, 1),
      ...xmlBytes,
      ..._koly(
        dataForkLength: 8,
        xmlOffset: 8,
        xmlLength: xmlBytes.length,
        sectorCount: 1,
      ),
    ]);
    await expectLater(
      DmgConverter.toFlatVmdk(
        dmg: dmg,
        descriptorPath: p.join(temp.path, 'old.vmdk'),
      ),
      throwsA(
        isA<DmgException>().having(
          (error) => error.message,
          'message',
          contains('ADC'),
        ),
      ),
    );
  });
}

Uint8List _koly({
  required int dataForkLength,
  required int xmlOffset,
  required int xmlLength,
  required int sectorCount,
}) {
  final bytes = Uint8List(512);
  final view = ByteData.sublistView(bytes);
  bytes.setRange(0, 4, ascii.encode('koly'));
  view.setUint32(4, 4, Endian.big);
  view.setUint32(8, 512, Endian.big);
  view.setUint32(12, 1, Endian.big);
  _u64(view, 24, 0);
  _u64(view, 32, dataForkLength);
  view.setUint32(56, 1, Endian.big);
  view.setUint32(60, 1, Endian.big);
  _u64(view, 216, xmlOffset);
  _u64(view, 224, xmlLength);
  view.setUint32(488, 1, Endian.big);
  _u64(view, 492, sectorCount);
  return bytes;
}

Uint8List _blkx({
  required int sectorNumber,
  required int sectorCount,
  required int dataOffset,
  required List<Uint8List> runs,
}) {
  final bytes = Uint8List(204 + runs.length * 40);
  final view = ByteData.sublistView(bytes);
  bytes.setRange(0, 4, ascii.encode('mish'));
  view.setUint32(4, 1, Endian.big);
  _u64(view, 8, sectorNumber);
  _u64(view, 16, sectorCount);
  _u64(view, 24, dataOffset);
  view.setUint32(32, 0, Endian.big);
  view.setUint32(36, runs.length, Endian.big);
  view.setUint32(200, 512, Endian.big);
  for (var index = 0; index < runs.length; index++) {
    bytes.setRange(204 + index * 40, 204 + (index + 1) * 40, runs[index]);
  }
  return bytes;
}

Uint8List _run({
  required int type,
  required int sector,
  required int count,
  required int offset,
  required int length,
}) {
  final bytes = Uint8List(40);
  final view = ByteData.sublistView(bytes);
  view.setUint32(0, type, Endian.big);
  _u64(view, 8, sector);
  _u64(view, 16, count);
  _u64(view, 24, offset);
  _u64(view, 32, length);
  return bytes;
}

String _plist(List<Uint8List> tables) {
  final buffer = StringBuffer()
    ..writeln('<?xml version="1.0" encoding="UTF-8"?>')
    ..writeln('<plist version="1.0">')
    ..writeln('<dict>')
    ..writeln('<key>resource-fork</key>')
    ..writeln('<dict>')
    ..writeln('<key>blkx</key>')
    ..writeln('<array>');
  for (final table in tables) {
    buffer
      ..writeln('<dict>')
      ..writeln('<key>Data</key>')
      ..writeln('<data>${base64Encode(table)}</data>')
      ..writeln('</dict>');
  }
  buffer
    ..writeln('</array>')
    ..writeln('</dict>')
    ..writeln('</dict>')
    ..writeln('</plist>');
  return buffer.toString();
}

void _u64(ByteData view, int offset, int value) {
  view.setUint64(offset, value, Endian.big);
}
