import 'dart:async';

import 'package:flutter/foundation.dart'
    show
        ValueListenable,
        defaultTargetPlatform,
        kReleaseMode,
        visibleForTesting;
import 'package:flutter/widgets.dart' show WidgetsBinding;
import 'package:nightfall/nightfall.dart' show ArtworkMemoryPolicy;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_core/sky_core.dart'
    show
        AppDestination,
        CrashKind,
        CrashRecord,
        IdleContext,
        IdlePriority,
        IdleTask,
        Pausable,
        SettingsPage,
        cleanForLog,
        cleanStackForLog;
import 'package:sky_data/sky_data.dart'
    show
        AppDatabase,
        ImportStep,
        PrefKeys,
        Preferences,
        Profile,
        V2ImportException,
        V2ImportTrouble,
        V2Importer,
        isNoRoomIn;
import 'package:sky_extensions/sky_extensions.dart'
    show
        CatalogUpdateReport,
        CloudStreamRuntime,
        ExtensionLog,
        ExtensionRuntime,
        JsPool,
        NuvioRuntime,
        RuntimeHub,
        SkyStreamRuntime,
        StremioRuntime;
import 'package:sky_net/sky_net.dart' show HttpCachePolicy;
import 'package:skystream/app/app_providers.dart'
    show artworkMemoryPressureObserverProvider;
import 'package:skystream/app/background/app_idle_scheduler_provider.dart';
import 'package:skystream/app/background/foreground_countdown.dart';
import 'package:skystream/app/background/foreground_returns.dart';
import 'package:skystream/app/background/idle_scheduler.dart'
    show AppIdleScheduler;
import 'package:skystream/app/background/recurring_idle_task.dart';
import 'package:skystream/app/bootstrap/file_windows.dart'
    show allowFileWindows;
import 'package:skystream/app/bootstrap/first_frame.dart';
import 'package:skystream/app/bootstrap/import_mark.dart';
import 'package:skystream/app/bootstrap/settings_folder.dart';
import 'package:skystream/app/bootstrap/startup_phase.dart';
import 'package:skystream/app/bootstrap/startup_preferences.dart';
import 'package:skystream/app/desktop/awake.dart'
    show AwakeForDownloads, systemAwakeProvider;
import 'package:skystream/app/desktop/desktop_window.dart'
    show restoreWindowState;
import 'package:skystream/app/diagnostics/app_diagnostics.dart';
import 'package:skystream/app/diagnostics/long_task_watchdog.dart';
import 'package:skystream/app/diagnostics/safe_start.dart';
import 'package:skystream/app/diagnostics/unclean_exit_marker.dart';
import 'package:skystream/app/extensions/check_sheet_mount.dart';
import 'package:skystream/app/extensions/cloudstream_join.dart';
import 'package:skystream/app/extensions/cloudstream_notices.dart';
import 'package:skystream/app/extensions/cloudstream_screen_mount.dart';
import 'package:skystream/app/extensions/nuvio_join.dart';
import 'package:skystream/app/extensions/runtime_join.dart';
import 'package:skystream/app/extensions/skystream_join.dart';
import 'package:skystream/app/extensions/stremio_join.dart';
import 'package:skystream/app/router/app_router.dart'
    show appRouterProvider, coldLinkProvider;
import 'package:skystream/app/router/player_on_top.dart'
    show playerOnTopProvider;
import 'package:skystream/app/shell/crash_notice.dart' show crashNoticeProvider;
import 'package:skystream/app/shell/import_news.dart' show importNewsProvider;
import 'package:skystream/app/shell/update_prompt.dart'
    show updatePromptProvider;
import 'package:skystream/app/shell/desktop_platform.dart'
    show isDesktopPlatform;
import 'package:skystream/app/storage/app_caches.dart'
    show
        earlierLoaderFilesProvider,
        earlierTempFilesProvider,
        oldPlayerLeftoverProvider;
import 'package:skystream/app/shell/extension_news.dart' show tellExtensionNews;
import 'package:skystream/app/shell/tracker_news.dart';
import 'package:skystream/common/app_info/app_version.dart'
    show keptAppVersionProvider, readAppVersion;
import 'package:skystream/common/artwork/artwork_providers.dart'
    show skyImageCacheManagerProvider;
import 'package:skystream/common/background/background_updates_provider.dart'
    show backgroundUpdatesWantedProvider;
import 'package:skystream/common/data/data_providers.dart'
    show
        appDatabaseProvider,
        appSupportDirectoryProvider,
        dataReadyProvider,
        devicePreferencesProvider,
        extensionDataStoreProvider,
        extensionFailureStoreProvider,
        extensionPluginStoreProvider,
        extensionRepositoryStoreProvider,
        openProfileIdProvider,
        preferencesProvider,
        profileDatabaseProvider,
        sharedDataReadyProvider,
        v2ImporterProvider;
import 'package:skystream/common/device/device_facts_provider.dart'
    show deviceFactsProvider;
import 'package:skystream/common/diagnostics/startup_timeline.dart';
import 'package:skystream/common/downloads/left_overs.dart'
    show removalsLeftOverProvider;
import 'package:skystream/common/downloads/out_of_sight.dart';
import 'package:skystream/common/downloads/taken_up.dart'
    show downloadsTakenUpProvider;
import 'package:skystream/common/extensions/catalog_providers.dart'
    show cloudStreamCatalogProvider;
import 'package:skystream/common/extensions/cloudstream_providers.dart';
import 'package:skystream/common/extensions/extension_attention.dart'
    show extensionAttentionProvider;
import 'package:skystream/common/extensions/extension_providers.dart';
import 'package:skystream/common/extensions/extension_updates.dart'
    show extensionUpdatesProvider;
import 'package:skystream/common/extensions/extension_windows.dart'
    show
        extensionLinksProvider,
        extensionMessagesProvider,
        extensionWindowsProvider;
import 'package:skystream/common/extensions/nuvio_providers.dart';
import 'package:skystream/common/extensions/stremio_providers.dart';
import 'package:skystream/common/home/home_starter.dart'
    show homeStarterProvider;
import 'package:skystream/common/lifecycle/app_lifecycle_controller.dart';
import 'package:skystream/common/lifecycle/memory_pressure.dart';
import 'package:skystream/common/navigation/app_navigator_provider.dart'
    show appNavigatorProvider;
import 'package:skystream/common/navigation/default_home_provider.dart'
    show defaultHomeDestinationProvider;
import 'package:skystream/common/navigation/root_navigator_key.dart';
import 'package:skystream/common/profiles/profile_choice.dart'
    show profileChoiceProvider;
import 'package:skystream/common/profiles/profiles.dart'
    show ProfileAsked, profilesProvider;
import 'package:skystream/common/riverpod/provider_failure.dart';
import 'package:skystream/common/storage/app_cache.dart' show AppCaches;
import 'package:skystream/common/sync/sync.dart' show syncProvider;
import 'package:skystream/common/net/net_providers.dart'
    show clearanceHookProvider, dohResolverProvider, httpCacheStoreProvider;
import 'package:skystream/common/tracking/tracker_sessions.dart'
    show trackerSessionsProvider, trackerUpkeepProvider;
import 'package:skystream/core/logger/app_logger.dart' show flushAppLog, talker;
import 'package:skystream/core/network/clearance/clearance.dart' show Clearance;
import 'package:skystream/core/providers/device_info_provider.dart'
    show deviceProfileProvider;
import 'package:skystream/core/startup/background_updates.dart'
    show backgroundUpdatesWanted, kNoBackgroundUpdates;
import 'package:skystream/common/updates/app_update.dart'
    show appUpdateProvider, appUpdatesOfferedProvider;
import 'package:skystream/features/accounts/accounts.dart'
    show trackerReportsProvider;
import 'package:skystream/features/party/party.dart' show leavePartyWithApp;
import 'package:skystream/features/player/player.dart'
    show filmWindowProvider, fullScreenModeActive, playerSmallWindowProvider;

part 'app_startup.g.dart';

/// The bound of start-up's waits on the platform, one figure for all of them
/// (1G Ruling 8): before the first frame, the single-instance claim, the
/// diagnostics folder, safe start, the marker's first look, the long-press
/// time, the window set-up and the look for v2's files
/// (`BootstrapDeps.diagnosticsTimeout`); after it, the look at the settings
/// folder that an import waits for, the look at what a stalled import stopped
/// at, and the close of a database that the storage's Retry, the import's Try
/// again, or a Restart, opens the file again behind.
const Duration kStartupWaitLimit = Duration(seconds: 1);

/// How long the app has to be in the foreground for start-up to count as
/// complete when no idle moment comes first.
const Duration _startupCompleteFallback = Duration(seconds: 20);

/// The id of the idle task that looks at how the last runs ended.
const String _exitReasonsTask = 'diagnostics.exit-reasons';

/// The id of the idle task that deletes what earlier runs left in the
/// temporary folder (plan 6F, R7), and what v2.9.1's player left.
const String _leftoversTask = 'app.leftovers';

/// The id of the idle task that deletes what v2's player left behind (plan 7A,
/// Task 8).
const String _oldPlayerTask = 'app.old-player';

/// The idle task that finishes the removals which a kill has cut off (plan 5A).
const String _removalsTask = 'downloads.left-overs';

/// The idle task that has unfinished downloads go on (plan 5C, R10).
const String _takeUpTask = 'downloads.go-on';

/// The id of the idle task that sweeps the JS pool's bytecode cache.
const String _jsCacheSweepTask = 'extensions.js-cache-sweep';

/// The id of the idle task that runs the extensions' update pass in the
/// background (plan 2H-9, Ruling 2H-8).
const String _updatePassTask = 'extensions.update-pass';

/// The id of the idle task that has the extension systems do their own work
/// that takes no network (plan 6G).
const String _extensionUpkeepTask = 'extensions.upkeep';

/// The idle task that starts counting what waits for the person.
const String _attentionTask = 'extensions.attention';

/// The idle task that begins the sync with a person's other devices.
const String _syncTask = 'sync.start';

/// The id of the idle task that asks whether there is a newer version of the app
/// (plan 6F, ruling R14).
const String _updateCheckTask = 'app.update-check';

/// The id of the round that looks after the trackers' sign-ins (plan 6E).
const String _trackersTask = 'trackers.upkeep';

/// What start-up's background timing measures elapsed time on: the floors of
/// its recurring idle tasks and the 20 s count of foreground time. It makes
/// Dart's monotonic [Stopwatch], so a step of the wall clock moves neither
/// (the final review's M6; 1G Ruling 31's reason).
///
/// A test overrides it with `clock.stopwatch`, which follows its fake time, as
/// 1G-5's timeline takes it.
@Riverpod(keepAlive: true)
Stopwatch Function() monotonicStopwatch(Ref ref) => Stopwatch.new;

