import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart'
    show DeviceFacts, Episode, MultimediaItem;
import 'package:skystream/common/device/device_facts_provider.dart';
import 'package:skystream/common/data/data_providers.dart'
    show preferencesProvider;
import 'package:skystream/core/providers/device_info_provider.dart';
import 'package:skystream/core/providers/device_memory.dart';
import 'package:skystream/core/storage/history_repository.dart';
import 'package:skystream/features/player/presentation/player_keys.dart';
import 'package:skystream/features/player/presentation/input/player_readout.dart';
import 'package:skystream/features/player/presentation/screen/player_screen.dart';
import 'package:skystream/features/settings/presentation/player_settings_provider.dart';
import 'package:skystream/common/tracking/watch_tracker.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

import '../../support/fake_watch_tracker.dart';
import '../../support/memory_preferences.dart';
import '../../support/no_storage.dart';
import 'support/engine_driver.dart';
import 'support/player_finders.dart';
import 'vlc_screen_harness.dart'
    show aroundPages, engineStandIn, sendSnapshot, snapshot;

/// Entering picture-in-picture must not restart the film.
///
/// It used to. The playing stage had a second build branch for PiP that
/// returned the bare video, so the widget occupying that slot changed the
/// moment the window shrank: Flutter rebuilt the element, and the player behind
/// it died with its place. Fifty minutes into an episode, PiP put the viewer
/// back at the beginning.
///
/// The only honest proof is element identity - that the *same* surface is still
/// there afterwards. Asserting that the video "is still on screen" would pass
/// against the broken build too.
///
/// The subject is playback that is actually running: until the first frame
/// lands the screen covers the video with its opening overlay and there is no
/// chrome to hide.
const MethodChannel _pip = MethodChannel('dev.akash.skystream.player/pip');
const MethodChannel _deviceLevels = MethodChannel('device_levels');

/// The screen asks before each open whether the device is on Wi-Fi, for the
/// quality preference in force, and connectivity_plus never answers in a test
/// unless it is told to.
const MethodChannel _connectivity = MethodChannel(
  'dev.fluttercommunity.plus/connectivity',
);

final TargetPlatformVariant _texturePlatform = TargetPlatformVariant.only(
  TargetPlatform.windows,
);

/// The wakelock is taken and released from unawaited futures, so it has to be
/// answered or the failure surfaces as a stray PlatformException attributed to
/// whichever test happened to be running. wakelock_plus speaks pigeon rather
/// than a MethodChannel, hence the raw channel name.
const String _wakelockToggle =
    'dev.flutter.pigeon.wakelock_plus_platform_interface.WakelockPlusApi.toggle';

/// Pigeon reads a reply of `[value]` as success and anything else - a null
/// envelope included - as a dead channel.
final ByteData? _wakelockReply = const StandardMessageCodec().encodeMessage(
  <Object?>[null],
);

void main() => onEveryEngine(_cases);

void _cases() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    // The channels around the engine answer with nothing. Unmocked they throw
    // MissingPluginException from an unawaited future, which lands on the test
    // rather than on the call site.
    messenger.setMockMethodCallHandler(_deviceLevels, (call) async => null);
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
  });

  tearDown(() {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(_deviceLevels, null);
    messenger.setMockMessageHandler(_wakelockToggle, null);
    messenger.setMockMethodCallHandler(SystemChannels.platform_views, null);
    messenger.setMockMethodCallHandler(_connectivity, null);
    messenger.setMockMethodCallHandler(deviceMemoryChannel, null);
    // The screen registers this one itself; leaving it set outlives the State.
    messenger.setMockMethodCallHandler(_pip, null);
  });

  /// Tells the screen the activity has entered or left PiP, over the same
  /// channel `MainActivity.onPictureInPictureModeChanged` uses, whichever engine
  /// plays. One that has a small window itself says so, and the page stays beside
  /// that: `player_small_windows_test.dart`.
  Future<void> setPipMode(WidgetTester tester, bool inPip) async {
    await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
      _pip.name,
      _pip.codec.encodeMethodCall(MethodCall('pipModeChanged', inPip)),
      (_) {},
    );
    await tester.pump();
  }

  /// The engine reports a position that has moved, which is the only thing the
  /// screen accepts as proof that a frame exists - and therefore the only way
  /// past the opening overlay to the chrome this test is about.
  Future<void> sendFirstFrame(WidgetTester tester) async {
    await sendSnapshot(tester, snapshot());
    await tester.pump(const Duration(milliseconds: 400));
  }

  /// An item from the `Remote` provider is the shortest honest route to the
  /// playing stage: `resolvePlayback` short-circuits to a direct stream, so
  /// the screen gets there with no plugin behind it. The resume lookup is the
  /// only other thing that would reach storage, and [_NoHistory] answers it.
  Future<void> pumpPlayingScreen(WidgetTester tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ?engineStandIn?.asTheEngine,
          preferencesProvider.overrideWithValue(MemoryPreferences()),
          deviceFactsProvider.overrideWithValue(
            const DeviceFacts(
              isTv: true,
              isDesktopOs: false,
              osLowRamFlag: false,
              is32BitUserland: false,
              totalRamMb: 8192,
            ),
          ),
          deviceProfileProvider.overrideWithValue(
            const AsyncValue.data(DeviceProfile(isTv: true)),
          ),
          playerSettingsProvider.overrideWithBuild(
            (_, _) => const PlayerSettings(),
          ),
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
    // Resolution, the resume lookup and the open are all async gaps. Pumped
    // rather than settled: the opening overlay's spinner runs until there is a
    // frame, so there is no quiet frame to settle on.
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

  testWidgets(
    'entering PiP keeps the engine attached',
    variant: _texturePlatform,
    (tester) async {
      await pumpPlayingScreen(tester);
      final player = tester.element(engineSurface);
      expect(find.byKey(PlayerKeys.controls), findsOneWidget);

      await setPipMode(tester, true);

      expect(
        tester.element(engineSurface),
        same(player),
        reason: 'PiP rebuilt the video element, which kills the native player',
      );
      expect(
        find.byKey(PlayerKeys.controls),
        findsNothing,
        reason: 'at PiP size the chrome is an unreadable smear over the frame',
      );

      await setPipMode(tester, false);

      expect(tester.element(engineSurface), same(player));
      expect(find.byKey(PlayerKeys.controls), findsOneWidget);

      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'the small window has nothing over the film, however large it is pulled',
    variant: _texturePlatform,
    (tester) async {
      await pumpPlayingScreen(tester);
      filmControls(tester).readout.say(const SaidVolume(40));
      await tester.pump();
      expect(find.text('40%'), findsOneWidget);

      // The window keeps its size here, which has room for all the bars.
      expect(
        tester.view.physicalSize / tester.view.devicePixelRatio,
        const Size(800, 600),
      );
      await setPipMode(tester, true);
      expect(playerHooks(tester).debugFilm, isNull, reason: 'nothing over it');
      expect(find.text('40%'), findsNothing);

      await setPipMode(tester, false);
      expect(playerHooks(tester).debugFilm, isNotNull);

      await tester.pumpWidget(const SizedBox());
    },
  );
}

/// The resume lookup reads history, which ends in Hive. A test about element
/// identity has no business standing a storage stack up, so it reads empty.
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
