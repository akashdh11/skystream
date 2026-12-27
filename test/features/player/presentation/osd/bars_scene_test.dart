// The bars on mpv's screen stand where the widgets stand: the same facts, drawn
// both ways.
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nightfall/nightfall.dart'
    show FocusEngine, InputModalityScope, NfTheme;
import 'package:sky_player_mpv/osd.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart'
    hide MediaType;
import 'package:sky_player_platform_interface/testing.dart';
import 'package:sky_test/sky_test.dart' show skipGoldens;
import 'package:skystream/features/player/application/chrome_visibility_controller.dart';
import 'package:skystream/features/player/application/playback_notifier.dart';
import 'package:skystream/features/player/application/player_ui_controller.dart'
    show ChromeMode;
import 'package:skystream/features/player/domain/playback_value.dart';
import 'package:skystream/features/player/presentation/film_prompts.dart';
import 'package:skystream/features/player/presentation/input/player_focus.dart';
import 'package:skystream/features/player/presentation/osd/bars_scene.dart';
import 'package:skystream/features/player/presentation/osd/osd_look.dart';
import 'package:skystream/features/player/presentation/osd/osd_parts.dart'
    show OsdTouch;
import 'package:skystream/features/player/presentation/osd/spinner_scene.dart';
import 'package:skystream/features/player/presentation/screen/offer_pill.dart';
import 'package:skystream/features/player/presentation/screen/player_bar_button.dart';
import 'package:skystream/features/player/presentation/screen/player_bars.dart';
import 'package:skystream/features/player/presentation/screen/player_clock_view.dart';
import 'package:skystream/features/player/presentation/screen/seek_bar.dart';
import 'package:skystream/features/player/presentation/seek_bar_controller.dart';
import 'package:skystream/features/player/presentation/view_models/player_bar.dart';
import 'package:skystream/features/player/presentation/view_models/player_metrics.dart';
import 'package:skystream/features/player/presentation/view_models/player_prompts.dart';
import 'package:skystream/features/player/presentation/view_models/player_seek_bar.dart';
import 'package:skystream/features/player/presentation/view_models/player_stops.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

import '../../../../support/app_golden.dart' show loadAppTestFonts;
import '../../support/osd_scene_painter.dart';
import 'panel/osd_panel_picture.dart';

const _hour = Duration(hours: 1);
const _heading = (title: 'Harbour Lights', rest: 'S2 E4 · The long way home');

BarFacts _facts(DeviceClass device, {bool live = false}) => BarFacts(
  device: device,
  engine: const EngineCapabilities(
    name: 'fake',
    maxRate: 4,
    videoFits: {VideoFit.fit, VideoFit.crop, VideoFit.stretch},
  ),
  hasPrevious: true,
  hasNext: true,
  live: live,
  canFullscreen: true,
  playing: true,
  rate: 1.25,
  subtitle: 'English',
);

/// The scenes of the bars, the lowest first.
List<OsdScene> _scenes(
  OsdLook look, {
  required BarFacts facts,
  required SeekBarModel bar,
  required AppLocalizations l10n,
  PlayerHeading heading = _heading,
  OsdTouch touch = const OsdTouch(),
  PlaceHint? hint,
  Rect? corner,
}) {
  final clock = bar.clock(l10n);
  final layout = BarsLayout(
    look,
    facts: facts,
    clock: clock,
    l10n: l10n,
    hint: hint,
    corner: corner,
    focused: touch.focused,
  );
  return [
    scrimsScene(look, title: true),
    titleScene(look, heading),
    buttonsScene(look, layout, touch: touch),
    timesScene(
      look,
      bar: bar,
      l10n: l10n,
      clock: clock,
      layout: layout,
      touch: touch,
    ),
  ];
}