/// Whether the support folder may hold v2's files: what start-up's look found
/// before the first frame, on a launch whose import has not run (the final
/// review's M1). The look is the importer's own, by the files alone
/// (`V2BoxReader.hasV2Data`), and one that does not answer in time or fails
/// counts as there.
///
/// It is true unless start-up overrides it with what it found: with no
/// override, an import that has not run shows the migration screen, as it
/// always did. [AppStartup.build] reads it.
@Riverpod(keepAlive: true)
bool v2DataOnDevice(Ref ref) => true;

/// The work of start-up that follows the first frame, and where it stands: the
/// [StartupPhase] that `StartupGate` shows.
///
/// `SkyStreamApp` calls [start] as it is built. The screens' buttons call
/// [retryMigration], [skipMigration], [postponeMigration] and [retryStorage].
///
/// ## The first phase
///
/// [build] runs before the first frame, so it reads the preferences and what
/// start-up's look for v2's files found ([v2DataOnDeviceProvider]), and nothing
/// else: building the importer, to ask it `peekDone()`, would build the database
/// with it. It compares the stored marker with [V2Importer.version] itself, as
/// `peekDone()` does:
///
/// - [StartupReady] when the import is done, which is every launch after the
///   one that ran it. Here and below it is [StartupAsksWho] instead while there
///   are profiles and nobody has said yet who is there (`PrefKeys.openProfile`).
/// - else [StartupReady] too when start-up's look before the first frame found
///   none of v2's files ([v2DataOnDeviceProvider]): a fresh install has nothing
///   to import, and never shows the migration screen (the final review's M1).
///   Its import is still run, and recorded, after the first frame: step 7
///   readies the data layer, whose run of the importer finds nothing, sets the
///   import's version and logs that there was nothing, on the stores' own
///   connection to the database, after it opens. No second connection races
///   it.
/// - else [StartupMigrationStalled] when the import began on each of the last
///   two launches and was cut off (`PrefKeys.v2ImportInterruptedLaunches` and
///   [ImportMark]).
///   Which step it stopped at takes the database, so [start] finds that out.
/// - else [StartupMigrating], with no progress yet.
///
/// ## What [start] does, in order
///
/// 1. It reads `skyImageCacheManagerProvider`, whose build makes the one disk
///    cache of artwork the default of every `CachedNetworkImage`, the player's
///    posters included (1G Ruling 22). It installs nothing itself, so one
///    manager stands on `libCachedImageData` (decision 138).
/// 2. It registers the kit's artwork observer on the memory-pressure bus, at
///    both levels: a warning clears the image caches (spec §5.12), and the
///    observer asks for its own frame while frames are off. When the player
///    comes on top, the decoded images that nothing shows are freed
///    (`ArtworkMemoryPolicy.trimUnshown`, spec §5.8).
/// 3. It adds the marker's pausable and exit hook: leaving the foreground, and
///    an exit, disarm the unclean-exit marker and flush the log; coming back
///    arms it. Both hold the marker and `flushAppLog` from the moment they are
///    made, and never a `Ref`: the lifecycle controller cannot remove an exit
///    hook, and a hook that threw at exit would leave the marker armed, so the
///    next launch would read a normal close as a crash (Review Focus 4).
///    The extension runtime's hub joins the pressure bus and the lifecycle
///    controller, and the extension scheduler joins the lifecycle controller,
///    so a background call waits while the app is out of sight.
/// 4. It waits for the first frame to be rasterized, and marks `firstFrame`.
///    From then on it keeps v2's `deviceProfileProvider` alive and resolved for
///    the session, as v2's root did by watching it: the player reads it once,
///    with `ref.read`, as it opens, and a profile still loading then would cap
///    its picture at the standard tier's size (the final review's I1). The
///    clearance opens fewer hidden pages at once on a weak one. In
///    debug and profile builds it also starts the long-task watchdog, which
///    warns when the UI isolate stalls (spec 5.13, D4).
/// 5. It starts what never waits for the data layer: the look at who can read
///    the settings folder ([settingsFolderPrivate], plan 6E), the sheet that
///    shows a site's check to a person ([CheckSheetMount]), the clearance load
///    (joined, as bootstrap started it), the session line, the idle
///    housekeeping (the HTTP cache's prune and the artwork disk cache's trim,
///    each a [RecurringIdleTask]; the look at how the last runs ended; the
///    files that earlier runs, and v2.9.1's player, left), the forgetting of
///    dead artwork hosts on each return to the foreground, and on each change of
///    network, watched for the whole session, and the watch for the end of
///    start-up: at the first idle moment, or after 20 s in the foreground,
///    whichever comes first, safe start is told and `firstIdle` is marked.
///    Once the data layer is ready (step 7), the round that looks after the
///    trackers' sign-ins begins, and somebody is told of one that has ended
///    (plan 6E); and it schedules what a kill has left of a removal of downloads
///    for when the app is idle, after 30 s of foreground time (plan 5A).
///    Unless the safe-start decision leaves extensions out (`skipExtensions`),
///    it also puts the JS pool in the runtime hub, and sweeps the pool's
///    bytecode cache when the app is idle (plan 2D-13); and once the data
///    layer is ready (step 7), it registers the installed CloudStream plugins
///    on CloudStream's runtime, puts that in the hub too, keeps what its loads
///    learn of the plugins' settings screens, and shows its notices (plan
///    2F-8), the screens its plugins open while a person waits (plan 2F-10),
///    and the dialogs of the pages those screens show (plan 2F-11), and hands
///    the repositories its plugins add and the files it lets go of to
///    CloudStream's catalog (plan 2H-9); it registers the installed SkyStream
///    plugins on SkyStream's runtime from their rows, as they change (plan
///    2H-5); and, unless the build's define or its seam says not to, it
///    schedules the extensions' update pass for when the app is idle, after
///    30 s of foreground time, then every six hours (plan 2H-9); and Home
///    chooses its first provider by itself while nobody has (plan 7B). In the
///    same way as the update pass it has unfinished downloads go on, once in a
///    run (plan 5C).
/// 6. On a launch whose phase is [StartupMigrating], it runs the v2 import with
///    its progress on the screen. It counts the launch first, so that a
///    launch the import does not finish leaves the count up; a run that ends
///    with an error puts it to 0, for the app told the person and nothing cut it
///    off (7A-R4). Then it waits for
///    the settings folder to be its owner's alone, for [kStartupWaitLimit] at
///    most: the import writes a plain copy there of each secret that the secure
///    store refuses. Once the import is done, the imported settings take effect
///    at once (Review Focus 1), the router goes to the saved Default Home Screen
///    tab unless a link opened the app or came meanwhile (the final review's
///    M2), the phase turns ready, `migration` is marked and the data layer is
///    readied.
///    A failed import stops there, on [StartupMigrationFailed], until the
///    person chooses (1G Ruling 20). A stalled one runs nothing until then: the
///    importer is only asked which step it stopped at, and whether one was given
///    up before, for [kStartupWaitLimit] at most, and the phase is set again
///    with the answer.
/// 7. It readies the data layer (`dataReadyProvider`) and marks `database`. Where
///    somebody has to say who they are, that waits for them, the phase is
///    [StartupAsksWho] with the question, and only the runtimes are joined and
///    the downloads seen to meanwhile. A failure is [StartupStorageNewerVersion] for a file a newer build wrote
///    (1G Ruling 24), and [StartupStorageFailed] otherwise.
///
/// Until step 7 completes, nothing may build a provider that reads v2's
/// `storageServiceProvider`, or `playerSettingsProvider`, which reads its entries
/// once and stays (1I-20 review). In Phase 1 that holds by
/// construction: the shell mounts no reader of v2's storage and no v2 settings
/// screen, and so no keep-alive v2 settings notifier is built before the import
/// writes the settings, and none needs building again after it.
///
/// ## The `Startup:` line
///
/// One line, `Startup: <the timeline's summary>`, is logged when the later of
/// `firstIdle` and `database` is marked, so an importing launch, or one whose
/// data layer outlasts the first idle moment, still logs its `migration` and
/// `database` marks. A launch that waits for the person's choice instead (its
/// import failed or stalled, or its data layer failed) logs it at `firstIdle`,
/// or when the failure comes, if that is later: `database` may never be marked.
///
/// ## Disposal
///
/// Disposing the provider takes down what [start] set up: the timers, the
/// listeners, the idle tasks and the pausable. A run or a read that was waiting
/// then goes no further. Only the exit hook stays with the lifecycle
/// controller, which has no way to remove one, and it holds no `Ref`. The
/// provider is kept alive and depends on nothing that changes, so it is
/// disposed only with its container.
@Riverpod(keepAlive: true)
class AppStartup extends _$AppStartup {
  @override
  StartupPhase build() {
    final prefs = ref.watch(preferencesProvider);
    if (prefs.peek(PrefKeys.v2ImportVersion) >= V2Importer.version) {
      return _app();
    }
    // "Not now" holds until the process ends, also for a root that is built
    // anew, after an error or a reset: nobody imports under a person's hands.
    if (prefs.isV2ImportPutOff) return _app();
    // Nothing of v2's to import: the data layer's run records the empty
    // import after the first frame.
    if (!ref.watch(v2DataOnDeviceProvider)) return _app();
    if (_interruptedLaunches(prefs) >= _stalledAfter) {
      return const StartupMigrationStalled();
    }
    return const StartupMigrating(null);
  }

  /// Where nothing else stands in the way: the app, or [StartupAsksWho] as long as
  /// there are profiles and it isn't known who is there. Every way into the app
  /// goes through here.
  ///
  /// It asks the settings, which say so before the database is open
  /// ([PrefKeys.openProfile]).
  StartupPhase _app() {
    final settings = ref.read(devicePreferencesProvider);
    if (settings.peek(PrefKeys.openProfile) == null ||
        ref
            .read(profileChoiceProvider)
            .isMade(ref.read(openProfileIdProvider))) {
      return const StartupReady();
    }
    return const StartupAsksWho();
  }

  /// How many launches in a row the import may not finish, for being killed or
  /// crashing, before the next one asks first.
  static const int _stalledAfter = 2;

  /// Whether [start] has been called.
  bool _started = false;

  /// Whether a run of the import is going.
  bool _importing = false;

  /// Whether a retry or a skip of the import is going.
  bool _choosing = false;

  /// Whether the data layer is being readied.
  bool _readying = false;

  /// Whether the `Startup:` line has been logged.
  bool _startupLogged = false;

  /// Whether the provider has been disposed: what [start] set up is down, and
  /// nothing that was waiting goes on.
  bool _disposed = false;

  /// The Default Home Screen tab as it stood when [start] was called, before
  /// any import: where the router, built with the same first frame, starts
  /// when no link opened the app.
  String? _homeAtStart;

  /// Whether a link came while a start-up screen showed, which the gate holds
  /// and replays once the router is mounted ([noteHeldLink]).
  bool _linkHeld = false;

  /// What [start] set up, for [_dispose] to take down, the last first.
  final List<void Function()> _teardown = [];

