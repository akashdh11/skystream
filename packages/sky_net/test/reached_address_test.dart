import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_net/sky_net.dart';

String _reached(String asked, List<String> locations) =>
    '${reachedAddressOf(Response<Object?>(
      requestOptions: RequestOptions(path: asked),
      redirects: [for (final location in locations) RedirectRecord(302, 'GET', Uri.parse(location))],
    ))}';

void main() {
  test('an answer without a redirect came from the address asked', () {
    expect(
      _reached('https://site.test/a?b=c', const []),
      'https://site.test/a?b=c',
    );
  });

  test('a redirect that names a path alone stays on the host it came from', () {
    expect(
      _reached('https://site.test/a/b', ['/en/']),
      'https://site.test/en/',
    );
    expect(
      _reached('https://site.test/a/b', ['c?d=e']),
      'https://site.test/a/c?d=e',
    );
    expect(
      _reached('https://site.test/a', [
        'https://other.test:8443/x/y',
        '../z',
        '//third.test/w',
        '/end',
      ]),
      'https://third.test/end',
    );
  });
}
