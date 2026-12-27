// A source that names an extension's interceptor: each of its requests goes to
// the engine's endpoint, which is a stand-in here that answers as
// `VideoEndpoint.kt` does. `engine_flow_test.dart` has the real one.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';
import 'package:skystream/core/services/local_proxy_service.dart';
import 'package:skystream/features/player/data/proxy/proxy_addresses.dart';
import 'package:skystream/features/player/data/proxy/proxy_gateway.dart';
import 'package:skystream/features/player/data/proxy/proxy_server.dart';
import 'package:skystream/features/player/data/proxy/proxy_session.dart';
import 'package:skystream/features/player/data/proxy/server_habit.dart'
    show KnownNames;
import 'package:skystream/features/player/domain/written_uri.dart';

import 'origin.dart';
import 'raw_origin.dart';

const _token = 'the-endpoint-of-this-start';
const _handle = 'cs3:0a1b2c3d.9';
const _hls = 'application/vnd.apple.mpegurl';

/// One request that the endpoint got.
typedef _Asked = ({
  String method,
  String url,
  String handle,
  Map<String, String> headers,
  String? outlet,
  String? session,
});

/// Answers as the engine would for `site`, which gets the address it is asked
/// for.
Future<(Origin, List<_Asked>)> _endpoint(
  FutureOr<void> Function(HttpRequest request, String url) site,
) async {
  final asked = <_Asked>[];
  final endpoint = await Origin.start((request, _) async {
    final query = request.uri.queryParameters;
    if (request.uri.path != '/v1/fetch' ||
        request.headers.value('x-sky-token') != _token) {
      return _own(request, 403);
    }
    final headers =
        jsonDecode(utf8.decode(base64Url.decode(query['h']!))) as List<Object?>;
    asked.add((
      method: request.method,
      url: query['url']!,
      handle: query['handle']!,
      headers: {
        for (final pair in headers.cast<List<Object?>>())
          '${pair[0]}': '${pair[1]}',
      },
      outlet: request.headers.value('x-sky-outlet'),
      session: request.headers.value('x-sky-session'),
    ));
    request.response.headers.set(
      'x-sky-final-url',
      query['url']!.split('#').first,
    );
    await site(request, query['url']!);
  });
  addTearDown(endpoint.close);
  return (endpoint, asked);
}

/// An answer of the endpoint's own.
void _own(HttpRequest request, int status) => request.response
  ..headers.removeAll('x-sky-final-url')
  ..statusCode = status
  ..contentLength = 0;

String _playlist(List<String> lines) => ['#EXTM3U', ...lines, ''].join('\n');

/// A proxy whose session is open for a while before its caller hears of it.
final class _SlowToSay extends LocalProxyService {
  final Completer<ProxySessionAddress> opened = Completer();
  final Completer<void> say = Completer();

  @override
  Future<ProxySessionAddress> openSession(
    ProxySessionSpec spec, {
    String? id,
    bool joins = false,
    KnownNames? names,
  }) async {
    final session = await super.openSession(
      spec,
      id: id,
      joins: joins,
      names: names,
    );
    opened.complete(session);
    await say.future;
    return session;
  }
}

