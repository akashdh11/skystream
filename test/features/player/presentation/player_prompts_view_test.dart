// The player's questions on the screen: who has the focus, what a press asks
// for, when the next episode starts by itself, and where everything stands.
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nightfall/nightfall.dart'
    show
        NfArtwork,
        NfArtworkScope,
        NfButton,
        NfInteractive,
        PassThroughArtworkUrlResolver;
import 'package:sky_test/drawn_contrast.dart';
import 'package:sky_test/sky_test.dart' show skipGoldens;
import 'package:skystream/common/l10n/app_localizations_delegates.dart'
    show appLocalizationsDelegates;
import 'package:skystream/features/player/application/player_ui_controller.dart'
    show ChromeMode;
import 'package:skystream/features/player/domain/playback_value.dart';
import 'package:skystream/features/player/presentation/film_prompts.dart';
import 'package:skystream/features/player/presentation/input/film_focus.dart';
import 'package:skystream/features/player/presentation/input/player_focus.dart';
import 'package:skystream/features/player/presentation/player_keys.dart';
import 'package:skystream/features/player/presentation/screen/player_look.dart';
import 'package:skystream/features/player/presentation/screen/player_prompts_view.dart';
import 'package:skystream/features/player/presentation/view_models/player_metrics.dart';
import 'package:skystream/features/player/presentation/view_models/player_prompts.dart';
import 'package:skystream/features/player/presentation/view_models/player_shortcuts.dart';
import 'package:skystream/features/player/presentation/view_models/player_stops.dart';
import 'package:skystream/features/settings/settings.dart' show PlayerSettings;
import 'package:skystream/features/skip/data/skip_service.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';
import 'package:skystream/l10n/generated/app_localizations_en.dart';

import '../../../support/app_golden.dart' show loadAppTestFonts;
import '../../../support/silent_cache_manager.dart';
import '../support/effect_layers.dart';

final _l10n = AppLocalizationsEn();

const _windows = {
  DeviceClass.phone: Size(844, 390),
  DeviceClass.tablet: Size(1180, 820),
  DeviceClass.desktop: Size(1440, 810),
  DeviceClass.tv: Size(960, 540),
};

const _next = UpNextPrompt(
  title: 'The Hollow',
  number: 'S1 E4',
  length: '48 min',
  rating: '8.1',
  about: 'They go down the mountain, and find that somebody else did, too.',
);
const _long = UpNextPrompt(
  title: 'The One Where Everybody Finds Out That The Title Of It Runs On',
  number: 'S1 E4',
  length: '1 h 48 min',
  rating: '8.1',
  about:
      'They go down the mountain, and find that somebody else did, too, in the '
      'long unbroken takes that refuse whoever watches any relief at all, right '
      'through to the end.',
);
const _skip = SkipPrompt(said: 'Skip intro', to: Duration(seconds: 90));
const _ended = EndedPrompt(said: "You've finished Hollow Peak");
const _declined = EndedPrompt(
  above: 'Hollow Peak',
  said: "You've finished Whiteout",
  next: 'Next S1 E4',
);

const _plays = PlaybackValue(phase: PlaybackPhase.playing);
const _rests = PlaybackValue(phase: PlaybackPhase.paused);

class _Asked {
  final said = <String>[];

  void answer(PlayerPrompt? prompt, PlayerStop answer) =>
      said.add(switch (answer) {
        PlayerStop.playNext when prompt is EndedPrompt => 'next from ended',
        PlayerStop.playNext => 'play next',
        PlayerStop.notNext => 'not next',
        PlayerStop.startAgain => 'start again',
        PlayerStop.close => 'close',
        PlayerStop.skip => 'skip to ${(prompt! as SkipPrompt).to.inSeconds}',
        _ => fail('$answer answers nothing'),
      });
}

class _Player {
  _Player([this.device = DeviceClass.phone]);

  final DeviceClass device;
  final asked = _Asked();
  final focus = PlayerFocus();
  final mode = ValueNotifier(ChromeMode.hidden);
  final playback = ValueNotifier<PlaybackValue>(_plays);
  late final FilmPrompts prompts = FilmPrompts(
    playback: playback,
    focus: focus,
    device: () => device,
    onAnswer: (answer) => asked.answer(prompts.prompt, answer),
    onChip: () => asked.said.add('chip'),
  );
  final onFilm = <LogicalKeyboardKey>[];
  int touched = 0;

