// The page's own pill (the owner, 27 December 2026): it matches the navigation
// pill beside it, gives way in a small room, and says what isn't there to read.

import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nightfall/nightfall.dart'
    show
        FocusGroup,
        FocusGroupKind,
        NfCountBadge,
        NfIcons,
        NfNavItem,
        NfPagePill,
        NfPillAction,
        NfPillPicker,
        NfSpinner,
        NfTopPill,
        NfTopPillStyle;
import 'package:nightfall/src/kit/interaction/nf_interactive.dart'
    show NfInteractive;
import 'package:nightfall/src/kit/nav/nf_nav_pill.dart' show NfPillSurface;
import 'package:sky_test/sky_test.dart';

import '../../support/ink.dart';
import '../../support/kit_harness.dart';

const _nav = [
  NfNavItem(id: 'home', icon: NfIcons.home, label: 'Home'),
  NfNavItem(id: 'explore', icon: NfIcons.explore, label: 'Explore'),
];
const _navSearch = NfNavItem(
  id: 'search',
  icon: NfIcons.search,
  label: 'Search',
);

/// What was pressed, last first.
final _pressed = <String>[];

NfPillAction _search() => NfPillAction(
  icon: NfIcons.search,
  label: 'Search',
  stopId: 'search',
  onPressed: () => _pressed.add('search'),
);

NfPillAction _refresh({bool busy = false}) => NfPillAction(
  icon: NfIcons.refresh,
  label: 'Refresh',
  stopId: 'refresh',
  busy: busy,
  onPressed: () => _pressed.add('refresh'),
);

NfPillAction _filters({int? count}) => NfPillAction(
  icon: NfIcons.filter,
  label: 'Filters',
  count: count,
  semanticLabel: count == null ? null : 'Filters, $count active',
  stopId: 'filters',
  onPressed: () => _pressed.add('filters'),
);

NfPillPicker _source({String label = 'Movies & Shows', bool leads = true}) =>
    NfPillPicker(
      label: label,
      icon: NfIcons.film,
      leads: leads,
      semanticLabel: 'Source: $label',
      stopId: 'source',
      onPressed: (_) => _pressed.add('source'),
    );

/// The picker of a provider called [label], whose search is the action before it.
NfPillPicker _home(String label) => NfPillPicker(
  label: label,
  icon: NfIcons.puzzle,
  stopId: 'source',
  onPressed: (_) => _pressed.add('source'),
);

/// The styles of a page's pill, each on a device that has it.
const _styles = [
  (NfTopPillStyle.icon, FormFactorPreset.tabletLandscape),
  (NfTopPillStyle.icon, FormFactorPreset.desktop),
  (NfTopPillStyle.labelled, FormFactorPreset.desktop),
  (NfTopPillStyle.landscape, FormFactorPreset.phoneLandscape),
];

Finder _face(String id) => find.byKey(ValueKey('nf.face.$id'));

/// The face of the control [id] that lights up under a pointer or a finger: what its ink
/// fills, and what its ring goes round. It may reach out of the control's own box.
Rect _litOf(WidgetTester tester, String id, TextDirection direction) {
  final control = find.byWidgetPredicate(
    (widget) => widget is NfInteractive && widget.stopId == id,
  );
  Rect of(ShapeBorder shape, Rect box) => shape
      .getOuterPath(Offset.zero & box.size, textDirection: direction)
      .getBounds()
      .shift(box.topLeft);
  final NfInteractive(:shape, :inkShape) = tester.widget(control);
  final ring = of(shape, tester.getRect(control));
  final ink = of(
    inkShape ?? shape,
    tester.getRect(
      find.descendant(of: control, matching: find.byType(InkWell)),
    ),
  );
  expect(ink.left, closeTo(ring.left, .01), reason: '$id, $direction');
  expect(ink.right, closeTo(ring.right, .01), reason: '$id, $direction');
  return ring;
}

