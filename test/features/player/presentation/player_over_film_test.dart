// All that lies over a film, joined: a session of the port, the bars, what a
// finger, a key and Back do, what the player asks, the lock and what opens over
// it. What each part shows and decides by itself is in its own test.
import 'dart:async';
import 'dart:ui' show PointerDeviceKind, SemanticsAction, SemanticsFlag;

import 'package:flutter/foundation.dart'
    show debugDefaultTargetPlatformOverride;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nightfall/nightfall.dart'
    show InputModalityScope, NfTheme, nfAppShortcuts;
import 'package:sky_data/sky_data.dart' show PrefKeys;
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';
import 'package:sky_test/sky_test.dart' show focusedStopId;
import 'package:skystream/common/data/data_providers.dart'
    show preferencesProvider;
import 'package:skystream/core/models/torrent_status.dart';
import 'package:skystream/features/player/application/panel_data.dart'
    show PlayerPanelTab;
import 'package:skystream/features/player/application/player_capabilities.dart';
import 'package:skystream/features/player/application/player_controller.dart';
import 'package:skystream/features/player/application/player_providers.dart';
import 'package:skystream/features/player/application/player_session.dart';
import 'package:skystream/features/player/application/player_ui_controller.dart';
import 'package:skystream/features/player/application/player_view_state.dart';
import 'package:skystream/features/player/data/player_platform_service.dart';
import 'package:skystream/features/player/presentation/input/player_input.dart';
import 'package:skystream/features/player/presentation/player_form_factor_scope.dart';
import 'package:skystream/features/player/presentation/player_keys.dart';
import 'package:skystream/features/player/presentation/screen/panel/player_panel.dart'
    show PlayerPanel;
import 'package:skystream/features/player/presentation/screen/player_clock_view.dart';
import 'package:skystream/features/player/presentation/screen/player_feedback.dart';
import 'package:skystream/features/player/presentation/screen/player_over_film.dart';
import 'package:skystream/features/player/presentation/screen/player_prompts_view.dart';
import 'package:skystream/features/player/presentation/view_models/player_metrics.dart'
    show DeviceClass, playerBarsHeight;
import 'package:skystream/features/player/presentation/view_models/player_panel_model.dart'
    show PanelMemory;
import 'package:skystream/features/player/presentation/view_models/player_stops.dart';
import 'package:skystream/features/settings/presentation/player_settings_provider.dart';
import 'package:skystream/features/skip/data/skip_service.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';
import 'package:skystream/l10n/generated/app_localizations_en.dart';

import '../support/film_session.dart';
import '../support/neutral_player_harness.dart';
import '../vlc_screen_harness.dart';

const _windows = {
  PlayerFormFactor.phone: Size(844, 390),
  PlayerFormFactor.tablet: Size(1180, 820),
  PlayerFormFactor.desktop: Size(1280, 720),
  PlayerFormFactor.tv: Size(960, 540),
};

const _ok = LogicalKeyboardKey.select;

/// Writes down what the screen is asked to be, null for the system's own again.
class _Brightness extends QuietBrightness {
  final set_ = <double?>[];

  @override
  Future<double?> read() async => set_.lastOrNull ?? 0.5;
  @override
  void set(double level) => set_.add(level);
  @override
  void reset() => set_.add(null);
}

/// A page with a film that plays, and nothing of the player but its session and
/// the widget under test.
class _Film extends FilmSession {
  _Film(
    super.form, {
    super.episode,
    super.segments,
    super.settings,
    super.stored,
  });

  final _over = GlobalKey<PlayerOverFilmState>();
  late final PlayerController _controller = PlayerController(session);
  PlayerController get controller => _controller;
  final brightness = _Brightness();

  /// The button of the page under the player, which has opened it.
  final opener = FocusNode(debugLabel: 'opener');
  int opened = 0;

