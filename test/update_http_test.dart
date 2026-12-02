import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:quickefi/utils/update/update_http.dart';

void main() {
  test('TLS 证书错误可识别', () {
    expect(
      UpdateHttp.isCertificateError(
        const HandshakeException(
          'Handshake error in client (OS Error: '
          'CERTIFICATE_VERIFY_FAILED: unable to get local issuer certificate)',
        ),
      ),
      isTrue,
    );
    expect(
      UpdateHttp.isCertificateError(
        'HandshakeException: Handshake error in client',
      ),
      isTrue,
    );
    expect(
      UpdateHttp.isCertificateError(
        'SocketException: Failed host lookup: github.com',
      ),
      isFalse,
    );
    expect(UpdateHttp.isCertificateError('HTTP 404'), isFalse);
  });
}