final Finder _pagePill = find.byType(NfPagePill);
final Finder _surface = find.descendant(
  of: _pagePill,
  matching: find.byKey(const ValueKey('nf.pill')),
);

Widget _pill({
  List<NfPillAction>? actions,
  NfPillPicker? picker,
  double most = 1000,
  NfTopPillStyle style = NfTopPillStyle.icon,
  bool pickerFirst = false,
}) => Center(
  child: FocusGroup(
    id: 'page',
    kind: FocusGroupKind.band,
    child: NfPagePill(
      actions: actions ?? [_search(), _filters()],
      picker: picker ?? _source(),
      most: most,
      style: style,
      pickerFirst: pickerFirst,
    ),
  ),
);

void main() {
  setUp(_pressed.clear);

  testWidgets('it matches the navigation pill of its style: the same surface, '
      'line and height, and with its signs alone the inner air and items as '
      'high as the other\'s', (tester) async {
    for (final (style, preset) in const [
      (NfTopPillStyle.icon, FormFactorPreset.tabletLandscape),
      (NfTopPillStyle.icon, FormFactorPreset.desktop),
      (NfTopPillStyle.labelled, FormFactorPreset.desktop),
      (NfTopPillStyle.landscape, FormFactorPreset.phoneLandscape),
    ]) {
      final reason = '${style.name} · ${preset.name}';
      await pumpKit(
        tester,
        Column(
          children: [
            NfTopPill(
              items: _nav,
              currentId: 'home',
              onSelect: (_) {},
              search: _navSearch,
              style: style,
            ),
            _pill(style: style, most: 172),
          ],
        ),
        preset: preset,
      );
      final nav = find.descendant(
        of: find.byType(NfTopPill),
        matching: find.byKey(const ValueKey('nf.pill')),
      );
      final page = tester.getRect(_surface);
      expect(
        tester.widget<DecoratedBox>(_surface).decoration,
        tester.widget<DecoratedBox>(nav).decoration,
        reason: reason,
      );
      expect(page.height, tester.getSize(nav).height, reason: reason);
      // Nothing but its surface has a ground.
      expect(
        find.descendant(
          of: find.descendant(
            of: _pagePill,
            matching: find.byType(NfInteractive),
          ),
          matching: find.byWidgetPredicate(
            (w) =>
                w is DecoratedBox &&
                w.decoration is BoxDecoration &&
                (w.decoration as BoxDecoration).color != null &&
                w.key == const ValueKey('nf.surface'),
          ),
        ),
        findsNothing,
        reason: reason,
      );
      final navItem = tester.getRect(_face('home'));
      final navEdge = tester.getRect(nav);
      final first = tester.getRect(_face('search').last);
      final last = tester.getRect(_face('source'));
      expect(first.height, navItem.height, reason: reason);
      expect(first.width, first.height, reason: '$reason: a square');
      for (final (name, air) in [
        ('start', first.left - page.left),
        ('end', page.right - last.right),
        ('top', first.top - page.top),
        ('foot', page.bottom - last.bottom),
      ]) {
        expect(air, navItem.left - navEdge.left, reason: '$reason: $name');
      }
    }
  });

  testWidgets('its slots lie edge to edge over the whole pill, a tap target '
      'wide on a phone and a tablet, and each press is its own', (
    tester,
  ) async {
    for (final preset in const [
      FormFactorPreset.phoneLandscape,
      FormFactorPreset.tabletLandscape,
      FormFactorPreset.desktop,
    ]) {
      for (final direction in TextDirection.values) {
        final reason = '${preset.name} ${direction.name}';
        await pumpKit(tester, _pill(), preset: preset, direction: direction);
        final pill = tester.getRect(_surface);
        final slots = [
          for (final e
              in find
                  .descendant(
                    of: _pagePill,
                    matching: find.byType(NfInteractive),
                  )
                  .evaluate())
            tester.getRect(find.byWidget(e.widget)),
        ]..sort((a, b) => a.left.compareTo(b.left));
        expect(slots.first.left, pill.left, reason: reason);
        expect(slots.last.right, closeTo(pill.right, .01), reason: reason);
        for (var i = 1; i < slots.length; i++) {
          expect(
            slots[i].left,
            closeTo(slots[i - 1].right, .01),
            reason: reason,
          );
        }
        for (final slot in slots) {
          expect(slot.height, pill.height, reason: reason);
          if (preset != FormFactorPreset.desktop) {
            expect(slot.width, greaterThanOrEqualTo(48), reason: reason);
          }
        }
        // From the start: search, filters, source.
        _pressed.clear();
        for (final slot
            in direction == TextDirection.ltr ? slots : slots.reversed) {
          await tester.tapAt(slot.topCenter + const Offset(0, 2));
        }
        expect(_pressed, ['search', 'filters', 'source'], reason: reason);
      }
    }
  });

  testWidgets('leastWidthOf is what it lays out to with its signs alone', (
    tester,
  ) async {
    for (final (style, preset) in const [
      (NfTopPillStyle.icon, FormFactorPreset.tabletLandscape),
      (NfTopPillStyle.labelled, FormFactorPreset.desktop),
      (NfTopPillStyle.landscape, FormFactorPreset.phoneLandscape),
    ]) {
      for (final textScale in [1.0, 2.0]) {
        for (final leads in [true, false]) {
          for (final count in [0, 1, 2]) {
            final reason = '${style.name} ×$textScale $leads $count';
            final actions = [_search(), _filters()].take(count).toList();
            Widget pill(double most) => _pill(
              actions: actions,
              picker: _source(leads: leads),
              style: style,
              most: most,
            );
            await pumpKit(
              tester,
              pill(1000),
              preset: preset,
              textScale: textScale,
            );
            final context = tester.element(_pagePill);
            final least = NfPagePill.leastWidthOf(
              context,
              actions: count,
              style: style,
            );
            expect(tester.takeException(), isNull, reason: reason);
            expect(
              tester.getSize(_surface).width,
              greaterThan(least),
              reason: reason,
            );
            await pumpKit(
              tester,
              pill(least),
              preset: preset,
              textScale: textScale,
            );
            expect(tester.takeException(), isNull, reason: reason);
            expect(
              tester.getSize(_surface).width,
              closeTo(least, .01),
              reason: reason,
            );
          }
        }
      }
    }
  });

  testWidgets(
    'namedWidthOf is how narrow it may be for its whole name: as large as '
    'text is set, and the least of it with the name drawn smaller',
    (tester) async {
      const name = 'Harbor Films';
      for (final (style, preset) in const [
        (NfTopPillStyle.icon, FormFactorPreset.tabletLandscape),
        (NfTopPillStyle.labelled, FormFactorPreset.desktop),
        (NfTopPillStyle.landscape, FormFactorPreset.phoneLandscape),
      ]) {
        for (final textScale in [1.0, 1.3, 2.0]) {
          for (final count in [0, 1, 2]) {
            final reason = '${style.name} ×$textScale $count';
            Future<({bool cut, double size})> at(double most) async {
              await pumpKit(
                tester,
                _pill(
                  actions: [_search(), _filters()].take(count).toList(),
                  picker: _source(label: name),
                  style: style,
                  most: most,
                ),
                preset: preset,
                textScale: textScale,
              );
              expect(tester.takeException(), isNull, reason: reason);
              final line = find.text(name);
              // Where hardly a letter would fit, its signs stand alone.
              if (line.evaluate().isEmpty) return (cut: true, size: 0.0);
              return (
                cut: tester
                    .renderObject<RenderParagraph>(
                      find.descendant(
                        of: line,
                        matching: find.byType(RichText),
                      ),
                    )
                    .didExceedMaxLines,
                // As it is painted: the line is scaled down as a whole.
                size:
                    tester.getBottomLeft(line).dy - tester.getTopLeft(line).dy,
              );
            }

            await at(1000);
            final context = tester.element(_pagePill);
            double widthOf({required bool least}) => NfPagePill.namedWidthOf(
              context,
              actions: count,
              name: name,
              style: style,
              least: least,
            );
            final whole = widthOf(least: false), least = widthOf(least: true);
            final set = await at(whole);
            expect(set.cut, isFalse, reason: reason);
            final smaller = await at(least);
            expect(smaller.cut, isFalse, reason: reason);
            if (textScale == 1) {
              expect(least, whole, reason: reason);
            } else {
              expect(least, lessThan(whole), reason: reason);
              expect(smaller.size, lessThan(set.size), reason: reason);
            }
            // Under it a letter goes.
            expect((await at(least - 2)).cut, isTrue, reason: reason);
          }
        }
      }
    },
  );

  testWidgets('in a smaller room its sign goes first, then its name is cut, '
      'then its signs stand alone; never wider than its room, and the tooltip '
      'and the screen reader have the name', (tester) async {
    final handle = tester.ensureSemantics();
    const name = 'A provider whose name is long';
    final seen = <String>[];
    late double whole;
    // Down to the least it needs with two actions (`leastWidthOf`), 158.
    for (var most = 420.0; most >= 160; most -= 5) {
      await pumpKit(
        tester,
        _pill(
          picker: _source(label: name),
          most: most,
        ),
        preset: FormFactorPreset.desktop,
      );
      expect(tester.takeException(), isNull, reason: '$most');
      final width = tester.getSize(_surface).width;
      expect(width, lessThanOrEqualTo(most + .01), reason: '$most');
      if (seen.isEmpty) whole = width;
      final sign = find.byIcon(NfIcons.film).evaluate().isNotEmpty;
      final label = find.text(name).evaluate().isNotEmpty;
      final paragraph = label
          ? tester.renderObject<RenderBox>(find.text(name)).size.width
          : 0.0;
      final full = label && paragraph >= _nameWidth(tester, name) - .01;
      final look = switch ((sign, label, full)) {
        (true, true, true) => 'whole',
        (false, true, true) => 'name',
        (false, true, false) => 'cut',
        (true, false, _) => 'signs',
        _ => 'none',
      };
      if (seen.isEmpty || seen.last != look) seen.add(look);
      if (look == 'cut') {
        expect(paragraph, greaterThanOrEqualTo(4 * 14 - .01), reason: '$most');
      }
      // The chevron never goes.
      expect(find.byIcon(NfIcons.chevronDown), findsOneWidget);
      expect(
        find.byWidgetPredicate(
          (widget) => widget is Tooltip && widget.message == name,
        ),
        look == 'cut' || look == 'signs' ? findsOneWidget : findsNothing,
        reason: '$most: $look',
      );
      expect(
        tester.getSemantics(_face('source')),
        isSemantics(label: 'Source: $name', isButton: true),
        reason: '$most: $look',
      );
    }
    expect(seen, ['whole', 'name', 'cut', 'signs']);
    expect(whole, greaterThan(300));
    handle.dispose();
  });

  testWidgets('focus stays on the picker as a window grows or shrinks past '
      'where its name is cut, though only a cut one has a tooltip', (
    tester,
  ) async {
    final most = ValueNotifier<double>(500);
    addTearDown(most.dispose);
    await pumpKit(
      tester,
      ValueListenableBuilder<double>(
        valueListenable: most,
        builder: (_, most, _) => _pill(
          picker: _source(label: 'A provider whose name is long'),
          most: most,
        ),
      ),
      preset: FormFactorPreset.desktop,
    );
    for (var i = 0; i < 5 && focusedStopId() != 'source'; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
    }
    expect(focusedStopId(), 'source');
    for (final width in [300.0, 170.0, 300.0, 500.0]) {
      most.value = width;
      await tester.pump();
      await tester.pump();
      expect(tester.getSize(_surface).width, lessThanOrEqualTo(width));
      expect(focusedStopId(), 'source', reason: '$width');
    }
  });

  testWidgets('a short name is never cut: it stands whole or goes', (
    tester,
  ) async {
    // Below 74 dp not even its two signs fit, and no page gives it less.
    for (var most = 200.0; most >= 74; most -= 2) {
      await pumpKit(
        tester,
        _pill(
          actions: const [],
          picker: _source(label: 'TV', leads: false),
          most: most,
        ),
        preset: FormFactorPreset.desktop,
      );
      final label = find.text('TV');
      if (label.evaluate().isEmpty) continue;
      expect(
        tester.renderObject<RenderBox>(label).size.width,
        greaterThanOrEqualTo(_nameWidth(tester, 'TV') - .01),
        reason: '$most',
      );
    }
  });

  testWidgets(
    'a count stands on the action\'s rim inside the pill, and is said '
    'with the action\'s name',
    (tester) async {
      final handle = tester.ensureSemantics();
      for (final style in [NfTopPillStyle.icon, NfTopPillStyle.labelled]) {
        for (final direction in TextDirection.values) {
          for (final textScale in [1.0, 2.0]) {
            await pumpKit(
              tester,
              _pill(actions: [_search(), _filters(count: 2)], style: style),
              preset: FormFactorPreset.desktop,
              direction: direction,
              textScale: textScale,
            );
            final reason = '${style.name} ${direction.name} ×$textScale';
            final badge = tester.getRect(find.byType(NfCountBadge));
            final pill = tester.getRect(_surface);
            final glyph = tester.getRect(find.byIcon(NfIcons.filter));
            expect(badge.top, greaterThanOrEqualTo(pill.top), reason: reason);
            expect(badge.center.dy, lessThan(glyph.top + 4), reason: reason);
            expect(
              (badge.center.dx - glyph.center.dx).sign,
              direction == TextDirection.ltr ? 1 : -1,
              reason: reason,
            );
            expect(
              tester.getSemantics(_face('filters')),
              isSemantics(label: 'Filters, 2 active', isButton: true),
              reason: reason,
            );
          }
        }
      }
      handle.dispose();
    },
  );

  // The owner, 29 December 2026: Refresh is the loader itself.
  testWidgets(
    'a busy action turns a spinner where its glyph stood: nothing in the pill '
    'moves, a press does nothing, and focus stays on it',
    (tester) async {
      final handle = tester.ensureSemantics();
      final busy = ValueNotifier(false);
      addTearDown(busy.dispose);
      for (final (style, preset) in _styles) {
        for (final direction in TextDirection.values) {
          final why = '${style.name}, ${preset.name}, ${direction.name}';
          _pressed.clear();
          await pumpKit(
            tester,
            ValueListenableBuilder(
              valueListenable: busy,
              builder: (_, busy, _) => _pill(
                actions: [
                  _refresh(busy: busy),
                  _search(),
                ],
                picker: _home('Nimbus'),
                style: style,
              ),
            ),
            preset: preset,
            direction: direction,
          );
          List<Rect> places() => [
            tester.getRect(_surface),
            for (final id in ['refresh', 'search', 'source'])
              tester.getRect(_face(id)),
          ];
          final before = places();
          final glyph = tester.getCenter(find.byIcon(NfIcons.refresh));
          await tester.sendKeyEvent(LogicalKeyboardKey.tab);
          await press(tester, 'O');
          expect(_pressed, ['refresh'], reason: why);
          busy.value = true;
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 100));
          expect(find.byIcon(NfIcons.refresh), findsNothing, reason: why);
          expect(tester.getCenter(find.byType(NfSpinner)), glyph, reason: why);
          expect(places(), before, reason: why);
          await press(tester, 'O');
          expectFocus('refresh');
          await tester.tap(_face('refresh'));
          await tester.pump();
          expect(_pressed, ['refresh'], reason: '$why, while it is busy');
          expect(
            tester.getSemantics(_face('refresh')),
            isSemantics(label: 'Refresh', isButton: true, isEnabled: true),
            reason: why,
          );
          busy.value = false;
          await tester.pump();
          expect(find.byType(NfSpinner), findsNothing, reason: why);
          expect(places(), before, reason: why);
          await tester.tap(_face('refresh'));
          await tester.pump();
          expect(_pressed, ['refresh', 'refresh'], reason: why);
          await tester.pumpWidget(const SizedBox());
        }
      }
      handle.dispose();
    },
  );

  testWidgets('an arrow on a page with no focus lands on its first part, or on '
      'the picker when that is first; the arrows walk it as it lies', (
    tester,
  ) async {
    for (final direction in TextDirection.values) {
      final onwards = direction == TextDirection.ltr
          ? LogicalKeyboardKey.arrowRight
          : LogicalKeyboardKey.arrowLeft;
      final back = direction == TextDirection.ltr
          ? LogicalKeyboardKey.arrowLeft
          : LogicalKeyboardKey.arrowRight;
      for (final pickerFirst in [false, true]) {
        await pumpKit(
          tester,
          _pill(pickerFirst: pickerFirst),
          preset: FormFactorPreset.desktop,
          direction: direction,
        );
        final order = ['search', 'filters', 'source'];
        // The same places either way.
        final at = [for (final id in order) tester.getCenter(_face(id)).dx];
        expect(
          at,
          orderedEquals(
            <double>[...at]..sort(
              (a, b) => direction == TextDirection.ltr
                  ? a.compareTo(b)
                  : b.compareTo(a),
            ),
          ),
        );
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
        await tester.pump();
        expect(focusedStopId(), pickerFirst ? 'source' : 'search');
        for (var i = 0; i < 3; i++) {
          await tester.sendKeyEvent(back);
        }
        final walked = [focusedStopId()];
        for (var i = 0; i < 2; i++) {
          await tester.sendKeyEvent(onwards);
          walked.add(focusedStopId());
        }
        expect(walked, order, reason: '${direction.name} $pickerFirst');
      }
    }
  });

  testWidgets(
    'its signs, its name and its chevron look even: 16 dp from one to the '
    'next on a computer, on touch as near as two targets of 48 dp let them, '
    'and as far from both its ends',
    (tester) async {
      for (final (style, preset) in _styles) {
        for (final direction in TextDirection.values) {
          for (final (what, actions, picker) in [
            ('a name', <NfPillAction>[], _home('Nimbus')),
            ('one sign', [_search()], _home('Nimbus')),
            ('two signs', [_refresh(), _search()], _home('Nimbus')),
            ('two signs', [_refresh(), _search()], _home('Harbor Films')),
            ('two signs', [_search(), _filters()], _source(leads: false)),
            ('a sign that leads', [_search(), _filters()], _source()),
          ]) {
            final why =
                '${style.name} ${preset.name} ${direction.name}: $what, '
                '${picker.label}';
            await pumpKit(
              tester,
              _pill(actions: actions, picker: picker, style: style),
              preset: preset,
              direction: direction,
            );
            expect(tester.takeException(), isNull, reason: why);
            final (:gap, :end) = await expectEven(
              tester,
              _surface,
              count: actions.length + (picker.leads ? 3 : 2),
              reason: why,
            );
            final touch = preset != FormFactorPreset.desktop;
            expect(end, closeTo(touch ? 24 : 20, 1), reason: why);
            expect(
              gap,
              touch && actions.length == 2
                  ? inInclusiveRange(19, 22)
                  : closeTo(16, 1),
              reason: why,
            );
          }
        }
      }
    },
  );

  testWidgets(
    'the slot of its last sign ends where its name starts, each press is its '
    'own, and no two layers or rings overlap',
    (tester) async {
      const name = 'Nimbus';
      for (final (style, preset) in _styles) {
        for (final direction in TextDirection.values) {
          for (final pickerFirst in [false, true]) {
            final why =
                '${style.name} ${preset.name} ${direction.name} $pickerFirst';
            final ltr = direction == TextDirection.ltr;
            await pumpKit(
              tester,
              _pill(
                actions: [_filters(), _search()],
                picker: _home(name),
                style: style,
                pickerFirst: pickerFirst,
              ),
              preset: preset,
              direction: direction,
            );
            expect(tester.takeException(), isNull, reason: why);
            final pill = tester.getRect(_surface);
            // What it is said to need is what it takes.
            expect(
              pill.width,
              closeTo(
                NfPagePill.namedWidthOf(
                  tester.element(_pagePill),
                  actions: 2,
                  name: name,
                  style: style,
                ),
                .01,
              ),
              reason: why,
            );
            Rect slotOf(String id) => tester.getRect(
              find.byWidgetPredicate(
                (w) => w is NfInteractive && w.stopId == id,
              ),
            );
            // A hair to either side of where two meet, at three heights.
            final text = tester.getRect(find.text(name));
            for (final (id, next) in [
              ('filters', 'search'),
              ('search', 'source'),
            ]) {
              final slot = slotOf(id);
              final meet = ltr ? slot.right : slot.left;
              if (next == 'source') {
                expect(
                  ltr ? text.left - meet : meet - text.right,
                  closeTo(0, .01),
                  reason: why,
                );
              }
              for (final y in [pill.top + 1, pill.center.dy, pill.bottom - 1]) {
                for (final (x, what) in [
                  (ltr ? meet - .5 : meet + .5, id),
                  (ltr ? meet + .5 : meet - .5, next),
                ]) {
                  _pressed.clear();
                  await tester.tapAt(Offset(x, y));
                  expect(_pressed, [what], reason: '$why: at $x, $y');
                }
              }
            }
            final faces = [
              for (final id in ['filters', 'search', 'source'])
                _litOf(tester, id, direction),
            ];
            for (var i = 0; i < 3; i++) {
              final face = faces[i];
              expect(pill.contains(face.topLeft), isTrue, reason: why);
              expect(pill.contains(face.bottomRight), isTrue, reason: why);
              if (i == 0) continue;
              expect(face.overlaps(faces[i - 1]), isFalse, reason: '$why: $i');
            }
            for (final (id, icon) in [
              ('filters', NfIcons.filter),
              ('search', NfIcons.search),
            ]) {
              final face = tester.getRect(_face(id));
              expect(face.width, face.height, reason: '$why: a circle');
              final glyph = tester.getCenter(find.byIcon(icon));
              expect(
                (face.center - glyph).distance,
                closeTo(0, .01),
                reason: '$why: round its sign',
              );
            }
          }
        }
      }
    },
  );

  testWidgets(
    'a name without a sign of its own gives way too: it is cut, as far from '
    'the last sign as ever, and then its signs stand alone',
    (tester) async {
      const name = 'A provider whose name is long';
      for (final (style, preset) in _styles) {
        final seen = <String>{};
        double? apart;
        for (var most = 420.0; most >= 170; most -= 5) {
          await pumpKit(
            tester,
            _pill(picker: _home(name), style: style, most: most),
            preset: preset,
          );
          final why = '${style.name} ${preset.name} $most';
          expect(tester.takeException(), isNull, reason: why);
          final width = tester.getSize(_surface).width;
          expect(width, lessThanOrEqualTo(most + .01), reason: why);
          final label = find.text(name);
          final glyph = tester.getRect(find.byIcon(NfIcons.filter));
          if (label.evaluate().isEmpty) {
            seen.add('signs');
            final least = NfPagePill.leastWidthOf(
              tester.element(_pagePill),
              actions: 2,
              style: style,
            );
            expect(width, closeTo(least, .01), reason: why);
          } else {
            final cut =
                tester.getSize(label).width < _nameWidth(tester, name) - .01;
            seen.add(cut ? 'cut' : 'whole');
            final now = tester.getRect(label).left - glyph.right;
            expect(now, closeTo(apart ??= now, .01), reason: why);
          }
        }
        expect(seen, {
          'whole',
          'cut',
          'signs',
        }, reason: '${style.name} ${preset.name}');
      }
    },
  );

  testWidgets(
    'focus stays on the picker as a sign comes before it, and goes again',
    (tester) async {
      final has = ValueNotifier<bool>(false);
      addTearDown(has.dispose);
      await pumpKit(
        tester,
        ValueListenableBuilder<bool>(
          valueListenable: has,
          builder: (_, has, _) => _pill(
            actions: [_filters(), if (has) _search()],
            picker: _home('Nimbus'),
            pickerFirst: true,
          ),
        ),
        preset: FormFactorPreset.desktop,
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pump();
      expect(focusedStopId(), 'source');
      for (final next in [true, false, true]) {
        has.value = next;
        await tester.pump();
        await tester.pump();
        expect(focusedStopId(), 'source', reason: '$next');
      }
    },
  );

  testWidgets('a pill of actions alone, and one of a picker alone', (
    tester,
  ) async {
    await pumpKit(
      tester,
      Center(child: NfPagePill(actions: [_search()], most: 300)),
      preset: FormFactorPreset.desktop,
    );
    expect(tester.getSize(_surface), const Size(52, 52));
    await pumpKit(
      tester,
      Center(child: NfPagePill(picker: _source(), most: 300)),
      preset: FormFactorPreset.desktop,
    );
    expect(tester.takeException(), isNull);
    expect(find.byType(NfPillSurface), findsOneWidget);
  });

  kitGolden('nf_page_pill', () => const _Specimen());
}

