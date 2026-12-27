import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:sky_downloads/sky_downloads.dart';
import 'package:sky_downloads/testing.dart';
import 'package:sky_net/sky_net.dart';
import 'package:test/test.dart';

import '../support/words.dart';

/// Long ones: this Mac is busy. Only what waits for a silent site takes less.
const _limits = EngineLimits();

/// The whole of what follows, or what came until the line was cut.
Future<({List<int> bytes, bool isCut})> _rest(Answered answered) async {
  final bytes = <int>[];
  try {
    while (true) {
      final piece = await answered.body!.next();
      if (piece == null) break;
      bytes.addAll(piece);
    }
    return (bytes: bytes, isCut: false);
  } on CutLine {
    return (bytes: bytes, isCut: true);
  }
}

/// What crosses to the second isolate: plain values, nothing else.
typedef _Order = ({String address, String site, Object? settings});

/// Asks in a second isolate, as the engine does. It stands out here, since a
/// closure in a test would take the test's own things along.
Future<List<Object?>> _askInAnother(_Order order) =>
    Isolate.run(() => _askThere(order));

Future<List<Object?>> _askThere(_Order order) async {
  final names = DohResolver()
    ..apply(ExecutorSettings.fromPlain(order.settings).names);
  final asker = Asker.through(names);
  try {
    final answered = await asker.ask(
      SiteLink(
        order.address,
        site: order.site,
        headers: const {'Cookie': 'cf_clearance=1; sid=2; own=3'},
        homeCookies: const {'cf_clearance', 'sid'},
      ),
      const Standing.nothing(),
    );
    final rest = answered.body == null ? null : await _rest(answered);
    return [inWords(answered.verdict), rest?.bytes.length, rest?.isCut];
  } finally {
    asker.close();
    await names.close();
  }
}