  /// Completes once the data layer is ready (step 7): an importing launch's
  /// import has written what it carried over, the installed plugins among it.
  /// Disposal completes it too, so that nothing waits on it after.
  final Completer<void> _dataLayerReady = Completer<void>();

  /// Completes once what is everybody's can be read: with [_dataLayerReady], or
  /// before it, while somebody is asked who they are ([sharedDataReadyProvider]).
  /// Downloads wait for no person, nor do the extensions that find them a link.
  Future<void> _sharedDataReady() => Future.any([
    _dataLayerReady.future,
    ref.read(sharedDataReadyProvider).future,
  ]);

  LongTaskWatchdog? _longTaskWatchdog;

  /// The long-task watchdog: null before the first frame, and in release
  /// builds, where it does not run.
  @visibleForTesting
  LongTaskWatchdog? get debugLongTaskWatchdog => _longTaskWatchdog;

  /// Runs the work that follows the first frame (see the class), once: a
  /// second call does nothing. `SkyStreamApp` calls it as it is built, and does
  /// not wait for it.
  ///
  /// It completes when its own work is through: on a normal launch once the
  /// data layer is ready or has failed; on an importing launch once the import
  /// has failed, or has finished and the data layer is ready or has failed; on
  /// a stalled import once everything but the import has been started, and the
  /// importer has said what it stopped at, or its time is up.
  Future<void> start() async {
    if (_started || _disposed) return;
    _started = true;
    ref.onDispose(_dispose);
    _homeAtStart = ref.read(defaultHomeDestinationProvider).path;

    // 1. The one disk cache of artwork. Its build installs it as the default.
    ref.read(skyImageCacheManagerProvider);

    // 2. Memory pressure clears the artwork, whatever the level; the player
    // coming on top frees what nothing shows.
    final observer = ref.read(artworkMemoryPressureObserverProvider);
    _teardown.add(
      ref
          .read(memoryPressureBusProvider)
          .register((_) => observer.didHaveMemoryPressure()),
    );
    final playerOnTop = ref.read(playerOnTopProvider);
    void trimForPlayer() {
      if (playerOnTop.value) ArtworkMemoryPolicy.trimUnshown();
    }

    playerOnTop.addListener(trimForPlayer);
    _teardown.add(() => playerOnTop.removeListener(trimForPlayer));

    // The extension runtime's hub hears the pressure too.
    final hub = ref.read(runtimeHubProvider);
    _teardown.add(
      ref.read(memoryPressureBusProvider).register(hub.onMemoryPressure),
    );

    // 3. The marker and the log, in the background and at exit; at exit the last
    // changes of the settings and a goodbye to a watch party, too.
    final diagnostics = ref.read(appDiagnosticsProvider);
    final lifecycle = ref.read(appLifecycleControllerProvider);
    final guard = _MarkerGuard(diagnostics.marker, flushAppLog);
    lifecycle
      ..addPausable(guard)
      ..addExitHook(guard.exit)
      ..addExitHook(ref.read(preferencesProvider).saved)
      ..addExitHook(() => leavePartyWithApp(ref));
    _teardown.add(() => lifecycle.removePausable(guard));

    // The hub and the scheduler pause with the app: a runtime goes quiet, and
    // a background call waits in its queue (Ruling 2B-10).
    final extensionScheduler = ref.read(extensionSchedulerProvider);
    // Held for the session, so the scheduler's own watch of the device facts
    // stays active and resizes it when late facts land, whatever the root
    // widget watches.
    final schedulerHold = ref.listen(extensionSchedulerProvider, (_, _) {});
    // On a computer they go on while a download is at work, since it can need a
    // link from them (plan 5D, R13). Listening for that makes no manager.
    Pausable rest(Pausable it) => ref.read(restsOutOfSightProvider)
        ? it
        : RestsWithoutDownloads(it, ref.read(downloadsGoOnProvider));
    final resting = [rest(hub), rest(extensionScheduler)];
    resting.forEach(lifecycle.addPausable);
    _teardown.add(() {
      schedulerHold.close();
      for (final it in resting.reversed) {
        lifecycle.removePausable(it);
        if (it is RestsWithoutDownloads) it.close();
      }
    });
    // And a computer doesn't go to sleep by itself while one runs (5D-10).
    if (ref.read(systemAwakeProvider) case final system?) {
      final awake = AwakeForDownloads(
        system,
        isAtWork: ref.read(downloadsGoOnProvider),
        isRunning: ref.read(downloadsRunProvider),
      );
      _teardown.add(awake.close);
    }

    // 4. The first frame.
    final timeline = ref.read(startupTimelineProvider);
    await ref.read(firstFrameRasterizedProvider.future);
    if (_disposed) return;
    timeline.mark(StartupMarks.firstFrame);

    // Long-task detection on the UI isolate (spec 5.13, D4): debug and profile
    // builds only.
    if (!kReleaseMode) {
      final watchdog = LongTaskWatchdog(warn: talker.warning)..start();
      _longTaskWatchdog = watchdog;
      lifecycle.addPausable(watchdog);
      _teardown.add(() {
        lifecycle.removePausable(watchdog);
        watchdog.stop();
      });
    }

    // v2's root watched the device profile for the whole session, and the
    // player reads it once, as it opens: kept alive and resolved from here,
    // the player gets the device's own tier and desktop flag (the final
    // review's I1). The clearance opens as many hidden pages at once as the
    // device bears.
    // The lint warns that a provider kept alive keeps an auto-dispose one alive
    // through this: that is what is wanted here, for the session, and the
    // teardown closes the subscription with the start-up.
    // ignore: riverpod_lint/only_use_keep_alive_inside_keep_alive
    final profile = ref.listen(deviceProfileProvider, (_, next) {
      if (next.value case final device?) Clearance.instance.fitTo(device);
    }, fireImmediately: true);
    _teardown.add(profile.close);

    // 5. What never waits for the data layer.
    unawaited(ref.read(settingsFolderPrivateProvider.future));
    unawaited(allowFileWindows());
    final scheduler = ref.read(appIdleSchedulerProvider);
    final foreground = lifecycle.foreground;
    _showChecks(foreground);
    // Memoised: this joins the load that bootstrap started. A load that fails
    // is the clearance system's to report.
    ref.read(clearanceHookProvider).ready().ignore();
    unawaited(_logSession(diagnostics));
    _scheduleHousekeeping(scheduler, foreground, diagnostics);
    unawaited(_finishRemovals(scheduler, foreground));
    // A launch that leaves extensions out builds no pool, no CloudStream
    // runtime and no Stremio or SkyStream join: whatever reads the pool or
    // CloudStream's runtime later gets one that opens no slot and starts no
    // engine (jsPoolProvider, cloudStreamRuntimeProvider), and Stremio's and
    // Nuvio's runtimes are closed from the start (stremioRuntimeProvider,
    // nuvioRuntimeProvider).
    if (!diagnostics.decision.skipExtensions) {
      _joinJsPool(hub, scheduler, foreground);
      unawaited(_joinCloudStream(hub));
      unawaited(_joinStremio(hub));
      unawaited(_joinNuvio(hub));
      unawaited(_joinSkyStream());
      unawaited(_runExtensionUpdates(scheduler, foreground));
      unawaited(_countWaits(scheduler));
      unawaited(_startSync(scheduler));
      unawaited(_startHome());
      unawaited(_takeUpDownloads(scheduler, foreground));
    }
    unawaited(_tellImportNews());
    unawaited(_runUpdateChecks(scheduler, foreground));
    unawaited(_keepTrackers(scheduler, foreground));
    _watchStartupComplete(
      scheduler,
      foreground,
      diagnostics.safeStart,
      timeline,
    );

    // 6 and 7, as the phase calls for.
    switch (state) {
      case StartupReady() || StartupAsksWho():
        await _readyData();
      case StartupMigrating():
        await _runImport();
      case StartupMigrationStalled():
        await _nameStalledStep(); // the person chooses first
      case StartupMigrationFailed() || StartupStorageFailed():
        break; // the person chooses first
    }
  }

  /// Asks the importer which step a stalled import stopped at, and whether the
  /// person had given one up before, and sets the phase again with the answer.
  ///
  /// The screen shows already and both its buttons work, so an answer that fails
  /// leaves it as it is, and so does one that comes after the person has chosen.
  /// It completes after [kStartupWaitLimit] at the latest. An answer that takes
  /// longer still counts: a small device has a database to open first, that two
  /// killed runs have left behind.
  Future<void> _nameStalledStep() async {
    Future<void> name() async {
      final ImportStep? step;
      final bool again;
      try {
        final importer = ref.read(v2ImporterProvider);
        step = await importer.nextStep();
        again = (await importer.missing()).givenUpByUser.isNotEmpty;
      } on Object catch (error) {
        talker.warning(
          'Start-up: nobody knows where the v2 import stopped '
          '(${error.runtimeType})',
        );
        return;
      }
      if (_disposed || state is! StartupMigrationStalled) return;
      if (step == null && !again) return;
      state = StartupMigrationStalled(step: step, again: again);
    }

    await name().timeout(kStartupWaitLimit, onTimeout: () {});
  }

  /// Runs the import again after it failed, or for the first time on this
  /// launch after two launches that did not finish it: the screen's Try again.
  /// It does nothing in any other phase, or while a retry or a skip is going.
  ///
  /// It invalidates `dataReadyProvider` first: the provider is kept alive with
  /// Riverpod's retry turned off, so a failure that a reader saw during the
  /// failed run stays until then (1I-17 review). After a failure outside the
  /// steps the database is closed and opened anew too, as [retryStorage] does:
  /// it may be the database that couldn't be made, for want of room, and drift
  /// keeps that failure (7A-R3). On success it does what a first run's success
  /// does, the data layer included, and completes once that is ready or has
  /// failed; on a failure the phase is [StartupMigrationFailed] again.
  Future<void> retryMigration() async {
    if (_disposed || _choosing || _importing || !_waitsForChoice) return;
    _choosing = true;
    final stopped = state;
    final step = switch (stopped) {
      StartupMigrationFailed(:final step) ||
      StartupMigrationStalled(:final step) => step,
      _ => null,
    };
    try {
      state = const StartupMigrating(null);
      if (stopped is StartupMigrationFailed && step == null) {
        await _closeDatabase();
        if (_disposed) return;
        _renewDatabase();
      } else {
        ref.invalidate(dataReadyProvider);
      }
      await _runImport(from: step?.index ?? 0);
    } finally {
      _choosing = false;
    }
  }

