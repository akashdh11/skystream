// search60, the 60-extension memory run (spec §7's search budget; plan 2K,
// Task 2K-12 and its fix round; Rulings 2K-9, 2K-10, 2K-12, 2K-19, 2K-30 (M15
// and M16) and 2K-48). The real app starts through its bootstrap, D5's mix of
// 60 extensions is installed through their catalogs from a test server in
// this process, and one query, "game", is searched twice on the Search tab,
// through the screen's controller (support/search60_steps.dart).
// tool/perf/search60.sh (Task 2K-13) samples `dumpsys meminfo` between each
// search's markers, which this test prints, in this order, with searches 1
// and 2 in turn:
//
// ```
// PERF_SEARCH60 mix=<pinned|offline> skystream=30 cloudstream=20 nuvio=5 stremio=5 sections=<n>
// PERF_SEARCH60 search=<n> start
// PERF_SEARCH60 search=<n> engine {"usedMb":…,"totalMb":…,"maxMb":…}
// PERF_SEARCH60 search=<n> end
// SEARCH60_RESULT search=<n> sections=<total> failed=<f> cloudstreamFailed=<c> tmdb=<status> tmdbHits=<h> maxGapMs=<ms>
// PERF_SEARCH60 done
// ```
//
// The lines go through `print`, as the tour's do, which isn't throttled and
// reaches logcat in every build mode. A search's engine line is the
// CloudStream engine's own heap at the search's end, beside the app's Java
// heap that search60.sh reads (Ruling 2K-12), or `engine none` when no engine
// answers. Its result line comes right after its end, outside the window and
// never under the PERF_SEARCH60 prefix (Ruling 2K-48), and search60.sh keeps
// it as the search's result. Its fields:
// - sections: the done view's sections;
// - failed: how many of them failed, of any system. A failure is counted,
//   never put down to a copy, and fails nothing (Ruling 2K-9): the pinned mix
//   always fails Invidious's section, since its default instance is down;
// - cloudstreamFailed: how many of those are CloudStream's;
// - tmdb: TMDB's section's status, results, cutShort, none or failed, or
//   absent when the done view has no TMDB section (Ruling 3G-124). The round
//   reads it answered, results with tmdbHits above 0, before it counts the
//   peak: a section that failed or found nothing brought none of its posters
//   to it;
// - tmdbHits: the titles TMDB's section holds, 20 when it answers with its
//   page, 0 when it is absent;
// - maxGapMs: the search window's largest UI-isolate gap, in milliseconds,
//   from sky_test's MaxGapProbe, started right after the search's start and
//   stopped right before its end: the window search60.sh samples, so the gap
//   and the samples see the same work. It has no budget (Ruling 3G-124).
//
// The run (Ruling 2K-10), one session on a fresh boot, with the run first
// (Ruling 2I-49):
// 1. the real app through startApp, its root mounted so that CloudStream's
//    catalog reaches this process's server and the set's over http
//    (startApp's plainOrigins, the plain catalog fetcher through
//    withRootOverrides): it starts with no such origin, and each server's is
//    added once the app is up;
//    Its TMDB client is on TMDB's stand-in, served from this process too,
//    with a made-up key (tmdbClientOverrideOf, Ruling 3G-23);
// 2. a fresh extension state checked, as the core loop checks it, and the low
//    class: off it the run fails at once, naming the copies' rule (Ruling
//    2K-9);
// 3. the 60 installed, then every entry of the searchable-providers view
//    ready, Nuvio's entry, TMDB's section, among them, listened to (5 minutes
//    at most). The generator then drops the scripts and archives it keeps, so
//    neither search counts them (Ruling 2K-30, M15);
// 4. the mix line, with the sections the ready view held: under 61, D5's 60
//    and TMDB's, fails the run, naming the count;
// 5. the Search tab shown, then idle, then 10 s;
// 6. search 1: its start, the submit, its phase settled (5 minutes at most;
//    plan 3G, Task 3G-7), the engine's heap, its end, then its result, the
//    window's gap measured from its start to its end. A section still
//    searching at the bound fails the run, naming its provider, and no end is
//    printed;
// 7. idle, then 10 s;
// 8. search 2, the same;
// 9. done.
// Everything is taken back in a finally, leaving no row (Ruling 2K-19), so
// the next run, or the next suite, starts as it would have.
//
// The mix (Ruling 2K-9): SkyStream's 30 synthetic packages at three script
// sizes, CloudStream's 20, Nuvio's 5 synthetic scrapers and Stremio's 5
// synthetic add-ons. Nuvio's scrapers are never searched, but while one is
// on, Nuvio's one entry is a section of its own, "TMDB", the 61st (plan 3G,
// Ruling 3G-23): it is searched over TMDB's stand-in (TmdbStandIn), which
// this process serves with a made-up key, through tmdbClientOverrideOf,
// moved out of SyncedSteps, its posters on PosterServer's TMDB route. No
// drive passes a TMDB key define, in the synthetic run or the compat set's,
// so a keyed build's own key is never read: every TMDB request of the run is
// the stand-in's. The stand-in's titles all start "Stand-in", and none holds
// "game", so it is started finding its whole catalogue for any search
// (Search60Mix.tmdbFindsAll, Ruling 3G-110): the section answers "game" with
// TMDB's first page of 20, its posters from PosterServer.tmdbImages, as
// TMDB's search finds a page. With COMPAT_SET, whose fetched set
// (tool/compat/fetch.dart) holds the five pinned real plugins, CloudStream's
// 20 are those five and 15 copies of the fixture: the pinned mix. Without it,
// as in CI's nightly run, they are 20 copies: the offline mix, which a
// SEARCH60_NOTE line explains when COMPAT_SET was given (Ruling 2K-30, M16).
// The copies share class names, so the run is the low class's alone, where
// the CloudStream lane admits one call at a time. The fixture, SkyStream's own
// SkyStreamTest.cs3, comes from CS3_TEST_EXTENSION, fetched once. search60.sh
// always passes it, so an empty one fails the run at once.
//
// Posters come from PosterServer (40), and the answers from the steps' own
// TestHttpServer: 40 titles each, held 1 s, so a search's peak lasts several
// samples; TMDB's answers come from its stand-in, a page of 20. The drive
// passes SKYSTREAM_NO_BACKGROUND_UPDATES=true, so the update pass never runs
// during a search.
//
// The live binding's default timeout is Timeout.none, so the test passes its
// own: 20 minutes. Its waits are bounded: the fixture and the set, 30 s each;
// the start-up, 70 s (the shell, the quiet and first idle); each of the
// install's 63 catalog calls, 30 s, then the view's readiness, 5 minutes; each
// idle, 15 s; each search, 5 minutes, then the engine's answer, 5 s; and each
// step of the clean-up, 10 s. A run that passes takes a fraction of that.
// search60.sh's own deadline counts the drive's build and install too.
//
// It samples with adb, so it runs on Android only, and only through
// search60.sh, which serves the fixture, and with --set the set, drives this
// file and writes build/perf/search60.json for tool/perf/compare.dart:
//
// ```
// bash tool/perf/search60.sh --serial SERIAL [--set build/compat]
// ```
//
// Its drive is `flutter drive` with the memory tour's flags, and the defines
// above (Task 2K-13). `PORT` and `PORT2` are any two free ports of the Mac:
//
// ```
// flutter drive --profile --flavor preview \
//   --dart-define=SKYSTREAM_CHANNEL=preview \
//   --dart-define=SKYSTREAM_NO_BACKGROUND_UPDATES=true \
//   --dart-define=CS3_TEST_EXTENSION=http://10.0.2.2:PORT/SkyStreamTest.cs3 \
//   --dart-define=COMPAT_SET=http://10.0.2.2:PORT2 \
//   --no-dds --keep-app-running \
//   --driver test_driver/perf_driver.dart \
//   --target integration_test/perf/search60_test.dart -d SERIAL
// adb -s SERIAL shell am force-stop dev.akash.skystream.preview
// ```

