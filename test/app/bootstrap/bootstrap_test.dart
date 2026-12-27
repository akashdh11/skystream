// Task 1G-14: `prepareBootstrap`, what start-up does before the first frame,
// and the root it builds: the overrides it hands the app, and the start-up
// failure screen when the preferences cannot be opened.
//
// Each test builds its deps with `fakeDeps`: closures over a temporary support
// folder, with the given device facts, preferences over memory, a window set-up
// that records its calls and a single-instance claim that takes no lock. Steps
// 2 and 3 do real file I/O in that folder, which never completes in fake time
// (pre-flight probe P2b), so every test runs `prepareBootstrap` inside
// `tester.runAsync`. Each test takes the process-wide state first
// (`BootstrapHygiene.capture`) and puts it back at the end of its body, and
// disposes in its body the containers it builds (1G Ruling 2).
import 'dart:async';
import 'dart:io';
import 'dart:ui' show Display, FlutterView;

import 'package:flutter/foundation.dart'
    show LicenseRegistry, TargetPlatform, debugPrint, defaultTargetPlatform;
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart'
    show
        ByteData,
        JSONMethodCodec,
        MethodCall,
        MethodChannel,
        MissingPluginException,
        PlatformException,
        SystemChannels;
import 'package:flutter_cache_manager/flutter_cache_manager.dart'
    show MemoryCacheSystem, NonStoringObjectProvider;
import 'package:flutter_riverpod/flutter_riverpod.dart'
    show ProviderContainer, ProviderScope;
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart' show DateFormat, NumberFormat;
import 'package:nightfall/nightfall.dart'
    show
        DeviceClass,
        FormFactor,
        InputModality,
        NfButton,
        NfFonts,
        NfTheme,
        NfTokens,
        NfTvRail;
import 'package:path/path.dart' as p;
import 'package:sky_core/sky_core.dart'
    show
        AppChannel,
        AppDestination,
        CrashKind,
        DeviceFacts,
        FileCrashStore,
        LogFileSink,
        LogLevel,
        SafeStartDecision,
        TmdbConfig,
        imageCacheMbForRam,
        kLowClassImageCacheMb,
        kTvLowImageCacheMb;
import 'package:sky_data/sky_data.dart'
    show PrefKeys, Preferences, Profile, ProfileNames, SecureKeys, V2BoxReader;
import 'package:sky_player_mpv/sky_player_mpv.dart' show SkyPlayerMpv;
import 'package:sky_test/sky_test.dart' show expectFocus;
import 'package:skystream/app/app.dart' show SkyStreamApp;
import 'package:skystream/app/background/app_idle_scheduler_provider.dart'
    show appIdleSchedulerProvider, networkCostProbeProvider;
import 'package:skystream/app/bootstrap/app_startup.dart'
    show appStartupProvider;
import 'package:skystream/app/bootstrap/bootstrap.dart';
import 'package:skystream/app/bootstrap/migration_screen.dart'
    show ClearingView, ResetDoneView, StartupFailureView;
import 'package:skystream/app/bootstrap/startup_failure_app.dart';
import 'package:skystream/app/bootstrap/startup_phase.dart';
import 'package:skystream/app/bootstrap/still_view.dart' show StillView;
import 'package:skystream/app/desktop/come_back.dart'
    show ComeBack, ComeBackWindow, kComeBackFile;
import 'package:skystream/app/desktop/single_instance.dart'
    show SingleInstance, requestFocusFromRunningInstance;
import 'package:skystream/app/desktop/system_access_scope.dart'
    show SystemAccessScope;
import 'package:skystream/app/diagnostics/app_diagnostics.dart'
    show appDiagnosticsProvider;
import 'package:skystream/app/diagnostics/error_capture.dart'
    show debugResetErrorCapture, reportWorkerError;
import 'package:skystream/app/diagnostics/exit_reason_reader.dart'
    show diagnosticsChannel;
import 'package:skystream/app/diagnostics/safe_start.dart';
import 'package:skystream/app/diagnostics/unclean_exit_marker.dart';
import 'package:skystream/app/router/app_router.dart'
    show appRouterProvider, coldLinkProvider;
import 'package:skystream/app/router/go_router_app_navigator.dart'
    show GoRouterAppNavigator;
import 'package:skystream/app/router/player_screen_builder.dart'
    show playerDataReadyProvider;
import 'package:skystream/app/shell/desktop_platform.dart'
    show isDesktopPlatform;
import 'package:skystream/app/shell/desktop_title_bar.dart'
    show DesktopTitleBar;
import 'package:skystream/common/desktop/window_strip.dart';
import 'package:skystream/app/storage/app_caches.dart' show appCachesProvider;
import 'package:skystream/app/storage/app_reset.dart'
    show ResetOutcome, appResetProvider, clearAppData;
import 'package:skystream/app/storage/factory_reset.dart'
    show
        FactoryReset,
        FactoryResetParts,
        ResetObstacle,
        SystemReset,
        factoryResetProvider;
import 'package:skystream/app/storage/own_files.dart' show OwnFiles;
import 'package:skystream/app/storage/reset_note.dart'
    show ResetNote, ResetNoteFile, ResetUnfinished;
import 'package:skystream/common/artwork/artwork_providers.dart'
    show
        buildSkyImageCacheManager,
        lowClassImageCacheBytes,
        skyImageCacheManagerProvider;
import 'package:skystream/common/background/idle_scheduler_provider.dart'
    show idleSchedulerProvider;
import 'package:skystream/common/data/data_providers.dart'
    show
        appSupportDirectoryProvider,
        dataReadyProvider,
        databaseClosesProvider,
        devicePreferencesProvider,
        openProfileIdProvider,
        preferencesProvider,
        secretCopiesProvider;
import 'package:skystream/common/device/device_facts_provider.dart'
    show deviceFactsProvider, readDeviceFacts;
import 'package:skystream/common/diagnostics/diagnostics_providers.dart'
    show
        crashStoreProvider,
        safeStartDecisionProvider,
        workerErrorReporterProvider;
import 'package:skystream/common/diagnostics/startup_timeline.dart'
    show StartupMarks, reportHomeCached, startupTimelineProvider;
import 'package:skystream/common/extensions/stremio_play.dart'
    show subtitleLanguageNameProvider;
import 'package:skystream/common/l10n/app_locale.dart' show appLocaleProvider;
import 'package:skystream/common/l10n/app_texts.dart';
import 'package:skystream/common/navigation/app_navigator_provider.dart'
    show appNavigatorProvider;
import 'package:skystream/common/navigation/default_home_provider.dart'
    show defaultHomeDestinationProvider;
import 'package:skystream/common/net/app_clearance_hook.dart'
    show AppClearanceHook;
import 'package:skystream/common/profiles/profile_choice.dart'
    show profileChoiceProvider;
import 'package:skystream/common/profiles/profiles.dart'
    show profileSwitchProvider, whoIsWatchingPageProvider;
import 'package:skystream/common/sources/episode_link_finder.dart'
    show EpisodeLinkFinder;
import 'package:skystream/common/sources/episode_links.dart'
    show episodeLinksProvider;
import 'package:skystream/common/storage/app_cache.dart' show AppCaches;
import 'package:skystream/core/logger/app_logger.dart'
    show appLogRing, attachLogFileSink, talker;
import 'package:skystream/core/providers/device_memory.dart' show DeviceMemory;
import 'package:skystream/core/utils/app_utils.dart' show AppUtils;
import 'package:skystream/features/player/domain/qoe_log.dart' show QoeLog;
import 'package:skystream/features/player/domain/track_language.dart'
    show languageNameOf;
import 'package:skystream/features/player/data/player_platform_service.dart'
    show fullScreenModeActive;
import 'package:skystream/features/profiles/profiles.dart' show WhoIsWatching;
import 'package:skystream/l10n/generated/app_localizations.dart'
    show lookupAppLocalizations;
import 'package:skystream/l10n/generated/app_localizations_en.dart';

import '../../support/memory_secure_store.dart';
import '../support/bootstrap_test_hygiene.dart';
import '../support/fake_diagnostics.dart' show QuietLogFileSink;
import '../support/fake_network_cost_probe.dart';
import '../support/test_preferences.dart';

final _l10n = AppLocalizationsEn();

/// What a phone reports: the facts [fakeDeps] reads unless it is given others.
const _phoneFacts = DeviceFacts(
  isTv: false,
  isDesktopOs: false,
  osLowRamFlag: false,
  is32BitUserland: false,
  totalRamMb: 4096,
);

/// A TV stick with 1 GB, which is of the low RAM class: its image cache is
/// TV-low's cap on the display (`kTvLowImageCacheMb`, plan 3E's N9), bounded
/// by a 24th of its RAM.
const _tv1Gb = DeviceFacts(
  isTv: true,
  isDesktopOs: false,
  osLowRamFlag: false,
  is32BitUserland: true,
  totalRamMb: 1024,
);

/// A TV with 2,048 MB, the most RAM the low class has by its RAM alone: its
/// image cache's cap is TV-low's, as [_tv1Gb]'s is.
const _tv2Gb = DeviceFacts(
  isTv: true,
  isDesktopOs: false,
  osLowRamFlag: false,
  is32BitUserland: false,
  totalRamMb: 2048,
);

/// What a launch that read [_tv1Gb] in time saved for the next one (Ruling
/// P1), as the preferences store it.
const _savedTv1Gb = <String, Object>{
  'last_device_is_tv': true,
  'last_device_is_desktop_os': false,
  'last_device_total_ram_mb': 1024,
};

/// The facts start-up stands in with from [_savedTv1Gb]: the three that are
/// saved, and neither the low-RAM flag nor the 32-bit userland, which are not.
const _savedTv = DeviceFacts(
  isTv: true,
  isDesktopOs: false,
  osLowRamFlag: false,
  is32BitUserland: false,
  totalRamMb: 1024,
);

/// The window manager's channel, for the tests in which the window is asked
/// for something.
const _windowChannel = MethodChannel('window_manager');

/// A view of [physicalSize] on a display of [displaySize], or on a display
/// that throws as it is read when that is null, as dart:ui's does for a
/// desktop's view before its first metrics.
final class _View extends Fake implements FlutterView {
  _View(this.physicalSize, this._displaySize);

  @override
  final Size physicalSize;

  final Size? _displaySize;

  @override
  Display get display {
    final size = _displaySize;
    if (size == null) throw StateError('no display 0');
    return _Display(size);
  }
}

/// A display of [size].
final class _Display extends Fake implements Display {
  _Display(this.size);

  @override
  final Size size;
}

