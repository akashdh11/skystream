/// SkyStream's plugins on a device, through the app's own JS pool (plan 2D,
/// Task 2D-14).
///
/// The app's real providers are built in a container of the test's own:
/// `jsPoolProvider`, `skyStreamRuntimeProvider` and everything under them,
/// the database, the stores and the HTTP client among them. Seven overrides
/// stand where start-up gives a value, or where the app would read its own
/// data:
/// - the pool, for the Nuvio group: built as `jsPoolProvider` builds it but
///   for a counting bridge (the `nuvio` slots open), a clearance whose
///   `solveSite` a case may hold, no resize hook, since the facts are fixed,
///   and no safe-start close, moot under the safe start below, which leaves
///   extensions in;
/// - the device facts, read from the device as start-up reads them;
/// - the support folder, a fresh temporary folder, where the database, the
///   compiled scripts and the plugin folder live;
/// - a safe-start decision that leaves extensions in;
/// - a worker-error reporter that records each report by its worker;
/// - DoH settings that are the defaults (DoH off), so none of the app's
///   preferences is read;
/// - the preferences, which start-up opens: an empty store in memory, never
///   the app's own, where the catalogs read the person's switches (the GitHub
///   proxy's, Nuvio's, CloudStream's), each at its default.
///
/// The clearance layer (`Clearance.instance`, which no provider holds) keeps
/// its clearances in memory, so nothing reads or writes the app's own data
/// folder.
///
/// What runs, in order:
/// 1. **The memory baselines.** An RSS figure is `ProcessInfo.currentRss`,
///    the median of three reads, each after a 1 s wait. A runtime figure is
///    QuickJS's own count of a slot's heap (`SkyStreamRuntime.usedBytesOf`,
///    Ruling 2D-50), read once the slot's call has answered. They are taken:
///    - before any slot opens;
///    - after the first time: a package of one empty export, registered with
///      the runtime, answers its `getHome`. That starts the first worker and
///      the first runtime with the polyfill, and runs the runtime's path for
///      the first time: the preference snapshot's read, the wrapper and the
///      parser. Its empty answer builds no item models, so their first use
///      falls in the template's slot;
///    - after the template's slot: a second slot on the same path, its
///      `getHome` answered. The pool is held to one worker while these two
///      slots open, so the template's slot lands on the worker the first
///      started;
///    - after 20 synthetic plugins are loaded and called at once, at the
///      device's own limits.
///
///    It prints `JS_POOL_BASELINE {...}`, then checks the figures.
/// 2. **The template** (`assets/plugins/`), installed from the bundle into
///    `<support>/extensions/plugin/<package>/` and read with the test server's
///    address as its custom base URL: `getHome`, `search`, `load` and
///    `loadStreams` answer, with their links on that address.
/// 3. **A synthetic plugin's HTTP.** Its four exports call `http_get` against
///    `sky_test`'s `TestHttpServer`, through `AppExtensionHttp` and the app's
///    client, and build their answers from the JSON it serves.
/// 4. **A runaway.** A synthetic `getHome` that loops forever, called through
///    `JsPool.invoke` with a 2 s timeout, ends `ExtensionTimedOut` within 3 s.
///    `MaxGapProbe` shows no gap over 50 ms on the UI isolate (the best of up
///    to three runs), and a package of one empty export, opened beside it on
///    the same worker, answers after. It prints `JS_POOL_RUNAWAY {...}`, then
///    checks the figures.
/// 5. **A recursion through a bridge channel** (Ruling 2D-8). A synthetic
///    `search` recurses without end, first with no channel call, then calling
///    a channel on the way down: at every level, every 100 levels and every
///    400 levels, and `console.log` every 200, each period scaled to the
///    depth the plain recursion reached on this build. Each ends in the
///    `RangeError` the plugin catches, on this device's own worker thread
///    stack, no deeper than half again the plain depth, and the slot answers
///    after. It prints `JS_POOL_RECURSION {...}`, then checks the outcomes.
///
/// 6. **Nuvio on the pool** (plan 2E-8). Nuvio's runtime is built beside
///    `nuvioRuntimeProvider` from the same providers (the pool, the scheduler,
///    `AppExtensionHttp`, the data store, a code store over
///    `<support>/nuvio_plugins`, the device's RAM class), with short budgets:
///    `runBudget` 3 s and `maxCheckWait` 12 s. Two cases have a runtime of
///    their own, built the same way: the held clock's `runBudget` is 7 s,
///    since its 5 s timer would not fit in 3, and the deep page's is 20 s,
///    which a slow device needs for its 20,000 levels (each DOM call still
///    has its own 3 s cap). The pool is the app's own, built as the first
///    override says: its bridge counts the `nuvio` slots open, and its
///    clearance is the app's own but for `solveSite`, which a case may hold.
///    Every scraper is a synthetic one in a Dart string, served by the test
///    server (the code store fetches it on the `http` lane), and registered
///    through `setRepositories`. The cases, each timed:
///    - a run returns its streams, fetched from the test server through
///      `AppExtensionHttp`: the scraper's own header goes through, and the
///      client's gzip goes in place of the scraper's `Accept-Encoding`;
///    - a fresh realm per run: with the pool held to one worker, the second
///      run sees no global, `localStorage` item, pending timer or prototype
///      patch of the first;
///    - a runaway ends `ExtensionTimedOut`, `MaxGapProbe` shows no gap over
///      50 ms on the UI isolate (the best of up to three runs), and the next
///      run on the same worker answers;
///    - the fan-out limit by class: 8 scrapers, each holding its run on a 1 s
///      run-clock timer, open at most `max(1, js limit - 1)` slots at once;
///    - a held clock: a scraper's 5 s timer through a `Cloudflare.solve` the
///      fake clearance holds for 8 s fires about 13 s after it was set (at
///      least 12.5 s, and at most 1.5 s past the 5 s and the hold), and the
///      run finishes with its streams;
///    - a deep page: 20,000 nested elements are parsed and queried, each
///      step timed by the scraper against the DOM's 3 s cap on one call
///      (`kNuvioCallCap`), `text()` may fail typed, the worker lives and the
///      next run answers;
///    - memory: a scraper holding about 80 MB answers on the device's own
///      class in one slot, which opens at v2's 96 MB or more
///      (`kNuvioHeapFloorMb`, Ruling 2E-81).
///
///    It prints `NUVIO_POOL {...}`.
///
/// 7. **The catalogs** (plan 2H-10). SkyStream's and Nuvio's catalogs are the
///    app's own (`skyStreamCatalogProvider`, `nuvioCatalogProvider`), over the
///    container's database and folders, and each system's join is attached as
///    start-up attaches it: `SkyStreamJoin` to `skyStreamRuntimeProvider`'s
///    runtime, and `NuvioJoin` to a Nuvio runtime built as the Nuvio cases'
///    are, over the catalog's own code store (`nuvioCodeStoreProvider`), as
///    `nuvioRuntimeProvider`'s is. Every repository, plugin and scraper is
///    synthetic, served by the test server: a Dart string, and the plugin's
///    `.sky`, zipped at run time. The cases, each timed:
///    - SkyStream: a repository is added and its plugin installed, and once
///      the join has registered it, a search through the join's provider
///      answers version 1. The test server then offers version 2, and
///      `SkyStreamCatalog.update` with a background `CatalogPass` of the
///      test's own installs it: once the join has registered it again, the
///      next search answers version 2;
///    - Nuvio: a repository is added, and once the join has registered it, a
///      run through the join's runtime returns its scraper's streams.
///
///    No pass of the app's own runs: the suite never starts the app's
///    start-up, which alone schedules one (see the group). It prints
///    `CATALOG {...}`.
///
///    **The keep case** runs only on Android, with
///    `--dart-define=SKYSTREAM_CATALOG_KEEP=true`, for the Back-exit check at
///    plan 2H's exit; elsewhere it is skipped. It writes the app's own data:
///    in the app's support folder (`getApplicationSupportDirectory()`) and
///    its database there (`kDatabaseFileName`, which `appDatabaseProvider`
///    opens as start-up does), it adds a CloudStream repository the test
///    server lists, whose one plugin is SkyStream's own fixture as the Mac
///    serves it (`CS3_TEST_EXTENSION`, as
///    `integration_test/cloudstream/cloudstream_runtime_test.dart` reads it),
///    installs that plugin, and leaves it installed. Before it writes, it
///    checks that it runs as the preview app (`AppChannel.preview`), and
///    fails otherwise: production data is never touched by a test. It runs
///    on a fresh install of the preview app, and checks that it finds no
///    CloudStream repository and no installed CloudStream plugin there.
///
/// The printed lines carry numbers and outcome names only, and the test
/// asserts no budget on them (but for the cases' own checks):
///
/// ```
/// JS_POOL_BASELINE {"workers":…,"jsConcurrency":…,"heapStartMb":…,"rssBeforeMb":…,"workerMb":…,"slotMb":…,"slotRuntimeMb":…,"twentyMb":…,"twentyRuntimeMb":…}
/// JS_POOL_RUNAWAY {"endedMs":…,"maxGapMs":…,"runs":…}
/// JS_POOL_RECURSION {"plainDepth":…,"cases":[…],"depths":[…],"endedMs":…}
/// NUVIO_POOL {"streams":{"ms":…,"outcome":…},"realm":{"ms":…,"outcome":…},"runaway":{"ms":…,"outcome":…,"maxGapMs":…,"runs":…,"nextMs":…},"fanOut":{"ms":…,"outcome":…,"maxOpenSlots":…,"limit":…},"held":{"ms":…,"outcome":…,"heldMs":…,"timerMs":…},"deep":{"ms":…,"outcome":…,"load":…,"loadMs":…,"query":…,"queryMs":…,"spans":…,"text":…},"memory":{"ms":…,"outcome":…,"heldMb":…,"startMb":…,"slots":…}}
/// CATALOG {"skyInstall":{"ms":…},"skyUpdate":{"ms":…},"nuvioRun":{"ms":…,"streams":…}}
/// ```
///
/// - `rssBeforeMb` is the process's RSS before any slot opens.
/// - `workerMb`, `slotMb` and `twentyMb` are its growth, each over the figure
///   before: the first time, the template's slot, and the 20 plugins with the
///   workers they start (`workers` is the pool's count after them). They are
///   context: on a debug build a slot's growth sits below the noise, and a
///   figure can even be negative.
/// - `twentyMb` also holds the plugin HTTP bridge's first use: the warm-up
///   sends one request through the app's client, and none through a plugin.
/// - `slotRuntimeMb` is the template's slot's own heap, and `twentyRuntimeMb`
///   the 20 slots' heaps together.
/// - `endedMs` is the slowest of the runaway's runs, `maxGapMs` the probe's
///   best run, and `runs` the number of runs the probe took.
/// - `plainDepth` is the level the plain recursion reached before its
///   `RangeError`, `cases` each case as `<channel>:<period>` after scaling,
///   and `depths` the level each case reached, in the order above (-1 when
///   its message named none). The recursion's `endedMs` is the time all five
///   took.
/// - In `NUVIO_POOL`, each `ms` covers a whole fan-out, the code fetch, the
///   gate and the slot included: the realm's covers its two fan-outs, the
///   runaway's the slowest of its runs, and the deep page's its first
///   fan-out only.
/// - An `outcome` is how a scraper's run ended: `links`, `empty`, or
///   `failed:<kind>`, the kind of its failure (`timeout`, `crashed`,
///   `network`, `outOfMemory`, `error`…). `realm` gives its two runs'
///   outcomes, in order; `runaway` and `fanOut` give the distinct outcomes
///   of their runs.
/// - The runaway's `maxGapMs` is the probe's best run, `runs` the number of
///   runs the probe took, and `nextMs` the next run's fan-out.
/// - `maxOpenSlots` is the most `nuvio` slots open at once, and `limit` the
///   scheduler's `js` limit, from the device's facts.
/// - `heldMs` is the fake clearance's own wait, inside its `solveSite`, and
///   `timerMs` the scraper's own wall reading (`Date.now()`) from setting its
///   5 s timer to its firing.
/// - `deep`'s `load` and `query` say how `cheerio.load` and the first
///   `$('span')` ended, `ok` or `failed`, and `loadMs` and `queryMs` are the
///   scraper's own wall reading of each, to read against the DOM's 3 s cap
///   on one call. Each also holds work the cap doesn't cover: `loadMs` the
///   page's trip through the bridge's JSON, before the load's 3 s starts, so
///   a `loadMs` a little over 3,000 can still read `ok`; `queryMs` the
///   selection the polyfill builds from the query's answer. `spans` is how
///   many spans the scraper counted, and `text` how its `text()` ended. A
///   step after one that failed isn't taken, so its fields are null, as all
///   of them are when the run gave no answer.
/// - `memory`'s `heldMb` is what its scraper said it held, `startMb` the
///   limit a Nuvio run's slot opens with on this device, and `slots` the
///   slots its run opened: 1 unless it ran out of memory and went again.
/// - In `CATALOG`, `skyInstall`'s `ms` runs from the catalog's `install` to
///   the join's registration of version 1: the download, the unpack, the
///   commit and the join's read. `skyUpdate`'s runs from
///   `SkyStreamCatalog.update` to the join's registration of version 2: the
///   repository's fetches, the download, the unpack, the commit and the
///   join's read. Each is read to within the 10 ms the test checks the
///   registration at. `nuvioRun`'s `ms` covers the run's whole fan-out, as
///   `NUVIO_POOL`'s do, and `streams` is how many streams it returned. A
///   figure a case did not reach is null.
///
/// The RSS figures are in MiB to one decimal place, the runtime figures to
/// two. A `flutter test` run is a debug build, so the RSS figures hold the
/// JIT's code: the first time's carries the code that every later slot and
/// worker shares.
///
/// ```
/// flutter test integration_test/extensions/js_pool_test.dart -d DEVICE \
///   --flavor preview --dart-define=SKYSTREAM_CHANNEL=preview
/// ```
///
/// Windows and Linux take the channel define without `--flavor`. The VM
/// rounds run this file as their `extensions` step (`tool/qoe/README.md`).
/// Android runs take `--no-uninstall` too: without it, flutter_tools tries to
/// uninstall `dev.akash.skystream`, the production app. The preview app is
/// removed by hand afterwards (`adb uninstall dev.akash.skystream.preview`).
///
/// The keep case runs on an Android emulator, with the Mac serving the
/// fixture (`python3 -m http.server PORT --bind 127.0.0.1 --directory
/// packages/cs3_engine/engine/test-fixtures`), which the emulator reaches at
/// 10.0.2.2, on any free port:
///
/// ```
/// flutter test integration_test/extensions/js_pool_test.dart -d DEVICE \
///   --flavor preview --dart-define=SKYSTREAM_CHANNEL=preview --no-uninstall \
///   --dart-define=SKYSTREAM_CATALOG_KEEP=true \
///   --dart-define=CS3_TEST_EXTENSION=http://10.0.2.2:PORT/SkyStreamTest.cs3
/// ```
///
/// The Back-exit check, in the order its steps are done (Ruling 2H-71):
/// 1. Build the real debug preview app with
///    `--dart-define=SKYSTREAM_NO_BACKGROUND_UPDATES=true` (`flutter build apk
///    --debug --flavor preview --dart-define=SKYSTREAM_CHANNEL=preview
///    --dart-define=SKYSTREAM_NO_BACKGROUND_UPDATES=true`), and save its APK
///    (`build/app/outputs/flutter-apk/app-preview-debug.apk`) aside, since
///    the test run writes the same path.
/// 2. Install it fresh (`adb uninstall dev.akash.skystream.preview`, then
///    `adb install` the saved APK), and launch it once, so its first launch's
///    import is done before the keep case writes.
/// 3. Start the Mac's fixture server, as above.
/// 4. The keep run, as above. `--no-uninstall` leaves the test APK installed
///    as "SkyStream Preview", and launching it would run this suite again.
/// 5. `adb install -r` the saved APK: the real preview app over the test APK,
///    keeping its data.
/// 6. Don't keep activities on (`adb shell settings put global
///    always_finish_activities 1`), so Back ends the activity while the
///    process lives, as it does on the Android 9-11 TV sticks.
/// 7. Launch the preview app, wait for start-up, press Back, and launch it
///    again.
/// 8. Read logcat for the join's line after the relaunch: `Start-up: 1
///    installed CloudStream plugin registered`.
/// 9. Don't keep activities off (`adb shell settings put global
///    always_finish_activities 0`).
/// 10. `adb uninstall dev.akash.skystream.preview`.
/// 11. Stop the fixture server.
///
/// The define is the dependable way to keep the app's own update pass away.
/// Without it, the fallback is under 30 s of foreground time in all, across
/// launches.
// The printed lines are the report.
// ignore_for_file: avoid_print
library;

