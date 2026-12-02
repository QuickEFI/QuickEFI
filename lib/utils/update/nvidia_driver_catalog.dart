import 'package:quickefi/utils/update/github_releases.dart';

/// NullMoth NVIDIA 驱动发布里的资产种类。
///
/// - [driver]    主驱动包 `nullmoth-nvidia-<ver>.tar.gz`，用于 macOS 15.5 及以上与 macOS 26。
/// - [legacy]    旧系统套件 `nullmoth-nvidia-legacy-<rel>-<ver>.tar.gz`，每个 macOS 版本一个（10.7 ~ 14）。
/// - [companion] 1401 Mac 安装器 `1401-Mac-<ver>.dmg/.zip`，可选，用来代替手动安装。
enum NvidiaImageKind { driver, legacy, companion }

/// 旧系统套件对应的 macOS 版本名（取自 1401 的 p1401/legacy.py）。
const Map<String, String> nvidiaLegacyReleaseNames = {
  '10.7': 'Mac OS X 10.7 Lion',
  '10.8': 'OS X 10.8 Mountain Lion',
  '10.9': 'OS X 10.9 Mavericks',
  '10.10': 'OS X 10.10 Yosemite',
  '10.11': 'OS X 10.11 El Capitan',
  '10.12': 'macOS 10.12 Sierra',
  '10.13': 'macOS 10.13 High Sierra',
  '10.14': 'macOS 10.14 Mojave',
  '10.15': 'macOS 10.15 Catalina',
  '11': 'macOS 11 Big Sur',
  '12': 'macOS 12 Monterey',
  '13': 'macOS 13 Ventura',
  '14': 'macOS 14 Sonoma',
};

/// Darwin 主版本 -> 旧系统套件的版本号（与 1401 的 legacy.RELEASE 一致）。
const Map<int, String> nvidiaLegacyReleaseByDarwin = {
  11: '10.7',
  12: '10.8',
  13: '10.9',
  14: '10.10',
  15: '10.11',
  16: '10.12',
  17: '10.13',
  18: '10.14',
  19: '10.15',
  20: '11',
  21: '12',
  22: '13',
  23: '14',
};

/// 主驱动包覆盖的最低 Darwin（macOS 15.5）。
const int nvidiaMainMinDarwin = 24;

/// 下载源。`auto` 先试 NullMoth 官方镜像，再依次回退到其它加速与直连。
enum NvidiaDownloadSource {
  auto('自动（官方镜像优先）'),
  mirror('NullMoth 官方镜像'),
  ghproxy('ghproxy.net'),
  proxyCom('gh-proxy.com'),
  ghfast('ghfast.top'),
  direct('GitHub 直连');

  const NvidiaDownloadSource(this.label);

  final String label;

  /// NullMoth 把每个发布文件在自己站点上放了一份，GitHub 被墙或限流时可直接下载。
  static const String mirrorBase = 'https://nullmothsystems.com/download/nvidia/';

  static final RegExp _releaseUrl = RegExp(
    r'^https://github\.com/nullmoth/nvidia-macos-driver/releases/download/(v[0-9][0-9.]*)/([A-Za-z0-9][A-Za-z0-9._-]*)$',
  );

  /// 官方镜像地址；不是本项目的 GitHub 发布文件时返回空串。
  static String mirrorOf(String url) {
    final match = _releaseUrl.firstMatch(url);
    if (match == null) return '';
    return '$mirrorBase${match.group(1)}/${match.group(2)}';
  }

  /// 同一文件在不同下载源下的候选地址，按优先级排列。
  List<String> urlsFor(String url) {
    final mirror = mirrorOf(url);
    final ghproxy = 'https://ghproxy.net/$url';
    final proxyCom = 'https://gh-proxy.com/$url';
    final ghfast = 'https://ghfast.top/$url';

    final primary = switch (this) {
      NvidiaDownloadSource.auto => mirror.isEmpty ? url : mirror,
      NvidiaDownloadSource.mirror => mirror.isEmpty ? url : mirror,
      NvidiaDownloadSource.ghproxy => ghproxy,
      NvidiaDownloadSource.proxyCom => proxyCom,
      NvidiaDownloadSource.ghfast => ghfast,
      NvidiaDownloadSource.direct => url,
    };

    final seen = <String>{};
    return [
      for (final candidate in [primary, mirror, ghproxy, proxyCom, ghfast, url])
        if (candidate.isNotEmpty && seen.add(candidate)) candidate,
    ];
  }
}

