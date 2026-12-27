// The app harness over `SkyStreamApp` (task 1G-11): the overrides that give the
// app what start-up gives it before the first frame, and `pumpApp`, which
// pumps the app on them. Every test of the app's root uses it, so a test needs
// no platform, no disk and no network, and none of them builds the real router
// unless it asks for it (`realRouter`, 1G-14).
import 'dart:async' show Completer;
import 'dart:io' show Directory;

import 'package:clock/clock.dart';

import 'package:dio/dio.dart' show Dio, Interceptor;
import 'package:flutter/widgets.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart'
    show CacheObject, MemoryCacheSystem, NonStoringObjectProvider;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart' show GoRoute, GoRouter;
import 'package:path/path.dart' as p;
import 'package:sky_core/sky_core.dart' show DeviceFacts, SafeStartDecision;
import 'package:sky_data/sky_data.dart' show V2Importer;
import 'package:sky_net/sky_net.dart' show ClearanceHook;
import 'package:skystream/app/app.dart';
import 'package:skystream/app/app_providers.dart';
import 'package:skystream/app/background/app_idle_scheduler_provider.dart';
import 'package:skystream/app/background/idle_scheduler.dart'
    show AppIdleScheduler;
import 'package:skystream/app/bootstrap/app_startup.dart'
    show monotonicStopwatchProvider;
import 'package:skystream/app/bootstrap/first_frame.dart';
import 'package:skystream/app/bootstrap/import_mark.dart';
import 'package:skystream/app/desktop/mac_menu_bar.dart';
import 'package:skystream/app/diagnostics/app_diagnostics.dart';
import 'package:skystream/app/router/app_router.dart';
import 'package:skystream/app/router/navigation_overrides.dart';
import 'package:skystream/app/tracking/tracking_overrides.dart';
import 'package:skystream/app/router/player_on_top.dart';
import 'package:skystream/app/router/player_screen_builder.dart';
import 'package:skystream/app/storage/app_caches.dart'
    show
        earlierLoaderFilesProvider,
        earlierTempFilesProvider,
        oldPlayerLeftoverProvider;
import 'package:skystream/common/app_info/app_version.dart'
    show keptAppVersionProvider;
import 'package:skystream/common/artwork/artwork_providers.dart';
import 'package:skystream/common/background/background_updates_provider.dart';
import 'package:skystream/common/background/idle_scheduler_provider.dart';
import 'package:skystream/common/data/data_providers.dart';
import 'package:skystream/common/device/device_facts_provider.dart';
import 'package:skystream/common/diagnostics/diagnostics_providers.dart';
import 'package:skystream/common/diagnostics/startup_timeline.dart';
import 'package:skystream/common/extensions/cloudstream_providers.dart'
    show cloudStreamRuntimeProvider;
import 'package:skystream/common/extensions/extension_attention.dart'
    show ExtensionAttention, extensionAttentionProvider;
import 'package:skystream/common/extensions/extension_providers.dart'
    show jsPoolProvider;
import 'package:skystream/common/extensions/nuvio_providers.dart'
    show nuvioRuntimeProvider;
import 'package:skystream/common/extensions/stremio_play.dart'
    show subtitleLanguageNameProvider;
import 'package:skystream/common/lifecycle/app_lifecycle_controller.dart';
import 'package:skystream/common/net/net_providers.dart';
import 'package:skystream/common/sources/episode_link_finder.dart'
    show EpisodeLinkFinder;
import 'package:skystream/common/sources/episode_links.dart'
    show episodeLinksProvider;
import 'package:skystream/common/storage/app_cache.dart' show OwnedCache;
import 'package:skystream/features/player/domain/track_language.dart'
    show languageNameOf;

import '../../support/memory_secure_store.dart';
import '../../support/memory_tracker_sync_store.dart';
import '../../support/player_probe.dart';
import 'fake_diagnostics.dart';
import 'fake_import_mark.dart';
import 'fake_network_cost_probe.dart';
import 'floor_count.dart';
import 'test_cloudstream.dart';
import 'test_js_pool.dart';
import 'test_preferences.dart';