import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:archive/archive.dart' show Archive, ArchiveFile, ZipEncoder;
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:package_info_plus/package_info_plus.dart' show PackageInfo;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart'
    show getApplicationSupportDirectory;
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:sky_core/sky_core.dart'
    show
        AppChannel,
        DeviceFacts,
        ExtensionId,
        ExtensionSystem,
        RuntimeLimits,
        SafeStartDecision;
import 'package:sky_extensions/sky_extensions.dart';
import 'package:sky_data/sky_data.dart'
    show ExtensionIds, Preferences, kDatabaseFileName;
import 'package:sky_net/sky_net.dart' show kDefaultBrowserUserAgent;
import 'package:sky_test/sky_test.dart' show TestHttpServer, lowestMaxGap;
import 'package:skystream/app/extensions/nuvio_join.dart' show NuvioJoin;
import 'package:skystream/app/extensions/skystream_join.dart'
    show SkyStreamJoin;
import 'package:skystream/common/data/data_providers.dart'
    show
        appSupportDirectoryProvider,
        databaseClosesProvider,
        extensionDataStoreProvider,
        extensionFailureStoreProvider,
        extensionPluginStoreProvider,
        extensionRepositoryStoreProvider,
        preferencesProvider;
import 'package:skystream/common/device/device_facts_provider.dart'
    show deviceFactsProvider, readDeviceFacts;
