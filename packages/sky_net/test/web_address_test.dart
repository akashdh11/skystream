// The one web-address rule (Rulings 2E-47 and 2E-48): an allow-list of http
// and https with a host, so schemes no block-list names fail too.
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_net/sky_net.dart';

void main() {
  test('http and https with a host pass, whatever the case', () {
    for (final address in [
      'http://example.test/',
      'https://example.test/path?q=1#top',
      'https://user:pass@example.test:8443/x',
      'http://127.0.0.1:8080/',
      'http://[::1]/',
      'HTTP://EXAMPLE.TEST/',
      'HtTpS://Example.Test/Path',
    ]) {
      expect(isWebAddress(Uri.parse(address)), isTrue, reason: address);
    }
    expect(isWebAddress(Uri(scheme: 'HTTPS', host: 'example.test')), isTrue);
  });

  test('every other scheme fails, those outside any block-list included', () {
    for (final address in [
      'ws://example.test/socket',
      'wss://example.test/socket',
      'gopher://example.test:70/1',
      'file:///etc/passwd',
      'file://server/share/x',
      'ftp://example.test/file',
      'data:text/html,<p>x</p>',
      'javascript:alert(1)',
      'mailto:someone@example.test',
      'chrome://settings',
      'about:blank',
      'blob:https://example.test/1234',
      'httpx://example.test/',
      'WS://EXAMPLE.TEST/',
      'FILE:///etc/passwd',
    ]) {
      expect(isWebAddress(Uri.parse(address)), isFalse, reason: address);
    }
  });

  test('an address with no host fails', () {
    for (final address in [
      'http:///path',
      'https:',
      'https:/path',
      '//example.test/no-scheme',
      '/relative/path',
      'example.test',
      '',
    ]) {
      expect(isWebAddress(Uri.parse(address)), isFalse, reason: address);
    }
    expect(isWebAddress(Uri()), isFalse);
  });
}
