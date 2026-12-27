/// Pumps the real [PlayerScreen] over a mocked engine.
///
/// The screen is a hub, so standing it up means answering for the engine,
/// connectivity, the wakelock and storage at once; that plumbing lives here.
///
/// Rules every screen test has to respect:
///  * A playing film keeps a 1 s stall watchdog armed, and flutter_test
///    checks for pending timers before `addTearDown` runs. A test that ends
///    in healthy playback must emit a paused snapshot
///    (`sendEvent(tester, snapshot(state: 'paused'))`) or unmount the screen
///    in-body with `tester.pumpWidget(const SizedBox())`.
///  * Back on a remote is `tester.sendKeyEvent(LogicalKeyboardKey.goBack,
///    platform: 'android', physicalKey: PhysicalKeyboardKey.escape)`:
///    flutter_test has no physical key on file for Go Back and no Windows key
///    code for it; Android's table has both, and the controls only ever read
///    the logical key.
///  * `settle()`, never `pumpAndSettle`, once the screen has reached the
///    playing stage: the overlay's spinner is deliberately endless.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart'
    show
        DeviceClass,
        FocusEngine,
        NfArtworkScope,
        NfTheme,
        NfToastHost,
        PassThroughArtworkUrlResolver,
        nfAppShortcuts;
import 'package:riverpod_annotation/riverpod_annotation.dart' show Override;
import 'package:sky_core/sky_core.dart'
    show
        DeviceFacts,
        Episode,
        LaunchPicture,
        LaunchStart,
        MultimediaItem,
        StreamResult;
import 'package:sky_data/sky_data.dart' show ChosenTracks;
import 'package:skystream/common/data/data_providers.dart'
    show preferencesProvider, secureStoreProvider;
import 'package:skystream/common/device/device_facts_provider.dart';
import 'package:skystream/common/extensions/host_checks.dart'
    show hostChecksProvider;
import 'package:skystream/core/network/clearance/clearance.dart' show Clearance;
import 'package:skystream/core/services/download_service.dart';
import 'package:skystream/core/storage/episode_watch_repository.dart';
import 'package:skystream/core/storage/history_repository.dart';
import 'package:skystream/core/providers/device_info_provider.dart';
import 'package:skystream/core/providers/device_memory.dart';
import 'package:skystream/features/library/presentation/history_provider.dart';
import 'package:skystream/features/player/data/registry/extension_manager.dart';
import 'package:skystream/features/player/domain/qoe_log.dart';
import 'package:skystream/features/player/domain/recovery_policy.dart'
    show RecoveryLimits;
import 'package:skystream/features/player/domain/source_check.dart';
import 'package:skystream/features/player/domain/stream_resolver.dart'
    show ProbeOutcome;
import 'package:skystream/features/player/application/plays_next_provider.dart';
import 'package:skystream/features/player/application/subtitle_languages_provider.dart';
import 'package:skystream/features/player/application/side_car_fetch.dart';
import 'package:skystream/features/player/application/source_check_provider.dart';
import 'package:skystream/features/player/data/nobody_there.dart';
import 'package:skystream/features/player/data/over_ipv4.dart';
import 'package:skystream/features/player/presentation/screen/player_screen.dart';
import 'package:skystream/features/settings/presentation/player_settings_provider.dart';
import 'package:skystream/common/tracking/watch_tracker.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';
import 'package:wakelock_plus/wakelock_plus.dart';
import 'package:wakelock_plus_platform_interface/wakelock_plus_platform_interface.dart';

import '../../support/fake_watch_tracker.dart';
import '../../support/given_player_settings.dart';
import '../../support/memory_preferences.dart';
import '../../support/memory_secure_store.dart';
import '../../support/no_storage.dart';
import '../../support/silent_cache_manager.dart';
import 'support/played_film.dart';
import 'support/player_finders.dart';
import 'support/stand_in_host_checks.dart';

const MethodChannel pipChannel = MethodChannel(
  'dev.akash.skystream.player/pip',
);

/// The platform the screen's cases run on.
final TargetPlatformVariant texturePlatform = TargetPlatformVariant.only(
  TargetPlatform.windows,
);

