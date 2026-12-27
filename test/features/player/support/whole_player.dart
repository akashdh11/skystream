/// The whole player on the port's fake engine, as each kind of device shows it:
/// for what holds over all of its parts together.
library;

import 'package:flutter/foundation.dart'
    show TargetPlatform, debugDefaultTargetPlatformOverride;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart' show DeviceClass;
import 'package:riverpod_annotation/riverpod_annotation.dart' show Override;
import 'package:sky_core/sky_core.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';
import 'package:sky_player_platform_interface/testing.dart';
import 'package:skystream/core/models/torrent_status.dart';
import 'package:skystream/core/providers/device_info_provider.dart';
import 'package:skystream/core/services/download_service.dart';
import 'package:skystream/core/storage/history_repository.dart';
import 'package:skystream/features/player/application/player_session.dart';
import 'package:skystream/features/player/application/player_view_state.dart';
import 'package:skystream/features/settings/presentation/player_settings_provider.dart';
import 'package:skystream/features/skip/data/skip_service.dart';

import '../vlc_screen_harness.dart';
import 'film_session.dart';
import 'neutral_player_harness.dart';
import 'player_finders.dart';

/// A device somebody watches on, and how it is held.
enum Seat {
  phone(
    DeviceClass.phone,
    Size(844, 390),
    insets: EdgeInsets.fromLTRB(47, 0, 47, 21),
  ),
  uprightPhone(
    DeviceClass.phone,
    Size(390, 844),
    insets: EdgeInsets.fromLTRB(0, 47, 0, 34),
  ),
  tablet(
    DeviceClass.tablet,
    Size(1180, 820),
    insets: EdgeInsets.fromLTRB(0, 24, 0, 20),
  ),
  desktop(DeviceClass.desktop, Size(1280, 720)),
  tv(DeviceClass.tv, Size(960, 540));

  const Seat(this.device, this.window, {this.insets = EdgeInsets.zero});

  final DeviceClass device;
  final Size window;

  /// What a notch and the system's own bars take of it.
  final EdgeInsets insets;

  bool get isTouch =>
      device == DeviceClass.phone || device == DeviceClass.tablet;
}

/// A place the viewer has left the film at.
class _Left extends NoHistory {
  @override
  ({int positionMs, int durationMs, int updatedAtMs})? placeOf(
    MultimediaItem item, [
    Episode? episode,
  ]) => (
    positionMs: const Duration(minutes: 31).inMilliseconds,
    durationMs: filmLength.inMilliseconds,
    updatedAtMs: 0,
  );
}

final class WholePlayer {
  WholePlayer(
    this.seat, {
    this.episode,
    this.segments = const [],
    this.settings = const PlayerSettings(),
    this.leftAt = false,
    this.lookingBack = false,
    this.overrides = const [],
    EngineCapabilities capabilities = FakePlayerEngine.everything,
  }) : engine = FakePlayerEngine(capabilities: capabilities);

  final Seat seat;

  /// One of `film_session.dart`'s series, or null for a film.
  final Episode? episode;
  final List<SkipSegment> segments;
  final PlayerSettings settings;

  /// Whether the film was left at 31 minutes the last time.
  final bool leftAt;

  /// Whether a page lies under the player, which Back goes to.
  final bool lookingBack;
  final List<Override> overrides;
  final FakePlayerEngine engine;

  /// What the torrent server says, once [seeds] has been called.
  TorrentStatus? torrent;

  /// Asked for it each time instead, where it changes.
  TorrentStatus Function()? torrentSays;