void main() {
  setUpAll(() async {
    // prepareBootstrap starts the clearance load (1H Ruling 29), which runs once
    // per process and, with no platform behind it, finds no support folder and
    // logs that it failed. It runs here first, off the console, so that it is
    // over before any test begins.
    final printing = debugPrint;
    debugPrint = (String? message, {int? wrapWidth}) {};
    try {
      await const AppClearanceHook().ready();
    } finally {
      debugPrint = printing;
      appLogRing.clear();
    }
  });

  testWidgets(
    'error capture is installed before device facts and preferences are read',
    (tester) async {
      final hygiene = BootstrapHygiene.capture();
      var captureFirst = false;
      final before = FlutterError.onError;
      final result = await tester.runAsync(
        () => prepareBootstrap(
          fakeDeps(onFacts: () => captureFirst = FlutterError.onError != before)
              .deps,
        ),
      );
      expect(captureFirst, isTrue);
      await hygiene.restore(tester, sink: result!.diagnostics!.logSink);
    },
  );
  testWidgets(
    'numbers and dates are in the figures 0 to 9 before the first frame, in a language that has others too',
    (tester) async {
      final hygiene = BootstrapHygiene.capture();
      DateFormat.useNativeDigitsByDefaultFor('bn', true);
      final result = await tester.runAsync(
        () => prepareBootstrap(fakeDeps().deps),
      );
      expect(DateFormat.shouldUseNativeDigitsByDefaultFor('bn'), isFalse);
      expect(NumberFormat.decimalPattern('bn').format(12), '12');
      await hygiene.restore(tester, sink: result!.diagnostics!.logSink);
    },
  );
  testWidgets(
    "a TV gets TV image sizes and the low class's image cache for its display before the first frame",
    (tester) async {
      final hygiene = BootstrapHygiene.capture();
      final result = await tester.runAsync(
        () => prepareBootstrap(fakeDeps(facts: _tv1Gb).deps),
      );
      expect(TmdbConfig.backdropSizeUrl, endsWith('/original'));
      expect(
        PaintingBinding.instance.imageCache.maximumSizeBytes,
        lowClassImageCacheBytes(
          kTvLowImageCacheMb,
          tester.view.physicalSize,
          ceilingMb: imageCacheMbForRam(1024),
        ),
      );
      await hygiene.restore(tester, sink: result!.diagnostics!.logSink);
    },
  );

  // The low class's cap follows the display (plan 3B, Ruling 3B-21): start-up
  // hands `configureArtworkMemory` the implicit view's physical size, or its
  // display's while the view has none, at step 6 and again when facts come
  // late. At 4K a 2 GB device's figure is the cap scaled by four, under its
  // RAM's bound.
  testWidgets(
    "start-up sizes the low class's image cache from the implicit view at 4K",
    (tester) async {
      // A display that differs from the view: the view is what the app draws.
      tester.view.physicalSize = const Size(3840, 2160);
      tester.view.display.size = const Size(1920, 1080);
      addTearDown(tester.view.reset);
      addTearDown(tester.view.display.reset);
      final hygiene = BootstrapHygiene.capture();
      final result = await tester.runAsync(
        () => prepareBootstrap(fakeDeps(facts: _tv2Gb).deps),
      );
      expect(
        PaintingBinding.instance.imageCache.maximumSizeBytes,
        lowClassImageCacheBytes(
          kTvLowImageCacheMb,
          const Size(3840, 2160),
          ceilingMb: imageCacheMbForRam(2048),
        ),
      );
      await hygiene.restore(tester, sink: result!.diagnostics!.logSink);
    },
  );
  testWidgets(
    "with the view empty, start-up sizes it from the display's size",
    (tester) async {
      tester.view.physicalSize = Size.zero;
      tester.view.display.size = const Size(3840, 2160);
      addTearDown(tester.view.reset);
      addTearDown(tester.view.display.reset);
      final hygiene = BootstrapHygiene.capture();
      final result = await tester.runAsync(
        () => prepareBootstrap(fakeDeps(facts: _tv2Gb).deps),
      );
      expect(
        PaintingBinding.instance.imageCache.maximumSizeBytes,
        lowClassImageCacheBytes(
          kTvLowImageCacheMb,
          const Size(3840, 2160),
          ceilingMb: imageCacheMbForRam(2048),
        ),
      );
      await hygiene.restore(tester, sink: result!.diagnostics!.logSink);
    },
  );
  // The 3B-10 review's M1 (Ruling 3B-60): late facts read the display as it
  // is then. Start-up finds the view and its display empty, as a platform
  // that has not sized the view yet, and the view is 4K by the time the facts
  // come: a size kept from step 6 would leave the fallback's cap.
  testWidgets(
    "facts that come late size it again for the display as it is then: empty at step 6, 4K when they come",
    (tester) async {
      tester.view.physicalSize = Size.zero;
      tester.view.display.size = Size.zero;
      addTearDown(tester.view.reset);
      addTearDown(tester.view.display.reset);
      final hygiene = BootstrapHygiene.capture();
      final late = Completer<DeviceFacts>();
      final result = await tester.runAsync(
        () => prepareBootstrap(
          fakeDeps(
            factsLate: late.future,
            factsTimeout: const Duration(milliseconds: 50),
          ).deps,
        ),
      );
      // The stand-in first: 1,024 MB, with no display size, so at its figure,
      // the low class's, as it is no TV; then a TV's, TV-low's (plan 3E, N9).
      expect(
        PaintingBinding.instance.imageCache.maximumSizeBytes,
        lowClassImageCacheBytes(
          kLowClassImageCacheMb,
          Size.zero,
          ceilingMb: imageCacheMbForRam(1024),
        ),
      );
      final container = ProviderContainer(overrides: result!.overrides);
      final prefs = container.read(preferencesProvider);
      // The platform sizes the view, then the facts come.
      tester.view.physicalSize = const Size(3840, 2160);
      late.complete(_tv2Gb);
      await tester.pump();
      expect(
        PaintingBinding.instance.imageCache.maximumSizeBytes,
        lowClassImageCacheBytes(
          kTvLowImageCacheMb,
          const Size(3840, 2160),
          ceilingMb: imageCacheMbForRam(2048),
        ),
      );
      // The adoption saves the facts in the zone the read was made in, the real
      // one here: its writes finish before the test does.
      await settleRealIo(
        tester,
        () => prefs.containsRaw(PrefKeys.lastDeviceTotalRamMb.name),
      );
      container.dispose();
      await hygiene.restore(tester, sink: result.diagnostics!.logSink);
    },
  );
  // Phase 1's handoff: the stand-in is of the low class and caps the engine's
  // graphics cache, and nothing but another figure lifts that.
  testWidgets(
    'facts that come late and are not of the low class lift the cap that the '
    'stand-in put on the graphics cache',
    (tester) async {
      final sent = <Object?>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.skia,
        (call) async => sent.add(call.arguments),
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.skia,
          null,
        ),
      );
      tester.view.physicalSize = const Size(1080, 2400);
      addTearDown(tester.view.reset);
      final hygiene = BootstrapHygiene.capture();
      final late = Completer<DeviceFacts>();
      final result = await tester.runAsync(
        () => prepareBootstrap(
          fakeDeps(
            factsLate: late.future,
            factsTimeout: const Duration(milliseconds: 50),
          ).deps,
        ),
      );
      final container = ProviderContainer(overrides: result!.overrides);
      final prefs = container.read(preferencesProvider);
      late.complete(_phoneFacts);
      await tester.pump();
      expect(sent, [32 << 20, 1080 * 2400 * 12 * 4]);
      await settleRealIo(
        tester,
        () => prefs.containsRaw(PrefKeys.lastDeviceTotalRamMb.name),
      );
      container.dispose();
      await hygiene.restore(tester, sink: result.diagnostics!.logSink);
    },
  );
  // Plan 6E, task 6E-5c.
  testWidgets(
    "a phone keeps what its secure store refuses out of the settings, and a Restart goes on with the same file",
    (tester) async {
      final hygiene = BootstrapHygiene.capture();
      final result = await tester.runAsync(
        () => prepareBootstrap(fakeDeps().deps),
      );
      // A Restart mounts the launch's root again, with the same overrides.
      final launch = ProviderContainer(overrides: result!.overrides);
      final restart = ProviderContainer(overrides: result.overrides);
      final copies = launch.read(secretCopiesProvider);
      expect(restart.read(secretCopiesProvider), same(copies));

      await tester.runAsync(() async {
        await copies.open();
        await copies.put(SecureKeys.debridApiKey, 'made-up');
      });
      expect(copies[SecureKeys.debridApiKey] == 'made-up', isTrue);
      expect(
        launch.read(preferencesProvider).containsRaw(SecureKeys.debridApiKey),
        isFalse,
      );
      launch.dispose();
      restart.dispose();
      await hygiene.restore(tester, sink: result.diagnostics!.logSink);
    },
  );
  // The 3B-10 review's M3 (Ruling 3B-60): an unsized view's display is found
  // by an id no desktop embedder registers, and dart:ui throws as it reads
  // it. A display that can't be read has no size, which leaves the cap at its
  // figure: a throw at step 6 would stop the launch before its root mounts.
  test('the display size is the view\'s, else its display\'s, else none: a '
      'display that cannot be read has no size', () {
    expect(displaySizeOf(null), Size.zero, reason: 'no view');
    expect(
      displaySizeOf(_View(const Size(3840, 2160), const Size(1920, 1080))),
      const Size(3840, 2160),
      reason: 'a sized view',
    );
    expect(
      displaySizeOf(_View(Size.zero, const Size(1920, 1080))),
      const Size(1920, 1080),
      reason: "an unsized view, its display's",
    );
    expect(displaySizeOf(_View(Size.zero, Size.zero)), Size.zero);
    expect(
      displaySizeOf(_View(Size.zero, null)),
      Size.zero,
      reason: 'a display that throws as it is read',
    );
  });
  testWidgets(
    'the QoE switch and the saved TMDB key apply before the first frame',
    (tester) async {
      final hygiene = BootstrapHygiene.capture();
      final result = await tester.runAsync(
        () => prepareBootstrap(
          fakeDeps(prefs: {'dev_qoe_log': true, 'tmdb_api_key': 'k'}).deps,
        ),
      );
      expect([QoeLog.writeToAppLog, TmdbConfig.apiKey], [true, 'k']);
      await hygiene.restore(tester, sink: result!.diagnostics!.logSink);
    },
  );
  testWidgets(
    'device facts that never answer start the app after 2 s with fallback facts',
    (tester) async {
      final hygiene = BootstrapHygiene.capture();
      final result = await tester.runAsync(
        () => prepareBootstrap(
          fakeDeps(
            factsNeverAnswer: true,
            factsTimeout: const Duration(milliseconds: 50),
          ).deps,
        ),
      );
      expect(
        [result!.root, result.diagnostics!.fallbackFacts],
        [isA<ProviderScope>(), true],
      );
      expect(
        appLogRing.snapshot().any(
          (e) =>
              e.level == LogLevel.warning && e.message.contains('device facts'),
        ),
        isTrue,
      );
      await hygiene.restore(tester, sink: result.diagnostics!.logSink);
    },
  );
  testWidgets('device facts that fail start the app with fallback facts', (
    tester,
  ) async {
    final hygiene = BootstrapHygiene.capture();
    final result = await tester.runAsync(
      () => prepareBootstrap(fakeDeps(factsFail: true).deps),
    );
    expect(
      [result!.root, result.diagnostics!.fallbackFacts],
      [isA<ProviderScope>(), true],
    );
    expect(
      appLogRing.snapshot().any(
        (e) =>
            e.level == LogLevel.warning && e.message.contains('device facts'),
      ),
      isTrue,
    );
    await hygiene.restore(tester, sink: result.diagnostics!.logSink);
  });

  // The whole-phase review's Ruling P1, which re-rules 1G's decision 41: a TV
  // whose facts do not answer in time, or fail, is never left a phone's for the
  // session.
  group('device facts that do not answer in time or fail (Ruling P1)', () {
    /// The device facts that [result]'s scope holds now, and its preferences.
    (DeviceFacts, Preferences) read(BootstrapResult result) {
      final container = ProviderContainer(overrides: result.overrides);
      try {
        return (
          container.read(deviceFactsProvider),
          container.read(preferencesProvider),
        );
      } finally {
        container.dispose();
      }
    }

    /// What a launch that read [facts] saved: the three `lastDevice` keys.
    Map<String, Object?> saved(Preferences prefs) => {
      for (final key in [
        PrefKeys.lastDeviceIsTv,
        PrefKeys.lastDeviceIsDesktopOs,
        PrefKeys.lastDeviceTotalRamMb,
      ])
        key.name: prefs.peekRaw(key.name),
    };

    testWidgets('a read that answers in time saves the facts', (tester) async {
      final hygiene = BootstrapHygiene.capture();
      final result = await tester.runAsync(
        () => prepareBootstrap(fakeDeps(facts: _tv1Gb).deps),
      );
      final (facts, prefs) = read(result!);
      expect(facts, _tv1Gb);
      expect(saved(prefs), {
        'last_device_is_tv': true,
        'last_device_is_desktop_os': false,
        'last_device_total_ram_mb': 1024,
      });
      expect(result.diagnostics!.fallbackFacts, isFalse);
      await hygiene.restore(tester, sink: result.diagnostics!.logSink);
    });

    testWidgets(
      'a read that does not answer in time stands in with the saved facts: '
      'the TV sizes and the cache of a 1 GB TV',
      (tester) async {
        final hygiene = BootstrapHygiene.capture();
        final result = await tester.runAsync(
          () => prepareBootstrap(
            fakeDeps(
              prefs: _savedTv1Gb,
              factsNeverAnswer: true,
              factsTimeout: const Duration(milliseconds: 50),
            ).deps,
          ),
        );
        final (facts, _) = read(result!);
        expect(facts, _savedTv);
        expect(result.diagnostics!.fallbackFacts, isTrue);
        expect(TmdbConfig.backdropSizeUrl, endsWith('/original'));
        expect(
          PaintingBinding.instance.imageCache.maximumSizeBytes,
          lowClassImageCacheBytes(
            kTvLowImageCacheMb,
            tester.view.physicalSize,
            ceilingMb: imageCacheMbForRam(1024),
          ),
        );
        expect(_warnings().where((line) => line.contains('device facts')), [
          'Start-up: device facts did not answer in 50 ms; using the facts '
              'saved at the last read: $_savedTv',
        ]);
        await hygiene.restore(tester, sink: result.diagnostics!.logSink);
      },
    );

    testWidgets('a read that fails stands in with the saved facts, as one '
        'that does not answer does', (tester) async {
      final hygiene = BootstrapHygiene.capture();
      final result = await tester.runAsync(
        () => prepareBootstrap(
          fakeDeps(prefs: _savedTv1Gb, factsFail: true).deps,
        ),
      );
      final (facts, _) = read(result!);
      expect(facts, _savedTv);
      expect(result.diagnostics!.fallbackFacts, isTrue);
      expect(
        PaintingBinding.instance.imageCache.maximumSizeBytes,
        lowClassImageCacheBytes(
          kTvLowImageCacheMb,
          tester.view.physicalSize,
          ceilingMb: imageCacheMbForRam(1024),
        ),
      );
      final lines = _warnings().where((line) => line.contains('device facts'));
      expect(lines, hasLength(1));
      expect(
        lines.single,
        allOf(
          startsWith('Start-up: device facts failed (ParallelWaitError'),
          endsWith('; using the facts saved at the last read: $_savedTv'),
        ),
      );
      await hygiene.restore(tester, sink: result.diagnostics!.logSink);
    });

    testWidgets(
      'with nothing saved, a read that never answers keeps the image caches '
      'sized for 1,024 MB on Android',
      (tester) async {
        final hygiene = BootstrapHygiene.capture();
        final result = await tester.runAsync(
          () => prepareBootstrap(
            fakeDeps(
              factsNeverAnswer: true,
              factsTimeout: const Duration(milliseconds: 50),
            ).deps,
          ),
        );
        final container = ProviderContainer(overrides: result!.overrides);
        final changes = <DeviceFacts>[];
        container.listen(deviceFactsProvider, (_, next) => changes.add(next));
        expect(container.read(deviceFactsProvider), _fallbackPhone);
        expect(
          PaintingBinding.instance.imageCache.maximumSizeBytes,
          lowClassImageCacheBytes(
            kLowClassImageCacheMb,
            tester.view.physicalSize,
            ceilingMb: imageCacheMbForRam(1024),
          ),
        );
        // Nothing comes, however long the session.
        await tester.pump(const Duration(minutes: 5));
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        await tester.pump();
        expect(changes, isEmpty);
        expect(container.read(deviceFactsProvider), _fallbackPhone);
        expect(
          PaintingBinding.instance.imageCache.maximumSizeBytes,
          lowClassImageCacheBytes(
            kLowClassImageCacheMb,
            tester.view.physicalSize,
            ceilingMb: imageCacheMbForRam(1024),
          ),
        );
        expect(saved(container.read(preferencesProvider)), {
          'last_device_is_tv': null,
          'last_device_is_desktop_os': null,
          'last_device_total_ram_mb': null,
        });
        expect(_warnings().where((line) => line.contains('device facts')), [
          'Start-up: device facts did not answer in 50 ms, and none are '
              'saved; standing in with $_fallbackPhone until they come',
        ]);
        container.dispose();
        await hygiene.restore(tester, sink: result.diagnostics!.logSink);
      },
    );

    testWidgets(
      'with nothing saved, a read that fails stands in as one that never '
      'answers does',
      (tester) async {
        final hygiene = BootstrapHygiene.capture();
        final result = await tester.runAsync(
          () => prepareBootstrap(fakeDeps(factsFail: true).deps),
        );
        final (facts, prefs) = read(result!);
        expect(facts, _fallbackPhone);
        expect(
          PaintingBinding.instance.imageCache.maximumSizeBytes,
          lowClassImageCacheBytes(
            kLowClassImageCacheMb,
            tester.view.physicalSize,
            ceilingMb: imageCacheMbForRam(1024),
          ),
        );
        expect(saved(prefs).values, everyElement(isNull));
        final lines = _warnings().where(
          (line) => line.contains('device facts'),
        );
        expect(lines, hasLength(1));
        expect(
          lines.single,
          allOf(
            startsWith('Start-up: device facts failed (ParallelWaitError'),
            endsWith(', and none are saved; standing in with $_fallbackPhone'),
          ),
        );
        await hygiene.restore(tester, sink: result.diagnostics!.logSink);
      },
    );

    testWidgets(
      'a first launch whose read answers after the bound adopts the facts: '
      'the chain turns to a TV\'s once, with focus, and the caches, the TMDB '
      'sizes and the saved facts follow',
      (tester) async {
        // A 1080p TV panel at TV density: 960 x 540 dp, where facts that are
        // not a TV's make a phone.
        tester.view
          ..physicalSize = const Size(1920, 1080)
          ..devicePixelRatio = 2;
        tester.view.display
          ..size = const Size(1920, 1080)
          ..devicePixelRatio = 2;
        addTearDown(tester.view.reset);
        addTearDown(tester.view.display.reset);
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        final hygiene = BootstrapHygiene.capture();
        final late = Completer<DeviceFacts>();
        final f = fakeDeps(
          prefs: {'v2_import_version': 1},
          factsLate: late.future,
          factsTimeout: const Duration(milliseconds: 50),
        );
        final result = await tester.runAsync(() => prepareBootstrap(f.deps));
        // The real app on the start-up's own overrides, with the two
        // platform stand-ins every app test has: the cache over memory and
        // the network probe.
        final overrides = [
          ...result!.overrides,
          skyImageCacheManagerProvider.overrideWith(
            (ref) => buildSkyImageCacheManager(
              ref,
              repo: NonStoringObjectProvider(),
              fileSystem: MemoryCacheSystem(),
            ),
          ),
          networkCostProbeProvider.overrideWith(
            (ref) => FakeNetworkCostProbe(),
          ),
        ];
        await tester.pumpWidget(
          ProviderScope(overrides: overrides, child: const SkyStreamApp()),
        );
        await tester.pumpAndSettle();
        BuildContext page() => tester.element(find.byType(Navigator).last);
        expect(FormFactor.of(page()).isTv, isFalse);
        expect(find.byType(NfTvRail), findsNothing);
        // The stand-in's cap, a phone's of the low class; a TV's once adopted.
        expect(
          PaintingBinding.instance.imageCache.maximumSizeBytes,
          lowClassImageCacheBytes(
            kLowClassImageCacheMb,
            tester.view.physicalSize,
            ceilingMb: imageCacheMbForRam(1024),
          ),
        );
        final container = ProviderScope.containerOf(page());
        final router = container.read(appRouterProvider);
        final startup = container.read(appStartupProvider.notifier);
        final changes = <DeviceFacts>[];
        container.listen(deviceFactsProvider, (_, next) => changes.add(next));
        appLogRing.clear();

        late.complete(_tv1Gb);
        await tester.pump();
        await tester.pumpAndSettle();

        expect(changes, [_tv1Gb], reason: 'adopted once');
        expect(FormFactor.of(page()).isTv, isTrue);
        expect(InputModality.of(page()).television, isTrue);
        expect(Theme.of(page()).extension<NfTokens>()!.device, DeviceClass.tv);
        expect(find.byType(NfTvRail), findsOneWidget);
        // A TV's first focus: Home has no stop, so its rail item.
        expectFocus('rail.home');
        // Nothing that runs once ran again.
        expect(identical(container.read(appRouterProvider), router), isTrue);
        expect(
          identical(container.read(appStartupProvider.notifier), startup),
          isTrue,
        );
        expect(
          f.order.where((call) => call == 'readDeviceFacts'),
          hasLength(1),
        );
        expect(f.order.where((call) => call == 'app'), hasLength(1));
        // The caches and the TMDB sizes follow, and the facts are saved. The
        // adoption runs in the zone the read was made in, the real one here,
        // so each write of the save, one after another, waits for a real turn.
        expect(TmdbConfig.backdropSizeUrl, endsWith('/original'));
        expect(
          PaintingBinding.instance.imageCache.maximumSizeBytes,
          lowClassImageCacheBytes(
            kTvLowImageCacheMb,
            tester.view.physicalSize,
            ceilingMb: imageCacheMbForRam(1024),
          ),
        );
        final prefs = container.read(preferencesProvider);
        await settleRealIo(
          tester,
          () => prefs.containsRaw(PrefKeys.lastDeviceTotalRamMb.name),
        );
        expect(saved(prefs), {
          'last_device_is_tv': true,
          'last_device_is_desktop_os': false,
          'last_device_total_ram_mb': 1024,
        });
        expect(
          [
            for (final e in appLogRing.snapshot())
              if (e.message.contains('device facts')) (e.level, e.message),
          ],
          [
            (
              LogLevel.info,
              'Start-up: device facts answered after the bound; adopting them: '
                  '$_tv1Gb',
            ),
          ],
        );
        await tester.pumpWidget(const SizedBox());
        await hygiene.restore(tester, sink: result.diagnostics!.logSink);
      },
    );

    testWidgets('late facts that equal the stand-in change nothing, and are '
        'saved', (tester) async {
      final hygiene = BootstrapHygiene.capture();
      final late = Completer<DeviceFacts>();
      final result = await tester.runAsync(
        () => prepareBootstrap(
          fakeDeps(
            prefs: _savedTv1Gb,
            factsLate: late.future,
            factsTimeout: const Duration(milliseconds: 50),
          ).deps,
        ),
      );
      final container = ProviderContainer(overrides: result!.overrides);
      final changes = <DeviceFacts>[];
      container.listen(deviceFactsProvider, (_, next) => changes.add(next));
      late.complete(_savedTv);
      await tester.pump();
      expect(changes, isEmpty);
      expect(container.read(deviceFactsProvider), _savedTv);
      expect(saved(container.read(preferencesProvider)), {
        'last_device_is_tv': true,
        'last_device_is_desktop_os': false,
        'last_device_total_ram_mb': 1024,
      });
      container.dispose();
      await hygiene.restore(tester, sink: result.diagnostics!.logSink);
    });

    testWidgets('a late read that fails is logged, and adopts nothing', (
      tester,
    ) async {
      final hygiene = BootstrapHygiene.capture();
      final late = Completer<DeviceFacts>();
      final result = await tester.runAsync(
        () => prepareBootstrap(
          fakeDeps(
            factsLate: late.future,
            factsTimeout: const Duration(milliseconds: 50),
          ).deps,
        ),
      );
      final container = ProviderContainer(overrides: result!.overrides);
      late.completeError(StateError('no profile'));
      await tester.pump();
      expect(container.read(deviceFactsProvider), _fallbackPhone);
      expect(
        _warnings().last,
        'Start-up: the device facts read failed after the bound '
        '(StateError); standing in with $_fallbackPhone',
      );
      container.dispose();
      await hygiene.restore(tester, sink: result.diagnostics!.logSink);
    });
  });

  testWidgets('a safe start that never answers starts normally after 1 s', (
    tester,
  ) async {
    final hygiene = BootstrapHygiene.capture();
    final result = await tester.runAsync(
      () => prepareBootstrap(
        fakeDeps(
          safeStartNeverAnswers: true,
          diagnosticsTimeout: const Duration(milliseconds: 50),
        ).deps,
      ),
    );
    expect(result!.diagnostics!.decision, same(SafeStartDecision.normal));
    expect(
      appLogRing.snapshot().any(
        (e) => e.level == LogLevel.warning && e.message.contains('safe start'),
      ),
      isTrue,
    );
    await hygiene.restore(tester, sink: result.diagnostics!.logSink);
  });
  testWidgets(
    'a marker that never answers holds the start no longer than 1 s',
    (tester) async {
      final hygiene = BootstrapHygiene.capture();
      final result = await tester.runAsync(
        () => prepareBootstrap(
          fakeDeps(
            markerNeverAnswers: true,
            diagnosticsTimeout: const Duration(milliseconds: 50),
          ).deps,
        ),
      );
      expect(result!.root, isA<ProviderScope>());
      await hygiene.restore(tester, sink: result.diagnostics!.logSink);
    },
  );
  testWidgets('the widgets hear what a computer says of the person at it, from '
      'the first frame on', (tester) async {
    final hygiene = BootstrapHygiene.capture();
    final result = await tester.runAsync(
      () => prepareBootstrap(fakeDeps().deps),
    );
    expect((result!.root as ProviderScope).child, isA<SystemAccessScope>());
    await hygiene.restore(tester, sink: result.diagnostics!.logSink);
  });
  testWidgets('preferences that fail show the start-up failure screen', (
    tester,
  ) async {
    final hygiene = BootstrapHygiene.capture();
    final result = await tester.runAsync(
      () => prepareBootstrap(fakeDeps(prefsFail: true).deps),
    );
    await tester.pumpWidget(result!.root);
    expect(find.text(_l10n.startupError), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
    expect(find.byType(Scaffold), findsNothing);
    await hygiene.restore(tester, sink: result.diagnostics!.logSink);
  });
  testWidgets(
    "Retry after a preferences failure reads them again with the first pass's diagnostics: the launch counts once",
    (tester) async {
      final hygiene = BootstrapHygiene.capture();
      final f = fakeDeps(prefsFailOnce: true);
      final result = await tester.runAsync(() => prepareBootstrap(f.deps));
      await tester.pumpWidget(result!.root);
      await tester.tap(find.widgetWithText(NfButton, 'Retry'));
      await tester.pump();
      expect(f.runs.single, isA<ProviderScope>());
      expect(f.order.where((call) => call == 'openPreferences'), hasLength(2));
      expect(
        File('${f.dir.path}/diagnostics/startup_attempts')
            .readAsStringSync()
            .trim(),
        '1',
      ); // evaluate() ran once
      await hygiene.restore(tester, sink: result.diagnostics!.logSink);
    },
  );
  testWidgets(
    'a crash in the first frame is stored and counts as a failed start',
    (tester) async {
      final hygiene = BootstrapHygiene.capture();
      final f = fakeDeps(appThrowsOnBuild: true);
      final result = await tester.runAsync(() => prepareBootstrap(f.deps));
      await tester.pumpWidget(result!.root);
      tester.takeException();
      final diagnostics = Directory(
        '${f.dir.path}/diagnostics',
      ); // 1B's diagnosticsDirectory under the support folder
      final crashes = File('${diagnostics.path}/crashes.jsonl');
      await settleRealIo(
        tester,
        () => crashes.existsSync() && crashes.readAsStringSync().isNotEmpty,
      );
      final recent = await tester.runAsync(
        () => FileCrashStore(diagnostics).recent(),
      );
      expect(recent!.first.kind, CrashKind.flutter);
      expect(
        File('${diagnostics.path}/startup_attempts').readAsStringSync().trim(),
        '1',
      );
      await hygiene.restore(tester, sink: result.diagnostics!.logSink);
    },
  );
  testWidgets(
    'a desktop sets up its window; a phone does not',
    (tester) async {
      final hygiene = BootstrapHygiene.capture();
      final f = fakeDeps();
      final result = await tester.runAsync(() => prepareBootstrap(f.deps));
      expect(
        f.order.contains('configureDesktopWindow'),
        isDesktopPlatform(defaultTargetPlatform),
      );
      await hygiene.restore(tester, sink: result!.diagnostics!.logSink);
    },
    variant: const TargetPlatformVariant({
      TargetPlatform.linux,
      TargetPlatform.android,
    }),
  );
  testWidgets(
    'a second desktop instance asks the first to come forward and exits before runApp',
    (tester) async {
      final hygiene = BootstrapHygiene.capture();
      final f = fakeDeps(claimRefused: true);
      // runAsync reports an error its future ends with as a failure, so the outcome comes back as a value
      final exited = await tester.runAsync(() async {
        try {
          await prepareBootstrap(f.deps);
          return null;
        } on _Exited catch (e) {
          return e.code;
        }
      });
      expect(exited, 0);
      expect(File('${f.dir.path}/focus.request').existsSync(), isTrue);
      expect(f.order, isNot(contains('openPreferences')));
      await hygiene.restore(tester);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.linux),
  );
  testWidgets(
    'the overrides hand the app its preferences, facts, diagnostics, timeline, home tab, navigator and scheduler',
    (tester) async {
      final hygiene = BootstrapHygiene.capture();
      final result = await tester.runAsync(
        () => prepareBootstrap(
          fakeDeps(prefs: {'default_home_screen': '/library'}).deps,
        ),
      );
      final container = ProviderContainer(overrides: result!.overrides);
      expect(container.read(deviceFactsProvider), _phoneFacts);
      expect(
        container.read(defaultHomeDestinationProvider),
        AppDestination.library,
      );
      expect(
        container.read(idleSchedulerProvider),
        same(container.read(appIdleSchedulerProvider)),
      );
      expect(container.read(appNavigatorProvider), isA<GoRouterAppNavigator>());
      container.dispose(); // in the body: the scheduler's quiet timer is pending until it is disposed
      await hygiene.restore(tester, sink: result.diagnostics!.logSink);
    },
  );
  testWidgets('the default home tab follows the saved preference', (
    tester,
  ) async {
    final hygiene = BootstrapHygiene.capture();
    final result = await tester.runAsync(
      () => prepareBootstrap(
        fakeDeps(prefs: {'default_home_screen': '/library'}).deps,
      ),
    );
    final container = ProviderContainer(overrides: result!.overrides);
    expect(
      container.read(defaultHomeDestinationProvider),
      AppDestination.library,
    );
    await container
        .read(preferencesProvider)
        .set(PrefKeys.defaultHomeScreen, '/settings');
    await tester.pump();
    expect(
      container.read(defaultHomeDestinationProvider),
      AppDestination.settings,
    );
    container.dispose();
    await hygiene.restore(tester, sink: result.diagnostics!.logSink);
  });
  // The app's own and those of its parts are in the bundle, which Flutter
  // registers.
  testWidgets('the font\'s licence is registered before the first frame', (
    tester,
  ) async {
    final hygiene = BootstrapHygiene.capture();
    final result = await tester.runAsync(
      () => prepareBootstrap(fakeDeps().deps),
    );
    final entries = await tester.runAsync(
      () => LicenseRegistry.licenses.toList(),
    );
    expect({for (final e in entries!) ...e.packages}, contains(NfFonts.family));
    await hygiene.restore(tester, sink: result!.diagnostics!.logSink);
  });
  testWidgets('the player waits for the data store', (tester) async {
    final hygiene = BootstrapHygiene.capture();
    final result = await tester.runAsync(
      () => prepareBootstrap(fakeDeps().deps),
    );
    final ready = Completer<void>();
    final container = ProviderContainer(
      overrides: [
        ...result!.overrides,
        dataReadyProvider.overrideWith((ref) => ready.future),
      ],
    );
    var done = false;
    unawaited(
      container.read(playerDataReadyProvider.future).then((_) => done = true),
    );
    await tester.pump();
    expect(done, isFalse);
    ready.complete();
    await tester.pump();
    expect(done, isTrue);
    container.dispose();
    await hygiene.restore(tester, sink: result.diagnostics!.logSink);
  });

  // Beyond the brief's list: the rest of step 2, the diagnostics the app is
  // handed, the marks, the window's reader, and the failure screen itself.

  testWidgets(
    'the claim is made on the support folder before anything else writes there',
    (tester) async {
      final hygiene = BootstrapHygiene.capture();
      bool? diagnosticsThere;
      final f = fakeDeps(
        onClaim: (support) =>
            diagnosticsThere = Directory('${support.path}/diagnostics')
                .existsSync(),
      );
      final result = await tester.runAsync(() => prepareBootstrap(f.deps));
      expect(diagnosticsThere, isFalse);
      expect(f.order.take(2), ['supportDirectory', 'claimSingleInstance']);
      // The claim this launch holds is the one its window watches requests on.
      expect(f.windows.single.claim?.support.path, f.dir.path);
      await hygiene.restore(tester, sink: result!.diagnostics!.logSink);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.linux),
  );
  testWidgets(
    'a claim that does not answer lets the app run unguarded, with a warning',
    (tester) async {
      final hygiene = BootstrapHygiene.capture();
      final f = fakeDeps(
        claimNeverAnswers: true,
        diagnosticsTimeout: const Duration(milliseconds: 50),
      );
      final result = await tester.runAsync(() => prepareBootstrap(f.deps));
      expect(result!.root, isA<ProviderScope>());
      expect(f.windows.single.claim, isNull);
      expect(
        _warnings(),
        contains('Start-up: the single-instance claim did not answer in 50 ms'),
      );
      await hygiene.restore(tester, sink: result.diagnostics!.logSink);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.linux),
  );
  testWidgets(
    'the player engine knows whose player it is before the app builds',
    (tester) async {
      final hygiene = BootstrapHygiene.capture();
      final before = SkyPlayerMpv.config;
      addTearDown(() => SkyPlayerMpv.config = before);
      final result = await tester.runAsync(
        () => prepareBootstrap(fakeDeps().deps),
      );
      expect(SkyPlayerMpv.config.appId, AppChannel.current.applicationId);
      await hygiene.restore(tester, sink: result!.diagnostics!.logSink);
    },
    variant: const TargetPlatformVariant({
      TargetPlatform.windows,
      TargetPlatform.linux,
    }),
  );
  testWidgets('a claim that fails lets the app run unguarded, with a warning', (
    tester,
  ) async {
    final hygiene = BootstrapHygiene.capture();
    // A support folder that is gone, as `claimSingleInstance` reports it.
    final f = fakeDeps(
      claimError: const PathNotFoundException(
        'instance.lock',
        OSError('No such file or directory', 2),
      ),
    );
    final result = await tester.runAsync(() => prepareBootstrap(f.deps));
    expect(result!.root, isA<ProviderScope>());
    expect(f.windows.single.claim, isNull);
    expect(
      _warnings(),
      contains(
        'Start-up: the single-instance claim failed (PathNotFoundException); '
        'running unguarded',
      ),
    );
    await hygiene.restore(tester, sink: result.diagnostics!.logSink);
  }, variant: TargetPlatformVariant.only(TargetPlatform.linux));
  testWidgets(
    'a second launch whose request to come forward fails still exits with code 0',
    (tester) async {
      final hygiene = BootstrapHygiene.capture();
      final f = fakeDeps(claimRefused: true);
      // A folder where the request goes: it cannot be written as a file.
      Directory('${f.dir.path}/focus.request').createSync();
      final exited = await tester.runAsync(() async {
        try {
          await prepareBootstrap(f.deps);
          return null;
        } on _Exited catch (e) {
          return e.code;
        }
      });
      expect(exited, 0);
      expect(
        _warnings().any(
          (w) => w.startsWith(
            'Start-up: the running instance was not asked to come forward',
          ),
        ),
        isTrue,
      );
      expect(f.order, isNot(contains('openPreferences')));
      await hygiene.restore(tester);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.linux),
  );
  testWidgets(
    'the window reads Stay on Top and Full screen mode from the preferences when it asks, not before the first frame',
    (tester) async {
      final hygiene = BootstrapHygiene.capture();
      final f = fakeDeps(
        prefs: {'always_on_top': true, 'full_screen_mode': true},
      );
      final result = await tester.runAsync(() => prepareBootstrap(f.deps));
      final current = f.windows.single.current;
      expect(current(), (alwaysOnTop: true, fullScreenMode: true));
      // An import that lands before the window shows writes the preferences.
      final container = ProviderContainer(overrides: result!.overrides);
      await container
          .read(preferencesProvider)
          .set(PrefKeys.alwaysOnTop, false);
      expect(current(), (alwaysOnTop: false, fullScreenMode: true));
      container.dispose();
      await hygiene.restore(tester, sink: result.diagnostics!.logSink);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.linux),
  );
  testWidgets(
    'on a desktop, preferences that fail still show the window, and Retry then puts it as it was saved',
    (tester) async {
      final hygiene = BootstrapHygiene.capture();
      final calls = <MethodCall>[];
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(_windowChannel, (call) async {
        calls.add(call);
        return call.method.startsWith('is') ? false : null;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(_windowChannel, null),
      );
      final f = fakeDeps(prefsFailOnce: true, prefs: {'always_on_top': true});
      final result = await tester.runAsync(() => prepareBootstrap(f.deps));
      // Windows shows the window only when it is set up: without it the
      // failure screen would never be seen.
      expect(f.order, contains('configureDesktopWindow'));
      expect(f.windows.single.current(), (
        alwaysOnTop: false,
        fullScreenMode: false,
      ));
      await tester.pumpWidget(result!.root);
      await tester.tap(find.widgetWithText(NfButton, 'Retry'));
      await tester.pump();
      expect(f.runs.single, isA<ProviderScope>());
      expect(f.windows, hasLength(1));
      expect(f.windows.single.current(), (
        alwaysOnTop: true,
        fullScreenMode: false,
      ));
      expect(
        calls,
        contains(
          isMethodCall('setAlwaysOnTop', arguments: {'isAlwaysOnTop': true}),
        ),
      );
      await hygiene.restore(tester, sink: result.diagnostics!.logSink);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.linux),
  );
  testWidgets('a Retry that fails again shows the failure screen again', (
    tester,
  ) async {
    final hygiene = BootstrapHygiene.capture();
    final f = fakeDeps(prefsFail: true);
    final result = await tester.runAsync(() => prepareBootstrap(f.deps));
    await tester.pumpWidget(result!.root);
    await tester.tap(find.widgetWithText(NfButton, 'Retry'));
    await tester.pump();
    expect(f.runs.single, isA<StartupFailureApp>());
    expect(f.order.where((call) => call == 'openPreferences'), hasLength(2));
    // And its own Retry asks once more.
    await tester.pumpWidget(f.runs.single);
    await tester.tap(find.widgetWithText(NfButton, 'Retry'));
    await tester.pump();
    expect(f.order.where((call) => call == 'openPreferences'), hasLength(3));
    await hygiene.restore(tester, sink: result.diagnostics!.logSink);
  });
  testWidgets(
    "the app's diagnostics are bootstrap's own: the store and the decision it reads, the folder, and the sink the log goes to",
    (tester) async {
      final hygiene = BootstrapHygiene.capture();
      final f = fakeDeps();
      final result = await tester.runAsync(() => prepareBootstrap(f.deps));
      final diagnostics = result!.diagnostics!;
      final container = ProviderContainer(overrides: result.overrides);
      expect(container.read(appDiagnosticsProvider), same(diagnostics));
      expect(container.read(crashStoreProvider), same(diagnostics.crashStore));
      expect(
        container.read(workerErrorReporterProvider),
        same(reportWorkerError),
      );
      // The player's language table, which lib/common/ may not import
      // (plan 2I, Ruling 2I-6).
      expect(
        container.read(subtitleLanguageNameProvider),
        same(languageNameOf),
      );
      // The page that asks who is there, which is a feature's.
      const somebody = Profile(id: Profile.firstId, position: 0);
      expect(
        container.read(whoIsWatchingPageProvider)(const [somebody], somebody),
        isA<WhoIsWatching>()
            .having((page) => page.profiles, 'profiles', const [somebody])
            .having((page) => page.last, 'last', somebody),
      );
      // Who finds a TMDB series' next episode (plan 4D, 4D-R15).
      expect(container.read(episodeLinksProvider), isA<EpisodeLinkFinder>());
      expect(
        container.read(safeStartDecisionProvider),
        same(diagnostics.decision),
      );
      expect(container.read(appSupportDirectoryProvider).path, f.dir.path);
      expect(diagnostics.directory.path, '${f.dir.path}/diagnostics');
      // Only the sink that is attached hears the log: this is that one.
      talker.warning('a line for the sink');
      await tester.runAsync(diagnostics.logSink.flushNow);
      expect(
        File('${diagnostics.directory.path}/app.log').readAsStringSync(),
        contains('a line for the sink'),
      );
      // And the marker is armed, with nothing waiting for it.
      final marker = File('${diagnostics.directory.path}/unclean_exit.marker');
      await settleRealIo(tester, marker.existsSync);
      container.dispose();
      await hygiene.restore(tester, sink: diagnostics.logSink);
    },
  );
  testWidgets(
    'iOS is heard about its downloads before anything is read, also under safe '
    'start and when the preferences fail, and no other system is (plan 5B, R3)',
    (tester) async {
      final isIos = defaultTargetPlatform == TargetPlatform.iOS;
      for (final deps in [
        () => fakeDeps(),
        () => fakeDeps(safeStartNeverAnswers: true),
        () => fakeDeps(prefsFail: true),
      ]) {
        final hygiene = BootstrapHygiene.capture();
        final f = deps();
        final result = await tester.runAsync(() => prepareBootstrap(f.deps));
        expect(
          f.order.where((call) => call == 'hearDownloads'),
          hasLength(isIos ? 1 : 0),
        );
        if (isIos) {
          expect(
            f.order.indexOf('hearDownloads'),
            lessThan(f.order.indexOf('openPreferences')),
          );
        }
        await hygiene.restore(tester, sink: result!.diagnostics?.logSink);
      }
    },
    variant: TargetPlatformVariant.all(),
  );

  testWidgets('the start-up marks are made in the order of the steps', (
    tester,
  ) async {
    final hygiene = BootstrapHygiene.capture();
    final result = await tester.runAsync(
      () => prepareBootstrap(fakeDeps().deps),
    );
    final container = ProviderContainer(overrides: result!.overrides);
    expect(container.read(startupTimelineProvider).order, [
      StartupMarks.bootstrap,
      StartupMarks.binding,
      StartupMarks.errorCapture,
      StartupMarks.deviceFacts,
      StartupMarks.preferences,
      StartupMarks.runApp,
    ]);
    container.dispose();
    await hygiene.restore(tester, sink: result.diagnostics!.logSink);
  });

  // Plan 3E (Ruling 3E-22, M22): the process's age, for Home's cached line,
  // from the Android runner's diagnostics channel. Start-up asks once, as
  // soon as the binding is up, and never waits for it; the time from the
  // process's start to the timeline's own is the answer less the timeline's
  // elapsed time as the answer arrives, not as it was asked.
  testWidgets(
    "bootstrap asks the diagnostics channel for the process's age once, "
    'without waiting for it before the first frame, and sets '
    "sinceProcessStart to the answer less the timeline's elapsed time when "
    'the answer arrives',
    (tester) async {
      final hygiene = BootstrapHygiene.capture();
      final asked = <MethodCall>[];
      final answer = _answerProcessAge(tester, asked);
      // A start that waited for the answer would never end: bounded.
      final result = await tester.runAsync(
        () => prepareBootstrap(fakeDeps().deps).timeout(_hang),
      );
      // Its root is built with the answer still to come.
      expect(asked.map((call) => call.method), ['processAgeMs']);
      expect(answer.pending!.isCompleted, isFalse);
      final container = ProviderContainer(overrides: result!.overrides);
      final timeline = container.read(startupTimelineProvider);
      expect(timeline.sinceProcessStart, isNull, reason: 'not answered yet');
      // The answer comes 50 ms of real time after start-up is done, so a
      // reading taken at the call would be early by that much at least.
      const age = Duration(milliseconds: 5000);
      final (:before, :after) = await _answer(
        tester,
        answer,
        age.inMilliseconds,
        until: () => timeline.sinceProcessStart != null,
        elapsed: () => timeline.elapsed,
      );
      expect(
        timeline.sinceProcessStart,
        allOf(
          lessThanOrEqualTo(age - before),
          greaterThanOrEqualTo(age - after),
        ),
        reason:
            'the age less the elapsed time as the answer arrived, between '
            '$before and $after',
      );
      expect(asked, hasLength(1), reason: 'asked once');
      container.dispose();
      await hygiene.restore(tester, sink: result.diagnostics!.logSink);
    },
  );
  // Every other test here has a marker of its own (`fakeDeps`).
  test('the marker of the app itself says where the run takes place', () async {
    final messenger =
        TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
      diagnosticsChannel,
      (call) async =>
          call.method == 'runSession' ? {'boot': 7, 'installed': 5} : null,
    );
    final dir = Directory.systemTemp.createTempSync('sky_own_marker_');
    addTearDown(() {
      messenger.setMockMethodCallHandler(diagnosticsChannel, null);
      dir.deleteSync(recursive: true);
    });
    final marker = const BootstrapDeps().newMarker(dir);
    await marker.arm();
    expect(
      marker.file.readAsLinesSync().last,
      '{"boot":"7","installation":"5"}',
    );
  });
  testWidgets('an unimplemented method leaves sinceProcessStart null', (
    tester,
  ) async {
    final hygiene = BootstrapHygiene.capture();
    var asked = 0;
    final messenger = tester.binding.defaultBinaryMessenger;
    // As the runner answers a method it doesn't know, and as the call fails
    // where there is no runner of the channel: every platform but Android.
    messenger.setMockMethodCallHandler(diagnosticsChannel, (call) async {
      asked++;
      throw MissingPluginException();
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(diagnosticsChannel, null),
    );
    final result = await tester.runAsync(() async {
      final result = await prepareBootstrap(fakeDeps().deps).timeout(_hang);
      // The answer's turn, and a few after it.
      await Future<void>.delayed(const Duration(milliseconds: 20));
      return result;
    });
    final container = ProviderContainer(overrides: result!.overrides);
    expect(asked, 1);
    expect(container.read(startupTimelineProvider).sinceProcessStart, isNull);
    expect(
      tester.takeException(),
      isNull,
      reason: 'the failure reaches no zone',
    );
    expect(
      _ageLines(),
      isEmpty,
      reason: 'every platform but Android answers so: nothing to say',
    );
    container.dispose();
    await hygiene.restore(tester, sink: result.diagnostics!.logSink);
  });
  // Ruling 3E-62 (the 3E-11b review's m1): any other failure to read the age
  // says so once in the log, by its type alone, with no text of its own that
  // could hold an address, so that a launch with no Home cached line points
  // at its cause. The value stays unset. Each says what it was in its own
  // words: a negative age is no whole number's line (Ruling 3E-65, m4).
  for (final (what, answer, type, words)
      in <(String, Object? Function(), String, String)>[
        (
          'a call that fails',
          () => throw PlatformException(
            code: 'no-age',
            message: 'see https://example.invalid/age',
          ),
          'PlatformException',
          'could not be read',
        ),
        (
          'an answer that is no whole number',
          () => '5000',
          'String',
          'no whole number of milliseconds',
        ),
        (
          'a negative answer',
          () => -5000,
          'int',
          'a negative number of milliseconds',
        ),
      ]) {
    testWidgets("$what logs the process's age unread once, by its type, and "
        'leaves sinceProcessStart null', (tester) async {
      final hygiene = BootstrapHygiene.capture();
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(
        diagnosticsChannel,
        (call) async => answer(),
      );
      addTearDown(
        () => messenger.setMockMethodCallHandler(diagnosticsChannel, null),
      );
      final result = await tester.runAsync(() async {
        final result = await prepareBootstrap(fakeDeps().deps).timeout(_hang);
        // The answer's turn, and a few after it.
        await Future<void>.delayed(const Duration(milliseconds: 20));
        return result;
      });
      final container = ProviderContainer(overrides: result!.overrides);
      expect(container.read(startupTimelineProvider).sinceProcessStart, isNull);
      expect(
        tester.takeException(),
        isNull,
        reason: 'the failure reaches no zone',
      );
      expect(
        _ageLines(),
        [
          allOf(
            contains(words),
            contains('($type)'),
            isNot(contains('example.invalid')),
            isNot(contains('5000')),
          ),
        ],
        reason:
            'one line, in its own words, naming its type and nothing it held',
      );
      container.dispose();
      await hygiene.restore(tester, sink: result.diagnostics!.logSink);
    });
  }
  // Beyond the brief's two: Home logs its cached line when its mark comes
  // last, and start-up when the age does (Ruling 3E-22, M22).
  testWidgets(
    "the age's answer logs Home cached: +n ms when Home has made its mark "
    'already',
    (tester) async {
      final hygiene = BootstrapHygiene.capture();
      final answer = _answerProcessAge(tester, <MethodCall>[]);
      final result = await tester.runAsync(
        () => prepareBootstrap(fakeDeps().deps).timeout(_hang),
      );
      final container = ProviderContainer(overrides: result!.overrides);
      final timeline = container.read(startupTimelineProvider);
      List<String> lines() => [
        for (final entry in appLogRing.snapshot())
          if (entry.message.startsWith('Home cached:')) entry.message,
      ];
      // Home's mark first, as its frame's batch came before the answer. The
      // line is kept off the console; the hygiene puts debugPrint back.
      debugPrint = (String? message, {int? wrapWidth}) {};
      const cached = Duration(milliseconds: 1200);
      timeline.markAt(StartupMarks.homeCached, cached);
      reportHomeCached(timeline);
      expect(lines(), isEmpty, reason: 'the age is not known yet');
      await _answer(
        tester,
        answer,
        4000,
        until: () => timeline.sinceProcessStart != null,
        elapsed: () => timeline.elapsed,
      );
      final since = timeline.sinceProcessStart!;
      expect(lines(), ['Home cached: +${(since + cached).inMilliseconds} ms']);
      container.dispose();
      await hygiene.restore(tester, sink: result.diagnostics!.logSink);
    },
  );
  testWidgets(
    "the failure screen speaks the device's language, in the theme of the device's class, and a TV has Retry focused",
    (tester) async {
      tester.platformDispatcher.localesTestValue = const [Locale('kn')];
      addTearDown(tester.platformDispatcher.clearLocalesTestValue);
      await tester.pumpWidget(
        StartupFailureApp(
          error: StateError('x'),
          onRetry: () {},
          facts: _tv1Gb,
        ),
      );
      await tester.pump();
      final kannada = lookupAppLocalizations(const Locale('kn'));
      expect(find.text(kannada.startupError), findsOneWidget);
      expect(find.text(kannada.retry), findsOneWidget);
      expect(
        tester.widget<MaterialApp>(find.byType(MaterialApp)).theme,
        same(NfTheme.build(device: DeviceClass.tv)),
      );
      // A TV shows focus from the first frame, with no key pressed yet.
      final modality = InputModality.of(
        tester.element(find.byType(StartupFailureView)),
      );
      expect([modality.television, modality.focusVisible], [true, true]);
      expectFocus('startup-retry');
    },
  );
  testWidgets('a device that is full is told so, and nothing is offered to be '
      'deleted', (tester) async {
    for (final (code, buttons) in [(28, 1), (13, 2)]) {
      await tester.pumpWidget(
        StartupFailureApp(
          key: ValueKey(code),
          error: FileSystemException('x', 'y', OSError('z', code)),
          onRetry: () {},
          resetSettings: () async {},
          facts: _phoneFacts,
        ),
      );
      await tester.pump();
      expect(find.byType(NfButton), findsNWidgets(buttons));
      expect(
        find.text("There's no room left on this device."),
        buttons == 1 ? findsOneWidget : findsNothing,
      );
    }
  }, skip: Platform.isWindows);
  // The W1 re-review: with the preferences failed, a warm link reached the
  // failure app's own Navigator, which had no route for it, threw, and was
  // recorded as a crash.
  testWidgets(
    'a link that reaches the failure screen is ignored: nothing is thrown or '
    'recorded, and the failure screen stays',
    (tester) async {
      var retries = 0;
      await tester.pumpWidget(
        StartupFailureApp(
          error: StateError('x'),
          onRetry: () => retries++,
          facts: _phoneFacts,
        ),
      );
      await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
        'flutter/navigation',
        const JSONMethodCodec().encodeMethodCall(
          const MethodCall('pushRouteInformation', {
            'location': 'skystreamapp://open/library',
            'state': null,
          }),
        ),
        (_) {},
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byType(StartupFailureView), findsOneWidget);
      expect(find.text(_l10n.startupError), findsOneWidget);
      await tester.tap(find.text('Retry'));
      expect(retries, 1, reason: 'Retry still works');
    },
  );
  // The W2 re-review: each link pushed one more failure page, so on a TV Back
  // seemed to do nothing as many times. The app takes a link before its
  // Navigator sees it.
  group('links while the failure screen shows', () {
    /// Sends [uri] as the embedding does, and answers whether an observer took
    /// it.
    Future<bool> link(WidgetTester tester, String uri) async {
      ByteData? reply;
      await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
        'flutter/navigation',
        const JSONMethodCodec().encodeMethodCall(
          MethodCall('pushRouteInformation', {'location': uri, 'state': null}),
        ),
        (data) => reply = data,
      );
      return const JSONMethodCodec().decodeEnvelope(reply!) as bool;
    }

    Widget failureApp() => StartupFailureApp(
      error: StateError('x'),
      onRetry: () {},
      facts: _phoneFacts,
    );

    testWidgets(
      'are taken and leave one failure page, so one Back leaves, and nothing '
      'is thrown or recorded',
      (tester) async {
        var leaves = 0;
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          (call) async {
            if (call.method == 'SystemNavigator.pop') leaves++;
            return null;
          },
        );
        addTearDown(
          () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
            SystemChannels.platform,
            null,
          ),
        );
        await tester.pumpWidget(failureApp());
        for (final uri in [
          'skystreamapp://open/library',
          'skystreamapp://open/search',
          'skystreamapp://open/home',
        ]) {
          expect(await link(tester, uri), isTrue, reason: 'taken');
        }
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.byType(StartupFailureView), findsOneWidget);
        expect(
          tester.state<NavigatorState>(find.byType(Navigator)).canPop(),
          isFalse,
          reason: 'one page',
        );
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(leaves, 1, reason: 'the first Back leaves the app');
      },
    );

    testWidgets('are no longer taken once the failure screen is gone', (
      tester,
    ) async {
      await tester.pumpWidget(failureApp());
      expect(await link(tester, 'skystreamapp://open/library'), isTrue);
      await tester.pumpWidget(const SizedBox());
      expect(
        await link(tester, 'skystreamapp://open/library'),
        isFalse,
        reason: 'no observer is left on the binding',
      );
    });
  });

  testWidgets(
    'a device language the app does not ship gives the failure screen in English',
    (tester) async {
      // Flutter's own last resort is the first supported locale, Arabic.
      tester.platformDispatcher.localesTestValue = const [Locale('xx')];
      addTearDown(tester.platformDispatcher.clearLocalesTestValue);
      await tester.pumpWidget(
        StartupFailureApp(
          error: StateError('x'),
          onRetry: () {},
          facts: _phoneFacts,
        ),
      );
      expect(find.text(_l10n.startupError), findsOneWidget);
    },
  );

  // Fix round 1: a support folder that fails (1G Ruling 35), a claim that lands
  // late, the window set-up bounded and caught, and the review's three
  // surviving mutants.

  testWidgets(
    'a support folder that does not answer gives the failure screen, with no diagnostics, and logs why',
    (tester) async {
      final hygiene = BootstrapHygiene.capture();
      final f = fakeDeps(
        supportFailures: 1,
        supportHangs: true,
        supportTimeout: const Duration(milliseconds: 50),
      );
      final result = await tester.runAsync(
        () => prepareBootstrap(f.deps).timeout(_hang),
      );
      expect(result!.root, isA<StartupFailureApp>());
      expect([result.overrides, result.diagnostics], [isEmpty, isNull]);
      expect((result.root as StartupFailureApp).facts, _fallbackPhone);
      // There is no sink yet: the line waits in the ring.
      expect(
        _errors(),
        contains('Start-up: the support folder did not answer in 50 ms'),
      );
      await tester.pumpWidget(result.root);
      expect(find.text(_l10n.startupError), findsOneWidget);
      await hygiene.restore(tester);
    },
  );
  testWidgets(
    'a support folder and preferences that take ten seconds each still start the app',
    (tester) async {
      final hygiene = BootstrapHygiene.capture();
      const slow = Duration(seconds: 10);
      final f = fakeDeps(supportDelay: slow, prefsDelay: slow);
      BootstrapResult? result;
      unawaited(prepareBootstrap(f.deps).then((made) => result = made));
      await tester.pump(slow);
      await settleRealIo(tester, () => f.order.contains('openPreferences'));
      await tester.pump(slow);
      await settleRealIo(tester, () => result != null);
      expect(result!.root, isA<ProviderScope>());
      await hygiene.restore(tester, sink: _sinkOf(result!.root));
    },
  );
  testWidgets(
    'a support folder that fails gives the failure screen, and logs why',
    (tester) async {
      final hygiene = BootstrapHygiene.capture();
      final f = fakeDeps(supportFailures: 1);
      final result = await tester.runAsync(() => prepareBootstrap(f.deps));
      expect(
        [result!.root, result.diagnostics],
        [isA<StartupFailureApp>(), isNull],
      );
      expect(
        _errors(),
        contains('Start-up: the support folder failed (StateError)'),
      );
      await hygiene.restore(tester);
    },
  );
  testWidgets(
    'on a desktop, Retry after the support folder failed takes the claim, keeps the window where it is, puts it as saved and watches the claim',
    (tester) async {
      final hygiene = BootstrapHygiene.capture();
      final window = _answerWindow(tester);
      final f = fakeDeps(
        supportFailures: 1,
        prefs: {'always_on_top': true, 'full_screen_mode': true},
      );
      final result = await tester.runAsync(() => prepareBootstrap(f.deps));
      // The failure screen's window, with no claim and nothing saved to read.
      expect(f.windows.single.claim, isNull);
      expect(f.windows.single.current(), (
        alwaysOnTop: false,
        fullScreenMode: false,
      ));
      expect(f.order, isNot(contains('claimSingleInstance')));
      await tester.pumpWidget(result!.root);
      await tester.tap(find.widgetWithText(NfButton, 'Retry'));
      // A tap while the start runs again is ignored.
      await tester.tap(find.widgetWithText(NfButton, 'Retry'));
      await settleRealIo(tester, () => f.runs.isNotEmpty);
      final root = f.runs.single;
      expect(root, isA<ProviderScope>());
      expect(f.order.where((call) => call == 'supportDirectory'), hasLength(2));
      expect(
        f.order.where((call) => call == 'claimSingleInstance'),
        hasLength(1),
      );
      // Set up once: a second set-up would size and centre it again.
      expect(f.windows, hasLength(1));
      // Put to what is saved, the player's flag first, and the claim watched.
      expect(fullScreenModeActive.value, isTrue);
      expect(
        window.calls,
        containsAll([
          isMethodCall('setAlwaysOnTop', arguments: {'isAlwaysOnTop': true}),
          isMethodCall('setFullScreen', arguments: {'isFullScreen': true}),
        ]),
      );
      expect(window.flagAt['setAlwaysOnTop'], isTrue);
      expect(f.claims.single.watches, 1);
      // The first set-up still reads through what it was handed, if it lands
      // late: by now it reads what the re-run restored, and does not undo it.
      expect(f.windows.single.current(), (
        alwaysOnTop: true,
        fullScreenMode: true,
      ));
      // And that root is what Restart mounts.
      await _restart(tester);
      expect(f.runs, [same(root), same(root)]);
      await hygiene.restore(tester, sink: _sinkOf(root));
    },
    variant: TargetPlatformVariant.only(TargetPlatform.linux),
  );
  testWidgets(
    'a Retry whose support folder fails again mounts a new failure screen, whose own Retry works',
    (tester) async {
      final hygiene = BootstrapHygiene.capture();
      final f = fakeDeps(supportFailures: 2);
      final result = await tester.runAsync(() => prepareBootstrap(f.deps));
      await tester.pumpWidget(result!.root);
      await tester.tap(find.widgetWithText(NfButton, 'Retry'));
      await settleRealIo(tester, () => f.runs.isNotEmpty);
      expect(f.runs.single, isA<StartupFailureApp>());
      await tester.pumpWidget(f.runs.single);
      await tester.tap(find.widgetWithText(NfButton, 'Retry'));
      await settleRealIo(tester, () => f.runs.length == 2);
      expect(f.runs.last, isA<ProviderScope>());
      expect(f.order.where((call) => call == 'supportDirectory'), hasLength(3));
      await hygiene.restore(tester, sink: _sinkOf(f.runs.last));
    },
  );
  testWidgets(
    "a Retry that succeeds writes the support folder's failure into app.log",
    (tester) async {
      final hygiene = BootstrapHygiene.capture();
      final f = fakeDeps(supportFailures: 1);
      final result = await tester.runAsync(() => prepareBootstrap(f.deps));
      await tester.pumpWidget(result!.root);
      await tester.tap(find.widgetWithText(NfButton, 'Retry'));
      await settleRealIo(tester, () => f.runs.isNotEmpty);
      final sink = _sinkOf(f.runs.single);
      // The sink the Retry attached replays the ring, the line among it.
      await tester.runAsync(sink.flushNow);
      expect(
        File('${f.dir.path}/diagnostics/app.log').readAsStringSync(),
        contains('Start-up: the support folder failed (StateError)'),
      );
      await hygiene.restore(tester, sink: sink);
    },
  );
  testWidgets(
    'a Retry whose claim is refused asks the instance that started meanwhile to come forward, and exits with code 0',
    (tester) async {
      final hygiene = BootstrapHygiene.capture();
      final f = fakeDeps(supportFailures: 1, claimRefused: true);
      final result = await tester.runAsync(() => prepareBootstrap(f.deps));
      await tester.pumpWidget(result!.root);
      await tester.tap(find.widgetWithText(NfButton, 'Retry'));
      await settleRealIo(tester, () => f.order.contains('exitProcess'));
      await tester.pump();
      // The fake exit throws, and the Retry reports what it could not finish.
      expect(
        tester.takeException(),
        isA<_Exited>().having((e) => e.code, 'code', 0),
      );
      expect(File('${f.dir.path}/focus.request').existsSync(), isTrue);
      expect(f.runs, isEmpty);
      await hygiene.restore(tester);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.linux),
  );
  testWidgets(
    'a claim that lands after its timeout is released when it lands, and the app runs unguarded with the warning',
    (tester) async {
      final hygiene = BootstrapHygiene.capture();
      final f = fakeDeps(
        claimDelay: const Duration(milliseconds: 200),
        diagnosticsTimeout: const Duration(milliseconds: 50),
      );
      final result = await tester.runAsync(() => prepareBootstrap(f.deps));
      expect(result!.root, isA<ProviderScope>());
      expect(
        _warnings(),
        contains('Start-up: the single-instance claim did not answer in 50 ms'),
      );
      expect(f.windows.single.claim, isNull);
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 400)),
      );
      // Kept, it would refuse every later launch with nothing watching.
      expect(f.claims.single.releases, 1);
      await hygiene.restore(tester, sink: result.diagnostics!.logSink);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.linux),
  );
  testWidgets('a claim that answers null after its timeout changes nothing', (
    tester,
  ) async {
    final hygiene = BootstrapHygiene.capture();
    final f = fakeDeps(
      claimDelay: const Duration(milliseconds: 200),
      claimRefused: true,
      diagnosticsTimeout: const Duration(milliseconds: 50),
    );
    final result = await tester.runAsync(() => prepareBootstrap(f.deps));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 400)),
    );
    expect(result!.root, isA<ProviderScope>());
    expect(f.order, isNot(contains('exitProcess')));
    expect(File('${f.dir.path}/focus.request').existsSync(), isFalse);
    await hygiene.restore(tester, sink: result.diagnostics!.logSink);
  }, variant: TargetPlatformVariant.only(TargetPlatform.linux));
  testWidgets('a claim that fails after its timeout raises nothing', (
    tester,
  ) async {
    final hygiene = BootstrapHygiene.capture();
    final f = fakeDeps(
      claimDelay: const Duration(milliseconds: 200),
      claimError: StateError('the lock failed late'),
      diagnosticsTimeout: const Duration(milliseconds: 50),
    );
    final result = await tester.runAsync(() => prepareBootstrap(f.deps));
    // An error nobody handled would fail the test here.
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 400)),
    );
    expect(result!.root, isA<ProviderScope>());
    expect(tester.takeException(), isNull);
    await hygiene.restore(tester, sink: result.diagnostics!.logSink);
  }, variant: TargetPlatformVariant.only(TargetPlatform.linux));
  testWidgets(
    'a window set-up that throws is logged, and start-up builds its root',
    (tester) async {
      final hygiene = BootstrapHygiene.capture();
      final f = fakeDeps(windowFails: true);
      final result = await tester.runAsync(
        () => prepareBootstrap(f.deps).timeout(_hang),
      );
      expect(result!.root, isA<ProviderScope>());
      expect(
        _warnings(),
        contains('Start-up: the window set-up failed (StateError)'),
      );
      final container = ProviderContainer(overrides: result.overrides);
      expect(
        container.read(startupTimelineProvider).order,
        contains(StartupMarks.runApp),
      );
      container.dispose();
      await hygiene.restore(tester, sink: result.diagnostics!.logSink);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.linux),
  );
  testWidgets(
    'a window set-up that never answers is let go after its bound, and start-up builds its root',
    (tester) async {
      final hygiene = BootstrapHygiene.capture();
      final f = fakeDeps(
        windowHangs: true,
        diagnosticsTimeout: const Duration(milliseconds: 50),
      );
      final result = await tester.runAsync(
        () => prepareBootstrap(f.deps).timeout(_hang),
      );
      expect(result!.root, isA<ProviderScope>());
      expect(
        _warnings(),
        contains('Start-up: the window set-up did not answer in 50 ms'),
      );
      final container = ProviderContainer(overrides: result.overrides);
      expect(
        container.read(startupTimelineProvider).order,
        contains(StartupMarks.runApp),
      );
      container.dispose();
      await hygiene.restore(tester, sink: result.diagnostics!.logSink);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.linux),
  );
  // The final review's M4: a set-up that throws never shows the window nor
  // starts the watch in its show callback.
  testWidgets(
    'a window set-up that throws still starts the watch of the claim',
    (tester) async {
      final hygiene = BootstrapHygiene.capture();
      final f = fakeDeps(windowFails: true);
      final result = await tester.runAsync(
        () => prepareBootstrap(f.deps).timeout(_hang),
      );
      expect(result!.root, isA<ProviderScope>());
      expect(f.claims.single.watches, 1);
      await hygiene.restore(tester, sink: result.diagnostics!.logSink);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.linux),
  );
  testWidgets(
    'on Windows a window set-up that throws shows the window itself, and the app runs on, watching its claim',
    (tester) async {
      final hygiene = BootstrapHygiene.capture();
      final window = _answerWindow(tester);
      final f = fakeDeps(windowFails: true);
      final result = await tester.runAsync(
        () => prepareBootstrap(f.deps).timeout(_hang),
      );
      expect(result!.root, isA<ProviderScope>());
      expect(
        window.calls.map((c) => c.method),
        containsAllInOrder(['show', 'focus']),
        reason: 'only the set-up shows the window on Windows',
      );
      expect(f.claims.single.watches, 1);
      expect(f.claims.single.releases, 0);
      expect(f.order, isNot(contains('exitProcess')));
      await hygiene.restore(tester, sink: result.diagnostics!.logSink);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.windows),
  );
  testWidgets(
    'on Windows a window set-up that throws, with a window that cannot be shown either, releases the claim, writes the log and exits with code 1',
    (tester) async {
      final hygiene = BootstrapHygiene.capture();
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(_windowChannel, (call) async {
        if (call.method == 'show') {
          throw PlatformException(code: 'no-window', message: 'gone');
        }
        return call.method.startsWith('is') ? false : null;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(_windowChannel, null),
      );
      final f = fakeDeps(windowFails: true);
      final exited = await tester.runAsync(() async {
        try {
          await prepareBootstrap(f.deps).timeout(_hang);
          return null;
        } on _Exited catch (e) {
          return e.code;
        }
      });
      expect(exited, 1);
      expect(f.claims.single.releases, 1, reason: 'the next launch may claim');
      expect(
        File('${f.dir.path}/diagnostics/app.log').readAsStringSync(),
        contains('Start-up: the window cannot be shown (PlatformException)'),
        reason: 'the log was written before the exit',
      );
      await hygiene.restore(tester);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.windows),
  );

  testWidgets(
    'on Windows a window set-up that throws, with a window that does not answer either, runs on with a warning',
    (tester) async {
      final hygiene = BootstrapHygiene.capture();
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(_windowChannel, (call) {
        if (call.method == 'show') return Completer<Object?>().future;
        return Future.value(call.method.startsWith('is') ? false : null);
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(_windowChannel, null),
      );
      final f = fakeDeps(
        windowFails: true,
        diagnosticsTimeout: const Duration(milliseconds: 50),
      );
      final result = await tester.runAsync(
        () => prepareBootstrap(f.deps).timeout(_hang),
      );
      expect(result!.root, isA<ProviderScope>());
      expect(f.order, isNot(contains('exitProcess')));
      expect(f.claims.single.releases, 0);
      expect(
        _warnings(),
        contains('Start-up: the window did not show in 50 ms'),
      );
      await hygiene.restore(tester, sink: result.diagnostics!.logSink);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.windows),
  );
  testWidgets(
    "on Windows a failure screen's window set-up that throws shows the window itself too",
    (tester) async {
      final hygiene = BootstrapHygiene.capture();
      final window = _answerWindow(tester);
      final f = fakeDeps(supportFailures: 1, windowFails: true);
      final result = await tester.runAsync(
        () => prepareBootstrap(f.deps).timeout(_hang),
      );
      expect(result!.root, isA<StartupFailureApp>());
      expect(
        window.calls.map((c) => c.method),
        containsAllInOrder(['show', 'focus']),
      );
      await hygiene.restore(tester);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.windows),
  );

  // Backlog g36: the focus request on the second-launch path has its seam.
  testWidgets(
    'a second launch whose request to come forward never answers still exits with code 0, after the bound',
    (tester) async {
      final hygiene = BootstrapHygiene.capture();
      final f = fakeDeps(
        claimRefused: true,
        requestFocusHangs: true,
        diagnosticsTimeout: const Duration(milliseconds: 50),
      );
      final exited = await tester.runAsync(() async {
        try {
          await prepareBootstrap(f.deps).timeout(_hang);
          return null;
        } on _Exited catch (e) {
          return e.code;
        }
      });
      expect(exited, 0);
      expect(f.order, containsAllInOrder(['requestFocus', 'exitProcess']));
      expect(
        _warnings(),
        contains(
          'Start-up: the running instance was not asked to come forward '
          '(TimeoutException)',
        ),
      );
      await hygiene.restore(tester);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.linux),
  );

  // Backlog g38: a Retry after an error that came once error capture was in
  // goes on from there, as the preferences' Retry does (1G Ruling 10).
  testWidgets(
    'a Retry that fails after error capture is installed: the next Retry goes on from there, installs nothing again and counts the launch once',
    (tester) async {
      final hygiene = BootstrapHygiene.capture();
      final f = fakeDeps(supportFailures: 1, appFailures: 1);
      final result = await tester.runAsync(() => prepareBootstrap(f.deps));
      await tester.pumpWidget(result!.root);
      await tester.tap(find.widgetWithText(NfButton, 'Retry'));
      await settleRealIo(tester, () => f.order.contains('app'));
      await tester.pump();
      // The Retry reports what it could not finish, through the capture.
      expect(tester.takeException(), isA<StateError>());
      expect(f.runs, isEmpty);
      await tester.tap(find.widgetWithText(NfButton, 'Retry'));
      await settleRealIo(tester, () => f.runs.isNotEmpty);
      expect(f.runs.single, isA<ProviderScope>());
      int asks(String call) => f.order.where((c) => c == call).length;
      expect(asks('supportDirectory'), 2, reason: 'the failure, and Retry');
      expect([asks('newSafeStart'), asks('newMarker')], [1, 1]);
      expect(asks('openPreferences'), 2, reason: 'read again, as Ruling 10');
      expect(asks('app'), 2);
      expect(
        File('${f.dir.path}/diagnostics/startup_attempts')
            .readAsStringSync()
            .trim(),
        '1',
        reason: 'the launch is counted once',
      );
      await hygiene.restore(tester, sink: _sinkOf(f.runs.single));
    },
  );

  testWidgets(
    'a Retry that fails between error capture and its reads: the next Retry takes no second support folder, claim or capture',
    (tester) async {
      final hygiene = BootstrapHygiene.capture();
      final f = fakeDeps(supportFailures: 1, safeStartFailures: 1);
      final result = await tester.runAsync(() => prepareBootstrap(f.deps));
      await tester.pumpWidget(result!.root);
      await tester.tap(find.widgetWithText(NfButton, 'Retry'));
      await settleRealIo(tester, () => f.order.contains('newSafeStart'));
      await tester.pump();
      expect(tester.takeException(), isA<StateError>());
      await tester.tap(find.widgetWithText(NfButton, 'Retry'));
      await settleRealIo(tester, () => f.runs.isNotEmpty);
      expect(f.runs.single, isA<ProviderScope>());
      int asks(String call) => f.order.where((c) => c == call).length;
      expect(asks('supportDirectory'), 2, reason: 'the failure, and Retry');
      expect(asks('newSafeStart'), 2, reason: 'the one that threw, and one');
      expect(
        File('${f.dir.path}/diagnostics/startup_attempts')
            .readAsStringSync()
            .trim(),
        '1',
      );
      await hygiene.restore(tester, sink: _sinkOf(f.runs.single));
    },
    variant: TargetPlatformVariant.only(TargetPlatform.linux),
  );

  // The final review's M1: a fresh install never shows the migration screen.
  group('the look for v2 data', () {
    /// The first phase of the root that [make]'s deps start, with [before]
    /// run on the folder first. The hygiene is taken before the deps are
    /// made, since they silence the log's printing.
    Future<(StartupPhase, FakeDeps, List<String>)> firstPhase(
      WidgetTester tester,
      FakeDeps Function() make, {
      void Function(FakeDeps f)? before,
    }) async {
      final hygiene = BootstrapHygiene.capture();
      final f = make();
      before?.call(f);
      final result = await tester.runAsync(() => prepareBootstrap(f.deps));
      final container = ProviderContainer(overrides: result!.overrides);
      final phase = container.read(appStartupProvider);
      container.dispose();
      final warnings = _warnings();
      await hygiene.restore(tester, sink: result.diagnostics!.logSink);
      return (phase, f, warnings);
    }

    testWidgets(
      'a launch whose import has not run, with none of v2\'s files, starts ready',
      (tester) async {
        final (phase, f, _) = await firstPhase(
          tester,
          () => fakeDeps(v2Data: null), // the real look, in the empty folder
        );
        expect(phase, isA<StartupReady>());
        expect(f.order, contains('hasV2Data'));
      },
    );
    testWidgets('with one of v2\'s boxes there, it starts migrating', (
      tester,
    ) async {
      final (phase, _, _) = await firstPhase(
        tester,
        () => fakeDeps(v2Data: null),
        before: (f) =>
            File('${f.dir.path}/library_box.hive').writeAsBytesSync([0]),
      );
      expect(phase, isA<StartupMigrating>());
    });
    testWidgets('a look that fails counts as v2 data, and is logged', (
      tester,
    ) async {
      final (phase, _, warnings) = await firstPhase(
        tester,
        () => fakeDeps(v2DataFails: true),
      );
      expect(phase, isA<StartupMigrating>());
      expect(
        warnings,
        contains(
          'Start-up: the look for v2 data failed (StateError); importing as '
          'before',
        ),
      );
    });
    testWidgets('a look that does not answer counts as v2 data, after the '
        'bound', (tester) async {
      final (phase, _, warnings) = await firstPhase(
        tester,
        () => fakeDeps(
          v2DataHangs: true,
          diagnosticsTimeout: const Duration(milliseconds: 50),
        ),
      );
      expect(phase, isA<StartupMigrating>());
      expect(
        warnings,
        contains(
          'Start-up: the look for v2 data did not answer in 50 ms; importing '
          'as before',
        ),
      );
    });
    testWidgets('a launch whose import is done does not look', (tester) async {
      final (phase, f, _) = await firstPhase(
        tester,
        () => fakeDeps(prefs: {'v2_import_version': 1}),
      );
      expect(phase, isA<StartupReady>());
      expect(f.order, isNot(contains('hasV2Data')));
    });
  });

  testWidgets(
    'on Windows and Linux the failure screen has the window\'s buttons',
    (tester) async {
      _answerWindow(tester);
      await tester.pumpWidget(
        StartupFailureApp(
          error: StateError('x'),
          onRetry: () {},
          facts: _fallbackPhone,
        ),
      );
      expect(
        find.byKey(DesktopTitleBar.keyOf(WindowButton.close)),
        findsOneWidget,
      );
    },
    variant: TargetPlatformVariant.only(TargetPlatform.linux),
  );
  testWidgets(
    'bootstrap mounts its root through deps.run, and makes the same root the restart target',
    (tester) async {
      final hygiene = BootstrapHygiene.capture();
      final f = fakeDeps();
      await tester.runAsync(() => bootstrap(f.deps));
      final root = f.runs.single;
      expect(root, isA<ProviderScope>());
      // The error panel's Restart mounts the same root again.
      await _restart(tester);
      expect(f.runs, [same(root), same(root)]);
      // The hygiene puts back the process-wide restart function.
      await hygiene.restore(tester, sink: _sinkOf(root));
    },
  );

  // The whole-phase review's Minor 4: Restart mounts the launch's root again,
  // whose new router read the platform's initial route again.
  testWidgets(
    'a Restart after a cold link opens the saved home tab, not the link again',
    (tester) async {
      tester.platformDispatcher.defaultRouteNameTestValue =
          'skystreamapp://open/library';
      addTearDown(tester.platformDispatcher.clearDefaultRouteNameTestValue);
      final hygiene = BootstrapHygiene.capture();
      final result = await tester.runAsync(
        () => prepareBootstrap(
          fakeDeps(prefs: {'default_home_screen': '/settings'}).deps,
        ),
      );
      String startOf(ProviderContainer container) => container
          .read(appRouterProvider)
          .routeInformationProvider
          .value
          .uri
          .path;
      // The launch's root, and the same root mounted again by Restart: each
      // mount is a new container over the same overrides.
      final first = ProviderContainer(overrides: result!.overrides);
      expect(startOf(first), '/library', reason: 'the cold link');
      first.dispose();
      final restarted = ProviderContainer(overrides: result.overrides);
      expect(startOf(restarted), '/settings', reason: 'the saved home tab');
      restarted.dispose();
      await hygiene.restore(tester, sink: result.diagnostics!.logSink);
    },
  );
  testWidgets(
    'a Restart mounts the root again once the database it let go has closed, '
    'or after the bound',
    (tester) async {
      final hygiene = BootstrapHygiene.capture();
      final f = fakeDeps(diagnosticsTimeout: const Duration(seconds: 1));
      await tester.runAsync(() => bootstrap(f.deps));
      final root = f.runs.single as ProviderScope;
      final container = ProviderContainer(overrides: root.overrides);
      final closes = container.read(databaseClosesProvider);
      container.dispose();
      // A close that the old root's database is still running.
      final closing = Completer<void>();
      closes.add(closing.future);
      await _restart(tester);
      await tester.pump(const Duration(milliseconds: 500));
      expect(f.runs, hasLength(1), reason: 'the close is waited for');
      closing.complete();
      await tester.pump();
      expect(f.runs, [same(root), same(root)]);
      // One that never ends holds the Restart for the bound, no longer.
      closes.add(Completer<void>().future);
      await _restart(tester);
      await tester.pump(const Duration(milliseconds: 900));
      expect(f.runs, hasLength(2));
      await tester.pump(const Duration(milliseconds: 150));
      expect(f.runs, hasLength(3));
      await hygiene.restore(tester, sink: _sinkOf(root));
    },
  );

  // Plan 6F, Task 6F-8b. What is cleared is test/app/storage/'s.
  group('Reset Data', () {
    testWidgets(
      'takes the app down, says so in the language that was read, and '
      'brings the same root back once it is done',
      (tester) async {
        final hygiene = BootstrapHygiene.capture();
        final (f, app) = await _started(tester, {
          'default_home_screen': '/settings',
          PrefKeys.language.name: 'hi',
        });
        final reset = app.read(appResetProvider);
        final closing = Completer<void>();
        app.read(databaseClosesProvider).add(closing.future);
        app.dispose();
        unawaited(reset.clearData(const Locale('hi')));
        await tester.pump(Duration.zero);
        await tester.pump(const Duration(milliseconds: 500));
        final hindi = lookupAppLocalizations(const Locale('hi'));
        expect(find.text(hindi.settingsResetClearing), findsOneWidget);
        expect(await tester.binding.handlePopRoute(), isTrue);
        await tester.pump(const Duration(seconds: 5));
        expect(find.text(hindi.settingsResetClearing), findsOneWidget);
        expect(f.runs, hasLength(1), reason: 'the old root has not ended yet');

        closing.complete();
        await settleRealIo(tester, () => f.runs.length == 2);
        expect(f.runs.last, same(f.runs.first));
        final next = ProviderContainer(
          overrides: (f.runs.last as ProviderScope).overrides,
        );
        expect(next.read(appResetProvider).take(), isNotNull);
        expect(
          next.read(appRouterProvider).routeInformationProvider.value.uri.path,
          '/home',
          reason: 'the first tab is the one of a fresh install',
        );
        expect(next.read(preferencesProvider).peek(PrefKeys.language), isNull);
        next.dispose();
        await hygiene.restore(tester, sink: _sinkOf(f.runs.first));
      },
    );

    testWidgets('that cannot begin brings the app back as it was', (
      tester,
    ) async {
      final hygiene = BootstrapHygiene.capture();
      final (f, app) = await _started(tester, {
        'default_home_screen': '/settings',
      });
      final reset = app.read(appResetProvider);
      app.read(databaseClosesProvider).add(Completer<void>().future);
      app.dispose();
      unawaited(reset.clearData(const Locale('en')));
      await tester.pump(Duration.zero);
      await tester.pump(const Duration(seconds: 24));
      expect(f.runs, hasLength(1));
      await tester.pump(const Duration(seconds: 2));
      expect(f.runs, hasLength(2));
      expect(reset.take(), ResetOutcome.refused);
      final next = ProviderContainer(
        overrides: (f.runs.last as ProviderScope).overrides,
      );
      expect(
        next.read(preferencesProvider).peekRaw('default_home_screen'),
        '/settings',
      );
      next.dispose();
      await hygiene.restore(tester, sink: _sinkOf(f.runs.first));
    });

    testWidgets('is the first profile again afterwards, or whoever it was when '
        'nothing was changed', (tester) async {
      final hygiene = BootstrapHygiene.capture();
      final maya = '1' * 32;
      final (f, app) = await _started(tester, {
        PrefKeys.openProfile.name: maya,
      });
      final reset = app.read(appResetProvider);
      final choice = app.read(profileChoiceProvider)..make(maya);
      final hangs = Completer<void>();
      app.read(databaseClosesProvider).add(hangs.future);
      app.dispose();
      unawaited(reset.clearData(const Locale('en')));
      await tester.pump(Duration.zero);
      await tester.pump(const Duration(seconds: 26));
      expect(reset.take(), ResetOutcome.refused);
      expect(choice.isMade(maya), isTrue);

      hangs.complete();
      await tester.pump(const Duration(seconds: 1));
      final runs = f.runs.length;
      unawaited(reset.clearData(const Locale('en')));
      await tester.pump(Duration.zero);
      await settleRealIo(tester, () => f.runs.length > runs);
      final next = ProviderContainer(
        overrides: (f.runs.last as ProviderScope).overrides,
      );
      expect(next.read(openProfileIdProvider), Profile.firstId);
      expect(choice.isMade(Profile.firstId), isFalse);
      expect(
        next.read(devicePreferencesProvider).peek(PrefKeys.openProfile),
        isNull,
      );
      next.dispose();
      await hygiene.restore(tester, sink: _sinkOf(f.runs.first));
    });

    testWidgets(
      'takes back what start-up had put into effect: Stay on Top and the '
      'QoE log',
      (tester) async {
        final hygiene = BootstrapHygiene.capture();
        final window = _answerWindow(tester);
        final (f, app) = await _started(tester, {
          PrefKeys.alwaysOnTop.name: true,
          PrefKeys.devQoeLog.name: true,
        });
        expect(QoeLog.writeToAppLog, isTrue);
        final reset = app.read(appResetProvider);
        app.dispose();
        window.calls.clear();
        unawaited(reset.clearData(const Locale('en')));
        await tester.pump(Duration.zero);
        await settleRealIo(tester, () => f.runs.length == 2);
        expect(QoeLog.writeToAppLog, isFalse);
        final onTop = window.calls.lastWhere(
          (call) => call.method == 'setAlwaysOnTop',
        );
        expect((onTop.arguments as Map)['isAlwaysOnTop'], isFalse);
        await hygiene.restore(tester, sink: _sinkOf(f.runs.first));
      },
      variant: TargetPlatformVariant.only(TargetPlatform.linux),
    );
  });

  group('another profile (batch 1, part 0)', () {
    final maya = '1' * 32;

    ProviderContainer rootOf(Widget root) {
      final container = ProviderContainer(
        overrides: (root as ProviderScope).overrides,
      );
      addTearDown(container.dispose);
      return container;
    }

    testWidgets('comes over its own settings once the old root has ended, with '
        'the empty ground between them', (tester) async {
      final hygiene = BootstrapHygiene.capture();
      const audio = PrefKeys.playerAudioLanguage;
      const films = MethodChannel('dev.akash.skyplayer/disk_cache');
      final asked = <String>[];
      final messenger = tester.binding.defaultBinaryMessenger
        ..setMockMethodCallHandler(films, (call) async {
          asked.add(call.method);
          return null;
        });
      addTearDown(() => messenger.setMockMethodCallHandler(films, null));
      final (f, app) = await _started(tester, {
        audio.name: 'en',
        ProfileNames.own(maya, audio.name): 'hi',
      });
      expect(app.read(preferencesProvider).peek(audio), 'en');
      final closing = Completer<void>();
      app.read(databaseClosesProvider).add(closing.future);
      final opens = app.read(profileSwitchProvider);
      app.dispose();
      unawaited(opens(maya));
      await tester.pump(Duration.zero);
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.byType(StillView), findsOneWidget);
      expect(f.runs, hasLength(1), reason: 'the old root has not ended yet');
      expect(asked, isEmpty);

      closing.complete();
      await settleRealIo(tester, () => f.runs.length == 2);
      expect(asked, ['forget'], reason: "one person's film is not another's");
      expect(f.runs.last, same(f.runs.first));
      final next = rootOf(f.runs.last);
      expect(next.read(openProfileIdProvider), maya);
      expect(next.read(preferencesProvider).peek(audio), 'hi');
      expect(next.read(profileChoiceProvider).isMade(maya), isTrue);
      expect(next.read(appStartupProvider), isA<StartupReady>());
      expect(
        next.read(devicePreferencesProvider).peek(PrefKeys.openProfile),
        maya,
      );
      await hygiene.restore(tester, sink: _sinkOf(f.runs.first));
    });

    testWidgets('what is to be done in between runs while nothing of the app '
        'does, and who is there is kept only after it', (tester) async {
      final hygiene = BootstrapHygiene.capture();
      final (f, app) = await _started(tester, {
        PrefKeys.openProfile.name: maya,
      });
      final leaves = app.read(profileSwitchProvider);
      app.dispose();
      final seen = <Object?>[];
      unawaited(
        leaves(
          Profile.firstId,
          asks: true,
          work: (providers) async => seen.addAll([
            f.runs.length,
            providers.read(openProfileIdProvider),
            providers
                .read(devicePreferencesProvider)
                .peek(PrefKeys.openProfile),
          ]),
        ),
      );
      await tester.pump(Duration.zero);
      await settleRealIo(tester, () => f.runs.length == 2);
      expect(seen, [1, Profile.firstId, maya]);
      final next = rootOf(f.runs.last);
      expect(
        next.read(devicePreferencesProvider).peek(PrefKeys.openProfile),
        Profile.firstId,
      );
      expect(
        next.read(profileChoiceProvider).isMade(Profile.firstId),
        isFalse,
        reason: 'they may have a PIN',
      );
      await hygiene.restore(tester, sink: _sinkOf(f.runs.first));
    });

    for (final (name, isChosen, start) in [
      ('before anybody was there: it opens for whoever is chosen', false, true),
      ('and has been opened: not once more', true, false),
    ]) {
      testWidgets('the link that opened the app, $name', (tester) async {
        tester.platformDispatcher.defaultRouteNameTestValue =
            'skystreamapp://open/library';
        addTearDown(tester.platformDispatcher.clearDefaultRouteNameTestValue);
        final hygiene = BootstrapHygiene.capture();
        final (f, app) = await _started(tester, {
          PrefKeys.openProfile.name: Profile.firstId,
        });
        if (isChosen) app.read(profileChoiceProvider).make(Profile.firstId);
        app.read(appRouterProvider);
        final opens = app.read(profileSwitchProvider);
        app.dispose();
        unawaited(opens(maya));
        await tester.pump(Duration.zero);
        await settleRealIo(tester, () => f.runs.length == 2);
        final next = rootOf(f.runs.last);
        expect(
          next.read(appRouterProvider).routeInformationProvider.value.uri.path,
          start ? '/library' : '/home',
        );
        await hygiene.restore(tester, sink: _sinkOf(f.runs.first));
      });
    }

    testWidgets('a link that comes between two roots waits for the second', (
      tester,
    ) async {
      final hygiene = BootstrapHygiene.capture();
      final (f, app) = await _started(tester, const {});
      final closing = Completer<void>();
      app.read(databaseClosesProvider).add(closing.future);
      final opens = app.read(profileSwitchProvider);
      app.dispose();
      unawaited(opens(maya));
      await tester.pump(Duration.zero);
      await tester.pump(const Duration(milliseconds: 100));
      await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
        'flutter/navigation',
        const JSONMethodCodec().encodeMethodCall(
          const MethodCall('pushRouteInformation', {
            'location': 'skystreamapp://open/library',
            'state': null,
          }),
        ),
        (_) {},
      );
      closing.complete();
      await settleRealIo(tester, () => f.runs.length == 2);
      final held = rootOf(f.runs.last).read(coldLinkProvider).takeHeld();
      expect(held?.uri.path, '/library');
      await hygiene.restore(tester, sink: _sinkOf(f.runs.first));
    });
  });

  // `lib/` holds one language beside English, read from its file.
  group("the texts of the app's language", () {
    const hindi = Locale('hi');
    const arabic = Locale('ar');
    late List<String> read;

    /// The files as the app reads them, not at once, in place of the tests' own
    /// reader. [broken] ones have nothing in them.
    void readLikeTheApp({FakeDeps? f, bool broken = false}) {
      final before = debugReadTexts;
      read = [];
      keepTexts(const Locale('en'));
      debugReadTexts = (key) async {
        read.add(key.split('/').last);
        await Future<void>.value();
        f?.order.add('texts');
        return broken
            ? ByteData(0)
            : ByteData.sublistView(File(key).readAsBytesSync());
      };
      addTearDown(() => debugReadTexts = before);
    }

    void speaks(WidgetTester tester, List<Locale> device) {
      tester.platformDispatcher.localesTestValue = device;
      addTearDown(tester.platformDispatcher.clearLocalesTestValue);
    }

    /// The language that the root's first frame has, from the texts that are
    /// in memory then.
    String firstWords(ProviderContainer root) =>
        textsIn(root.read(appLocaleProvider)).languageName;

    for (final (name, saved, device, file) in [
      ('one that was saved', 'hi', const Locale('ar', 'EG'), 'hi.json'),
      ("the device's", null, const Locale('ar', 'EG'), 'ar.json'),
    ]) {
      testWidgets('are there before the root is mounted: $name', (
        tester,
      ) async {
        final hygiene = BootstrapHygiene.capture();
        speaks(tester, [device]);
        final f = fakeDeps(prefs: {PrefKeys.language.name: ?saved});
        readLikeTheApp(f: f);
        await tester.runAsync(() => bootstrap(f.deps));
        expect(
          f.order.where(const {'openPreferences', 'texts', 'run'}.contains),
          ['openPreferences', 'texts', 'run'],
        );
        expect(read, [file]);
        final root = ProviderContainer(
          overrides: (f.runs.single as ProviderScope).overrides,
        );
        expect(
          firstWords(root),
          lookupAppLocalizations(saved == null ? arabic : hindi).languageName,
        );
        root.dispose();
        await hygiene.restore(tester, sink: _sinkOf(f.runs.single));
      });
    }

    testWidgets('are English where the file is broken, and the app starts', (
      tester,
    ) async {
      final hygiene = BootstrapHygiene.capture();
      final f = fakeDeps(prefs: {PrefKeys.language.name: 'hi'});
      readLikeTheApp(broken: true);
      await tester.runAsync(() => bootstrap(f.deps));
      final root = ProviderContainer(
        overrides: (f.runs.single as ProviderScope).overrides,
      );
      // Its language is tried once more as the app asks for it.
      await tester.runAsync(() async {
        expect(firstWords(root), 'English');
        await Future<void>.delayed(const Duration(milliseconds: 20));
        expect(firstWords(root), 'English');
      });
      expect(read, ['hi.json', 'hi.json']);
      root.dispose();
      await hygiene.restore(tester, sink: _sinkOf(f.runs.single));
    });

    testWidgets('are waited for no longer than the other reads, and are spoken '
        'as soon as they are there', (tester) async {
      final hygiene = BootstrapHygiene.capture();
      final f = fakeDeps(prefs: {PrefKeys.language.name: 'hi'});
      readLikeTheApp();
      final file = Completer<ByteData>();
      debugReadTexts = (_) => file.future;
      await tester.runAsync(() => bootstrap(f.deps));
      final root = ProviderContainer(
        overrides: (f.runs.single as ProviderScope).overrides,
      );
      expect(firstWords(root), 'English');
      file.complete(
        ByteData.sublistView(
          File('lib/l10n/generated/texts/hi.json').readAsBytesSync(),
        ),
      );
      await tester.runAsync(pumpEventQueue);
      await tester.pump();
      expect(firstWords(root), lookupAppLocalizations(hindi).languageName);
      root.dispose();
      await hygiene.restore(tester, sink: _sinkOf(f.runs.single));
    });

    testWidgets(
      'are the same for whoever comes next: nothing is read anew, not '
      'even for the empty ground',
      (tester) async {
        final hygiene = BootstrapHygiene.capture();
        final maya = '1' * 32;
        speaks(tester, const [Locale('kn')]);
        readLikeTheApp();
        final (f, app) = await _started(tester, {
          PrefKeys.language.name: 'hi',
          PrefKeys.openProfile.name: Profile.firstId,
        });
        final opens = app.read(profileSwitchProvider);
        app.dispose();
        unawaited(opens(maya));
        await tester.pump(Duration.zero);
        await tester.pump(const Duration(milliseconds: 100));
        expect(find.byType(StillView), findsOneWidget);
        await settleRealIo(tester, () => f.runs.length == 2);
        final next = ProviderContainer(
          overrides: (f.runs.last as ProviderScope).overrides,
        );
        expect(next.read(openProfileIdProvider), maya);
        expect(firstWords(next), lookupAppLocalizations(hindi).languageName);
        expect(read, ['hi.json']);
        next.dispose();
        await hygiene.restore(tester, sink: _sinkOf(f.runs.first));
      },
    );

    testWidgets("are the device's after a reset, which nobody has chosen", (
      tester,
    ) async {
      final hygiene = BootstrapHygiene.capture();
      speaks(tester, const [arabic]);
      readLikeTheApp();
      final (f, app) = await _started(tester, {PrefKeys.language.name: 'hi'});
      final reset = app.read(appResetProvider);
      app.dispose();
      unawaited(reset.clearData(hindi));
      await tester.pump(Duration.zero);
      await tester.pump(const Duration(milliseconds: 500));
      expect(
        find.text(lookupAppLocalizations(hindi).settingsResetClearing),
        findsOneWidget,
      );
      await settleRealIo(tester, () => f.runs.length == 2);
      expect(read, ['hi.json', 'ar.json']);
      final next = ProviderContainer(
        overrides: (f.runs.last as ProviderScope).overrides,
      );
      expect(firstWords(next), lookupAppLocalizations(arabic).languageName);
      next.dispose();
      await hygiene.restore(tester, sink: _sinkOf(f.runs.first));
    });

    for (final (name, make) in [
      ('settings that do not open', () => fakeDeps(prefsFail: true)),
      ('a folder that is not there', () => fakeDeps(supportFailures: 1)),
    ]) {
      testWidgets("are there for the page that says it, in the device's "
          'language: $name', (tester) async {
        final hygiene = BootstrapHygiene.capture();
        speaks(tester, const [hindi]);
        final f = make();
        readLikeTheApp(f: f);
        final result = await tester.runAsync(() => prepareBootstrap(f.deps));
        expect(f.order, contains('texts'));
        await tester.pumpWidget(result!.root);
        expect(
          find.text(lookupAppLocalizations(hindi).startupError),
          findsOneWidget,
        );
        await tester.pumpWidget(const SizedBox());
        await hygiene.restore(tester, sink: result.diagnostics?.logSink);
      });
    }

    testWidgets('hold back a page that comes without them, and no frame of it '
        'is in English', (tester) async {
      speaks(tester, const [arabic]);
      readLikeTheApp();
      final file = Completer<ByteData>();
      debugReadTexts = (_) => file.future;
      await tester.pumpWidget(
        StartupFailureApp(
          error: StateError('x'),
          onRetry: () {},
          facts: _phoneFacts,
        ),
      );
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(Text), findsNothing);
      file.complete(
        ByteData.sublistView(
          File('lib/l10n/generated/texts/ar.json').readAsBytesSync(),
        ),
      );
      await tester.pump();
      await tester.pump();
      expect(
        find.text(lookupAppLocalizations(arabic).startupError),
        findsOneWidget,
      );
    });
  });

  group('an app that has started itself again', () {
    final windows = TargetPlatformVariant.only(TargetPlatform.windows);
    final page = Uri.parse('/library');
    const window = (
      stand: (frame: null, maximized: true, fullscreen: false),
      isMinimized: false,
    );

    /// What the one before left, in the folder of [f].
    Future<void> leave(FakeDeps f, {String? profile}) =>
        ComeBack(page: page, profile: profile, window: window).leaveIn(f.dir);

    ProviderContainer rootOf(BootstrapResult result) {
      final root = ProviderContainer(overrides: result.overrides);
      addTearDown(root.dispose);
      return root;
    }

    testWidgets('waits for the one before it and goes on at its place', (
      tester,
    ) async {
      final hygiene = BootstrapHygiene.capture();
      final f = fakeDeps(
        startedAgain: true,
        claimsRefusedFirst: 2,
        // Shorter than the wait: the claim has more time than any other start's.
        diagnosticsTimeout: const Duration(milliseconds: 150),
      );
      final result = (await tester.runAsync(() async {
        await leave(f);
        return prepareBootstrap(f.deps);
      }))!;
      expect(f.order.where((it) => it == 'claimSingleInstance'), hasLength(3));
      expect(f.order, isNot(contains('exitProcess')));
      expect(f.windows.single.claim, same(f.claims.single));
      expect(f.putBack, isEmpty, reason: 'the set-up says when it shows');
      expect(await f.windows.single.show!(), window.isMinimized);
      expect(f.putBack, [window]);
      expect(rootOf(result).read(coldLinkProvider).takeHeld()?.uri, page);
      expect(File(p.join(f.dir.path, kComeBackFile)).existsSync(), isFalse);
      await hygiene.restore(tester, sink: result.diagnostics!.logSink);
    }, variant: windows);

    testWidgets('is neither a crash nor a failed start', (tester) async {
      final hygiene = BootstrapHygiene.capture();
      for (final startedAgain in [false, true]) {
        final f = fakeDeps(startedAgain: startedAgain);
        final diagnostics = Directory(p.join(f.dir.path, 'diagnostics'))
          ..createSync();
        // The one before had not finished starting, and could disarm nothing.
        File(p.join(diagnostics.path, 'startup_attempts'))
            .writeAsStringSync('1');
        File(p.join(diagnostics.path, 'unclean_exit.marker')).createSync();
        final result = await tester.runAsync(() => prepareBootstrap(f.deps));
        final now = result!.diagnostics!;
        expect(now.decision.failedStarts, startedAgain ? 0 : 1);
        expect(await tester.runAsync(now.marker.wasLeftArmed), !startedAgain);
        await hygiene.restore(tester, sink: now.logSink);
      }
    }, variant: windows);

    testWidgets('asks nobody again who they are, and shows a page only to who '
        'was there', (tester) async {
      final hygiene = BootstrapHygiene.capture();
      for (final (before, isKnown) in [
        ('second', true),
        // Nobody had said yet who they were.
        (null, false),
        ('gone', false),
      ]) {
        final f = fakeDeps(
          startedAgain: true,
          prefs: {PrefKeys.openProfile.name: 'second'},
        );
        final result = (await tester.runAsync(() async {
          await leave(f, profile: before);
          return prepareBootstrap(f.deps);
        }))!;
        final root = rootOf(result);
        expect(
          root.read(profileChoiceProvider).isMade('second'),
          isKnown,
          reason: '$before',
        );
        expect(
          root.read(coldLinkProvider).takeHeld()?.uri,
          isKnown ? page : null,
        );
        await hygiene.restore(tester, sink: result.diagnostics!.logSink);
      }
    }, variant: windows);

    testWidgets('comes up as ever where nothing was left', (tester) async {
      final hygiene = BootstrapHygiene.capture();
      final f = fakeDeps(startedAgain: true);
      final result = (await tester.runAsync(() => prepareBootstrap(f.deps)))!;
      expect(f.windows.map((it) => it.show), everyElement(isNull));
      expect(rootOf(result).read(coldLinkProvider).takeHeld(), isNull);
      await hygiene.restore(tester, sink: result.diagnostics!.logSink);
    }, variant: windows);

    testWidgets('is on Windows alone, and one that somebody starts takes '
        'nothing up', (tester) async {
      final hygiene = BootstrapHygiene.capture();
      final onWindows = defaultTargetPlatform == TargetPlatform.windows;
      final f = fakeDeps(startedAgain: !onWindows);
      final result = (await tester.runAsync(() async {
        await leave(f);
        return prepareBootstrap(f.deps);
      }))!;
      expect(f.order.contains('wasStartedAgain'), onWindows);
      expect(f.windows.map((it) => it.show), everyElement(isNull));
      expect(rootOf(result).read(coldLinkProvider).takeHeld(), isNull);
      expect(File(p.join(f.dir.path, kComeBackFile)).existsSync(), !onWindows);
      await hygiene.restore(tester, sink: result.diagnostics!.logSink);
    }, variant: TargetPlatformVariant.all());
  });

  group('Factory Reset', () {
    final names = SecureKeys.all.take(2).toSet();

    File at(FakeDeps f, String name) =>
        File(p.join(f.dir.path, name))..parent.createSync(recursive: true);

    /// Starts the app, and gives what its root holds.
    Future<BootstrapResult> start(WidgetTester tester, FakeDeps f) async =>
        (await tester.runAsync(() => prepareBootstrap(f.deps)))!;

    /// What asks for the reset in the app, whose root is gone by then.
    FactoryReset resetOf(BootstrapResult result) {
      final app = ProviderContainer(overrides: result.overrides);
      final reset = app.read(factoryResetProvider);
      app.dispose();
      return reset;
    }

    testWidgets(
      'a start after one deletes what is there before anything is open, and '
      'gives the settings what is still owed',
      (tester) async {
        final hygiene = BootstrapHygiene.capture();
        final f = fakeDeps();
        for (final name in ['skystream.db', 'diagnostics/app.log', 'a/b']) {
          at(f, name).writeAsStringSync('old');
        }
        await tester.runAsync(
          () => ResetNoteFile(f.dir).write(ResetNote.clearing(names)),
        );
        final result = await start(tester, f);
        expect(at(f, 'skystream.db').existsSync(), isFalse);
        expect(at(f, 'a/b').existsSync(), isFalse);
        final log = at(f, 'diagnostics/app.log');
        expect(
          log.existsSync() ? log.readAsStringSync() : '',
          isNot(contains('old')),
        );
        expect(at(f, 'factory_reset.json').existsSync(), isFalse);
        final app = ProviderContainer(overrides: result.overrides);
        final settings = app.read(preferencesProvider);
        expect(
          {for (final name in names) name: settings.peekRaw(name)},
          {for (final name in names) name: ''},
        );
        app.dispose();
        expect(
          f.order.indexOf('claimSingleInstance'),
          lessThan(f.order.indexOf('newSafeStart')),
        );
        await hygiene.restore(tester, sink: result.diagnostics!.logSink);
      },
      variant: TargetPlatformVariant.only(TargetPlatform.linux),
    );

    testWidgets('on Android the start never looks for one', (tester) async {
      final hygiene = BootstrapHygiene.capture();
      final f = fakeDeps();
      at(f, 'factory_reset.json').writeAsStringSync('{');
      at(f, 'skystream.db').writeAsStringSync('x');
      final result = await start(tester, f);
      expect(at(f, 'factory_reset.json').existsSync(), isTrue);
      expect(at(f, 'skystream.db').existsSync(), isTrue);
      expect(resetOf(result), isA<SystemReset>());
      await hygiene.restore(tester, sink: result.diagnostics!.logSink);
    });

    testWidgets(
      'one that cannot be finished yet says so, opens nothing, and Retry gets '
      'it done',
      (tester) async {
        final hygiene = BootstrapHygiene.capture();
        var asked = 0;
        final f = fakeDeps(
          factoryReset: FactoryResetParts(
            store: MemorySecureStore.new,
            files: (support, platform) => asked++ == 0
                ? throw const ResetUnfinished()
                : _filesIn(support, platform),
          ),
        );
        at(f, 'skystream.db').writeAsStringSync('x');
        await tester.runAsync(
          () => ResetNoteFile(f.dir).write(const ResetNote.clearing({})),
        );
        final result = await start(tester, f);
        expect(result.overrides, isEmpty);
        expect(f.order, isNot(contains('openPreferences')));
        // A second launch brings this page forward: the set-up watches for it.
        expect(f.windows.single.claim, same(f.claims.single));
        await tester.pumpWidget(result.root);
        await tester.pump();
        expect(
          find.textContaining("SkyStream couldn't delete everything yet"),
          findsOneWidget,
        );
        expect(find.byType(NfButton), findsOneWidget);
        await tester.tap(find.widgetWithText(NfButton, 'Retry'));
        await settleRealIo(tester, () => f.runs.isNotEmpty);
        expect(f.runs.single, isA<ProviderScope>());
        expect(at(f, 'skystream.db').existsSync(), isFalse);
        expect([for (final claim in f.claims) claim.watches], [0, 0]);
        await hygiene.restore(tester, sink: _sinkOf(f.runs.single));
      },
      variant: TargetPlatformVariant.only(TargetPlatform.linux),
    );

    testWidgets('after a start without the folder, that page watches its claim from there '
        'on, once', (tester) async {
      final hygiene = BootstrapHygiene.capture();
      var asked = 0;
      final f = fakeDeps(
        supportFailures: 1,
        factoryReset: FactoryResetParts(
          store: MemorySecureStore.new,
          files: (support, platform) => asked++ == 0
              ? throw const ResetUnfinished()
              : _filesIn(support, platform),
        ),
      );
      await tester.runAsync(
        () => ResetNoteFile(f.dir).write(const ResetNote.clearing({})),
      );
      final result = await start(tester, f);
      expect(f.windows.single.claim, isNull);
      await tester.pumpWidget(result.root);
      await tester.tap(find.widgetWithText(NfButton, 'Retry'));
      await settleRealIo(tester, () => f.runs.isNotEmpty);
      expect(f.claims.single.watches, 1);
      await tester.pumpWidget(f.runs.single);
      await tester.pump();
      expect(
        find.textContaining("SkyStream couldn't delete everything yet"),
        findsOneWidget,
      );
      await tester.tap(find.widgetWithText(NfButton, 'Retry'));
      await settleRealIo(tester, () => f.runs.length == 2);
      expect(f.runs.last, isA<ProviderScope>());
      expect([for (final claim in f.claims) claim.watches], [1, 0]);
      await hygiene.restore(tester, sink: _sinkOf(f.runs.last));
    }, variant: TargetPlatformVariant.only(TargetPlatform.linux));

    testWidgets(
      'takes the app down, deletes all it keeps, and ends it; the next start '
      'finds the note',
      (tester) async {
        final hygiene = BootstrapHygiene.capture();
        final torrents = <String>[];
        var films = 0;
        late final FakeDeps f;
        f = fakeDeps(
          prefs: {'default_home_screen': '/settings'},
          factoryReset: FactoryResetParts(
            store: MemorySecureStore.new,
            files: _filesIn,
            eraseDownloads: _noDownloads,
            stopTorrents: () async => torrents.add(
              at(f, 'skystream.db').existsSync() ? 'in time' : 'too late',
            ),
            // One that can't go keeps nothing else from it.
            clearFilms: () async {
              films++;
              throw const FileSystemException('held');
            },
          ),
        );
        final result = await start(tester, f);
        at(f, 'skystream.db').writeAsStringSync('x');
        final cached = File(p.join(f.dir.parent.path, 'cache', 'a'))
          ..createSync(recursive: true);
        final reset = resetOf(result);
        expect(await tester.runAsync(() => reset.prepare({})), isNull);
        Object? end;
        unawaited(
          reset
              .finish(const Locale('hi'))
              .then<void>((left) => end = left, onError: (Object e) => end = e),
        );
        await settleRealIo(
          tester,
          () => find.byType(ClearingView).evaluate().isNotEmpty || end != null,
        );
        expect(
          find.text(
            lookupAppLocalizations(const Locale('hi')).settingsResetClearing,
          ),
          findsOneWidget,
        );
        await settleRealIo(tester, () => end != null);
        expect(end, isA<_Exited>().having((e) => e.code, 'code', 0));
        expect((torrents.single, films), ('in time', 1));
        expect(at(f, 'skystream.db').existsSync(), isFalse);
        expect(cached.existsSync(), isFalse);
        final note = (await tester.runAsync(ResetNoteFile(f.dir).read))!;
        expect([note.isDone, note.owed], [false, SecureKeys.all]);
        await hygiene.restore(tester);
      },
      variant: TargetPlatformVariant.only(TargetPlatform.linux),
    );

    testWidgets(
      'the unfinished downloads go first, by the folder and the settings of this '
      'start; while the settings do not open they are asked for without them',
      (tester) async {
        final hygiene = BootstrapHygiene.capture();
        final asked = <(String, Object?, bool)>[];
        Future<bool> erase({
          required Directory support,
          required Preferences? prefs,
        }) async {
          final note = File(p.join(support.path, 'factory_reset.json'));
          asked.add((
            support.path,
            prefs == null ? 'no settings' : prefs.peekRaw('download_directory'),
            note.existsSync(),
          ));
          return false;
        }

        final parts = FactoryResetParts(
          eraseDownloads: erase,
          stopTorrents: _noTorrents,
          store: MemorySecureStore.new,
          files: _filesIn,
        );
        final f = fakeDeps(
          prefs: {'download_directory': '/films/of mine'},
          factoryReset: parts,
        );
        final result = await start(tester, f);
        expect(
          await tester.runAsync(
            () => resetOf(result).finish(const Locale('en')),
          ),
          ResetObstacle.downloads,
        );
        expect(asked, [(f.dir.path, '/films/of mine', false)]);
        await hygiene.restore(tester, sink: result.diagnostics!.logSink);

        asked.clear();
        final broken = fakeDeps(prefsFail: true, factoryReset: parts);
        final shut = await start(tester, broken);
        final page = shut.root as StartupFailureApp;
        expect(
          await tester.runAsync(
            () => page.factoryReset!.finish(const Locale('en')),
          ),
          ResetObstacle.downloads,
        );
        expect(asked, [(broken.dir.path, 'no settings', false)]);
        await hygiene.restore(tester, sink: shut.diagnostics!.logSink);
      },
      variant: TargetPlatformVariant.only(TargetPlatform.linux),
    );

    testWidgets(
      'on an iPhone the settings go by name, and the page says for two seconds '
      'that it is done',
      (tester) async {
        final hygiene = BootstrapHygiene.capture();
        final f = fakeDeps(prefs: {'default_home_screen': '/settings'});
        final result = await start(tester, f);
        final app = ProviderContainer(overrides: result.overrides);
        final settings = app.read(preferencesProvider);
        final reset = app.read(factoryResetProvider);
        app.dispose();
        expect(await tester.runAsync(() => reset.prepare({})), isNull);
        Object? end;
        unawaited(
          reset
              .finish(const Locale('en'))
              .then<void>((left) => end = left, onError: (Object e) => end = e),
        );
        await settleRealIo(
          tester,
          () => find.byType(ResetDoneView).evaluate().isNotEmpty,
        );
        expect(settings.names, isEmpty);
        expect(end, isNull);
        await tester.pump(const Duration(milliseconds: 1900));
        expect(end, isNull);
        await tester.pump(const Duration(milliseconds: 200));
        expect(end, isA<_Exited>());
        await hygiene.restore(tester);
      },
      variant: TargetPlatformVariant.only(TargetPlatform.iOS),
    );

    for (final (platform, error, ways)
        in <(TargetPlatform, Object?, List<String>)>[
          (
            TargetPlatform.linux,
            null,
            ['Retry', 'Reset settings', _l10n.factoryReset],
          ),
          (
            TargetPlatform.android,
            null,
            ['Retry', 'Reset settings', _l10n.factoryReset],
          ),
          (TargetPlatform.macOS, null, ['Retry', _l10n.factoryReset]),
          (
            TargetPlatform.linux,
            TimeoutException('slow'),
            ['Retry', _l10n.factoryReset],
          ),
        ]) {
      testWidgets(
        'settings that do not open${error == null ? '' : ' in time'} have these '
        'ways out: $ways',
        (tester) async {
          final hygiene = BootstrapHygiene.capture();
          final f = fakeDeps(prefsFail: true, prefsError: error);
          final result = await start(tester, f);
          await tester.pumpWidget(result.root);
          await tester.pump();
          expect([
            for (final button in tester.widgetList<NfButton>(
              find.byType(NfButton),
            ))
              button.label,
          ], ways);
          await hygiene.restore(tester, sink: result.diagnostics!.logSink);
        },
        variant: TargetPlatformVariant.only(platform),
      );
    }

    testWidgets('a support folder that fails has only Retry', (tester) async {
      final hygiene = BootstrapHygiene.capture();
      final f = fakeDeps(supportFailures: 1);
      final result = await start(tester, f);
      await tester.pumpWidget(result.root);
      await tester.pump();
      expect(find.byType(NfButton), findsOneWidget);
      await hygiene.restore(tester);
    });

    for (final (platform, files) in [
      (
        TargetPlatform.windows,
        ['skystream_preferences.json', 'skystream_preferences.json.new'],
      ),
      (
        TargetPlatform.android,
        [
          'datastore/FlutterSharedPreferences.preferences_pb',
          '../no_backup/skystream_plain_copies',
        ],
      ),
    ]) {
      testWidgets(
        '"Reset settings" asks, deletes them alone, and starts the app',
        (tester) async {
          final hygiene = BootstrapHygiene.capture();
          final f = fakeDeps(prefsFailOnce: true);
          final result = await start(tester, f);
          for (final name in [...files, 'skystream.db']) {
            at(f, name).writeAsStringSync('x');
          }
          await tester.pumpWidget(result.root);
          await tester.pump();
          await tester.tap(find.widgetWithText(NfButton, 'Reset settings'));
          await tester.pumpAndSettle();
          expect(find.textContaining('Everything else stays.'), findsOneWidget);
          await tester.tap(find.widgetWithText(NfButton, 'Cancel'));
          await tester.pumpAndSettle();
          expect(at(f, files.first).existsSync(), isTrue);

          await tester.tap(find.widgetWithText(NfButton, 'Reset settings'));
          await tester.pumpAndSettle();
          await tester.tap(find.widgetWithText(NfButton, 'Reset'));
          await settleRealIo(tester, () => f.runs.isNotEmpty);
          for (final name in files) {
            expect(at(f, name).existsSync(), isFalse, reason: name);
          }
          expect(at(f, 'skystream.db').existsSync(), isTrue);
          expect(f.runs.single, isA<ProviderScope>());
          await hygiene.restore(tester, sink: _sinkOf(f.runs.single));
        },
        variant: TargetPlatformVariant.only(platform),
      );
    }
  });
}

