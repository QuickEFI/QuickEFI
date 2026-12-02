import 'dart:convert';

/// 镜像类型：与设置里的“镜像列表”索引对应。
enum ImageKind {
  dmg('DMG', 'dmg', 'Apple 磁盘映像'),
  iso('ISO', 'iso', '标准光盘映像'),
  rdr('RDR', 'rdr', 'R-Drive Image 映像'),
  cdr('CDR', 'cdr', 'ISO 改名后的 macOS 映像'),
  rec('REC', 'rec', 'OpenCore 恢复镜像（ESP/FAT32）');

  const ImageKind(this.label, this.extension, this.description);

  final String label;
  final String extension;
  final String description;

  static ImageKind fromName(String? raw) {
    final value = (raw ?? '').toLowerCase().trim();
    for (final kind in ImageKind.values) {
      if (kind.name == value || kind.extension == value) return kind;
    }
    return ImageKind.dmg;
  }
}

class ImageMarketEntry {
  const ImageMarketEntry({
    required this.id,
    required this.name,
    required this.kind,
    required this.version,
    required this.size,
    required this.sha256,
    required this.urls,
    required this.notes,
  });

  final String id;
  final String name;
  final ImageKind kind;
  final String version;
  final int size;
  final String sha256;
  final List<String> urls;
  final String notes;

  String get sizeText {
    if (size <= 0) return '未知大小';
    final gb = size / (1024 * 1024 * 1024);
    if (gb >= 1) return '${gb.toStringAsFixed(2)} GB';
    final mb = size / (1024 * 1024);
    return '${mb.toStringAsFixed(0)} MB';
  }

  String get fileName {
    final base = id.trim().isEmpty ? name.trim() : id.trim();
    final safe = base.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_');
    return '${safe.isEmpty ? 'image' : safe}.${kind.extension}';
  }

  factory ImageMarketEntry.fromJson(Map<String, dynamic> json) {
    return ImageMarketEntry(
      id: json['id']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
      kind: ImageKind.fromName(json['type']?.toString()),
      version: json['version']?.toString() ?? '',
      size: (json['size'] as num?)?.toInt() ?? 0,
      sha256: json['sha256']?.toString() ?? '',
      urls: (json['urls'] as List<dynamic>?)
              ?.map((item) => item.toString())
              .where((item) => item.isNotEmpty)
              .toList() ??
          const [],
      notes: json['notes']?.toString() ?? '',
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'type': kind.name,
        'version': version,
        'size': size,
        'sha256': sha256,
        'urls': urls,
        'notes': notes,
      };
}

class ImageMarketIndex {
  const ImageMarketIndex({required this.schema, required this.images});

  final int schema;
  final List<ImageMarketEntry> images;

  factory ImageMarketIndex.parse(String raw) {
    final decoded = jsonDecode(raw);
    if (decoded is! Map) {
      throw const FormatException('镜像索引不是 JSON 对象');
    }
    final schema = (decoded['schema'] as num?)?.toInt() ?? 1;
    if (schema > 1) {
      throw FormatException('不支持的镜像索引版本：$schema');
    }
    final list = decoded['images'];
    if (list is! List) {
      throw const FormatException('镜像索引缺少 images 数组');
    }
    final images = list
        .whereType<Map>()
        .map((item) => ImageMarketEntry.fromJson(
              Map<String, dynamic>.from(item),
            ))
        .where((item) => item.urls.isNotEmpty)
        .toList();
    return ImageMarketIndex(schema: schema, images: images);
  }
}
