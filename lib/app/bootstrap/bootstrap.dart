import 'dart:async';
import 'dart:io' show Directory, FileSystemException, exit;
import 'dart:ui' show FlutterView;

import 'package:flutter/foundation.dart'
    show
        ErrorDescription,
        FlutterError,
        FlutterErrorDetails,
        TargetPlatform,
        ValueListenable,
        ValueNotifier,
        debugPrint,
        defaultTargetPlatform,
        kReleaseMode;
import 'package:flutter/rendering.dart' show debugRepaintRainbowEnabled;
import 'package:flutter/services.dart' show MissingPluginException;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart'
    show ProviderContainer, ProviderScope;
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:nightfall/nightfall.dart' show NfFonts;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart'
    show getApplicationSupportDirectory;
import 'package:sky_core/sky_core.dart'
    show
        DeviceFacts,
        FileCrashStore,
        LogFileSink,
        SafeStartDecision,
        TmdbConfig;
import 'package:sky_data/sky_data.dart'
    show
        PrefKeys,
        Preferences,
        Profile,
        ProfilePreferences,
        SecretCopies,
        SettingsFileStore,
        V2BoxReader,
        V2Importer;
import 'package:sky_net/sky_net.dart' show trustNewerRoots;
import 'package:skystream/app/app.dart' show SkyStreamApp;
import 'package:skystream/app/app_providers.dart'
    show systemLongPressTimeoutProvider;
import 'package:skystream/app/background/app_idle_scheduler_provider.dart'
    show appIdleSchedulerProvider, networkCostProbeProvider;
import 'package:skystream/app/bootstrap/app_error_panel.dart'
    show installAppErrorWidget;
import 'package:skystream/app/bootstrap/app_startup.dart'
    show kStartupWaitLimit, v2DataOnDeviceProvider;
import 'package:skystream/app/bootstrap/bare_app.dart' show BareApp;
import 'package:skystream/app/bootstrap/default_home_from_prefs.dart';
import 'package:skystream/app/bootstrap/migration_screen.dart'
    show ClearingView, ResetDoneView;
import 'package:skystream/app/bootstrap/startup_failure_app.dart';
import 'package:skystream/app/bootstrap/startup_preferences.dart';
import 'package:skystream/app/desktop/app_binding.dart' show ensureAppBinding;
import 'package:skystream/app/desktop/come_back.dart'
    show ComeBack, ComeBackWindow;
import 'package:skystream/app/desktop/desktop_engine.dart'
    show setUpDesktopEngine;
import 'package:skystream/app/bootstrap/still_view.dart';
import 'package:skystream/app/desktop/desktop_window.dart'
    as desktop
    show configureDesktopWindow;
import 'package:skystream/app/desktop/desktop_window.dart'
    show focusRunningWindow, restoreWindowState;
import 'package:skystream/app/desktop/graphics_loss.dart'
    as loss
    show showWindowAgain, wasStartedAgain;
import 'package:skystream/app/desktop/mac_menu_bar.dart' show MacMenuBar;
import 'package:skystream/app/desktop/single_instance.dart'
    as instance
    show claimSingleInstance;
import 'package:skystream/app/desktop/single_instance.dart'
    show
        SingleInstance,
        claimAfterPredecessor,
        kPredecessorLimit,
        requestFocusFromRunningInstance;
import 'package:skystream/app/desktop/system_access_scope.dart'
    show SystemAccessScope;
import 'package:skystream/app/diagnostics/app_diagnostics.dart';
import 'package:skystream/app/diagnostics/diagnostics_directory.dart';
import 'package:skystream/app/diagnostics/error_capture.dart'
    show installErrorCapture, reportWorkerError;
import 'package:skystream/app/diagnostics/exit_reason_reader.dart';
import 'package:skystream/app/diagnostics/run_session_reader.dart'
    show readRunSession;
import 'package:skystream/app/diagnostics/safe_start.dart';
import 'package:skystream/app/diagnostics/unclean_exit_marker.dart';
import 'package:skystream/app/extensions/system_full_screen_device.dart'
    show systemFullScreenDeviceOverride;
import 'package:skystream/app/platform/android_text_editing.dart';
import 'package:skystream/app/platform/connectivity_network.dart';
import 'package:skystream/app/platform/external_torrent_server.dart'
    show ExternalTorrentServer;
import 'package:skystream/app/platform/linux_wakelock.dart';
import 'package:skystream/app/remote/remote_overrides.dart'
    show remoteOverrides;
import 'package:skystream/app/playback/playback_overrides.dart';
import 'package:skystream/app/router/app_router.dart'
    show ColdLink, coldLinkProvider;
import 'package:skystream/app/router/navigation_overrides.dart';
import 'package:skystream/app/router/player_screen_builder.dart'
    show playerDataReadyProvider;
import 'package:skystream/app/shell/desktop_platform.dart';
import 'package:skystream/app/storage/app_caches.dart' show forgetLastFilm;
import 'package:skystream/app/storage/app_reset.dart'
    show AppReset, ResetOutcome, appResetProvider, clearAppData;
import 'package:skystream/app/storage/data_fates.dart' show settingsFiles;
import 'package:skystream/app/storage/factory_reset.dart'
    show
        FactoryReset,
        FactoryResetParts,
        OwnReset,
        SystemReset,
        factoryResetProvider;
import 'package:skystream/app/storage/reset_note.dart'
    show ResetNoteFile, ResetRest, ResetUnfinished, finishReset, ownSettings;
import 'package:skystream/app/tracking/tracking_overrides.dart';
import 'package:skystream/common/artwork/artwork_providers.dart'
    show configureArtworkMemory;
import 'package:skystream/common/background/idle_scheduler_provider.dart'
    show idleSchedulerProvider;
import 'package:skystream/common/background/network_is_metered_provider.dart'
    show networkIsMeteredProvider;
import 'package:skystream/common/data/data_providers.dart'
    show
        DatabaseCloses,
        appSupportDirectoryProvider,
        dataReadyProvider,
        databaseClosesProvider,
        devicePreferencesProvider,
        openProfileIdProvider,
        preferencesProvider,
        secretCopiesProvider;
import 'package:skystream/common/device/device_facts_provider.dart'
    as device
    show readDeviceFacts;
import 'package:skystream/common/device/device_facts_provider.dart'
    show deviceFactsProvider;
import 'package:skystream/common/diagnostics/diagnostics_providers.dart'
    show
        crashStoreProvider,
        safeStartDecisionProvider,
        workerErrorReporterProvider;
import 'package:skystream/common/diagnostics/startup_timeline.dart';
import 'package:skystream/common/downloads/download_manager.dart'
    show downloadManagerProvider;
import 'package:skystream/common/downloads/ios_ear.dart' show IosEar;
import 'package:skystream/common/downloads/title_downloads.dart'
    show titleDownloadsProvider;
import 'package:skystream/common/extensions/stremio_play.dart'
    show subtitleLanguageNameProvider;
import 'package:skystream/common/input/system_long_press.dart'
    show readSystemLongPressTimeout;
import 'package:skystream/common/l10n/app_locale.dart' show resolveAppLocale;
import 'package:skystream/common/l10n/app_texts.dart' show loadTexts;
import 'package:skystream/common/l10n/one_kind_of_figures.dart'
    show useOneKindOfFigures;
import 'package:skystream/common/navigation/default_home_provider.dart'
    show defaultHomeDestinationProvider;
import 'package:skystream/common/net/app_clearance_hook.dart'
    show AppClearanceHook;
import 'package:skystream/common/net/device_network.dart';
import 'package:skystream/common/sources/episode_link_finder.dart'
    show EpisodeLinkFinder;
import 'package:skystream/common/playback/external_torrent.dart'
    show externalTorrentProvider;
import 'package:skystream/common/profiles/profile_choice.dart';
import 'package:skystream/common/profiles/profiles.dart'
    show ProfileSwitch, profileSwitchProvider, whoIsWatchingPageProvider;
import 'package:skystream/common/sources/episode_links.dart'
    show episodeLinksProvider;
import 'package:skystream/core/logger/app_logger.dart'
    show appLogRing, attachLogFileSink, clearAppLog, flushAppLog, talker;
import 'package:skystream/core/utils/app_utils.dart' show AppUtils;
import 'package:skystream/features/player/player.dart'
    show fullScreenModeActive, languageNameOf;
import 'package:skystream/features/profiles/profiles.dart' show WhoIsWatching;

/// Starts the app: [prepareBootstrap], then mounts the root it made through
/// `deps.run`, and makes the same root the restart target, which the error
/// panel's Restart mounts again ([BootstrapResult.restart]).
Future<void> bootstrap([BootstrapDeps deps = const BootstrapDeps()]) async {
  trustNewerRoots();
  final result = await prepareBootstrap(deps);
  AppUtils.setRestartFunction(result.restart);
  deps.run(result.root);
}

/// Whether TMDB's images are fetched at high resolution: on a TV, whose 4K
/// panel upscales `w1280` about three times, and on a desktop OS, whose retina
/// screens show heroes large. A tablet stays on the standard sizes.
///
/// It is the one copy of the rule: start-up and the TMDB size pins both call it
/// (decision 29).
bool tmdbHighRes({required bool isTv, required bool isDesktopOs}) =>
    isTv || isDesktopOs;

/// How long start-up waits for the two things it cannot go on without, the
/// support folder and the preferences.
///
/// Behind it comes the failure screen, so only a call that never answers may
/// reach it. The folder had two seconds before, and on a slow Windows PC it
/// took longer: the app said that its start had failed, though nothing was
/// wrong (2026-12-22). A TV box that has just booted is no faster.
const Duration _needLimit = Duration(seconds: 15);

