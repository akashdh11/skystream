/// Where the engine is told to draw the film's own lines on Android: under the
/// discs while those are up, smaller where they don't fit there, and as the
/// viewer has them again once the controls have gone.
library;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show SizedBox;
import 'package:sky_core/sky_core.dart'
    show Episode, MultimediaContentType, MultimediaItem, StreamResult;
import 'package:sky_player_platform_interface/testing.dart';
import 'package:skystream/features/player/presentation/player_keys.dart';
import 'package:skystream/features/player/presentation/screen/player_screen.dart';
import 'package:skystream/features/player/presentation/view_models/player_metrics.dart';
import 'package:skystream/features/player/presentation/view_models/player_stops.dart';
import 'package:skystream/features/settings/presentation/player_settings_provider.dart';

import '../support/neutral_player_harness.dart';
import '../support/player_finders.dart';
import '../vlc_screen_harness.dart';

const _sources = <StreamResult>[
  StreamResult(url: 'https://a.test/film.mp4', source: 'A'),
];
const _lying = Size(914, 411);
final _episodes = [
  for (final number in const [1, 2])
    Episode(
      name: 'Ep $number',
      url: 'https://a.test/watch/e$number',
      season: 1,
      episode: number,
    ),
];
final _show = MultimediaItem(
  title: 'Show',
  url: 'https://a.test/show',
  posterUrl: '',
  provider: 'Remote',
  contentType: MultimediaContentType.series,
  episodes: _episodes,
);
final _android = TargetPlatformVariant.only(TargetPlatform.android);

/// To where the card of the next episode is up.
Future<void> _toTheEnd(WidgetTester tester, FakePlayerEngine engine) async {
  const nearTheEnd = Duration(minutes: 89, seconds: 50);
  await playerHooks(tester).debugPlayback.seekTo(nearTheEnd);
  await report(tester, engine, position: nearTheEnd);
  await settle(tester);
}

