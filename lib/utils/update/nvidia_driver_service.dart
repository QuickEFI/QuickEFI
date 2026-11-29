import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:rapidefi/utils/update/github_releases.dart';
import 'package:rapidefi/utils/update/oclp_download_service.dart';
import 'package:rapidefi/utils/update/update_http.dart';

/// NullMoth NVIDIA 驱动 / 1401 安装器下载。
class NvidiaDriverService {
  const NvidiaDriverService._();

  static const String repo = 'nullmoth/nvidia-macos-driver';

  static GithubReleaseAsset? pick1401Asset(GithubReleaseInfo release) {
    final candidates = release.assets
        .where((asset) {
          final name = asset.name.toLowerCase();
          return name.startsWith('1401-mac-') &&
              !name.endsWith('.sig') &&
              !name.endsWith('.bsig');
        })
        .toList();
    for (final suffix in ['.dmg', '.zip']) {
      for (final asset in candidates) {
        if (asset.name.toLowerCase().endsWith(suffix)) return asset;
      }
    }
    return candidates.isEmpty ? null : candidates.first;
  }

  static Future<File> fileFor(
    GithubReleaseInfo release,
    GithubReleaseAsset asset,
  ) async {
    final support = await getApplicationSupportDirectory();
    final dir = Directory(
      p.join(
        support.path,
        'nvidia_driver',
        _safe(release.tag),
      ),
    );
    return File(p.join(dir.path, _safe(asset.name)));
  }

  static Future<File?> downloaded(GithubReleaseInfo release) async {
    final asset = pick1401Asset(release);
    if (asset == null) return null;
    final file = await fileFor(release, asset);
    return file.existsSync() ? file : null;
  }

  static Future<File> download({
    required GithubReleaseInfo release,
    required GithubReleaseAsset asset,
    required OclpAcceleration acceleration,
    required void Function(double? fraction) onProgress,
  }) async {
    final target = await fileFor(release, asset);
    await target.parent.create(recursive: true);
    await UpdateHttp.download(
      ['${acceleration.prefix}${asset.downloadUrl}'],
      target,
      onProgress: (fraction, _, __) => onProgress(fraction),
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
    final opened = await Process.run('open', [file.path]);
    return opened.exitCode == 0;
  }

  static String _safe(String value) {
    final cleaned = value.replaceAll(RegExp(r'[^0-9A-Za-z._-]'), '_');
    return cleaned.isEmpty ? 'latest' : cleaned;
  }
}