  /// Goes on without the step that the screen names, or, once one was given up
  /// before ([StartupMigrationStalled.again]), without all that is left: the
  /// screen's Skip. It does nothing in any other phase than a failed or a
  /// stalled import, or while a retry or a skip is going.
  ///
  /// The row of launches that were cut off ends first, and only then does
  /// the importer give the step up: a kill in between means no more than that
  /// the step is tried again. Then the import runs on, as [retryMigration] has
  /// it do, and a later step that fails comes back to the person by its own
  /// name (7A-R2). v2's files stay on the device. It completes when that run has
  /// ended, and doesn't wait for the data layer.
  ///
  /// A giving up that can't be written down leaves nothing to give up: the
  /// phase is a [StartupMigrationFailed] outside the steps, which offers Not
  /// now (7A-R5), or the one for want of room when that is why.
  Future<void> skipMigration() async {
    if (_disposed || _choosing || _importing || !_waitsForChoice) return;
    _choosing = true;
    final rest = switch (state) {
      StartupMigrationStalled(:final again) => again,
      _ => false,
    };
    try {
      state = const StartupMigrating(null);
      await _endInterruptedRow();
      if (_disposed) return;
      final ImportStep? givenUp;
      try {
        givenUp = await _giveUp(rest: rest);
      } on Object catch (error) {
        if (_disposed) return;
        // Its text names the step and the type, and holds no row value (1I
        // Ruling 38).
        talker.error(
          'Start-up: giving up a part of the v2 import failed: $error',
        );
        final failed = _failureOf(error);
        _showImportFailed(
          failed.noRoom ? failed : StartupMigrationFailed(error),
        );
        return;
      }
      if (_disposed) return;
      ref.invalidate(dataReadyProvider);
      final from = givenUp == null ? 0 : givenUp.index + 1;
      if (await _import(from: from)) unawaited(_readyData());
    } finally {
      _choosing = false;
    }
  }

  /// Has the importer give up its next step, or every one that is left
  /// ([rest]), and answers the last it gave up.
  Future<ImportStep?> _giveUp({required bool rest}) async {
    final importer = ref.read(v2ImporterProvider);
    ImportStep? last;
    for (final _ in ImportStep.values) {
      final step = await importer.giveUpOnNext();
      if (step == null) break;
      last = step;
      if (!rest) break;
    }
    return last;
  }

  /// Opens the app for this launch without what hasn't come over, and gives
  /// nothing up: the screen's Not now. The next start tries again. It does
  /// nothing in any other phase than a failed or a stalled import, or while a
  /// retry or a skip is going.
  ///
  /// The importer is told first, so that `dataReadyProvider`, which is built
  /// anew, only warms the views and doesn't run the import. The settings that
  /// came take effect and the saved tab opens, as after an import that finished.
  void postponeMigration() {
    if (_disposed || _choosing || _importing || !_waitsForChoice) return;
    ref.read(v2ImporterProvider).postpone();
    ref.invalidate(dataReadyProvider);
    _open(ref.read(preferencesProvider));
    unawaited(_readyData());
  }

  /// Opens the data layer again after it failed: the failure screen's Retry. It
  /// does nothing unless the phase is a [StartupStorageFailed], or while the
  /// data layer is being readied.
  ///
  /// It opens a fresh database (W3's D2). drift keeps a failed open, so the
  /// database whose open failed would only fail again, even once its cause is
  /// gone: a full disk freed, or a locked file let go. So it first closes that
  /// database, for [kStartupWaitLimit] at most and dropping whatever the close
  /// throws, so that the fresh one does not open the file while it is still
  /// held. Then it invalidates `appDatabaseProvider`, which every store, the
  /// importer and the HTTP cache watch, so none of them keeps the failed one,
  /// and `dataReadyProvider`, whose failure stays until then, and readies the
  /// data layer again. The phase turns ready once the data layer is, and is the
  /// failure again when it fails again. It completes when either has happened.
  Future<void> retryStorage() async {
    if (_disposed ||
        _readying ||
        _reopening ||
        state is! StartupStorageFailed) {
      return;
    }
    _reopening = true;
    // It may be this profile's file alone that doesn't open: whoever is there can
    // choose another one.
    final id = ref.read(openProfileIdProvider);
    if (id != Profile.firstId) {
      ref.read(profileChoiceProvider).ask(id, anyway: true);
    }
    try {
      await _closeDatabase();
    } finally {
      _reopening = false;
    }
    if (_disposed) return;
    _renewDatabase();
    await _readyData();
  }

  /// Has the database, and with it every store and the importer, built anew
  /// where they are read next, and the data layer readied again. A Not now stays:
  /// the settings know of it.
  void _renewDatabase() => ref
    ..invalidate(appDatabaseProvider)
    ..invalidate(dataReadyProvider);

  /// Whether Retry is closing the failed database.
  bool _reopening = false;

  /// Closes the database, and that of the profile, for [kStartupWaitLimit] at
  /// most. Whatever the close throws is dropped: an open that failed fails its
  /// close too, and the fresh database is opened all the same.
  Future<void> _closeDatabase() async {
    try {
      await Future.wait([
        for (final db in {
          ref.read(appDatabaseProvider),
          ref.read(profileDatabaseProvider),
        })
          db.close(),
      ]).timeout(kStartupWaitLimit);
    } on Object {
      // Dropped.
    }
  }

  /// Notes that a link came while a start-up screen showed: the gate holds it,
  /// and replays it once the router is mounted. The end of the import then
  /// leaves the router where it is, so that the link, and not the saved
  /// Default Home Screen tab, is what the shell opens on (the final review's
  /// M2).
  void noteHeldLink() => _linkHeld = true;

  /// Whether the phase waits for the person to choose what becomes of the
  /// import: it failed, or it stalled.
  bool get _waitsForChoice => switch (state) {
    StartupMigrationFailed() || StartupMigrationStalled() => true,
    StartupReady() ||
    StartupAsksWho() ||
    StartupMigrating() ||
    StartupStorageFailed() => false,
  };

  /// Steps 6 and 7: runs the import, and readies the data layer when it has
  /// finished.
  Future<void> _runImport({int from = 0}) async {
    if (await _import(from: from)) await _readyData();
  }

  /// Step 6: runs the import, behind the migration screen, and what follows a
  /// run that finishes. It answers whether the run did.
  ///
  /// The steps before the one at [from] are done or given up. The importer
  /// tells of them all the same, and the screen doesn't.
  Future<bool> _import({required int from}) async {
    if (_importing || _disposed) return false;
    _importing = true;
    try {
      final prefs = ref.read(preferencesProvider);
      // Before the run: a launch that the import does not finish, because it was
      // killed or crashed, leaves the count up, and the third such launch in a
      // row asks first (1G Ruling 3).
      final before = _interruptedLaunches(prefs);
      await Future.wait([
        ref.read(importMarkProvider).put(),
        _setInterruptedLaunches(prefs, before + 1),
      ]).timeout(kStartupWaitLimit, onTimeout: () => const []);
      if (_disposed) return false;
      // The import may write plain copies of secrets among the settings.
      await ref
          .read(settingsFolderPrivateProvider.future)
          .timeout(kStartupWaitLimit, onTimeout: () {});
      if (_disposed) return false;
      try {
        await ref
            .read(v2ImporterProvider)
            .run(
              onProgress: (progress) {
                if (_disposed || progress.stepIndex < from) return;
                state = StartupMigrating(progress);
              },
            );
      } on Object catch (error) {
        if (_disposed) return false;
        // The exception's text names the step and the type of the failure.
        // Its cause, whose text can hold the values of a row, is never logged
        // (1I Ruling 38).
        talker.error('Start-up: the v2 import failed: $error');
        // It ended, and wasn't cut off (7A-R4): the next start tries by itself.
        await _endInterruptedRow();
        if (_disposed) return false;
        _showImportFailed(_failureOf(error));
        return false;
      }
      if (_disposed) return false;
      // Not waited for, so no slow write holds the shell back: the cache holds
      // the count at once, and the next launch's phase follows the version,
      // which the import has saved.
      unawaited(_endInterruptedRow());
      _open(prefs);
      ref.read(startupTimelineProvider).mark(StartupMarks.migration);
      return true;
    } finally {
      _importing = false;
    }
  }

  /// How many launches in a row the import was cut off in, up to the last one.
  ///
  /// The settings count them, and [ImportMark] says whether the last run ended by
  /// itself, which ends the row. On a full device the settings can't be told: they
  /// would take it for an app that was killed twice, and the next start would
  /// try nothing and offer to give a part up (7A-R3).
  int _interruptedLaunches(Preferences prefs) {
    final counted = prefs.peek(PrefKeys.v2ImportInterruptedLaunches);
    if (counted == 0 || ref.read(importMarkProvider).isThere) return counted;
    return 0;
  }

  /// Ends the row of launches that the import was cut off in. It never fails, and
  /// takes [kStartupWaitLimit] at most.
  Future<void> _endInterruptedRow() => Future.wait([
    ref.read(importMarkProvider).take(),
    _setInterruptedLaunches(ref.read(preferencesProvider), 0),
  ]).timeout(kStartupWaitLimit, onTimeout: () => const []);

  /// Shows that the import ended with [failed], or that v3's library is from a
  /// newer version of the app.
  void _showImportFailed(StartupMigrationFailed failed) {
    final error = failed.error;
    // The import wraps what the database says, and leaves its words out.
    state =
        error is V2ImportException &&
            AppDatabase.isNewerSchemaRefusal(error.cause)
        ? StartupStorageNewerVersion(error)
        : failed;
    _logStartupWhenDue();
  }

  /// The phase of an import that failed with [error]: the step and the reason
  /// are the importer's, and any other error has none.
  static StartupMigrationFailed _failureOf(Object error) => switch (error) {
    V2ImportException(:final step, :final reason) => StartupMigrationFailed(
      error,
      step: step,
      reason: reason,
    ),
    _ => StartupMigrationFailed(error),
  };

  /// Opens the app after the import, or without it: the settings it wrote take
  /// effect, and the shell opens on the tab it saved.
  void _open(Preferences prefs) {
    _applySavedSettings(prefs);
    _openOnSavedHome(prefs);
    state = _app();
  }

  /// Step 7: readies the data layer and marks `database`, or shows why it
  /// could not. After a storage failure the phase goes back to ready.
  ///
  /// Where somebody has to say who they are, the data layer waits for it, and the
  /// question shows meanwhile.
  Future<void> _readyData() async {
    if (_readying || _disposed) return;
    _readying = true;
    final question = ref.listen(profilesProvider, (_, next) {
      if (next.value case final ProfileAsked asked) _ask(asked);
    });
    try {
      await ref.read(dataReadyProvider.future);
    } on Object catch (error) {
      if (_disposed) return;
      talker.error('Start-up: the data layer could not be opened: $error');
      final noRoom = switch (error) {
        V2ImportException(:final reason) => reason == V2ImportTrouble.noRoom,
        _ => await isNoRoomIn(ref.read(appSupportDirectoryProvider), error),
      };
      if (_disposed) return;
      // The import wraps what the database says, and leaves its words out.
      final cause = error is V2ImportException ? error.cause : error;
      state = AppDatabase.isNewerSchemaRefusal(cause)
          ? StartupStorageNewerVersion(error)
          : StartupStorageFailed(error, noRoom: noRoom);
      _logStartupWhenDue();
      return;
    } finally {
      _readying = false;
      question.close();
    }
    if (_disposed) return;
    ref.read(startupTimelineProvider).mark(StartupMarks.database);
    if (state is StartupStorageFailed || state is StartupAsksWho) {
      state = _app();
    }
    if (!_dataLayerReady.isCompleted) _dataLayerReady.complete();
    _logStartupWhenDue();
  }