void main() {
  group('a session with an interceptor', () {
    late ProxyServer proxy;

    Future<void> start({
      Duration timeout = const Duration(seconds: 100),
    }) async {
      proxy = ProxyServer(token: 'a' * 32, interceptorTimeout: timeout);
      addTearDown(proxy.close);
      await proxy.bind();
    }

    setUp(start);

    ProxySession open(
      int port,
      String source, {
      Map<String, String> headers = const {},
      Map<Uri, Map<String, String>> subtitleHeaders = const {},
    }) => proxy.sessions.open(
      ProxySessionSpec(
        source: parseAsWritten(source)!,
        headers: headers,
        subtitleHeaders: subtitleHeaders,
        interceptor: ProxyInterceptorRoute(
          port: port,
          token: _token,
          handle: _handle,
        ),
      ),
    );

    String through(ProxySession session, String url) => sessionAddress(
      port: proxy.port,
      token: proxy.token,
      sessionId: session.id,
      upstream: parseAsWritten(url)!,
    );

    test('sends the playlist, the key, a segment and a subtitle there, with '
        'the headers of each and the way out', () async {
      final (endpoint, asked) = await _endpoint(
        (request, url) => url.contains('.m3u8')
            ? answer(
                request,
                _playlist([
                  '#EXT-X-KEY:METHOD=AES-128,URI="/key?id=%2f"',
                  '#EXTINF:6,',
                  'seg0.ts',
                ]),
                type: _hls,
              )
            : answer(request, 'bytes'),
      );
      // The site's own spelling, and what only an interceptor sees.
      const film = 'https://cdn.test/hls/a%2fb/i.m3u8?t=%3d#x=1';
      const subtitle = 'https://subs.test/en.vtt';
      final session = open(
        endpoint.port,
        film,
        headers: const {'Referer': 'https://site.test/', 'Cookie': 'sid=1'},
        subtitleHeaders: {
          Uri.parse(subtitle): const {'X-Sub': '1'},
        },
      );
      final list = await fetch(through(session, film));
      expect(list.headers.value('x-sky-final-url'), isNull);
      final [key, segment] = addressesIn(list.body);
      await fetch('$key');
      await fetch('$segment', headers: {'Range': 'bytes=0-3', 'X-Own': '1'});
      await fetch(through(session, subtitle));

      expect(asked.map((one) => one.url), [
        film,
        'https://cdn.test/key?id=%2f',
        'https://cdn.test/hls/a%2fb/seg0.ts',
        subtitle,
      ]);
      for (final one in asked) {
        expect(one.handle, _handle);
        expect(one.outlet, '${proxy.port} ${proxy.outletToken}');
        expect(one.session, session.id);
        expect(one.headers['Accept-Encoding'], 'identity');
        expect(one.headers, isNot(contains('X-Own')));
      }
      for (final one in asked.take(3)) {
        expect(one.headers, containsPair('Referer', 'https://site.test/'));
        expect(one.headers, containsPair('Cookie', 'sid=1'));
      }
      expect(asked[2].headers['Range'], 'bytes=0-3');
      expect(asked[3].headers, containsPair('X-Sub', '1'));
      expect(asked[3].headers, isNot(contains('Cookie')));
      expect(proxy.stats().manifests, 1);
    });

    test('reads a playlist from where the engine says it came from', () async {
      final (endpoint, asked) = await _endpoint((request, url) {
        request.response.headers.set(
          'x-sky-final-url',
          'https://edge.test/far/i.m3u8?k=%2f',
        );
        answer(request, _playlist(['#EXTINF:6,', 'seg0.ts']), type: _hls);
      });
      final session = open(endpoint.port, 'https://cdn.test/i.m3u8');
      final list = await fetch(through(session, 'https://cdn.test/i.m3u8'));
      await fetch('${addressesIn(list.body).single}');
      expect(asked.last.url, 'https://edge.test/far/seg0.ts');
    });

    test('keeps a cookie that the site sets for the next request, and from '
        'the player', () async {
      final (endpoint, asked) = await _endpoint(
        (request, url) => answer(
          request,
          'x',
          headers: const {'set-cookie': 'seen=1; Path=/'},
        ),
      );
      const film = 'https://cdn.test/a.ts';
      final session = open(
        endpoint.port,
        film,
        headers: const {'Cookie': 'sid=1'},
      );
      final got = await fetch(through(session, film));
      expect(got.headers.value('set-cookie'), isNull);
      await fetch(through(session, 'https://cdn.test/b.ts'));
      await fetch(through(session, 'https://other.test/c.ts'));
      expect(asked.map((one) => one.headers['Cookie']), [
        'sid=1',
        'sid=1; seen=1',
        'sid=1',
      ]);
    });

    test('leaves a header behind that the engine would refuse the whole '
        'request for', () async {
      final (endpoint, asked) = await _endpoint(
        (request, url) => answer(request, 'x'),
      );
      const film = 'https://cdn.test/a.ts';
      final session = open(
        endpoint.port,
        film,
        headers: const {'X-Title': 'Amélie', 'X-Good': 'a\tb', 'X Bad': '1'},
      );
      expect((await fetch(through(session, film))).status, 200);
      expect(asked.single.headers.keys.toSet(), {
        'User-Agent',
        'X-Good',
        'Accept-Encoding',
      });
    });

    test("hands on the site's answer: its status, its range in chunks, its "
        'redirect to nowhere, and a HEAD', () async {
      final (endpoint, asked) = await _endpoint((request, url) {
        switch (Uri.parse(url).path) {
          case '/chunks':
            request.response
              ..statusCode = 206
              ..headers.set('content-range', 'bytes 0-3/9')
              ..write('film');
          case '/head':
            request.response.contentLength = 9;
          case final path:
            answer(request, 'no', status: int.parse(path.substring(1)));
        }
      });
      const site = 'https://cdn.test';
      final session = open(endpoint.port, '$site/chunks');
      for (final asks in ['bytes=0-3', 'bytes=0-']) {
        final piece = await fetch(
          through(session, '$site/chunks'),
          headers: {'Range': asks},
        );
        expect((piece.status, piece.body), (206, 'film'));
        expect(piece.headers.value('content-range'), 'bytes 0-3/9');
      }
      for (final status in [302, 403, 410, 416, 503]) {
        final got = await fetch(through(session, '$site/$status'));
        expect((got.status, got.body), (status, 'no'));
      }
      final head = await fetch(through(session, '$site/head'), method: 'HEAD');
      expect((head.status, head.headers.contentLength), (200, 9));
      expect(asked.last.method, 'HEAD');
      expect(proxy.stats().upstreamErrors, 0);
    });

    // An engine takes 410 for a link that has expired, and the app asks for
    // the links again.
    test('is a 410 when the engine knows its handle no more, and a 502 when '
        'it refuses otherwise', () async {
      for (final (own, status) in [
        (410, 410),
        (400, 502),
        (403, 502),
        (404, 502),
        (502, 502),
        (503, 502),
      ]) {
        final (endpoint, asked) = await _endpoint(
          (request, url) => _own(request, own),
        );
        final session = open(endpoint.port, 'https://cdn.test/a.ts');
        final got = await fetch(through(session, 'https://cdn.test/a.ts'));
        expect((got.status, got.body), (status, ''), reason: '$own');
        expect(asked, hasLength(1), reason: '$own');
      }
    });

    test('is a 410 when nobody is there, or nobody answers, twice', () async {
      final gone = await Origin.start((_, _) {});
      final port = gone.port;
      await gone.close();
      final waited = Stopwatch()..start();
      final session = open(port, 'https://cdn.test/a.ts');
      expect(
        (await fetch(through(session, 'https://cdn.test/a.ts'))).status,
        410,
      );
      expect(waited.elapsedMilliseconds, greaterThanOrEqualTo(290));

      final dies = await RawOrigin.start((request) => request.hangUp());
      addTearDown(dies.close);
      final other = open(dies.port, 'https://cdn.test/a.ts');
      expect(
        (await fetch(through(other, 'https://cdn.test/a.ts'))).status,
        410,
      );
      expect(dies.seen, hasLength(2));
    });

    test('gets its answer when the first connection is turned away', () async {
      var turned = 0;
      final endpoint = await RawOrigin.start((request) {
        if (turned++ == 0) return request.hangUp();
        request.answer([
          'HTTP/1.1 200 OK',
          'X-Sky-Final-Url: https://cdn.test/a.ts',
          'Content-Length: 4',
          'Connection: close',
        ], 'film');
      });
      addTearDown(endpoint.close);
      final session = open(endpoint.port, 'https://cdn.test/a.ts');
      final got = await fetch(through(session, 'https://cdn.test/a.ts'));
      expect((got.status, got.body), (200, 'film'));
    });

    test('is a 502 when the interceptor takes too long, and its request '
        'ends', () async {
      await start(timeout: const Duration(milliseconds: 400));
      final endpoint = await RawOrigin.start((_) {});
      addTearDown(endpoint.close);
      final session = open(endpoint.port, 'https://cdn.test/a.ts');
      expect(
        (await fetch(through(session, 'https://cdn.test/a.ts'))).status,
        502,
      );
      await endpoint.seen.single.gone.timeout(const Duration(seconds: 10));
      expect(proxy.stats().upstreamErrors, 1);
    });

    test('is a 502 when its time is over before the second try, which ends '
        'too', () async {
      await start(timeout: const Duration(milliseconds: 150));
      final endpoint = await RawOrigin.start((request) {
        if (proxy.stats().requests == 1) request.hangUp();
      });
      addTearDown(endpoint.close);
      final session = open(endpoint.port, 'https://cdn.test/a.ts');
      final got = await fetch(through(session, 'https://cdn.test/a.ts'))
          .timeout(const Duration(seconds: 10));
      expect(got.status, 502);
    });

    test('ends with the proxy, at the engine too', () async {
      final endpoint = await RawOrigin.start((_) {});
      addTearDown(endpoint.close);
      final session = open(endpoint.port, 'https://cdn.test/a.ts');
      fetch(through(session, 'https://cdn.test/a.ts')).ignore();
      while (endpoint.seen.isEmpty) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
      await proxy.close();
      await endpoint.seen.single.gone.timeout(const Duration(seconds: 10));
    });
  });

  group('the gateway', () {
    late LocalProxyService proxy;
    setUp(() {
      proxy = LocalProxyService();
      addTearDown(proxy.shutdown);
    });

    /// How often a hold was closed.
    late int closed;
    setUp(() => closed = 0);

    InterceptorHold holdAt(int port) =>
        InterceptorHold(port: port, token: _token, close: () => closed++);

    final film = RemoteSource(
      uri: Uri.parse('https://cdn.test/secret.m3u8'),
      mediaType: MediaType.hls,
      headers: const {'Cookie': 'sid=1'},
      interceptorHandle: _handle,
    );

    Matcher refused(ProxyReason reason) => throwsA(
      isA<ProxyUnavailable>()
          .having((e) => e.reason, 'reason', reason)
          .having((e) => '$e', 'text', isNot(contains('secret'))),
    );

    test('takes the hold for as long as the film is open, whatever the '
        'reason', () async {
      final (endpoint, asked) = await _endpoint(
        (request, url) => answer(request, 'film'),
      );
      final handles = <String>[];
      final gateway = LocalProxyGateway(
        proxy: proxy,
        holdInterceptor: (handle) async {
          handles.add(handle);
          return holdAt(endpoint.port);
        },
      );
      for (final reason in ProxyReason.values) {
        final wrapped = await gateway.wrap(film, reason);
        expect(wrapped.interceptorHandle, isNull);
        expect((await fetch('${wrapped.uri}')).body, 'film');
        expect(closed, reason.index);
        gateway
          ..release(wrapped)
          ..release(wrapped);
        expect(closed, reason.index + 1);
        expect((await fetch('${wrapped.uri}')).status, 410);
      }
      expect(handles, List.filled(ProxyReason.values.length, _handle));
      expect(asked, hasLength(ProxyReason.values.length));
      expect(asked.first.headers['Cookie'], 'sid=1');
    });

    test('has a session of its own for each open, and the old one ends by '
        'itself', () async {
      final (endpoint, _) = await _endpoint(
        (request, url) => answer(request, 'film'),
      );
      final gateway = LocalProxyGateway(
        proxy: proxy,
        holdInterceptor: (_) async => holdAt(endpoint.port),
      );
      final first = await gateway.wrap(film, ProxyReason.interceptor);
      final again = await gateway.wrap(film, ProxyReason.interceptor);
      expect(again.uri, isNot(first.uri));
      gateway.release(first);
      expect((await fetch('${first.uri}')).status, 410);
      expect((await fetch('${again.uri}')).body, 'film');
      gateway.release(again);
    });

    test("sends a plugin's subtitle there by its site's address, and leaves "
        'any other on this device alone', () async {
      final (endpoint, asked) = await _endpoint(
        (request, url) => answer(request, 'WEBVTT'),
      );
      await proxy.startServer();
      final gateway = LocalProxyGateway(
        proxy: proxy,
        holdInterceptor: (_) async => holdAt(endpoint.port),
      );
      ExternalSubtitle subtitle(String uri) =>
          ExternalSubtitle(uri: Uri.parse(uri), language: 'en', label: 'E');
      final local = subtitle('http://127.0.0.1:1/a.vtt');
      final file = subtitle('file:///a.srt');
      final wrapped = await gateway.wrap(
        film.copyWith(
          subtitles: [
            subtitle(
              proxy.getProxyUrl(
                'https://subs.test/a%2fb.vtt',
                headers: const {'X-Sub': '1'},
              ),
            ),
            local,
            file,
          ],
        ),
        ProxyReason.interceptor,
      );
      final [first, ...others] = wrapped.subtitles;
      expect(others, [local, file]);
      expect(first, subtitle('${first.uri}'));
      expect((await fetch('${first.uri}')).body, 'WEBVTT');
      expect(asked.single.url, 'https://subs.test/a%2fb.vtt');
      expect(asked.single.headers, containsPair('X-Sub', '1'));
      expect(asked.single.headers, isNot(contains('Cookie')));
      // Without an interceptor it stays the plugin's address, which works.
      final plain = await gateway.wrap(
        RemoteSource(
          uri: film.uri,
          mediaType: MediaType.hls,
          subtitles: [subtitle(proxy.getProxyUrl('https://subs.test/a.vtt'))],
        ),
        ProxyReason.headers,
      );
      expect(plain.subtitles.single.uri.path, '/proxy');
    });

    test('refuses a film whose interceptor nobody has, and starts '
        'nothing', () async {
      for (final hold in <Future<InterceptorHold?> Function(String)?>[
        null,
        (_) async => null,
        (_) => Future.error(Exception('https://cdn.test/secret')),
      ]) {
        final gateway = LocalProxyGateway(proxy: proxy, holdInterceptor: hold);
        for (final reason in ProxyReason.values) {
          await expectLater(gateway.wrap(film, reason), refused(reason));
        }
      }
      expect(proxy.debugStarts, 0);
    });

    test('lets go of the extension when it can serve nothing', () async {
      final cold = LocalProxyService(bindAddress: InternetAddress('192.0.2.1'));
      addTearDown(cold.shutdown);
      final gateway = LocalProxyGateway(
        proxy: cold,
        holdInterceptor: (_) async => holdAt(1),
      );
      await expectLater(
        gateway.wrap(film, ProxyReason.interceptor),
        refused(ProxyReason.interceptor),
      );
      expect(closed, 1);
    });

    test('lets go of all when it is closed, and at once of a hold that comes '
        'later', () async {
      final late = Completer<InterceptorHold?>();
      var asks = 0;
      final gateway = LocalProxyGateway(
        proxy: proxy,
        holdInterceptor: (_) async => asks++ == 0 ? holdAt(1) : late.future,
      );
      final wrapped = await gateway.wrap(film, ProxyReason.interceptor);
      final waiting = gateway.wrap(film, ProxyReason.interceptor);
      final refusal = expectLater(waiting, refused(ProxyReason.interceptor));
      gateway.close();
      expect(closed, 1);
      expect((await fetch('${wrapped.uri}')).status, 410);
      late.complete(holdAt(1));
      await refusal;
      expect(closed, 2);
      gateway.release(wrapped);
      expect(closed, 2);
    });

    test('ends the session, and lets go of the extension, when it is closed '
        'while the session opens', () async {
      final (endpoint, _) = await _endpoint(
        (request, url) => answer(request, 'film'),
      );
      final slow = _SlowToSay();
      addTearDown(slow.shutdown);
      final gateway = LocalProxyGateway(
        proxy: slow,
        holdInterceptor: (_) async => holdAt(endpoint.port),
      );
      final refusal = expectLater(
        gateway.wrap(film, ProxyReason.interceptor),
        refused(ProxyReason.interceptor),
      );
      final session = await slow.opened.future;
      gateway.close();
      slow.say.complete();
      await refusal;
      expect(closed, 1);
      expect((await fetch('${session.of(film.uri)}')).status, 410);
    });

    test("a hold's text is without its token", () {
      expect('${holdAt(5)}', 'InterceptorHold(5)');
    });
  });
}
