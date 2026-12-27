import 'package:flutter/gestures.dart'
    show PointerDeviceKind, PointerScrollEvent;
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/semantics.dart' show SemanticsAction;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nightfall/nightfall.dart';
import 'package:sky_test/sky_test.dart';

import '../../support/fake_cache_manager.dart';
import '../../support/kit_harness.dart';

// Plan 3S, Task 3S-3 (H9, H10; decisions 3 and 7): the hero on a desktop's
// window. Where previous, next, the pause toggle and the queue lie at every
// width, height and text scale, over no word and no other of them; previous and
// next, which wrap; the mouse, which holds the rotation as a finger and a pen
// don't; the wheel over the queue; and what a screen reader hears.
// `nf_hero_rotation_test.dart` has the queue's own look, its pictures and the
// keys, and `nf_hero_scrim_test.dart` its words over a white picture.

const List<String> _titles = [
  'Glass Harbor',
  'Lumen',
  'Night Tide',
  'Ember Coast',
  'Salt Line',
  'Paper Moon',
  'Low Tide',
];

const String _long = 'The Long Way Round the Lighthouse at Glass Harbor';

/// [count] slides, the first of them titled [title], with [logo] or none. No
/// picture, so a change waits for none.
List<NfHeroSlide> _slides(
  int count, {
  String title = 'Glass Harbor',
  String? logo,
}) => [
  for (var i = 0; i < count; i++)
    NfHeroSlide(
      key: 'slide-$i',
      title: i == 0 ? title : _titles[i],
      logoUrl: i == 0 ? logo : null,
      provider: 'Nimbus',
      type: 'Movie',
      genres: 'Sci-Fi · Drama · Mystery',
      year: '2024',
      rating: '7.9',
    ),
];

void _none() {}

/// Home's three, whose row is as wide as the words' box lets it be.
List<NfHeroAction> _actions(int slide) => const [
  NfHeroAction(
    id: 'play',
    label: 'Play',
    onPressed: _none,
    kind: NfHeroActionKind.primary,
    icon: NfIcons.play,
  ),
  NfHeroAction(
    id: 'bookmark',
    label: 'Remove from bookmarks',
    onPressed: _none,
    icon: NfIcons.bookmark,
  ),
  NfHeroAction(
    id: 'info',
    label: 'More info',
    onPressed: _none,
    icon: NfIcons.info,
  ),
];

/// A hero with everything a desktop has, and no queue unless [queue], as on
/// Explore.
Widget _hero(
  List<NfHeroSlide> slides, {
  bool queue = true,
  double topInset = 0,
  int initialSlide = 0,
  List<NfHeroAction> Function(int slide) actions = _actions,
  ValueChanged<int>? onSlideChanged,
  ValueChanged<int>? onOpen,
}) => NfHero(
  id: 'hero',
  slides: slides,
  positionLabel: (number, count) => '$number of $count',
  actionsFor: actions,
  onOpen: onOpen,
  onSlideChanged: onSlideChanged,
  initialSlide: initialSlide,
  contentTopInset: topInset,
  queueLabel: queue ? 'Up next' : null,
  pauseLabel: 'Pause slideshow',
  playLabel: 'Play slideshow',
  previousLabel: 'Previous slide',
  nextLabel: 'Next slide',
);

/// Pumps [hero] as a page's first band in [window], over more page, on
/// [preset]'s device.
Future<void> _pump(
  WidgetTester tester,
  Widget hero, {
  Size window = const Size(1440, 900),
  FormFactorPreset preset = FormFactorPreset.desktop,
  TextDirection direction = TextDirection.ltr,
  double textScale = 1,
  bool reduceMotion = false,
  FakeViewPadding cutout = FakeViewPadding.zero,
}) async {
  Widget page() => SingleChildScrollView(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [hero, const SizedBox(height: 2000)],
    ),
  );
  tester.view.viewPadding = cutout;
  addTearDown(tester.view.resetViewPadding);
  await pumpKit(
    tester,
    page(),
    preset: preset,
    direction: direction,
    textScale: textScale,
    reduceMotion: reduceMotion,
    // A logo never loads, and its place stays.
    around: (navigator) => NfArtworkScope(
      resolver: const PassThroughArtworkUrlResolver(),
      cacheManager: NeverAnsweringCacheManager(),
      child: navigator,
    ),
  );
  tester.view.physicalSize = window * preset.devicePixelRatio;
  await tester.pump();
}