/// What a phone reports: not a TV, not a desktop, and 4 GB of RAM.
///
/// Facts are not the theme. On flutter_test's default test view, 800 x 600 dp
/// for the window and the screen alike, these facts are themed as a tablet:
/// the view's short side is exactly 600 dp, where nightfall's `FormFactor`
/// makes a device a tablet. [setPhoneScreen] gives a test a phone's view.
const DeviceFacts _phoneFacts = DeviceFacts(
  isTv: false,
  isDesktopOs: false,
  osLowRamFlag: false,
  is32BitUserland: false,
  totalRamMb: 4096,
);

/// The overrides that stand in for what start-up gives the app before its first
/// frame, so that a test builds the app with no platform behind it.
///
/// **They mirror `appOverrides`** (lib/app/bootstrap/bootstrap.dart), the list
/// start-up hands the app's root scope: each provider that one overrides is
/// overridden here too, with a test's stand-in where the real value needs a
/// platform (the final review's M5). Seven are left to their defaults, which
/// serve a test as start-up's values would: `defaultHomeDestinationProvider`
/// (Home, the tab saved by default), `v2DataOnDeviceProvider` (true, so an
/// import that a test's [prefs] leave to run shows the migration screen),
/// `dohResolverProvider` (no test connects), `playerDataReadyProvider` (ready
/// at once, as `dataReadyProvider` is here), `coldLinkProvider` and
/// `databaseClosesProvider`, which start-up keeps across a Restart: a test's
/// container has its own, its router is its first, and nothing restarts it,
/// and `cloudStreamFullScreenDevicesProvider`, whose devices ask the platform
/// nothing (plan 2F-10's `systemFullScreenDeviceOverride` asks it). A provider
/// added there is added here, or named in this paragraph.
///
/// - **`preferencesProvider`** is the app's `Preferences` over memory
///   (`testPreferences`), holding the v2 import as done (`v2_import_version` 1)
///   and [locale] as the saved language, so the app speaks it through 1G-8's
///   rule, with [prefs] on top. That is why this is asynchronous: it opens the
///   preferences.
/// - **`safeStartDecisionProvider`** is a normal start.
/// - **`subtitleLanguageNameProvider`** is the player's `languageNameOf`, as
///   start-up gives it: `lib/common/` names a Stremio subtitle by it (plan
///   2I, Ruling 2I-6).
/// - **`episodeLinksProvider`** is the app's own finder, as start-up gives it.
/// - **`appRouterProvider`** is a router with one route, a long list for a test
///   to scroll, so the real route table (and with it the shell, the player and
///   the data layer) is never built. **`playerOnTopProvider`** is then a
///   `ValueNotifier<bool>` that starts false, which a test flips itself to put
///   the player on top, as no route of the test router is the player:
///   `container.read(playerOnTopProvider) as ValueNotifier<bool>`. It has to be
///   overridden with the router in any case, since the real one reads
///   `appRouterProvider`, and `appIdleSchedulerProvider` reads it (1G-3's
///   report).
/// - With [realRouter] both are left as they are: the app runs on its real
///   router and shell, and `playerScreenBuilderProvider` builds the stand-in
///   `PlayerProbe` in place of the player, which needs an engine.
/// - **`skyImageCacheManagerProvider`** is a real `SkyImageCacheManager` over
///   in-memory storage, because the provider's type is concrete: a fake would
///   not be one (1F Ruling 6, 1G Ruling 22). Building it installs it as the
///   default image cache manager, as in the app. Its records count the artwork
///   trims that read them, per floor ([FloorCount]): past [kRunawayCap] within
///   one, the trim has lost its floor and runs again at once, which no test
///   timeout ends. The scheduler is then disposed, which stops the prune too,
///   and the fault is reported through `FlutterError.reportError`, so the test
///   fails at once instead of holding CI to its cap (backlog g33).
/// - **`networkCostProbeProvider`** is a [FakeNetworkCostProbe]: the real
///   probe's EventChannel reports a missing plugin as an error.
/// - **`deviceFactsProvider`** is [facts], a phone's unless given, and
///   **`systemLongPressTimeoutProvider`** is [longPressTimeout], where null is
///   the platform's default. A phone's facts are not a phone's theme: on the
///   default test view they are themed as a tablet (see [pumpApp]), so a test
///   that needs a phone throughout calls [setPhoneScreen] too.
/// - **`appSupportDirectoryProvider`** is a folder under the system's
///   temporary one that is never made: the data layer is faked here, so
///   nothing should write to it.
/// - **`crashStoreProvider`** is the in-memory diagnostics' crash store, the
///   same one `appDiagnosticsProvider` holds, as in the app.
/// - **`idleSchedulerProvider`**, what features reach, is
///   `appIdleSchedulerProvider`'s scheduler, as in the app.
/// - **`...navigationOverrides()`**, whole, as the app's root scope carries them
///   (1E Ruling 61): `appNavigatorProvider` is the navigator on the test router,
///   and `playerUpProvider`, which `PlayerGate` reads, is
///   `playerPresenceProvider`.
///   A scope takes one override of a provider, so a test overrides neither.
/// - **`...trackingOverrides()`**, whole too: the player's reports go to the
///   accounts' own, which tell nobody while nobody is signed in.
///
/// And what `AppStartup.start()` reads once the first frame is up (1G-13):
///
/// - **`firstFrameRasterizedProvider`** is [firstFrame]'s future when it is
///   given: the engine's raster signal never comes in a widget test, so
///   `pumpApp` completes one after its first pump. Without it, start-up waits
///   for that signal for good, and goes no further than the work before it.
/// - **`appDiagnosticsProvider`** is `fakeDiagnostics()`, in memory: the app's
///   tests drive no diagnostics.
/// - **`startupTimelineProvider`** is a new `StartupTimeline`.
/// - **`monotonicStopwatchProvider`** is `clock.stopwatch`, so the floors of
///   start-up's recurring tasks and its 20 s count follow the test's fake time.
/// - **`dataReadyProvider`** completes at once, and **`v2ImporterProvider`** is
///   a `Fake` that is never run: the preferences hold the import as done.
///   [importer], when given, builds the importer instead, for a test whose
///   [prefs] leave the import to run. **`importMarkProvider`** is in memory
///   ([FakeImportMark]): the app's is a file.
/// - **`clearanceHookProvider`** loads nothing, and **`httpCacheStoreProvider`**
///   is null: the idle prune has no cache to prune.
/// - **`earlierTempFilesProvider`** (plan 6F) and
///   **`earlierLoaderFilesProvider`** have no files: the app's look into the
///   temporary folder and the cache folder, on a worker isolate.
///   **`oldPlayerLeftoverProvider`** (plan 7A) finds nothing.
/// - **`jsPoolProvider`**, which start-up puts in the runtime hub, is a pool
///   that starts no worker and touches no disk ([testJsPool]): the app's keeps
///   its state in the app's database, which these tests never open, and its
///   compiled scripts in the support folder, which is never made.
/// - **`cloudStreamRuntimeProvider`**, which start-up also puts in the hub, is
///   a runtime that starts no engine ([testCloudStreamRuntime]), and
///   **`extensionPluginStoreProvider`**, whose installed CloudStream plugins
///   start-up registers on it, has none ([NoInstalledPlugins]): the app's
///   store is in the app's database. **`extensionFailureStoreProvider`**,
///   whose `load` rows the CloudStream join clears (plan 2H-7), keeps them in
///   memory ([MemoryFailureStore]). **`keptAppVersionProvider`**, which
///   start-up reads before the runtime, is a version of its own: the
///   platform's package info has no plugin in a test.
/// - **`backgroundUpdatesWantedProvider`**, the seam of the extensions'
///   background update pass (plan 2H-9), is false: the pass's catalogs read
///   the app's database and its folders, which these tests never open, 30 s
///   into a session. Start-up's own test schedules it.
/// - **`trackerSyncStoreProvider`** and **`secureStoreProvider`** are empty and
///   in memory: once the data layer is ready, start-up asks the first for
///   sign-ins that have ended, and 30 s into a session it looks after the
///   trackers' sign-ins (plan 6E). The app's are in its database and in the
///   platform's own store.
///
/// A test hands the list to its `ProviderScope` as a variable, never as a
/// literal list: riverpod_lint checks a literal override list, and takes a scope
/// for the root only as the direct argument of `pumpWidget` (1E Ruling 35).
Future<List<Override>> appTestOverrides({
  DeviceFacts? facts,
  Locale locale = const Locale('en'),
  Duration? longPressTimeout,
  Completer<void>? firstFrame,
  bool realRouter = false,
  Map<String, Object> prefs = const {},
  V2Importer Function(Ref ref)? importer,
}) async {
  final preferences = await testPreferences({
    'v2_import_version': 1,
    'language': locale.toLanguageTag(),
    ...prefs,
  });
  final trackerMarks = MemoryTrackerSyncStore();
  await trackerMarks.warm();
  final diagnostics = fakeDiagnostics();
  final records = _CappedRecords();
  return [
    preferencesProvider.overrideWithValue(preferences),
    safeStartDecisionProvider.overrideWithValue(SafeStartDecision.normal),
    subtitleLanguageNameProvider.overrideWithValue(languageNameOf),
    episodeLinksProvider.overrideWith((ref) => EpisodeLinkFinder(ref.read)),
    if (realRouter)
      playerScreenBuilderProvider.overrideWithValue(
        (launch) => PlayerProbe(launch: launch),
      )
    else ...[
      appRouterProvider.overrideWith((ref) {
        final router = GoRouter(
          routes: [
            GoRoute(path: '/', builder: (context, state) => const _TestPage()),
          ],
        );
        ref.onDispose(router.dispose);
        return router;
      }),
      playerOnTopProvider.overrideWith((ref) {
        final onTop = ValueNotifier<bool>(false);
        ref.onDispose(onTop.dispose);
        return onTop;
      }),
    ],
    skyImageCacheManagerProvider.overrideWith((ref) {
      records.onRunaway = () => _stopRunaway(ref);
      return buildSkyImageCacheManager(
        ref,
        repo: records,
        fileSystem: MemoryCacheSystem(),
      );
    }),
    networkCostProbeProvider.overrideWith((ref) => FakeNetworkCostProbe()),
    deviceFactsProvider.overrideWithValue(facts ?? _phoneFacts),
    systemLongPressTimeoutProvider.overrideWithValue(longPressTimeout),
    appSupportDirectoryProvider.overrideWithValue(
      Directory(
        p.join(Directory.systemTemp.path, 'skystream_app_test_support'),
      ),
    ),
    crashStoreProvider.overrideWithValue(diagnostics.crashStore),
    idleSchedulerProvider.overrideWith(
      (ref) => ref.watch(appIdleSchedulerProvider),
    ),
    if (firstFrame != null)
      firstFrameRasterizedProvider.overrideWith((ref) => firstFrame.future),
    appDiagnosticsProvider.overrideWithValue(diagnostics),
    startupTimelineProvider.overrideWithValue(StartupTimeline()),
    monotonicStopwatchProvider.overrideWithValue(clock.stopwatch),
    dataReadyProvider.overrideWith((ref) async {}),
    if (importer != null)
      v2ImporterProvider.overrideWith(importer)
    else
      v2ImporterProvider.overrideWithValue(_NeverRunImporter()),
    importMarkProvider.overrideWithValue(FakeImportMark.of(prefs)),
    clearanceHookProvider.overrideWithValue(const _NoClearance()),
    httpCacheStoreProvider.overrideWithValue(null),
    earlierTempFilesProvider.overrideWithValue(
      OwnedCache(
        'earlier-temp-files',
        bytes: () async => 0,
        clear: () async {},
      ),
    ),
    oldPlayerLeftoverProvider.overrideWith((_) async => null),
    earlierLoaderFilesProvider.overrideWithValue(
      OwnedCache(
        'earlier-loader-files',
        bytes: () async => 0,
        clear: () async {},
      ),
    ),
    jsPoolProvider.overrideWith(testJsPool),
    nuvioRuntimeProvider.overrideWith(testNuvioRuntime),
    cloudStreamRuntimeProvider.overrideWith(testCloudStreamRuntime),
    extensionPluginStoreProvider.overrideWithValue(NoInstalledPlugins()),
    extensionFailureStoreProvider.overrideWithValue(MemoryFailureStore()),
    keptAppVersionProvider.overrideWith((ref) async => '3.0.0 +300'),
    backgroundUpdatesWantedProvider.overrideWithValue(false),
    extensionAttentionProvider.overrideWith(_NothingWaits.new),
    trackerSyncStoreProvider.overrideWithValue(trackerMarks),
    secureStoreProvider.overrideWithValue(MemorySecureStore()),
    ...navigationOverrides(),
    ...trackingOverrides(),
  ];
}

