// What was wrong with a plugin's addresses. What they always did right is in
// facade_contract_test.dart.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_net/sky_net.dart';
import 'package:skystream/core/services/local_proxy_service.dart';
import 'package:skystream/features/player/data/proxy/proxy_addresses.dart';
import 'package:skystream/features/player/data/proxy/proxy_server.dart';

import 'origin.dart';
import 'raw_origin.dart';
import 'raw_reader.dart';

/// How long something may take that is there in a moment, or never.
const _soon = Duration(seconds: 10);

void _redirect(HttpRequest request, String to) => request.response
  ..statusCode = 302
  ..headers.set('location', to);

void _playlist(
  HttpRequest request,
  String text, {
  Map<String, String> headers = const {},
}) => answer(
  request,
  text,
  type: 'application/vnd.apple.mpegurl',
  headers: headers,
);

/// The answer of a [RawOrigin]: a 200 with [headers], line by line.
void _say(RawRequest request, String body, {List<String> headers = const []}) =>
    request.answer([
      'HTTP/1.1 200 OK',
      ...headers,
      'Content-Length: ${utf8.encode(body).length}',
    ], body);

/// What the addresses in [playlist] are for; null for one that isn't the
/// proxy's.
List<String?> _targetsIn(String playlist) => [
  for (final address in addressesIn(playlist)) address.queryParameters['url'],
];