  /// The page, up to the first picture where [plays].
  Future<void> open(WidgetTester tester, {bool plays = true}) async {
    FocusManager.instance.highlightStrategy = seat.isTouch
        ? FocusHighlightStrategy.alwaysTouch
        : FocusHighlightStrategy.alwaysTraditional;
    addTearDown(
      () => FocusManager.instance.highlightStrategy =
          FocusHighlightStrategy.automatic,
    );
    final insets = FakeViewPadding(
      left: seat.insets.left,
      top: seat.insets.top,
      right: seat.insets.right,
      bottom: seat.insets.bottom,
    );
    tester.view
      ..padding = insets
      ..viewPadding = insets;
    await pumpPlayerOn(
      tester,
      engine,
      item: episode == null
          ? MultimediaItem(
              title: 'Harbour Lights',
              url: 'https://site.test/film',
              posterUrl: '',
              provider: 'Remote',
            )
          : segments.isEmpty
          ? series
          : knownToIntroDb(series),
      episode: episode,
      videoUrl: episode?.url ?? 'https://site.test/film',
      preloadedStreams: const [
        StreamResult(url: 'https://site.test/a.mp4', source: 'One'),
        StreamResult(url: 'https://site.test/b.mp4', source: 'Two'),
      ],
      settings: settings,
      pushed: lookingBack,
      profile: DeviceProfile(
        isTv: seat.device == DeviceClass.tv,
        isDesktopOS: seat.device == DeviceClass.desktop,
      ),
      window: seat.window,
      overrides: [
        ...aroundFilm(
          stored: SkipsOn(),
          segments: segments,
          torrent: () => torrentSays?.call() ?? torrent,
        ),
        // The real one looks on the disk, which never answers in a test's time.
        downloadServiceProvider.overrideWith(
          (ref) => GatedDownloads(ref)..gate.complete(),
        ),
        if (leftAt) historyRepositoryProvider.overrideWithValue(_Left()),
        ...overrides,
      ],
    );
    if (!plays) return;
    await report(
      tester,
      engine,
      position: leftAt
          ? const Duration(minutes: 31)
          : const Duration(milliseconds: 1500),
    );
    await settle(tester);
    engine.calls.clear();
  }

  PlayerSession session(WidgetTester tester) =>
      playerHooks(tester).debugSession;
  PlayerViewState view(WidgetTester tester) => session(tester).viewState.value;

  /// The window gets another size, as it does in split screen and under a mouse.
  void resize(WidgetTester tester, Size window) =>
      tester.view.physicalSize = window;

  /// The controls go as their time runs out.
  Future<void> hide(WidgetTester tester) async {
    await tester.pump(const Duration(seconds: 4));
    await settle(tester);
    expect(playerHooks(tester).debugChrome.value, isFalse);
  }

  Future<void> key(WidgetTester tester, LogicalKeyboardKey key) async {
    await tester.sendKeyEvent(key, platform: 'android');
    await settle(tester);
  }

  /// The film comes from a torrent from now on.
  Future<void> seeds(WidgetTester tester, TorrentStatus status) async {
    torrent = status;
    final torrents = session(tester).torrent..start();
    await tester.pump(torrents.every);
    await settle(tester);
  }

  /// Near enough to the end for the card of the next episode.
  Future<void> nearTheEnd(WidgetTester tester) async {
    await report(
      tester,
      engine,
      position: filmLength - const Duration(seconds: 14),
    );
    await settle(tester);
  }

  /// To the end, and over it.
  Future<void> end(WidgetTester tester) async {
    await report(tester, engine, position: filmLength);
    engine.end();
    await settle(tester);
  }

  /// Android says that the app is the small window, or that it is not.
  Future<void> systemPip(WidgetTester tester, {required bool on}) =>
      _system(tester, MethodCall('pipModeChanged', on));

  /// Play in the small window, which is Android's own button.
  Future<void> systemPlays(WidgetTester tester) async {
    await _system(tester, const MethodCall('play'));
    await settle(tester);
  }

  Future<void> _system(WidgetTester tester, MethodCall call) =>
      tester.binding.defaultBinaryMessenger.handlePlatformMessage(
        pipChannel.name,
        pipChannel.codec.encodeMethodCall(call),
        (_) {},
      );
}

/// A test of [player] once it is open, with what a screen reader gets.
void playerTest(
  String name,
  WholePlayer Function() player,
  Future<void> Function(WidgetTester tester, WholePlayer player) body, {
  TargetPlatform? platform,
  bool plays = true,
  bool semantics = true,
}) => testWidgets(name, semanticsEnabled: semantics, (tester) async {
  final whole = player();
  debugDefaultTargetPlatformOverride =
      platform ??
      (whole.seat.device == DeviceClass.desktop
          ? TargetPlatform.windows
          : TargetPlatform.android);
  try {
    await whole.open(tester, plays: plays);
    await body(tester, whole);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  } finally {
    debugDefaultTargetPlatformOverride = null;
  }
});