/// What [prepareBootstrap] asks of the platform, and how long it waits for
/// each answer: the real functions unless a test gives its own.
///
/// Every default is a top-level or static tear-off, so that the default deps are
/// a constant.
final class BootstrapDeps {
  const BootstrapDeps({
    this.supportDirectory = getApplicationSupportDirectory,
    this.readDeviceFacts = device.readDeviceFacts,
    this.openPreferences = _openSettings,
    this.readLongPressTimeout = readSystemLongPressTimeout,
    this.wasStartedAgain = loss.wasStartedAgain,
    this.claimSingleInstance = instance.claimSingleInstance,
    this.newSafeStart = SafeStart.new,
    this.newMarker = _newMarker,
    this.hearDownloads = _hearDownloads,
    this.configureDesktopWindow = desktop.configureDesktopWindow,
    this.showWindowAgain = loss.showWindowAgain,
    this.requestFocus = requestFocusFromRunningInstance,
    this.hasV2Data = _hasV2Data,
    this.run = runApp,
    this.exitProcess = exit,
    this.clearData = clearAppData,
    this.app = _defaultApp,
    this.supportTimeout = _needLimit,
    this.factsTimeout = const Duration(seconds: 2),
    this.preferencesTimeout = _needLimit,
    this.diagnosticsTimeout = kStartupWaitLimit,
    this.factoryReset = const FactoryResetParts(),
  });

  /// The app's support folder: where the database, the diagnostics and the
  /// single-instance lock live.
  final Future<Directory> Function() supportDirectory;

  /// The device's facts, which fail with a `ParallelWaitError` when a read
  /// fails.
  final Future<DeviceFacts> Function() readDeviceFacts;

  /// Opens the app's settings.
  final Future<Preferences> Function() openPreferences;

  /// Android's long-press time, or null for the platform's default.
  final Future<Duration?> Function() readLongPressTimeout;

  /// Whether the app has started itself again, since its graphics device was
  /// gone. Asked on Windows alone.
  final Future<bool> Function() wasStartedAgain;

  /// Claims the support folder for this process on a desktop, or answers null
  /// when another process holds it.
  final Future<SingleInstance?> Function(Directory support) claimSingleInstance;

  /// Makes the run's one safe-start counter, in the diagnostics folder.
  final SafeStart Function(Directory dir) newSafeStart;

  /// Makes the run's one unclean-exit marker, in the diagnostics folder.
  final UncleanExitMarker Function(Directory dir) newMarker;

  /// Begins to hear what iOS says of downloads ([IosEar.listen]). Asked on iOS
  /// alone; it never fails, and a second call changes nothing.
  final Future<void> Function(Directory support) hearDownloads;

  /// Sets the desktop window up, reading the saved Stay on Top and Full screen
  /// mode through `current` when the window shows, and watching the requests
  /// of `claim` from then on. A `show` takes the place of the ordinary one.
  final Future<void> Function({
    required TargetPlatform platform,
    required ({bool alwaysOnTop, bool fullScreenMode}) Function() current,
    SingleInstance? claim,
    Future<bool> Function()? show,
  })
  configureDesktopWindow;

  /// Shows the window where it was, in an app that has started itself again, and
  /// answers whether it was minimised.
  final Future<bool> Function(ComeBackWindow window) showWindowAgain;

  /// Asks the instance that holds the support folder to come forward: what a
  /// launch that another instance holds the folder against does before it
  /// exits (backlog g36).
  final Future<void> Function(Directory support) requestFocus;

  /// Whether the support folder holds any of v2's files: the importer's own
  /// look, by the files alone ([V2BoxReader.hasV2Data]), asked on a launch
  /// whose import has not run (the final review's M1).
  final Future<bool> Function(Directory support) hasV2Data;

  /// Mounts a root: `runApp`. Retry mounts its root through this.
  final void Function(Widget app) run;

  /// Ends the process with a code: `exit`.
  final Never Function(int code) exitProcess;

  /// Clears the person's data between two roots of the app: Reset Data's work.
  final Future<ResetOutcome> Function({
    required List<Override> overrides,
    required Preferences settings,
    required DatabaseCloses closes,
    required TargetPlatform platform,
    String openId,
  })
  clearData;

  /// The app below the root scope.
  final Widget Function() app;

  /// How long the support folder is waited for before the failure screen shows.
  final Duration supportTimeout;

  /// How long the device facts are waited for before the saved facts, or the
  /// stand-in, take their place. The read goes on, and its facts are adopted
  /// when it answers (Ruling P1).
  final Duration factsTimeout;

  /// How long the preferences are waited for before the failure screen shows.
  final Duration preferencesTimeout;

  /// How long each of the other waits before the first frame lasts: the
  /// single-instance claim, the diagnostics folder, safe start, the marker's
  /// first look and the long-press time (1G Ruling 8), and how long a Restart
  /// waits for the database it let go to close. [kStartupWaitLimit] unless a
  /// test gives another: the one bound, which the storage's Retry waits on too.
  final Duration diagnosticsTimeout;

  /// What a Factory Reset asks of the device and of the rest of the app.
  final FactoryResetParts factoryReset;
}

/// The app as start-up mounts it: the macOS menu bar above the app, so that a
/// rebuild of the app never sends the whole menu to the platform again (1G-11).
Widget _defaultApp() => const MacMenuBar(child: SkyStreamApp());

/// iOS's downloads, heard for the life of the process.
Future<void> _hearDownloads(Directory support) =>
    IosEar(support: support).listen();

/// Whether [support] holds any of v2's files, as the importer looks: by the
/// files alone, opening no box and no database.
Future<bool> _hasV2Data(Directory support) => V2BoxReader(support).hasV2Data();

/// What [prepareBootstrap] made: the root to mount, the overrides its scope
/// holds, and the run's diagnostics.
///
/// When the preferences did not open, [root] is a [StartupFailureApp] and
/// [overrides] is empty. When the support folder did not, [diagnostics] is
/// null too: there was no folder to keep them in (1G Ruling 35).
final class BootstrapResult {
  const BootstrapResult({
    required this.root,
    required this.overrides,
    required this.diagnostics,
    required this.restart,
  });

  final Widget root;
  final List<Override> overrides;
  final AppDiagnostics? diagnostics;

  /// Mounts [root] again through `deps.run`: what the error panel's Restart
  /// runs, once it has torn the tree down (`AppUtils.restartApp`). For the app
  /// it first waits for the database that the torn-down root let go to close,
  /// for `diagnosticsTimeout` at most (the whole-phase review's Minor 4).
  ///
  /// Given `between`, it waits for that instead, and puts what the settings say
  /// by then into effect: a reset clears the data there (plan 6F, R8).
  final void Function([Future<void> Function()? between]) restart;
}

/// Does what the first frame needs, and nothing more, then builds the root:
/// `ProviderScope(overrides: appOverrides(...), child: deps.app())`.
///
/// In order, each mark a [StartupMarks] name:
///
/// 1. Marks `bootstrap`, initialises the binding, and marks `binding`. Then
///    asks the Android runner how long ago Android started the process,
///    which it never waits for: the answer, less the timeline's elapsed time
///    as it arrives, is the timeline's `sinceProcessStart`, which Home's
///    cached line adds to its mark (plan 3E, Ruling 3E-22).
/// 2. Asks for the support folder once. On a desktop it claims the folder
///    first, before anything else writes there (1G Ruling 18): a launch that
///    another instance holds the folder against asks that one to come forward
///    and exits with code 0, before `runApp`; a claim that does not answer or
///    fails lets this one run unguarded, with a warning. Then it makes the
///    diagnostics folder, one crash store and one log sink on it, installs
///    error capture with them, attaches the sink, and marks `errorCapture`.
/// 3. In parallel: the device facts; the preferences; safe start's count, on
///    the run's one counter; the marker's first look, on the run's one marker;
///    and the long-press time. The clearance load is started and not waited
///    for, and before it, on iOS alone, the ear for its downloads: iOS wakes
///    the app to hand a film over, and says it once (plan 5B, R3). It opens
///    nothing, so it also works under safe start and before v2's import. Marks
///    `deviceFacts`, and `preferences` once they are open. Facts that do not
///    answer in time, or fail, give way to the facts the last read that
///    answered saved, or, with none, to a stand-in sized for a 1 GB TV stick
///    on Android; a read that answers after its bound is adopted then
///    ([_LaunchFacts], Ruling P1).
/// 4. Sizes TMDB's images for the device, saves the device's own facts for a
///    later launch, and puts the saved start-up settings into effect
///    ([StartupPreferences]). On a launch whose import has not run, looks for
///    v2's files by the files alone (`deps.hasV2Data`): none there makes the
///    first phase ready, so a fresh install never shows the migration screen
///    (the final review's M1).
/// 5. On a desktop, sets the window up. A set-up that throws still has the
///    claim watched, and on Windows, where only the set-up shows the window,
///    the window is shown here; a window that cannot be shown either ends the
///    launch with code 1, the claim let go (the final review's M4).
/// 6. Sizes the image caches to the device and its display
///    (`configureArtworkMemory`): the implicit view's physical size, or its
///    display's while the view has none. Late facts that differ size them, for
///    the display as it is then, and TMDB's images, again.
/// 7. Registers the licences and installs the player's process switches, the
///    Linux wakelock, what the desktops' engine knows of the app, Android's
///    text editing and the error panel.
/// 8. Arms the unclean-exit marker, without waiting for it.
/// 9. Builds the root, and marks `runApp`. The texts of the app's language are
///    in memory by now: their file is read beside steps 4 to 8, or before a
///    failure screen.
///
/// Every wait is bounded (1G Ruling 8): the support folder by
/// `supportTimeout`, the facts by `factsTimeout`, the preferences by
/// `preferencesTimeout`, and the rest, the window set-up and the look for v2's
/// files included, by `diagnosticsTimeout`. A window set-up that does not
/// answer or fails is logged, and the start goes on.
///
/// **A support folder that does not answer, or fails** (1G Ruling 35) gives a
/// [StartupFailureApp] with the stand-in facts as the root, no overrides and no
/// diagnostics: there is no folder for them. The reason is logged all the same:
/// it waits in the ring, and a Retry that attaches the sink replays it into
/// `app.log`. On a desktop the window is set up for it, with no claim and
/// nothing saved to read yet. (A Factory Reset that can't be finished yet shows
/// the same screen. There the claim is held, and watched.) Its Retry starts
/// again from step 1, which is safe because nothing has been installed yet, and
/// ignores taps while that start runs. The start that follows knows the window
/// is up: it does not set it up again, which would size and centre a window the
/// person may have moved, but points the first set-up's reader at its own, puts
/// the window to what is saved and watches its own claim, unless that is watched
/// already, as the Retry of the preferences does. Its
/// root goes to `deps.run` and becomes the restart target, a failure screen
/// again if it fails again. A start that throws once error capture is in, which
/// only a bug can make it do, leaves the Retry live, and the next Retry goes on
/// from where that start got to: no second capture, claim or count (backlog
/// g38).
///
/// **Preferences that do not open** give a [StartupFailureApp] as the root. On
/// a desktop the window is set up for it all the same, as step 5 would: Windows
/// shows the window only then, and the failure screen would never be seen.
/// Its Retry reads the preferences again and runs steps 4 to 9 with what this
/// pass made (1G Ruling 10): the support folder, the claim, the diagnostics,
/// the facts, the long-press time and the timeline. It installs
/// no second error capture and counts the launch no second time. It hands the
/// root it makes to `deps.run` and makes it the restart target, and a second
/// failure shows the failure screen again.
Future<BootstrapResult> prepareBootstrap([
  BootstrapDeps deps = const BootstrapDeps(),
]) => _start(deps, window: null, made: _Made());