  /// Shows who can be there. The time that a person takes is none of the start's.
  void _ask(ProfileAsked asked) {
    if (_disposed) return;
    state = StartupAsksWho(asked);
    ref.read(startupTimelineProvider).mark(StartupMarks.database);
    _logStartupWhenDue();
  }

  /// Saves the count of the launches the import did not finish. A write that
  /// the platform refuses is logged: the preferences' cache holds the count
  /// all the same, and only the next launch can read it wrong.
  Future<void> _setInterruptedLaunches(Preferences prefs, int count) async {
    try {
      await prefs.set(PrefKeys.v2ImportInterruptedLaunches, count);
    } on Object catch (error) {
      talker.warning(
        'Start-up: the count of interrupted imports was not saved '
        '(${error.runtimeType})',
      );
    }
  }

  /// Puts the settings the import wrote into effect: the QoE switch and the
  /// TMDB keys, and on a desktop Full screen mode for the player and the
  /// window's Stay on Top and full screen.
  void _applySavedSettings(Preferences prefs) {
    final saved = StartupPreferences.read(prefs)..applyToProcess();
    if (!isDesktopPlatform(defaultTargetPlatform)) return;
    // Before the window moves, as start-up's window set-up does.
    fullScreenModeActive.value = saved.fullScreenMode;
    unawaited(_restoreWindow(saved));
  }

  /// Puts the window to [saved]. A window manager that fails is logged, by
  /// the type of its error: the app goes on in the window as it is.
  Future<void> _restoreWindow(StartupPreferences saved) async {
    try {
      await restoreWindowState(
        alwaysOnTop: saved.alwaysOnTop,
        fullScreenMode: saved.fullScreenMode,
      );
    } on Object catch (error) {
      talker.warning(
        'Start-up: the window was not restored after the import '
        '(${error.runtimeType})',
      );
    }
  }

  /// Sends the router to the Default Home Screen tab the import saved, before
  /// the shell shows, when the launch carried no link (the final review's M2).
  ///
  /// The router was built with the first frame, on the tab saved before the
  /// import, so the import's own choice would otherwise wait for the next
  /// launch. A link wins: a cold link the router started on
  /// ([_startedOnColdLink]), and one held while the migration screen showed,
  /// which the gate replays once the router is mounted. The router is not
  /// mounted yet, so the `go` only moves where it starts.
  void _openOnSavedHome(Preferences prefs) {
    // Read first, so that the router has said whether it starts on the link.
    final router = ref.read(appRouterProvider);
    if (_linkHeld || _startedOnColdLink()) return;
    final saved = AppDestination.fromPath(
      prefs.peek(PrefKeys.defaultHomeScreen),
    ).path;
    if (saved == _homeAtStart) return;
    router.go(saved);
  }

  /// Whether the router started on a link with a location of its own: the
  /// launch's cold link, which only the launch's first router starts on, and
  /// not the router a Restart built (`ColdLink`), when the link names a
  /// location ([_launchedOnLink]).
  bool _startedOnColdLink() =>
      ref.read(coldLinkProvider).latestStartsOnIt && _launchedOnLink();

  /// Whether the launch carried a link with a location of its own, told from
  /// what the router starts on: the platform's initial route
  /// (`defaultRouteName`), when it is not "/", parses (go_router passes over
  /// one that does not, 1E Ruling 55), and names a path other than none or
  /// "/". The bare link, `skystreamapp://open`, names none.
  ///
  /// Not from the router's location: with no link it starts on the tab saved
  /// before the import, and a link to that tab's own path reads the same (the
  /// W1 re-review).
  static bool _launchedOnLink() {
    final route = WidgetsBinding.instance.platformDispatcher.defaultRouteName;
    if (route == '/') return false;
    final path = Uri.tryParse(route)?.path;
    return path != null && path.isNotEmpty && path != '/';
  }

  /// The session line: the build and the device as the facts stand, with a
  /// launch that began on stand-in facts called so (decision 30; a late read
  /// that replaced them has logged its own line, Ruling P1), and the warning of
  /// a safe start that left extensions out.
  Future<void> _logSession(AppDiagnostics diagnostics) async {
    final facts = ref.read(deviceFactsProvider);
    String build;
    try {
      build = (await readAppVersion()).replaceAll(' ', '');
    } on Object {
      build = '(version unknown)';
    }
    if (_disposed) return;
    final fallback = diagnostics.fallbackFacts ? ' (fallback facts)' : '';
    talker.info('Session: SkyStream $build · $facts$fallback');
    final decision = diagnostics.decision;
    if (decision.skipExtensions) {
      talker.warning(
        'Safe start: extensions skipped after ${decision.failedStarts} failed '
        'starts',
      );
    }
  }

  /// The idle housekeeping, and the forgetting of dead artwork hosts.
  void _scheduleHousekeeping(
    AppIdleScheduler scheduler,
    ValueListenable<bool> foreground,
    AppDiagnostics diagnostics,
  ) {
    // The HTTP cache never prunes itself, and the artwork disk cache holds its
    // 500 MB only through the trim: each comes back after its floor, and on a
    // return to the foreground, for a session that lasts for days. The floors
    // are monotonic.
    final newStopwatch = ref.read(monotonicStopwatchProvider);
    for (final task in [
      RecurringIdleTask(
        scheduler: scheduler,
        foreground: foreground,
        id: 'net.http-cache-prune',
        priority: IdlePriority.low,
        floor: const Duration(hours: 6),
        run: (_) async {
          if (_disposed) return;
          await ref
              .read(httpCacheStoreProvider)
              ?.prune(maxEntries: HttpCachePolicy.defaultMaxEntries);
        },
        newStopwatch: newStopwatch,
      ),
      RecurringIdleTask(
        scheduler: scheduler,
        foreground: foreground,
        id: 'artwork.disk-bound',
        priority: IdlePriority.low,
        floor: const Duration(minutes: 30),
        run: _trimArtwork,
        newStopwatch: newStopwatch,
      ),
    ]) {
      task.start();
      _teardown.add(task.dispose);
    }

    // A host marked down before a change of network is asked again after it,
    // and so is one marked down across a stay in the background, where a
    // request that the system froze looks slow (1F Ruling 41). The network is
    // watched for the whole session, so that the forget comes at each change.
    _watchNetwork();
    final returns = ForegroundReturns(
      foreground: foreground,
      onReturn: _forgetDownHosts,
    );
    _teardown.add(returns.dispose);

    scheduler.schedule(
      IdleTask(
        id: _exitReasonsTask,
        priority: IdlePriority.high,
        run: (_) => _keepAbnormalExits(diagnostics),
      ),
    );
    _teardown.add(() => scheduler.cancel(_exitReasonsTask));

    // What earlier runs and v2.9.1's player left goes once a launch, and one
    // that fails keeps nothing of the other's. Read now, not when the task runs:
    // the making of the first is the start of this run.
    final leftovers = AppCaches([
      ref.read(earlierTempFilesProvider),
      ref.read(earlierLoaderFilesProvider),
    ]);
    scheduler.schedule(
      IdleTask(
        id: _leftoversTask,
        priority: IdlePriority.low,
        run: (_) => leftovers.clear(),
      ),
    );
    _teardown.add(() => scheduler.cancel(_leftoversTask));

    // One look a launch: v2, when somebody goes back to it, makes it again.
    scheduler.schedule(
      IdleTask(
        id: _oldPlayerTask,
        priority: IdlePriority.low,
        run: (_) async {
          final leftover = await ref.read(oldPlayerLeftoverProvider.future);
          await leftover?.delete();
        },
      ),
    );
    _teardown.add(() => scheduler.cancel(_oldPlayerTask));
  }

  /// The JS pool, where SkyStream's plugins run (plan 2D-13): it joins the
  /// runtime [hub], which tells it the app's memory pressure and lifecycle
  /// with every runtime (Ruling 2D-15), and its bytecode cache is swept when
  /// the app is idle (Ruling 2D-38).
  ///
  /// - **Held for the session,** so its watch of the device facts stays active
  ///   and resizes it when late facts land. A pool built again, over the
  ///   database a storage Retry opened again, takes the old one's place in the
  ///   hub.
  /// - **The sweep** (`extensions.js-cache-sweep`) is a [RecurringIdleTask] of
  ///   low priority, after the housekeeping, once a day at most: a cache file
  ///   goes stale only after 30 days. It sweeps the pool the hub holds then.
  /// - **A pool that cannot be built** is warned of by the type of its error,
  ///   and start-up goes on without it: extensions must never keep the app
  ///   from coming up. When it was being built again, the old pool, closed
  ///   by then, leaves the hub, and the sweep has no pool until one is built.
  ///
  /// At teardown the sweep stops, and the pool leaves the hub. The provider
  /// keeps it, and closes it when it is disposed.
  void _joinJsPool(
    RuntimeHub hub,
    AppIdleScheduler scheduler,
    ValueListenable<bool> foreground,
  ) {
    JsPool? joined;
    final hold = ref.listen<JsPool>(
      jsPoolProvider,
      (_, pool) {
        final old = joined;
        if (identical(old, pool)) return;
        if (old != null) hub.remove(old);
        hub.add(joined = pool);
      },
      onError: (error, _) {
        // A pool built again that fails leaves the old one closed: it leaves
        // the hub, and the sweep has no pool until one is built.
        final old = joined;
        joined = null;
        if (old != null) hub.remove(old);
        talker.warning(
          'Start-up: the JS pool could not be built '
          '(${providerFailureCause(error).runtimeType})',
        );
      },
      fireImmediately: true,
    );
    final sweep = RecurringIdleTask(
      scheduler: scheduler,
      foreground: foreground,
      id: _jsCacheSweepTask,
      priority: IdlePriority.low,
      floor: const Duration(days: 1),
      run: (context) async {
        final pool = joined;
        if (_disposed || pool == null) return;
        await pool.sweepCache(context);
      },
      newStopwatch: ref.read(monotonicStopwatchProvider),
    )..start();
    _teardown.add(() {
      sweep.dispose();
      hold.close();
      final pool = joined;
      if (pool != null) hub.remove(pool);
    });
  }

