import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:sky_downloads/testing.dart';
import 'package:sky_net/sky_net.dart'
    show ChallengeTriage, triageChallengeHeaders;
import 'package:test/test.dart';

/// An answer as somebody who asked got it.
typedef Got = ({
  int status,
  HttpHeaders headers,
  List<int> bytes,

  /// Whether it ended before it said it would.
  bool isCut,
});

void main() {
  late FilmServer server;
  late HttpClient client;
  final film = SeedFilm(1, 300000);

  setUp(() async {
    server = await FilmServer.start();
    client = HttpClient(context: FilmServer.trust())..autoUncompress = false;
  });
  tearDown(() async {
    client.close(force: true);
    await server.close();
  });

  Future<HttpClientResponse> ask(
    Uri address, {
    String? range,
    Map<String, String> headers = const {},
    bool follow = false,
  }) async {
    final request = await client.getUrl(address);
    request.followRedirects = follow;
    if (range != null) request.headers.set('range', 'bytes=$range');
    headers.forEach(request.headers.set);
    return request.close();
  }

  Future<Got> get(
    String path, {
    String? range,
    Map<String, String> headers = const {},
  }) async {
    final answer = await ask(
      server.address(path),
      range: range,
      headers: headers,
    );
    final bytes = <int>[];
    var isCut = false;
    try {
      await answer.forEach(bytes.addAll);
    } on HttpException {
      isCut = true;
    }
    return (
      status: answer.statusCode,
      headers: answer.headers,
      bytes: bytes,
      isCut: isCut,
    );
  }

  test('serves a film, whole and in stretches, and keeps what it was '
      'asked', () async {
    server.at('/film', [SendFilm(film, mark: '"a"')]);
    final whole = await get(
      '/film',
      headers: {'Referer': 'https://a.example/'},
    );
    expect((whole.status, whole.isCut), (200, false));
    expect(whole.bytes, film.bytes(0));
    expect(whole.headers.value('content-length'), '300000');
    expect(whole.headers.value('accept-ranges'), 'bytes');
    expect(whole.headers.value('etag'), '"a"');

    final part = await get('/film', range: '1000-1999');
    expect((part.status, part.bytes.length), (206, 1000));
    expect(film.firstWrong(1000, part.bytes), isNull);
    expect(part.headers.value('content-range'), 'bytes 1000-1999/300000');
    final rest = await get('/film', range: '299990-');
    expect(rest.bytes, film.bytes(299990));

    final behind = await get('/film', range: '300000-');
    expect(behind.status, 416);
    expect(behind.bytes, isEmpty);
    expect(behind.headers.value('content-range'), 'bytes */300000');
    expect((await get('/other')).status, 404);

    expect(
      [
        for (final it in server.requestsAt('/film'))
          (it.number, it.from, it.to),
      ],
      [(0, null, null), (1, 1000, 2000), (2, 299990, null), (3, 300000, null)],
    );
    expect(server.requests, hasLength(5));
    expect(server.requests.first.headers['referer'], 'https://a.example/');
    expect(server.requests.first.status, 200);
    expect(server.requests.first.at.difference(DateTime.now()).inMinutes, 0);
    await server.requests[1].over;
    expect(server.requests[1].sent, 1000);
  });

  test('can give no stretches, no size, no place, or another place', () async {
    server
      ..at('/whole', [SendFilm(film, ranges: false)])
      ..at('/sizeless', [SendFilm(film, saysSize: false)])
      ..at('/placeless', [SendFilm(film, saysPlace: false)])
      ..at('/elsewhere', [SendFilm(film, shift: -500)]);
    final whole = await get('/whole', range: '1000-');
    expect((whole.status, whole.bytes.length), (200, film.size));
    expect(whole.headers.value('accept-ranges'), isNull);

    final sizeless = await get('/sizeless');
    expect(sizeless.isCut, isFalse);
    expect(sizeless.bytes, film.bytes(0));
    expect(sizeless.headers.value('content-length'), isNull);
    final stretch = await get('/sizeless', range: '1000-1009');
    expect(stretch.headers.value('content-range'), 'bytes 1000-1009/*');

    final placeless = await get('/placeless', range: '1000-');
    expect(placeless.status, 206);
    expect(placeless.headers.value('content-range'), isNull);
    final elsewhere = await get('/elsewhere', range: '1000-');
    expect(elsewhere.headers.value('content-range'), 'bytes 500-299999/300000');
    expect(film.firstWrong(500, elsewhere.bytes), isNull);
  });

  test('two marks for one film, and another film of the same size', () async {
    server
      ..at('/marks', [
        SendFilm(film, mark: '"a"', when: Asked.first()),
        SendFilm(film, mark: '"b"'),
      ])
      ..at('/films', [
        SendFilm(film, when: Asked.first()),
        SendFilm(SeedFilm(2, film.size)),
      ]);
    expect((await get('/marks')).headers.value('etag'), '"a"');
    final second = await get('/marks', range: '7-');
    expect(second.headers.value('etag'), '"b"');
    expect(film.firstWrong(7, second.bytes), isNull);
    expect((await get('/films')).bytes, film.bytes(0));
    final other = await get('/films', range: '5000-');
    expect(other.headers.value('content-range'), 'bytes 5000-299999/300000');
    expect(film.firstWrong(5000, other.bytes), isNotNull);
  });

  test('a short clip in place of the film, for each way of asking', () async {
    final clip = SeedFilm(9, 1000);
    server
      ..at('/ranges', [SendFilm(clip)])
      ..at('/whole', [SendFilm(clip, ranges: false)]);
    expect((await get('/ranges')).bytes, clip.bytes(0));
    final within = await get('/ranges', range: '500-');
    expect(within.headers.value('content-range'), 'bytes 500-999/1000');
    final behind = await get('/ranges', range: '200000-');
    expect(behind.status, 416);
    expect(behind.headers.value('content-range'), 'bytes */1000');
    final whole = await get('/whole', range: '200000-');
    expect((whole.status, whole.bytes.length), (200, 1000));
  });

  test('cuts the line in the middle of the film, or every so often', () async {
    server
      ..at('/middle', [SendFilm(film, cutAt: 150000)])
      ..at('/often', [SendFilm(film, cutAfter: 70000)])
      ..at('/sizeless', [SendFilm(film, cutAfter: 70000, saysSize: false)]);
    final middle = await get('/middle');
    expect(middle.isCut, isTrue);
    expect(middle.bytes, film.bytes(0, 150000));
    // Whoever goes on from there gets the rest.
    final rest = await get('/middle', range: '150000-');
    expect(rest.isCut, isFalse);
    expect(rest.bytes, film.bytes(150000));

    var at = 0;
    var cuts = 0;
    while (at < film.size) {
      final next = await get('/often', range: '$at-');
      expect(film.firstWrong(at, next.bytes), isNull);
      if (next.isCut) cuts++;
      at += next.bytes.length;
    }
    expect(cuts, 4);
    // Without a size nobody can tell.
    final sizeless = await get('/sizeless');
    expect((sizeless.isCut, sizeless.bytes.length), (false, 70000));
  });

  test('refuses with a page: at once, after a while, a second connection, a '
      'second film', () async {
    const refusal = SendText.page(status: 403);
    server
      ..at('/at-once', [refusal])
      ..at('/later', [SendFilm(film, when: Asked.first(2)), refusal])
      ..at('/alone', [
        const SendText.page(status: 403, when: Asked.inCompany),
        SendFilm(film),
      ])
      ..at('/one-film', [
        const SendText.page(status: 403, when: Asked.withAnotherFilm),
        SendFilm(film),
      ]);
    final page = await get('/at-once');
    expect(page.status, 403);
    expect(page.headers.contentType!.mimeType, 'text/html');
    expect(utf8.decode(page.bytes), startsWith('<!doctype html>'));
    expect(
      [for (var i = 0; i < 3; i++) (await get('/later')).status],
      [200, 200, 403],
    );

    // Held open by a test's hand.
    final valve = Valve();
    server.at('/held', [SendFilm(film, valve: valve.next)]);
    final held = await ask(server.address('/held'));
    expect((await get('/one-film')).status, 403);
    server.at('/alone', [
      const SendText.page(status: 403, when: Asked.inCompany),
      SendFilm(film, valve: valve.next),
    ]);
    // Another film doesn't matter there, only a second connection.
    final first = await ask(server.address('/alone'));
    expect(first.statusCode, 200);
    expect((await get('/alone')).status, 403);
    valve.open();
    await first.drain<void>();
    await held.drain<void>();
    await Future.wait([for (final it in server.requests) it.over]);
    expect((await get('/alone')).status, 200);
    expect((await get('/one-film')).status, 200);
  });

  test('a bot check, until its cookie comes', () async {
    server.at('/film', [SendText.botCheck(), SendFilm(film)]);
    final check = await get('/film');
    expect(check.status, 403);
    expect(
      triageChallengeHeaders(check.status, check.headers.value),
      ChallengeTriage.challenge,
    );
    final passed = await get(
      '/film',
      headers: {'Cookie': 'a=b; cf_clearance=passed'},
    );
    expect(passed.status, 200);
  });

  test('is busy, and says for how long', () async {
    server.at('/film', [
      SendStatus(429, retryAfter: '120', when: Asked.first()),
      SendStatus(503, when: Asked.first(2)),
      SendFilm(film),
    ]);
    final busy = await get('/film');
    expect((busy.status, busy.headers.value('retry-after')), (429, '120'));
    final later = await get('/film');
    expect((later.status, later.headers.value('retry-after')), (503, null));
    expect((await get('/film')).status, 200);
  });

  test('wants its headers', () async {
    server.at('/film', [
      SendStatus(403, when: Asked.without('Referer', 'a.example')),
      SendFilm(film),
    ]);
    expect((await get('/film')).status, 403);
    expect(
      (await get('/film', headers: {'Referer': 'https://b.example/'})).status,
      403,
    );
    expect(
      (await get('/film', headers: {'Referer': 'https://a.example/'})).status,
      200,
    );
  });

  test('sends elsewhere: to another host, and to a file', () async {
    server
      ..at('/away', [
        SendElsewhere('${server.address('/film', onAnotherHost: true)}'),
      ])
      ..at('/file', [const SendElsewhere('file:///etc/passwd', status: 307)])
      ..at('/film', [SendFilm(film)]);
    final hop = await get('/away');
    final to = Uri.parse(hop.headers.value('location')!);
    expect((hop.status, to.host), (302, 'localhost'));
    expect(to.host, isNot(server.address('/film').host));
    final there = await ask(server.address('/away'), follow: true);
    expect(await there.expand((it) => it).toList(), film.bytes(0));
    final file = await get('/file');
    expect(
      (file.status, file.headers.value('location')),
      (307, 'file:///etc/passwd'),
    );
  });

  test(
    'a page or a playlist in place of a film, over http and https',
    () async {
      final secure = await FilmServer.start(isSecure: true);
      addTearDown(secure.close);
      for (final (site, scheme) in [(server, 'http'), (secure, 'https')]) {
        site
          ..at('/page', [const SendText.page()])
          ..at('/list', [const SendText.playlist()])
          ..at('/film', [SendFilm(film)]);
        final page = await ask(site.address('/page'));
        expect(site.address('/page').scheme, scheme);
        expect(
          (page.statusCode, page.headers.contentType!.mimeType),
          (200, 'text/html'),
        );
        final list = await ask(site.address('/list'));
        expect(
          await list.transform(utf8.decoder).join(),
          startsWith('#EXTM3U'),
        );
        final whole = await ask(site.address('/film', onAnotherHost: true));
        expect(await whole.expand((it) => it).toList(), film.bytes(0));
      }
      // Nobody trusts it who wasn't told to.
      final stranger = HttpClient();
      addTearDown(() => stranger.close(force: true));
      await expectLater(
        stranger.getUrl(secure.address('/film')),
        throwsA(isA<HandshakeException>()),
      );
    },
  );

  test('never answers, or hangs up at once', () async {
    server
      ..at('/silent', [const SaysNothing()])
      ..at('/hangs-up', [const HangsUp()]);
    await expectLater(get('/hangs-up'), throwsA(isA<HttpException>()));
    var answered = false;
    final silent = ask(server.address('/silent')).then((_) => answered = true);
    // It was asked, and others are served meanwhile.
    while (server.requestsAt('/silent').isEmpty) {
      await pumpEventQueue();
    }
    expect((await get('/none')).status, 404);
    expect(answered, isFalse);
    expect(server.requestsAt('/silent').single.isOver, isFalse);
    final ended = expectLater(silent, throwsA(isA<Exception>()));
    await server.close();
    await ended;
  });

  test('sends a byte a minute, by the hand of the test', () async {
    final valve = Valve();
    server.at('/film', [SendFilm(film, stretch: 1, valve: valve.next)]);
    final answer = await ask(server.address('/film'));
    final bytes = StreamIterator(answer.expand((it) => it));
    for (var i = 0; i < 3; i++) {
      valve.let();
      expect(await bytes.moveNext(), isTrue);
      expect(bytes.current, film.byteAt(i));
    }
    expect(server.requests.single.sent, 3);
    expect(server.requests.single.isOver, isFalse);
    // Whoever leaves is noticed, although nothing is sent.
    await bytes.cancel();
    client.close(force: true);
    await server.requests.single.over;
  });

  test('listens on this device only', () async {
    expect(InternetAddress(server.address('/').host).isLoopback, isTrue);
    final others = [
      for (final card in await NetworkInterface.list())
        for (final address in card.addresses)
          if (address.type == InternetAddressType.IPv4) address,
    ];
    for (final address in others) {
      await expectLater(
        Socket.connect(
          address,
          server.address('/').port,
          timeout: const Duration(seconds: 5),
        ),
        throwsA(isA<SocketException>()),
      );
    }
  });
}
