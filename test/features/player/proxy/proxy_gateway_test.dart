// The proxy as the player's port sees it: what comes out of `wrap`, and that a
// player gets the stream from there. The proxy runs in its own isolate.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';
import 'package:skystream/core/services/local_proxy_service.dart';
import 'package:skystream/features/player/application/delivery_plan.dart';
import 'package:skystream/features/player/data/proxy/proxy_gateway.dart';
import 'package:skystream/features/player/data/proxy/proxy_server.dart'
    show ProxyServer;
import 'package:skystream/features/player/data/proxy/several_reads.dart'
    show SlowWay;
import 'package:skystream/features/player/domain/written_uri.dart';

import 'film_origin.dart';
import 'origin.dart';
import 'raw_origin.dart';
import 'raw_reader.dart';

/// The proxy, and how it was asked to run.
final class _Watched extends LocalProxyService {
  final List<bool> verified = [];

  @override
  Future<void> ensureStarted({bool verify = false}) {
    verified.add(verify);
    return super.ensureStarted(verify: verify);
  }
}

// It crosses to the server's isolate, so it has nothing of a test's.
Future<void> _closes(ProxyServer server) => server.close();

void main() {
  late LocalProxyService proxy;
  late LocalProxyGateway gateway;
  late Origin origin;

  setUp(() async {
    proxy = LocalProxyService();
    addTearDown(proxy.shutdown);
    gateway = LocalProxyGateway(proxy: proxy);
    origin = await Origin.start((request, _) {
      if (request.uri.path.endsWith('.m3u8')) {
        answer(
          request,
          '#EXTM3U\n#EXTINF:6,\nseg0.ts\n',
          type: 'application/vnd.apple.mpegurl',
        );
      } else {
        answer(request, 'bytes');
      }
    });
    addTearDown(origin.close);
  });

  RemoteSource source(
    String path, {
    List<ExternalSubtitle> subtitles = const [],
  }) => RemoteSource(
    uri: Uri.parse(origin.url(path)),
    mediaType: MediaType.hls,
    headers: const {'Cookie': 'sid=1', 'Origin': 'https://site.test'},
    subtitles: subtitles,
  );

  // The origin of these tests is on loopback, which `wrap` leaves alone: so it
  // goes by a name, and the proxy asks a service of the test's for it.
  Future<void> nameTheOrigin(String name, {List<String>? asked}) async {
    final service = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => service.close(force: true));
    service.listen((request) {
      final wanted = request.uri.queryParameters['name'];
      if (wanted == null) {
        // It speaks JSON alone, and is asked in the standard form first.
        request.response.statusCode = HttpStatus.badRequest;
        unawaited(request.response.close());
        return;
      }
      asked?.add(wanted);
      request.response
        ..headers.contentType = ContentType('application', 'dns-json')
        ..write(
          jsonEncode({
            'Status': wanted == name ? 0 : 3,
            if (wanted == name)
              'Answer': [
                {'name': name, 'type': 1, 'TTL': 60, 'data': '127.0.0.1'},
              ],
          }),
        );
      unawaited(request.response.close());
    });
    proxy.configureDns(
      DohSettings(
        enabled: true,
        provider: DohProvider.custom,
        customUrl: 'http://127.0.0.1:${service.port}/dns-query',
      ),
    );
  }

  RemoteSource named(RemoteSource source, String host) => source.copyWith(
    uri: source.uri.replace(host: host),
    subtitles: [
      for (final subtitle in source.subtitles)
        ExternalSubtitle(
          uri: isLoopback(subtitle.uri) && subtitle.uri.port == origin.port
              ? subtitle.uri.replace(host: host)
              : subtitle.uri,
          language: subtitle.language,
          label: subtitle.label,
          headers: subtitle.headers,
          charset: subtitle.charset,
          mimeType: subtitle.mimeType,
        ),
    ],
  );

  test('wrap starts a cold proxy, and an engine that sends no headers plays '
      'what it gives', () async {
    await nameTheOrigin('media.test');
    expect(proxy.port, 0);
    final wrapped = await gateway.wrap(
      named(source('/live/index.m3u8'), 'media.test'),
      ProxyReason.headers,
    );
    expect(isLoopback(wrapped.uri), isTrue);
    expect(wrapped.uri.port, proxy.port);
    expect(wrapped.uri.path, endsWith('/live/index.m3u8'));
    expect(wrapped.headers, isEmpty);
    expect(
      deliveryFor(wrapped, const EngineCapabilities(name: 'bare', hls: true)),
      const Direct(),
    );

    final playlist = await fetch('${wrapped.uri}');
    await fetch('${addressesIn(playlist.body).single}');
    expect(origin.seen.map((s) => s.path), [
      '/live/index.m3u8',
      '/live/seg0.ts',
    ]);
    for (final seen in origin.seen) {
      expect(seen.headers['cookie'], 'sid=1', reason: seen.path);
      expect(seen.headers['origin'], 'https://site.test', reason: seen.path);
    }
  });

  test('every stream has a look whether the listener is still heard', () async {
    final watched = _Watched();
    addTearDown(watched.shutdown);
    await LocalProxyGateway(proxy: watched).wrap(
      RemoteSource(
        uri: Uri.parse('https://cdn.test/a.ts'),
        mediaType: MediaType.progressive,
      ),
      ProxyReason.headers,
    );
    expect(watched.verified, [true]);
  });

  test('for DNS over HTTPS it is the same, and the service is asked', () async {
    final asked = <String>[];
    await nameTheOrigin('media.test', asked: asked);
    final wrapped = await gateway.wrap(
      named(source('/a.ts'), 'media.test'),
      ProxyReason.dnsOverHttps,
    );
    expect((await fetch('${wrapped.uri}')).status, 200);
    expect(asked, ['media.test']);
    expect(origin.seen.single.headers['cookie'], 'sid=1');
  });

  test('a source that the engine was refused for its name goes out under the '
      'other one at once', () async {
    await nameTheOrigin('media.test');
    final wrapped = await gateway.wrap(
      named(source('/a.ts'), 'media.test'),
      ProxyReason.agent,
    );
    expect((await fetch('${wrapped.uri}')).status, 200);
    expect(origin.seen.single.headers['user-agent'], startsWith('Lavf/'));
  });

  test('whatever else a source says stays', () async {
    final given = RemoteSource(
      uri: Uri.parse('https://cdn.test/v/m.mpd'),
      mediaType: MediaType.dash,
      headers: const {'Cookie': 'sid=1'},
      clearKeys: {'aa' * 16: 'bb' * 16},
      drm: DrmScheme.widevine,
      licenseUri: Uri.parse('https://drm.test/licence'),
      licenseHeaders: const {'X-Licence': '1'},
      subtitles: [ExternalSubtitle(uri: Uri.parse('https://cdn.test/en.vtt'))],
      isLiveHint: true,
      isKnownFilm: true,
    );
    // Every field but the interceptor's handle says something, or a field that
    // the port gets one day could be lost here and nobody would hear of it.
    final bare = RemoteSource(
      uri: Uri.parse('https://cdn.test/'),
      mediaType: MediaType.hls,
    );
    expect(
      given.fields.indexed.where((field) => field.$2 == bare.fields[field.$1]),
      hasLength(1),
    );
    final wrapped = await gateway.wrap(given, ProxyReason.headers);
    expect(
      wrapped,
      given.copyWith(
        uri: wrapped.uri,
        headers: const {},
        subtitles: wrapped.subtitles,
      ),
    );
  });

  test('subtitles go the same way, each with its own headers', () async {
    await nameTheOrigin('media.test');
    final given = named(
      source(
        '/live/index.m3u8',
        subtitles: [
          ExternalSubtitle(
            uri: Uri.parse(origin.url('/subs/en.vtt')),
            language: 'en',
            label: 'English',
            headers: const {'Referer': 'https://subs.test/'},
            charset: 'windows-1252',
            mimeType: 'text/vtt',
          ),
          ExternalSubtitle(uri: Uri.parse(origin.url('/subs/de.vtt'))),
        ],
      ),
      'media.test',
    );
    final wrapped = await gateway.wrap(given, ProxyReason.headers);
    final [english, german] = wrapped.subtitles;
    expect(
      english,
      ExternalSubtitle(
        uri: english.uri,
        language: 'en',
        label: 'English',
        charset: 'windows-1252',
        mimeType: 'text/vtt',
      ),
    );
    await fetch('${english.uri}');
    await fetch('${german.uri}');
    final [first, second] = origin.seen;
    expect(
      (first.path, first.headers['referer'], first.headers['cookie']),
      ('/subs/en.vtt', 'https://subs.test/', null),
    );
    // The film's headers are not a subtitle's.
    expect(
      (second.path, second.headers['origin'], second.headers['cookie']),
      ('/subs/de.vtt', null, null),
    );
  });

  test("a site check's cookie for https alone goes to no http address, in "
      "the film's headers or a subtitle's", () async {
    gateway = LocalProxyGateway(
      proxy: proxy,
      httpsOnlyIn: (uri, headers) => {
        if (headers['Cookie']?.contains('good') ?? false)
          ('cf_clearance', 'good'),
      },
    );
    await nameTheOrigin('media.test');
    const cookies = {'Cookie': 'sid=1; cf_clearance=good'};
    final wrapped = await gateway.wrap(
      named(
        source(
          '/live/index.m3u8',
          subtitles: [
            ExternalSubtitle(
              uri: Uri.parse(origin.url('/subs/en.vtt')),
              headers: cookies,
            ),
          ],
        ),
        'media.test',
      ).copyWith(headers: cookies),
      ProxyReason.headers,
    );
    await fetch('${wrapped.uri}');
    await fetch('${wrapped.subtitles.single.uri}');
    expect(
      [for (final request in origin.seen) request.headers['cookie']],
      ['sid=1', 'sid=1'],
    );
  });

  test('a subtitle that is a file, or on this device already, stays as it '
      'is', () async {
    final local = [
      ExternalSubtitle(uri: Uri.parse('file:///subs/en.srt'), language: 'en'),
      ExternalSubtitle(
        uri: Uri.parse('http://127.0.0.1:4000/proxy?url=x&t=y'),
        headers: const {'Referer': 'r'},
      ),
    ];
    final wrapped = await gateway.wrap(
      named(source('/a.m3u8'), 'media.test').copyWith(subtitles: local),
      ProxyReason.headers,
    );
    expect(wrapped.subtitles, local);
  });

  test('an address keeps the escapes it was written with', () async {
    await nameTheOrigin('media.test');
    // dart:io's own server would show them its way.
    final site = await RawOrigin.start(
      (request) => request.answer(['HTTP/1.1 200 OK', 'Content-Length: 0']),
    );
    addTearDown(site.close);
    const written = '/hls/acl=%2f*~hmac=0a%7e/v.ts?sig=%2f%3d';
    final wrapped = await gateway.wrap(
      RemoteSource(
        uri: parseAsWritten('http://media.test:${site.port}$written')!,
        mediaType: MediaType.progressive,
      ),
      ProxyReason.dnsOverHttps,
    );
    expect((await fetch('${wrapped.uri}')).status, 200);
    expect(site.seen.single.lines.first, 'GET $written HTTP/1.1');
  });

  test('a source on this device is given back as it is, and starts '
      'nothing', () async {
    for (final address in [
      'http://127.0.0.1:8090/stream',
      'http://localhost:1/a',
      'http://[::1]:1/a',
    ]) {
      final local = RemoteSource(
        uri: Uri.parse(address),
        mediaType: MediaType.progressive,
        headers: const {'Cookie': 'a=1'},
      );
      expect(await gateway.wrap(local, ProxyReason.headers), same(local));
      // It has nothing to let go of.
      gateway.release(local);
    }
    expect(proxy.debugStarts, 0);
  });

  group('a playlist that an extension has written', () {
    const plain = EngineCapabilities(
      name: 'plain',
      hls: true,
      headers: HeaderSupport.all,
    );

    /// One whose film is at `media.test`.
    Future<RemoteSource> written() async {
      await proxy.ensureStarted();
      return RemoteSource(
        uri: Uri.parse(
          proxy.serveM3u8(
            '#EXTM3U\n#EXTINF:6,\n'
            'http://media.test:${origin.port}/live/seg0.ts\n',
          ),
        ),
        mediaType: MediaType.hls,
        headers: const {'Cookie': 'sid=1'},
      );
    }

    Future<Handed> plan(
      RemoteSource source,
      EngineCapabilities engine, {
      bool dnsOverHttps = true,
    }) async => await planDelivery(
      source,
      engine,
      gateway: gateway,
      dnsOverHttps: dnsOverHttps,
    ) as Handed;

    test('has its film found with the DNS of the viewer, for an engine that '
        'asks the system', () async {
      final asked = <String>[];
      await nameTheOrigin('media.test', asked: asked);
      final handed = await plan(await written(), plain);
      expect(handed.via, AppRoute.proxy);
      expect(handed.reason, ProxyReason.dnsOverHttps);

      final given = handed.source as RemoteSource;
      final playlist = await fetch('${given.uri}');
      final film = await fetch('${addressesIn(playlist.body).single}');
      expect((film.status, film.body), (200, 'bytes'));
      expect(asked, ['media.test']);
      expect(origin.seen.single.headers['cookie'], 'sid=1');

      gateway.release(given);
      expect((await fetch('${given.uri}')).status, 410);
    });

    test('goes straight to an engine that asks the DNS of the viewer itself, '
        'and to every engine while there is none', () async {
      final given = await written();
      for (final handed in [
        await plan(given, plain.copyWith(dnsOverHttps: true)),
        await plan(given, plain, dnsOverHttps: false),
      ]) {
        expect(handed.via, AppRoute.direct);
        expect(handed.source, same(given));
      }
      expect((await proxy.stats())!.sessions, 0);
    });

    test('is the only thing on this device that takes this way', () async {
      await proxy.ensureStarted();
      for (final address in [
        'http://127.0.0.1:8090/stream/film.mkv',
        proxy.getProxyUrl('https://media.test/a.m3u8'),
        // One of another launch.
        proxy
            .serveM3u8('#EXTM3U\n')
            .replaceFirst(RegExp('t=.*'), 't=${'0' * 32}'),
      ]) {
        final local = RemoteSource(
          uri: Uri.parse(address),
          mediaType: MediaType.hls,
        );
        final handed = await plan(local, plain);
        expect(handed.via, AppRoute.direct, reason: address);
        expect(handed.source, same(local), reason: address);
      }
      expect((await proxy.stats())!.sessions, 0);
    });
  });

  group('refused is', () {
    Matcher refusal(ProxyReason reason) => throwsA(
      isA<ProxyUnavailable>()
          .having((e) => e.reason, 'reason', reason)
          .having((e) => e.message, 'message', isNot(contains('secret'))),
    );

    test('what the proxy can never ask for', () async {
      for (final address in [
        'file:///films/secret.mkv',
        'rtmp://secret.test/live',
        'https:///secret.mkv',
        'https://secret.test:0/a',
        'https://secret.test:70000/a',
      ]) {
        final odd = RemoteSource(
          uri: Uri.parse(address),
          mediaType: MediaType.progressive,
        );
        await expectLater(
          gateway.wrap(odd, ProxyReason.dnsOverHttps),
          refusal(ProxyReason.dnsOverHttps),
          reason: address,
        );
      }
      expect(proxy.debugStarts, 0);
    });

    test('a source that should name an interceptor and names none', () async {
      await expectLater(
        gateway.wrap(
          named(source('/secret.ts'), 'secret.test'),
          ProxyReason.interceptor,
        ),
        refusal(ProxyReason.interceptor),
      );
      expect(proxy.debugStarts, 0);
    });

    test('everything, while the proxy cannot start', () async {
      // An address on no interface of this machine (TEST-NET-1, RFC 5737).
      final cold = LocalProxyService(bindAddress: InternetAddress('192.0.2.1'));
      addTearDown(cold.shutdown);
      await expectLater(
        LocalProxyGateway(proxy: cold)
            .wrap(named(source('/a.ts'), 'secret.test'), ProxyReason.headers),
        refusal(ProxyReason.headers),
      );
    });
  });

  test('release ends that one session', () async {
    await nameTheOrigin('media.test');
    final given = named(source('/a.ts'), 'media.test');
    final first = await gateway.wrap(given, ProxyReason.headers);
    final second = await gateway.wrap(
      named(source('/b.ts'), 'media.test'),
      ProxyReason.headers,
    );
    expect((await fetch('${first.uri}')).status, 200);
    gateway
      ..release(first)
      ..release(first)
      ..release(given);
    expect((await fetch('${first.uri}')).status, 410);
    expect((await fetch('${second.uri}')).status, 200);
    expect((await proxy.stats())!.sessions, 1);
  });

  group('a source that is opened again', () {
    test('has the address it had, and none of the cookies that its servers '
        'set', () async {
      await nameTheOrigin('media.test');
      final site = await Origin.start(
        (request, _) =>
            answer(request, 'film', headers: {'Set-Cookie': 'seen=1'}),
      );
      addTearDown(site.close);
      RemoteSource given() => RemoteSource(
        uri: Uri.parse('http://media.test:${site.port}/film.mp4'),
        mediaType: MediaType.progressive,
        headers: const {'Cookie': 'sid=1'},
        subtitles: [ExternalSubtitle(uri: Uri.parse('https://a.test/en.vtt'))],
      );
      final first = await gateway.wrap(given(), ProxyReason.slowHost);
      await fetch('${first.uri}');
      await fetch('${first.uri}');
      gateway.release(first);
      expect((await fetch('${first.uri}')).status, 410);

      final again = await gateway.wrap(given(), ProxyReason.headers);
      expect(again, first);
      expect((await fetch('${again.uri}')).status, 200);
      expect(
        [for (final seen in site.seen) seen.headers['cookie']],
        ['sid=1', 'sid=1; seen=1', 'sid=1'],
      );
    });

    test('begins without those cookies too while the one before it is open, '
        'as the app opens a source again', () async {
      await nameTheOrigin('media.test');
      var given = 0;
      final site = await Origin.start(
        (request, _) => answer(
          request,
          'film',
          // Once alone: the trial asks too.
          headers: {if (given++ == 0) 'Set-Cookie': 'seen=1'},
        ),
      );
      addTearDown(site.close);
      final film = RemoteSource(
        uri: Uri.parse('http://media.test:${site.port}/film.mp4'),
        mediaType: MediaType.progressive,
      );
      final first = await gateway.wrap(film, ProxyReason.headers);
      await fetch('${first.uri}');
      // What other connections bring is measured while it plays on.
      expect(await gateway.measure(film, at: 0), isNull);
      await fetch('${first.uri}');
      expect(site.seen.length, greaterThan(2));
      expect([
        for (final seen in site.seen.skip(1)) seen.headers['cookie'],
      ], everyElement('seen=1'));

      final again = await gateway.wrap(film, ProxyReason.headers);
      gateway.release(first);
      expect(again.uri, first.uri);
      expect((await fetch('${again.uri}')).status, 200);
      expect(site.seen.last.headers['cookie'], isNull);
    });

    test('while it is open shares the session, until the last has let go of '
        'it', () async {
      await nameTheOrigin('media.test');
      final given = named(source('/a.ts'), 'media.test');
      final [first, second] = await Future.wait([
        gateway.wrap(given, ProxyReason.headers),
        gateway.wrap(given, ProxyReason.headers),
      ]);
      expect(second.uri, first.uri);
      expect((await proxy.stats())!.sessions, 1);
      gateway
        ..release(first)
        ..release(first);
      expect((await fetch('${second.uri}')).status, 200);
      gateway.release(second);
      expect((await fetch('${second.uri}')).status, 410);
    });

    test('has another address when anything of it is another', () async {
      final given = RemoteSource(
        uri: Uri.parse('https://a.test/film.mp4'),
        mediaType: MediaType.progressive,
        headers: const {'Cookie': 'sid=1'},
      );
      final addresses = <String?>{};
      for (final source in [
        given,
        given.copyWith(uri: Uri.parse('https://a.test/film.mp4?2')),
        given.copyWith(headers: const {'Cookie': 'sid=2'}),
        given.copyWith(headers: const {}),
        for (final headers in const [
          <String, String>{},
          {'Referer': 'https://b.test/'},
        ])
          given.copyWith(
            subtitles: [
              ExternalSubtitle(
                uri: Uri.parse('https://a.test/en.vtt'),
                headers: headers,
              ),
            ],
          ),
      ]) {
        final wrapped = await gateway.wrap(source, ProxyReason.headers);
        addresses.add(proxy.sessionIdOf(wrapped.uri));
      }
      expect(addresses, hasLength(6));
    });

    test('has a new one after 32 others', () async {
      Future<Uri> open(int film) async {
        final wrapped = await gateway.wrap(
          RemoteSource(
            uri: Uri.parse('https://a.test/$film.mp4'),
            mediaType: MediaType.progressive,
          ),
          ProxyReason.headers,
        );
        gateway.release(wrapped);
        return wrapped.uri;
      }

      final first = await open(0);
      for (var film = 1; film < 32; film++) {
        await open(film);
      }
      expect(await open(0), first);
      for (var film = 1; film <= 32; film++) {
        await open(film);
      }
      expect(await open(0), isNot(first));
    });
  });

  group('what new connections bring', () {
    test('is measured in a session that is gone afterwards; the film is read '
        'as the app then says', () async {
      // Its calls have half a second to answer, and the trial takes longer.
      proxy = LocalProxyService(patience: const Duration(milliseconds: 500));
      addTearDown(proxy.shutdown);
      gateway = LocalProxyGateway(proxy: proxy);
      await nameTheOrigin('media.test');
      final slow = await FilmOrigin.start(length: 24 << 20, each: 1 << 20);
      addTearDown(slow.close);
      final film = RemoteSource(
        uri: Uri.parse('http://media.test:${slow.raw.port}/film.mp4'),
        mediaType: MediaType.progressive,
        headers: const {'Cookie': 'sid=1'},
      );
      // One connection brings that at any speed: this Mac may be busy.
      final found = await gateway.measure(
        film,
        at: 0.2,
        lasts: const Duration(hours: 100),
      );
      expect(found!.length, 24 << 20);
      expect(found.three, isNull);
      expect((await proxy.stats())!.sessions, 0);
      for (final request in slow.raw.seen) {
        expect(request.named('cookie'), ['Cookie: sid=1']);
      }

      const way = SlowWay(inPieces: true, one: 1000);
      gateway.readSlow(film, way);
      final wrapped = await gateway.wrap(film, ProxyReason.slowHost);
      slow.asked.clear();
      final known = await gateway.measure(wrapped, at: 0.2);
      expect(known!.wayFor(const Duration(hours: 1)), way);
      expect(slow.asked, isEmpty, reason: 'nothing is measured for that');
      final player = await RawReader.connect(proxy.port);
      player.send(['GET ${wrapped.uri.path} HTTP/1.1', 'Host: 127.0.0.1']);
      expect(
        await player.head(),
        containsAll(['HTTP/1.1 200 OK', 'content-length: ${24 << 20}']),
      );
      player.leave();
      expect(slow.asked.first, (0, (2 << 20) - 1));

      // One that has started since is told the same.
      await proxy.shutdown();
      final again = await gateway.wrap(film, ProxyReason.headers);
      slow.asked.clear();
      final other = await RawReader.connect(proxy.port);
      other.send(['GET ${again.uri.path} HTTP/1.1', 'Host: 127.0.0.1']);
      await other.head();
      other.leave();
      expect(slow.asked.first, (0, (2 << 20) - 1));
      expect(
        await gateway.stillSlow(again, lasts: const Duration(hours: 1)),
        isTrue,
      );

      // Not once one has taken it back: it forgets it when it closes, too.
      await proxy.debugAsk(_closes);
      expect(
        await gateway.stillSlow(film, lasts: const Duration(hours: 1)),
        isFalse,
      );
      await proxy.shutdown();
      final last = await gateway.wrap(film, ProxyReason.headers);
      final before = slow.raw.seen.length;
      final third = await RawReader.connect(proxy.port);
      third.send(['GET ${last.uri.path} HTTP/1.1', 'Host: 127.0.0.1']);
      await third.head();
      third.leave();
      expect(slow.raw.seen[before].named('range'), isEmpty);
    });

    test('is not known for what the proxy does not serve, nor while it cannot '
        'be reached', () async {
      RemoteSource at(String address, {String? interceptor}) => RemoteSource(
        uri: Uri.parse(address),
        mediaType: MediaType.progressive,
        interceptorHandle: interceptor,
      );
      expect(
        await gateway.measure(at('http://127.0.0.1:1/film.mp4'), at: 0),
        isNull,
      );
      expect(await gateway.measure(at('file:///film.mp4'), at: 0), isNull);
      expect(
        await gateway.measure(
          at('https://a.test/film.mp4', interceptor: 'h'),
          at: 0,
        ),
        isNull,
      );
      expect(proxy.debugStarts, 0);
      // An address on no interface of this machine (TEST-NET-1, RFC 5737).
      final cold = LocalProxyService(bindAddress: InternetAddress('192.0.2.1'));
      addTearDown(cold.shutdown);
      expect(
        await LocalProxyGateway(proxy: cold)
            .measure(at('https://a.test/film.mp4'), at: 0),
        isNull,
      );
    });
  });
}
