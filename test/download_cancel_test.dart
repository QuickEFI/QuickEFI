import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:quickefi/utils/update/update_http.dart';

void main() {
  test('取消下载会中止请求并删除 part 文件', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      try {
        request.response.headers.contentLength = 4 * 1024 * 1024;
        for (var i = 0; i < 40; i++) {
          request.response.add(List<int>.filled(100 * 1024, 1));
          await request.response.flush();
          await Future<void>.delayed(const Duration(milliseconds: 20));
        }
        await request.response.close();
      } catch (_) {}
    });

    final dir = await Directory.systemTemp.createTemp('quickefi-cancel');
    final file = File('${dir.path}/image.bin');
    final token = DownloadCancelToken();
    final future = UpdateHttp.download(
      ['http://127.0.0.1:${server.port}/image.bin'],
      file,
      cancelToken: token,
    );

    await Future<void>.delayed(const Duration(milliseconds: 100));
    token.cancel();
    await expectLater(future, throwsA(isA<DownloadCancelledException>()));
    expect(await File('${file.path}.part').exists(), isFalse);
    expect(await file.exists(), isFalse);

    await server.close(force: true);
    await dir.delete(recursive: true);
  });
}