/// The cache's records, holding none, that count the artwork trims which read
/// them (`getAllObjects`, once a trim) per the trim's floor, 30 min, and call
/// [onRunaway] once when the trim has lost it (see [FloorCount]).
class _CappedRecords extends NonStoringObjectProvider {
  _CappedRecords() {
    _count.onRunaway = () {
      if (_ranAway) return;
      _ranAway = true;
      onRunaway?.call();
    };
  }

  final FloorCount _count = FloorCount(const Duration(minutes: 30));
  bool _ranAway = false;

  /// What to do, once, when the trim has lost its floor.
  void Function()? onRunaway;

  @override
  Future<List<CacheObject>> getAllObjects() {
    _count.note();
    return super.getAllObjects();
  }
}

/// Stops the app's idle work, whose artwork trim has lost its floor, and
/// reports it, so that the test fails now: the scheduler is reached through
/// [ref], as the app reaches it.
void _stopRunaway(Ref ref) {
  ref.read(appIdleSchedulerProvider).dispose();
  FlutterError.reportError(
    FlutterErrorDetails(
      exception: StateError(
        'an idle task ran more than $kRunawayCap times within one floor: it '
        'lost its floor',
      ),
      library: 'the app test harness',
      context: ErrorDescription(
        'while the artwork trim read the cache records',
      ),
    ),
  );
}