/// The quality filter asks whether the device is on Wi-Fi, and the screen
/// watches for the network coming back. Both go through connectivity_plus,
/// which never answers in a test unless it is told to.
const MethodChannel connectivityChannel = MethodChannel(
  'dev.fluttercommunity.plus/connectivity',
);
const EventChannel connectivityStatus = EventChannel(
  'dev.fluttercommunity.plus/connectivity_status',
);

/// Answered because the wakelock is taken from unawaited futures - see
/// pip_engine_continuity_test for the same guard.
const String wakelockToggle =
    'dev.flutter.pigeon.wakelock_plus_platform_interface.WakelockPlusApi.toggle';
final ByteData? wakelockReply = const StandardMessageCodec().encodeMessage(
  <Object?>[null],
);

/// Connectivity changes as connectivity_plus reports them: `['none']` for no
/// network, `['wifi']` or `['mobile']` for one. Delivered as the platform
/// would, like [sendSnapshot]: the mock stream handler's own sink belongs to
/// `setUp`'s zone, and its events would wait for the end of the test.
Future<void> sendConnectivity(WidgetTester tester, List<String> results) async {
  await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
    connectivityStatus.name,
    connectivityStatus.codec.encodeSuccessEnvelope(results),
    null,
  );
  await tester.pump();
}

/// A recovery check that always finds the server answering: the default, so
/// a test about anything else sees today's reopen after its back-off.
Future<CheckResult> answeringCheck(StreamResult stream) async =>
    const CheckResult(
      kind: CheckClass.answers,
      outcome: ProbeOutcome.healthy,
      status: 206,
    );

/// A recovery check that finds the link gone (404): a source that fails is
/// given up on without another try, for a test about what follows a failover.
/// One that has played is asked once more first ([waitGone]).
Future<CheckResult> goneCheck(StreamResult stream) async => const CheckResult(
  kind: CheckClass.gone,
  outcome: ProbeOutcome.unhealthy,
  status: 404,
);

/// Lets the time pass in which a source that has played is asked once more, as
/// its server said that it is gone ([goneCheck]).
Future<void> waitGone(WidgetTester tester) async {
  await tester.pump(const RecoveryLimits().goneCheck);
  await settle(tester);
}

/// What a check finds when nothing answers at all: recovery waits, and asks
/// again.
const CheckResult noAnswer = CheckResult(
  kind: CheckClass.network,
  outcome: ProbeOutcome.unhealthy,
  fault: NetworkFault.refused,
);

/// A recovery check that finds the server busy (503), and not saying for how
/// long: recovery waits, and asks again.
Future<CheckResult> busyCheck(StreamResult stream) async => const CheckResult(
  kind: CheckClass.busy,
  outcome: ProbeOutcome.unhealthy,
  status: 503,
);

/// A 1080p television at the density Android TV reports: a 1920x1080 panel at
/// devicePixelRatio 2, so 960x540 logical dp - half the layout budget a naive
/// 1920x1080-at-dpr-1 harness would hand out.
const Size googleTvSize = Size(960, 540);

/// The size every screen test runs at. This is [googleTvSize]: the harness
/// sets `devicePixelRatio = 1`, so the number here is logical dp directly.
const Size tvSize = googleTvSize;

/// The display's wakelock: whether it is kept on.
class FakeWakelock extends WakelockPlusPlatformInterface {
  FakeWakelock._();

  /// One in the platform's place, until the test ends.
  factory FakeWakelock.install() {
    final before = wakelockPlusPlatformInstance;
    addTearDown(() => wakelockPlusPlatformInstance = before);
    return wakelockPlusPlatformInstance = FakeWakelock._();
  }

  bool held = false;

  @override
  Future<void> toggle({required bool enable}) async => held = enable;

  @override
  Future<bool> get enabled async => held;
}

/// Resume lookup and progress writing both end in Hive; this answers empty
/// and swallows the writes instead of standing a storage stack up.
class NoHistory extends HistoryRepository {
  NoHistory() : super(NoStorage());