void main() {
  late LocalProxyService proxy;

  setUp(() async {
    proxy = LocalProxyService();
    await proxy.startServer();
  });

  tearDown(() => proxy.shutdown());

  /// A source for this test alone.
  Future<Origin> serve(
    FutureOr<void> Function(HttpRequest request) handler,
  ) async {
    final origin = await Origin.start((request, _) => handler(request));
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

  group('after a redirect', () {
    test("a playlist's relative addresses belong to the address it came from, "
        'and take its query', () async {
      final origin = await serve(
        (request) => request.uri.path == '/start/index.m3u8'
            ? _redirect(request, '/cdn/v1/index.m3u8?sig=7')
            : _playlist(
                request,
                '#EXTM3U\n'
                '#EXT-X-KEY:METHOD=AES-128,URI="key.bin"\n'
                '#EXTINF:6,\n'
                'seg0.ts\n'
                '#EXTINF:6,\n'
                '../seg1.ts?own=1\n',
              ),
      );
      final got = await fetch(
        proxy.getProxyUrl(origin.url('/start/index.m3u8')),
      );
      expect(_targetsIn(got.body), [
        origin.url('/cdn/v1/key.bin?sig=7'),
        origin.url('/cdn/v1/seg0.ts?sig=7'),
        origin.url('/cdn/seg1.ts?own=1'),
      ]);
    });

    test('the source still sees one User-Agent, and the Referer of the asked '
        'address', () async {
      final origin = await serve(
        (request) => request.uri.path == '/a.ts'
            ? _redirect(
                request,
                'http://127.0.0.1:${request.requestedUri.port}/b.ts',
              )
            : answer(request, 'x'),
      );
      final asked = 'http://localhost:${origin.port}/a.ts';
      await fetch(
        proxy.getProxyUrl(asked, headers: const {'User-Agent': 'Plugin/1'}),
      );
      await fetch(proxy.getProxyUrl(asked));
      expect(
        [
          for (final Seen(:path, :headers) in origin.seen)
            (path, headers['user-agent'], headers['referer']),
        ],
        const [
          ('/a.ts', 'Plugin/1', 'http://localhost/'),
          ('/b.ts', 'Plugin/1', 'http://localhost/'),
          ('/a.ts', kDefaultBrowserUserAgent, 'http://localhost/'),
          ('/b.ts', kDefaultBrowserUserAgent, 'http://localhost/'),
        ],
      );
    });

    test("an Authorization goes to nothing that a playlist names there on "
        "another server, and the playlist's cookies still do", () async {
      late final Origin origin;
      final far = await serve((request) => answer(request, 'x'));
      final cdn = await serve(
        (request) => switch (request.uri.path) {
          '/index.m3u8' => _playlist(
            request,
            '#EXTM3U\n#EXTINF:6,\nv.m3u8\n'
            '#EXTINF:6,\n${origin.url('/home.ts')}\n',
            headers: const {'set-cookie': 'cdn=1'},
          ),
          '/v.m3u8' => _playlist(
            request,
            '#EXTM3U\n#EXTINF:6,\nnear.ts\n'
            '#EXTINF:6,\n${far.url('/far.ts')}\n',
          ),
          _ => answer(request, 'x'),
        },
      );
      origin = await serve(
        (request) => request.uri.path == '/index.m3u8'
            ? _redirect(request, cdn.url('/index.m3u8'))
            : answer(request, 'x'),
      );
      Future<void> play(String address) async {
        final got = await fetch(address);
        if (!got.body.startsWith('#EXTM3U')) return;
        for (final child in addressesIn(got.body)) {
          await play('$child');
        }
      }

      await play(
        proxy.getProxyUrl(
          origin.url('/index.m3u8'),
          headers: const {'Authorization': 'Bearer x', 'X-Token': 'abc'},
        ),
      );
      List<(String, String?)> asked(Origin origin) => [
        for (final seen in origin.seen)
          (seen.path, seen.headers['authorization']),
      ];
      expect(asked(origin), [
        ('/index.m3u8', 'Bearer x'),
        ('/home.ts', 'Bearer x'),
      ]);
      expect(asked(cdn), [
        ('/index.m3u8', null),
        ('/v.m3u8', null),
        ('/near.ts', null),
      ]);
      expect(asked(far), [('/far.ts', null)]);
      expect(cdn.at('/near.ts').single.headers['cookie'], 'cdn=1');
      expect(far.seen.single.headers['x-token'], 'abc');
    });

    test("the player's own Authorization stops there too, whether the address "
        'has one or not', () async {
      final far = await serve((request) => answer(request, 'x'));
      final cdn = await serve(
        (request) =>
            _playlist(request, '#EXTM3U\n#EXTINF:6,\n${far.url('/far.ts')}\n'),
      );
      final origin = await serve(
        (request) => _redirect(request, cdn.url(request.uri.path)),
      );
      const own = {'Authorization': 'Bearer x'};
      for (final inAddress in [const <String, String>{}, own]) {
        // The other way round the second server would be trusted already.
        for (final (asked, gets) in [
          (origin.url('/index.m3u8'), null),
          (cdn.url('/index.m3u8'), 'Bearer x'),
        ]) {
          final got = await fetch(
            proxy.getProxyUrl(asked, headers: inAddress),
            headers: own,
          );
          await fetch('${addressesIn(got.body).single}', headers: own);
          expect(far.seen.removeLast().headers['authorization'], gets);
        }
      }
    });

    test('the same for a DASH manifest, and below a playlist', () async {
      final cdn = await serve(
        (request) => request.uri.path.endsWith('.mpd')
            ? answer(
                request,
                '<MPD><Period><AdaptationSet><SegmentTemplate '
                r'media="$Number$.m4s"/></AdaptationSet></Period></MPD>',
              )
            : request.uri.path.endsWith('.m3u8')
            ? _playlist(request, '#EXTM3U\n#EXTINF:6,\na/index.mpd\n')
            : answer(request, 'x'),
      );
      final origin = await serve(
        (request) => _redirect(request, cdn.url(request.uri.path)),
      );
      Future<String?> segment(String manifest) async {
        final got = await fetch(manifest);
        final base = RegExp('<BaseURL>([^<]+)').firstMatch(got.body)![1]!;
        await fetch('${base}1.m4s');
        expect(cdn.seen.last.path, '/a/1.m4s');
        return cdn.seen.last.headers['authorization'];
      }

      String signedIn(String address) => proxy.getProxyUrl(
        address,
        headers: const {'Authorization': 'Bearer x'},
      );
      expect(await segment(signedIn(origin.url('/a/index.mpd'))), isNull);
      final list = await fetch(signedIn(origin.url('/index.m3u8')));
      expect(await segment('${addressesIn(list.body).single}'), isNull);
      // Asked for by the plugin itself, the same server is trusted.
      expect(await segment(signedIn(cdn.url('/a/index.mpd'))), 'Bearer x');
    });

    test('five are followed, and no more', () async {
      // The address says how many are still to come.
      final origin = await serve((request) {
        final left = int.parse(request.uri.path.substring(1));
        left == 0 ? answer(request, 'end') : _redirect(request, '/${left - 1}');
      });
      final got = await fetch(proxy.getProxyUrl(origin.url('/5')));
      expect((got.status, got.body), (200, 'end'));
      origin.seen.clear();
      expect((await fetch(proxy.getProxyUrl(origin.url('/6')))).status, 502);
      expect(origin.seen, hasLength(6));
    });

    test('to something else than a web address, the player is not sent '
        'there', () async {
      final origin = await serve(
        (request) => _redirect(request, 'file:///etc/hosts'),
      );
      final got = await fetch(proxy.getProxyUrl(origin.url('/a.ts')));
      expect(got.headers.value('location'), isNull);
    });
  });

  test('every address keeps its escapes as the site wrote them', () async {
    final origin = await serveRaw(
      (request) => request.target.startsWith('/a')
          ? request.answer([
              'HTTP/1.1 302 Found',
              'Location: /cd/index.m3u8?acl=%2f*%7e',
              'Content-Length: 0',
            ])
          : _say(
              request,
              '#EXTM3U\n'
              '#EXTINF:6,\nseg0.ts\n'
              '#EXTINF:6,\nseg%2f1.ts\n'
              '#EXTINF:6,\nseg2.ts?t=%7e2\n',
            ),
    );
    final got = await fetch(
      proxy.getProxyUrl(origin.url('/a%2fb/index.m3u8?t=%7ea')),
    );
    for (final segment in addressesIn(got.body)) {
      await fetch('$segment');
    }
    expect(
      [for (final seen in origin.seen) seen.target],
      [
        '/a%2fb/index.m3u8?t=%7ea',
        '/cd/index.m3u8?acl=%2f*%7e',
        '/cd/seg0.ts?acl=%2f*%7e',
        '/cd/seg%2f1.ts?acl=%2f*%7e',
        '/cd/seg2.ts?t=%7e2',
      ],
    );
  });

  test(
    "a child takes the asked address's query when a redirect left it out, on "
    'the same host',
    () async {
      final origin = await serve((request) {
        final port = request.requestedUri.port;
        switch (request.uri.path) {
          case '/hls/start.m3u8':
            _redirect(request, '/hls/real.m3u8');
          case '/hls/away.m3u8':
            _redirect(request, 'http://localhost:$port/hls/real.m3u8');
          case '/hls/other.m3u8':
            _redirect(request, '/hls/real.m3u8?in=other');
          default:
            _playlist(request, '#EXTM3U\n#EXTINF:6,\nseg0.ts\n');
        }
      });
      Future<String?> child(String path) async => _targetsIn(
        (await fetch(proxy.getProxyUrl('${origin.url(path)}?in=T'))).body,
      ).single;
      expect(
        await child('/hls/start.m3u8'),
        '${origin.url('/hls/seg0.ts')}?in=T',
      );
      expect(
        await child('/hls/other.m3u8'),
        '${origin.url('/hls/seg0.ts')}?in=other',
      );
      expect(await child('/hls/away.m3u8'), endsWith('/hls/seg0.ts'));
    },
  );

  test('a variable is filled in when the playlist defines it; an address with '
      'one that only the player knows stays as it is written', () async {
    final origin = await serve(
      (request) => _playlist(
        request,
        '#EXTM3U\n'
        '#EXT-X-DEFINE:NAME="dir",VALUE="v1"\n'
        '#EXT-X-DEFINE:IMPORT="token"\n'
        '#EXTINF:6,\n'
        '{\$dir}/seg0.ts\n'
        '#EXTINF:6,\n'
        '{\$dir}/seg1.ts?t={\$token}\n',
      ),
    );
    final got = await fetch(proxy.getProxyUrl(origin.url('/index.m3u8')));
    expect(_targetsIn(got.body), [origin.url('/v1/seg0.ts'), null]);
    expect(got.body, endsWith('\n{\$dir}/seg1.ts?t={\$token}\n'));
  });

  test('a playlist that would grow without end is a 502, and does not go on as '
      'it came', () async {
    final origin = await serve(
      (request) => _playlist(request, '#EXTM3U\n${'a\n' * 4000}'),
    );
    // Each of its addresses carries the headers.
    final got = await fetch(
      proxy.getProxyUrl(
        origin.url('/index.m3u8'),
        headers: {'X-Long': 'x' * 8000},
      ),
    );
    expect((got.status, got.bytes.length), (502, 0));
  });

  group('a letter outside ASCII', () {
    test("in a header of the source's costs that header alone", () async {
      final origin = await serveRaw(
        (request) => _say(
          request,
          'film',
          headers: [
            'Content-Disposition: inline; filename="Füm.mp4"',
            'Content-Type: video/mp4',
          ],
        ),
      );
      final got = await fetch(proxy.getProxyUrl(origin.url('/film.mp4')));
      expect((got.status, got.body), (200, 'film'));
      expect(got.headers.value('content-type'), 'video/mp4');
      expect(got.headers.value('content-disposition'), isNull);
    });

    test("in a header of the plugin's costs that header alone", () async {
      final origin = await serve((request) => answer(request, 'x'));
      await fetch(
        proxy.getProxyUrl(
          origin.url('/a.ts'),
          headers: const {'X-Title': 'Füm', 'X-Token': 'abc'},
        ),
      );
      final headers = origin.seen.single.headers;
      expect(headers['x-token'], 'abc');
      expect(headers.keys, isNot(contains('x-title')));
    });

    test('in a redirect is read as UTF-8', () async {
      final origin = await serveRaw(
        (request) => request.target == '/a.ts'
            ? request.answer([
                'HTTP/1.1 302 Found',
                'Location: /fü/b.ts',
                'Content-Length: 0',
              ])
            : _say(request, 'x'),
      );
      await fetch(proxy.getProxyUrl(origin.url('/a.ts')));
      expect(
        [for (final seen in origin.seen) seen.target],
        ['/a.ts', '/f%C3%BC/b.ts'],
      );
    });
  });

  test("a plugin's header that would break the request is left out, that one "
      'alone', () async {
    final origin = await serveRaw((request) => _say(request, 'x'));
    final got = await fetch(
      proxy.getProxyUrl(
        origin.url('/a.ts'),
        headers: const {
          'X-First': '1',
          'Content-Length': '5',
          'Transfer-Encoding': 'gzip',
          'Connection': 'close',
          'Expect': '100-continue',
          'Accept-Encoding': 'br',
          '': 'no name',
          'X Space': '1',
          'X-Break': 'a\r\nX-Evil: 1',
          'X-Last': '1',
        },
      ),
    );
    expect(got.status, 200);
    expect(
      origin.seen.single.lines,
      unorderedEquals([
        'GET /a.ts HTTP/1.1',
        'host: 127.0.0.1:${origin.port}',
        'user-agent: $kDefaultBrowserUserAgent',
        'referer: http://127.0.0.1/',
        'accept-encoding: identity',
        'x-first: 1',
        'x-last: 1',
      ]),
    );
  });

  test('what a source says of its own connection stays behind', () async {
    final origin = await serveRaw(
      (request) => _say(
        request,
        'x',
        headers: [
          'Connection: keep-alive',
          'Keep-Alive: timeout=5',
          'Upgrade: h2c',
        ],
      ),
    );
    final got = await fetch(proxy.getProxyUrl(origin.url('/a.ts')));
    expect(got.body, 'x');
    expect(got.headers['connection'], ['close']);
    expect(got.headers['keep-alive'], isNull);
    expect(got.headers['upgrade'], isNull);
  });

  test('a type with a quote that nobody closed does not cost the '
      'film', () async {
    const type = 'video/mp4; codecs="avc1';
    final origin = await serveRaw(
      (request) => _say(request, 'x', headers: ['Content-Type: $type']),
    );
    final got = await fetch(proxy.getProxyUrl(origin.url('/a.ts')));
    expect((got.status, got.body), (200, 'x'));
    expect(got.headers.value('content-type'), type);
  });

  test('an answer that can have no body has no chunks either', () async {
    for (final status in [204, 304]) {
      final origin = await serveRaw(
        (request) => request.answer(['HTTP/1.1 $status Nothing']),
      );
      final got = await fetch(proxy.getProxyUrl(origin.url('/a.ts')));
      expect(got.status, status);
      expect(got.headers['transfer-encoding'], isNull, reason: '$status');
    }
  });

  test('a HEAD gets the status and the headers, and the film stays where it '
      'is', () async {
    final origin = await serveRaw((request) {
      request.answer([
        'HTTP/1.1 200 OK',
        'Content-Type: video/mp4',
        'Content-Length: 1000000000',
      ]);
      unawaited(request.drip(List.filled(1024, 0)));
    });
    final got = await fetch(
      proxy.getProxyUrl(origin.url('/film.mp4')),
      method: 'HEAD',
    );
    expect((got.status, got.body), (200, ''));
    expect(got.headers.value('content-type'), 'video/mp4');
    expect(got.headers.value('content-length'), '1000000000');
    // Some sites refuse a HEAD.
    expect(origin.seen.single.lines.first, startsWith('GET '));
    await origin.seen.single.gone.timeout(_soon);
  });

  test("a playlist's HEAD gives its type as a GET does, and never the length "
      'at the source', () async {
    const text = '#EXTM3U\n#EXTINF:6,\nseg0.ts\n';
    final origin = await serve(
      (request) => answer(request, text, type: 'text/plain'),
    );
    for (final method in ['GET', 'HEAD']) {
      final got = await fetch(
        proxy.getProxyUrl(origin.url('/index.m3u8')),
        method: method,
      );
      expect(
        got.headers.contentType?.mimeType,
        'application/vnd.apple.mpegurl',
        reason: method,
      );
      expect(got.headers.contentLength, isNot(text.length), reason: method);
    }
  });

  group('a source', () {
    /// The address of [target] at a proxy that waits a second for its source.
    Future<String> hurried(String target) async {
      final server = ProxyServer(
        token: 'launch',
        upstreamIdleTimeout: const Duration(seconds: 1),
      );
      addTearDown(server.close);
      final port = await server.bind();
      return facadeAddress(port: port, token: 'launch', target: target);
    }

    test('that never answers is given up', () async {
      final origin = await serveRaw((_) {});
      final address = await hurried(origin.url('/a.ts'));
      expect((await fetch(address).timeout(_soon)).status, 502);
      await origin.seen.single.gone.timeout(_soon);
    });

    test('that falls silent in mid-film is cut', () async {
      final origin = await serveRaw(
        (request) =>
            request.answer(['HTTP/1.1 200 OK', 'Content-Length: 10'], 'half'),
      );
      final address = await hurried(origin.url('/a.ts'));
      await expectLater(
        fetch(address).timeout(_soon),
        throwsA(isA<HttpException>()),
      );
      await origin.seen.single.gone.timeout(_soon);
    });

    test('that falls silent in mid-playlist is a 502', () async {
      final origin = await serveRaw(
        (request) => request.answer([
          'HTTP/1.1 200 OK',
          'Content-Length: 100',
        ], '#EXTM3U\n'),
      );
      final address = await hurried(origin.url('/index.m3u8'));
      expect((await fetch(address).timeout(_soon)).status, 502);
      await origin.seen.single.gone.timeout(_soon);
    });

    test('that breaks off in mid-playlist is a 502', () async {
      // It has given neither a length nor chunks: half of it would look whole.
      final origin = await serveRaw((request) async {
        request.answer(['HTTP/1.1 200 OK'], '#EXTM3U\n#EXTINF:6,\nseg0.ts\n');
        await Future<void>.delayed(const Duration(milliseconds: 100));
        request.hangUp(reset: true);
      });
      final got = await fetch(proxy.getProxyUrl(origin.url('/index.m3u8')));
      expect((got.status, got.body), (502, ''));
    });

    // Long enough to be passed on before the end is there.
    final piece = 'x' * 0x10000;
    for (final (how, head, body) in [
      ('a length', 'Content-Length: 100000', piece),
      ('chunks', 'Transfer-Encoding: chunked', '10000\r\n$piece\r\n'),
      ('neither', 'Content-Type: video/mp4', piece),
    ]) {
      test('that breaks off in mid-film does not look complete, with '
          '$how', () async {
        final origin = await serveRaw(
          (request) => request.answer(['HTTP/1.1 200 OK', head], body),
        );
        final client = HttpClient();
        addTearDown(() => client.close(force: true));
        final request = await client.getUrl(
          Uri.parse(proxy.getProxyUrl(origin.url('/a.ts'))),
        );
        final film = await request.close();
        origin.seen.single.hangUp(reset: true);
        await expectLater(
          film.drain<void>().timeout(_soon),
          throwsA(isA<HttpException>()),
        );
      });
    }
  });

  group('cookies', () {
    /// A stream whose playlist sets a cookie.
    Future<Origin> stream() => serve(
      (request) => request.uri.path.endsWith('.m3u8')
          ? _playlist(
              request,
              '#EXTM3U\n#EXTINF:6,\nseg0.ts\n',
              headers: const {'set-cookie': 'tok=abc; Path=/'},
            )
          : answer(request, 'x'),
    );

    String? cookieAt(Origin origin, String path) =>
        origin.at(path).single.headers['cookie'];

    test("the clearance's reach a playlist and its segments", () async {
      final origin = await stream();
      final got = await fetch(
        proxy.getProxyUrl(
          origin.url('/index.m3u8'),
          headers: const {'Cookie': 'session=1; cf_clearance=2'},
          clearanceCookies: const ['cf_clearance'],
        ),
      );
      final segment = addressesIn(got.body).single;
      expect(segment.queryParameters['c'], 'cf_clearance');
      await fetch('$segment');
      expect(cookieAt(origin, '/index.m3u8'), 'cf_clearance=2');
      expect(cookieAt(origin, '/seg0.ts'), 'cf_clearance=2; tok=abc');
    });

    test("the clearance's go to no other site, by a redirect or by a "
        "playlist's address, and what that site sets goes on there", () async {
      final origin = await serve((request) {
        final port = request.requestedUri.port;
        switch (request.uri.path) {
          case '/index.m3u8':
            _redirect(request, 'http://localhost:$port/there.m3u8');
          case '/there.m3u8':
            _playlist(
              request,
              '#EXTM3U\n#EXTINF:6,\nseg0.ts\n#EXTINF:6,\n'
              'http://127.0.0.1:$port/back.ts\n',
              headers: const {'set-cookie': 'tok=abc'},
            );
          default:
            answer(request, 'x');
        }
      });
      final got = await fetch(
        proxy.getProxyUrl(
          origin.url('/index.m3u8'),
          headers: const {'Cookie': 'cf_clearance=2'},
          clearanceCookies: const ['cf_clearance'],
        ),
      );
      final [there, back] = addressesIn(got.body);
      expect(there.queryParameters['c'], isNull);
      expect(back.queryParameters['c'], 'cf_clearance');
      await fetch('$there');
      await fetch('$back');
      expect(
        {for (final seen in origin.seen) seen.path: seen.headers['cookie']},
        {
          '/index.m3u8': 'cf_clearance=2',
          '/there.m3u8': null,
          '/seg0.ts': 'tok=abc',
          '/back.ts': 'cf_clearance=2',
        },
      );
    });

    test('what one site is says who starts the server', () async {
      final origin = await serve((request) {
        final port = request.requestedUri.port;
        switch (request.uri.path) {
          case '/index.m3u8':
            _redirect(request, 'http://localhost:$port/there.m3u8');
          case '/there.m3u8':
            _playlist(request, '#EXTM3U\n#EXTINF:6,\nseg0.ts\n');
          default:
            answer(request, 'x');
        }
      });
      final server = ProxyServer(token: 'launch', siteOf: (_) => 'one.test');
      addTearDown(server.close);
      final got = await fetch(
        facadeAddress(
          port: await server.bind(),
          token: 'launch',
          target: origin.url('/index.m3u8'),
          headers: const {'Cookie': 'cf_clearance=2'},
          clearanceCookies: const ['cf_clearance'],
        ),
      );
      await fetch('${addressesIn(got.body).single}');
      for (final path in ['/index.m3u8', '/there.m3u8', '/seg0.ts']) {
        expect(cookieAt(origin, path), 'cf_clearance=2', reason: path);
      }
      server.jarFor('a stream').store(Uri.parse('https://a.one.test/'), [
        'tok=1; Domain=one.test',
      ]);
      expect(
        server.jarFor('a stream').header(Uri.parse('https://b.one.test/')),
        'tok=1',
      );
    });

    test('one that a playlist sets comes back with its segments', () async {
      final origin = await stream();
      final got = await fetch(proxy.getProxyUrl(origin.url('/index.m3u8')));
      await fetch('${addressesIn(got.body).single}');
      expect(cookieAt(origin, '/seg0.ts'), 'tok=abc');
    });

    test("one that a redirect sets goes to that host's next address, and to no "
        "other host's", () async {
      final origin = await serve((request) {
        final port = request.requestedUri.port;
        switch (request.uri.path) {
          case '/a.ts':
            _redirect(request, 'http://localhost:$port/b.ts');
          case '/b.ts':
            _redirect(request, '/c.ts');
            request.response.headers.set('set-cookie', 'tok=abc');
          case '/c.ts':
            _redirect(request, 'http://127.0.0.1:$port/d.ts');
          default:
            answer(request, 'x');
        }
      });
      await fetch(proxy.getProxyUrl(origin.url('/a.ts')));
      expect(
        {for (final seen in origin.seen) seen.path: seen.headers['cookie']},
        {'/a.ts': null, '/b.ts': null, '/c.ts': 'tok=abc', '/d.ts': null},
      );
    });

    test('one with a letter outside ASCII does not cost the others', () async {
      final origin = await serveRaw(
        (request) => _say(
          request,
          'x',
          headers: ['Set-Cookie: title=Füm', 'Set-Cookie: tok=abc'],
        ),
      );
      await fetch(proxy.getProxyUrl(origin.url('/a.ts')));
      await fetch(proxy.getProxyUrl(origin.url('/b.ts')));
      expect(origin.seen.last.named('cookie'), ['cookie: tok=abc']);
    });

    test('one stays with its own stream', () async {
      final origin = await stream();
      await fetch(proxy.getProxyUrl(origin.url('/index.m3u8')));
      final others = [
        proxy.getProxyUrl(origin.url('/a.ts'), headers: const {'X-A': '1'}),
        proxy.getProxyUrl(origin.url('/b.ts'), options: ProxyOptions()),
      ];
      for (final other in others) {
        await fetch(other);
      }
      for (final path in ['/a.ts', '/b.ts']) {
        expect(cookieAt(origin, path), isNull, reason: path);
      }
    });

    test('they are forgotten when the server closes, and until then those of '
        'the 32 streams used last are kept', () async {
      final server = ProxyServer(token: 'launch');
      final site = Uri.parse('https://cdn.test/');
      String cookie(int stream) => server.jarFor('$stream').header(site);
      for (var i = 0; i < 32; i++) {
        server.jarFor('$i').store(site, ['tok=$i']);
      }
      expect(cookie(0), 'tok=0');
      server.jarFor('32').store(site, ['tok=32']);
      for (final kept in [0, for (var i = 2; i <= 32; i++) i]) {
        expect(cookie(kept), 'tok=$kept');
      }
      expect(cookie(1), '');
      await server.close();
      expect(cookie(32), '');
    });
  });

  test("a player that is gone before the answer ends the source's "
      'request', () async {
    final asked = Completer<RawRequest>();
    final origin = await serveRaw(asked.complete);
    final address = Uri.parse(proxy.getProxyUrl(origin.url('/film.mp4')));
    final player = await RawReader.connect(address.port);
    player.send([
      'GET ${address.path}?${address.query} HTTP/1.1',
      'Host: ${address.authority}',
    ]);
    final request = await asked.future;
    player.leave(reset: true);
    await Future<void>.delayed(const Duration(milliseconds: 100));
    request.answer(['HTTP/1.1 200 OK', 'Content-Length: 1000000000']);
    unawaited(request.drip(List.filled(1024, 0)));
    await request.gone.timeout(_soon);
  });

  test('an answer begins with the first of the film, and a player that leaves '
      "then ends the source's request", () async {
    final origin = await serveRaw(
      (request) =>
          request.answer(['HTTP/1.1 200 OK', 'Content-Length: 10'], 'f'),
    );
    final address = Uri.parse(proxy.getProxyUrl(origin.url('/film.mp4')));
    final player = await RawReader.connect(address.port);
    player.send([
      'GET ${address.path}?${address.query} HTTP/1.1',
      'Host: ${address.authority}',
    ]);
    final head = await player.head().timeout(_soon);
    expect(head, contains('content-length: 10'));
    player.leave();
    await origin.seen.single.gone.timeout(_soon);
  });

  test('no log line names an address, a header or a cookie', () async {
    final lines = <String>[];
    final print = debugPrint;
    addTearDown(() => debugPrint = print);
    debugPrint = (message, {wrapWidth}) => lines.add('$message');
    // On this isolate: what the server prints on its own can't be heard here.
    final proxy = LocalProxyService(httpClientFactory: HttpClient.new);
    addTearDown(proxy.shutdown);
    await proxy.startServer();
    final origin = await serve((request) {
      switch (request.uri.path) {
        case '/private-start.m3u8':
          _redirect(request, '/private-index.m3u8');
        case '/private-index.m3u8':
          _playlist(
            request,
            '#EXTM3U\n#EXTINF:6,\nprivate-segment.ts\n',
            headers: {'set-cookie': 'private=1'},
          );
        default:
          _redirect(request, '/private-loop.ts');
      }
    });
    Future<int> status(String url, {String value = 'private'}) async =>
        (await fetch(proxy.getProxyUrl(url, headers: {'X-A': value}))).status;
    expect(
      [
        for (final url in [
          origin.url('/private-start.m3u8'),
          origin.url('/private-loop.ts'),
          'http://127.0.0.1:1/private.ts',
          'file:///private.ts',
        ])
          await status(url),
      ],
      [200, 502, 502, 400],
    );
    // No header can hold this one, and dart:io's exception quotes it.
    await status(origin.url('/private-index.m3u8'), value: 'private\n');
    expect(lines, isNotEmpty);
    expect(lines.join('\n').toLowerCase(), isNot(contains('private')));
  });
}