import 'package:skystream/common/diagnostics/diagnostics_providers.dart'
    show safeStartDecisionProvider, workerErrorReporterProvider;
import 'package:skystream/common/extensions/app_clearance_access.dart'
    show AppClearanceAccess;
import 'package:skystream/common/extensions/app_extension_http.dart'
    show AppExtensionHttp;
import 'package:skystream/common/extensions/catalog_providers.dart'
    show
        cloudStreamCatalogProvider,
        nuvioCatalogProvider,
        skyStreamCatalogProvider;
import 'package:skystream/common/extensions/cloudstream_providers.dart'
    show cloudStreamRootProvider, cloudStreamRuntimeProvider;
import 'package:skystream/common/extensions/extension_providers.dart'
    show
        extensionLogProvider,
        extensionSchedulerProvider,
        jsPoolProvider,
        skyStreamPluginRootProvider,
        skyStreamRuntimeProvider;
import 'package:skystream/common/extensions/nuvio_providers.dart'
    show nuvioCodeStoreProvider, nuvioPlatformName, nuvioSettingsVaultProvider;
import 'package:skystream/common/net/net_providers.dart'
    show dohSettingsStoreProvider, skyDioProvider;
import 'package:skystream/core/logger/app_logger.dart' show talker;
import 'package:skystream/core/network/clearance/clearance.dart';
import 'package:skystream/core/network/clearance/clearance_solver.dart';
import 'package:skystream/core/network/clearance/clearance_store.dart'
    hide SiteClearance;
import 'package:skystream/core/network/clearance/site_keys.dart';

import '../support/bare_container.dart' show DefaultDohSettings;
import '../support/local_http.dart' show answerJson;
import '../support/plain_app.dart' show plainCatalogFetcher;
import '../support/synthetic_set.dart'
    show SkyStreamBatch, SyntheticSkyStream, syntheticManifest;