void main() {
  late FakePlayerEngine engine;

  setUp(() {
    installEngineMocks();
    engine = FakePlayerEngine();
  });
  tearDown(removeEngineMocks);

  /// The film plays in [window] and the controls have gone. Nothing that was
  /// said until then counts.
  Future<void> play(
    WidgetTester tester, {
    Size window = _lying,
    bool isTv = false,
    PlayerSettings settings = const PlayerSettings(),
    MultimediaItem? item,
  }) async {
    await pumpPlayerOn(
      tester,
      engine,
      isTv: isTv,
      window: window,
      preloadedStreams: _sources,
      settings: settings,
      item: item,
      episode: item?.episodes?.first,
    );
    await firstFrame(tester, engine);
    playerHooks(tester).debugChrome.dismiss();
    await settle(tester);
    engine.calls.clear();
  }

  /// What the engine has been told of its lines since the last time.
  List<String> told() {
    final told = [
      for (final call in engine.calls)
        if (call == 'style' || call.startsWith('insets:'))
          call.split(':').first,
    ];
    engine.calls.clear();
    return told;
  }

  double inset() => double.parse(
    engine.calls.lastWhere((call) => call.startsWith('insets:')).split(':')[1],
  );

  /// That two full lines of the engine's letters end over the thumb and begin
  /// under the discs, [lift] from the lower edge.
  void expectClear(double lift) {
    const metrics = PlayerMetrics(device: DeviceClass.phone, window: _lying);
    final style = engine.lastStyle!;
    // The engine keeps the larger of the two gaps free (`gapPx`).
    final gap =
        _lying.height *
        [style.bottomOffsetFraction, lift].reduce((a, b) => a > b ? a : b);
    final end = _lying.height - gap;
    expect(end, lessThan(metrics.seekTrack.center.dy - 7));
    expect(
      end - 2 * 1.2 * 25 * style.fontScale,
      greaterThan(metrics.playDisc.bottom),
    );
  }

  testWidgets(
    'large lines that are raised to the middle come under the discs with the '
    'controls, and go back as those go, each told once',
    variant: _android,
    (tester) async {
      const settings = PlayerSettings(subtitleSize: 80, subtitleRaise: .5);
      await play(tester, settings: settings);
      final own = engine.lastStyle!;
      expect(own.fontScale, closeTo(80 / 22, .001));
      expect(own.bottomOffsetFraction, closeTo(.58, .001));

      await revealPlayerControls(tester);
      await settle(tester);
      final lift = inset();
      expectClear(lift);
      final small = engine.lastStyle!;
      // Nothing else of the look changes.
      expect(
        small.copyWith(
          fontScale: own.fontScale,
          bottomOffsetFraction: own.bottomOffsetFraction,
        ),
        own,
      );
      for (var second = 1; second < 3; second++) {
        await report(tester, engine, position: Duration(seconds: 2 + second));
      }
      expect(told(), unorderedEquals(['style', 'insets']));

      playerHooks(tester).debugChrome.dismiss();
      await settle(tester);
      expect(inset(), 0);
      expect(engine.lastStyle, own);
      expect(told(), unorderedEquals(['style', 'insets']));

      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'a size that is chosen while the controls are up counts once they have '
    'gone, and until then the lines stand clear at it',
    variant: _android,
    (tester) async {
      await play(tester, settings: const PlayerSettings(subtitleSize: 60));
      await revealPlayerControls(tester);
      final settings = ProviderScope.containerOf(
        tester.element(find.byType(PlayerScreen)),
      ).read(playerSettingsProvider.notifier);
      final lift = inset();
      final large = engine.lastStyle!.fontScale;
      told();

      // It is too large as well, so nothing changes yet.
      await settings.setSubtitleSize(40);
      await tester.pump();
      expect(engine.lastStyle!.fontScale, closeTo(large, .01));
      expectClear(lift);

      // This one has room, and is told at once.
      engine.calls.clear();
      await settings.setSubtitleSize(12);
      await tester.pump();
      expect(engine.lastStyle!.fontScale, closeTo(12 / 22, .001));
      expect(told().where((call) => call == 'style'), hasLength(1));

      await settings.setSubtitleSize(40);
      await tester.pump();
      playerHooks(tester).debugChrome.dismiss();
      await settle(tester);
      expect(engine.lastStyle!.fontScale, closeTo(40 / 22, .001));

      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'on a phone held upright the lines stand between the discs and the card of '
    'the next episode, as wide as the window',
    variant: _android,
    (tester) async {
      const upright = Size(411, 914);
      await play(tester, window: upright, item: _show);
      final own = engine.lastStyle!;
      await _toTheEnd(tester, engine);
      await revealPlayerControls(tester);
      await settle(tester);

      final card = tester.getRect(find.byKey(PlayerKeys.upNextCard));
      final insets = engine.calls.lastWhere(
        (call) => call.startsWith('insets:'),
      );
      // The controls' part alone: nothing is taken at the sides.
      expect(insets.split(':'), hasLength(2));
      final end = upright.height * (1 - inset());
      expect(end, lessThan(card.top));
      expect(end, greaterThan(card.top - 24));
      // Two full lines of it have four rows there.
      const metrics = PlayerMetrics(device: DeviceClass.phone, window: upright);
      final size = engine.lastStyle!.fontScale;
      expect(end - 4 * 1.2 * 25 * size, greaterThan(metrics.playDisc.bottom));
      expect(size, greaterThan(own.fontScale * .7));

      playerHooks(tester).debugChrome.dismiss();
      await settle(tester);
      expect(engine.lastStyle, own);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'on one that lies they stand beside the card, as small as the rows need '
    'that they have there',
    variant: _android,
    (tester) async {
      await play(
        tester,
        settings: const PlayerSettings(subtitleSize: 28),
        item: _show,
      );
      final own = engine.lastStyle!;
      await _toTheEnd(tester, engine);
      // With the controls gone nothing of it changes: they go above the card.
      expect(engine.lastStyle, own);
      await revealPlayerControls(tester);
      await settle(tester);

      final [bottom, left, right] = [
        for (final part
            in engine.calls
                .lastWhere((call) => call.startsWith('insets:'))
                .split(':')
                .skip(1))
          double.parse(part),
      ];
      final card = tester.getRect(find.byKey(PlayerKeys.upNextCard));
      expect(left, 0);
      expect(right, closeTo(1 - card.left / _lying.width, .001));

      const metrics = PlayerMetrics(device: DeviceClass.phone, window: _lying);
      final letters = 25 * engine.lastStyle!.fontScale;
      // `SubtitleLook.kt`: at the other side it keeps a rim of a twentieth. A line
      // of 42 letters is broken between two words.
      final room = _lying.width * (1 - right - .05);
      final full = 42 / 2 * letters;
      final rows = full <= room ? 1 : (full / (room * .85)).ceil();
      final end = _lying.height * (1 - bottom);
      expect(
        end - 2 * rows * 1.2 * letters,
        greaterThan(metrics.playDisc.bottom),
      );
      expect(letters, inExclusiveRange(11, 25 * own.fontScale));

      playerHooks(tester).debugChrome.dismiss();
      await settle(tester);
      expect(engine.lastStyle, own);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'beside the options panel the lines are as large as the viewer has them, '
    'and clear of it',
    variant: _android,
    (tester) async {
      await play(tester, settings: const PlayerSettings(subtitleSize: 60));
      final own = engine.lastStyle!;
      await revealPlayerControls(tester);
      expect(engine.lastStyle!.fontScale, lessThan(own.fontScale));
      await tester.tap(playerButton(PlayerStop.options));
      await settle(tester);
      final panel = find.byKey(PlayerKeys.panel);
      expect(panel, findsOneWidget);
      expect(engine.lastStyle, own);
      final insets = engine.calls.lastWhere(
        (call) => call.startsWith('insets:'),
      );
      final [bottom, left, right] = [
        for (final part in insets.split(':').skip(1)) double.parse(part),
      ];
      expect((bottom, left), (0, 0));
      // It is 340 wide on a phone that lies.
      expect(right, closeTo(340 / _lying.width, .001));
      await sendBack(tester);
      await settle(tester);
      expect(panel, findsNothing);
      // The controls' part alone, or none.
      expect(
        engine.calls.lastWhere((call) => call.startsWith('insets:')).split(':'),
        hasLength(2),
      );

      await tester.pumpWidget(const SizedBox());
    },
  );

  for (final (name, window, isTv) in const [
    ('on an upright phone', Size(411, 914), false),
    ('on a TV', Size(960, 540), true),
  ]) {
    testWidgets(
      '$name the bars lift the lines as ever, and their look stays',
      variant: _android,
      (tester) async {
        // A TV has no discs, so there it is so at every size.
        final settings = PlayerSettings(subtitleSize: isTv ? 80 : 22);
        await play(tester, window: window, isTv: isTv, settings: settings);
        await revealPlayerControls(tester);
        final bars = playerBarsHeight(
          window,
          device: isTv ? DeviceClass.tv : DeviceClass.phone,
          platform: TargetPlatform.android,
        );
        expect(inset(), closeTo(bars / window.height, .0001));
        expect(told(), ['insets']);
        playerHooks(tester).debugChrome.dismiss();
        await settle(tester);
        expect(told(), ['insets']);

        await tester.pumpWidget(const SizedBox());
      },
    );
  }
}