/// Shows the widgets, and gives the scenes made of the same.
Future<List<OsdScene>> _show(
  WidgetTester tester, {
  required DeviceClass device,
  required Locale locale,
  bool live = false,
  double scale = 1,
  Size? narrow,
  double textScale = 1,
  PlayerHeading heading = _heading,
  OsdTouch touch = const OsdTouch(),
  PlaceHint? hint,
  Rect? corner,
}) async {
  final window =
      narrow ??
      (device == DeviceClass.tv ? const Size(960, 540) : const Size(1440, 810));
  tester.view
    ..physicalSize = window
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final engine = FakePlayerEngine();
  final playback = PlaybackNotifier(engine);
  final chrome = ChromeVisibilityController(isPlaying: () => false);
  final facts = _facts(device, live: live);
  final seekBar = SeekBarController(
    playback,
    facts: SeekFacts(device: device, live: live),
    bufferedFraction: ValueNotifier(0.6),
  );
  final focus = PlayerFocus();
  final prompts = FilmPrompts(
    playback: ValueNotifier(const PlaybackValue(phase: PlaybackPhase.playing)),
    focus: focus,
    device: () => device,
    onAnswer: (_) {},
    onChip: () {},
  );
  if (hint != null) {
    prompts
      ..ask(
        corner == null ? null : const SkipPrompt(said: '', to: Duration.zero),
        hint,
      )
      ..placed(corner);
  }
  engine.emit(
    PlayerSnapshot(
      state: PlaybackState.ready,
      paused: true,
      clock: PlaybackClock.zero.stoppedAt(const Duration(minutes: 30)),
      duration: _hour,
      isLive: live,
      isSeekable: true,
      seekableStart: live ? Duration.zero : null,
      seekableEnd: live ? _hour : null,
    ),
  );
  late BuildContext context;
  await tester.pumpWidget(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: NfTheme.build(device: device),
      locale: locale,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      builder: (context, navigator) => MediaQuery.withClampedTextScaling(
        minScaleFactor: textScale,
        maxScaleFactor: textScale,
        child: InputModalityScope(
          television: device == DeviceClass.tv,
          child: FocusEngine(child: navigator!),
        ),
      ),
      home: Builder(
        builder: (inner) {
          context = inner;
          return ColoredBox(
            color: const Color(0xFFB9C4CC),
            child: PlayerBars(
              chrome: chrome,
              mode: ValueNotifier(ChromeMode.full),
              focus: focus,
              facts: facts,
              heading: heading,
              seekBar: seekBar,
              prompts: prompts,
              onPressed: (_) {},
              onStep: (_) {},
            ),
          );
        },
      ),
    ),
  );
  await tester.pump();
  final focused = PlayerStop.values.asNameMap()[touch.focused];
  if (device == DeviceClass.tv && focused != null) {
    focus.node(focused).requestFocus();
    await tester.pump();
    await tester.pump();
  }
  addTearDown(() async {
    prompts.dispose();
    focus.dispose();
    seekBar.dispose();
    chrome.dispose();
    playback.dispose();
    await engine.dispose();
  });
  final measure = await tester.runAsync(OsdTextMeasurer.load);
  return _scenes(
    OsdLook(
      PlayerMetrics(
        device: device,
        window: window,
        textScaler: TextScaler.linear(textScale),
      ),
      scale: scale,
      measure: measure!,
      direction: Directionality.of(context),
    ),
    facts: facts,
    bar: seekBar.value,
    l10n: AppLocalizations.of(context)!,
    heading: heading,
    touch: touch,
    hint: hint,
    corner: corner,
  );
}

/// Where the part with this id takes the pointer.
Rect _target(List<OsdScene> scenes, String id) => scenes
    .expand(partsOf)
    .map((found) => found.$1)
    .whereType<OsdBox>()
    .singleWhere((box) => box.id == id)
    .rect;

/// The text that begins with [start].
OsdText _text(List<OsdScene> scenes, String start) => scenes
    .expand(partsOf)
    .map((found) => found.$1)
    .whereType<OsdText>()
    .singleWhere((text) => _letters(text.text).startsWith(start));

/// What is drawn on the part [stop], from its target on to the next one's.
OsdScene _only(List<OsdScene> scenes, PlayerStop stop) {
  final parts = scenes
      .expand((scene) => scene.children)
      .skipWhile((part) => part is! OsdBox || part.id != stop.name)
      .toList();
  final next = parts.indexWhere((it) => it is OsdBox && it.id != null, 1);
  return OsdScene(next < 0 ? parts : parts.sublist(0, next));
}

