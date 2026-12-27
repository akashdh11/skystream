import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nightfall/nightfall.dart';
import 'package:sky_test/sky_test.dart';

import '../../support/fake_cache_manager.dart';
import '../../support/kit_harness.dart';

// Plan 7C, R7: a hero that moves by itself can be stopped by a finger too
// (WCAG 2.2.2). The pause toggle on phones and tablets: where it stands, how
// large it is to a finger, what it leaves alone, and when there is none.

const List<String> _titles = ['Glass Harbor', 'Lumen', 'Night Tide'];

final List<NfHeroSlide> _slides = [
  for (final title in _titles)
    NfHeroSlide(
      key: title,
      title: title,
      provider: 'Nimbus',
      type: 'Movie',
      year: '2024',
      rating: '7.9',
    ),
];

Finder _button(String part) => find.byWidgetPredicate(
  (widget) => widget is NfIconButton && widget.stopId == 'hero.$part',
);

final Finder _play = find.byWidgetPredicate(
  (widget) => widget is NfButton && widget.stopId == 'hero.play',
);
final Finder _toggle = _button('pause');
final Finder _art = find.byKey(const ValueKey<String>('nf.hero.art'));
final Finder _content = find.byKey(const ValueKey<String>('nf.hero.content'));
final Finder _dashes = find.byKey(const ValueKey<String>('nf.hero.dashes'));

