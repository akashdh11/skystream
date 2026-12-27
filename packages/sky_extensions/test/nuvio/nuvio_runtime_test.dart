// The Nuvio runtime (plan 2E-6): the registry and its switches, a run's
// snapshot, call and failures, settings, and the hooks, on a real pool (see
// nuvio_rig.dart). Ported from v2: "runtime gating" and the overrides
// (`test/core/nuvio/nuvio_test.dart`), and "loading the repositories does not
// start a refresh of its own" (`nuvio_repository_update_test.dart`).
@Timeout(Duration(seconds: 120))
library;

import 'dart:async' show unawaited;
import 'dart:io' show File;
import 'dart:isolate' show Isolate;

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_data/sky_data.dart'
    show ExtensionIds, NuvioSettingsRow, NuvioSettingsStore;
import 'package:sky_extensions/sky_extensions.dart';
import 'package:sky_extensions/src/nuvio/nuvio_runtime.dart'
    show debugNuvioFailureToldOn, nuvioFailureText;
import 'package:sky_extensions/src/nuvio/nuvio_secrets.dart';
import 'package:sky_test/thread_time.dart';

import '../support/registry_reader.dart';
import 'nuvio_name_rows.dart';
import 'nuvio_rig.dart';

void main() {
  test('one that hung twice, and was switched off and on, has its row again: '
      'it does not run before the app starts again', () async {
    final rig = nuvioRig(
      runBudget: const Duration(seconds: 1),
      wedgeWait: const Duration(milliseconds: 300),
    );
    final [id, other] = rig.register([
      rig.scraper('spins', '''
module.exports = {
  getStreams: function () {
    sendMessage('test_spin', JSON.stringify({ ms: 4000 }));
    return [];
  }
};
'''),
      rig.scraper('other', oneStream('other')),
    ]);
    for (var hung = 1; hung <= 2; hung++) {
      await rig.fanOut(movie('$hung'), only: {id});
      await rig.eventually(
        () => rig.reports.length == hung,
        within: const Duration(seconds: 10),
      );
    }
    await rig.eventually(() async => (await rig.failures.list()).isNotEmpty);
    final row = (await rig.failures.list()).single;
    expect(loadFaultOf(row.message).fault.code, CatalogFaultCode.hung);

    // The store takes the row with the switch.
    await rig.failures.clear(id);
    rig.runtime.setChoices({id: false, other: true});
    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect(await rig.failures.list(), isEmpty);
    rig.runtime.setChoices({id: true, other: true});
    await rig.eventually(() async => (await rig.failures.list()).isNotEmpty);
    expect((await rig.failures.list()).single.id, id);
  });

  group('the registry', () {
    test('registering repositories fetches nothing (v2: loading the '
        'repositories does not start a refresh of its own)', () async {
      final rig = nuvioRig();
      rig.runtime
        ..setRepositories([
          rig.repository([rig.scraper('a', oneStream('a'))]),
          rig.repository(
            [rig.scraper('b', oneStream('b'))],
            url: 'https://other.test/manifest.json',
            position: 1,
          ),
        ])
        ..setChoices({rig.idOf('a'): true})
        ..setEnabled(true);
      await pumpEventQueue();
      expect(rig.http.sent, isEmpty);
      expect(rig.scheduler.calls, isEmpty);
      expect(rig.spawns, 0);
      expect(rig.bridge.opened, isEmpty);
      expect([for (final s in rig.runtime.scrapers) s.scraperId], ['a', 'b']);
    });

    test("every entry of every repository, in the repositories' order; a "
        'repository with no manifest lists none', () {
      final rig = nuvioRig();
      rig.runtime.setRepositories([
        rig.repository(
          [rig.scraper('late', noStreams)],
          url: 'https://late.test/manifest.json',
          position: 2,
        ),
        const NuvioRepository(
          manifestUrl: 'https://empty.test/manifest.json',
          position: 0,
        ),
        rig.repository([
          rig.scraper('x', noStreams),
          rig.scraper('x', noStreams, extra: {'filename': 'x-2.js'}),
        ], position: 1),
      ]);
      expect(
        [for (final s in rig.runtime.scrapers) s.filename],
        ['x.js', 'x-2.js', 'late.js'],
      );
      expect(rig.runtime.scrapers.first.id, rig.idOf('x'));
    });

    test('switched off, no scraper is active, and a fan-out answers no '
        'target', () async {
      final rig = nuvioRig();
      rig.register([rig.scraper('a', oneStream('a'))]);
      rig.runtime.setEnabled(false);
      expect(rig.runtime.activeScrapers, isEmpty);
      expect(rig.runtime.scrapers, hasLength(1));
      final snapshots = await rig.fanOut(movie('603'));
      expect(snapshots, hasLength(1));
      expect(snapshots.single.isLoading, isFalse);
      expect(snapshots.single.statuses, isEmpty);
      expect(snapshots.single.streams, isEmpty);
      expect(rig.bridge.opened, isEmpty);
      rig.runtime.setEnabled(true);
      expect(rig.runtime.activeScrapers, hasLength(1));
    });

    test('a false choice row is off, a true row is on, and no row lets the '
        'manifest decide (v2: a manifest-disabled plugin can be turned on; '
        'switching off always wins)', () {
      final rig = nuvioRig();
      final [onOff, offOn, on, off] = rig.register([
        rig.scraper('a', noStreams),
        rig.scraper('b', noStreams, extra: {'enabled': false}),
        rig.scraper('c', noStreams),
        rig.scraper('d', noStreams, extra: {'enabled': false}),
      ]);
      List<ExtensionId> active() => [
        for (final s in rig.runtime.activeScrapers) s.id,
      ];
      expect(active(), [onOff, on]);
      rig.runtime.setChoices({onOff: false, offOn: true});
      expect(active(), [offOn, on]);
      rig.runtime.setChoices({on: false, off: true});
      expect(active(), [onOff, off]);
      rig.runtime.setChoices(const {});
      expect(active(), [onOff, on]);
    });

    test('a scraper this platform does not support is excluded, whatever its '
        'switch says', () {
      final entries = [
        {
          'supportedPlatforms': ['ios'],
        },
        {
          'disabledPlatforms': ['Android'],
        },
        {
          'supportedPlatforms': ['ANDROID', 'ios'],
        },
        {
          'supportedPlatforms': ['android'],
          'disabledPlatforms': ['android'],
        },
        <String, Object?>{},
      ];
      final android = nuvioRig();
      final ids = android.register([
        for (final (i, extra) in entries.indexed)
          android.scraper('p$i', noStreams, extra: extra),
      ]);
      expect(
        [for (final s in android.runtime.activeScrapers) s.id],
        [ids[2], ids[4]],
      );
      android.runtime.setChoices({ids[0]: true, ids[1]: true});
      expect(
        [for (final s in android.runtime.activeScrapers) s.id],
        [ids[2], ids[4]],
      );
      // A runtime of another platform, over the same parts.
      final ios = NuvioRuntime(
        pool: android.pool,
        scheduler: android.scheduler,
        http: android.http,
        vault: android.vault,
        code: android.code,
        tmdbKey: () => '',
        platform: 'ios',
        ramClass: RamClass.low,
      );
      addTearDown(ios.close);
      ios.setRepositories([
        android.repository([
          for (final (i, extra) in entries.indexed)
            android.scraper('p$i', noStreams, extra: extra),
        ]),
      ]);
      expect(
        [for (final s in ios.activeScrapers) s.scraperId],
        // p3 names Android alone, and Android's own refusal is no matter.
        ['p0', 'p1', 'p2', 'p4'],
      );
    });

    test('per id, the first entry supported here and switched on is taken '
        '(Ruling 2E-23)', () {
      final rig = nuvioRig();
      rig.register([
        rig.scraper(
          'x',
          noStreams,
          extra: {
            'filename': 'x-ios.js',
            'supportedPlatforms': ['ios'],
          },
        ),
        rig.scraper('x', noStreams, extra: {'filename': 'x-android.js'}),
        rig.scraper('x', noStreams, extra: {'filename': 'x-later.js'}),
        rig.scraper(
          'y',
          noStreams,
          extra: {'filename': 'y-off.js', 'enabled': false},
        ),
        rig.scraper('y', noStreams, extra: {'filename': 'y-on.js'}),
      ]);
      List<String> active() => [
        for (final s in rig.runtime.activeScrapers) s.filename,
      ];
      expect(active(), ['x-android.js', 'y-on.js']);
      expect(rig.runtime.scrapers, hasLength(5));
      // A choice row switches every entry of its id.
      rig.runtime.setChoices({rig.idOf('x'): false});
      expect(active(), ['y-on.js']);
      rig.runtime.setChoices({rig.idOf('y'): true});
      expect(active(), ['x-android.js', 'y-off.js']);
    });

    test('a case clash is left out of the active scrapers on every platform, '
        'as pickNuvioScrapers picks (Ruling 2H-16)', () {
      final rig = nuvioRig();
      final [upper, lower, x] = rig.register([
        rig.scraper('Foo', noStreams),
        rig.scraper('foo', noStreams),
        rig.scraper('x', noStreams),
      ]);
      List<ExtensionId> active() => [
        for (final s in rig.runtime.activeScrapers) s.id,
      ];
      expect(active(), [upper, x]);
      for (final platform in ['android', 'ios', 'macos', 'windows', 'linux']) {
        final picked = pickNuvioScrapers(
          rig.runtime.repositories,
          const {},
          platform: platform,
        );
        expect([for (final s in picked.active) s.id], [upper, x]);
        expect([for (final s in picked.clashes) s.id], [lower]);
      }
      // With Foo switched off, foo is picked, and clashes with nothing.
      rig.runtime.setChoices({upper: false});
      expect(active(), [lower, x]);
      final picked = pickNuvioScrapers(rig.runtime.repositories, {
        upper: false,
      }, platform: 'android');
      expect(picked.clashes, isEmpty);

      // Only within one manifest; and two entries of one id and version,
      // which share a file, are no clash.
      final apart = pickNuvioScrapers(
        [
          rig.repository([rig.scraper('Foo', noStreams)]),
          rig.repository(
            [
              rig.scraper('foo', noStreams),
              rig.scraper('foo', noStreams, extra: {'filename': 'foo-2.js'}),
            ],
            url: 'https://other.test/manifest.json',
            position: 1,
          ),
        ],
        const {},
        platform: 'android',
      );
      expect([for (final s in apart.active) s.scraperId], ['Foo', 'foo']);
      expect(apart.clashes, isEmpty);
    });
  });

  group('a damaged file (Ruling 2H-16)', () {
    test('a damaged file is fetched again once', () async {
      const damaged = 'function getStreams( {';
      final rig = nuvioRig();
      final [mended, broken] = rig.register([
        rig.scraper('mended', oneStream('mended')),
        // Its host answers damaged code too.
        rig.scraper('broken', damaged),
      ]);
      // Both files are kept, cut short by a write that never finished.
      File fileOf(NuvioScraper scraper) =>
          File('${rig.code.folder.path}/${rig.code.fileNameOf(scraper)}');
      for (final scraper in rig.runtime.scrapers) {
        fileOf(scraper)
          ..parent.createSync(recursive: true)
          ..writeAsStringSync(damaged);
      }
      int fetches(String scraperId) => [
        for (final sent in rig.http.to('repo.test'))
          if (sent.request.url.path == '/$scraperId.js') sent,
      ].length;

      // Its load fails: the file is fetched again, and the good code answers.
      final first = await rig.fanOut(movie('1'), only: {mended});
      expect(statusOf(first.last, mended).outcome, NuvioRunOutcome.links);
      expect(first.last.streams.single.name, 'mended');
      expect(fetches('mended'), 1);
      expect(
        fileOf(rig.runtime.scrapers.first).readAsStringSync(),
        oneStream('mended'),
      );

      // A second damaged answer fails the run, typed, as a load fails.
      final second = await rig.fanOut(movie('1'), only: {broken});
      expect(statusOf(second.last, broken).failure, isA<ExtensionFailed>());
      expect(fetches('broken'), 1);

      // A third run makes no fetch: once per scraper and version.
      final third = await rig.fanOut(movie('2'), only: {broken});
      expect(statusOf(third.last, broken).failure, isA<ExtensionFailed>());
      expect(fetches('broken'), 1);

      // The mended one runs from its file.
      final fourth = await rig.fanOut(movie('3'), only: {mended});
      expect(fourth.last.streams.single.name, 'mended');
      expect(fetches('mended'), 1);

      // A new version is a file of its own, with a try of its own.
      rig.register([
        rig.scraper('mended', oneStream('mended')),
        rig.scraper('broken', damaged, version: '1.0.1'),
      ]);
      final newer = rig.runtime.scrapers.last;
      expect(newer.version, '1.0.1');
      fileOf(newer).writeAsStringSync(damaged);
      final fifth = await rig.fanOut(movie('4'), only: {broken});
      expect(statusOf(fifth.last, broken).failure, isA<ExtensionFailed>());
      expect(fetches('broken'), 2);
      expect(rig.bridge.open, 0);
    });
  });

  group("a run's hold on its code file (Ruling 2H-16)", () {
    test(
      'a run cancelled while it waits at the gate lets its file go',
      () async {
        final rig = nuvioRig();
        final [a, slow] = rig.register([
          rig.scraper('a', oneStream('a')),
          rig.scraper('slow', neverAnswers),
        ]);
        final [aEntry, slowEntry] = rig.runtime.scrapers;
        final file = File(
          '${rig.code.folder.path}/${rig.code.fileNameOf(aEntry)}',
        );
        final keep = {rig.code.fileNameOf(slowEntry)};
        // `slow` takes the gate's one place, and never answers.
        final slowScope = CallScope();
        final slowRun = rig.fanOut(movie('1'), scope: slowScope, only: {slow});
        await rig.eventually(() => rig.bridge.opened.contains(slow));
        // `a` fetches its file, then waits at the gate, holding it.
        final aScope = CallScope();
        final aRun = rig.fanOut(movie('1'), scope: aScope, only: {a});
        await rig.eventually(() => rig.runtime.debugGate.debugWaiting == 1);
        expect(await rig.code.prune(keep), 0, reason: 'held');
        expect(file.existsSync(), isTrue);

        aScope.cancel();
        await aRun;
        expect(await rig.code.prune(keep), 1, reason: 'the cancel let it go');
        expect(file.existsSync(), isFalse);
        slowScope.cancel();
        await slowRun;
      },
    );

    test('a run whose code fetch fails lets its file go', () async {
      final rig = nuvioRig();
      final [a] = rig.register([rig.scraper('a', oneStream('a'))]);
      rig.http.answer('https://repo.test/a.js', status: 404);
      // An empty file is a miss: the run fetches it, and the fetch fails.
      final file =
          File(
              '${rig.code.folder.path}/'
              '${rig.code.fileNameOf(rig.runtime.scrapers.single)}',
            )
            ..parent.createSync(recursive: true)
            ..writeAsStringSync('');

      final snapshots = await rig.fanOut(movie('1'), only: {a});

      expect(
        statusOf(snapshots.last, a).failure,
        isA<ExtensionFailed>().having(
          (failure) => failure.message,
          'message',
          'HTTP 404 from repo.test',
        ),
      );
      expect(await rig.code.prune({}), 1, reason: 'the failure let it go');
      expect(file.existsSync(), isFalse);
    });
  });

  group('a run', () {
    test("its call (v2: the per-plugin budget matches Nuvio's): 60 s on the "
        "worker's deadline, 195 s for the scheduler, on the js lane at the "
        "fan-out's priority", () async {
      final rig = nuvioRig(
        runBudget: const Duration(seconds: 60),
        maxCheckWait: const Duration(minutes: 2),
      );
      final [a] = rig.register([rig.scraper('a', oneStream('a'))]);
      final snapshots = await rig.fanOut(movie('603'));
      expect(statusOf(snapshots.last, a).outcome, NuvioRunOutcome.links);
      final run = rig.scheduler.calls.singleWhere(
        (call) => call.lane == ExtensionLane.js,
      );
      expect(run.extension, a);
      expect(run.timeout, const Duration(seconds: 195));
      expect(run.priority, CallPriority.sources);
      expect(rig.runtime.runBudget, const Duration(seconds: 60));

      final plain = NuvioRuntime(
        pool: rig.pool,
        scheduler: rig.scheduler,
        http: rig.http,
        vault: rig.vault,
        code: rig.code,
        tmdbKey: () => '',
        platform: 'android',
        ramClass: RamClass.low,
      );
      addTearDown(plain.close);
      expect(plain.name, 'nuvio');
      expect(plain.runBudget, const Duration(seconds: 60));
      expect(plain.maxCheckWait, const Duration(minutes: 2));
    });

    test(
      'nothing is rejected up front (v2: runtime gating): a bundle that '
      'names WebAssembly and asks for cheerio-without-node-native runs',
      () async {
        final rig = nuvioRig();
        final [a] = rig.register([
          rig.scraper('a', r'''
          // A dead branch real bundles ship: WebAssembly.instantiate(bytes)
          var cheerio = require('cheerio-without-node-native');
          if (typeof WebAssembly === 'undefined' && false) {
            WebAssembly.instantiate(new Uint8Array(0));
          }
          module.exports = {
            getStreams: function () {
              var $ = cheerio.load('<p>ran</p>');
              return [{ url: 'https://cdn.test/w', name: $('p').text() }];
            }
          };
        '''),
        ]);
        final snapshots = await rig.fanOut(movie('1'));
        expect(statusOf(snapshots.last, a).outcome, NuvioRunOutcome.links);
        expect(snapshots.last.streams.single.name, 'ran');
      },
    );

    test("its snapshot: the scraper, the TMDB key read at the run, a person "
        "waiting at onScreen or sources, checks allowed, the check source, "
        "the HTML budget and the check wait, and the settings only with "
        "hasSettings", () async {
      final rig = nuvioRig(ramClass: RamClass.mid);
      final [a, b] = rig.register([
        rig.scraper('a', oneStream('a')),
        rig.scraper('b', oneStream('b'), extra: {'hasSettings': true}),
      ]);
      await rig.v2Left('a', '{"debridKey":"unused"}');
      await rig.v2Left('b', '{"debridKey":"x"}');
      rig.tmdbKey = 'first-key';
      await rig.fanOut(movie('603'));
      Map<String, String> snapshotOf(String scraperId) => rig.bridge.snapshots
          .lastWhere((snapshot) => snapshot['scraperId'] == scraperId);
      expect(snapshotOf('a'), {
        'scraperId': 'a',
        'scraperName': 'A',
        'tmdbKey': 'first-key',
        'personWaiting': 'true',
        'mayStartChecks': 'true',
        'checkSource': a.label,
        kNuvioHtmlBudgetKey: '${nuvioHtmlBudget(RamClass.mid)}',
        'maxCheckWaitMs': '4000',
      });
      expect(snapshotOf('b'), {
        'scraperId': 'b',
        'scraperName': 'B',
        'settings': '{"debridKey":"x"}',
        kNuvioPasswordsKey: '["x"]',
        'tmdbKey': 'first-key',
        'personWaiting': 'true',
        'mayStartChecks': 'true',
        'checkSource': b.label,
        kNuvioHtmlBudgetKey: '${nuvioHtmlBudget(RamClass.mid)}',
        'maxCheckWaitMs': '4000',
      });

      rig.tmdbKey = 'second-key';
      for (final (priority, waiting) in [
        (CallPriority.onScreen, 'true'),
        (CallPriority.sources, 'true'),
        (CallPriority.background, 'false'),
      ]) {
        await rig.fanOut(
          movie('603'),
          priority: priority,
          only: {a},
          fresh: true,
        );
        expect(snapshotOf('a')['personWaiting'], waiting, reason: '$priority');
        expect(snapshotOf('a')['mayStartChecks'], 'true');
        expect(snapshotOf('a')['tmdbKey'], 'second-key');
      }
    });

    test('its arguments: the resolved id and type as text, the season and '
        'the episode as numbers or null', () async {
      final rig = nuvioRig();
      final [a] = rig.register([
        rig.scraper('a', r'''
          module.exports = {
            getStreams: function (tmdbId, mediaType, season, episode) {
              return [{ url: 'https://cdn.test/args', name: JSON.stringify([
                typeof tmdbId, tmdbId, typeof mediaType, mediaType,
                typeof season, season === undefined ? 'none' : season,
                typeof episode, episode === undefined ? 'none' : episode
              ]) }];
            }
          };
        '''),
      ]);
      final film = await rig.fanOut(movie(' tmdb:603 '));
      expect(
        film.last.streams.single.name,
        '["string","603","string","movie","undefined","none","undefined",'
        '"none"]',
      );
      final show = await rig.fanOut(
        const NuvioStreamRequest(
          tmdbId: 'tmdb/1399/extra',
          mediaType: 'series',
          season: 2,
          episode: 5,
        ),
      );
      expect(
        show.last.streams.single.name,
        '["string","1399","string","tv","number",2,"number",5]',
      );
      expect(statusOf(show.last, a).count, 1);
    });

    test("its failures are typed (Ruling 2E-9): the scraper's {error} is "
        "ExtensionFailed in its words, redacted; a load failure the pool's "
        'ExtensionFailed; a missing file ExtensionNetworkFailed; time '
        'ExtensionTimedOut; and the others go on', () async {
      final rig = nuvioRig(
        jsConcurrency: 4,
        runBudget: const Duration(seconds: 1),
      );
      final [ok, error, syntax, top, slow, missing] = rig.register([
        rig.scraper('ok', oneStream('ok')),
        rig.scraper('error', r'''
          module.exports = { getStreams: function () {
            throw new Error('site down at https://site.test/path?token=abc');
          } };
        '''),
        rig.scraper('syntax', 'function getStreams( {'),
        rig.scraper('top', "throw new Error('boom at the top');"),
        rig.scraper('slow', neverAnswers),
        // Listed, with no file served.
        {
          'id': 'missing',
          'name': 'Missing',
          'version': '1.0.0',
          'filename': 'missing.js',
        },
      ]);
      final snapshots = await rig.fanOut(movie('1'));
      final last = snapshots.last;
      expect(last.isLoading, isFalse);
      expect(statusOf(last, ok).outcome, NuvioRunOutcome.links);
      expect(
        statusOf(last, error).failure,
        isA<ExtensionFailed>().having(
          (failure) => failure.message,
          'message',
          'site down at https://site.test/…',
        ),
      );
      expect(statusOf(last, syntax).failure, isA<ExtensionFailed>());
      expect(
        statusOf(last, top).failure,
        isA<ExtensionFailed>().having(
          (failure) => failure.message,
          'message',
          contains('boom at the top'),
        ),
      );
      expect(statusOf(last, slow).failure, isA<ExtensionTimedOut>());
      expect(statusOf(last, missing).failure, isA<ExtensionNetworkFailed>());
      for (final id in [error, syntax, top, slow, missing]) {
        expect(statusOf(last, id).outcome, NuvioRunOutcome.failed);
        expect(statusOf(last, id).failure!.extension, id);
      }
      // Every slot opened was closed, a failed or timed-out run's included.
      expect(rig.bridge.open, 0);
      expect(rig.bridge.closed, hasLength(rig.bridge.opened.length));
      expect(rig.bridge.opened, isNot(contains(missing)));
      // Failures are not kept: the next fan-out asks again.
      expect(rig.runtime.debugResultCache.length, 1);
    });

    // Ruling 2E-72: a load failure's text comes from the pool already
    // redacted, its addresses cut to their hosts, so a URL-valued setting is
    // no longer whole when the run's scrub reads it. Its host, with and
    // without its port, and its userinfo are secrets of their own.
    test("a load failure tells neither a URL-valued setting's host nor its "
        'userinfo', () async {
      final rig = nuvioRig();
      final [top] = rig.register([
        rig.scraper(
          'top',
          r'''
          var proxy = SCRAPER_SETTINGS.proxy;
          throw new Error('cannot reach ' + proxy + ' as ' +
            proxy.split('//')[1].split('@')[0]);
        ''',
          extra: {'hasSettings': true},
        ),
      ]);
      await rig.v2Left(
        'top',
        '{"proxy":"https://user:pw@abc123.premium-proxy.test:8443/path"}',
      );
      final told = statusOf(
        (await rig.fanOut(movie('1'))).last,
        top,
      ).failure!.message;
      expect(told, contains('cannot reach https://<redacted>/… as <redacted>'));
      expect(told, isNot(contains('premium-proxy')));
      expect(told, isNot(contains('user:pw')));
    });
  });

  group("a run's fetches in flight (Ruling 2E-82)", () {
    test("the final review's H1: of 500 fetches to 500 hosts, 8 are in "
        'flight at once, and the rest wait unsent', () async {
      final rig = nuvioRig(runBudget: const Duration(seconds: 20));
      const n = 500;
      for (var i = 0; i < n; i++) {
        rig.http.hold('https://h$i.test/x');
      }
      rig.register([rig.scraper('fan', _fanOut(n))]);
      final scope = CallScope();
      final done = rig.runtime.streams(movie('1'), scope: scope).toList();
      await rig.eventually(() => rig.scraperRequests.length >= 8);
      // Long enough for any more to be sent.
      await Future<void>.delayed(const Duration(milliseconds: 300));
      expect(rig.scraperRequests, hasLength(8));
      expect(
        rig.scraperRequests.where((sent) => !sent.scope.isCancelled),
        hasLength(8),
      );
      scope.cancel();
      await done;
      expect(
        rig.scraperRequests.every((sent) => sent.scope.isCancelled),
        isTrue,
      );
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(rig.scraperRequests, hasLength(8), reason: 'no waiter was sent');
    });

    test('500 fetches to 500 hosts all answer, never more than 8 at '
        'once', () async {
      final rig = nuvioRig(runBudget: const Duration(seconds: 30));
      const n = 500;
      final counter = _InFlight();
      for (var i = 0; i < n; i++) {
        rig.http.route('https://h$i.test/x', counter.answer);
      }
      final [id] = rig.register([rig.scraper('fan', _fanOut(n))]);
      final last = (await rig.fanOut(movie('1'))).last;
      expect(statusOf(last, id).outcome, NuvioRunOutcome.links);
      expect(last.streams.single.title, '$n ok');
      expect(counter.most, 8);
    });

    test('20 fetches to one host all answer, never more than 4 at '
        'once', () async {
      final rig = nuvioRig(runBudget: const Duration(seconds: 30));
      final counter = _InFlight();
      rig.http.route('https://one.test/x', counter.answer);
      final [id] = rig.register([rig.scraper('fan', _toOneHost(20))]);
      final last = (await rig.fanOut(movie('1'))).last;
      expect(statusOf(last, id).outcome, NuvioRunOutcome.links);
      expect(last.streams.single.title, '20 ok');
      expect(counter.most, 4);
    });
  });

  group('settings', () {
    const settingsForm = r'''
      module.exports = {
        getStreams: function () { return []; },
        onSettings: async function () {
          var r = await fetch('https://wall.test/x');
          var solved = await Cloudflare.solve('https://wall.test/').then(
              function () { return 'solved'; },
              function () { return 'refused'; });
          return [
            { type: 'text', key: 'debridKey', label: 'Debrid key',
              isPassword: true },
            { type: 'toggle', key: 'dubbed', label: 'Dubbed', default: true },
            { type: 'info', label: r.status + ' ' + solved }
          ];
        }
      };
    ''';

    test("settingsLayout reads onSettings's form, in one on-screen run of "
        '20 s that may start no check and has no person waiting', () async {
      final rig = nuvioRig();
      final [a] = rig.register([
        rig.scraper('a', settingsForm, extra: {'hasSettings': true}),
      ]);
      rig.http.answer('https://wall.test/x', status: 403);
      final layout = await rig.runtime.settingsLayout(a, scope: CallScope());
      expect(
        [for (final field in layout) (field.type, field.key)],
        [('text', 'debridKey'), ('toggle', 'dubbed'), ('info', '')],
      );
      expect(layout[0].isPassword, isTrue);
      expect(layout[1].defaultValue, true);
      // The 403 refused the run, and still no check was asked for.
      expect(layout[2].label, '403 refused');
      expect(rig.clearance.solves, isEmpty);
      expect(rig.clearance.pageChecks, isEmpty);
      final run = rig.scheduler.calls.singleWhere(
        (call) => call.lane == ExtensionLane.js,
      );
      expect(run.priority, CallPriority.onScreen);
      expect(
        run.timeout,
        const Duration(seconds: 20) +
            const Duration(seconds: 4) +
            const Duration(seconds: 15),
      );
      final snapshot = rig.bridge.snapshots.single;
      expect(snapshot['personWaiting'], 'false');
      expect(snapshot['mayStartChecks'], 'false');
      expect(snapshot['settings'], '{}');
      expect(rig.bridge.open, 0);
    });

    test('a scraper with no onSettings has an empty form, and its {error} '
        'fails ExtensionFailed', () async {
      final rig = nuvioRig();
      final [plain, broken] = rig.register([
        rig.scraper('plain', noStreams),
        rig.scraper('broken', r'''
          module.exports = { onSettings: function () {
            throw new Error('no form today');
          } };
        '''),
      ]);
      expect(
        await rig.runtime.settingsLayout(plain, scope: CallScope()),
        isEmpty,
      );
      // With no hasSettings, its run is given no settings.
      expect(
        rig.bridge.snapshots
            .singleWhere((snapshot) => snapshot['scraperId'] == 'plain')
            .containsKey('settings'),
        isFalse,
      );
      await expectLater(
        rig.runtime.settingsLayout(broken, scope: CallScope()),
        throwsA(
          isA<ExtensionFailed>().having(
            (failure) => failure.message,
            'message',
            'no form today',
          ),
        ),
      );
      await expectLater(
        rig.runtime.settingsLayout(rig.idOf('nobody'), scope: CallScope()),
        throwsA(isA<ExtensionFailed>()),
      );
    });

    test("a settings run runs its id's active entry: not the first this "
        'platform supports when that one is switched off; with none active, '
        'the first supported', () async {
      final rig = nuvioRig();
      String form(String label) =>
          'module.exports = { onSettings: function () { '
          "return [{ type: 'info', label: '$label' }]; } };";
      rig.http
        ..answer('https://repo.test/x-off.js', body: form('off'))
        ..answer('https://repo.test/x-on.js', body: form('on'));
      final [x, _] = rig.register([
        {
          'id': 'x',
          'name': 'X',
          'version': '1.0.0',
          'filename': 'x-off.js',
          'enabled': false,
        },
        {'id': 'x', 'name': 'X', 'version': '2.0.0', 'filename': 'x-on.js'},
      ]);
      final active = await rig.runtime.settingsLayout(x, scope: CallScope());
      expect(active.single.label, 'on');
      rig.runtime.setChoices({x: false});
      final fallback = await rig.runtime.settingsLayout(x, scope: CallScope());
      expect(fallback.single.label, 'off');
    });

    test('settingsOf answers the saved values, or {} when there are none or '
        'they are unreadable', () async {
      final rig = nuvioRig();
      final a = rig.idOf('a');
      expect((await rig.runtime.settingsOf(a)).values, isEmpty);
      await rig.v2Left('a', '{"debridKey":"x","n":2}');
      expect((await rig.runtime.settingsOf(a)).values, {
        'debridKey': 'x',
        'n': 2,
      });
      // They are its repository's: the same scraper of one that is added since
      // has none (6G-R18).
      expect(
        (await rig.runtime.settingsOf(
          rig.idOf('a', url: 'https://other.test/manifest.json'),
        )).values,
        isEmpty,
      );
      for (final unreadable in ['not json', '[1]', '"text"', 'null']) {
        await rig.data.setOwned('nuvio/a', unreadable, owner: 'nuvio/a');
        expect(
          (await rig.runtime.settingsOf(a)).values,
          isEmpty,
          reason: unreadable,
        );
      }
    });

    test("saveSettings writes the scraper's own row, and drops its cached "
        'results', () async {
      final rig = nuvioRig();
      final [a] = rig.register([
        rig.scraper('a', settingsEcho, extra: {'hasSettings': true}),
      ]);
      await rig.runtime.saveSettings(a, {'debridKey': 'x'});
      final row = await rig.savedFor('a');
      expect(row!.contains('"x"'), isFalse, reason: 'it is encrypted');
      expect(await NuvioSettingsStore(rig.db).rows(), [
        NuvioSettingsRow.own(ExtensionIds.nuvioSlug(kRepoUrl), 'a'),
      ]);
      expect((await rig.runtime.settingsOf(a)).values, {'debridKey': 'x'});
      final first = await rig.fanOut(movie('603'));
      expect(first.last.streams.single.name, '{"debridKey":"x"}');
      expect(rig.bridge.opened, hasLength(1));
      // The cache answers the same title.
      await rig.fanOut(movie('603'));
      expect(rig.bridge.opened, hasLength(1));
      // Saved again with the same values: its answers go all the same.
      await rig.runtime.saveSettings(a, {'debridKey': 'x'});
      await rig.fanOut(movie('603'));
      expect(rig.bridge.opened, hasLength(2));
      // New values reach the next run.
      await rig.runtime.saveSettings(a, {'debridKey': 'y'});
      final last = await rig.fanOut(movie('603'));
      expect(last.last.streams.single.name, '{"debridKey":"y"}');
      expect(rig.bridge.opened, hasLength(3));
    });

    test('a run gets the saved settings only when its manifest says '
        'hasSettings', () async {
      final rig = nuvioRig();
      final [with_, without] = rig.register([
        rig.scraper('with', settingsEcho, extra: {'hasSettings': true}),
        rig.scraper('without', settingsEcho),
      ]);
      await rig.runtime.saveSettings(with_, {'k': 'v'});
      await rig.runtime.saveSettings(without, {'k': 'v'});
      final snapshots = await rig.fanOut(movie('1'));
      String nameOf(ExtensionId id) => snapshots.last.streams
          .singleWhere((stream) => stream.scraper == id)
          .name!;
      expect(nameOf(with_), '{"k":"v"}');
      expect(nameOf(without), '{}');
      expect(
        rig.bridge.snapshots
            .singleWhere((s) => s['scraperId'] == 'without')
            .containsKey('settings'),
        isFalse,
      );
    });
  });

  group('the hooks', () {
    test("the result cache's byte budget follows the RAM class (the final "
        "review's M2)", () async {
      for (final (ramClass, mib) in [
        (RamClass.low, 4),
        (RamClass.mid, 8),
        (RamClass.high, 16),
      ]) {
        // One rig at a time: each has a database of its own.
        final rig = NuvioRig(ramClass: ramClass);
        try {
          expect(rig.runtime.debugResultCache.maxBytes, mib * 1024 * 1024);
        } finally {
          await rig.close();
        }
      }
    });

    test('critical pressure clears the result cache and the TMDB memo; '
        'background pressure frees nothing', () async {
      final rig = nuvioRig();
      rig.tmdbKey = 'k';
      rig.http.json('https://api.themoviedb.org/3/find/tt0133093', {
        'movie_results': [
          {'id': 603},
        ],
      });
      rig.register([rig.scraper('a', idEcho)]);
      int finds() => rig.http.to('api.themoviedb.org').length;
      Future<void> ask() => rig.fanOut(movie('tt0133093'));

      await ask();
      expect(finds(), 1);
      expect(rig.bridge.opened, hasLength(1));
      rig.runtime.onMemoryPressure(MemoryPressureLevel.background);
      await ask();
      expect(finds(), 1);
      expect(rig.bridge.opened, hasLength(1));
      rig.runtime.onMemoryPressure(MemoryPressureLevel.critical);
      expect(rig.runtime.debugResultCache.length, 0);
      await ask();
      expect(finds(), 2);
      expect(rig.bridge.opened, hasLength(2));
    });

    test('pause and resume hold nothing back', () async {
      final rig = nuvioRig();
      final [a] = rig.register([rig.scraper('a', oneStream('a'))]);
      rig.runtime.pause();
      final snapshots = await rig.fanOut(movie('1'));
      expect(statusOf(snapshots.last, a).outcome, NuvioRunOutcome.links);
      rig.runtime.resume();
    });

    test('close closes the running slots, starts nothing queued, and '
        'refuses later calls with ExtensionCancelled', () async {
      final rig = nuvioRig();
      final ids = rig.register([
        for (final name in ['a', 'b', 'c'])
          rig.scraper(name, afterFetch('https://$name.test/x')),
      ]);
      for (final name in ['a', 'b', 'c']) {
        rig.http.hold('https://$name.test/x');
      }
      final snapshots = <NuvioStreamsProgress>[];
      final ended = rig.runtime
          .streams(movie('1'), scope: CallScope())
          .listen(snapshots.add)
          .asFuture<void>();
      // Whichever run got its code first holds the place, and its fetch.
      await rig.eventually(() => rig.scraperRequests.isNotEmpty);
      final running = rig.bridge.opened.single;
      expect(ids, contains(running));
      await rig.runtime.close();
      expect(rig.bridge.open, 0);
      expect(rig.scraperRequests.single.scope.isCancelled, isTrue);
      await ended;
      await Future<void>.delayed(const Duration(milliseconds: 300));
      expect(rig.bridge.opened, [running]);
      expect(rig.scraperRequests, hasLength(1));
      expect(snapshots.every((snapshot) => snapshot.isLoading), isTrue);

      await expectLater(
        rig.runtime.settingsLayout(ids.first, scope: CallScope()),
        throwsA(isA<ExtensionCancelled>()),
      );
      await expectLater(
        rig.runtime.settingsOf(ids.first),
        throwsA(isA<ExtensionCancelled>()),
      );
      await expectLater(
        rig.runtime.saveSettings(ids.first, const <String, Object?>{}),
        throwsA(isA<ExtensionCancelled>()),
      );
      expect(await rig.fanOut(movie('1')), isEmpty);
      // Closing again does nothing.
      await rig.runtime.close();
    });
  });

  group("a failure's text (Rulings 2E-9, 2E-66 and 2E-69): the window, the "
      "run's secrets replaced in place, the redaction, the cut", () {
    const key = 'tmdb-K3Y-0123456789abcdef';

    // Re-check 7's and 8's rows (Rulings 2E-85 and 2E-88), as a failure's
    // text: each line with its settings text, told with the run's secrets.
    test("re-check 7's and 8's rows let no value through a failure's "
        'text', () {
      for (final (setting, line, value) in kRecheck7Rows) {
        final told = nuvioFailureText(
          'Error: $line',
          NuvioSecrets('', {'v': setting}),
        );
        expect(told, isNot(contains(value)), reason: '$setting: $told');
        expect(told, isNot(contains(setting)), reason: '$setting: $told');
      }
      expect(
        nuvioFailureText(
          'Error: key $key api_key={SECRETVALUE12345}',
          NuvioSecrets(key, null),
        ),
        'Error: key <redacted> api_key=<redacted>}',
      );
      // Re-check 8's TMDB key rows (Ruling 2E-88).
      expect(
        nuvioFailureText(
          'Error: $key X-Plex-Token 9a8b7c6d5e4f3a2b1c0d',
          NuvioSecrets(key, null),
        ),
        'Error: <redacted> X-Plex-Token <redacted>',
      );
      expect(
        nuvioFailureText(
          'Error: $key xy.Basic =SECRETVALUE12345',
          NuvioSecrets(key, null),
        ),
        'Error: <redacted> xy.Basic <redacted>',
      );
    });

    test('one over 4 KiB is told in an isolate of its own, and one of 4 KiB '
        "or less here, each as nuvioFailureText tells it (the final review's "
        'M1)', () async {
      final rig = nuvioRig();
      rig.tmdbKey = key;
      // The thrown text, the key at its start: 4,096 code units in all for
      // `edge`, one more for `long`.
      String thrown(int units) => 'key $key ${'x' * (units - 5 - key.length)}';
      final [long, edge] = rig.register([
        rig.scraper('long', _throwingKey(4097 - 5 - key.length)),
        rig.scraper('edge', _throwingKey(4096 - 5 - key.length)),
      ]);
      debugNuvioFailureToldOn = null;
      final first = (await rig.fanOut(movie('1'), only: {long})).last;
      expect(debugNuvioFailureToldOn, 'nuvio failure');
      final told = statusOf(first, long).failure!.message;
      expect(told, nuvioFailureText(thrown(4097), NuvioSecrets(key, null)));
      expect(told, contains('key <redacted>'));
      expect(told, isNot(contains(key)));
      debugNuvioFailureToldOn = null;
      final second = (await rig.fanOut(movie('1'), only: {edge})).last;
      expect(debugNuvioFailureToldOn, Isolate.current.debugName);
      expect(
        statusOf(second, edge).failure!.message,
        nuvioFailureText(thrown(4096), NuvioSecrets(key, null)),
      );
    });

    test('it tells 500 characters, no more and no fewer', () {
      expect(nuvioFailureText('y' * 1000, null), 'y' * 500);
      expect(nuvioFailureText('y' * 1000, NuvioSecrets(key, null)), 'y' * 500);
      expect(nuvioFailureText('short', NuvioSecrets(key, null)), 'short');
    });

    test('the redaction reads the text with its secrets already out, and '
        'before the cut', () {
      final secrets = NuvioSecrets(key, {'p': 'abc,defgh'});
      // A quoted credential crossing 500 characters and the longest secret:
      // the redaction reads it whole, so none of it is told.
      expect(
        nuvioFailureText(
          '${'x' * 470}{"access_token":"${'T' * 900}"}',
          secrets,
        ),
        '${'x' * 470}{"access_token":"<redacted>"}',
      );
      // A secret a pattern would cut at its comma is out whole first.
      expect(
        nuvioFailureText('login password=abc,defgh done', secrets),
        'login password=<redacted> done',
      );
      // A bare key, which no pattern names.
      expect(nuvioFailureText('key $key here', secrets), 'key <redacted> here');
    });

    test(
      'the window is 64 KiB: what an address shortened to its host brings '
      'within the 500 is told from inside the window, never from past it',
      () {
        const address = 'https://h.test/';
        // The tail starts 60,001 characters in: inside the window.
        final inside = '$address${'a' * (60000 - address.length)} tail';
        expect(nuvioFailureText(inside, null), 'https://h.test/… tail');
        // Past 65,536: outside it, never read.
        final outside = '$address${'a' * (65600 - address.length)} tail';
        expect(nuvioFailureText(outside, null), 'https://h.test/…');
      },
    );

    test("a secret cut by the window's end is taken out by its start", () {
      final secrets = NuvioSecrets('', {'k': 'S3CR3T-0123456789'});
      const address = 'https://h.test/';
      // The secret's first seven characters end the window.
      final text =
          '$address${'a' * (64 * 1024 - 7 - 1 - address.length)} '
          'S3CR3T-0123456789';
      expect(nuvioFailureText(text, secrets), 'https://h.test/… <redacted>');
    });

    test('an 8 MiB text with no secrets is told quickly: only its window is '
        'read', () {
      const unit = 'token=https://a.test/x?api_key=1 cookie: z ';
      final huge = unit * ((8 * 1024 * 1024) ~/ unit.length + 1);
      var best = 1 << 62;
      String? told;
      for (var i = 0; i < 3; i++) {
        final used = threadTime(() => told = nuvioFailureText(huge, null));
        if (used.inMicroseconds < best) best = used.inMicroseconds;
      }
      expect(told, 'token=<redacted> cookie: <redacted>');
      // About 3 ms idle; the whole 8 MiB took some 430 ms (the re-review's
      // probe P8). A bound thirty times the idle time (Ruling 2E-33).
      expect(best, lessThan(const Duration(milliseconds: 100).inMicroseconds));
    });
  });

  group('the change signal (Ruling 2J-4)', () {
    /// A reader of [rig]'s signal that reads, at each event, the ids of the
    /// active scrapers.
    RegistryReader<List<String>> readerOf(NuvioRig rig) => RegistryReader(
      rig.runtime.registryChanged,
      () => [
        for (final scraper in rig.runtime.activeScrapers) scraper.scraperId,
      ],
    );

    test(
      'registryChanged fires on setRepositories, setChoices and setEnabled',
      () async {
        final rig = nuvioRig();
        final reader = readerOf(rig);
        final [a, _] = rig.register([
          rig.scraper('a', noStreams),
          rig.scraper('b', noStreams),
        ]);
        expect(await reader.news(), [
          ['a', 'b'],
        ]);
        rig.runtime.setChoices({a: false});
        expect(await reader.news(), [
          ['b'],
        ]);
        rig.runtime.setEnabled(false);
        expect(await reader.news(), [<String>[]]);
        // Each call, one that leaves things as they were included.
        rig.runtime.setEnabled(false);
        expect(await reader.news(), [<String>[]]);
        rig.runtime.setEnabled(true);
        expect(await reader.news(), [
          ['b'],
        ]);
        rig.runtime.setChoices({a: false});
        expect(await reader.news(), [
          ['b'],
        ]);
        rig.runtime.setRepositories(const []);
        expect(await reader.news(), [<String>[]]);
        expect(rig.http.sent, isEmpty);
      },
    );

    // Ruling 2J-35 (4): the review's probe P4, for Nuvio.
    test(
      'an event comes after the call that fired it, never inside it',
      () async {
        final rig = nuvioRig();
        final reader = readerOf(rig);
        rig.register([rig.scraper('a', noStreams)]);
        expect(reader.heard, 0, reason: 'nothing inside setRepositories');
        rig.runtime
          ..setChoices(const {})
          ..setEnabled(false);
        expect(reader.heard, 0, reason: 'nor inside setChoices or setEnabled');
        expect(await reader.news(), hasLength(3));
      },
    );

    test('the signal closes with the runtime', () async {
      final rig = nuvioRig();
      final reader = readerOf(rig);
      rig.register([rig.scraper('a', noStreams)]);
      expect(await reader.news(), hasLength(1));

      await rig.runtime.close();
      await pumpEventQueue();
      expect(reader.ended, isTrue);
      // A closed runtime still takes what it is handed, which start-up's
      // hand-on reads back.
      rig.runtime
        ..setRepositories(const [])
        ..setChoices(const {})
        ..setEnabled(false);
      expect(await reader.news(), isEmpty, reason: 'nothing fires after');
    });
  });

  group('knowing what is installed', () {
    test('it does once it is told both the repositories and the choices, '
        'whichever comes first, and once it is closed: with the repositories '
        'alone it would run a scraper the person switched off', () async {
      for (final repositoriesFirst in [true, false]) {
        final rig = nuvioRig();
        void repositories() => rig.register([rig.scraper('a', noStreams)]);
        void choices() => rig.runtime.setChoices({rig.idOf('a'): false});
        var known = false;
        unawaited(rig.runtime.whenRegistryReady.then((_) => known = true));

        // Its switch is a preference, and says nothing of what is installed.
        rig.runtime.setEnabled(true);
        repositoriesFirst ? repositories() : choices();
        await pumpEventQueue();
        expect((rig.runtime.isRegistryReady, known), (false, false));

        repositoriesFirst ? choices() : repositories();
        expect(rig.runtime.isRegistryReady, isTrue);
        expect(rig.runtime.activeScrapers, isEmpty);
        await pumpEventQueue();
        expect(known, isTrue);
      }

      final closed = nuvioRig().runtime;
      await closed.close();
      expect(closed.isRegistryReady, isTrue);
      await closed.whenRegistryReady;
    });

    test('one built in the place of another takes over what that was told, '
        'the repositories, the choices or both, and nothing it was not '
        'told', () async {
      final from = nuvioRig();
      final repositories = [
        from.repository([from.scraper('a', noStreams)]),
      ];
      final choices = {from.idOf('a'): false};
      for (final (hasRepositories, hasChoices) in [
        (true, true),
        (true, false),
        (false, true),
        (false, false),
      ]) {
        final old = nuvioRig().runtime;
        if (hasRepositories) old.setRepositories(repositories);
        if (hasChoices) old.setChoices(choices);
        await old.close();
        final next = nuvioRig().runtime..takeOverFrom(old);
        expect(next.repositories, hasRepositories ? repositories : isEmpty);
        expect(next.choices, hasChoices ? choices : isEmpty);
        expect(next.isRegistryReady, hasRepositories && hasChoices);

        // What it was not told is told to it later, by its own join.
        if (!hasRepositories) next.setRepositories(repositories);
        if (!hasChoices) next.setChoices(choices);
        expect(next.isRegistryReady, isTrue);
      }
    });
  });
}

