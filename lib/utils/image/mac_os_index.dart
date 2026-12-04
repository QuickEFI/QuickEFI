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
    this.origin = '',
  });

  final String name;

  /// 资源站地址（worker 转发），失败时回退 [origin]。
  final String url;
  final int size;

  /// 上游原始地址（Apple / pika）。
  final String origin;

  List<String> get urls => [
        if (url.isNotEmpty) url,
        if (origin.isNotEmpty && origin != url) origin,
      ];

  factory MacInstallFile.fromJson(Map<String, dynamic> json) {
    return MacInstallFile(
      name: json['name']?.toString() ?? '',
      url: json['url']?.toString() ?? '',
      size: (json['size'] as num?)?.toInt() ?? 0,
      origin: json['origin']?.toString() ?? '',
    );
  }
}

/// 离线安装包来源。
class MacOfflineSource {
  const MacOfflineSource({
    required this.kind,
    required this.url,
    required this.size,
    this.origin = '',
  });

  final MacInstallKind kind;
  final String url;
  final int size;
  final String origin;

  List<String> get urls => [
        if (url.isNotEmpty) url,
        if (origin.isNotEmpty && origin != url) origin,
      ];

  factory MacOfflineSource.fromJson(Map<String, dynamic> json) {
    return MacOfflineSource(
      kind: MacInstallKind.fromName(json['kind']?.toString()),
      url: json['url']?.toString() ?? '',
      size: (json['size'] as num?)?.toInt() ?? 0,
      origin: json['origin']?.toString() ?? '',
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

  /// 把 pkg / rec / rdr 三份索引合并成一个版本视图。
  factory MacOsIndex.fromSplit({
    required Map<String, dynamic> pkg,
    required Map<String, dynamic> rec,
    required Map<String, dynamic> rdr,
    bool remote = true,
  }) {
    final builders = <String, _ReleaseBuilder>{};

    _ReleaseBuilder ensure(String id) =>
        builders.putIfAbsent(id, () => _ReleaseBuilder(id));

    for (final raw in (rec['entries'] as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()) {
      final id = raw['release']?.toString() ?? '';
      if (id.isEmpty) continue;
      ensure(id)
        ..name = raw['name']?.toString() ?? ''
        ..major = raw['major']?.toString() ?? ''
        ..accent = raw['accent']?.toString() ?? ''
        ..legacyRecovery = raw['legacyRecovery'] == true
        ..online = MacOnlineSource.fromJson(raw);
      for (final versionRaw in (raw['versions'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()) {
        final versionId = versionRaw['id']?.toString() ?? '';
        if (versionId.isEmpty) continue;
        final version = ensure(id).version(versionId);
        version.version = versionRaw['version']?.toString() ?? versionId;
        version.build = versionRaw['build']?.toString() ?? '';
        version.date = versionRaw['date']?.toString() ?? '';
        version.latest = versionRaw['latest'] == true;
        version.note = versionRaw['note']?.toString() ?? '';
      }
    }

    for (final raw in (pkg['catalog'] as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()) {
      final id = raw['release']?.toString() ?? '';
      if (id.isEmpty) continue;
      final builder = ensure(id);
      if (builder.name.isEmpty) builder.name = raw['name']?.toString() ?? '';
      if (builder.major.isEmpty) builder.major = raw['major']?.toString() ?? '';
      if (builder.accent.isEmpty) {
        builder.accent = raw['accent']?.toString() ?? '';
      }
      for (final versionRaw in (raw['versions'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()) {
        final versionId = versionRaw['id']?.toString() ?? '';
        if (versionId.isEmpty) continue;
        final version = builder.version(versionId);
        version.version = versionRaw['version']?.toString() ?? versionId;
        version.build = versionRaw['build']?.toString() ?? '';
        version.date = versionRaw['date']?.toString() ?? '';
        version.latest = versionRaw['latest'] == true;
        version.note = versionRaw['note']?.toString() ?? '';
        version.offline = MacOfflineSource.fromJson(versionRaw);
      }
    }

    for (final raw in (rdr['catalog'] as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()) {
      final id = raw['release']?.toString() ?? '';
      if (id.isEmpty) continue;
      final builder = ensure(id);
      if (builder.name.isEmpty) builder.name = raw['name']?.toString() ?? '';
      if (builder.major.isEmpty) builder.major = raw['major']?.toString() ?? '';
      if (builder.accent.isEmpty) {
        builder.accent = raw['accent']?.toString() ?? '';
      }
      for (final versionRaw in (raw['versions'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()) {
        final versionId = versionRaw['id']?.toString() ?? '';
        if (versionId.isEmpty) continue;
        final version = builder.version(versionId);
        version.version = versionRaw['version']?.toString() ?? versionId;
        version.build = versionRaw['build']?.toString() ?? '';
        version.date = versionRaw['date']?.toString() ?? '';
        version.latest = version.latest || versionRaw['latest'] == true;
        if (version.note.isEmpty) {
          version.note = versionRaw['note']?.toString() ?? '';
        }
        version.recovery = MacRecoverySource.fromJson(versionRaw);
      }
    }

    final releases = builders.values
        .where((builder) => builder.versions.isNotEmpty)
        .map((builder) => builder.build())
        .toList();
    final updated = [
      pkg['updated']?.toString() ?? '',
      rec['updated']?.toString() ?? '',
      rdr['updated']?.toString() ?? '',
    ].where((value) => value.isNotEmpty).fold<String>(
          '',
          (latest, value) => value.compareTo(latest) > 0 ? value : latest,
        );

    return MacOsIndex(
      updated: updated,
      releases: releases,
      fromRemote: remote,
    );
  }
}

class _ReleaseBuilder {
  _ReleaseBuilder(this.id);

  final String id;
  String name = '';
  String major = '';
  String accent = '';
  bool legacyRecovery = false;
  MacOnlineSource? online;
  final Map<String, _VersionBuilder> versions = {};

  _VersionBuilder version(String versionId) =>
      versions.putIfAbsent(versionId, () => _VersionBuilder(versionId));

  MacOsRelease build() {
    final list = versions.values.map((item) => item.toVersion()).toList();
    list.sort((a, b) {
      final left = a.version.isEmpty ? a.id : a.version;
      final right = b.version.isEmpty ? b.id : b.version;
      return right.compareTo(left);
    });
    return MacOsRelease(
      id: id,
      name: name,
      major: major,
      accent: accent,
      legacyRecovery: legacyRecovery,
      online: online,
      versions: list,
    );
  }
}

class _VersionBuilder {
  _VersionBuilder(this.id);

  final String id;
  String version = '';
  String build = '';
  String date = '';
  bool latest = false;
  String note = '';
  MacOfflineSource? offline;
  MacRecoverySource? recovery;

  MacOsVersion toVersion() => MacOsVersion(
        id: id,
        version: version.isEmpty ? id : version,
        build: build,
        date: date,
        latest: latest,
        note: note,
        offline: offline,
        recovery: recovery,
      );
}

/// macOS 版本索引：内置兜底 + RES 远程更新。
class MacOsIndexService {
  const MacOsIndexService._();

  static const String builtinAsset = 'assets/macos/releases.json';

  static const String resourceBase = 'https://efires.opkg.cn';

  static const String defaultUrl = '$resourceBase/data/releases.json';

  static const String themeIndexUrl = '$resourceBase/data/themes.json';

  /// 拆分索引的基地址：资源站优先，GitHub 作为回退。
  static const List<String> dataBases = <String>[
    resourceBase,
    'https://raw.githubusercontent.com/QuickEFI/QuickEFI-RES/main/docs/public',
    'https://quickefi.github.io/QuickEFI-RES',
  ];

  static const List<String> mirrors = <String>[
    defaultUrl,
    'https://raw.githubusercontent.com/QuickEFI/QuickEFI-RES/main/docs/public/data/releases.json',
    'https://quickefi.github.io/QuickEFI-RES/data/releases.json',
  ];

  static const List<String> themeMirrors = <String>[
    themeIndexUrl,
    'https://raw.githubusercontent.com/QuickEFI/QuickEFI-RES/main/docs/public/data/themes.json',
    'https://quickefi.github.io/QuickEFI-RES/data/themes.json',
  ];

  static Future<Directory> _cacheDir() async {
    final dir = Directory(await AppPaths.sub('index'));
    await dir.create(recursive: true);
    return dir;
  }

  static Future<File> _cacheFile() async {
    return File(p.join((await _cacheDir()).path, 'macos_releases.json'));
  }

  static Future<File> _splitCacheFile(String name) async {
    return File(p.join((await _cacheDir()).path, 'macos_$name.json'));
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

  static Future<MacOsIndex?> _loadCachedSplit() async {
    try {
      final pkg = await _splitCacheFile('pkg');
      final rec = await _splitCacheFile('rec');
      final rdr = await _splitCacheFile('rdr');
      if (!await pkg.exists() || !await rec.exists() || !await rdr.exists()) {
        return null;
      }
      return MacOsIndex.fromSplit(
        pkg: jsonDecode(await pkg.readAsString()) as Map<String, dynamic>,
        rec: jsonDecode(await rec.readAsString()) as Map<String, dynamic>,
        rdr: jsonDecode(await rdr.readAsString()) as Map<String, dynamic>,
      );
    } catch (_) {
      return null;
    }
  }

  /// 拉取远程合并索引并写入缓存；失败时抛异常，由调用方决定回退。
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

  /// 拉取 pkg / rec / rdr 三份拆分索引并合并。
  static Future<MacOsIndex> fetchSplit(String base) async {
    final root = base.replaceAll(RegExp(r'/+$'), '');
    final texts = await Future.wait([
      for (final name in const ['pkg', 'rec', 'rdr'])
        RemoteIndexService.fetchText('$root/data/$name.json'),
    ]);
    final index = MacOsIndex.fromSplit(
      pkg: jsonDecode(texts[0]) as Map<String, dynamic>,
      rec: jsonDecode(texts[1]) as Map<String, dynamic>,
      rdr: jsonDecode(texts[2]) as Map<String, dynamic>,
    );
    if (index.releases.isEmpty) {
      throw const RemoteIndexException('拆分索引中没有版本数据');
    }
    for (var index = 0; index < texts.length; index++) {
      final file = await _splitCacheFile(const ['pkg', 'rec', 'rdr'][index]);
      await file.writeAsString(texts[index], flush: true);
    }
    return index;
  }

  /// 自定义地址优先；否则依次尝试拆分索引、合并索引、缓存与内置索引。
  static Future<MacOsIndex> load({String? url}) async {
    final custom = url?.trim() ?? '';
    if (custom.isNotEmpty) {
      String? splitBase;
      if (custom.endsWith('/data/releases.json')) {
        splitBase = custom.substring(
          0,
          custom.length - '/data/releases.json'.length,
        );
      } else if (!custom.endsWith('.json')) {
        splitBase = custom;
      }
      if (splitBase != null && splitBase.isNotEmpty) {
        try {
          return await fetchSplit(splitBase);
        } catch (_) {}
      }
      try {
        return await fetchRemote(custom);
      } catch (_) {}
    }
    for (final base in dataBases) {
      try {
        return await fetchSplit(base);
      } catch (_) {}
    }
    for (final mergedUrl in mirrors) {
      try {
        return await fetchRemote(mergedUrl);
      } catch (_) {}
    }
    final cached = await loadCached() ?? await _loadCachedSplit();
    if (cached != null) return cached;
    return loadBuiltin();
  }
}
