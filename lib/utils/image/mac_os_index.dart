import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:quickefi/utils/app_paths.dart';
import 'package:quickefi/utils/remote/remote_index_service.dart';

/// 离线安装包类型。
enum MacInstallKind {
  pkg('PKG', 'Apple 完整安装包'),
  dmg('DMG', 'Apple 磁盘映像');

  const MacInstallKind(this.label, this.description);

  final String label;
  final String description;

  static MacInstallKind fromName(String? raw) {
    return raw?.toLowerCase() == 'dmg'
        ? MacInstallKind.dmg
        : MacInstallKind.pkg;
  }
}

class MacInstallFile {
  const MacInstallFile({
    required this.name,
    required this.url,
    required this.size,
  });

  final String name;
  final String url;
  final int size;

  factory MacInstallFile.fromJson(Map<String, dynamic> json) {
    return MacInstallFile(
      name: json['name']?.toString() ?? '',
      url: json['url']?.toString() ?? '',
      size: (json['size'] as num?)?.toInt() ?? 0,
    );
  }
}

/// 离线安装包来源。
class MacOfflineSource {
  const MacOfflineSource({
    required this.kind,
    required this.url,
    required this.size,
  });

  final MacInstallKind kind;
  final String url;
  final int size;

  factory MacOfflineSource.fromJson(Map<String, dynamic> json) {
    return MacOfflineSource(
      kind: MacInstallKind.fromName(json['kind']?.toString()),
      url: json['url']?.toString() ?? '',
      size: (json['size'] as num?)?.toInt() ?? 0,
    );
  }
}

/// 恢复版（R-Drive 分卷）。
class MacRecoverySource {
  const MacRecoverySource({required this.parts});

  final List<MacInstallFile> parts;

  int get totalSize => parts.fold(0, (sum, part) => sum + part.size);

  factory MacRecoverySource.fromJson(Map<String, dynamic> json) {
    final parts = (json['parts'] as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(MacInstallFile.fromJson)
        .toList();
    return MacRecoverySource(parts: parts);
  }
}

/// 在线恢复（macrecovery）参数。
class MacOnlineSource {
  const MacOnlineSource({
    required this.boardId,
    required this.mlb,
    required this.osType,
  });

  final String boardId;
  final String mlb;
  final String osType;

  bool get isLatest => osType == 'latest';

  factory MacOnlineSource.fromJson(Map<String, dynamic> json) {
    return MacOnlineSource(
      boardId: json['boardId']?.toString() ?? '',
      mlb: json['mlb']?.toString() ?? '',
      osType: json['osType']?.toString() ?? 'default',
    );
  }
}

class MacOsVersion {
  const MacOsVersion({
    required this.id,
    required this.version,
    required this.build,
    required this.date,
    required this.latest,
    required this.note,
    this.offline,
    this.recovery,
  });

  final String id;
  final String version;
  final String build;
  final String date;
  final bool latest;
  final String note;
  final MacOfflineSource? offline;
  final MacRecoverySource? recovery;

  String get displayName => version.isEmpty ? id : version;

  factory MacOsVersion.fromJson(Map<String, dynamic> json) {
    final offline = json['offline'];
    final recovery = json['recovery'];
    return MacOsVersion(
      id: json['id']?.toString() ?? '',
      version: json['version']?.toString() ?? '',
      build: json['build']?.toString() ?? '',
      date: json['date']?.toString() ?? '',
      latest: json['latest'] == true,
      note: json['note']?.toString() ?? '',
      offline: offline is Map<String, dynamic>
          ? MacOfflineSource.fromJson(offline)
          : null,
      recovery: recovery is Map<String, dynamic>
          ? MacRecoverySource.fromJson(recovery)
          : null,
    );
  }
}

class MacOsRelease {
  const MacOsRelease({
    required this.id,
    required this.name,
    required this.major,
    required this.accent,
    required this.legacyRecovery,
    required this.online,
    required this.versions,
  });

  final String id;
  final String name;

