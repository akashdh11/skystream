/// Home's data on a device (plan 3D, Task 3D-10; Rulings 3D-20, 3D-21 and
/// 3D-22): `HOME-DATA`, run twice on one install of the preview app.
///
/// - **The first run** loads Home's feed over a synthetic SkyStream package
///   whose home is 30 sections of 50 titles, held to 24 of 40; writes its
///   snapshot, drops it at a critical memory warning and restores it; lists
///   Continue watching over three rows; and reads the memory against D7's
///   resident row.
/// - **The second run,** at a real restart with no site, restores the
///   snapshot at start, timing the restore and the UI isolate's largest gap
///   over it, and keeps it through a live fetch that fails.
///
/// The real app starts through `bootstrap()`, as the core loop and the title
/// kinds' suite start it (`integration_test/core_loop/core_loop_test.dart`,
/// `integration_test/titles/title_kinds_test.dart`), so it runs on the app's
/// own data: its support folder, its database and its preferences. Every site
/// is the suite's own process's, on the device's loopback, and every package,
/// title and address is made up.
///
/// **Before anything** it fails at once, writing nothing, unless it runs as
/// the preview app (`expectPreviewApp`, by the app's own id: the production
/// app's data is never touched), and unless `HOME_DATA_RUN` is `first` or
/// `second`, naming the define.
///
/// **The first run,** on a fresh install:
/// 1. **The servers,** each closed at the end: a sky_test `TestHttpServer`;
///    a `PosterServer` of 40 posters; and on the first, one synthetic
///    SkyStream package, `dev.skystream.test.synthetic00`, whose home is
///    `Section 1` to `Section 30` of 50 titles each, `Home <s>.<i>`, every
///    poster the poster server's (`SyntheticSkyStream.serve`; M14).
/// 2. **The app:** `bootstrap()`'s root mounted again with CloudStream's
///    catalog reaching the server over http (`withRootOverrides`,
///    `plainCatalogFetcher`); the shell and the first idle waited for, as the
///    core loop waits for them; and a fresh extension state
///    (`expectFreshExtensionState`), as the core loop checks it.
/// 3. **The choice:** the package installed through SkyStream's catalog, as
///    search60 installs its packages; within 60 s the Home-providers view
///    lists `skystream:dev.skystream.test.synthetic00` ready; Home's choice
///    chooses that entry.
/// 4. **The feed:** the memory read (`before_kb`); the feed listened to;
///    within 60 s it is `loaded`, with `Section 1` to `Section 24` of 40
///    titles each, every target a `ProviderTitle` of the package and every
///    poster the poster server's, at M14's address; its estimate
///    (`homeFeedBytesOf`) at most 1,048,576 bytes; the memory read again
///    (`after_kb`). The snapshot store's read of it holds the same 24
///    sections, every title's address, name and poster, in at most 262,144
///    bytes of stored body.
/// 5. **The drop:** the feed's listener closed, as Home is left; a critical
///    warning on the app's memory-pressure bus drops the unwatched feed, its
///    state `HomeFeedDropped`; listened to again, the feed's first state with
///    sections holds the snapshot's 24, none live, every title's address and
///    poster equal to the live ones' code unit for code unit; then it is
///    `loaded` again, with the same keys and addresses.
/// 6. **Continue watching:** three rows written through the history store: a
///    play of the package's `Home 1.1`, stamped with its package name; a
///    TMDB film's, `tmdb:movie:1`, source `tmdb`, stamped `Unknown`; and a
///    Stremio add-on's film, `tt0000001`, source `addon`, from
///    `https://addon.invalid/manifest.json`, stamped with the add-on's name,
///    `Local Add-on`. The list gives three items, newest first, opening the
///    package's `ProviderTitle`, `TmdbTitle(movie, 1)` and
///    `StremioTitle(movie, tt0000001)` of the add-on's ref, labelled
///    `Synthetic`, none, and `Local Add-on`. `Synthetic` is the package's
///    provider name: its manifest's `name` (`syntheticManifest`), which the
///    SkyStream runtime names its one provider by, and the searchable view
///    its entry.
///
/// **The second run,** on the same install, with no server:
/// - the app started again, a stopwatch running from before `bootstrap()`;
/// - once the shell is up and the data layer ready, the UI isolate's probe
///   (`MaxGapProbe`) starts and the feed is listened to. So the window opens
///   as the data layer is ready, which is also when start-up registers the
///   installed plugin from its row (`app_startup.dart`, step 5) and the
///   searchable and Home-providers views make their first values: it holds
///   that work beside the restore, and a `restore_max_gap_ms` over 16 may be
///   that work's, not the restore's. The exit's traced run separates the two
///   before a gap is put down to the restore;
/// - its first state with sections holds the snapshot's 24, none live:
///   `restore_ms` is the stopwatch then, and `restore_max_gap_ms` the
///   probe's largest gap from the listen to that state;
/// - Home's choice is still the package's;
/// - then the live fetch, its site gone, fails, and the 24 stay.
///
/// The second run never pumps: it looks in real time, as a launch runs, so
/// the window holds no pump of the test's. It ends after the first idle, so
/// that safe start counts the launch complete, and the run can be made again
/// on the same install, as the exit makes a reading over 16 ms again.
///
/// It prints one line, pass or fail, every figure null that its step did not
/// reach, each recorded the moment it is measured:
///
/// ```
/// HOME-DATA {"run":…,"feed":{"sections":…,"items":…,"bytes":…,"ms":…},"snapshot":{"sections":…,"bytes":…},"drop":{"restored":…,"live_same":…},"continue":{"rows":…,"targets":[…],"labels":[…]},"memory":{"before_kb":…,"after_kb":…},"restore":{"ms":…,"max_gap_ms":…,"sections":…},"after_restore":{"phase":…}}
/// ```
///
/// - `run`: the define, `first` or `second`.
/// - `feed`: the loaded feed's sections, its titles in all, its estimate in
///   bytes, and the time from its listen to `loaded`, in ms.
/// - `snapshot`: the stored snapshot's sections, and its stored body's bytes.
/// - `drop`: the sections of the feed's first state with sections after the
///   drop, and whether it loaded again with the same keys and addresses.
/// - `continue`: the list's items, and each one's target, as its toString
///   gives it (every address cut to its host), and label, in its order.
/// - `memory`: on Android the process's own proportional set, the `Pss:` line
///   of `/proc/self/smaps_rollup`, elsewhere its resident set,
///   `ProcessInfo.currentRss`, in kB, before and after the feed loads:
///   recorded, never judged.
/// - `restore`: the second run's time from before `bootstrap()` to the
///   restored snapshot, in ms; the UI isolate's largest gap across the
///   window, from the listen to the restored snapshot, start-up's work after
///   readiness among it, in ms; and the restored sections.
/// - `after_restore`: the phase the live fetch ended at.
///
/// **It stays out of CI's smoke step,** as the core loop and the title kinds'
/// suite do: it needs a fresh install, two runs on one install and the app's
/// own data, and the smoke legs share one install (Ruling 3D-21;
/// `.github/workflows/ci.yml`).
///
/// **Running it,** as the exit's round runs it on each target (Ruling 3D-22),
/// one target at a time, each line under the controller's watchdog: twice on
/// one install, nothing deleted between the runs, `restore_ms` and
/// `restore_max_gap_ms` read on a quiet host. Every server is in its own
/// process, so nothing is served from the Mac:
///
/// ```
/// D='--flavor preview --dart-define=SKYSTREAM_CHANNEL=preview --dart-define=SKYSTREAM_NO_BACKGROUND_UPDATES=true'
/// flutter test integration_test/home/home_data_test.dart -d DEVICE $D --dart-define=HOME_DATA_RUN=first
/// flutter test integration_test/home/home_data_test.dart -d DEVICE $D --dart-define=HOME_DATA_RUN=second
/// ```
///
/// - **macOS** (`-d macos`), under the preview-data guard: before the first
///   run, the preview's support folder,
///   `~/Library/Application Support/dev.akash.skystream.preview`, is moved
///   aside, and its preferences, which live in its user defaults
///   (`SharedPreferencesAsyncFoundationOptions`), are exported
///   (`defaults export dev.akash.skystream.preview FILE`, when
///   `defaults read` finds the domain) and deleted. After the second run, the
///   run's folder and defaults are deleted and the owner's put back, then
///   `build/macos` is removed. The suite keeps the display awake while it
///   runs ([_keepAwake]).
/// - **The TV emulator** (`Television_4K`, `-d SERIAL`), at 1080p
///   through `tool/perf/at_1080p.sh`, with `--no-uninstall`: the preview app
///   is uninstalled before the first run and after the second, never
///   between them:
///
///   ```
///   adb -s SERIAL uninstall dev.akash.skystream.preview
///   bash tool/perf/at_1080p.sh --serial SERIAL -- flutter test integration_test/home/home_data_test.dart -d SERIAL --no-uninstall $D --dart-define=HOME_DATA_RUN=first
///   bash tool/perf/at_1080p.sh --serial SERIAL -- flutter test integration_test/home/home_data_test.dart -d SERIAL --no-uninstall $D --dart-define=HOME_DATA_RUN=second
///   adb -s SERIAL uninstall dev.akash.skystream.preview
///   ```
///
/// `SKYSTREAM_NO_BACKGROUND_UPDATES` keeps the app's own update pass away from
/// the package the first run installs.
// The printed line is the report.
// ignore_for_file: avoid_print
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart'
    show ProviderContainer, ProviderScope, ProviderSubscription;
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:sky_core/sky_core.dart'
    show
        ExtensionSystem,
        MemoryPressureLevel,
        ProviderTitle,
        StremioTitle,
        TitleTarget,
        TmdbKind,
        TmdbTitle;
