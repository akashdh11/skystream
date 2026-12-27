/// When the player stores where the viewer is, and in which order it lets go
/// of everything when it is taken down.
///
/// While a title plays, the history gets a write only once the position has
/// moved by 5 % of the length. So each case plays to a position that is
/// written, then on to one that is not: the write it looks for is the second
/// one's, which only the moment itself can have asked for.
library;

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:skystream/core/models/torrent_status.dart';
import 'package:skystream/core/providers/device_info_provider.dart';
import 'package:skystream/core/services/torrent_service.dart';
import 'package:skystream/features/library/presentation/history_provider.dart';
import 'package:skystream/features/player/data/torrent_service_provider.dart';
import 'package:skystream/features/player/domain/qoe_log.dart';
import 'package:skystream/features/player/domain/side_car_subtitles.dart';
import 'package:skystream/features/player/domain/source_check.dart';
import 'package:skystream/features/player/presentation/player_keys.dart';
import 'package:skystream/features/player/data/player_platform_service.dart';
import 'package:skystream/features/player/application/source_check_provider.dart';
import 'package:skystream/common/tracking/watch_tracker.dart';
import 'package:wakelock_plus/wakelock_plus.dart';
import 'package:wakelock_plus_platform_interface/wakelock_plus_platform_interface.dart';
import 'package:window_manager/window_manager.dart';

import '../../support/fake_watch_tracker.dart';
import 'support/engine_driver.dart';
import 'support/player_finders.dart';
import 'vlc_screen_harness.dart';

/// Ninety minutes, in milliseconds: 5 % of it is four and a half minutes.
const int _length = 5400000;

void main() => onEveryEngine(_cases);