// The PERF_SEARCH60 lines are the run's protocol with search60.sh.
// ignore_for_file: avoid_print

import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart'
    show consolidateHttpClientResponseBytes;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show AppDestination;
import 'package:sky_test/sky_test.dart' show TmdbStandIn;
import 'package:skystream/app/shell/app_shell.dart' show AppShell;
import 'package:skystream/common/navigation/app_navigator_provider.dart'
    show appNavigatorProvider;

import '../compat/compat_set.dart' show CompatSet;
import '../support/plain_app.dart' show expectFreshExtensionState;
import 'support/perf_binding.dart';
import 'support/perf_report.dart';
import 'support/poster_server.dart';
import 'support/search60_steps.dart';
import 'support/start_app.dart';
import 'support/tmdb_override.dart';

/// Where search60.sh serves CloudStream's fixture, `SkyStreamTest.cs3`:
/// `--dart-define=CS3_TEST_EXTENSION=<address>`, as the other suites take
/// it.
const _fixtureAddress = String.fromEnvironment('CS3_TEST_EXTENSION');

/// Where search60.sh serves the fetched set's folder, when it is given one:
/// `--dart-define=COMPAT_SET=<address>`.
const _setAddress = String.fromEnvironment('COMPAT_SET');

/// How long fetching the fixture may take, connecting included.
const _fetchBound = Duration(seconds: 30);