/// The warnings the app's log holds now, by their text.
List<String> _warnings() => [
  for (final e in appLogRing.snapshot())
    if (e.level == LogLevel.warning) e.message,
];

/// How long a test waits for a start that never answers before it fails: a
/// start that hangs fails the test rather than stalling the run.
const _hang = Duration(seconds: 10);

/// The stand-in facts on Android, flutter_test's platform: what start-up stands
/// in with when it cannot read the device and nothing is saved. Not a TV, and
/// 1,024 MB, so the image caches are a 1 GB TV stick's until the device's own
/// facts come (Ruling P1 (c)).
const _fallbackPhone = DeviceFacts(
  isTv: false,
  isDesktopOs: false,
  osLowRamFlag: false,
  is32BitUserland: false,
  totalRamMb: 1024,
);

/// The errors the app's log holds now, by their text.
List<String> _errors() => [
  for (final e in appLogRing.snapshot())
    if (e.level == LogLevel.error) e.message,
];

/// Answers the window manager's channel for the rest of the test: `false` to
/// each `is…` question and null to the rest. It records each call, and what
/// the player's Full screen mode flag held when it came.
({List<MethodCall> calls, Map<String, bool> flagAt}) _answerWindow(
  WidgetTester tester,
) {
  final calls = <MethodCall>[];
  final flagAt = <String, bool>{};
  final messenger = tester.binding.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(_windowChannel, (call) async {
    calls.add(call);
    flagAt[call.method] = fullScreenModeActive.value;
    return call.method.startsWith('is') ? false : null;
  });
  addTearDown(() => messenger.setMockMethodCallHandler(_windowChannel, null));
  return (calls: calls, flagAt: flagAt);
}