void _cases() {
  late RecordingWatchHistory history;

  setUp(() {
    installEngineMocks();
    history = RecordingWatchHistory(engineCalls());
  });
  tearDown(removeEngineMocks);

  /// The positions written, in milliseconds, in order.
  List<int> positions() => [for (final write in history.writes) write.position];

  /// Plays to 600 s, which is written, and on to 700 s, which is not. What was
  /// written until then is forgotten.
  Future<void> playPastAWrite(WidgetTester tester) async {
    await sendEvent(tester, snapshot(position: 600000, duration: _length));
    expect(positions(), [600000], reason: 'a write of the running film');
    await sendEvent(tester, snapshot(position: 700000, duration: _length));
    expect(positions(), [600000], reason: 'too near to the last write');
    history.writes.clear();
  }

  /// Calls [then] as [object] is disposed.
  void whenDisposed(Object object, VoidCallback then) {
    void look(ObjectEvent event) {
      if (event is ObjectDisposed && identical(event.object, object)) then();
    }

    FlutterMemoryAllocations.instance.addListener(look);
    addTearDown(() => FlutterMemoryAllocations.instance.removeListener(look));
  }

  testWidgets(
    'a pause writes the place it stands at, at once',
    variant: texturePlatform,
    (tester) async {
      await pumpPlayer(
        tester,
        overrides: [watchHistoryProvider.overrideWith(() => history)],
      );
      await playPastAWrite(tester);

      await pausePlayback(tester);
      await sendEvent(
        tester,
        snapshot(state: 'paused', position: 701000, duration: _length),
      );

      // The engine names the place playback goes on from, which is the one to
      // keep (`PlaybackHistory.headsFor`).
      expect(positions(), [701000]);
      expect(history.writes.single.duration, _length);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'the app going inactive writes at once, and its going to the background '
    'writes what has played since',
    variant: texturePlatform,
    (tester) async {
      await pumpPlayer(
        tester,
        overrides: [watchHistoryProvider.overrideWith(() => history)],
      );
      await playPastAWrite(tester);
      final binding = tester.binding;

      binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      expect(positions(), [700000]);

      // A window without the focus, and picture-in-picture, play on.
      await sendEvent(tester, snapshot(position: 800000, duration: _length));
      expect(positions(), [700000], reason: 'too near to the last write');
      binding
        ..handleAppLifecycleStateChanged(AppLifecycleState.hidden)
        ..handleAppLifecycleStateChanged(AppLifecycleState.paused);
      expect(positions(), [700000, 800000]);

      binding
        ..handleAppLifecycleStateChanged(AppLifecycleState.hidden)
        ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
        ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'a stream that ends early writes its last position at once',
    variant: texturePlatform,
    (tester) async {
      // Held back, so that recovery does not reopen the source yet: that
      // would write the position too.
      final check = Completer<CheckResult>();
      await pumpPlayer(
        tester,
        overrides: [
          watchHistoryProvider.overrideWith(() => history),
          sourceCheckProvider.overrideWithValue((_) => check.future),
        ],
      );
      await playPastAWrite(tester);

      // An engine that has stopped is at zero.
      await sendEvent(
        tester,
        snapshot(state: 'ended', position: 0, duration: _length),
      );

      expect(positions(), [700000]);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    "a failover writes the outgoing source's position before the next one "
    'opens',
    variant: texturePlatform,
    (tester) async {
      await pumpPlayer(
        tester,
        preloadedStreams: const <StreamResult>[
          StreamResult(url: 'https://a.test/film.m3u8', source: 'A'),
          StreamResult(url: 'https://b.test/film.m3u8', source: 'B'),
        ],
        overrides: [
          watchHistoryProvider.overrideWith(() => history),
          sourceCheckProvider.overrideWithValue(goneCheck),
        ],
      );
      await playPastAWrite(tester);

      await sendEvent(
        tester,
        snapshot(state: 'error', position: 0, duration: _length),
      );
      await settle(tester);
      await waitGone(tester);

      final next = callThatOpened('https://b.test/film.m3u8');
      expect(next, isNonNegative, reason: 'the next source has opened');
      expect(positions(), [700000]);
      expect(history.writes.single.engineCalls, lessThanOrEqualTo(next));
      await tester.pumpWidget(const SizedBox());
    },
  );

  for (final (how, leave) in <(String, Future<void> Function(WidgetTester))>[
    (
      'on Back',
      (tester) async {
        await sendBack(tester);
        await tester.pump(const Duration(seconds: 1));
      },
    ),
    (
      'and when its route is taken away',
      (tester) => tester.pumpWidget(const SizedBox()),
    ),
  ]) {
    testWidgets(
      'leaving writes the last position before the engine is disposed, $how',
      variant: texturePlatform,
      (tester) async {
        await pumpPlayer(
          tester,
          isTv: false,
          pushed: true,
          overrides: [watchHistoryProvider.overrideWith(() => history)],
        );
        await playPastAWrite(tester);

        await leave(tester);

        expect(find.byKey(PlayerKeys.screen), findsNothing);
        final gone = callThatLetGo();
        expect(gone, engineCalls().length - 1, reason: 'the last one');
        expect(positions(), [700000], reason: 'once, and nothing after');
        expect(history.writes.single.engineCalls, lessThanOrEqualTo(gone));
      },
    );
  }

  // At 85 % a film is taken out of the history. What is written of it comes
  // before that, however near to the last write, and its place alone after it.
  testWidgets(
    'leaving a finished film brings nothing back but its place',
    variant: texturePlatform,
    (tester) async {
      await pumpPlayer(
        tester,
        overrides: [watchHistoryProvider.overrideWith(() => history)],
      );
      Future<void> playTo(int position) =>
          sendEvent(tester, snapshot(position: position, duration: _length));

      // 81 % of it, 86 %, and 87 %.
      await playTo(4400000);
      expect(history.removed, isEmpty);
      await playTo(4650000);
      expect(history.removed, ['https://example.com/movie.mp4']);
      expect(history.moved, [4400000, 4650000]);
      await playTo(4700000);

      await tester.pumpWidget(const SizedBox());
      expect(history.moved, [4400000, 4650000]);
      expect(positions(), [4400000, 4650000, 4700000]);
      expect(history.removed, hasLength(1));
    },
  );

  /// Has [teardown] see the parts of the device that the player gives back.
  void watchTheDevice(WidgetTester tester, _Teardown teardown) {
    final saw = teardown.saw;
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockStreamHandler(
      connectivityStatus,
      MockStreamHandler.inline(
        onListen: (_, _) {},
        onCancel: (_) => saw('connectivity'),
      ),
    );
    const window = MethodChannel('window_manager');
    messenger.setMockMethodCallHandler(window, (call) async {
      if (call.method != 'isFullScreen') return null;
      saw('full screen');
      return false;
    });
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'SystemChrome.setPreferredOrientations') {
        saw('orientation');
      }
      if (call.method == 'SystemChrome.setEnabledSystemUIOverlays') {
        saw('system bars');
      }
      return null;
    });
    final wakelock = wakelockPlusPlatformInstance;
    wakelockPlusPlatformInstance = _Wakelock(() => saw('wakelock'));
    addTearDown(() {
      messenger
        ..setMockMethodCallHandler(window, null)
        ..setMockMethodCallHandler(SystemChannels.platform, null);
      wakelockPlusPlatformInstance = wakelock;
    });
  }

  /// Has [teardown] see the player's own parts go, now that they are there.
  void watchTheParts(WidgetTester tester, _Teardown teardown) {
    whenDisposed(
      playerHooks(tester).debugPanelData,
      () => teardown.saw("the panel's data"),
    );
    void sideCars(ObjectEvent event) {
      if (event is ObjectDisposed && event.object is SideCarSubtitles) {
        teardown.saw('the side-cars');
      }
    }

    FlutterMemoryAllocations.instance.addListener(sideCars);
    addTearDown(
      () => FlutterMemoryAllocations.instance.removeListener(sideCars),
    );
  }

  testWidgets('the player is taken down in order', variant: texturePlatform, (
    tester,
  ) async {
    final teardown = _Teardown(tester);
    history = RecordingWatchHistory(
      engineCalls(),
      onWrite: () => teardown.saw('the history'),
    );
    final torrents = _Torrents(teardown);
    final trackers = _Trackers(() => teardown.saw('the trackers'));
    watchTheDevice(tester, teardown);

    // On a phone. It plays a torrent, so the player holds the torrent server.
    await pumpPlayer(
      tester,
      isTv: false,
      profile: const DeviceProfile(),
      panelPhysicalSize: const Size(1080, 1920),
      panelDevicePixelRatio: 3,
      preloadedStreams: const <StreamResult>[
        StreamResult(url: 'magnet:?xt=urn:btih:film', source: 'A'),
      ],
      overrides: [
        watchHistoryProvider.overrideWith(() => history),
        watchTrackerProvider.overrideWithValue(trackers),
        torrentServiceProvider.overrideWithValue(torrents),
      ],
    );
    // A landscape film, for as long as it takes the player to turn the phone.
    const landscape = <String, Object?>{
      'videoSize': <String, Object?>{'width': 1920, 'height': 1080},
    };
    await sendEvent(tester, <String, Object?>{
      ...snapshot(position: 600000, duration: _length),
      ...landscape,
    });
    await tester.pump(PlayerPlatformService.shapeSettleDelay);
    await sendEvent(tester, <String, Object?>{
      ...snapshot(position: 700000, duration: _length),
      ...landscape,
    });

    watchTheParts(tester, teardown);
    teardown.engineIsGone = () => callThatLetGo() >= 0;
    history.writes.clear();
    final before = engineCalls().length;
    expect(windowManager.hasListeners, isTrue);
    teardown.watching = true;

    await tester.pumpWidget(const SizedBox());

    expect(teardown.steps, [
      "the window's events",
      'the history',
      'the trackers',
      "the panel's data",
      'the side-cars',
      'connectivity',
      'full screen',
      'orientation',
      'system bars',
      'the QoE record',
      'the engine',
      'wakelock',
    ]);
    expect(positions(), [700000]);
    expect(trackers.stops, [700000 / _length]);
    expect(
      teardown.pipAnswered.last,
      'connectivity',
      reason: 'picture-in-picture is let go before the window is',
    );
    expect(QoeLog.latest!.events.last.kind, QoeEventKind.end);
    expect(torrents.releases, [
      true,
    ], reason: 'once, and not while the engine still reads from it');
    expect(engineCalls().skip(before), [
      'dispose',
    ], reason: 'nothing stops it first');
  });
}

