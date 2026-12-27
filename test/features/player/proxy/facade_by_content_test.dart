// A plugin's address answers by what its source sends, not by what the address
// or the type says it is.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/core/services/local_proxy_service.dart';

import 'origin.dart';
import 'raw_origin.dart';

const _soon = Duration(seconds: 10);

const _hls = '#EXTM3U\n#EXTINF:6,\nseg0.ts\n';

/// Where the first `BaseURL` of [manifest] leads.
String _baseOf(String manifest) =>
    RegExp('<BaseURL>([^<]+)</BaseURL>').firstMatch(manifest)![1]!;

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

  group('a playlist', () {
    test('is told by how it starts, whatever its address and its type '
        'say', () async {
      for (final (path, type) in [
        ('/stream/abc123', 'text/plain'),
        ('/film.mp4', 'video/mp4'),
        ('/picture.jpg', 'image/jpeg'),
      ]) {
        final origin = await serve(
          (request) => answer(request, _hls, type: type),
        );
        final address = proxy.getProxyUrl(origin.url(path));
        final got = await fetch(address);
        expect(
          got.headers.value('content-type'),
          'application/vnd.apple.mpegurl; charset=utf-8',
          reason: path,
        );
        expect(
          addressesIn(got.body).single.queryParameters['url'],
          Uri.parse(origin.url(path)).resolve('seg0.ts').toString(),
        );
        // A HEAD tells of what a GET brings.
        final head = await fetch(address, method: 'HEAD');
        expect(
          head.headers.value('content-type'),
          got.headers.value('content-type'),
        );
        expect(head.headers.contentLength, got.bytes.length);
      }
    });

    // It could read the token in its address, and tell its site.
    const piece = 'HTTP/1.1 206 Partial Content';
    for (final (what, head) in [
      ('a piece from the start', [piece, 'Content-Range: bytes 0-99/5000']),
      ('a piece from the middle', [piece, 'Content-Range: bytes 7-99/5000']),
      ('a piece of nothing', [piece]),
      ('a redirect to nowhere', ['HTTP/1.1 302 Found']),
      ('one to another app', ['HTTP/1.1 302 Found', 'Location: intent:x']),
    ]) {
      test('that is called $what goes on rewritten', () async {
        final origin = await serveRaw(
          (request) =>
              request.answer([...head, 'Content-Length: ${_hls.length}'], _hls),
        );
        final got = await fetch(proxy.getProxyUrl(origin.url('/a')));
        expect(got.status, 200);
        expect(got.headers.value('content-range'), isNull);
        expect(
          addressesIn(got.body).single.queryParameters['url'],
          origin.url('/seg0.ts'),
        );
      });
    }

    test('that hides behind blanks goes on rewritten', () async {
      for (final before in ['\v\f\x1c\u2003', '\u3000' * 500, ' ' * 5000]) {
        final origin = await serve(
          (request) => answer(request, '$before$_hls'),
        );
        final got = await fetch(proxy.getProxyUrl(origin.url('/a')));
        expect(got.status, 200);
        expect(got.body, contains('/proxy?url='));
        expect(got.body, isNot(contains('\nseg0.ts')));
      }
    });

    // The source stops where the look ends, and nobody knows what follows.
    for (final (what, begun) in [
      ('blanks', ' ' * 5000),
      ('blanks and half a tag', '${' ' * 4090}#EXTM3'),
    ]) {
      test('that may come after $what is a 502', () async {
        final origin = await serveRaw(
          (request) => request.answer([
            'HTTP/1.1 200 OK',
            'Content-Length: 9000',
          ], begun),
        );
        final address = proxy.getProxyUrl(origin.url('/a'));
        final got = await fetch(address).timeout(_soon);
        expect((got.status, got.body), (502, ''));
        await origin.seen.single.gone.timeout(_soon);
      });
    }

    test('that starts with comments is one when its address says so, however '
        'many there are', () async {
      for (final comments in ['# by a script\n' * 20, '\v${'# é\n' * 2000}']) {
        final body = utf8.encode('$comments$_hls');
        final origin = await serveRaw((request) async {
          request
            ..answer(['HTTP/1.1 200 OK', 'Content-Length: ${body.length}'])
            ..send(body.sublist(0, body.length - _hls.length));
          await Future<void>.delayed(const Duration(milliseconds: 50));
          request.send(_hls);
        });
        final got = await fetch(proxy.getProxyUrl(origin.url('/index.m3u8')));
        expect(got.body, contains('/proxy?url='));
        expect(got.body, isNot(contains('\nseg0.ts')));
      }
    });

    test(
      'is not what an encrypted film is that starts like a comment',
      () async {
        final film = [
          0x23,
          for (var i = 1; i < 20000; i++) (i * i * 31 + i * 7) >> 3 & 0xFF,
        ];
        final origin = await serve((request) => answer(request, film));
        final got = await fetch(proxy.getProxyUrl(origin.url('/index.php')));
        expect(got.bytes, film);
      },
    );

    test('that is too long to rewrite is a 502', () async {
      final long = '$_hls${'#\n' * (8 << 20)}';
      final origin = await serve((request) => answer(request, long));
      final got = await fetch(proxy.getProxyUrl(origin.url('/a')));
      expect((got.status, got.body), (502, ''));
    });

    test('that is packed as the proxy cannot unpack reaches no player that '
        'could', () async {
      final origin = await serve(
        (request) =>
            answer(request, 'packed', headers: {'content-encoding': 'br'}),
      );
      final got = await fetch(proxy.getProxyUrl(origin.url('/a.m3u8')));
      expect(got.body, 'packed');
      expect(got.headers.value('content-encoding'), isNull);
    });
  });

  test('no playlist takes a steering server along, nor one that the proxy '
      "holds a question about the player's address", () async {
    const steering = '#EXT-X-CONTENT-STEERING:SERVER-URI="https://x.test/s"\n';
    final origin = await serve(
      (request) => answer(request, '#EXTM3U\n${steering}v.m3u8\n'),
    );
    final fetched = await fetch(proxy.getProxyUrl(origin.url('/index.m3u8')));
    expect(
      fetched.body,
      startsWith('#EXTM3U\n# ${steering.substring(1)}http://127.0.0.1:'),
    );

    const asks = '#EXT-X-DEFINE:QUERYPARAM="t"\n';
    const mine = '#EXT-X-DEFINE:NAME="a",VALUE="1"\nhttps://x.test/{\$a}.ts\n';
    final held = await fetch(
      proxy.serveM3u8('#EXTM3U\n$steering$asks$mine/{\$t}.ts\n'),
    );
    expect(
      held.body,
      '#EXTM3U\n# ${steering.substring(1)}# ${asks.substring(1)}$mine'
      '/{\$t}.ts\n',
    );
  });

  // Apple's HTTP takes it apart by itself, and AVPlayer plays what is inside.
  test(
    'an answer that says it holds others goes on without its type',
    () async {
      const inside =
          '--x\r\nContent-Type: application/vnd.apple.mpegurl\r\n\r\n$_hls';
      final origin = await serve(
        (request) => answer(
          request,
          inside,
          type: 'multipart/x-mixed-replace; boundary="x"',
        ),
      );
      final got = await fetch(proxy.getProxyUrl(origin.url('/v.m3u8')));
      expect((got.status, got.body), (200, inside));
      expect(got.headers.value('content-type'), isNot(contains('multipart')));
    },
  );

  group('a film', () {
    test('at index.php goes on as it comes, with its own type', () async {
      final half = 'G' * 5000;
      final origin = await serveRaw(
        (request) => request.answer([
          'HTTP/1.1 200 OK',
          'Content-Type: video/mp4',
          'Content-Length: 10000',
        ], half),
      );
      final client = HttpClient();
      addTearDown(() => client.close(force: true));
      final request = await client.getUrl(
        Uri.parse(proxy.getProxyUrl('${origin.url('/index.php')}?f=film')),
      );
      final film = await request.close().timeout(_soon);
      expect(film.headers.value('content-type'), 'video/mp4');
      expect(film.contentLength, 10000);
      final pieces = StreamIterator(film);
      expect(await pieces.moveNext().timeout(_soon), isTrue);
      var length = pieces.current.length;
      origin.seen.single.send(half);
      while (await pieces.moveNext().timeout(_soon)) {
        length += pieces.current.length;
      }
      expect(length, 10000);
    });

    test('keeps the range of a piece from its middle, in chunks too', () async {
      final origin = await serve(
        (request) => request.response
          ..statusCode = 206
          ..headers.set('content-range', 'bytes 4-9/10')
          ..write('456789'),
      );
      final got = await fetch(
        proxy.getProxyUrl(origin.url('/film.mp4')),
        headers: const {'Range': 'bytes=4-'},
      );
      expect((got.status, got.body), (206, '456789'));
      expect(got.headers.value('content-range'), 'bytes 4-9/10');
    });

    // AVPlayer asks for all of a film with its last byte, and wants a piece.
    test('keeps the range of one from its start to an end that the player '
        'named', () async {
      final origin = await serve(
        (request) => request.response
          ..statusCode = 206
          ..headers.set('content-range', 'bytes 0-3/4')
          ..write('film'),
      );
      final address = proxy.getProxyUrl(origin.url('/film.mp4'));
      for (final (asked, status, range) in [
        ('bytes=0-3', 206, 'bytes 0-3/4'),
        ('bytes=0-', 200, null),
      ]) {
        final got = await fetch(address, headers: {'Range': asked});
        expect((got.status, got.body), (status, 'film'));
        expect(got.headers.value('content-range'), range);
      }
    });

    test('that only says that it is packed goes on as it came', () async {
      final origin = await serve(
        (request) =>
            answer(request, 'film', headers: {'content-encoding': 'gzip'}),
      );
      final got = await fetch(proxy.getProxyUrl(origin.url('/film.mp4')));
      expect((got.status, got.body), (200, 'film'));
      expect(got.headers.value('content-encoding'), isNull);
    });
  });

  group('a DASH manifest', () {
    /// [far] is another site's folder.
    String manifest(String far) =>
        '<MPD type="static"><Period>'
        '<AdaptationSet>'
        r'<SegmentTemplate initialization="init-$RepresentationID$.mp4" '
        r'media="seg-$RepresentationID$-$Number$.m4s"/>'
        '<Representation id="720" bandwidth="1"/></AdaptationSet>'
        '<AdaptationSet><BaseURL>$far</BaseURL>'
        '<Representation id="de" bandwidth="1"/></AdaptationSet>'
        '</Period></MPD>';

    late Origin origin;
    setUp(() async {
      origin = await serve(
        (request) => request.uri.path.endsWith('.mpd')
            ? answer(
                request,
                manifest('http://localhost:${origin.port}/far/'),
                type: 'application/dash+xml',
                headers: const {'set-cookie': 'set=4; Path=/'},
              )
            : answer(request, 'segment'),
      );
    });

    String address({String token = 'plugin', String path = '/v/m.mpd'}) =>
        proxy.getProxyUrl(
          origin.url(path),
          headers: {'X-Token': token, 'Cookie': 'session=1; cf=2; other=3'},
          options: ProxyOptions(keepCookies: const ['session']),
          clearanceCookies: const ['cf'],
        );

    test("leads back to the proxy, and its segments get the plugin's headers "
        'by the same rules', () async {
      final got = await fetch(address());
      expect(
        got.headers.value('content-type'),
        'application/dash+xml; charset=utf-8',
      );
      final [own, far] = [
        for (final base in RegExp(
          '<BaseURL>([^<]+)</BaseURL>',
        ).allMatches(got.body))
          base[1]!,
      ];
      expect(own, startsWith('http://127.0.0.1:${proxy.port}/s/'));
      expect(far, startsWith('http://127.0.0.1:${proxy.port}/s/'));

      final segment = await fetch(
        '${own}seg-720-1.m4s',
        headers: const {'Range': 'bytes=0-6'},
      );
      expect(segment.body, 'segment');
      final seen = origin.at('/v/seg-720-1.m4s').single.headers;
      expect(seen['x-token'], 'plugin');
      expect(seen['range'], 'bytes=0-6');
      expect(seen['referer'], 'http://127.0.0.1/');
      // What the plugin keeps, the bot check's, and what the manifest set; not
      // the rest.
      expect(seen['cookie']!.split('; ').toSet(), {
        'session=1',
        'cf=2',
        'set=4',
      });

      await fetch('${far}seg-de-1.m4s');
      final there = origin.at('/far/seg-de-1.m4s').single.headers;
      expect(there['x-token'], 'plugin');
      expect(there['referer'], 'http://localhost/');
      // The bot check's stay on the site that made it, as the server's own do.
      expect(there['cookie'], 'session=1');
    });

    test('names the same session when it is asked again, and its own for '
        'other headers', () async {
      final base = _baseOf((await fetch(address())).body);
      expect(_baseOf((await fetch(address())).body), base);
      expect(
        _baseOf((await fetch(address(path: '/v/other.mpd'))).body),
        base,
        reason: 'the same plugin, the same server',
      );
      final other = _baseOf((await fetch(address(token: 'other'))).body);
      expect(other, isNot(base));
      await fetch('${other}seg-720-1.m4s');
      expect(origin.at('/v/seg-720-1.m4s').single.headers['x-token'], 'other');
    });

    test('has its own on another server, whose bot check is another '
        'one', () async {
      final there = await serve(
        (request) => request.uri.path.endsWith('.mpd')
            ? answer(request, manifest('/far/'))
            : answer(request, 'segment'),
      );
      Future<String> baseAt(String url) async => _baseOf(
        (await fetch(
          proxy.getProxyUrl(
            url,
            headers: const {'Cookie': 'cf=2'},
            clearanceCookies: const ['cf'],
          ),
        )).body,
      );
      await baseAt(origin.url('/v/m.mpd'));
      final base = await baseAt('http://localhost:${there.port}/v/m.mpd');
      await fetch('${base}seg-720-1.m4s');
      expect(there.at('/v/seg-720-1.m4s').single.headers['cookie'], 'cf=2');
    });

    test('that is broken goes on as it came', () async {
      const broken = '<MPD><Period></MPD>';
      final origin = await serve(
        (request) => answer(request, broken, type: 'application/dash+xml'),
      );
      final got = await fetch(proxy.getProxyUrl(origin.url('/m.mpd')));
      expect((got.status, got.body), (200, broken));
      expect(got.headers.value('content-type'), 'application/dash+xml');
    });
  });

  test('a packed film is unpacked, and loses the length it had', () async {
    final film = List.generate(5000, (at) => at % 7);
    final origin = await serve(
      (request) => answer(
        request,
        gzip.encode(film),
        type: 'video/mp4',
        headers: const {'content-encoding': 'gzip'},
      ),
    );
    final got = await fetch(proxy.getProxyUrl(origin.url('/film.mp4')));
    expect(got.bytes, film);
    expect(got.headers.value('content-encoding'), isNull);
    expect(utf8.decode(got.bytes), hasLength(5000));
  });
}
