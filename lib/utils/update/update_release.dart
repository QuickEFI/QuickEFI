class UpdateAsset {
  const UpdateAsset({
    required this.name,
    required this.downloadUrl,
    required this.size,
  });

  final String name;
  final String downloadUrl;
  final int size;

  factory UpdateAsset.fromJson(Map<String, dynamic> json) {
    return UpdateAsset(
      name: (json['name'] ?? '').toString(),
      downloadUrl: (json['browser_download_url'] ?? '').toString(),
      size: (json['size'] as num?)?.toInt() ?? 0,
    );
  }

  bool get isZip => name.toLowerCase().endsWith('.zip');

  bool get isDebug {
    final lower = name.toLowerCase();
    return lower.contains('debug') || lower.contains('dsym');
  }
}

class UpdateRelease {
  const UpdateRelease({
    required this.tag,
    required this.name,
    required this.publishedAt,
    required this.assets,
    this.prerelease = false,
  });

  final String tag;
  final String name;
  final String publishedAt;
  final List<UpdateAsset> assets;
  final bool prerelease;

  String get version {
    var value = tag.trim();
    if (value.startsWith('v') || value.startsWith('V')) {
      value = value.substring(1);
    }
    return value;
  }

  factory UpdateRelease.fromJson(Map<String, dynamic> json) {
    final assets = (json['assets'] as List? ?? const [])
        .whereType<Map>()
        .map((item) => UpdateAsset.fromJson(Map<String, dynamic>.from(item)))
        .toList();
    return UpdateRelease(
      tag: (json['tag_name'] ?? '').toString(),
      name: (json['name'] ?? '').toString(),
      publishedAt: (json['published_at'] ?? '').toString(),
      assets: assets,
      prerelease: json['prerelease'] == true,
    );
  }

  /// OpenCore 发布包：优先 RELEASE，排除 DEBUG/IA32/Utilities。
  UpdateAsset? get openCoreAsset {
    final candidates = assets.where((asset) {
      final lower = asset.name.toLowerCase();
      return asset.isZip &&
          !asset.isDebug &&
          lower.contains('opencore') &&
          !lower.contains('ia32') &&
          !lower.contains('utilities');
    }).toList();

    if (candidates.isEmpty) return null;
    candidates.sort((a, b) => a.size.compareTo(b.size));
    return candidates.first;
  }

  /// Kext 发布包：排除 DEBUG 与符号文件，优先体积较小的正式包。
  List<UpdateAsset> get kextAssets {
    final candidates = assets
        .where((asset) => asset.isZip && !asset.isDebug)
        .toList()
      ..sort((a, b) => a.size.compareTo(b.size));
    return candidates.take(4).toList();
  }
}