/// 发布里的一个驱动镜像文件。
class NvidiaDriverImage {
  const NvidiaDriverImage({
    required this.name,
    required this.url,
    required this.size,
    required this.kind,
    this.release = '',
    this.sha256 = '',
  });

  /// 发布里的文件名，例如 `nullmoth-nvidia-legacy-14-3.1.tar.gz`。
  final String name;

  /// GitHub 直连地址。
  final String url;

  /// 文件大小（字节），取自发布资产；未知为 0。
  final int size;

  final NvidiaImageKind kind;

  /// 旧系统套件对应的 macOS 版本（`10.7` ~ `14`），其它种类为空串。
  final String release;

  /// 发布 `SHA256SUMS.txt` 里记录的摘要；未取得时为空串。
  final String sha256;

  bool get isArchive => name.toLowerCase().endsWith('.tar.gz');

  bool get isCompanion => kind == NvidiaImageKind.companion;

  String get mirrorUrl => NvidiaDownloadSource.mirrorOf(url);

  /// 这个镜像对应的系统，用于列表副标题。
  String get targetLabel => switch (kind) {
        NvidiaImageKind.driver => 'macOS 15.5 及以上 / macOS 26',
        NvidiaImageKind.legacy =>
          nvidiaLegacyReleaseNames[release] ?? 'macOS $release',
        NvidiaImageKind.companion => '1401 Mac 安装器（可选）',
      };

  /// 列表里的短名称。
  String get shortName => switch (kind) {
        NvidiaImageKind.driver => '主驱动包',
        NvidiaImageKind.legacy =>
          '${nvidiaLegacyReleaseNames[release] ?? release} 驱动套件',
        NvidiaImageKind.companion => '1401 Mac 安装器',
      };

  /// 安装位置说明：驱动装到 /Library/Extensions，不进 EFI。
  String get installNote => switch (kind) {
        NvidiaImageKind.driver => '安装到 /Library/Extensions，重启后加载',
        NvidiaImageKind.legacy => '实验性套件，只启动显示驱动（nvfb=1）',
        NvidiaImageKind.companion => '由 1401 应用负责安装驱动与修改 OpenCore',
      };

  String get sizeLabel => formatNvidiaSize(size);

  NvidiaDriverImage withSha256(String value) => NvidiaDriverImage(
        name: name,
        url: url,
        size: size,
        kind: kind,
        release: release,
        sha256: value,
      );
}

/// 一次发布里的全部可下载镜像。
class NvidiaDriverCatalog {
  const NvidiaDriverCatalog({
    required this.tag,
    required this.version,
    required this.images,
  });

  final String tag;
  final String version;
  final List<NvidiaDriverImage> images;

  static final RegExp _mainPattern = RegExp(r'^nullmoth-nvidia-([0-9][0-9.]*)\.tar\.gz$');
  static final RegExp _legacyPattern =
      RegExp(r'^nullmoth-nvidia-legacy-([0-9][0-9.]*)-([0-9][0-9.]*)\.tar\.gz$');
  static final RegExp _companionPattern = RegExp(r'^1401-Mac-([0-9][0-9.]*)\.(dmg|zip)$');

  /// 从发布资产建立目录；没有可识别的驱动文件时返回 null。
  static NvidiaDriverCatalog? fromRelease(
    GithubReleaseInfo release, {
    Map<String, String> sums = const {},
  }) {
    final images = <NvidiaDriverImage>[];
    var version = release.tag.replaceFirst(RegExp(r'^v'), '');

    for (final asset in release.assets) {
      final name = asset.name;
      final sha = sums[name] ?? '';

      final main = _mainPattern.firstMatch(name);
      if (main != null) {
        version = main.group(1)!;
        images.add(NvidiaDriverImage(
          name: name,
          url: asset.downloadUrl,
          size: asset.size,
          kind: NvidiaImageKind.driver,
          sha256: sha,
        ));
        continue;
      }

      final legacy = _legacyPattern.firstMatch(name);
      if (legacy != null) {
        images.add(NvidiaDriverImage(
          name: name,
          url: asset.downloadUrl,
          size: asset.size,
          kind: NvidiaImageKind.legacy,
          release: legacy.group(1)!,
          sha256: sha,
        ));
        continue;
      }

      if (_companionPattern.hasMatch(name)) {
        images.add(NvidiaDriverImage(
          name: name,
          url: asset.downloadUrl,
          size: asset.size,
          kind: NvidiaImageKind.companion,
          sha256: sha,
        ));
      }
    }

    if (images.isEmpty) return null;
    images.sort(_compare);
    return NvidiaDriverCatalog(
      tag: release.tag,
      version: version,
      images: images,
    );
  }