/// What a start has made so far, kept across the Retries of the failure screen
/// of a support folder that failed (backlog g38).
///
/// Every step is bounded or caught, so only a bug makes a start throw. A start
/// that throws after error capture is installed leaves its Retry live, and the
/// next Retry goes on from where this says, as the Retry of the preferences
/// does (1G Ruling 10): it installs no second error capture, attaches no second
/// sink on the folder, takes no second claim (it would answer the first), and
/// counts the launch no second time.
final class _Made {
  /// Steps 1 and 2, once error capture is installed.
  _Captured? captured;

  /// Step 3, once its reads are done: a start that has it reads the
  /// preferences again and runs steps 4 to 9 with it.
  _Launch? launch;
}

/// What steps 1 and 2 made, error capture installed with them.
final class _Captured {
  _Captured({
    required this.timeline,
    required this.platform,
    required this.support,
    required this.claim,
    required this.comeBack,
    required this.dir,
    required this.crashStore,
    required this.logSink,
    required this.rest,
  });

  final StartupTimeline timeline;
  final TargetPlatform platform;
  final Directory support;
  final SingleInstance? claim;

  /// Where the app was as it started itself again. Null on every other start.
  final ComeBack? comeBack;
  final Directory dir;
  final FileCrashStore crashStore;
  final LogFileSink logSink;

  /// What is left to do of a Factory Reset once the settings are open, or null
  /// on every start that follows none.
  final ResetRest? rest;
}

/// The start, from step 1, or from where [made] says a start before this one
/// got to. [window], when given, says that the desktop window is up already: a
/// start before this one, whose support folder failed, set it up for its
/// failure screen, reading the saved state through [window].
Future<BootstrapResult> _start(
  BootstrapDeps deps, {
  required _WindowReader? window,
  required _Made made,
}) async {
  // A start before this one got past its reads: the preferences again, and
  // steps 4 to 9.
  final launched = made.launch;
  if (launched != null) return launched.again();

  var captured = made.captured;
  if (captured == null) {
    // 1. The timeline counts from before the binding. The process's age is
    // asked once the binding is up, and never waited for.
    final timeline = StartupTimeline()..mark(StartupMarks.bootstrap);
    ensureAppBinding();
    timeline.mark(StartupMarks.binding);
    useOneKindOfFigures();
    unawaited(_readProcessStart(timeline));
    final platform = defaultTargetPlatform;

    // 2. The support folder, and on a desktop the claim on it before anything
    // else writes there.
    final Directory support;
    try {
      support = await deps.supportDirectory().timeout(deps.supportTimeout);
    } on Object catch (error) {
      return _supportFailed(deps, platform, error, window: window, claim: null);
    }
    SingleInstance? claim;
    ComeBack? comeBack;
    if (isDesktopPlatform(platform)) {
      final isWindows = platform == TargetPlatform.windows;
      final startedAgain = isWindows && await deps.wasStartedAgain();
      final answer = await _claim(deps, support, startedAgain: startedAgain);
      if (answer.refused) {
        await _askRunningInstanceForward(deps, support);
        deps.exitProcess(0);
      }
      claim = answer.claim;
      if (isWindows) {
        comeBack = await ComeBack.takeFrom(support, isWanted: startedAgain);
      }
    }
    // A Factory Reset that the last run began is finished here, before anything
    // is open (plan 6F, R12). On Android the system has done it. The Retry of a
    // start that couldn't looks again: the claim it asks for answers the first.
    final ResetRest? rest;
    try {
      rest = platform == TargetPlatform.android
          ? null
          : await finishReset(
              support,
              platform: platform,
              files: deps.factoryReset.files,
            );
    } on Object catch (error) {
      return _supportFailed(
        deps,
        platform,
        error,
        window: window,
        claim: claim,
      );
    }
    final dir = await _diagnosticsDirectory(deps, support);
    // One store and one sink: two on one folder keep separate queues and
    // counts, and one's trim or rotation loses the other's lines (1B-8
    // review).
    final crashStore = FileCrashStore(dir);
    final logSink = LogFileSink(dir: dir);
    installErrorCapture(ring: appLogRing, store: crashStore);
    attachLogFileSink(logSink);
    timeline.mark(StartupMarks.errorCapture);
    captured = made.captured = _Captured(
      timeline: timeline,
      platform: platform,
      support: support,
      claim: claim,
      comeBack: comeBack,
      dir: dir,
      crashStore: crashStore,
      logSink: logSink,
      rest: rest,
    );
  }
  final _Captured(:timeline, :platform, :support, :claim, :dir) = captured;
  final _Captured(:crashStore, :logSink) = captured;

  // 3. Heard as early as there is a folder to write a part into. It never fails.
  if (platform == TargetPlatform.iOS) unawaited(deps.hearDownloads(support));
  // The reads, in parallel. The counter and the marker are the run's only
  // ones: the counter's reset must follow its own count, and a marker made
  // after `arm()` would read this run's file as the last run's (1B Ruling 9).
  final safeStart = deps.newSafeStart(dir);
  final marker = deps.newMarker(dir);
  // The app has ended itself, which is neither a crash nor a failed start.
  if (captured.comeBack != null) {
    unawaited(safeStart.excuseLastRun());
    unawaited(marker.excuseLastRun());
  }
  // Started, not awaited: the clearances must be loading before the first v2
  // request, which never waits for them (1H Rulings 28 and 29). Their list is
  // decoded and parsed off the UI isolate (1G Ruling 36). A failure is nobody's
  // to report here.
  const AppClearanceHook().ready().ignore();
  final (read, opened, decision, _, longPressTimeout) = await (
    _readFacts(deps),
    _openPreferences(deps),
    _evaluate(safeStart, deps.diagnosticsTimeout),
    _firstLook(marker, deps.diagnosticsTimeout),
    _readLongPressTimeout(deps),
  ).wait;
  timeline.mark(StartupMarks.deviceFacts);
  // Waits for nothing more: the preferences are open, or have failed, by now.
  final facts = _LaunchFacts.from(
    read,
    prefs: opened.prefs,
    platform: platform,
    bound: deps.factsTimeout,
  );

  final launch = made.launch = _Launch(
    deps: deps,
    platform: platform,
    support: support,
    claim: claim,
    facts: facts,
    diagnostics: AppDiagnostics(
      directory: dir,
      logSink: logSink,
      crashStore: crashStore,
      safeStart: safeStart,
      decision: decision,
      exitReasons: ExitReasonReader(dir: dir, marker: marker),
      marker: marker,
      fallbackFacts: !facts.readInTime,
    ),
    timeline: timeline,
    longPressTimeout: longPressTimeout,
    window: window,
    comeBack: captured.comeBack,
    rest: captured.rest,
  );
  final prefs = opened.prefs;
  if (prefs == null) return launch.failed(opened.error!);
  timeline.mark(StartupMarks.preferences);
  return launch.ready(prefs);
}

/// The start whose support folder did not answer or failed (1G Ruling 35): the
/// failure screen, with the stand-in facts, no overrides and no diagnostics.
/// On a desktop its window is set up, unless a start before this one has done
/// it, with a [_WindowReader] that reads nothing saved until a later start
/// points it at its own. [claim] is the one this start holds already, when it is
/// a Factory Reset that can't be finished yet: a second launch still brings this
/// window forward.
Future<BootstrapResult> _supportFailed(
  BootstrapDeps deps,
  TargetPlatform platform,
  Object error, {
  required _WindowReader? window,
  required SingleInstance? claim,
}) async {
  // There is no sink to write to yet, and no folder to keep one in, but the
  // line waits in the ring: a Retry that attaches the sink replays it into
  // `app.log`.
  talker.error(
    error is TimeoutException
        ? 'Start-up: the support folder did not answer in '
              '${_inWords(deps.supportTimeout)}'
        : error is ResetUnfinished
        ? 'Start-up: the Factory Reset could not be finished yet'
        : 'Start-up: the support folder failed (${error.runtimeType})',
  );
  var reader = window;
  if (isDesktopPlatform(platform) && reader == null) {
    final made = reader = _WindowReader()..watchesClaim = claim != null;
    // Read through the holder when the set-up asks, not now: a set-up that
    // answers late must read what the start that follows points it at.
    final threw = await _configureWindow(
      deps,
      platform,
      current: () => made.read(),
      claim: claim,
    );
    if (threw) await _afterSetUpThrew(deps, platform, claim: claim);
  } else if (claim != null && reader != null && !reader.watchesClaim) {
    reader.watchesClaim = true;
    claim.watchFocusRequests(focusRunningWindow);
  }
  await _readTexts(deps, _deviceLanguage());
  final again = _StartAgain(deps, window: reader);
  final root = StartupFailureApp(
    error: error,
    onRetry: again.retry,
    facts: _standInFacts(platform),
  );
  return BootstrapResult(
    root: root,
    overrides: const [],
    diagnostics: null,
    restart: ([_]) => deps.run(root),
  );
}