/// A scraper that fetches `https://h<i>.test/x` for [n] hosts at once, and
/// answers one stream naming how many answered `ok`.
String _fanOut(int n) =>
    '''
module.exports = { getStreams: async function () {
  var all = [];
  for (var i = 0; i < $n; i++) {
    all.push(fetch('https://h' + i + '.test/x').then(function (r) { return r.text(); }));
  }
  var texts = await Promise.all(all);
  return [{ url: 'https://cdn.test/all',
      name: texts.filter(function (t) { return t === 'ok'; }).length + ' ok' }];
} };
''';

/// A scraper that fetches `https://one.test/x` [n] times at once, and
/// answers one stream naming how many answered `ok`.
String _toOneHost(int n) =>
    '''
module.exports = { getStreams: async function () {
  var all = [];
  for (var i = 0; i < $n; i++) {
    all.push(fetch('https://one.test/x').then(function (r) { return r.text(); }));
  }
  var texts = await Promise.all(all);
  return [{ url: 'https://cdn.test/one',
      name: texts.filter(function (t) { return t === 'ok'; }).length + ' ok' }];
} };
''';

/// A route that answers `ok` after a moment, counting the most requests it
/// held at once.
final class _InFlight {
  int _now = 0;
  int most = 0;

  Future<ExtensionHttpResponse> answer(
    ExtensionHttpRequest request,
    CallScope scope,
  ) async {
    _now++;
    if (_now > most) most = _now;
    try {
      await Future<void>.delayed(const Duration(milliseconds: 5));
      return respond(request, body: 'ok');
    } finally {
      _now--;
    }
  }
}

/// A scraper whose getStreams throws `key `, the run's TMDB key, a space and
/// [padding] `x`s.
String _throwingKey(int padding) =>
    '''
module.exports = { getStreams: function () {
  throw new Error('key ' + TMDB_API_KEY + ' ' + 'x'.repeat($padding));
} };
''';
