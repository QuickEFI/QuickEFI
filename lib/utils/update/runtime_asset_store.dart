import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

/// 运行时资源覆盖层。
///
/// 生成 EFI 时，[AssetUtils] 会优先读取这里登记的文件，
/// 从而让下载的 OpenCore / Kext 在下次导出时生效，而不需要修改安装包内的 assets。
class RuntimeAssetStore {
  RuntimeAssetStore._();

  static final RuntimeAssetStore instance = RuntimeAssetStore._();

  static const String manifestFileName = 'manifest.json';
  static const String openCoreDirName = 'opencore';
  static const String kextsDirName = 'kexts';

  String _rootPath = '';
  bool _loaded = false;
  String? _openCoreVersion;
  final Map<String, String> _overrides = <String, String>{};
  final Map<String, InstalledKext> _kexts = <String, InstalledKext>{};

  String get rootPath => _rootPath;
  bool get isLoaded => _loaded;
  String? get installedOpenCoreVersion => _openCoreVersion;
  Map<String, InstalledKext> get installedKexts =>
      Map<String, InstalledKext>.unmodifiable(_kexts);

  String get openCoreRoot => p.join(_rootPath, openCoreDirName);
  String get kextsRoot => p.join(_rootPath, kextsDirName);

  /// 返回逻辑资源路径对应的物理文件；不存在或未安装时返回 null。
  String? resolve(String assetPath) {
    final relative = _overrides[assetPath];
    if (relative == null || relative.isEmpty) return null;
    final file = File(p.join(_rootPath, relative));
    return file.existsSync() ? file.path : null;
  }

  String? installedKextVersion(String bundle) {
    return _kexts[bundle]?.version;
  }

  Future<void> loadFromRoot(String root) async {
    _rootPath = root;
    _loaded = false;
    _overrides.clear();
    _kexts.clear();
    _openCoreVersion = null;

    final rootDir = Directory(_rootPath);
    if (!await rootDir.exists()) {
      await rootDir.create(recursive: true);
    }

    final manifest = File(manifestPath);
    if (!await manifest.exists()) {
      _loaded = true;
      return;
    }

    try {
      final decoded = jsonDecode(await manifest.readAsString());
      if (decoded is! Map<String, dynamic>) {
        _loaded = true;
        return;
      }

      final openCore = decoded['openCore'];
      if (openCore is Map<String, dynamic>) {
        final version = (openCore['version'] ?? '').toString().trim();
        final files = openCore['files'];
        if (version.isNotEmpty && files is Map) {
          final valid = <String, String>{};
          files.forEach((key, value) {
            final relative = value?.toString() ?? '';
            if (relative.isNotEmpty &&
                File(p.join(_rootPath, relative)).existsSync()) {
              valid[key.toString()] = relative;
            }
          });
          if (valid.isNotEmpty) {
            _openCoreVersion = version;
            _overrides.addAll(valid);
          }
        }
      }

      final kexts = decoded['kexts'];
      if (kexts is Map) {
        kexts.forEach((key, value) {
          if (value is! Map) return;
          final bundle = key.toString();
          final version = (value['version'] ?? '').toString().trim();
          final relative = (value['file'] ?? '').toString();
          if (version.isEmpty || relative.isEmpty) return;
          if (!File(p.join(_rootPath, relative)).existsSync()) return;
          _kexts[bundle] = InstalledKext(
            bundle: bundle,
            version: version,
            relativePath: relative,
          );
          _overrides['assets/kexts/$bundle.kext.zip'] = relative;
        });
      }
    } catch (_) {
      // 清单损坏时回退到内置资源。
      _overrides.clear();
      _kexts.clear();
      _openCoreVersion = null;
    }

    _loaded = true;
  }

  String get manifestPath => p.join(_rootPath, manifestFileName);

