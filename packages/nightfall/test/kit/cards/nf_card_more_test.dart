import 'package:flutter/gestures.dart'
    show PointerDeviceKind, kSecondaryMouseButton;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nightfall/nightfall.dart';
import 'package:sky_test/sky_test.dart';

import '../../support/kit_harness.dart';
import '../../support/probes.dart';

// Plan 3I, decision 19 (Task 3I-10c): a card's ⋯ beside its title, always there
// on a phone and a tablet, on a desktop as a pointer or focus is on the card,
// and on a TV never.

const ValueKey<String> _more = ValueKey<String>('nf.more');
const ValueKey<String> _art = ValueKey<String>('nf.art');
const ValueKey<String> _away = ValueKey<String>('away');

/// The card beside which nothing lies.
final Finder _card = find.byKey(const ValueKey<String>('card'));

Finder _in(Finder card, Finder what) =>
    find.descendant(of: card, matching: what);

/// The glyph of the ⋯.
Finder _glyph([Finder? card]) => _in(card ?? _card, find.byIcon(NfIcons.more));

final String _long = List.filled(8, 'Harbor lights').join(' ');

/// A card of the row [wide] says: Continue watching's, or a poster's. What is
/// asked of it goes to [heard]: `open`, or `menu` with where.
Widget _made({
  bool wide = true,
  String title = 'Glass Harbor',
  String? subtitle = 'S1 E4 · The Lighthouse',
  bool autofocus = false,
  List<(String, Offset?)>? heard,
  Key key = const ValueKey<String>('card'),
  String id = 'card',
}) {
  const artwork = ColoredBox(color: Color(0xFF223344));
  void open() => heard?.add(('open $id', null));
  void menu(Offset? at) => heard?.add(('menu $id', at));
  return wide
      ? NfWideCard(
          key: key,
          size: NfWideCardSize.continueWatching,
          artwork: artwork,
          title: title,
          subtitle: subtitle,
          autofocus: autofocus,
          progress: .4,
          onTap: open,
          onOptions: menu,
          moreLabel: 'More options',
          moreBesideTitle: true,
        )
      : NfPosterCard(
          key: key,
          artwork: artwork,
          title: title,
          subtitle: subtitle,
          autofocus: autofocus,
          onTap: open,
          onOptions: menu,
          moreLabel: 'More options',
          moreBesideTitle: true,
        );
}

/// [child] 40 dp in from the page's top start, with an empty box far from it.
Widget _page(Widget child) => Stack(
  children: [
    PositionedDirectional(top: 40, start: 40, child: child),
    const PositionedDirectional(
      bottom: 0,
      end: 0,
      child: SizedBox.square(key: _away, dimension: 40),
    ),
  ],
);

/// The disc of the ⋯ that lies on the art.
final Finder _disc = _in(
  find.byKey(_more),
  find.byKey(const ValueKey<String>('nf.surface')),
);

/// A card with its ⋯ on the art, of each kind that has one.
Map<String, Widget> _onArt({bool autofocus = false, VoidCallback? onMenu}) {
  const key = ValueKey<String>('card');
  const artwork = ColoredBox(color: Color(0xFF223344));
  void menu(Offset? at) => onMenu?.call();
  return {
    'poster': NfPosterCard(
      key: key,
      artwork: artwork,
      title: 'Low Orbit',
      autofocus: autofocus,
      onTap: () {},
      onOptions: menu,
      moreLabel: 'More options',
    ),
    "a grid's poster": NfPosterCard(
      key: key,
      width: 214,
      artwork: artwork,
      title: 'Low Orbit',
      autofocus: autofocus,
      onTap: () {},
      onOptions: menu,
      moreLabel: 'More options',
    ),
    'wide': NfWideCard(
      key: key,
      artwork: artwork,
      title: 'Low Orbit',
      autofocus: autofocus,
      onTap: () {},
      onOptions: menu,
      moreLabel: 'More options',
    ),
    if (!autofocus)
      'source': NfSourceCard(
        key: key,
        title: 'Low Orbit',
        source: 'Nimbus',
        posterUrl: null,
        onTap: () {},
        onOptions: menu,
        moreLabel: 'More options',
      ),
  };
}

/// How far the disc of the ⋯ lies in from the end and the top of the art as it
/// is drawn, to a tenth of a dp.
(double, double) _insets(WidgetTester tester, TextDirection direction) {
  final art = tester.getRect(find.byKey(_art));
  final disc = tester.getRect(_disc);
  double tenth(double dp) => (dp * 10).roundToDouble() / 10;
  return (
    tenth(
      direction == TextDirection.ltr
          ? art.right - disc.right
          : disc.left - art.left,
    ),
    tenth(disc.top - art.top),
  );
}