  NvidiaDriverImage? get main {
    for (final image in images) {
      if (image.kind == NvidiaImageKind.driver) return image;
    }
    return null;
  }

  /// 旧系统套件，按 macOS 版本从旧到新。
  List<NvidiaDriverImage> get legacyKits => images
      .where((image) => image.kind == NvidiaImageKind.legacy)
      .toList(growable: false);

  /// 1401 安装器，优先 `.dmg`。
  NvidiaDriverImage? get companion {
    NvidiaDriverImage? fallback;
    for (final image in images) {
      if (image.kind != NvidiaImageKind.companion) continue;
      if (image.name.toLowerCase().endsWith('.dmg')) return image;
      fallback ??= image;
    }
    return fallback;
  }

  /// 目标系统对应的镜像：15.5 及以上用主驱动包，10.13 ~ 14 用对应的旧系统套件。
  NvidiaDriverImage? recommendedFor(int darwinMajor) {
    if (darwinMajor <= 0 || darwinMajor >= nvidiaMainMinDarwin) return main;
    final release = nvidiaLegacyReleaseByDarwin[darwinMajor];
    if (release == null) return null;
    for (final image in images) {
      if (image.kind == NvidiaImageKind.legacy && image.release == release) {
        return image;
      }
    }
    return null;
  }

  /// `SHA256SUMS.txt` 的候选地址：官方镜像、加速与直连。
  static List<String> sumsUrls(GithubReleaseInfo release) {
    var direct = '';
    for (final asset in release.assets) {
      if (asset.name == 'SHA256SUMS.txt') {
        direct = asset.downloadUrl;
        break;
      }
    }
    if (direct.isEmpty) {
      direct = 'https://github.com/nullmoth/nvidia-macos-driver/releases/download/'
          '${release.tag}/SHA256SUMS.txt';
    }
    return NvidiaDownloadSource.auto.urlsFor(direct);
  }

  static int _compare(NvidiaDriverImage a, NvidiaDriverImage b) {
    // NvidiaImageKind 的声明顺序就是列表顺序：主驱动包 -> 旧系统套件 -> 1401 安装器。
    final kind = a.kind.index.compareTo(b.kind.index);
    if (kind != 0) return kind;
    if (a.kind == NvidiaImageKind.legacy) {
      final left = _versionParts(a.release);
      final right = _versionParts(b.release);
      for (var i = 0; i < left.length && i < right.length; i++) {
        final diff = left[i] - right[i];
        if (diff != 0) return diff;
      }
    }
    return a.name.compareTo(b.name);
  }

  static List<int> _versionParts(String version) {
    final parts = version.split('.').map(int.tryParse).whereType<int>().toList();
    if (parts.length == 1) parts.add(0);
    return parts;
  }
}

/// 解析发布里的 `SHA256SUMS.txt`：`<sha256>  <文件名>` 每行一条。
Map<String, String> parseNvidiaSums(String text) {
  final sums = <String, String>{};
  final pattern = RegExp(r'^([0-9a-fA-F]{64})\s+\*?(.+)$');
  for (final raw in text.split('\n')) {
    final line = raw.trim();
    if (line.isEmpty) continue;
    final match = pattern.firstMatch(line);
    if (match == null) continue;
    sums[match.group(2)!.trim()] = match.group(1)!.toLowerCase();
  }
  return sums;
}

String formatNvidiaSize(int bytes) {
  if (bytes <= 0) return '大小未知';
  const units = ['B', 'KB', 'MB', 'GB'];
  var value = bytes.toDouble();
  var unit = 0;
  while (value >= 1024 && unit < units.length - 1) {
    value /= 1024;
    unit++;
  }
  final decimals = unit == 0 || value >= 100 ? 0 : 1;
  return '${value.toStringAsFixed(decimals)} ${units[unit]}';
}