/// Start-up's lines about the process's age that the log ring holds, in
/// order: what a read that failed says (plan 3E, Ruling 3E-62).
List<String> _ageLines() => [
  for (final entry in appLogRing.snapshot())
    if (entry.message.startsWith("Start-up: the process's age")) entry.message,
];

/// The diagnostics channel's answer to `processAgeMs` (plan 3E, Ruling
/// 3E-22), still to come while [pending] is not completed.
final class _ProcessAge {
  /// Made as the call comes, in the zone start-up runs in, so that completing
  /// it in a real-time turn answers there.
  Completer<Object?>? pending;
}

/// Answers the diagnostics channel for the rest of the test: each call is
/// noted in [asked], and answered once the test completes the returned
/// answer's [_ProcessAge.pending].
_ProcessAge _answerProcessAge(WidgetTester tester, List<MethodCall> asked) {
  final age = _ProcessAge();
  final messenger = tester.binding.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(diagnosticsChannel, (call) {
    asked.add(call);
    return (age.pending = Completer<Object?>()).future;
  });
  addTearDown(
    () => messenger.setMockMethodCallHandler(diagnosticsChannel, null),
  );
  return age;
}

/// Gives [answer] [ms] milliseconds 50 ms of real time from now, and waits
/// until start-up has it ([until]), up to about a second: the timeline's
/// [elapsed] time just before the answer, and once start-up had it.
Future<({Duration before, Duration after})> _answer(
  WidgetTester tester,
  _ProcessAge answer,
  int ms, {
  required bool Function() until,
  required Duration Function() elapsed,
}) async {
  final times = await tester.runAsync(() async {
    await Future<void>.delayed(const Duration(milliseconds: 50));
    final before = elapsed();
    answer.pending!.complete(ms);
    for (var i = 0; i < 1000 && !until(); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 1));
    }
    return (before: before, after: elapsed());
  });
  expect(until(), isTrue, reason: 'start-up never took the answer');
  return times!;
}

