import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:quickefi/utils/asset_util.dart';
import 'package:quickefi/utils/file_util.dart';
import 'package:quickefi/utils/log/log.dart';

/// 已安装 / 内置的 OpenCore 引导主题。
class OcThemeInfo {
  const OcThemeInfo({
    required this.id,
    required this.name,
    required this.author,
    required this.version,
    required this.variant,
    required this.description,
    required this.builtIn,
    required this.directory,
    this.tags = const [],
  });

  final String id;
  final String name;
  final String author;
  final String version;

  /// 对应 config.plist 的 `Misc.Boot.PickerVariant`。
  final String variant;

  final String description;
  final bool builtIn;

  /// 主题根目录（内含 Resources/ 与 theme.json）。
  final String directory;

  final List<String> tags;

  bool get isInstalled => !builtIn && directory.isNotEmpty;

  String get resourcesDirectory => p.join(directory, 'Resources');

  String? get previewPath {
    if (builtIn || directory.isEmpty) return null;
    const names = [
      'preview.png',
      'preview.jpg',
      'preview.jpeg',
      'background.png',
      'background.jpg',
      'background.jpeg',
    ];
    final directories = [
      directory,
      p.join(directory, 'Resources'),
      p.join(directory, 'Resources', 'image'),
    ];
    for (final dir in directories) {
      for (final name in names) {
        final file = File(p.join(dir, name));
        if (file.existsSync()) return file.path;
      }
    }
    final imageRoot = Directory(p.join(directory, 'Resources', 'image'));
    if (!imageRoot.existsSync()) return null;
    for (final entity in imageRoot.listSync(recursive: true)) {
      if (entity is! File) continue;
      final name = p.basename(entity.path).toLowerCase();
      if ((name.contains('background') || name.contains('preview')) &&
          (name.endsWith('.png') ||
              name.endsWith('.jpg') ||
              name.endsWith('.jpeg'))) {
        return entity.path;
      }
    }
    return null;
  }

  /// 主题背景图；OpenCore 主题没有统一背景字段，复用 preview/background 图。
  String? get backgroundPath => previewPath;

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'author': author,
        'version': version,
        'variant': variant,
        'description': description,
        'tags': tags,
      };

  factory OcThemeInfo.fromJson(
    Map<String, dynamic> json, {
    required String directory,
    bool builtIn = false,
  }) {
    return OcThemeInfo(
      id: json['id']?.toString() ?? p.basename(directory),
      name: json['name']?.toString() ?? p.basename(directory),
      author: json['author']?.toString() ?? '',
      version: json['version']?.toString() ?? '',
      variant: json['variant']?.toString() ?? '',
      description: json['description']?.toString() ?? '',
      builtIn: builtIn,
      directory: directory,
      tags: (json['tags'] as List<dynamic>?)
              ?.map((item) => item.toString())
              .toList() ??
          const [],
    );
  }
}

/// 主题市场索引条目。
class ThemeMarketEntry {
  const ThemeMarketEntry({
    required this.id,
    required this.name,
    required this.author,
    required this.version,
    required this.variant,
    required this.description,
    required this.downloadUrl,
    required this.previewUrl,
    required this.sha256,
    required this.size,
    this.mirrors = const [],
    this.tags = const [],
  });

  final String id;
  final String name;
  final String author;
  final String version;
  final String variant;
  final String description;
  final String downloadUrl;
  final String previewUrl;
  final String sha256;
  final int size;
  final List<String> mirrors;
  final List<String> tags;

  List<String> get downloadUrls => [downloadUrl, ...mirrors];

  String get sizeText {
    if (size <= 0) return '';
    final mb = size / (1024 * 1024);
    return '${mb.toStringAsFixed(mb >= 100 ? 0 : 1)} MB';
  }

  factory ThemeMarketEntry.fromJson(Map<String, dynamic> json) {
    return ThemeMarketEntry(
      id: json['id']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
      author: json['author']?.toString() ?? '',
      version: json['version']?.toString() ?? '',
      variant: json['variant']?.toString() ?? '',
      description: json['description']?.toString() ?? '',
      downloadUrl: json['download']?.toString() ?? '',
      previewUrl: json['preview']?.toString() ?? '',
      sha256: json['sha256']?.toString() ?? '',
      size: (json['size'] as num?)?.toInt() ?? 0,
      mirrors: (json['mirrors'] as List<dynamic>?)
              ?.map((item) => item.toString())
              .where((item) => item.isNotEmpty)
              .toList() ??
          const [],
      tags: (json['tags'] as List<dynamic>?)
              ?.map((item) => item.toString())
              .toList() ??
          const [],
    );
  }
}