/// The importer of a launch whose import is done: start-up never runs it, and
/// any call fails the test.
class _NeverRunImporter extends Fake implements V2Importer {}

/// A clearance hook with nothing to load and nothing to apply.
class _NoClearance implements ClearanceHook {
  const _NoClearance();

  @override
  Future<void> ready() => Future<void>.value();

  @override
  Interceptor? interceptorFor(Dio dio) => null;
}

/// Pumps the app, as 1G-14 mounts it, on [appTestOverrides], and settles: the
/// router has parsed its location and the page is up.
///
/// - [wrapInMenuBar] puts the macOS menu bar above the app, as 1G-14 does:
///   `const MacMenuBar(child: SkyStreamApp())`.
/// - [realRouter] runs the app on its real router and shell, with the player's
///   stand-in (see [appTestOverrides]). The app is first resumed, as a device
///   is in the foreground when the app starts and as 1E's harness does
///   (`pumpRouterApp`): a widget test starts with no lifecycle state.
/// - [onIdleActivity], when it is given, is called for each activity that the
///   app's `IdleActivityScope` reports to the idle scheduler, so a test sees
///   what the scope reports (1G-3's review). `appIdleSchedulerProvider` is then
///   a scheduler built from the same two signals as the app's (the lifecycle's
///   foreground and `playerOnTopProvider`) whose `reportActivity` also calls
///   it. Its pointer and key signals are not attached: a drag is pointer events
///   too, and a test of the scope's link would pass without the link if they
///   were.
/// - [more] overrides what [appTestOverrides] leaves as the app has it.
///
/// Start-up runs as in the app: `SkyStreamApp` starts it, and the first frame it
/// waits for is a completer that `pumpApp` completes after its first pump, so
/// the work that follows the first frame has run by the time it returns.
///
/// **The view is a tablet's** unless the test changes it. flutter_test's
/// default test view is 800 x 600 dp (2400 x 1800 pixels at 3x), for the window
/// and the screen alike, and its short side is exactly 600 dp, where nightfall's
/// `FormFactor` makes a device a tablet. So the theme is a tablet's above the
/// chain, which goes by the screen, and below it, which goes by the window,
/// even with a phone's facts. The default stays, since the test of a phone's
/// window on a tablet needs a tablet's screen. A test that needs a phone's view
/// calls [setPhoneScreen] first.
///
/// The app is the root of the tree, so the scope's overrides are a variable (see
/// [appTestOverrides]). The test binding unmounts the app after each test, which
/// disposes the scope and with it the keep-alive providers' timers, before
/// flutter_test checks for pending ones.
Future<void> pumpApp(
  WidgetTester tester, {
  DeviceFacts? facts,
  Locale locale = const Locale('en'),
  Duration? longPressTimeout,
  VoidCallback? onIdleActivity,
  bool wrapInMenuBar = false,
  bool realRouter = false,
  List<Override> more = const [],
}) async {
  if (realRouter) {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
  }
  final firstFrame = Completer<void>();
  final overrides = [
    ...await appTestOverrides(
      facts: facts,
      locale: locale,
      longPressTimeout: longPressTimeout,
      firstFrame: firstFrame,
      realRouter: realRouter,
    ),
    if (onIdleActivity != null)
      appIdleSchedulerProvider.overrideWith((ref) {
        final scheduler = _ReportingScheduler(
          foreground: ref.watch(appLifecycleControllerProvider).foreground,
          playerOnTop: ref.watch(playerOnTopProvider),
          onReport: onIdleActivity,
        );
        ref.onDispose(scheduler.dispose);
        return scheduler;
      }),
    ...more,
  ];
  await tester.pumpWidget(
    ProviderScope(
      overrides: overrides,
      child: wrapInMenuBar
          ? const MacMenuBar(child: SkyStreamApp())
          : const SkyStreamApp(),
    ),
  );
  firstFrame.complete();
  await tester.pumpAndSettle();
}

