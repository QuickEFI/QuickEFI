import 'dart:convert';
import 'dart:io';

/// 社区 EFI 上传：把生成的 EFI 压缩包与整机信息提交到 QuickEFI-CDN。
class EfiUploadService {
  const EfiUploadService._();

  static const String baseUrl = 'https://ocdata.524228.xyz';

  static Future<EfiUploadResult> submit({
    required File efiZip,
    required Map<String, String> fields,
  }) async {
    if (!await efiZip.exists()) {
      return const EfiUploadResult(false, 'EFI 压缩包不存在');
    }
    final boundary = '----quickefi${DateTime.now().microsecondsSinceEpoch}';
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 20);
    try {
      final request = await client
          .postUrl(Uri.parse('$baseUrl/api/submissions'))
          .timeout(const Duration(seconds: 30));
      request.headers.set(
        HttpHeaders.contentTypeHeader,
        'multipart/form-data; boundary=$boundary',
      );
      request.headers.set(HttpHeaders.acceptHeader, 'application/json');

      void field(String name, String value) {
        request.add(utf8.encode('--$boundary\r\n'));
        request.add(
          utf8.encode('Content-Disposition: form-data; name="$name"\r\n\r\n'),
        );
        request.add(utf8.encode(value));
        request.add(utf8.encode('\r\n'));
      }

      fields.forEach(field);

      request.add(utf8.encode('--$boundary\r\n'));
      request.add(
        utf8.encode(
          'Content-Disposition: form-data; name="efi"; filename="EFI.zip"\r\n'
          'Content-Type: application/zip\r\n\r\n',
        ),
      );
      await request.addStream(efiZip.openRead());
      request.add(utf8.encode('\r\n--$boundary--\r\n'));

      final response = await request.close().timeout(
            const Duration(minutes: 3),
          );
      final text = await response.transform(utf8.decoder).join();
      Map<String, dynamic> json = const {};
      try {
        json = jsonDecode(text) as Map<String, dynamic>;
      } catch (_) {}
      if (response.statusCode == 200 || response.statusCode == 201) {
        final data = json['data'];
        final id = data is Map ? data['id']?.toString() ?? '' : '';
        return EfiUploadResult(true, '已提交，等待管理员审核', id: id);
      }
      final message = json['error']?.toString();
      if (message != null && message.isNotEmpty) {
        return EfiUploadResult(false, message);
      }
      return EfiUploadResult(false, '上传失败（HTTP ${response.statusCode}）');
    } catch (error) {
      return EfiUploadResult(false, '上传失败：$error');
    } finally {
      client.close(force: true);
    }
  }
}

class EfiUploadResult {
  const EfiUploadResult(this.success, this.message, {this.id = ''});

  final bool success;
  final String message;
  final String id;
}