  /// 主版本号，10.x 用字符串避免浮点精度问题。
  final String major;
  final String accent;

  /// Sonoma(14) 及以后 Recovery 挂不上 FAT32/ExFAT，离线盘需用旧版 Recovery 引导。
  final bool legacyRecovery;
  final MacOnlineSource? online;
  final List<MacOsVersion> versions;

  MacOsVersion? get defaultVersion {
    for (final version in versions) {
      if (version.latest) return version;
    }
    return versions.isEmpty ? null : versions.first;
  }

  factory MacOsRelease.fromJson(Map<String, dynamic> json) {
    final online = json['online'];
    return MacOsRelease(
      id: json['id']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
      major: json['major']?.toString() ?? '',
      accent: json['accent']?.toString() ?? '',
      legacyRecovery: json['legacyRecovery'] == true,
      online: online is Map<String, dynamic>
          ? MacOnlineSource.fromJson(online)
          : null,
      versions: (json['versions'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(MacOsVersion.fromJson)
          .toList(),
    );
  }
}

class MacOsIndex {
  const MacOsIndex({
    required this.updated,
    required this.releases,
    this.fromRemote = false,
  });

  final String updated;
  final List<MacOsRelease> releases;
  final bool fromRemote;

  factory MacOsIndex.fromJson(Map<String, dynamic> json,
      {bool remote = false}) {
    return MacOsIndex(
      updated: json['updated']?.toString() ?? '',
      fromRemote: remote,
      releases: (json['releases'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(MacOsRelease.fromJson)
          .toList(),
    );
  }
}

/// macOS 版本索引：内置兜底 + RES 远程更新。
class MacOsIndexService {
  const MacOsIndexService._();

  static const String builtinAsset = 'assets/macos/releases.json';

  static const String defaultUrl = 'https://efires.opkg.cn/data/releases.json';

  static const List<String> mirrors = <String>[
    defaultUrl,
    'https://raw.githubusercontent.com/QuickEFI/QuickEFI-RES/main/docs/public/data/releases.json',
    'https://quickefi.github.io/QuickEFI-RES/data/releases.json',
  ];

  static Future<File> _cacheFile() async {
    final dir = Directory(await AppPaths.sub('index'));
    await dir.create(recursive: true);
    return File(p.join(dir.path, 'macos_releases.json'));
  }

  static Future<MacOsIndex> loadBuiltin() async {
    final text = await rootBundle.loadString(builtinAsset);
    return MacOsIndex.fromJson(
      jsonDecode(text) as Map<String, dynamic>,
    );
  }

  static Future<MacOsIndex?> loadCached() async {
    try {
      final file = await _cacheFile();
      if (!await file.exists()) return null;
      final text = await file.readAsString();
      return MacOsIndex.fromJson(
        jsonDecode(text) as Map<String, dynamic>,
        remote: true,
      );
    } catch (_) {
      return null;
    }
  }

  /// 拉取远程索引并写入缓存；失败时抛异常，由调用方决定回退。
  static Future<MacOsIndex> fetchRemote(String url) async {
    final target = url.trim().isEmpty ? defaultUrl : url.trim();
    final text = await RemoteIndexService.fetchText(target);
    final json = jsonDecode(text) as Map<String, dynamic>;
    final index = MacOsIndex.fromJson(json, remote: true);
    if (index.releases.isEmpty) {
      throw const RemoteIndexException('索引中没有版本数据');
    }
    final file = await _cacheFile();
    await file.writeAsString(text, flush: true);
    return index;
  }

  /// 先按自定义地址、再按镜像列表尝试远程刷新；
  /// 全部失败时回退缓存，最后回退内置索引。
  static Future<MacOsIndex> load({String? url}) async {
    final candidates = <String>[
      if (url != null && url.trim().isNotEmpty) url.trim(),
      ...mirrors,
    ];
    for (final candidate in candidates) {
      try {
        return await fetchRemote(candidate);
      } catch (_) {}
    }
    final cached = await loadCached();
    if (cached != null) return cached;
    return loadBuiltin();
  }
}
