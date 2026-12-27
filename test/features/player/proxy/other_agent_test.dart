// A server that refuses a source for the name the player gives itself: it is
// asked once more under another name, and never oftener than that.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:clock/clock.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_net/sky_net.dart' show kDefaultBrowserUserAgent;
import 'package:skystream/features/player/data/proxy/other_agent.dart';
import 'package:skystream/features/player/data/proxy/proxy_addresses.dart';
import 'package:skystream/features/player/data/proxy/proxy_server.dart';
import 'package:skystream/features/player/data/proxy/proxy_session.dart';
import 'package:skystream/features/player/data/proxy/server_habit.dart';
import 'package:skystream/features/player/data/proxy/several_reads.dart';
import 'package:skystream/features/player/data/proxy/single_reads.dart';
import 'package:skystream/features/player/data/proxy/speed_trial.dart'
    show tryHeader;
import 'package:skystream/features/player/data/proxy/upstream.dart'
    show OneAtATime, Replaced;
import 'package:skystream/features/player/domain/written_uri.dart';

import 'film_origin.dart';
import 'origin.dart' show addressesIn, fetch;
import 'raw_origin.dart';
import 'raw_reader.dart';

final _token = 'a' * 32;

const _browser = kDefaultBrowserUserAgent;
const _ffmpeg = 'Lavf/61.7.100';

bool _isBrowser(String agent) => agent.contains('Mozilla/');

String _playlist(List<String> addresses) => [
  '#EXTM3U',
  for (final address in addresses) ...['#EXTINF:6,', address],
  '',
].join('\n');

/// More than a key's 16 bytes, and no playlist.
const _film = 'bytes of the film, and more of them';

/// A server that looks at who asks.
final class _Picky {
  _Picky(this.raw);

  final RawOrigin raw;

  String url(String path) => raw.url(path);

  /// As the proxy counts it.
  String get server => SeveralReads.serverOf(Uri.parse(url('/')));

  /// The names that [path] was asked under, in order; without one those of
  /// all requests.
  List<String> agents([String? path]) => [
    for (final request in raw.seen)
      if (path == null || request.target == path) _agentOf(request),
  ];
}

String _agentOf(RawRequest request) =>
    request.named('user-agent').single.substring('user-agent: '.length);