/// Makes the test view a phone's: a window and a screen of 400 x 800 dp (1200 x
/// 2400 pixels at 3x), so that a phone's facts get a phone's theme above the
/// chain and below it. The view is put back when the test ends.
///
/// Call it before [pumpApp]: the theme above the chain is built from the screen
/// when the app is built.
void setPhoneScreen(WidgetTester tester) {
  tester.view
    ..physicalSize = const Size(1200, 2400)
    ..devicePixelRatio = 3;
  tester.view.display
    ..size = const Size(1200, 2400)
    ..devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  addTearDown(tester.view.display.reset);
}

/// An [AppIdleScheduler] that also tells [onReport] of every activity it is
/// told of.
class _ReportingScheduler extends AppIdleScheduler {
  _ReportingScheduler({
    required super.foreground,
    required super.playerOnTop,
    required this.onReport,
  });

  final VoidCallback onReport;

  @override
  void reportActivity() {
    super.reportActivity();
    onReport();
  }
}

/// Nothing waits for the person, and nobody looks: the harness has no store to
/// follow.
class _NothingWaits extends ExtensionAttention {
  @override
  void start() {}
}

/// The one page of the test router: a list that is longer than the window.
class _TestPage extends StatelessWidget {
  const _TestPage();

  @override
  Widget build(BuildContext context) => ListView(
    children: [for (var i = 0; i < 40; i++) const SizedBox(height: 100)],
  );
}
