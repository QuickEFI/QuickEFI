import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:quickefi/utils/update/kext_package_tools.dart';
import 'package:quickefi/utils/update/kext_update_catalog.dart';
import 'package:quickefi/utils/update/runtime_asset_store.dart';
import 'package:quickefi/utils/update/update_http.dart';
import 'package:quickefi/utils/update/update_mirror.dart';
import 'package:quickefi/utils/update/update_release.dart';

class UpdateTaskProgress {
  const UpdateTaskProgress({
    required this.label,
    required this.fraction,
  });

  final String label;
  final double? fraction;
}

typedef UpdateProgressCallback = void Function(UpdateTaskProgress progress);

class KextInstallResult {
  const KextInstallResult({
    required this.entry,
    required this.version,
    required this.bundles,
  });

  final KextUpdateEntry entry;
  final String version;
  final List<String> bundles;
}

/// OpenCore 与 Kext 的获取、下载、解压与运行时安装。
class OcKextUpdateService {
  OcKextUpdateService({RuntimeAssetStore? store})
      : _store = store ?? RuntimeAssetStore.instance;

  final RuntimeAssetStore _store;

  static const String openCoreOwner = 'acidanthera';
  static const String openCoreRepo = 'OpenCorePkg';

  Future<List<UpdateRelease>> fetchOpenCoreReleases(
    UpdateMirror mirror, {
    int count = 6,
  }) async {
    final urls = mirror.apiCandidates(
      owner: openCoreOwner,
      repo: openCoreRepo,
      suffix: '/releases?per_page=$count',
    );
    final json = await UpdateHttp.getJson(urls);
    if (json is! List) return const [];
    return json
        .whereType<Map>()
        .map((item) => UpdateRelease.fromJson(Map<String, dynamic>.from(item)))
        .where(
            (release) => !release.prerelease && release.openCoreAsset != null)
        .toList();
  }

  Future<UpdateRelease?> fetchLatestKextRelease(
    KextUpdateEntry entry,
    UpdateMirror mirror,
  ) async {
    final packageUrl = entry.packageUrl;
    if (packageUrl != null) {
      // Generic 包（例如 ChefKiss nightly）没有 Release，直接构造一条发布记录。
      final segments = Uri.parse(packageUrl).pathSegments;
      final fileName = segments.isNotEmpty ? segments.last : 'Artifacts.zip';
      return UpdateRelease(
        tag: entry.packageVersion,
        name: '${entry.repo} ${entry.packageVersion}',
        publishedAt: '',
        assets: [
          UpdateAsset(name: fileName, downloadUrl: packageUrl, size: 0),
        ],
      );
    }

    final urls = _apiCandidates(
      entry,
      mirror,
      suffix: '/releases/latest',
    );
    try {
      final json = await UpdateHttp.getJson(urls);
      if (json is! Map) return null;
      final release = UpdateRelease.fromJson(Map<String, dynamic>.from(json));
      return release.kextAssets.isEmpty ? null : release;
    } on UpdateHttpException {
      return null;
    }
  }

  /// GitHub 走镜像候选；其他实例（Gitea 等）只能直连，GitHub 加速对它们无效。
  List<String> _apiCandidates(
    KextUpdateEntry entry,
    UpdateMirror mirror, {
    String suffix = '',
  }) {
    if (!entry.isGithub) {
      return [
        '${entry.host}/api/v1/repos/${entry.owner}/${entry.repo}$suffix',
      ];
    }
    return mirror.apiCandidates(
      owner: entry.owner,
      repo: entry.repo,
      suffix: suffix,
    );
  }

  List<String> _assetCandidates(
    KextUpdateEntry entry,
    UpdateMirror mirror,
    String directUrl,
  ) {
    return entry.isGithub ? mirror.assetCandidates(directUrl) : [directUrl];
  }