  @override
  List<HistoryItem> getWatchHistory() => const <HistoryItem>[];

  @override
  ({int positionMs, int durationMs, int updatedAtMs})? placeOf(
    MultimediaItem item, [
    Episode? episode,
  ]) => null;

  @override
  ({int positionMs, int durationMs, int updatedAtMs})? placeOfEpisode(
    String mainUrl,
    Episode episode,
  ) => null;

  @override
  String? getLastStreamUrl(String url) => null;

  /// No title was finished before.
  @override
  bool isEnded(String url) => false;

  @override
  ChosenTracks? tracksOf(String url) => null;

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

/// Advancing an episode and recording a livestream both write Continue
/// Watching through the notifier rather than the repository, and the real one
/// reads the settings store first.
class MuteWatchHistory extends WatchHistory {
  @override
  List<HistoryItem> build() => const <HistoryItem>[];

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

  /// End of media with no next episode clears the title out of Continue
  /// Watching through here.
  @override
  Future<void> removeFromHistory(String url) async {}

  @override
  Future<void> keepTracks(String url, ChosenTracks tracks) async {}
}

/// [MuteWatchHistory] that keeps every removal and every write, each write
/// with the number of calls the engine had been sent by then: one whose
/// `engineCalls` is at most the place of a call in `engine.calls` was made
/// before that call.
class RecordingWatchHistory extends MuteWatchHistory {
  /// Beside an engine that records its calls in [engineCalls].
  RecordingWatchHistory(this.engineCalls, {this.onWrite});

  final List<Object> engineCalls;

  /// Called at each write, after it is recorded.
  final void Function()? onWrite;

  final List<({int position, int duration, int engineCalls})> writes =
      <({int position, int duration, int engineCalls})>[];

  /// The places of those [writes] that brought the history to their title. The
  /// others only changed the place of a title that is in it.
  final List<int> moved = <int>[];

  /// The titles taken out, by their URL.
  final List<String> removed = <String>[];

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
  }) async {
    writes.add((
      position: position,
      duration: duration,
      engineCalls: engineCalls.length,
    ));
    if (moves) moved.add(position);
    onWrite?.call();
  }

  @override
  Future<void> removeFromHistory(String url) async => removed.add(url);
}

/// Every test that plays an episode to its duration reaches [PlaybackTracker]'s
/// terminal mark-watched. The real provider is built from
/// `storageServiceProvider`, which throws.
class QuietEpisodeWatch extends EpisodeWatchRepository {
  QuietEpisodeWatch() : super(NoStorage(), NoHistory(), _nothingChanged);

  static void _nothingChanged() {}

  @override
  Future<void> setWatched(
    String mainUrl,
    Episode episode,
    bool watched,
  ) async {}

  /// Null is "no explicit override", which sends `isWatched` on to the history
  /// repository. Overridden because the real one reads the raw store.
  @override
  bool? getExplicitState(String mainUrl, Episode episode) => null;
}

/// A download lookup that waits to be let go.
///
/// The next-episode path looks on disk before it resolves anything, so holding
/// that lookup open is how a test sees the screen mid-advance.
///
/// An engine of the port gets the next episode's links asked for ahead of time,
/// near this one's end, and that looks here too: a test that says "no advance"
/// there compares [lookups] before and after.
class GatedDownloads extends DownloadService {
  GatedDownloads(super.ref);

  final Completer<void> gate = Completer<void>();

  /// How often somebody has looked.
  int lookups = 0;

  @override
  Future<File?> getDownloadedFile(
    MultimediaItem item, {
    Episode? episode,
  }) async {
    lookups++;
    await gate.future;
    return null;
  }
}