Finder _button(String part) => find.byWidgetPredicate(
  (widget) => widget is NfIconButton && widget.stopId == 'hero.$part',
);

final Finder _previous = _button('previous');
final Finder _next = _button('next');
final Finder _toggle = _button('pause');

/// The three, in their order, with their names in a failure.
final List<(String, Finder)> _discs = [
  ('previous', _previous),
  ('next', _next),
  ('the toggle', _toggle),
];

final Finder _queue = find.byType(NfHeroQueue);
final Finder _art = find.byKey(const ValueKey<String>('nf.hero.art'));
final Finder _content = find.byKey(const ValueKey<String>('nf.hero.content'));
final Finder _dashes = find.byKey(const ValueKey<String>('nf.hero.dashes'));

Finder _thumb(int k) =>
    find.descendant(of: _queue, matching: find.byType(NfArtwork)).at(k);

int _thumbs(WidgetTester tester) => tester
    .widgetList(find.descendant(of: _queue, matching: find.byType(NfArtwork)))
    .length;

/// The disc of the button [finder] finds, which its touch target is larger
/// than.
Rect _disc(WidgetTester tester, Finder finder) => tester.getRect(
  find.descendant(
    of: finder,
    matching: find.byKey(const ValueKey<String>('nf.surface')),
  ),
);

/// Lets [total] of fake time go by: 16 ms frames while a frame is asked for,
/// else up to a second at a time.
Future<void> _pass(WidgetTester tester, Duration total) async {
  var left = total;
  while (left > Duration.zero) {
    final step = tester.binding.hasScheduledFrame
        ? const Duration(milliseconds: 16)
        : const Duration(seconds: 1);
    final take = step < left ? step : left;
    await tester.pump(take);
    left -= take;
  }
}

const Duration _justShort = Duration(milliseconds: 4900);
const Duration _justPast = Duration(milliseconds: 200);