  Future<void> installOpenCore({
    required UpdateRelease release,
    required UpdateMirror mirror,
    UpdateProgressCallback? onProgress,
  }) async {
    final asset = release.openCoreAsset;
    if (asset == null) {
      throw const UpdateHttpException('该版本没有可用的 OpenCore RELEASE 包');
    }
    _requireStore();

    final temp = await Directory.systemTemp.createTemp('quickefi_oc_');
    try {
      final archiveFile = File(p.join(temp.path, asset.name));
      onProgress?.call(
        UpdateTaskProgress(
            label: '下载 OpenCore ${release.version}', fraction: 0),
      );
      await UpdateHttp.download(
        mirror.assetCandidates(asset.downloadUrl),
        archiveFile,
        onProgress: (fraction, received, total) {
          onProgress?.call(
            UpdateTaskProgress(
              label: '下载 OpenCore ${release.version}',
              fraction: fraction == null ? null : fraction * 0.7,
            ),
          );
        },
      );

      onProgress?.call(
        const UpdateTaskProgress(label: '解压 OpenCore', fraction: 0.74),
      );
      final extractDir = Directory(p.join(temp.path, 'extract'));
      await KextPackageTools.extractZip(archiveFile, extractDir);

      final bootFile = _findFile(extractDir, 'BOOTx64.efi');
      final ocFile = _findFile(extractDir, 'OpenCore.efi', preferOc: true);
      if (bootFile == null || ocFile == null) {
        throw const UpdateHttpException(
            'OpenCore 发布包中缺少 BOOTx64.efi 或 OpenCore.efi');
      }
      if (await bootFile.length() < 5000 || await ocFile.length() < 100000) {
        throw const UpdateHttpException('OpenCore 引导文件大小异常，已中止安装');
      }

      final bootDir = bootFile.parent;
      final ocDir = ocFile.parent;
      final versionDir = Directory(
        p.join(_store.openCoreRoot, _safePathSegment(release.version)),
      );
      if (await versionDir.exists()) {
        await versionDir.delete(recursive: true);
      }
      final bootTarget = Directory(p.join(versionDir.path, 'EFI', 'BOOT'));
      final ocTarget = Directory(p.join(versionDir.path, 'EFI', 'OC'));

      onProgress?.call(
        const UpdateTaskProgress(label: '写入 OpenCore 资源', fraction: 0.86),
      );
      await _copyDirectory(bootDir, bootTarget);
      await _copyDirectory(ocDir, ocTarget);

      final files = <String, String>{};
      await _collectMappedFiles(
        source: bootTarget,
        logicalPrefix: 'assets/OpenCore/X64/EFI/BOOT',
        output: files,
      );
      await _collectMappedFiles(
        source: ocTarget,
        logicalPrefix: 'assets/OpenCore/X64/EFI/OC',
        output: files,
      );

      // 同步官方 config 模板，让新版本新增的键进入后续生成的 config.plist。
      final sample = _findFile(extractDir, 'Sample.plist');
      if (sample != null && await _isValidSamplePlist(sample)) {
        final docsTarget = Directory(p.join(versionDir.path, 'Docs'));
        await docsTarget.create(recursive: true);
        final target = File(p.join(docsTarget.path, 'Sample.plist'));
        await sample.copy(target.path);
        files['assets/OpenCore/Docs/Sample.plist'] = target.path;
      }

      if (!files.keys.any((path) => path.endsWith('/OpenCore.efi'))) {
        throw const UpdateHttpException('OpenCore 资源写入不完整');
      }

      await _store.registerOpenCore(version: release.version, files: files);
      onProgress?.call(
        const UpdateTaskProgress(label: 'OpenCore 已安装', fraction: 1),
      );
    } finally {
      await _deleteQuietly(temp.path);
    }
  }

  Future<KextInstallResult> installKext({
    required KextUpdateEntry entry,
    required UpdateRelease release,
    required UpdateMirror mirror,
    UpdateProgressCallback? onProgress,
  }) async {
    _requireStore();
    final assets = release.kextAssets;
    if (assets.isEmpty) {
      throw UpdateHttpException(
          '${entry.id} 的 ${release.version} 没有可下载的 Kext 包');
    }

    final temp = await Directory.systemTemp.createTemp('quickefi_kext_');
    try {
      final extracted = <Directory>[];
      for (var i = 0; i < assets.length; i++) {
        final asset = assets[i];
        final archiveFile = File(p.join(temp.path, asset.name));
        onProgress?.call(
          UpdateTaskProgress(
            label: '下载 ${entry.id} ${release.version}',
            fraction: (i / assets.length) * 0.6,
          ),
        );
        await UpdateHttp.download(
          _assetCandidates(entry, mirror, asset.downloadUrl),
          archiveFile,
          onProgress: (fraction, received, total) {
            final base = (i / assets.length) * 0.65;
            final span = 0.65 / assets.length;
            onProgress?.call(
              UpdateTaskProgress(
                label: '下载 ${entry.id} ${release.version}',
                fraction: base + (fraction ?? 0) * span,
              ),
            );
          },
        );

        final extractDir = Directory(p.join(temp.path, 'extract_$i'));
        await KextPackageTools.extractZip(archiveFile, extractDir);
        extracted.add(extractDir);
        // 部分 CI 会再把 kext 打一层 zip（例如 Gitea 的 Artifacts.zip），
        // 这里展开一层，保证 Kext 目录能被找到。
        await _expandNestedArchives(extractDir, extracted);
      }

      onProgress?.call(
        UpdateTaskProgress(
          label: '解压 ${entry.id}',
          fraction: 0.72,
        ),
      );

      final found = KextPackageTools.collectKextDirectories(
        extracted,
        entry.bundles,
      );
      if (found.isEmpty) {
        throw UpdateHttpException(
          '${entry.id} 发布包中未找到以下 Kext：${entry.bundles.join(', ')}',
        );
      }

      final installed = <String>[];
      var index = 0;
      for (final mapEntry in found.entries) {
        final bundle = mapEntry.key;
        final sourceDir = mapEntry.value;
        final infoPlist = File(
          p.join(sourceDir.path, 'Contents', 'Info.plist'),
        );
        if (!await infoPlist.exists()) continue;
        index++;
        onProgress?.call(
          UpdateTaskProgress(
            label: '安装 $bundle.kext',
            fraction: 0.72 + 0.26 * (index / found.length),
          ),
        );

        final versionDir = Directory(
          p.join(
            _store.kextsRoot,
            bundle,
            _safePathSegment(release.version),
          ),
        );
        await versionDir.create(recursive: true);
        final zipPath = p.join(versionDir.path, '$bundle.kext.zip');
        await KextPackageTools.zipKextDirectory(
          sourceDir,
          bundle,
          zipPath,
        );

        await _store.registerKext(
          bundle: bundle,
          version: release.version,
          archivePath: zipPath,
        );
        await _store.pruneKextVersions(
          bundle,
          keepVersion: _safePathSegment(release.version),
        );
        installed.add(bundle);
      }

      if (installed.isEmpty) {
        throw UpdateHttpException(
          '${entry.id} 发布包中的 Kext 结构不完整（缺少 Contents/Info.plist）',
        );
      }

      onProgress?.call(
        UpdateTaskProgress(
          label: '${entry.id} 已更新到 ${release.version}',
          fraction: 1,
        ),
      );
      return KextInstallResult(
        entry: entry,
        version: release.version,
        bundles: installed,
      );
    } finally {
      await _deleteQuietly(temp.path);
    }
  }