/// The Retry of a start whose support folder failed: the whole start again,
/// one at a time.
final class _StartAgain {
  _StartAgain(this.deps, {required this.window});

  final BootstrapDeps deps;

  /// The reader of the window that is up, or null when none is: the start that
  /// follows leaves that window be, and points this at its own reader.
  final _WindowReader? window;

  /// What the starts of this screen's Retries have made: one that threw after
  /// error capture was installed is gone on from by the next (backlog g38).
  final _Made _made = _Made();

  /// Whether a start is running now.
  bool _running = false;

  /// Whether a start has mounted its root: there is nothing left to do.
  bool _mounted = false;

  /// Starts again, unless a start is running or has mounted its root, and
  /// mounts the root it makes.
  void retry() {
    if (_running || _mounted) return;
    _running = true;
    unawaited(_startAgain().whenComplete(() => _running = false));
  }

  Future<void> _startAgain() async {
    final BootstrapResult result;
    try {
      result = await _start(deps, window: window, made: _made);
    } catch (error, stack) {
      // Nothing waits for a Retry, so what it could not finish is reported
      // here, where the error capture finds it if it is installed by then.
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stack,
          library: 'start-up',
          context: ErrorDescription('while starting again after Retry'),
        ),
      );
      return;
    }
    _mounted = true;
    AppUtils.setRestartFunction(result.restart);
    deps.run(result.root);
  }
}

/// The overrides of the app's root scope: what start-up made before the first
/// frame, and the providers it points elsewhere.
///
/// - **The values**: the support folder, the preferences, the run's
///   diagnostics with the crash store and the safe-start decision they hold,
///   and the timeline.
/// - **The player's language table** (`languageNameOf`), which names a
///   Stremio subtitle in `lib/common/`, which may not import the player
///   (`subtitleLanguageNameProvider`, Ruling 2I-6).
/// - **Who finds another episode's links** for a TMDB title
///   (`episodeLinksProvider`; plan 4D, 4D-R15).
/// - **Who serves a torrent to another player** (`externalTorrentProvider`; plan
///   4E, 4E-R13): the player's own torrent server.
/// - **The device facts** follow [facts]: a read that answers after its bound
///   replaces the stand-in, and the provider is built again, once, only when
///   the facts differ (Ruling P1). The app's scopes watch it, so the form
///   factor and the input modality move to the device's own facts, and nothing
///   else is built again.
/// - **The Default Home Screen tab** follows the saved preference
///   ([DefaultHomeFromPrefs]), because the shell watches it.
/// - **The idle scheduler** features reach is the app's.
/// - **The long-press time** is what start-up read.
/// - **Whether v2's files may be there** is what start-up's look found
///   ([v2DataOnDevice]), which the first phase of start-up reads: a fresh
///   install with none starts ready, and never shows the migration screen.
/// - **The player waits for the data layer** (`dataReadyProvider`).
/// - **What outlives a Restart**, which mounts the same root again: the
///   launch's [coldLink], so that only its first router starts on the link
///   that opened the app; its [profileChoice], so that nobody says twice who
///   they are, with [profileSwitch], which does what lies between one person's
///   root and the next one's; and its [databaseCloses], which the Restart waits
///   for (the whole-phase review's Minor 4). And the launch's [reset], which
///   does its work between two roots and tells the second one what became of it
///   (plan 6F, R8); and its [factoryReset], which takes the root down for good
///   (R12).
/// - **The device an extension's full screens ask**: the system's bars, the
///   wakelock and the orientation, one holder they share, standing down over
///   the player and taking them up again once it goes
///   (`systemFullScreenDeviceOverride`, plan 2F-10, Ruling 2F-72).
/// - **The downloads that a title's page asks** (`titleDownloadsProvider`,
///   contract 2 of phase 4): the app's one manager. Making it starts nothing.
/// - **The page that asks who is there** (`whoIsWatchingPageProvider`), which is a
///   feature's.
/// - **Navigation**: `navigationOverrides()`, whole (decision 129).
/// - **The trackers**: `trackingOverrides()`, whole.
/// - **What Android's engine knows of the device**: `playbackOverrides()`, whole.
/// - **The phone remote**: `remoteOverrides()`, whole.
List<Override> appOverrides({
  required Directory support,
  required Preferences prefs,
  required ValueListenable<DeviceFacts> facts,
  required AppDiagnostics diagnostics,
  required StartupTimeline timeline,
  required ColdLink coldLink,
  required DatabaseCloses databaseCloses,
  ProfileChoice? profileChoice,
  ProfileSwitch? profileSwitch,
  AppReset? reset,
  FactoryReset? factoryReset,
  Duration? longPressTimeout,
  bool v2DataOnDevice = true,
}) {
  return [
    appSupportDirectoryProvider.overrideWithValue(support),
    devicePreferencesProvider.overrideWithValue(prefs),
    preferencesProvider.overrideWith(
      (ref) => prefs.of(ref.watch(openProfileIdProvider)),
    ),
    if (profileChoice != null)
      profileChoiceProvider.overrideWithValue(profileChoice),
    if (profileSwitch != null)
      profileSwitchProvider.overrideWithValue(profileSwitch),
    whoIsWatchingPageProvider.overrideWithValue(
      (profiles, last) => WhoIsWatching(profiles: profiles, last: last),
    ),
    // One for the launch, like the settings: a Restart goes on with its file.
    secretCopiesProvider.overrideWithValue(
      SecretCopies.onThisPlatform(prefs, support: support),
    ),
    deviceFactsProvider.overrideWith((ref) {
      void adopt() => ref.invalidateSelf();
      facts.addListener(adopt);
      ref.onDispose(() => facts.removeListener(adopt));
      return facts.value;
    }),
    appDiagnosticsProvider.overrideWithValue(diagnostics),
    crashStoreProvider.overrideWithValue(diagnostics.crashStore),
    // A supervised worker's uncaught error goes to the same capture (2B-9).
    workerErrorReporterProvider.overrideWithValue(reportWorkerError),
    // A Stremio subtitle is named by the player's table (Ruling 2I-6).
    subtitleLanguageNameProvider.overrideWithValue(languageNameOf),
    episodeLinksProvider.overrideWith((ref) => EpisodeLinkFinder(ref.read)),
    externalTorrentProvider.overrideWith(ExternalTorrentServer.new),
    safeStartDecisionProvider.overrideWithValue(diagnostics.decision),
    startupTimelineProvider.overrideWithValue(timeline),
    defaultHomeDestinationProvider.overrideWith(
      (ref) => ref.watch(defaultHomeFromPrefsProvider),
    ),
    idleSchedulerProvider.overrideWith(
      (ref) => ref.watch(appIdleSchedulerProvider),
    ),
    networkIsMeteredProvider.overrideWith(
      (ref) => ref.watch(networkCostProbeProvider).isMetered,
    ),
    systemLongPressTimeoutProvider.overrideWithValue(longPressTimeout),
    deviceNetworkProvider.overrideWithValue(ConnectivityNetwork()),
    v2DataOnDeviceProvider.overrideWithValue(v2DataOnDevice),
    playerDataReadyProvider.overrideWith(
      (ref) => ref.watch(dataReadyProvider.future),
    ),
    titleDownloadsProvider.overrideWith(
      (ref) => ref.watch(downloadManagerProvider),
    ),
    coldLinkProvider.overrideWithValue(coldLink),
    databaseClosesProvider.overrideWithValue(databaseCloses),
    if (reset != null) appResetProvider.overrideWithValue(reset),
    if (factoryReset != null)
      factoryResetProvider.overrideWithValue(factoryReset),
    systemFullScreenDeviceOverride(),
    ...navigationOverrides(),
    ...trackingOverrides(),
    ...playbackOverrides(),
    ...remoteOverrides(),
  ];
}

/// What one launch made before the first frame, kept for the steps that need
/// the preferences: they run once the preferences are open, the first time or
/// after a Retry.
final class _Launch {
  _Launch({
    required this.deps,
    required this.platform,
    required this.support,
    required this.claim,
    required this.facts,
    required this.diagnostics,
    required this.timeline,
    required this.longPressTimeout,
    required _WindowReader? window,
    required this._comeBack,
    required this._rest,
  }) : _windowSetUp = window != null,
       _watching = window?.watchesClaim ?? false {
    // The window an earlier start set up may still read through [window]: a
    // set-up that answers late would otherwise put it back to off and off
    // after this start has restored it (1G-14's re-review).
    window?.read = _savedWindow;
    facts.listenable.addListener(_followFacts);
  }

  final BootstrapDeps deps;
  final TargetPlatform platform;
  final Directory support;
  final SingleInstance? claim;
  final _LaunchFacts facts;
  final AppDiagnostics diagnostics;
  final StartupTimeline timeline;
  final Duration? longPressTimeout;

  /// The preferences, once they are open.
  Preferences? _prefs;

  /// The launch's cold link, which only the first router of the launch starts
  /// on, whatever its Restarts mount again ([ColdLink]).
  final ColdLink _coldLink = ColdLink();

  /// The closes of the databases the launch's roots let go, which a Restart
  /// waits for ([_mountAgain]).
  final DatabaseCloses _databaseCloses = DatabaseCloses();

  /// Who has said in this launch that they are there.
  final ProfileChoice _choice = ProfileChoice();

  /// Starting over, for Settings.
  late final AppReset _reset = AppReset(clearData: _clearData);