import 'package:sky_data/sky_data.dart' show ExtensionIds, HistoryEntry;
import 'package:sky_extensions/sky_extensions.dart' show CallScope;
import 'package:sky_test/sky_test.dart' show MaxGapProbe, TestHttpServer;
import 'package:skystream/app/bootstrap/bootstrap.dart'
    show BootstrapDeps, bootstrap;
import 'package:skystream/app/shell/app_shell.dart' show AppShell;
import 'package:skystream/common/data/data_providers.dart'
    show dataReadyProvider, historyStoreProvider, homeSnapshotStoreProvider;
import 'package:skystream/common/diagnostics/startup_timeline.dart'
    show StartupMarks, startupTimelineProvider;
import 'package:skystream/common/extensions/catalog_providers.dart'
    show extensionCatalogsProvider;
import 'package:skystream/common/extensions/stremio_addon_ref.dart'
    show stremioAddonRef;
import 'package:skystream/common/home/continue_watching.dart'
    show continueWatchingProvider;
import 'package:skystream/common/home/home_choice.dart'
    show HomeChosen, homeChoiceProvider;
import 'package:skystream/common/home/home_feed.dart'
    show
        HomeFeedDropped,
        HomeFeedPhase,
        HomeFeedShown,
        HomeFeedState,
        HomeSection,
        homeFeedBytesOf,
        homeFeedProvider;