  /// 展开压缩包里再打包的一层 zip，最多一层，避免递归失控。
  Future<void> _expandNestedArchives(
    Directory root,
    List<Directory> extracted,
  ) async {
    final nested = root
        .listSync(recursive: true)
        .whereType<File>()
        .where((file) => file.path.toLowerCase().endsWith('.zip'))
        .toList();
    for (var i = 0; i < nested.length; i++) {
      final target = Directory(p.join(root.path, 'nested_$i'));
      try {
        await KextPackageTools.extractZip(nested[i], target);
        extracted.add(target);
      } catch (_) {
        // 无法解压的附件（例如签名包）直接忽略。
      }
    }
  }

  void _requireStore() {
    if (!_store.isLoaded || _store.rootPath.isEmpty) {
      throw const UpdateHttpException('运行时资源目录尚未初始化');
    }
  }

  static Future<bool> _isValidSamplePlist(File file) async {
    final text = await file.readAsString();
    const requiredKeys = [
      'ACPI',
      'Booter',
      'DeviceProperties',
      'Kernel',
      'Misc',
      'NVRAM',
      'PlatformInfo',
      'UEFI',
    ];
    return requiredKeys.every(
      (key) => text.contains('<key>$key</key>'),
    );
  }

  static File? _findFile(
    Directory root,
    String fileName, {
    bool preferOc = false,
  }) {
    final matches = root
        .listSync(recursive: true)
        .whereType<File>()
        .where(
          (file) =>
              p.basename(file.path).toLowerCase() == fileName.toLowerCase(),
        )
        .toList();
    if (matches.isEmpty) return null;
    if (preferOc) {
      matches.sort((a, b) {
        final aOc =
            a.path.toLowerCase().contains('${p.separator}oc${p.separator}');
        final bOc =
            b.path.toLowerCase().contains('${p.separator}oc${p.separator}');
        if (aOc == bOc) return a.path.length.compareTo(b.path.length);
        return aOc ? -1 : 1;
      });
    } else {
      matches.sort((a, b) => a.path.length.compareTo(b.path.length));
    }
    return matches.first;
  }

  static Future<void> _collectMappedFiles({
    required Directory source,
    required String logicalPrefix,
    required Map<String, String> output,
  }) async {
    if (!await source.exists()) return;
    await for (final entity in source.list(recursive: true)) {
      if (entity is! File) continue;
      final relative =
          p.relative(entity.path, from: source.path).replaceAll('\\', '/');
      output['$logicalPrefix/$relative'] = entity.path;
    }
  }

  static Future<void> _copyDirectory(
    Directory source,
    Directory target,
  ) async {
    await target.create(recursive: true);
    await for (final entity in source.list(recursive: true)) {
      if (entity is! File) continue;
      final relative = p.relative(entity.path, from: source.path);
      final output = File(p.join(target.path, relative));
      await output.parent.create(recursive: true);
      await entity.copy(output.path);
    }
  }

  static String _safePathSegment(String value) {
    final sanitized = value.replaceAll(RegExp(r'[^0-9A-Za-z._-]'), '_').trim();
    return sanitized.isEmpty ? 'unknown' : sanitized;
  }

  static Future<void> _deleteQuietly(String path) async {
    try {
      final type = await FileSystemEntity.type(path);
      if (type == FileSystemEntityType.directory) {
        await Directory(path).delete(recursive: true);
      } else if (type == FileSystemEntityType.file) {
        await File(path).delete();
      }
    } catch (_) {}
  }
}