  /// Deleting everything, for Settings and for the pages of a start that failed.
  late final FactoryReset _factoryReset = platform == TargetPlatform.android
      ? SystemReset(erase: _eraseDownloads)
      : OwnReset(
          erase: _eraseDownloads,
          store: deps.factoryReset.store(),
          note: ResetNoteFile(support),
          files: () => deps.factoryReset.files(support, platform),
          settings: () => _prefs?.names ?? const [],
          end: _end,
        );

  /// The first step of a Factory Reset. While the settings don't open, it is
  /// asked without them: each download says itself where its part is, and
  /// somebody without any isn't told that some are left.
  Future<bool> _eraseDownloads() =>
      deps.factoryReset.eraseDownloads(support: support, prefs: _prefs);

  /// Where the app was as it started itself again, until it is taken up.
  ComeBack? _comeBack;

  /// How its window stood, for the window's set-up.
  ComeBackWindow? _windowBefore;

  /// What the last run's Factory Reset has left to do in the settings, until it
  /// is done.
  ResetRest? _rest;

  /// What the app's root scope holds, once it is made.
  List<Override> _overrides = const [];

  /// Whether the window is up: set up before the preferences were open, when
  /// they failed, or by a start before this one, whose support folder failed.
  bool _windowSetUp;

  /// Whether this launch's claim is watched: by the show callback of the window
  /// set-up it was handed to, or by this pass or one before it.
  bool _watching;

  /// Whether a Retry is reading the preferences now.
  bool _retrying = false;

  /// Whether step 7 has run: what it installs is installed once for the
  /// process, whatever a Retry runs again.
  bool _switchesInstalled = false;

  /// Steps 4 to 9, with [prefs] open. What a Factory Reset has left to do in
  /// them comes before anybody reads them, or the start has failed.
  Future<BootstrapResult> ready(Preferences prefs) async {
    try {
      await _rest?.settle(prefs).timeout(deps.preferencesTimeout);
    } on Object catch (error) {
      talker.error(
        'Start-up: the Factory Reset could not be finished in the settings '
        '(${error.runtimeType})',
      );
      return failed(error);
    }
    _rest = null;
    _prefs = prefs;
    _takeUp(prefs);
    // 4. The facts as they stand. Their save is not waited for: no write
    // holds the first frame.
    final known = facts.value;
    TmdbConfig.configure(
      highRes: tmdbHighRes(isTv: known.isTv, isDesktopOs: known.isDesktopOs),
    );
    facts.keepIn(prefs);
    final saved = StartupPreferences.read(prefs)..applyToProcess();
    final texts = _readTexts(deps, _language());
    final v2DataOnDevice = await _v2DataOnDevice(prefs);
    // 5. A window that is up already was shown before the preferences were
    // open: it is put to what is saved, and not set up again.
    if (_windowSetUp) _restoreWindow(saved);
    await _setUpWindow();
    // 6. As the facts stand now: late ones may have come during the waits.
    _sizeArtworkMemory();
    // 7.
    if (!_switchesInstalled) {
      _switchesInstalled = true;
      _installProcessSwitches();
    }
    // 8. A slow disk never holds the first frame (1G Ruling 8).
    unawaited(diagnostics.marker.arm());
    await texts;
    // 9.
    final overrides = _overrides = appOverrides(
      support: support,
      prefs: prefs,
      facts: facts.listenable,
      diagnostics: diagnostics,
      timeline: timeline,
      coldLink: _coldLink,
      databaseCloses: _databaseCloses,
      profileChoice: _choice,
      profileSwitch: _switchProfile,
      reset: _reset,
      factoryReset: _factoryReset,
      longPressTimeout: longPressTimeout,
      v2DataOnDevice: v2DataOnDevice,
    );
    final root = ProviderScope(
      overrides: overrides,
      child: SystemAccessScope(child: deps.app()),
    );
    timeline.mark(StartupMarks.runApp);
    return BootstrapResult(
      root: root,
      overrides: overrides,
      diagnostics: diagnostics,
      restart: ([between]) => unawaited(_mountAgain(root, between)),
    );
  }

  /// What the app speaks, whoever is there, by the rule of `appLocaleProvider`.
  /// While the settings aren't open, that is the device's language.
  Locale _language() => resolveAppLocale(
    saved: _prefs?.peek(PrefKeys.language),
    deviceLocales: WidgetsBinding.instance.platformDispatcher.locales,
  );

  /// Goes on where the app was as it started itself again. Whoever was there
  /// isn't asked again who they are. The page is opened as a link is, and not for
  /// somebody else.
  void _takeUp(Preferences prefs) {
    final before = _comeBack;
    if (before == null) return;
    _comeBack = null;
    final asked = prefs.peek(PrefKeys.openProfile);
    if (asked != null && asked == before.profile) _choice.make(asked);
    if (before.page case final page?
        when asked == null || asked == before.profile) {
      _coldLink.hold(RouteInformation(uri: page));
    }
    _windowBefore = before.window;
  }

  /// Mounts [root] again, for the error panel's Restart, once the database
  /// that the torn-down root let go has closed, or after `diagnosticsTimeout`,
  /// the bound start-up's Retry of the storage waits for a close
  /// (`AppStartup.retryStorage`). The new root would otherwise open the file
  /// while the old database still held it (the whole-phase review's Minor 4).
  ///
  /// A reset and a change of profile give [between], which waits for that close
  /// itself. Whatever becomes of it, the app comes back.
  Future<void> _mountAgain(
    Widget root, [
    Future<void> Function()? between,
  ]) async {
    if (between == null) {
      await _databaseCloses.settle(deps.diagnosticsTimeout);
    } else {
      try {
        await between();
      } on Object catch (error) {
        talker.error('Restart: what came between failed', error.runtimeType);
      }
    }
    // After a reset nobody has chosen a language.
    await _readTexts(deps, _language());
    deps.run(root);
  }

  /// Reset Data, with "Clearing…" on the screen in [locale]: the app's root goes,
  /// the data is cleared while nothing is mounted, and the root comes back. It is
  /// the first profile's then, the only one left, unless nothing was changed.
  Future<void> _clearData(Locale locale) => AppUtils.restartApp(
    null,
    meanwhile: BareApp(
      facts: facts.value,
      locale: locale,
      page: const ClearingView(),
    ),
    between: () async {
      final before = _choice.openId;
      _choice.ask(Profile.firstId);
      final prefs = _prefs!;
      try {
        final outcome = await deps.clearData(
          overrides: _overrides,
          settings: prefs,
          closes: _databaseCloses,
          platform: platform,
          openId: before ?? Profile.firstId,
        );
        _reset.leave(outcome);
        if (outcome == ResetOutcome.refused && before != null) {
          _choice.make(before);
        }
      } finally {
        // What start-up puts into effect of the settings is so again.
        final saved = StartupPreferences.read(prefs)..applyToProcess();
        _keepOnTop(saved.alwaysOnTop);
      }
    },
  );

  /// Another profile: the app's root goes, and one over the profile [id] comes
  /// ([ProfileSwitch]). Nothing of one person's is in memory for the next, and
  /// nobody writes into a file any more that [work] deletes.
  ///
  /// Who is there is kept for the next start only once [work] is through: one that
  /// was cut off is found there, and done again (`Profiles.chosen`).
  Future<void> _switchProfile(
    String id, {
    bool asks = false,
    Future<void> Function(ProviderContainer providers)? work,
  }) {
    // A link that opened the app waits for whoever is there.
    if (!_choice.isMade(_choice.openId ?? '')) {
      _coldLink.giveBack();
    }
    _choice.isAfterSwitch = true;
    if (asks) {
      _choice.ask(id);
    } else {
      _choice.make(id);
    }
    return AppUtils.restartApp(
      null,
      meanwhile: BareApp(
        facts: facts.value,
        locale: _language(),
        page: const StillView(),
        onLink: _coldLink.hold,
      ),
      between: () async {
        await _databaseCloses.settle(deps.diagnosticsTimeout);
        // The old root's player is closed by now.
        unawaited(forgetLastFilm());
        if (work != null) {
          final providers = ProviderContainer(overrides: _overrides);
          try {
            await work(providers);
          } finally {
            providers.dispose();
            await _databaseCloses.settle(deps.diagnosticsTimeout);
          }
        }
        await _prefs!.set(PrefKeys.openProfile, id);
      },
    );
  }

  /// The end of a Factory Reset on every system but Android (plan 6F, R12): the
  /// app's root goes, then every file and setting, and then the app.
  ///
  /// Its note is written by now, so nothing here has to succeed: what can't go,
  /// and what somebody writes behind its back, goes at the next start, before
  /// anything has read it.
  Future<Never> _end(Locale locale) async {
    Future<void> show(Widget page) => AppUtils.showInstead(
      BareApp(facts: facts.value, locale: locale, page: page),
    );
    Future<void> step(String what, Future<void> Function() work) async {
      try {
        await work().timeout(const Duration(seconds: 15));
      } on Object catch (error) {
        talker.warning(
          'Factory Reset: $what: left to the next start (${error.runtimeType})',
        );
      }
    }

    await show(const ClearingView());
    await _databaseCloses.settle(const Duration(seconds: 15));
    await step('TorrServer', deps.factoryReset.stopTorrents);
    await step("the player's films", deps.factoryReset.clearFilms);
    await step('the log', clearAppLog);
    await step('files and settings', _deleteEverything);
    if (platform == TargetPlatform.iOS) {
      // An app that just vanishes looks like a crash there.
      await show(const ResetDoneView());
      await Future<void>.delayed(const Duration(seconds: 2));
    }
    deps.exitProcess(0);
  }

