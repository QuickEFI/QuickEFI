import 'package:flutter_test/flutter_test.dart';
import 'package:quickefi/utils/image/mac_os_index.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('内置索引覆盖 Lion 到 Tahoe，三类来源字段完整', () async {
    final index = await MacOsIndexService.loadBuiltin();
    expect(index.releases.length, greaterThanOrEqualTo(15));

    final ids = index.releases.map((release) => release.id).toList();
    expect(ids.first, 'lion');
    expect(ids.last, 'tahoe');

    for (final release in index.releases) {
      expect(release.id, isNotEmpty);
      expect(release.name, isNotEmpty);
      expect(release.major, isNotEmpty);
      expect(release.versions, isNotEmpty);
      expect(release.defaultVersion, isNotNull);

      final online = release.online;
      if (online != null) {
        expect(online.boardId, isNotEmpty, reason: release.id);
        expect(online.mlb, isNotEmpty, reason: release.id);
        expect(online.osType, isNotEmpty, reason: release.id);
      }

      for (final version in release.versions) {
        expect(version.version, isNotEmpty, reason: release.id);
        final offline = version.offline;
        if (offline != null) {
          expect(offline.url, startsWith('https://'), reason: version.id);
          expect(offline.size, greaterThan(0), reason: version.id);
        }
        final recovery = version.recovery;
        if (recovery != null) {
          expect(recovery.parts, isNotEmpty, reason: version.id);
          expect(recovery.totalSize, greaterThan(0), reason: version.id);
          for (final part in recovery.parts) {
            expect(part.name, isNotEmpty, reason: version.id);
            expect(part.url, startsWith('https://'), reason: version.id);
          }
        }
      }
    }

    expect(
      index.releases
          .where((release) => release.legacyRecovery)
          .map((release) => release.major),
      containsAll(<String>['14', '15', '26']),
    );
  });

  test('拆分索引合并在线/离线/恢复版并保留回退地址', () {
    final index = MacOsIndex.fromSplit(
      pkg: {
        'catalog': [
          {
            'release': 'demo',
            'name': 'Demo',
            'major': '26',
            'versions': [
              {
                'id': '26.1',
                'version': '26.1',
                'build': 'A1',
                'latest': true,
                'kind': 'pkg',
                'url': 'https://res/dl/pkg/demo/26.1',
                'origin': 'https://upstream/26.1.pkg',
                'size': 100,
              },
            ],
          },
        ],
      },
      rec: {
        'entries': [
          {
            'release': 'demo',
            'name': 'Demo',
            'major': '26',
            'boardId': 'Mac-DEMO',
            'mlb': 'MLB-DEMO',
            'osType': 'latest',
          },
        ],
      },
      rdr: {
        'catalog': [
          {
            'release': 'demo',
            'name': 'Demo',
            'major': '26',
            'versions': [
              {
                'id': '26.1',
                'version': '26.1',
                'parts': [
                  {
                    'name': 'p1.rar',
                    'url': 'https://res/dl/rdr/demo/26.1/1',
                    'origin': 'https://upstream/p1.rar',
                    'size': 30,
                  },
                ],
              },
            ],
          },
        ],
      },
    );

    expect(index.releases, hasLength(1));
    final release = index.releases.single;
    expect(release.online?.boardId, 'Mac-DEMO');
    expect(release.online?.isLatest, isTrue);
    expect(release.versions, hasLength(1));
    final version = release.versions.single;
    expect(version.latest, isTrue);
    expect(version.offline?.urls, [
      'https://res/dl/pkg/demo/26.1',
      'https://upstream/26.1.pkg',
    ]);
    expect(version.recovery?.parts.single.urls, [
      'https://res/dl/rdr/demo/26.1/1',
      'https://upstream/p1.rar',
    ]);
  });
}