/// The log sink of the run whose root is [root], the sink
/// `BootstrapHygiene.restore` closes: read from the root's own overrides.
LogFileSink _sinkOf(Widget root) {
  final container = ProviderContainer(
    overrides: (root as ProviderScope).overrides,
  );
  try {
    return container.read(appDiagnosticsProvider).logSink;
  } finally {
    container.dispose();
  }
}

/// Starts the app over [prefs], and gives its root's container, which the
/// test lets go as the root itself would go.
Future<(FakeDeps, ProviderContainer)> _started(
  WidgetTester tester,
  Map<String, Object> prefs,
) async {
  final f = fakeDeps(prefs: prefs);
  await tester.runAsync(() => bootstrap(f.deps));
  // The app the reset shows is mounted without a pump, at the time of the
  // last frame, which may be a later one of the test before. Without a
  // frame that is due, pump draws none.
  tester.binding.scheduleFrame();
  await tester.pump();
  final root = f.runs.single as ProviderScope;
  return (f, ProviderContainer(overrides: root.overrides));
}

/// Runs the app's restart, as the error panel's Restart does, and lets the
/// frame it waits for pass. Replacing the tree asks for no frame in a widget
/// test, so the test asks for one.
Future<void> _restart(WidgetTester tester) async {
  unawaited(AppUtils.restartApp(null));
  // `runApp` puts its tree up from a timer.
  await tester.pump(Duration.zero);
}

