// A session, /s/<token>/<session>/…: a source of the app's behind a prefix of
// its own, its headers on every request, its answers told apart by content.
//
// The player is a raw socket here wherever an answer's own lines count or a
// player leaves, and dart:io's client elsewhere.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_net/sky_net.dart';
import 'package:skystream/features/player/data/proxy/proxy_addresses.dart';
import 'package:skystream/features/player/data/proxy/proxy_server.dart';
import 'package:skystream/features/player/data/proxy/proxy_session.dart';
import 'package:skystream/features/player/data/proxy/several_reads.dart';
import 'package:skystream/features/player/domain/written_uri.dart';

import 'origin.dart';
import 'raw_origin.dart';
import 'raw_reader.dart';

final _token = 'a' * 32;

const _headers = {
  'Cookie': 'sid=1; t=2',
  'Origin': 'https://site.test',
  'User-Agent': 'Sky/1',
  'X-Custom': 'yes',
};

const _hls = 'application/vnd.apple.mpegurl';

/// A playlist of these addresses.
String _playlist(List<String> addresses) => [
  '#EXTM3U',
  for (final address in addresses) ...['#EXTINF:6,', address],
  '',
].join('\n');

void main() {
  late ProxyServer proxy;

  /// Starts [proxy]. It gives up a source that is silent for [patience].
  Future<void> start({Duration patience = const Duration(seconds: 30)}) async {
    proxy = ProxyServer(token: _token, upstreamIdleTimeout: patience);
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

  ProxySession open(
    String source, {
    Map<String, String> headers = _headers,
    Map<Uri, Map<String, String>> subtitleHeaders = const {},
  }) => proxy.sessions.open(
    ProxySessionSpec(
      source: parseAsWritten(source)!,
      headers: headers,
      subtitleHeaders: subtitleHeaders,
    ),
  );

  /// The address that the player opens for [url].
  String through(ProxySession session, String url) => sessionAddress(
    port: proxy.port,
    token: _token,
    sessionId: session.id,
    upstream: parseAsWritten(url)!,
  );

  /// Asks for [address] on a connection of its own, as a player does.
  Future<RawReader> dial(
    String address, {
    List<String> headers = const [],
  }) async {
    final reader = await RawReader.connect(proxy.port);
    addTearDown(reader.leave);
    reader.send([
      'GET ${address.substring(address.indexOf('/', 'http://'.length))} '
          'HTTP/1.1',
      'Host: 127.0.0.1:${proxy.port}',
      ...headers,
    ]);
    return reader;
  }

  /// Waits until [proxy] holds no player's connection.
  Future<void> letGo() async {
    while (proxy.readers > 0) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
  }

  group("a source's headers", () {
    test('go with the playlist, the key and every segment, whichever server '
        'has them', () async {
      final cdn = await serve((request, _) => answer(request, 'far'));
      final origin = await serve(
        (request, _) => request.uri.path.endsWith('.m3u8')
            ? answer(
                request,
                '#EXTM3U\n#EXT-X-KEY:METHOD=AES-128,URI="key.bin"\n'
                '#EXTINF:6,\nseg0.ts\n#EXTINF:6,\n${cdn.url('/seg1.ts')}\n',
                type: _hls,
              )
            : answer(request, 'near'),
      );
      final session = open(origin.url('/live/index.m3u8'));
      final playlist = await fetch(
        through(session, origin.url('/live/index.m3u8')),
      );
      expect(playlist.status, 200);
      expect(playlist.headers.value('content-type'), '$_hls; charset=utf-8');
      final children = addressesIn(playlist.body);
      expect(children.map((address) => '$address'), [
        through(session, origin.url('/live/key.bin')),
        through(session, origin.url('/live/seg0.ts')),
        through(session, cdn.url('/seg1.ts')),
      ]);
      expect(
        [for (final child in children) (await fetch('$child')).body],
        ['near', 'near', 'far'],
      );
      final all = [...origin.seen, ...cdn.seen];
      expect(all, hasLength(4));
      for (final seen in all) {
        expect(seen.headers['cookie'], 'sid=1; t=2', reason: seen.path);
        expect(seen.headers['origin'], 'https://site.test', reason: seen.path);
        expect(seen.headers['user-agent'], 'Sky/1', reason: seen.path);
        expect(seen.headers['x-custom'], 'yes', reason: seen.path);
      }
    });

    test('go out as the source spells them, and nothing beside them but what '
        'HTTP needs and the range the player wants', () async {
      final origin = await serveRaw(
        (request) => request.answer([
          'HTTP/1.1 206 Partial Content',
          'Content-Range: bytes 5-8/9',
          'Content-Length: 4',
        ], 'film'),
      );
      final session = open(
        origin.url('/a'),
        headers: const {
          'Referer': 'https://site.test/w',
          'X-CuSTom': 'yes',
          // This one can't be written: it alone stays behind.
          'X-Title': 'Amélie',
          'Accept-Encoding': 'gzip, br',
          'Range': 'bytes=0-1',
          'Connection': 'upgrade',
        },
      );
      final player = await dial(
        through(session, origin.url('/a')),
        headers: const [
          'User-Agent: Engine/9',
          'Cookie: engine=1',
          'Referer: http://127.0.0.1/',
          'Icy-MetaData: 1',
          'Range: bytes=5-',
          'If-Range: "1"',
        ],
      );
      expect((await player.head()).first, 'HTTP/1.1 206 Partial Content');
      expect(
        origin.seen.single.lines,
        unorderedEquals([
          'GET /a HTTP/1.1',
          'Host: 127.0.0.1:${origin.port}',
          'User-Agent: $kDefaultBrowserUserAgent',
          'Referer: https://site.test/w',
          'X-CuSTom: yes',
          'Accept-Encoding: identity',
          'Range: bytes=5-',
          'If-Range: "1"',
        ]),
      );
    });

    test('a Host is for its own server alone', () async {
      final cdn = await serve((request, _) => answer(request, 'x'));
      final origin = await serve(
        (request, _) => request.uri.path == '/index.m3u8'
            ? answer(request, _playlist(['near.ts', cdn.url('/far.ts')]))
            : answer(request, 'x'),
      );
      final session = open(
        origin.url('/index.m3u8'),
        headers: const {'Host': 'live.test'},
      );
      final playlist = await fetch(through(session, origin.url('/index.m3u8')));
      for (final child in addressesIn(playlist.body)) {
        await fetch('$child');
      }
      expect(origin.seen.map((seen) => seen.headers['host']), [
        'live.test',
        'live.test',
      ]);
      expect(cdn.seen.single.headers['host'], '127.0.0.1:${cdn.port}');
    });

    test('an Authorization stays behind when a redirect leads to another '
        'server, the others go on', () async {
      final cdn = await serve((request, _) => answer(request, 'film'));
      final origin = await serve(
        (request, _) => request.response
          ..statusCode = 302
          ..headers.set('location', cdn.url('/film')),
      );
      final session = open(
        origin.url('/a'),
        headers: const {'Authorization': 'Bearer x', 'Referer': 'https://s/'},
      );
      final got = await fetch(through(session, origin.url('/a')));
      expect(got.body, 'film');
      expect(origin.seen.single.headers['authorization'], 'Bearer x');
      expect(cdn.seen.single.headers['authorization'], isNull);
      expect(cdn.seen.single.headers['referer'], 'https://s/');
    });

    group('an Authorization, and what a manifest names', () {
      const signedIn = {'Authorization': 'Bearer x', 'Referer': 'https://s/'};

      /// The paths that [origin] was asked for, each with its Authorization.
      List<(String, String?)> asked(Origin origin) => [
        for (final seen in origin.seen)
          (seen.path, seen.headers['authorization']),
      ];

      /// Asks for the playlist at [address], and for all that it names, and
      /// what those name.
      Future<void> play(String address) async {
        final got = await fetch(address);
        if (!got.body.startsWith('#EXTM3U')) return;
        for (final child in addressesIn(got.body)) {
          await play('$child');
        }
      }

      for (final (route, enter) in [
        (
          'a session',
          (String url) => through(open(url, headers: signedIn), url),
        ),
        (
          "a plugin's address",
          (String url) => facadeAddress(
            port: proxy.port,
            token: _token,
            target: url,
            headers: signedIn,
          ),
        ),
      ]) {
        group(route, () {
          test('it goes to every server that a playlist names', () async {
            final far = await serve((request, _) => answer(request, 'x'));
            final cdn = await serve(
              (request, _) => request.uri.path == '/v.m3u8'
                  ? answer(request, _playlist(['near.ts', far.url('/far.ts')]))
                  : answer(request, 'x'),
            );
            final origin = await serve(
              (request, _) => answer(request, _playlist([cdn.url('/v.m3u8')])),
            );
            await play(enter(origin.url('/index.m3u8')));
            expect(asked(origin), [('/index.m3u8', 'Bearer x')]);
            expect(asked(cdn), [
              ('/v.m3u8', 'Bearer x'),
              ('/near.ts', 'Bearer x'),
            ]);
            expect(asked(far), [('/far.ts', 'Bearer x')]);
          });

          test('it goes to none that a playlist names which a redirect has led '
              'to another server, but to the one asked first', () async {
            late final Origin origin;
            final far = await serve((request, _) => answer(request, 'x'));
            final cdn = await serve(
              (request, _) => switch (request.uri.path) {
                '/index.m3u8' => answer(
                  request,
                  '#EXTM3U\n#EXT-X-KEY:METHOD=AES-128,URI="key.bin"\n'
                  '#EXTINF:6,\nv.m3u8\n#EXTINF:6,\n${origin.url('/home.ts')}\n',
                ),
                '/v.m3u8' => answer(
                  request,
                  _playlist(['near.ts', far.url('/far.ts')]),
                ),
                _ => answer(request, 'x'),
              },
            );
            origin = await serve(
              (request, _) => request.uri.path == '/index.m3u8'
                  ? (request.response
                      ..statusCode = 302
                      ..headers.set('location', cdn.url('/index.m3u8')))
                  : answer(request, 'x'),
            );
            await play(enter(origin.url('/index.m3u8')));
            expect(asked(origin), [
              ('/index.m3u8', 'Bearer x'),
              ('/home.ts', 'Bearer x'),
            ]);
            expect(asked(cdn), [
              ('/index.m3u8', null),
              ('/key.bin', null),
              ('/v.m3u8', null),
              ('/near.ts', null),
            ]);
            expect(asked(far), [('/far.ts', null)]);
            for (final seen in [...cdn.seen, ...far.seen]) {
              expect(seen.headers['referer'], 'https://s/', reason: seen.path);
            }
          });

          test(
            "a playlist of the source's own server speaks for it, whoever led "
            'there',
            () async {
              late final Origin origin;
              final far = await serve((request, _) => answer(request, 'x'));
              final cdn = await serve(
                (request, _) => request.uri.path == '/back'
                    ? (request.response
                        ..statusCode = 302
                        ..headers.set('location', origin.url('/v.m3u8')))
                    : answer(request, _playlist([origin.url('/v.m3u8')])),
              );
              origin = await serve(
                (request, _) => request.uri.path == '/v.m3u8'
                    ? answer(request, _playlist([far.url('/far.ts')]))
                    : (request.response
                        ..statusCode = 302
                        ..headers.set('location', cdn.url(request.uri.path))),
              );
              for (final path in ['/away.m3u8', '/back']) {
                // A plugin's addresses remember what the last one made trusted.
                await start();
                await play(enter(origin.url(path)));
                expect(asked(far), [('/far.ts', 'Bearer x')], reason: path);
                far.seen.clear();
              }
            },
          );

          test(
            'the same in DASH, where the player makes the addresses',
            () async {
              for (final away in [false, true]) {
                final cdn = await serve(
                  (request, _) => request.uri.path.endsWith('.mpd')
                      ? answer(
                          request,
                          '<MPD><Period><AdaptationSet><SegmentTemplate '
                          r'media="$Number$.m4s"/></AdaptationSet></Period></MPD>',
                        )
                      : answer(request, 'x'),
                );
                final origin = await serve(
                  (request, _) => away
                      ? (request.response
                          ..statusCode = 302
                          ..headers.set('location', cdn.url('/a/index.mpd')))
                      : answer(
                          request,
                          '<MPD><BaseURL>${cdn.url('/a/')}</BaseURL></MPD>',
                        ),
                );
                final got = await fetch(enter(origin.url('/index.mpd')));
                final base = RegExp('<BaseURL>([^<]+)')
                    .firstMatch(got.body)![1]!;
                await fetch('${base}1.m4s');
                expect(asked(cdn).last, ('/a/1.m4s', away ? null : 'Bearer x'));
              }
            },
          );

          test(
            'it goes to the server of a DASH template that names one',
            () async {
              final cdn = await serve((request, _) => answer(request, 'x'));
              final origin = await serve(
                (request, _) => answer(
                  request,
                  '<MPD><Period><AdaptationSet><SegmentTemplate '
                  'media="${cdn.url(r'/$Number%05d$.m4s')}"/></AdaptationSet>'
                  '</Period></MPD>',
                ),
              );
              final got = await fetch(enter(origin.url('/index.mpd')));
              final media = RegExp('media="([^"]+)').firstMatch(got.body)![1]!;
              await fetch(media.replaceFirst(r'$Number%05d$', '00001'));
              expect(asked(cdn), [('/00001.m4s', 'Bearer x')]);
            },
          );

          test('it goes on to every server that is trusted already', () async {
            // What each server says: `>` leads there, all else is a playlist.
            for (final (says, last) in [
              (
                {
                  'O/index.m3u8': '>C/index.m3u8',
                  'C/index.m3u8': 'C/v.m3u8',
                  'C/v.m3u8': 'O/key.bin',
                },
                'O/key.bin',
              ),
              (
                {
                  'O/index.m3u8': 'C/v.m3u8',
                  'C/v.m3u8': '>D/v.m3u8',
                  'D/v.m3u8': 'O/key.bin',
                },
                'O/key.bin',
              ),
              (
                {
                  'O/index.m3u8': 'C/a.ts O/v.m3u8',
                  'O/v.m3u8': '>C/v.m3u8',
                  'C/v.m3u8': 'C/seg.ts',
                },
                'C/seg.ts',
              ),
            ]) {
              final servers = <String, Origin>{};
              String url(String place) =>
                  servers[place[0]]!.url(place.substring(1));
              for (final name in ['O', 'C', 'D']) {
                servers[name] = await serve((request, _) {
                  final said = says['$name${request.uri.path}'];
                  if (said == null) {
                    answer(request, 'x');
                  } else if (said.startsWith('>')) {
                    request.response
                      ..statusCode = 302
                      ..headers.set('location', url(said.substring(1)));
                  } else {
                    answer(
                      request,
                      _playlist(said.split(' ').map(url).toList()),
                    );
                  }
                });
              }
              await play(enter(url('O/index.m3u8')));
              expect(asked(servers[last[0]]!).last, (
                last.substring(1),
                'Bearer x',
              ), reason: '$says');
            }
          });
        });
      }

      test("a plugin's DASH session is told of a server that is trusted since, "
          'also after 32 other streams', () async {
        final cdn = await serve(
          (request, _) => request.uri.path == '/index.mpd'
              ? answer(request, '<MPD></MPD>')
              : answer(request, 'x'),
        );
        final address = facadeAddress(
          port: proxy.port,
          token: _token,
          target: cdn.url('/index.mpd'),
          headers: signedIn,
        );
        Future<String?> segment(String manifest) async {
          final got = await fetch(manifest);
          final base = RegExp('<BaseURL>([^<]+)').firstMatch(got.body)![1]!;
          await fetch('${base}1.m4s');
          return cdn.at('/1.m4s').last.headers['authorization'];
        }

        expect(await segment('$address&n=1'), isNull);
        for (var stream = 0; stream < 32; stream++) {
          proxy.trustedFor('$stream');
        }
        expect(await segment(address), 'Bearer x');
      });

      test('it goes to none that nothing has named', () async {
        // A relative address may climb out of its server's in the session's.
        final far = await serve((request, _) => answer(request, 'x'));
        final session = open('https://a.test/index.mpd', headers: signedIn);
        await fetch(through(session, far.url('/1.m4s')));
        expect(asked(far), [('/1.m4s', null)]);
      });
    });

    test(
      'a cookie that the playlist sets joins them on the segments, and never '
      'goes to the player',
      () async {
        final origin = await serve(
          (request, _) => request.uri.path == '/index.m3u8'
              ? answer(
                  request,
                  _playlist(['seg0.ts']),
                  headers: const {'set-cookie': 'cdn=abc; Path=/'},
                )
              : answer(request, 'x'),
        );
        final session = open(origin.url('/index.m3u8'));
        final playlist = await fetch(
          through(session, origin.url('/index.m3u8')),
        );
        expect(playlist.headers.value('set-cookie'), isNull);
        await fetch('${addressesIn(playlist.body).single}');
        expect(
          origin.at('/seg0.ts').single.headers['cookie'],
          contains('cdn=abc'),
        );
        expect(
          origin.at('/seg0.ts').single.headers['cookie'],
          contains('sid=1'),
        );
        // Another stream of the same server knows nothing of it.
        final other = open(origin.url('/seg0.ts'));
        await fetch(through(other, origin.url('/seg0.ts')));
        expect(origin.seen.last.headers['cookie'], 'sid=1; t=2');
      },
    );

    test('a subtitle has its own', () async {
      final origin = await serve((request, _) => answer(request, 'WEBVTT'));
      final session = open(
        origin.url('/a.mp4'),
        subtitleHeaders: {
          Uri.parse(origin.url('/en.vtt#here')): const {
            'Referer': 'https://s/',
          },
          Uri.parse(origin.url('/de.vtt')): const {},
        },
      );
      for (final path in ['/en.vtt', '/de.vtt', '/fr.vtt']) {
        await fetch(through(session, origin.url(path)));
      }
      final [en, de, fr] = [for (final seen in origin.seen) seen.headers];
      expect(en['referer'], 'https://s/');
      for (final own in [en, de]) {
        expect(own['x-custom'], isNull);
        expect(own['cookie'], isNull);
      }
      // One that the app didn't name belongs to the film.
      expect(fr['x-custom'], 'yes');
    });
  });

  group('an address', () {
    test("goes out as the site wrote it, the film's own and a playlist's "
        'child', () async {
      const signed = '/a%2fb/%7euser/film?acl=%2f*&sig=%aB~';
      final origin = await serveRaw(
        (request) => request.answer([
          'HTTP/1.1 200 OK',
          'Content-Length: ${_playlist([signed]).length}',
        ], _playlist([signed])),
      );
      final session = open(origin.url(signed));
      final playlist = await fetch(through(session, origin.url(signed)));
      await fetch('${addressesIn(playlist.body).single}');
      expect(origin.seen.map((request) => request.target), [signed, signed]);
    });

    test("in a playlist is read from where a redirect led", () async {
      final origin = await serve(
        (request, _) => request.uri.path == '/start/index.m3u8'
            ? (request.response
                ..statusCode = 302
                ..headers.set('location', '/cdn/v1/index.m3u8?sig=1'))
            : answer(request, _playlist(['seg0.ts'])),
      );
      final session = open(origin.url('/start/index.m3u8'));
      final playlist = await fetch(
        through(session, origin.url('/start/index.m3u8')),
      );
      expect(
        '${addressesIn(playlist.body).single}',
        through(session, origin.url('/cdn/v1/seg0.ts')),
      );
    });

    test(
      'with what only the player knows comes back below the session',
      () async {
        final origin = await serve(
          (request, _) => answer(
            request,
            '#EXTM3U\n#EXT-X-DEFINE:IMPORT="key"\n#EXTINF:6,\n'
            r'seg0.ts?k={$key}'
            '\n',
          ),
        );
        final session = open(origin.url('/v/index.m3u8'));
        final playlist = await fetch(
          through(session, origin.url('/v/index.m3u8')),
        );
        final line = playlist.body.trim().split('\n').last;
        expect(line, endsWith(r'?k={$key}'));
        await fetch(line.replaceFirst(r'{$key}', '7'));
        expect(origin.at('/v/seg0.ts').single.query, 'k=7');
      },
    );

    test("of a DASH manifest's templates too", () async {
      late final Origin origin;
      origin = await serve(
        (request, _) => request.uri.path == '/v/m.mpd'
            ? answer(
                request,
                '<?xml version="1.0"?>\n<MPD type="static">'
                '<BaseURL>media/</BaseURL><Period><AdaptationSet>'
                '<SegmentTemplate initialization="${origin.url('/i/')}'
                r'$RepresentationID$.mp4" media="$RepresentationID$-$Number$.m4s"'
                '/><Representation id="720" bandwidth="1"/>'
                '</AdaptationSet></Period></MPD>',
              )
            : answer(request, 'segment'),
      );
      final session = open(origin.url('/v/m.mpd'));
      final manifest = await fetch(through(session, origin.url('/v/m.mpd')));
      expect(
        manifest.headers.value('content-type'),
        'application/dash+xml; charset=utf-8',
      );
      String said(String pattern) =>
          RegExp(pattern).firstMatch(manifest.body)![1]!;
      // What a player asks for once it has filled the templates in.
      final base = said('<BaseURL>([^<]+)</BaseURL>');
      final media = said('media="([^"]+)"')
          .replaceFirst(r'$RepresentationID$', '720')
          .replaceFirst(r'$Number$', '1');
      final start = said('initialization="([^"]+)"')
          .replaceFirst(r'$RepresentationID$', '720');
      for (final address in ['$base$media', start]) {
        expect((await fetch(address)).body, 'segment', reason: address);
      }
      for (final path in ['/v/media/720-1.m4s', '/i/720.mp4']) {
        expect(origin.at(path).single.headers['x-custom'], 'yes');
      }
    });
  });

  group('a request is refused', () {
    late Origin origin;
    late ProxySession session;
    late String good;

    setUp(() async {
      origin = await serve((request, _) => answer(request, 'x'));
      session = open(origin.url('/a.ts'));
      good = through(session, origin.url('/a.ts'));
    });

    test("without the launch's token, whether it knows a session or "
        'not', () async {
      final foreign = good.replaceFirst(_token, 'b' * 32);
      for (final address in [
        foreign,
        foreign.replaceFirst(session.id, '0' * 16),
        good.replaceFirst('/$_token/', '/'),
        'http://127.0.0.1:${proxy.port}/s/',
        'http://127.0.0.1:${proxy.port}/s/$_token/${session.id}/index.m3u8',
      ]) {
        expect((await fetch(address)).status, 403, reason: address);
      }
      expect(origin.seen, isEmpty);
    });

    test('with 410 when the session is gone or was never there', () async {
      // The digit after its last one.
      final last = int.parse(session.id[15], radix: 16);
      final next =
          '${session.id.substring(0, 15)}'
          '${((last + 1) % 16).toRadixString(16)}';
      expect((await fetch(good.replaceFirst(session.id, next))).status, 410);
      expect((await fetch(good)).status, 200);
      proxy.sessions.close(session.id);
      expect((await fetch(good)).status, 410);
      expect(origin.seen, hasLength(1));
    });

    test('when it wants anything but GET and HEAD', () async {
      expect((await fetch(good, method: 'POST')).status, 405);
      expect(origin.seen, isEmpty);
      final head = await fetch(good, method: 'HEAD');
      expect((head.status, head.headers.contentLength), (200, 1));
      expect(origin.seen.single.method, 'HEAD');
    });
  });

  group('an answer', () {
    test('that is a live playlist is fetched anew each time', () async {
      var sequence = 0;
      final origin = await serve((request, _) {
        final now = sequence++;
        answer(
          request,
          '#EXTM3U\n#EXT-X-MEDIA-SEQUENCE:$now\n#EXTINF:2,\nseg$now.ts\n',
        );
      });
      final session = open(origin.url('/index.m3u8'));
      for (var now = 0; now < 3; now++) {
        final playlist = await fetch(
          through(session, origin.url('/index.m3u8')),
        );
        expect(playlist.body, contains('SEQUENCE:$now\n'));
        expect(
          '${addressesIn(playlist.body).single}',
          through(session, origin.url('/seg$now.ts')),
        );
      }
    });

    test('is a playlist by its content, wherever it is and whatever it says it '
        'is, and nothing else is', () async {
      final bodies = {
        '/play.php': (_playlist(['a.ts']), 'text/html', true),
        '/film.mp4': ('\ufeff\n${_playlist(['a.ts'])}', 'video/mp4', true),
        '/index.m3u8': ('#notes\nno playlist\n', _hls, false),
        '/page.mpd': (
          '<html>no manifest</html>',
          'application/dash+xml',
          false,
        ),
      };
      final origin = await serve((request, _) {
        final (body, type, _) = bodies[request.uri.path]!;
        answer(request, body, type: type);
      });
      for (final MapEntry(key: path, value: (body, type, isOne))
          in bodies.entries) {
        final session = open(origin.url(path));
        final got = await fetch(through(session, origin.url(path)));
        if (isOne) {
          expect(got.body, contains(through(session, origin.url('/a.ts'))));
        } else {
          expect(got.body, body);
          expect(got.headers.value('content-type'), type);
        }
      }
      expect(proxy.stats().manifests, 2);
    });

    test('that is a piece of a film goes on as it is', () async {
      final origin = await serve(
        (request, _) => answer(
          request,
          '0123456789',
          status: 206,
          headers: const {
            'content-range': 'bytes 10-19/100',
            'accept-ranges': 'bytes',
            'etag': '"1"',
          },
        ),
      );
      final session = open(origin.url('/film.mp4'));
      final got = await fetch(
        through(session, origin.url('/film.mp4')),
        headers: const {'Range': 'bytes=10-19'},
      );
      expect((got.status, got.body), (206, '0123456789'));
      expect(got.headers.contentLength, 10);
      expect(got.headers.value('content-range'), 'bytes 10-19/100');
      expect(got.headers.value('accept-ranges'), 'bytes');
      expect(got.headers.value('etag'), '"1"');
    });

    // AVPlayer plays the last three as well.
    test('is a playlist whatever its status and its range say', () async {
      final body = _playlist(['a.ts']);
      final whole = 'bytes 0-${body.length - 1}/';
      for (final (status, range, asked) in [
        (206, '$whole${body.length}', 'bytes=0-'),
        (206, '$whole${body.length}', 'bytes=0-999'),
        (206, '$whole*', 'bytes=0-'),
        (206, '$whole*', 'bytes=0-${body.length - 1}'),
        (206, '$whole${body.length + 1}', 'bytes=0-'),
        (206, 'bytes 7-99/5000', 'bytes=7-99'),
        // A redirect that names no address.
        (302, null, null),
      ]) {
        final origin = await serve(
          (request, _) => answer(
            request,
            body,
            status: status,
            headers: {'content-range': ?range},
          ),
        );
        final session = open(origin.url('/a'));
        final got = await fetch(
          through(session, origin.url('/a')),
          headers: {'Range': ?asked},
        );
        final reason = '$status, $range for $asked';
        expect(got.status, 200, reason: reason);
        expect(got.headers.value('content-range'), isNull, reason: reason);
        expect(
          '${addressesIn(got.body).single}',
          through(session, origin.url('/a.ts')),
          reason: reason,
        );
        expect(got.headers.contentLength, got.bytes.length, reason: reason);
      }
    });

    // AVPlayer and FFmpeg play such a film directly, and only by its range.
    test('to a range in chunks keeps its range', () async {
      final origin = await serveRaw(
        (request) => request.answer([
          'HTTP/1.1 206 Partial Content',
          'Transfer-Encoding: chunked',
          if (request.target == '/whole')
            'Content-Range: bytes 0-1/2'
          else
            'Content-Range: bytes 1-1/2',
        ], '4\r\nfilm\r\n0\r\n\r\n'),
      );
      for (final (path, range) in [
        ('/whole', 'bytes 0-1/2'),
        ('/later', 'bytes 1-1/2'),
      ]) {
        final session = open(origin.url(path));
        for (final asked in ['bytes=0-', 'bytes=0-1']) {
          final got = await fetch(
            through(session, origin.url(path)),
            headers: {'Range': asked},
          );
          expect((got.status, got.body), (206, 'film'));
          expect(got.headers.value('content-range'), range);
        }
      }
    });

    test('that is packed is unpacked, but for a piece, which nobody '
        'could', () async {
      final playlist = gzip.encode(utf8.encode(_playlist(['a.ts'])));
      final film = gzip.encode(utf8.encode('film' * 1000));
      final origin = await serve((request, _) {
        const packed = {'content-encoding': 'gzip', 'accept-ranges': 'bytes'};
        switch (request.uri.path) {
          case '/index.m3u8':
            answer(request, playlist, headers: packed);
          case '/film.mp4':
            answer(request, film, headers: packed);
          case '/plain.mp4':
            answer(request, 'film', headers: packed);
          default:
            answer(
              request,
              film.sublist(5),
              status: 206,
              headers: {
                ...packed,
                'content-range': 'bytes 5-${film.length - 1}/${film.length}',
              },
            );
        }
      });
      final session = open(origin.url('/index.m3u8'));
      final list = await fetch(through(session, origin.url('/index.m3u8')));
      expect(addressesIn(list.body), hasLength(1));
      final whole = await fetch(through(session, origin.url('/film.mp4')));
      expect(whole.body, 'film' * 1000);
      for (final got in [list, whole]) {
        expect(got.headers.value('content-encoding'), isNull);
        // It would be one of the packed file.
        expect(got.headers.value('accept-ranges'), isNull);
      }
      // Its length would be that of the packed one too.
      final head = await fetch(
        through(session, origin.url('/film.mp4')),
        method: 'HEAD',
      );
      expect(head.status, 200);
      expect(head.headers.contentLength, -1);
      // A site may say it of a file that isn't.
      final plain = await fetch(through(session, origin.url('/plain.mp4')));
      expect((plain.body, plain.headers.contentLength), ('film', 4));
      expect(plain.headers.value('accept-ranges'), 'bytes');

      final piece = await fetch(through(session, origin.url('/piece')));
      expect(piece.status, 206);
      expect(piece.headers.contentLength, film.length - 5);
      expect(piece.headers.value('accept-ranges'), 'bytes');
      expect(piece.bytes, film.sublist(5));
      // A player would unpack it, and may find a playlist that nobody read.
      expect(piece.headers.value('content-encoding'), isNull);
    });

    test('goes on with its first bytes, and an error at once', () async {
      final more = Completer<void>();
      final origin = await serveRaw((request) async {
        switch (request.target) {
          case '/error':
            request.answer(['HTTP/1.1 404 Not Found', 'Content-Length: 4']);
          case '/piece':
            request.answer([
              'HTTP/1.1 206 Partial Content',
              'Content-Range: bytes 5-8/9',
              'Content-Length: 4',
            ], 'f');
          case '/film':
            request.answer(['HTTP/1.1 200 OK', 'Content-Length: 4'], 'f');
        }
        await more.future;
        request.send('film');
      });
      for (final (path, status) in [
        ('/error', '404 Not Found'),
        ('/piece', '206 Partial Content'),
        ('/film', '200 OK'),
      ]) {
        final session = open(origin.url(path));
        final player = await dial(through(session, origin.url(path)));
        expect((await player.head()).first, 'HTTP/1.1 $status');
        if (path != '/error') expect(await player.read('f'), 'f');
      }
      more.complete();
    });

    test(
      'is without what the server says of itself and of its connection, and '
      'without a header that nobody can write; and nothing is added',
      () async {
        final origin = await serveRaw(
          (request) => request.answer([
            'HTTP/1.1 200 OK',
            'Content-Length: 4',
            'Content-Type: video/mp4',
            'Content-Disposition: inline; filename="Amélie.mp4"',
            'ETag: "1"',
            'X-Site: one',
            'X-Site: two',
            'Set-Cookie: a=1',
            'Strict-Transport-Security: max-age=1',
            'Alt-Svc: h3=":443"',
            'Clear-Site-Data: "*"',
            'Refresh: 0; url=/ad',
            'Link: </ad>; rel=preload',
            'Report-To: {}',
            'NEL: {}',
            'Location: /elsewhere',
            'Access-Control-Allow-Origin: *',
            'Keep-Alive: timeout=5',
          ], 'film'),
        );
        final session = open(origin.url('/a'));
        final player = await dial(through(session, origin.url('/a')));
        expect(
          (await player.head()).map((line) => line.toLowerCase()),
          unorderedEquals([
            'http/1.1 200 ok',
            'connection: close',
            'content-length: 4',
            'content-type: video/mp4',
            'etag: "1"',
            // One line says the same as two.
            'x-site: one, two',
          ]),
        );
        expect(await player.rest(), 'film');
      },
    );

    test('with no body has none here either', () async {
      final origin = await serveRaw(
        (request) => request.answer(['HTTP/1.1 304 Not Modified', 'ETag: "1"']),
      );
      final session = open(origin.url('/a'));
      final player = await dial(through(session, origin.url('/a')));
      final head = await player.head();
      expect(head.first, 'HTTP/1.1 304 Not Modified');
      expect(head, contains('etag: "1"'));
    });

    test('that is a playlist nobody can rewrite is a 502, and a DASH manifest '
        'then goes on as it came', () async {
      final origin = await serveRaw((request) async {
        final start = switch (request.target) {
          // One address more than fits into what a rewritten one may be.
          final target when target.endsWith('/grows.m3u8') =>
            '#EXTM3U\n${'${'a' * 40}\n' * 200000}',
          // Longer than what is read of one, whatever its head may say.
          '/endless.m3u8' => '#EXTM3U\n${'#\n' * (8 << 20)}',
          // Players pass over blanks, and nobody knows what follows.
          '/blank' => ' ' * 5000,
          '/endless.mpd' => '<MPD>${' ' * (16 << 20)}',
          _ => '<MPD><Period></MPD>',
        };
        request
          ..answer(['HTTP/1.0 200 OK'], start)
          ..finish();
      });
      Future<({int status, String body})> got(String path) async {
        final session = open(origin.url(path));
        final got = await fetch(through(session, origin.url(path)));
        return (status: got.status, body: got.body);
      }

      for (final path in [
        '/${'b' * 400}/grows.m3u8',
        '/endless.m3u8',
        '/blank',
      ]) {
        expect(await got(path), (status: 502, body: ''), reason: path);
      }
      expect(await got('/broken.mpd'), (
        status: 200,
        body: '<MPD><Period></MPD>',
      ));
      final session = open(origin.url('/endless.mpd'));
      final client = HttpClient();
      addTearDown(() => client.close(force: true));
      final endless = await (await client.getUrl(
        Uri.parse(through(session, origin.url('/endless.mpd'))),
      )).close();
      expect(
        await endless.fold<int>(0, (length, piece) => length + piece.length),
        5 + (16 << 20),
      );
      expect(proxy.stats().manifests, 0);
    });

    // A steering server could tell the player to ask another host for the
    // playlist's addresses, and these hold the proxy's token.
    test('that says it holds others goes on without its type', () async {
      const inside =
          '--x\r\nContent-Type: application/vnd.apple.mpegurl\r\n\r\n'
          '#EXTM3U\n#EXT-X-DEFINE:QUERYPARAM="t"\nv.m3u8\n';
      final origin = await serve(
        (request, _) => answer(
          request,
          inside,
          status: int.parse(request.uri.path.substring(1)),
          type: 'Multipart/x-mixed-replace; boundary=x',
        ),
      );
      final session = open(origin.url('/200'));
      for (final status in [200, 206, 404]) {
        final got = await fetch(through(session, origin.url('/$status')));
        expect((got.status, got.body), (status, inside));
        expect(got.headers['content-type'], isNull, reason: '$status');
      }
    });

    test('that is a playlist takes no steering server along', () async {
      final origin = await serve(
        (request, _) => answer(
          request,
          '#EXTM3U\n'
          '#EXT-X-CONTENT-STEERING:SERVER-URI="/steer.json",PATHWAY-ID="A"\n'
          '#EXT-X-STREAM-INF:BANDWIDTH=1,PATHWAY-ID="A"\n'
          'v.m3u8\n',
        ),
      );
      final session = open(origin.url('/index.m3u8'));
      final got = await fetch(through(session, origin.url('/index.m3u8')));
      expect(got.body.split('\n'), [
        '#EXTM3U',
        '# EXT-X-CONTENT-STEERING:SERVER-URI="/steer.json",PATHWAY-ID="A"',
        '#EXT-X-STREAM-INF:BANDWIDTH=1,PATHWAY-ID="A"',
        through(session, origin.url('/v.m3u8')),
        '',
      ]);
    });
  });

  group('a source', () {
    test('that gives no answer, or breaks off in a playlist, is a '
        '502', () async {
      final origin = await serveRaw((request) {
        if (request.target == '/half') {
          request.answer([
            'HTTP/1.1 200 OK',
            'Content-Length: 99',
          ], '#EXTM3U\n#EXTINF:6,\n');
        }
        request.hangUp();
      });
      final session = open(origin.url('/half'));
      for (final url in [origin.url('/half'), 'http://127.0.0.1:1/a.ts']) {
        expect((await fetch(through(session, url))).status, 502, reason: url);
      }
      expect(proxy.stats().upstreamErrors, 2);
    });

    test('that falls silent is given up: a 502 before its first bytes, a cut '
        'after them', () async {
      await start(patience: const Duration(seconds: 1));
      final origin = await serveRaw(
        (request) => switch (request.target) {
          '/head' => null,
          '/body' => request.answer(['HTTP/1.1 200 OK', 'Content-Length: 9']),
          '/playlist' => request.answer([
            'HTTP/1.1 200 OK',
            'Content-Length: 99',
          ], '#EXTM3U\n'),
          _ => request.answer(['HTTP/1.1 200 OK', 'Content-Length: 9'], 'film'),
        },
      );
      final session = open(origin.url('/head'));
      await Future.wait([
        for (final path in ['/head', '/body', '/playlist'])
          fetch(through(session, origin.url(path)))
              .then((got) => expect(got.status, 502, reason: path)),
        dial(through(session, origin.url('/film'))).then((player) async {
          expect(await player.head(), contains('content-length: 9'));
          expect(await player.rest(), 'film');
        }),
      ]);
      for (final request in origin.seen) {
        await request.gone;
      }
      expect(proxy.stats().upstreamErrors, 4);
    });

    test('that breaks off leaves an answer that shows it', () async {
      for (final (framing, first) in [
        ('Content-Length: 9', 'first'),
        ('Transfer-Encoding: chunked', '5\r\nfirst\r\n'),
        // Only a reset is no end here.
        ('Connection: close', 'first'),
      ]) {
        final origin = await serveRaw(
          (request) => request.answer(['HTTP/1.1 200 OK', framing], first),
        );
        final session = open(origin.url('/a.ts'));
        final player = await dial(through(session, origin.url('/a.ts')));
        final head = await player.head();
        await player.read('first');
        origin.seen.single.hangUp(reset: framing.startsWith('Connection'));
        final rest = await player.rest();
        if (framing.startsWith('Content-Length')) {
          expect(head, contains('content-length: 9'));
          expect(rest, isEmpty);
        } else {
          expect(head, contains('transfer-encoding: chunked'));
          expect(rest, isNot(contains('0\r\n\r\n')), reason: framing);
        }
      }
    });

    test('sends nothing more to a player who has left', () async {
      for (final reset in [false, true]) {
        final origin = await serveRaw((request) {
          request.answer(['HTTP/1.1 200 OK', 'Transfer-Encoding: chunked']);
          return request.drip('1\r\nx\r\n');
        });
        final session = open(origin.url('/a.ts'));
        final player = await dial(through(session, origin.url('/a.ts')));
        await player.read('x\r\n');
        player.leave(reset: reset);
        await origin.seen.single.gone;
      }
      await letGo();
    });
  });

  for (final isSlow in [false, true]) {
    test(
      'a session that is closed ends what it still waits for, ${isSlow ? 'at '
                'a server that is read over several connections' : 'and what is read'}, '
      'and no other one',
      () async {
        final origin = await serveRaw((request) {
          // The others get no answer.
          if (request.target != '/read.ts') return null;
          request.answer(['HTTP/1.1 200 OK', 'Transfer-Encoding: chunked']);
          return request.drip('1\r\nx\r\n');
        });
        if (isSlow) {
          proxy.readsSlow(
            Uri.parse(origin.url('/')),
            const SlowWay(inPieces: true, one: 1),
          );
        }
        final left = open(origin.url('/film.mp4'));
        final stays = open(origin.url('/other.mp4'));
        if (!isSlow) {
          final player = await dial(through(left, origin.url('/read.ts')));
          await player.read('x\r\n');
        }
        for (final (session, path) in [
          (left, '/film.mp4'),
          (left, '/film.srt'),
          (stays, '/other.mp4'),
        ]) {
          await dial(
            through(session, origin.url(path)),
            headers: ['Range: bytes=0-'],
          );
        }
        while (origin.seen.length < (isSlow ? 3 : 4)) {
          await Future<void>.delayed(const Duration(milliseconds: 5));
        }

        proxy.closeSession(left.id);
        for (final request in origin.seen) {
          if (request.target != '/other.mp4') await request.gone;
        }
        final other = origin.seen.singleWhere(
          (it) => it.target == '/other.mp4',
        );
        var isGone = false;
        unawaited(other.gone.then((_) => isGone = true));
        await Future<void>.delayed(const Duration(milliseconds: 100));
        expect(isGone, isFalse);
        expect(origin.seen, hasLength(isSlow ? 3 : 4));
        expect(
          (await fetch(through(left, origin.url('/film.mp4')))).status,
          410,
        );
      },
    );
  }

  group('a playlist that the proxy holds itself', () {
    String address({String? token}) =>
        inlineAddress(port: proxy.port, token: token ?? _token, id: 'own');

    test('is given with addresses below the session, whose headers go to what '
        'it names', () async {
      final origin = await serve((request, _) => answer(request, 'film'));
      proxy.storePlaylist(
        'own',
        '#EXTM3U\n#EXT-X-KEY:METHOD=AES-128,URI="${origin.url('/key.bin')}"\n'
            '#EXTINF:6,\n${origin.url('/a.ts?x=1')}\n',
      );
      final session = open(address());
      final got = await fetch(through(session, address()));
      expect(got.status, 200);
      expect(got.headers.contentType?.mimeType, _hls);
      expect(addressesIn(got.body).map((it) => '$it'), [
        through(session, origin.url('/key.bin')),
        through(session, origin.url('/a.ts?x=1')),
      ]);
      for (final it in addressesIn(got.body)) {
        expect((await fetch('$it')).body, 'film');
      }
      for (final seen in origin.seen) {
        expect(seen.headers['cookie'], 'sid=1; t=2', reason: seen.path);
        expect(seen.headers['origin'], 'https://site.test', reason: seen.path);
      }
      // It was asked for the playlist, the key and the film: not by itself.
      expect(proxy.stats().requests, 3);
      expect(
        (await fetch(through(session, address()), method: 'HEAD')).status,
        200,
      );
    });

    test('has an Authorization go to the servers that it names', () async {
      final origin = await serve((request, _) => answer(request, 'film'));
      proxy.storePlaylist('own', _playlist([origin.url('/a.ts')]));
      final session = open(
        address(),
        headers: const {'Authorization': 'Bearer 1'},
      );
      final got = await fetch(through(session, address()));
      await fetch('${addressesIn(got.body).single}');
      expect(origin.seen.single.headers['authorization'], 'Bearer 1');
    });

    test('tells no server the token, whatever it asks the player '
        'for', () async {
      proxy.storePlaylist(
        'own',
        '#EXTM3U\n#EXT-X-DEFINE:QUERYPARAM="t"\n'
            '#EXT-X-CONTENT-STEERING:SERVER-URI="https://other.test/s"\n'
            '#EXTINF:6,\nhttps://other.test/a.ts?t={\$t}\n'
            '#EXTINF:6,\nhttps://other.test/b.ts\n',
      );
      final session = open(address());
      final got = await fetch(through(session, address()));
      expect(got.status, 200);
      expect(got.body, isNot(contains('\n#EXT-X-DEFINE')));
      expect(got.body, isNot(contains('\n#EXT-X-CONTENT-STEERING')));
      final asked = [
        for (final it in addressesIn(got.body))
          '${parseSessionAddress(it)!.upstream}',
      ];
      // The first stands in what is left of the steering tag, a comment that no
      // player reads. The braces of the second came through as they are.
      expect(asked, [
        'https://other.test/s',
        r'https://other.test/a.ts?t=%7B$t%7D',
        'https://other.test/b.ts',
      ]);
      expect(asked.join(), isNot(contains(_token)));
    });

    test('is nobody else\'s, and gone when the proxy has let go of '
        'it', () async {
      proxy.storePlaylist('own', _playlist(['https://cdn.test/a.ts']));
      final guessed = address(token: 'b' * 32);
      expect((await fetch(through(open(guessed), guessed))).status, 403);
      for (var i = 0; i < 50; i++) {
        proxy.storePlaylist('later$i', '#EXTM3U\n');
      }
      // As a link that has run out: the app then asks for a new one.
      expect((await fetch(through(open(address()), address()))).status, 410);
    });

    test('that nobody can rewrite is a 502', () async {
      proxy.storePlaylist(
        'own',
        '#EXTM3U\n#EXT-X-DEFINE:NAME="a",VALUE="${'x' * (1 << 20)}"\n'
            '${'#EXTINF:6,\nhttps://cdn.test/{\$a}\n' * 40}',
      );
      expect((await fetch(through(open(address()), address()))).status, 502);
    });
  });

  test('its counters count', () async {
    final origin = await serve(
      (request, _) => request.uri.path == '/index.m3u8'
          ? answer(request, _playlist(['a.ts']))
          : answer(request, 'film'),
    );
    final session = open(origin.url('/index.m3u8'));
    final playlist = await fetch(through(session, origin.url('/index.m3u8')));
    await fetch('${addressesIn(playlist.body).single}');
    await fetch('http://127.0.0.1:${proxy.port}/s/');
    final stats = proxy.stats();
    expect(stats.port, proxy.port);
    expect(stats.sessions, 1);
    expect(stats.requests, 3);
    expect(stats.manifests, 1);
    expect(stats.bytesOut, playlist.bytes.length + 4);
    expect(stats.upstreamErrors, 0);
    expect(stats.relistens, 0);
    await proxy.close();
    expect((proxy.stats().port, proxy.stats().sessions), (0, 0));
  });

  test('no log line names an address, a header, the token or the '
      'session', () async {
    final lines = <String>[];
    final before = debugPrint;
    debugPrint = (message, {wrapWidth}) => lines.add(message ?? '');
    addTearDown(() => debugPrint = before);
    final origin = await serveRaw((request) {
      if (request.target.startsWith('/cut')) {
        request.answer(['HTTP/1.1 200 OK', 'Content-Length: 9'], 'film');
      }
      request.hangUp();
    });
    final session = open(
      origin.url('/secret-path'),
      headers: const {'X-Secret': 'secret-value', 'X-Odd': 'secret-é'},
    );
    expect(
      (await fetch(through(session, origin.url('/secret-path')))).status,
      502,
    );
    await (await dial(through(session, origin.url('/cut?k=secret-query'))))
        .rest();
    await letGo();
    expect(lines, isNotEmpty);
    for (final line in lines) {
      expect(line, isNot(contains('secret')));
      expect(line, isNot(contains(_token)));
      expect(line, isNot(contains(session.id)));
      expect(line, isNot(contains('127.0.0.1')));
    }
  });
}