/// How wide [text] is on one line as the pill sets it.
double _nameWidth(WidgetTester tester, String text) {
  final shown = tester.widget<Text>(find.text(text));
  final painter = TextPainter(
    text: TextSpan(text: text, style: shown.style),
    textDirection: TextDirection.ltr,
    maxLines: 1,
  )..layout();
  final width = painter.width;
  painter.dispose();
  return width;
}

/// What the golden draws: Explore's three and Home's two in each style, a count,
/// and a long name whole, without its sign, cut, and as its signs alone.
class _Specimen extends StatelessWidget {
  const _Specimen();

  static void _none() {}
  static void _open(BuildContext _) {}

  static const _find = NfPillAction(
    icon: NfIcons.search,
    label: 'Search',
    onPressed: _none,
  );
  static const _reload = NfPillAction(
    icon: NfIcons.refresh,
    label: 'Refresh',
    onPressed: _none,
  );
  static const _movies = NfPillPicker(
    label: 'Movies & Shows',
    icon: NfIcons.film,
    leads: true,
    onPressed: _open,
  );
  static const _provider = NfPillPicker(
    label: 'Nimbus',
    icon: NfIcons.puzzle,
    onPressed: _open,
  );

  static NfPillAction _filter(int? count) => NfPillAction(
    icon: NfIcons.filter,
    label: 'Filters',
    count: count,
    onPressed: _none,
  );

  @override
  Widget build(BuildContext context) => FittedBox(
    fit: BoxFit.scaleDown,
    child: Column(
      mainAxisSize: MainAxisSize.min,
      spacing: 12,
      children: [
        for (final style in [NfTopPillStyle.icon, NfTopPillStyle.labelled])
          for (final most in [400.0, 270.0, 230.0, 180.0])
            NfPagePill(
              style: style,
              most: most,
              actions: [_find, _filter(most == 270 ? 3 : null)],
              picker: _movies,
            ),
        for (final style in [NfTopPillStyle.icon, NfTopPillStyle.labelled])
          NfPagePill(
            style: style,
            most: 400,
            actions: const [_reload],
            picker: _provider,
          ),
      ],
    ),
  );
}