class ThemeMarketIndex {
  const ThemeMarketIndex({required this.schema, required this.themes});

  final int schema;
  final List<ThemeMarketEntry> themes;

  factory ThemeMarketIndex.parse(String raw) {
    final decoded = jsonDecode(raw);
    if (decoded is! Map) {
      throw const FormatException('主题索引不是 JSON 对象');
    }
    final schema = (decoded['schema'] as num?)?.toInt() ?? 1;
    if (schema > 1) {
      throw FormatException('不支持的主题索引版本：$schema');
    }
    final list = decoded['themes'];
    if (list is! List) {
      throw const FormatException('主题索引缺少 themes 数组');
    }
    final themes = list
        .whereType<Map>()
        .map((item) => ThemeMarketEntry.fromJson(
              Map<String, dynamic>.from(item),
            ))
        .where((item) => item.id.isNotEmpty && item.downloadUrl.isNotEmpty)
        .toList();
    return ThemeMarketIndex(schema: schema, themes: themes);
  }
}

/// OpenCore 主题的安装、删除与制作。
class OcThemeService {
  const OcThemeService._();

  static const String builtInId = 'builtin.goldengate';
  static const String builtInVariant = r'Acidanthera\GoldenGate';
  static const String _manifestName = 'theme.json';

  static const OcThemeInfo builtInTheme = OcThemeInfo(
    id: builtInId,
    name: 'GoldenGate（内置）',
    author: 'Acidanthera',
    version: '',
    variant: builtInVariant,
    description: 'QuickEFI 内置主题，随 EFI 一起输出。',
    builtIn: true,
    directory: '',
    tags: ['builtin'],
  );

  static Future<Directory> root() async {
    final support = await getApplicationSupportDirectory();
    final dir = Directory(p.join(support.path, 'themes'));
    await dir.create(recursive: true);
    return dir;
  }

  static Future<List<OcThemeInfo>> listInstalled() async {
    final base = await root();
    final themes = <OcThemeInfo>[];
    await for (final entity in base.list()) {
      if (entity is! Directory) continue;
      final manifest = File(p.join(entity.path, _manifestName));
      if (await manifest.exists()) {
        try {
          final json = jsonDecode(await manifest.readAsString());
          if (json is Map) {
            themes.add(
              OcThemeInfo.fromJson(
                Map<String, dynamic>.from(json),
                directory: entity.path,
              ),
            );
            continue;
          }
        } catch (error) {
          Log('读取主题清单失败: $error');
        }
      }
      themes.add(
        OcThemeInfo(
          id: p.basename(entity.path),
          name: p.basename(entity.path),
          author: '',
          version: '',
          variant: '',
          description: '',
          builtIn: false,
          directory: entity.path,
        ),
      );
    }
    themes.sort((a, b) => a.name.compareTo(b.name));
    return themes;
  }

  static Future<OcThemeInfo?> find(String id) async {
    if (id == builtInId) return builtInTheme;
    final themes = await listInstalled();
    for (final theme in themes) {
      if (theme.id == id) return theme;
    }
    return null;
  }

  /// 安装主题 zip：解压后定位 `Resources` 目录，写入 theme.json。
  static Future<OcThemeInfo> installFromZip({
    required File zip,
    required ThemeMarketEntry entry,
  }) async {
    final base = await root();
    final safeId = _safeId(entry.id);
    final target = Directory(p.join(base.path, safeId));
    if (await target.exists()) {
      await target.delete(recursive: true);
    }
    final temp = Directory(p.join(base.path, '.install-$safeId'));
    if (await temp.exists()) {
      await temp.delete(recursive: true);
    }
    await temp.create(recursive: true);
    try {
      await FileUtils.unzipArchive(zip.path, temp.path);
      final resources = _locateResources(temp);
      if (resources == null) {
        throw const FormatException('主题包内没有 Resources 目录');
      }
      await target.create(recursive: true);
      await FileUtils.copyDirectory(
          resources,
          Directory(
            p.join(target.path, 'Resources'),
          ));
      final info = OcThemeInfo(
        id: safeId,
        name: entry.name.isEmpty ? safeId : entry.name,
        author: entry.author,
        version: entry.version,
        variant: entry.variant.isEmpty ? safeId : entry.variant,
        description: entry.description,
        builtIn: false,
        directory: target.path,
        tags: entry.tags,
      );
      final manifest = File(p.join(target.path, _manifestName));
      await manifest.writeAsString(
        const JsonEncoder.withIndent('  ').convert(info.toJson()),
      );
      return info;
    } finally {
      if (await temp.exists()) {
        try {
          await temp.delete(recursive: true);
        } catch (_) {
          // 忽略临时目录清理失败。
        }
      }
    }
  }