/// Without the marks for its direction, which a title has where the page goes the
/// other way.
String _letters(String text) => text.replaceAll(RegExp('[\u2066-\u2069]'), '');

Matcher _near(Rect rect, [double by = 1]) => isA<Rect>()
    .having((it) => it.left, 'left', closeTo(rect.left, by))
    .having((it) => it.top, 'top', closeTo(rect.top, by))
    .having((it) => it.right, 'right', closeTo(rect.right, by))
    .having((it) => it.bottom, 'bottom', closeTo(rect.bottom, by));

void main() {
  setUpAll(loadAppTestFonts);

  for (final device in [DeviceClass.desktop, DeviceClass.tv]) {
    for (final locale in const [Locale('en'), Locale('ar')]) {
      final name = '${device.name}, ${locale.languageCode}';
      final mirrored = locale.languageCode == 'ar';

      testWidgets('each part stands where its widget does ($name)', (
        tester,
      ) async {
        final scenes = await _show(tester, device: device, locale: locale);
        await savePictures(
          tester,
          'bars $name',
          scenes,
          of: Offset.zero & tester.view.physicalSize,
        );
        final parts = scenes.expand(partsOf).map((found) => found.$1).toList();

        // The buttons, by where they are pressed, with their glyphs.
        final buttons = find.byType(PlayerBarButton);
        final icons = parts.whereType<OsdIcon>().toList();
        final places = [
          for (final box in parts.whereType<OsdBox>())
            if (PlayerStop.values.asNameMap()[box.id] case final stop?
                when stop != PlayerStop.clock && stop != PlayerStop.seekBar)
              box.rect,
        ];
        expect(places, hasLength(buttons.evaluate().length));
        expect(icons, hasLength(places.length));
        for (final element in buttons.evaluate()) {
          final button = find.byElementPredicate((e) => e == element);
          final rect = tester.getRect(button);
          expect(places, contains(_near(rect)));
          final glyph = find.descendant(
            of: button,
            matching: find.byType(Icon),
          );
          final icon = tester.widget<Icon>(glyph);
          final drawn = icons.singleWhere(
            (it) => it.icon == icon.icon,
            orElse: () => throw TestFailure('${icon.icon} is missing'),
          );
          expect(drawn.size, icon.size);
          expect(drawn.color, icon.color);
          expect(
            (drawn.center - tester.getCenter(glyph)).distance,
            lessThanOrEqualTo(1.5),
          );
          expect(drawn.mirrored, mirrored && icon.icon!.matchTextDirection);
        }

        // The texts, by the side they start at and their line.
        for (final start in ['Harbour', 'S2 E4', '30:00']) {
          final widget = find.byWidgetPredicate(
            (widget) =>
                widget is RichText &&
                _letters(widget.text.toPlainText()).startsWith(start),
          );
          final rect = tester.getRect(widget);
          final text = _text(scenes, start);
          expect(text.at.dy, closeTo(rect.top, 1), reason: start);
          expect(text.lineHeight, closeTo(rect.height, 1), reason: start);
          expect(
            text.at.dx,
            closeTo(mirrored ? rect.right : rect.left, 1),
            reason: start,
          );
          expect(text.align, mirrored ? OsdAlign.right : OsdAlign.left);
        }

        expect(
          _target(scenes, PlayerStop.seekBar.name),
          _near(tester.getRect(find.byType(SeekBar))),
        );
        // A TV's clock can't be pressed.
        if (device != DeviceClass.tv) {
          expect(
            _target(scenes, PlayerStop.clock.name),
            _near(tester.getRect(find.byType(PlayerClockView))),
          );
        }
      });
    }
  }

  testWidgets('the clock leaves out the length where it has no room', (
    tester,
  ) async {
    for (final live in [false, true]) {
      final scenes = await _show(
        tester,
        device: DeviceClass.desktop,
        locale: const Locale('en'),
        live: live,
        narrow: const Size(300, 400),
        textScale: 2,
      );
      final shown = [
        for (final (part, _) in scenes.expand(partsOf))
          if (part is OsdText)
            [part.text, for (final span in part.more) span.text].join(),
      ];
      expect(shown, contains(live ? 'LIVE' : '30:00'));
      expect(shown, isNot(contains('−30:00')));
      final clock = tester.getRect(find.byType(PlayerClockView));
      expect(
        _target(scenes, live ? PlayerStop.goLive.name : PlayerStop.clock.name),
        _near(clock),
      );
      expect(find.text('−30:00'), findsNothing);
    }
  });

  testWidgets('a remote sees that it stands on LIVE', (tester) async {
    final id = PlayerStop.goLive.name;
    for (final (device, touch, fill, word) in [
      (DeviceClass.tv, const OsdTouch(), null, null),
      (
        DeviceClass.tv,
        OsdTouch(focused: id),
        (PlayerMetrics metrics) => metrics.focusFill,
        (PlayerMetrics metrics) => metrics.focusGlyph,
      ),
      (
        DeviceClass.tv,
        OsdTouch(focused: id, pressed: id),
        (PlayerMetrics metrics) => metrics.colors.whitePressed,
        (PlayerMetrics metrics) => metrics.focusGlyph,
      ),
      // A keyboard's focus has its ring there.
      (DeviceClass.desktop, OsdTouch(focused: id), null, null),
    ]) {
      final scenes = await _show(
        tester,
        device: device,
        locale: const Locale('en'),
        live: true,
        touch: touch,
      );
      final PlayerClockView(:metrics) = tester.widget(
        find.byType(PlayerClockView),
      );
      final said = _text(scenes, 'LIVE');
      // What says that it is pointed at comes over the plate.
      final plate = scenes.last.children.whereType<OsdBox>().firstWhere(
        (box) =>
            box.id == null &&
            box.rect.contains(said.at) &&
            box.radius == BorderRadius.circular(metrics.badgeHeight / 2),
      );
      // The film is half an hour behind the edge.
      expect(plate.fill, (fill ?? (it) => it.liveBehind)(metrics));
      expect(
        said.color,
        (word ?? (it) => it.liveWord(atEdge: false).color!)(metrics),
      );
    }
  });

  testWidgets('a name keeps its own direction in the line it stands in', (
    tester,
  ) async {
    for (final (locale, heading) in const [
      (Locale('ar'), (title: 'Harbour!', rest: 'S2 E4 · Home (1)')),
      (Locale('en'), (title: 'الميناء!', rest: 'S2 E4')),
    ]) {
      final scenes = await _show(
        tester,
        device: DeviceClass.desktop,
        locale: locale,
        heading: heading,
      );
      for (final said in [heading.title]) {
        final finder = find.byWidgetPredicate(
          (widget) =>
              widget is RichText &&
              _letters(widget.text.toPlainText()).startsWith(said),
        );
        final line = tester.widget<RichText>(finder);
        final drawn = _text(scenes, said);
        expect(
          [drawn.text, for (final span in drawn.more) span.text].join(),
          line.text.toPlainText(),
        );
        expect(drawn.direction, Directionality.of(tester.element(finder)));
      }
    }
  });

  testWidgets('the pills are where the app draws them', (tester) async {
    const narrow = Size(360, 640);
    for (final (locale, live, window, textScale) in const [
      (Locale('en'), false, null, 1.0),
      (Locale('ar'), false, null, 1.0),
      (Locale('en'), true, null, 1.0),
      (Locale('ar'), true, null, 1.0),
      (Locale('en'), false, narrow, 1.0),
      (Locale('en'), false, narrow, 2.0),
      (Locale('en'), true, narrow, 2.0),
    ]) {
      final scenes = await _show(
        tester,
        device: DeviceClass.desktop,
        locale: locale,
        live: live,
        narrow: window,
        textScale: textScale,
      );
      const metrics = PlayerMetrics(
        device: DeviceClass.desktop,
        window: Size(1440, 810),
      );
      // Back stands on another one, as on the app's own pages.
      final fills = {metrics.ground, metrics.backFill};
      final drawn = [
        for (final (part, _) in scenes.expand(partsOf))
          if (part is OsdBox && fills.contains(part.fill)) part.rect,
      ];
      final shown = [
        for (final element
            in find
                .byWidgetPredicate(
                  (widget) =>
                      widget is DecoratedBox &&
                      switch (widget.decoration) {
                        BoxDecoration(:final color) ||
                        ShapeDecoration(:final color) => fills.contains(color),
                        _ => false,
                      },
                )
                .evaluate())
          tester.getRect(find.byElementPredicate((e) => e == element)),
      ];
      // Back, the buttons before the clock, the clock, and those after it.
      expect(shown, hasLength(4));
      expect(drawn, hasLength(4));
      for (final rect in shown) {
        expect(drawn, contains(_near(rect)));
        for (final other in shown) {
          if (other != rect) expect(rect.overlaps(other), isFalse);
        }
      }
      // A film of an hour has room for its length in the narrowest window.
      if (!live && textScale == 1) {
        expect(find.textContaining('1:00:00', findRichText: true), findsOne);
      }
    }
  });

  testWidgets('the offer stands after the clock, or above the seek bar', (
    tester,
  ) async {
    const narrow = Size(360, 640);
    const chip = Rect.fromLTWH(180, 480, 160, 40);
    const hint = StartOverHint('Paused at 31:04');
    for (final (device, window, corner, textScale, focused) in const [
      (DeviceClass.desktop, null, null, 1.0, null),
      (DeviceClass.desktop, narrow, null, 1.0, null),
      // Over what stands in the corner there.
      (DeviceClass.desktop, narrow, chip, 1.0, null),
      (DeviceClass.desktop, narrow, null, 2.0, null),
      (DeviceClass.tv, null, null, 1.0, null),
      (DeviceClass.tv, null, null, 1.0, PlayerStop.startOver),
      (DeviceClass.tv, null, null, 1.3, null),
    ]) {
      for (final locale in const [Locale('en'), Locale('ar')]) {
        final name =
            '${device.name} ${window?.width} ${corner?.top} $textScale '
            '${focused?.name} ${locale.languageCode}';
        final scenes = await _show(
          tester,
          device: device,
          locale: locale,
          narrow: window,
          textScale: textScale,
          touch: OsdTouch(focused: focused?.name),
          hint: hint,
          corner: corner,
        );
        await savePictures(
          tester,
          'offer $name',
          scenes,
          of: Offset.zero & tester.view.physicalSize,
        );
        final pill = find.byType(OfferPill);
        expect(pill, findsOne, reason: name);
        expect(
          _target(scenes, PlayerStop.startOver.name),
          // The app keeps room for the widest figures of the clock.
          _near(tester.getRect(pill), 2.5),
          reason: name,
        );
        expectDrawnAs(
          tester,
          pill,
          [_only(scenes, PlayerStop.startOver)],
          OsdTextMeasurer.loaded!,
          by: 2.5,
        );
        await tester.pumpWidget(const SizedBox());
      }
    }
  });

  testWidgets('a remote reads the name of the button it is at', (tester) async {
    for (final stop in [
      PlayerStop.playPause,
      PlayerStop.options,
      PlayerStop.speed,
    ]) {
      for (final (locale, textScale) in const [
        (Locale('en'), 1.0),
        (Locale('ar'), 1.0),
        (Locale('en'), 1.6),
      ]) {
        final name = '${stop.name} ${locale.languageCode} $textScale';
        final scenes = await _show(
          tester,
          device: DeviceClass.tv,
          locale: locale,
          textScale: textScale,
          touch: OsdTouch(focused: stop.name),
        );
        await savePictures(
          tester,
          'named $name',
          scenes,
          of: Offset.zero & tester.view.physicalSize,
        );
        final buttons = find.byType(PlayerBarButton);
        final named = buttons.evaluate().where(
          (element) => (element.widget as PlayerBarButton).name != null,
        );
        expect(named, hasLength(1), reason: name);
        // It, and those that move along.
        final places = [
          for (final box in scenes.expand(partsOf).map((it) => it.$1))
            if (box is OsdBox &&
                PlayerStop.values.asNameMap()[box.id] != null &&
                box.id != PlayerStop.seekBar.name)
              box.rect,
        ];
        for (final element in buttons.evaluate()) {
          final button = find.byElementPredicate((it) => it == element);
          expect(
            places,
            contains(_near(tester.getRect(button), 2)),
            reason: name,
          );
        }
        expectDrawnAs(
          tester,
          find.byElementPredicate((it) => it == named.single),
          [_only(scenes, stop)],
          OsdTextMeasurer.loaded!,
          by: 2,
        );
        await tester.pumpWidget(const SizedBox());
      }
    }
  });

  testWidgets('LIVE has the place of the clock', (tester) async {
    for (final locale in const [Locale('en'), Locale('ar')]) {
      final scenes = await _show(
        tester,
        device: DeviceClass.desktop,
        locale: locale,
        live: true,
      );
      final l10n = lookupAppLocalizations(locale);
      final behind = tester.getRect(find.text('−30:00'));
      final word = tester.getRect(find.text(l10n.live));
      final mirrored = locale.languageCode == 'ar';
      double start(Rect rect) => mirrored ? rect.right : rect.left;
      expect(_text(scenes, l10n.live).at.dx, closeTo(start(word), 1.5));
      expect(_text(scenes, l10n.live).at.dy, closeTo(word.top, 1));
      expect(_text(scenes, '−30').at.dx, closeTo(start(behind), 1.5));
    }
  });

  for (final scale in [1.25, 1.5, 2.0]) {
    testWidgets('every edge is on a whole pixel at a scale of $scale', (
      tester,
    ) async {
      final scenes = await _show(
        tester,
        device: DeviceClass.desktop,
        locale: const Locale('en'),
        scale: scale,
      );
      final measure = (await tester.runAsync(OsdTextMeasurer.load))!;
      final look = OsdLook(
        const PlayerMetrics(
          device: DeviceClass.desktop,
          window: Size(1440, 810),
        ),
        scale: scale,
        measure: measure,
      );
      void isWhole(double value, Object part) =>
          expect(value, value.roundToDouble(), reason: '$part');
      for (final (part, _) in [
        ...scenes,
        spinnerScene(look, 0.3),
      ].expand(partsOf)) {
        final rect = switch (part) {
          OsdBox(:final rect) || OsdGradient(:final rect) => rect,
          OsdIcon(:final center, :final size) => Rect.fromCenter(
            center: center,
            width: size,
            height: size,
          ),
          OsdArc(:final center, :final radius) => Rect.fromCircle(
            center: center,
            radius: radius,
          ),
          // A letter has no edge to keep, and its line is put on one.
          _ => Rect.zero,
        };
        for (final edge in [rect.left, rect.top, rect.right, rect.bottom]) {
          isWhole(edge, part);
        }
      }
      expect(
        _target(scenes, PlayerStop.playPause.name).size,
        const Size.square(48) * scale,
      );
    });
  }

  testWidgets("what a film's name holds is only shown", (tester) async {
    final measure = (await tester.runAsync(OsdTextMeasurer.load))!;
    final look = OsdLook(
      const PlayerMetrics(device: DeviceClass.desktop, window: Size(1440, 810)),
      scale: 1,
      measure: measure,
    );
    final drawn = renderScene(
      titleScene(look, (title: r'{\b1}Night\N{\p1}', rest: null)),
      measure,
    );
    expect(drawn, isNot(contains(r'{\b1}')));
    expect(drawn, isNot(contains(r'{\p1}Night')));
    expect(drawn, contains(r'\{'));
  });

  // The widgets above, the scene below.
  for (final device in [DeviceClass.desktop, DeviceClass.tv]) {
    testWidgets('golden: the bars on mpv\'s screen, ${device.name}', (
      tester,
    ) async {
      final scenes = await _show(
        tester,
        device: device,
        locale: const Locale('en'),
      );
      await expectLater(
        find.byType(PlayerBars),
        matchesGoldenFile('goldens/osd_bars_${device.name}_widgets.png'),
      );
      await tester.pumpWidget(
        ColoredBox(
          color: const Color(0xFFB9C4CC),
          child: CustomPaint(
            painter: OsdScenePainter(scenes),
            size: Size.infinite,
          ),
        ),
      );
      await expectLater(
        find.byType(ColoredBox),
        matchesGoldenFile('goldens/osd_bars_${device.name}.png'),
      );
    }, skip: skipGoldens);
  }
}
