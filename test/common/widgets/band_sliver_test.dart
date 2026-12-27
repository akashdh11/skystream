// Plan 3S, decisions 1 and 11: the sliver of one box whose end lies over the
// next sliver, how far a page's rows start over its hero, and the box that
// stays at the page's top.
import 'package:flutter/rendering.dart' show RenderSliver, SliverGeometry;
import 'package:flutter/semantics.dart' show SemanticsNode;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show MaterialApp, Theme;
import 'package:nightfall/nightfall.dart'
    show DeviceClass, NfButton, NfContext, NfOverArt, NfTheme;
import 'package:skystream/common/widgets/band_sliver.dart';

/// The view, the box and what comes after it.
const double _view = 600;
const double _box = 200;
const double _rest = 1000;

const Key _after = ValueKey<String>('after');

/// Pumps the box, [overlap] of it over what comes after and the last [free] of
/// it taking no hits, with a button at the box's very end, 20 high and as wide
/// as half the view. Gives what was hit.
Future<List<String>> _pump(
  WidgetTester tester, {
  required double overlap,
  double free = 0,
  double box = _box,
}) async {
  final hits = <String>[];
  await tester.pumpWidget(
    Directionality(
      textDirection: TextDirection.ltr,
      child: Align(
        alignment: Alignment.topLeft,
        child: SizedBox(
          width: 400,
          height: _view,
          child: CustomScrollView(
            slivers: [
              BandSliver(
                overlap: overlap,
                free: free,
                child: SizedBox(
                  height: box,
                  child: Align(
                    alignment: Alignment.bottomLeft,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => hits.add('box'),
                      child: SizedBox(width: 200, height: box == 0 ? 0 : 20),
                    ),
                  ),
                ),
              ),
              SliverToBoxAdapter(
                child: GestureDetector(
                  key: _after,
                  behavior: HitTestBehavior.opaque,
                  onTap: () => hits.add('after'),
                  child: const SizedBox(height: _rest),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
  return hits;
}

/// The sliver's geometry, as laid out last, wherever the page lies.
SliverGeometry _geometry(WidgetTester tester) => tester
    .renderObject<RenderSliver>(find.byType(BandSliver, skipOffstage: false))
    .geometry!;

ScrollPosition _position(WidgetTester tester) =>
    tester.state<ScrollableState>(find.byType(Scrollable)).position;

double _top(WidgetTester tester) => tester.getTopLeft(find.byKey(_after)).dy;

/// The box that stays, what it lies on, how high it is and how far the page
/// scrolls until it has its colour.
const Color _ground = Color(0xFF102030);
const double _row = 60;
const double _fade = 40;

const Key _stays = ValueKey<String>('stays');

/// A box far down what comes after the one that stays, [_mark] from its start.
const Key _marked = ValueKey<String>('mark');
const double _mark = 420;

/// Pumps the box that stays over what comes after it, with a button 100 wide
/// at its start; a [bare] one has no ground. Gives what was hit.
Future<List<String>> _pumpPinned(
  WidgetTester tester, {
  bool bare = false,
}) async {
  final hits = <String>[];
  final box = SizedBox(
    key: _stays,
    height: _row,
    child: Align(
      alignment: Alignment.topLeft,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => hits.add('box'),
        child: Semantics(
          label: 'stays',
          button: true,
          child: const SizedBox(width: 100, height: _row),
        ),
      ),
    ),
  );
  await tester.pumpWidget(
    Directionality(
      textDirection: TextDirection.ltr,
      child: Align(
        alignment: Alignment.topLeft,
        child: SizedBox(
          width: 400,
          height: _view,
          child: CustomScrollView(
            physics: const BouncingScrollPhysics(),
            slivers: [
              if (bare)
                PinnedBandSliver.bare(child: box)
              else
                PinnedBandSliver(color: _ground, fade: _fade, child: box),
              SliverToBoxAdapter(
                child: GestureDetector(
                  key: _after,
                  behavior: HitTestBehavior.opaque,
                  onTap: () => hits.add('after'),
                  child: SizedBox(
                    height: _rest,
                    child: Stack(
                      children: [
                        Positioned(
                          top: _mark,
                          left: 0,
                          child: Semantics(
                            label: 'mark',
                            child: const SizedBox(
                              key: _marked,
                              width: 100,
                              height: 20,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
  return hits;
}

void main() {
  testWidgets('the next sliver starts the overlap before the box ends, and '
      'the page is that much shorter', (tester) async {
    await _pump(tester, overlap: 32);
    expect(_top(tester), _box - 32);
    expect(_position(tester).maxScrollExtent, _box - 32 + _rest - _view);
    expect(_geometry(tester).paintExtent, _box);
  });

  testWidgets('with none it takes its whole room, and with one longer than '
      'the box none at all', (tester) async {
    await _pump(tester, overlap: 0);
    expect(_top(tester), _box);
    // A change lays it out again.
    await _pump(tester, overlap: double.infinity);
    expect(_top(tester), 0);
    expect(_position(tester).maxScrollExtent, _rest - _view);
    await _pump(tester, overlap: 32, box: 0);
    expect(_top(tester), 0);
  });

  testWidgets("where the two lie over each other the box's own controls are "
      'hit first, and what lies under it beside them', (tester) async {
    final hits = await _pump(tester, overlap: 32);
    await tester.tapAt(const Offset(100, _box - 10));
    await tester.tapAt(const Offset(300, _box - 10));
    expect(hits, ['box', 'after']);
  });

  testWidgets('its last part, where it is free, takes no hits, at rest and '
      'scrolled: they go to what lies under it', (tester) async {
    final hits = await _pump(tester, overlap: 32, free: 12);
    await tester.tapAt(const Offset(100, _box - 13));
    await tester.tapAt(const Offset(100, _box - 11));
    expect(hits, ['box', 'after']);
    hits.clear();
    _position(tester).jumpTo(150);
    await tester.pump();
    await tester.tapAt(const Offset(100, _box - 150 - 13));
    await tester.tapAt(const Offset(100, _box - 150 - 11));
    expect(hits, ['box', 'after']);
    // A change is read at the next tap.
    final again = await _pump(tester, overlap: 32);
    await tester.tapAt(const Offset(100, _box - 150 - 11));
    expect(again, ['box']);
  });

  testWidgets('scrolled past the room it takes, its end still shows over the '
      'next sliver, and still takes its hits', (tester) async {
    final hits = await _pump(tester, overlap: 32);
    _position(tester).jumpTo(_box - 25);
    await tester.pump();
    expect(_top(tester), -7);
    expect(_geometry(tester).paintExtent, 25);
    expect(_geometry(tester).layoutExtent, 0);
    await tester.tapAt(const Offset(100, 15));
    await tester.tapAt(const Offset(100, 30));
    expect(hits, ['box', 'after']);
    _position(tester).jumpTo(_box);
    await tester.pump();
    expect(_geometry(tester).visible, isFalse);
  });

  testWidgets('the box that stays takes no room, and lies at the top wherever '
      'the page is, pulled down past its top too', (tester) async {
    await _pumpPinned(tester);
    final box = find.byKey(_stays);
    expect(_top(tester), 0);
    expect(_position(tester).maxScrollExtent, _rest - _view);
    for (final offset in const [0.0, 10.0, 400.0, -50.0]) {
      _position(tester).jumpTo(offset);
      await tester.pump();
      expect(_top(tester), -offset, reason: 'the page at $offset');
      expect(
        tester.getRect(box),
        const Rect.fromLTWH(0, 0, 400, _row),
        reason: 'the box, the page at $offset',
      );
    }
    await tester.pumpAndSettle();
  });

  testWidgets('it draws no ground at the top, some of its colour on the way, '
      'and the whole of it from its fade on; until then what lies under it is '
      'hit beside its controls, and then nothing is', (tester) async {
    final hits = await _pumpPinned(tester);
    final band = find.byType(PinnedBandSliver);
    expect(band, isNot(paints..rect()));
    await tester.tapAt(const Offset(50, 30));
    await tester.tapAt(const Offset(300, 30));
    expect(hits, ['box', 'after']);

    _position(tester).jumpTo(_fade / 2);
    await tester.pump();
    expect(band, paints..rect(color: _ground.withValues(alpha: 0.5)));
    await tester.tapAt(const Offset(300, 30));
    expect(hits, ['box', 'after', 'after']);

    for (final offset in const [_fade, 300.0]) {
      _position(tester).jumpTo(offset);
      await tester.pump();
      hits.clear();
      expect(
        band,
        paints
          ..rect(rect: const Rect.fromLTWH(0, 0, 400, _row), color: _ground),
        reason: 'the page at $offset',
      );
      await tester.tapAt(const Offset(50, 30));
      await tester.tapAt(const Offset(300, 30));
      await tester.tapAt(const Offset(300, _row + 10));
      expect(hits, ['box', 'after'], reason: 'the page at $offset');
    }
  });

  testWidgets("over a picture its controls stand on a see-through black at the "
      'top, go over to their own look as its colour comes, and have it once that '
      'is whole', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: NfTheme.build(device: DeviceClass.phone),
        home: CustomScrollView(
          slivers: [
            PinnedBandSliver(
              color: _ground,
              fade: _fade,
              overArt: true,
              child: Align(
                alignment: Alignment.topLeft,
                child: NfButton(label: 'Refresh', onPressed: () {}),
              ),
            ),
            const SliverToBoxAdapter(child: SizedBox(height: 3000)),
          ],
        ),
      ),
    );
    Color fill() =>
        (tester
                    .widget<DecoratedBox>(
                      find.descendant(
                        of: find.byType(NfButton),
                        matching: find.byKey(
                          const ValueKey<String>('nf.surface'),
                        ),
                      ),
                    )
                    .decoration
                as BoxDecoration)
            .color!;
    final own = tester.element(find.byType(NfButton)).nf.colors.surface4;
    expect(fill(), NfOverArt.control);
    _position(tester).jumpTo(_fade / 2);
    await tester.pump();
    expect(fill(), Color.lerp(NfOverArt.control, own, .5));
    for (final offset in const [_fade, 300.0]) {
      _position(tester).jumpTo(offset);
      await tester.pump();
      expect(fill(), own, reason: 'the page at $offset');
    }
    _position(tester).jumpTo(0);
    await tester.pump();
    expect(fill(), NfOverArt.control);
  });

  testWidgets('what is brought into view comes to rest clear of it, and a '
      'screen reader keeps it out of what scrolls', (tester) async {
    final semantics = tester.ensureSemantics();
    await _pumpPinned(tester);
    _position(tester).jumpTo(_rest - _view);
    await tester.pump();
    expect(tester.getTopLeft(find.byKey(_marked)).dy, _mark - (_rest - _view));
    // To the top of the view, which the box covers.
    await Scrollable.ensureVisible(tester.element(find.byKey(_marked)));
    await tester.pump();
    expect(tester.getTopLeft(find.byKey(_marked)).dy, _row);

    /// Whether [node] lies in something that scrolls.
    bool scrolls(SemanticsNode node) {
      for (SemanticsNode? up = node; up != null; up = up.parent) {
        if (up.scrollPosition != null) return true;
      }
      return false;
    }

    expect(scrolls(tester.getSemantics(find.bySemanticsLabel('stays'))), false);
    expect(scrolls(tester.getSemantics(find.bySemanticsLabel('mark'))), true);
    semantics.dispose();
  });

  testWidgets('one with no ground draws none and lets everything beside its '
      'controls be hit, wherever the page is; what is brought into view comes to '
      'rest under it', (tester) async {
    final hits = await _pumpPinned(tester, bare: true);
    final band = find.byType(PinnedBandSliver);
    for (final offset in const [0.0, _fade, 300.0]) {
      _position(tester).jumpTo(offset);
      await tester.pump();
      hits.clear();
      expect(band, isNot(paints..rect()), reason: '$offset');
      expect(
        tester.getRect(find.byKey(_stays)),
        const Rect.fromLTWH(0, 0, 400, _row),
        reason: '$offset',
      );
      await tester.tapAt(const Offset(50, 30));
      await tester.tapAt(const Offset(300, 30));
      expect(hits, ['box', 'after'], reason: '$offset');
    }
    _position(tester).jumpTo(_rest - _view);
    await tester.pump();
    await Scrollable.ensureVisible(tester.element(find.byKey(_marked)));
    await tester.pump();
    expect(tester.getTopLeft(find.byKey(_marked)).dy, _row);
  });

  testWidgets("a page's rows start over the hero's foot by the gap above the "
      'first of them, and on a TV under the whole hero', (tester) async {
    final feet = <DeviceClass, double>{};
    for (final device in DeviceClass.values) {
      await tester.pumpWidget(
        Theme(
          data: NfTheme.build(device: device),
          child: Builder(
            builder: (context) {
              feet[device] = heroFootOf(context);
              return const SizedBox();
            },
          ),
        ),
      );
    }
    expect(feet, {
      DeviceClass.phone: 20,
      DeviceClass.tablet: 24,
      DeviceClass.desktop: 28,
      DeviceClass.tv: 0,
    });
  });
}