  /// Deletes the app's files, and the settings by name where they aren't one of
  /// them, while nobody else can write a setting: one that is written afterwards
  /// brings the file back with all it had.
  Future<void> _deleteEverything() async {
    final files = await deps.factoryReset.files(support, platform);
    final prefs = _prefs;
    if (prefs == null) {
      await files.delete();
      return;
    }
    try {
      await prefs.alone((write) async {
        for (final name in ownSettings(prefs.names, platform: platform)) {
          await write(name, null);
        }
        await files.delete();
      }, patience: const Duration(seconds: 5));
    } on Object {
      await files.delete();
      rethrow;
    }
  }

  /// "Reset settings", on the page of settings that don't open: deletes them,
  /// and tries again. The import from v2 isn't repeated then: its steps are
  /// ticked off in the database.
  Future<void> _resetSettings() async {
    for (final file in settingsFiles(support, platform: platform)) {
      try {
        if (await file.exists()) await file.delete();
      } on FileSystemException catch (error) {
        talker.warning(
          'Start-up: the settings could not be deleted (${error.runtimeType})',
        );
      }
    }
    _retry();
  }

  /// Puts Stay on Top as the settings have it after a reset. The window's full
  /// screen is left to the app, which follows its own setting: put here, the
  /// follower would find nothing to do, and the window would stay as it is.
  void _keepOnTop(bool alwaysOnTop) {
    if (!isDesktopPlatform(platform)) return;
    unawaited(
      restoreWindowState(
        alwaysOnTop: alwaysOnTop,
        fullScreenMode: false,
      ).catchError(
        (Object error) => talker.warning(
          'Restart: Stay on Top was not put back (${error.runtimeType})',
        ),
      ),
    );
  }

  /// The launch whose preferences did not open: the failure screen, in a
  /// window that is set up for it.
  Future<BootstrapResult> failed(Object error) async {
    final texts = _readTexts(deps, _language());
    await _setUpWindow();
    await texts;
    final root = _failureApp(error);
    return BootstrapResult(
      root: root,
      overrides: const [],
      diagnostics: diagnostics,
      restart: ([_]) => deps.run(root),
    );
  }

  /// The page of settings that didn't open. A slow disk is no broken file, so
  /// they are only offered to be deleted after an error, and only where they are
  /// a file of the app's.
  Widget _failureApp(Object error) => StartupFailureApp(
    error: error,
    onRetry: _retry,
    facts: facts.value,
    resetSettings:
        error is TimeoutException ||
            settingsFiles(support, platform: platform).isEmpty
        ? null
        : _resetSettings,
    factoryReset: _factoryReset,
  );

  /// Puts facts that came after the bound into effect where steps 4 and 6 put
  /// the first ones, once those steps have run: TMDB's image sizes and the
  /// image caches, sized for the display as it is then (Ruling P1; plan 3B,
  /// Ruling 3B-21). The app's scopes follow them through
  /// `deviceFactsProvider`. Before step 4, there is nothing to redo: the steps
  /// read the facts as they stand when they run.
  void _followFacts() {
    if (_prefs == null) return;
    final known = facts.value;
    TmdbConfig.configure(
      highRes: tmdbHighRes(isTv: known.isTv, isDesktopOs: known.isDesktopOs),
    );
    _sizeArtworkMemory();
  }

  /// The facts that the image caches were last sized for: what a stand-in
  /// capped, the device's own facts lift again.
  DeviceFacts? _sizedFor;

  void _sizeArtworkMemory() {
    final known = facts.value;
    configureArtworkMemory(
      known,
      displaySize: _displaySize(),
      before: _sizedFor,
    );
    _sizedFor = known;
  }

  /// The start again from here, for a Retry after a start that threw past its
  /// reads (backlog g38): the preferences read again, and steps 4 to 9, or
  /// their failure screen, as the Retry of the preferences runs them.
  Future<BootstrapResult> again() async {
    final opened = await _openPreferences(deps);
    final prefs = opened.prefs;
    if (prefs == null) return failed(opened.error!);
    timeline.mark(StartupMarks.preferences);
    return ready(prefs);
  }

  /// Whether v2's files may be in the support folder (the final review's M1):
  /// asked only on a launch whose import has not run, with the importer's look
  /// by the files alone, bounded at `diagnosticsTimeout`. A look that does not
  /// answer in time, or fails, counts as v2 data, so the import runs as it
  /// always did. A launch whose import is done asks nothing, and its answer
  /// reads as there: the first phase is ready by the import's version anyway.
  Future<bool> _v2DataOnDevice(Preferences prefs) async {
    if (prefs.peek(PrefKeys.v2ImportVersion) >= V2Importer.version) {
      return true;
    }
    try {
      return await deps.hasV2Data(support).timeout(deps.diagnosticsTimeout);
    } on TimeoutException {
      talker.warning(
        'Start-up: the look for v2 data did not answer in '
        '${_inWords(deps.diagnosticsTimeout)}; importing as before',
      );
    } on Object catch (error) {
      talker.warning(
        'Start-up: the look for v2 data failed (${error.runtimeType}); '
        'importing as before',
      );
    }
    return true;
  }

  /// Retry: reads the preferences again, once at a time, and mounts what
  /// follows. Nothing is left to do once they are open.
  void _retry() {
    if (_retrying || _prefs != null) return;
    _retrying = true;
    unawaited(_retryNow().whenComplete(() => _retrying = false));
  }

  Future<void> _retryNow() async {
    final opened = await _openPreferences(deps);
    final prefs = opened.prefs;
    final Widget root;
    final void Function([Future<void> Function()? between]) restart;
    if (prefs == null) {
      final failure = root = _failureApp(opened.error!);
      restart = ([_]) => deps.run(failure);
    } else {
      timeline.mark(StartupMarks.preferences);
      final result = await ready(prefs);
      root = result.root;
      restart = result.restart;
    }
    AppUtils.setRestartFunction(restart);
    deps.run(root);
  }

  /// Step 5 on a desktop: the window, reading the saved state through
  /// [_savedWindow] when it shows, and watching [claim] from then on.
  ///
  /// A window that is up already is not set up again (1G-14's review): its
  /// set-up would size and centre it again, and move a window the person has
  /// dragged. Its set-up did not have this pass's claim, or its show callback
  /// has already run, so the claim is watched from here instead.
  Future<void> _setUpWindow() async {
    if (!isDesktopPlatform(platform)) return;
    if (_windowSetUp) {
      _watchClaim();
      return;
    }
    _windowSetUp = true;
    // The set-up's show callback watches the claim. One that does not answer
    // in time may still show the window and watch; one that threw never will,
    // and the watch starts here instead.
    _watching = true;
    final threw = await _configureWindow(
      deps,
      platform,
      current: _savedWindow,
      claim: claim,
      show: switch (_windowBefore) {
        null => null,
        final window => () => deps.showWindowAgain(window),
      },
    );
    if (threw) await _afterSetUpThrew(deps, platform, claim: claim);
  }

  /// Watches [claim] for a second launch's requests, unless it is watched
  /// already.
  void _watchClaim() {
    if (_watching) return;
    _watching = true;
    claim?.watchFocusRequests(focusRunningWindow);
  }

  /// Stay on Top and Full screen mode as they are saved now: off, while the
  /// preferences are not open.
  ({bool alwaysOnTop, bool fullScreenMode}) _savedWindow() {
    final prefs = _prefs;
    if (prefs == null) return _offAndOff();
    final saved = StartupPreferences.read(prefs);
    return (
      alwaysOnTop: saved.alwaysOnTop,
      fullScreenMode: saved.fullScreenMode,
    );
  }

  /// Puts the window that a failure screen showed in to [saved], once the
  /// preferences are open: the player's Full screen mode flag first, then the
  /// window, as start-up does after the v2 import. A window manager that fails
  /// is logged, and the app goes on in the window as it is.
  void _restoreWindow(StartupPreferences saved) {
    fullScreenModeActive.value = saved.fullScreenMode;
    unawaited(
      restoreWindowState(
        alwaysOnTop: saved.alwaysOnTop,
        fullScreenMode: saved.fullScreenMode,
      ).catchError(
        (Object error) => talker.warning(
          'Start-up: the window was not restored after the failure screen '
          '(${error.runtimeType})',
        ),
      ),
    );
  }
}

/// Flutter's repaint rainbow: every repainted region cycles colour, so it shows
/// how much of the app, and of what lies over a video, repaints on a pointer
/// move. `flutter run --dart-define=PLAYER_REPAINT_RAINBOW=true`; a build
/// doesn't carry it unless asked.
const bool _repaintRainbow = bool.fromEnvironment('PLAYER_REPAINT_RAINBOW');

/// Step 7: what is installed once for the process.
void _installProcessSwitches() {
  // The engine registers Instrument Sans from the font manifest before Dart
  // runs, so only its licence is left to register (1C Ruling 32). The app's own
  // licence and its packages' are in the bundle, which Flutter registers.
  NfFonts.registerLicence();
  installLinuxWakelock();
  setUpDesktopEngine();
  unawaited(installAndroidTextEditing());
  if (_repaintRainbow) debugRepaintRainbowEnabled = true;
  // Release logs go to the ring and app.log, not the console.
  if (kReleaseMode) debugPrint = (String? message, {int? wrapWidth}) {};
  // Only the new panel: v2's handlers went with v2's main.dart (1G-10).
  installAppErrorWidget();
}

/// The claim on [support]: the claim when this launch holds the folder,
/// `refused` when another instance does, and neither when the claim did not
/// answer or failed, in which case the app runs unguarded.
///
/// An app that was [startedAgain] by itself waits for the one before it to end.
Future<({SingleInstance? claim, bool refused})> _claim(
  BootstrapDeps deps,
  Directory support, {
  required bool startedAgain,
}) async {
  Future<SingleInstance?> ask() async => deps.claimSingleInstance(support);
  final pending = startedAgain ? claimAfterPredecessor(ask) : ask();
  final limit =
      deps.diagnosticsTimeout +
      (startedAgain ? kPredecessorLimit : Duration.zero);
  try {
    final claim = await pending.timeout(limit);
    return (claim: claim, refused: claim == null);
  } on TimeoutException {
    // `.timeout` does not cancel the claim, so one that lands later is let go.
    // Kept, it would hold the lock for the whole process with nothing
    // watching: every later launch would be refused and exit, and this window
    // would never come forward (1G-14's review). Neither a late failure nor a
    // failed release is anyone's to report.
    pending.then<void>((landed) => landed?.release()).ignore();
    talker.warning(
      'Start-up: the single-instance claim did not answer in '
      '${_inWords(limit)}',
    );
  } on Object catch (error) {
    // A missing folder, or a lock error that is not another instance's (1G
    // Ruling 33): never a reason to end every launch without a word.
    talker.warning(
      'Start-up: the single-instance claim failed (${error.runtimeType}); '
      'running unguarded',
    );
  }
  return (claim: null, refused: false);
}

