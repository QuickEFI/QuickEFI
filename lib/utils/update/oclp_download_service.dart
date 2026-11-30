import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:quickefi/utils/update/github_releases.dart';
import 'package:quickefi/utils/update/update_http.dart';

class OclpAcceleration {
  const OclpAcceleration(this.label, this.prefix);

  final String label;
  final String prefix;

  static const options = [
    OclpAcceleration('直连', ''),
    OclpAcceleration('ghproxy.net', 'https://ghproxy.net/'),
    OclpAcceleration('gh-proxy.com', 'https://gh-proxy.com/'),
    OclpAcceleration('ghfast.top', 'https://ghfast.top/'),
  ];
}

class OclpDownloadService {
  const OclpDownloadService._();

  static GithubReleaseAsset? pickAsset(GithubReleaseInfo release) {
    final candidates = release.assets
        .where((asset) =>
            !asset.name.toLowerCase().contains('sha') &&
            !asset.name.toLowerCase().contains('debug'))
        .toList();
    for (final suffix in ['.pkg', '.zip']) {
      for (final asset in candidates) {
        if (asset.name.toLowerCase().endsWith(suffix)) return asset;
      }
    }
    return candidates.isEmpty ? null : candidates.first;
  }

  static Future<Directory> _root() async {
    final support = await getApplicationSupportDirectory();
    return Directory(p.join(support.path, 'oclp'));
  }

  static Future<File> fileFor(
    String repo,
    GithubReleaseInfo release,
    GithubReleaseAsset asset,
  ) async {
    final root = await _root();
    final dir = Directory(
      p.join(
        root.path,
        _safe(repo),
        _safe(release.tag.isEmpty ? 'latest' : release.tag),
      ),
    );
    return File(p.join(dir.path, _safe(asset.name)));
  }

  static Future<File?> downloaded(
    String repo,
    GithubReleaseInfo release,
  ) async {
    final asset = pickAsset(release);
    if (asset == null) return null;
    final file = await fileFor(repo, release, asset);
    return file.existsSync() ? file : null;
  }

  static Future<File> download({
    required String repo,
    required GithubReleaseInfo release,
    required GithubReleaseAsset asset,
    required OclpAcceleration acceleration,
    required void Function(double? fraction, int received, int total)
        onProgress,
  }) async {
    final target = await fileFor(repo, release, asset);
    await target.parent.create(recursive: true);
    final url = '${acceleration.prefix}${asset.downloadUrl}';
    await UpdateHttp.download(
      [url],
      target,
      onProgress: onProgress,
    );
    return target;
  }

  static Future<bool> launch(File file) async {
    if (!Platform.isMacOS || !file.existsSync()) return false;
    if (file.path.toLowerCase().endsWith('.zip')) {
      final dir = Directory(
        p.join(file.parent.path, p.basenameWithoutExtension(file.path)),
      );
      await dir.create(recursive: true);
      final unzip = await Process.run(
        'unzip',
        ['-o', file.path, '-d', dir.path],
      );
      if (unzip.exitCode == 0) {
        final app = dir
            .listSync(recursive: true)
            .whereType<Directory>()
            .where((entity) => entity.path.endsWith('.app'))
            .firstOrNull;
        if (app != null) {
          final opened = await Process.run('open', [app.path]);
          return opened.exitCode == 0;
        }
      }
    }
    final result = await Process.run('open', [file.path]);
    return result.exitCode == 0;
  }

  static Future<void> reveal(File file) async {
    if (!file.existsSync()) return;
    if (Platform.isWindows) {
      await Process.run('explorer', ['/select,${file.path}']);
    } else if (Platform.isMacOS) {
      await Process.run('open', ['-R', file.path]);
    } else {
      await Process.run('xdg-open', [file.parent.path]);
    }
  }

  static String _safe(String value) {
    final cleaned = value.replaceAll(RegExp(r'[^0-9A-Za-z._-]'), '_');
    return cleaned.isEmpty ? 'unknown' : cleaned;
  }
}