import 'package:skystream/common/home/home_providers.dart'
    show HomeProvider, HomeReady, homeProvidersProvider;
import 'package:skystream/common/lifecycle/memory_pressure.dart'
    show memoryPressureBusProvider;

import '../perf/support/poster_server.dart';
import '../support/device_steps.dart' show keepAwake, pumpUntil;
import '../support/plain_app.dart'
    show
        expectFreshExtensionState,
        expectPreviewApp,
        plainCatalogFetcher,
        withRootOverrides;
import '../support/synthetic_set.dart' show SkyStreamBatch, SyntheticSkyStream;

/// The run the commands name: `first` on a fresh install, then `second` on
/// the same install.
const _run = String.fromEnvironment('HOME_DATA_RUN');

/// The synthetic package, and its provider's id in the Home-providers view:
/// its base provider's, `skystream:<package>`.
const _package = 'dev.skystream.test.synthetic00';
const _providerId = 'skystream:$_package';

/// The package's provider name: its manifest's `name` (`syntheticManifest`),
/// which the searchable view names it by, and Continue watching labels its
/// rows with.
const _providerName = 'Synthetic';

/// What the synthetic home answers, and what the feed holds of it: 24
/// sections of 40 titles (Ruling 3D-15).
const _homeSections = 30, _homeItems = 50;
const _sections = 24, _items = 40;

/// The most the feed's estimate may come to: with 3A's 524,288 B of memos,
/// inside D7's 2 MB resident row.
const _feedBytes = 1048576;

/// The most stored body a snapshot keeps (Ruling 3D-5).
const _snapshotBytes = 262144;

/// The Stremio add-on Continue watching's add-on row came from, and the name
/// it stamped the row with.
const _addonUrl = 'https://addon.invalid/manifest.json';
const _addonName = 'Local Add-on';

/// How long a wait looks before it looks again.
const _step = Duration(milliseconds: 100);