  /// CloudStream's runtime (plan 2F-8, Rulings 2F-11 and 2F-61), once the
  /// data layer is ready: on an importing launch, the import has then written
  /// the installed plugins.
  ///
  /// - **The runtime** is read once the app's version is, waiting
  ///   [kStartupWaitLimit] at most, so that it is built once, with the version
  ///   its failure rows carry. It joins the runtime [hub], its join attached
  ///   first, so a join that cannot attach leaves nothing in the hub, as for
  ///   every runtime (Ruling 2G-32). One built again (a late change of the
  ///   device's RAM class) takes the old one's place. One that cannot be
  ///   built is warned of by its error's type, and start-up goes on without
  ///   it.
  /// - **The app's side of it** is a [CloudStreamJoin] attached to each
  ///   runtime: its plugins registered from their rows as they change, what
  ///   its loads tell kept and their `load` rows cleared, its repositories
  ///   told again as they change (plan 2H-7), its notices shown through
  ///   [CloudStreamNotices] on the root navigator, and its waiting screens
  ///   through [CloudStreamScreenMount] on the root navigator too, over the
  ///   player (plan 2F-10, Ruling 2F-67). The repositories its plugins add,
  ///   and the files it lets go of, go to CloudStream's catalog
  ///   (`cloudStreamCatalogProvider`, plan 2H-9), read at each one: the
  ///   catalog adds such a repository unless a row of it is there, and
  ///   deletes such a file once no installed row names it. A runtime built
  ///   again gets a join of its own; the old one's is disposed. How many
  ///   messages each plugin keeps goes to `extensionMessagesProvider`, and the
  ///   windows the app opens (`extensionWindowsProvider`, plan 6D-4a) show
  ///   through the same mount.
  /// - **The pages its plugins' screens show** (`cloudStreamPagesProvider`,
  ///   plan 2F-11) show a page's own dialog that its plugin leaves to the app
  ///   through the mount, over whatever is up, and the notices show a toast
  ///   inside a full-screen page while one is up (Ruling 2F-76).
  ///
  /// At teardown the join is disposed, the plugins it registered with it, and
  /// the runtime leaves the hub; the pages' dialog is taken back. The
  /// provider keeps the runtime, and closes it when it is disposed. A
  /// teardown before the data layer is ready ends the wait: nothing is
  /// joined.
  Future<void> _joinCloudStream(RuntimeHub hub) async {
    await _sharedDataReady();
    if (_disposed) return;
    try {
      await ref.read(keptAppVersionProvider.future).timeout(kStartupWaitLimit);
    } on Object {
      // Built without it, and built again once it comes.
    }
    if (_disposed) return;
    final log = ref.read(extensionLogProvider);
    final pages = ref.read(cloudStreamPagesProvider);
    final notices = CloudStreamNotices(
      context: () => rootNavigatorKey.currentContext,
      playerOnTop: ref.read(playerOnTopProvider),
      inPage: pages.toast,
      offered: ref.read(extensionLinksProvider.notifier).offered,
      log: log,
    );
    final screens = CloudStreamScreenMount(
      context: () => rootNavigatorKey.currentContext,
      log: log,
    );
    final showPageDialog = screens.showPageDialog;
    pages.dialogs = showPageDialog;
    CloudStreamJoin? joined;
    // The last join's detaching: the next join's failure rows wait for it, so
    // none of the old join's lands after the new one reads them (plan 2J-5).
    Future<void>? detached;
    void leave({bool unregister = false}) {
      final current = joined;
      joined = null;
      if (current == null) return;
      hub.remove(current.runtime);
      current.dispose(unregister: unregister);
      detached = current.detached;
    }

    final hold = ref.listen<CloudStreamRuntime>(
      cloudStreamRuntimeProvider,
      (_, runtime) {
        if (identical(joined?.runtime, runtime)) return;
        leave();
        // Attached first, as every other runtime is (Ruling 2G-32): a join
        // that cannot attach leaves nothing in the hub.
        joined = CloudStreamJoin.attach(
          runtime,
          store: () => ref.read(extensionPluginStoreProvider),
          cloudStreamRoot: () => ref.read(cloudStreamRootProvider).path,
          notices: notices,
          screens: screens,
          log: log,
          failures: () => ref.read(extensionFailureStoreProvider),
          repositories: () => ref.read(extensionRepositoryStoreProvider),
          // CloudStream's catalog, the container's one, read at each event
          // (plan 2H-9).
          repositoryAdded: (event) =>
              ref.read(cloudStreamCatalogProvider).repositoryAdded(event),
          fileReleased: (path) =>
              ref.read(cloudStreamCatalogProvider).fileReleased(path),
          messagesKept: ref.read(extensionMessagesProvider.notifier).kept,
          after: detached,
        );
        hub.add(runtime);
      },
      onError: (error, _) {
        leave();
        talker.warning(
          'Start-up: the CloudStream runtime could not be built '
          '(${providerFailureCause(error).runtimeType})',
        );
      },
      fireImmediately: true,
    );
    final windows = ref.read(extensionWindowsProvider.notifier)
      ..showWith(screens.showOpened);
    _teardown.add(() {
      hold.close();
      leave(unregister: true);
      if (pages.dialogs == showPageDialog) pages.dialogs = null;
      windows.showNoMoreWith(screens.showOpened);
    });
  }

  /// Gives the app's clearance the sheet that shows a site's check to a person
  /// ([CheckSheetMount]), whatever the launch leaves out: without it Verify does
  /// nothing, on every page. It opens and reads nothing yet, and doesn't wait
  /// for the clearance, whose solver takes it as it is built.
  void _showChecks(ValueListenable<bool> foreground) {
    final films = ref.read(filmWindowProvider);
    final mount = CheckSheetMount(
      context: () => rootNavigatorKey.currentContext,
      foreground: foreground,
      film: () => films?.value,
      smallWindow: ref.read(playerSmallWindowProvider),
    );
    Clearance.instance.showChecksWith(mount.show, appSeen: mount.appSeen);
    _teardown.add(() {
      Clearance.instance.showChecksWith(null);
      mount.end();
    });
  }

  /// Joins Stremio's runtime to the app (plan 2G-7), as [_joinRuntime] joins
  /// a runtime: a [StremioJoin] registers the installed add-ons on it, and
  /// again at each change of them. A runtime built again (a late change of
  /// the device's RAM class) starts with the add-ons the old one held, so a
  /// fan-out or a search started before its join's first read lands finds
  /// them (the final review's M6).
  Future<void> _joinStremio(RuntimeHub hub) =>
      _joinRuntime<StremioRuntime, StremioJoin>(
        hub,
        stremioRuntimeProvider,
        name: 'Stremio',
        attach: (runtime, log) => StremioJoin.attach(
          runtime,
          store: () => ref.read(extensionRepositoryStoreProvider),
          preferences: () => ref.read(preferencesProvider),
          log: log,
        ),
        handOn: (previous, runtime) => runtime.takeOverFrom(previous),
      );

  /// Joins Nuvio's runtime to the app (plan 2E-7), as [_joinRuntime] joins a
  /// runtime: a [NuvioJoin] registers the repositories and the person's
  /// choices on it, and again at each change of them. A runtime built again
  /// (a late change of the device's RAM class, or a new pool) starts with the
  /// repositories and choices the old one held, so a fan-out started before
  /// its join's first read lands finds the scrapers, each switched as the
  /// person left it.
  Future<void> _joinNuvio(RuntimeHub hub) =>
      _joinRuntime<NuvioRuntime, NuvioJoin>(
        hub,
        nuvioRuntimeProvider,
        name: 'Nuvio',
        attach: (runtime, log) => NuvioJoin.attach(
          runtime,
          repositories: () => ref.read(extensionRepositoryStoreProvider),
          plugins: () => ref.read(extensionPluginStoreProvider),
          log: log,
        ),
        handOn: (previous, runtime) => runtime.takeOverFrom(previous),
      );

  /// Joins the runtime [provider] builds to the app, once the data layer is
  /// ready (Ruling 2E-62): Stremio's and Nuvio's, each through a join of its
  /// own ([attach]) that registers on it what the store holds.
  ///
  /// - **The runtime** is put in the hub, its join attached first, so a join
  ///   that cannot attach leaves nothing in the hub (Ruling 2G-32). A runtime
  ///   built again takes the old one's place and starts with what the old
  ///   one was told, closed as it is ([handOn]), until its own join's first
  ///   read lands; the old one's join is disposed.
  /// - **A runtime that cannot be built** is warned of by its error's type,
  ///   as [name]'s, and start-up goes on without it: the old one, closed by
  ///   then, leaves the hub, and its join is disposed. The next one built is
  ///   joined, with nothing handed on.
  ///
  /// At teardown the join is disposed and the runtime leaves the hub. The
  /// provider keeps the runtime, and closes it when it is disposed. A
  /// teardown before the data layer is ready ends the wait: nothing is
  /// joined.
  Future<void>
  _joinRuntime<R extends ExtensionRuntime, J extends RuntimeJoin<R>>(
    RuntimeHub hub,
    ProviderListenable<R> provider, {
    required String name,
    required J Function(R runtime, ExtensionLog log) attach,
    required void Function(R previous, R runtime) handOn,
  }) async {
    await _sharedDataReady();
    if (_disposed) return;
    final log = ref.read(extensionLogProvider);
    J? joined;
    void leave() {
      final current = joined;
      joined = null;
      if (current == null) return;
      hub.remove(current.runtime);
      unawaited(current.dispose());
    }

    final hold = ref.listen<R>(
      provider,
      (_, runtime) {
        final previous = joined?.runtime;
        if (identical(previous, runtime)) return;
        leave();
        if (previous != null) handOn(previous, runtime);
        // Attached first: a join that cannot attach leaves nothing in the hub.
        joined = attach(runtime, log);
        hub.add(runtime);
      },
      onError: (error, _) {
        leave();
        talker.warning(
          'Start-up: the $name runtime could not be built '
          '(${providerFailureCause(error).runtimeType})',
        );
      },
      fireImmediately: true,
    );
    _teardown.add(() {
      hold.close();
      leave();
    });
  }