/// What the fake `exitProcess` throws, so that a test sees the code the launch
/// would have exited with, and `prepareBootstrap` goes no further.
final class _Exited implements Exception {
  const _Exited(this.code);

  final int code;
}

/// One call of the window set-up: the reader it was given, the claim, and what
/// shows the window in place of the ordinary way.
typedef WindowSetUp = ({
  ({bool alwaysOnTop, bool fullScreenMode}) Function() current,
  SingleInstance? claim,
  Future<bool> Function()? show,
});

/// What [fakeDeps] made: the deps, and what was asked of them.
final class FakeDeps {
  FakeDeps({
    required this.deps,
    required this.dir,
    required this.order,
    required this.runs,
    required this.windows,
    required this.claims,
    required this.putBack,
  });

  final BootstrapDeps deps;

  /// The temporary support folder the deps work in. It is deleted when the
  /// test ends.
  final Directory dir;

  /// The name of each call made of [deps], in order.
  final List<String> order;

  /// The roots handed to `deps.run`.
  final List<Widget> runs;

  /// Each call of the window set-up.
  final List<WindowSetUp> windows;

  /// Each claim the deps handed out, in order.
  final List<FakeClaim> claims;

  /// Where the window was asked to go back to.
  final List<ComeBackWindow> putBack;
}