  Future<void> registerOpenCore({
    required String version,
    required Map<String, String> files,
  }) async {
    final incoming = <String, String>{};
    files.forEach((logical, absolute) {
      final file = File(absolute);
      if (file.existsSync()) {
        incoming[logical] = p.relative(absolute, from: _rootPath);
      }
    });
    if (incoming.isEmpty) {
      throw StateError('OpenCore 文件中没有可用的 EFI 资源');
    }

    final previousVersion = _openCoreVersion;
    _overrides.removeWhere(
      (logical, _) => logical.startsWith('assets/OpenCore/'),
    );
    _openCoreVersion = version;
    _overrides.addAll(incoming);
    if (previousVersion != null && previousVersion != version) {
      await _deletePath(p.join(openCoreRoot, previousVersion));
    }
    await save();
  }

  Future<void> registerKext({
    required String bundle,
    required String version,
    required String archivePath,
  }) async {
    final archive = File(archivePath);
    if (!await archive.exists()) {
      throw StateError('Kext 压缩包不存在：$archivePath');
    }

    final previous = _kexts[bundle];
    if (previous != null) {
      _overrides.remove('assets/kexts/$bundle.kext.zip');
    }

    final relative = p.relative(archivePath, from: _rootPath);
    _kexts[bundle] = InstalledKext(
      bundle: bundle,
      version: version,
      relativePath: relative,
    );
    _overrides['assets/kexts/$bundle.kext.zip'] = relative;
    await save();
  }

  Future<void> restoreOpenCore({bool save = true}) async {
    final version = _openCoreVersion;
    _overrides.removeWhere(
      (logical, _) => logical.startsWith('assets/OpenCore/'),
    );
    _openCoreVersion = null;
    if (version != null) {
      await _deletePath(p.join(openCoreRoot, version));
    }
    if (save) await this.save();
  }

  Future<void> restoreKext(String bundle, {bool save = true}) async {
    final installed = _kexts.remove(bundle);
    _overrides.remove('assets/kexts/$bundle.kext.zip');
    if (installed != null) {
      final file = File(p.join(_rootPath, installed.relativePath));
      await _deletePath(file.parent.path);
    }
    if (save) await this.save();
  }

  /// 清理某个 Kext 目录下除当前版本外的旧版本。
  Future<void> pruneKextVersions(String bundle, {String? keepVersion}) async {
    final dir = Directory(p.join(kextsRoot, bundle));
    if (!await dir.exists()) return;
    await for (final entity in dir.list()) {
      if (entity is! Directory) continue;
      if (keepVersion != null && p.basename(entity.path) == keepVersion) {
        continue;
      }
      await _deletePath(entity.path);
    }
  }

  Future<void> save() async {
    if (_rootPath.isEmpty) return;
    final dir = Directory(_rootPath);
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }

    final payload = <String, dynamic>{
      'schema': 1,
      'openCore': _openCoreVersion == null
          ? null
          : {
              'version': _openCoreVersion,
              'files': Map<String, String>.from(_overrides)
                ..removeWhere(
                  (key, _) => !key.startsWith('assets/OpenCore/'),
                ),
            },
      'kexts': _kexts.map(
        (bundle, installed) => MapEntry(
          bundle,
          {
            'version': installed.version,
            'file': installed.relativePath,
          },
        ),
      ),
    };

    await File(manifestPath).writeAsString(
      const JsonEncoder.withIndent('  ').convert(payload),
      flush: true,
    );
  }

  Future<void> _deletePath(String path) async {
    if (path.trim().isEmpty) return;
    final type = await FileSystemEntity.type(path);
    if (type == FileSystemEntityType.notFound) return;
    try {
      if (type == FileSystemEntityType.directory) {
        await Directory(path).delete(recursive: true);
      } else {
        await File(path).delete();
      }
    } catch (_) {
      // 删除失败不影响当前会话使用。
    }
  }
}

class InstalledKext {
  const InstalledKext({
    required this.bundle,
    required this.version,
    required this.relativePath,
  });

  final String bundle;
  final String version;
  final String relativePath;
}
