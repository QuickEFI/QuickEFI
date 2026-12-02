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
    int expectedBytes = 0,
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
        // 证书校验失败时 Dart 自带的 BoringSSL 读不到系统根证书，
        // 换成系统 curl（Windows 走 Schannel）通常能通过企业代理/杀毒软件的根证书。
        if (isCertificateError(error) &&
            await _downloadWithCurl(
              url,
              destination,
              onProgress: onProgress,
              expectedBytes: expectedBytes,
            )) {
          return;
        }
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

    final certificateBlocked =
        errors.isNotEmpty && errors.every(isCertificateError);
    throw UpdateHttpException(
      certificateBlocked
          ? '下载失败：HTTPS 证书校验未通过，通常是代理或杀毒软件在扫描加密流量；'
              '请换个下载镜像，或暂时关闭系统的 HTTPS 扫描后重试'
          : '下载失败，请切换下载镜像后重试',
      details: errors,
    );
  }

  /// 是否为 TLS 证书类错误。
  static bool isCertificateError(Object error) {
    if (error is HandshakeException || error is TlsException) return true;
    final text = '$error';
    return text.contains('CERTIFICATE') ||
        text.contains('HandshakeException') ||
        text.contains('TlsException');
  }

  /// 用系统 curl 兜底下载；成功返回 true。
  static Future<bool> _downloadWithCurl(
    String url,
    File destination, {
    UpdateDownloadProgress? onProgress,
    int expectedBytes = 0,
  }) async {
    final part = File('${destination.path}.part');
    final exe = Platform.isWindows ? 'curl.exe' : 'curl';
    Process? process;
    Timer? ticker;
    try {
      await destination.parent.create(recursive: true);
      if (await part.exists()) await part.delete();
      process = await Process.start(exe, [
        '--location',
        '--fail',
        '--silent',
        '--show-error',
        '--retry',
        '2',
        '--retry-delay',
        '1',
        '--connect-timeout',
        '15',
        '--user-agent',
        _userAgent,
        '--output',
        part.path,
        url,
      ]);
      unawaited(process.stdout.drain<void>());
      unawaited(process.stderr.drain<void>());

      ticker = Timer.periodic(const Duration(milliseconds: 500), (_) {
        var received = 0;
        try {
          if (part.existsSync()) received = part.lengthSync();
        } catch (_) {}
        onProgress?.call(
          expectedBytes > 0 ? received / expectedBytes : null,
          received,
          expectedBytes,
        );
      });

      final code = await process.exitCode;
      ticker.cancel();
      ticker = null;
      if (code != 0 || !await part.exists()) return false;

      final length = await part.length();
      if (length == 0) return false;

      if (await destination.exists()) await destination.delete();
      await part.rename(destination.path);
      onProgress?.call(
        1,
        length,
        expectedBytes > 0 ? expectedBytes : length,
      );
      return true;
    } catch (_) {
      return false;
    } finally {
      ticker?.cancel();
      process?.kill();
      if (await part.exists()) {
        try {
          await part.delete();
        } catch (_) {}
      }
    }
  }
}
