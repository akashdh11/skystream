import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sky_core/sky_core.dart'
    show DeviceFacts, Episode, MultimediaItem;
import 'package:skystream/common/device/device_facts_provider.dart';
import 'package:skystream/common/data/data_providers.dart'
    show preferencesProvider;
import 'package:skystream/core/providers/device_info_provider.dart';
import 'package:skystream/core/providers/device_memory.dart';
import 'package:skystream/core/storage/history_repository.dart';
import 'package:skystream/features/player/presentation/screen/player_screen.dart';
import 'package:skystream/features/player/presentation/view_models/player_bar.dart';
import 'package:skystream/features/player/presentation/view_models/player_stops.dart';
import 'package:skystream/features/settings/presentation/player_settings_provider.dart';
import 'package:skystream/common/tracking/watch_tracker.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';
import 'package:window_manager/window_manager.dart';

import '../../support/fake_watch_tracker.dart';
import '../../support/memory_preferences.dart';
import '../../support/no_storage.dart';
import 'support/engine_driver.dart';
import 'support/player_finders.dart';
import 'vlc_screen_harness.dart'
    show aroundPages, engineStandIn, sendSnapshot, snapshot;

/// Full screen, as the window has it and not as the player's button left it.
///
/// `_isFullscreen` was only ever written by the player's own toggle, so
/// anything else that moved the window - the app-wide F11 handler in main.dart,
/// the macOS green button, the window menu - left the flag stale: the button
/// showed the wrong icon and Escape, which the controls gate on that flag, did
/// nothing. The window is the only thing that knows, so the proof here is that
/// the *window's* events move the flag, with no toggle call anywhere in the
/// test.
const MethodChannel _pip = MethodChannel('dev.akash.skystream.player/pip');

/// The screen asks before each open whether the device is on Wi-Fi, for the
/// quality preference in force, and connectivity_plus never answers in a test
/// unless it is told to.
const MethodChannel _connectivity = MethodChannel(
  'dev.fluttercommunity.plus/connectivity',
);
const MethodChannel _window = MethodChannel('window_manager');

final TargetPlatformVariant _texturePlatform = TargetPlatformVariant.only(
  TargetPlatform.windows,
);

/// See pip_engine_continuity_test.dart: wakelock_plus speaks pigeon, and an
/// unanswered toggle surfaces as a stray PlatformException on whichever test
/// happens to be running.
const String _wakelockToggle =
    'dev.flutter.pigeon.wakelock_plus_platform_interface.WakelockPlusApi.toggle';

final ByteData? _wakelockReply = const StandardMessageCodec().encodeMessage(
  <Object?>[null],
);

void main() => onEveryEngine(_cases);

