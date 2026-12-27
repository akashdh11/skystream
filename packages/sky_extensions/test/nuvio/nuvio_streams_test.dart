// The Nuvio fan-out (plan 2E-6), on a real pool (see nuvio_rig.dart): the
// request's normalising, the snapshots, the streams' order and dedupe, the
// result cache in use, the TMDB lookup (Ruling 2E-13), the gate (Ruling
// 2E-8), cancels (Ruling 2E-9), and Review Focus 1, 3, 4 and 5. Ported from
// v2: `test/core/nuvio/nuvio_stream_service_test.dart`'s case.
@Timeout(Duration(seconds: 120))
library;

import 'dart:async';
import 'dart:convert';
import 'dart:isolate';

import 'package:flutter_js_ng/quickjs/ffi.dart' show runtimeOpaques;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_extensions/sky_extensions.dart';

import 'nuvio_rig.dart';

void main() {
  group('the request', () {
    test("v2's normalising of the id and the type", () {
      String id(String raw) =>
          NuvioStreamRequest(tmdbId: raw, mediaType: 'movie').normalizedId;
      expect(id(' 603 '), '603');
      expect(id('tmdb:603'), '603');
      expect(id('tmdb/603'), '603');
      expect(id('tmdb:tmdb/12'), '12');
      expect(id('603/extra/more'), '603');
      expect(id('tt0133093:1:2'), 'tt0133093');
      // A colon first stays: v2 cut only from a colon after the start.
      expect(id(':5'), ':5');
      expect(id('  '), '');
      String type(String raw) =>
          NuvioStreamRequest(tmdbId: '1', mediaType: raw).type;
      expect(type('series'), 'tv');
      expect(type('Show'), 'tv');
      expect(type('anime'), 'tv');
      expect(type('tv'), 'tv');
      expect(type('film'), 'movie');
      expect(type('MOVIE'), 'movie');
    });
  });

  group('a fan-out', () {
    /// A scraper that fetches `https://<name>.test/ping`, then answers none.
    String pinging(String name) =>
        '''
module.exports = {
  getStreams: async function () {
    await fetch('https://$name.test/ping');
    return [];
  }
};
''';

    test('scrapers run with their check source and a person waiting; some '
        'run again past the cache (v2: nuvio_stream_service_test)', () async {
      final rig = nuvioRig();
      final [a, b] = rig.register([
        rig.scraper('a', pinging('a')),
        rig.scraper('b', pinging('b')),
      ]);
      rig.http
        ..answer('https://a.test/ping')
        ..answer('https://b.test/ping');

      await rig.fanOut(movie('603'));
      expect(rig.bridge.opened.toSet(), {a, b});
      final pings = [...rig.http.to('a.test'), ...rig.http.to('b.test')];
      expect(pings, hasLength(2));
      // The source is the scraper's label (v2's was `nuvio:<id>`).
      expect(
        {for (final ping in pings) ping.request.checkSource},
        {a.label, b.label},
      );
      expect(pings.every((ping) => ping.request.personWaiting), isTrue);

      // A check B met cleared: B alone runs again, its cached answer skipped.
      await rig.fanOut(movie('603'), only: {b}, fresh: true);
      expect(rig.bridge.opened, hasLength(3));
      expect(rig.bridge.opened.last, b);

      // Without fresh, the cache answers.
      final cached = await rig.fanOut(movie('603'), only: {b});
      expect(rig.bridge.opened, hasLength(3));
      expect(cached.last.statuses, hasLength(1));
      expect(statusOf(cached.last, b).outcome, NuvioRunOutcome.empty);
    });

    test(
      'asked ahead of time, a scraper whose page a check keeps shut has '
      'nothing, and a person who asks after that asks the site again',
      () async {
        final rig = nuvioRig();
        final [a, b] = rig.register([
          rig.scraper('a', r'''
          module.exports = { getStreams: async function (tmdbId) {
            var r = await fetch('https://a.test/page');
            return r.ok ? [{ url: 'https://cdn.test/a/' + tmdbId }] : [];
          } };
        '''),
          rig.scraper('b', oneStream('b')),
        ]);
        // A site whose check opens for a person alone.
        rig.http.route(
          'https://a.test/page',
          (request, scope) async =>
              respond(request, status: request.personWaiting ? 200 : 403),
        );

        final ahead = await rig.fanOut(
          movie('603'),
          priority: CallPriority.background,
        );
        expect(statusOf(ahead.last, a).outcome, NuvioRunOutcome.empty);
        expect(statusOf(ahead.last, b).outcome, NuvioRunOutcome.links);

        final asked = await rig.fanOut(movie('603'));
        expect(statusOf(asked.last, a).outcome, NuvioRunOutcome.links);
        expect(rig.http.to('a.test'), hasLength(2));
        // The links that were found are kept: b hasn't run again.
        expect(rig.bridge.opened.where((id) => id == b), hasLength(1));
      },
    );

    test('the snapshots: every target pending first, one per change, and a '
        'last one not loading', () async {
      final rig = nuvioRig();
      final [a, b] = rig.register([
        rig.scraper('a', oneStream('a')),
        rig.scraper('b', noStreams),
      ]);
      final snapshots = await rig.fanOut(movie('603'));
      final outcomes = [
        for (final snapshot in snapshots)
          [for (final status in snapshot.statuses) status.outcome],
      ];
      expect(outcomes.first, [
        NuvioRunOutcome.pending,
        NuvioRunOutcome.pending,
      ]);
      // One change per snapshot, but for the last, which only stops loading.
      for (var i = 1; i < snapshots.length - 1; i++) {
        var changed = 0;
        for (var j = 0; j < 2; j++) {
          if (outcomes[i][j] != outcomes[i - 1][j]) changed++;
        }
        expect(changed, 1, reason: 'snapshot $i');
      }
      expect(outcomes.last, outcomes[outcomes.length - 2]);
      expect(
        [for (final s in snapshots) s.isLoading],
        [for (var i = 0; i < snapshots.length - 1; i++) true, false],
      );
      // Each scraper: pending, running, then its end.
      for (final (j, end) in [
        (0, NuvioRunOutcome.links),
        (1, NuvioRunOutcome.empty),
      ]) {
        final seen = <NuvioRunOutcome>[];
        for (final row in outcomes) {
          if (seen.isEmpty || seen.last != row[j]) seen.add(row[j]);
        }
        expect(seen, [NuvioRunOutcome.pending, NuvioRunOutcome.running, end]);
      }
      final last = snapshots.last;
      expect(statusOf(last, a).name, 'A');
      expect(statusOf(last, a).count, 1);
      expect(statusOf(last, b).count, 0);
      expect(statusOf(last, b).failure, isNull);
      expect(last.streams.single.url, 'https://cdn.test/a/603');
    });

    test('streams are deduped per scraper by address, the first kept; two '
        'scrapers may give one address', () async {
      final rig = nuvioRig();
      final [a, b] = rig.register([
        rig.scraper('a', r'''
          module.exports = { getStreams: function () { return [
            { url: 'https://cdn.test/same', name: 'first' },
            { url: 'https://cdn.test/same', name: 'second' },
            { url: 'https://cdn.test/other', name: 'third' }
          ]; } };
        '''),
        rig.scraper('b', r'''
          module.exports = { getStreams: function () { return [
            { url: 'https://cdn.test/same', name: 'b' }
          ]; } };
        '''),
      ]);
      final last = (await rig.fanOut(movie('1'))).last;
      // Each scraper's in its own order; which ended first decides theirs.
      List<String?> namesOf(ExtensionId id) => [
        for (final s in last.streams)
          if (s.scraper == id) s.name,
      ];
      expect(namesOf(a), ['first', 'third']);
      expect(namesOf(b), ['b']);
      expect(last.streams, hasLength(3));
      expect(statusOf(last, a).count, 2);
      expect(statusOf(last, b).count, 1);
    });

    test("a link two repositories' copies of one scraper both give is shown "
        "once, with the first entry's stamp; each entry keeps its own status, "
        "counting the links it added (v2's dedupe; the final review's "
        'M4)', () async {
      final rig = nuvioRig();
      const mirror = 'https://mirror.test/manifest.json';
      const shared = r'''
        module.exports = { getStreams: function () { return [
          { url: 'https://cdn.test/one', name: 'one' },
          { url: 'https://cdn.test/two', name: 'two' }
        ]; } };
      ''';
      // The mirror's copy also has a link of its own, and its code comes
      // late, so its run ends second.
      final first = rig.scraper('x', shared, name: 'X here');
      rig.http.answer(
        'https://mirror.test/x.js',
        body: r'''
          module.exports = { getStreams: function () { return [
            { url: 'https://cdn.test/two', name: 'two again' },
            { url: 'https://cdn.test/own', name: 'own' },
            { url: 'https://cdn.test/one', name: 'one again' }
          ]; } };
        ''',
        delay: const Duration(milliseconds: 300),
      );
      rig.runtime.setRepositories([
        rig.repository([first]),
        rig.repository(
          [
            {...first, 'name': 'X there'},
          ],
          url: mirror,
          position: 1,
        ),
      ]);
      final here = rig.idOf('x');
      final there = rig.idOf('x', url: mirror);
      expect(here, isNot(there));
      final last = (await rig.fanOut(movie('1'))).last;
      expect(
        [for (final s in last.streams) (s.url, s.name, s.scraper)],
        [
          ('https://cdn.test/one', 'one', here),
          ('https://cdn.test/two', 'two', here),
          ('https://cdn.test/own', 'own', there),
        ],
      );
      expect(last.statuses, hasLength(2));
      expect(statusOf(last, here).count, 2);
      expect(statusOf(last, there).count, 1, reason: 'the link it added');
      expect(statusOf(last, there).outcome, NuvioRunOutcome.links);
      // Each entry's own answer is kept whole in the result cache.
      final again = (await rig.fanOut(movie('1'))).last;
      expect(
        [for (final s in again.streams) s.url],
        [
          'https://cdn.test/one',
          'https://cdn.test/two',
          'https://cdn.test/own',
        ],
      );
    });

    test("a copy whose links are all the other entry's adds none, and reads "
        'empty', () async {
      final rig = nuvioRig();
      const mirror = 'https://mirror.test/manifest.json';
      const code = r'''
        module.exports = { getStreams: function () { return [
          { url: 'https://cdn.test/one', name: 'one' }
        ]; } };
      ''';
      final entry = rig.scraper('x', code);
      rig.http.answer(
        'https://mirror.test/x.js',
        body: code,
        delay: const Duration(milliseconds: 300),
      );
      rig.runtime.setRepositories([
        rig.repository([entry]),
        rig.repository([entry], url: mirror, position: 1),
      ]);
      final last = (await rig.fanOut(movie('1'))).last;
      expect(last.streams, hasLength(1));
      expect(statusOf(last, rig.idOf('x')).outcome, NuvioRunOutcome.links);
      expect(
        statusOf(last, rig.idOf('x', url: mirror)).outcome,
        NuvioRunOutcome.empty,
      );
    });

    test("v2's order: each scraper's streams in its own order, as its run "
        'ends', () async {
      final rig = nuvioRig(jsConcurrency: 4);
      rig.http.answer(
        'https://slow.test/a',
        body: 'late',
        delay: const Duration(milliseconds: 1500),
      );
      rig.register([
        rig.scraper('a', r'''
          module.exports = { getStreams: async function () {
            await fetch('https://slow.test/a');
            return [{ url: 'https://cdn.test/a1', name: 'a1' },
                    { url: 'https://cdn.test/a2', name: 'a2' }];
          } };
        '''),
        rig.scraper('b', r'''
          module.exports = { getStreams: function () {
            return [{ url: 'https://cdn.test/b1', name: 'b1' }];
          } };
        '''),
      ]);
      final last = (await rig.fanOut(movie('1'))).last;
      expect([for (final s in last.streams) s.name], ['b1', 'a1', 'a2']);
    });

    test('each stream is stamped with its scraper: its id and name, which says '
        'nothing of a bare one', () async {
      final rig = nuvioRig();
      final [a] = rig.register([
        rig.scraper('a', r'''
          module.exports = { getStreams: function () { return [
            { url: 'https://cdn.test/plain' },
            { url: 'https://cdn.test/titled', title: 'Movie 1080p' }
          ]; } };
        ''', name: 'Alpha 720p'),
      ]);
      final [plain, titled] = (await rig.fanOut(movie('1'))).last.streams;
      expect(plain.scraper, a);
      expect(plain.scraperName, 'Alpha 720p');
      // What a scraper calls itself says nothing of a link.
      expect(plain.title, isNull);
      expect(plain.quality, isNull);
      expect(plain.label, 'Auto');
      expect(titled.title, 'Movie 1080p');
      expect(titled.label, 'Movie 1080p');
      expect(titled.toStreamResult().providerName, 'Alpha 720p');
    });

    test('the worker reads a run\'s links knowing its scraper\'s name, which '
        'says nothing of them in their own texts either', () async {
      final rig = nuvioRig();
      rig.register([
        rig.scraper('uhd', r'''
          module.exports = { getStreams: function () { return [
            { url: 'https://cdn.test/v', title: 'UHD Flicks · Film 1080p' }
          ]; } };
        ''', name: 'UHD Flicks'),
      ]);
      final [link] = (await rig.fanOut(movie('1'))).last.streams;
      expect(link.title, 'UHD Flicks · Film 1080p');
      expect((link.facts.height, link.label), (1080, 'Film 1080p'));
    });

    test('an empty id, or no target, answers one snapshot, not loading, and '
        'runs nothing; only narrows the targets', () async {
      final rig = nuvioRig();
      final [a, b] = rig.register([
        rig.scraper(
          'a',
          oneStream('a'),
          extra: {
            'supportedTypes': ['movie'],
          },
        ),
        rig.scraper('b', oneStream('b')),
      ]);
      for (final request in [
        const NuvioStreamRequest(tmdbId: '  ', mediaType: 'movie'),
        const NuvioStreamRequest(tmdbId: '1', mediaType: 'tv'),
      ]) {
        final snapshots = await rig.fanOut(
          request,
          only: request.mediaType == 'tv' ? {a} : null,
        );
        expect(snapshots, hasLength(1));
        expect(snapshots.single.isLoading, isFalse);
        expect(snapshots.single.statuses, isEmpty);
        expect(snapshots.single.streams, isEmpty);
      }
      expect(rig.bridge.opened, isEmpty);
      final narrowed = await rig.fanOut(movie('1'), only: {b, rig.idOf('z')});
      expect([for (final s in narrowed.last.statuses) s.scraper], [b]);
    });
  });

  group('the TMDB lookup (Ruling 2E-13)', () {
    const find = 'https://api.themoviedb.org/3/find';

    test("an IMDb id goes through TMDB's /find, v2's address and reading, "
        "as a call on the http lane at the request's priority", () async {
      final rig = nuvioRig();
      rig.tmdbKey = 'k-123';
      rig.http.json('$find/tt0133093', {
        'movie_results': [
          {'id': 603},
        ],
        'tv_results': [
          {'id': 1},
        ],
      });
      rig.register([rig.scraper('a', idEcho)]);
      final snapshots = await rig.fanOut(
        movie('tt0133093:1:2'),
        priority: CallPriority.onScreen,
      );
      expect(snapshots.last.streams.single.name, '603|movie');
      final asked = rig.http.to('api.themoviedb.org').single.request;
      expect(asked.method, 'GET');
      expect(asked.url.path, '/3/find/tt0133093');
      expect(asked.url.queryParameters, {
        'api_key': 'k-123',
        'external_source': 'imdb_id',
      });
      // The key is in the query only, and the request names the host only.
      expect(jsonEncode(asked.headers), isNot(contains('k-123')));
      expect('$asked', 'ExtensionHttpRequest(GET https://api.themoviedb.org)');
      final call = rig.scheduler.calls.singleWhere(
        (call) => call.extension.label == 'nuvio:api.themoviedb.org',
      );
      expect(call.lane, ExtensionLane.http);
      expect(call.priority, CallPriority.onScreen);
      expect(call.timeout, const Duration(seconds: 15));
    });

    test('tv_results for a show and movie_results for a film, each falling '
        'back to the other', () async {
      final rig = nuvioRig();
      rig.tmdbKey = 'k';
      rig.http
        ..json('$find/tt1', {
          'tv_results': [
            {'id': 1399},
          ],
          'movie_results': [
            {'id': 7},
          ],
        })
        ..json('$find/tt2', {
          'tv_results': <Object?>[],
          'movie_results': [
            {'id': 8},
          ],
        })
        ..json('$find/tt3', {
          'movie_results': <Object?>[],
          'tv_results': [
            {'id': 9},
          ],
        });
      rig.register([rig.scraper('a', idEcho)]);
      Future<String?> nameFor(String id, String type) async =>
          (await rig.fanOut(NuvioStreamRequest(tmdbId: id, mediaType: type)))
              .last
              .streams
              .single
              .name;
      expect(await nameFor('tt1', 'series'), '1399|tv');
      expect(await nameFor('tt1', 'movie'), '7|movie');
      expect(await nameFor('tt2', 'tv'), '8|tv');
      expect(await nameFor('tt3', 'movie'), '9|movie');
    });

    test('an id found is remembered by id and type: asked again, nothing is '
        'sent', () async {
      final rig = nuvioRig();
      rig.tmdbKey = 'k';
      rig.http.json('$find/tt1', {
        'movie_results': [
          {'id': 5},
        ],
      });
      rig.register([rig.scraper('a', idEcho)]);
      await rig.fanOut(movie('tt1'));
      await rig.fanOut(movie('tt1'), fresh: true);
      expect(rig.http.to('api.themoviedb.org'), hasLength(1));
      await rig.fanOut(
        const NuvioStreamRequest(tmdbId: 'tt1', mediaType: 'tv'),
      );
      expect(rig.http.to('api.themoviedb.org'), hasLength(2));
    });

    test('a failed lookup keeps the IMDb id, as v2 did, remembers nothing, '
        'and its log names the host only', () async {
      final rig = nuvioRig();
      rig.tmdbKey = 'k-123';
      rig.http
        ..answer('$find/tt1', status: 500, body: '{"key":"k-123"}')
        ..route(
          '$find/tt2',
          (request, scope) async => throw ExtensionHttpException(
            'DioException [connection error]: ${request.url}',
          ),
        )
        ..json('$find/tt3', {
          'movie_results': <Object?>[],
          'tv_results': <Object?>[],
        })
        ..json('$find/tt4', ['not', 'a', 'map']);
      rig.register([rig.scraper('a', idEcho)]);
      for (final id in ['tt1', 'tt2', 'tt3', 'tt4']) {
        final snapshots = await rig.fanOut(movie(id));
        expect(snapshots.last.streams.single.name, '$id|movie');
        await rig.fanOut(movie(id), fresh: true);
        expect(
          rig.http
              .to('api.themoviedb.org')
              .where((sent) => sent.request.url.path.endsWith(id)),
          hasLength(2),
          reason: '$id is asked again',
        );
      }
      final lines = rig.logs.where((line) => line.contains('TMDB')).toList();
      // A failure is logged; an answer with no id is not.
      expect(lines, hasLength(4));
      expect(
        lines.every((line) => line.contains('api.themoviedb.org')),
        isTrue,
      );
      expect(rig.allLogs.join('\n'), isNot(contains('k-123')));
      expect(rig.allLogs.join('\n'), isNot(contains('/3/find')));
    });

    test(
      'a key that cannot be read keeps the IMDb id, and ends nothing',
      () async {
        final rig = nuvioRig();
        rig
          ..tmdbKey = 'k'
          // The lookup's read throws; the run's, after it, answers.
          ..tmdbKeyFailures = 1;
        rig.http.json('$find/tt1', {
          'movie_results': [
            {'id': 5},
          ],
        });
        final [a] = rig.register([rig.scraper('a', idEcho)]);
        final snapshots = await rig.fanOut(movie('tt1'));
        expect(snapshots.last.isLoading, isFalse);
        expect(statusOf(snapshots.last, a).outcome, NuvioRunOutcome.links);
        expect(snapshots.last.streams.single.name, 'tt1|movie');
        expect(rig.http.to('api.themoviedb.org'), isEmpty);
        expect(rig.logs.where((line) => line.contains('TMDB')), hasLength(1));
      },
    );

    test(
      'with no key, or an id that is no IMDb id, nothing is asked',
      () async {
        final rig = nuvioRig();
        rig.register([rig.scraper('a', idEcho)]);
        final noKey = await rig.fanOut(movie('tt1'));
        expect(noKey.last.streams.single.name, 'tt1|movie');
        rig.tmdbKey = 'k';
        final plain = await rig.fanOut(movie('tmdb:42'));
        expect(plain.last.streams.single.name, '42|movie');
        expect(rig.http.to('api.themoviedb.org'), isEmpty);
      },
    );
  });

  group('the gate (Ruling 2E-8): max(1, js limit - 1) runs hold a slot', () {
    /// [count] scrapers, each holding its slot for [hold] on a fetch.
    List<ExtensionId> slowScrapers(NuvioRig rig, int count, Duration hold) {
      final names = [for (var i = 0; i < count; i++) 's$i'];
      for (final name in names) {
        rig.http.answer('https://$name.test/slow', delay: hold);
      }
      return rig.register([
        for (final name in names)
          rig.scraper(name, afterFetch('https://$name.test/slow')),
      ]);
    }

    test("the low class (jsConcurrency 2) holds at most one run's slot at a "
        'time', () async {
      final rig = nuvioRig();
      final ids = slowScrapers(rig, 4, const Duration(milliseconds: 300));
      final last = (await rig.fanOut(movie('1'))).last;
      expect(rig.bridge.maxOpen, 1);
      expect(rig.bridge.opened.toSet(), ids.toSet());
      for (final id in ids) {
        expect(statusOf(last, id).outcome, NuvioRunOutcome.links);
      }
    });

    test('the mid class (jsConcurrency 4) holds at most three', () async {
      final rig = nuvioRig(jsConcurrency: 4);
      final ids = slowScrapers(rig, 6, const Duration(seconds: 1));
      final last = (await rig.fanOut(movie('1'))).last;
      expect(rig.bridge.maxOpen, 3);
      expect(rig.bridge.opened, hasLength(6));
      for (final id in ids) {
        expect(statusOf(last, id).outcome, NuvioRunOutcome.links);
      }
    });

    test('the most urgent run waiting at the gate goes through first, then '
        'the first to come', () async {
      final rig = nuvioRig();
      final release = Completer<void>();
      rig.http.route('https://x.test/wait', (request, scope) async {
        await release.future;
        return respond(request, body: 'released');
      });
      final [x, quiet, urgent, next] = rig.register([
        rig.scraper('x', afterFetch('https://x.test/wait')),
        rig.scraper('q', oneStream('q')),
        rig.scraper('u', oneStream('u')),
        rig.scraper('n', oneStream('n')),
      ]);
      // Each one's code arrives when the test says, so they come to the gate
      // in a known order: background, then two at sources.
      final codes = {
        for (final name in ['q', 'u', 'n']) name: Completer<void>(),
      };
      for (final name in codes.keys) {
        rig.http.route('https://repo.test/$name.js', (request, scope) async {
          await codes[name]!.future;
          return respond(request, body: oneStream(name));
        });
      }
      final gate = rig.runtime.debugGate;
      final holding = rig.fanOut(movie('1'), only: {x});
      await rig.eventually(() => rig.http.to('x.test').isNotEmpty);
      final background = rig.fanOut(
        movie('1'),
        priority: CallPriority.background,
        only: {quiet},
      );
      codes['q']!.complete();
      await rig.eventually(() => gate.debugWaiting == 1);
      final sources = rig.fanOut(movie('1'), only: {urgent});
      codes['u']!.complete();
      await rig.eventually(() => gate.debugWaiting == 2);
      final later = rig.fanOut(movie('1'), only: {next});
      codes['n']!.complete();
      await rig.eventually(() => gate.debugWaiting == 3);
      expect(rig.bridge.opened, [x]);
      release.complete();
      await Future.wait([holding, background, sources, later]);
      expect(rig.bridge.opened, [x, urgent, next, quiet]);
    });
  });

  group("the run's order (Rulings 2E-50, 2E-60 and 2E-64): code, the gate "
      '(one run of a scraper at a time), slot, load, run, close', () {
    test('a slow code host holds no place: on the low class the other runs '
        'work while one fetches its code', () async {
      final rig = nuvioRig();
      final [a, b] = rig.register([
        rig.scraper('a', oneStream('a')),
        rig.scraper('b', oneStream('b')),
      ]);
      final release = Completer<void>();
      rig.http.route('https://repo.test/a.js', (request, scope) async {
        await release.future;
        return respond(request, body: oneStream('a'));
      });
      final snapshots = <NuvioStreamsProgress>[];
      final ended = rig.runtime
          .streams(movie('1'), scope: CallScope())
          .listen(snapshots.add)
          .asFuture<void>();
      // b runs to its end while a's code is still on its way.
      await rig.eventually(
        () =>
            snapshots.isNotEmpty &&
            statusOf(snapshots.last, b).outcome == NuvioRunOutcome.links,
        within: const Duration(seconds: 5),
      );
      expect(statusOf(snapshots.last, a).outcome, NuvioRunOutcome.pending);
      expect(rig.bridge.opened, [b]);
      release.complete();
      await ended;
      expect(statusOf(snapshots.last, a).outcome, NuvioRunOutcome.links);
      expect(rig.bridge.opened, [b, a]);
    });

    test("probe P7: a scraper's second run waits at the gate holding no place "
        'and no slot, while the other scrapers work; then it runs', () async {
      final rig = nuvioRig(jsConcurrency: 4);
      final release = Completer<void>();
      rig.http
        ..route('https://a.test/x', (request, scope) async {
          await release.future;
          return respond(request, body: 'released');
        })
        ..answer('https://b.test/slow', delay: const Duration(seconds: 1))
        ..answer('https://c.test/slow', delay: const Duration(seconds: 1));
      final [a, b, c] = rig.register([
        rig.scraper('a', afterFetch('https://a.test/x')),
        rig.scraper('b', afterFetch('https://b.test/slow')),
        rig.scraper('c', afterFetch('https://c.test/slow')),
      ]);
      final gate = rig.runtime.debugGate;
      final first = rig.fanOut(movie('1'), only: {a});
      await rig.eventually(() => rig.http.to('a.test').isNotEmpty);
      final second = rig.fanOut(movie('2'));
      // The mid class's three places: the first a, b and c, all working.
      await rig.eventually(
        () =>
            rig.http.to('b.test').isNotEmpty &&
            rig.http.to('c.test').isNotEmpty,
        within: const Duration(seconds: 3),
      );
      expect(rig.bridge.opened, hasLength(3));
      expect(rig.bridge.opened.toSet(), {a, b, c});
      expect(rig.http.to('a.test'), hasLength(1));
      // The second a waits at the gate, behind its scraper's run alone.
      expect(gate.debugWaiting, 1);
      expect(gate.debugInside, 3);
      release.complete();
      await first;
      final last = (await second).last;
      for (final id in [a, b, c]) {
        expect(statusOf(last, id).outcome, NuvioRunOutcome.links);
      }
      expect(rig.bridge.opened.where((id) => id == a), hasLength(2));
      expect(rig.http.to('a.test'), hasLength(2));
      expect(rig.bridge.maxOpen, 3);
    });

    test('a settings form opens on the low class while a stream run holds '
        'the gate: a settings run passes no gate', () async {
      final rig = nuvioRig();
      final release = Completer<void>();
      rig.http.route('https://a.test/wait', (request, scope) async {
        await release.future;
        return respond(request, body: 'released');
      });
      final [a, c] = rig.register([
        rig.scraper('a', afterFetch('https://a.test/wait')),
        rig.scraper('c', r'''
          module.exports = { onSettings: function () {
            return [{ type: 'info', label: 'form' }];
          } };
        '''),
      ]);
      final fanOut = rig.fanOut(movie('1'), only: {a});
      await rig.eventually(() => rig.http.to('a.test').isNotEmpty);
      final layout = await rig.runtime
          .settingsLayout(c, scope: CallScope())
          .timeout(const Duration(seconds: 5));
      expect(layout.single.label, 'form');
      // Beside the stream run, which still holds the gate.
      expect(rig.bridge.opened, [a, c]);
      expect(rig.bridge.maxOpen, 2);
      expect(rig.http.to('a.test').single.scope.isCancelled, isFalse);
      final settingsRun = rig.scheduler.calls.singleWhere(
        (call) => call.lane == ExtensionLane.js && call.extension == c,
      );
      expect(settingsRun.priority, CallPriority.onScreen);
      release.complete();
      await fanOut;
    });

    test("a settings form opens on the low class while its scraper's stream "
        'run waits at the gate, without waiting behind it', () async {
      final rig = nuvioRig();
      final release = Completer<void>();
      rig.http.route('https://x.test/wait', (request, scope) async {
        await release.future;
        return respond(request, body: 'released');
      });
      final [x, a] = rig.register([
        rig.scraper('x', afterFetch('https://x.test/wait')),
        rig.scraper('a', r'''
          module.exports = {
            getStreams: function () {
              return [{ url: 'https://cdn.test/a', name: 'a' }];
            },
            onSettings: function () {
              return [{ type: 'info', label: 'form' }];
            }
          };
        '''),
      ]);
      final gate = rig.runtime.debugGate;
      final holding = rig.fanOut(movie('1'), only: {x});
      await rig.eventually(() => rig.http.to('x.test').isNotEmpty);
      final waiting = rig.fanOut(movie('1'), only: {a});
      await rig.eventually(() => gate.debugWaiting == 1);
      final form = await rig.runtime
          .settingsLayout(a, scope: CallScope())
          .timeout(const Duration(seconds: 5));
      expect(form.single.label, 'form');
      expect(rig.bridge.opened, [x, a]);
      // a's stream run still waits, holding nothing; x still works.
      expect(gate.debugWaiting, 1);
      expect(rig.http.to('x.test').single.scope.isCancelled, isFalse);
      release.complete();
      await holding;
      final last = (await waiting).last;
      expect(statusOf(last, a).outcome, NuvioRunOutcome.links);
      expect(rig.bridge.opened, [x, a, a]);
      expect(gate.debugInside, 0);
      expect(gate.debugMarks, 0);
    });

    test("a settings run marks its scraper busy while it runs: that "
        "scraper's stream run is not let through meanwhile, and goes once the "
        'form is read', () async {
      final rig = nuvioRig(jsConcurrency: 4);
      final release = Completer<void>();
      rig.http.route('https://form.test/wait', (request, scope) async {
        await release.future;
        return respond(request, body: 'released');
      });
      final [a] = rig.register([
        rig.scraper('a', r'''
          module.exports = {
            getStreams: function () {
              return [{ url: 'https://cdn.test/a', name: 'a' }];
            },
            onSettings: async function () {
              await fetch('https://form.test/wait');
              return [{ type: 'info', label: 'form' }];
            }
          };
        '''),
      ]);
      final gate = rig.runtime.debugGate;
      final layout = rig.runtime.settingsLayout(a, scope: CallScope());
      await rig.eventually(() => rig.http.to('form.test').isNotEmpty);
      expect(gate.debugMarks, 1);
      expect(gate.debugInside, 0);
      // There is room, but a is busy: its stream run waits.
      final fanOut = rig.fanOut(movie('1'));
      await rig.eventually(() => gate.debugWaiting == 1);
      await Future<void>.delayed(const Duration(milliseconds: 200));
      expect(rig.bridge.opened, [a]);
      release.complete();
      expect((await layout).single.label, 'form');
      final last = (await fanOut).last;
      expect(statusOf(last, a).outcome, NuvioRunOutcome.links);
      expect(rig.bridge.opened, [a, a]);
      expect(gate.debugInside, 0);
      expect(gate.debugMarks, 0);
    });

    test("a settings run waiting behind its scraper's working run leaves at "
        'once when cancelled, and gives its mark back', () async {
      final rig = nuvioRig(jsConcurrency: 4);
      final release = Completer<void>();
      rig.http.route('https://a.test/wait', (request, scope) async {
        await release.future;
        return respond(request, body: 'released');
      });
      final [a] = rig.register([
        rig.scraper('a', r'''
          module.exports = {
            getStreams: async function () {
              await fetch('https://a.test/wait');
              return [];
            },
            onSettings: function () {
              return [{ type: 'info', label: 'form' }];
            }
          };
        '''),
      ]);
      final gate = rig.runtime.debugGate;
      final fanOut = rig.fanOut(movie('1'));
      await rig.eventually(() => rig.http.to('a.test').isNotEmpty);
      final scope = CallScope();
      final layout = rig.runtime.settingsLayout(a, scope: scope);
      // Its slot opens; its call waits for the pool's turn of a's
      // namespace, behind the working run.
      await rig.eventually(() => rig.bridge.opened.length == 2);
      expect(gate.debugMarks, 2);
      final watch = Stopwatch()..start();
      scope.cancel();
      await expectLater(layout, throwsA(isA<ExtensionCancelled>()));
      expect(watch.elapsed, lessThan(const Duration(milliseconds: 500)));
      await rig.eventually(() => rig.bridge.open == 1);
      expect(gate.debugMarks, 1);
      release.complete();
      await fanOut;
      expect(gate.debugInside, 0);
      expect(gate.debugMarks, 0);
    });

    test('every place and busy mark is given back exactly once: on success, '
        'on failure, and on a cancel', () async {
      final rig = nuvioRig(runBudget: const Duration(seconds: 1));
      rig.http
        ..hold('https://held.test/x')
        ..hold('https://also.test/x')
        ..hold('https://hung.test/x');
      final [ok, error, slow, form, broken, held, also, hung] = rig.register([
        rig.scraper('ok', oneStream('ok')),
        rig.scraper('error', r'''
          module.exports = { getStreams: function () { throw new Error('no'); } };
        '''),
        rig.scraper('slow', neverAnswers),
        rig.scraper('form', r'''
          module.exports = { onSettings: function () {
            return [{ type: 'info', label: 'form' }];
          } };
        '''),
        rig.scraper('broken', r'''
          module.exports = { onSettings: function () { throw new Error('no'); } };
        '''),
        rig.scraper('held', afterFetch('https://held.test/x')),
        rig.scraper('also', afterFetch('https://also.test/x')),
        rig.scraper('hung', r'''
          module.exports = { onSettings: async function () {
            await fetch('https://hung.test/x');
            return [];
          } };
        '''),
      ]);
      final gate = rig.runtime.debugGate;
      void allBack() {
        expect(gate.debugInside, 0);
        expect(gate.debugMarks, 0);
        expect(gate.debugWaiting, 0);
      }

      // Success and failure.
      final done = (await rig.fanOut(movie('1'), only: {ok, error, slow})).last;
      expect(statusOf(done, ok).outcome, NuvioRunOutcome.links);
      expect(statusOf(done, error).outcome, NuvioRunOutcome.failed);
      expect(statusOf(done, slow).failure, isA<ExtensionTimedOut>());
      expect(await rig.runtime.settingsLayout(form, scope: CallScope()), [
        isA<NuvioSettingsField>(),
      ]);
      await expectLater(
        rig.runtime.settingsLayout(broken, scope: CallScope()),
        throwsA(isA<ExtensionFailed>()),
      );
      allBack();

      // A cancel: a run inside, one waiting, and a settings run working.
      // Both stream runs hold their fetch, whichever goes in first.
      final scope = CallScope();
      final cancelled = rig.runtime
          .streams(movie('2'), scope: scope, only: {held, also})
          .toList();
      await rig.eventually(
        () => gate.debugInside == 1 && gate.debugWaiting == 1,
      );
      final formScope = CallScope();
      final hanging = rig.runtime.settingsLayout(hung, scope: formScope);
      await rig.eventually(() => rig.http.to('hung.test').isNotEmpty);
      expect(gate.debugMarks, 2);
      scope.cancel();
      formScope.cancel();
      await cancelled;
      await expectLater(hanging, throwsA(isA<ExtensionCancelled>()));
      await rig.eventually(() => rig.bridge.open == 0);
      allBack();
    });

    test('close() gives back every place and busy mark: of runs inside, '
        'waiting, and settings runs', () async {
      final rig = nuvioRig();
      rig.http
        ..hold('https://held.test/x')
        ..hold('https://also.test/x')
        ..hold('https://hung.test/x');
      // Both stream runs hold their fetch, whichever goes in first.
      final [held, also, hung] = rig.register([
        rig.scraper('held', afterFetch('https://held.test/x')),
        rig.scraper('also', afterFetch('https://also.test/x')),
        rig.scraper('hung', r'''
          module.exports = { onSettings: async function () {
            await fetch('https://hung.test/x');
            return [];
          } };
        '''),
      ]);
      final gate = rig.runtime.debugGate;
      final fanOut = rig.runtime
          .streams(movie('1'), scope: CallScope(), only: {held, also})
          .toList();
      await rig.eventually(
        () => gate.debugInside == 1 && gate.debugWaiting == 1,
      );
      final hanging = rig.runtime.settingsLayout(hung, scope: CallScope());
      await rig.eventually(() => rig.http.to('hung.test').isNotEmpty);
      expect(gate.debugMarks, 2);
      await rig.runtime.close();
      expect(rig.bridge.open, 0);
      await fanOut;
      await expectLater(hanging, throwsA(isA<ExtensionCancelled>()));
      await rig.eventually(
        () =>
            gate.debugInside == 0 &&
            gate.debugMarks == 0 &&
            gate.debugWaiting == 0,
      );
      // The waiting run never opened.
      expect(rig.bridge.opened, hasLength(2));
      expect(rig.bridge.opened.last, hung);
    });
  });

  group('cancels (Ruling 2E-9)', () {
    /// [count] scrapers, each holding its fetch until its scope is
    /// cancelled.
    List<ExtensionId> heldScrapers(NuvioRig rig, int count) {
      final names = [for (var i = 1; i <= count; i++) 's$i'];
      for (final name in names) {
        rig.http.hold('https://$name.test/x');
      }
      return rig.register([
        for (final name in names)
          rig.scraper(name, afterFetch('https://$name.test/x')),
      ]);
    }

    test(
      'Review Focus 3: a cancel in the middle of a fan-out of six on the '
      'low class closes the running slot and ends its request, starts no '
      'queued run, caches nothing, and the next fan-out starts at once',
      () async {
        final rig = nuvioRig();
        final ids = heldScrapers(rig, 6);
        final scope = CallScope();
        final snapshots = <NuvioStreamsProgress>[];
        final ended = rig.runtime
            .streams(movie('603'), scope: scope)
            .listen(snapshots.add)
            .asFuture<void>();
        // Whichever run got its code first is past the gate, holding its
        // fetch.
        await rig.eventually(() => rig.scraperRequests.isNotEmpty);
        final held = rig.scraperRequests.single;
        final running = rig.bridge.opened.single;
        expect(held.request.url.host, '${running.id.split('/').last}.test');

        scope.cancel();
        await ended;
        // The running slot is closed, and its held request's scope cancelled.
        await rig.eventually(() => rig.bridge.open == 0);
        expect(rig.bridge.closed, [running]);
        expect(held.scope.isCancelled, isTrue);
        // No queued run opens.
        await Future<void>.delayed(const Duration(milliseconds: 500));
        expect(rig.bridge.opened, [running]);
        expect(rig.scraperRequests, hasLength(1));
        // No snapshot after the cancel: the last one shows that run running.
        expect(snapshots.last.isLoading, isTrue);
        expect(
          statusOf(snapshots.last, running).outcome,
          NuvioRunOutcome.running,
        );
        // Nothing is cached.
        expect(rig.runtime.debugResultCache.length, 0);

        // The next fan-out's first run starts at once: the gate's place came
        // back.
        for (var i = 1; i <= 6; i++) {
          rig.http.answer('https://s$i.test/x', body: 'page');
        }
        final watch = Stopwatch()..start();
        final next = rig.fanOut(movie('603'));
        await rig.eventually(
          () => rig.bridge.opened.length == 2,
          within: const Duration(seconds: 3),
        );
        expect(watch.elapsed, lessThan(const Duration(seconds: 2)));
        final last = (await next).last;
        expect(rig.bridge.opened, hasLength(7));
        for (final id in ids) {
          expect(statusOf(last, id).outcome, NuvioRunOutcome.links);
        }
      },
    );

    test('a cancel of the subscription closes the running slot and starts '
        'no queued run', () async {
      final rig = nuvioRig();
      final ids = heldScrapers(rig, 3);
      final subscription = rig.runtime
          .streams(movie('1'), scope: CallScope())
          .listen((_) {});
      await rig.eventually(() => rig.scraperRequests.isNotEmpty);
      final running = rig.bridge.opened.single;
      expect(ids, contains(running));
      await subscription.cancel();
      await rig.eventually(() => rig.bridge.open == 0);
      expect(rig.scraperRequests.single.scope.isCancelled, isTrue);
      await Future<void>.delayed(const Duration(milliseconds: 300));
      expect(rig.bridge.opened, [running]);
      expect(rig.runtime.debugResultCache.length, 0);
    });

    test('a run waiting at the gate leaves it at once when cancelled, takes '
        'nothing, and never opens', () async {
      final rig = nuvioRig();
      final release = Completer<void>();
      rig.http.route('https://x.test/wait', (request, scope) async {
        await release.future;
        return respond(request, body: 'released');
      });
      final [x, a] = rig.register([
        rig.scraper('x', afterFetch('https://x.test/wait')),
        rig.scraper('a', oneStream('a')),
      ]);
      final gate = rig.runtime.debugGate;
      final holding = rig.fanOut(movie('1'), only: {x});
      await rig.eventually(() => rig.http.to('x.test').isNotEmpty);
      final scope = CallScope();
      final waiting = rig.fanOut(movie('1'), scope: scope, only: {a});
      await rig.eventually(() => gate.debugWaiting == 1);
      scope.cancel();
      await waiting;
      expect(gate.debugWaiting, 0);
      expect(gate.debugInside, 1);
      expect(gate.debugMarks, 1);
      release.complete();
      await holding;
      await Future<void>.delayed(const Duration(milliseconds: 200));
      expect(rig.bridge.opened, [x]);
      expect(gate.debugInside, 0);
      expect(gate.debugMarks, 0);
    });

    test("Review Focus 3, during a load: a cancel while a scraper's top "
        'level loops closes its slot within 2 s, and the next fan-out starts '
        'at once', () async {
      final rig = nuvioRig();
      final [loop, quick] = rig.register([
        rig.scraper('loop', 'while (true) {}\nmodule.exports = {};'),
        rig.scraper('quick', oneStream('quick')),
      ]);
      final scope = CallScope();
      final ended = rig.runtime
          .streams(movie('1'), scope: scope, only: {loop})
          .toList();
      await rig.eventually(() => rig.bridge.opened.isNotEmpty);
      // Let the load start its loop.
      await Future<void>.delayed(const Duration(milliseconds: 500));
      final watch = Stopwatch()..start();
      scope.cancel();
      await ended;
      await rig.eventually(
        () => rig.bridge.open == 0,
        within: const Duration(seconds: 20),
      );
      expect(watch.elapsed, lessThan(const Duration(seconds: 2)));
      expect(rig.bridge.closed, [loop]);
      // The low class's one place came back with the slot.
      final next = Stopwatch()..start();
      final fanOut = rig.fanOut(movie('1'), only: {quick});
      await rig.eventually(
        () => rig.bridge.opened.length == 2,
        within: const Duration(seconds: 5),
      );
      expect(next.elapsed, lessThan(const Duration(seconds: 2)));
      final last = (await fanOut).last;
      expect(statusOf(last, quick).outcome, NuvioRunOutcome.links);
    });

    test('a run whose answer comes as its fan-out is cancelled keeps '
        'nothing, and shows nothing', () async {
      final rig = nuvioRig();
      final [a] = rig.register([rig.scraper('a', oneStream('a'))]);
      final scope = CallScope();
      // The slot closes once the call has answered, and the cancel lands
      // there, before the answer is read.
      rig.bridge.onClose = (_) => scope.cancel();
      final snapshots = await rig.fanOut(movie('1'), scope: scope);
      expect(rig.bridge.closed, [a]);
      expect(snapshots.every((s) => s.streams.isEmpty), isTrue);
      expect(snapshots.last.isLoading, isTrue);
      expect(rig.runtime.debugResultCache.length, 0);
    });

    test('a cancel while a run waits for its code or its load opens nothing, '
        'or closes what it opened', () async {
      final rig = nuvioRig();
      // The code's fetch is held: the run holds no turn's work, no place and
      // no slot yet.
      rig.http.hold('https://repo.test/a.js');
      final [a] = rig.register([
        {'id': 'a', 'name': 'A', 'version': '1.0.0', 'filename': 'a.js'},
      ]);
      final scope = CallScope();
      final ended = rig.runtime.streams(movie('1'), scope: scope).toList();
      await rig.eventually(() => rig.http.to('repo.test').isNotEmpty);
      scope.cancel();
      await ended;
      expect(rig.http.to('repo.test').single.scope.isCancelled, isTrue);
      expect(rig.bridge.opened, isEmpty);
      // It held nothing: the next fan-out runs.
      rig.http.answer('https://repo.test/a.js', body: oneStream('a'));
      final last = (await rig.fanOut(movie('1'))).last;
      expect(statusOf(last, a).outcome, NuvioRunOutcome.links);
    });
  });

  test('Review Focus 4, across scrapers: what one run leaves in its realm is '
      "absent from another scraper's run, and from its own next run, on the "
      'one worker', () async {
    final rig = nuvioRig();
    final [a, b] = rig.register([
      rig.scraper('a', r'''
        module.exports = { getStreams: function () {
          var seen = typeof globalThis.leaked;
          globalThis.leaked = 'from a';
          leakedVar = 'from a';
          Array.prototype.leakedMethod = function () { return 1; };
          localStorage.setItem('leaked', 'from a');
          return [{ url: 'https://cdn.test/a', name: seen }];
        } };
      '''),
      rig.scraper('b', r'''
        module.exports = { getStreams: function () {
          return [{ url: 'https://cdn.test/b', name: [
            typeof globalThis.leaked,
            typeof globalThis.leakedVar,
            typeof [].leakedMethod,
            String(localStorage.getItem('leaked'))
          ].join('|') }];
        } };
      '''),
    ]);
    String? nameOf(NuvioStreamsProgress progress, ExtensionId id) =>
        progress.streams.singleWhere((stream) => stream.scraper == id).name;
    final first = (await rig.fanOut(movie('1'))).last;
    expect(nameOf(first, a), 'undefined');
    expect(nameOf(first, b), 'undefined|undefined|undefined|null');
    final again = (await rig.fanOut(movie('1'), fresh: true)).last;
    expect(nameOf(again, a), 'undefined');
    expect(nameOf(again, b), 'undefined|undefined|undefined|null');
    // One worker ran all four, each in a slot of its own.
    expect(rig.spawns, 1);
    expect(rig.bridge.opened, hasLength(4));
  });

  test('Review Focus 2, at the runtime: on the low class a scraper looping '
      'forever in getStreams ends ExtensionTimedOut, gives its place back, and '
      'the next run starts on the same worker', () async {
    final rig = nuvioRig(runBudget: const Duration(seconds: 1));
    final [loop, next] = rig.register([
      rig.scraper(
        'loop',
        'module.exports = { getStreams: function () { for (;;) {} } };',
      ),
      rig.scraper('next', oneStream('next')),
    ]);
    // next's code arrives once the loop is past the gate, so the loop takes
    // the place first.
    final nextCode = Completer<void>();
    rig.http.route('https://repo.test/next.js', (request, scope) async {
      await nextCode.future;
      return respond(request, body: oneStream('next'));
    });
    final watch = Stopwatch()..start();
    final fanOut = rig.fanOut(movie('1'));
    await rig.eventually(() => rig.bridge.opened.isNotEmpty);
    expect(rig.bridge.opened, [loop]);
    nextCode.complete();
    final last = (await fanOut).last;
    expect(statusOf(last, loop).outcome, NuvioRunOutcome.failed);
    expect(statusOf(last, loop).failure, isA<ExtensionTimedOut>());
    expect(statusOf(last, next).outcome, NuvioRunOutcome.links);
    expect(rig.bridge.opened, [loop, next]);
    expect(rig.bridge.maxOpen, 1);
    // The worker lived: one served both.
    expect(rig.spawns, 1);
    expect(rig.reports, isEmpty);
    expect(watch.elapsed, lessThan(const Duration(seconds: 8)));
  });

  test('Review Focus 5: a TMDB key and a debridKey reach no log line, '
      'failure message, cache key or check source, across success, {error}, '
      'timeout and cancel', () async {
    const key = 'tmdb-K3Y-0123456789abcdef';
    const debrid = 's3cr3t';
    final rig = nuvioRig(
      jsConcurrency: 4,
      runBudget: const Duration(seconds: 1),
    );
    rig.tmdbKey = key;
    const secretFetch = '''
      fetch('https://NAME.test/x?key=' + TMDB_API_KEY + '&debrid=' +
          SCRAPER_SETTINGS.debridKey)
    ''';
    final [ok, error, slow, held, printer] = rig.register([
      rig.scraper(
        'ok',
        '''
        module.exports = { getStreams: async function () {
          await ${secretFetch.replaceAll('NAME', 'ok')};
          return [{ url: 'https://cdn.test/ok', name: 'ok' }];
        } };
      ''',
        extra: {'hasSettings': true},
      ),
      rig.scraper(
        'error',
        r'''
        module.exports = { getStreams: function () {
          throw new Error('refused ' + SCRAPER_SETTINGS.debridKey + ' for ' +
              TMDB_API_KEY);
        } };
      ''',
        extra: {'hasSettings': true},
      ),
      rig.scraper('slow', neverAnswers, extra: {'hasSettings': true}),
      rig.scraper(
        'held',
        '''
        module.exports = { getStreams: async function () {
          await ${secretFetch.replaceAll('NAME', 'held')};
          return [];
        } };
      ''',
        extra: {'hasSettings': true},
      ),
      // Its console: the worker scrubs every line (Ruling 2E-60).
      rig.scraper(
        'printer',
        r'''
        module.exports = { getStreams: function () {
          console.log('settings', SCRAPER_SETTINGS);
          console.log('tmdb', TMDB_API_KEY);
          console.log(JSON.stringify({ debridKey: SCRAPER_SETTINGS.debridKey }));
          return [];
        } };
      ''',
        extra: {'hasSettings': true},
      ),
    ]);
    for (final id in ['ok', 'error', 'slow', 'held', 'printer']) {
      await rig.runtime.saveSettings(rig.idOf(id), {'debridKey': debrid});
    }
    rig.http
      ..answer('https://ok.test/x')
      ..hold('https://held.test/x')
      // A failed lookup, its key in its query.
      ..answer('https://api.themoviedb.org/3/find/tt9', status: 500);

    // Success, {error} and timeout, in one fan-out.
    final done = (await rig.fanOut(
      movie('tt9'),
      only: {ok, error, slow, printer},
    )).last;
    // The printer's three lines reached the debug log, scrubbed.
    await rig.eventually(
      () => rig.debugLogs.where((line) => line.contains('printer')).length >= 3,
    );
    final printed = [
      for (final line in rig.debugLogs)
        if (line.contains('printer')) line,
    ];
    expect(printed.where((line) => line.contains('<redacted>')), hasLength(3));
    expect(statusOf(done, ok).outcome, NuvioRunOutcome.links);
    expect(statusOf(done, error).failure, isA<ExtensionFailed>());
    expect(statusOf(done, slow).failure, isA<ExtensionTimedOut>());
    // The scraper's words, its secrets taken out.
    expect(
      statusOf(done, error).failure!.message,
      'refused <redacted> for <redacted>',
    );

    // Cancel.
    final scope = CallScope();
    final cancelled = rig.runtime
        .streams(movie('1'), scope: scope, only: {held})
        .toList();
    await rig.eventually(() => rig.http.to('held.test').isNotEmpty);
    scope.cancel();
    await cancelled;
    await rig.eventually(() => rig.bridge.open == 0);

    // The secrets reached the scrapers' requests, so a leak would show.
    final okQuery = rig.http.to('ok.test').single.request.url.query;
    expect(okQuery, allOf(contains(key), contains(debrid)));
    // The ok scraper's answer and the printer's empty one.
    expect(rig.runtime.debugResultCache.length, 2);

    final failures = [for (final status in done.statuses) ?status.failure];
    expect(failures, hasLength(2));
    final told = [
      ...rig.allLogs,
      for (final failure in failures) ...[failure.message, '$failure'],
      for (final kept in rig.runtime.debugResultCache.keys) '$kept',
      for (final sent in rig.http.sent) ?sent.request.checkSource,
      for (final ask in [...rig.clearance.solves, ...rig.clearance.pageChecks])
        ?ask.checkSource,
      for (final snapshot in rig.bridge.snapshots) snapshot['checkSource']!,
    ];
    expect(told, isNotEmpty);
    for (final text in told) {
      expect(text, isNot(contains(key)));
      expect(text, isNot(contains(debrid)));
    }
    // The failed lookup was logged, by its host.
    expect(
      rig.logs.where((line) => line.contains('api.themoviedb.org')),
      hasLength(1),
    );
    // Each run's check source is its label.
    expect(
      {
        for (final sent in [
          ...rig.http.to('ok.test'),
          ...rig.http.to('held.test'),
        ])
          sent.request.checkSource,
      },
      {ok.label, held.label},
    );
  });

  test("a failure's text holds no secret in any shape it may take: whole, "
      'JSON-escaped, or cut short at its end', () async {
    final rig = nuvioRig(jsConcurrency: 4);
    const quoted = r'k3y"with\quote';
    const long = 'abcdefghijklmnopqrstuvwxyz0123456789ABCD';
    final [json, cut] = rig.register([
      // A thrown object whose message is no text: its JSON is told.
      rig.scraper(
        'json',
        r'''
        module.exports = { getStreams: function () {
          throw { message: { said: SCRAPER_SETTINGS.debridKey } };
        } };
      ''',
        extra: {'hasSettings': true},
      ),
      // A load that fails: the pool's text, cut at 500 characters, in the
      // middle of the secret.
      rig.scraper(
        'cut',
        "throw new Error(new Array(471).join('y') + "
            'SCRAPER_SETTINGS.debridKey);',
        extra: {'hasSettings': true},
      ),
    ]);
    await rig.runtime.saveSettings(json, {'debridKey': quoted});
    await rig.runtime.saveSettings(cut, {'debridKey': long});
    final last = (await rig.fanOut(movie('1'))).last;
    final jsonText = statusOf(last, json).failure!.message;
    expect(jsonText, '{"said":"<redacted>"}');
    // The pool's text, cut at 500 in the middle of the key: its start is
    // taken out, and the rest is told as it is.
    final cutText = statusOf(last, cut).failure!.message;
    expect(cutText, 'Error: ${'y' * 470}<redacted>');
    expect(cutText, isNot(contains(long.substring(0, 4))));
  });

  test("a failure tells 500 characters of its scraper's words, after the "
      'redaction: a quoted credential crossing 500 characters and the longest '
      "secret is redacted whole, and a long error's 500 are told", () async {
    final rig = nuvioRig(jsConcurrency: 4);
    rig.tmdbKey = 'tmdb-K3Y-0123456789abcdef';
    final [quoted, long] = rig.register([
      rig.scraper('quoted', r'''
        module.exports = { getStreams: function () {
          throw new Error('x'.repeat(470) + '{"access_token":"' +
              'T'.repeat(900) + '"}');
        } };
      '''),
      rig.scraper('long', r'''
        module.exports = { getStreams: function () {
          throw new Error('z'.repeat(1000));
        } };
      '''),
    ]);
    final last = (await rig.fanOut(movie('1'))).last;
    expect(
      statusOf(last, quoted).failure!.message,
      '${'x' * 470}{"access_token":"<redacted>"}',
    );
    expect(statusOf(last, long).failure!.message, 'z' * 500);
  });

  test("a scraper's 8 MiB error, with no key and no settings, is told from "
      'its first 64 KiB', () async {
    final rig = nuvioRig(runBudget: const Duration(seconds: 30));
    final [huge] = rig.register([
      rig.scraper('huge', r'''
        module.exports = { getStreams: function () {
          var unit = 'token=https://a.test/x?api_key=1 cookie: z ';
          throw new Error(unit.repeat(Math.ceil(8 * 1024 * 1024 / unit.length)));
        } };
      '''),
    ]);
    final last = (await rig.fanOut(movie('1'))).last;
    final told = statusOf(last, huge).failure!.message;
    expect(told, startsWith('token=<redacted>'));
    expect(told, isNot(contains('api_key=1')));
    expect(told.length, lessThanOrEqualTo(500));
  });

  test("the result cache's key reads the settings in any key order: saved "
      'again in another order, they are the same settings', () async {
    final rig = nuvioRig();
    final [a] = rig.register([
      rig.scraper('a', settingsEcho, extra: {'hasSettings': true}),
    ]);
    await rig.v2Left(
      'a',
      '{"debridKey":"x","quality":{"max":"1080p","min":"480p"}}',
    );
    final first = (await rig.fanOut(movie('1'))).last;
    expect(statusOf(first, a).outcome, NuvioRunOutcome.links);
    // Written in another order, past saveSettings, which would drop it.
    await rig.v2Left(
      'a',
      '{"quality":{"min":"480p","max":"1080p"},"debridKey":"x"}',
    );
    final again = (await rig.fanOut(movie('1'))).last;
    expect(again.streams.single.name, first.streams.single.name);
    expect(rig.bridge.opened, hasLength(1));
    // Other values are other settings.
    await rig.v2Left(
      'a',
      '{"quality":{"min":"480p","max":"720p"},"debridKey":"x"}',
    );
    await rig.fanOut(movie('1'));
    expect(rig.bridge.opened, hasLength(2));
  });

  group('Review Focus 1: a check a person works through', () {
    test('a run whose fetch meets a check held 3 s finishes with its '
        'streams, on a run budget of 2 s', () async {
      final rig = nuvioRig(
        runBudget: const Duration(seconds: 2),
        maxCheckWait: const Duration(seconds: 4),
      );
      final [a] = rig.register([
        rig.scraper('a', r'''
          module.exports = { getStreams: async function (tmdbId) {
            var r = await fetch('https://a.test/page');
            var text = await r.text();
            return [{ url: 'https://cdn.test/' + tmdbId + '/' + r.status,
                      name: text, title: 'ok:' + r.ok }];
          } };
        '''),
      ]);
      rig.http.checkWait(
        'https://a.test/page',
        wait: const Duration(seconds: 3),
        body: 'passed',
      );
      final watch = Stopwatch()..start();
      final last = (await rig.fanOut(movie('1'))).last;
      expect(statusOf(last, a).outcome, NuvioRunOutcome.links);
      final stream = last.streams.single;
      expect(stream.url, 'https://cdn.test/1/200');
      expect(stream.name, 'passed');
      expect(stream.title, 'ok:true');
      expect(watch.elapsed, greaterThan(const Duration(seconds: 3)));
    });

    test('a run whose holds pass 4 s ends typed, ExtensionTimedOut, long '
        "before the scheduler's backstop", () async {
      final rig = nuvioRig(
        runBudget: const Duration(seconds: 2),
        maxCheckWait: const Duration(seconds: 4),
      );
      final [a] = rig.register([
        rig.scraper('a', afterFetch('https://a.test/page')),
      ]);
      rig.http.checkWait('https://a.test/page');
      final watch = Stopwatch()..start();
      final last = (await rig.fanOut(movie('1'))).last;
      final status = statusOf(last, a);
      expect(status.outcome, NuvioRunOutcome.failed);
      expect(status.failure, isA<ExtensionTimedOut>());
      // 2 s of its own time, and the 4 s it was held; the backstop is 21 s.
      expect(watch.elapsed, greaterThan(const Duration(seconds: 5)));
      expect(watch.elapsed, lessThan(const Duration(seconds: 15)));
      await rig.eventually(
        () => rig.http.to('a.test').single.scope.isCancelled,
      );
    });
  });

  group('where a scraper runs', () {
    test("a spawn failure fails every target ExtensionCrashed(spawn), and "
        'nothing evaluates on the test isolate', () async {
      final rig = nuvioRig(jsConcurrency: 4);
      final ids = rig.register([
        for (final name in ['a', 'b', 'c']) rig.scraper(name, probing),
      ]);
      rig
        ..failSpawn = IsolateSpawnException('injected')
        ..spawnDelay = const Duration(milliseconds: 300);
      final engines = runtimeOpaques.length;
      final last = (await rig.fanOut(movie('1'))).last;
      for (final id in ids) {
        expect(statusOf(last, id).outcome, NuvioRunOutcome.failed);
        expect(statusOf(last, id).failure, crashed('spawn'));
      }
      expect(last.streams, isEmpty);
      expect(
        runtimeOpaques.length,
        engines,
        reason: 'a runtime was built on the test isolate',
      );
      expect(rig.bridge.opened, isEmpty);
    });

    test(
      'a run evaluates on a worker isolate: the probe channel names it',
      () async {
        final rig = nuvioRig();
        rig.register([rig.scraper('a', probing)]);
        final engines = runtimeOpaques.length;
        final last = (await rig.fanOut(movie('1'))).last;
        final name = last.streams.single.name!;
        expect(name, startsWith('js-worker-'));
        expect(name, isNot(Isolate.current.debugName));
        expect(runtimeOpaques.length, engines);
      },
    );
  });
}