/// Answers for everything the screen talks to beside its engine. The [film] is
/// what that plays, and brings the volume of the device with it.
void installEngineMocks({PlayedFilm? film}) {
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  if (film != null) {
    film.install();
    engineStandIn?.film = film;
  } else {
    messenger.setMockMethodCallHandler(
      PlayedFilm.deviceChannel,
      (call) async => null,
    );
  }
  messenger.setMockMessageHandler(
    wakelockToggle,
    (message) async => wakelockReply,
  );
  messenger.setMockMethodCallHandler(
    connectivityChannel,
    (call) async => <String>['wifi'],
  );
  messenger.setMockStreamHandler(
    connectivityStatus,
    MockStreamHandler.inline(onListen: (arguments, sink) {}),
  );
  // Read at every open by the buffer rule. A channel nobody answers never
  // completes in a widget test, so the open would wait for it forever; Linux
  // reads /proc/meminfo instead, which would be the test machine's.
  messenger.setMockMethodCallHandler(
    deviceMemoryChannel,
    (call) async => harnessMemory,
  );
  debugMeminfo = () => 'MemTotal: 4194304 kB\nMemAvailable: 2097152 kB\n';
}

/// The memory reading the harness's device answers with: 4 GB, half of it
/// free, so the buffer rule's cap is 256 MB. Linux's `/proc/meminfo` says the
/// same.
const Map<String, Object?> harnessMemory = <String, Object?>{
  'totalMb': 4096,
  'freeMb': 2048,
  'lowRam': false,
};

void removeEngineMocks() {
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(PlayedFilm.deviceChannel, null);
  messenger.setMockMessageHandler(wakelockToggle, null);
  messenger.setMockMethodCallHandler(pipChannel, null);
  messenger.setMockMethodCallHandler(connectivityChannel, null);
  messenger.setMockStreamHandler(connectivityStatus, null);
  messenger.setMockMethodCallHandler(deviceMemoryChannel, null);
  debugMeminfo = null;
}

/// The overlay's spinner never stops, so `pumpAndSettle` cannot be used once
/// the screen has reached the playing stage. A fixed run of frames drives the
/// same async gaps.
Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 12; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

/// The engine of the test that runs: see `support/engine_driver.dart`.
/// [pumpPlayer] puts it under the screen, and [sendSnapshot] with all that is
/// built on it speaks for it.
EngineStandIn? engineStandIn;

abstract interface class EngineStandIn implements FilmPlayer {
  /// Makes it the screen's engine.
  Override get asTheEngine;

  /// The place its source opens at, in milliseconds. Null for the start, and
  /// once it has a picture.
  int? get opensAt;

  /// What it plays: the tracks are this one's.
  set film(PlayedFilm film);
}

/// One report of the engine, as a case writes it.
Map<String, Object?> snapshot({
  String state = 'playing',
  int position = 1500,
  int duration = 0,
}) => <String, Object?>{
  'state': state,
  'position': position,
  'duration': duration,
  'volume': 100,
  'playbackSpeed': 1.0,
  'isSeekable': true,
  'isLive': false,
};

/// The engine reports [event] and nothing more, for tests that need to look at
/// the very next frame.
Future<void> sendSnapshot(
  WidgetTester tester,
  Map<String, Object?> event,
) async => engineStandIn!.say(event);

/// The engine reports [event], and time goes by for what follows it.
Future<void> sendEvent(WidgetTester tester, Map<String, Object?> event) async {
  await sendSnapshot(tester, event);
  await tester.pump(const Duration(milliseconds: 400));
}

/// The engine reports a position that has moved, which is the only thing the
/// screen accepts as proof that a frame exists. The first is at the place the
/// source was opened at.
Future<void> sendFirstFrame(WidgetTester tester) =>
    sendEvent(tester, snapshot(position: engineStandIn!.opensAt ?? 1500));

/// Every failure the screen has noticed, as its log has it: how it was noticed,
/// and what it was taken for.
List<String> loggedFailures() => [
  for (final event in QoeLog.latest!.events)
    if (event.kind == QoeEventKind.error && event.fields['sign'] != null)
      '${event.fields['sign']}: ${event.fields['detail']}',
];

/// Reveals the controls, if they have hidden, and advances their fade off zero.
///
/// Through the screen's own clock and not with a key press, so a test that only
/// needs the bars does not depend on what a key does while they are down. The
/// remote lands where that press would have put it.
Future<void> revealPlayerControls(WidgetTester tester) async {
  if (chromeShown(tester)) return;
  playerHooks(tester).debugChrome.poke();
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 1));
}

