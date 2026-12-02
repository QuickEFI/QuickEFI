import 'dart:async';
import 'dart:convert';
import 'dart:io';

class UpdateHttpException implements Exception {
  const UpdateHttpException(this.message, {this.details = const []});

  final String message;
  final List<String> details;

  @override
  String toString() {
    if (details.isEmpty) return message;
    return '$message\n${details.take(3).join('\n')}';
  }
}

typedef UpdateDownloadProgress = void Function(
  double? fraction,
  int received,
  int total,
);

class UpdateHttp {
  const UpdateHttp._();

  static const String _userAgent = 'QuickEFI';

  static Future<dynamic> getJson(
    List<String> urls, {
    Duration timeout = const Duration(seconds: 18),
  }) async {
    final errors = <String>[];
    for (final url in urls) {
      final client = HttpClient()
        ..connectionTimeout = const Duration(seconds: 12)
        ..autoUncompress = true;
      try {
        final request = await client.getUrl(Uri.parse(url)).timeout(timeout);
        request.headers
          ..set(HttpHeaders.userAgentHeader, _userAgent)
          ..set(HttpHeaders.acceptHeader, 'application/json');

        final response = await request.close().timeout(timeout);
        final body =
            await response.transform(utf8.decoder).join().timeout(timeout);

        if (response.statusCode != HttpStatus.ok) {
          final message = response.statusCode == HttpStatus.forbidden
              ? '更新接口返回 403（可能被限流或需要人机验证）'
              : '更新接口返回 ${response.statusCode}';
          errors.add('$url -> $message');
          continue;
        }

        return jsonDecode(body);
      } catch (error) {
        errors.add('$url -> $error');
      } finally {
        client.close(force: true);
      }
    }

    throw UpdateHttpException(
      '无法连接更新服务器，请切换下载镜像后重试',
      details: errors,
    );
  }

  /// 读取纯文本（例如发布里的 `SHA256SUMS.txt`），逐个候选地址回退。
  static Future<String> getText(
    List<String> urls, {
    Duration timeout = const Duration(seconds: 20),
  }) async {
    final errors = <String>[];
    for (final url in urls) {
      final client = HttpClient()
        ..connectionTimeout = const Duration(seconds: 12)
        ..autoUncompress = true;
      try {
        final request = await client.getUrl(Uri.parse(url)).timeout(timeout);
        request.headers
          ..set(HttpHeaders.userAgentHeader, _userAgent)
          ..set(HttpHeaders.acceptHeader, '*/*');

        final response = await request.close().timeout(timeout);
        final body =
            await response.transform(utf8.decoder).join().timeout(timeout);
        if (response.statusCode != HttpStatus.ok) {
          errors.add('$url -> HTTP ${response.statusCode}');
          continue;
        }
        return body;
      } catch (error) {
        errors.add('$url -> $error');
      } finally {
        client.close(force: true);
      }
    }

    throw UpdateHttpException(
      '无法获取文本内容，请切换下载源后重试',
      details: errors,
    );
  }

  static Future<void> download(
    List<String> urls,
    File destination, {
    UpdateDownloadProgress? onProgress,
    Duration timeout = const Duration(seconds: 30),
  }) async {
    final errors = <String>[];
    for (final url in urls) {
      final client = HttpClient()
        ..connectionTimeout = const Duration(seconds: 12)
        ..autoUncompress = false;
      final part = File('${destination.path}.part');
      IOSink? sink;
      try {
        final request = await client.getUrl(Uri.parse(url)).timeout(timeout);
        request.headers
          ..set(HttpHeaders.userAgentHeader, _userAgent)
          ..set(HttpHeaders.acceptHeader, '*/*');

        final response = await request.close().timeout(timeout);
        if (response.statusCode != HttpStatus.ok) {
          errors.add('$url -> HTTP ${response.statusCode}');
          continue;
        }

        final total = response.contentLength;
        var received = 0;
        await destination.parent.create(recursive: true);
        if (await part.exists()) await part.delete();
        sink = part.openWrite();

        await for (final chunk in response.timeout(timeout)) {
          sink.add(chunk);
          received += chunk.length;
          onProgress?.call(
            total > 0 ? received / total : null,
            received,
            total,
          );
        }
        await sink.flush();
        await sink.close();
        sink = null;

        if (total > 0 && received < total) {
          errors.add('$url -> 下载不完整（$received/$total）');
          continue;
        }

        if (await destination.exists()) await destination.delete();
        await part.rename(destination.path);
        onProgress?.call(1, received, total > 0 ? total : received);
        return;
      } catch (error) {
        errors.add('$url -> $error');
      } finally {
        try {
          await sink?.close();
        } catch (_) {}
        if (await part.exists()) {
          try {
            await part.delete();
          } catch (_) {}
        }
        client.close(force: true);
      }
    }

    throw UpdateHttpException(
      '下载失败，请切换下载镜像后重试',
      details: errors,
    );
  }
}