void main() {
  late ProxyServer proxy;

  /// What the proxy has said of servers' names, in order, and what holds by
  /// that.
  final found = <(String, ServerHabit, bool)>[];
  final habits = <String, Set<ServerHabit>>{};
  var hadBoth = false;
  tearDown(() => expect(hadBoth, isFalse));

  Future<void> start({
    PieceRules pieces = const PieceRules(),
    RefusalRules refusals = const RefusalRules(),
  }) async {
    found.clear();
    habits.clear();
    proxy = ProxyServer(token: _token, pieces: pieces, refusals: refusals)
      ..onHabit = (server, habit, {required isSo}) {
        if (!ServerHabit.ofNames.contains(habit)) return;
        found.add((server, habit, isSo));
        final has = habits[server] ??= {};
        isSo ? has.add(habit) : has.remove(habit);
        if (has.length > 1) hadBoth = true;
      };
    addTearDown(proxy.close);
    await proxy.bind();
  }

  /// What asks each server once: nothing goes out again for being refused beside
  /// other requests.
  const once = RefusalRules(again: []);

  setUp(start);

  /// A server that lets in whom [lets] says, and has what [has] says at each
  /// path: [_film] without it. [status] is its refusal. What [instead] answers by
  /// itself it says so of.
  Future<_Picky> serve(
    bool Function(String agent) lets, {
    String Function(String path)? has,
    int status = 403,
    FutureOr<bool> Function(RawRequest request)? instead,
  }) async {
    final raw = await RawOrigin.start((request) async {
      if (await instead?.call(request) ?? false) return;
      if (!lets(_agentOf(request))) {
        final why = 'not ${_agentOf(request)}';
        return request.answer([
          'HTTP/1.1 $status No',
          'X-Why: ${request.target}',
          'Content-Length: ${why.length}',
        ], why);
      }
      final body = has?.call(request.target) ?? _film;
      request.answer([
        'HTTP/1.1 200 OK',
        'Content-Length: ${body.length}',
      ], body);
    });
    addTearDown(raw.close);
    return _Picky(raw);
  }

  /// A session for [source], and its address.
  String inSession(
    String source, {
    Map<String, String> headers = const {},
    Map<Uri, Map<String, String>> subtitles = const {},
    Set<(String, String)> httpsOnly = const {},
    String? id,
    String? asks,
    KnownNames? names,
  }) {
    final session = id ?? newSessionId();
    proxy.openSession(
      ProxySessionSpec(
        source: parseAsWritten(source)!,
        headers: headers,
        subtitleHeaders: subtitles,
        httpsOnly: httpsOnly,
      ),
      id: session,
      names: names,
    );
    return sessionAddress(
      port: proxy.port,
      token: _token,
      sessionId: session,
      upstream: parseAsWritten(asks ?? source)!,
    );
  }

  /// A plugin's address for [source].
  String ofPlugin(
    String source, {
    Map<String, String> headers = const {},
    List<String> clearance = const [],
  }) => facadeAddress(
    port: proxy.port,
    token: _token,
    target: source,
    headers: headers,
    clearanceCookies: clearance,
  );

  /// Plays the playlist at [address]: asks for it, and for all that it names.
  /// The status of each answer.
  Future<List<int>> play(String address) async {
    final got = await fetch(address);
    return [
      got.status,
      if (got.body.startsWith('#EXTM3U'))
        for (final child in addressesIn(got.body)) ...await play('$child'),
    ];
  }

  for (final (route, through) in [
    (
      'a session',
      (String url, {Map<String, String> headers = const {}}) =>
          inSession(url, headers: headers),
    ),
    (
      "a plugin's address",
      (String url, {Map<String, String> headers = const {}}) =>
          ofPlugin(url, headers: headers),
    ),
  ]) {
    group(route, () {
      test('a server that refuses browsers is asked again as one of '
          "ffmpeg's players, and the player hears the film alone", () async {
        for (final status in [403, 428]) {
          final server = await serve(
            (agent) => !_isBrowser(agent),
            status: status,
          );
          final got = await fetch(through(server.url('/a.mp4')));
          expect((got.status, got.body), (200, _film));
          expect(server.agents(), [_browser, _ffmpeg], reason: '$status');
        }
      });

      test('one that refuses all but browsers is asked again as a '
          'browser', () async {
        final server = await serve(_isBrowser);
        final got = await fetch(
          through(server.url('/a.mp4'), headers: const {'User-Agent': 'TV/1'}),
        );
        expect((got.status, got.body), (200, _film));
        expect(server.agents(), ['TV/1', _browser]);
      });

      test('nothing but the name is another', () async {
        final server = await serve((agent) => !_isBrowser(agent));
        await fetch(
          through(
            server.url('/a.mp4'),
            headers: const {
              'X-CuSTom': 'yes',
              'USER-Agent': 'Mozilla/5.0 (TV)',
              'Referer': 'https://site.test/w',
            },
          ),
          headers: const {'Range': 'bytes=5-'},
        );
        final [first, second] = [
          for (final seen in server.raw.seen) seen.lines,
        ];
        expect(second, [
          for (final line in first)
            line.replaceFirst('Mozilla/5.0 (TV)', _ffmpeg),
        ]);
        expect(second, contains(endsWith(': bytes=5-')));
      });

      test('the connection of the refusal has ended by then', () async {
        final hadGone = <bool>[];
        var gone = false;
        final server = await serve(
          (agent) => !_isBrowser(agent),
          instead: (request) async {
            // What ended before this request may be heard of a moment after it.
            await Future<void>.delayed(const Duration(milliseconds: 20));
            hadGone.add(gone);
            unawaited(request.gone.whenComplete(() => gone = true));
            return false;
          },
        );
        expect((await fetch(through(server.url('/a.mp4')))).status, 200);
        expect(hadGone, [false, true]);
        expect(server.raw.connections, 2);
      });

      test('it is asked that way at once from then on, for the playlist and '
          'every part, and for the next film', () async {
        final server = await serve(
          (agent) => !_isBrowser(agent),
          has: (path) =>
              path == '/index.m3u8' ? _playlist(['one.ts', 'two.ts']) : _film,
        );
        expect(await play(through(server.url('/index.m3u8'))), [200, 200, 200]);
        expect(server.agents('/index.m3u8'), [_browser, _ffmpeg]);
        expect(server.agents('/one.ts'), [_ffmpeg]);
        expect(server.agents('/two.ts'), [_ffmpeg]);

        // Another film, with headers of its own.
        final next = through(
          server.url('/next.mp4'),
          headers: const {'User-Agent': 'Mozilla/5.0 (TV)', 'X-Film': '2'},
        );
        expect((await fetch(next)).status, 200);
        expect(server.agents('/next.mp4'), [_ffmpeg]);
        // And one that has a name of the kind that is let in keeps it.
        await fetch(
          through(
            server.url('/own.mp4'),
            headers: const {'User-Agent': 'TV/1'},
          ),
        );
        expect(server.agents('/own.mp4'), ['TV/1']);
      });

      test('when both names are refused the player hears the first refusal as '
          'it was, and the source is never tried again', () async {
        final server = await serve((_) => false);
        final address = through(server.url('/a.mp4'));
        final got = await fetch(address);
        expect(got.status, 403);
        expect(got.body, 'not $_browser');
        expect(got.headers.value('x-why'), '/a.mp4');
        expect(got.headers.contentLength, got.body.length);
        expect(server.agents(), [_browser, _ffmpeg]);

        expect((await fetch(address)).status, 403);
        expect((await fetch(address)).status, 403);
        expect(server.agents(), [_browser, _ffmpeg, _browser, _browser]);
      });

      test('another answer than a film to the other name leaves the player '
          'with the refusal', () async {
        for (final second in ['404 Gone', '500 Oh', '302 Found', 'nothing']) {
          final server = await serve(
            (agent) => !_isBrowser(agent),
            instead: (request) {
              if (_isBrowser(_agentOf(request))) return false;
              second == 'nothing'
                  ? request.hangUp()
                  : request.answer(['HTTP/1.1 $second', 'Content-Length: 0']);
              return true;
            },
          );
          final got = await fetch(through(server.url('/a.mp4')));
          expect((got.status, got.body), (403, 'not $_browser'));
        }
      });

      test(
        'nor is a web page a film, whatever its status: nothing is remembered '
        'of the server',
        () async {
          const page = '<!DOCTYPE html><html><body>Not for you</body></html>';
          for (final type in ['text/html; charset=utf-8', null]) {
            found.clear();
            final server = await serve(
              (agent) => !_isBrowser(agent),
              instead: (request) {
                if (_isBrowser(_agentOf(request))) return false;
                request.answer([
                  'HTTP/1.1 200 OK',
                  if (type != null) 'Content-Type: $type',
                  'Content-Length: ${page.length}',
                ], page);
                return true;
              },
            );
            final address = through(server.url('/a.mp4'));
            for (var i = 0; i < 2; i++) {
              final got = await fetch(address);
              expect((got.status, got.body), (403, 'not $_browser'));
            }
            expect(server.agents(), [_browser, _ffmpeg, _browser]);
            expect(found, isEmpty);
          }
        },
      );

      test(
        'a playlist or a key that calls itself a web page is none',
        () async {
          for (final body in [
            _playlist(['one.ts']),
            'k' * 16,
          ]) {
            final server = await serve(
              (agent) => !_isBrowser(agent),
              instead: (request) {
                if (_isBrowser(_agentOf(request))) return false;
                request.answer([
                  'HTTP/1.1 200 OK',
                  'Content-Type: text/html',
                  'Content-Length: ${body.length}',
                ], body);
                return true;
              },
            );
            final got = await fetch(through(server.url('/a')));
            expect(got.status, 200);
            expect(habits[server.server], {ServerHabit.refusesBrowsers});
          }
        },
      );

      test(
        'a refusal in the middle of the film is none of the name, nor is that '
        'of a server that comes in only then',
        () async {
          var lets = true;
          final far = await serve((_) => false);
          final server = await serve(
            (_) => lets,
            has: (path) => path == '/index.m3u8'
                ? _playlist(['one.ts', 'two.ts', far.url('/ad.ts')])
                : _film,
          );
          final playlist = await fetch(through(server.url('/index.m3u8')));
          final [one, two, ad] = addressesIn(playlist.body);
          expect((await fetch('$one')).status, 200);
          lets = false;
          expect((await fetch('$two')).status, 403);
          expect((await fetch('$ad')).status, 403);
          expect(server.agents('/two.ts'), [_browser]);
          expect(far.agents(), [_browser]);
        },
      );

      test('a server that has let the source in refuses nothing for its '
          'name', () async {
        final server = await serve(
          (_) => true,
          has: (path) => path == '/index.m3u8' ? _playlist(['one.ts']) : _film,
          instead: (request) {
            if (request.target != '/one.ts') return false;
            request.answer(['HTTP/1.1 403 No', 'Content-Length: 0']);
            return true;
          },
        );
        expect(await play(through(server.url('/index.m3u8'))), [200, 403]);
        expect(server.agents(), [_browser, _browser]);
      });

      test('the parts may lie with another server that refuses it, and their '
          'key with a third', () async {
        final keys = await serve((_) => true, has: (_) => 'k' * 16);
        final parts = await serve((agent) => !_isBrowser(agent));
        final server = await serve(
          (_) => true,
          has: (_) =>
              '#EXTM3U\n#EXT-X-KEY:METHOD=AES-128,URI="${keys.url('/key')}"\n'
              '#EXTINF:6,\n${parts.url('/one.ts')}\n'
              '#EXTINF:6,\n${parts.url('/two.ts')}\n',
        );
        expect(await play(through(server.url('/index.m3u8'))), [
          for (var i = 0; i < 4; i++) 200,
        ]);
        expect(server.agents(), [_browser]);
        expect(keys.agents(), [_browser]);
        expect(parts.agents(), [_browser, _ffmpeg, _ffmpeg]);
      });

      test('one that sends each request on to another server is asked that way '
          'from the first', () async {
        final films = [
          for (var i = 0; i < 3; i++)
            await serve((agent) => !_isBrowser(agent)),
        ];
        var asked = 0;
        final server = await serve(
          (_) => true,
          instead: (request) {
            request.answer([
              'HTTP/1.1 302 Found',
              'Location: ${films[asked++].url('/film')}',
              'Content-Length: 0',
            ]);
            return true;
          },
        );
        final address = through(server.url('/a.mp4'));
        expect((await fetch(address)).body, _film);
        expect((await fetch(address)).body, _film);
        expect(server.agents(), [_browser, _ffmpeg, _ffmpeg]);
        expect(
          [for (final film in films) film.agents()],
          [
            [_browser],
            [_ffmpeg],
            [_ffmpeg],
          ],
        );
      });

      test('of several requests at once one asks again, and the others wait '
          'for what it hears', () async {
        await proxy.close();
        await start(refusals: once);
        for (final lets in [true, false]) {
          final parts = await serve(
            (agent) => lets && !_isBrowser(agent),
            instead: (_) async {
              await Future<void>.delayed(const Duration(milliseconds: 30));
              return false;
            },
          );
          final server = await serve(
            (_) => true,
            has: (_) =>
                _playlist([for (var i = 0; i < 4; i++) parts.url('/$i.ts')]),
          );
          final playlist = await fetch(through(server.url('/index.m3u8')));
          final got = await Future.wait([
            for (final part in addressesIn(playlist.body)) fetch('$part'),
          ]);
          expect([
            for (final each in got) each.status,
          ], List.filled(4, lets ? 200 : 403));
          final agents = parts.agents();
          expect(agents.take(4), List.filled(4, _browser));
          // Those that waited know by now what lets them in.
          expect(agents.skip(4), List.filled(lets ? 4 : 1, _ffmpeg));
        }
      });

      test('a film that is read in pieces is asked for that way piece by '
          'piece', () async {
        await proxy.close();
        await start(pieces: const PieceRules(size: 1000));
        final agents = <String>[];
        final origin = await FilmOrigin.start(
          length: 10007,
          instead: (request, _) {
            agents.add(_agentOf(request));
            if (!_isBrowser(agents.last)) return false;
            request.answer(['HTTP/1.1 403 No', 'Content-Length: 0']);
            return true;
          },
        );
        addTearDown(origin.close);
        proxy.readsSlow(
          origin.uri('/'),
          const SlowWay(inPieces: true, one: 1000, need: 2600),
        );

        // It has given films under the name that is known. A refusal is none of
        // that name's: it gets the first piece's request, and the player's.
        final refused = await fetch(through('${origin.uri('/dead.mp4')}'));
        expect(refused.status, 403);
        expect(agents, [_browser, _browser]);

        agents.clear();
        proxy.knows({
          serverKeyOf(SeveralReads.serverOf(origin.uri('/'))): {
            ServerHabit.refusesBrowsers,
          },
        });
        final got = await fetch(through('${origin.uri('/a.mp4')}'));
        expect(got.status, 200);
        expect(got.bytes, filmBytes(0, 10007));
        expect(agents, everyElement(_ffmpeg));
        expect(agents.length, greaterThan(5));
      });
    });
  }

  test('films of a plugin with the same headers are asked for each by '
      'itself', () async {
    const headers = {'Referer': 'https://site.test/'};
    final far = await serve((agent) => !_isBrowser(agent));
    final dash = await serve((agent) => !_isBrowser(agent));
    final near = await serve(
      (_) => true,
      has: (path) => switch (path) {
        '/1.m3u8' => _playlist(['1.ts']),
        '/2.m3u8' => _playlist([far.url('/2.ts')]),
        '/3.mpd' => '<MPD><Period><BaseURL>3/</BaseURL></Period></MPD>',
        '/4.mpd' =>
          '<MPD><Period><BaseURL>${dash.url('/4/')}</BaseURL></Period></MPD>',
        _ => _film,
      },
    );
    String film(String path) => ofPlugin(near.url(path), headers: headers);
    // Each time the first film has shown something, and the second has not.
    expect(await play(film('/1.m3u8')), [200, 200]);
    expect(await play(film('/2.m3u8')), [200, 200]);
    expect(far.agents(), [_browser, _ffmpeg]);

    // What a DASH manifest names comes through a session that films share.
    final sessions = <String>{};
    for (final path in ['/3.mpd', '/4.mpd']) {
      final manifest = await fetch(film(path));
      final parts = RegExp('<BaseURL>([^<]+)</BaseURL>')
          .allMatches(manifest.body)
          .map((match) => match[1]!)
          .firstWhere((address) => RegExp(r'/[34]/$').hasMatch(address));
      sessions.add(parseSessionAddress(Uri.parse('${parts}a.m4s'))!.sessionId);
      expect((await fetch('${parts}a.m4s')).status, 200, reason: path);
    }
    expect(sessions, hasLength(1));
    expect(dash.agents(), [_browser, _ffmpeg]);
  });

  group('what is known of servers', () {
    test('is told of each that lets in only one kind, and taken in: they are '
        'asked under the right name at once', () async {
      final noBrowsers = await serve((agent) => !_isBrowser(agent));
      final onlyBrowsers = await serve(_isBrowser);
      const tv = {'User-Agent': 'TV/1'};
      Future<void> playAll(String film) async {
        for (final (server, headers) in [
          (noBrowsers, const <String, String>{}),
          (noBrowsers, tv),
          (onlyBrowsers, const <String, String>{}),
          (onlyBrowsers, tv),
        ]) {
          final got = await fetch(
            inSession(server.url(film), headers: headers),
          );
          expect(got.status, 200);
        }
      }

      await playAll('/1.mp4');
      expect(noBrowsers.agents(), [_browser, _ffmpeg, 'TV/1']);
      expect(onlyBrowsers.agents(), [_browser, 'TV/1', _browser]);
      expect(found, [
        (noBrowsers.server, ServerHabit.refusesBrowsers, true),
        (onlyBrowsers.server, ServerHabit.onlyBrowsers, true),
      ]);

      // Another proxy server, days later.
      final before = {
        for (final MapEntry(:key, :value) in habits.entries)
          serverKeyOf(key): {...value, ServerHabit.wantsEnds},
      };
      await proxy.close();
      await start();
      proxy.knows(before);
      await playAll('/2.mp4');
      expect(noBrowsers.agents('/2.mp4'), [_ffmpeg, 'TV/1']);
      expect(onlyBrowsers.agents('/2.mp4'), [_browser, _browser]);
      expect(found, isEmpty);
    });

    test('is forgotten when the name that it lets in is refused, also where '
        "that is the source's own", () async {
      for (final (own, known, other) in [
        ('TV/1', ServerHabit.refusesBrowsers, _browser),
        (_browser, ServerHabit.onlyBrowsers, _ffmpeg),
      ]) {
        final server = await serve((agent) => agent == other);
        found.clear();
        proxy.knows({
          serverKeyOf(server.server): {known},
        });
        final got = await fetch(
          inSession(server.url('/a.mp4'), headers: {'User-Agent': own}),
        );
        expect(got.status, 200);
        expect(server.agents(), [own, other]);
        expect(found, [
          (server.server, known, false),
          (server.server, habitAgainst(own), true),
        ]);
      }
    });
  });

  group('what the app has found out by itself is not asked again:', () {
    const engineWasRefused = (habit: null, tried: NamesTried.own);

    test('a source that the engine was refused goes out under the other name, '
        'and its server is remembered', () async {
      for (final (own, server, other) in [
        (_browser, await serve((agent) => !_isBrowser(agent)), _ffmpeg),
        ('TV/1', await serve(_isBrowser), _browser),
      ]) {
        found.clear();
        String film(String path, {KnownNames? names}) => inSession(
          server.url(path),
          headers: {'User-Agent': own},
          names: names,
        );
        final got = await fetch(film('/1.mp4', names: engineWasRefused));
        expect((got.status, got.body), (200, _film));
        expect(found, [(server.server, habitAgainst(own), true)]);
        expect((await fetch(film('/2.mp4'))).status, 200);
        expect(server.agents(), [other, other]);
      }
    });

    test(
      'where that is refused too, or gets a web page, it was asked once, and '
      'the player hears of a refusal',
      () async {
        const page = '<html><body>Not for you</body></html>';
        for (final sendsPage in [false, true]) {
          final server = await serve(
            (_) => false,
            instead: (request) {
              if (!sendsPage) return false;
              request.answer([
                'HTTP/1.1 200 OK',
                'Content-Type: text/html',
                'Content-Length: ${page.length}',
              ], page);
              return true;
            },
          );
          final got = await fetch(
            inSession(server.url('/a.mp4'), names: engineWasRefused),
          );
          expect(got.status, 403);
          expect(server.agents(), [_ffmpeg]);
          expect(found, isEmpty);
        }
      },
    );

    test(
      'nor is it where a check has tried both names: the source goes out once, '
      'under the name that was let in, or its own',
      () async {
        final refuses = await serve((_) => false);
        final got = await fetch(
          inSession(
            refuses.url('/a.mp4'),
            names: (habit: null, tried: NamesTried.both),
          ),
        );
        expect((got.status, got.body), (403, 'not $_browser'));
        expect(refuses.agents(), [_browser]);

        // The check knows better than what was seen here before.
        final server = await serve((agent) => !_isBrowser(agent));
        proxy.knows({
          serverKeyOf(server.server): {ServerHabit.onlyBrowsers},
        });
        const names = (
          habit: ServerHabit.refusesBrowsers,
          tried: NamesTried.both,
        );
        expect(
          (await fetch(inSession(server.url('/a.mp4'), names: names))).status,
          200,
        );
        expect(server.agents(), [_ffmpeg]);
      },
    );

    test('a server that is read in pieces gets two requests from it', () async {
      for (final (names, agent) in [
        (engineWasRefused, _ffmpeg),
        ((habit: null, tried: NamesTried.both), _browser),
        ((habit: null, tried: NamesTried.none), _browser),
      ]) {
        final server = await serve((_) => false);
        proxy.readsSlow(
          Uri.parse(server.url('/')),
          const SlowWay(inPieces: true, one: 1000, need: 2600),
        );
        final got = await fetch(inSession(server.url('/a.mp4'), names: names));
        expect(got.status, 403);
        expect(server.agents(), [agent, agent]);
      }
    });
  });

  group('a remembered server that refuses again', () {
    test('is asked once under the own name, and is forgotten', () async {
      var browsers = false;
      final server = await serve((agent) => _isBrowser(agent) == browsers);
      expect((await fetch(inSession(server.url('/1.mp4')))).status, 200);
      browsers = true;
      found.clear();
      expect((await fetch(inSession(server.url('/2.mp4')))).status, 200);
      expect(server.agents('/2.mp4'), [_ffmpeg, _browser]);
      expect(found, [(server.server, ServerHabit.refusesBrowsers, false)]);
      expect((await fetch(inSession(server.url('/3.mp4')))).status, 200);
      expect(server.agents('/3.mp4'), [_browser]);
    });

    test('for one dead link lets the next film in all the same, and is known '
        'again by that', () async {
      final server = await serve(
        (agent) => !_isBrowser(agent),
        instead: (request) {
          if (request.target != '/dead.mp4') return false;
          request.answer(['HTTP/1.1 403 Gone', 'Content-Length: 0']);
          return true;
        },
      );
      expect((await fetch(inSession(server.url('/1.mp4')))).status, 200);
      expect((await fetch(inSession(server.url('/dead.mp4')))).status, 403);
      expect(server.agents('/dead.mp4'), [_ffmpeg, _browser]);
      expect(habits[server.server], isEmpty);
      expect((await fetch(inSession(server.url('/2.mp4')))).status, 200);
      expect(server.agents('/2.mp4'), [_ffmpeg]);
      expect(habits[server.server], {ServerHabit.refusesBrowsers});
    });

    test('is asked no oftener than twice where that is refused too, and the '
        'first refusal is heard', () async {
      var lets = true;
      final server = await serve((agent) => lets && !_isBrowser(agent));
      expect((await fetch(inSession(server.url('/1.mp4')))).status, 200);
      lets = false;
      final got = await fetch(inSession(server.url('/2.mp4')));
      expect((got.status, got.body), (403, 'not $_ffmpeg'));
      expect(server.agents('/2.mp4'), [_ffmpeg, _browser]);
    });

    test(
      'does so for one link that is dead, and the film that plays there goes '
      'on under its name',
      () async {
        final server = await serve(
          (agent) => !_isBrowser(agent),
          instead: (request) {
            if (request.target != '/dead.mp4') return false;
            request.answer(['HTTP/1.1 403 Gone', 'Content-Length: 0']);
            return true;
          },
        );
        final film = inSession(server.url('/film.mp4'));
        expect((await fetch(film)).status, 200);
        expect((await fetch(inSession(server.url('/dead.mp4')))).status, 403);
        expect((await fetch(film)).status, 200);
        expect(server.agents('/film.mp4'), [_browser, _ffmpeg, _ffmpeg]);
      },
    );
  });

  test('a source that is opened again is known: what was tried, and that it '
      'has played', () async {
    final server = await serve((_) => false);
    final id = 's' * 32;
    for (var i = 0; i < 3; i++) {
      final address = inSession(server.url('/a.mp4'), id: id);
      expect((await fetch(address)).status, 403);
      proxy.sessions.close(id);
    }
    expect(server.agents(), [_browser, _ffmpeg, _browser, _browser]);

    var lets = true;
    final other = await serve((_) => lets);
    final played = 'p' * 32;
    expect(
      (await fetch(inSession(other.url('/a.mp4'), id: played))).status,
      200,
    );
    proxy.sessions.close(played);
    lets = false;
    expect(
      (await fetch(inSession(other.url('/a.mp4'), id: played))).status,
      403,
    );
    expect(other.agents(), [_browser, _browser]);
  });

  test('a server that refuses everybody for a while gets one request more than '
      'the sources there send, whatever their number', () async {
    var now = DateTime(2026);
    await withClock(Clock(() => now), () async {
      await start(refusals: once);
      final server = await serve((_) => false);
      Future<void> open(int film) async => expect(
        (await fetch(inSession(server.url('/$film.mp4')))).status,
        403,
      );
      await Future.wait([for (var i = 0; i < 5; i++) open(i)]);
      await open(5);
      now = now.add(const Duration(seconds: 59));
      await open(6);
      expect(server.agents().where(_isBrowser), hasLength(7));
      expect(
        server.agents().where((agent) => !_isBrowser(agent)),
        hasLength(1),
      );
      // It is over by then, and this one may be refused for its name.
      now = now.add(const Duration(seconds: 1));
      await open(7);
      expect(server.agents('/7.mp4'), [_browser, _ffmpeg]);
    });
  });

  test('with nothing else open there a server that refuses both names is asked '
      'once under each, and beside a film still only once under the '
      'other', () async {
    const rules = RefusalRules(
      again: [Duration(milliseconds: 20), Duration(milliseconds: 40)],
    );
    await proxy.close();
    await start(refusals: rules);
    final agents = <String, List<String>>{};
    final origin = await FilmOrigin.start(
      length: 40 << 20,
      each: 200000,
      instead: (request, _) {
        (agents[request.target] ??= []).add(_agentOf(request));
        if (request.target == '/film.mp4') return false;
        request.answer(['HTTP/1.1 403 No', 'Content-Length: 0']);
        return true;
      },
    );
    addTearDown(origin.close);
    final alone = inSession('${origin.uri('/alone.mp4')}');
    expect((await fetch(alone)).status, 403);
    expect(agents['/alone.mp4'], [_browser, _ffmpeg]);

    // Another server for the proxy: this one rests.
    await proxy.close();
    await start(refusals: rules);
    final film = await RawReader.connect(proxy.port);
    addTearDown(film.leave);
    final address = inSession('${origin.uri('/film.mp4')}');
    film.send([
      'GET ${address.substring(address.indexOf('/', 'http://'.length))} '
          'HTTP/1.1',
      'Host: 127.0.0.1:${proxy.port}',
    ]);
    await film.head();
    final beside = inSession('${origin.uri('/beside.mp4')}');
    expect((await fetch(beside)).status, 403);
    expect(agents['/beside.mp4'], [_browser, _browser, _browser, _ffmpeg]);
  });

  test('a trial that is refused is asked for once, and leaves the film its '
      'try', () async {
    for (final through in [inSession, ofPlugin]) {
      final server = await serve((agent) => !_isBrowser(agent));
      final film = through(server.url('/a.mp4'));
      expect((await fetch(film, headers: {tryHeader: '1'})).status, 403);
      expect((await fetch(film)).status, 200);
      expect((await fetch(film, headers: {tryHeader: '1'})).status, 200);
      expect(server.agents(), [_browser, _browser, _ffmpeg, _ffmpeg]);
    }
  });

  group('what holds only together with its name goes out under that, and '
      'once', () {
    const earned = {
      'User-Agent': 'Mozilla/5.0 (Phone)',
      'Cookie': 'sid=1; cf_clearance=good',
    };

    test('from a refusal on, and at a server that is remembered', () async {
      final server = await serve((agent) => !_isBrowser(agent));
      for (final address in [
        inSession(server.url('/1.mp4'), headers: earned),
        ofPlugin(server.url('/2.mp4'), headers: earned),
        // Its name is no check's that the app knows, but the app says so.
        inSession(
          server.url('/3.mp4'),
          headers: const {
            'User-Agent': 'Mozilla/5.0 (Phone)',
            'Cookie': 'passed=good',
          },
          httpsOnly: const {('passed', 'good')},
        ),
        ofPlugin(
          server.url('/4.mp4'),
          headers: const {'User-Agent': 'Mozilla/5.0 (Phone)'},
          clearance: const ['passed'],
        ),
      ]) {
        expect((await fetch(address)).status, 403);
      }
      expect(server.agents(), List.filled(4, 'Mozilla/5.0 (Phone)'));

      expect((await fetch(inSession(server.url('/5.mp4')))).status, 200);
      expect(
        (await fetch(inSession(server.url('/6.mp4'), headers: earned))).status,
        403,
      );
      expect(server.agents('/6.mp4'), ['Mozilla/5.0 (Phone)']);
    });

    test('but a cookie that the server sets by itself is none', () async {
      final server = await serve(
        (agent) => !_isBrowser(agent),
        instead: (request) {
          if (!_isBrowser(_agentOf(request))) return false;
          request.answer([
            'HTTP/1.1 403 No',
            'Set-Cookie: __cf_bm=x',
            'Content-Length: 0',
          ]);
          return true;
        },
      );
      final address = inSession(server.url('/a.mp4'));
      expect((await fetch(address)).status, 200);
      expect((await fetch(address)).status, 200);
      expect(server.agents(), [_browser, _ffmpeg, _ffmpeg]);
    });
  });

  test('a subtitle that is refused is asked for once, and leaves the film its '
      'try', () async {
    final server = await serve((agent) => !_isBrowser(agent));
    final film = server.url('/film.mp4'), subtitle = server.url('/en.vtt');
    final id = 's' * 32;
    String at(String url) => inSession(
      film,
      asks: url,
      id: id,
      subtitles: {parseAsWritten(subtitle)!: const {}},
    );
    expect((await fetch(at(subtitle))).status, 403);
    expect((await fetch(at(film))).status, 200);
    expect((await fetch(at(subtitle))).status, 200);
    expect(server.agents('/en.vtt'), [_browser, _ffmpeg]);
    expect(server.agents('/film.mp4'), [_browser, _ffmpeg]);
  });

  test('a refusal that says more than anybody reads is cut, and its server '
      'still asked again', () async {
    final server = await serve(
      (agent) => !_isBrowser(agent),
      instead: (request) async {
        if (!_isBrowser(_agentOf(request))) return false;
        request.send('HTTP/1.1 403 No\r\nContent-Length: 90000000\r\n\r\n');
        unawaited(request.drip(utf8.encode('x' * 50000)));
        return true;
      },
    );
    final got = await fetch(inSession(server.url('/a.mp4')));
    expect((got.status, got.body), (200, _film));
  });

  group('without a server', () {
    late OtherAgents agents;
    late List<(Uri, String, Duration)> asked;

    /// What each request gets: a status, by the address and the name.
    late int Function(Uri uri, String agent) gives;
    var time = Duration.zero;

    setUp(() {
      agents = OtherAgents();
      asked = [];
      time = Duration.zero;
    });

    /// Each request takes [takes].
    Future<int> send(
      String url, {
      AskedSource? source,
      Duration takes = Duration.zero,
    }) async {
      final request = SourceRequest(
        uri: Uri.parse(url),
        headersFor: (_) => const [('User-Agent', _browser)],
        onSetCookie: (_, _) {},
        patience: const Duration(seconds: 30),
      );
      final got = await withClock(
        Clock(() => DateTime(2026).add(time)),
        () => agents.send(
          request,
          source ?? agents.sourceOf(url),
          by: (request) async {
            final agent = request.headersFor(request.uri).single.$2;
            asked.add((request.uri, agent, request.patience));
            time += takes;
            return (
              answer: (
                response: _Answer(gives(request.uri, agent)),
                body: const Stream<List<int>>.empty(),
                finalUri: request.uri,
              ),
              head: null,
            );
          },
          hangUp: (_) async {},
        ),
      );
      return got.answer.response.statusCode;
    }

    test('200 servers are remembered, and the oldest goes', () async {
      gives = (_, agent) => _isBrowser(agent) ? 403 : 200;
      for (var i = 0; i <= 200; i++) {
        expect(await send('http://h$i.test/a'), 200);
      }
      asked.clear();
      await send('http://h1.test/b');
      expect(asked, hasLength(1));
      await send('http://h0.test/b');
      expect(asked, hasLength(3));
      // The port is another server's.
      asked.clear();
      await send('http://h1.test:81/b');
      expect(asked, hasLength(2));
    });

    test(
      'both answers together take no longer than the player waits',
      () async {
        gives = (_, agent) => _isBrowser(agent) ? 403 : 200;
        expect(
          await send('http://a.test/', takes: const Duration(seconds: 4)),
          200,
        );
        expect(asked.map((one) => one.$3), [
          const Duration(seconds: 30),
          const Duration(seconds: 7),
        ]);
        asked.clear();
        expect(
          await send(
            'http://b.test/',
            takes: const Duration(milliseconds: 10001),
          ),
          403,
        );
        expect(asked, hasLength(1));
      },
    );

    SourceRequest film() => SourceRequest(
      uri: Uri.parse('http://a.test/'),
      headersFor: (_) => const [('User-Agent', _browser)],
      onSetCookie: (_, _) {},
      patience: const Duration(seconds: 30),
    );
    SourceAnswer answer(int status, {Stream<List<int>>? body}) => (
      answer: (
        response: _Answer(status),
        body: body ?? const Stream<List<int>>.empty(),
        finalUri: Uri.parse('http://a.test/'),
      ),
      head: null,
    );

    test('also where the other name has to wait for its turn, and what comes '
        'too late is let go of', () {
      fakeAsync((time) {
        var isLetGo = false;
        final tooLate = StreamController<List<int>>(
          onCancel: () => isLetGo = true,
        );
        int? heard;
        unawaited(
          agents
              .send(
                film(),
                agents.sourceOf('a'),
                by: (request) async {
                  if (_isBrowser(request.headersFor(request.uri).single.$2)) {
                    await Future<void>.delayed(const Duration(seconds: 4));
                    return answer(403);
                  }
                  // Its turn, and then all the time that it has.
                  await Future<void>.delayed(
                    const Duration(seconds: 5) + request.patience,
                  );
                  return answer(200, body: tooLate.stream);
                },
                hangUp: (_) async {},
              )
              .then((got) => heard = got.answer.response.statusCode),
        );
        time.elapse(const Duration(milliseconds: 10999));
        expect(heard, isNull);
        time.elapse(const Duration(milliseconds: 1));
        expect(heard, 403);
        time.elapse(const Duration(seconds: 5));
        expect(isLetGo, isTrue);
      });
    });

    test("a request whose place another one of the player's has taken leaves "
        'that one its try', () async {
      const ends = [
        Replaced('Another request took its place'),
        OneAtATime(),
        null,
      ];
      for (final end in ends) {
        final got = await agents.send(
          film(),
          agents.sourceOf('a'),
          by: (request) async {
            final agent = request.headersFor(request.uri).single.$2;
            asked.add((request.uri, agent, request.patience));
            if (_isBrowser(agent)) return answer(403);
            if (end != null) throw end;
            return answer(200);
          },
          hangUp: (_) async {},
        );
        expect(
          got.answer.response.statusCode,
          end == null ? 200 : 403,
          reason: '$end',
        );
      }
      expect(asked, hasLength(6));
    });
  });
}

/// An answer's status, with nothing beside it but that it is a film.
final class _Answer implements HttpClientResponse {
  _Answer(this.statusCode);

  @override
  final int statusCode;

  @override
  HttpHeaders get headers => _OfAFilm();

  @override
  bool get persistentConnection => false;

  @override
  Object? noSuchMethod(Invocation invocation) =>
      throw UnsupportedError('${invocation.memberName}');
}

final class _OfAFilm implements HttpHeaders {
  @override
  List<String>? operator [](String name) =>
      name == HttpHeaders.contentTypeHeader ? const ['video/mp4'] : null;

  @override
  Object? noSuchMethod(Invocation invocation) =>
      throw UnsupportedError('${invocation.memberName}');
}