/// Deps for `prepareBootstrap` over a new temporary support folder: [facts] as
/// the device's, the preferences over memory holding [prefs], a window set-up
/// that records its calls, and a claim that takes no lock and watches nothing.
///
/// - [supportFailures] makes that many of the first asks for the support
///   folder fail: they throw, or never answer with [supportHangs].
///   [supportTimeout] is how long start-up waits for the folder, as long as the
///   app does unless given. With [supportDelay] the folder comes that much
///   later, and the preferences with [prefsDelay].
/// - [prefsFail] fails every open of the preferences, and [prefsFailOnce] the
///   first only.
/// - [factsNeverAnswer] makes the facts never answer, and [factsFail] fails
///   them as `readDeviceFacts` fails when a read does: with a
///   `ParallelWaitError`. [factsLate], when given, is the read itself, for a
///   test that ends it after the bound; it is handed on as it is. [onFacts] is
///   called as they are asked for.
/// - [safeStartNeverAnswers] and [markerNeverAnswers] make safe start's
///   `evaluate` and the marker's look never answer; that marker's `arm` never
///   answers either.
/// - [claimRefused] answers the claim with null, as when another instance holds
///   the folder; [claimNeverAnswers] never answers it, and [claimError] fails
///   it. With [claimDelay] the answer comes that much later. [onClaim] is
///   called as it is asked for.
/// - [startedAgain] is an app that has started itself again, and
///   [claimsRefusedFirst] refuses that many of the first claims.
/// - [windowFails] makes the window set-up throw, and [windowHangs] makes it
///   never answer.
/// - [appThrowsOnBuild] makes the app a widget that throws as it builds, and
///   [appFailures] makes that many of the first asks for the app throw.
/// - [safeStartFailures] makes that many of the first counters throw as they
///   are made, after error capture is installed.
/// - [requestFocusHangs] makes the request to the running instance never
///   answer.
/// - [factoryReset] is what a Factory Reset asks for: a store in memory and the
///   files in the temporary folder unless given. [prefsError] is what an open of
///   the preferences that fails throws.
/// - [v2Data] is what the look for v2's files answers, none unless given: no
///   file I/O, which a Retry run in fake time could not finish. Null is the
///   real look in the temporary folder. [v2DataFails] fails it, and
///   [v2DataHangs] makes it never answer.
///
/// It keeps the app's log off the console for the rest of the test, since the
/// tests provoke its warnings: `debugPrint` is silenced, and
/// `BootstrapHygiene.restore` puts it back.
FakeDeps fakeDeps({
  DeviceFacts facts = _phoneFacts,
  Map<String, Object> prefs = const {},
  int supportFailures = 0,
  bool supportHangs = false,
  Duration? supportTimeout,
  Duration? supportDelay,
  Duration? prefsDelay,
  bool prefsFail = false,
  bool prefsFailOnce = false,
  bool factsNeverAnswer = false,
  bool factsFail = false,
  Future<DeviceFacts>? factsLate,
  Duration factsTimeout = const Duration(seconds: 2),
  bool safeStartNeverAnswers = false,
  bool markerNeverAnswers = false,
  Duration diagnosticsTimeout = const Duration(seconds: 1),
  bool claimRefused = false,
  bool claimNeverAnswers = false,
  Object? claimError,
  Duration? claimDelay,
  bool windowFails = false,
  bool windowHangs = false,
  bool appThrowsOnBuild = false,
  int appFailures = 0,
  int safeStartFailures = 0,
  bool requestFocusHangs = false,
  Object? prefsError,
  FactoryResetParts? factoryReset,
  bool? v2Data = false,
  bool v2DataFails = false,
  bool v2DataHangs = false,
  VoidCallback? onFacts,
  void Function(Directory support)? onClaim,
  bool startedAgain = false,
  int claimsRefusedFirst = 0,
}) {
  debugPrint = (String? message, {int? wrapWidth}) {};
  // A test that fails before its `BootstrapHygiene.restore` would leave error
  // capture installed and its sink attached, with entries in the ring, and the
  // next test would start on them. After a restore this changes nothing.
  addTearDown(() {
    debugResetErrorCapture();
    attachLogFileSink(QuietLogFileSink());
    appLogRing.clear();
  });
  // On Android the plain copies' folder lies beside the support folder.
  final data = Directory.systemTemp.createTempSync('bootstrap_test_');
  final dir = Directory('${data.path}/files')..createSync();
  addTearDown(() {
    try {
      data.deleteSync(recursive: true);
    } on FileSystemException {
      // A write that the test let run on may still hold a file.
    }
  });
  final order = <String>[];
  final runs = <Widget>[];
  final windows = <WindowSetUp>[];
  final claims = <FakeClaim>[];
  final putBack = <ComeBackWindow>[];
  var claimAsks = 0;
  var supportAsks = 0;
  var opens = 0;
  var apps = 0;
  var safeStarts = 0;
  return FakeDeps(
    dir: dir,
    order: order,
    runs: runs,
    windows: windows,
    claims: claims,
    putBack: putBack,
    deps: BootstrapDeps(
      supportDirectory: () async {
        order.add('supportDirectory');
        if (++supportAsks <= supportFailures) {
          if (supportHangs) return Completer<Directory>().future;
          throw StateError('there is no support folder');
        }
        if (supportDelay != null) await Future<void>.delayed(supportDelay);
        return dir;
      },
      wasStartedAgain: () async {
        order.add('wasStartedAgain');
        return startedAgain;
      },
      showWindowAgain: (window) async {
        order.add('showWindowAgain');
        putBack.add(window);
        return window.isMinimized;
      },
      claimSingleInstance: (support) async {
        order.add('claimSingleInstance');
        onClaim?.call(support);
        if (claimNeverAnswers) return Completer<SingleInstance?>().future;
        if (claimDelay != null) await Future<void>.delayed(claimDelay);
        if (claimError != null) throw claimError;
        if (claimRefused || ++claimAsks <= claimsRefusedFirst) return null;
        final claim = FakeClaim(support);
        claims.add(claim);
        return claim;
      },
      readDeviceFacts: factsLate != null
          ? () {
              order.add('readDeviceFacts');
              onFacts?.call();
              return factsLate;
            }
          : () async {
              order.add('readDeviceFacts');
              onFacts?.call();
              if (factsNeverAnswer) return Completer<DeviceFacts>().future;
              if (factsFail) {
                return readDeviceFacts(
                  readProfile: () async => throw StateError('no profile'),
                  readMemory: () async => const DeviceMemory(),
                );
              }
              return facts;
            },
      openPreferences: () async {
        order.add('openPreferences');
        opens++;
        if (prefsFail || (prefsFailOnce && opens == 1)) {
          throw prefsError ?? StateError('the preferences cannot be read');
        }
        if (prefsDelay != null) await Future<void>.delayed(prefsDelay);
        return testPreferences(prefs);
      },
      readLongPressTimeout: () async {
        order.add('readLongPressTimeout');
        return null;
      },
      newSafeStart: (dir) {
        order.add('newSafeStart');
        if (++safeStarts <= safeStartFailures) {
          throw StateError('the counter could not be made');
        }
        return safeStartNeverAnswers ? _SilentSafeStart() : SafeStart(dir);
      },
      newMarker: (dir) {
        order.add('newMarker');
        return markerNeverAnswers ? _SilentMarker() : UncleanExitMarker(dir);
      },
      hearDownloads: (support) {
        order.add('hearDownloads');
        expect(support.path, dir.path);
        // Nobody waits for it.
        return Completer<void>().future;
      },
      configureDesktopWindow:
          ({required platform, required current, claim, show}) async {
            order.add('configureDesktopWindow');
            windows.add((current: current, claim: claim, show: show));
            if (windowHangs) return Completer<void>().future;
            if (windowFails) throw StateError('there is no window manager');
          },
      run: (root) {
        order.add('run');
        runs.add(root);
      },
      exitProcess: (code) {
        order.add('exitProcess');
        throw _Exited(code);
      },
      // The app's own but for the caches, which ask the platform for their
      // folders. They are test/app/storage/'s.
      clearData:
          ({
            required overrides,
            required settings,
            required closes,
            required platform,
            openId = Profile.firstId,
          }) => clearAppData(
            overrides: [
              ...overrides,
              appCachesProvider.overrideWithValue(AppCaches(const [])),
            ],
            settings: settings,
            closes: closes,
            platform: platform,
            openId: openId,
          ),
      app: () {
        order.add('app');
        if (++apps <= appFailures) {
          throw StateError('the app could not be made');
        }
        return appThrowsOnBuild
            ? const _ThrowsOnBuild()
            : const BootstrapDeps().app();
      },
      requestFocus: (support) {
        order.add('requestFocus');
        if (requestFocusHangs) return Completer<void>().future;
        return requestFocusFromRunningInstance(support);
      },
      hasV2Data: (support) async {
        order.add('hasV2Data');
        if (v2DataHangs) return Completer<bool>().future;
        if (v2DataFails) throw StateError('the folder cannot be listed');
        return v2Data ?? await V2BoxReader(support).hasV2Data();
      },
      factoryReset:
          factoryReset ??
          const FactoryResetParts(
            eraseDownloads: _noDownloads,
            stopTorrents: _noTorrents,
            clearFilms: _noFilms,
            store: MemorySecureStore.new,
            files: _filesIn,
          ),
      supportTimeout: supportTimeout ?? const BootstrapDeps().supportTimeout,
      factsTimeout: factsTimeout,
      diagnosticsTimeout: diagnosticsTimeout,
    ),
  );
}