void main() {
  group('where they lie', () {
    testWidgets(
      'at 1200, 1280, 1440 and 1920 wide, in low windows, on a tablet, at 100 and 200 % text, under a header and a toolbar, with a title of one line, of two and a logo: nothing lies over anything, in both directions',
      (tester) async {
        const desktop = FormFactorPreset.desktop;
        const tablet = FormFactorPreset.tabletLandscape;
        for (final (preset, window, topInset, thumbs) in const [
          (desktop, Size(1200, 800), 80.0, 3),
          (desktop, Size(1280, 800), 80.0, 4),
          (desktop, Size(1440, 900), 80.0, 4),
          (desktop, Size(1440, 900), 140.0, 4),
          (desktop, Size(1920, 1080), 140.0, 4),
          // Laptops' windows, and the lowest that is still a large one.
          (desktop, Size(1366, 700), 80.0, 4),
          (desktop, Size(1366, 700), 140.0, 4),
          (desktop, Size(1200, 600), 140.0, 3),
          (desktop, Size(1200, 480), 80.0, 3),
          (tablet, Size(1366, 1024), 140.0, 4),
          (tablet, Size(1280, 800), 140.0, 4),
          (tablet, Size(1280, 600), 140.0, 4),
        ]) {
          for (final direction in TextDirection.values) {
            for (final textScale in [1.0, 2.0]) {
              for (final (title, logo) in [
                ('Glass Harbor', null),
                (_long, null),
                (_long, 'https://img.example/logo.png'),
              ]) {
                for (final queue in [true, false]) {
                  final why =
                      '${preset.name} $window under $topInset, ${direction.name}, $textScale, '
                      '"$title", logo ${logo != null}, queue $queue';
                  await _pump(
                    tester,
                    _hero(
                      _slides(7, title: title, logo: logo),
                      queue: queue,
                      topInset: topInset,
                    ),
                    preset: preset,
                    window: window,
                    direction: direction,
                    textScale: textScale,
                  );
                  expect(tester.takeException(), isNull, reason: why);
                  if (queue) {
                    expect(_queue, findsOneWidget, reason: why);
                    expect(_thumbs(tester), thumbs, reason: why);
                  } else {
                    expect(_queue, findsNothing, reason: why);
                  }
                  final art = tester.getRect(_art);
                  final parts = {
                    'the words': tester.getRect(_content),
                    'the dashes': tester.getRect(_dashes),
                    if (queue) 'the queue': tester.getRect(_queue),
                    // In the queue's heading they lie on the queue, which leaves
                    // them the room.
                    if (!queue)
                      for (final (name, disc) in _discs)
                        name: _disc(tester, disc),
                  };
                  for (final MapEntry(key: name, value: box) in parts.entries) {
                    expect(
                      art.expandToInclude(box),
                      art,
                      reason: '$why: $name in the art',
                    );
                    expect(
                      box.top,
                      greaterThanOrEqualTo(art.top + topInset),
                      reason: "$why: $name under the page's own",
                    );
                    for (final MapEntry(key: other, value: beside)
                        in parts.entries) {
                      if (identical(box, beside)) continue;
                      expect(
                        box.deflate(.01).overlaps(beside),
                        isFalse,
                        reason: '$why: $name $box over $other $beside',
                      );
                    }
                  }
                  if (queue) {
                    // The heading's words end before the first disc.
                    final words = find.descendant(
                      of: _queue,
                      matching: find.byType(Text),
                    );
                    final heading = [
                      for (final (at, _) in words.evaluate().indexed)
                        if (tester.getRect(words.at(at)) case final box
                            when box.bottom < tester.getRect(_thumb(0)).top)
                          box,
                    ];
                    expect(heading, isNotEmpty, reason: why);
                    var free = heading.reduce((a, b) => a.expandToInclude(b));
                    for (final (name, disc) in _discs) {
                      final box = _disc(tester, disc);
                      expect(
                        box.overlaps(free),
                        isFalse,
                        reason: '$why: $name on what is before it',
                      );
                      expect(
                        box.bottom,
                        lessThan(tester.getRect(_thumb(0)).top),
                        reason: '$why: $name',
                      );
                      free = free.expandToInclude(box);
                    }
                  }
                }
              }
            }
          }
        }
      },
    );

    testWidgets(
      "previous, next and the toggle stand beside each other, of one size: over the queue, the last ending with its thumbnails and level with its words, else after the dashes and level with them; they stay there as the hero pages, and the two are there with less motion",
      (tester) async {
        for (final direction in TextDirection.values) {
          final ltr = direction == TextDirection.ltr;
          for (final queue in [true, false]) {
            for (final reduceMotion in [false, true]) {
              final why =
                  '${direction.name}, queue $queue, less motion $reduceMotion';
              await _pump(
                tester,
                _hero(_slides(3, title: _long), queue: queue),
                direction: direction,
                reduceMotion: reduceMotion,
              );
              expect(
                _toggle,
                reduceMotion ? findsNothing : findsOneWidget,
                reason: why,
              );
              List<Rect> places() => [
                for (final (_, disc) in _discs)
                  if (disc.evaluate().isNotEmpty) _disc(tester, disc),
              ];
              final discs = places();
              // As far down the line as the reading goes.
              double startOf(Rect box) => ltr ? box.left : -box.right;
              double endOf(Rect box) => ltr ? box.right : -box.left;
              final size = queue ? 40.0 : 32.0;
              for (final (i, disc) in discs.indexed) {
                expect(disc.size, Size.square(size), reason: why);
                expect(
                  startOf(disc),
                  startOf(discs.first) + i * 48,
                  reason: why,
                );
              }
              if (queue) {
                expect(
                  endOf(discs.last),
                  endOf(tester.getRect(_queue)),
                  reason: why,
                );
                expect(
                  discs.last.center.dy,
                  tester.getCenter(find.text('UP NEXT')).dy,
                  reason: why,
                );
              } else {
                final dashes = tester.getRect(_dashes);
                expect(startOf(discs.first), endOf(dashes) + 16, reason: why);
                expect(discs.first.center.dy, dashes.center.dy, reason: why);
              }
              await tester.tap(_next);
              await tester.pump();
              await _pass(tester, const Duration(seconds: 1));
              expect(places(), discs, reason: why);
            }
          }
        }
      },
    );

    testWidgets(
      'the queue gives up thumbnails for room, and goes when not even two fit or when it would reach what lies over the top; the discs are then after the dashes, and there on a hero with no queue of its own',
      (tester) async {
        final slides = _slides(7);
        for (final (window, side, topInset, thumbs) in const [
          (Size(1200, 800), 0.0, 0.0, 3),
          // As a cutout on each side takes the room.
          (Size(1200, 800), 60.0, 0.0, 2),
          (Size(1200, 800), 160.0, 0.0, 0),
          // 345.6 high: 145 between the top's foot and the queue's.
          (Size(1440, 480), 0.0, 160.0, 0),
          (Size(1440, 480), 0.0, 140.0, 4),
        ]) {
          final why = '$window, $side at each side, under $topInset';
          await _pump(
            tester,
            _hero(slides, topInset: topInset),
            window: window,
            cutout: FakeViewPadding(left: side, right: side),
          );
          expect(tester.takeException(), isNull, reason: why);
          expect(
            _queue,
            thumbs > 0 ? findsOneWidget : findsNothing,
            reason: why,
          );
          if (thumbs > 0) expect(_thumbs(tester), thumbs, reason: why);
          if (thumbs > 0) {
            for (final (name, disc) in _discs) {
              expect(
                tester.getRect(disc).bottom,
                lessThan(tester.getRect(_thumb(0)).top),
                reason: '$why: $name',
              );
            }
          } else {
            final dashes = tester.getRect(_dashes);
            final first = tester.getRect(_previous);
            expect(first.center.dy, dashes.center.dy, reason: why);
            expect(first.left, dashes.right + 8, reason: why);
          }
        }
      },
    );

    testWidgets(
      'a hero of two slides has Pause, previous and next, with a queue of one thumbnail and without; a hero of one has none of them',
      (tester) async {
        for (final queue in [true, false]) {
          await _pump(tester, _hero(_slides(2), queue: queue));
          expect(tester.takeException(), isNull);
          expect(_queue, queue ? findsOneWidget : findsNothing);
          for (final button in [_toggle, _previous, _next]) {
            expect(button, findsOneWidget);
          }
          if (queue) {
            // Its heading keeps the room of two, so "Up next" is whole.
            expect(_thumbs(tester), 1);
            expect(tester.getSize(_queue).width, 2 * 136 + 12);
          }
        }
        await _pump(tester, _hero(_slides(1)));
        expect(_queue, findsNothing);
        expect(find.byType(NfIconButton), findsNothing);
      },
    );

    testWidgets(
      'the position beside "Up next" keeps its words apart, at 100 and 200 % text',
      (tester) async {
        for (final textScale in [1.0, 2.0]) {
          await _pump(
            tester,
            _hero(_slides(7)),
            window: const Size(1920, 1080),
            textScale: textScale,
          );
          final line = tester.renderObject<RenderParagraph>(
            find.descendant(
              of: find.text('1 of 7'),
              matching: find.byType(RichText),
            ),
          );
          for (final at in [1, 4]) {
            final space = line
                .getBoxesForSelection(
                  TextSelection(baseOffset: at, extentOffset: at + 1),
                )
                .single;
            expect(
              space.right - space.left,
              greaterThanOrEqualTo(4 * textScale),
              reason: 'the space at $at, at $textScale',
            );
          }
        }
      },
    );
  });

  testWidgets(
    'the buttons are whole where the three fit side by side, though one needs more than a third of their row; where they do not, the short one still is',
    (tester) async {
      bool cut(String label) => tester
          .renderObject<RenderParagraph>(
            find.descendant(
              of: find.text(label),
              matching: find.byType(RichText),
            ),
          )
          .didExceedMaxLines;
      const rows = {
        'cs': ['Přehrát', 'Záložka', 'Další informace'],
        'sv': ['Spela', 'Bokmärke', 'Mer information'],
        'az': ['Oynat', 'Əlfəcin', 'Ətraflı məlumat'],
        'ro': ['Redă', 'Favorite', 'Mai multe informații'],
        // The long one may stand first, too.
        'ro, turned': ['Mai multe informații', 'Favorite', 'Redă'],
      };
      for (final MapEntry(key: language, value: labels) in rows.entries) {
        await _pump(
          tester,
          _hero(
            _slides(3),
            actions: (slide) => [
              for (final (at, action) in _actions(slide).indexed)
                NfHeroAction(
                  id: action.id,
                  label: labels[at],
                  onPressed: action.onPressed,
                  kind: action.kind,
                  icon: action.icon,
                ),
            ],
          ),
        );
        expect(tester.takeException(), isNull);
        for (final label in labels) {
          expect(cut(label), isFalse, reason: '$language: $label');
        }
      }

      // The words of a low window and of a phone held sideways are 420 dp wide, and
      // the buttons go on past them as far as there is room.
      for (final (window, whole) in const [
        (Size(844, 390), true),
        (Size(568, 320), false),
      ]) {
        await _pump(
          tester,
          _hero(_slides(3)),
          preset: FormFactorPreset.phoneLandscape,
          window: window,
        );
        expect(tester.takeException(), isNull);
        expect(cut('Remove from bookmarks'), !whole, reason: '$window');
        expect(cut('More info'), !whole, reason: '$window');
        expect(cut('Play'), isFalse, reason: '$window');
      }
    },
  );

  testWidgets(
    'next pages on and previous back, and both wrap, during a change too',
    (tester) async {
      final changed = <int>[];
      await _pump(tester, _hero(_slides(3), onSlideChanged: changed.add));
      Future<void> tap(Finder button, {int times = 1}) async {
        for (var i = 0; i < times; i++) {
          await tester.tap(button);
          await tester.pump(const Duration(milliseconds: 40));
        }
        await _pass(tester, const Duration(milliseconds: 1500));
      }

      await tap(_previous);
      expect(changed, [2]);
      await tap(_next);
      expect(changed, [2, 0]);
      await tap(_next);
      expect(changed, [2, 0, 1]);
      // Each press counts from the slide the hero is on its way to.
      changed.clear();
      await tap(_next, times: 2);
      expect(changed.last, 0);
      await tap(_previous, times: 2);
      expect(changed.last, 1);
    },
  );

  group('a pointer over the hero', () {
    late List<int> changed;

    Future<void> pump(WidgetTester tester) async {
      changed = [];
      await _pump(
        tester,
        _hero(_slides(4), onSlideChanged: changed.add, onOpen: (_) {}),
      );
      await tester.pump();
    }

    Future<TestGesture> pointer(
      WidgetTester tester,
      PointerDeviceKind kind,
    ) async {
      final gesture = await tester.createGesture(kind: kind);
      // Under the hero, on the page.
      await gesture.addPointer(location: const Offset(700, 860));
      addTearDown(gesture.removePointer);
      await tester.pump();
      return gesture;
    }

    testWidgets(
      'a mouse holds the rotation over the art, the words and the queue, asks for no frame there, and leaving it starts a whole dwell',
      (tester) async {
        await pump(tester);
        final mouse = await pointer(tester, PointerDeviceKind.mouse);
        // Nearly a dwell, so a pause that only waited out the rest would show.
        await _pass(tester, const Duration(milliseconds: 4500));
        expect(changed, isEmpty);
        await mouse.moveTo(const Offset(700, 300));
        await _pass(tester, const Duration(seconds: 6));
        await mouse.moveTo(tester.getCenter(_content));
        await _pass(tester, const Duration(seconds: 6));
        await mouse.moveTo(tester.getCenter(_thumb(1)));
        await _pass(tester, const Duration(seconds: 6));
        expect(changed, isEmpty);
        // At rest under the pointer, it draws nothing.
        await tester.binding.delayed(const Duration(seconds: 3));
        expect(tester.binding.hasScheduledFrame, isFalse);
        await mouse.moveTo(const Offset(700, 860));
        await _pass(tester, _justShort);
        expect(changed, isEmpty, reason: 'a whole dwell');
        await _pass(tester, _justPast);
        expect(changed, [1]);
      },
    );

    testWidgets(
      'a mouse that pages with next holds it there, and a hero scrolled from under it goes on',
      (tester) async {
        await pump(tester);
        final mouse = await pointer(tester, PointerDeviceKind.mouse);
        await mouse.moveTo(tester.getCenter(_next));
        await mouse.down(tester.getCenter(_next));
        await mouse.up();
        await _pass(tester, const Duration(seconds: 12));
        expect(changed, [1]);
        // The wheel: the hero is still two thirds in view, and no longer under
        // the pointer.
        await tester.sendEventToBinding(
          PointerScrollEvent(
            position: tester.getCenter(_next),
            scrollDelta: const Offset(0, 200),
          ),
        );
        await mouse.moveTo(const Offset(700, 500));
        await _pass(tester, const Duration(milliseconds: 5200));
        expect(changed, [1, 2]);
      },
    );

    testWidgets('a finger that taps and a pen that hovers hold nothing', (
      tester,
    ) async {
      await pump(tester);
      final pen = await pointer(tester, PointerDeviceKind.stylus);
      await pen.moveTo(const Offset(700, 300));
      await _pass(tester, const Duration(milliseconds: 5200));
      expect(changed, [1], reason: 'the pen');
      await tester.tap(_next);
      await _pass(tester, const Duration(milliseconds: 100));
      expect(changed, [1, 2], reason: 'the tap');
      await _pass(tester, const Duration(milliseconds: 5200));
      expect(changed, [1, 2, 3], reason: 'a dwell after the tap');
    });

    testWidgets(
      "a person's Pause holds across a hover and until it is pressed again, and Play under the mouse waits for it to leave",
      (tester) async {
        await pump(tester);
        final mouse = await pointer(tester, PointerDeviceKind.mouse);
        Future<void> press() async {
          await mouse.moveTo(tester.getCenter(_toggle));
          await mouse.down(tester.getCenter(_toggle));
          await mouse.up();
          await tester.pump();
        }

        await press();
        expect(tester.widget<NfIconButton>(_toggle).tooltip, 'Play slideshow');
        for (var i = 0; i < 2; i++) {
          await mouse.moveTo(const Offset(700, 860));
          await _pass(tester, const Duration(seconds: 12));
          await mouse.moveTo(const Offset(700, 300));
          await _pass(tester, const Duration(seconds: 6));
        }
        expect(changed, isEmpty, reason: "the person's pause");
        await press();
        expect(tester.widget<NfIconButton>(_toggle).tooltip, 'Pause slideshow');
        await _pass(tester, const Duration(seconds: 12));
        expect(changed, isEmpty, reason: 'the mouse is still over it');
        await mouse.moveTo(const Offset(700, 860));
        await _pass(tester, _justShort);
        expect(changed, isEmpty);
        await _pass(tester, _justPast);
        expect(changed, [1]);
      },
    );
  });

  testWidgets('the wheel over the queue scrolls the page', (tester) async {
    await _pump(tester, _hero(_slides(7)));
    final before = tester.getTopLeft(_art).dy;
    await tester.sendEventToBinding(
      PointerScrollEvent(
        position: tester.getCenter(_thumb(1)),
        scrollDelta: const Offset(0, 120),
      ),
    );
    await _pass(tester, const Duration(seconds: 1));
    expect(tester.getTopLeft(_art).dy, before - 120);
    expect(_queue, findsOneWidget);
    expect(
      find.descendant(of: _queue, matching: find.byType(Scrollable)),
      findsNothing,
    );
  });

  testWidgets(
    'a screen reader hears previous and next by name, each thumbnail as a button with its place, the heading as it is written, and the slide a press of next goes to',
    (tester) async {
      final handle = tester.ensureSemantics();
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(accessibleNavigation: true);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      await _pump(tester, _hero(_slides(3), onOpen: (_) {}));
      expect(find.bySemanticsLabel('Up next'), findsOneWidget);
      for (final (label, tapped) in [
        ('Previous slide', _previous),
        ('Next slide', _next),
      ]) {
        expect(
          tester.getSemantics(tapped),
          isSemantics(label: label, isButton: true, hasTapAction: true),
        );
      }
      for (final label in ['Lumen, 2 of 3', 'Night Tide, 3 of 3']) {
        expect(
          tester.getSemantics(find.bySemanticsLabel(label)),
          isSemantics(label: label, isButton: true, hasTapAction: true),
        );
      }
      // No Pause: the reader holds the rotation already.
      expect(_toggle, findsNothing);
      tester.takeAnnouncements();
      final node = tester.getSemantics(_previous);
      node.owner!.performAction(node.id, SemanticsAction.tap);
      await _pass(tester, const Duration(seconds: 1));
      expect(
        [for (final said in tester.takeAnnouncements()) said.message],
        ['Night Tide, 3 of 3'],
      );
      handle.dispose();
    },
  );

  testWidgets(
    'a screen reader goes through the parts in their order, the title first, wherever they lie',
    (tester) async {
      final handle = tester.ensureSemantics();
      const words = [
        'Glass Harbor, 1 of 3',
        'Play',
        'Remove from bookmarks',
        'More info',
      ];
      const touch = [...words, 'Pause slideshow'];
      const large = [
        ...words,
        'Previous slide',
        'Next slide',
        'Pause slideshow',
        'Up next',
        'Lumen, 2 of 3',
        'Night Tide, 3 of 3',
      ];
      for (final (preset, window, direction, heard) in [
        for (final direction in TextDirection.values) ...[
          (
            FormFactorPreset.phoneLandscape,
            const Size(844, 390),
            direction,
            touch,
          ),
          (
            FormFactorPreset.tabletPortrait,
            const Size(834, 1194),
            direction,
            touch,
          ),
          (
            FormFactorPreset.phonePortrait,
            const Size(390, 844),
            direction,
            touch,
          ),
          (FormFactorPreset.desktop, const Size(1440, 900), direction, large),
        ],
      ]) {
        await _pump(
          tester,
          // The app's Localizations tells the semantics its direction; the
          // harness's own is always left to right.
          Semantics(
            container: true,
            textDirection: direction,
            child: _hero(_slides(3), onOpen: (_) {}),
          ),
          preset: preset,
          window: window,
          direction: direction,
        );
        expect(
          [
            for (final node
                in tester.semantics.simulatedAccessibilityTraversal())
              node.label,
          ],
          heard,
          reason: '$preset $direction',
        );
      }
      handle.dispose();
    },
  );
}