/// Asks the instance that holds [support] to come forward (`deps.requestFocus`).
/// A request that cannot be written, as while the first instance is deleting
/// the last one on Windows, or that does not answer in `diagnosticsTimeout`, is
/// logged: the launch exits all the same.
Future<void> _askRunningInstanceForward(
  BootstrapDeps deps,
  Directory support,
) async {
  try {
    await deps.requestFocus(support).timeout(deps.diagnosticsTimeout);
  } on Object catch (error) {
    talker.warning(
      'Start-up: the running instance was not asked to come forward '
      '(${error.runtimeType})',
    );
  }
}

/// Asks the Android runner how long ago Android started this process
/// (`processAgeMs` on [diagnosticsChannel]: the time since its fork), and sets
/// [timeline]'s `sinceProcessStart` to that age less the timeline's elapsed
/// time read as the answer arrives, not as it was asked (plan 3E, Ruling
/// 3E-22, M22): the time from the process's start to the timeline's own,
/// however long the runner took to answer. Then logs Home's cached line if
/// Home has marked its frame already ([reportHomeCached]), as Home logs it
/// when its mark comes last.
///
/// Start-up never waits for it. Elsewhere than Android the method isn't
/// implemented (`MissingPluginException`), and nothing is set or said. A call
/// that fails otherwise, as a runner's `PlatformException`, an answer that is
/// no whole number of milliseconds, and a negative one set nothing either,
/// and each is logged once, in its own words and by its type alone, as
/// start-up's other steps log theirs (plan 3E, Rulings 3E-62 and 3E-65, m4):
/// never the text or the value it held, which could hold an address. That
/// launch logs no Home cached line, and the log says why. No error reaches a
/// zone.
Future<void> _readProcessStart(StartupTimeline timeline) async {
  final Object? age;
  try {
    age = await diagnosticsChannel.invokeMethod<Object?>('processAgeMs');
  } on MissingPluginException {
    return;
  } on Object catch (error) {
    talker.warning(
      "Start-up: the process's age could not be read (${error.runtimeType}); "
      'no Home cached line this launch',
    );
    return;
  }
  if (age is! int) {
    talker.warning(
      "Start-up: the process's age came as no whole number of milliseconds "
      '(${age.runtimeType}); no Home cached line this launch',
    );
    return;
  }
  if (age < 0) {
    talker.warning(
      "Start-up: the process's age came as a negative number of milliseconds "
      '(${age.runtimeType}); no Home cached line this launch',
    );
    return;
  }
  timeline.sinceProcessStart = Duration(milliseconds: age) - timeline.elapsed;
  reportHomeCached(timeline);
}

/// The diagnostics folder under [support]. One that is not made in time is
/// used by its path as it is: every user of the folder copes with one that is
/// not there (`diagnosticsDirectory`).
Future<Directory> _diagnosticsDirectory(
  BootstrapDeps deps,
  Directory support,
) async {
  try {
    return await diagnosticsDirectory(supportDirectory: () async => support)
        .timeout(deps.diagnosticsTimeout);
  } on TimeoutException {
    talker.warning(
      'Start-up: the diagnostics folder did not answer in '
      '${_inWords(deps.diagnosticsTimeout)}; using its path as it is',
    );
    // The path diagnosticsDirectory gives.
    return Directory(p.join(support.path, 'diagnostics'));
  }
}

/// What the read of the device's facts gave within its bound (`factsTimeout`):
/// the [facts]; or, when it did not answer in time, the read itself, still
/// [pending]; or, when it failed, the [error].
typedef _FactsRead = ({
  DeviceFacts? facts,
  Future<DeviceFacts>? pending,
  Object? error,
});

/// Reads the device's facts for `factsTimeout` at most. A read that does not
/// answer by then is handed back still running, and is not cancelled: its
/// facts are adopted when it answers (Ruling P1). It logs nothing: what stands
/// in is known only once the preferences are open ([_LaunchFacts.from]).
Future<_FactsRead> _readFacts(BootstrapDeps deps) async {
  final read = Future<DeviceFacts>.sync(deps.readDeviceFacts);
  try {
    final facts = await read.timeout(deps.factsTimeout);
    return (facts: facts, pending: null, error: null);
  } on TimeoutException {
    return (facts: null, pending: read, error: null);
  } on Object catch (error) {
    return (facts: null, pending: null, error: error);
  }
}

/// The device facts of one launch, as start-up knows them (Ruling P1, which
/// re-rules 1G's decision 41): what [value] holds, and how it changes.
///
/// - **A read that answers within its bound** gives the device's own facts.
///   They are saved, once the preferences are open ([keepIn]), for a later
///   launch to stand in with.
/// - **A read that does not answer in time, or fails,** leaves a stand-in, so
///   that the first frame never waits longer than the bound: the facts that
///   the last read that answered saved, or, with none saved or none to read,
///   [_standInFacts], which on Android sizes the image caches for a 1 GB TV
///   stick until the device's own facts come.
/// - **A read that answers after its bound** is adopted: [value] becomes its
///   facts, which are saved. [listenable]'s listeners hear of them once, and
///   only when they differ from the stand-in: `deviceFactsProvider` follows
///   it, so the app's scopes, the form factor and the input modality among
///   them, move to the device's own facts, and the launch puts TMDB's image
///   sizes and the image caches to them. Nothing that runs once runs again.
///
/// Each case is said in one line of the log: the saved facts stood in; none
/// were saved, and the stand-in did; the late facts were adopted; and a read
/// that failed after its bound, which leaves the stand-in for the session.
final class _LaunchFacts {
  _LaunchFacts._(DeviceFacts facts, {required this.readInTime})
    : _value = ValueNotifier<DeviceFacts>(facts),
      _own = readInTime;

  /// The facts of a launch whose read gave [read] within its bound, with the
  /// saved facts read from [prefs], if they opened, when the read gave none.
  factory _LaunchFacts.from(
    _FactsRead read, {
    required Preferences? prefs,
    required TargetPlatform platform,
    required Duration bound,
  }) {
    final facts = read.facts;
    if (facts != null) return _LaunchFacts._(facts, readInTime: true);
    final error = read.error;
    final why = error == null
        ? 'did not answer in ${_inWords(bound)}'
        : 'failed (${error.runtimeType})';
    final saved = prefs == null ? null : _savedFacts(prefs);
    final DeviceFacts standIn;
    if (saved != null) {
      standIn = saved;
      talker.warning(
        'Start-up: device facts $why; using the facts saved at the last read: '
        '$saved',
      );
    } else {
      standIn = _standInFacts(platform);
      final none = prefs == null
          ? 'the saved ones cannot be read'
          : 'none are saved';
      final until = read.pending == null ? '' : ' until they come';
      talker.warning(
        'Start-up: device facts $why, and $none; standing in with '
        '$standIn$until',
      );
    }
    final made = _LaunchFacts._(standIn, readInTime: false);
    unawaited(read.pending?.then(made._adopt, onError: made._lateFailed));
    return made;
  }

  /// Whether the read answered within its bound, so that the first frame was
  /// built on the device's own facts.
  final bool readInTime;

  final ValueNotifier<DeviceFacts> _value;

  /// Whether [value] holds the device's own facts: read in time, or adopted.
  bool _own;

  /// Where the device's own facts are saved, once the preferences are open.
  Preferences? _prefs;

  /// The facts as they stand: the device's own, or the stand-in.
  DeviceFacts get value => _value.value;

  /// [value], for `deviceFactsProvider` and the launch to follow. It tells its
  /// listeners only of facts that differ from those it held.
  ValueListenable<DeviceFacts> get listenable => _value;

  /// Saves the device's own facts in [prefs], now if [value] holds them, and
  /// whenever late ones are adopted from now on. Not waited for.
  void keepIn(Preferences prefs) {
    _prefs = prefs;
    _save();
  }

  void _adopt(DeviceFacts facts) {
    _own = true;
    talker.info(
      'Start-up: device facts answered after the bound; adopting them: $facts',
    );
    _value.value = facts;
    _save();
  }

  void _lateFailed(Object error) => talker.warning(
    'Start-up: the device facts read failed after the bound '
    '(${error.runtimeType}); standing in with $value',
  );

  void _save() {
    final prefs = _prefs;
    if (prefs == null || !_own) return;
    unawaited(_saveFacts(prefs, value));
  }
}

/// The facts the last read that answered saved in [prefs], or null when none
/// did: the three a launch saves, with neither the low-RAM flag nor the 32-bit
/// userland, which are not saved.
DeviceFacts? _savedFacts(Preferences prefs) {
  final totalRamMb = prefs.peek(PrefKeys.lastDeviceTotalRamMb);
  if (totalRamMb <= 0) return null;
  return DeviceFacts(
    isTv: prefs.peek(PrefKeys.lastDeviceIsTv),
    isDesktopOs: prefs.peek(PrefKeys.lastDeviceIsDesktopOs),
    osLowRamFlag: false,
    is32BitUserland: false,
    totalRamMb: totalRamMb,
  );
}