/// TorrServer never ran.
Future<void> _noTorrents() async {}

/// Nothing was ever played.
Future<void> _noFilms() async {}

/// Nothing was ever downloaded.
Future<bool> _noDownloads({
  required Directory support,
  required Preferences? prefs,
}) async => true;

/// The files of an app whose support folder is [support], as [fakeDeps] makes
/// it: the cache folder lies beside it.
Future<OwnFiles> _filesIn(Directory support, TargetPlatform platform) async =>
    OwnFiles(
      support: support.path,
      cache: p.join(support.parent.path, 'cache'),
    );

/// A claim that takes no lock and watches nothing, and counts what it is asked.
final class FakeClaim implements SingleInstance {
  FakeClaim(this.support);

  @override
  final Directory support;

  /// How many watches were started on it.
  int watches = 0;

  /// How many times it was released.
  int releases = 0;

  @override
  StreamSubscription<FileSystemEvent> watchFocusRequests(
    Future<void> Function(String? activationToken) onRequest,
  ) {
    watches++;
    return const Stream<FileSystemEvent>.empty().listen(null);
  }

  @override
  Future<void> release() async => releases++;
}

/// A safe start whose `evaluate` never answers.
final class _SilentSafeStart extends Fake implements SafeStart {
  @override
  Future<SafeStartDecision> evaluate() => Completer<SafeStartDecision>().future;

  @override
  Future<void> markStartupComplete() async {}
}

/// A marker whose look and arming never answer.
final class _SilentMarker extends Fake implements UncleanExitMarker {
  @override
  Future<bool> wasLeftArmed() => Completer<bool>().future;

  @override
  Future<void> arm() => Completer<void>().future;

  @override
  Future<void> disarm() async {}
}

/// An app that throws as it builds its first frame.
class _ThrowsOnBuild extends StatelessWidget {
  const _ThrowsOnBuild();

  @override
  Widget build(BuildContext context) =>
      throw StateError('the first frame failed to build');
}