/// TMDB's stand-in's key: made up, never a real one, and never printed.
const _tmdbKey = 'fake-search60-tmdb-key';

void main() {
  final binding = PerfBinding.ensureInitialized();

  testWidgets(
    'search60 installs the 60 through their catalogs, then searches "game" '
    'twice on the Search tab, each search between the markers search60.sh '
    'samples',
    (tester) async {
      if (_fixtureAddress.isEmpty) {
        fail(
          'CS3_TEST_EXTENSION is empty: search60 runs through '
          'tool/perf/search60.sh, which serves the fixture and always passes '
          'its address',
        );
      }
      final fixture = await _fetchFixture(Uri.parse(_fixtureAddress));
      final set = await CompatSet.read(_setAddress);
      final mix = Search60Mix.of(set);
      if (_setAddress.isNotEmpty && mix.pinned.isEmpty) {
        print(
          'SEARCH60_NOTE the mix is offline though COMPAT_SET is given: '
          '${set?.problem ?? 'the set does not hold all five pinned '
                  'CloudStream plugins, pinned or rebuilt'}',
        );
      }
      final posters = await PosterServer.start(count: 40);
      addTearDown(posters.close);
      // TMDB's section, Nuvio's entry, is searched over the stand-in, with
      // its made-up key, its posters on the poster server's TMDB route
      // (Ruling 3G-23), and answers "game" with a page (Ruling 3G-110).
      final tmdb = await TmdbStandIn.start(
        key: _tmdbKey,
        searchFindsAll: Search60Mix.tmdbFindsAll,
      );
      addTearDown(tmdb.close);
      // The origins CloudStream's catalog reaches over http: none as the app
      // starts, then each server's once it is up.
      final plain = <String>{};
      final app = await startApp(
        tester,
        binding,
        plainOrigins: plain,
        overrides: [tmdbClientOverrideOf(tmdb, art: posters)],
      );
      final container = app.container;
      expectAnimationsOn(tester, find.byType(AppShell));
      for (final address in [_fixtureAddress, _setAddress]) {
        final origin = Uri.tryParse(address)?.authority ?? '';
        if (origin.isNotEmpty) plain.add(origin);
      }
      await expectFreshExtensionState(container);
      final steps = await Search60Steps.serve(
        container,
        mix: mix,
        fixture: fixture,
        posters: posters.baseUrl,
        plain: plain,
      );
      try {
        steps.expectLowClass();
        await steps.install();
        print(mix.line(sections: steps.sections));

        container.read(appNavigatorProvider).goTab(AppDestination.search);
        await waitForIdle(binding);
        await realDelay(const Duration(seconds: 10));
        await steps.search(1);

        await waitForIdle(binding);
        await realDelay(const Duration(seconds: 10));
        await steps.search(2);
        print('PERF_SEARCH60 done');
      } finally {
        await steps.remove();
      }
      app.restore();
    },
    timeout: const Timeout(Duration(minutes: 20)),
  );
}

/// The fixture's bytes, fetched once from [address] with dart:io's own
/// client within 30 s: what each copy serves. A failure names the address's
/// host and port alone.
Future<Uint8List> _fetchFixture(Uri address) async {
  final client = HttpClient()..connectionTimeout = _fetchBound;
  try {
    Future<Uint8List> fetch() async {
      final response = await (await client.getUrl(address)).close();
      if (response.statusCode != HttpStatus.ok) {
        await response.drain<void>();
        fail(
          'The fixture at ${address.authority} answered HTTP '
          '${response.statusCode}: search60.sh serves '
          'packages/cs3_engine/engine/test-fixtures',
        );
      }
      return consolidateHttpClientResponseBytes(response);
    }

    final bytes = await fetch().timeout(
      _fetchBound,
      onTimeout: () => fail(
        'The fixture at ${address.authority} gave no answer within '
        '${_fetchBound.inSeconds} s',
      ),
    );
    if (bytes.isEmpty) fail('The fixture at ${address.authority} was empty');
    return bytes;
  } finally {
    client.close(force: true);
  }
}
