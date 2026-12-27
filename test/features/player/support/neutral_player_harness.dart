/// The player screen on an engine that the test itself holds and speaks for.
///
/// The channels beside the engine are the screen harness's: a test file puts
/// them up with `installEngineMocks` and takes them down with
/// `removeEngineMocks`.
library;

import 'package:flutter/widgets.dart' show Size, Widget;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart' show Override;
import 'package:sky_core/sky_core.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';
import 'package:sky_player_platform_interface/testing.dart';
import 'package:skystream/core/providers/device_info_provider.dart';
import 'package:skystream/features/player/data/engine/player_engine_provider.dart';
import 'package:skystream/features/player/presentation/screen/player_screen.dart';
import 'package:skystream/features/settings/presentation/player_settings_provider.dart';

import '../../../support/fake_watch_tracker.dart';
import '../vlc_screen_harness.dart';

/// How long the film of these tests is: 5 % of it, which is how far it has to
/// move before a playing film is written again, is four and a half minutes.
const Duration filmLength = Duration(minutes: 90);

/// [pumpPlayer], with [engine] as the screen's engine.
///
/// The port's clock stands still, so a place in a test is the one the test
/// named, however long the test takes. [playFor] moves it.
Future<void> pumpPlayerOn(
  WidgetTester tester,
  FakePlayerEngine engine, {
  List<StreamResult>? preloadedStreams,
  bool isPicked = false,
  bool isSavedCopy = false,
  MultimediaItem? item,
  Episode? episode,
  String? videoUrl,
  LaunchPicture? picture,
  LaunchStart? start,
  bool isTv = true,
  bool pushed = false,
  Widget? below,
  List<Override> overrides = const <Override>[],
  PlayerSettings settings = const PlayerSettings(),
  DeviceProfile? profile,
  Size window = tvSize,
}) {
  debugMonotonicMicros = 0;
  addTearDown(() => debugMonotonicMicros = null);
  return pumpPlayer(
    tester,
    preloadedStreams: preloadedStreams,
    isPicked: isPicked,
    isSavedCopy: isSavedCopy,
    item: item,
    episode: episode,
    videoUrl: videoUrl,
    picture: picture,
    start: start,
    isTv: isTv,
    pushed: pushed,
    below: below,
    settings: settings,
    profile: profile,
    panelPhysicalSize: window,
    overrides: [
      playerEngineBuilderProvider.overrideWithValue(() => engine),
      ...overrides,
    ],
  );
}

/// One report of [engine], as the screen hears it. [window] makes it a live
/// stream with that stretch to seek in, [stretch] a film in the making of which
/// that is there. It calls live what it was told is, as the real engines do.
Future<void> report(
  WidgetTester tester,
  FakePlayerEngine engine, {
  PlaybackState state = PlaybackState.ready,
  bool paused = false,
  Duration position = const Duration(milliseconds: 1500),
  Duration duration = filmLength,
  Duration buffered = Duration.zero,
  (Duration, Duration)? window,
  (Duration, Duration)? stretch,
  Duration? behindLive,
  bool atLiveEdge = false,
  int height = 1080,
  int? width,
}) async {
  engine.emit(
    PlayerSnapshot(
      state: state,
      paused: paused,
      clock: PlaybackClock(
        anchor: position,
        anchorMicros: skyMonotonicMicros(),
        playing: state == PlaybackState.ready && !paused,
      ),
      duration: window == null && stretch == null ? duration : Duration.zero,
      buffered: buffered,
      volume: engine.current.volume,
      isSeekable: window != null || stretch != null || duration > Duration.zero,
      isLive: window != null || toldLive(engine),
      seekableStart: (window ?? stretch)?.$1,
      seekableEnd: (window ?? stretch)?.$2,
      liveOffset: behindLive,
      atLiveEdge: atLiveEdge,
      videoWidth: width ?? height * 16 ~/ 9,
      videoHeight: height,
    ),
  );
  // The report arrives in the first, and what it changed is drawn in the
  // second.
  await tester.pump();
  await tester.pump();
}

/// A seek of [engine]'s arrives: the film goes on from where it was sent. Until
/// then the next step counts as one that comes while a step is under way.
Future<void> seekArrives(WidgetTester tester, FakePlayerEngine engine) async {
  if (engine.current.state != PlaybackState.buffering) return;
  engine.emit(engine.current.copyWith(state: PlaybackState.ready));
  await tester.pump();
}

/// Whether [engine] was told that what it plays is live.
bool toldLive(FakePlayerEngine engine) => switch (engine.lastSource) {
  RemoteSource(:final isLiveHint) => isLiveHint ?? false,
  _ => false,
};

/// The first picture, and time for what follows it.
Future<void> firstFrame(WidgetTester tester, FakePlayerEngine engine) async {
  await report(tester, engine);
  await settle(tester);
}

/// A second goes by on the test's clock, [settle]'s part of it included.
Future<void> passSecond(WidgetTester tester) async {
  await tester.pump(const Duration(milliseconds: 400));
  await settle(tester);
}

/// [time] goes by, on the test's clock and on the port's: what plays goes on,
/// and the engine says nothing.
Future<void> playFor(WidgetTester tester, Duration time) async {
  const step = Duration(milliseconds: 250);
  for (var gone = Duration.zero; gone < time; gone += step) {
    debugMonotonicMicros = debugMonotonicMicros! + step.inMicroseconds;
    await tester.pump(step);
  }
}

/// What [engine] was told to open, in order: `open:<address>@<ms>`, with
/// `@default` for no place and `:paused` for one told not to play.
List<String> opens(FakePlayerEngine engine) => [
  for (final call in engine.calls)
    if (call.startsWith('open:')) call,
];

/// What [engine] was told, but for how high its subtitles stand and how they
/// look: both follow the bars, and on a phone the letters are smaller while the
/// discs are up.
List<String> told(FakePlayerEngine engine) => [
  for (final call in engine.calls)
    if (call != 'style' && !call.startsWith('insets:')) call,
];

/// The player's settings, to change them as the settings page does.
PlayerSettingsNotifier settingsOf(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(find.byType(PlayerScreen)))
        .read(playerSettingsProvider.notifier);

/// Trackers that are told, and tell nobody: each call with how much of the
/// title the viewer had seen, in per cent.
class RecordingTrackers extends FakeWatchTracker {
  final List<String> calls = <String>[];

  void _told(String what, double fraction) =>
      calls.add('$what:${(fraction * 100).round()}');

  @override
  Future<void> scrobbleStart(
    MultimediaItem item,
    Episode? episode,
    double fraction,
  ) async => _told('start', fraction);

  @override
  Future<void> scrobblePause(
    MultimediaItem item,
    Episode? episode,
    double fraction,
  ) async => _told('pause', fraction);

  @override
  Future<void> scrobbleStop(
    MultimediaItem item,
    Episode? episode,
    double fraction, {
    required String sessionKey,
  }) async => _told('stop', fraction);

  @override
  Future<void> markWatched(
    MultimediaItem item,
    Episode? episode, {
    required String sessionKey,
  }) async => calls.add('watched');
}

/// A store that answers with what the player wrote last into [history].
class WrittenHistory extends NoHistory {
  WrittenHistory(this.history);

  final RecordingWatchHistory history;

  @override
  ({int positionMs, int durationMs, int updatedAtMs})? placeOf(
    MultimediaItem item, [
    Episode? episode,
  ]) => switch (history.writes.lastOrNull) {
    final write? when episode == null => (
      positionMs: write.position,
      durationMs: write.duration,
      updatedAtMs: 0,
    ),
    _ => null,
  };
}