/// The steps of a teardown, in the order they show outside the player.
class _Teardown {
  _Teardown(this.tester);

  final WidgetTester tester;

  /// Off until the player goes: an open and a failover take some of the same
  /// steps.
  bool watching = false;

  final List<String> steps = <String>[];

  /// Whether the engine has gone, which nobody says.
  bool Function() engineIsGone = () => false;

  /// The steps at which somebody still answered for picture-in-picture.
  final List<String> pipAnswered = <String>[];

  void saw(String step) {
    if (!watching) return;
    // Some things go in silence, so every step asks whether they have gone.
    if (!windowManager.hasListeners) _once("the window's events");
    if (QoeLog.latest!.events.last.kind == QoeEventKind.end) {
      _once('the QoE record');
    }
    if (engineIsGone()) _once('the engine');
    unawaited(
      tester.binding.defaultBinaryMessenger.handlePlatformMessage(
        pipChannel.name,
        pipChannel.codec.encodeMethodCall(const MethodCall('anybody')),
        (reply) {
          if (reply != null) pipAnswered.add(step);
        },
      ),
    );
    steps.add(step);
  }

  void _once(String step) {
    if (!steps.contains(step)) steps.add(step);
  }
}

/// Trackers that are told when a viewing ends, and of nothing else.
class _Trackers extends FakeWatchTracker {
  _Trackers(this.onStop);

  final VoidCallback onStop;

  /// How far the viewer had come, of 1, for each time they were told.
  final List<double> stops = <double>[];

  @override
  Future<void> scrobbleStop(
    MultimediaItem item,
    Episode? episode,
    double fraction, {
    required String sessionKey,
  }) async {
    stops.add(fraction);
    onStop();
  }
}

class _Wakelock extends WakelockPlusPlatformInterface {
  _Wakelock(this.onRelease);

  final VoidCallback onRelease;

  @override
  Future<void> toggle({required bool enable}) async {
    if (!enable) onRelease();
  }

  @override
  Future<bool> get enabled async => false;
}

/// A torrent server that has every film at once.
class _Torrents extends Fake implements TorrentService {
  _Torrents(this.teardown);

  final _Teardown teardown;

  /// Whether the engine had gone, for each time the player let go.
  final List<bool> releases = <bool>[];

  @override
  String? get serverUrl => null;

  @override
  void bufferForNextStart({
    required int cacheMb,
    required int readAheadPercent,
  }) {}

  @override
  TorrentSettings? takeStartSettings() => null;

  @override
  Future<String?> getStreamUrl(
    String magnetLink, {
    ChooseTorrentVideo? choose,
  }) async => 'http://127.0.0.1:9/film/0';

  @override
  Future<TorrentStatus?> getCurrentStatus() async => null;

  @override
  Future<TorrentHold> hold(String holder) async =>
      TorrentHold.forTesting(holder);

  @override
  Future<void> release(TorrentHold claim) async =>
      releases.add(teardown.engineIsGone());

  @override
  Future<void> releaseExternal() async {}
}