  static Directory? _locateResources(Directory root) {
    final direct = Directory(p.join(root.path, 'Resources'));
    if (direct.existsSync()) return direct;
    for (final entity in root.listSync()) {
      if (entity is! Directory) continue;
      final nested = Directory(p.join(entity.path, 'Resources'));
      if (nested.existsSync()) return nested;
    }
    return null;
  }

  static Future<void> remove(String id) async {
    if (id == builtInId) return;
    final base = await root();
    final target = Directory(p.join(base.path, _safeId(id)));
    if (await target.exists()) {
      await target.delete(recursive: true);
    }
  }

  /// 用内置 Resources.zip 作为模板新建主题（用于“制作主题”）。
  static Future<OcThemeInfo> createFromBuiltInTemplate({
    required String name,
    required String author,
  }) async {
    final trimmed = name.trim().isEmpty ? '我的主题' : name.trim();
    final id = _safeId('made-${DateTime.now().millisecondsSinceEpoch}');
    final base = await root();
    final target = Directory(p.join(base.path, id));
    await target.create(recursive: true);
    final tempZip = File(p.join(base.path, '.template.zip'));
    final data = await _loadBuiltInResourcesZip();
    await tempZip.writeAsBytes(data);
    final tempDir = Directory(p.join(base.path, '.template-$id'));
    await tempDir.create(recursive: true);
    try {
      await FileUtils.unzipArchive(tempZip.path, tempDir.path);
      final resources = _locateResources(tempDir);
      if (resources == null) {
        throw const FormatException('内置主题缺少 Resources 目录');
      }
      await FileUtils.copyDirectory(
        resources,
        Directory(p.join(target.path, 'Resources')),
      );
    } finally {
      if (await tempDir.exists()) {
        try {
          await tempDir.delete(recursive: true);
        } catch (_) {}
      }
      if (await tempZip.exists()) {
        try {
          await tempZip.delete();
        } catch (_) {}
      }
    }

    final info = OcThemeInfo(
      id: id,
      name: trimmed,
      author: author.trim(),
      version: '1.0.0',
      variant: 'QuickEFI\\$id',
      description: '由 QuickEFI 主题制作器创建',
      builtIn: false,
      directory: target.path,
      tags: const ['custom'],
    );
    await File(p.join(target.path, _manifestName)).writeAsString(
      const JsonEncoder.withIndent('  ').convert(info.toJson()),
    );
    return info;
  }

  static Future<List<int>> _loadBuiltInResourcesZip() async {
    final bytes = await AssetUtils.loadAssetAsBytes(
      'assets/theme/Resources.zip',
    );
    return bytes;
  }

  /// 列出主题内的图标槽位（相对 Resources 的路径，如 `image/Xxx/Apple.icns`）。
  static List<String> listImageSlots(OcThemeInfo theme) {
    final resources = Directory(theme.resourcesDirectory);
    if (!resources.existsSync()) return const [];
    final slots = <String>[];
    for (final entity in resources.listSync(recursive: true)) {
      if (entity is! File) continue;
      final relative = p.relative(entity.path, from: resources.path);
      final lower = relative.toLowerCase();
      if (lower.endsWith('.icns') || lower.endsWith('.png')) {
        slots.add(relative);
      }
    }
    slots.sort();
    return slots;
  }

  static Future<void> replaceImageSlot(
    OcThemeInfo theme,
    String relativePath,
    File source,
  ) async {
    final target = File(p.join(theme.resourcesDirectory, relativePath));
    await target.parent.create(recursive: true);
    await source.copy(target.path);
  }

  static String _safeId(String value) {
    final cleaned = value.replaceAll(RegExp(r'[^0-9A-Za-z._-]'), '_');
    return cleaned.isEmpty ? 'theme' : cleaned;
  }
}