void main() {
  final pressed = <String>[];
  final changed = <int>[];
  final opened = <int>[];
  setUp(() {
    pressed.clear();
    changed.clear();
    opened.clear();
  });

  Widget hero({
    bool toggle = true,
    int slides = 3,
    bool initiallyPaused = false,
    String play = 'Watch now',
    ValueChanged<bool>? onPausedChanged,
  }) => NfHero(
    id: 'hero',
    slides: _slides.take(slides).toList(),
    positionLabel: (number, count) => '$number of $count',
    actionsFor: (_) => [
      for (final (id, icon) in [
        ('play', NfIcons.play),
        ('bookmark', NfIcons.bookmark),
        ('info', NfIcons.info),
      ])
        NfHeroAction(
          id: id,
          label: id == 'play' ? play : id,
          onPressed: () => pressed.add(id),
          icon: icon,
          kind: id == 'play' ? NfHeroActionKind.primary : NfHeroActionKind.icon,
        ),
    ],
    onOpen: opened.add,
    onSlideChanged: changed.add,
    pauseLabel: toggle ? 'Pause slideshow' : null,
    playLabel: toggle ? 'Play slideshow' : null,
    initiallyPaused: initiallyPaused,
    onPausedChanged: onPausedChanged,
  );

  Future<void> pump(
    WidgetTester tester,
    Widget hero, {
    FormFactorPreset preset = FormFactorPreset.phonePortrait,
    Size? window,
    TextDirection direction = TextDirection.ltr,
    double textScale = 1,
    bool lessMotion = false,
  }) async {
    await pumpKit(
      tester,
      SingleChildScrollView(
        child: Column(children: [hero, const SizedBox(height: 2000)]),
      ),
      preset: preset,
      direction: direction,
      textScale: textScale,
      reduceMotion: lessMotion,
      around: (navigator) => NfArtworkScope(
        resolver: const PassThroughArtworkUrlResolver(),
        cacheManager: NeverAnsweringCacheManager(),
        child: navigator,
      ),
    );
    if (window != null) {
      tester.view.physicalSize = window * preset.devicePixelRatio;
      await tester.pump();
    }
  }

  Future<void> pass(WidgetTester tester, int milliseconds) async {
    for (var gone = 0; gone < milliseconds; gone += 100) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  const phone = FormFactorPreset.phonePortrait;
  for (final (name, preset, window, scale) in [
    ('a phone', phone, null, 1.0),
    ('half a phone', phone, const Size(390, 400), 1.0),
    ('half a phone at 200 %', phone, const Size(390, 400), 2.0),
    ('half a small phone at 200 %', phone, const Size(360, 340), 2.0),
    ('the smallest phone at 200 %', phone, const Size(320, 640), 2.0),
    ('a phone held sideways', FormFactorPreset.phoneLandscape, null, 1.0),
    ('a tablet', FormFactorPreset.tabletPortrait, null, 1.0),
    ('a tablet held sideways', FormFactorPreset.tabletLandscape, null, 1.0),
    (
      'the largest tablet, held sideways',
      FormFactorPreset.tabletLandscape,
      const Size(1366, 1024),
      1.0,
    ),
  ]) {
    for (final direction in TextDirection.values) {
      testWidgets(
        'on $name (${direction.name}) it is 48 by 48 to a finger, and '
        'moves nothing',
        (tester) async {
          Future<void> show({required bool toggle}) => pump(
            tester,
            hero(toggle: toggle, play: 'Continue S2 E14 now'),
            preset: preset,
            window: window,
            direction: direction,
            textScale: scale,
          );
          await show(toggle: false);
          expect(_toggle, findsNothing);
          final (art, content, dashes) = (
            tester.getRect(_art),
            tester.getRect(_content),
            tester.getRect(_dashes),
          );
          await show(toggle: true);
          expect(tester.takeException(), isNull);
          expect(tester.getRect(_art), art);
          expect(tester.getRect(_content), content);
          expect(tester.getRect(_dashes), dashes);

          final target = tester.getRect(_toggle);
          expect(target.size, const Size(48, 48));
          expect(
            art.intersect(target),
            target,
            reason: 'nothing outside the art hears a finger',
          );
          expect(target.overlaps(dashes), isFalse);
          expect(target.center.dy, closeTo(dashes.center.dy, 2));

          // Its very corners are its own, and the actions' middles theirs.
          // Where the two touch a strip of 4 dp is the action's: 44 stay its
          // own, and with them the whole disc.
          final actions = {
            'play': tester.getRect(_play),
            for (final part in ['bookmark', 'info'])
              part: tester.getRect(_button(part)),
          };
          final touched = actions.entries
              .where((action) => target.overlaps(action.value))
              .toList();
          final reach = touched.fold<double>(
            0,
            (most, it) => math.max(most, it.value.bottom - target.top),
          );
          expect(reach, lessThanOrEqualTo(4));
          for (final at in [
            target.topLeft + Offset(1, reach + 1),
            target.bottomRight - const Offset(1, 1),
          ]) {
            await tester.tapAt(at);
            await tester.pump();
          }
          expect(pressed, isEmpty);
          expect(opened, isEmpty);
          expect(
            tester.widget<NfIconButton>(_toggle).tooltip,
            'Pause slideshow',
            reason: 'pressed twice',
          );
          for (final at in actions.values) {
            await tester.tapAt(at.center);
          }
          expect(pressed, ['play', 'bookmark', 'info']);
          pressed.clear();
          for (final MapEntry(:value) in touched) {
            await tester.tapAt(value.intersect(target).center);
          }
          expect(pressed, [for (final action in touched) action.key]);
          await tester.pumpWidget(const SizedBox());
        },
      );
    }
  }

  testWidgets(
    'a press stops the hero until the next, and the page can keep it',
    (tester) async {
      final told = <bool>[];
      await pump(tester, hero(onPausedChanged: told.add));
      await tester.tap(_toggle);
      await pass(tester, 12000);
      expect(changed, isEmpty);
      expect(tester.widget<NfIconButton>(_toggle).tooltip, 'Play slideshow');
      await tester.tap(_toggle);
      await pass(tester, 5400);
      expect(changed, [1]);
      expect(told, [true, false]);
      await tester.pumpWidget(const SizedBox());

      changed.clear();
      await pump(tester, hero(initiallyPaused: true));
      await pass(tester, 12000);
      expect(changed, isEmpty);
      expect(tester.widget<NfIconButton>(_toggle).tooltip, 'Play slideshow');
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('a swipe pages as ever, one that begins on the toggle too, and '
      'starts the clock anew', (tester) async {
    await pump(tester, hero());
    await pass(tester, 4000);
    await tester.fling(_art, const Offset(-200, 0), 1000);
    await pass(tester, 4000);
    expect(changed, [1], reason: 'the swipe alone: its clock runs from it');
    await pass(tester, 1600);
    expect(changed, [1, 2]);
    // Back: a fling goes no further than the last slide.
    await tester.fling(_toggle, const Offset(200, 0), 1000);
    await tester.pump();
    expect(changed, [1, 2, 1]);
    expect(opened, isEmpty);
    expect(tester.widget<NfIconButton>(_toggle).tooltip, 'Pause slideshow');
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('there is none where nothing moves: one slide, less motion, a '
      'screen reader, and a TV, whose focus holds its hero', (tester) async {
    await pump(tester, hero(slides: 1));
    expect(_toggle, findsNothing);
    await pump(tester, hero(), lessMotion: true);
    expect(_toggle, findsNothing, reason: 'less motion');
    await pump(
      tester,
      Builder(
        builder: (context) => MediaQuery(
          data: MediaQuery.of(context).copyWith(accessibleNavigation: true),
          child: hero(),
        ),
      ),
    );
    expect(_toggle, findsNothing, reason: 'a screen reader');
    await pump(tester, hero(), preset: FormFactorPreset.tv);
    expect(_toggle, findsNothing);
    await tester.pumpWidget(const SizedBox());
  });
}
