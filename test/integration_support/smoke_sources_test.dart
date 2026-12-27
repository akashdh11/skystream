import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';

import '../../integration_test/player/smoke_sources.dart';
import '../../integration_test/support/synthetic_extensions.dart';

void main() {
  test('the public streams are the three Decision 7 names', () {
    expect(
      [for (final s in publicSmokeStreams) s.id],
      ['mux', 'apple-ts', 'apple-16x9'],
    );
    expect(
      [for (final s in publicSmokeStreams) smokeHost(s.url)],
      [
        'test-streams.mux.dev',
        'devstreaming-cdn.apple.com',
        'devstreaming-cdn.apple.com',
      ],
    );
    expect(publicSmokeStreams.every((s) => s.kind == SmokeKind.public), isTrue);
  });

  group('parseSmokeSources', () {
    test('every kind, from a list or an object holding one', () {
      const entries = [
        {
          'id': 'link1',
          'kind': 'link',
          'url': 'https://cdn.example.com/a/master.m3u8?token=secret',
          'headers': {'Referer': 'https://site.example.com/', 'Cookie': 'k=v'},
        },
        {
          'id': 'ia',
          'kind': 'cloudstream',
          'repository': 'https://raw.githubusercontent.com/recloudstream/extensions/master/repo.json',
          'plugin': 'InternetArchiveProvider',
          'query': 'His Girl Friday 1940',
        },
        {
          'id': 'iptv',
          'kind': 'cloudstream',
          'repository': 'https://example.com/plugins.json',
          'plugin': 'IptvOrg',
          'query': 'news',
          'live': true,
          'prefer': 'hls',
        },
        {
          'id': 'mine',
          'kind': 'skystream',
          'repository': 'https://example.com/repo.json',
          'plugin': 'com.example.films',
          'query': 'a film',
        },
        {
          'id': 'addon',
          'kind': 'stremio',
          'manifest': 'https://addon.invalid/manifest.json',
          'type': 'series',
          'imdb': 'tt0944947',
          'season': 1,
          'episode': 2,
        },
      ];
      for (final body in <Object>[
        entries,
        {'sources': entries},
      ]) {
        final day = parseSmokeSources(body);
        expect(day.skipped, isEmpty);
        expect(
          [for (final s in day.sources) s.kind],
          [
            SmokeKind.link,
            SmokeKind.cloudstream,
            SmokeKind.cloudstream,
            SmokeKind.skystream,
            SmokeKind.stremio,
          ],
        );
        final link = day.sources[0];
        expect(link.headers, {
          'Referer': 'https://site.example.com/',
          'Cookie': 'k=v',
        });
        expect(link.stream.url, entries[0]['url']);
        expect(link.stream.headers, link.headers);
        expect(link.live, isFalse);
        final iptv = day.sources[2];
        expect(iptv.live, isTrue);
        expect(iptv.preferHls, isTrue);
        expect(iptv.plugin, 'IptvOrg');
        expect(iptv.query, 'news');
        expect(day.sources[3].plugin, 'com.example.films');
        final addon = day.sources[4];
        expect(addon.type, 'series');
        expect(addon.imdb, 'tt0944947');
        expect((addon.season, addon.episode), (1, 2));
      }
    });

    test('a series asked for without its episode starts at the first', () {
      final day = parseSmokeSources(const [
        {
          'id': 'addon',
          'kind': 'stremio',
          'manifest': 'https://addon.invalid/manifest.json',
          'type': 'series',
          'imdb': 'tt0944947',
        },
      ]);
      expect((day.sources.single.season, day.sources.single.episode), (1, 1));
    });

    test('a bad entry is skipped with why, and the rest kept', () {
      final day = parseSmokeSources(const [
        'not an object',
        {'id': 'no kind'},
        {'id': 'x', 'kind': 'ftp', 'url': 'ftp://example.com/a'},
        {'id': 'nolink', 'kind': 'link', 'url': 'file:///tmp/a.mp4'},
        {
          'id': 'badheaders',
          'kind': 'link',
          'url': 'https://example.com/a.mp4',
          'headers': {'Referer': 3},
        },
        {
          'id': 'noplugin',
          'kind': 'cloudstream',
          'repository': 'https://example.com/r.json',
          'query': 'news',
        },
        {
          'id': 'badprefer',
          'kind': 'skystream',
          'repository': 'https://example.com/r.json',
          'plugin': 'p',
          'query': 'q',
          'prefer': 'dash',
        },
        {
          'id': 'badimdb',
          'kind': 'stremio',
          'manifest': 'https://example.com/manifest.json',
          'type': 'movie',
          'imdb': '0944947',
        },
        {
          'id': 'badtype',
          'kind': 'stremio',
          'manifest': 'https://example.com/manifest.json',
          'type': 'tv',
          'imdb': 'tt0944947',
        },
        {
          'id': 'badlive',
          'kind': 'link',
          'url': 'https://example.com/a.mp4',
          'live': 'yes',
        },
        {'id': 'ok', 'kind': 'link', 'url': 'https://example.com/a.mp4'},
        {'id': 'ok', 'kind': 'link', 'url': 'https://example.com/b.mp4'},
        {'id': 'mux', 'kind': 'link', 'url': 'https://example.com/c.mp4'},
      ]);
      expect([for (final s in day.sources) s.id], ['ok']);
      expect(day.skipped, [
        (id: '#1', why: 'not an object'),
        (id: '#2', why: "no id of letters, digits, '.', '_' or '-' (up to 40)"),
        (id: 'x', why: "unknown kind 'ftp'"),
        (id: 'nolink', why: 'no http(s) url'),
        (id: 'badheaders', why: 'headers are not names with text'),
        (id: 'noplugin', why: 'no plugin'),
        (id: 'badprefer', why: "prefer is not 'hls'"),
        (id: 'badimdb', why: 'no IMDb id (tt…)'),
        (id: 'badtype', why: "type is not 'movie' or 'series'"),
        (id: 'badlive', why: 'live is not true or false'),
        (id: 'ok', why: 'id used twice'),
        (id: 'mux', why: 'id of a built-in stream'),
      ]);
    });

    // The local sources (plan 2I, Ruling 2I-15): served in the suite's own
    // process, so a smoke needs no one's extension.
    test("a skystream source with repository local is SkyStream's template, "
        'searched for example', () {
      final template = jsonDecode(
        File('assets/plugins/plugin.json').readAsStringSync(),
      ) as Map<String, Object?>;
      final day = parseSmokeSources(const [
        {'id': 'sky', 'kind': 'skystream', 'repository': 'local'},
      ]);
      expect(day.skipped, isEmpty);
      final source = day.sources.single;
      expect(source.kind, SmokeKind.skystream);
      expect(source.repository, 'local');
      expect(source.plugin, template['packageName']);
      expect(source.query, 'example');
      expect(source.live, isFalse);
    });

    test("a stremio source with manifest local is the synthetic add-on's "
        'film', () {
      final day = parseSmokeSources(const [
        {'id': 'addon', 'kind': 'stremio', 'manifest': 'local'},
      ]);
      expect(day.skipped, isEmpty);
      final source = day.sources.single;
      expect(source.kind, SmokeKind.stremio);
      expect(source.manifest, 'local');
      expect(source.type, 'movie');
      expect(source.imdb, SyntheticExtensions.filmId);
      expect((source.season, source.episode), (null, null));
      expect(source.live, isFalse);
    });

    test('local is refused for a link and for cloudstream, with its '
        'reason', () {
      final day = parseSmokeSources(const [
        {'id': 'link', 'kind': 'link', 'url': 'local'},
        {
          'id': 'cs',
          'kind': 'cloudstream',
          'repository': 'local',
          'plugin': 'SkyStreamTest',
          'query': 'big',
        },
      ]);
      expect(day.sources, isEmpty);
      expect(day.skipped, [
        (
          id: 'link',
          why:
              'no local link: local is a skystream repository or a '
              'stremio manifest',
        ),
        (
          id: 'cs',
          why:
              "no local cloudstream source: CloudStream's test plugin plays "
              'nothing',
        ),
      ]);
    });

    test('a skystream source with repository local keeps live and '
        'prefer', () {
      final day = parseSmokeSources(const [
        {
          'id': 'sky',
          'kind': 'skystream',
          'repository': 'local',
          'live': true,
          'prefer': 'hls',
        },
      ]);
      expect(day.skipped, isEmpty);
      final source = day.sources.single;
      expect((source.live, source.preferHls), (true, true));
    });

    test('a stremio source with manifest local keeps live', () {
      final day = parseSmokeSources(const [
        {'id': 'addon', 'kind': 'stremio', 'manifest': 'local', 'live': true},
      ]);
      expect(day.skipped, isEmpty);
      expect(day.sources.single.live, isTrue);
    });

    // Not even checked: a value no other entry of its kind could have is
    // let through too.
    test("a local source's other fields are ignored", () {
      final template = jsonDecode(
        File('assets/plugins/plugin.json').readAsStringSync(),
      ) as Map<String, Object?>;
      final day = parseSmokeSources(const [
        {
          'id': 'sky',
          'kind': 'skystream',
          'repository': 'local',
          'plugin': 'com.example.other',
          'query': 'another title',
          'headers': 3,
        },
        {
          'id': 'addon',
          'kind': 'stremio',
          'manifest': 'local',
          'type': 'series',
          'imdb': 'nm0000001',
          'season': 0,
          'episode': 'two',
        },
      ]);
      expect(day.skipped, isEmpty);
      final [sky, addon] = day.sources;
      expect((sky.plugin, sky.query), (template['packageName'], 'example'));
      expect(sky.headers, isEmpty);
      expect(
        (addon.type, addon.imdb, addon.season, addon.episode),
        ('movie', SyntheticExtensions.filmId, null, null),
      );
    });

    test('no file, or an answer that is no list, is no source', () {
      for (final body in <Object?>[
        null,
        const <Object?>[],
        '',
        3,
        const {'sources': 'x'},
      ]) {
        final day = parseSmokeSources(body);
        expect(day.sources, isEmpty, reason: '$body');
        expect(day.skipped, isEmpty, reason: '$body');
      }
    });
  });

  test('the report names a link by its host alone', () {
    expect(
      smokeHost('https://cdn.example.com:8443/a/b.m3u8?token=secret'),
      'cdn.example.com',
    );
    expect(smokeHost('magnet:?xt=urn:btih:08ada5a7'), '');
    expect(smokeHost('not a url'), '');
  });

  test('a failure is told by its first line, with hosts alone', () {
    expect(
      smokeFailure(
        Exception(
          'HttpException: 403 for https://cdn.example.com/a/master.m3u8?token=secret\n'
          'at line 2',
        ),
      ),
      'Exception: HttpException: 403 for cdn.example.com',
    );
    expect(
      smokeFailure(
        StateError(
          'magnet:?xt=urn:btih:08ada5&tr=udp%3A%2F%2Ftracker.example.org%3A1337 failed',
        ),
      ),
      'Bad state: magnet failed',
    );
    expect(
      smokeFailure(StateError('file:///data/x.mp4 gone')),
      'Bad state: <address> gone',
    );
    expect(
      smokeFailure(TestFailure('Timed out. On screen: ${'x' * 300}')),
      hasLength(201),
    );
  });

  test('a source played unless its screen ended on the failed frame', () {
    ({String kind, Map<String, Object?> fields}) e(
      String kind, [
      Map<String, Object?> fields = const {},
    ]) => (kind: kind, fields: fields);

    expect(
      smokeVerdict([
        e('open'),
        e('end', {'why': 'left'}),
      ]),
      'played',
    );
    expect(
      smokeVerdict([
        e('open'),
        e('end', {'why': 'ended'}),
      ]),
      'played',
    );
    // Recovery's signs, each followed by a reconnect that worked.
    expect(
      smokeVerdict([
        e('error', {'detail': 'no picture', 'sign': 'noPicture'}),
        e('reopen', {'reason': 'reconnect'}),
        e('end', {'why': 'left'}),
      ]),
      'played',
    );
    // A media that never reached a native player is logged with no sign, and
    // the screen mounts a new one and goes on: not a give-up.
    expect(
      smokeVerdict([
        e('error', {'detail': 'no native player'}),
        e('end', {'why': 'left'}),
      ]),
      'played',
    );
    // The screen gave up (P1 Part 5, the Unified live demo on macOS: five
    // reconnects, then this): failed, in the failed frame's words.
    expect(
      smokeVerdict([
        e('error', {'detail': 'no picture', 'sign': 'noPicture'}),
        e('reopen', {'reason': 'reconnect'}),
        e('error', {
          'detail':
              'The only source would not play - the source never started '
              'at https://demo.example.com/live.isml/.m3u8?token=x',
        }),
        e('end', {'why': 'failed'}),
      ]),
      'failed: The only source would not play - the source never started '
      'at demo.example.com',
    );
  });

  test("a smoke line lists the screen's reopens, waits, failovers and "
      'errors, each with its reason', () {
    ({String kind, int t, Map<String, Object?> fields}) e(
      String kind,
      int t, [
      Map<String, Object?> fields = const {},
    ]) => (kind: kind, t: t, fields: fields);

    expect(
      smokeEvents([
        e('open', 0, {'reason': 'first'}),
        e('reopen', 15200, {'reason': 'step-down', 'keptPicture': true}),
        e('wait', 20000, {'label': 'reconnecting'}),
        e('error', 31000, {'sign': 'noPicture', 'detail': 'no picture'}),
        e('failover', 40000, {'sourceIndex': 1}),
        e('error', 52000, {
          'detail':
              'The only source would not play - the source never started '
              'at https://cdn.example.com/a.m3u8?token=x',
        }),
        e('end', 60000, {'why': 'failed'}),
      ]),
      [
        {'kind': 'reopen', 'atMs': 15200, 'reason': 'step-down'},
        {'kind': 'wait', 'atMs': 20000, 'reason': 'reconnecting'},
        {'kind': 'error', 'atMs': 31000, 'reason': 'noPicture'},
        {'kind': 'failover', 'atMs': 40000, 'reason': null},
        {
          'kind': 'error',
          'atMs': 52000,
          'reason':
              'The only source would not play - the source never started '
              'at cdn.example.com',
        },
      ],
    );
  });

  test("a recipe's links: HLS first when it prefers HLS", () {
    const mp4 = StreamResult(
      url: 'https://a.example.com/film.mp4',
      source: '1080p',
    );
    const hls = StreamResult(
      url: 'https://b.example.com/x/MASTER.M3U8',
      source: 'auto',
    );
    const master = StreamResult(
      url: 'https://c.example.com/play',
      source: 'auto',
      quality: 0,
    );
    expect(smokeOrder(const [mp4, hls, master], preferHls: true), [
      hls,
      master,
      mp4,
    ]);
    expect(smokeOrder(const [mp4, hls, master], preferHls: false), [
      mp4,
      hls,
      master,
    ]);
  });

  test('the committed example holds every kind, all usable, and both local '
      'sources', () {
    final day = parseSmokeSources(
      jsonDecode(File('tool/qoe/smoke.example.json').readAsStringSync()),
    );
    expect(day.skipped, isEmpty);
    expect(
      {for (final s in day.sources) s.kind},
      {
        SmokeKind.link,
        SmokeKind.cloudstream,
        SmokeKind.skystream,
        SmokeKind.stremio,
      },
    );
    expect(
      [
        for (final s in day.sources)
          if (s.repository == 'local' || s.manifest == 'local') s.kind,
      ],
      [SmokeKind.skystream, SmokeKind.stremio],
    );
  });
}
