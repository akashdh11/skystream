// The outlet, /out: where the engine's requests for a stream leave.
//
// The engine's end is a raw socket here wherever the answer's own lines count
// or a reader leaves, and dart:io's client elsewhere.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/features/player/data/proxy/proxy_server.dart';
import 'package:skystream/features/player/data/proxy/proxy_session.dart';

import 'origin.dart';
import 'raw_origin.dart';
import 'raw_reader.dart';

final _launchToken = 'a' * 32;

/// Headers as `X-Sky-Headers` carries them, the way okio's `base64Url()` writes
/// them: with padding.
String _packed(Object? headers) =>
    base64Url.encode(utf8.encode(jsonEncode(headers)));

/// The site's headers in an answer, `[name, value]` each. Only text with its
/// padding can be read by this.
List<List<String>> _siteHeaders(HttpClientResponse answer) => [
  for (final pair in jsonDecode(
    utf8.decode(base64Url.decode(answer.headers.value('x-sky-headers')!)),
  ) as List<Object?>)
    (pair! as List<Object?>).cast<String>(),
];

Future<String> _text(HttpClientResponse answer) =>
    utf8.decoder.bind(answer).join();

void main() {
  late ProxyServer proxy;

  /// Starts [proxy]. It gives up a source that is silent for [patience].
  Future<void> start({
    Duration patience = const Duration(seconds: 30),
    HttpClient Function()? httpClientFactory,
  }) async {
    proxy = ProxyServer(
      token: _launchToken,
      upstreamIdleTimeout: patience,
      httpClientFactory: httpClientFactory,
    );
    addTearDown(proxy.close);
    await proxy.bind();
  }

  setUp(start);

  /// A source for this test alone.
  Future<Origin> serve(
    FutureOr<void> Function(HttpRequest request, Origin origin) handler,
  ) async {
    final origin = await Origin.start(handler);
    addTearDown(origin.close);
    return origin;
  }

  /// The same, speaking HTTP by hand.
  Future<RawOrigin> serveRaw(
    FutureOr<void> Function(RawRequest request) handler,
  ) async {
    final origin = await RawOrigin.start(handler);
    addTearDown(origin.close);
    return origin;
  }

  /// Asks the outlet for [url] as the engine does.
  Future<HttpClientResponse> open(
    String url, {
    String method = 'GET',
    List<List<String>> headers = const [],
    String? secure,
    String? session,
  }) async {
    final client = HttpClient()..autoUncompress = false;
    addTearDown(() => client.close(force: true));
    final request = await client.openUrl(
      method,
      Uri.parse('http://127.0.0.1:${proxy.port}/out'),
    );
    request.headers
      ..set('X-Sky-Token', proxy.outletToken)
      ..set('X-Sky-Url', url)
      ..set('X-Sky-Headers', _packed(headers));
    if (secure != null) request.headers.set('X-Sky-Secure', secure);
    if (session != null) request.headers.set('X-Sky-Session', session);
    return request.close();
  }

  /// The lines of such a request. Each of [tokens], [urls] and [headers] is a
  /// header line of its own.
  List<String> asking(
    List<String> urls, {
    String method = 'GET',
    List<String>? tokens,
    List<String>? headers,
  }) => [
    '$method /out HTTP/1.1',
    'Host: 127.0.0.1:${proxy.port}',
    for (final token in tokens ?? [proxy.outletToken]) 'X-Sky-Token: $token',
    for (final url in urls) 'X-Sky-Url: $url',
    for (final packed in headers ?? [_packed(<Object>[])])
      'X-Sky-Headers: $packed',
  ];

  /// A connection to the proxy with one request on it.
  Future<RawReader> dial(List<String> lines) async {
    final reader = await RawReader.connect(proxy.port);
    addTearDown(reader.leave);
    reader.send(lines);
    return reader;
  }

  /// The status of the outlet's own answer to a request of [lines]: one that
  /// carries nothing of a site's.
  Future<int> refusal(List<String> lines) async {
    final reader = await dial(lines);
    final head = await reader.head();
    reader.leave();
    expect(
      head.where((line) => line.toLowerCase().startsWith('x-sky-')),
      isEmpty,
    );
    return int.parse(head.first.split(' ')[1]);
  }

  /// Waits until [proxy] holds no reader's connection.
  Future<void> letGo() async {
    while (proxy.readers > 0) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
  }

  const ok = ['HTTP/1.1 200 OK', 'Content-Length: 0'];

  group('who may ask', () {
    test('without its token a request is refused before anything of it is '
        'looked at', () async {
      var clients = 0;
      await start(
        httpClientFactory: () {
          clients++;
          return HttpClient();
        },
      );
      final origin = await serve((request, _) => answer(request, 'x'));
      final right = proxy.outletToken;
      String other(String letter) => letter == '0' ? '1' : '0';
      for (final MapEntry(key: what, value: tokens) in {
        'none': <String>[],
        'an empty one': [''],
        "the launch's": [_launchToken],
        'one letter short': [right.substring(1)],
        'one letter more': ['${right}0'],
        'another first letter': [other(right[0]) + right.substring(1)],
        'another last letter': [right.substring(0, 31) + other(right[31])],
        'the right one twice': [right, right],
        'the right one and another': [right, _launchToken],
      }.entries) {
        for (final (why, lines) in [
          ('good', asking([origin.url('/a')], tokens: tokens)),
          ('POST', asking([origin.url('/a')], tokens: tokens, method: 'POST')),
          ('no address', asking([], tokens: tokens)),
          (
            'headers',
            asking([origin.url('/a')], tokens: tokens, headers: ['?']),
          ),
        ]) {
          expect(await refusal(lines), 403, reason: '$what, $why');
        }
      }
      expect(origin.seen, isEmpty);
      expect(clients, 0);
    });

    test("the launch's token, which every address carries, does not open "
        'it', () async {
      final origin = await serve((request, _) => answer(request, 'x'));
      final got = await fetch(
        'http://127.0.0.1:${proxy.port}/out?t=$_launchToken',
        headers: {'X-Sky-Url': origin.url('/a')},
      );
      expect(got.status, 403);
      expect(origin.seen, isEmpty);
    });

    test('its token opens nothing else', () async {
      final origin = await serve((request, _) => answer(request, 'x'));
      proxy.storePlaylist('live', '#EXTM3U\n');
      final target = Uri.encodeComponent(origin.url('/a'));
      for (final path in ['/proxy?url=$target', '/live.m3u8?a=1']) {
        final address = 'http://127.0.0.1:${proxy.port}$path';
        expect((await fetch('$address&t=$_launchToken')).status, 200);
        final got = await fetch(
          '$address&t=${proxy.outletToken}',
          headers: {'X-Sky-Token': proxy.outletToken},
        );
        expect(got.status, 403, reason: path);
      }
    });

    test('every server has a token of its own', () {
      final other = ProxyServer(token: _launchToken);
      expect(proxy.outletToken, matches(RegExp(r'^[0-9a-f]{32}$')));
      expect(proxy.outletToken, isNot(other.outletToken));
    });
  });

  group('what it takes', () {
    test('GET and HEAD alone', () async {
      final origin = await serve((request, _) => answer(request, 'x'));
      for (final method in ['POST', 'PUT', 'DELETE', 'OPTIONS', 'get']) {
        final lines = asking([origin.url('/a')], method: method);
        expect(await refusal(lines), 405, reason: method);
      }
      expect(origin.seen, isEmpty);
    });

    test('one http(s) address, and headers it can read', () async {
      final origin = await serve((request, _) => answer(request, 'x'));
      final good = origin.url('/a');
      for (final urls in [
        <String>[],
        [''],
        ['/a'],
        ['127.0.0.1:${origin.port}/a'],
        ['file:///etc/hosts'],
        ['ftp://127.0.0.1/a'],
        ['http://'],
        ['http://[bad'],
        ['$good\xfc'],
        [good, good],
      ]) {
        expect(await refusal(asking(urls)), 400, reason: '$urls');
      }
      for (final bytes in [
        [0xff, 0xfe],
        for (final json in [
          'no json',
          'null',
          '{"a":"1"}',
          '["a","1"]',
          '[["a"]]',
          '[["a","1","2"]]',
          '[["a",1]]',
        ])
          utf8.encode(json),
      ]) {
        final lines = asking([good], headers: [base64Url.encode(bytes)]);
        expect(await refusal(lines), 400, reason: '$bytes');
      }
      for (final headers in [
        [''],
        ['no base64!'],
        [_packed(const <Object>[]), _packed(const <Object>[])],
      ]) {
        final lines = asking([good], headers: headers);
        expect(await refusal(lines), 400, reason: '$headers');
      }
      expect(origin.seen, isEmpty);
    });

    test('headers with padding, without it, and none at all', () async {
      final origin = await serveRaw((request) => request.answer(ok));
      final packed = _packed([
        ['a', '1'],
      ]);
      expect(packed, endsWith('='));
      for (final headers in [
        [packed],
        [packed.replaceAll('=', '')],
        <String>[],
      ]) {
        final reader = await dial(asking([origin.url('/a')], headers: headers));
        expect((await reader.head()).first, 'HTTP/1.1 200 OK');
      }
      expect(
        [for (final seen in origin.seen) seen.named('a')],
        [
          ['a: 1'],
          ['a: 1'],
          <String>[],
        ],
      );
    });
  });

  group('the site gets', () {
    test('one request after another over the same connection', () async {
      final origin = await serveRaw((request) => request.answer(ok));
      for (final path in ['/1', '/2', '/3']) {
        expect((await open(origin.url(path))).statusCode, 200);
      }
      expect(origin.seen, hasLength(3));
      expect(origin.connections, 1);
    });

    test('what the extension asked, spelled as it was, and a Host', () async {
      final origin = await serveRaw((request) => request.answer(ok));
      await open(
        origin.url('/a?b=c'),
        headers: const [
          ['User-Agent', 'Sky/1'],
          ['X-Two', '2'],
          ['referer', 'https://site.test/'],
          ['X-Two', '1'],
          ['Accept-Encoding', 'br'],
        ],
      );
      final seen = origin.seen.single;
      expect(
        seen.lines,
        unorderedEquals([
          'GET /a?b=c HTTP/1.1',
          'Host: 127.0.0.1:${origin.port}',
          'User-Agent: Sky/1',
          'X-Two: 2',
          'referer: https://site.test/',
          'X-Two: 1',
          'Accept-Encoding: br',
        ]),
      );
      expect(seen.named('x-two'), ['X-Two: 2', 'X-Two: 1']);

      // With nothing asked nothing is added, an address's user part included.
      await open('http://me:pw@127.0.0.1:${origin.port}/a', method: 'HEAD');
      expect(origin.seen.last.lines, [
        'HEAD /a HTTP/1.1',
        'Host: 127.0.0.1:${origin.port}',
      ]);
    });

    test('the address as the extension wrote it, and the one the site then '
        'writes', () async {
      final origin = await serveRaw(
        (request) => request.target == '/a%2fa'
            ? request.answer([
                'HTTP/1.1 302 Found',
                'Location: b%2fc?x=%7e',
                'Content-Length: 0',
              ])
            : request.answer(ok),
      );
      for (final (asked, last) in [
        ('/x%2fy/%7ez', '/x%2fy/%7ez'),
        ('/x?acl=%2f*~y=%7e', '/x?acl=%2f*~y=%7e'),
        ('/a%2fa', '/b%2fc?x=%7e'),
      ]) {
        final got = await open(origin.url(asked));
        expect(origin.seen.last.target, last);
        expect(got.headers.value('x-sky-final-url'), origin.url(last));
      }
    });

    test('no Authorization and no foreign Host behind a redirect to another '
        'origin', () async {
      final cdn = await serveRaw((request) => request.answer(ok));
      final origin = await serveRaw(
        (request) => request.answer([
          'HTTP/1.1 302 Found',
          'Location: ${cdn.url('/b')}',
          'Content-Length: 0',
        ]),
      );
      await open(
        origin.url('/a'),
        headers: const [
          ['Authorization', 'made up'],
          ['Host', 'site.test'],
          ['Cookie', 'a=1'],
        ],
      );
      expect(
        origin.seen.single.lines.skip(1),
        unorderedEquals([
          'Authorization: made up',
          'Host: site.test',
          'Cookie: a=1',
        ]),
      );
      expect(
        cdn.seen.single.lines.skip(1),
        unorderedEquals(['Host: 127.0.0.1:${cdn.port}', 'Cookie: a=1']),
      );
    });

    test('a cookie for https alone stays off plain http', () async {
      final origin = await serve((request, _) => answer(request, 'x'));
      await open(
        origin.url('/a'),
        headers: const [
          ['Cookie', 'a=1; clear=ok; b=2'],
        ],
        secure: _packed(const [
          ['clear', 'ok'],
        ]),
      );
      await open(
        origin.url('/b'),
        headers: const [
          ['Cookie', 'clear=ok'],
        ],
        secure: _packed(const [
          ['clear', 'ok'],
        ]),
      );
      expect(origin.at('/a').single.headers['cookie'], 'a=1; b=2');
      expect(origin.at('/b').single.headers['cookie'], isNull);
      final unread = await open(origin.url('/c'), secure: '%');
      expect(unread.statusCode, HttpStatus.badRequest);
      expect(origin.at('/c'), isEmpty);
    });

    test("a subtitle's own cookie goes along, whatever the film's of that "
        'name', () async {
      final origin = await serve((request, _) => answer(request, 'x'));
      final film = Uri.parse(origin.url('/film'));
      final subtitle = Uri.parse(origin.url('/en.vtt'));
      final session = proxy.sessions.open(
        ProxySessionSpec(
          source: film,
          headers: const {'Cookie': 'sid=1'},
          subtitleHeaders: {
            subtitle: const {'Cookie': 'sid=9; sub=2'},
          },
        ),
      );
      Future<String?> asked(Uri address) async {
        final lent = session.lend(
          session.headersFor(address, asked: address),
          asked: address,
        );
        await open(
          '$address',
          headers: [
            for (final (name, value) in lent)
              if (name.toLowerCase() == 'cookie') [name, value],
          ],
          session: session.id,
        );
        return origin.seen.last.headers['cookie'];
      }

      expect(await asked(subtitle), 'sid=9; sub=2');
      session.jar.store(film, ['cdn=abc; Path=/']);
      expect(await asked(film), 'sid=1; cdn=abc');
      expect(await asked(subtitle), 'sid=9; sub=2; cdn=abc');
    });

    test("a cookie that a server set stays with it, and the source's own go "
        'along', () async {
      final far = await serve((request, _) => answer(request, 'x'));
      // Another host by its name, as `localhost` is the same machine.
      final there = far.url('/b').replaceFirst('127.0.0.1', 'localhost');
      final origin = await serve((request, _) async {
        request.response
          ..statusCode = HttpStatus.found
          ..headers.set('location', there);
        await request.response.close();
      });
      final session = proxy.sessions.open(
        ProxySessionSpec(
          source: Uri.parse(origin.url('/a')),
          headers: const {'Cookie': 'sid=1; age=18'},
        ),
      );
      final film = Uri.parse(origin.url('/a'));
      session.jar.store(film, ['cdn=abc', 'age=18']);
      final lent = session.lend(
        session.headersFor(film, asked: film),
        asked: film,
      );
      final sent = [
        for (final (name, value) in lent)
          if (name == 'Cookie') [name, value],
      ];
      expect(sent.single.last, 'sid=1; age=18; cdn=abc');
      Future<void> ask() =>
          open(origin.url('/a'), headers: sent, session: session.id);
      await ask();
      expect(origin.seen.last.headers['cookie'], 'sid=1; age=18; cdn=abc');
      expect(far.seen.last.headers['cookie'], 'sid=1; age=18');

      // Another answer changed it while the interceptor was at work: the site
      // gets the new one, and the old one still goes nowhere else.
      session.jar.store(film, ['cdn=new']);
      await ask();
      expect(origin.seen.last.headers['cookie'], 'sid=1; age=18; cdn=new');
      expect(far.seen.last.headers['cookie'], 'sid=1; age=18');
      session.jar.store(film, ['cdn=; Max-Age=0']);
      await ask();
      expect(origin.seen.last.headers['cookie'], 'sid=1; age=18');
      expect(far.seen.last.headers['cookie'], 'sid=1; age=18');
    });

    test(
      'a session that is gone is a 410, and the site is not asked',
      () async {
        final origin = await serve((request, _) => answer(request, 'x'));
        final got = await open(origin.url('/a'), session: 'none-such');
        expect(got.statusCode, HttpStatus.gone);
        expect(got.headers.value('x-sky-final-url'), isNull);
        expect(origin.seen, isEmpty);
      },
    );
  });

  group('what comes back', () {
    test("is the site's status, length and body, and nothing else of its own "
        'on the answer itself', () async {
      for (final (status, known) in [
        ('200 OK', true),
        ('200 OK', false),
        ('206 Partial Content', true),
        ('403 Forbidden', true),
        ('502 Bad Gateway', false),
      ]) {
        final origin = await serveRaw(
          (request) => request.answer([
            'HTTP/1.1 $status',
            'Content-Type: video/mp2t',
            'Content-Encoding: gzip',
            'Content-Range: bytes 0-3/4',
            'Set-Cookie: a=1',
            'Location: /elsewhere',
            'Cache-Control: max-age=60',
            'Connection: keep-alive',
            known ? 'Content-Length: 4' : 'Transfer-Encoding: chunked',
          ], known ? 'film' : '4\r\nfilm\r\n0\r\n\r\n'),
        );
        final url = origin.url('/a');
        final reader = await dial(asking([url]));
        expect(
          await reader.head(),
          unorderedMatches([
            'HTTP/1.1 $status',
            'x-sky-final-url: $url',
            startsWith('x-sky-headers: '),
            known ? 'content-length: 4' : 'transfer-encoding: chunked',
            // The outlet's own: a body has a connection to itself.
            'connection: close',
          ]),
          reason: '$status, length known: $known',
        );
        if (known) {
          expect(await reader.read('film'), 'film');
        } else {
          expect(await reader.read('0\r\n\r\n'), '4\r\nfilm\r\n0\r\n\r\n');
        }
      }
    });

    test('begins before the body does, whichever way the site marks its '
        'end', () async {
      for (final (how, framing, body) in [
        ('a length', 'Content-Length: 4', 'film'),
        ('chunks', 'Transfer-Encoding: chunked', '4\r\nfilm\r\n0\r\n\r\n'),
        ('neither', 'Connection: close', 'film'),
      ]) {
        final sendBody = Completer<void>();
        final origin = await serveRaw((request) async {
          request.answer(['HTTP/1.1 200 OK', framing]);
          await sendBody.future;
          request.send(body);
          if (how == 'neither') request.finish();
        });
        final reader = await dial(asking([origin.url('/a')]));
        expect((await reader.head()).first, 'HTTP/1.1 200 OK', reason: how);
        sendBody.complete();
        expect(
          await reader.rest(),
          how == 'a length' ? 'film' : '4\r\nfilm\r\n0\r\n\r\n',
          reason: how,
        );
      }
    });

    test('is a refusal for an HTTP/1.0 reader, who knows no chunks, when the '
        'site gives no length', () async {
      final origin = await serveRaw((request) {
        if (request.target == '/film') {
          return request.answer([
            'HTTP/1.1 200 OK',
            'Content-Length: 4',
          ], 'film');
        }
        request.answer(['HTTP/1.1 200 OK', 'Transfer-Encoding: chunked']);
        unawaited(request.drip('1\r\nx\r\n'));
      });
      List<String> older(String path) => [
        'GET /out HTTP/1.0',
        ...asking([origin.url(path)]).skip(1),
      ];
      expect(await refusal(older('/live')), 502);
      await origin.seen.single.gone;

      final reader = await dial(older('/film'));
      expect((await reader.head()).first, 'HTTP/1.0 200 OK');
      expect(await reader.rest(), 'film');
    });

    test("is all of the site's headers, repeats in order, letters outside "
        'ASCII as the text they are', () async {
      final origin = await serveRaw(
        (request) => request.send([
          ...utf8.encode(
            'HTTP/1.1 200 OK\r\n'
            'Set-Cookie: b=2\r\n'
            'Content-Length: 0\r\n'
            'Content-Disposition: inline; filename="Füm 映画.mkv"\r\n'
            'Set-Cookie: a=1; Path=/\r\n'
            'X-Old: F',
          ),
          0xfc, // ü in Latin-1, which is no UTF-8.
          ...ascii.encode('m\r\n\r\n'),
        ]),
      );
      final headers = _siteHeaders(await open(origin.url('/a')));
      expect(
        headers,
        unorderedEquals([
          ['set-cookie', 'b=2'],
          ['content-length', '0'],
          ['content-disposition', 'inline; filename="Füm 映画.mkv"'],
          ['set-cookie', 'a=1; Path=/'],
          ['x-old', 'Füm'],
        ]),
      );
      expect(
        [
          for (final [name, value] in headers)
            if (name == 'set-cookie') value,
        ],
        ['b=2', 'a=1; Path=/'],
      );
    });

    test('is packed still when the site packed it', () async {
      final packed = gzip.encode(utf8.encode('#EXTM3U\n'));
      final origin = await serve(
        (request, _) => answer(
          request,
          packed,
          headers: const {'content-encoding': 'gzip'},
        ),
      );
      final got = await open(origin.url('/a'));
      expect(_siteHeaders(got), contains(equals(['content-encoding', 'gzip'])));
      expect(await got.expand((piece) => piece).toList(), packed);
    });

    test('names the last address: the asked one as it was written, or where '
        'the redirects ended', () async {
      final origin = await serveRaw(
        (request) => request.target == '/a'
            ? request.answer([
                'HTTP/1.1 302 Found',
                'Location: /füm?c=d',
                'Content-Length: 0',
              ])
            : request.answer(ok),
      );
      for (final (asked, last) in [
        // Dart would write this one with capitals and without the escape.
        ('/x%2fy?sig=%7e1', '/x%2fy?sig=%7e1'),
        ('/a', '/f%C3%BCm?c=d'),
      ]) {
        final got = await open(origin.url(asked));
        expect(got.headers.value('x-sky-final-url'), origin.url(last));
      }
    });

    test('works for answers that have no body, and leaves the connection for '
        'the next request', () async {
      final origin = await serveRaw(
        (request) => switch (request.target) {
          '/film' => request.answer([
            'HTTP/1.1 200 OK',
            'Content-Length: 1000',
          ]),
          '/live' => request.answer([
            'HTTP/1.1 200 OK',
            'Transfer-Encoding: chunked',
          ]),
          '/none' => request.answer(['HTTP/1.1 204 No Content']),
          '/same' => request.answer([
            'HTTP/1.1 304 Not Modified',
            'Content-Length: 1000',
          ]),
          _ => request.answer(['HTTP/1.1 200 OK', 'Content-Length: 3'], 'end'),
        },
      );
      final reader = await RawReader.connect(proxy.port);
      addTearDown(reader.leave);
      for (final (method, path, status, length) in [
        ('HEAD', '/film', '200 OK', 'content-length: 1000'),
        ('HEAD', '/live', '200 OK', 'transfer-encoding: chunked'),
        ('GET', '/none', '204 No Content', 'content-length: 0'),
        ('GET', '/same', '304 Not Modified', 'content-length: 0'),
        ('GET', '/end', '200 OK', 'content-length: 3'),
      ]) {
        reader.send(asking([origin.url(path)], method: method));
        final head = await reader.head();
        expect(head.first, 'HTTP/1.1 $status', reason: path);
        expect(head, contains(length), reason: path);
      }
      expect(await reader.read('end'), 'end');
    });

    test('comes after twenty redirects at most', () async {
      final origin = await serve((request, _) {
        final left = int.parse(request.uri.path.substring(1));
        if (left == 0) return answer(request, 'end');
        request.response
          ..statusCode = 302
          ..headers.set('location', '/${left - 1}');
      });
      expect(await _text(await open(origin.url('/20'))), 'end');
      expect(await refusal(asking([origin.url('/21')])), 502);
    });

    test('is a 502 of its own when the source cannot be reached, or speaks no '
        'HTTP', () async {
      final gone = await serve((_, _) {});
      final url = gone.url('/a');
      await gone.close();
      expect(await refusal(asking([url])), 502);

      final odd = await serveRaw((request) => request.answer(['hello']));
      expect(await refusal(asking([odd.url('/a')])), 502);
    });
  });

  group('the body', () {
    test('arrives whole, whichever way the site marks its end', () async {
      final film = Uint8List.fromList([
        for (var i = 0; i < 3 * 1024 * 1024; i++) i * 31 >> 3 & 0xff,
      ]);
      final origin = await serveRaw((request) {
        switch (request.target) {
          case '/length':
            request
              ..answer(['HTTP/1.1 200 OK', 'Content-Length: ${film.length}'])
              ..send(film);
          case '/chunks':
            request
              ..answer(['HTTP/1.1 200 OK', 'Transfer-Encoding: chunked'])
              ..send('${film.length.toRadixString(16)}\r\n')
              ..send(film)
              ..send('\r\n0\r\n\r\n');
          case '/close':
            request
              ..answer(['HTTP/1.0 200 OK'])
              ..send(film)
              ..finish();
        }
      });
      for (final path in ['/length', '/chunks', '/close']) {
        final got = BytesBuilder(copy: false);
        await (await open(origin.url(path))).forEach(got.add);
        expect(listEquals(got.takeBytes(), film), isTrue, reason: path);
      }
    });

    test('is passed on as it comes: the first piece is there before the last '
        'is sent', () async {
      for (final known in [true, false]) {
        final sendLast = Completer<void>();
        final origin = await serveRaw((request) async {
          request.answer([
            'HTTP/1.1 200 OK',
            known ? 'Content-Length: 9' : 'Transfer-Encoding: chunked',
          ], known ? 'first' : '5\r\nfirst\r\n');
          await sendLast.future;
          request.send(known ? 'last' : '4\r\nlast\r\n0\r\n\r\n');
        });
        final reader = await dial(asking([origin.url('/a')]));
        await reader.read('first');
        sendLast.complete();
        await reader.read('last');
      }
    });

    test('does not look complete when the source breaks off', () async {
      for (final (how, framing, first) in [
        ('a length', 'Content-Length: 9', 'first'),
        ('chunks', 'Transfer-Encoding: chunked', '5\r\nfirst\r\n'),
        ('neither', 'Connection: close', 'first'),
      ]) {
        final origin = await serveRaw(
          (request) => request.answer(['HTTP/1.1 200 OK', framing], first),
        );
        final body = StreamIterator(await open(origin.url('/a')));
        expect(await body.moveNext(), isTrue);
        // With neither, only a reset is no end.
        origin.seen.single.hangUp(reset: how == 'neither');
        await expectLater(
          body.moveNext(),
          throwsA(isA<HttpException>()),
          reason: how,
        );
      }
    });

    test('of a source that falls silent is cut, and its request ended; before '
        'the answer that is a 502', () async {
      await start(patience: const Duration(seconds: 1));
      final origin = await serveRaw((request) {
        if (request.target == '/body') {
          request.answer(['HTTP/1.1 200 OK', 'Content-Length: 9'], 'first');
        }
      });
      final body = StreamIterator(await open(origin.url('/body')));
      expect(await body.moveNext(), isTrue);
      await expectLater(body.moveNext(), throwsA(isA<HttpException>()));
      await origin.seen.single.gone;

      expect(await refusal(asking([origin.url('/head')])), 502);
      await origin.seen.last.gone;
    });

    test('waits for its reader: one that stops stops the site, and gets the '
        'rest however long it took', () async {
      const patience = Duration(seconds: 2);
      await start(patience: patience);
      final piece = Uint8List(64 * 1024);
      const pieces = 1024;
      var sent = 0;
      Stream<List<int>> film() async* {
        for (; sent < pieces; sent++) {
          yield piece;
        }
      }

      final origin = await serve((request, _) {
        request.response.contentLength = pieces * piece.length;
        return request.response.addStream(film());
      });
      final body = StreamIterator(await open(origin.url('/film')));
      expect(await body.moveNext(), isTrue);
      var got = body.current.length;

      // It reads no more, for longer than a source may be silent.
      for (var before = -1; before != sent;) {
        before = sent;
        await Future<void>.delayed(patience * 1.5);
      }
      // What it has sent is in the sockets' buffers, up to 4 MiB in each of
      // the four on a Mac, and a little more elsewhere.
      expect(sent, lessThan(pieces ~/ 2));

      while (await body.moveNext()) {
        got += body.current.length;
      }
      expect(got, pieces * piece.length);
    });

    test('leaves its connection to the reader, or a system would drop what a '
        'paused one has not read yet', () async {
      final origin = await serveRaw(
        (request) =>
            request.answer(['HTTP/1.1 200 OK', 'Content-Length: 4'], 'film'),
      );
      final reader = await dial(asking([origin.url('/a')]));
      // The proxy has ended its side.
      expect(await reader.rest(), endsWith('film'));
      expect(proxy.readers, 1);
      reader.leave();
      await letGo();
    });
  });

  group('a reader who leaves', () {
    test('with a reset before the answer leaves no connection behind, whether '
        'the site then answers or not', () async {
      for (final answers in [true, false]) {
        final asked = Completer<void>();
        final left = Completer<void>();
        final origin = await serveRaw((request) async {
          if (!asked.isCompleted) asked.complete();
          await left.future;
          if (answers) return request.answer(ok);
          request.hangUp();
        });
        final reader = await dial(asking([origin.url('/a')]));
        await asked.future;
        reader.leave(reset: true);
        // A round trip later, the proxy's end knows.
        expect(await refusal(asking([])), 400);
        left.complete();
        await letGo();
      }
    });

    for (final reset in [false, true]) {
      final how = reset ? 'with a reset' : 'in good order';

      test("$how while the site is silent ends the site's request at "
          'once', () async {
        final origin = await serveRaw(
          (request) =>
              request.answer(['HTTP/1.1 200 OK', 'Content-Length: 9'], 'first'),
        );
        final reader = await dial(asking([origin.url('/a')]));
        await reader.read('first');
        reader.leave(reset: reset);
        await origin.seen.single.gone;
        await letGo();
      });

      test("$how in mid-body ends the site's request", () async {
        final origin = await serveRaw((request) {
          request.answer(['HTTP/1.1 200 OK', 'Transfer-Encoding: chunked']);
          return request.drip('1\r\nx\r\n');
        });
        final reader = await dial(asking([origin.url('/a')]));
        await reader.read('x\r\n');
        reader.leave(reset: reset);
        await origin.seen.single.gone;
      });

      test("$how before the site has answered ends its request once it "
          'does', () async {
        final asked = Completer<void>();
        final left = Completer<void>();
        final origin = await serveRaw((request) async {
          asked.complete();
          await left.future;
          request.answer(['HTTP/1.1 200 OK', 'Transfer-Encoding: chunked']);
          await request.drip('1\r\nx\r\n');
        });
        final reader = await dial(asking([origin.url('/a')]));
        await asked.future;
        reader.leave(reset: reset);
        // A round trip later, the proxy's end knows.
        expect(await refusal(asking([])), 400);
        left.complete();
        await origin.seen.single.gone;
      });
    }
  });

  test('close ends what is under way', () async {
    final origin = await serveRaw((request) {
      if (request.target == '/silent') {
        // This body has no end until its connection has one.
        return request.answer(['HTTP/1.0 200 OK'], 'x\r\n');
      }
      request.answer(['HTTP/1.1 200 OK', 'Transfer-Encoding: chunked']);
      unawaited(request.drip('1\r\nx\r\n'));
    });
    final readers = [
      for (final path in ['/endless', '/silent'])
        await dial(asking([origin.url(path)])),
    ];
    for (final reader in readers) {
      await reader.read('x\r\n');
    }
    await proxy.close();
    for (final reader in readers) {
      await reader.rest();
    }
    for (final asked in origin.seen) {
      await asked.gone;
    }
  });

  test('no log line names an address, a header or the token', () async {
    final lines = <String>[];
    final print = debugPrint;
    addTearDown(() => debugPrint = print);
    debugPrint = (message, {wrapWidth}) => lines.add('$message');

    await start(patience: const Duration(seconds: 1));
    final origin = await serveRaw((request) {
      switch (request.target) {
        case '/secret-silent':
          break;
        case '/secret-none':
          request.hangUp();
        default:
          request.answer(['HTTP/1.1 200 OK', 'Content-Length: 9'], 'first');
          if (request.target == '/secret-cut') request.finish();
      }
    });
    const headers = [
      ['Cookie', 'secret-cookie'],
      ['X-Title', 'secret-ü'],
    ];
    await refusal(asking([origin.url('/secret-a')], tokens: ['secret-token']));
    await refusal(asking(['secret:address']));
    await refusal(
      asking([origin.url('/secret-a')], headers: ['secret-packed']),
    );
    for (final path in ['/secret-silent', '/secret-none']) {
      expect((await open(origin.url(path), headers: headers)).statusCode, 502);
    }
    for (final path in ['/secret-falls-silent', '/secret-cut']) {
      await expectLater(
        _text(await open(origin.url(path), headers: headers)),
        throwsA(isA<HttpException>()),
      );
    }
    final reader = await dial(asking([origin.url('/leaves')]));
    await reader.read('first');
    reader.leave(reset: true);
    await origin.seen.last.gone;
    await letGo();
    final url = origin.url('/secret-gone');
    await origin.close();
    expect((await open(url, headers: headers)).statusCode, 502);

    // What dart:io said of these five names the address in three. A reader who
    // leaves is no failure.
    expect(lines.where((line) => line.startsWith('[OUT]')), hasLength(5));
    for (final line in lines) {
      expect(line, isNot(contains('secret')));
      expect(line, isNot(contains(proxy.outletToken)));
      expect(line, isNot(contains('127.0.0.1')));
    }
  });
}
