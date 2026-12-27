// What the player draws over a film that plays: what is up and when, what keeps
// it up, what each part is called and what a press on it asks for.
import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nightfall/nightfall.dart'
    show FocusEngine, NfInteractive, NfMenuRow, NfSpinner, NfTheme;
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart'
    hide MediaType;
import 'package:sky_player_platform_interface/testing.dart';
import 'package:sky_test/drawn_contrast.dart';
import 'package:sky_test/sky_test.dart' show MaterialUiFinders, skipGoldens;
import 'package:skystream/features/player/application/chrome_visibility_controller.dart';
import 'package:skystream/features/player/application/playback_notifier.dart';
import 'package:skystream/features/player/application/player_ui_controller.dart'
    show ChromeMode;
import 'package:skystream/features/player/presentation/film_prompts.dart';
import 'package:skystream/features/player/presentation/input/player_focus.dart';
import 'package:skystream/features/player/presentation/input/player_input.dart'
    show PlayerInput;
import 'package:skystream/features/player/presentation/player_keys.dart';
import 'package:skystream/features/player/presentation/screen/offer_pill.dart';
import 'package:skystream/features/player/presentation/screen/player_bar_button.dart';
import 'package:skystream/features/player/presentation/screen/player_bars.dart';
import 'package:skystream/features/player/presentation/screen/player_clock_view.dart';
import 'package:skystream/features/player/presentation/screen/player_prompts_view.dart';
import 'package:skystream/features/player/presentation/screen/seek_bar.dart';
import 'package:skystream/features/player/presentation/seek_bar_controller.dart';
import 'package:skystream/features/player/presentation/view_models/player_bar.dart';
import 'package:skystream/features/player/presentation/view_models/player_metrics.dart';
import 'package:skystream/features/player/presentation/view_models/player_places.dart';
import 'package:skystream/features/player/presentation/view_models/player_prompts.dart';
import 'package:skystream/features/player/presentation/view_models/player_seek_bar.dart';
import 'package:skystream/features/player/presentation/view_models/player_stops.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

import '../../../support/app_golden.dart' show loadAppTestFonts;
import '../support/drawn_text.dart';
import '../support/no_shadows.dart';
import '../support/screen_colours.dart';

const _hour = Duration(hours: 1);
const _engine = EngineCapabilities(
  name: 'fake',
  maxRate: 4,
  videoFits: {VideoFit.fit, VideoFit.crop, VideoFit.stretch},
);

const _windows = {
  DeviceClass.phone: Size(844, 390),
  DeviceClass.tablet: Size(1180, 820),
  DeviceClass.desktop: Size(1440, 810),
  DeviceClass.tv: Size(960, 540),
};

const _hint = StartOverHint('Paused at 31:04');
const _goOn = GoOnHint(
  'Go on from 41:12',
  does: 'Go on from 41:12, where you stopped on another device',
);

/// A series in its middle, playing.
BarFacts _series(
  DeviceClass device, {
  bool live = false,
  double rate = 1,
  bool torrent = false,
  bool statsShown = false,
  bool playing = true,
  bool paused = false,
}) => BarFacts(
  device: device,
  engine: _engine,
  hasPrevious: true,
  hasNext: true,
  live: live,
  torrent: torrent,
  statsShown: statsShown,
  canRotate: device == DeviceClass.phone,
  devicePip: device == DeviceClass.phone,
  canFullscreen: device == DeviceClass.desktop,
  playing: playing,
  paused: paused,
  rate: rate,
  subtitle: 'English',
);

/// The bars on an engine of the port, with all they ask for.
class _Bars {
  _Bars({
    this.device = DeviceClass.phone,
    BarFacts? facts,
    this.weak = false,
    Duration? window,
    bool seekable = true,
    bool isPlaying = true,
  }) : facts = facts ?? _series(device),
       engine = FakePlayerEngine() {
    playback = PlaybackNotifier(engine);
    chrome = ChromeVisibilityController(isPlaying: () => isPlaying);
    mode = ValueNotifier(ChromeMode.full);
    chrome.addListener(
      () => mode.value = chrome.value ? ChromeMode.full : ChromeMode.hidden,
    );
    seekBar = SeekBarController(
      playback,
      facts: SeekFacts(device: device, live: this.facts.live),
    );
    engine.emit(
      PlayerSnapshot(
        state: PlaybackState.ready,
        paused: true,
        clock: PlaybackClock.zero.stoppedAt(const Duration(minutes: 30)),
        duration: _hour,
        isLive: this.facts.live,
        isSeekable: seekable,
        seekableStart: window == null ? null : Duration.zero,
        seekableEnd: window,
      ),
    );
  }

  final DeviceClass device;
  BarFacts facts;
  final bool weak;
  final FakePlayerEngine engine;
  late final PlaybackNotifier playback;
  late final ChromeVisibilityController chrome;
  late final ValueNotifier<ChromeMode> mode;
  late final SeekBarController seekBar;
  final focus = PlayerFocus();
  late final prompts = FilmPrompts(
    playback: playback,
    focus: focus,
    device: () => device,
    onAnswer: answered.add,
    onChip: () {},
  );

  /// What has been pressed that offers another place.
  final answered = <PlayerStop>[];
  final pressed = <PlayerStop>[];
  final steps = <Duration>[];
  int onPicture = 0;

  /// [corner]: with what is asked in the corner over them, as in the player.
  Future<void> show(
    WidgetTester tester, {
    Size? window,
    EdgeInsets safeArea = EdgeInsets.zero,
    Locale locale = const Locale('en'),
    double textScale = 1,
    bool reduceMotion = false,
    Color behind = const Color(0xFF000000),
    bool corner = false,
    PlayerHeading heading = (
      title: 'Harbour Lights',
      rest: 'S2 E4 · The long way home',
    ),
  }) async {
    tester.view
      ..physicalSize = window ?? _windows[device]!
      ..devicePixelRatio = 1
      ..viewPadding = FakeViewPadding(
        left: safeArea.left,
        top: safeArea.top,
        right: safeArea.right,
        bottom: safeArea.bottom,
      );
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        // As in the app, whose menus open above the player's own look.
        theme: NfTheme.build(device: device),
        locale: locale,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        // As the app has one above its pages, for the menu.
        builder: (context, navigator) => FocusEngine(child: navigator!),
        home: Builder(
          builder: (context) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: TextScaler.linear(textScale),
              disableAnimations: reduceMotion,
            ),
            child: Stack(
              fit: StackFit.expand,
              children: [
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => onPicture++,
                  child: ColoredBox(color: behind),
                ),
                PlayerBars(
                  chrome: chrome,
                  mode: mode,
                  focus: focus,
                  facts: facts,
                  heading: heading,
                  seekBar: seekBar,
                  weak: weak,
                  onPressed: pressed.add,
                  onStep: steps.add,
                  prompts: prompts,
                ),
                if (corner)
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
    );
    await tester.pump();
  }

  Future<void> report(WidgetTester tester, PlayerSnapshot snapshot) async {
    engine.emit(snapshot);
    await tester.idle();
    await tester.pump();
  }

  /// In the body of a test, not after it: a timer that is left then is an error.
  Future<void> dispose(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    expect(chrome.isHeld, isFalse, reason: 'a hold is left behind');
    prompts.dispose();
    focus.dispose();
    seekBar.dispose();
    mode.dispose();
    chrome.dispose();
    playback.dispose();
    await engine.dispose();
  }
}

final _top = find.byKey(PlayerKeys.topBar);
final _bottom = find.byKey(PlayerKeys.bottomBar);
final _middle = find.byKey(PlayerKeys.centreCluster);
final _spinner = find.byKey(PlayerKeys.bufferingIndicator);
final _clock = find.byType(PlayerClockView);
final _offer = find.byType(OfferPill);

/// The button that is called [label].
Finder _button(String label) => find.byWidgetPredicate(
  (widget) => widget is PlayerBarButton && widget.label == label,
);

/// Lets what fades finish.
Future<void> _faded(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 250));
  await tester.pump();
}

