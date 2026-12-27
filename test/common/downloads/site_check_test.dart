import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show StreamResult;
import 'package:sky_downloads/sky_downloads.dart'
    show Asker, EngineLimits, StreamWish;
import 'package:sky_downloads/testing.dart';
import 'package:sky_extensions/sky_extensions.dart' show CallScope;
import 'package:skystream/common/downloads/download_check.dart';
import 'package:skystream/common/downloads/site_check.dart';
import 'package:skystream/common/downloads/title_downloads.dart'
    show DownloadProblem;
import 'package:skystream/core/services/local_proxy_service.dart'
    show LocalProxyService;

import 'support/download_bench.dart' show BenchSites;

/// A site that says nothing is waited for this long.
const _quiet = Duration(milliseconds: 300);

void main() {
  late FilmServer server;
  late FilmServer secure;
  late BenchSites sites;
  late CallScope scope;
  late bool isOnline;
  final film = SeedFilm(1, 300000);

  setUp(() async {
    server = await FilmServer.start();
    secure = await FilmServer.start(isSecure: true);
    sites = BenchSites();
    scope = CallScope();
    isOnline = true;
  });
  tearDown(() async {
    await server.close();
    await secure.close();
  });

  SiteCheck check({
    Duration answerWithin = const Duration(seconds: 30),
    Duration solveLimit = const Duration(minutes: 2),
    StreamWish choice = const StreamWish(),
  }) {
    final asker = Asker(
      HttpClient(context: FilmServer.trust())..autoUncompress = false,
      limits: EngineLimits(answerWithin: answerWithin),
    );
    addTearDown(asker.close);
    return SiteCheck(
      asker: asker,
      sites: sites,
      isOnline: () async => isOnline,
      choice: () async => choice,
      solveLimit: solveLimit,
    );
  }

  StreamResult linkTo(Object address, {Map<String, String>? headers}) =>
      StreamResult(
        url: '$address',
        source: 'Sample',
        providerName: 'sample.provider.alpha',
        headers: headers,
      );

  /// What the check says of what [steps] serve, over https unless [plain].
  Future<(DownloadProblem?, int?)> says(
    List<ServerStep> steps, {
    bool plain = false,
    bool inCompany = false,
    Duration answerWithin = const Duration(seconds: 30),
  }) async {
    final from = plain ? server : secure;
    from.at('/film', steps);
    final LinkAnswer(:problem, :bytes) = await check(answerWithin: answerWithin)
        .ask(linkTo(from.address('/film')), inCompany: inCompany, scope: scope);
    return (problem, bytes);
  }

  group('what the site answers', () {
    test('a film can be saved, and has the size that the site says', () async {
      expect(await says([SendFilm(film)]), (null, 300000));
      expect(await says([SendFilm(film, ranges: false)]), (null, 300000));
      expect(await says([SendFilm(film, ranges: false, saysSize: false)]), (
        null,
        null,
      ));
    });

    test('it is asked as a film is, never with HEAD, and once', () async {
      await says([SendFilm(film)]);
      final asked = secure.requestsAt('/film').single;
      expect(asked.method, 'GET');
      expect(asked.from, 0);
    });

    test('only the beginning is read', () async {
      final long = SeedFilm(2, 200 << 20);
      expect(await says([SendFilm(long)]), (null, 200 << 20));
      final asked = secure.requestsAt('/film').single;
      await asked.over;
      expect(asked.sent, lessThan(20 << 20));
    });

    test(
      'a refusal, a page and one that is gone: the link has expired',
      () async {
        const expired = (DownloadProblem.linkExpired, null);
        expect(await says(const [SendStatus(403)]), expired);
        expect(await says(const [SendStatus(404)]), expired);
        expect(await says(const [SendText.page()]), expired);
        expect(
          await says([
            SendText(
              '<!doctype html><html></html>${' ' * 2000}',
              type: 'video/mp4',
            ),
          ]),
          expired,
          reason: 'a page that calls itself a film',
        );
      },
    );

    test('a refusal while another film of the site runs says nothing of the '
        'link', () async {
      expect(await says(const [SendStatus(403)], inCompany: true), (
        DownloadProblem.siteBusy,
        null,
      ));
    });

    test('429 and 5xx: the site is busy', () async {
      for (final status in [429, 500, 503]) {
        expect(await says([SendStatus(status)]), (
          DownloadProblem.siteBusy,
          null,
        ), reason: '$status');
      }
    });

    test('a film behind a redirect can be saved', () async {
      secure.at('/there', [SendFilm(film)]);
      expect(await says([SendElsewhere('${secure.address('/there')}')]), (
        null,
        300000,
      ));
    });
  });

  group('no answer', () {
    test('with the internet there, the link has expired', () async {
      const expired = (DownloadProblem.linkExpired, null);
      expect(await says(const [HangsUp()]), expired);
      expect(await says(const [SaysNothing()], answerWithin: _quiet), expired);
      expect(await says(const [SendText.page()], plain: true), expired);
    });

    test('without it, that is what is wrong', () async {
      isOnline = false;
      const offline = (DownloadProblem.noNetwork, null);
      expect(await says(const [HangsUp()]), offline);
      expect(await says(const [SaysNothing()], answerWithin: _quiet), offline);
      expect(
        await says(const [SendText.page()], plain: true),
        offline,
        reason: "a hotel's sign-in",
      );
      final gone = server.address('/film');
      await server.close();
      expect(
        await check().ask(linkTo(gone), inCompany: false, scope: scope),
        const LinkAnswer(problem: DownloadProblem.noNetwork),
      );
    });
  });

  test('what the link itself says is said without asking anybody', () async {
    secure.at('/film.mpd', [SendFilm(film)]);
    for (final address in [
      secure.address('/film.mpd'),
      'magnet:?xt=urn:btih:0',
      'ftp://films.invalid/a.mkv',
      '',
    ]) {
      expect(
        await check().ask(linkTo(address), inCompany: false, scope: scope),
        const LinkAnswer(problem: DownloadProblem.unsupported),
      );
    }
    expect(secure.requestsAt('/film.mpd'), isEmpty);
  });

  group('a stream', () {
    const unsupported = LinkAnswer(problem: DownloadProblem.unsupported);

    Future<LinkAnswer> of(
      Object address, {
      StreamWish choice = const StreamWish(),
      int? room,
    }) =>
        check(choice: choice)
            .ask(linkTo(address), inCompany: false, room: room, scope: scope);

    /// Serves [text] as the list of a link.
    Future<LinkAnswer> saysOf(String text) {
      secure.at('/list', [
        SendText(text, type: 'application/vnd.apple.mpegurl'),
      ]);
      return of(secure.address('/list'));
    }

    test('can be saved, and is about as large as its list says', () async {
      SmallStream(count: 6).serve(secure);
      // 400,000 bits a second, for 2.4 seconds.
      expect(
        await of(secure.address('/s/main.m3u8')),
        const LinkAnswer(bytes: 120000, isStream: true),
      );
      expect(
        secure.requests.where((it) => it.path.endsWith('.ts')),
        isEmpty,
        reason: 'only lists are read',
      );
    });

    test('whose list says nothing of that: as three of its parts '
        'do', () async {
      final stream = SmallStream(count: 7)..serve(secure);
      final answer = await of(secure.address('/s/picture.m3u8'));
      final three = [for (var k = 2; k < 5; k++) stream.sent(k).length];
      final all = three.reduce((a, b) => a + b) * 7 ~/ 3;
      expect(answer.isStream, isTrue);
      expect(answer.bytes, closeTo(all, 2));
      final asked = secure.requests.where((it) => it.path.endsWith('.ts'));
      expect(
        asked.map((it) => it.path),
        unorderedEquals(['/s/p2.ts', '/s/p3.ts', '/s/p4.ts']),
      );
    });

    test('all in one file: as the list says', () async {
      final stream = SmallStream(inOneFile: true)..serve(secure);
      final size = [
        for (var k = 0; k < stream.count; k++) stream.sent(k).length,
      ].reduce((a, b) => a + b);
      expect(
        await of(secure.address('/s/picture.m3u8')),
        LinkAnswer(bytes: size, isStream: true),
      );
    });

    test("whose parts don't say how large they are can be saved all the "
        'same', () async {
      SmallStream().serve(secure);
      for (var k = 0; k < 6; k++) {
        secure.at('/s/p$k.ts', const [SendStatus(503)]);
      }
      expect(
        await of(secure.address('/s/picture.m3u8')),
        const LinkAnswer(isStream: true),
      );
    });

    test('the size is that of what will be saved', () async {
      SmallStream().serve(secure);
      secure.at('/two', [
        const SendText(
          '#EXTM3U\n'
          '#EXT-X-STREAM-INF:BANDWIDTH=800000,RESOLUTION=1920x1080\n'
          's/picture.m3u8\n'
          '#EXT-X-STREAM-INF:BANDWIDTH=80000,RESOLUTION=640x360\n'
          's/picture.m3u8\n',
        ),
      ]);
      Future<int?> size(int? atMost, {int? room}) async => (await of(
        secure.address('/two'),
        choice: StreamWish(atMost: atMost),
        room: room,
      )).bytes;
      expect(await size(null), 240000);
      expect(await size(480), 24000);
      expect(await size(null, room: 240000), 240000);
      expect(await size(null, room: 239999), 24000);
    });

    test('of one part that is a film is that film, with its size', () async {
      secure.at('/film', [SendFilm(film)]);
      expect(
        await saysOf(
          '#EXTM3U\n#EXTINF:900,\n${secure.address('/film')}\n'
          '#EXT-X-ENDLIST\n',
        ),
        const LinkAnswer(bytes: 300000),
      );
      secure.at('/film', const [SendStatus(404)]);
      expect(
        await of(secure.address('/list')),
        const LinkAnswer(problem: DownloadProblem.linkExpired),
      );
    });

    test("that is live, locked by a licence, or isn't one after all can't be "
        'saved', () async {
      const part = '#EXTINF:4,\na.ts\n';
      for (final text in [
        '#EXTM3U\n$part$part',
        '#EXTM3U\n#EXT-X-KEY:METHOD=SAMPLE-AES,URI="skd://a"\n$part$part'
            '#EXT-X-ENDLIST\n',
        '#EXTM3U\n#EXT-X-ENDLIST\n',
        '<MPD></MPD>',
      ]) {
        final answer = await saysOf(text);
        expect(answer, unsupported, reason: text);
      }
    });

    test('whose lists are gone: the link has expired', () async {
      SmallStream().serve(secure);
      secure.at('/s/picture.m3u8', const [SendStatus(403)]);
      expect(
        await of(secure.address('/s/main.m3u8')),
        const LinkAnswer(problem: DownloadProblem.linkExpired),
      );
      secure.at('/s/picture.m3u8', const [SendStatus(503)]);
      expect(
        await of(secure.address('/s/main.m3u8')),
        const LinkAnswer(problem: DownloadProblem.siteBusy),
      );
    });

    test('ends at once when nobody waits any more', () async {
      SmallStream().serve(secure);
      secure.at('/s/picture.m3u8', const [SaysNothing()]);
      final answer = of(secure.address('/s/main.m3u8'));
      while (secure.requestsAt('/s/picture.m3u8').isEmpty) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      scope.cancel();
      expect(
        await answer.timeout(const Duration(seconds: 10)),
        const LinkAnswer(problem: DownloadProblem.other),
      );
    });

    group('that an extension has written', () {
      final proxy = LocalProxyService.instance;
      setUp(proxy.startServer);
      tearDown(proxy.shutdown);

      test('is read from our proxy, and its parts from their site', () async {
        final stream = SmallStream(count: 3)..serve(secure);
        final answer = await of(
          proxy.serveM3u8(stream.list(before: '${secure.address('/s/')}')),
        );
        final size = [for (var k = 0; k < 3; k++) stream.sent(k).length]
            .reduce((a, b) => a + b);
        expect(answer.isStream, isTrue);
        expect(answer.bytes, closeTo(size, 2));
        expect(secure.requests.map((it) => it.path), isNot(contains('.m3u8')));
      });

      test("that names nothing on the web can't be saved", () async {
        expect(await of(proxy.serveM3u8('#EXTM3U\n')), unsupported);
        expect(await of(proxy.serveM3u8(SmallStream().list())), unsupported);
      });
    });
  });

  group('a link that is only looked at', () {
    Future<LinkAnswer> look(String path) => check(answerWithin: _quiet).ask(
      linkTo(secure.address(path)),
      inCompany: false,
      quietly: true,
      scope: scope,
    );

    test('a site that says nothing is busy, whether the internet is there or '
        'not', () async {
      for (final step in const [HangsUp(), SaysNothing()]) {
        for (final online in [true, false]) {
          isOnline = online;
          secure.at('/film', [step]);
          expect(
            await look('/film'),
            const LinkAnswer(problem: DownloadProblem.siteBusy),
          );
        }
      }
    });

    test('a refusal speaks against it', () async {
      secure.at('/film', const [SendStatus(404)]);
      expect(
        await look('/film'),
        const LinkAnswer(problem: DownloadProblem.linkExpired),
      );
    });

    test("a stream's parts are asked for one after the other", () async {
      SmallStream(count: 7).serve(secure);
      expect((await look('/s/picture.m3u8')).bytes, isNotNull);
      final parts = secure.requests.where((it) => it.path.endsWith('.ts'));
      expect(parts.map((it) => it.path), ['/s/p2.ts', '/s/p3.ts', '/s/p4.ts']);
    });
  });

  group('a bot check', () {
    final guarded = [SendText.botCheck(), SendFilm(film)];
    const host = '127.0.0.1';

    test('one that was passed before is no hurdle: its cookies go along, and '
        'those that the link brought are left out', () async {
      sites.cookies[host] = {'cf_clearance': 'passed'};
      secure.at('/film', guarded);
      final answer = await check().ask(
        linkTo(
          secure.address('/film'),
          headers: {
            'Cookie': 'cf_clearance=old; own=1',
            'Referer': 'https://a/',
          },
        ),
        inCompany: false,
        scope: scope,
      );
      expect(answer, const LinkAnswer(bytes: 300000));
      final asked = secure.requestsAt('/film').single.headers;
      expect(
        asked['cookie'],
        allOf(contains('cf_clearance=passed'), contains('own=1')),
      );
      expect(asked['cookie'], isNot(contains('old')));
      expect(asked['referer'], 'https://a/');
      expect(sites.solved, isEmpty);
    });

    test('a new one is solved, and the site asked again', () async {
      sites.onSolve = (_) async => {'cf_clearance': 'passed'};
      expect(await says(guarded), (null, 300000));
      expect(sites.solved, [host]);
      expect(secure.requestsAt('/film'), hasLength(2));
    });

    test(
      "one that can't be solved, or comes again, refuses the link",
      () async {
        const expired = (DownloadProblem.linkExpired, null);
        expect(await says(guarded), expired);
        sites.onSolve = (_) async => {'cf_clearance': 'wrong'};
        expect(await says(guarded), expired);
        expect(sites.solved, [host, host], reason: 'once for each check');
      },
    );

    test('is not tried while a link is only looked at, and says so', () async {
      sites.onSolve = (_) async => {'cf_clearance': 'passed'};
      secure
        ..at('/film', guarded)
        ..at('/guarded.m3u8', [SendText.botCheck()])
        ..at('/list.m3u8', const [
          SendText(
            '#EXTM3U\n#EXT-X-STREAM-INF:BANDWIDTH=800000\nguarded.m3u8\n',
            type: 'application/vnd.apple.mpegurl',
          ),
        ]);
      for (final path in ['/film', '/list.m3u8']) {
        expect(
          await check().ask(
            linkTo(secure.address(path)),
            inCompany: false,
            quietly: true,
            scope: scope,
          ),
          isA<LinkAnswer>()
              .having((it) => it.wantsCheck, 'wantsCheck', isTrue)
              .having((it) => it.problem, 'problem', isNull),
          reason: path,
        );
      }
      expect(sites.solved, isEmpty);
    });

    test('a solver that fails or never ends refuses the link too', () async {
      const expired = LinkAnswer(problem: DownloadProblem.linkExpired);
      secure.at('/film', guarded);
      final link = linkTo(secure.address('/film'));
      sites.onSolve = (_) async => throw StateError('no browser');
      expect(await check().ask(link, inCompany: false, scope: scope), expired);
      sites.onSolve = (_) => Completer<Map<String, String>?>().future;
      expect(
        await check(solveLimit: _quiet)
            .ask(link, inCompany: false, scope: scope),
        expired,
      );
    });
  });

  group('a check that is cancelled ends at once', () {
    /// Cancels as soon as [when] ends, and says whether the check ended by it.
    Future<void> endsAfter(Future<void> when, Future<Object?> answer) async {
      await when;
      scope.cancel();
      expect(
        await answer.timeout(const Duration(seconds: 10)),
        const LinkAnswer(problem: DownloadProblem.other),
      );
    }

    test('while the site says nothing', () async {
      secure.at('/film', const [SaysNothing()]);
      final answer = check().ask(
        linkTo(secure.address('/film')),
        inCompany: false,
        scope: scope,
      );
      await endsAfter(() async {
        while (secure.requestsAt('/film').isEmpty) {
          await Future<void>.delayed(const Duration(milliseconds: 5));
        }
      }(), answer);
      await secure.requestsAt('/film').single.over;
    });

    test('while its bot check is being solved', () async {
      final begun = Completer<void>();
      sites.onSolve = (_) {
        begun.complete();
        return Completer<Map<String, String>?>().future;
      };
      secure.at('/film', [SendText.botCheck()]);
      final answer = check().ask(
        linkTo(secure.address('/film')),
        inCompany: false,
        scope: scope,
      );
      await endsAfter(begun.future, answer);
      expect(secure.requestsAt('/film'), hasLength(1));
    });
  });

  group('isInternetThere', () {
    Dio dioWhere(Future<int> Function(Uri address) answers) =>
        Dio()..httpClientAdapter = _Answers(answers);

    test('any answer of one of the two is enough, a refusal too', () async {
      final asked = <String>[];
      final isThere = await isInternetThere(
        dioWhere((address) async {
          asked.add(address.host);
          if (address.host.contains('github')) return 403;
          throw const SocketException('blocked');
        }),
      );
      expect(isThere, isTrue);
      expect(asked, unorderedEquals(['api.themoviedb.org', 'api.github.com']));
    });

    test('one that answers is enough while the other hangs', () async {
      expect(
        await isInternetThere(
          dioWhere(
            (address) => address.host.contains('github')
                ? Completer<int>().future
                : Future.value(401),
          ),
        ),
        isTrue,
      );
    });

    test('without an answer it is away, at once or after a while', () async {
      expect(
        await isInternetThere(
          dioWhere((_) async => throw const SocketException('no route')),
        ),
        isFalse,
      );
      expect(
        await isInternetThere(
          dioWhere((_) => Completer<int>().future),
          within: _quiet,
        ),
        isFalse,
      );
    });
  });
}

/// Answers each request with a status, or not at all.
class _Answers implements HttpClientAdapter {
  _Answers(this._answers);
  final Future<int> Function(Uri address) _answers;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async => ResponseBody.fromString('', await _answers(options.uri));

  @override
  void close({bool force = false}) {}
}