  /// SkyStream's plugins (plan 2H-5, Rulings 2H-1 and 2H-2), once the data
  /// layer is ready: on an importing launch, the import has then written the
  /// installed plugins.
  ///
  /// - **The app's side of the runtime** is a [SkyStreamJoin] attached to
  ///   each one `skyStreamRuntimeProvider` builds: it registers the installed,
  ///   enabled plugins from their rows, each in its folder under
  ///   `skyStreamPluginRootProvider`'s root and read at its first call, and
  ///   follows the rows. A row whose details it cannot read gets a `load` row
  ///   in `extensionFailureStoreProvider`'s store, which it clears once the
  ///   plugin registers (plan 2J-5). A runtime built again (a new pool) gets
  ///   a join of its own, which registers them on it anew; the old one's is
  ///   disposed. The runtime is no hub runtime: the pool it stands on is
  ///   ([_joinJsPool]).
  /// - **A runtime that cannot be built** is warned of by its error's type,
  ///   and start-up goes on without it: the old one's join is disposed. The
  ///   next one built is joined.
  ///
  /// At teardown the join is disposed, and the plugins it registered are
  /// unregistered. The provider keeps the runtime, and closes it when it is
  /// disposed. A teardown before the data layer is ready ends the wait:
  /// nothing is joined.
  Future<void> _joinSkyStream() async {
    await _sharedDataReady();
    if (_disposed) return;
    final log = ref.read(extensionLogProvider);
    SkyStreamJoin? joined;
    // The last join's detaching: the next join's load rows wait for it, so
    // none of the old join's lands after the new one reads them (plan 2J-5).
    Future<void>? detached;
    void leave({bool unregister = false}) {
      final current = joined;
      joined = null;
      if (current == null) return;
      final disposed = detached = current.dispose(unregister: unregister);
      unawaited(disposed);
    }

    final hold = ref.listen<SkyStreamRuntime>(
      skyStreamRuntimeProvider,
      (_, runtime) {
        if (identical(joined?.runtime, runtime)) return;
        leave();
        joined = SkyStreamJoin.attach(
          runtime,
          plugins: () => ref.read(extensionPluginStoreProvider),
          pluginRoot: () => ref.read(skyStreamPluginRootProvider).path,
          // Its load rows (plan 2J-5): a row it cannot read reads failed.
          failures: () => ref.read(extensionFailureStoreProvider),
          settled: () => ref.read(extensionDataStoreProvider).settled,
          log: log,
          after: detached,
        );
      },
      onError: (error, _) {
        leave();
        talker.warning(
          'Start-up: the SkyStream runtime could not be built '
          '(${providerFailureCause(error).runtimeType})',
        );
      },
      fireImmediately: true,
    );
    _teardown.add(() {
      hold.close();
      leave(unregister: true);
    });
  }

  /// The extensions' update pass in the background (plan 2H-9, Rulings 2H-8
  /// and 2H-9), once the data layer is ready, as the joins wait for it: on an
  /// importing launch the import has then written the repositories and the
  /// installed plugins, which the pass's first look at each system repairs
  /// and checks.
  ///
  /// - **Only when updates are wanted:** the build's define lets them
  ///   (`backgroundUpdatesWanted`, `kNoBackgroundUpdates`), and so does the
  ///   seam, `backgroundUpdatesWantedProvider`, which a test turns off. A
  ///   launch that leaves extensions out never comes here.
  /// - **The task** (`extensions.update-pass`) is a [RecurringIdleTask] of
  ///   low priority: due once the app has been in the foreground for 30 s in
  ///   all, on any link, mobile data too (the owner, 26 December), given up
  ///   after 3 min a run, and due again 1 h after each run's end, on
  ///   `monotonicStopwatchProvider`'s stopwatches.
  /// - **What it brought** is told in one toast ([tellExtensionNews]), once the
  ///   app is in front and no film covers it.
  /// - **Its run** is `extensionUpdatesProvider`'s background half, which runs
  ///   nothing within `ExtensionUpdates.cadence` of a completed pass: so a
  ///   launch runs one pass, then one every six hours, and a pass stopped short
  ///   is tried again an hour later. Like every idle task it rests while a film
  ///   plays: that is for the picture.
  ///
  /// - **Before it, the systems' upkeep** (`extensions.upkeep`), of low
  ///   priority too: due after the same 30 s, and again a day after each run's
  ///   end. It takes a moment and no network. A pass leaves out a system that
  ///   is switched off, and one that takes long may never get to the last of
  ///   them in a short visit; v2's passwords are to be encrypted all the same.
  ///
  /// At teardown the tasks are cancelled, their counts with them, and a start-up
  /// built again schedules its own. A teardown before the data layer is
  /// ready ends the wait: nothing is scheduled.
  Future<void> _runExtensionUpdates(
    AppIdleScheduler scheduler,
    ValueListenable<bool> foreground,
  ) async {
    if (!backgroundUpdatesWanted(noBackgroundUpdates: kNoBackgroundUpdates) ||
        !ref.read(backgroundUpdatesWantedProvider)) {
      return;
    }
    await _dataLayerReady.future;
    if (_disposed) return;
    // Of two that are due at once the first one scheduled runs first, and the
    // pass is long: it waits for the network, and for an idle moment each time.
    final upkeep = RecurringIdleTask(
      scheduler: scheduler,
      foreground: foreground,
      id: _extensionUpkeepTask,
      priority: IdlePriority.low,
      floor: const Duration(days: 1),
      firstDelay: const Duration(seconds: 30),
      run: (context) async {
        if (_disposed) return;
        await ref.read(extensionUpdatesProvider).upkeep(context);
      },
      newStopwatch: ref.read(monotonicStopwatchProvider),
    )..start();
    _teardown.add(upkeep.dispose);
    final pass = RecurringIdleTask(
      scheduler: scheduler,
      foreground: foreground,
      id: _updatePassTask,
      priority: IdlePriority.low,
      floor: const Duration(hours: 1),
      firstDelay: const Duration(seconds: 30),
      runLimit: const Duration(minutes: 3),
      run: (context) async {
        if (_disposed) return;
        final report = await ref
            .read(extensionUpdatesProvider)
            .runInBackground(context);
        if (!_disposed && report != null) _tellNews(report, foreground);
      },
      newStopwatch: ref.read(monotonicStopwatchProvider),
    )..start();
    _teardown.add(pass.dispose);
  }

  /// Tells what a background pass brought, once the app is in front: a pass may
  /// end after it was left, and nobody would see the toast then.
  void _tellNews(CatalogUpdateReport report, ValueListenable<bool> foreground) {
    void tell() {
      if (!foreground.value) return;
      foreground.removeListener(tell);
      tellExtensionNews(rootNavigatorKey.currentContext, report);
    }

    foreground.addListener(tell);
    _teardown.add(() => foreground.removeListener(tell));
    tell();
  }

  /// Starts the count of what waits for the person in the extensions (plan 6C,
  /// R13), whose dot stands on Settings: once the data layer is ready and the
  /// app has been idle, so after its first frame, and never for a launch that
  /// leaves the extensions out.
  Future<void> _countWaits(AppIdleScheduler scheduler) async {
    await _dataLayerReady.future;
    if (_disposed) return;
    scheduler.schedule(
      IdleTask(
        id: _attentionTask,
        priority: IdlePriority.low,
        run: (_) async {
          if (!_disposed) ref.read(extensionAttentionProvider.notifier).start();
        },
      ),
    );
    _teardown.add(() => scheduler.cancel(_attentionTask));
  }

  /// Begins the sync with a person's other devices (batch 1): once the data
  /// layer is ready and the app has been idle, so after its first frame, and
  /// never for a launch that leaves the extensions out. It carries every profile,
  /// so it waits for nobody to be chosen. A device that syncs with none reads two
  /// settings here.
  Future<void> _startSync(AppIdleScheduler scheduler) async {
    await _dataLayerReady.future;
    if (_disposed) return;
    scheduler.schedule(
      IdleTask(
        id: _syncTask,
        priority: IdlePriority.low,
        run: (_) async {
          if (!_disposed) ref.read(syncProvider.notifier).start();
        },
      ),
    );
    _teardown.add(() => scheduler.cancel(_syncTask));
  }

  /// Has Home choose its first provider by itself while nobody has (plan 7B,
  /// Task 1). An install with a choice reads one setting here, and a launch that
  /// leaves extensions out has nothing to choose from.
  Future<void> _startHome() async {
    await _dataLayerReady.future;
    if (_disposed) return;
    ref.read(homeStarterProvider).start();
  }

  /// Has it told, once, what the import couldn't bring over from version 2 (plan
  /// 7A, R8), also in a launch that leaves extensions out. An install with
  /// nothing to tell reads one setting here.
  Future<void> _tellImportNews() async {
    await _dataLayerReady.future;
    if (_disposed) return;
    ref.read(importNewsProvider).start();
  }

  /// Asks once a day whether there is a newer version of the app (plan 6F,
  /// ruling R14), also in a launch that leaves extensions out: a newer version
  /// may be what helps it.
  ///
  /// The task (`app.update-check`) first runs once the app has been in the
  /// foreground for 30 s in all, and again an hour after each run. Whether a day
  /// has gone by is `AppUpdate.checkIfDue`'s to say, so most runs ask nothing,
  /// and a check that failed is tried again an hour later. It is one small
  /// request, so it may go over mobile data.
  Future<void> _runUpdateChecks(
    AppIdleScheduler scheduler,
    ValueListenable<bool> foreground,
  ) async {
    if (!ref.read(appUpdatesOfferedProvider)) return;
    await _dataLayerReady.future;
    if (_disposed) return;
    ref
        .read(updatePromptProvider)
        .start(hasV2Data: ref.read(v2DataOnDeviceProvider));
    final checks = RecurringIdleTask(
      scheduler: scheduler,
      foreground: foreground,
      id: _updateCheckTask,
      priority: IdlePriority.low,
      floor: const Duration(hours: 1),
      firstDelay: const Duration(seconds: 30),
      runLimit: const Duration(seconds: 30),
      run: (_) async {
        if (_disposed) return;
        await ref.read(appUpdateProvider.notifier).checkIfDue();
      },
      newStopwatch: ref.read(monotonicStopwatchProvider),
    )..start();
    _teardown.add(checks.dispose);
  }

  /// Looks after the trackers' sign-ins (plan 6E, Rulings 6E-R2 and 6E-R3) once
  /// the data layer is ready: before v2's import is through, or was skipped,
  /// nobody can say who is signed in.
  ///
  /// - **The round** (`trackers.upkeep`) is a [RecurringIdleTask] of low
  ///   priority: due once the app has been in the foreground for 30 s in all,
  ///   and again 6 h after each run's end. It is a request a service at most,
  ///   and mostly none, so it may go over mobile data. After it go the reports
  ///   that an earlier run couldn't get told (Ruling 6E-R16).
  /// - **While the secure store owes a deletion,** the first round is due at the
  ///   first idle moment. So it is after a Factory Reset, whose sign-ins may all
  ///   be in there yet (plan 6F, R12): an iPhone keeps them when the app is
  ///   deleted, and nobody who does that soon would ever be rid of them. (On
  ///   Android it isn't known before something has opened the copies' file. There
  ///   the system deletes the store with the app.)
  /// - **The news** of a sign-in that has ended ([TrackerNews]) is told from here
  ///   on, by the round, a film or Home's row, whoever finds out.
  ///
  /// A teardown ends both, or the wait for the data layer.
  Future<void> _keepTrackers(
    AppIdleScheduler scheduler,
    ValueListenable<bool> foreground,
  ) async {
    await _dataLayerReady.future;
    if (_disposed) return;
    final news = TrackerNews(
      sessions: ref.read(trackerSessionsProvider),
      context: () => rootNavigatorKey.currentContext,
      playerOnTop: ref.read(playerOnTopProvider),
      foreground: foreground,
      openSettings: () =>
          ref.read(appNavigatorProvider).openSettings(SettingsPage.accounts),
    );
    _teardown.add(news.dispose);
    final round = RecurringIdleTask(
      scheduler: scheduler,
      foreground: foreground,
      id: _trackersTask,
      priority: IdlePriority.low,
      floor: const Duration(hours: 6),
      firstDelay: ref.read(trackerUpkeepProvider).owesDeletion
          ? Duration.zero
          : const Duration(seconds: 30),
      run: (_) async {
        if (_disposed) return;
        await ref.read(trackerUpkeepProvider).run();
        if (_disposed) return;
        // What the last run didn't get told. A full queue takes its time, and
        // the round doesn't wait for it.
        unawaited(ref.read(trackerReportsProvider).wake());
      },
      newStopwatch: ref.read(monotonicStopwatchProvider),
    )..start();
    _teardown.add(round.dispose);
  }