void _cases() {
  TestWidgetsFlutterBinding.ensureInitialized();

  /// What the window would answer if asked. The screen reads it once on the
  /// way in, which is the only way it can know about a window that was already
  /// full screen before the video opened.
  late bool windowIsFullScreen;

  setUp(() {
    windowIsFullScreen = false;
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMessageHandler(
      _wakelockToggle,
      (message) async => _wakelockReply,
    );
    messenger.setMockMethodCallHandler(
      SystemChannels.platform_views,
      (call) async => null,
    );
    messenger.setMockMethodCallHandler(
      _connectivity,
      (call) async => <String>['wifi'],
    );
    // Read at every open by the buffer rule; unanswered, the open would wait
    // for it forever. No reading: the rule falls back to the device's tier.
    messenger.setMockMethodCallHandler(
      deviceMemoryChannel,
      (call) async => null,
    );
    messenger.setMockMethodCallHandler(_window, (call) async {
      switch (call.method) {
        case 'isFullScreen':
          return windowIsFullScreen;
        case 'setFullScreen':
          windowIsFullScreen =
              (call.arguments as Map)['isFullScreen'] as bool? ?? false;
          return null;
      }
      return null;
    });
  });

  tearDown(() {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMessageHandler(_wakelockToggle, null);
    messenger.setMockMethodCallHandler(SystemChannels.platform_views, null);
    messenger.setMockMethodCallHandler(_connectivity, null);
    messenger.setMockMethodCallHandler(deviceMemoryChannel, null);
    messenger.setMockMethodCallHandler(_window, null);
    messenger.setMockMethodCallHandler(_pip, null);
  });

  /// Delivers a window event exactly as the native plugin does: an `onEvent`
  /// call on window_manager's own channel, which its Dart side fans out to
  /// every registered [WindowListener]. Nothing in the app is called directly,
  /// which is the whole point - the OS is upstream of the player here.
  Future<void> emitWindowEvent(WidgetTester tester, String name) async {
    await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
      _window.name,
      _window.codec.encodeMethodCall(
        MethodCall('onEvent', <String, Object?>{'eventName': name}),
      ),
      (_) {},
    );
    await tester.pump();
  }

  Future<void> sendFirstFrame(WidgetTester tester) async {
    await sendSnapshot(tester, snapshot());
    await tester.pump(const Duration(milliseconds: 400));
  }

  /// An item from the `Remote` provider is the shortest honest route to the
  /// playing stage: `resolvePlayback` short-circuits to a direct stream.
  Future<void> pumpPlayingScreen(
    WidgetTester tester, {
    PlayerSettings settings = const PlayerSettings(),
  }) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ?engineStandIn?.asTheEngine,
          preferencesProvider.overrideWithValue(MemoryPreferences()),
          deviceFactsProvider.overrideWithValue(
            const DeviceFacts(
              isTv: false,
              isDesktopOs: false,
              osLowRamFlag: false,
              is32BitUserland: false,
              totalRamMb: 8192,
            ),
          ),
          deviceProfileProvider.overrideWithValue(
            const AsyncValue.data(DeviceProfile(isTv: false)),
          ),
          playerSettingsProvider.overrideWithBuild((_, _) => settings),
          historyRepositoryProvider.overrideWithValue(_NoHistory()),
          watchTrackerProvider.overrideWithValue(FakeWatchTracker()),
        ],
        child: MaterialApp(
          builder: aroundPages,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: PlayerScreen(
            item: MultimediaItem(
              title: 'Channel One',
              url: 'https://example.com/live.m3u8',
              posterUrl: '',
              provider: 'Remote',
            ),
            videoUrl: 'https://example.com/live.m3u8',
          ),
        ),
      ),
    );
    // Resolution, the resume lookup and the open are all async gaps, and so is
    // the full-screen seed read.
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(
      engineSurface,
      findsOneWidget,
      reason: 'the screen never reached the playing stage',
    );
    await sendFirstFrame(tester);
  }

  bool controlsSayFullscreen(WidgetTester tester) {
    final button = barButton(tester, PlayerStop.fullscreen);
    return switch (button!.icon) {
      BarIcon.exitFullscreen => true,
      BarIcon.fullscreen => false,
      _ => throw StateError('$button is not full screen'),
    };
  }

  testWidgets(
    'full screen follows the window, not the button',
    variant: _texturePlatform,
    (tester) async {
      await pumpPlayingScreen(tester);
      expect(controlsSayFullscreen(tester), isFalse);

      // What F11 in main.dart and the macOS green button both end up doing.
      await emitWindowEvent(tester, kWindowEventEnterFullScreen);
      expect(
        controlsSayFullscreen(tester),
        isTrue,
        reason: 'the window went full screen and the player never noticed',
      );

      await emitWindowEvent(tester, kWindowEventLeaveFullScreen);
      expect(controlsSayFullscreen(tester), isFalse);

      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'a window already full screen is picked up on the way in',
    variant: _texturePlatform,
    (tester) async {
      windowIsFullScreen = true;

      await pumpPlayingScreen(tester);

      expect(
        controlsSayFullscreen(tester),
        isTrue,
        reason:
            'the player opened into a full-screen window showing the '
            'enter-full-screen icon',
      );

      await tester.pumpWidget(const SizedBox());
    },
  );
}

/// The resume lookup reads history, which ends in Hive. Neither subject here
/// has any business standing a storage stack up.
class _NoHistory extends HistoryRepository {
  _NoHistory() : super(NoStorage());

  @override
  List<HistoryItem> getWatchHistory() => const <HistoryItem>[];

  @override
  ({int positionMs, int durationMs, int updatedAtMs})? placeOf(
    MultimediaItem item, [
    Episode? episode,
  ]) => null;

  @override
  Future<void> saveProgress(
    MultimediaItem item,
    int position,
    int duration, {
    String? lastStreamUrl,
    String? lastEpisodeUrl,
    int? season,
    int? episode,
    String? episodeTitle,
    String? episodePosterUrl,
    bool moves = true,
  }) async {}
}