void main() {
  testWidgets('on the art its disc is 6 dp in from the top and the end of the '
      'art as it stands under the pointer, and lies there from its first '
      'frame', (tester) async {
    for (final preset in [
      FormFactorPreset.desktop,
      FormFactorPreset.tabletPortrait,
      FormFactorPreset.phonePortrait,
    ]) {
      for (final direction in TextDirection.values) {
        for (final MapEntry(key: name, value: card) in _onArt().entries) {
          final why = '${preset.name} ${direction.name}, $name';
          await pumpKit(
            tester,
            _page(card),
            preset: preset,
            direction: direction,
          );
          await hover(tester, _card);
          final first = tester.getRect(_disc);
          final art = tester.getRect(find.byKey(_art));
          await tester.pumpAndSettle();
          expect(
            tester.getRect(find.byKey(_art)).width,
            greaterThan(art.width),
            reason: '$why: the art has grown',
          );
          expect(tester.getRect(_disc), first, reason: '$why: it is still');
          expect(_insets(tester, direction), (6.0, 6.0), reason: why);
          await hover(tester, find.byKey(_away));
          await tester.pumpAndSettle();
        }
      }
    }
  });

  testWidgets('where the art does not grow, by keyboard focus and under Reduce '
      'Motion, it is 6 dp in from the art at rest', (tester) async {
    for (final direction in TextDirection.values) {
      for (final MapEntry(key: name, value: card) in _onArt(
        autofocus: true,
      ).entries) {
        final why = '${direction.name}, $name';
        await pumpKit(
          tester,
          _page(card),
          preset: FormFactorPreset.desktop,
          direction: direction,
        );
        await press(tester, 'R');
        expect(ringVisible(tester, _card), isTrue, reason: why);
        expect(_insets(tester, direction), (6.0, 6.0), reason: '$why, focus');
        // A pointer that comes then grows the art, and it goes to its corner.
        await hover(tester, _card);
        await tester.pumpAndSettle();
        expect(_insets(tester, direction), (6.0, 6.0), reason: '$why, both');
        await hover(tester, find.byKey(_away));
        await tester.pumpAndSettle();
        expect(_insets(tester, direction), (6.0, 6.0), reason: '$why, focus');
      }
      for (final MapEntry(key: name, value: card) in _onArt().entries) {
        await pumpKit(
          tester,
          _page(card),
          preset: FormFactorPreset.desktop,
          direction: direction,
          reduceMotion: true,
        );
        await hover(tester, _card);
        await tester.pumpAndSettle();
        expect(_insets(tester, direction), (
          6.0,
          6.0,
        ), reason: '${direction.name}, $name, Reduce Motion');
        await hover(tester, find.byKey(_away));
      }
    }
  });

  testWidgets('a press that began on it keeps it where it is while the '
      'pointer leaves the card', (tester) async {
    await pumpKit(
      tester,
      _page(_onArt()['poster']!),
      preset: FormFactorPreset.desktop,
    );
    await hover(tester, _card);
    await tester.pumpAndSettle();
    final disc = tester.getRect(_disc);
    final mouse = await tester.startGesture(
      disc.center,
      kind: PointerDeviceKind.mouse,
    );
    await tester.pump();
    await mouse.moveTo(tester.getCenter(find.byKey(_away)));
    await tester.pumpAndSettle();
    expect(tester.getRect(find.byKey(_art)).width, 176, reason: 'at rest');
    expect(tester.getRect(_disc), disc);
    await mouse.up();
    await tester.pump();
    expect(_disc, findsNothing);
  });

  testWidgets('on the art its target reaches past the art, and takes nothing '
      'of the next card', (tester) async {
    for (final direction in TextDirection.values) {
      final heard = <String>[];
      await pumpKit(
        tester,
        _page(
          SizedBox(
            width: 800,
            child: NfRail(
              id: 'row',
              title: 'Trending movies',
              itemCount: 4,
              art: NfRailArt.poster,
              itemBuilder: (_, i) => NfPosterCard(
                key: ValueKey<int>(i),
                artwork: const ColoredBox(color: Color(0xFF223344)),
                title: 'Low Orbit $i',
                order: i,
                onTap: () => heard.add('open $i'),
                onOptions: (_) => heard.add('menu $i'),
                moreLabel: 'More options',
              ),
            ),
          ),
        ),
        preset: FormFactorPreset.desktop,
        direction: direction,
      );
      final first = find.byKey(const ValueKey<int>(0));
      final next = tester.getRect(find.byKey(const ValueKey<int>(1)));
      final card = tester.getRect(first);
      await hover(tester, first);
      await tester.pumpAndSettle();
      final ltr = direction == TextDirection.ltr;
      final target = tester.getRect(find.byKey(_more));
      expect(
        [target.width, target.height],
        [moreOrLessEquals(48), moreOrLessEquals(48)],
        reason: direction.name,
      );
      expect(target.overlaps(next), isFalse, reason: direction.name);
      for (final at in [
        // The card's very corner, and the target's inner one.
        ltr
            ? card.topRight + const Offset(-1, 1)
            : card.topLeft + const Offset(1, 1),
        ltr
            ? target.bottomLeft + const Offset(1, -1)
            : target.bottomRight - const Offset(1, 1),
      ]) {
        await tester.tapAt(at, kind: PointerDeviceKind.mouse);
        await tester.pump();
      }
      await tester.tapAt(
        ltr
            ? next.topLeft + const Offset(1, 20)
            : next.topRight + const Offset(-1, 20),
        kind: PointerDeviceKind.mouse,
      );
      await tester.pump();
      expect(heard, ['menu 0', 'menu 0', 'open 1'], reason: direction.name);
      await hover(tester, find.byKey(_away));
    }
  });

  testWidgets("the glyph's end is on the art's end, in the middle of the "
      "title's first line, and the title ends 4 dp before it; the line under is "
      'as wide as the art', (tester) async {
    for (final preset in [
      FormFactorPreset.phonePortrait,
      FormFactorPreset.tabletPortrait,
    ]) {
      for (final wide in [true, false]) {
        for (final scale in [1.0, 2.0]) {
          for (final direction in TextDirection.values) {
            for (final title in ['Tide', _long]) {
              final why =
                  '${preset.name} ×$scale ${direction.name}, '
                  '${wide ? 'wide' : 'poster'}, $title';
              await pumpKit(
                tester,
                _page(_made(wide: wide, title: title, subtitle: _long * 2)),
                preset: preset,
                direction: direction,
                textScale: scale,
              );
              expect(tester.takeException(), isNull, reason: why);
              final art = tester.getRect(find.byKey(_art));
              final glyph = tester.getRect(_glyph());
              final words = tester.getRect(find.text(title));
              final second = tester.getRect(find.text(_long * 2));
              final ltr = direction == TextDirection.ltr;
              final lines = title == _long ? 2 : 1;
              expect(
                [
                  ltr ? glyph.right : glyph.left,
                  glyph.size,
                  (glyph.center.dy - words.top - words.height / lines / 2)
                      .abs(),
                  ltr ? glyph.left - words.right : words.left - glyph.right,
                  second.width,
                ],
                [
                  ltr ? art.right : art.left,
                  const Size.square(16),
                  lessThanOrEqualTo(.5),
                  title == _long ? 4 : greaterThanOrEqualTo(4),
                  art.width,
                ],
                reason: why,
              );
              expect(find.byType(NfIconButton), findsNothing, reason: why);
            }
          }
        }
      }
    }
  });

  testWidgets("its target is 48 dp each way in the card's box, the glyph "
      "about the middle of its height, off the art where the captions are high "
      'enough; the rest of the card opens the title', (tester) async {
    for (final (preset, width) in [
      (FormFactorPreset.phonePortrait, 320.0),
      (FormFactorPreset.phonePortrait, 390.0),
      (FormFactorPreset.tabletPortrait, 834.0),
    ]) {
      // A film whose length isn't known has no second line.
      for (final (wide, subtitle) in [
        (true, 'S1 E4 · The Lighthouse'),
        (true, null),
        (false, '2024'),
      ]) {
        for (final scale in [1.0, 2.0]) {
          for (final direction in TextDirection.values) {
            final why =
                '${preset.name} $width ×$scale ${direction.name}, '
                '${wide ? 'wide' : 'poster'}, $subtitle';
            final heard = <(String, Offset?)>[];
            await pumpKit(
              tester,
              _page(_made(wide: wide, subtitle: subtitle, heard: heard)),
              preset: preset,
              direction: direction,
              textScale: scale,
            );
            tester.view.physicalSize =
                Size(width, 844) * preset.devicePixelRatio;
            await tester.pump();
            final target = tester.getRect(find.byKey(_more));
            final card = tester.getRect(_card);
            final art = tester.getRect(find.byKey(_art));
            final glyph = tester.getRect(_glyph());
            expect(target.size, const Size.square(48), reason: why);
            expect(card.intersect(target), target, reason: '$why: in the box');
            expect(
              target.top - art.bottom,
              scale == 1 ? greaterThanOrEqualTo(-8) : greaterThanOrEqualTo(0),
              reason: '$why: off the art',
            );
            expect(
              (target.center.dy - glyph.center.dy).abs(),
              // It would rather leave the art than have the glyph in its very
              // middle.
              lessThanOrEqualTo(4),
              reason: '$why: the glyph in the middle',
            );

            Future<String?> hit(Offset at) async {
              heard.clear();
              await tester.tapAt(at);
              await tester.pump();
              return heard.singleOrNull?.$1;
            }

            final ltr = direction == TextDirection.ltr;
            final inner = target.deflate(1);
            for (final at in [
              inner.topLeft,
              inner.topRight,
              inner.bottomLeft,
              inner.bottomRight - const Offset(0, 1),
              glyph.center,
            ]) {
              expect(await hit(at), 'menu card', reason: '$why at $at');
            }
            final before = ltr ? target.left - 1 : target.right + 1;
            for (final at in [
              Offset(before, target.top + 1),
              Offset(before, glyph.center.dy),
              target.topCenter - const Offset(0, 1),
              art.center,
            ]) {
              expect(await hit(at), 'open card', reason: '$why at $at');
            }
          }
        }
      }
    }
  });

  testWidgets('in a row its target takes nothing of the next card', (
    tester,
  ) async {
    final heard = <(String, Offset?)>[];
    for (final direction in TextDirection.values) {
      await pumpKit(
        tester,
        Align(
          alignment: AlignmentDirectional.topStart,
          child: NfRail(
            id: 'row',
            title: 'Continue watching',
            itemCount: 4,
            art: NfRailArt.continueWatching,
            itemBuilder: (_, i) =>
                _made(key: ValueKey<int>(i), id: '$i', heard: heard),
          ),
        ),
        direction: direction,
      );
      final first = tester.getRect(find.byKey(const ValueKey<int>(0)));
      final next = tester.getRect(find.byKey(const ValueKey<int>(1)));
      final glyph = tester.getRect(_glyph(find.byKey(const ValueKey<int>(0))));
      final ltr = direction == TextDirection.ltr;
      heard.clear();
      for (final x in [
        ltr ? first.right - 1 : first.left + 1,
        ltr ? next.left + 1 : next.right - 1,
      ]) {
        await tester.tapAt(Offset(x, glyph.center.dy));
        await tester.pump();
      }
      expect(
        [for (final (what, _) in heard) what],
        ['menu 0', 'open 1'],
        reason: direction.name,
      );
    }
  });

  testWidgets('on a desktop it comes with a pointer over the card and with '
      'keyboard focus, and moves nothing', (tester) async {
    await pumpKit(
      tester,
      _page(_made(title: _long)),
      preset: FormFactorPreset.desktop,
    );
    final title = tester.getRect(find.text(_long));
    final card = tester.getRect(_card);
    expect(find.byKey(_more), findsNothing, reason: 'at rest');
    await hover(tester, _card);
    expect(_glyph(), findsOneWidget, reason: 'a pointer over the card');
    expect(find.byType(NfIconButton), findsNothing, reason: 'none on the art');
    expect(
      [tester.getRect(find.text(_long)), tester.getRect(_card)],
      [title, card],
    );
    await hover(tester, find.byKey(_away));
    expect(find.byKey(_more), findsNothing, reason: 'the pointer has left');

    await pumpKit(
      tester,
      _page(_made(title: _long, autofocus: true)),
      preset: FormFactorPreset.desktop,
    );
    await press(tester, 'R');
    expect(ringVisible(tester, _card), isTrue);
    expect(_glyph(), findsOneWidget, reason: 'keyboard focus');
    expect(tester.getRect(find.text(_long)), title);
  });

  testWidgets("a TV's card has none, its title is as wide as the art, and OK "
      'held opens the options', (tester) async {
    final heard = <(String, Offset?)>[];
    await pumpKit(
      tester,
      _page(_made(title: _long, autofocus: true, heard: heard)),
      preset: FormFactorPreset.tv,
    );
    await press(tester, 'R');
    expect(find.byKey(_more), findsNothing);
    expect(
      tester.getSize(find.text(_long)).width,
      tester.getSize(find.byKey(_art)).width,
    );
    await hold(tester, 'O', repeats: 12);
    expect(heard.map((asked) => asked.$1), ['menu card']);
  });

  testWidgets("a tap opens the options at the bottom-start corner of the "
      "glyph's disc, a long press and a right click where the pointer is", (
    tester,
  ) async {
    for (final direction in TextDirection.values) {
      final heard = <(String, Offset?)>[];
      await pumpKit(tester, _page(_made(heard: heard)), direction: direction);
      final glyph = tester.getRect(_glyph());
      // A disc 32 dp across round the glyph.
      final disc = glyph.inflate(8);
      await tester.tapAt(glyph.center);
      await tester.pump();
      await tester.longPressAt(glyph.center + const Offset(1, 2));
      await tester.pump();
      await tester.tapAt(
        glyph.center + const Offset(2, 1),
        buttons: kSecondaryMouseButton,
        kind: PointerDeviceKind.mouse,
      );
      await tester.pump();
      expect(
        [for (final (what, _) in heard) what],
        ['menu card', 'menu card', 'menu card'],
        reason: direction.name,
      );
      final corner = direction == TextDirection.ltr
          ? disc.bottomLeft
          : disc.bottomRight;
      expect(
        [for (final (_, at) in heard) at],
        [
          offsetMoreOrLessEquals(corner, epsilon: .01),
          glyph.center + const Offset(1, 2),
          glyph.center + const Offset(2, 1),
        ],
        reason: direction.name,
      );
      // Nothing is left on the screen of either.
      await tester.pumpAndSettle();
      expect(find.text('More options'), findsNothing, reason: 'no tooltip');
    }
  });

  testWidgets('a screen reader hears it after its card, by its name and the '
      "title, a target of 48 dp; it is no stop of the keyboard's", (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    for (final direction in TextDirection.values) {
      await pumpKit(
        tester,
        Semantics(
          container: true,
          textDirection: direction,
          child: _page(
            Row(
              mainAxisSize: MainAxisSize.min,
              spacing: 12,
              children: [
                _made(wide: false, title: 'Tide'),
                _made(
                  wide: false,
                  title: 'Ember',
                  key: const ValueKey<String>('second'),
                ),
              ],
            ),
          ),
        ),
        direction: direction,
      );
      // An English title goes its own way there, and the line under it the
      // page's: Flutter sets that line apart by two marks, which nobody hears.
      final line = switch (direction) {
        TextDirection.rtl => '\u202BS1 E4 · The Lighthouse\u202C',
        TextDirection.ltr => 'S1 E4 · The Lighthouse',
      };
      expect(
        [
          for (final node in tester.semantics.simulatedAccessibilityTraversal())
            node.label.split('\n').take(2).join(', '),
        ],
        [
          'Tide, $line',
          'More options, Tide',
          'Ember, $line',
          'More options, Ember',
        ],
        reason: direction.name,
      );
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    }
    final node = tester
        .widgetList<Focus>(_in(find.byKey(_more).first, find.byType(Focus)))
        .map((focus) => focus.focusNode?.canRequestFocus ?? false);
    expect(node, everyElement(isFalse));
    handle.dispose();
  });

  test('it needs a name', () {
    expect(
      () => NfWideCard(
        artwork: const SizedBox(),
        title: 'Glass Harbor',
        onOptions: (_) {},
        moreBesideTitle: true,
      ),
      throwsAssertionError,
    );
  });

  kitGolden(
    'nf_card_more_beside',
    () => const _Specimen(),
    presets: [
      FormFactorPreset.phonePortrait,
      FormFactorPreset.tabletPortrait,
      FormFactorPreset.desktop,
    ],
  ); // a Continue watching card, one with a title that is cut, and a poster
}

/// Two Continue watching cards and a synced poster; the first has focus, so a
/// desktop shows its ⋯ and a phone every card's.
class _Specimen extends StatelessWidget {
  const _Specimen();

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(12),
    child: Wrap(
      spacing: 12,
      runSpacing: 16,
      children: [
        _made(autofocus: true),
        _made(
          title: _long,
          subtitle: _long,
          key: const ValueKey<String>('long'),
        ),
        _made(
          wide: false,
          title: 'Iron Choir',
          subtitle: '62% watched',
          key: const ValueKey<String>('poster'),
        ),
      ],
    ),
  );
}