/// Back as the system delivers it, which the framework turns into a `popRoute`
/// on the navigation channel for PopScope to catch.
Future<void> sendBack(WidgetTester tester) async {
  await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
    SystemChannels.navigation.name,
    SystemChannels.navigation.codec.encodeMethodCall(
      const MethodCall('popRoute'),
    ),
    (_) {},
  );
  await tester.pump();
}

/// [overrides], and an answer for everything else around the player that they
/// leave out.
///
/// Riverpod rejects the same provider overridden twice in one scope, so every
/// default stands down when the caller brought its own.
List<Override> playerOverrides(
  List<Override> overrides, {
  required DeviceProfile profile,
  PlayerSettings settings = const PlayerSettings(),
}) {
  bool brought(Object provider) =>
      overrides.any((override) => override.origin == provider);

  return [
    if (!brought(deviceProfileProvider))
      deviceProfileProvider.overrideWithValue(AsyncValue.data(profile)),
    givenPlayerSettings(settings),
    // Nothing here goes near a plugin: either the item is direct or the
    // candidates are handed in already resolved, unless a test brings its own.
    if (!brought(activeProviderProvider))
      activeProviderProvider.overrideWithValue(null),
    if (!brought(historyRepositoryProvider))
      historyRepositoryProvider.overrideWithValue(NoHistory()),
    if (!brought(watchHistoryProvider))
      watchHistoryProvider.overrideWith(MuteWatchHistory.new),
    if (!brought(episodeWatchRepositoryProvider))
      episodeWatchRepositoryProvider.overrideWithValue(QuietEpisodeWatch()),
    // Every setting as it comes.
    if (!brought(preferencesProvider))
      preferencesProvider.overrideWithValue(MemoryPreferences()),
    // Nobody is signed in anywhere.
    if (!brought(secureStoreProvider))
      secureStoreProvider.overrideWithValue(MemorySecureStore()),
    if (!brought(watchTrackerProvider))
      watchTrackerProvider.overrideWithValue(FakeWatchTracker()),
    // A device with memory enough for everything the player draws.
    if (!brought(deviceFactsProvider))
      deviceFactsProvider.overrideWithValue(
        DeviceFacts(
          isTv: profile.isTv,
          isDesktopOs: profile.isDesktopOS,
          osLowRamFlag: false,
          is32BitUserland: false,
          totalRamMb: 8192,
        ),
      ),
    // No site asks for a check. A test that sets up the clearance means that.
    if (!brought(hostChecksProvider) && !Clearance.instance.isReady)
      hostChecksProvider.overrideWithValue(StandInHostChecks()),
    // As the setting comes: the next episode starts by itself.
    if (!brought(playsNextProvider)) playsNextProvider.overrideWithValue(true),
    // "Auto" of the subtitle language, in an app that speaks English.
    if (!brought(subtitleLanguagesProvider))
      subtitleLanguagesProvider.overrideWithValue(const ['en']),
    if (!brought(sideCarFetchProvider))
      sideCarFetchProvider.overrideWithValue(servedSubtitle),
    if (!brought(sourceCheckProvider))
      sourceCheckProvider.overrideWithValue(answeringCheck),
    if (!brought(nobodyThereProvider))
      nobodyThereProvider.overrideWithValue((_) async => false),
    if (!brought(answersOverIPv4Provider))
      answersOverIPv4Provider.overrideWithValue((_) async => false),
    ...overrides,
  ];
}

