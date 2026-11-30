import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:quickefi/utils/config/support/edid_utils.dart';
import 'package:quickefi/utils/image/image_market.dart';
import 'package:quickefi/utils/storage/partition_service.dart';
import 'package:quickefi/utils/theme/oc_theme_service.dart';

List<int> _sampleEdid() {
  final bytes = List<int>.filled(128, 0);
  bytes[1] = 0xFF;
  bytes[2] = 0xFF;
  bytes[3] = 0xFF;
  bytes[4] = 0xFF;
  bytes[5] = 0xFF;
  bytes[6] = 0xFF;
  // 制造商 DEL：D=4, E=5, L=12
  final manufacturer = (4 << 10) | (5 << 5) | 12;
  bytes[8] = (manufacturer >> 8) & 0xFF;
  bytes[9] = manufacturer & 0xFF;
  bytes[10] = 0xB8;
  bytes[11] = 0x40;
  bytes[12] = 0x34;
  bytes[16] = 1;
  bytes[17] = 30; // 2020 年
  // 首个详细时序：1920 × 1080
  bytes[54] = 0xD0;
  bytes[55] = 0x23;
  bytes[56] = 0x80;
  bytes[57] = 0x18;
  bytes[58] = 0x71;
  bytes[59] = 0x38;
  bytes[60] = 0x2D;
  bytes[61] = 0x40;
  // 显示名描述符
  bytes[72] = 0x00;
  bytes[73] = 0x00;
  bytes[74] = 0x00;
  bytes[75] = 0xFC;
  bytes[76] = 0x00;
  const name = 'TESTMON';
  for (var i = 0; i < name.length; i++) {
    bytes[77 + i] = name.codeUnitAt(i);
  }
  bytes[77 + name.length] = 0x0A;
  return bytes;
}

void main() {
  group('EdidUtils', () {
    test('解析制造商、分辨率与显示名', () {
      final hex = EdidUtils.fromBytes(_sampleEdid());
      final summary = EdidUtils.parse(hex);
      expect(summary, isNotNull);
      expect(summary!.manufacturer, 'DEL');
      expect(summary.width, 1920);
      expect(summary.height, 1080);
      expect(summary.resolution, '1920 × 1080');
      expect(summary.displayName, 'TESTMON');
      expect(summary.year, 2020);
    });

    test('忽略空格、逗号与换行', () {
      final hex = EdidUtils.fromBytes(_sampleEdid());
      final messy = hex
          .replaceAllMapped(
            RegExp(r'.{32}'),
            (match) => '${match.group(0)}\n',
          )
          .replaceAll('\n', '\n, ');
      expect(EdidUtils.normalize(messy), hex);
      expect(EdidUtils.validate(messy), isNull);
    });

    test('长度不合法时给出提示', () {
      expect(EdidUtils.validate('00FF'), isNotNull);
      expect(EdidUtils.validate('ZZ'), isNotNull);
      expect(EdidUtils.isValid('00FF'), isFalse);
    });

    test('头部不合法时解析返回 null', () {
      final bytes = List<int>.filled(128, 0);
      expect(EdidUtils.parse(EdidUtils.fromBytes(bytes)), isNull);
    });
  });

  group('主题市场索引', () {
    test('解析 schema 与 mirrors', () {
      final index = ThemeMarketIndex.parse(
        jsonEncode({
          'schema': 1,
          'themes': [
            {
              'id': 'vendor.dark',
              'name': 'Dark',
              'author': 'me',
              'version': '1.0.0',
              'variant': r'Vendor\Dark',
              'download': 'https://example.com/dark.zip',
              'mirrors': ['https://mirror.example.com/dark.zip'],
              'sha256': 'abc',
              'size': 1024,
              'tags': ['dark'],
            },
          ],
        }),
      );
      expect(index.themes, hasLength(1));
      expect(index.themes.first.downloadUrls, hasLength(2));
      expect(index.themes.first.variant, r'Vendor\Dark');
      expect(index.themes.first.tags, ['dark']);
    });

    test('缺少 download 的条目被忽略', () {
      final index = ThemeMarketIndex.parse(
        jsonEncode({
          'schema': 1,
          'themes': [
            {'id': 'a', 'name': 'A'},
          ],
        }),
      );
      expect(index.themes, isEmpty);
    });

    test('不支持的 schema 抛出格式错误', () {
      expect(
        () => ThemeMarketIndex.parse(jsonEncode({'schema': 9, 'themes': []})),
        throwsFormatException,
      );
    });
  });

  group('镜像索引', () {
    test('按 type 识别四种镜像并生成文件名', () {
      final index = ImageMarketIndex.parse(
        jsonEncode({
          'schema': 1,
          'images': [
            {
              'id': 'macos-sonoma',
              'name': 'Sonoma',
              'type': 'dmg',
              'urls': ['https://example.com/a.dmg'],
            },
            {
              'id': 'win11',
              'name': 'Windows 11',
              'type': 'iso',
              'urls': ['https://example.com/b.iso'],
            },
            {
              'id': 'restore',
              'name': 'RDR',
              'type': 'rdr',
              'urls': ['https://example.com/c.rdr'],
            },
            {
              'id': 'legacy',
              'name': 'CDR',
              'type': 'cdr',
              'urls': ['https://example.com/d.cdr'],
            },
          ],
        }),
      );
      expect(index.images.map((item) => item.kind).toList(), [
        ImageKind.dmg,
        ImageKind.iso,
        ImageKind.rdr,
        ImageKind.cdr,
      ]);
      expect(index.images.first.fileName, 'macos-sonoma.dmg');
      expect(index.images[2].fileName, 'restore.rdr');
    });

    test('没有 urls 的条目被忽略', () {
      final index = ImageMarketIndex.parse(
        jsonEncode({
          'schema': 1,
          'images': [
            {'id': 'x', 'type': 'dmg'},
          ],
        }),
      );
      expect(index.images, isEmpty);
    });
  });

  group('ESP 判定', () {
    test('GPT 类型命中', () {
      expect(
        DiskPartition.looksLikeEsp(
          type: 'Basic',
          gptType: '{c12a7328-f81f-11d2-ba4b-00a0c93ec93b}',
          label: '',
          fileSystem: '',
        ),
        isTrue,
      );
    });

    test('分区类型或卷标命中', () {
      expect(
        DiskPartition.looksLikeEsp(
          type: 'System',
          gptType: '',
          label: '',
          fileSystem: '',
        ),
        isTrue,
      );
      expect(
        DiskPartition.looksLikeEsp(
          type: 'Basic',
          gptType: '',
          label: 'EFI',
          fileSystem: 'FAT32',
        ),
        isTrue,
      );
    });

    test('普通数据分区不命中', () {
      expect(
        DiskPartition.looksLikeEsp(
          type: 'Basic',
          gptType: '',
          label: 'DATA',
          fileSystem: 'NTFS',
        ),
        isFalse,
      );
    });
  });
}