part 'js_pool_catalog.dart';
part 'js_pool_nuvio.dart';
part 'js_pool_rig.dart';
part 'js_pool_scripts.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  late _Rig rig;
  // Each resource the set-up made, undone in reverse after the last test,
  // however far the set-up got.
  final undo = <Future<void> Function()>[];
  setUpAll(() async => rig = await _Rig.open(undo));
  tearDownAll(() async {
    // Every step runs, whatever an earlier one threw; the first error is
    // thrown after them.
    (Object, StackTrace)? failed;
    for (final step in undo.reversed) {
      try {
        await step();
      } on Object catch (error, stack) {
        failed ??= (error, stack);
      }
    }
    if (failed != null) Error.throwWithStackTrace(failed.$1, failed.$2);
  });

  testWidgets('the memory baselines: before any slot, the first time, the '
      "template's slot, and 20 synthetic plugins loaded and called at once", (
    tester,
  ) async {
    final errors = rig.workerErrors.length;
    final pool = rig.pool;
    final runtime = rig.runtime;
    final limits = rig.facts.limits;
    final int before, first, slot;
    final int? slotRuntime;
    // One worker while the first two slots open: the template's slot then
    // lands on the worker the first slot started, so its growth is the
    // slot's alone (placement would give it a worker of its own).
    pool.resize(_oneWorker(limits));
    try {
      before = await _rss();
      expect(pool.stats.workers, 0, reason: 'no worker before any slot');

      final empty = await rig
          .providerOf(_emptyPackage)
          .getHome(scope: CallScope());
      expect(empty, isEmpty, reason: 'the empty export answers');
      first = await _rss();

      final home = await rig.template.getHome(scope: CallScope());
      expect(home.keys, ['Trending', 'Latest Series']);
      slotRuntime = await runtime.usedBytesOf(rig.templatePackage);
      expect(pool.stats.workers, 1, reason: 'one worker holds both slots');
      expect(pool.stats.slotsPerWorker.first, 2);
      slot = await _rss();
    } finally {
      pool.resize(limits);
    }

    final packages = rig.sky.packages;
    final asked = rig.server.requests.length;
    final homes = await Future.wait([
      for (var i = 0; i < packages.length; i++)
        rig.synthetic(i).getHome(scope: CallScope()),
    ]);
    for (final home in homes) {
      expect(home.keys, ['Popular', 'New']);
    }
    expect(
      rig.server.requests.skip(asked).where((r) => r.path == '/api/home'),
      hasLength(packages.length),
      reason: 'each synthetic plugin asked the test server once',
    );
    final twentyReads = await Future.wait([
      for (final package in packages) runtime.usedBytesOf(package),
    ]);
    // The 20 heaps together, or null when one was not read.
    final twentyRuntime = twentyReads.contains(null)
        ? null
        : twentyReads.fold<int>(0, (sum, bytes) => sum + bytes!);
    final twenty = await _rss();
    final workers = pool.stats.workers;

    final baseline = {
      'workers': workers,
      'jsConcurrency': limits.jsConcurrency,
      'heapStartMb': limits.jsHeapStartMb,
      'rssBeforeMb': _mb(before),
      'workerMb': _mb(first - before),
      'slotMb': _mb(slot - first),
      'slotRuntimeMb': _runtimeMb(slotRuntime),
      'twentyMb': _mb(twenty - slot),
      'twentyRuntimeMb': _runtimeMb(twentyRuntime),
    };
    print('JS_POOL_BASELINE ${jsonEncode(baseline)}');

    expect(
      [before, first, slot, twenty],
      everyElement(greaterThan(0)),
      reason: 'each RSS figure was read',
    );
    expect(
      slotRuntime,
      allOf(isNotNull, greaterThan(0)),
      reason: "the template's slot's own heap was read",
    );
    expect(
      twentyReads,
      everyElement(allOf(isNotNull, greaterThan(0))),
      reason: "each synthetic slot's own heap was read",
    );
    expect(
      rig.workerErrors.skip(errors),
      isEmpty,
      reason: 'no worker crashed or wedged',
    );
  }, timeout: const Timeout(Duration(minutes: 3)));

  testWidgets(
    "the template's getHome, search, load and loadStreams answer through "
    'skyStreamRuntimeProvider, its links on the test server',
    (tester) async {
      final errors = rig.workerErrors.length;
      final site = rig.site;
      final template = rig.template;

      final home = await template.getHome(scope: CallScope());
      expect(home.keys, ['Trending', 'Latest Series']);
      expect(home['Trending']!.single.url, '$site/movie');
      expect(home['Latest Series']!.single.url, '$site/series');

      final found = await template.search('night sky', scope: CallScope());
      expect(found.map((item) => item.title), [
        'Example Movie (Search Result)',
        'Example Series (Search Result)',
      ]);
      expect(found.map((item) => item.url), ['$site/movie', '$site/series']);

      final details = await template.load('$site/series', scope: CallScope());
      expect(details.title, 'Example Series Full Details');
      expect(details.url, '$site/series');
      expect(details.episodes!.map((episode) => episode.url), [
        '$site/watch/1',
        '$site/watch/2',
      ]);

      final streams = await template.loadStreams(
        '$site/watch/1',
        scope: CallScope(),
      );
      expect(streams.single.source, 'Direct Quality');
      expect(streams.single.headers, {'Referer': site});
      expect(
        rig.workerErrors.skip(errors),
        isEmpty,
        reason: 'no worker crashed or wedged',
      );
    },
    timeout: const Timeout(Duration(minutes: 2)),
  );

  testWidgets(
    "a synthetic plugin's HTTP goes through the app's client to the test "
    'server, and its four exports answer with what it served',
    (tester) async {
      final errors = rig.workerErrors.length;
      final site = rig.site;
      final plugin = rig.synthetic(0);
      final asked = rig.server.requests.length;

      final home = await plugin.getHome(scope: CallScope());
      expect(home.keys, ['Popular', 'New']);
      expect(home['Popular']!.map((item) => item.title), [
        'Synthetic Movie',
        'Synthetic Series',
      ]);
      expect(home['Popular']!.last.url, '$site/title/series');

      final found = await plugin.search('night sky', scope: CallScope());
      expect(found.single.title, 'Found night sky');
      expect(found.single.url, '$site/title/found');

      final details = await plugin.load(
        '$site/title/series',
        scope: CallScope(),
      );
      expect(details.title, 'Synthetic Series');
      expect(details.url, '$site/title/series');
      expect(details.episodes!.map((episode) => episode.url), [
        '$site/watch/1',
        '$site/watch/2',
      ]);

      final stream = (await plugin.loadStreams(
        '$site/title/series',
        scope: CallScope(),
      )).single;
      expect(stream.url, '$site/media/title/series.m3u8');
      expect(stream.source, 'Synthetic 1080p');
      expect(stream.quality, 1080);
      expect(stream.headers, {'Referer': '$site/'});

      final sent = rig.server.requests.skip(asked).toList();
      expect(sent.map((request) => request.path), [
        '/api/home',
        '/api/search',
        '/title/series',
        '/api/streams',
      ]);
      for (final request in sent) {
        expect(request.method, 'GET');
        expect(request.headers['user-agent'], kDefaultBrowserUserAgent);
        expect(request.headers['accept-encoding'], 'identity');
        expect(request.headers['x-synthetic'], 'yes');
      }
      expect(
        rig.workerErrors.skip(errors),
        isEmpty,
        reason: 'no worker crashed or wedged',
      );
    },
    timeout: const Timeout(Duration(minutes: 2)),
  );

  testWidgets(
    'a runaway getHome ends ExtensionTimedOut at its 2 s timeout, the UI '
    'isolate stays responsive, and a plugin on its worker answers after',
    (tester) async {
      final errors = rig.workerErrors.length;
      final pool = rig.pool;
      final limits = rig.facts.limits;
      // One worker, so the runaway's slot and its neighbour's share it.
      pool.resize(_oneWorker(limits));
      try {
        final held = pool.stats.slotsPerWorker.first;
        final runaway = await rig.loadedSlot(_runawayPackage, _runawayScript);
        final neighbour = await rig.loadedSlot(_neighbourPackage, _emptyScript);
        expect(
          pool.stats.slotsPerWorker.first,
          held + 2,
          reason: 'both slots are on the first worker',
        );

        // Each run's time and what it ended with, checked after the line is
        // printed, so a failing device still shows its figures.
        final ended = <int>[];
        final outcomes = <Object?>[];
        final gap = await lowestMaxGap(() async {
          final watch = Stopwatch()..start();
          try {
            outcomes.add(
              await rig.call(
                runaway,
                _runawayPackage,
                timeout: const Duration(seconds: 2),
              ),
            );
          } on Object catch (failure) {
            outcomes.add(failure);
          }
          ended.add(watch.elapsedMilliseconds);
        }, attempts: 3);
        final runawayLine = {
          'endedMs': ended.reduce((a, b) => a > b ? a : b),
          'maxGapMs': gap.inMicroseconds / 1000,
          'runs': ended.length,
        };
        print('JS_POOL_RUNAWAY ${jsonEncode(runawayLine)}');

        expect(
          outcomes,
          everyElement(
            isA<ExtensionTimedOut>().having(
              (failure) => failure.after,
              'after',
              const Duration(seconds: 2),
            ),
          ),
        );
        expect(
          ended,
          everyElement(lessThanOrEqualTo(3000)),
          reason: 'each run ended within its deadline and 1 s',
        );
        expect(
          gap,
          lessThanOrEqualTo(const Duration(milliseconds: 50)),
          reason: 'the UI isolate went no longer than 50 ms without a turn',
        );
        expect(
          await rig.call(
            neighbour,
            _neighbourPackage,
            timeout: const Duration(seconds: 10),
          ),
          {'success': true, 'data': <String, Object?>{}},
          reason: 'the worker serves its other plugins again',
        );
        final stats = pool.stats;
        expect(stats.abandonedIsolates, 0, reason: 'its deadline stopped it');
        expect(stats.wedges, isEmpty);
        expect(
          rig.workerErrors.skip(errors),
          isEmpty,
          reason: 'no worker was reported',
        );
      } finally {
        pool.resize(limits);
      }
    },
    timeout: const Timeout(Duration(minutes: 2)),
  );

  // Ruling 2D-8, as the final review amended it: the stack's top is taken at
  // the outermost entry only, so the limit holds on this device's own worker
  // thread stack however often the recursion crosses a channel.
  testWidgets('a recursion that crosses a bridge channel ends in a RangeError the '
      'plugin sees, and its worker serves on', (tester) async {
    final errors = rig.workerErrors.length;
    final pool = rig.pool;
    final slot = await rig.loadedSlot(_recursionPackage, _recursionScript);
    final namespace = SkyStreamRuntime.baseNamespaceOf(_recursionPackage);
    Future<String> recurse(String spec) async {
      try {
        await pool.invoke(
          slot,
          namespace,
          'search',
          [spec],
          priority: CallPriority.onScreen,
          scope: CallScope(),
          timeout: const Duration(seconds: 20),
        );
        return '$spec answered';
      } on ExtensionFailed catch (failure) {
        return failure.message;
      }
    }

    int depthOf(String message) {
      final depth = RegExp(r'at depth (\d+)').firstMatch(message);
      return depth == null ? -1 : int.parse(depth.group(1)!);
    }

    final watch = Stopwatch()..start();
    // A plain recursion first: the depth this build reaches with no channel
    // call, to which each case's period is scaled.
    final plain = await recurse('plain:0');
    final plainDepth = depthOf(plain);
    expect(plain, contains('RangeError'), reason: 'the plain recursion');
    expect(plainDepth, greaterThan(0), reason: plain);
    final cases = [
      for (final (channel, period) in _recursionCases)
        '$channel:'
            '${math.max(1, (period * plainDepth / _hostLibraryDepth).round())}',
    ];
    final messages = <String>[];
    final depths = <int>[];
    for (final spec in cases) {
      messages.add(await recurse(spec));
      depths.add(depthOf(messages.last));
    }
    final recursionLine = {
      'plainDepth': plainDepth,
      'cases': cases,
      'depths': depths,
      'endedMs': watch.elapsedMilliseconds,
    };
    print('JS_POOL_RECURSION ${jsonEncode(recursionLine)}');

    expect(
      messages,
      everyElement(contains('RangeError')),
      reason: 'each case ended in the RangeError the plugin caught',
    );
    expect(
      depths,
      everyElement(inInclusiveRange(1, (plainDepth * 1.5).ceil())),
      reason:
          'each case ended where a plain recursion ends: no channel call '
          'moved the limit deeper',
    );
    expect(
      await rig.call(
        slot,
        _recursionPackage,
        timeout: const Duration(seconds: 10),
      ),
      {'success': true, 'data': <String, Object?>{}},
      reason: 'the slot answers after',
    );
    final stats = pool.stats;
    expect(stats.abandonedIsolates, 0);
    expect(stats.wedges, isEmpty);
    expect(
      rig.workerErrors.skip(errors),
      isEmpty,
      reason: 'no worker crashed or wedged',
    );
    await pool.closeSlot(slot);
  }, timeout: const Timeout(Duration(minutes: 2)));

  group('nuvio', () {
    // Each case's figures, printed whatever a case threw.
    final line = <String, Object?>{};
    tearDownAll(() => print('NUVIO_POOL ${jsonEncode(line)}'));

    testWidgets('a run returns its streams, fetched from the test server '
        'through AppExtensionHttp', (tester) async {
      final errors = rig.workerErrors.length;
      final asked = rig.server.requests.length;
      final watch = Stopwatch()..start();
      final last = (await rig.fanOut(rig.nuvio, _request('1'), {
        _streamsScraper,
      })).last;
      line['streams'] = {
        'ms': watch.elapsedMilliseconds,
        'outcome': rig.outcomeOf(last, _streamsScraper),
      };

      expect(rig.outcomeOf(last, _streamsScraper), 'links');
      expect(last.streams.map((stream) => stream.url), [
        '${rig.site}/media/1/a.m3u8',
        '${rig.site}/media/1/b.m3u8',
      ]);
      final sent = rig.server.requests.skip(asked).toList();
      expect(
        sent.map((request) => request.path),
        containsAllInOrder([
          '/nuvio/$_streamsScraper.js',
          '/nuvio/api/streams',
        ]),
        reason: 'the code store fetched the code, then the scraper its JSON',
      );
      // The scraper sent a browser's headers (`_streamsCode`).
      final headers = sent
          .firstWhere((r) => r.path == '/nuvio/api/streams')
          .headers;
      expect(
        headers['user-agent'],
        kDefaultBrowserUserAgent,
        reason: 'the browser agent, since the scraper gave none',
      );
      expect(
        headers['accept-encoding'],
        'gzip',
        reason:
            "the scraper's own Accept-Encoding dropped, and the client's "
            'gzip sent (Ruling 2E-4)',
      );
      expect(
        headers['x-synthetic'],
        'yes',
        reason: "the scraper's own header, carried through the slot",
      );
      expect(rig.workerErrors.skip(errors), isEmpty);
    }, timeout: const Timeout(Duration(minutes: 2)));

    testWidgets('a fresh realm per run: the second run sees nothing the '
        'first left', (tester) async {
      final errors = rig.workerErrors.length;
      final pool = rig.pool;
      final limits = rig.facts.limits;
      // One worker, so both runs' slots are on it whatever placement does:
      // a realm kept per worker would show.
      pool.resize(_oneWorker(limits));
      try {
        final watch = Stopwatch()..start();
        final first = (await rig.fanOut(rig.nuvio, _request('1'), {
          _realmScraper,
        })).last;
        final second = (await rig.fanOut(rig.nuvio, _request('2'), {
          _realmScraper,
        })).last;
        line['realm'] = {
          'ms': watch.elapsedMilliseconds,
          'outcome':
              '${rig.outcomeOf(first, _realmScraper)},'
              '${rig.outcomeOf(second, _realmScraper)}',
        };

        expect(rig.outcomeOf(first, _realmScraper), 'links');
        expect(first.streams.single.title, 'first');
        expect(rig.outcomeOf(second, _realmScraper), 'links');
        expect(
          second.streams.single.title,
          'second|global:undefined|storage:null|timer:false|patch:undefined',
        );
        expect(rig.workerErrors.skip(errors), isEmpty);
      } finally {
        pool.resize(limits);
      }
    }, timeout: const Timeout(Duration(minutes: 2)));

    testWidgets('a runaway ends ExtensionTimedOut, the UI isolate stays '
        'responsive, and the next run on its worker answers', (tester) async {
      final errors = rig.workerErrors.length;
      final pool = rig.pool;
      final limits = rig.facts.limits;
      pool.resize(_oneWorker(limits));
      try {
        final ended = <int>[];
        // What each run ended with, for the check: its failure, or its
        // outcome when it had none. And each outcome as the line gives it.
        final outcomes = <Object?>[];
        final told = <String>{};
        final gap = await lowestMaxGap(() async {
          final watch = Stopwatch()..start();
          final last = (await rig.fanOut(rig.nuvio, _request('1'), {
            _runawayScraper,
          }, fresh: true)).last;
          outcomes.add(
            rig.statusOf(last, _runawayScraper).failure ??
                rig.outcomeOf(last, _runawayScraper),
          );
          told.add(rig.outcomeOf(last, _runawayScraper));
          ended.add(watch.elapsedMilliseconds);
        }, attempts: 3);
        final next = Stopwatch()..start();
        final answered = (await rig.fanOut(rig.nuvio, _request('1'), {
          _streamsScraper,
        }, fresh: true)).last;
        line['runaway'] = {
          'ms': ended.reduce(math.max),
          'outcome': told.join(','),
          'maxGapMs': gap.inMicroseconds / 1000,
          'runs': ended.length,
          'nextMs': next.elapsedMilliseconds,
        };

        expect(outcomes, everyElement(isA<ExtensionTimedOut>()));
        expect(
          ended,
          everyElement(lessThanOrEqualTo(_nuvioBudget.inMilliseconds + 3000)),
          reason:
              "each run ended within its budget and 3 s: the worker's "
              "deadline interrupts the loop, and the slot closes; the 3 s "
              "cover the run's code fetch, gate, slot and load before its "
              'call starts, slower on a slow device. No worker is killed or '
              'started again',
        );
        expect(
          gap,
          lessThanOrEqualTo(const Duration(milliseconds: 50)),
          reason: 'the UI isolate went no longer than 50 ms without a turn',
        );
        expect(rig.outcomeOf(answered, _streamsScraper), 'links');
        expect(pool.stats.abandonedIsolates, 0);
        expect(pool.stats.wedges, isEmpty);
        expect(rig.workerErrors.skip(errors), isEmpty);
      } finally {
        pool.resize(limits);
      }
    }, timeout: const Timeout(Duration(minutes: 3)));

    testWidgets('a fan-out of 8 slow scrapers opens at most max(1, js limit '
        '- 1) slots at once, the limit read from the device', (tester) async {
      final errors = rig.workerErrors.length;
      final limit = rig.container
          .read(extensionSchedulerProvider)
          .stats
          .limits[ExtensionLane.js];
      final expected = math.max(1, limit - 1);
      rig.bridge.resetCounts();
      final watch = Stopwatch()..start();
      final last = (await rig.fanOut(rig.nuvio, _request('1'), {
        for (var i = 0; i < _slowCount; i++) _slowScraper(i),
      })).last;
      final outcomes = {
        for (var i = 0; i < _slowCount; i++)
          rig.outcomeOf(last, _slowScraper(i)),
      };
      line['fanOut'] = {
        'ms': watch.elapsedMilliseconds,
        'outcome': outcomes.join(','),
        'maxOpenSlots': rig.bridge.maxOpen,
        'limit': limit,
      };

      expect(outcomes, {'links'});
      expect(rig.bridge.opened, _slowCount);
      expect(rig.bridge.maxOpen, expected);
      expect(rig.bridge.open, 0, reason: 'every slot closed');
      expect(rig.workerErrors.skip(errors), isEmpty);
    }, timeout: const Timeout(Duration(minutes: 3)));

    testWidgets('a held clock: a 5 s timer set before an 8 s held check fires '
        'after it, and the run finishes with its streams', (tester) async {
      final errors = rig.workerErrors.length;
      rig.clearance.hold = const Duration(seconds: 8);
      final watch = Stopwatch()..start();
      final NuvioStreamsProgress last;
      try {
        last = (await rig.fanOut(rig.nuvioHeld, _request('1'), {
          _heldScraper,
        })).last;
      } finally {
        rig.clearance.hold = null;
      }
      final timerMs = int.tryParse(
        RegExp(r'timer:(\d+)')
                .firstMatch(
                  last.streams.isEmpty ? '' : last.streams.first.title ?? '',
                )
                ?.group(1) ??
            '',
      );
      line['held'] = {
        'ms': watch.elapsedMilliseconds,
        'outcome': rig.outcomeOf(last, _heldScraper),
        'heldMs': rig.clearance.heldMs,
        'timerMs': timerMs,
      };

      expect(rig.outcomeOf(last, _heldScraper), 'links');
      expect(rig.clearance.solves, 1);
      expect(rig.clearance.heldMs, greaterThanOrEqualTo(8000));
      expect(
        timerMs,
        greaterThanOrEqualTo(12500),
        reason:
            "the run's clock stopped while the check was held: the timer "
            'was due 5 s of run time after it was set, and the check held '
            'the clock for 8 s of the 13 s. It can read up to one 32 ms '
            "tick under 13 s, because the scraper's timers read the run "
            "clock as it stood at the last tick (the run's own time before "
            'the check counts on both sides, and cancels). An unstopped '
            'clock fires it at about 5 s',
      );
      expect(
        timerMs,
        lessThanOrEqualTo(5000 + rig.clearance.heldMs + 1500),
        reason:
            "the run's clock ran again once the check ended: the timer "
            'fired at most 1.5 s past its 5 s and the hold. A hold that '
            'outlived its check (let go only by the 12 s cap), or one '
            'counted twice, fires it later',
      );
      expect(
        last.streams.single.title,
        startsWith('held|solved:cf_clearance=ok|status:403|'),
      );
      expect(rig.workerErrors.skip(errors), isEmpty);
    }, timeout: const Timeout(Duration(minutes: 3)));

    testWidgets('a page nested 20,000 deep is queried, the worker lives, '
        'and the next run answers', (tester) async {
      final errors = rig.workerErrors.length;
      final pool = rig.pool;
      final watch = Stopwatch()..start();
      // On its own 20 s runtime: a slow device needs the room for 20,000
      // levels, and each DOM call keeps its 3 s cap.
      final last = (await rig.fanOut(rig.nuvioDeep, _request('1'), {
        _deepScraper,
      })).last;
      final steps = _stepsOf(
        last.streams.isEmpty ? '' : last.streams.single.title ?? '',
      );
      final load = _timedStep(steps['load']);
      final query = _timedStep(steps['query']);
      final spans = int.tryParse(steps['spans'] ?? '');
      final text = steps['text'];
      line['deep'] = {
        'ms': watch.elapsedMilliseconds,
        'outcome': rig.outcomeOf(last, _deepScraper),
        'load': load.ended,
        'loadMs': load.ms,
        'query': query.ended,
        'queryMs': query.ms,
        'spans': spans,
        'text': text,
      };

      expect(rig.outcomeOf(last, _deepScraper), 'links');
      // A DOM call past its cap throws, and the scraper tells it: a device
      // too slow to parse or query the page in time fails here, its worker
      // unharmed, rather than on a run that failed.
      expect(
        load.ended,
        'ok',
        reason:
            'cheerio.load threw after ${load.ms} ms (the DOM cap on one '
            'call is ${kNuvioCallCap.inSeconds} s, kNuvioCallCap)',
      );
      expect(
        query.ended,
        'ok',
        reason:
            r"the first $('span') threw after "
            '${query.ms} ms (the DOM cap on one call is '
            '${kNuvioCallCap.inSeconds} s)',
      );
      expect(spans, _deepLevels, reason: 'the scraper counted every span');
      expect(text, anyOf('ok', 'failed'));
      // Fresh, so it runs on a worker whatever an earlier case left in the
      // result cache.
      final after = (await rig.fanOut(rig.nuvio, _request('2'), {
        _streamsScraper,
      }, fresh: true)).last;
      expect(rig.outcomeOf(after, _streamsScraper), 'links');
      expect(pool.stats.abandonedIsolates, 0);
      expect(pool.stats.wedges, isEmpty);
      expect(rig.workerErrors.skip(errors), isEmpty);
    }, timeout: const Timeout(Duration(minutes: 3)));

    testWidgets("a scraper holding about 80 MB answers on the device's own "
        "class: its run's slot opens at v2's 96 MB or more", (tester) async {
      final errors = rig.workerErrors.length;
      final limits = rig.facts.limits;
      // What a Nuvio run's slot opens with on this device (Ruling 2E-81).
      final startMb = math.min(
        math.max(limits.jsHeapStartMb, kNuvioHeapFloorMb),
        limits.jsHeapSafeMaxMb,
      );
      rig.bridge.resetCounts();
      final watch = Stopwatch()..start();
      final last = (await rig.fanOut(rig.nuvio, _request('1'), {
        _memoryScraper,
      }, fresh: true)).last;
      final title = last.streams.isEmpty ? null : last.streams.single.title;
      line['memory'] = {
        'ms': watch.elapsedMilliseconds,
        'outcome': rig.outcomeOf(last, _memoryScraper),
        'heldMb': int.tryParse(title?.replaceFirst('held ', '') ?? ''),
        'startMb': startMb,
        'slots': rig.bridge.opened,
      };

      expect(rig.outcomeOf(last, _memoryScraper), 'links');
      expect(title, 'held $_memoryHeldMb');
      expect(
        rig.bridge.opened,
        1,
        reason: 'one slot: the run fit at the floor, with no run again',
      );
      expect(rig.workerErrors.skip(errors), isEmpty);
    }, timeout: const Timeout(Duration(minutes: 2)));
  });

  // The catalogs (plan 2H-10): SkyStream's and Nuvio's, each with its
  // system's join, over the suite's container, then the keep case.
  //
  // No background pass of the app's own touches these rows (Ruling 2H-56
  // (4)). Start-up alone schedules one (`appStartupProvider`'s
  // `_runExtensionUpdates`, the idle task `extensions.update-pass`), and this
  // suite never starts it: it reads the app's providers in a container of its
  // own, and mounts no app, so no idle scheduler runs. Its runs need neither
  // `--dart-define=SKYSTREAM_NO_BACKGROUND_UPDATES=true` nor
  // `backgroundUpdatesWantedProvider` overridden false. The group's one pass
  // is its own: `SkyStreamCatalog.update` with a background `CatalogPass` it
  // builds, which runs no idle task.
  group('catalog', () {
    late _CatalogRepositories repositories;
    // The CATALOG line's figures, in its order, printed whatever a case
    // threw: null for one a case did not reach.
    final line = <String, Object?>{
      'skyInstall': null,
      'skyUpdate': null,
      'nuvioRun': null,
    };
    setUpAll(() {
      repositories = _CatalogRepositories(rig.server);
    });
    tearDownAll(() => print('CATALOG ${jsonEncode(line)}'));

    testWidgets('SkyStream: an add, an install and a search through the '
        "join's provider answer version 1; the server then offers version 2, "
        'a background pass installs it, and the next search answers it', (
      tester,
    ) async {
      final errors = rig.workerErrors.length;
      final container = rig.container;
      final catalog = container.read(skyStreamCatalogProvider);
      final plugins = container.read(extensionPluginStoreProvider);
      // Attached as start-up attaches it, before anything is installed.
      final join = SkyStreamJoin.attach(
        rig.runtime,
        plugins: () => container.read(extensionPluginStoreProvider),
        pluginRoot: () => container.read(skyStreamPluginRootProvider).path,
        failures: () => container.read(extensionFailureStoreProvider),
        settled: () => container.read(extensionDataStoreProvider).settled,
        log: container.read(extensionLogProvider),
      );
      // The version of the plugin the join has registered: its details'.
      int? registered() =>
          join.runtime.provider(_catalogNamespace)?.source.version;
      try {
        final added = await catalog.addRepository(
          repositories.skyStream,
          scope: CallScope(),
        );
        expect(added.name, _catalogRepositoryName);
        expect(
          [
            for (final offer in added.packages)
              (offer.id, offer.version, offer.installedVersion),
          ],
          [(_catalogPlugin, '1', null)],
          reason: 'its listing offers the plugin at version 1',
        );

        final install = Stopwatch()..start();
        await catalog.install(
          _catalogPlugin,
          repositoryUrl: added.url,
          scope: CallScope(),
        );
        await _until(() => registered() == 1, 'the join registers version 1');
        line['skyInstall'] = {'ms': install.elapsedMilliseconds};

        final row = await plugins.get(_catalogPlugin);
        expect(row?.installedVersion, '1');
        expect(
          row?.repositoryUrl == added.url,
          isTrue,
          reason: 'its row names the repository it came from',
        );
        expect(
          await _searched(join.runtime),
          'Catalog v1 (manifest 1): night sky',
          reason: "version 1's code answers, under its own manifest",
        );

        repositories.offered = 2;
        final asked = rig.server.requests.length;
        final update = Stopwatch()..start();
        final report = await catalog.update(
          CatalogPass(
            scope: CallScope(),
            priority: CallPriority.background,
            beforeStep: () async => true,
          ),
        );
        await _until(() => registered() == 2, 'the join registers version 2');
        line['skyUpdate'] = {'ms': update.elapsedMilliseconds};

        expect(report.stopped, isFalse, reason: 'the pass ran to its commit');
        expect(report.skipped, isNull);
        expect([for (final failure in report.failures) failure.kind], isEmpty);
        expect(report.updated, [_catalogPluginName]);
        expect(
          rig.server.requests.skip(asked).map((request) => request.path),
          containsAllInOrder([
            '/catalog/sky/repo.json',
            '/catalog/sky/plugins.json',
            '/catalog/sky/$_catalogPackage-v2.sky',
          ]),
          reason:
              'the pass fetched the manifest and the plugin list, then the '
              'new version',
        );
        expect((await plugins.get(_catalogPlugin))?.installedVersion, '2');
        expect(
          await _searched(join.runtime),
          'Catalog v2 (manifest 2): night sky',
          reason: "version 2's code answers, under its own manifest",
        );
        expect(rig.workerErrors.skip(errors), isEmpty);
      } finally {
        await join.dispose(unregister: true);
      }
    }, timeout: const Timeout(Duration(minutes: 2)));

    testWidgets("Nuvio: an add, then a run through the join's runtime returns "
        'its streams', (tester) async {
      final errors = rig.workerErrors.length;
      final container = rig.container;
      final catalog = container.read(nuvioCatalogProvider);
      // Built as the Nuvio cases' runtimes are, over the catalog's own code
      // store, as `nuvioRuntimeProvider`'s runtime is.
      final runtime = rig._nuvioRuntime(
        _nuvioBudget,
        code: container.read(nuvioCodeStoreProvider),
      );
      // Attached as start-up attaches it, before anything is added.
      final join = NuvioJoin.attach(
        runtime,
        repositories: () => container.read(extensionRepositoryStoreProvider),
        plugins: () => container.read(extensionPluginStoreProvider),
        log: container.read(extensionLogProvider),
      );
      try {
        final added = await catalog.addRepository(
          repositories.nuvio,
          scope: CallScope(),
        );
        expect(added.name, _catalogRepositoryName);
        final scraper = added.packages.single.id;
        expect(scraper, ExtensionIds.nuvio(added.url, _catalogScraper));
        await _until(
          () => join.runtime.activeScrapers.any((entry) => entry.id == scraper),
          'the join registers the repository',
        );

        final asked = rig.server.requests.length;
        final run = Stopwatch()..start();
        final last =
            (await join.runtime
                    .streams(
                      _request('1'),
                      scope: CallScope(),
                      only: {scraper},
                      fresh: true,
                    )
                    .toList())
                .last;
        line['nuvioRun'] = {
          'ms': run.elapsedMilliseconds,
          'streams': last.streams.length,
        };

        expect(
          _outcomeOf(
            last.statuses.singleWhere((status) => status.scraper == scraper),
          ),
          'links',
        );
        expect(
          [for (final stream in last.streams) Uri.parse(stream.url).path],
          ['/media/catalog/1/a.m3u8', '/media/catalog/1/b.m3u8'],
        );
        expect(
          rig.server.requests.skip(asked).map((request) => request.path),
          containsAllInOrder([
            '/catalog/nuvio/$_catalogScraper.js',
            '/catalog/nuvio/streams',
          ]),
          reason:
              "the code store fetched the scraper's code, then the "
              'scraper its JSON',
        );
        expect(rig.workerErrors.skip(errors), isEmpty);
      } finally {
        await join.dispose();
        await runtime.close();
      }
    }, timeout: const Timeout(Duration(minutes: 2)));

    // The keep case, for plan 2H's exit: the Back-exit check on the Android
    // TV emulator launches the preview app after it, and reads what it left.
    group('keep', () {
      testWidgets('a CloudStream repository the test server lists is added '
          "to the app's own database and folder, and its plugin, SkyStream's "
          'own fixture as the Mac serves it, installed and left there', (
        tester,
      ) async {
        expect(
          _cs3Address,
          isNotEmpty,
          reason:
              'the keep case takes the fixture from '
              '--dart-define=CS3_TEST_EXTENSION=<the fixture address>',
        );
        final site = rig.site;
        rig.server
          ..route(
            '/keep/cs/repo.json',
            (request) => answerJson(request, {
              'name': _catalogRepositoryName,
              'pluginLists': ['$site/keep/cs/plugins.json'],
            }),
          )
          ..route(
            '/keep/cs/plugins.json',
            (request) => answerJson(request, [
              {
                'internalName': 'SkyStreamTest',
                'name': 'SkyStream Test',
                'url': _cs3Address,
                'version': 1,
                'tvTypes': ['Movie'],
              },
            ]),
          );
        // Production data is never touched by a test: the build's flavor
        // alone would stand between the case and the production app's data,
        // so the case checks it runs as the preview app, and fails otherwise.
        expect(
          (await PackageInfo.fromPlatform()).packageName,
          AppChannel.preview.applicationId,
          reason: "the keep case writes the app's own data: preview app only",
        );
        // The app's own support folder, as start-up opens it: its database is
        // `kDatabaseFileName` there, which `appDatabaseProvider` opens.
        final support = await getApplicationSupportDirectory();
        final errors = <String>[];
        // The suite's own database stays open beside the app's.
        final warns = driftRuntimeOptions.dontWarnAboutMultipleDatabases;
        driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
        final container = ProviderContainer(
          overrides: [
            deviceFactsProvider.overrideWithValue(rig.facts),
            appSupportDirectoryProvider.overrideWithValue(support),
            safeStartDecisionProvider.overrideWithValue(
              SafeStartDecision.normal,
            ),
            workerErrorReporterProvider.overrideWithValue(
              (worker, error, stack) => errors.add(worker),
            ),
            dohSettingsStoreProvider.overrideWithValue(
              const DefaultDohSettings(),
            ),
            preferencesProvider.overrideWithValue(rig.preferences),
            // As `catalogFetcherProvider` builds it, but for the origins the
            // case serves over plain http (`PlainOrigins`).
            plainCatalogFetcher({
              rig.server.base.authority,
              Uri.parse(_cs3Address).authority,
            }),
          ],
        );
        try {
          final plugins = container.read(extensionPluginStoreProvider);
          final before = await plugins.installedWithDetails(
            ExtensionSystem.cloudstream,
          );
          expect(
            before.length,
            0,
            reason:
                'the keep case runs on a fresh install of the preview app: '
                'the Back-exit check counts its one plugin',
          );
          // An earlier attempt that failed after its add left its repository:
          // a retry stops here, and asks for a fresh install.
          final repositoriesBefore = await container
              .read(extensionRepositoryStoreProvider)
              .list(ExtensionSystem.cloudstream);
          expect(
            repositoriesBefore.length,
            0,
            reason:
                'the keep case runs on a fresh install of the preview app: a '
                'CloudStream repository is there already, from an earlier '
                'attempt; uninstall the preview app and run it again',
          );
          final catalog = container.read(cloudStreamCatalogProvider);
          final added = await catalog.addRepository(
            '$site/keep/cs/repo.json',
            scope: CallScope(),
          );
          final plugin = added.packages.single.id;
          await catalog.install(
            plugin,
            repositoryUrl: added.url,
            scope: CallScope(),
          );
          expect((await plugins.get(plugin))?.installedVersion, '1');

          // What start-up's join reads after the relaunch: the installed rows
          // and their details, read as it reads them.
          final sources = await CloudStreamPluginSource.readAll(
            await plugins.installedWithDetails(ExtensionSystem.cloudstream),
            cloudStreamRoot: container.read(cloudStreamRootProvider).path,
          );
          expect([for (final source in sources) source.id], [plugin]);
          expect(
            File(sources.single.filePath).existsSync(),
            isTrue,
            reason: "the plugin's file is in the app's own CloudStream folder",
          );
          expect(
            File(p.join(support.path, kDatabaseFileName)).existsSync(),
            isTrue,
            reason: "the rows are in the app's own database",
          );
          expect(errors, isEmpty);
        } finally {
          if (container.read(cloudStreamRuntimeProvider.exists)) {
            await container.read(cloudStreamRuntimeProvider).close();
          }
          final closes = container.read(databaseClosesProvider);
          container.dispose();
          await closes.settle(const Duration(seconds: 10));
          driftRuntimeOptions.dontWarnAboutMultipleDatabases = warns;
        }
      }, timeout: const Timeout(Duration(minutes: 3)));
    }, skip: _keepSkip());
  });
}
