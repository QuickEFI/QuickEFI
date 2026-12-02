import 'dart:io';

import 'package:archive/archive_io.dart';
import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;
import 'package:quickefi/utils/app_paths.dart';
import 'package:quickefi/utils/update/github_releases.dart';
import 'package:quickefi/utils/update/nvidia_driver_catalog.dart';
import 'package:quickefi/utils/update/update_http.dart';

/// NullMoth NVIDIA 驱动镜像的下载、校验、解压与安装。
///
/// 驱动本体装到 macOS 的 `/Library/Extensions`（加载进 Auxiliary Kernel Collection），
/// 不写 EFI，因此不随程序内置，只按发布提供镜像下载。
class NvidiaDriverService {
  const NvidiaDriverService._();

  static const String repo = 'nullmoth/nvidia-macos-driver';
  static const String sumsName = 'SHA256SUMS.txt';

  static Future<Directory> _tagDirectory(String tag) async {
    final support = await AppPaths.sub('nvidia_driver');
    final dir = Directory(p.join(support, _safe(tag)));
    await dir.create(recursive: true);
    return dir;
  }

  static Future<File> fileFor(NvidiaDriverImage image, String tag) async {
    final dir = await _tagDirectory(tag);
    return File(p.join(dir.path, _safe(image.name)));
  }

  static Future<File?> downloaded(NvidiaDriverImage image, String tag) async {
    final file = await fileFor(image, tag);
    return file.existsSync() && file.lengthSync() > 0 ? file : null;
  }

  /// 读取发布里的 `SHA256SUMS.txt`；取不到时返回空表（下载后不校验，界面会提示）。
  static Future<Map<String, String>> fetchSums(
    GithubReleaseInfo release,
  ) async {
    try {
      final text = await UpdateHttp.getText(
        NvidiaDriverCatalog.sumsUrls(release),
      );
      return parseNvidiaSums(text);
    } catch (_) {
      return const <String, String>{};
    }
  }

  static Future<File> download({
    required NvidiaDriverImage image,
    required String tag,
    required NvidiaDownloadSource source,
    required void Function(double? fraction) onProgress,
  }) async {
    final target = await fileFor(image, tag);
    await target.parent.create(recursive: true);
    await UpdateHttp.download(
      source.urlsFor(image.url),
      target,
      onProgress: (fraction, _, __) => onProgress(fraction),
    );

    // 镜像返回错误页时字节数不会等于发布里的大小；先挡掉，再交给 SHA-256。
    final length = await target.length();
    if (image.size > 0 && length != image.size) {
      try {
        await target.delete();
      } catch (_) {}
      throw StateError(
        '下载的文件大小与发布不一致（$length / ${image.size} 字节），请换一个下载源重试',
      );
    }
    return target;
  }

  static Future<String> sha256Of(File file) async {
    final digest = await sha256.bind(file.openRead()).first;
    return digest.toString();
  }

  /// 与发布给出的摘要比对；[expected] 为空表示没有可用的摘要。
  static Future<bool> verify(File file, String expected) async {
    if (expected.trim().isEmpty || !file.existsSync()) return false;
    final actual = await sha256Of(file);
    return actual == expected.trim().toLowerCase();
  }

  /// 解压 `.tar.gz` 到同级目录（主驱动包解出 `pkgroot/`，旧系统套件解出套件目录）。
  static Future<Directory?> extract(File archive) async {
    if (!archive.path.toLowerCase().endsWith('.tar.gz')) return null;
    final base = p.basenameWithoutExtension(
      p.basenameWithoutExtension(archive.path),
    );
    final target = Directory(p.join(archive.parent.path, base));
    if (await target.exists()) await target.delete(recursive: true);
    await target.create(recursive: true);
    await extractFileToDisk(
      archive.path,
      target.path,
      throwOnError: true,
      maxSize: 8 * 1024 * 1024 * 1024,
    );
    return target;
  }

  /// macOS：解压后在终端里运行官方安装脚本。
  ///
  /// 只生成并打开 `.command`，`sudo` 与校验过程用户在终端里看得到，
  /// 不会在后台静默提权。
  static Future<bool> installOnMac(File archive) async {
    if (!Platform.isMacOS || !archive.existsSync()) return false;
    final root = await extract(archive);
    if (root == null) return false;

    final dir = _scriptDirectory(root);
    final legacy = File(p.join(dir.path, 'install-legacy.sh')).existsSync();
    final script = File(
      p.join(dir.path, legacy ? 'install-driver.command' : 'install.command'),
    );

    final lines = <String>[
      '#!/bin/bash',
      'set -u',
      'cd "${dir.path}" || exit 1',
      'echo "NullMoth NVIDIA 驱动：${p.basename(archive.path)}"',
      'if [ -f SHA256SUMS ]; then',
      '  shasum -a 256 -c SHA256SUMS || { echo "SHA256SUMS 校验失败，未安装任何文件"; read -r _; exit 1; }',
      'fi',
      legacy
          ? 'echo "旧系统套件：先 --check 只做校验，确认后再安装。"'
          : 'echo "驱动将安装到 /Library/Extensions，完成后需要重启。"',
      if (legacy) 'sudo ./install-legacy.sh --check || { read -r _; exit 1; }',
      legacy ? 'sudo ./install-legacy.sh' : 'sudo ./install.sh',
      'echo "完成。重启 macOS 后驱动才会加载。"',
      'read -r _',
    ];

    await script.writeAsString('${lines.join('\n')}\n');
    await Process.run('chmod', ['+x', script.path]);
    final opened = await Process.run('open', ['-a', 'Terminal', script.path]);
    return opened.exitCode == 0;
  }

  /// 启动 1401 安装器（macOS）。
  static Future<bool> launch(File file) async {
    if (!Platform.isMacOS || !file.existsSync()) return false;
    if (file.path.toLowerCase().endsWith('.zip')) {
      final dir = Directory(
        p.join(file.parent.path, p.basenameWithoutExtension(file.path)),
      );
      await dir.create(recursive: true);
      final unzip = await Process.run('unzip', ['-o', file.path, '-d', dir.path]);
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

  /// 找到含 `install.sh` / `install-legacy.sh` 的目录（最多向下 2 层）。
  static Directory _scriptDirectory(Directory root) {
    var level = <Directory>[root];
    for (var depth = 0; depth < 3 && level.isNotEmpty; depth++) {
      final next = <Directory>[];
      for (final dir in level) {
        final names = <String>{};
        try {
          for (final entity in dir.listSync()) {
            if (entity is File) names.add(p.basename(entity.path));
          }
        } catch (_) {
          continue;
        }
        if (names.contains('install.sh') ||
            names.contains('install-legacy.sh')) {
          return dir;
        }
        try {
          next.addAll(dir.listSync().whereType<Directory>());
        } catch (_) {
          // 无权限的子目录直接跳过。
        }
      }
      level = next;
    }
    return root;
  }

  static String _safe(String value) {
    final cleaned = value.replaceAll(RegExp(r'[^0-9A-Za-z._-]'), '_');
    return cleaned.isEmpty ? 'latest' : cleaned;
  }
}
