import 'dart:convert';
import 'dart:io';

import 'package:rapidefi/utils/image/image_market.dart';
import 'package:rapidefi/utils/theme/oc_theme_service.dart';

class RemoteIndexException implements Exception {
  const RemoteIndexException(this.message, {this.details = const []});

  final String message;
  final List<String> details;

  @override
  String toString() {
    if (details.isEmpty) return message;
    return '$message\n${details.take(3).join('\n')}';
  }
}

/// 主题 / 镜像 / OCLP 索引的统一拉取入口。
///
/// 与 `UpdateHttp` 的区别：这些索引是用户自定义的普通 JSON，
/// 不需要 GitHub 专用 Accept 头与限流文案。
class RemoteIndexService {
  const RemoteIndexService._();

  static const String _userAgent = 'RapidEFI-Pro';
  static const Duration _timeout = Duration(seconds: 20);

  static Future<String> fetchText(
    String url, {
    Duration timeout = _timeout,
  }) async {
    final trimmed = url.trim();
    if (trimmed.isEmpty) {
      throw const RemoteIndexException('尚未设置索引 URL');
    }
    final uri = Uri.tryParse(trimmed);
    if (uri == null || !uri.hasScheme) {
      throw RemoteIndexException('索引 URL 无效：$trimmed');
    }

    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 12)
      ..autoUncompress = true;
    try {
      final request = await client.getUrl(uri).timeout(timeout);
      request.headers
        ..set(HttpHeaders.userAgentHeader, _userAgent)
        ..set(HttpHeaders.acceptHeader, 'application/json,text/plain,*/*');
      final response = await request.close().timeout(timeout);
      final body =
          await response.transform(utf8.decoder).join().timeout(timeout);
      if (response.statusCode != HttpStatus.ok) {
        throw RemoteIndexException(
          '索引返回 HTTP ${response.statusCode}',
          details: [trimmed],
        );
      }
      return body;
    } on RemoteIndexException {
      rethrow;
    } catch (error) {
      throw RemoteIndexException('拉取索引失败：$error', details: [trimmed]);
    } finally {
      client.close(force: true);
    }
  }

  static Future<ThemeMarketIndex> fetchThemeIndex(String url) async {
    final body = await fetchText(url);
    try {
      return ThemeMarketIndex.parse(body);
    } on FormatException catch (error) {
      throw RemoteIndexException('主题索引格式错误：${error.message}');
    }
  }

  static Future<ImageMarketIndex> fetchImageIndex(String url) async {
    final body = await fetchText(url);
    try {
      return ImageMarketIndex.parse(body);
    } on FormatException catch (error) {
      throw RemoteIndexException('镜像索引格式错误：${error.message}');
    }
  }
}
