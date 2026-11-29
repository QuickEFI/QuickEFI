/// GitHub 下载镜像。国内网络优先使用 gh-proxy/ghfast，
/// 直连与其他镜像作为回退候选。
enum UpdateMirror {
  auto('自动（国内优先）'),
  github('GitHub 直连'),
  ghproxy('gh-proxy 加速'),
  ghfast('ghfast 加速'),
  kkgithub('kkgithub 镜像');

  const UpdateMirror(this.label);

  final String label;

  static const String ghProxyPrefix = 'https://gh-proxy.com/';
  static const String ghFastPrefix = 'https://ghfast.top/';
  static const String _kkgithubApi = 'https://api.kkgithub.com';

  static UpdateMirror fromName(String? name) {
    for (final item in UpdateMirror.values) {
      if (item.name == name) return item;
    }
    return UpdateMirror.auto;
  }

  /// GitHub API 候选地址，按优先级排列。
  List<String> apiCandidates({
    required String owner,
    required String repo,
    String suffix = '',
  }) {
    final direct = 'https://api.github.com/repos/$owner/$repo$suffix';
    final proxied = '$ghProxyPrefix$direct';
    final kkgithub = '$_kkgithubApi/repos/$owner/$repo$suffix';

    final primary = switch (this) {
      UpdateMirror.auto => proxied,
      UpdateMirror.github => direct,
      UpdateMirror.ghproxy => proxied,
      UpdateMirror.ghfast => proxied,
      UpdateMirror.kkgithub => kkgithub,
    };
    return _dedupe([primary, proxied, direct, kkgithub]);
  }

  /// 发布资源下载候选地址。
  List<String> assetCandidates(String directUrl) {
    final proxied = '$ghProxyPrefix$directUrl';
    final fast = '$ghFastPrefix$directUrl';
    final primary = switch (this) {
      UpdateMirror.auto => proxied,
      UpdateMirror.github => directUrl,
      UpdateMirror.ghproxy => proxied,
      UpdateMirror.ghfast => fast,
      UpdateMirror.kkgithub => proxied,
    };
    return _dedupe([primary, proxied, fast, directUrl]);
  }

  static List<String> _dedupe(List<String> values) {
    final seen = <String>{};
    return [
      for (final value in values)
        if (value.isNotEmpty && seen.add(value)) value,
    ];
  }
}