/// Stands the screen up and drives it to the point where the engine has its
/// source and owes a frame.
///
/// [pushed] puts a page under the player so a pop has somewhere to go and a
/// test can see that it went; the default hosts it as `home`, where Back
/// would leave the app instead.
///
/// Subtitle files are served by [servedSubtitle] unless [overrides] brings
/// its own `sideCarFetchProvider`.
///
/// The sync manager is stood up with no tracking services unless [overrides]
/// brings its own: the real one watches four services none of this plumbing
/// answers for, so the scrobble a snapshot with a real length triggers would
/// throw straight out of the controller's notifyListeners.
///
/// [settings] is a parameter rather than something a caller puts in
/// [overrides] because the default below is unconditional: Riverpod rejects
/// the same provider overridden twice in one scope, so a test that brought its
/// own `playerSettingsProvider` would throw instead of taking effect.
///
/// With [pushed] the player is a page over the app's first one, and with
/// [below] over that page too, as it is over the page of a title.
Future<void> pumpPlayer(
  WidgetTester tester, {
  List<StreamResult>? preloadedStreams,
  bool isPicked = false,
  bool isSavedCopy = false,
  MultimediaItem? item,
  Episode? episode,
  String? videoUrl,
  bool moreEpisodes = false,
  LaunchPicture? picture,
  LaunchStart? start,
  bool isTv = true,
  bool pushed = false,
  Widget? below,
  List<Override> overrides = const <Override>[],
  DeviceProfile? profile,
  PlayerSettings settings = const PlayerSettings(),
  Size panelPhysicalSize = tvSize,
  double panelDevicePixelRatio = 1,
}) async {
  // The panel arguments default to the harness size at density 1. They exist
  // for the one question that needs a real panel: the player reads the
  // physical height of the surface to decide how tall a rendition this device
  // may be handed, and 960x540 at density 1 is not a panel any device has.
  tester.view.physicalSize = panelPhysicalSize;
  tester.view.devicePixelRatio = panelDevicePixelRatio;
  addTearDown(tester.view.reset);

  final media =
      item ??
      MultimediaItem(
        title: 'Channel One',
        url: 'https://example.com/movie.mp4',
        posterUrl: '',
        // Direct only when there is nothing preloaded to prefer.
        provider: preloadedStreams == null ? 'Remote' : null,
      );
  final screen = PlayerScreen(
    item: media,
    videoUrl: videoUrl ?? 'https://example.com/movie.mp4',
    episode: episode,
    preloadedStreams: preloadedStreams,
    isPicked: isPicked,
    isSavedCopy: isSavedCopy,
    moreEpisodes: moreEpisodes,
    picture: picture,
    start: start,
  );
  final navigator = GlobalKey<NavigatorState>();
  final on = profile ?? DeviceProfile(isTv: isTv);
  final kit = NfTheme.build(
    device: on.isTv
        ? DeviceClass.tv
        : on.isDesktopOS
        ? DeviceClass.desktop
        : DeviceClass.phone,
  );

  await tester.pumpWidget(
    ProviderScope(
      overrides: playerOverrides(
        [?engineStandIn?.asTheEngine, ...overrides],
        profile: on,
        settings: settings,
      ),
      child: MaterialApp(
        // The kit's tokens, for the menus that open over the player.
        theme: ThemeData(extensions: kit.extensions.values),
        builder: aroundPages,
        // The app's own: a held OK or Space presses a button once.
        shortcuts: nfAppShortcuts(),
        navigatorKey: navigator,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: pushed ? const Scaffold(body: SizedBox.expand()) : screen,
      ),
    ),
  );
  for (final page in [?below, if (pushed) screen]) {
    unawaited(
      navigator.currentState!.push(
        MaterialPageRoute<void>(builder: (_) => page),
      ),
    );
  }
  // Resolution, the resume lookup and the open are all async gaps; so is the
  // push transition.
  await settle(tester);
}

/// What the app puts round its pages: its focus engine, its toasts, and its
/// artwork, whose pictures never come here.
Widget aroundPages(BuildContext context, Widget? page) => FocusEngine(
  child: NfToastHost(
    suppressed: const AlwaysStoppedAnimation(false),
    child: NfArtworkScope(
      resolver: const PassThroughArtworkUrlResolver(),
      cacheManager: SilentCacheManager(),
      child: page!,
    ),
  ),
);

/// Every subtitle file the screen reads, served from memory: one line, the
/// file's own name, on screen for the first ten hours. A test tells which
/// file is showing by finding its name.
Future<List<int>?> servedSubtitle(
  Uri url,
  Map<String, String>? headers,
) async =>
    utf8.encode('1\n00:00:00,000 --> 10:00:00,000\n${url.pathSegments.last}\n');