void main() {
  // Every frame the app asks for is drawn between the test's own pumps, as on
  // a device: the app runs as it would for a person.
  IntegrationTestWidgetsFlutterBinding.ensureInitialized().framePolicy =
      LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;

  testWidgets(
    "Home's data: a synthetic home of 30 sections of 50 held to 24 of 40, its "
    'snapshot written, dropped by a critical warning and restored, and '
    "Continue watching's three rows; then, at a restart with no site, the "
    'snapshot restored at start and kept by a live fetch that fails',
    (tester) async {
      // The HOME-DATA line's figures, in its order: null for a step not
      // reached.
      final feed = <String, Object?>{
        'sections': null,
        'items': null,
        'bytes': null,
        'ms': null,
      };
      final snapshot = <String, Object?>{'sections': null, 'bytes': null};
      final drop = <String, Object?>{'restored': null, 'live_same': null};
      final rail = <String, Object?>{
        'rows': null,
        'targets': null,
        'labels': null,
      };
      final memory = <String, Object?>{'before_kb': null, 'after_kb': null};
      final restore = <String, Object?>{
        'ms': null,
        'max_gap_ms': null,
        'sections': null,
      };
      final afterRestore = <String, Object?>{'phase': null};
      final line = <String, Object?>{
        'run': null,
        'feed': feed,
        'snapshot': snapshot,
        'drop': drop,
        'continue': rail,
        'memory': memory,
        'restore': restore,
        'after_restore': afterRestore,
      };
      // bootstrap()'s error capture replaces both, and the binding checks
      // them as the test body ends, before any tear-down: they are put back
      // first.
      final errorWidgetBuilder = ErrorWidget.builder;
      final debugPrintBefore = debugPrint;
      keepAwake();
      try {
        // Before the app's own data is opened: the preview app's alone, never
        // the production app's.
        await expectPreviewApp();
        if (_run != 'first' && _run != 'second') {
          fail(
            'HOME_DATA_RUN is ${_run.isEmpty ? 'not given' : "'$_run'"}: '
            'pass --dart-define=HOME_DATA_RUN=first on a fresh install, then '
            '--dart-define=HOME_DATA_RUN=second on the same install',
          );
        }
        line['run'] = _run;
        if (_run == 'first') {
          await _FirstRun(
            tester,
            feed: feed,
            snapshot: snapshot,
            drop: drop,
            rail: rail,
            memory: memory,
          ).run();
        } else {
          await _SecondRun(
            tester,
            restore: restore,
            afterRestore: afterRestore,
          ).run();
        }
      } finally {
        print('HOME-DATA ${jsonEncode(line)}');
        ErrorWidget.builder = errorWidgetBuilder;
        debugPrint = debugPrintBefore;
      }
    },
    timeout: const Timeout(Duration(minutes: 10)),
  );
}

/// The first run's steps, on a fresh install. Each records its figures in
/// the line's maps the moment it measures them.
final class _FirstRun {
  _FirstRun(
    this.tester, {
    required this.feed,
    required this.snapshot,
    required this.drop,
    required this.rail,
    required this.memory,
  });

  final WidgetTester tester;

  /// The HOME-DATA line's `feed`, `snapshot`, `drop`, `continue` and
  /// `memory`.
  final Map<String, Object?> feed;
  final Map<String, Object?> snapshot;
  final Map<String, Object?> drop;
  final Map<String, Object?> rail;
  final Map<String, Object?> memory;

  /// The feed's listener, from its load until the drop closes it: Home
  /// showing.
  ProviderSubscription<HomeFeedState>? _shown;

  Future<void> run() async {
    final server = await TestHttpServer.start();
    addTearDown(server.close);
    final posters = await PosterServer.start(count: 40);
    addTearDown(posters.close);
    final sky = SyntheticSkyStream.serve(
      server,
      batches: const [SkyStreamBatch(count: 1)],
      posters: posters.baseUrl,
      homeSections: _homeSections,
      homeItems: _homeItems,
    );
    expect(sky.packages, [_package]);

    final container = await _startApp(tester, [
      plainCatalogFetcher({server.base.authority}),
    ]);
    await expectFreshExtensionState(container);

    final provider = await _install(container, sky);
    await container.read(homeChoiceProvider.notifier).choose(provider);

    memory['before_kb'] = await _memoryKb();
    final loaded = await _loads(container, sky, posters);
    await _stored(container, loaded);
    await _dropped(container, loaded);
    await _continueWatching(container, sky, posters);
  }

