// A film from a server that slows each connection, through the proxy: what the
// proxy measures there, and what a player then hears at a session's address and
// at a plugin's.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/features/player/data/proxy/interceptor_fetch.dart';
import 'package:skystream/features/player/data/proxy/proxy_addresses.dart';
import 'package:skystream/features/player/data/proxy/proxy_server.dart';
import 'package:skystream/features/player/data/proxy/proxy_session.dart';
import 'package:skystream/features/player/data/proxy/server_habit.dart';
import 'package:skystream/features/player/data/proxy/several_reads.dart';
import 'package:skystream/features/player/data/proxy/speed_trial.dart';
import 'package:skystream/features/player/domain/written_uri.dart';

import 'film_origin.dart';
import 'origin.dart';
import 'raw_origin.dart';
import 'raw_reader.dart';

final _token = 'a' * 32;

const _overSeveral = SlowWay(inPieces: true, one: 1000, need: 2600);

void main() {
  late ProxyServer proxy;

  Future<void> start({FilmTrial? trial, int steps = 1}) async {
    proxy = ProxyServer(
      token: _token,
      pieces: PieceRules(
        size: 1000,
        // On a busy computer this server starts slowly too. Its pieces are
        // counted here, so they are all of one length.
        longer: 1,
        steps: steps,
        again: const Duration(milliseconds: 20),
        patience: const Duration(milliseconds: 50),
      ),
      trial: trial,
    );
    addTearDown(proxy.close);
    await proxy.bind();
  }

  setUp(start);

  Future<FilmOrigin> serve({
    int length = 10007,
    int? each,
    int? all,
    int? most,
    FutureOr<bool> Function(RawRequest request, FilmOrigin origin)? instead,
  }) async {
    final origin = await FilmOrigin.start(
      length: length,
      each: each,
      all: all,
      most: most,
      instead: instead,
    );
    addTearDown(origin.close);
    return origin;
  }

  /// A session's address for [source].
  String inSession(
    String source, {
    Map<String, String> headers = const {},
    ProxyInterceptorRoute? interceptor,
    bool isFile = false,
  }) => sessionAddress(
    port: proxy.port,
    token: _token,
    sessionId: proxy.sessions
        .open(
          ProxySessionSpec(
            source: parseAsWritten(source)!,
            headers: headers,
            interceptor: interceptor,
            isFile: isFile,
          ),
        )
        .id,
    upstream: parseAsWritten(source)!,
  );

  /// A plugin's address for [source].
  String ofPlugin(
    String source, {
    Map<String, String> headers = const {},
    bool isFile = true,
  }) {
    final address = facadeAddress(
      port: proxy.port,
      token: _token,
      target: source,
      headers: headers,
    );
    return isFile ? address : '$address&f=1';
  }

  /// Asks for [address] on a connection of its own, as a player does.
  Future<RawReader> dial(String address, {String? range}) async {
    final reader = await RawReader.connect(proxy.port);
    addTearDown(reader.leave);
    reader.send([
      'GET ${address.substring(address.indexOf('/', 'http://'.length))} '
          'HTTP/1.1',
      'Host: 127.0.0.1:${proxy.port}',
      if (range != null) 'Range: $range',
    ]);
    return reader;
  }

  /// What [headers] say, whatever their order.
  Map<String, List<String>> said(HttpHeaders headers) {
    final all = <String, List<String>>{};
    headers.forEach((name, values) => all[name] = values);
    return all;
  }

  Future<void> until(bool Function() done) async {
    while (!done()) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
  }

  for (final (what, through) in [
    ("at a session's address", inSession),
    ("at a plugin's address", ofPlugin),
  ]) {
    group(what, () {
      test('a server that nobody has found slow hears what the player asks '
          'for, once', () async {
        final origin = await serve();
        final film = through(origin.raw.url('/film.mp4'));
        for (final range in ['bytes=0-', 'bytes=0-9000']) {
          final got = await fetch(film, headers: {'Range': range});
          expect(got.status, 206);
          expect(origin.raw.seen.removeLast().named('range'), [
            endsWith(range),
          ]);
          expect(origin.raw.seen, isEmpty);
        }
      });

      test('how the pieces of a slow one begin changes no byte of what any '
          'other hears, nor of what the player gets', () async {
        final origin = await serve();
        final heard = <List<Object>>[];
        for (final steps in [1, 4]) {
          await start(steps: steps);
          final film = through(origin.raw.url('/film.mp4'));
          for (final range in [null, 'bytes=0-', 'bytes=2503-', 'bytes=3-99']) {
            final got = await fetch(film, headers: {'Range': ?range});
            heard.add([
              [for (final request in origin.raw.seen) request.lines],
              got.status,
              got.bytes,
              // Each proxy names itself to a web page that plays here.
              '${said(got.headers)}'.replaceAll('${proxy.port}', 'port'),
            ]);
            expect(origin.raw.seen, hasLength(1));
            origin.raw.seen.clear();
          }
        }
        expect(heard.sublist(4), heard.sublist(0, 4));
      });

      test('a part of the film beside the film itself has a 429 of the '
          "proxy's own where the server takes one request at a time", () async {
        final origin = await serve(length: 40 << 20, each: 200000);
        proxy.knows({
          serverKeyOf(SeveralReads.serverOf(origin.uri('/'))): {
            ServerHabit.oneAtATime,
          },
        });
        final film = through(origin.raw.url('/film.mp4'));
        await (await dial(film, range: 'bytes=0-')).head();
        final got = await fetch(film, headers: {'Range': 'bytes=9000-9999'});
        expect(got.status, 429);
        expect(origin.asked, hasLength(1));
      });

      test('a server hears nothing of whether a trial asks', () async {
        final origin = await serve();
        final film = through(origin.raw.url('/film.mp4'));
        final got = await fetch(
          film,
          headers: {'Range': 'bytes=0-99', tryHeader: '1'},
        );
        expect(got.status, 206);
        expect(origin.raw.seen.single.named(tryHeader), isEmpty);
      });

      test('the player hears the same of a slow one as of any other, and the '
          'film is the same', () async {
        final origin = await serve();
        final film = through(origin.raw.url('/film.mp4'));
        for (final range in [null, 'bytes=0-', 'bytes=2503-', 'bytes=3-9999']) {
          final headers = {'Range': ?range};
          final before = await fetch(film, headers: headers);
          origin.asked.clear();
          proxy.readsSlow(origin.uri('/'), _overSeveral);
          final slow = await fetch(film, headers: headers);
          proxy.debugSeveral.clear();
          expect(origin.asked.length, greaterThan(6), reason: range);
          expect(slow.status, before.status, reason: range);
          expect(slow.bytes, before.bytes, reason: range);
          expect(said(slow.headers), said(before.headers), reason: range);
        }
      });

      test('a slow one that answers at once is asked for the film in steps, '
          "and for a playlist's part in whole pieces", () async {
        await start(steps: 4);
        final origin = await serve();
        proxy.readsSlow(
          origin.uri('/'),
          const SlowWay(inPieces: true, one: 1000, start: Duration.zero),
        );
        for (final (isFile, first) in [(true, 249), (false, 999)]) {
          final film = through(origin.raw.url('/film.mp4'), isFile: isFile);
          final got = await fetch(film);
          expect(got.bytes, filmBytes(0, 10007));
          expect(origin.asked.first, (0, first));
          origin.asked.clear();
        }
      });

      test('the player gets what comes, before the piece is whole', () async {
        final turn = Completer<void>();
        final origin = await serve(
          instead: (request, origin) async {
            await origin.send(request, bytes: 10);
            await turn.future;
            return true;
          },
        );
        proxy.readsSlow(origin.uri('/'), _overSeveral);
        final player = await dial(through(origin.raw.url('/film.mp4')));
        await player.head();
        await player.read(latin1.decode(filmBytes(0, 10)));
        turn.complete();
      });

      test('a playlist is rewritten, however many pieces it has', () async {
        final playlist = [
          '#EXTM3U',
          for (var part = 0; part < 200; part++) ...['#EXTINF:6,', '$part.ts'],
          '',
        ].join('\n');
        final origin = await RawOrigin.start((request) {
          final (from, last) = FilmOrigin.partOf(request)!;
          final to = (last ?? 99999) + 1;
          final body = playlist.substring(
            from,
            to > playlist.length ? playlist.length : to,
          );
          request.answer([
            'HTTP/1.1 206 Partial Content',
            'Content-Type: video/mp4',
            'Content-Range: bytes $from-${from + body.length - 1}/'
                '${playlist.length}',
            'Content-Length: ${body.length}',
          ], body);
        });
        addTearDown(origin.close);
        proxy.readsSlow(Uri.parse(origin.url('/')), _overSeveral);
        final got = await fetch(
          through(origin.url('/list')),
          headers: {'Range': 'bytes=0-'},
        );
        expect(origin.seen.length, greaterThan(2));
        expect(got.status, 200);
        expect(got.headers.value('content-range'), isNull);
        expect(got.headers.contentType?.subType, 'vnd.apple.mpegurl');
        final addresses = addressesIn(got.body);
        expect(addresses, hasLength(200));
        for (final address in addresses) {
          expect(address.port, proxy.port);
        }
      });

      test('a player who leaves ends every piece', () async {
        final origin = await serve(
          length: 60000,
          instead: (request, origin) async {
            await origin.send(request, bytes: 500);
            return true;
          },
        );
        proxy.readsSlow(origin.uri('/'), _overSeveral);
        final player = await dial(through(origin.raw.url('/film.mp4')));
        await until(() => origin.asked.length == 4);
        await player.head();
        player.leave();
        await until(() => origin.raw.open == 0);
        expect(origin.asked, hasLength(4));
        expect(proxy.debugSeveral.held, 0);
      });

      test('a source that sends no more leaves an answer that shows it, and no '
          'line in the log names it', () async {
        final lines = <String>[];
        final before = debugPrint;
        debugPrint = (message, {wrapWidth}) => lines.add(message ?? '');
        addTearDown(() => debugPrint = before);
        final origin = await serve(
          instead: (request, _) {
            if (FilmOrigin.partOf(request)!.$1 < 4000) return false;
            request.answer(['HTTP/1.1 403 Forbidden', 'Content-Length: 0']);
            return true;
          },
        );
        proxy.readsSlow(origin.uri('/'), _overSeveral);
        final player = await dial(
          through(
            origin.raw.url('/secret-path'),
            headers: const {'X-Secret': 'secret-value'},
          ),
        );
        expect(await player.head(), contains('content-length: 10007'));
        expect(latin1.encode(await player.rest()), filmBytes(0, 4000));
        await until(() => proxy.readers == 0);
        expect(lines, isNotEmpty);
        for (final line in lines) {
          expect(line, isNot(contains('secret')));
          expect(line, isNot(contains(_token)));
          expect(line, isNot(contains('127.0.0.1')));
        }
      });

      test('an Authorization goes with every piece, and not where a redirect '
          'leads', () async {
        final cdn = await serve();
        final source = await serve(
          instead: (request, _) {
            if (request.target != '/away') return false;
            request.answer([
              'HTTP/1.1 302 Found',
              'Location: ${cdn.uri('/film.mp4')}',
              'Content-Length: 0',
            ]);
            return true;
          },
        );
        proxy.readsSlow(source.uri('/'), _overSeveral);
        const headers = {'Authorization': 'made-up'};
        for (final path in ['/here', '/away']) {
          final film = through(source.raw.url(path), headers: headers);
          expect((await fetch(film)).bytes, filmBytes(0, 10007));
        }
        expect(source.raw.seen, hasLength(12));
        for (final request in source.raw.seen) {
          expect(request.named('authorization'), hasLength(1));
        }
        expect(cdn.raw.seen, hasLength(11));
        for (final request in cdn.raw.seen) {
          expect(request.named('authorization'), isEmpty);
        }
      });

      test('a server whose new connections are good enough hears what the '
          'player asks for, once', () async {
        final origin = await serve();
        proxy.readsSlow(
          origin.uri('/'),
          const SlowWay(inPieces: false, one: 5000, need: 2600),
        );
        final film = through(origin.raw.url('/film.mp4'));
        final got = await fetch(film, headers: {'Range': 'bytes=0-'});
        expect(got.bytes, filmBytes(0, 10007));
        expect(origin.asked, [(0, null)]);
      });

      test('what new connections bring is measured beside the player, near the '
          'place that plays, and nothing changes by it', () async {
        final origin = await serve(length: 3000000, each: 100000);
        final film = through(origin.raw.url('/film.mp4'));
        await (await dial(film, range: 'bytes=0-')).head();
        // It needs next to nothing, so that one connection has that at any
        // speed: this Mac may be busy.
        final found = await proxy.measure(
          Uri.parse(film),
          at: 0.4,
          lasts: const Duration(hours: 100),
        );
        expect(found!.length, 3000000);
        expect(found.one, greaterThan(0));
        expect(found.three, isNull);
        final [_, length, (from, last)] = origin.asked;
        expect(length, (0, 0));
        expect(from, inInclusiveRange(1000000, 1200000));
        expect(last, lessThan(2000000));
        // The trial's own connection is gone, and the player's is there.
        await until(() => origin.underWay == 1);
        expect(proxy.debugSeveral.knows(origin.uri('/')), isFalse);
      });
    });
  }

  group('nothing is measured', () {
    test('at a server that refuses, or has no parts to read', () async {
      for (final head in [
        ['HTTP/1.1 429 Too Many Requests', 'Content-Length: 0'],
        ['HTTP/1.1 200 OK', 'Content-Length: 4'],
      ]) {
        final origin = await serve(
          instead: (request, _) {
            request.answer(head, head.first.contains('200') ? 'film' : '');
            return true;
          },
        );
        final film = Uri.parse(inSession(origin.raw.url('/film.mp4')));
        final found = await proxy.measure(film, at: 0);
        expect(found?.wayFor(null), isNull);
        expect(found?.isFirst ?? false, head.first.contains('429'));
        expect(origin.asked, hasLength(1));
      }
    });

    test('for an address that is not of this proxy, or goes through an '
        'interceptor', () async {
      final origin = await serve(length: 3000000, each: 100000);
      final source = origin.raw.url('/film.mp4');
      final session = inSession(source);
      for (final address in [
        source,
        session.replaceFirst(_token, 'b' * 32),
        session.replaceFirst(':${proxy.port}/', ':${origin.raw.port}/'),
        ofPlugin(source).replaceFirst('t=$_token', 't=${'b' * 32}'),
        inSession(
          source,
          interceptor: ProxyInterceptorRoute(
            port: origin.raw.port,
            token: 't',
            handle: 'h',
          ),
        ),
        inlineAddress(port: proxy.port, token: _token, id: '1'),
      ]) {
        expect(await proxy.measure(Uri.parse(address), at: 0), isNull);
      }
      expect(origin.raw.seen, isEmpty);
    });

    test(
      'that nobody waits for any more ends, and the next one is another',
      () async {
        final ends = <Future<void>>[];
        final trials = <Completer<TrialResult?>>[];
        await start(
          trial: (_, {required at, lasts, within, gone}) {
            ends.add(gone!);
            trials.add(Completer());
            return trials.last.future;
          },
        );
        final film = Uri.parse(inSession('https://a.test/film.mp4'));
        final first = proxy.measure(film, at: 0);
        // Of another server.
        proxy.endTrial(Uri.parse('https://b.test/film.mp4'));
        var hasEnded = false;
        unawaited(ends.single.then((_) => hasEnded = true));
        await pumpEventQueue();
        expect(hasEnded, isFalse);
        proxy
          ..endTrial(Uri.parse('https://a.test/film.mp4'))
          ..endTrial(Uri.parse('https://a.test/film.mp4'));
        await ends.single;
        trials.single.complete(null);
        expect(await first, isNull);
        unawaited(proxy.measure(film, at: 0));
        expect(trials, hasLength(2));
        trials.last.complete(null);
      },
    );

    test('that ends after the proxy, or of a server that is read in pieces by '
        'then, and two who ask at once share one trial', () async {
      const found = TrialResult(length: 3000000, one: 1, three: 3);
      final trials = <Completer<TrialResult?>>[];
      await start(
        trial: (_, {required at, lasts, within, gone}) {
          trials.add(Completer());
          return trials.last.future;
        },
      );
      final film = Uri.parse(inSession('https://a.test/film.mp4'));
      final both = Future.wait([
        proxy.measure(film, at: 0),
        proxy.measure(film, at: 0.5),
      ]);
      expect(trials, hasLength(1));
      trials.single.complete(found);
      expect(await both, [found, found]);

      final late = proxy.measure(film, at: 0);
      expect(trials, hasLength(2));
      await proxy.close();
      trials.last.complete(found);
      expect(await late, isNull);

      await proxy.bind();
      proxy.readsSlow(Uri.parse('https://a.test/'), _overSeveral);
      final again = Uri.parse(inSession('https://a.test/film.mp4'));
      final known = await proxy.measure(again, at: 0);
      expect(trials, hasLength(2));
      expect(
        known!.wayFor(const Duration(hours: 1)),
        same(_overSeveral),
        reason: 'who asks anew hears what is known, and no "nobody can tell"',
      );
    });
  });

  test('a HEAD, and an address that says playlist, are asked for as they '
      'are', () async {
    final origin = await serve();
    proxy.readsSlow(origin.uri('/'), _overSeveral);
    await fetch(ofPlugin(origin.raw.url('/film.mp4')), method: 'HEAD');
    await fetch(ofPlugin(origin.raw.url('/film.m3u8')));
    expect(origin.raw.seen, hasLength(2));
    for (final request in origin.raw.seen) {
      expect(request.named('range'), isEmpty);
    }
  });
}
