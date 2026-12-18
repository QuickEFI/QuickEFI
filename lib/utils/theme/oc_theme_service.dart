import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:path/path.dart' as p;
import 'package:quickefi/utils/app_paths.dart';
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
    final dir = Directory(await AppPaths.sub('themes'));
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
      clearPreviewCache();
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
    clearPreviewCache();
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

  // --- 预览图 ---------------------------------------------------------------

  static final Map<String, Future<Uint8List?>> _previewFutures = {};
  static final Map<String, Future<List<Uint8List>>> _iconFutures = {};

  /// 清空预览缓存（替换主题图像后重新读取）。
  static void clearPreviewCache() {
    _previewFutures.clear();
    _iconFutures.clear();
  }

  /// 读取主题预览图字节（PNG/JPEG）。
  ///
  /// 优先使用 preview/background 位图；OpenCore 主题通常只带
  /// `Background.icns` 等 ICNS，则从中提取内嵌 PNG。
  static Future<Uint8List?> previewBytes(OcThemeInfo theme) {
    final key = theme.builtIn ? builtInId : theme.directory;
    return _previewFutures.putIfAbsent(key, () => _loadPreviewBytes(theme));
  }

  static Future<Uint8List?> _loadPreviewBytes(OcThemeInfo theme) async {
    try {
      if (theme.builtIn) {
        final zipBytes = await _loadBuiltInResourcesZip();
        final archive = ZipDecoder().decodeBytes(zipBytes);
        final entry = _findArchiveEntry(archive, 'Background.icns');
        if (entry == null) return null;
        final data = entry.readBytes();
        return data == null ? null : _extractIcnsImage(data);
      }

      final raster = theme.previewPath;
      if (raster != null) {
        final file = File(raster);
        if (await file.exists()) {
          final bytes = await file.readAsBytes();
          if (bytes.isNotEmpty) return bytes;
        }
      }

      final icns = _preferredIcnsFile(theme);
      if (icns != null) {
        return _extractIcnsImage(await icns.readAsBytes());
      }
    } catch (error) {
      Log('读取主题预览失败: $error');
    }
    return null;
  }

  static const List<List<String>> _previewIconNames = [
    [
      'Apple26.icns',
      'Apple15.icns',
      'Apple14.icns',
      'Apple13.icns',
      'Apple12.icns',
      'Apple11.icns',
      'Apple.icns',
    ],
    ['Windows11.icns', 'Windows.icns', 'Windows10.icns'],
    ['Linux.icns', 'Ubuntu.icns', 'Deepin.icns', 'Arch.icns'],
    ['Tool.icns', 'Shell.icns'],
  ];

  /// 主题代表性图标（Apple / Windows / Linux / 工具），用于叠加在背景上预览。
  static Future<List<Uint8List>> previewIcons(OcThemeInfo theme) {
    final key = theme.builtIn ? builtInId : theme.directory;
    return _iconFutures.putIfAbsent(key, () => _loadPreviewIcons(theme));
  }

  static Future<List<Uint8List>> _loadPreviewIcons(OcThemeInfo theme) async {
    final icons = <Uint8List>[];
    try {
      if (theme.builtIn) {
        final zipBytes = await _loadBuiltInResourcesZip();
        final archive = ZipDecoder().decodeBytes(zipBytes);
        for (final names in _previewIconNames) {
          for (final name in names) {
            final entry = _findArchiveEntry(archive, name);
            if (entry == null) continue;
            final data = entry.readBytes();
            final image = data == null
                ? null
                : _extractIcnsImage(data, maxArea: 512 * 512);
            if (image != null) {
              icons.add(image);
              break;
            }
          }
        }
        return icons;
      }

      final imageRoot = Directory(p.join(theme.directory, 'Resources', 'Image'));
      if (!imageRoot.existsSync()) return icons;
      final byName = <String, File>{};
      for (final file in imageRoot.listSync(recursive: true).whereType<File>()) {
        final lower = file.path.toLowerCase();
        if (!lower.endsWith('.icns')) continue;
        final base = p.basename(lower);
        byName.putIfAbsent(base, () => file);
      }
      for (final names in _previewIconNames) {
        for (final name in names) {
          final file = byName[name.toLowerCase()];
          if (file == null) continue;
          final image = _extractIcnsImage(
            await file.readAsBytes(),
            maxArea: 512 * 512,
          );
          if (image != null) {
            icons.add(image);
            break;
          }
        }
      }
    } catch (error) {
      Log('读取主题图标失败: $error');
    }
    return icons;
  }

  static ArchiveFile? _findArchiveEntry(Archive archive, String basename) {
    final lower = basename.toLowerCase();
    for (final entry in archive) {
      if (!entry.isFile) continue;
      final name = p.basename(entry.name.replaceAll('\\', '/')).toLowerCase();
      if (name == lower) return entry;
    }
    return null;
  }

  static File? _preferredIcnsFile(OcThemeInfo theme) {
    final imageRoot = Directory(p.join(theme.directory, 'Resources', 'Image'));
    if (!imageRoot.existsSync()) return null;

    final files = imageRoot
        .listSync(recursive: true)
        .whereType<File>()
        .where((file) => file.path.toLowerCase().endsWith('.icns'))
        .toList();
    if (files.isEmpty) return null;

    final variantParts = theme.variant
        .trim()
        .replaceAll('\\', '/')
        .split('/')
        .where((part) => part.trim().isNotEmpty)
        .toList();
    final variantDir = variantParts.isEmpty
        ? ''
        : p.joinAll(
            [theme.directory, 'Resources', 'Image', ...variantParts],
          ).toLowerCase();

    int priority(File file) {
      final base = p.basename(file.path).toLowerCase();
      final inVariantDir = file.parent.path.toLowerCase() == variantDir;
      if (base == 'background.icns') return inVariantDir ? 0 : 2;
      if (base == 'banner.icns') return inVariantDir ? 1 : 3;
      if (base == 'preview.icns') return inVariantDir ? 1 : 3;
      return 10;
    }

    files.sort((a, b) {
      final byPriority = priority(a).compareTo(priority(b));
      if (byPriority != 0) return byPriority;
      return p.basename(a.path).toLowerCase().compareTo(
            p.basename(b.path).toLowerCase(),
          );
    });

    if (priority(files.first) >= 10) return null;
    return files.first;
  }

  /// 从 ICNS 容器中挑出适合卡片展示的 PNG 载荷。
  ///
  /// ICNS 由若干 `(类型, 长度)` 块组成，现代主题的 icp4~ic14 块内嵌 PNG。
  static Uint8List? _extractIcnsImage(
    Uint8List bytes, {
    int maxArea = 1920 * 1080,
  }) {
    if (bytes.length < 24) return null;
    if (bytes[0] != 0x69 ||
        bytes[1] != 0x63 ||
        bytes[2] != 0x6e ||
        bytes[3] != 0x73) {
      return null;
    }

    final data = ByteData.sublistView(bytes);
    Uint8List? best;
    int bestArea = 0;
    bool bestFitsCard = false;

    int offset = 8;
    while (offset + 8 <= bytes.length) {
      final length = data.getUint32(offset + 4, Endian.big);
      if (length < 8 || offset + length > bytes.length) break;
      final payloadStart = offset + 8;
      final payloadEnd = offset + length;
      offset += length;

      final payloadLength = payloadEnd - payloadStart;
      if (payloadLength < 24) continue;

      final isPng = bytes[payloadStart] == 0x89 &&
          bytes[payloadStart + 1] == 0x50 &&
          bytes[payloadStart + 2] == 0x4e &&
          bytes[payloadStart + 3] == 0x47;
      if (!isPng) continue;

      final width = data.getUint32(payloadStart + 16, Endian.big);
      final height = data.getUint32(payloadStart + 20, Endian.big);
      if (width == 0 || height == 0) continue;
      final area = width * height;
      // 优先取阈值以内、清晰度足够的一张，避免解码 4K 预览占用内存。
      final fitsCard = area <= maxArea;
      if (best == null) {
        bestFitsCard = fitsCard;
        bestArea = area;
        best = Uint8List.fromList(
          bytes.sublist(payloadStart, payloadEnd),
        );
        continue;
      }
      final better = fitsCard
          ? (!bestFitsCard || area > bestArea)
          : (!bestFitsCard && area < bestArea);
      if (better) {
        bestFitsCard = fitsCard;
        bestArea = area;
        best = Uint8List.fromList(
          bytes.sublist(payloadStart, payloadEnd),
        );
      }
    }
    return best;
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
    clearPreviewCache();
  }

  static String _safeId(String value) {
    final cleaned = value.replaceAll(RegExp(r'[^0-9A-Za-z._-]'), '_');
    return cleaned.isEmpty ? 'theme' : cleaned;
  }
}