  /// Installs the package through SkyStream's catalog, as search60 installs
  /// its packages (`integration_test/perf/support/search60_steps.dart`):
  /// the repository added, then the package installed from it, each call
  /// within 30 s. Then waits up to 60 s for the Home-providers view to list
  /// the package's provider ready, with the view listened to, since Riverpod
  /// pauses a provider nothing listens to, and gives its entry.
  Future<HomeProvider> _install(
    ProviderContainer container,
    SyntheticSkyStream sky,
  ) async {
    final catalog = container
        .read(extensionCatalogsProvider)
        .firstWhere((catalog) => catalog.system == ExtensionSystem.skystream);
    final scope = CallScope();
    final repository = await _within(
      catalog.addRepository(sky.repositoryUrl, scope: scope),
      scope,
      "SkyStream's repository to be added",
    );
    await _within(
      catalog.install(
        sky.plugin(0),
        repositoryUrl: repository.url,
        scope: scope,
      ),
      scope,
      'the package to install',
    );
    final view = container.listen(homeProvidersProvider, (_, _) {});
    try {
      HomeProvider? ready() =>
          switch (view.read().value?.resolve(_providerId)) {
            HomeReady(:final provider) => provider,
            _ => null,
          };
      await pumpUntil(
        tester,
        () => ready() != null,
        reason: '$_providerId to be ready in the Home-providers view',
        timeout: const Duration(seconds: 60),
      );
      return ready()!;
    } finally {
      view.close();
    }
  }

  /// Listens to the feed, as Home shows it, and waits up to 60 s for its
  /// load to end: `loaded`, with 24 sections of 40 titles, each the
  /// package's, each poster the poster server's at M14's address, and an
  /// estimate within D7's share. Gives its sections; the listener stays, as
  /// Home stays shown, until the drop.
  Future<List<HomeSection>> _loads(
    ProviderContainer container,
    SyntheticSkyStream sky,
    PosterServer posters,
  ) async {
    final watch = Stopwatch()..start();
    final shown = _shown = container.listen<HomeFeedState>(homeFeedProvider, (
      _,
      next,
    ) {
      if (feed['ms'] == null &&
          next is HomeFeedShown &&
          next.phase == HomeFeedPhase.loaded) {
        feed['ms'] = watch.elapsedMilliseconds;
      }
    }, fireImmediately: true);
    await pumpUntil(
      tester,
      () => _ended(shown.read()),
      reason: 'the feed to load',
      timeout: const Duration(seconds: 60),
    );
    final state = shown.read();
    if (state is! HomeFeedShown || state.phase != HomeFeedPhase.loaded) {
      fail('the feed did not load: $state');
    }
    final sections = state.sections;
    feed['sections'] = sections.length;
    feed['items'] = sections.fold<int>(0, (sum, s) => sum + s.items.length);
    expect(
      [for (final section in sections) section.key],
      [for (var s = 1; s <= _sections; s++) 'Section $s'],
    );
    for (final (s, section) in sections.indexed) {
      expect(section.items, hasLength(_items), reason: section.key);
      for (final (i, item) in section.items.indexed) {
        final target = item.target;
        expect(
          target is ProviderTitle && target.plugin == sky.plugin(0),
          isTrue,
          reason: "${section.key}'s title ${i + 1}: $target",
        );
        // M14: title i of section s takes poster ((s - 1) * 50 + (i - 1)) %
        // 40, both counted from 1.
        expect(
          item.posterUrl,
          '${posters.baseUrl}/poster/${(s * _homeItems + i) % 40}.png',
          reason: "${section.key}'s title ${i + 1}'s poster",
        );
      }
    }
    final bytes = homeFeedBytesOf(sections);
    feed['bytes'] = bytes;
    expect(bytes, lessThanOrEqualTo(_feedBytes));
    memory['after_kb'] = await _memoryKb();
    return sections;
  }

  /// Reads the snapshot the feed's load saved: the store asked until it
  /// holds the provider's body, 30 s at most, since the feed saves without
  /// waiting. It holds [loaded]'s 24 sections, every title's address, name
  /// and poster, in at most 262,144 bytes of stored body.
  Future<void> _stored(
    ProviderContainer container,
    List<HomeSection> loaded,
  ) async {
    final store = container.read(homeSnapshotStoreProvider);
    int? bytes;
    final clock = Stopwatch()..start();
    while ((bytes = await store.storedBytes(_providerId)) == null) {
      if (clock.elapsed >= const Duration(seconds: 30)) {
        fail("Timed out after 30 s waiting for the feed's snapshot.");
      }
      await tester.pump(_step);
    }
    final read = await store.read(_providerId);
    snapshot['sections'] = read?.sections.length;
    snapshot['bytes'] = bytes;
    expect(read, isNotNull, reason: "the provider's snapshot");
    expect(read!.sections, hasLength(_sections));
    expect([
      for (final section in read.sections)
        for (final item in section.items)
          (section.key, item.address, item.title, item.posterUrl),
    ], _titlesOf(loaded));
    expect(bytes, lessThanOrEqualTo(_snapshotBytes));
  }