  /// Finishes the removals of downloads that a kill has cut off (plan 5A, R12),
  /// under safe start too: their rows are hidden already, and their files would
  /// lie there until somebody opens Library.
  ///
  /// It waits for the data layer, and with it for the import, and then for 30 s
  /// of foreground time and an idle moment. [removalsLeftOverProvider] does it
  /// once in a run, so the task has nothing to do when it comes back.
  Future<void> _finishRemovals(
    AppIdleScheduler scheduler,
    ValueListenable<bool> foreground,
  ) async {
    await _sharedDataReady();
    if (_disposed) return;
    final task = RecurringIdleTask(
      scheduler: scheduler,
      foreground: foreground,
      id: _removalsTask,
      priority: IdlePriority.low,
      floor: const Duration(days: 1),
      firstDelay: const Duration(seconds: 30),
      run: (_) async {
        if (_disposed) return;
        await ref.read(removalsLeftOverProvider.future);
      },
      newStopwatch: ref.read(monotonicStopwatchProvider),
    )..start();
    _teardown.add(task.dispose);
  }

  /// Has the downloads that earlier runs have left unfinished go on (plan 5C,
  /// R10): without it they would wait until somebody opens Library.
  ///
  /// It waits like [_finishRemovals], and [downloadsTakenUpProvider] does it once
  /// in a run. Not under safe start: a link that has died needs an extension to
  /// find a new one. Android's side may go on by itself all the same, and the
  /// engine leaves alone a film that has ended the process three times.
  Future<void> _takeUpDownloads(
    AppIdleScheduler scheduler,
    ValueListenable<bool> foreground,
  ) async {
    await _sharedDataReady();
    if (_disposed) return;
    final task = RecurringIdleTask(
      scheduler: scheduler,
      foreground: foreground,
      id: _takeUpTask,
      priority: IdlePriority.low,
      floor: const Duration(days: 1),
      // They were at work until another profile was opened.
      firstDelay: ref.read(profileChoiceProvider).isAfterSwitch
          ? Duration.zero
          : const Duration(seconds: 30),
      run: (_) async {
        if (_disposed) return;
        await ref.read(downloadsTakenUpProvider.future);
      },
      newStopwatch: ref.read(monotonicStopwatchProvider),
    )..start();
    _teardown.add(task.dispose);
  }

  void _forgetDownHosts() {
    if (_disposed) return;
    ref.read(skyImageCacheManagerProvider).forgetDownHosts();
  }

  /// DNS over HTTPS begins anew: lookups that failed because there was no
  /// network have put its service aside, for up to five minutes, and a site that
  /// only it finds would stay out of reach that long.
  void _startDohOver() {
    if (_disposed) return;
    ref.read(dohResolverProvider).startOver();
  }

  /// Listens to the network's changes for the whole session. At each one it
  /// forgets the dead artwork hosts, and DNS over HTTPS starts over.
  ///
  /// The forget has to come at the change itself, whether a host is marked
  /// then or not: 1F's guard against a request that straddles a change of
  /// network is that a request begun before the latest forget never marks its
  /// host (`SkyImageFileService.forgetDownHosts`). A request that set out on the
  /// old network and times out up to 15 s after the change would otherwise mark
  /// a live host, and the main artwork CDN would be skipped for a minute after a
  /// Wi-Fi blip on the TV. So the watch is not started and stopped with the
  /// marks, as the final review's M3 had it (the W2 re-review's N2). The probe
  /// passes on no event when it is listened to, so the listen forgets nothing
  /// (the W1 re-review's N1).
  ///
  /// The listen is made in a guarded zone of its own, so that a watch that
  /// cannot start stays there: connectivity_plus on Linux without
  /// NetworkManager rethrows from its own `onListen`, after an `await`, into
  /// the zone of the listen, where the app's error capture would record it.
  /// Such a failure, and an error event, are logged once a session as a
  /// warning, and dead hosts are then forgotten on a return to the foreground
  /// only. A change is handled in the app's own zone, so an error in the forget
  /// is not kept from the error capture.
  void _watchNetwork() {
    final probe = ref.read(networkCostProbeProvider);
    final app = Zone.current;
    var warned = false;
    void watchFailed(Object error, StackTrace _) {
      if (warned) return;
      warned = true;
      talker.warning(
        'Start-up: the network cannot be watched (${error.runtimeType}); dead '
        'artwork hosts are forgotten on a return to the foreground only',
      );
    }

    final changes = runZonedGuarded(
      () => probe.changes.listen(
        (_) => app
          ..runGuarded(_forgetDownHosts)
          ..runGuarded(_startDohOver),
        onError: watchFailed,
      ),
      watchFailed,
    );
    _teardown.add(() => unawaited(changes?.cancel()));
  }

  /// The trim of the artwork disk cache to its byte bound (1F Rulings 40 and
  /// 43), which yields to the app between its removals, as an idle task's
  /// steps do (spec §5.12), and stops once the run is cancelled.
  Future<void> _trimArtwork(IdleContext context) async {
    if (_disposed) return;
    final removed = await ref
        .read(skyImageCacheManagerProvider)
        .trimToByteBound(
          beforeEachRemoval: () async {
            if (context.isCancelled) return false;
            if (context.shouldYield) await context.yieldNow();
            return !context.isCancelled;
          },
        );
    if (removed > 0) {
      talker.debug(
        'Artwork cache: removed $removed files beyond the byte bound',
      );
    }
  }

  /// Logs each abnormal end of an earlier run, and keeps it as a crash record.
  ///
  /// The records are stored as soon as the check returns, since the check
  /// marks what it returns as seen (decision 38). The system's description and its
  /// trace, which quotes messages, are cleaned as the log is (plan 6F, R1).
  ///
  /// An end that somebody saw is told, once, as the check returns it once (plan
  /// 6F, R18). A safe start says already that something went wrong, so nothing
  /// is told beside that.
  Future<void> _keepAbnormalExits(AppDiagnostics diagnostics) async {
    final reasons = await diagnostics.exitReasons.sinceLastCheck();
    for (final reason in reasons) {
      if (!reason.isAbnormal) continue;
      final pss = reason.pssKb;
      final record = CrashRecord(
        time: reason.time,
        kind: CrashKind.exit,
        message:
            '${reason.kind.name}: ${cleanForLog(reason.description ?? '')}',
        stack: switch (reason.trace) {
          null => null,
          final trace => cleanStackForLog(trace),
        },
        context:
            'foreground: ${reason.foreground}, '
            'pss: ${pss == null ? 'unknown' : '$pss kB'}',
      );
      talker.warning(
        'An earlier run ended abnormally: ${record.message} '
        '(${record.context})',
      );
      await diagnostics.crashStore.record(record);
    }
    if (_disposed || diagnostics.decision.skipExtensions) return;
    if (reasons.any((reason) => reason.isAbnormal && reason.onScreen)) {
      ref.read(crashNoticeProvider).tell();
    }
  }

  /// Marks start-up complete at the first idle moment, or after 20 s in the
  /// foreground, whichever comes first: a session that never goes idle, with
  /// the player opened at once or a list kept scrolling, must still end its
  /// start-up, or two later low-memory kills would trip safe start on a
  /// healthy app (Review Focus 2). The 20 s are monotonic: a wall clock set
  /// ahead does not end start-up early.
  void _watchStartupComplete(
    AppIdleScheduler scheduler,
    ValueListenable<bool> foreground,
    SafeStart safeStart,
    StartupTimeline timeline,
  ) {
    var complete = false;
    late final ForegroundCountdown fallback;
    void markComplete() {
      if (complete || _disposed) return;
      complete = true;
      fallback.dispose();
      unawaited(safeStart.markStartupComplete());
      timeline.mark(StartupMarks.firstIdle);
      _logStartupWhenDue();
    }

    fallback = ForegroundCountdown(
      foreground: foreground,
      duration: _startupCompleteFallback,
      onDone: markComplete,
      newStopwatch: ref.read(monotonicStopwatchProvider),
    );
    _teardown.add(fallback.dispose);
    unawaited(scheduler.firstIdle.then((_) => markComplete()));
  }

  /// Logs the `Startup:` line once it is due (see the class), and only once.
  void _logStartupWhenDue() {
    if (_startupLogged || _disposed) return;
    final timeline = ref.read(startupTimelineProvider);
    if (timeline[StartupMarks.firstIdle] == null) return;
    final waitsForPerson = switch (state) {
      StartupMigrationFailed() ||
      StartupMigrationStalled() ||
      StartupAsksWho(asked: _?) ||
      StartupStorageFailed() => true,
      StartupReady() || StartupAsksWho() || StartupMigrating() => false,
    };
    if (timeline[StartupMarks.database] == null && !waitsForPerson) return;
    _startupLogged = true;
    talker.info('Startup: ${timeline.summary()}');
  }

  /// Takes down what [start] set up, the last first.
  void _dispose() {
    _disposed = true;
    for (final takeDown in _teardown.reversed) {
      takeDown();
    }
    _teardown.clear();
    // A join still waiting for the data layer stops waiting: it finds
    // start-up gone, and joins nothing.
    if (!_dataLayerReady.isCompleted) _dataLayerReady.complete();
  }
}

/// Disarms the unclean-exit marker and flushes the log when the app leaves the
/// foreground, and arms the marker again when it comes back; its [exit] is the
/// lifecycle controller's exit hook, which does the same work as a pause.
///
/// It holds the marker and the flush it was made with, and no `Ref`: the
/// controller has no way to remove an exit hook, and the start-up that made
/// this may be disposed before the controller asks. Neither call throws.
final class _MarkerGuard implements Pausable {
  _MarkerGuard(this._marker, this._flush);

  final UncleanExitMarker _marker;
  final Future<void> Function() _flush;

  @override
  void pause() {
    unawaited(_marker.disarm());
    unawaited(_flush());
  }

  @override
  void resume() => unawaited(_marker.arm());

  /// The pause's work, awaited: the controller waits for it at an exit
  /// request, for 500 ms at most (decision 34).
  Future<void> exit() async {
    await Future.wait<void>([_marker.disarm(), _flush()]);
  }
}