  Future<void> show(WidgetTester tester) async {
    tester.view
      ..physicalSize = _windows[form]!
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    FocusManager.instance.highlightStrategy = isTv || isDesktop
        ? FocusHighlightStrategy.alwaysTraditional
        : FocusHighlightStrategy.alwaysTouch;
    addTearDown(
      () => FocusManager.instance.highlightStrategy =
          FocusHighlightStrategy.automatic,
    );
    make();
    final navigator = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          navigatorKey: navigator,
          shortcuts: nfAppShortcuts(),
          theme: NfTheme.build(device: form.device),
          builder: (context, page) => InputModalityScope(
            television: isTv,
            child: aroundPages(context, page),
          ),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: TextButton(
              focusNode: opener,
              autofocus: true,
              onPressed: () => opened++,
              child: const Text('the title'),
            ),
          ),
        ),
      ),
    );
    unawaited(
      navigator.currentState!.push(
        MaterialPageRoute<void>(
          builder: (_) => ProviderScope(
            overrides: [
              playerSessionProvider.overrideWithValue(session),
              playerUiControllerProvider.overrideWithValue(ui),
            ],
            child: PopScope(
              canPop: false,
              onPopInvokedWithResult: (didPop, _) {
                if (!didPop) _over.currentState!.back();
              },
              child: Scaffold(
                body: ValueListenableBuilder(
                  valueListenable: session.viewState,
                  builder: (_, view, _) => view.pictureUp && !view.appInPip
                      ? PlayerOverFilm(
                          key: _over,
                          view: view,
                          controller: controller,
                          ui: ui,
                          systemVolume: () => volume,
                          brightness: () => brightness,
                        )
                      : const SizedBox.expand(),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await play(tester);
  }

  PlayerOverFilmState get overFilm => _over.currentState!;

  /// The controls go as their time runs out.
  Future<void> hide(WidgetTester tester) async {
    await tester.pump(const Duration(seconds: 4));
    await settle(tester);
    expect(ui.chromeMode.value, ChromeMode.hidden);
  }

  Future<void> key(WidgetTester tester, LogicalKeyboardKey key) async {
    await tester.sendKeyEvent(key, platform: 'android');
    await settle(tester);
  }

  /// The system's Back, as Android sends it.
  Future<void> back(WidgetTester tester) async {
    await tester.binding.handlePopRoute();
    await settle(tester);
  }

  /// The episode stands at [left] before its end, and plays.
  Future<void> nearTheEnd(WidgetTester tester, Duration left) async {
    await report(tester, engine, position: filmLength - left);
    await settle(tester);
  }

  /// The next one plays, or another source of this one.
  Future<void> anew(WidgetTester tester, void Function() begin) async {
    begin();
    await settle(tester);
    expect(_bars, findsNothing, reason: 'the picture has gone');
    await firstFrame(tester, engine);
  }

  bool _closed = false;

  /// At the end of a test, or before it where another film is opened.
  Future<void> close(WidgetTester tester) async {
    if (_closed) return;
    _closed = true;
    await tester.pumpWidget(const SizedBox());
    await dispose(tester);
    opener.dispose();
  }
}

/// Once an engine can close the small window that it has opened.
class _BringsBack extends PlayerController {
  _BringsBack(super.session);
  int asked = 0;

  @override
  void Function()? get leavePip =>
      () => asked++;
}

class _BringsBackFilm extends _Film {
  _BringsBackFilm(super.form);

  late final _bringsBack = _BringsBack(session);
  @override
  _BringsBack get controller => _bringsBack;
}

Finder _button(String name) => find.bySemanticsLabel(name);
final _bars = find.byKey(PlayerKeys.bottomBar);
final _dial = find.byKey(PlayerKeys.sliderDialog);
final _chip = find.byKey(PlayerKeys.unlockChip);
final _skip = find.byKey(PlayerKeys.skipChip);
final _card = find.byKey(PlayerKeys.upNextCard);

/// What the card says while it starts by itself in so many seconds.
Finder _startsIn(int seconds) =>
    find.text(AppLocalizationsEn().playerNextEpisodeIn(seconds));
String? get _focused => FocusManager.instance.primaryFocus?.debugLabel;
final _title = find.text('the title');

/// What the player tells of a key or a gesture.
final _said = find.descendant(
  of: find.byType(PlayerFeedback),
  matching: find.byType(Text),
);
const _picture = Offset(420, 150);

void _test(
  String name,
  _Film Function() make,
  Future<void> Function(WidgetTester tester, _Film film) body, {
  TargetPlatform? platform,
}) => testWidgets(name, (tester) async {
  final semantics = tester.ensureSemantics();
  final film = make();
  debugDefaultTargetPlatformOverride =
      platform ?? (film.isDesktop ? TargetPlatform.windows : null);
  try {
    await film.show(tester);
    await body(tester, film);
    await film.close(tester);
  } finally {
    debugDefaultTargetPlatformOverride = null;
  }
  semantics.dispose();
});

_Film _phone() => _Film(PlayerFormFactor.phone);
_Film _tv() => _Film(PlayerFormFactor.tv);
_Film _desktop() => _Film(PlayerFormFactor.desktop);

/// A minute of intro, from 1:00 to 2:00.
final _intro = SkipSegment(startTime: 60, endTime: 120, type: SkipType.intro);

/// What was before, from the first picture on.
final _recap = SkipSegment(startTime: 0, endTime: 90, type: SkipType.recap);

/// Credits from minute 80 to minute 85 of 90, which is before the episode
/// counts as seen.
final _credits = SkipSegment(
  startTime: 80 * 60,
  endTime: 85 * 60,
  type: SkipType.outro,
);

final _torrent = TorrentStatus(
  title: 'Harbour Lights 1080p',
  status: 'Torrent working',
  downloadSpeed: 2500000,
  uploadSpeed: 0,
  seeds: 142,
  peers: 180,
  totalSize: 1000000000,
  bytesRead: 3000000,
  loadedBytes: 250000000,
  data: const {},
);

void main() {
  setUp(installEngineMocks);
  tearDown(removeEngineMocks);

  _test('a tap hides the controls and shows them, and Pause pauses', _phone, (
    tester,
    film,
  ) async {
    expect(_bars, findsOneWidget);
    await tester.tapAt(_picture);
    await settle(tester);
    expect(_bars, findsNothing);
    await tester.tapAt(_picture);
    await settle(tester);
    await tester.tap(_button('Pause'));
    await settle(tester);
    expect(film.engine.calls, contains('pause'));
    expect(_button('Play'), findsWidgets);
  });

  _test(
    'two taps seek the step of the settings',
    () {
      return _Film(
        PlayerFormFactor.phone,
        settings: const PlayerSettings(seekDuration: 30),
      );
    },
    (tester, film) async {
      await film.hide(tester);
      await tester.tapAt(const Offset(700, 150));
      await tester.pump(const Duration(milliseconds: 60));
      await tester.tapAt(const Offset(700, 150));
      await settle(tester);
      expect(film.seeks, hasLength(1));
      expect(find.text('30s'), findsOneWidget);
      expect(_bars, findsNothing);
    },
  );

  _test('the clock counts down from then on, in the next film too', _phone, (
    tester,
    film,
  ) async {
    await tester.tap(find.byType(PlayerClockView));
    await settle(tester);
    expect(film.stored.peekRaw('player_show_remaining'), isTrue);
    expect(find.textContaining(RegExp('^-')), findsOneWidget);
  });

  for (final form in _windows.keys) {
    _test(
      'a screen reader gets each button once, by its name: ${form.name}',
      () => _Film(form, episode: firstEpisode),
      (tester, film) async {
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
        final heard = [
          for (final node in tester.semantics.simulatedAccessibilityTraversal())
            node.getSemanticsData(),
        ];
        final buttons = [
          for (final data in heard)
            if (data.flagsCollection.isButton) data,
        ];
        final names = [for (final data in buttons) data.label];
        expect(names.length, greaterThan(3));
        expect(names, isNot(contains('')));
        expect(names.toSet(), hasLength(names.length), reason: '$names');
        for (final data in buttons) {
          expect(
            data.hasAction(SemanticsAction.tap),
            isTrue,
            reason: data.label,
          );
        }
      },
    );
  }

  group('the lock', () {
    _test(
      'takes the controls and the gestures away until its chip is tapped',
      () {
        return _Film(PlayerFormFactor.tablet);
      },
      (tester, film) async {
        await tester.tap(_button('Lock'));
        await settle(tester);
        expect(film.ui.locked.value, isTrue);
        expect(_bars, findsNothing);
        expect(_chip, findsOneWidget);
        await film.hide(tester);
        expect(_chip, findsNothing);

        await tester.tapAt(_picture);
        await tester.pump(const Duration(milliseconds: 60));
        await tester.tapAt(_picture);
        await tester.longPressAt(_picture);
        await tester.dragFrom(_picture, const Offset(0, -200));
        await tester.dragFrom(_picture, const Offset(200, 0));
        await settle(tester);
        expect(film.engine.calls, isEmpty);
        expect(film.volume.writes, isEmpty);
        expect(_bars, findsNothing);

        await tester.tap(_chip);
        await settle(tester);
        expect(film.ui.locked.value, isFalse);
        expect(_bars, findsOneWidget);
      },
    );

    _test('takes two presses of Back to leave', _phone, (tester, film) async {
      await tester.tap(_button('Lock'));
      await film.hide(tester);
      await film.back(tester);
      expect(_chip, findsOneWidget);
      expect(film.ui.locked.value, isTrue);
      await tester.pump(const Duration(seconds: 2));
      await film.back(tester);
      expect(_title, findsNothing, reason: 'that was a first one again');
      await film.back(tester);
      expect(_title, findsOneWidget);
    });

    _test('is not on a TV and not on a desktop', _tv, (tester, film) async {
      expect(_button('Options'), findsOneWidget);
      expect(_button('Lock'), findsNothing);
      expect(film.session.capabilities.lock, isFalse);
    });

    _test(
      'keeps what the player asks to itself',
      () {
        return _Film(
          PlayerFormFactor.phone,
          episode: firstEpisode,
          segments: [_intro],
        );
      },
      (tester, film) async {
        await report(
          tester,
          film.engine,
          position: const Duration(seconds: 70),
        );
        await settle(tester);
        expect(_skip, findsOneWidget);
        film.ui.locked.value = true;
        await settle(tester);
        expect(_skip, findsNothing);
        film.ui.locked.value = false;
        await settle(tester);
        expect(_skip, findsOneWidget);
      },
    );

    _test(
      'still says that the film waits, also when it came with a finger on '
      'the seek bar',
      _phone,
      (tester, film) async {
        final bar = find.byKey(PlayerKeys.seekBar);
        final finger = await tester.startGesture(tester.getCenter(bar));
        await finger.moveBy(const Offset(40, 0));
        await tester.pump();
        film.ui.locked.value = true;
        await settle(tester);
        await finger.up();
        await report(tester, film.engine, state: PlaybackState.buffering);
        await tester.pump(const Duration(seconds: 2));
        expect(find.byKey(PlayerKeys.bufferingIndicator), findsOneWidget);
        expect(film.ui.chrome.isHeld, isFalse);
        await report(tester, film.engine);
      },
    );

    _test('stays as the film ends, and its card waits behind it', _phone, (
      tester,
      film,
    ) async {
      film.ui.locked.value = true;
      await film.hide(tester);
      await report(tester, film.engine, position: filmLength);
      film.engine.end();
      await settle(tester);
      final card = find.byKey(PlayerKeys.endedCard);
      expect(film.session.viewState.value.ended, EndedKind.finished);
      expect(film.ui.locked.value, isTrue);
      expect(card, findsNothing);
      expect(_bars, findsNothing);
      expect(_chip, findsNothing);

      await tester.tapAt(_picture);
      await settle(tester);
      expect(card, findsNothing);
      expect(_bars, findsNothing);
      await tester.tap(_chip);
      await settle(tester);
      expect(film.ui.locked.value, isFalse);
      expect(card, findsOneWidget);
    });

    _test(
      'goes on over the next episode',
      () => _Film(PlayerFormFactor.phone, episode: firstEpisode),
      (tester, film) async {
        film.ui.locked.value = true;
        await film.nearTheEnd(tester, const Duration(seconds: 1));
        expect(_card, findsNothing);
        await film.anew(tester, film.engine.end);
        expect(film.session.currentEpisode, secondEpisode);
        expect(film.ui.locked.value, isTrue);
        expect(_bars, findsNothing);
        await tester.tapAt(_picture);
        await settle(tester);
        expect(_chip, findsOneWidget);
      },
    );

    _test('ends the double speed that was held', _phone, (tester, film) async {
      await film.hide(tester);
      final finger = await tester.startGesture(_picture);
      await tester.pump(const Duration(milliseconds: 600));
      expect(film.rates, ['2.0']);
      film.ui.locked.value = true;
      await settle(tester);
      expect(film.rates, ['2.0', '1.0']);
      await finger.up();
    });
  });

  _test(
    'the card of the next episode leaves all three discs where they are, on a '
    'small phone',
    () => _Film(PlayerFormFactor.phone, episode: firstEpisode),
    (tester, film) async {
      tester.view.physicalSize = const Size(640, 360);
      await settle(tester);
      List<Rect> discs() => [
        for (final name in const [
          'Rewind 10 seconds',
          'Pause',
          'Forward 10 seconds',
        ])
          tester.getRect(_button(name)),
      ];
      final before = discs();
      await report(
        tester,
        film.engine,
        position: filmLength - const Duration(seconds: 10),
      );
      await settle(tester);
      final card = find.byKey(PlayerKeys.upNextCard);
      expect(card, findsOneWidget);
      expect(_bars, findsOneWidget);
      expect(discs(), before);
      for (final disc in before) {
        expect(tester.getRect(card).overlaps(disc), isFalse);
      }
      film.engine.calls.clear();
      await tester.tap(_button('Pause'));
      await settle(tester);
      expect(film.engine.calls, contains('pause'));
      await tester.tap(_button('Play'));
      await settle(tester);

      await tester.tap(_button('Cancel'));
      await settle(tester);
      expect(card, findsNothing);
      expect(discs(), before);
    },
  );

  group('"Full screen mode" on a desktop', () {
    _test(
      'is a TV\'s layout, drawn as large as the screen is, and a click hits '
      'what it points at',
      _tv,
      (tester, film) async {
        final options = _button('Options');
        final (button, clock) = (
          tester.getRect(options),
          tester.getSize(find.byType(PlayerClockView)),
        );
        tester.view.physicalSize = const Size(1920, 1080);
        await settle(tester);
        expect(
          tester.getRect(options),
          Rect.fromLTRB(
            button.left * 2,
            button.top * 2,
            button.right * 2,
            button.bottom * 2,
          ),
        );
        expect(tester.getRect(_bars).width, 1920);
        // What a subtitle keeps away from.
        expect(
          1080 - tester.getRect(find.byKey(PlayerKeys.seekBar)).top,
          playerBarsHeight(
            const Size(1920, 1080),
            device: DeviceClass.tv,
            platform: TargetPlatform.macOS,
          ),
        );
        expect(
          tester.renderObject(find.byType(PlayerClockView)).semanticBounds.size,
          clock,
        );

        final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
        await mouse.addPointer(location: tester.getCenter(options));
        await settle(tester);
        await tester.pump(const Duration(seconds: 10));
        expect(_bars, findsOneWidget, reason: 'the mouse rests on a button');
        await mouse.down(tester.getCenter(options));
        await mouse.up();
        await settle(tester);
        expect(find.byKey(PlayerKeys.panel), findsOneWidget);
        await film.back(tester);
        await mouse.removePointer();
        await settle(tester);
      },
      platform: TargetPlatform.macOS,
    );

    _test('its dials are as large as its bars', _tv, (tester, film) async {
      Future<Rect> faster() async {
        await tester.tap(_button('Speed: 1x'));
        await settle(tester);
        final rect = tester.getRect(
          find.descendant(
            of: find.byKey(PlayerKeys.sliderDialog),
            matching: find.text('1.5x'),
          ),
        );
        await film.back(tester);
        await settle(tester);
        return rect;
      }

      final small = await faster();
      tester.view.physicalSize = const Size(1920, 1080);
      await settle(tester);
      final large = await faster();
      expect(large.height, closeTo(small.height * 2, 0.1));
      expect(large.center.dx, closeTo(small.center.dx * 2, 0.1));
    }, platform: TargetPlatform.macOS);
  });

  group('the chip that skips', () {
    _Film episode(PlayerFormFactor form, SkipSegment part) =>
        _Film(form, episode: firstEpisode, segments: [part]);

    for (final form in _windows.keys) {
      _test(
        'stands there with the controls hidden, and seeks past the part: '
        '${form.name}',
        () => episode(form, _intro),
        (tester, film) async {
          await film.hide(tester);
          await report(
            tester,
            film.engine,
            position: const Duration(seconds: 70),
          );
          await settle(tester);
          expect(_skip, findsOneWidget);
          expect(_bars, findsNothing);
          await tester.tap(_skip);
          await settle(tester);
          expect(film.seeks, ['120000']);
          expect(_bars, findsNothing);
        },
      );
    }

    for (final form in _windows.keys) {
      _test(
        'goes after ten seconds and comes back with the controls, over the '
        'seek bar: ${form.name}',
        () => episode(form, _intro),
        (tester, film) async {
          await film.hide(tester);
          await report(
            tester,
            film.engine,
            position: const Duration(seconds: 70),
          );
          await settle(tester);
          final alone = tester.getRect(_skip);
          await playFor(tester, const Duration(seconds: 9));
          expect(_skip, findsOneWidget);
          await playFor(tester, const Duration(seconds: 1));
          await settle(tester);
          expect(_skip, findsNothing);

          film.showControls();
          await settle(tester);
          expect(tester.getRect(_skip).bottom, lessThan(alone.bottom));
          await film.hide(tester);
          expect(_skip, findsNothing);
          film.showControls();
          await settle(tester);
          await tester.tap(_skip);
          await settle(tester);
          expect(film.seeks, ['120000']);
        },
      );
    }

    for (final form in const [PlayerFormFactor.tablet, PlayerFormFactor.tv]) {
      final fades = form != PlayerFormFactor.tv;
      _test(
        '${fades ? 'fades' : 'comes and goes at once'} as the controls do: '
        '${form.name}',
        () => episode(form, _intro),
        (tester, film) async {
          double clearness() => tester
              .widgetList<FadeTransition>(
                find.ancestor(of: _skip, matching: find.byType(FadeTransition)),
              )
              .fold(1, (all, fade) => all * fade.opacity.value);
          await film.hide(tester);
          await report(
            tester,
            film.engine,
            position: const Duration(seconds: 70),
          );
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 60));
          expect(
            clearness(),
            fades ? inExclusiveRange(0, 1) : 1,
            reason: 'as it comes',
          );
          await settle(tester);
          expect(clearness(), 1);
          while (_skip.evaluate().isNotEmpty && clearness() == 1) {
            await tester.pump(const Duration(milliseconds: 20));
          }
          if (fades) {
            expect(clearness(), inExclusiveRange(0, 1), reason: 'as it goes');
            await settle(tester);
          }
          expect(_skip, findsNothing);

          // With the controls it goes from its place over the seek bar.
          film.showControls();
          await settle(tester);
          final place = tester.getRect(_skip);
          while (film.ui.chromeMode.value != ChromeMode.hidden) {
            await tester.pump(const Duration(milliseconds: 20));
          }
          await tester.pump(const Duration(milliseconds: 60));
          if (fades) {
            expect(clearness(), inExclusiveRange(0, 1));
            expect(tester.getRect(_skip), place);
            await settle(tester);
          }
          expect(_skip, findsNothing);
        },
      );
    }

    _test(
      'stays under a mouse, and goes once that has left it',
      () => episode(PlayerFormFactor.desktop, _intro),
      (tester, film) async {
        await film.hide(tester);
        await report(
          tester,
          film.engine,
          position: const Duration(seconds: 70),
        );
        await settle(tester);
        final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
        await mouse.addPointer(location: tester.getCenter(_skip));
        await settle(tester);
        await playFor(tester, const Duration(seconds: 12));
        expect(_skip, findsOneWidget);
        await mouse.removePointer();
        await tester.pump(const Duration(seconds: 4));
        await settle(tester);
        expect(_skip, findsNothing);
      },
    );

    _test(
      'on a TV gives the film the focus back as it goes, and OK pauses',
      () => episode(PlayerFormFactor.tv, _intro),
      (tester, film) async {
        await film.hide(tester);
        await report(
          tester,
          film.engine,
          position: const Duration(seconds: 70),
        );
        await settle(tester);
        expect(_focused, 'player-skip');
        await playFor(tester, const Duration(seconds: 10));
        expect(_skip, findsNothing);
        expect(_focused, PlayerKeys.keySinkFocus);
        await film.key(tester, _ok);
        expect(film.seeks, isEmpty);
        expect(film.engine.calls, contains('pause'));
        expect(_focused, PlayerKeys.playPauseFocus);
        expect(_skip, findsOneWidget);
        await film.key(tester, LogicalKeyboardKey.arrowUp);
        await film.key(tester, LogicalKeyboardKey.arrowUp);
        expect(_focused, 'player-skip');
        await film.key(tester, _ok);
        expect(film.seeks, ['120000']);
      },
    );

    _test(
      'is told to a screen reader as it comes, and not with the controls',
      () => episode(PlayerFormFactor.phone, _intro),
      (tester, film) async {
        Iterable<String> told() => find.semantics
            .byFlag(SemanticsFlag.isLiveRegion)
            .evaluate()
            .map((node) => node.label);
        final words = AppLocalizationsEn().skipIntro;
        await film.hide(tester);
        await report(
          tester,
          film.engine,
          position: const Duration(seconds: 70),
        );
        await settle(tester);
        expect(told(), contains(words));
        await playFor(tester, const Duration(seconds: 10));
        await settle(tester);
        film.showControls();
        await settle(tester);
        expect(_skip, findsOneWidget);
        expect(told(), isNot(contains(words)));
      },
    );

    _test(
      'after the credits offers the next episode, from a place that counts '
      'as seen',
      () => episode(PlayerFormFactor.phone, _credits),
      (tester, film) async {
        await report(
          tester,
          film.engine,
          position: const Duration(minutes: 81),
        );
        await settle(tester);
        await tester.tap(_skip);
        await tester.pump();
        expect(film.seeks, ['${(90 * 60 * 1000 * 0.95).round()}']);
        await settle(tester);
        expect(find.byKey(PlayerKeys.upNextCard), findsOneWidget);
        expect(_skip, findsNothing);
      },
    );

    _test(
      'goes to their end where no episode follows',
      () {
        return _Film(
          PlayerFormFactor.phone,
          episode: secondEpisode,
          segments: [_credits],
        );
      },
      (tester, film) async {
        await report(
          tester,
          film.engine,
          position: const Duration(minutes: 81),
        );
        await settle(tester);
        await tester.tap(_skip);
        await settle(tester);
        expect(film.seeks, ['${85 * 60 * 1000}']);
        expect(find.byKey(PlayerKeys.upNextCard), findsNothing);
      },
    );

    for (final (wait, skips) in const [(400, false), (600, true)]) {
      _test(
        'on a TV, OK $wait ms after it came '
        '${skips ? 'skips' : 'was for the film'}',
        () {
          return episode(PlayerFormFactor.tv, _intro);
        },
        (tester, film) async {
          await film.hide(tester);
          await report(
            tester,
            film.engine,
            position: const Duration(seconds: 70),
          );
          await tester.pump(Duration(milliseconds: wait));
          await tester.sendKeyEvent(_ok);
          await settle(tester);
          expect(film.seeks, skips ? ['120000'] : isEmpty);
          expect(
            film.engine.calls,
            skips ? isNot(contains('pause')) : contains('pause'),
          );
        },
      );
    }

    // Every film begins with its controls up.
    for (final (wait, skips) in const [(200, false), (700, true)]) {
      _test(
        'that was there before the controls went has the focus then, and OK '
        '$wait ms later ${skips ? 'skips' : 'was for the film'}',
        () => episode(PlayerFormFactor.tv, _recap),
        (tester, film) async {
          await report(tester, film.engine);
          await settle(tester);
          expect(_skip, findsOneWidget);
          expect(_focused, PlayerKeys.playPauseFocus);
          while (film.ui.chromeMode.value != ChromeMode.hidden) {
            await tester.pump(const Duration(milliseconds: 50));
          }
          await tester.pump(Duration(milliseconds: wait));
          expect(_focused, 'player-skip');
          await tester.sendKeyEvent(_ok);
          await settle(tester);
          expect(film.seeks, skips ? ['90000'] : isEmpty);
          expect(
            film.engine.calls,
            skips ? isNot(contains('pause')) : contains('pause'),
          );
        },
      );
    }

    _test(
      'has the focus too when Back has put the controls away',
      () => episode(PlayerFormFactor.tv, _recap),
      (tester, film) async {
        await report(tester, film.engine);
        await settle(tester);
        await film.key(tester, LogicalKeyboardKey.escape);
        expect(_bars, findsNothing);
        expect(_focused, 'player-skip');
        await film.key(tester, _ok);
        expect(film.seeks, ['90000']);
      },
    );

    _test(
      'keeps the focus that the viewer has brought it, and OK skips at once',
      () => episode(PlayerFormFactor.tv, _recap),
      (tester, film) async {
        await report(tester, film.engine);
        await settle(tester);
        await film.key(tester, LogicalKeyboardKey.arrowUp);
        await film.key(tester, LogicalKeyboardKey.arrowUp);
        expect(_focused, 'player-skip');
        while (film.ui.chromeMode.value != ChromeMode.hidden) {
          await tester.pump(const Duration(milliseconds: 50));
        }
        await tester.pump(const Duration(milliseconds: 50));
        await film.key(tester, _ok);
        expect(film.seeks, ['90000']);
      },
    );

    _test(
      'on a TV, an OK that was down before it never skips',
      () {
        return episode(PlayerFormFactor.tv, _intro);
      },
      (tester, film) async {
        await film.hide(tester);
        await tester.sendKeyDownEvent(_ok);
        await tester.pump();
        await report(
          tester,
          film.engine,
          position: const Duration(seconds: 70),
          paused: true,
        );
        for (var i = 0; i < 12; i++) {
          await tester.sendKeyRepeatEvent(_ok);
          await tester.pump(const Duration(milliseconds: 100));
        }
        await tester.sendKeyUpEvent(_ok);
        await settle(tester);
        expect(film.seeks, isEmpty);
      },
    );
  });

  group('the offer of the next episode', () {
    _Film episode(PlayerFormFactor form, [SkipSegment? part]) =>
        _Film(form, episode: firstEpisode, segments: [?part]);

    for (final (form, back) in [
      (
        PlayerFormFactor.tv,
        (WidgetTester tester) =>
            tester.sendKeyEvent(LogicalKeyboardKey.mediaRewind),
      ),
      (
        PlayerFormFactor.desktop,
        (WidgetTester tester) =>
            tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft),
      ),
      (
        PlayerFormFactor.phone,
        (WidgetTester tester) async {
          await tester.tapAt(const Offset(100, 150));
          await tester.pump(const Duration(milliseconds: 60));
          await tester.tapAt(const Offset(100, 150));
        },
      ),
    ]) {
      _test(
        'goes when the viewer goes back, and comes again: ${form.name}',
        () => episode(form),
        (tester, film) async {
          await film.nearTheEnd(tester, const Duration(seconds: 14));
          expect(_card, findsOneWidget);
          await back(tester);
          await settle(tester);
          expect(film.seeks, hasLength(1));
          expect(_card, findsNothing);
          await film.nearTheEnd(tester, const Duration(seconds: 24));
          await tester.pump(const Duration(seconds: 20));
          expect(film.session.currentEpisode, firstEpisode);

          await film.nearTheEnd(tester, const Duration(seconds: 14));
          expect(_card, findsOneWidget, reason: 'that was no No');
          expect(_startsIn(15), findsOneWidget);
          await tester.pump(const Duration(seconds: 15));
          await settle(tester);
          expect(film.session.currentEpisode, secondEpisode);
        },
      );
    }

    _test(
      'stands still while the engine is unsure of its place',
      () => episode(PlayerFormFactor.phone),
      (tester, film) async {
        await film.nearTheEnd(tester, const Duration(milliseconds: 14900));
        await tester.pump(const Duration(seconds: 3));
        for (final left in [15300, 14700, 15400, 14600]) {
          await report(
            tester,
            film.engine,
            position: filmLength - Duration(milliseconds: left),
          );
          expect(_card, findsOneWidget, reason: '$left ms');
        }
        expect(_startsIn(12), findsOneWidget, reason: 'it counts on');
      },
    );

    _test(
      'that the viewer has asked for goes before the credits only',
      () => episode(PlayerFormFactor.phone, _credits),
      (tester, film) async {
        Future<void> at(int minutes) async {
          await report(
            tester,
            film.engine,
            position: Duration(minutes: minutes, seconds: 30),
          );
          await settle(tester);
        }

        await at(81);
        await tester.tap(_skip);
        await settle(tester);
        expect(_card, findsOneWidget);
        await at(85);
        await at(82);
        expect(_card, findsOneWidget);
        await at(79);
        expect(_card, findsNothing);
        await tester.pump(const Duration(seconds: 20));
        expect(film.session.currentEpisode, firstEpisode);

        await at(81);
        expect(_skip, findsOneWidget, reason: 'it asks there, as before');
        await film.nearTheEnd(tester, const Duration(seconds: 14));
        expect(_card, findsOneWidget);
      },
    );
  });

  group('what was meant for the film', () {
    _Film episode() => _Film(PlayerFormFactor.tv, episode: firstEpisode);

    _test('answers no card that has just come', episode, (tester, film) async {
      await film.hide(tester);
      await report(
        tester,
        film.engine,
        position: filmLength - const Duration(seconds: 14),
      );
      await tester.pump(const Duration(milliseconds: 100));
      expect(_focused, 'player-playNext');
      await film.key(tester, _ok);
      expect(film.engine.calls, contains('pause'));
      expect(film.session.currentEpisode, firstEpisode);
      expect(_card, findsOneWidget);
      expect(_focused, 'player-playNext');
      await film.key(tester, _ok);
      expect(film.session.currentEpisode, secondEpisode);
    });

    _test(
      'moves on no card that has just come, and an answer after that is '
      'one',
      episode,
      (tester, film) async {
        const right = LogicalKeyboardKey.arrowRight;
        await film.hide(tester);
        await film.nearTheEnd(tester, const Duration(seconds: 24));
        await tester.sendKeyEvent(right);
        expect(film.seeks, hasLength(1));
        await report(
          tester,
          film.engine,
          position: filmLength - const Duration(seconds: 14),
        );
        await tester.pump(const Duration(milliseconds: 50));
        expect(_focused, 'player-playNext');
        for (var i = 0; i < 2; i++) {
          await tester.pump(const Duration(milliseconds: 150));
          await tester.sendKeyEvent(right);
          await tester.pump();
          expect(_focused, 'player-playNext');
        }
        expect(film.seeks.length, greaterThan(1), reason: 'the film has them');

        await tester.pump(const Duration(milliseconds: 200));
        await tester.sendKeyEvent(right);
        await tester.pump();
        expect(_focused, 'player-notNext');
        await film.key(tester, _ok);
        expect(_card, findsNothing);
        expect(film.engine.calls, isNot(contains('pause')));
        expect(film.session.currentEpisode, firstEpisode);
      },
    );

    _test('doesn\'t move from a button that it isn\'t on any more', episode, (
      tester,
      film,
    ) async {
      expect(_focused, PlayerKeys.playPauseFocus);
      await report(
        tester,
        film.engine,
        position: filmLength - const Duration(seconds: 14),
      );
      await tester.pump(const Duration(milliseconds: 100));
      expect(_focused, 'player-playNext');
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pump();
      expect(_focused, 'player-playNext');
      expect(film.seeks, isEmpty);
    });

    _test('puts the controls away with Back, and the card stays', episode, (
      tester,
      film,
    ) async {
      await report(
        tester,
        film.engine,
        position: filmLength - const Duration(seconds: 14),
      );
      await tester.pump(const Duration(milliseconds: 100));
      expect(_bars, findsOneWidget);
      await film.back(tester);
      expect(_bars, findsNothing);
      expect(_card, findsOneWidget);
      await film.back(tester);
      expect(_card, findsNothing, reason: 'this one has seen it');
      await tester.pump(const Duration(seconds: 15));
      expect(film.session.currentEpisode, firstEpisode);
    });

    _test('still presses the button it was on', episode, (tester, film) async {
      for (var i = 0; i < 9 && _focused != 'player-options'; i++) {
        await film.key(tester, LogicalKeyboardKey.arrowRight);
      }
      expect(_focused, 'player-options');
      await report(
        tester,
        film.engine,
        position: filmLength - const Duration(seconds: 14),
      );
      await tester.pump(const Duration(milliseconds: 100));
      expect(_card, findsOneWidget);
      await film.key(tester, _ok);
      expect(find.byKey(PlayerKeys.panel), findsOneWidget);
      expect(film.session.currentEpisode, firstEpisode);
      await film.back(tester);
    });

    _test('leaves nothing as the film ends', _tv, (tester, film) async {
      await report(tester, film.engine, position: filmLength);
      film.engine.end();
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pump(const Duration(milliseconds: 50));
      expect(_focused, 'player-close');
      await film.key(tester, _ok);
      expect(film.session.viewState.value.ended, EndedKind.finished);
      expect(find.byKey(PlayerKeys.endedCard), findsOneWidget);
      await tester.pump(PlayerInput.chipSettles);
      await film.key(tester, _ok);
      expect(find.byKey(PlayerKeys.endedCard), findsNothing);
    });

    _test('moves on no card of the end that has just come', _desktop, (
      tester,
      film,
    ) async {
      await report(tester, film.engine, position: filmLength);
      film.engine.end();
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pump(const Duration(milliseconds: 50));
      expect(_focused, 'player-close');
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pump();
      expect(_focused, 'player-close');
      await film.key(tester, LogicalKeyboardKey.arrowRight);
      expect(_focused, 'player-close');
      await tester.pump(PlayerInput.chipSettles);
      await film.key(tester, LogicalKeyboardKey.arrowRight);
      expect(_focused, 'player-startAgain');
    });

    _test('doesn\'t move on a card while it is held', episode, (
      tester,
      film,
    ) async {
      const right = LogicalKeyboardKey.arrowRight;
      await film.hide(tester);
      await film.nearTheEnd(tester, const Duration(seconds: 45));
      await tester.sendKeyDownEvent(right);
      // It is this very key that brings the film there.
      for (var i = 0; i < 9 && _card.evaluate().isEmpty; i++) {
        await tester.sendKeyRepeatEvent(right);
        await settle(tester);
        final to = Duration(milliseconds: int.parse(film.seeks.last));
        await report(tester, film.engine, position: to);
        await settle(tester);
      }
      expect(_focused, 'player-playNext');
      final sought = film.seeks.length;
      for (var i = 0; i < 5; i++) {
        await tester.sendKeyRepeatEvent(right);
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(_focused, 'player-playNext');
      expect(film.seeks, hasLength(sought));
      await tester.sendKeyUpEvent(right);
      await film.key(tester, right);
      expect(_focused, 'player-notNext');
    });
  });

  group('what the viewer has set stays when the picture goes:', () {
    for (final (what, begin) in <(String, void Function(PlayerSession))>[
      ('the next episode', (session) => session.next()),
      ('another source', (session) => session.pickSource(1, onTrial: false)),
    ]) {
      _test(
        'the brightness, $what',
        () => _Film(PlayerFormFactor.phone, episode: firstEpisode),
        (tester, film) async {
          await tester.dragFrom(const Offset(150, 150), const Offset(0, 100));
          await settle(tester);
          final set_ = film.brightness.set_.last;
          expect(set_, lessThan(0.4));
          await film.anew(tester, () => begin(film.session));
          expect(film.brightness.set_.last, set_);
        },
      );

      _test(
        'the volume before a mute, $what',
        () => _Film(PlayerFormFactor.desktop, episode: firstEpisode),
        (tester, film) async {
          for (var i = 0; i < 12; i++) {
            await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
          }
          await film.key(tester, LogicalKeyboardKey.keyM);
          expect(film.callsOf('volume').last, '0.0');
          await film.anew(tester, () => begin(film.session));
          // The engine is as silent as it was.
          film.engine.emit(film.engine.current.copyWith(volume: 0));
          await settle(tester);
          await film.key(tester, LogicalKeyboardKey.keyM);
          expect(film.callsOf('volume').last, '0.4');
        },
      );
    }
  });

  group('a finger on the picture', () {
    /// The three ways the gestures go from under it.
    final gone = <(String, Future<void> Function(WidgetTester, _Film))>[
      (
        'the end of the film',
        (tester, film) async {
          await report(tester, film.engine, position: filmLength);
          film.engine.end();
        },
      ),
      ('the lock', (_, film) async => film.ui.locked.value = true),
    ];
    for (final (what, take) in gone) {
      for (final by in const [Offset(0, 60), Offset(60, 0)]) {
        _test(
          'that is ${by.dx == 0 ? 'on the volume' : 'on its way through it'} '
          'leaves nothing standing there: $what',
          _phone,
          (tester, film) async {
            await film.hide(tester);
            final finger = await tester.startGesture(const Offset(600, 150));
            await finger.moveBy(by);
            await finger.moveBy(by);
            await tester.pump();
            expect(_said, findsWidgets);
            await take(tester, film);
            await settle(tester);
            await tester.pump(const Duration(seconds: 1));
            expect(_said, findsNothing);
            await finger.up();
          },
        );
      }
    }

    _test('that begins as the controls go seeks all the same', _phone, (
      tester,
      film,
    ) async {
      film.ui.chrome.toggle();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(_bars, findsOneWidget, reason: 'they still fade');
      final finger = await tester.startGesture(const Offset(300, 150));
      await finger.moveBy(const Offset(30, 0));
      await finger.moveBy(const Offset(100, 0));
      await settle(tester);
      expect(_bars, findsNothing);
      await finger.moveBy(const Offset(100, 0));
      await finger.up();
      await settle(tester);
      expect(film.seeks, hasLength(1));
    });

    _test('and a second one fill the window, and show all of it', _phone, (
      tester,
      film,
    ) async {
      Future<void> pinch(double by) async {
        final one = await tester.startGesture(const Offset(350, 150));
        final other = await tester.startGesture(const Offset(500, 150));
        for (var i = 0; i < 4; i++) {
          await one.moveBy(Offset(-by / 4, 0));
          await other.moveBy(Offset(by / 4, 0));
        }
        await tester.pump();
        await one.up();
        await other.up();
        await settle(tester);
      }

      await film.hide(tester);
      await pinch(60);
      expect(film.engine.calls, ['fit:crop']);
      expect(film.session.viewState.value.fit, VideoFit.crop);
      expect(find.text('Zoom'), findsOneWidget);
      await pinch(60);
      expect(film.engine.calls, ['fit:crop'], reason: 'it fills it already');
      await pinch(-50);
      expect(film.engine.calls, ['fit:crop', 'fit:fit']);
      expect(film.seeks, isEmpty);
      expect(film.rates, isEmpty);

      film.ui.locked.value = true;
      await settle(tester);
      await pinch(60);
      expect(film.engine.calls, hasLength(2));
    });
  });

  group('Back', () {
    for (final (platform, name) in [
      (TargetPlatform.android, 'on a TV with a keyboard'),
      (TargetPlatform.windows, 'in "Full screen mode"'),
    ]) {
      _test('as Escape puts the controls away and then leaves, $name', _tv, (
        tester,
        film,
      ) async {
        debugDefaultTargetPlatformOverride = platform;
        film.session.onDevice(
          PlayerCapabilities.resolve(
            platform: platform,
            form: PlayerFormFactor.tv,
            obeysOrientationRequests: true,
          ),
        );
        film.ui.chrome.poke();
        await settle(tester);
        expect(_focused, PlayerKeys.playPauseFocus);
        await tester.sendKeyDownEvent(LogicalKeyboardKey.escape);
        await settle(tester);
        expect(_bars, findsNothing);
        expect(_title, findsNothing);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.escape);
        await settle(tester);
        expect(film.ui.chrome.isHeld, isFalse);
        await film.key(tester, LogicalKeyboardKey.escape);
        expect(_title, findsOneWidget);
      });
    }

    _test('on a TV that sends it before its key has come up', _tv, (
      tester,
      film,
    ) async {
      await tester.sendKeyDownEvent(
        LogicalKeyboardKey.goBack,
        platform: 'android',
        physicalKey: PhysicalKeyboardKey.escape,
      );
      await film.back(tester);
      expect(_bars, findsNothing);
      expect(_title, findsNothing);
      await tester.sendKeyUpEvent(
        LogicalKeyboardKey.goBack,
        platform: 'android',
        physicalKey: PhysicalKeyboardKey.escape,
      );
      await settle(tester);
      expect(film.ui.chrome.isHeld, isFalse);
      await film.back(tester);
      expect(_title, findsOneWidget);
    });

    _test('puts them away from under a mouse that rests on them', _tv, (
      tester,
      film,
    ) async {
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(
        location: tester.getCenter(find.byKey(PlayerKeys.seekBar)),
      );
      addTearDown(mouse.removePointer);
      await settle(tester);
      expect(film.ui.chrome.isHeld, isTrue);
      await film.back(tester);
      expect(_bars, findsNothing);
      expect(_title, findsNothing);
      expect(film.ui.chrome.isHeld, isFalse);
      await film.back(tester);
      expect(_title, findsOneWidget);
    });

    _test('puts them away from under a drag on the seek bar', _tv, (
      tester,
      film,
    ) async {
      final bar = tester.getCenter(find.byKey(PlayerKeys.seekBar));
      final finger = await tester.startGesture(bar);
      await finger.moveBy(const Offset(40, 0));
      await tester.pump();
      await film.back(tester);
      expect(_bars, findsNothing);
      expect(_title, findsNothing);
      film.engine.calls.clear();
      await finger.up();
      await settle(tester);
      expect(film.seeks, isEmpty);
      expect(film.ui.chrome.isHeld, isFalse);
    });

    _test('ends a seek with a key that is held where it is', _tv, (
      tester,
      film,
    ) async {
      const right = LogicalKeyboardKey.arrowRight;
      await film.hide(tester);
      await tester.sendKeyDownEvent(right);
      await tester.sendKeyRepeatEvent(right);
      await settle(tester);
      expect(film.ui.chromeMode.value, ChromeMode.seekBar);
      await film.back(tester);
      final sought = film.seeks.length;
      for (var i = 0; i < 3; i++) {
        await tester.sendKeyRepeatEvent(right);
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(_bars, findsNothing);
      expect(film.seeks, hasLength(sought));
      expect(_title, findsNothing);
      await tester.sendKeyUpEvent(right);
      await film.key(tester, right);
      expect(film.ui.chromeMode.value, ChromeMode.seekBar);
    });

    _test('on a TV puts the controls away and then leaves', _tv, (
      tester,
      film,
    ) async {
      await film.back(tester);
      expect(_bars, findsNothing);
      await film.back(tester);
      expect(_title, findsOneWidget);
    });

    _test(
      'takes the offer of the next episode for a no, and is one press as a '
      'key and as a pop',
      () => _Film(PlayerFormFactor.tv, episode: firstEpisode),
      (tester, film) async {
        final card = find.byKey(PlayerKeys.upNextCard);
        await report(
          tester,
          film.engine,
          position: filmLength - const Duration(seconds: 10),
        );
        await settle(tester);
        expect(card, findsOneWidget);
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.binding.handlePopRoute();
        await settle(tester);
        expect(card, findsNothing);
        expect(_title, findsNothing);
        expect(film.session.viewState.value.upNext, isNull);
      },
    );

    _test('leaves a full screen before the player', _desktop, (
      tester,
      film,
    ) async {
      film.session.onFullscreen(full: true);
      await settle(tester);
      await film.key(tester, LogicalKeyboardKey.escape);
      expect(film.system.log, contains('toggleFullscreen'));
      expect(_title, findsNothing);
      film.session.onFullscreen(full: false);
      await settle(tester);
      await film.key(tester, LogicalKeyboardKey.escape);
      expect(_title, findsOneWidget);
    });

    _test('as the arrow of the bar leaves at once', _phone, (
      tester,
      film,
    ) async {
      await tester.tap(find.byKey(PlayerKeys.backButton));
      await settle(tester);
      expect(_title, findsOneWidget);
    });
  });

  group('once the film is over', () {
    _test('there is its card and nothing under it', _desktop, (
      tester,
      film,
    ) async {
      await report(tester, film.engine, position: filmLength);
      film.engine.end();
      await settle(tester);
      expect(film.session.viewState.value.ended, EndedKind.finished);
      expect(_bars, findsNothing);
      film.engine.calls.clear();
      for (final key in [
        LogicalKeyboardKey.keyK,
        LogicalKeyboardKey.keyJ,
        LogicalKeyboardKey.keyL,
        LogicalKeyboardKey.keyO,
        LogicalKeyboardKey.keyN,
        LogicalKeyboardKey.arrowUp,
      ]) {
        await film.key(tester, key);
      }
      expect(film.engine.calls, isEmpty);
      expect(find.byKey(PlayerKeys.panel), findsNothing);
      for (var i = 0; i < 6; i++) {
        await film.key(tester, LogicalKeyboardKey.tab);
        final at = FocusManager.instance.primaryFocus!.context!;
        expect(
          at.findAncestorWidgetOfExactType<PlayerPrompts>(),
          isNotNull,
          reason: 'the focus stays on the card',
        );
      }
      expect(_bars, findsNothing);
      await film.key(tester, LogicalKeyboardKey.escape);
      expect(_title, findsOneWidget);
    });

    for (final key in [
      LogicalKeyboardKey.keyN,
      LogicalKeyboardKey.mediaTrackNext,
    ]) {
      _test(
        '${key.keyLabel} plays the next episode that its card offers',
        () => _Film(PlayerFormFactor.desktop, episode: firstEpisode),
        (tester, film) async {
          await film.nearTheEnd(tester, const Duration(seconds: 14));
          await film.key(tester, LogicalKeyboardKey.escape);
          await report(tester, film.engine, position: filmLength);
          film.engine.end();
          await settle(tester);
          expect(film.session.viewState.value.ended, EndedKind.declinedNext);
          await film.key(tester, key);
          expect(film.session.viewState.value.ended, isNull);
          expect(film.session.currentEpisode, secondEpisode);
        },
      );
    }

    _test('its card waits behind an open panel', _tv, (tester, film) async {
      await film.key(tester, LogicalKeyboardKey.keyO);
      expect(find.byKey(PlayerKeys.panel), findsOneWidget);
      await report(tester, film.engine, position: filmLength);
      film.engine.end();
      await settle(tester);
      final card = find.byKey(PlayerKeys.endedCard);
      expect(find.byKey(PlayerKeys.panel), findsOneWidget);
      expect(card, findsNothing);
      await film.back(tester);
      expect(find.byKey(PlayerKeys.panel), findsNothing);
      expect(card, findsOneWidget);
      expect(_focused, 'player-close');
    });

    _test('OK on a TV leaves it', _tv, (tester, film) async {
      await report(tester, film.engine, position: filmLength);
      film.engine.end();
      await settle(tester);
      film.engine.calls.clear();
      await film.key(tester, _ok);
      expect(find.byKey(PlayerKeys.endedCard), findsNothing);
      expect(film.engine.calls, isEmpty);
    });

    for (final (form, key) in [
      (_tv, LogicalKeyboardKey.mediaPlayPause),
      (_tv, LogicalKeyboardKey.mediaPlay),
      (_desktop, LogicalKeyboardKey.space),
    ]) {
      _test('${key.debugName} starts it again', form, (tester, film) async {
        await report(tester, film.engine, position: filmLength);
        film.engine.end();
        await settle(tester);
        expect(film.session.viewState.value.ended, EndedKind.finished);
        expect(_focused, 'player-close');
        film.engine.calls.clear();
        await film.key(tester, key);
        expect(film.session.viewState.value.ended, isNull);
        expect(film.engine.calls, isNotEmpty);
      });
    }

    _test('Space presses the button that one has gone to', _desktop, (
      tester,
      film,
    ) async {
      await report(tester, film.engine, position: filmLength);
      film.engine.end();
      await settle(tester);
      await film.key(tester, LogicalKeyboardKey.arrowRight);
      expect(_focused, 'player-startAgain');
      await film.key(tester, LogicalKeyboardKey.arrowLeft);
      expect(_focused, 'player-close');
      film.engine.calls.clear();
      await film.key(tester, LogicalKeyboardKey.space);
      expect(find.byKey(PlayerKeys.endedCard), findsNothing);
      expect(film.engine.calls, isEmpty);
    });

    _test('the double speed that was held is over too', _phone, (
      tester,
      film,
    ) async {
      final finger = await tester.startGesture(_picture);
      await tester.pump(const Duration(milliseconds: 600));
      expect(film.rates, ['2.0']);
      await report(tester, film.engine, position: filmLength);
      film.engine.end();
      await settle(tester);
      expect(film.rates, ['2.0', '1.0']);
      await finger.up();
    });
  });

  // A window that goes to full screen may give the focus to the page under the
  // player, where Space would open the film once more.
  group('the page under it', () {
    _test('gets no key, also when the window gives it the focus', _desktop, (
      tester,
      film,
    ) async {
      final before = film.overFilm;
      await tester.tap(_button('Fullscreen'));
      film.opener.requestFocus();
      tester.view.physicalSize = const Size(1920, 1080);
      await settle(tester);
      expect(film.overFilm, same(before));
      expect(film.opener.hasFocus, isFalse);

      film.engine.calls.clear();
      await film.key(tester, LogicalKeyboardKey.space);
      expect(film.engine.calls, ['pause']);
      expect(film.opened, 0);
      expect(_title, findsNothing);
    });

    _test('hands a TV\'s remote to Play/Pause', _tv, (tester, film) async {
      expect(film.opener.hasFocus, isFalse);
      expect(film.overFilm.film.focus.at, PlayerStop.playPause);
    });
  });

  group('what opens over it', () {
    _test(
      'the panel takes the controls away, and gives them back with the '
      'focus where it was',
      _tv,
      (tester, film) async {
        await film.key(tester, LogicalKeyboardKey.arrowRight);
        expect(
          FocusManager.instance.primaryFocus?.debugLabel,
          'player-options',
        );
        await film.key(tester, _ok);
        expect(find.byKey(PlayerKeys.panel), findsOneWidget);
        expect(_bars, findsNothing);
        await tester.pump(const Duration(seconds: 10));
        await film.back(tester);
        expect(find.byKey(PlayerKeys.panel), findsNothing);
        expect(_bars, findsOneWidget);
        expect(
          FocusManager.instance.primaryFocus?.debugLabel,
          'player-options',
        );
      },
    );

    _test('the speed is set at once and told', _desktop, (tester, film) async {
      await tester.tap(_button('Speed: 1x'));
      await settle(tester);
      final dial = find.byKey(PlayerKeys.sliderDialog);
      expect(dial, findsOneWidget);
      await tester.tap(find.descendant(of: dial, matching: find.text('1.5x')));
      await settle(tester);
      expect(film.rates, ['1.5']);
      await film.back(tester);
      expect(dial, findsNothing);
      expect(_button('Speed: 1.5x'), findsOneWidget);
    });

    _test('the speed goes with the film: the next one starts at 1x', _desktop, (
      tester,
      film,
    ) async {
      await tester.tap(_button('Speed: 1x'));
      await settle(tester);
      await tester.tap(find.descendant(of: _dial, matching: find.text('1.5x')));
      await settle(tester);
      await film.back(tester);
      expect(_button('Speed: 1.5x'), findsOneWidget);

      // All that the app keeps is there for the next film too.
      final settings = film.container.read(playerSettingsProvider).requireValue;
      await film.close(tester);
      final next = _Film(
        PlayerFormFactor.desktop,
        settings: settings,
        stored: film.stored,
      );
      await next.show(tester);
      expect(_button('Speed: 1x'), findsOneWidget);
      // The reports of a test's engine are at 1x whatever it was told.
      expect(next.started, isNot(contains('rate:1.5')));
      await next.close(tester);
    });

    _test(
      'a key goes from the bar into the dial, and back to its button',
      _tv,
      (tester, film) async {
        String? focused() => FocusManager.instance.primaryFocus?.debugLabel;
        await film.key(tester, LogicalKeyboardKey.arrowDown);
        for (var i = 0; focused() != 'player-volume'; i++) {
          expect(i, lessThan(12), reason: 'the button is within reach');
          await film.key(tester, LogicalKeyboardKey.arrowRight);
        }
        await film.key(tester, _ok);
        final dial = find.byKey(PlayerKeys.sliderDialog);
        expect(dial, findsOneWidget);
        // It is on + there.
        await film.key(tester, _ok);
        expect(film.callsOf('volume'), ['1.05']);
        await film.key(tester, LogicalKeyboardKey.escape);
        expect(dial, findsNothing);
        expect(focused(), 'player-volume');
      },
    );

    _test('a TV has the volume above the set\'s own', _tv, (
      tester,
      film,
    ) async {
      await tester.tap(_button('Volume'));
      await settle(tester);
      final dial = find.byKey(PlayerKeys.sliderDialog);
      final presets = find.descendant(of: dial, matching: find.text('150%'));
      await tester.tap(presets);
      await settle(tester);
      expect(film.callsOf('volume'), ['1.5']);
      expect(film.volume.writes, isEmpty);
      await film.back(tester);
    });

    _test('the torrent\'s card comes and goes with its button', _desktop, (
      tester,
      film,
    ) async {
      final card = find.byKey(PlayerKeys.torrentStatsCard);
      // The card has the same name for a screen reader.
      final button = find.byKey(PlayerKeys.button(PlayerStop.torrentStats));
      expect(button, findsNothing);
      await film.seeds(tester, _torrent);
      film.ui.chrome.poke();
      await settle(tester);
      expect(card, findsNothing);
      await tester.tap(button);
      await settle(tester);
      expect(card, findsOneWidget);
      await film.hide(tester);
      expect(card, findsOneWidget, reason: 'it stays when the controls go');
      film.ui.chrome.poke();
      await settle(tester);
      await tester.tap(button);
      await settle(tester);
      expect(card, findsNothing);
    });

    _test('a dialog of somebody else keeps its focus and its keys', _desktop, (
      tester,
      film,
    ) async {
      final pressed = FocusNode();
      addTearDown(pressed.dispose);
      unawaited(
        showDialog<void>(
          context: film.overFilm.context,
          builder: (context) => Dialog(
            child: TextButton(
              focusNode: pressed,
              autofocus: true,
              onPressed: Navigator.of(context).pop,
              child: const Text('Close it'),
            ),
          ),
        ),
      );
      await settle(tester);
      expect(pressed.hasPrimaryFocus, isTrue);
      await film.key(tester, LogicalKeyboardKey.space);
      expect(find.byType(Dialog), findsNothing);
      expect(film.engine.calls, isEmpty);
      expect(film.opened, 0);
    });

    _test('Play/Pause goes on working in the panel and in a dial', _tv, (
      tester,
      film,
    ) async {
      for (final (button, opened) in [
        ('Options', PlayerKeys.panel),
        ('Speed: 1x', PlayerKeys.sliderDialog),
      ]) {
        film.ui.chrome.poke();
        await settle(tester);
        await tester.tap(_button(button));
        await settle(tester);
        final focus = FocusManager.instance.primaryFocus;
        film.engine.calls.clear();
        await film.key(tester, LogicalKeyboardKey.mediaPlayPause);
        await film.key(tester, LogicalKeyboardKey.mediaPlayPause);
        expect(film.engine.calls, ['pause', 'play'], reason: button);
        await film.key(tester, LogicalKeyboardKey.keyK);
        expect(film.engine.calls, hasLength(2), reason: 'a letter is not');
        expect(find.byKey(opened), findsOneWidget);
        expect(FocusManager.instance.primaryFocus, focus);
        await film.back(tester);
      }
    });

    _test('and so do the keys that seek, in the panel', _tv, (
      tester,
      film,
    ) async {
      await report(tester, film.engine, position: const Duration(minutes: 10));
      await tester.tap(_button('Options'));
      await settle(tester);
      final focus = FocusManager.instance.primaryFocus;
      await film.key(tester, LogicalKeyboardKey.mediaFastForward);
      expect(film.seeks, hasLength(1));
      expect(int.parse(film.seeks.last), greaterThan(600000));
      await seekArrives(tester, film.engine);
      await film.key(tester, LogicalKeyboardKey.mediaRewind);
      expect(film.seeks, hasLength(2));
      expect(int.parse(film.seeks.last), lessThan(int.parse(film.seeks.first)));
      expect(find.byKey(PlayerKeys.panel), findsOneWidget);
      expect(FocusManager.instance.primaryFocus, focus);
    });

    _test('Back after Play/Pause in the panel goes to its button', _tv, (
      tester,
      film,
    ) async {
      await film.key(tester, LogicalKeyboardKey.arrowRight);
      await film.key(tester, _ok);
      expect(find.byKey(PlayerKeys.panel), findsOneWidget);
      await film.key(tester, LogicalKeyboardKey.mediaPlayPause);
      await film.back(tester);
      expect(film.overFilm.film.focus.at, PlayerStop.options);
    });

    for (final (form, make) in [('TV', _tv), ('desktop', _desktop)]) {
      _test('opened with O it leaves the focus with the player: $form', make, (
        tester,
        film,
      ) async {
        await film.hide(tester);
        await film.key(tester, LogicalKeyboardKey.keyO);
        expect(find.byKey(PlayerKeys.panel), findsOneWidget);
        // The film had it, and no button: it comes in all the same.
        expect(focusedStopId(), startsWith('player.panel.sources.'));
        await film.back(tester);
        expect(find.byKey(PlayerKeys.panel), findsNothing);
        expect(film.opener.hasFocus, isFalse);
        film.engine.calls.clear();
        await film.key(tester, LogicalKeyboardKey.mediaPlayPause);
        expect(film.engine.calls, ['pause']);
        expect(film.opened, 0);
      });
    }

    _test(
      'the offer of the next episode that came meanwhile has the focus after it',
      () => _Film(PlayerFormFactor.tv, episode: firstEpisode),
      (tester, film) async {
        await tester.tap(_button('Options'));
        await settle(tester);
        await report(
          tester,
          film.engine,
          position: filmLength - const Duration(seconds: 12),
        );
        await settle(tester);
        await film.back(tester);
        expect(find.byKey(PlayerKeys.panel), findsNothing);
        expect(find.byKey(PlayerKeys.upNextCard), findsOneWidget);
        final at = FocusManager.instance.primaryFocus!.context!;
        expect(at.findAncestorWidgetOfExactType<PlayerPrompts>(), isNotNull);
      },
    );

    _test(
      'and it after a dial too, with a remote',
      () => _Film(PlayerFormFactor.tv, episode: firstEpisode),
      (tester, film) async {
        await tester.tap(_button('Speed: 1x'));
        await settle(tester);
        expect(_dial, findsOneWidget);
        await film.nearTheEnd(tester, const Duration(seconds: 12));
        await film.back(tester);
        expect(_dial, findsNothing);
        expect(_card, findsOneWidget);
        final at = FocusManager.instance.primaryFocus!.context!;
        expect(at.findAncestorWidgetOfExactType<PlayerPrompts>(), isNotNull);
      },
    );

    for (final (what, begin) in [
      (
        'another source',
        (_Film film) => film.engine.fail(FailureKind.unsupported),
      ),
      ('the next episode', (_Film film) => film.session.next()),
    ]) {
      _test(
        'a dial goes with its film: $what',
        () => _Film(PlayerFormFactor.tv, episode: firstEpisode),
        (tester, film) async {
          await tester.tap(_button('Speed: 1x'));
          await settle(tester);
          expect(_dial, findsOneWidget);
          await film.anew(tester, () => begin(film));
          expect(_dial, findsNothing);
          // And the player goes on as one that nothing lies over.
          await film.key(tester, LogicalKeyboardKey.mediaPlayPause);
          expect(film.engine.calls, contains('pause'));
        },
      );
    }

    _test('Options opens on the tab used last', _tv, (tester, film) async {
      PanelMemory.app.last = null;
      addTearDown(() => PanelMemory.app.last = null);
      bool shows(PlayerPanelTab tab) => tester
          .widgetList<PlayerPanel>(find.byType(PlayerPanel))
          .any((panel) => panel.initialTab == tab);
      await tester.tap(_button('Options'));
      await settle(tester);
      expect(shows(PlayerPanelTab.sources), isTrue);
      await tester.tap(find.text('Subtitles'));
      await settle(tester);
      await film.back(tester);
      expect(find.byType(PlayerPanel), findsNothing);
      await tester.tap(_button('Options'));
      await settle(tester);
      expect(shows(PlayerPanelTab.subtitles), isTrue);
    });

    _test('what is held ends as something opens', _desktop, (
      tester,
      film,
    ) async {
      await tester.sendKeyDownEvent(LogicalKeyboardKey.space);
      await tester.sendKeyRepeatEvent(LogicalKeyboardKey.space);
      await tester.pump();
      expect(film.rates, ['2.0']);
      unawaited(
        showDialog<void>(
          context: tester.element(_bars),
          builder: (_) => const Text('something'),
        ),
      );
      await settle(tester);
      expect(film.rates, ['2.0', '1.0']);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.space);
    });
  });

  _test(
    'the device\'s volume is the player\'s, and its keys are told',
    _phone,
    (tester, film) async {
      film.volume.rocker(0.4);
      await settle(tester);
      expect(find.text('40%'), findsOneWidget);
      await tester.pump(const Duration(seconds: 2));
      await tester.dragFrom(const Offset(700, 200), const Offset(0, 100));
      await tester.pump();
      expect(film.volume.writes, isNotEmpty);
      expect(film.volume.level, lessThan(0.4));
      await settle(tester);
    },
  );

  for (final form in [PlayerFormFactor.phone, PlayerFormFactor.tablet]) {
    _test(
      'the picture in a window beside the page is brought back with the button '
      'in its place, but not behind the lock: ${form.name}',
      () => _BringsBackFilm(form),
      (tester, film) async {
        const name = 'Bring the picture back';
        film.engine.send(const PipChanged(true));
        await settle(tester);
        expect(_bars, findsOneWidget);
        await tester.tap(_button(name));
        await settle(tester);
        expect((film.controller as _BringsBack).asked, 1);

        film.ui.locked.value = true;
        await settle(tester);
        expect(_button(name), findsNothing);
        expect(find.text('Playing in picture-in-picture'), findsOneWidget);
        film.ui.locked.value = false;
        film.engine.send(const PipChanged(false));
        await settle(tester);
        expect(_button(name), findsNothing);
      },
    );
  }
  _test(
    'the numbers of the film are up where Settings have them on, and I '
    'takes them away and brings them back',
    _desktop,
    (tester, film) async {
      final numbers = find.text('Dropped frames');
      expect(numbers, findsNothing);
      await film.container
          .read(preferencesProvider)
          .set(PrefKeys.playerStatsOverlay, true);
      await settle(tester);
      expect(numbers, findsOneWidget);
      await film.key(tester, LogicalKeyboardKey.keyI);
      expect(numbers, findsNothing);
      await film.key(tester, LogicalKeyboardKey.keyI);
      expect(numbers, findsOneWidget);
    },
  );

  _test('the subtitles and the audio change with a key, by name', _desktop, (
    tester,
    film,
  ) async {
    TrackInfo track(TrackType type, String id, String label) =>
        TrackInfo(ref: TrackRef(type, id), label: label, language: id);
    film.engine.setTracks([
      track(TrackType.audio, 'en', 'English'),
      track(TrackType.audio, 'hi', 'Hindi'),
      track(TrackType.text, 'en', 'English'),
    ]);
    await settle(tester);
    await film.key(tester, LogicalKeyboardKey.keyV);
    expect(find.textContaining('Subtitles: '), findsWidgets);
    await film.key(tester, LogicalKeyboardKey.keyB);
    expect(find.textContaining('Audio: '), findsWidgets);
  });
}