  /// The drop (Ruling 3D-16): the feed's listener closed, as Home is left;
  /// a critical warning drops the unwatched feed. Listened to again, its
  /// first state with sections holds the snapshot's 24, none live, every
  /// title's address and poster [loaded]'s exactly; then the live fetch
  /// loads the same keys and addresses again.
  Future<void> _dropped(
    ProviderContainer container,
    List<HomeSection> loaded,
  ) async {
    _shown?.close();
    _shown = null;
    await tester.pump(_step);
    // Heard through a weak listener, which neither builds the feed nor keeps
    // it listened to.
    final told = <HomeFeedState>[];
    final weak = container.listen<HomeFeedState>(
      homeFeedProvider,
      (_, next) => told.add(next),
      weak: true,
    );
    container
        .read(memoryPressureBusProvider)
        .emit(MemoryPressureLevel.critical, source: 'home data suite');
    weak.close();
    expect(told, [
      const HomeFeedDropped(),
    ], reason: 'the warning drops the unwatched feed');
    await tester.pump(_step);

    final heard = <HomeFeedState>[];
    final again = container.listen<HomeFeedState>(
      homeFeedProvider,
      (_, next) => heard.add(next),
      fireImmediately: true,
    );
    try {
      await pumpUntil(
        tester,
        () => heard.any(_hasSections) || heard.any(_ended),
        reason: "the feed's first state with sections after the drop",
        timeout: const Duration(seconds: 60),
      );
      final restored = heard.firstWhere(
        _hasSections,
        orElse: () => fail('no snapshot was restored: ${heard.last}'),
      );
      final sections = (restored as HomeFeedShown).sections;
      drop['restored'] = sections.length;
      expect(
        [for (final section in sections) section.live],
        List.filled(_sections, false),
        reason: "the snapshot's sections, none live",
      );
      expect(
        _titlesOf(sections),
        _titlesOf(loaded),
        reason: "the snapshot's 24, every address and poster the live ones'",
      );

      await pumpUntil(
        tester,
        () => _ended(again.read()),
        reason: 'the live fetch after the restore',
        timeout: const Duration(seconds: 60),
      );
      final live = again.read();
      final same =
          live is HomeFeedShown &&
          live.phase == HomeFeedPhase.loaded &&
          listEquals(_titlesOf(live.sections), _titlesOf(loaded));
      drop['live_same'] = same;
      expect(same, isTrue, reason: 'loaded again, the same keys and addresses');
    } finally {
      again.close();
    }
  }

  /// Continue watching over three rows written through the history store,
  /// newest first: the package's `Home 1.1`, a TMDB film, and an add-on's
  /// film. It gives three items, each opening its title's own kind and
  /// labelled by its provider's name, none for the TMDB film.
  Future<void> _continueWatching(
    ProviderContainer container,
    SyntheticSkyStream sky,
    PosterServer posters,
  ) async {
    final history = container.read(historyStoreProvider);
    final now = DateTime.now().millisecondsSinceEpoch;
    final home = '${sky.site}/title/home/1/1';
    await history.saveProgress(
      HistoryEntry(
        titleUrl: home,
        title: 'Home 1.1',
        posterUrl: '${posters.baseUrl}/poster/0.png',
        contentType: 'movie',
        provider: _package,
        positionMs: 600000,
        durationMs: 6000000,
        updatedAtMs: now,
      ),
    );
    await history.saveProgress(
      HistoryEntry(
        titleUrl: 'tmdb:movie:1',
        title: 'Synthetic TMDB Film',
        posterUrl: '${posters.baseUrl}/poster/1.png',
        contentType: 'movie',
        provider: 'Unknown',
        tmdbId: 1,
        source: 'tmdb',
        positionMs: 600000,
        durationMs: 6000000,
        updatedAtMs: now - 1000,
      ),
    );
    await history.saveProgress(
      HistoryEntry(
        titleUrl: 'tt0000001',
        title: 'Synthetic Add-on Film',
        posterUrl: '${posters.baseUrl}/poster/2.png',
        contentType: 'movie',
        provider: _addonName,
        imdbId: 'tt0000001',
        source: 'addon',
        addonUrl: _addonUrl,
        addonType: 'movie',
        positionMs: 600000,
        durationMs: 6000000,
        updatedAtMs: now - 2000,
      ),
    );

    final list = container.listen(continueWatchingProvider, (_, _) {});
    try {
      await pumpUntil(
        tester,
        () => (list.read().value?.length ?? 0) >= 3,
        reason: "Continue watching's three rows",
        timeout: const Duration(seconds: 30),
      );
      final items = list.read().value!;
      rail['rows'] = items.length;
      rail['targets'] = [for (final item in items) '${item.target}'];
      rail['labels'] = [for (final item in items) item.providerLabel];
      expect(
        [for (final item in items) item.target],
        <TitleTarget>[
          ProviderTitle(sky.plugin(0), home, name: 'Home 1.1'),
          const TmdbTitle(TmdbKind.movie, 1, name: 'Synthetic TMDB Film'),
          StremioTitle(
            'movie',
            'tt0000001',
            addonRef: stremioAddonRef(ExtensionIds.stremio(_addonUrl)),
            name: 'Synthetic Add-on Film',
          ),
        ],
      );
      expect(
        [for (final item in items) item.providerLabel],
        [_providerName, null, _addonName],
      );
    } finally {
      list.close();
    }
  }
}