  Future<void> show(
    WidgetTester tester,
    PlayerPrompt? prompt, {
    Size? window,
    Locale locale = const Locale('en'),
    double textScale = 1,
    Color behind = const Color(0xFF808080),
  }) async {
    tester.view
      ..physicalSize = window ?? _windows[device]!
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    FocusManager.instance.highlightStrategy =
        FocusHighlightStrategy.alwaysTraditional;
    addTearDown(
      () => FocusManager.instance.highlightStrategy =
          FocusHighlightStrategy.automatic,
    );
    prompts.ask(prompt, null);
    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        locale: locale,
        // One of the app's languages Flutter knows by another name.
        localizationsDelegates: [
          AppLocalizations.delegate,
          ...appLocalizationsDelegates.skip(1),
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        // Its pictures never come here.
        builder: (context, child) => NfArtworkScope(
          resolver: const PassThroughArtworkUrlResolver(),
          cacheManager: SilentCacheManager(),
          child: child!,
        ),
        home: MediaQuery.withClampedTextScaling(
          minScaleFactor: textScale,
          maxScaleFactor: textScale,
          child: ColoredBox(
            color: behind,
            child: Focus(
              focusNode: focus.film,
              onKeyEvent: (film, event) => _onKey(event),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  GestureDetector(onTap: () => touched++),
                  PlayerPrompts(
                    device: device,
                    prompts: prompts,
                    mode: mode,
                    focus: focus,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
    expect(tester.takeException(), isNull);
  }

  /// As the player's own keys: what is the card's moves along it, OK on a button
  /// is the button's, and the film has the rest.
  KeyEventResult _onKey(KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    final answer = PlayerShortcuts.of(
      PlayerKey.flutter(event.logicalKey)!,
      KeyPhase.down,
      KeyScene(
        remote: device == DeviceClass.tv,
        focus: focus.onBars,
        onCard: focus.at?.onCard ?? false,
      ),
    );
    switch (answer.does) {
      case KeyDoes.press:
        return KeyEventResult.ignored;
      case KeyDoes.move:
        focus.move(answer.move!);
      case _:
        onFilm.add(event.logicalKey);
    }
    return KeyEventResult.handled;
  }

  Future<void> press(WidgetTester tester, LogicalKeyboardKey key) async {
    await tester.sendKeyEvent(key);
    await tester.pump();
  }

  /// Takes it off the screen, so that no clock of it runs on.
  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    prompts.dispose();
    focus.dispose();
  }
}

/// The button that says [label], on a card or in the middle.
Finder _button(String label) =>
    find.ancestor(of: find.text(label), matching: find.byType(NfInteractive));

/// What the card says while it starts by itself in so many seconds.
Finder _startsIn(int seconds) => find.text(_l10n.playerNextEpisodeIn(seconds));

final _card = find.byKey(PlayerKeys.upNextCard);

/// What the button that has the focus says, or null.
String? _focused(WidgetTester tester) {
  final button = FocusManager.instance.primaryFocus?.context
      ?.findAncestorWidgetOfExactType<NfInteractive>();
  if (button == null) return null;
  final said = find.descendant(
    of: find.byWidget(button),
    matching: find.byType(Text),
  );
  return tester.widget<Text>(said).data;
}

/// Phones people have, held sideways and upright.
const _phones = [
  Size(568, 320),
  Size(640, 360),
  Size(740, 360),
  Size(800, 360),
  Size(844, 390),
  Size(915, 412),
  Size(320, 568),
  Size(360, 780),
  Size(412, 915),
];

const _longer = UpNextPrompt(
  title: 'The One Where Everybody Finds Out That The Title Runs On',
  number: 'S1 E4',
  length: '1 h 48 min',
  rating: '8.1',
  about: 'They go down the mountain, and find that somebody else did, too.',
);

/// How long what stands in the corner takes from there to above the seek bar.
const _slides = Duration(milliseconds: 200);

/// How many times as large as it was laid out [what] is drawn.
double _drawnAt(WidgetTester tester, Finder what) =>
    tester.renderObject(what).getTransformTo(null).getMaxScaleOnAxis();

void main() {
  // As wide as the viewer's text is.
  setUpAll(loadAppTestFonts);

  testWidgets('with nothing to ask there is nothing', (tester) async {
    final player = _Player();
    await player.show(tester, null);
    expect(find.byType(PlayerLook), findsNothing);
    await player.close(tester);
  });

  group('up next', () {
    testWidgets('starts by itself after fifteen seconds, and once', (
      tester,
    ) async {
      final player = _Player();
      await player.show(tester, _next);
      expect(_startsIn(15), findsOneWidget);
      await tester.pump(const Duration(seconds: 1));
      expect(_startsIn(14), findsOneWidget);
      await tester.pump(const Duration(seconds: 13));
      expect(player.asked.said, isEmpty);
      await tester.pump(const Duration(seconds: 1));
      expect(player.asked.said, ['play next']);

      // Whatever comes before it goes: nothing starts a second time.
      await tester.tap(_button(_l10n.playNow));
      await tester.tap(_button('Cancel'));
      await tester.pump(const Duration(minutes: 1));
      expect(player.asked.said, ['play next']);
      await player.close(tester);
    });

    // White over white is no answer to a mouse or a press.
    testWidgets('its white button darkens under a mouse and a press', (
      tester,
    ) async {
      final player = _Player(DeviceClass.desktop);
      await player.show(tester, _next);
      for (final (label, darkens) in [
        (_l10n.playNow, true),
        ('Cancel', false),
      ]) {
        final layer = tester
            .widget<InkWell>(
              find.descendant(
                of: _button(label),
                matching: find.byType(InkWell),
              ),
            )
            .overlayColor!;
        for (final state in [WidgetState.hovered, WidgetState.pressed]) {
          final color = layer.resolve({state})!;
          expect(color.a, greaterThan(0), reason: '$label, $state');
          expect(
            color.computeLuminance() < 0.5,
            darkens,
            reason: '$label, $state',
          );
        }
      }
      await player.close(tester);
    });

    for (final (what, rests) in [
      ('is paused', _rests),
      ('waits for data', _plays.copyWith(stalled: true)),
    ]) {
      testWidgets('waits while the film $what', (tester) async {
        final player = _Player();
        await player.show(tester, _next);
        await tester.pump(const Duration(seconds: 5));
        expect(_startsIn(10), findsOneWidget);
        player.playback.value = rests;
        await tester.pump(const Duration(minutes: 5));
        expect(_startsIn(10), findsOneWidget);
        expect(player.asked.said, isEmpty);
        player.playback.value = _plays;
        await tester.pump(const Duration(seconds: 10));
        expect(player.asked.said, ['play next']);
        await player.close(tester);
      });
    }

    testWidgets('gives whoever goes back the seconds once more', (
      tester,
    ) async {
      PlaybackValue at(int milliseconds) =>
          _plays.copyWith(position: Duration(milliseconds: milliseconds));
      final player = _Player()..playback.value = at(100000);
      await player.show(tester, _next);
      await tester.pump(const Duration(seconds: 12));
      expect(_startsIn(3), findsOneWidget);
      // An engine that isn't sure where it is.
      player.playback.value = at(112000);
      player.playback.value = at(111600);
      await tester.pump();
      expect(_startsIn(3), findsOneWidget);
      player.playback.value = at(102000);
      await tester.pump();
      expect(_startsIn(15), findsOneWidget);
      await tester.pump(const Duration(seconds: 14));
      expect(player.asked.said, isEmpty);
      await player.close(tester);
    });

    testWidgets('waits from the start under a paused film', (tester) async {
      final player = _Player()..playback.value = _rests;
      await player.show(tester, _next);
      await tester.pump(const Duration(minutes: 1));
      expect(_startsIn(15), findsOneWidget);
      expect(player.asked.said, isEmpty);
      await player.close(tester);
    });

    testWidgets('what becomes known of it later doesn\'t begin it anew', (
      tester,
    ) async {
      final player = _Player(DeviceClass.tablet);
      await player.show(
        tester,
        const UpNextPrompt(title: 'The Hollow', number: 'S1 E4'),
      );
      await tester.pump(const Duration(seconds: 6));
      await player.show(tester, _next);
      expect(find.text('S1 E4 · 48 min'), findsOneWidget);
      expect(_startsIn(9), findsOneWidget);

      await player.show(
        tester,
        const UpNextPrompt(title: 'The Way Down', number: 'S1 E5'),
      );
      expect(_startsIn(15), findsOneWidget);
      await player.close(tester);
    });

    testWidgets('nothing starts while it is covered, and it counts anew then', (
      tester,
    ) async {
      final player = _Player();
      await player.show(tester, _next);
      await tester.pump(const Duration(seconds: 10));
      // The screen is locked, a panel opens, or the film goes into its small
      // window.
      await player.show(tester, null);
      await tester.pump(const Duration(minutes: 1));
      expect(player.asked.said, isEmpty);
      await player.show(tester, _next);
      expect(_startsIn(15), findsOneWidget);
      await player.close(tester);
    });

    testWidgets('nothing of it shows, and nothing starts, while somebody drags '
        'the thumb of the seek bar', (tester) async {
      final player = _Player();
      await player.show(tester, _next);
      await tester.pump(const Duration(seconds: 5));
      player.prompts.dragged = true;
      await tester.pump();
      await tester.pump();
      expect(_card, findsNothing);
      expect(player.prompts.cornerAt.value, isNull);
      await tester.pump(const Duration(minutes: 1));
      expect(player.asked.said, isEmpty);

      player.prompts.dragged = false;
      await tester.pump();
      await tester.pump();
      expect(_card, findsOneWidget);
      expect(_startsIn(10), findsOneWidget);
      expect(player.prompts.cornerAt.value, tester.getRect(_card));
      await player.close(tester);
    });

    testWidgets('a No stops it', (tester) async {
      final player = _Player();
      await player.show(tester, _next);
      await tester.tap(_button('Cancel'));
      await tester.pump(const Duration(minutes: 1));
      expect(player.asked.said, ['not next']);
      await player.close(tester);
    });

    testWidgets('switched off, it says no time, and nothing starts', (
      tester,
    ) async {
      final player = _Player();
      await player.show(
        tester,
        const UpNextPrompt(title: 'The Hollow', counts: false),
      );
      expect(find.text(_l10n.playerNextEpisode), findsOneWidget);
      expect(_startsIn(15), findsNothing);
      await tester.pump(const Duration(minutes: 5));
      expect(player.asked.said, isEmpty);
      await tester.tap(_button(_l10n.playNow));
      expect(player.asked.said, ['play next']);
      await player.close(tester);
    });

    testWidgets('on a TV "Play Now" has the focus, and keeps the arrows', (
      tester,
    ) async {
      final player = _Player(DeviceClass.tv);
      await player.show(tester, _next);
      expect(_focused(tester), _l10n.playNow);
      await player.press(tester, LogicalKeyboardKey.arrowUp);
      await player.press(tester, LogicalKeyboardKey.arrowRight);
      expect(_focused(tester), 'Cancel');
      await player.press(tester, LogicalKeyboardKey.arrowDown);
      expect(_focused(tester), 'Cancel');
      expect(player.onFilm, isEmpty);

      // What the bars do under it moves nothing.
      player.focus
        ..present(
          device: DeviceClass.tv,
          controls: true,
          rows: const [
            [PlayerStop.playPause],
          ],
        )
        ..enter(WayIn.ok);
      await tester.pump();
      await tester.pump();
      expect(_focused(tester), 'Cancel');

      await player.press(tester, LogicalKeyboardKey.select);
      expect(player.asked.said, ['not next']);
      await player.close(tester);
    });

    testWidgets('on a desktop nothing takes the focus, but Tab goes there', (
      tester,
    ) async {
      final player = _Player(DeviceClass.desktop);
      await player.show(tester, _next);
      expect(_focused(tester), isNull);
      expect(player.focus.film.hasPrimaryFocus, isTrue);
      await player.press(tester, LogicalKeyboardKey.space);
      expect(player.onFilm, [LogicalKeyboardKey.space]);

      player.focus.enter(WayIn.tab);
      await tester.pump();
      expect(_focused(tester), _l10n.playNow);
      await player.press(tester, LogicalKeyboardKey.tab);
      expect(_focused(tester), 'Cancel');
      // The rest is the player's still.
      await player.press(tester, LogicalKeyboardKey.escape);
      await player.press(tester, LogicalKeyboardKey.keyN);
      expect(player.onFilm.skip(1), [
        LogicalKeyboardKey.escape,
        LogicalKeyboardKey.keyN,
      ]);
      await player.close(tester);
    });

    testWidgets('gives the focus back to the film as it goes', (tester) async {
      final player = _Player(DeviceClass.tv);
      await player.show(tester, _next);
      expect(_focused(tester), _l10n.playNow);
      await player.show(tester, null);
      await tester.pump();
      expect(player.focus.film.hasPrimaryFocus, isTrue);
      await player.close(tester);
    });

    for (final (language, next) in const [
      ('en', _next),
      ('en', _longer),
      ('kn', _longer),
      ('ar', _next),
    ]) {
      testWidgets('on a phone it is whole, of the size the viewer has set, and '
          'leaves all three discs free: $language, ${next.title}', (
        tester,
      ) async {
        for (final window in _phones) {
          for (final scale in const [1.0, 1.3, 2.0]) {
            final why = '$window at $scale';
            final player = _Player()..mode.value = ChromeMode.full;
            await player.show(
              tester,
              next,
              window: window,
              textScale: scale,
              locale: Locale(language),
            );
            final metrics = PlayerMetrics(
              device: DeviceClass.phone,
              window: window,
              textScaler: TextScaler.linear(scale),
            );
            final card = tester.getRect(_card);
            expect(metrics.clearsDiscs(card), isTrue, reason: '$why: $card');
            expect(
              card.top,
              greaterThan(metrics.titleBand.bottom),
              reason: why,
            );
            expect(card.bottom, lessThan(metrics.seekTrack.top), reason: why);
            expect(
              card.left,
              greaterThanOrEqualTo(metrics.side - 0.001),
              reason: why,
            );
            expect(
              card.right,
              lessThanOrEqualTo(window.width - metrics.side + 0.001),
              reason: why,
            );

            final answers = find.descendant(
              of: _card,
              matching: find.byType(NfInteractive),
            );
            expect(answers, findsNWidgets(2));
            final pressed = [
              for (final answer in answers.evaluate())
                tester.getRect(find.byWidget(answer.widget)),
            ];
            expect(pressed.first.overlaps(pressed.last), isFalse, reason: why);
            // How wide an answer can be: on a phone held sideways the card is
            // beside the discs.
            final most =
                (metrics.twoRows
                    ? window.width - 2 * metrics.side
                    : window.width -
                          metrics.side -
                          metrics.forwardDisc.right -
                          metrics.discGap) -
                2 * metrics.nextInset -
                1;
            for (final answer in answers.evaluate()) {
              final one = find.byWidget(answer.widget);
              final rect = tester.getRect(one);
              expect(_drawnAt(tester, one), 1, reason: why);
              expect(rect.height, greaterThanOrEqualTo(48), reason: why);
              expect(card.expandToInclude(rect), card, reason: why);
              final said = tester.renderObject<RenderParagraph>(
                find.descendant(of: one, matching: find.byType(RichText)).last,
              );
              // Whole, unless the two are as wide as the window lets them be.
              final taken = pressed.first.top == pressed.last.top
                  ? pressed.first.expandToInclude(pressed.last).width
                  : rect.width;
              expect(
                said.didExceedMaxLines && taken < most.floor(),
                isFalse,
                reason: why,
              );
              expect(said.textScaler, TextScaler.linear(scale));
            }

            // What plays next, and when, can be read without scrolling, but for
            // the largest type in the lowest windows. Where there is little room
            // it isn't said when: "Play now" shows it as well.
            if (scale == 2 && window.height <= 360 ||
                scale > 1 && window.shortestSide <= 320) {
              await player.close(tester);
              continue;
            }
            final l10n = lookupAppLocalizations(Locale(language));
            for (final said in [
              find.textContaining(next.title.substring(0, 8)),
              if (window.shortestSide > 320 &&
                  (window.height > 640 || window.width > 640 * scale) &&
                  !(language != 'en' && scale == 2))
                find.text(l10n.playerNextEpisodeIn(15)),
            ]) {
              expect(said, findsOneWidget, reason: why);
              expect(_drawnAt(tester, said), 1, reason: why);
              expect(
                card.expandToInclude(tester.getRect(said)),
                card,
                reason: why,
              );
            }
            expect(
              tester
                  .state<ScrollableState>(
                    find.descendant(
                      of: _card,
                      matching: find.byType(Scrollable),
                    ),
                  )
                  .position
                  .maxScrollExtent,
              0,
              reason: why,
            );
            await player.close(tester);
          }
        }
      });
    }

    testWidgets('on a phone held upright it stands below the picture, and does '
        'not move with the controls', (tester) async {
      final player = _Player()..mode.value = ChromeMode.full;
      const window = Size(360, 780);
      await player.show(tester, _next, window: window);
      const metrics = PlayerMetrics(device: DeviceClass.phone, window: window);
      final card = tester.getRect(_card);
      expect(card.top, greaterThan(metrics.playDisc.bottom));
      expect(card.left, metrics.seekTrack.left);
      expect(card.right, metrics.seekTrack.right);
      expect(find.text('S1 E4 · 48 min'), findsOneWidget);
      player.mode.value = ChromeMode.hidden;
      await tester.pump();
      await tester.pump(_slides);
      expect(tester.getRect(_card), card);
      await player.close(tester);
    });

    testWidgets('has one place: where the seek bar ends, over it while it is '
        'up, large type too', (tester) async {
      for (final MapEntry(key: device, value: window) in _windows.entries) {
        for (final (scale, next, language) in const [
          (1.0, _next, 'en'),
          (2.0, _next, 'en'),
          (1.0, _long, 'en'),
          (1.0, _next, 'ar'),
        ]) {
          final why = '$device at $scale, $language, ${next.title}';
          final player = _Player(device)..mode.value = ChromeMode.full;
          await player.show(
            tester,
            next,
            textScale: scale,
            locale: Locale(language),
          );
          final metrics = PlayerMetrics(
            device: device,
            window: window,
            textScaler: TextScaler.linear(scale),
          );
          double edge(Rect card) =>
              language == 'ar' ? card.left : window.width - card.right;
          final up = tester.getRect(_card);
          expect(edge(up), moreOrLessEquals(metrics.side), reason: why);
          expect(
            up.bottom,
            moreOrLessEquals(window.height - metrics.askBottom(bars: true)),
            reason: why,
          );
          expect(up.top, greaterThan(metrics.titleBand.bottom), reason: why);
          expect(metrics.clearsDiscs(up), isTrue, reason: why);

          player.mode.value = ChromeMode.hidden;
          await tester.pump();
          await tester.pump(_slides);
          final down = tester.getRect(_card);
          expect(edge(down), moreOrLessEquals(metrics.side), reason: why);
          expect(down.bottom, greaterThan(up.bottom), reason: why);
          expect(down.size, up.size, reason: why);
          expect(
            (Offset.zero & window).expandToInclude(down),
            Offset.zero & window,
            reason: why,
          );
          await player.close(tester);
        }
      }
    });

    testWidgets('slides there with the controls, but on a TV it is there at '
        'once', (tester) async {
      for (final (device, slides) in const [
        (DeviceClass.phone, true),
        (DeviceClass.desktop, true),
        (DeviceClass.tv, false),
      ]) {
        final player = _Player(device);
        await player.show(tester, _next);
        final down = tester.getRect(_card);
        expect(player.prompts.cornerAt.value, down);
        player.mode.value = ChromeMode.full;
        await tester.pump();
        await tester.pump(_slides ~/ 2);
        final between = tester.getRect(_card);
        // What keeps clear of it needn't follow it on its way.
        final end = player.prompts.cornerAt.value!;
        expect(end.bottom, lessThan(down.bottom), reason: '$device');
        if (slides) {
          expect(between.bottom, greaterThan(end.bottom), reason: '$device');
          expect(between.bottom, lessThan(down.bottom), reason: '$device');
        } else {
          expect(between, end, reason: '$device');
        }
        await tester.pump(_slides);
        expect(tester.getRect(_card), end, reason: '$device');
        await player.close(tester);
      }
    });

    testWidgets('neither answer is cut, in any language of the app', (
      tester,
    ) async {
      for (final locale in AppLocalizations.supportedLocales) {
        final l10n = lookupAppLocalizations(locale);
        for (final device in DeviceClass.values) {
          final player = _Player(device);
          await player.show(tester, _next, locale: locale);
          for (final said in [
            for (final answer in _next.answers) _next.label(answer, l10n),
            l10n.playerNextEpisodeIn(15),
          ]) {
            final text = tester.renderObject<RenderParagraph>(find.text(said));
            expect(
              text.didExceedMaxLines,
              isFalse,
              reason: '$said, $device, $locale',
            );
          }
          await player.close(tester);
        }
      }
    });

    testWidgets('a picture that is not there leaves no hole', (tester) async {
      final player = _Player(DeviceClass.tv);
      final still = find.descendant(
        of: _card,
        matching: find.byType(NfArtwork),
      );
      await player.show(
        tester,
        const UpNextPrompt(
          title: 'The Hollow',
          number: 'S1 E4',
          still: 'https://site.test/still.jpg',
        ),
      );
      final title = find.text('The Hollow');
      final card = tester.getRect(_card);
      final picture = tester.getRect(still);
      expect(tester.getRect(title).left, greaterThan(picture.right));
      final edge = tester.widget<DecoratedBox>(_card).decoration;
      expect((edge as BoxDecoration).border, isNull);
      expect(edge.boxShadow, isNull);
      await player.show(
        tester,
        const UpNextPrompt(title: 'The Hollow', number: 'S1 E4'),
      );
      expect(still, findsNothing);
      expect(tester.getRect(_card).width, card.width);
      expect(tester.getRect(title).left, picture.left);
      await player.close(tester);
    });

    testWidgets('only the time and "Play now" are drawn anew, once a second', (
      tester,
    ) async {
      final player = _Player();
      await player.show(tester, _next);
      RenderRepaintBoundary round(Finder part) => tester.renderObject(
        find.ancestor(of: part, matching: find.byType(RepaintBoundary)).first,
      );
      int drawn(RenderRepaintBoundary part) =>
          part.debugSymmetricPaintCount + part.debugAsymmetricPaintCount;
      final parts = [
        round(_startsIn(15)),
        round(find.text(_l10n.playNow)),
        round(find.text('Cancel')),
        round(_card),
      ];
      expect(parts.take(2), everyElement(isNot(parts.last)));
      final before = parts.map(drawn).toList();
      for (var frame = 0; frame < 30; frame++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(_startsIn(12), findsOneWidget);
      expect(
        [for (final (i, part) in parts.indexed) drawn(part) - before[i]],
        [3, 3, 0, 0],
      );
      await player.close(tester);
    });

    testWidgets('"Play now" fills up as its time goes, from the start of its '
        'line', (tester) async {
      for (final device in const [DeviceClass.phone, DeviceClass.tv]) {
        for (final language in const ['en', 'ar']) {
          final player = _Player(device);
          await player.show(tester, _next, locale: Locale(language));
          await tester.pump(const Duration(seconds: 5));
          final l10n = lookupAppLocalizations(Locale(language));
          final play = find
              .ancestor(
                of: find.text(l10n.playNow),
                matching: find.byType(CustomPaint),
              )
              .first;
          final Size(:width, :height) = tester.getSize(play);
          final filled = width * (1 - 10 / 15);
          expect(
            play,
            paints
              ..rect(rect: Rect.fromLTWH(0, 0, width, height))
              ..rect(
                rect: Rect.fromLTWH(
                  language == 'ar' ? width - filled : 0,
                  0,
                  filled,
                  height,
                ),
              ),
            reason: '$device, $language',
          );
          await player.close(tester);
        }
      }
    });

    testWidgets('a screen reader hears of it once, and of both answers', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      final player = _Player();
      await player.show(tester, _next);
      final card = tester.getSemantics(
        find.byWidgetPredicate(
          (widget) =>
              widget is Semantics && widget.properties.liveRegion == true,
        ),
      );
      const heard =
          'Up next: S1 E4 · The Hollow\n'
          'Starts by itself after 15 seconds';
      expect(card.label, heard);
      expect(
        find.semantics.byLabel(_l10n.playerNextEpisodeIn(15)),
        findsNothing,
      );
      await tester.pump(const Duration(seconds: 3));
      expect(card.label, heard, reason: 'it would be read out again');
      expect(find.semantics.byLabel(_l10n.playNow), findsOne);
      expect(find.semantics.byLabel('Cancel'), findsOne);
      // Not each second.
      expect(
        find.semantics.byLabel(_l10n.playerNextEpisodeIn(12)),
        findsNothing,
      );
      await player.close(tester);
      semantics.dispose();
    });
  });

  testWidgets('a screen reader isn\'t told that it starts by itself where it '
      'does not', (tester) async {
    final semantics = tester.ensureSemantics();
    final player = _Player();
    await player.show(
      tester,
      const UpNextPrompt(title: 'The Hollow', counts: false),
    );
    expect(
      find.bySemanticsLabel('${_l10n.upNext}: The Hollow'),
      findsOneWidget,
    );
    await player.close(tester);
    semantics.dispose();
  });

  group('the end', () {
    testWidgets('its first answer has the focus on every device', (
      tester,
    ) async {
      for (final device in DeviceClass.values) {
        final player = _Player(device);
        await player.show(tester, _ended);
        expect(_focused(tester), 'Close', reason: '$device');
        await player.press(tester, LogicalKeyboardKey.enter);
        await player.press(tester, LogicalKeyboardKey.arrowRight);
        expect(_focused(tester), _l10n.startOver);
        await player.press(tester, LogicalKeyboardKey.enter);
        expect(player.asked.said, ['close', 'start again']);
        await player.close(tester);
      }
    });

    testWidgets('after a No the next episode comes first', (tester) async {
      final player = _Player(DeviceClass.tv);
      await player.show(tester, _declined);
      expect(find.text('HOLLOW PEAK'), findsOneWidget);
      expect(_focused(tester), 'Next S1 E4');
      await player.press(tester, LogicalKeyboardKey.select);
      await player.press(tester, LogicalKeyboardKey.arrowRight);
      expect(_focused(tester), 'Close');
      await player.press(tester, LogicalKeyboardKey.arrowRight);
      expect(_focused(tester), _l10n.startOver);
      expect(player.asked.said, ['next from ended']);
      await player.close(tester);
    });

    testWidgets('in Arabic the arrows go the other way', (tester) async {
      final player = _Player(DeviceClass.tv);
      await player.show(tester, _declined, locale: const Locale('ar'));
      expect(_focused(tester), 'Next S1 E4');
      await player.press(tester, LogicalKeyboardKey.arrowRight);
      expect(_focused(tester), 'Next S1 E4');
      await player.press(tester, LogicalKeyboardKey.arrowLeft);
      expect(_focused(tester), isNot('Next S1 E4'));
      await player.close(tester);
    });

    group('over a white picture', () {
      for (final device in DeviceClass.values) {
        for (final textScale in [1.0, if (device != DeviceClass.tv) 2.0]) {
          testWidgets('all can be read, and the picture is still there: '
              '${device.name}, text x $textScale', (tester) async {
            final player = _Player(device);
            await player.show(
              tester,
              _declined,
              textScale: textScale,
              behind: const Color(0xFFFFFFFF),
            );
            await tester.pumpAndSettle();
            final drawn = await DrawnWindow.of(tester);
            expect(drawn.luminanceAt(const Offset(4, 4)), greaterThan(0.12));
            final words = [
              for (final word in drawnPieces(
                tester,
                find.byKey(PlayerKeys.endedCard),
              ))
                if (find.widgetWithText(NfButton, word.$1).evaluate().isEmpty)
                  word,
            ];
            expect(words.map((word) => word.$1), [
              'HOLLOW PEAK',
              "You've finished Whiteout",
            ]);
            for (final (word, place) in words) {
              expect(drawn.contrastIn(place), greaterThan(4.5), reason: word);
            }
            await player.close(tester);
          });
        }
      }
    });

    testWidgets('keeps every touch from the film', (tester) async {
      final player = _Player();
      await player.show(tester, _ended);
      await tester.tapAt(const Offset(20, 20));
      expect(player.touched, 0);
      await player.close(tester);
    });

    testWidgets('fits a small phone with large type', (tester) async {
      final player = _Player();
      await player.show(
        tester,
        _declined,
        window: const Size(568, 320),
        textScale: 2,
      );
      await player.show(tester, _declined, window: const Size(320, 568));
      await player.close(tester);
    });
  });

  group('skipping', () {
    testWidgets('a press asks for it', (tester) async {
      final player = _Player();
      await player.show(tester, _skip);
      await tester.tap(find.byKey(PlayerKeys.skipChip));
      expect(player.asked.said, ['chip', 'skip to 90']);
      await player.close(tester);
    });

    testWidgets('on a TV the chip takes the focus as it comes, and gives it '
        'back', (tester) async {
      final player = _Player(DeviceClass.tv);
      player.focus.present(device: DeviceClass.tv);
      await player.show(tester, null);
      await player.show(tester, _skip);
      expect(player.focus.at, PlayerStop.skip);
      // Its end is known better, and it is still the same chip.
      await player.show(
        tester,
        const SkipPrompt(said: 'Skip intro', to: Duration(seconds: 91)),
      );
      expect(player.focus.at, PlayerStop.skip);
      expect(player.asked.said, ['chip']);
      await player.press(tester, LogicalKeyboardKey.select);
      expect(player.asked.said, ['chip', 'skip to 91']);

      await player.show(tester, null);
      await tester.pump();
      expect(player.focus.film.hasPrimaryFocus, isTrue);
      await player.close(tester);
    });

    testWidgets("the Wi-Fi's sign-in stays until it is answered, and takes "
        "nothing of the part's ten seconds", (tester) async {
      final player = _Player();
      final part = SkipSegment(
        startTime: 60,
        endTime: 120,
        type: SkipType.intro,
      );
      final chip = find.byKey(PlayerKeys.skipChip);
      await player.show(tester, null);
      player.prompts.ask(const SignInPrompt('Sign in'), null, part: part);
      await tester.pump(const Duration(seconds: 15));
      await tester.pumpAndSettle();
      expect(chip, findsOneWidget);

      player.prompts.ask(_skip, null, part: part);
      await tester.pump(const Duration(milliseconds: 9500));
      expect(player.prompts.prompt, _skip);
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pumpAndSettle();
      expect(chip, findsNothing);
      await player.close(tester);
    });

    testWidgets('on a desktop it takes no focus', (tester) async {
      final player = _Player(DeviceClass.desktop);
      player.focus.present(device: DeviceClass.desktop);
      await player.show(tester, _skip);
      expect(player.focus.at, isNull);
      await player.close(tester);
    });

    testWidgets('looks as "Play now" on the card of the next episode', (
      tester,
    ) async {
      Color fill(WidgetTester tester) =>
          (tester
                      .widget<DecoratedBox>(
                        find
                            .ancestor(
                              of: find.text(_skip.said),
                              matching: find.byType(DecoratedBox),
                            )
                            .first,
                      )
                      .decoration
                  as ShapeDecoration)
              .color!;
      Color ink(WidgetTester tester) =>
          tester.widget<Text>(find.text(_skip.said)).style!.color!;
      for (final MapEntry(key: device, value: window) in _windows.entries) {
        final metrics = PlayerMetrics(device: device, window: window);
        final player = _Player(device);
        player.focus.present(device: device);
        await player.show(tester, _skip);
        expect(fill(tester), metrics.focusFill, reason: '$device');
        expect(ink(tester), metrics.focusGlyph, reason: '$device');
        if (device == DeviceClass.tv) {
          // White alone is the focus there.
          player.focus.film.requestFocus();
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 300));
          expect(fill(tester), metrics.colors.surface2);
          expect(ink(tester), metrics.icon);
        }
        await player.close(tester);
      }
    });

    testWidgets('a screen reader hears of it as it comes, and once', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      final player = _Player();
      await player.show(tester, _skip);
      await tester.pumpAndSettle();
      final chip = find.semantics.byFlag(SemanticsFlag.isLiveRegion);
      expect(chip, findsOne);
      expect(chip.evaluate().single.label, _l10n.skipIntro);
      expect(find.semantics.byLabel(_l10n.skipIntro), findsOne);
      expect(chip, isSemantics(isButton: true, hasTapAction: true));

      // Its end is known better, and nothing of that is read out.
      await player.show(
        tester,
        SkipPrompt(said: _skip.said, to: _skip.to * 1.1),
      );
      expect(chip.evaluate().single.label, _l10n.skipIntro);
      await player.close(tester);
      semantics.dispose();
    });

    testWidgets('goes over the subtitles as they come on, and back', (
      tester,
    ) async {
      final player = _Player(DeviceClass.tablet);
      await player.show(tester, _skip, window: const Size(820, 1180));
      Rect chip() => tester.getRect(find.byKey(PlayerKeys.skipChip));
      final before = chip();
      Rect beside({required bool byEngine}) {
        player.prompts.ask(
          _skip,
          null,
          subtitles: (settings: const PlayerSettings(), byEngine: byEngine),
        );
        return chip();
      }

      beside(byEngine: false);
      await tester.pump();
      expect(chip().bottom, lessThan(before.top));
      // An engine's lines stand higher, and leave it the room below them.
      beside(byEngine: true);
      await tester.pump();
      expect(chip(), before);
      player.prompts.ask(_skip, null);
      await tester.pump();
      expect(chip(), before);
      await player.close(tester);
    });

    testWidgets('stands over the seek bar while that is up', (tester) async {
      for (final MapEntry(key: device, value: window) in _windows.entries) {
        final player = _Player(device)..mode.value = ChromeMode.full;
        await player.show(tester, _skip);
        final metrics = PlayerMetrics(device: device, window: window);
        final up = tester.getRect(find.byKey(PlayerKeys.skipChip));
        expect(
          up.bottom,
          moreOrLessEquals(window.height - metrics.askBottom(bars: true)),
          reason: '$device',
        );
        // As much of the picture over the line as under it.
        final line = metrics.seekTrack.center.dy;
        final pills = metrics.rows.first.center.dy - metrics.pillOnBar / 2;
        expect(
          line - up.bottom,
          moreOrLessEquals(pills - line),
          reason: '$device',
        );
        player.mode.value = ChromeMode.hidden;
        await tester.pump();
        await tester.pump(_slides);
        final down = tester.getRect(find.byKey(PlayerKeys.skipChip));
        expect(down.bottom, greaterThan(up.bottom), reason: '$device');
        expect(down.right, up.right);
        expect(down.right, moreOrLessEquals(window.width - metrics.side));
        await player.close(tester);
      }
    });

    testWidgets('lies on none of the discs', (tester) async {
      for (final window in _phones) {
        for (final scale in const [1.0, 2.0]) {
          final player = _Player()..mode.value = ChromeMode.full;
          await player.show(
            tester,
            const SkipPrompt(said: 'Next episode', to: Duration(seconds: 90)),
            window: window,
            textScale: scale,
          );
          final metrics = PlayerMetrics(
            device: DeviceClass.phone,
            window: window,
            textScaler: TextScaler.linear(scale),
          );
          final chip = tester.getRect(find.byKey(PlayerKeys.skipChip));
          for (final disc in metrics.discs) {
            expect(
              chip.overlaps(disc),
              isFalse,
              reason: '$window at $scale: $chip on $disc',
            );
          }
          await player.close(tester);
        }
      }
    });
  });

  testWidgets('nothing it asks has a layer with an effect', (tester) async {
    for (final device in DeviceClass.values) {
      for (final prompt in const [_next, _ended, _declined, _skip]) {
        final player = _Player(device);
        await player.show(tester, prompt);
        expect(
          effectLayers(tester, find.byType(PlayerPrompts)),
          prompt == _skip && device != DeviceClass.tv
              // It fades, and that is no larger than it is.
              ? [tester.getRect(find.byKey(PlayerKeys.skipChip))]
              : isEmpty,
          reason: '$prompt, $device',
        );
        await player.close(tester);
      }
    }
  });

  testWidgets('golden: what it looks like', skip: skipGoldens, (tester) async {
    for (final device in DeviceClass.values) {
      for (final (name, prompt) in const [
        ('up_next', _next),
        ('ended', _ended),
        ('declined', _declined),
        ('skip', _skip),
      ]) {
        final player = _Player(device);
        await player.show(tester, prompt);
        // The chip fades in.
        await tester.pump(const Duration(milliseconds: 250));
        await expectLater(
          find.byType(PlayerPrompts),
          matchesGoldenFile('goldens/player_asks_${name}_${device.name}.png'),
        );
        await player.close(tester);
      }
    }
  });
}
