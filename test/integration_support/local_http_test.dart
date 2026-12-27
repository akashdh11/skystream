// The device suites' shared local HTTP on the host (plan 2J, Ruling 2J-55):
// PlainOrigins, which the core-loop and JS pool suites put under CloudStream's
// catalog, and answerJson, which their test servers answer with.

import 'dart:convert';
import 'dart:io';
import 'dart:isolate' show TransferableTypedData;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_extensions/sky_extensions.dart'
    show CallScope, ExtensionHttp, ExtensionHttpRequest, ExtensionHttpResponse;
import 'package:sky_test/sky_test.dart' show TestHttpServer;

import '../../integration_test/support/local_http.dart';

/// An extension HTTP that answers 204 to everything, and keeps each request
/// and its scope.
final class _Recording implements ExtensionHttp {
  final requests = <(ExtensionHttpRequest, CallScope)>[];

  @override
  Future<ExtensionHttpResponse> send(
    ExtensionHttpRequest request, {
    required CallScope scope,
  }) async {
    requests.add((request, scope));
    return ExtensionHttpResponse(
      statusCode: 204,
      headers: const {},
      finalUrl: request.url,
      body: TransferableTypedData.fromList([Uint8List(0)]),
      head: Uint8List(0),
    );
  }
}

void main() {
  group('PlainOrigins', () {
    test('an https request to one of its origins goes over http, the rest of '
        'it as it was, under the same scope', () async {
      final http = _Recording();
      final scope = CallScope();
      await PlainOrigins(http, {'127.0.0.1:8765'}).send(
        ExtensionHttpRequest(
          method: 'POST',
          url: Uri.parse('https://127.0.0.1:8765/cs/plugins.json?k=v'),
          headers: const {'X-Test': 'yes'},
          body: 'body',
        ),
        scope: scope,
      );
      final (sent, at) = http.requests.single;
      expect('${sent.url}', 'http://127.0.0.1:8765/cs/plugins.json?k=v');
      expect(sent.method, 'POST');
      expect(sent.headers, {'X-Test': 'yes'});
      expect(sent.body, 'body');
      expect(identical(at, scope), isTrue);
    });

    test('any other request goes as it is: another origin, another port, or '
        'one over http already', () async {
      final http = _Recording();
      final plain = PlainOrigins(http, {'127.0.0.1:8765'});
      final asked = [
        'https://repo.test/cs/repo.json',
        'https://127.0.0.1:8766/SkyStreamTest.cs3',
        'https://127.0.0.1/SkyStreamTest.cs3',
        'http://127.0.0.1:8765/SkyStreamTest.cs3',
      ];
      for (final url in asked) {
        final request = ExtensionHttpRequest(
          method: 'GET',
          url: Uri.parse(url),
          headers: const {},
        );
        await plain.send(request, scope: CallScope());
        expect(identical(http.requests.last.$1, request), isTrue, reason: url);
      }
    });

    test('its origins are read at each request: one added after it is made, '
        'as a server that starts after the app, goes over http', () async {
      final http = _Recording();
      final origins = <String>{};
      final plain = PlainOrigins(http, origins);
      final url = Uri.parse('https://127.0.0.1:40123/sky/repo.json');
      await plain.send(
        ExtensionHttpRequest(method: 'GET', url: url, headers: const {}),
        scope: CallScope(),
      );
      origins.add(url.authority);
      await plain.send(
        ExtensionHttpRequest(method: 'GET', url: url, headers: const {}),
        scope: CallScope(),
      );
      expect(
        [for (final (sent, _) in http.requests) sent.url.scheme],
        ['https', 'http'],
      );
    });
  });

  group('answerJson', () {
    setUp(() {
      // flutter_test answers every HttpClient's request with a 400 and opens no
      // connection, once its binding is up.
      final mocked = HttpOverrides.current;
      HttpOverrides.global = null;
      addTearDown(() => HttpOverrides.global = mocked);
    });

    test('answers with the value as JSON, as application/json', () async {
      final server = await TestHttpServer.start();
      addTearDown(server.close);
      server.route(
        '/repo.json',
        (request) => answerJson(request, {
          'name': 'Local',
          'lists': [1, 2],
        }),
      );
      final client = HttpClient();
      addTearDown(() => client.close(force: true));
      final response = await (await client.getUrl(
        server.base.resolve('repo.json'),
      )).close();
      expect(response.statusCode, 200);
      expect(response.headers.contentType?.mimeType, 'application/json');
      expect(jsonDecode(await utf8.decodeStream(response)), {
        'name': 'Local',
        'lists': [1, 2],
      });
    });
  });
}