/// The second run's steps, on the first run's install, with no server. It
/// waits in real time and never pumps.
final class _SecondRun {
  _SecondRun(this.tester, {required this.restore, required this.afterRestore});

  final WidgetTester tester;

  /// The HOME-DATA line's `restore` and `after_restore`.
  final Map<String, Object?> restore;
  final Map<String, Object?> afterRestore;

  Future<void> run() async {
    final watch = Stopwatch()..start();
    unawaited(bootstrap());
    await _waitUntil(
      () => find.byType(AppShell).evaluate().isNotEmpty,
      what: 'the shell',
      within: const Duration(seconds: 60),
    );
    final container = ProviderScope.containerOf(
      tester.element(find.byType(AppShell)),
    );
    await container
        .read(dataReadyProvider.future)
        .timeout(
          const Duration(seconds: 60),
          onTimeout: () =>
              fail('Timed out after 60 s waiting for the data layer.'),
        );

    // The window: from the listen, as the data layer is ready, to the first
    // state with sections, or to a state that ends with none. It opens as
    // start-up registers the installed plugin from its row and the views make
    // their first values, so it holds that work beside the restore: a gap
    // over 16 ms may be that work's, which the exit's traced run tells apart.
    final first = Completer<HomeFeedState>();
    final probe = MaxGapProbe.start();
    final listened = container.listen<HomeFeedState>(homeFeedProvider, (
      _,
      next,
    ) {
      if (first.isCompleted) return;
      if (_hasSections(next)) {
        final gap = probe.stop();
        restore['ms'] = watch.elapsedMilliseconds;
        restore['max_gap_ms'] = gap.inMicroseconds / 1000;
        first.complete(next);
      } else if (_ended(next)) {
        probe.stop();
        first.complete(next);
      }
    }, fireImmediately: true);
    try {
      final state = await first.future.timeout(
        const Duration(seconds: 60),
        onTimeout: () => fail(
          "Timed out after 60 s waiting for the feed's first state with "
          'sections: ${listened.read()}',
        ),
      );
      if (state is! HomeFeedShown || state.sections.isEmpty) {
        fail(
          'no snapshot was restored: the feed is $state. Run '
          'HOME_DATA_RUN=first on this install first.',
        );
      }
      final sections = state.sections;
      restore['sections'] = sections.length;
      expect(
        [for (final section in sections) section.key],
        [for (var s = 1; s <= _sections; s++) 'Section $s'],
      );
      expect(
        [for (final section in sections) section.live],
        List.filled(_sections, false),
        reason: "the snapshot's sections, none live",
      );
      // The snapshot's own, read after the window.
      final stored = await container
          .read(homeSnapshotStoreProvider)
          .read(_providerId);
      expect(stored, isNotNull, reason: "the provider's snapshot");
      expect(_titlesOf(sections), [
        for (final section in stored!.sections)
          for (final item in section.items)
            (section.key, item.address, item.title, item.posterUrl),
      ], reason: "the restored sections are the snapshot's");
      expect(container.read(homeChoiceProvider), const HomeChosen(_providerId));

      // The live fetch: its site gone with the first run, it fails, and the
      // 24 stay.
      await _waitUntil(
        () => _ended(listened.read()),
        what: 'the live fetch to end',
        within: const Duration(seconds: 60),
      );
      final after = listened.read();
      afterRestore['phase'] = after is HomeFeedShown
          ? after.phase.name
          : '$after';
      if (after is! HomeFeedShown) fail('the feed left its home: $after');
      expect(after.phase, HomeFeedPhase.failed);
      expect(
        _titlesOf(after.sections),
        _titlesOf(sections),
        reason: 'the 24 kept',
      );

      // The first idle, so that safe start counts this launch complete.
      final timeline = container.read(startupTimelineProvider);
      await _waitUntil(
        () => timeline[StartupMarks.firstIdle] != null,
        what: 'first idle',
        within: const Duration(seconds: 30),
      );
    } finally {
      probe.stop();
      listened.close();
    }
  }
}

