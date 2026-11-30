import 'dart:convert';
import 'dart:io';

import 'package:quickefi/utils/constant.dart';
import 'package:sp_util/sp_util.dart';

class GithubReleaseAsset {
  const GithubReleaseAsset({
    required this.name,
    required this.downloadUrl,
    required this.size,
  });

  final String name;
  final String downloadUrl;
  final int size;
}

class GithubReleaseInfo {
  const GithubReleaseInfo({
    required this.tag,
    required this.name,
    required this.publishedAt,
    required this.assets,
  });

  final String tag;
  final String name;
  final String? publishedAt;
  final List<GithubReleaseAsset> assets;
}

/// 读取 GitHub 发布信息（OCLP 各分支与 KDK 列表）。
class GithubReleasesService {
  const GithubReleasesService._();

  /// 默认大陆加速前缀；偏好设置里可覆盖。
  static const String proxyPrefix = 'https://ghproxy.net/';

  static String proxied(String url) {
    final custom =
        (SpUtil.getString(Constant.githubProxyPrefix, defValue: '') ?? '')
            .trim();
    final prefix = custom.isEmpty ? proxyPrefix : custom;
    return '$prefix$url';
  }

  static Future<List<GithubReleaseInfo>> fetch(
    String repo, {
    int perPage = 12,
  }) async {
    final direct =
        'https://api.github.com/repos/$repo/releases?per_page=$perPage';
    final urls = [
      direct,
      'https://gh-proxy.com/$direct',
      'https://api.kkgithub.com/repos/$repo/releases?per_page=$perPage',
    ];
    final token = SpUtil.getString(Constant.githubApiToken, defValue: '') ?? '';
    Object? lastError;

    for (final url in urls) {
      final client = HttpClient()
        ..connectionTimeout = const Duration(seconds: 12);
      try {
        final request = await client.getUrl(Uri.parse(url));
        request.headers
          ..set(HttpHeaders.userAgentHeader, 'QuickEFI')
          ..set(HttpHeaders.acceptHeader, 'application/vnd.github+json');
        if (token.isNotEmpty && Uri.parse(url).host == 'api.github.com') {
          request.headers.set(
            HttpHeaders.authorizationHeader,
            'Bearer $token',
          );
        }

        final response = await request.close().timeout(
              const Duration(seconds: 15),
            );
        if (response.statusCode != 200) {
          lastError = HttpException('GitHub 返回 ${response.statusCode}');
          continue;
        }

        final body = await response.transform(utf8.decoder).join();
        final decoded = jsonDecode(body);
        if (decoded is! List) {
          lastError = const FormatException('发布列表格式错误');
          continue;
        }

        return decoded.whereType<Map>().map((item) {
          final assets = (item['assets'] as List? ?? const [])
              .whereType<Map>()
              .map(
                (asset) => GithubReleaseAsset(
                  name: (asset['name'] ?? '').toString(),
                  downloadUrl:
                      (asset['browser_download_url'] ?? '').toString(),
                  size: (asset['size'] as num?)?.toInt() ?? 0,
                ),
              )
              .toList();
          return GithubReleaseInfo(
            tag: (item['tag_name'] ?? '').toString(),
            name: (item['name'] ?? '').toString(),
            publishedAt: item['published_at']?.toString(),
            assets: assets,
          );
        }).toList();
      } catch (error) {
        lastError = error;
      } finally {
        client.close(force: true);
      }
    }
    throw lastError ?? HttpException('无法获取 GitHub 发布列表');
  }
}
