import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_extensions/sky_extensions.dart' show CallScope;
import 'package:skystream/core/providers/device_info_provider.dart';
import 'package:skystream/core/services/download_service.dart';
import 'package:skystream/features/library/presentation/history_provider.dart';
import 'package:skystream/features/player/data/registry/base_provider.dart';
import 'package:skystream/features/player/data/registry/extension_manager.dart';
import 'package:skystream/features/player/presentation/player_keys.dart';
import 'package:skystream/features/player/data/player_platform_service.dart';
import 'package:skystream/features/player/presentation/screen/player_screen.dart';
import 'package:skystream/common/tracking/sync_progress_item.dart';
import 'package:skystream/common/tracking/watch_tracker.dart';

import '../../support/fake_watch_tracker.dart';
import 'support/engine_driver.dart';
import 'vlc_screen_harness.dart';

/// What Back hands back, and when: at the press, while the player's route is
/// still on its way out.
///
/// The route's exit transition runs 300 to 500 ms (450 on Android, 500 on iOS
/// and macOS), and everything here used to wait for it in `dispose`: the
/// handset stayed sideways, the status bar hidden and a desktop window full
/// screen until the transition had run, and only then began to turn, come
/// back or shrink. `dispose` still hands them back, for a route popped from
/// anywhere else.
const MethodChannel _window = MethodChannel('window_manager');

void main() => onEveryEngine(_cases);