/// Whether [state] shows sections: the snapshot's or live ones.
bool _hasSections(HomeFeedState state) =>
    state is HomeFeedShown && state.sections.isNotEmpty;

/// Whether [state] is one a fetch ends at: `loaded` or `failed`, or one that
/// shows no provider's home at all.
bool _ended(HomeFeedState state) => switch (state) {
  HomeFeedShown(:final phase) =>
    phase == HomeFeedPhase.loaded || phase == HomeFeedPhase.failed,
  _ => true,
};

/// Each title of [sections], in order: its section's key, its address, its
/// name and its poster, what a snapshot keeps of it (D5).
List<(String, String, String, String?)> _titlesOf(List<HomeSection> sections) =>
    [
      for (final section in sections)
        for (final item in section.items)
          (section.key, _addressOf(item.target), item.title, item.posterUrl),
    ];

/// [target]'s address on its provider, or, for a target of no provider, its
/// toString, every address cut to its host.
String _addressOf(TitleTarget target) =>
    target is ProviderTitle ? target.address : '$target';

/// The process's memory in kB (Ruling 3D-21): on Android its own
/// proportional set, the `Pss:` line of `/proc/self/smaps_rollup`; elsewhere
/// its resident set, `ProcessInfo.currentRss`, in KiB. Null when Android's
/// file can't be read, since the figure is recorded and never judged.
Future<int?> _memoryKb() async {
  if (!Platform.isAndroid) return ProcessInfo.currentRss ~/ 1024;
  try {
    final rollup = await File('/proc/self/smaps_rollup').readAsString();
    final pss = RegExp(r'^Pss:\s+(\d+) kB', multiLine: true).firstMatch(rollup);
    return pss == null ? null : int.parse(pss[1]!);
  } on FileSystemException {
    return null;
  }
}

/// [call], or a [TestFailure] that names [what] once 30 s have passed, with
/// [scope] cancelled, so nothing it started runs on.
Future<T> _within<T>(Future<T> call, CallScope scope, String what) =>
    call.timeout(
      const Duration(seconds: 30),
      onTimeout: () {
        scope.cancel();
        throw TestFailure('Timed out after 30 s waiting for $what.');
      },
    );

/// Starts the real app through bootstrap(), as the core loop does, its root
/// mounted again with [more] ([withRootOverrides]), waits for the shell and
/// the first idle, and gives the app's provider container, the shell's.
Future<ProviderContainer> _startApp(
  WidgetTester tester,
  List<Override> more,
) async {
  unawaited(
    bootstrap(
      BootstrapDeps(
        run: (root) =>
            // The root is bootstrap()'s ProviderScope, mounted again with the
            // suite's overrides: a ProviderScope at the root still.
            // ignore: riverpod_lint/missing_provider_scope
            runApp(withRootOverrides(root, more)),
      ),
    ),
  );
  await pumpUntil(
    tester,
    () => find.byType(AppShell).evaluate().isNotEmpty,
    reason: 'the shell',
    timeout: const Duration(seconds: 60),
  );
  final container = ProviderScope.containerOf(
    tester.element(find.byType(AppShell)),
  );
  final timeline = container.read(startupTimelineProvider);
  await pumpUntil(
    tester,
    () => timeline[StartupMarks.firstIdle] != null,
    reason: 'first idle',
    timeout: const Duration(seconds: 30),
  );
  return container;
}

/// Looks every 100 ms, in real time and never pumping, until [done] holds:
/// the second run's waits, so that the app runs as at a launch. At [within]
/// it fails, naming [what] it waited for.
Future<void> _waitUntil(
  bool Function() done, {
  required String what,
  required Duration within,
}) async {
  final clock = Stopwatch()..start();
  while (!done()) {
    if (clock.elapsed >= within) {
      throw TestFailure(
        'Timed out after ${within.inSeconds} s waiting for $what.',
      );
    }
    await Future<void>.delayed(_step);
  }
}