void main() {
  late FilmServer server;
  late FilmServer secure;
  late Asker asker;
  final film = SeedFilm(1, 300000);

  /// An asker that trusts the test's own certificate.
  Asker askerWith(EngineLimits limits) {
    final asker = Asker(
      HttpClient(context: FilmServer.trust())..autoUncompress = false,
      limits: limits,
    );
    addTearDown(asker.close);
    return asker;
  }

  setUp(() async {
    server = await FilmServer.start();
    secure = await FilmServer.start(isSecure: true);
    asker = askerWith(_limits);
  });
  tearDown(() async {
    await server.close();
    await secure.close();
  });

  SiteLink linkTo(
    Object address, {
    Map<String, String> headers = const {},
    Set<String> homeCookies = const {},
  }) => SiteLink(
    '$address',
    site: '127.0.0.1',
    headers: headers,
    homeCookies: homeCookies,
  );

  Future<Answered> ask(
    Object address, {
    Map<String, String> headers = const {},
    Set<String> homeCookies = const {},
    Standing standing = const Standing.nothing(),
    int from = 0,
    int? until,
  }) async {
    final answered = await asker.ask(
      linkTo(address, headers: headers, homeCookies: homeCookies),
      standing,
      from: from,
      until: until,
    );
    addTearDown(() => answered.body?.close());
    return answered;
  }

  group('what is asked for', () {
    test('the film comes whole, its first kilobyte with it', () async {
      server.at('/film', [SendFilm(film)]);
      final answered = await ask(server.address('/film'));
      expect(inWords(answered.verdict), 'the film, 300000, ranges');
      expect(answered.body!.isEndSure, isTrue);
      final (:bytes, :isCut) = await _rest(answered);
      expect((bytes.length, isCut), (300000, false));
      expect(film.firstWrong(0, bytes), isNull);
      expect(server.requests.single.headers['range'], 'bytes=0-');
      expect(answered.ledTo, isNull);
    });

    test('a stretch, to the byte', () async {
      server.at('/film', [SendFilm(film)]);
      final answered = await ask(
        server.address('/film'),
        standing: const Standing.part(size: 300000),
        from: 1000,
        until: 5000,
      );
      final verdict = answered.verdict as ToCompare;
      expect((verdict.from, verdict.until), (1000, 5000));
      expect((await _rest(answered)).bytes, film.bytes(1000, 5000));
      expect(server.requests.single.headers['range'], 'bytes=1000-4999');
    });

    test('what a site sends beyond the stretch that it named is none of the '
        'film', () async {
      server.at('/film', [
        SendFilm(
          film,
          saysPlace: false,
          headers: const {'content-range': 'bytes 1000-1099/300000'},
        ),
      ]);
      final answered = await ask(
        server.address('/film'),
        standing: const Standing.part(size: 300000),
        from: 1000,
      );
      expect((answered.verdict as ToCompare).until, 1100);
      final (:bytes, :isCut) = await _rest(answered);
      expect((bytes.length, isCut), (100, false));
      expect(bytes, film.bytes(1000, 1100));
      await server.requests.single.over;
    });

    test('a site without ranges sends all of it', () async {
      server.at('/film', [SendFilm(film, ranges: false)]);
      final answered = await ask(
        server.address('/film'),
        standing: const Standing.part(size: 300000),
        from: 1000,
      );
      expect(inWords(answered.verdict), 'compare from 0');
      expect((await _rest(answered)).bytes, film.bytes(0));
      expect(server.requests, hasLength(1));
    });

    test('an answer that settles nothing is asked once more, without a range '
        'or from the start', () async {
      const part = Standing.part(size: 300000);
      for (final (name, steps, expected, ranges) in [
        (
          'a 206 from behind the asked place',
          [SendFilm(film, shift: 10, when: Asked.forAStretch), SendFilm(film)],
          'compare from 0',
          ['bytes=1000-', null],
        ),
        (
          'a 206 without a place',
          [
            SendFilm(film, saysPlace: false, when: Asked.forAStretch),
            SendFilm(film),
          ],
          'compare from 0',
          ['bytes=1000-', null],
        ),
        (
          'a 416',
          [const SendStatus(416, when: Asked.forAStretch), SendFilm(film)],
          'compare from 0',
          ['bytes=1000-', null],
        ),
        (
          'a 416 each time',
          [const SendStatus(416)],
          'again: notUnderstood',
          ['bytes=1000-', null],
        ),
        (
          'a 206 of another film',
          [SendFilm(SeedFilm(2, 400000))],
          'another film, 400000, ranges',
          ['bytes=1000-', 'bytes=0-'],
        ),
      ]) {
        final address = server.address('/$name');
        server.at(address.path, steps);
        final answered = await ask(address, standing: part, from: 1000);
        expect(inWords(answered.verdict), expected, reason: name);
        expect(
          [
            for (final request in server.requestsAt(address.path))
              request.headers['range'],
          ],
          ranges,
          reason: name,
        );
      }
    });

    test('nothing is given up for an error page that is served as a file, with '
        'stretches and a size', () async {
      final page = utf8.encode(
        '<!doctype html><title>Gone</title>'.padRight(2000),
      );
      server.at('/film', [SendFilm(SeedFilm(1, 2000, head: page))]);
      for (final justChosen in [true, false]) {
        final answered = await ask(
          server.address('/film'),
          standing: Standing.part(size: 300000, justChosen: justChosen),
          from: 100000,
        );
        // Over http it could be a hotel's.
        expect(
          inWords(answered.verdict),
          justChosen ? 'again: signIn' : 'refused',
        );
        expect(answered.body, isNull);
      }
    });
  });

  group('how it is asked', () {
    test("with the link's headers, but for what the engine says itself, and "
        "with the browser's name", () async {
      server.at('/film', [SendFilm(film)]);
      await ask(
        server.address('/film'),
        headers: {
          'Referer': 'https://films.example/a',
          'X-Own': 'a, b',
          'cookie': 'a=1; b="2"',
          'Range': 'bytes=5-9',
          'host': 'films.example',
          'accept-encoding': 'gzip, br',
          'If-Range': '"a"',
          'Connection': 'upgrade',
          'X-Empty': ' ',
          'X-Name': 'फ़िल्म',
          'X-Break': 'a\r\nX-Evil: 1',
        },
      );
      expect(server.requests.single.headers, {
        'host': '127.0.0.1:${server.address('/').port}',
        'referer': 'https://films.example/a',
        'x-own': 'a, b',
        'cookie': 'a=1; b="2"',
        'user-agent': kDefaultBrowserUserAgent,
        'accept': '*/*',
        'accept-encoding': 'identity',
        'range': 'bytes=0-',
      });
      await ask(
        server.address('/film'),
        headers: {'user-agent': 'A TV', 'Accept': 'video/*'},
      );
      expect(server.requests.last.headers['user-agent'], 'A TV');
      expect(server.requests.last.headers['accept'], 'video/*');
    });

    test('at a redirect to another site Authorization stays at home, and '
        'cookies go along', () async {
      final here = server.address('/film');
      final there = server.address('/there', onAnotherHost: true);
      server
        ..at('/film', const [SendElsewhere('/still-here', status: 301)])
        ..at('/still-here', [SendElsewhere('$there', status: 307)])
        ..at('/there', [SendElsewhere('${server.address('/back')}')])
        ..at('/back', [SendFilm(film)]);
      final answered = await ask(
        here,
        headers: {
          'Authorization': 'Bearer 1',
          'Cookie': 'own=1; cf_clearance=2',
          'Referer': 'https://films.example/',
        },
      );
      expect(answered.verdict, isA<TheFilm>());
      expect(answered.ledTo!.headers, isNot(contains('Authorization')));
      expect(answered.ledTo!.headers, isNot(contains('Range')));
      final seen = {
        for (final request in server.requests) request.path: request.headers,
      };
      expect(
        {for (final it in seen.entries) it.key: it.value['authorization']},
        // Not even when the way leads back.
        {
          '/film': 'Bearer 1',
          '/still-here': 'Bearer 1',
          '/there': null,
          '/back': null,
        },
      );
      for (final headers in seen.values) {
        // They are the link's own, so they are treated like its other headers.
        expect(headers['cookie'], 'own=1; cf_clearance=2');
        expect(headers['referer'], 'https://films.example/');
        expect(headers['user-agent'], kDefaultBrowserUserAgent);
        expect(headers['range'], 'bytes=0-');
      }
    });

    test("the cookies of the app's own browser stay on their site, a sign-in "
        "as a bot check's, and never go from https to http", () async {
      Future<List<String?>> cookies(FilmServer from, Uri to) async {
        from.at('/film', [SendElsewhere('$to')]);
        for (final it in [server, secure]) {
          it.at('/there', [SendFilm(film)]);
        }
        final answered = await ask(
          from.address('/film'),
          headers: {'Cookie': 'sid=1; cf_clearance=2; own=3'},
          homeCookies: {'cf_clearance', 'sid'},
        );
        final there = to.isScheme('https') ? secure : server;
        final last = there.requestsAt('/there').last.headers['cookie'];
        // Whoever fetches it without the asker is told the same.
        expect(answered.ledTo!.address, '$to');
        expect(answered.ledTo!.headers['Cookie'], last);
        return [from.requestsAt('/film').last.headers['cookie'], last];
      }

      const all = 'sid=1; cf_clearance=2; own=3';
      expect(await cookies(server, server.address('/there')), [all, all]);
      expect(
        await cookies(server, server.address('/there', onAnotherHost: true)),
        [all, 'own=3'],
      );
      expect(await cookies(server, secure.address('/there')), [all, all]);
      expect(await cookies(secure, server.address('/there')), [all, 'own=3']);
    });

    test('with nothing but such cookies, another site gets no Cookie at '
        'all', () async {
      final there = server.address('/there', onAnotherHost: true);
      server
        ..at('/film', [SendElsewhere('$there')])
        ..at('/there', [SendFilm(film)]);
      await ask(
        server.address('/film'),
        headers: {'cookie': ' sid = 1 ;cf_clearance=2;'},
        homeCookies: {'cf_clearance', 'sid'},
      );
      expect(server.requests.first.headers, contains('cookie'));
      expect(server.requests.last.path, '/there');
      expect(server.requests.last.headers, isNot(contains('cookie')));
    });

    test('what a site sets on the way comes back to it, and to no '
        'other', () async {
      final there = server.address('/there', onAnotherHost: true);
      server
        ..at('/film', [
          SendElsewhere(
            '/film',
            headers: {'set-cookie': 'pass=1; Path=/; HttpOnly'},
            when: Asked.without('cookie', 'pass=1'),
          ),
          SendElsewhere('$there'),
        ])
        ..at('/there', [SendFilm(film)]);
      final answered = await ask(
        server.address('/film'),
        headers: {'Cookie': 'own=1; pass=0'},
      );
      expect(answered.verdict, isA<TheFilm>());
      expect(
        [for (final request in server.requests) request.headers['cookie']],
        ['own=1; pass=0', 'own=1; pass=1', 'own=1; pass=0'],
      );
    });

    test('a cookie that an https address sets on the way never goes to http, '
        'and is there again for https', () async {
      secure
        ..at('/film', [
          SendElsewhere(
            '${server.address('/open')}',
            headers: {'set-cookie': 'pass=1; Path=/'},
          ),
        ])
        ..at('/there', [SendFilm(film)]);
      server.at('/open', [SendElsewhere('${secure.address('/there')}')]);
      final answered = await ask(secure.address('/film'));
      expect(answered.verdict, isA<TheFilm>());
      expect(server.requestsAt('/open').single.headers['cookie'], isNull);
      expect(secure.requestsAt('/there').single.headers['cookie'], 'pass=1');
    });

    test('who signs in by the address does so in letters, at that server '
        'alone', () async {
      server
        ..at('/film', [SendElsewhere('${server.address('/next')}')])
        ..at('/next', [
          SendElsewhere('${server.address('/there', onAnotherHost: true)}'),
        ])
        ..at('/there', [SendFilm(film)]);
      await ask(server.address('/film').replace(userInfo: 'a%40b:c'));
      final signed = 'Basic ${base64.encode(utf8.encode('a@b:c'))}';
      expect(
        [
          for (final request in server.requests)
            request.headers['authorization'],
        ],
        [signed, signed, null],
      );
    });
  });

  group('redirects', () {
    void hops(int count) {
      server.at('/0', [SendFilm(film)]);
      for (var left = 1; left <= count; left++) {
        server.at('/$left', [
          SendElsewhere(
            '${left - 1}',
            status: [301, 302, 303, 307, 308][left % 5],
          ),
        ]);
      }
    }

    test('ten are followed, and no more', () async {
      hops(11);
      expect((await ask(server.address('/10'))).verdict, isA<TheFilm>());
      expect(server.requests, hasLength(11));
      server.requests.clear();
      final eleven = await ask(server.address('/11'));
      expect(inWords(eleven.verdict), 'again: notUnderstood');
      expect(server.requests, hasLength(11));
      expect(server.requestsAt('/0'), isEmpty);
    });

    test('only to an address on the web', () async {
      for (final (index, address) in [
        'file:///etc/hosts',
        'intent://film#Intent;end',
        'ftp://127.0.0.1/film',
        'http://',
        'http://127.0.0.1:99999/film',
        'http://[/',
      ].indexed) {
        server.at('/$index', [SendElsewhere(address)]);
        final answered = await ask(server.address('/$index'));
        expect(
          inWords(answered.verdict),
          'again: notUnderstood',
          reason: address,
        );
        expect(answered.body, isNull);
      }
      expect(server.requests, hasLength(6));
      for (final address in [
        'file:///etc/hosts',
        'magnet:?xt=a',
        '',
        'http:',
      ]) {
        expect(
          inWords((await ask(address)).verdict),
          'again: notUnderstood',
          reason: address,
        );
      }
    });

    test('a page counts as the site\'s own word only when every step was '
        'https', () async {
      const page = SendText.page();
      server.at('/page', [page]);
      secure
        ..at('/page', [page])
        ..at('/film', [SendElsewhere('${secure.address('/page')}')])
        ..at('/out', [SendElsewhere('${server.address('/back')}')]);
      server.at('/back', [SendElsewhere('${secure.address('/page')}')]);
      Future<String> of(Uri address) async =>
          inWords((await ask(address)).verdict);
      expect(await of(secure.address('/film')), 'refused');
      expect(await of(secure.address('/out')), 'again: signIn');
      expect(await of(server.address('/page')), 'again: signIn');
    });
  });

  group('an answer nobody wants', () {
    test('is closed, and not read to its end', () async {
      // 5 GB each. Read to the end they would hold this test up for minutes.
      const size = 5 * 1024 * 1024 * 1024;
      final page = utf8.encode('<!doctype html>'.padRight(20 * 1024));
      server
        ..at('/page', [SendFilm(SeedFilm(1, size, head: page), ranges: false)])
        ..at('/film', [SendFilm(SeedFilm(1, size))]);
      final refused = await ask(server.address('/page'));
      expect(inWords(refused.verdict), 'again: signIn');
      expect(refused.body, isNull);
      await server.requestsAt('/page').single.over;
      expect(server.requestsAt('/page').single.sent, lessThan(size ~/ 50));

      final film = await ask(server.address('/film'));
      expect(await film.body!.next(), isNotEmpty);
      final request = server.requestsAt('/film').single;
      expect(request.isOver, isFalse);
      await film.body!.close();
      await request.over;
      expect(request.sent, lessThan(size ~/ 50));
    });

    test('a refusal whose page is cut is a refusal', () async {
      final page = SeedFilm(1, 5000, head: utf8.encode('Gone'.padRight(5000)));
      server.at('/film', [
        SendFilm(
          page,
          ranges: false,
          cutAfter: 100,
          headers: const {'server': 'cloudflare'},
        ),
      ]);
      // It is a 200, so nothing is known.
      expect(
        inWords((await ask(server.address('/film'))).verdict),
        'again: cut',
      );
      server.at('/gone', [const _CutPage(403)]);
      expect(inWords((await ask(server.address('/gone'))).verdict), 'refused');
    });
  });

  group('a bot check', () {
    test('is told, also where only its page says so, far behind its '
        'head', () async {
      server.at('/film', [SendText.botCheck(), SendFilm(film)]);
      expect((await ask(server.address('/film'))).verdict, isA<BotCheck>());
      final passed = await ask(
        server.address('/film'),
        headers: {'Cookie': 'cf_clearance=passed'},
        homeCookies: {'cf_clearance'},
      );
      expect(passed.verdict, isA<TheFilm>());

      final long = '<html><head>${'<meta name="a">' * 400}';
      server
        ..at('/unsure', [
          SendText(
            '$long<title>Just a moment...</title>',
            status: 403,
            headers: const {'server': 'cloudflare'},
          ),
        ])
        ..at('/page', [SendText('$long<script src="/.within.website/a">')]);
      for (final path in ['/unsure', '/page']) {
        expect(
          (await ask(server.address(path))).verdict,
          isA<BotCheck>(),
          reason: path,
        );
      }
    });
  });

  test('nothing is unpacked, and what comes packed is no film', () async {
    server
      ..at('/packed', [
        SendFilm(
          SeedFilm(1, 5000, head: [0x1f, 0x8b, 8, 0]),
          headers: const {'content-encoding': 'gzip'},
        ),
      ])
      ..at('/film', [
        SendFilm(film, headers: const {'content-encoding': 'gzip'}),
      ]);
    expect(
      inWords((await ask(server.address('/packed'))).verdict),
      'again: notUnderstood',
    );
    final (:bytes, :isCut) = await _rest(await ask(server.address('/film')));
    expect((film.firstWrong(0, bytes), bytes.length), (null, 300000));
    expect(isCut, isFalse);
  });

  test('one stretch after the other goes over one line', () async {
    // The film server closes each line. This one is as sites are.
    final site = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => site.close(force: true));
    final lines = <int>[];
    site.listen((request) async {
      lines.add(request.connectionInfo!.remotePort);
      final from = lines.length * 1000;
      request.response
        ..statusCode = 206
        ..headers.set('content-range', 'bytes $from-${from + 999}/300000')
        ..contentLength = 1000
        ..add(film.bytes(from, from + 1000));
      await request.response.close();
    });
    Future<void> piece(int from) async {
      final answered = await ask(
        'http://127.0.0.1:${site.port}/film',
        standing: const Standing.part(size: 300000),
        from: from,
        until: from + 1000,
      );
      expect((await _rest(answered)).bytes, film.bytes(from, from + 1000));
    }

    await piece(1000);
    await piece(2000);
    await piece(3000);
    expect(lines.toSet(), hasLength(1));
  });

  group('no answer', () {
    test('a site that nobody reaches', () async {
      final gone = await FilmServer.start();
      final address = gone.address('/film');
      await gone.close();
      final verdict = (await ask(address)).verdict;
      expect(inWords(verdict), 'again: unreachable');
    });

    test('a site that hangs up, asked once more as the player does', () async {
      server
        ..at('/always', [const HangsUp()])
        ..at('/once', [HangsUp(when: Asked.first()), SendFilm(film)]);
      expect(
        inWords((await ask(server.address('/always'))).verdict),
        'again: cut',
      );
      expect(server.requests, hasLength(2));
      expect((await ask(server.address('/once'))).verdict, isA<TheFilm>());
    });

    test('a site that never says a word, and one that stops at '
        'once', () async {
      final impatient = askerWith(
        const EngineLimits(
          answerWithin: Duration(milliseconds: 300),
          quietMost: Duration(milliseconds: 300),
        ),
      );
      final held = Completer<void>();
      addTearDown(held.complete);
      server
        ..at('/silent', [const SaysNothing()])
        ..at('/stops', [SendFilm(film, stretch: 10, valve: () => held.future)]);
      for (final path in ['/silent', '/stops']) {
        final answered = await impatient.ask(
          linkTo(server.address(path)),
          const Standing.nothing(),
        );
        expect(inWords(answered.verdict), 'again: cut', reason: path);
        // Nobody waits there any more.
        await server.requestsAt(path).single.over;
      }
    });

    test('a film that is cut says so, and one of no said length can '
        'not', () async {
      server
        ..at('/cut', [SendFilm(film, cutAfter: 100000)])
        ..at('/open', [SendFilm(film, saysSize: false, ranges: false)]);
      final cut = await _rest(await ask(server.address('/cut')));
      expect((cut.bytes.length, cut.isCut), (100000, true));
      final answered = await ask(server.address('/open'));
      expect(answered.body!.isEndSure, isFalse);
      final open = await _rest(answered);
      expect((open.bytes.length, open.isCut), (300000, false));
    });

    test('a film that comes in chunks says no length, but where it '
        'ends', () async {
      server
        ..at('/whole', [SendFilm(film, inChunks: true)])
        ..at('/cut', [SendFilm(film, inChunks: true, cutAfter: 100000)]);
      final answered = await ask(server.address('/whole'));
      expect(answered.verdict, isA<TheFilm>());
      expect(answered.body!.isEndSure, isTrue);
      final whole = await _rest(answered);
      expect(whole.bytes, film.bytes(0));
      expect(whole.isCut, isFalse);
      final cut = await _rest(await ask(server.address('/cut')));
      expect((cut.bytes.length, cut.isCut), (100000, true));
    });

    test('whoever stops it need not wait', () async {
      server.at('/silent', const [SaysNothing()]);
      final stopped = Completer<void>();
      final answering = asker.ask(
        linkTo(server.address('/silent')),
        const Standing.nothing(),
        stopped: stopped.future,
      );
      while (server.requests.isEmpty) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      stopped.complete();
      expect((await answering).verdict, isA<TryAgain>());
      await server.requests.single.over;
      // Asked for something else after that, it answers.
      server.at('/film', [SendFilm(film)]);
      expect((await ask(server.address('/film'))).verdict, isA<TheFilm>());
    });
  });

  test('the ending is by the first bytes, else by what the site says, else by '
      'the address', () async {
    final noise = SeedFilm(1, 5000, head: const [0xab, 0xab]);
    server
      ..at('/film.avi', [SendFilm(noise, type: 'application/octet-stream')])
      ..at('/typed.avi', [SendFilm(noise, type: 'video/x-matroska')])
      ..at('/named', [
        SendFilm(
          noise,
          headers: const {
            'content-disposition': 'attachment; filename="a.webm"',
          },
        ),
      ])
      ..at('/moved.flv', const [SendElsewhere('/get')])
      ..at('/get', [SendFilm(noise, type: 'application/octet-stream')]);
    Future<String> of(String path, [List<int>? first]) async =>
        (await ask(server.address(path)))
            .endingOf(first ?? noise.bytes(0, 1024));
    expect(await of('/film.avi'), '.avi');
    expect(await of('/typed.avi'), '.mkv');
    expect(await of('/named'), '.webm');
    expect(await of('/moved.flv'), '.flv');
    expect(await of('/film.avi', film.bytes(0, 1024)), '.mp4');
  });

  group('names', () {
    test("that only DNS over HTTPS knows are found, in a second isolate; the "
        "browser's own cookies reach the whole of their site, also after a "
        'detour', () async {
      final names = await NameServer.start({
        'www.films.invalid': '127.0.0.1',
        'cdn.films.invalid': '127.0.0.1',
        'evilfilms.invalid': '127.0.0.1',
      });
      addTearDown(names.close);
      Uri at(String host, String path) =>
          server.address(path).replace(host: host);
      server
        ..at('/film', [SendElsewhere('${at('cdn.films.invalid', '/cdn')}')])
        ..at('/cdn', [SendElsewhere('${at('evilfilms.invalid', '/other')}')])
        ..at('/other', [SendElsewhere('${at('www.films.invalid', '/back')}')])
        ..at('/back', [SendFilm(film)]);
      final order = (
        address: '${at('www.films.invalid', '/film')}',
        site: 'films.invalid',
        settings: ExecutorSettings(
          filmsAtOnce: 1,
          connections: 1,
          connectionsInAll: 1,
          names: DohSettings(
            enabled: true,
            provider: DohProvider.custom,
            customUrl: names.address,
          ),
        ).toPlain(),
      );
      expect(await _askInAnother(order), [
        'the film, 300000, ranges',
        300000,
        false,
      ]);
      expect(names.asked, [
        'www.films.invalid',
        'cdn.films.invalid',
        'evilfilms.invalid',
      ]);
      expect(
        [
          for (final request in server.requests)
            (request.path, request.headers['cookie']),
        ],
        const [
          ('/film', 'cf_clearance=1; sid=2; own=3'),
          ('/cdn', 'cf_clearance=1; sid=2; own=3'),
          ('/other', 'own=3'),
          // Home again. They belong there, and nobody else has seen them.
          ('/back', 'cf_clearance=1; sid=2; own=3'),
        ],
      );
    });

    test('a certificate that nobody vouches for is no site', () async {
      secure.at('/film', [SendFilm(film)]);
      final names = DohResolver()..apply(const DohSettings());
      addTearDown(names.close);
      final asker = Asker.through(names);
      addTearDown(asker.close);
      final answered = await asker.ask(
        linkTo(secure.address('/film')),
        const Standing.nothing(),
      );
      expect(inWords(answered.verdict), 'again: unreachable');
      expect(secure.requests, isEmpty);
    });
  });

  test(
    'no link, no header and no address stands in anything it says',
    () async {
      const word = 'sesame';
      final said = <String>[];
      void hears(Object? it) => said.add('$it');
      final gone = await FilmServer.start();
      final nowhere = gone.address('/$word');
      await gone.close();
      final over = server
          .address('/$word')
          .replace(query: 'token=$word', userInfo: '$word:$word');
      final impatient = askerWith(
        const EngineLimits(answerWithin: Duration(milliseconds: 300)),
      );
      final names = await NameServer.start({'blocked.invalid': '0.0.0.0'});
      addTearDown(names.close);
      final resolver = DohResolver()
        ..apply(
          DohSettings(
            enabled: true,
            provider: DohProvider.custom,
            customUrl: names.address,
          ),
        );
      addTearDown(resolver.close);
      final through = Asker.through(resolver);
      addTearDown(through.close);

      await runZonedGuarded(
        () async {
          for (final (asker, address, steps)
              in <(Asker, Uri, List<ServerStep>)>[
                (asker, over, [SendFilm(film, mark: word)]),
                (asker, over, [SendFilm(film, cutAfter: 5000)]),
                (asker, over, [const SendText('{"$word":1}', status: 403)]),
                (asker, over, [const SendElsewhere('file:///$word')]),
                (asker, over, [SendElsewhere('$nowhere')]),
                (asker, over, [const SendElsewhere('http://[$word')]),
                (asker, over, [const HangsUp()]),
                (impatient, over, [const SaysNothing()]),
                (asker, nowhere, const []),
                (through, secure.address('/$word'), const []),
                (
                  through,
                  server.address('/$word').replace(host: 'blocked.invalid'),
                  const [],
                ),
                (asker, Uri.parse('$word://$word/$word'), const []),
              ]) {
            server.at('/$word', steps);
            final link = SiteLink(
              '$address',
              site: '$word.example',
              headers: const {
                'Cookie': 'a=$word',
                'X-$word': word,
                'X-Bad': '$word\u0905',
                'X-$word \u0905': word,
              },
            );
            hears(link);
            final answered = await asker.ask(link, const Standing.nothing());
            hears(answered);
            hears(answered.verdict);
            final body = answered.body;
            if (body == null) continue;
            hears(body);
            try {
              while (await body.next() != null) {}
            } on Object catch (error) {
              hears(error);
            }
          }
          // What breaks after the answer has to come up here too.
          await Future<void>.delayed(const Duration(milliseconds: 100));
        },
        (error, stack) => hears('uncaught: $error'),
        zoneSpecification: ZoneSpecification(
          print: (_, _, _, line) => hears(line),
        ),
      );
      hears(
        const SiteAnswer(
          status: 200,
          headers: {word: word},
          first: [],
          isAllHttps: true,
        ),
      );
      expect(server.requests, isNotEmpty);
      expect(server.requests.first.headers['cookie'], 'a=$word');
      expect(said, hasLength(greaterThan(20)));
      expect(said.join('\n'), isNot(contains(word)));
      expect(said.join('\n'), isNot(contains('uncaught')));
      expect(said.join('\n'), isNot(contains('127.0.0.1')));
    },
  );
}

/// A refusal whose page is cut off behind its first words.
final class _CutPage extends ServerStep {
  const _CutPage(this.status);

  final int status;

  @override
  Future<void> answer(Answer to) async {
    to.head(status, const {'content-type': 'text/html', 'content-length': '9'});
    await to.body(utf8.encode('Go'));
  }
}