/// What the bars put in layers with an effect: over a platform view each costs a
/// surface of its own size.
List<Rect> _fades(WidgetTester tester) => [
  for (final element in find.byType(FadeTransition).evaluate())
    if (find
        .ancestor(
          of: find.byElementPredicate((other) => other == element),
          matching: find.byType(PlayerBars),
        )
        .evaluate()
        .isNotEmpty)
      tester.getRect(find.byElementPredicate((other) => other == element)),
];

void main() {
  // As wide as the viewer's text is.
  setUpAll(loadAppTestFonts);

  // Nothing has an outline or a shadow: the shade is what all is read on, and
  // under the clock and the buttons a pill as well.
  // WCAG: 4.5 : 1 for text (1.4.3), 3 : 1 for large text, for signs and for what a
  // control is told by (1.4.11). The title counts as large.
  group('over a white picture', () {
    const white = Color(0xFFFFFFFF);
    const windows = <String, (DeviceClass, Size, EdgeInsets)>{
      'a small phone': (DeviceClass.phone, Size(568, 320), EdgeInsets.zero),
      'a phone with a notch': (
        DeviceClass.phone,
        Size(844, 390),
        EdgeInsets.fromLTRB(47, 0, 47, 21),
      ),
      'an upright phone': (
        DeviceClass.phone,
        Size(390, 844),
        EdgeInsets.fromLTRB(0, 47, 0, 34),
      ),
      'a tablet': (
        DeviceClass.tablet,
        Size(1194, 834),
        EdgeInsets.only(top: 24, bottom: 20),
      ),
      'a small window': (DeviceClass.desktop, Size(480, 400), EdgeInsets.zero),
      'a large window': (DeviceClass.desktop, Size(1440, 810), EdgeInsets.zero),
      'a TV': (DeviceClass.tv, Size(960, 540), EdgeInsets.zero),
    };
    for (final MapEntry(key: name, value: (device, window, safeArea))
        in windows.entries) {
      for (final textScale in [1.0, if (device != DeviceClass.tv) 2.0]) {
        testWidgets('all on the bars of $name can be read, text x $textScale', (
          tester,
        ) async {
          final bars = _Bars(device: device)..prompts.ask(null, _hint);
          await bars.show(
            tester,
            window: window,
            safeArea: safeArea,
            textScale: textScale,
            behind: white,
          );
          await _faded(tester);
          final drawn = await DrawnWindow.of(tester);
          final both = find.byWidgetPredicate(
            (widget) =>
                widget.key == PlayerKeys.topBar ||
                widget.key == PlayerKeys.bottomBar,
          );
          final words = drawnPieces(tester, both);
          expect(
            words.map((word) => word.$1),
            containsAll(['Harbour Lights', 'S2 E4 · The long way home']),
          );
          double least(String word) => word.contains('Harbour') ? 3 : 4.5;
          final faint = {
            for (final (word, place) in words)
              if (drawn.contrastIn(place) case final seen
                  when seen < least(word))
                word: seen,
            for (final button in tester.widgetList<PlayerBarButton>(
              find.descendant(of: both, matching: find.byType(PlayerBarButton)),
            ))
              if (drawn.contrastIn(
                    Rect.fromCenter(
                      center: tester.getCenter(find.byWidget(button)),
                      width: 24,
                      height: 24,
                    ),
                  )
                  case final seen when seen < 3)
                button.label: seen,
          };
          expect(faint, isEmpty);
          expectNoShadows();
          await bars.dispose(tester);
        });
      }

      testWidgets('the seek bar of $name stands out', (tester) async {
        final bars = _Bars(device: device);
        await bars.show(
          tester,
          window: window,
          safeArea: safeArea,
          behind: white,
        );
        await _faded(tester);
        final drawn = await DrawnWindow.of(tester);
        final metrics = PlayerMetrics(
          device: device,
          window: window,
          safeArea: safeArea,
        );
        final line = metrics.seekTrack;
        // Half of the film is played. The thumb is what tells where it is: what is
        // to come is quiet on purpose.
        double at(double part, double above) => drawn.luminanceAt(
          Offset(line.left + line.width * part, line.top - above),
        );
        final seen = {
          'played': contrast(at(0.25, -line.height / 2), at(0.25, 3)),
          'the thumb': drawn.contrastIn(
            Rect.fromCenter(
              center: line.center,
              width: metrics.thumb.width,
              height: metrics.thumb.height,
            ),
          ),
        };
        expect(
          seen.values,
          everyElement(greaterThanOrEqualTo(3)),
          reason: '$seen',
        );
        // It can be seen all the same.
        final toCome = at(0.75, -line.height / 2);
        expect(contrast(toCome, at(0.75, 3)), greaterThan(1.4));
        expect(contrast(at(0.25, -line.height / 2), toCome), greaterThan(1.7));
        await bars.dispose(tester);
      });
    }
  });

  group('what is up:', () {
    for (final device in DeviceClass.values) {
      testWidgets('on a ${device.name}', (tester) async {
        final bars = _Bars(device: device);
        await bars.show(tester);
        final touch =
            device == DeviceClass.phone || device == DeviceClass.tablet;
        // The film, and below it the episode.
        final title = tester.getRect(find.text('Harbour Lights'));
        final episode = tester.getRect(find.text('S2 E4 · The long way home'));
        expect(episode.top, greaterThanOrEqualTo(title.bottom));
        expect(episode.left, title.left);
        expect(find.byType(SeekBar), findsOneWidget);
        expect(_clock, findsOneWidget);
        expect(_middle, touch ? findsOneWidget : findsNothing);
        expect(_button('Pause'), touch ? findsNothing : findsOneWidget);
        expect(
          find.byKey(PlayerKeys.backButton),
          device == DeviceClass.tv ? findsNothing : findsOneWidget,
        );
        expect(_button('Options, subtitles: English'), findsOneWidget);
        await bars.dispose(tester);
      });
    }

    testWidgets('nothing in a window too small for it', (tester) async {
      final bars = _Bars();
      await bars.show(tester, window: const Size(240, 135));
      expect(_top, findsNothing);
      expect(_bottom, findsNothing);
      expect(_middle, findsNothing);
      await bars.show(tester);
      expect(_top, findsOneWidget);
      await bars.dispose(tester);
    });

    testWidgets('the seek bar alone, with its time, while a remote seeks', (
      tester,
    ) async {
      final bars = _Bars(device: DeviceClass.tv);
      await bars.show(tester);
      bars.mode.value = ChromeMode.seekBar;
      await tester.pump();
      expect(_top, findsNothing);
      expect(_clock, findsNothing);
      expect(find.byType(PlayerBarButton), findsNothing);
      expect(tester.widget<SeekBar>(find.byType(SeekBar)).timed, isTrue);
      bars.mode.value = ChromeMode.full;
      await tester.pump();
      expect(tester.widget<SeekBar>(find.byType(SeekBar)).timed, isFalse);
      expect(_top, findsOneWidget);
      await bars.dispose(tester);
    });

    testWidgets('steps in the middle only where one can seek', (tester) async {
      final bars = _Bars(seekable: false);
      await bars.show(tester);
      final discs = find.descendant(of: _middle, matching: find.byType(Icon));
      expect(discs, findsOneWidget);
      await bars.report(tester, bars.engine.current.copyWith(isSeekable: true));
      expect(discs, findsNWidgets(3));
      await bars.dispose(tester);
    });

    testWidgets('steps in the middle of a film in the making, and no thumb', (
      tester,
    ) async {
      final bars = _Bars();
      await bars.show(tester);
      final now = bars.engine.current;
      PlayerSnapshot making(Duration? to) => PlayerSnapshot(
        state: now.state,
        paused: now.paused,
        clock: now.clock,
        isSeekable: true,
        seekableStart: to == null ? null : Duration.zero,
        seekableEnd: to,
      );
      final discs = find.descendant(of: _middle, matching: find.byType(Icon));
      await bars.report(tester, making(null));
      expect(discs, findsOneWidget);
      await bars.report(tester, making(const Duration(minutes: 40)));
      expect(discs, findsNWidgets(3));
      expect(bars.seekBar.value.place, isNull);
      expect(find.text('30:00 / --:--', findRichText: true), findsOneWidget);
      expect(
        find.text(lookupAppLocalizations(const Locale('en')).live),
        findsNothing,
      );
      await bars.dispose(tester);
    });
  });

  // The film is a platform view on some systems: a layer over it is a surface of
  // that size, and a layer that comes and goes over all of it once made black
  // pictures.
  group('layers:', () {
    for (final device in DeviceClass.values) {
      testWidgets('on a ${device.name} none is larger than its part', (
        tester,
      ) async {
        final bars = _Bars(device: device);
        await bars.show(tester);
        final metrics = PlayerMetrics(
          device: device,
          window: _windows[device]!,
        );
        final fades = _fades(tester);
        expect(fades, hasLength(_middle.evaluate().isEmpty ? 2 : 3));
        expect(
          fades,
          containsAll([
            Rect.fromLTWH(0, 0, metrics.window.width, metrics.topScrim.height),
            Rect.fromLTRB(
              0,
              metrics.window.height - metrics.bottomScrim.height,
              metrics.window.width,
              metrics.window.height,
            ),
          ]),
        );
        for (final fade in fades) {
          expect(
            fade.width * fade.height,
            lessThanOrEqualTo(
              metrics.window.width * metrics.window.height * 0.45,
            ),
          );
        }
        await bars.dispose(tester);
      });
    }

    testWidgets('none with the controls hidden, and a film costs nothing', (
      tester,
    ) async {
      final bars = _Bars();
      await bars.show(tester);
      bars.chrome.toggle();
      await _faded(tester);
      expect(_top, findsNothing);
      expect(_bottom, findsNothing);
      expect(_middle, findsNothing);
      expect(_fades(tester), isEmpty);
      expect(
        find.descendant(
          of: find.byType(PlayerBars),
          matching: find.byType(RepaintBoundary),
        ),
        findsNothing,
      );
      expect(tester.binding.hasScheduledFrame, isFalse);
      bars.engine.emit(
        bars.engine.current.copyWith(
          clock: bars.engine.current.clock.stoppedAt(
            const Duration(minutes: 31),
          ),
        ),
      );
      await tester.idle();
      expect(tester.binding.hasScheduledFrame, isFalse);
      await bars.dispose(tester);
    });

    testWidgets('a second of the film builds the clock and nothing else', (
      tester,
    ) async {
      final bars = _Bars(device: DeviceClass.desktop);
      await bars.show(tester);
      final built = <Type>[];
      debugOnRebuildDirtyWidget = (element, _) =>
          built.add(element.widget.runtimeType);
      final painted = <RenderObject>[];
      debugOnProfilePaint = painted.add;
      await bars.report(
        tester,
        bars.engine.current.copyWith(
          clock: bars.engine.current.clock.stoppedAt(
            const Duration(minutes: 31),
          ),
        ),
      );
      debugOnRebuildDirtyWidget = null;
      debugOnProfilePaint = null;
      expect(find.textContaining('31:00', findRichText: true), findsOneWidget);
      // Nor draws it the scrims and the buttons anew.
      expect(painted.whereType<RenderParagraph>(), isNotEmpty);
      final clock = tester.renderObject(find.byKey(PlayerKeys.clock));
      for (final box in painted.whereType<RenderDecoratedBox>()) {
        RenderObject? within = box;
        while (within != null && within != clock) {
          within = within.parent;
        }
        expect(within, clock, reason: '$box');
      }
      expect(built, contains(PlayerClockView));
      expect(built, isNot(contains(PlayerBarButton)));
      expect(built, isNot(contains(SeekBar)));
      expect(built, isNot(contains(PlayerBars)));
      await bars.dispose(tester);
    });

    testWidgets('the bars fade, and take no press while they go', (
      tester,
    ) async {
      final bars = _Bars();
      await bars.show(tester);
      bars.chrome.toggle();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(_top, findsOneWidget);
      final fade = tester.widget<FadeTransition>(
        find.ancestor(of: _top, matching: find.byType(FadeTransition)).first,
      );
      expect(fade.opacity.value, inExclusiveRange(0, 1));
      await tester.tapAt(tester.getCenter(find.byKey(PlayerKeys.backButton)));
      expect(bars.pressed, isEmpty);
      expect(bars.onPicture, 1);
      await _faded(tester);
      expect(_top, findsNothing);
      await bars.dispose(tester);
    });

    for (final (name, device, weak, reduced) in const [
      ('on a TV', DeviceClass.tv, false, false),
      ('on a weak computer', DeviceClass.desktop, true, false),
      ('with Reduce Motion', DeviceClass.phone, false, true),
    ]) {
      testWidgets('$name they come and go at once', (tester) async {
        final bars = _Bars(device: device, weak: weak);
        await bars.show(tester, reduceMotion: reduced);
        bars.chrome.toggle();
        await tester.pump();
        expect(_top, findsNothing);
        expect(_bottom, findsNothing);
        bars.chrome.toggle();
        await tester.pump();
        expect(
          tester
              .widget<FadeTransition>(
                find
                    .ancestor(of: _top, matching: find.byType(FadeTransition))
                    .first,
              )
              .opacity
              .value,
          1,
        );
        await bars.dispose(tester);
      });
    }

    for (final device in [DeviceClass.phone, DeviceClass.tablet]) {
      testWidgets('they fade on a weak ${device.name} too', (tester) async {
        final bars = _Bars(device: device, weak: true);
        await bars.show(tester);
        bars.chrome.toggle();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));
        final fade = tester.widget<FadeTransition>(
          find.ancestor(of: _top, matching: find.byType(FadeTransition)).first,
        );
        expect(fade.opacity.value, inExclusiveRange(0, 1));
        await _faded(tester);
        expect(_top, findsNothing);
        await bars.dispose(tester);
      });
    }
  });

  testWidgets('the picture over the thumb is whole', (tester) async {
    final bars = _Bars();
    unawaited(bars.engine.configure(const EngineOptions(seekPreviews: true)));
    const blue = Color(0xFF3B6EA8);
    final bytes = await tester.runAsync(() => _pixels(blue));
    bars.engine.pictureAt = (_) => bytes;
    await bars.show(tester);
    final metrics = PlayerMetrics(
      device: DeviceClass.phone,
      window: _windows[DeviceClass.phone]!,
    );
    final at = metrics.seekTrack.center;
    final finger = await tester.startGesture(at);
    await finger.moveBy(const Offset(30, 0));
    await finger.moveBy(const Offset(30, 0));
    final bottom =
        at.dy - metrics.bubbleAbove - metrics.bubble - metrics.pictureGap;
    final top = bottom - metrics.picture.height;
    // Above the band in which the bar is.
    expect(top + 10, lessThan(tester.getRect(_bottom).top - 50));
    late List<Color> seen;
    for (var i = 0; i < 100; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump();
      seen = await coloursAt(tester, [
        Offset(at.dx + 60, top + 10),
        Offset(at.dx + 60, bottom - 10),
      ]);
      if (seen.last == blue) break;
    }
    expect(seen, [blue, blue]);
    await finger.cancel();
    await tester.pump();
    await bars.dispose(tester);
  });

  group('the controls stay', () {
    /// Up after ten seconds, and gone three after [letGo].
    Future<void> stayUntil(
      WidgetTester tester,
      _Bars bars,
      Future<void> Function() letGo,
    ) async {
      await tester.pump(const Duration(seconds: 10));
      expect(bars.chrome.value, isTrue);
      await letGo();
      await tester.pump(const Duration(milliseconds: 2900));
      expect(bars.chrome.value, isTrue);
      await tester.pump(const Duration(milliseconds: 200));
      expect(bars.chrome.value, isFalse);
      await _faded(tester);
    }

    testWidgets('while a finger is down on them', (tester) async {
      final bars = _Bars();
      await bars.show(tester);
      for (final part in [
        tester.getCenter(find.text('Harbour Lights')),
        tester.getCenter(find.byType(SeekBar)),
        tester.getCenter(_button('Options, subtitles: English')),
        tester.getCenter(_middle),
      ]) {
        bars.chrome.poke();
        await _faded(tester);
        final finger = await tester.startGesture(part);
        await stayUntil(tester, bars, finger.up);
      }
      expect(bars.onPicture, 0);
      await bars.dispose(tester);
    });

    testWidgets('while a mouse rests on them, and not on the picture', (
      tester,
    ) async {
      final bars = _Bars(device: DeviceClass.desktop);
      await bars.show(tester);
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      final picture = tester.getCenter(find.byType(PlayerBars));
      await mouse.addPointer(location: picture);
      addTearDown(mouse.removePointer);
      await tester.pump();
      expect(bars.chrome.isHeld, isFalse);
      for (final part in [
        tester.getCenter(find.text('Harbour Lights')),
        tester.getCenter(find.byType(SeekBar)),
        tester.getCenter(_button('Pause')),
        // Between the clock and the buttons.
        tester.getCenter(find.byType(SeekBar)) + const Offset(0, 60),
      ]) {
        bars.chrome.poke();
        await _faded(tester);
        await mouse.moveTo(part);
        await tester.pump();
        expect(bars.chrome.isHeld, isTrue, reason: '$part');
        await stayUntil(tester, bars, () => mouse.moveTo(picture));
      }
      await bars.dispose(tester);
    });

    // The lock, or the small window, takes them from under the mouse.
    testWidgets('no longer once a part has gone from under a mouse', (
      tester,
    ) async {
      final bars = _Bars(device: DeviceClass.desktop);
      await bars.show(tester);
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: tester.getCenter(_button('Pause')));
      addTearDown(mouse.removePointer);
      await tester.pump();
      expect(bars.chrome.isHeld, isTrue);
      bars.mode.value = ChromeMode.hidden;
      await _faded(tester);
      expect(bars.chrome.isHeld, isFalse);
      await bars.dispose(tester);
    });

    testWidgets('while a key is down on a button', (tester) async {
      _steering(tester);
      final bars = _Bars(device: DeviceClass.tv);
      await bars.show(tester);
      await _focus(tester, 'Options, subtitles: English');
      await tester.sendKeyDownEvent(LogicalKeyboardKey.arrowUp);
      await stayUntil(
        tester,
        bars,
        () => tester.sendKeyUpEvent(LogicalKeyboardKey.arrowUp),
      );
      // Off the bars a key is the film's.
      bars.chrome.poke();
      await tester.pump();
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pump();
      await tester.sendKeyDownEvent(LogicalKeyboardKey.arrowUp);
      expect(bars.chrome.isHeld, isFalse);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.arrowUp);
      await bars.dispose(tester);
    });

    testWidgets('no longer for a key once the app has lost the focus', (
      tester,
    ) async {
      _steering(tester);
      final bars = _Bars(device: DeviceClass.desktop);
      await bars.show(tester);
      await _focus(tester, 'Pause');
      await tester.sendKeyDownEvent(LogicalKeyboardKey.arrowUp);
      expect(bars.chrome.isHeld, isTrue);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      expect(bars.chrome.isHeld, isFalse);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.arrowUp);
      await bars.dispose(tester);
    });

    testWidgets('while "More" is open, which offers what had no room', (
      tester,
    ) async {
      final bars = _Bars(facts: _series(DeviceClass.phone, rate: 1.25));
      await bars.show(tester, window: const Size(568, 320));
      await tester.tap(_button('More'));
      await tester.pumpAndSettle();
      final rows = [
        for (final row in tester.widgetList<NfMenuRow>(find.byType(NfMenuRow)))
          row.label,
      ];
      expect(rows, contains('Resize: Fit'));
      await tester.pump(const Duration(seconds: 10));
      expect(bars.chrome.value, isTrue);
      // A phone held sideways has no room for all the rows at once.
      await tester.ensureVisible(find.text('Resize: Fit'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Resize: Fit'));
      await tester.pumpAndSettle();
      expect(bars.pressed, [PlayerStop.resize]);
      expect(bars.chrome.isHeld, isFalse);
      await bars.dispose(tester);
    });
  });

  group('the spinner', () {
    Future<void> waits(
      WidgetTester tester,
      _Bars bars, {
      bool paused = false,
    }) => bars.report(
      tester,
      bars.engine.current.copyWith(
        state: PlaybackState.buffering,
        paused: paused,
      ),
    );

    testWidgets('takes the place of the middle after half a second', (
      tester,
    ) async {
      final bars = _Bars();
      await bars.show(tester);
      await waits(tester, bars);
      await tester.pump(const Duration(milliseconds: 400));
      expect(_spinner, findsNothing);
      expect(_middle, findsOneWidget);
      await tester.pump(const Duration(milliseconds: 150));
      expect(_spinner, findsOneWidget);
      expect(_middle, findsNothing);
      await bars.report(
        tester,
        bars.engine.current.copyWith(state: PlaybackState.ready, paused: true),
      );
      expect(_spinner, findsNothing);
      expect(_middle, findsOneWidget);
      await bars.dispose(tester);
    });

    testWidgets('stands there with the controls hidden too', (tester) async {
      final bars = _Bars(device: DeviceClass.tv);
      await bars.show(tester);
      bars.chrome.toggle();
      await tester.pump();
      await waits(tester, bars);
      await tester.pump(const Duration(seconds: 1));
      expect(_spinner, findsOneWidget);
      expect(_bottom, findsNothing);
      await bars.dispose(tester);
    });

    for (final device in DeviceClass.values) {
      testWidgets(
        'is seen over a white picture, with the controls and without: '
        '${device.name}',
        (tester) async {
          final bars = _Bars(device: device);
          await bars.show(tester, behind: const Color(0xFFFFFFFF));
          await waits(tester, bars);
          await tester.pump(const Duration(seconds: 1));
          for (final up in [true, false]) {
            expect(_bottom, up ? findsOneWidget : findsNothing);
            final disc = find.ancestor(
              of: _spinner,
              matching: find.byWidgetPredicate(
                (widget) =>
                    widget is DecoratedBox &&
                    switch (widget.decoration) {
                      BoxDecoration(shape: BoxShape.circle) => true,
                      _ => false,
                    },
              ),
            );
            expect(disc, findsOneWidget);
            final window = _windows[device]!;
            final metrics = PlayerMetrics(device: device, window: window);
            expect(tester.getSize(disc), Size.square(metrics.playFace));
            expect(tester.getCenter(disc), window.center(Offset.zero));
            final fill =
                (tester.widget<DecoratedBox>(disc).decoration as BoxDecoration)
                    .color!;
            final ground = Color.alphaBlend(fill, const Color(0xFFFFFFFF));
            final arc = tester.widget<NfSpinner>(_spinner).color!;
            expect(
              (arc.computeLuminance() + 0.05) /
                  (ground.computeLuminance() + 0.05),
              greaterThanOrEqualTo(3),
            );
            if (!up) break;
            bars.chrome.toggle();
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 250));
            await tester.pump();
          }
          await bars.dispose(tester);
        },
      );
    }

    testWidgets('stays away from a film that is paused', (tester) async {
      final bars = _Bars();
      await bars.show(tester);
      await waits(tester, bars, paused: true);
      await tester.pump(const Duration(seconds: 2));
      expect(_spinner, findsNothing);
      await bars.dispose(tester);
    });

    testWidgets('stays away while somebody drags the thumb', (tester) async {
      final bars = _Bars();
      await bars.show(tester);
      await waits(tester, bars);
      final bar = tester.getCenter(find.byType(SeekBar));
      final finger = await tester.startGesture(bar);
      await finger.moveBy(const Offset(40, 0));
      await finger.moveBy(const Offset(40, 0));
      await tester.pump(const Duration(seconds: 1));
      expect(bars.seekBar.value.scrub.on, isTrue);
      expect(_spinner, findsNothing);
      await finger.cancel();
      await tester.pump();
      expect(_spinner, findsOneWidget);
      await bars.dispose(tester);
    });
  });

  testWidgets('The discs make room for the pictures while a finger drags the '
      'thumb, and are back as it lets go', (tester) async {
    for (final device in [DeviceClass.phone, DeviceClass.tablet]) {
      final bars = _Bars(device: device);
      await bars.show(tester);
      expect(_middle, findsOneWidget);
      final finger = await tester.startGesture(
        tester.getCenter(find.byType(SeekBar)),
      );
      await tester.pump(const Duration(seconds: 1));
      expect(_middle, findsOneWidget, reason: 'it may be a press');
      await finger.moveBy(const Offset(40, 0));
      await finger.moveBy(const Offset(40, 0));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      await tester.pump();
      expect(_middle, findsNothing);
      expect(find.byType(SeekBar), findsOneWidget);
      expect(bars.chrome.value, isTrue);
      await finger.up();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      expect(_middle.hitTestable(), findsOneWidget);
      await bars.dispose(tester);
    }
  });

  group('a press', () {
    testWidgets('on each button asks for it', (tester) async {
      final bars = _Bars(device: DeviceClass.desktop);
      await bars.show(tester);
      final buttons = {
        for (final button in tester.widgetList<PlayerBarButton>(
          find.byType(PlayerBarButton),
        ))
          button.label,
      };
      for (final label in buttons) {
        await tester.tap(_button(label));
        await tester.pump();
      }
      expect(bars.pressed.toSet(), {
        PlayerStop.playPause,
        PlayerStop.previous,
        PlayerStop.next,
        PlayerStop.options,
        PlayerStop.volume,
        PlayerStop.speed,
        PlayerStop.resize,
        PlayerStop.fullscreen,
        PlayerStop.back,
      });
      expect(bars.onPicture, 0);
      await bars.dispose(tester);
    });

    testWidgets('on the discs plays, pauses and steps', (tester) async {
      final bars = _Bars();
      await bars.show(tester);
      final discs = find.descendant(of: _middle, matching: find.byType(Icon));
      await tester.tap(discs.at(0));
      await tester.tap(discs.at(1));
      await tester.tap(discs.at(2));
      await tester.pump();
      expect(bars.steps, const [Duration(seconds: -10), Duration(seconds: 10)]);
      expect(bars.pressed, [PlayerStop.playPause]);
      await bars.dispose(tester);
    });

    testWidgets('on the clock asks for the other time, not on a TV', (
      tester,
    ) async {
      final phone = _Bars();
      await phone.show(tester);
      await tester.tap(_clock);
      expect(phone.pressed, [PlayerStop.clock]);
      await phone.dispose(tester);
      final tv = _Bars(device: DeviceClass.tv);
      await tv.show(tester);
      expect(tester.widget<PlayerClockView>(_clock).onPressed, isNull);
      await tv.dispose(tester);
    });

    testWidgets('on LIVE goes there, where there is a window', (tester) async {
      final bars = _Bars(
        facts: _series(DeviceClass.phone, live: true),
        window: _hour,
      );
      await bars.show(tester);
      expect(find.text('LIVE'), findsOneWidget);
      expect(find.text('−30:00'), findsOneWidget);
      expect(find.byMaterialTooltip('Go to live'), findsOneWidget);
      await tester.tap(_clock);
      expect(bars.pressed, [PlayerStop.goLive]);
      await bars.dispose(tester);
      final channel = _Bars(facts: _series(DeviceClass.phone, live: true));
      await channel.show(tester);
      expect(find.text('LIVE'), findsOneWidget);
      expect(tester.widget<PlayerClockView>(_clock).onPressed, isNull);
      await channel.dispose(tester);
    });

    testWidgets('beside the buttons is not on the picture', (tester) async {
      final bars = _Bars();
      await bars.show(tester);
      await tester.tapAt(tester.getCenter(find.text('Harbour Lights')));
      await tester.tapAt(tester.getCenter(_clock) + const Offset(120, 0));
      expect(bars.onPicture, 0);
      await tester.tapAt(const Offset(200, 195));
      expect(bars.onPicture, 1);
      await bars.dispose(tester);
    });
  });

  group('the offer of another place', () {
    for (final (name, device, window, inRow) in const [
      ('a phone', DeviceClass.phone, Size(844, 390), true),
      ('a small phone', DeviceClass.phone, Size(640, 360), false),
      ('an upright phone', DeviceClass.phone, Size(390, 844), true),
      ('a tablet', DeviceClass.tablet, Size(1180, 820), true),
      ('a desktop', DeviceClass.desktop, Size(1440, 810), true),
      ('a small window', DeviceClass.desktop, Size(480, 400), false),
      ('a TV', DeviceClass.tv, Size(960, 540), true),
    ]) {
      testWidgets('stands beside the clock or above the seek bar, and moves '
          'nothing: on $name', (tester) async {
        for (final language in const ['en', 'ar']) {
          final bars = _Bars(device: device);
          await bars.show(tester, window: window, locale: Locale(language));
          List<Rect> buttons() => [
            for (final button in tester.widgetList(
              find.byType(PlayerBarButton),
            ))
              tester.getRect(find.byWidget(button)),
          ];
          final before = buttons();
          final clock = tester.getRect(_clock);
          expect(_offer, findsNothing);

          bars.prompts.ask(null, _hint);
          await tester.pump();
          expect(find.byKey(PlayerKeys.resumeHint), findsOneWidget);
          expect(buttons(), before);
          expect(tester.getRect(_clock), clock);
          final metrics = PlayerMetrics(device: device, window: window);
          final offer = tester.getRect(_offer);
          expect(offer.height, metrics.button);
          for (final other in [...before, clock]) {
            expect(offer.overlaps(other), isFalse, reason: '$offer, $other');
          }
          final mirrored = language == 'ar';
          // The words are longer in Arabic.
          if (inRow && !(mirrored && window.width < 400)) {
            expect(offer.center.dy, clock.center.dy);
            expect(
              mirrored ? clock.left - offer.right : offer.left - clock.right,
              moreOrLessEquals(metrics.groupGap, epsilon: 2.5),
            );
          } else {
            expect(
              mirrored ? window.width - offer.right : offer.left,
              metrics.side,
            );
            expect(offer.bottom, lessThanOrEqualTo(metrics.seekTrack.top));
            expect(metrics.clearsDiscs(offer), isTrue);
          }
          // Whole, and with nothing beside it that closes it.
          final l10n = lookupAppLocalizations(Locale(language));
          final said = find.descendant(
            of: _offer,
            matching: find.text(l10n.startOver),
          );
          expect(
            tester.renderObject<RenderParagraph>(said).didExceedMaxLines,
            isFalse,
          );
          expect(find.byIcon(Icons.close_outlined), findsNothing);

          await tester.tap(_offer);
          expect(bars.answered, [PlayerStop.startOver]);
          expect(bars.pressed, isEmpty);
          expect(bars.onPicture, 0);
          await bars.dispose(tester);
        }
      });
    }

    testWidgets('above the seek bar a press on its lower edge is its own, and '
        'lower the seek bar\'s', (tester) async {
      for (final (device, window) in const [
        (DeviceClass.phone, Size(360, 640)),
        (DeviceClass.desktop, Size(480, 400)),
      ]) {
        final kind = device == DeviceClass.desktop
            ? PointerDeviceKind.mouse
            : PointerDeviceKind.touch;
        // Its words are longer there.
        final bars = _Bars(device: device)..prompts.ask(null, _goOn);
        await bars.show(tester, window: window);
        await tester.pump(PlayerInput.chipSettles);
        final metrics = PlayerMetrics(device: device, window: window);
        final offer = tester.getRect(_offer);
        expect(offer.overlaps(metrics.seekTarget), isTrue);
        bool sought() =>
            bars.engine.calls.any((call) => call.startsWith('seek:'));
        await tester.tapAt(offer.bottomCenter - const Offset(0, 1), kind: kind);
        await tester.pump(PlayerInput.chipSettles);
        expect(bars.answered, [PlayerStop.startOver]);
        expect(sought(), isFalse);
        await tester.tapAt(offer.bottomCenter + const Offset(0, 1), kind: kind);
        await tester.pump(const Duration(milliseconds: 400));
        expect(bars.answered, hasLength(1));
        expect(sought(), isTrue);
        await bars.dispose(tester);
      }
    });

    testWidgets('comes and goes with the controls', (tester) async {
      final bars = _Bars()..prompts.ask(null, _hint);
      await bars.show(tester);
      expect(_offer, findsOneWidget);
      bars.mode.value = ChromeMode.hidden;
      await _faded(tester);
      expect(_offer, findsNothing);
      expect(bars.answered, isEmpty);
      bars.mode.value = ChromeMode.full;
      await _faded(tester);
      expect(_offer, findsOneWidget);
      bars.prompts.ask(null, null);
      await tester.pump();
      expect(_offer, findsNothing);
      await bars.dispose(tester);
    });

    testWidgets('above the seek bar it makes room for the pictures while '
        'somebody drags the thumb, and for the chip at the other end', (
      tester,
    ) async {
      final bars = _Bars()..prompts.ask(null, _hint);
      const window = Size(640, 360);
      await bars.show(tester, window: window);
      final alone = tester.getRect(_offer);
      bars.prompts.dragged = true;
      await tester.pump();
      expect(_offer, findsNothing);
      bars.prompts.dragged = false;
      await tester.pump();
      expect(tester.getRect(_offer), alone);

      bars.prompts
        ..ask(
          const SkipPrompt(said: 'Skip intro', to: Duration(minutes: 1)),
          _hint,
        )
        ..placed(Rect.fromLTRB(100, alone.top, 608, alone.bottom));
      await tester.pump();
      if (_offer.evaluate().isNotEmpty) {
        expect(tester.getRect(_offer).bottom, lessThan(alone.top));
      }
      await bars.dispose(tester);
    });

    testWidgets('with a remote on it it is white, and OK answers', (
      tester,
    ) async {
      _steering(tester);
      final bars = _Bars(device: DeviceClass.tv)..prompts.ask(null, _hint);
      await bars.show(tester);
      final before = tester.getRect(_offer);
      tester.widget<OfferPill>(_offer).focusNode.requestFocus();
      await tester.pump();
      expect(bars.focus.at, PlayerStop.startOver);
      await tester.pump(const Duration(milliseconds: 300));
      // It fills its room already, so it doesn't grow.
      expect(tester.getRect(_offer), before);
      final metrics = tester.widget<OfferPill>(_offer).metrics;
      final words = tester.widget<Text>(
        find.descendant(of: _offer, matching: find.byType(Text)),
      );
      expect(words.style?.color, metrics.focusGlyph);
      await tester.sendKeyEvent(LogicalKeyboardKey.select);
      await tester.pump();
      expect(bars.answered, [PlayerStop.startOver]);
      await bars.dispose(tester);
    });

    testWidgets('a screen reader hears why it is there, once', (tester) async {
      final semantics = tester.ensureSemantics();
      final l10n = lookupAppLocalizations(const Locale('en'));
      for (final (hint, heard) in [
        (_hint, '${l10n.startOver}\nPaused at 31:04'),
        (_goOn, _goOn.does),
      ]) {
        final bars = _Bars()..prompts.ask(null, hint);
        await bars.show(tester);
        // It takes no press that was still meant for the other.
        await tester.pump(PlayerInput.chipSettles);
        final live = find.semantics.byFlag(SemanticsFlag.isLiveRegion);
        expect(live, findsOne);
        expect(live.evaluate().single.label, heard);
        expect(live, isSemantics(isButton: true, hasTapAction: true));
        await bars.dispose(tester);
      }
      semantics.dispose();
    });

    // "Go on from …" of another device comes where "Start over" was.
    group('one that has just come in the other\'s place', () {
      const almost = Duration(milliseconds: 400);
      final rest = PlayerInput.chipSettles - almost;

      Future<_Bars> change(
        WidgetTester tester, [
        DeviceClass device = DeviceClass.phone,
      ]) async {
        final bars = _Bars(device: device)..prompts.ask(null, _hint);
        await bars.show(tester);
        bars.prompts.ask(null, _goOn);
        await tester.pump();
        expect(find.text(_goOn.said), findsOneWidget);
        return bars;
      }

      for (final kind in [PointerDeviceKind.touch, PointerDeviceKind.mouse]) {
        testWidgets('takes no press for a moment: ${kind.name}', (
          tester,
        ) async {
          final bars = await change(tester);
          await tester.tap(_offer, kind: kind, warnIfMissed: false);
          await tester.pump(almost);
          // Nor one that begins then, however late it ends.
          final press = await tester.startGesture(
            tester.getCenter(_offer),
            kind: kind,
          );
          await tester.pump(rest);
          await tester.pump(almost);
          await press.up();
          expect(bars.answered, isEmpty);
          expect(bars.onPicture, 0, reason: 'the film is not meant either');

          await tester.tap(_offer, kind: kind);
          expect(bars.answered, [PlayerStop.startOver]);
          await tester.pump(const Duration(milliseconds: 300));
          await bars.dispose(tester);
        });
      }

      for (final (device, key) in [
        (DeviceClass.desktop, LogicalKeyboardKey.enter),
        (DeviceClass.tv, LogicalKeyboardKey.select),
      ]) {
        testWidgets('nor a key: ${device.name}', (tester) async {
          _steering(tester);
          final bars = await change(tester, device);
          final node = tester.widget<OfferPill>(_offer).focusNode;
          node.requestFocus();
          await tester.pump();
          await tester.sendKeyEvent(key);
          expect(bars.answered, isEmpty);
          await tester.pump(PlayerInput.chipSettles);
          await tester.sendKeyEvent(key);
          await tester.pump();
          expect(bars.answered, [PlayerStop.startOver]);
          await bars.dispose(tester);
        });
      }
    });
  });

  // It stands so close over the line that it lies on a part of where a press is
  // the seek bar's.
  group('what is asked over the seek bar', () {
    const skip = SkipPrompt(said: 'Skip intro', to: Duration(minutes: 31));
    const next = UpNextPrompt(title: 'The Hollow', number: 'S1 E4');

    /// Presses at [at] and says what came of it: an answer, a seek, or nothing.
    Future<Object?> pressAt(WidgetTester tester, _Bars bars, Offset at) async {
      bars.answered.clear();
      bars.engine.calls.clear();
      final kind = bars.device == DeviceClass.desktop
          ? PointerDeviceKind.mouse
          : PointerDeviceKind.touch;
      await tester.tapAt(at, kind: kind);
      await tester.pump(PlayerInput.chipSettles);
      expect(bars.onPicture, 0);
      expect(bars.pressed, isEmpty);
      return bars.answered.firstOrNull ??
          bars.engine.calls
              .where((call) => call.startsWith('seek:'))
              .firstOrNull;
    }

    for (final (name, device, window) in const [
      ('a phone', DeviceClass.phone, Size(844, 390)),
      ('an upright phone', DeviceClass.phone, Size(390, 844)),
      ('a tablet', DeviceClass.tablet, Size(1194, 834)),
      ('a computer', DeviceClass.desktop, Size(1440, 810)),
    ]) {
      testWidgets(
        'takes a press that just misses it below, and the bar has the '
        'rest: $name',
        (tester) async {
          final metrics = PlayerMetrics(device: device, window: window);
          final line = metrics.seekTrack.center.dy;
          for (final (prompt, on, just) in const [
            (skip, PlayerStop.skip, PlayerStop.skip),
            (next, PlayerStop.notNext, null),
          ]) {
            final bars = _Bars(device: device)..prompts.ask(prompt, null);
            await bars.show(tester, window: window, corner: true);
            await _faded(tester);
            final chip = prompt == skip;
            final all = tester.getRect(
              find.byKey(chip ? PlayerKeys.skipChip : PlayerKeys.upNextCard),
            );
            expect(line - all.bottom, moreOrLessEquals(metrics.askGap));
            final button = chip
                ? all
                : tester.getRect(
                    find.ancestor(
                      of: find.text('Cancel'),
                      matching: find.byType(NfInteractive),
                    ),
                  );
            Future<Object?> at(double x, double y) =>
                pressAt(tester, bars, Offset(x, y));
            final x = button.center.dx;
            expect(await at(x, button.bottom - 1), on);
            final guard = metrics.missBelow(all);
            for (final down in [0.5, guard / 2, guard - 0.5]) {
              expect(await at(x, all.bottom + down), just, reason: '$down');
            }
            // Below that, and beside it, the seek bar has all of its place.
            final seeks = startsWith('seek:');
            expect(await at(x, all.bottom + guard + 0.5), seeks);
            expect(await at(x, line), seeks);
            if (all.left - 10 > metrics.seekTrack.left) {
              final beside = math.max(
                all.bottom - 5,
                metrics.seekTarget.top + 1,
              );
              expect(await at(all.left - 5, beside), seeks);
              expect(await at(all.left - 5, line - 4), seeks);
            }
            await bars.dispose(tester);
          }
        },
      );
    }

    // It has gone with the first, and the seek bar lay behind it.
    testWidgets('a second press there never seeks', (tester) async {
      final bars = _Bars(device: DeviceClass.phone)..prompts.ask(skip, null);
      await bars.show(tester, corner: true);
      await _faded(tester);
      final low =
          tester.getRect(find.byKey(PlayerKeys.skipChip)).bottomCenter -
          const Offset(0, 1);
      await tester.tapAt(low);
      expect(bars.answered, [PlayerStop.skip]);
      bars.prompts.ask(null, null);
      await _faded(tester);
      expect(find.byKey(PlayerKeys.skipChip), findsNothing);
      await tester.tapAt(low);
      await tester.pump();
      await tester.dragFrom(low, const Offset(-60, 0));
      await tester.pump();
      expect(
        bars.engine.calls.where((call) => call.startsWith('seek:')),
        isEmpty,
      );
      expect(await pressAt(tester, bars, low), isNull);
      expect(await pressAt(tester, bars, low), startsWith('seek:'));
      await bars.dispose(tester);
    });
  });

  group('a screen reader', () {
    testWidgets('hears each name with its state', (tester) async {
      final bars = _Bars(
        device: DeviceClass.desktop,
        facts: _series(
          DeviceClass.desktop,
          rate: 1.25,
          torrent: true,
          statsShown: true,
        ),
      );
      await bars.show(tester);
      for (final name in [
        'Back',
        'Pause',
        'Previous',
        'Next',
        'Options, subtitles: English',
        'Speed: 1.25x',
        'Resize: Fit',
      ]) {
        expect(
          tester.getSemantics(find.bySemanticsLabel(name)),
          isSemantics(label: name, isButton: true, hasTapAction: true),
          reason: name,
        );
      }
      expect(
        tester.getSemantics(find.bySemanticsLabel('Torrent stats')),
        isSemantics(hasToggledState: true, isToggled: true),
      );
      expect(
        tester.getSemantics(_clock),
        isSemantics(
          label: '30 minutes of 1 hour, Show time left',
          isButton: true,
        ),
      );
      await bars.dispose(tester);
    });

    testWidgets('hears what plays as the name of the page', (tester) async {
      final bars = _Bars();
      await bars.show(tester);
      expect(
        tester.getSemantics(find.bySemanticsLabel(RegExp('^Player, Harbour'))),
        isSemantics(isHeader: true, namesRoute: true),
      );
      await bars.dispose(tester);
    });

    // Android says nothing of a new name by itself; the other systems do as
    // they do.
    testWidgets(
      'hears on Android that Pause has become Play, and nothing over '
      'a film that goes on or opens again by itself',
      (tester) async {
        for (final (device, (:playing, :paused)) in [
          for (final device in const [DeviceClass.phone, DeviceClass.tv])
            for (final state in const [
              (playing: true, paused: false),
              (playing: false, paused: true),
              (playing: false, paused: false),
            ])
              (device, state),
        ]) {
          final bars = _Bars(
            facts: _series(device, playing: playing, paused: paused),
          );
          await bars.show(tester);
          final name = playing ? 'Pause' : 'Play';
          expect(
            tester.getSemantics(find.bySemanticsLabel(name)),
            isSemantics(
              label: name,
              isButton: true,
              hasTapAction: true,
              isLiveRegion:
                  paused && defaultTargetPlatform == TargetPlatform.android,
            ),
          );
          await bars.dispose(tester);
        }
      },
      variant: const TargetPlatformVariant({
        TargetPlatform.android,
        TargetPlatform.iOS,
      }),
    );

    testWidgets('hears on Android what the clock says after a press', (
      tester,
    ) async {
      final bars = _Bars();
      await bars.show(tester);
      await tester.tap(_clock);
      expect(tester.takeAnnouncements(), isEmpty, reason: 'nobody listens');
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(accessibleNavigation: true);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      await tester.tap(_clock);
      expect(
        [for (final said in tester.takeAnnouncements()) said.message],
        ['30 minutes left of 1 hour'],
      );
      await bars.dispose(tester);
    }, variant: TargetPlatformVariant.only(TargetPlatform.android));

    testWidgets('hears nothing of controls that have gone', (tester) async {
      final bars = _Bars();
      await bars.show(tester);
      expect(find.bySemanticsLabel('Pause'), findsOneWidget);
      bars.mode.value = ChromeMode.hidden;
      await _faded(tester);
      expect(find.bySemanticsLabel('Pause'), findsNothing);
      expect(find.bySemanticsLabel(RegExp('Harbour')), findsNothing);
      await bars.dispose(tester);
    });
  });

  group('a remote', () {
    testWidgets('sees the name in the button with the focus, and the others '
        'move along', (tester) async {
      _steering(tester);
      final bars = _Bars(device: DeviceClass.tv);
      await bars.show(tester);
      const label = 'Options, subtitles: English';
      final metrics = PlayerMetrics(
        device: DeviceClass.tv,
        window: _windows[DeviceClass.tv]!,
      );
      Rect at(String label) => tester.getRect(_button(label));
      final before = {
        for (final name in const ['Pause', 'Previous', 'Next', label])
          name: at(name),
      };
      expect(before.values.map((rect) => rect.width).toSet(), {metrics.button});
      final name = find.text('Options');
      expect(name, findsNothing);

      await _focus(tester, label);
      final said = tester.getRect(name);
      expect(at(label).expandToInclude(said), at(label));
      expect(at(label).width, greaterThan(before[label]!.width + said.width));
      expect(at(label).height, metrics.button);
      expect(
        tester.renderObject<RenderParagraph>(name).didExceedMaxLines,
        isFalse,
      );
      expect(
        find.ancestor(
          of: name,
          matching: find.byWidgetPredicate(
            (widget) =>
                widget is DecoratedBox &&
                widget.decoration is ShapeDecoration &&
                (widget.decoration as ShapeDecoration).color ==
                    metrics.focusFill,
          ),
        ),
        findsWidgets,
      );
      // At the other side of the clock nothing moves, and nothing meets.
      expect(at('Pause'), before['Pause']);
      final all = [
        for (final button in tester.widgetList(find.byType(PlayerBarButton)))
          tester.getRect(find.byWidget(button)),
      ];
      for (final (i, one) in all.indexed) {
        for (final other in all.skip(i + 1)) {
          expect(one.deflate(0.01).overlaps(other), isFalse);
        }
      }
      // It says its name once, with its state.
      expect(find.bySemanticsLabel(label), findsOneWidget);

      await _focus(tester, 'Pause');
      expect(name, findsNothing);
      expect(find.text('Pause'), findsOneWidget);
      expect(at(label), before[label]);
      await bars.dispose(tester);
    });

    testWidgets('sees no name where nothing of a name is known to it: a mouse '
        'in the air makes a button white, and none runs away from it', (
      tester,
    ) async {
      final bars = _Bars(device: DeviceClass.tv);
      await bars.show(tester);
      final before = tester.getRect(_button('Next'));
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: before.center);
      await tester.pump(const Duration(milliseconds: 300));
      expect(tester.getRect(_button('Next')), before);
      expect(find.text('Next'), findsNothing);
      await mouse.removePointer();
      await tester.pump();
      await bars.dispose(tester);
    });

    testWidgets('sees that it stands on LIVE, at the edge and behind it', (
      tester,
    ) async {
      _steering(tester);
      for (final behind in const [Duration.zero, Duration(minutes: 30)]) {
        final bars = _Bars(
          device: DeviceClass.tv,
          facts: _series(DeviceClass.tv, live: true),
          window: _hour - const Duration(minutes: 30) + behind,
        );
        await bars.show(tester);
        final view = tester.widget<PlayerClockView>(_clock);
        final metrics = view.metrics;
        (Color?, Color?) look() => (
          (tester
                      .widget<DecoratedBox>(
                        find
                            .ancestor(
                              of: find.text('LIVE'),
                              matching: find.byType(DecoratedBox),
                            )
                            .first,
                      )
                      .decoration
                  as BoxDecoration)
              .color,
          tester.widget<Text>(find.text('LIVE')).style?.color,
        );
        final atEdge = behind == Duration.zero;
        final word = metrics.liveWord(atEdge: atEdge).color;
        expect(look(), (atEdge ? metrics.live : metrics.plate, word));
        view.focusNode!.requestFocus();
        await tester.idle();
        await tester.pump();
        expect(look(), (metrics.focusFill, metrics.focusGlyph));
        await tester.sendKeyDownEvent(LogicalKeyboardKey.select);
        await tester.pump();
        expect(look(), (metrics.colors.whitePressed, metrics.focusGlyph));
        await tester.sendKeyUpEvent(LogicalKeyboardKey.select);
        await tester.pump(const Duration(milliseconds: 300));
        expect(bars.pressed, [PlayerStop.goLive]);
        await bars.dispose(tester);
      }
    });

    testWidgets('has no stop in the middle of a phone', (tester) async {
      final bars = _Bars();
      await bars.show(tester);
      final nodes = FocusManager.instance.rootScope.traversalDescendants;
      final middle = tester.element(_middle);
      expect(nodes, isNotEmpty);
      for (final node in nodes) {
        var inside = false;
        node.context!.visitAncestorElements((element) {
          inside = inside || element == middle;
          return !inside;
        });
        expect(inside, isFalse, reason: '$node');
      }
      await bars.dispose(tester);
    });
  });

  group('it fits', () {
    for (final (name, device, window) in const [
      ('a small phone', DeviceClass.phone, Size(568, 320)),
      ('an upright phone', DeviceClass.phone, Size(360, 780)),
      ('a small upright phone', DeviceClass.phone, Size(320, 568)),
      ('half an upright phone', DeviceClass.phone, Size(360, 340)),
      ('a small desktop window', DeviceClass.desktop, Size(360, 480)),
      ('a TV', DeviceClass.tv, Size(960, 540)),
    ]) {
      for (final locale in const [Locale('en'), Locale('kn'), Locale('ar')]) {
        testWidgets('$name in $locale, with the largest text', (tester) async {
          final bars = _Bars(device: device)..prompts.ask(null, _hint);
          await bars.show(
            tester,
            window: window,
            locale: locale,
            textScale: 2,
            heading: (
              title: 'A film with a title that goes on and on and on and on',
              rest: 'S12 E104 · And an episode of the same kind',
            ),
          );
          final screen = Offset.zero & window;
          final clock = tester.getRect(
            find.descendant(of: _clock, matching: find.byType(RichText)).first,
          );
          expect(screen.expandToInclude(clock), screen);
          expect(clock.width, greaterThan(0));
          final offer = _offer.evaluate().isEmpty
              ? null
              : tester.getRect(_offer);
          if (offer != null) {
            expect(screen.expandToInclude(offer), screen);
            expect(offer.overlaps(clock), isFalse);
          }
          for (final button in tester.widgetList(
            find.byType(PlayerBarButton),
          )) {
            final rect = tester.getRect(find.byWidget(button));
            expect(offer?.overlaps(rect) ?? false, isFalse, reason: '$rect');
            expect(screen.contains(rect.topLeft), isTrue, reason: '$rect');
            expect(rect.overlaps(clock), isFalse, reason: '$rect on $clock');
            expect(
              screen.contains(rect.bottomRight - const Offset(1, 1)),
              isTrue,
              reason: '$rect',
            );
          }
          await bars.dispose(tester);
        });
      }
    }

    testWidgets('mirrored in Arabic, but for what follows the film', (
      tester,
    ) async {
      final bars = _Bars(device: DeviceClass.desktop);
      await bars.show(tester, locale: const Locale('ar'));
      final l10n = await AppLocalizations.delegate.load(const Locale('ar'));
      double x(String label) => tester.getCenter(_button(label)).dx;
      expect(x(l10n.pause), lessThan(x(l10n.previous)));
      expect(x(l10n.previous), lessThan(x(l10n.next)));
      expect(x(l10n.fullscreen), lessThan(100));
      expect(
        tester.getCenter(find.byKey(PlayerKeys.backButton)).dx,
        greaterThan(1300),
      );
      expect(
        find.textContaining('30:00 / 1:00:00', findRichText: true),
        findsOneWidget,
      );
      await bars.dispose(tester);
    });

    testWidgets('a title in Latin letters keeps its order in Arabic', (
      tester,
    ) async {
      const PlayerHeading heading = (
        title: 'What If...?',
        rest: 'S1 E3 · Done!',
      );
      final bars = _Bars(device: DeviceClass.desktop);
      await bars.show(tester, locale: const Locale('ar'), heading: heading);
      for (final said in [heading.title, heading.rest!]) {
        expect(
          drawnText(tester, find.textContaining(said.split('.').first)),
          said,
        );
      }
      await bars.dispose(tester);
    });

    testWidgets('a clock that has no room leaves out the length', (
      tester,
    ) async {
      final bars = _Bars();
      Finder says(String time) => find.descendant(
        of: _clock,
        matching: find.text(time, findRichText: true),
      );
      await bars.show(tester, window: const Size(360, 340));
      expect(says('30:00 / 1:00:00'), findsOneWidget);
      await bars.show(tester, window: const Size(360, 340), textScale: 2);
      expect(says('30:00'), findsOneWidget);
      await bars.dispose(tester);
    });

    testWidgets('the discs in the middle follow the film in Arabic too', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      final bars = _Bars();
      await bars.show(tester, locale: const Locale('ar'));
      final l10n = lookupAppLocalizations(const Locale('ar'));
      double x(String label) =>
          tester.getCenter(find.bySemanticsLabel(label)).dx;
      expect(x(l10n.playerRewindSeconds(10)), lessThan(x(l10n.pause)));
      expect(x(l10n.pause), lessThan(x(l10n.playerForwardSeconds(10))));
      await bars.dispose(tester);
      semantics.dispose();
    });

    testWidgets('beside a notch', (tester) async {
      final bars = _Bars();
      await bars.show(
        tester,
        safeArea: const EdgeInsets.fromLTRB(47, 0, 47, 21),
      );
      expect(
        tester.getRect(find.byKey(PlayerKeys.backButton)).center.dx,
        greaterThan(47),
      );
      expect(tester.getRect(_clock).left, greaterThanOrEqualTo(47));
      await bars.dispose(tester);
    });
  });

  group('pictures', () {
    for (final (name, device, window, live) in const [
      ('phone', DeviceClass.phone, Size(844, 390), false),
      ('phone_upright', DeviceClass.phone, Size(390, 844), false),
      ('phone_live', DeviceClass.phone, Size(844, 390), true),
      ('tablet', DeviceClass.tablet, Size(1180, 820), false),
      ('desktop', DeviceClass.desktop, Size(1440, 810), false),
      ('tv', DeviceClass.tv, Size(960, 540), false),
    ]) {
      testWidgets('golden: the bars, $name', (tester) async {
        _steering(tester);
        final bars = _Bars(
          device: device,
          facts: _series(device, live: live, rate: 1.25),
          window: live ? _hour : null,
        );
        // A bright scene, where they are hardest to read.
        await bars.show(
          tester,
          window: window,
          behind: const Color(0xFFB9C4CC),
        );
        if (device == DeviceClass.tv) {
          await _focus(tester, 'Options, subtitles: English');
        }
        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile('goldens/player_bars_$name.png'),
        );
        await bars.dispose(tester);
      }, skip: skipGoldens);
    }
  });
}

/// A picture of 16 : 9 all of [colour], as an engine gives it.
Future<Uint8List> _pixels(Color colour) async {
  final recorder = ui.PictureRecorder();
  Canvas(recorder).drawColor(colour, BlendMode.src);
  final image = await recorder.endRecording().toImage(32, 18);
  final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  return bytes!.buffer.asUint8List();
}

/// Something that isn't a touch was pressed last, so focus shows.
void _steering(WidgetTester tester) {
  FocusManager.instance.highlightStrategy =
      FocusHighlightStrategy.alwaysTraditional;
  addTearDown(
    () => FocusManager.instance.highlightStrategy =
        FocusHighlightStrategy.automatic,
  );
}

Future<void> _focus(WidgetTester tester, String label) async {
  tester.widget<PlayerBarButton>(_button(label)).focusNode!.requestFocus();
  await tester.idle();
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
}