/// Saves [facts] as the last good ones, for a launch whose read does not
/// answer in time (Ruling P1). Only what differs from what is stored is
/// written, so a launch on the same device writes nothing, and the RAM goes
/// last: a save cut short reads as none. A write that the platform refuses is
/// logged, and the next launch may then stand in with older facts, or none.
Future<void> _saveFacts(Preferences prefs, DeviceFacts facts) async {
  try {
    if (prefs.peekRaw(PrefKeys.lastDeviceIsTv.name) != facts.isTv) {
      await prefs.set(PrefKeys.lastDeviceIsTv, facts.isTv);
    }
    if (prefs.peekRaw(PrefKeys.lastDeviceIsDesktopOs.name) !=
        facts.isDesktopOs) {
      await prefs.set(PrefKeys.lastDeviceIsDesktopOs, facts.isDesktopOs);
    }
    if (prefs.peekRaw(PrefKeys.lastDeviceTotalRamMb.name) != facts.totalRamMb) {
      await prefs.set(PrefKeys.lastDeviceTotalRamMb, facts.totalRamMb);
    }
  } on Object catch (error) {
    talker.warning(
      'Start-up: the device facts were not saved (${error.runtimeType})',
    );
  }
}

/// The facts that stand in when neither the device's own nor saved ones can
/// be had: not a TV, and a desktop OS when [platform] is one. On Android they
/// say 1,024 MB, the floor device's class, so that the image caches are a 1 GB
/// TV stick's until the device's own facts come (Ruling P1 (c)): the low
/// class's cap bounded by 42 MB, not by the 85 MB of 2,048 MB. Elsewhere they
/// say 2,048 MB, as 1G's fallback did.
DeviceFacts _standInFacts(TargetPlatform platform) => DeviceFacts(
  isTv: false,
  isDesktopOs: isDesktopPlatform(platform),
  osLowRamFlag: false,
  is32BitUserland: false,
  totalRamMb: platform == TargetPlatform.android ? 1024 : 2048,
);

/// The display's size that the low class's image cache is sized for, in
/// physical pixels (plan 3B, Ruling 3B-21): the implicit view's
/// ([displaySizeOf]). Step 6 runs after the window's set-up, so the view's
/// size is known there on every platform; its display stands in for a view
/// the platform has not sized yet.
Size _displaySize() =>
    displaySizeOf(WidgetsBinding.instance.platformDispatcher.implicitView);

/// The size of [view] that the low class's image cache is sized for, in
/// physical pixels: its own when it is not empty, else its display's, else
/// [Size.zero], which leaves the cap at its figure, as it does for no view.
///
/// The display is read only while the view is unsized, which is when a
/// desktop's read can throw: dart:ui finds the display by the view's display
/// id, which is 0 until the view's first metrics, and no desktop embedder
/// registers a display 0. A display that can't be read gives [Size.zero] (the
/// 3B-10 review's M3): a throw at step 6 would stop the launch before its
/// root mounts.
@visibleForTesting
Size displaySizeOf(FlutterView? view) {
  if (view == null) return Size.zero;
  if (!view.physicalSize.isEmpty) return view.physicalSize;
  final Size display;
  try {
    display = view.display.size;
  } on Object {
    return Size.zero;
  }
  return display.isEmpty ? Size.zero : display;
}

/// The window set-up, bounded at `diagnosticsTimeout` and caught (1G-14's
/// review): a window manager that does not answer, or fails, is logged, and
/// the start goes on to its root. It answers whether the set-up threw: then
/// its show callback, which shows the window and watches the claim, never
/// runs ([_afterSetUpThrew]). One that does not answer in time may still run
/// it.
Future<bool> _configureWindow(
  BootstrapDeps deps,
  TargetPlatform platform, {
  required ({bool alwaysOnTop, bool fullScreenMode}) Function() current,
  required SingleInstance? claim,
  Future<bool> Function()? show,
}) async {
  try {
    await deps
        .configureDesktopWindow(
          platform: platform,
          current: current,
          claim: claim,
          show: show,
        )
        .timeout(deps.diagnosticsTimeout);
  } on TimeoutException {
    talker.warning(
      'Start-up: the window set-up did not answer in '
      '${_inWords(deps.diagnosticsTimeout)}',
    );
  } on Object catch (error) {
    talker.warning('Start-up: the window set-up failed (${error.runtimeType})');
    return true;
  }
  return false;
}

/// What follows a window set-up that threw (the final review's M4).
///
/// - **On every desktop** the claim is watched, which the set-up's show
///   callback would have done: a second launch must still be able to bring
///   this window forward.
/// - **On Windows** the window shows only through the set-up (the runner keeps
///   it hidden until then), so it is shown and focused here
///   (`focusRunningWindow`), once, bounded at `diagnosticsTimeout`. If that
///   throws too, the process has no window to show: it lets go of the claim,
///   writes what the log holds (bounded the same), and exits with code 1
///   through `deps.exitProcess`. An invisible instance that held the lock would
///   refuse every later launch, with nothing to come forward. A focus that
///   does not answer in time is logged, and the app runs on.
Future<void> _afterSetUpThrew(
  BootstrapDeps deps,
  TargetPlatform platform, {
  required SingleInstance? claim,
}) async {
  claim?.watchFocusRequests(focusRunningWindow);
  if (platform != TargetPlatform.windows) return;
  try {
    await focusRunningWindow().timeout(deps.diagnosticsTimeout);
  } on TimeoutException {
    talker.warning(
      'Start-up: the window did not show in '
      '${_inWords(deps.diagnosticsTimeout)}',
    );
  } on Object catch (error) {
    talker.error(
      'Start-up: the window cannot be shown (${error.runtimeType}); exiting so '
      'that the next launch starts afresh',
    );
    try {
      await claim?.release().timeout(deps.diagnosticsTimeout);
    } on Object {
      // The process ends, and with it the lock.
    }
    try {
      await flushAppLog().timeout(deps.diagnosticsTimeout);
    } on Object {
      // Nothing more can be kept.
    }
    deps.exitProcess(1);
  }
}

/// Stay on Top and Full screen mode when nothing saved can be read: off.
({bool alwaysOnTop, bool fullScreenMode}) _offAndOff() =>
    (alwaysOnTop: false, fullScreenMode: false);

/// The reader the window set-up of a start whose support folder failed is
/// given (1G-14's re-review). That start has nothing saved to read, so [read]
/// starts as off and off. The set-up reads it twice, and may do so after it
/// has timed out: when the window manager answers, for the player's Full
/// screen mode flag, and when the window shows, for Stay on Top. So the start
/// that follows points [read] at its own reader, and a set-up that lands late
/// puts the window where that start did, not back.
final class _WindowReader {
  ({bool alwaysOnTop, bool fullScreenMode}) Function() read = _offAndOff;

  /// Whether the claim is watched from a failure screen on. A later start is
  /// given the same claim, and watches it no second time.
  bool watchesClaim = false;
}

/// Opens the app's settings, on Windows and Linux in the app's own store.
Future<Preferences> _openSettings() {
  SettingsFileStore.useHere(getApplicationSupportDirectory);
  return Preferences.open();
}

/// Reads the texts of [locale] for what is mounted next, so that its first frame
/// has them. A file that doesn't answer in time holds nothing up: the app begins
/// in English, and speaks the language as soon as it is there (`AppLocale`).
Future<void> _readTexts(BootstrapDeps deps, Locale locale) async {
  try {
    await Future.value(loadTexts(locale)).timeout(deps.diagnosticsTimeout);
  } on TimeoutException {
    talker.warning(
      'Start-up: the texts of ${locale.toLanguageTag()} did not answer in '
      '${_inWords(deps.diagnosticsTimeout)}',
    );
  }
}

/// The app's language where nobody's settings say one.
Locale _deviceLanguage() => resolveAppLocale(
  saved: null,
  deviceLocales: WidgetsBinding.instance.platformDispatcher.locales,
);

/// The preferences, open, or why they are not: they failed or did not answer
/// in time.
Future<({Preferences? prefs, Object? error})> _openPreferences(
  BootstrapDeps deps,
) async {
  try {
    final prefs = await deps.openPreferences().timeout(deps.preferencesTimeout);
    return (prefs: prefs, error: null);
  } on Object catch (error) {
    talker.error(
      'Start-up: the preferences did not open (${error.runtimeType})',
    );
    return (prefs: null, error: error);
  }
}

/// Safe start's decision, which counts this launch, or a normal start when it
/// does not answer in [timeout]: the launch may then go uncounted (1G Ruling
/// 8).
Future<SafeStartDecision> _evaluate(
  SafeStart safeStart,
  Duration timeout,
) async {
  try {
    return await safeStart.evaluate().timeout(timeout);
  } on TimeoutException {
    talker.warning(
      'Start-up: safe start did not answer in ${_inWords(timeout)}; starting '
      'normally',
    );
  } on Object catch (error) {
    talker.warning(
      'Start-up: safe start failed (${error.runtimeType}); starting normally',
    );
  }
  return SafeStartDecision.normal;
}

/// The run's marker in [dir], which says in which [RunSession] it was armed.
UncleanExitMarker _newMarker(Directory dir) =>
    UncleanExitMarker(dir, session: readRunSession);

/// Whether the last run left the marker armed, or false when the marker does
/// not answer in [timeout] (decision 35). The look is the marker's first, which
/// it keeps for the rest of the run.
Future<bool> _firstLook(UncleanExitMarker marker, Duration timeout) async {
  try {
    return await marker.wasLeftArmed().timeout(timeout);
  } on Object {
    return false;
  }
}

/// Android's long-press time, or null, the platform's default, when it does not
/// answer in time.
Future<Duration?> _readLongPressTimeout(BootstrapDeps deps) async {
  try {
    return await deps.readLongPressTimeout().timeout(deps.diagnosticsTimeout);
  } on Object {
    return null;
  }
}

/// [duration] as a log line says it: `2 s` for whole seconds, else `50 ms`.
String _inWords(Duration duration) => duration.inMilliseconds % 1000 == 0
    ? '${duration.inSeconds} s'
    : '${duration.inMilliseconds} ms';