void _cases() {
  late List<List<String>> pinned;
  late List<List<String>> overlays;
  late List<bool> fullScreenRequests;
  late bool windowIsFullScreen;

  setUp(() {
    installEngineMocks();
    pinned = <List<String>>[];
    overlays = <List<String>>[];
    fullScreenRequests = <bool>[];
    windowIsFullScreen = false;
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      switch (call.method) {
        case 'SystemChrome.setPreferredOrientations':
          pinned.add(List<String>.from(call.arguments as List<Object?>));
        // What SystemUiMode.manual sends: the bars to show.
        case 'SystemChrome.setEnabledSystemUIOverlays':
          overlays.add(List<String>.from(call.arguments as List<Object?>));
      }
      return null;
    });
    messenger.setMockMethodCallHandler(_window, (call) async {
      switch (call.method) {
        case 'isFullScreen':
          return windowIsFullScreen;
        case 'setFullScreen':
          windowIsFullScreen =
              (call.arguments as Map)['isFullScreen'] as bool? ?? false;
          fullScreenRequests.add(windowIsFullScreen);
      }
      return null;
    });
  });

  tearDown(() {
    removeEngineMocks();
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, null);
    messenger.setMockMethodCallHandler(_window, null);
  });

  /// A landscape film, held for as long as the settle asks, so the handset
  /// has been turned.
  Future<void> playLandscape(WidgetTester tester) async {
    await sendEvent(tester, <String, Object?>{
      ...snapshot(position: 1500),
      'videoSize': <String, Object?>{'width': 1920, 'height': 1080},
    });
    await tester.pump(
      PlayerPlatformService.shapeSettleDelay + const Duration(milliseconds: 1),
    );
  }

  Future<void> pumpPhone(WidgetTester tester) => pumpPlayer(
    tester,
    isTv: false,
    pushed: true,
    profile: const DeviceProfile(),
    panelPhysicalSize: const Size(1080, 1920),
    panelDevicePixelRatio: 3,
  );

  testWidgets('Back hands a turned handset back to the system as it is '
      'pressed', (tester) async {
    await pumpPhone(tester);
    await playLandscape(tester);
    expect(pinned, isNotEmpty, reason: 'the film turned the handset');
    pinned.clear();

    await sendBack(tester);

    expect(
      find.byType(PlayerScreen),
      findsOneWidget,
      reason: 'the route is still on its way out',
    );
    expect(pinned, [<String>[]]);

    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(PlayerScreen), findsNothing);
    expect(pinned, [
      <String>[],
    ], reason: 'handed back once, not again when the route has gone');
  }, variant: texturePlatform);

  testWidgets('a frame that arrives while the route leaves turns nothing', (
    tester,
  ) async {
    await pumpPhone(tester);
    await playLandscape(tester);
    pinned.clear();

    await sendBack(tester);
    // The engine plays on until the route has gone, and a tick still carries
    // the film's shape.
    await sendEvent(tester, <String, Object?>{
      ...snapshot(position: 2000),
      'videoSize': <String, Object?>{'width': 1920, 'height': 1080},
    });
    await tester.pump(
      PlayerPlatformService.shapeSettleDelay + const Duration(seconds: 1),
    );

    expect(find.byType(PlayerScreen), findsNothing);
    expect(pinned, [
      <String>[],
    ], reason: 'the page underneath must not be turned sideways');
  }, variant: texturePlatform);

  testWidgets('the arrow in the top bar leaves as it is pressed', (
    tester,
  ) async {
    await pumpPhone(tester);
    // The controls start hidden; a viewer brings them up to reach the arrow.
    await sendFirstFrame(tester);
    final arrow = find.byKey(PlayerKeys.backButton);
    expect(arrow.hitTestable(), findsOneWidget, reason: 'the bars are up');

    await tester.tap(arrow);
    // A frame, well inside the double-tap window.
    await tester.pump(const Duration(milliseconds: 50));

    expect(overlays, [
      ['SystemUiOverlay.top', 'SystemUiOverlay.bottom'],
    ], reason: 'the press waited for a second tap that never came');

    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(PlayerScreen), findsNothing);
  }, variant: texturePlatform);

  testWidgets('Back brings the status bar back as it is pressed', (
    tester,
  ) async {
    await pumpPhone(tester);
    await sendFirstFrame(tester);

    await sendBack(tester);

    expect(find.byType(PlayerScreen), findsOneWidget);
    expect(overlays, [
      ['SystemUiOverlay.top', 'SystemUiOverlay.bottom'],
    ]);

    await tester.pump(const Duration(seconds: 1));
  }, variant: texturePlatform);

  testWidgets('Back takes a desktop window out of full screen as it is '
      'pressed', (tester) async {
    windowIsFullScreen = true;
    await pumpPlayer(
      tester,
      isTv: false,
      pushed: true,
      profile: const DeviceProfile(isDesktopOS: true),
    );
    await sendFirstFrame(tester);

    await sendBack(tester);

    expect(find.byType(PlayerScreen), findsOneWidget);
    expect(fullScreenRequests, [false]);

    await tester.pump(const Duration(seconds: 1));
    expect(fullScreenRequests, [false]);
  }, variant: texturePlatform);

  // The page below shows where the title was left as soon as it is seen again,
  // and the engine plays on until this one has gone.
  group('what is over once the viewer leaves', () {
    late RecordingWatchHistory history;
    setUp(() {
      installEngineMocks();
      history = RecordingWatchHistory(engineCalls());
    });

    const token = 'https://site.test/film';
    final film = MultimediaItem(title: 'Film', url: token, posterUrl: '');
    final show = MultimediaItem(
      title: 'Show',
      url: 'https://site.test/show',
      posterUrl: '',
      contentType: MultimediaContentType.series,
      episodes: [
        for (var number = 1; number <= 2; number++)
          Episode(
            name: 'Ep $number',
            url: 'https://site.test/show/$number',
            season: 1,
            episode: number,
          ),
      ],
    );
    const link = StreamResult(url: 'https://cdn.test/a.mkv', source: 'A');

    testWidgets('Back stores the place and tells the trackers as it is '
        'pressed, and nothing after it', (tester) async {
      const length = 5400000;
      final steps = <String>[];
      history = RecordingWatchHistory(
        engineCalls(),
        onWrite: () => steps.add('place'),
      );
      await pumpPlayer(
        tester,
        isTv: false,
        pushed: true,
        overrides: [
          watchHistoryProvider.overrideWith(() => history),
          watchTrackerProvider.overrideWithValue(
            _Trackers(() => steps.add('trackers')),
          ),
        ],
      );
      await sendEvent(tester, snapshot(position: 600000, duration: length));
      // Too near to the last write to be one by itself.
      await sendEvent(tester, snapshot(position: 700000, duration: length));
      steps.clear();

      await sendBack(tester);
      expect(
        find.byType(PlayerScreen),
        findsOneWidget,
        reason: 'the route is still on its way out',
      );
      expect(steps, ['place', 'trackers']);
      expect(history.writes.last.position, 700000);

      // Far enough from the last write to be one by itself.
      await sendSnapshot(tester, snapshot(position: 2000000, duration: length));
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(PlayerScreen), findsNothing);
      expect(steps, ['place', 'trackers']);
    }, variant: texturePlatform);

    testWidgets('an episode that ends while the route leaves starts no other', (
      tester,
    ) async {
      GatedDownloads? downloads;
      await pumpPlayer(
        tester,
        isTv: false,
        pushed: true,
        item: show,
        episode: show.episodes!.first,
        videoUrl: show.episodes!.first.url,
        preloadedStreams: const [link],
        overrides: [
          watchHistoryProvider.overrideWith(() => history),
          downloadServiceProvider.overrideWith(
            (ref) => downloads = GatedDownloads(ref),
          ),
        ],
      );
      await sendFirstFrame(tester);
      await sendEvent(tester, snapshot(position: 1199000, duration: 1200000));

      await sendBack(tester);
      history.writes.clear();
      final lookups = downloads?.lookups;
      await sendSnapshot(tester, snapshot(state: 'ended'));
      await tester.pump(const Duration(milliseconds: 50));

      expect(find.byType(PlayerScreen), findsOneWidget);
      expect(
        downloads?.lookups,
        lookups,
        reason: 'where every advance looks first',
      );
      expect(history.writes, isEmpty, reason: 'nor is it the next to watch');
      await tester.pump(const Duration(seconds: 1));
    }, variant: texturePlatform);

    testWidgets('an episode change that Back comes into asks for no links', (
      tester,
    ) async {
      late GatedDownloads downloads;
      final provider = _Provider();
      await pumpPlayer(
        tester,
        isTv: false,
        pushed: true,
        item: show,
        episode: show.episodes!.first,
        videoUrl: show.episodes!.first.url,
        preloadedStreams: const [link],
        overrides: [
          activeProviderProvider.overrideWithValue(provider),
          downloadServiceProvider.overrideWith(
            (ref) => downloads = GatedDownloads(ref),
          ),
        ],
      );
      await sendFirstFrame(tester);
      await sendEvent(tester, snapshot(position: 1199000, duration: 1200000));
      await sendEvent(tester, snapshot(state: 'ended'));

      await sendBack(tester);
      downloads.gate.complete();
      await tester.pump(const Duration(milliseconds: 50));

      expect(find.byType(PlayerScreen), findsOneWidget);
      expect(provider.asked, isEmpty);
      await tester.pump(const Duration(seconds: 1));
    }, variant: texturePlatform);

    for (final (how, leave) in <(String, Future<void> Function(WidgetTester))>[
      ('Back', sendBack),
      (
        'a route that is taken away',
        (tester) => tester.pumpWidget(const SizedBox()),
      ),
    ]) {
      testWidgets('$how ends the ask for links, and an answer that comes all '
          'the same opens nothing', (tester) async {
        final provider = _Provider();
        await pumpPlayer(
          tester,
          pushed: true,
          item: film,
          videoUrl: token,
          overrides: [activeProviderProvider.overrideWithValue(provider)],
        );
        expect(provider.asked.single.isCancelled, isFalse);

        await leave(tester);
        expect(provider.asked.single.isCancelled, isTrue);

        provider.links.complete([link]);
        await tester.pump(const Duration(milliseconds: 50));
        await tester.pump(const Duration(seconds: 1));
        expect(engineOpens(), isEmpty);
      }, variant: texturePlatform);
    }

    testWidgets("Back while the other devices' places are still awaited: their "
        'answer is offered to nobody', (tester) async {
      final places = Completer<List<SyncProgressItem>>();
      await pumpPlayer(
        tester,
        isTv: false,
        pushed: true,
        item: film,
        videoUrl: token,
        preloadedStreams: const [link],
        overrides: [
          watchTrackerProvider.overrideWithValue(
            FakeWatchTracker()..places = () => places.future,
          ),
        ],
      );
      expect(engineOpens(), hasLength(1), reason: 'nobody waits');
      await sendFirstFrame(tester);

      await sendBack(tester);
      places.complete([
        SyncProgressItem(
          title: film.title,
          progressPercentage: 50,
          pausedAt: DateTime(2026),
          type: film.contentType,
        ),
      ]);
      await sendSnapshot(tester, snapshot(position: 3000, duration: 5400000));
      await tester.pump(const Duration(milliseconds: 50));

      expect(
        find.byType(PlayerScreen),
        findsOneWidget,
        reason: 'the route is still on its way out',
      );
      expect(find.byKey(PlayerKeys.goOnHint), findsNothing);
      await tester.pump(const Duration(seconds: 1));
      expect(engineOpens(), hasLength(1));
    }, variant: texturePlatform);
  });
}

/// A provider that answers once a test completes [links], and notes the scope
/// of each ask.
class _Provider extends SkyStreamProvider {
  final links = Completer<List<StreamResult>>();
  final asked = <CallScope>[];

  @override
  Future<List<StreamResult>> loadStreams(
    String url, {
    required CallScope scope,
  }) {
    asked.add(scope);
    return links.future;
  }

  @override
  String get packageName => 'com.skystream.fake';
  @override
  String get name => 'Fake';
  @override
  String? get checkSource => null;
}

/// Trackers that say when they are told that a viewing has ended.
class _Trackers extends FakeWatchTracker {
  _Trackers(this.onStop);

  final VoidCallback onStop;

  @override
  Future<void> scrobbleStop(
    MultimediaItem item,
    Episode? episode,
    double fraction, {
    required String sessionKey,
  }) async => onStop();
}
