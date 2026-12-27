// Plan 5A, task 5A-9: where a list of known heights is scrolled to when its
// rows change, so that nothing the person looks at moves.
import 'dart:math' as math;

import 'package:collection/collection.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/features/library/presentation/anchored_rows.dart';

/// Rows named by the letters of [keys], each 100 high but for [high].
RowsLayout _of(String keys, {Map<String, double> high = const {}}) =>
    RowsLayout(keys.split(''), [
      for (final key in keys.split('')) high[key] ?? 100,
    ]);

double _move(
  RowsLayout before,
  RowsLayout now, {
  double from = 250,
  double height = 300,
  String? held,
  Map<String, String> heirs = const {},
}) => anchoredMove(
  before: before,
  now: now,
  from: from,
  to: from + height,
  held: held,
  heirOf: (key) => heirs[key],
);

/// A page 600 high with the rows of [layout] between 200 above and 80 below.
Widget _page(
  RowsLayout layout,
  ScrollController controller, {
  ScrollPhysics? physics,
  TextDirection direction = TextDirection.ltr,
  double height = 600,
  double gap = 0,
  double width = 400,
  double above = 200,
  String? held,
}) => Directionality(
  textDirection: direction,
  child: Align(
    alignment: Alignment.topLeft,
    child: SizedBox(
      width: width,
      height: height,
      child: CustomScrollView(
        controller: controller,
        physics: physics,
        slivers: [
          SliverToBoxAdapter(child: SizedBox(height: above)),
          AnchoredRows(
            layout: layout,
            gap: gap,
            held: held,
            row: (key) => SizedBox.expand(key: ValueKey(key)),
          ),
          const SliverToBoxAdapter(child: SizedBox(height: 80)),
        ],
      ),
    ),
  ),
);

/// Gives the test a surface on which a page of more than 600 has room.
void _makeHigh(WidgetTester tester) {
  tester.view.physicalSize =
      const Size(800, 1600) * tester.view.devicePixelRatio;
  addTearDown(tester.view.resetPhysicalSize);
}

/// Rows named by the letters of [keys] in [columns]: a capital letter is a
/// head, a letter after a dot an episode of the row before it. Each is 100 high
/// but for [high].
RowsLayout _in(
  int columns,
  String keys, {
  Map<String, double> high = const {},
}) {
  final names = <String>[], lies = <RowLies>[];
  for (final key in keys.split('')) {
    if (key == '.') continue;
    lies.add(
      names.isNotEmpty && keys[keys.indexOf(key) - 1] == '.'
          ? RowLies.under
          : key == key.toUpperCase()
          ? RowLies.across
          : RowLies.next,
    );
    names.add(key);
  }
  return RowsLayout(
    names,
    [for (final key in names) high[key] ?? 100],
    columns: columns,
    lies: lies,
  );
}

/// Where each row of [layout] lies: its column, and how far down.
Map<String, (int?, double)> _placesIn(RowsLayout layout) => {
  for (final (place, key) in layout.keys.indexed)
    key: (layout.columnAt(place), layout.startOf(key)!),
};

void main() {
  final before = _of('abcdefgh');

  test('rows that come, go or grow above the first one in view move the list '
      'as far, and those below it do not', () {
    expect(_move(before, _of('xabcdefgh')), 100);
    expect(_move(before, _of('bcdefgh')), -100);
    expect(_move(before, _of('abcdefgh', high: {'a': 130})), 30);
    expect(_move(before, _of('abcdefgh', high: {'d': 130})), 0);
    expect(_move(before, _of('abcdxyzefgh')), 0);
  });

  test('the first row in view is the first whole one: what the edge cuts may '
      'grow or go, and the rows under it stay', () {
    // c lies from 200 to 300, and the page begins at 250.
    expect(_move(before, _of('abcdefgh', high: {'c': 130})), 30);
    expect(_move(before, _of('abcxyzdefgh')), 300);
    expect(_move(before, _of('cabdefgh')), 0);
    // Nothing else is in view.
    expect(_move(before, _of('xabcdefgh'), height: 40), 100);
  });

  test('in columns the row that stayed last goes on staying, until it is the '
      'one that leaves', () {
    // Three columns. All is in view but the first head.
    String? stays(RowsLayout now, {required String kept}) => anchorOf(
      before: _in(3, 'PabcdefghDrstuvwxyz'),
      now: now,
      from: 100,
      to: 1000,
      kept: kept,
    )?.now;
    // a is done and goes past f, which moves over by a column.
    expect(stays(_in(3, 'PbcdefghDarstuvwxyz'), kept: 'f'), 'f');
    // f is done itself, and goes past g, h and the head.
    expect(stays(_in(3, 'PabcdeghDfrstuvwxyz'), kept: 'f'), isNot('f'));
    // The last one goes past the head alone.
    expect(stays(_in(3, 'PabcdefgDhrstuvwxyz'), kept: 'h'), isNot('h'));
  });

  test('a list at its top stays there', () {
    expect(_move(before, _of('xabcdefgh'), from: 0), 0);
  });

  test('a row that goes elsewhere does not take the page with it', () {
    // c, the first in view, goes to the end: d, e and f stay where they are.
    expect(_move(before, _of('abdefghc')), -100);
    // It comes from below to the top.
    expect(_move(before, _of('eabcdfgh')), 100);
  });

  test('the row with focus stays where it is while it is in view', () {
    expect(_move(before, _of('abdefghc'), held: 'c'), 500);
    expect(_move(before, _of('xabcdefgh'), from: 0, held: 'a'), 100);
    expect(_move(before, _of('xabcdefgh'), from: 0, held: 'h'), 0);
  });

  test('a row that is gone leaves its place to the one that stands for it', () {
    expect(_move(before, _of('abdefgh'), held: 'c', heirs: {'c': 'd'}), 0);
    expect(_move(before, _of('abc'), from: 400, heirs: {'e': 'c'}), -200);
    expect(_move(before, _of('abc'), from: 400), 0);
  });

  testWidgets('a page at its end is at its end when rows go, and never past '
      'it', (tester) async {
    final controller = ScrollController();
    addTearDown(controller.dispose);
    final keys = [for (var i = 0; i < 40; i++) 'k$i'];
    RowsLayout rows(int count) =>
        RowsLayout(keys.sublist(0, count), List.filled(count, 100));
    await tester.pumpWidget(_page(rows(40), controller));
    controller.jumpTo(controller.position.maxScrollExtent);
    await tester.pump();
    for (final count in [20, 7, 1]) {
      await tester.pumpWidget(_page(rows(count), controller));
      expect(controller.offset, math.max(200 + count * 100 + 80 - 600, 0));
      expect(find.byKey(ValueKey(keys[count - 1])), findsOneWidget);
    }
  });

  testWidgets('a page that a finger has pulled past its end stays pulled as '
      'far when rows go', (tester) async {
    const physics = BouncingScrollPhysics();
    final controller = ScrollController();
    addTearDown(controller.dispose);
    final keys = [for (var i = 0; i < 40; i++) 'k$i'];
    RowsLayout rows(int count) =>
        RowsLayout(keys.sublist(0, count), List.filled(count, 100));
    double pulled() => controller.offset - controller.position.maxScrollExtent;
    await tester.pumpWidget(_page(rows(40), controller, physics: physics));
    controller.jumpTo(controller.position.maxScrollExtent);
    await tester.pump();
    final finger = await tester.startGesture(const Offset(200, 500));
    await finger.moveBy(const Offset(0, -30));
    await finger.moveBy(const Offset(0, -100));
    await tester.pump();
    final far = pulled();
    expect(far, greaterThan(20));
    await tester.pumpWidget(_page(rows(20), controller, physics: physics));
    expect(controller.position.maxScrollExtent, 200 + 20 * 100 + 80 - 600);
    expect(pulled(), moreOrLessEquals(far));
    await finger.up();
    await tester.pumpAndSettle();
    expect(pulled(), moreOrLessEquals(0));
  });

  testWidgets('whatever comes, goes, grows and changes places, each row is '
      'drawn where it lies, and the first whole one in view stays', (
    tester,
  ) async {
    final random = math.Random(3);
    final controller = ScrollController();
    addTearDown(controller.dispose);
    double height() => 60.0 + random.nextInt(80);
    var next = 0, stayed = 0;
    final rows = [for (var i = 0; i < 60; i++) ('k${next++}', height())];
    RowsLayout layoutOf() => RowsLayout(
      [for (final (key, _) in rows) key],
      [for (final (_, height) in rows) height],
    );
    var layout = layoutOf();
    await tester.pumpWidget(_page(layout, controller));
    for (var round = 0; round < 300; round++) {
      final max = controller.position.maxScrollExtent;
      controller.jumpTo(switch (random.nextInt(6)) {
        0 => 0,
        1 => max,
        _ => random.nextDouble() * max,
      });
      await tester.pump();
      final from = controller.offset - 200;
      final was = {
        for (final key in layout.between(from, from + 600))
          key: layout.startOf(key)! - from,
      };
      for (var changes = random.nextInt(4) + 1; changes > 0; changes--) {
        final at = random.nextInt(rows.length);
        switch (random.nextInt(4)) {
          case 0:
            rows.insert(at, ('k${next++}', height()));
          case 1 when rows.length > 12:
            rows.removeAt(at);
          case 2:
            final row = rows.removeAt(at);
            rows.insert(random.nextInt(rows.length + 1), row);
          default:
            rows[at] = (rows[at].$1, height());
        }
      }
      layout = layoutOf();
      await tester.pumpWidget(_page(layout, controller));
      final why = 'round $round';
      final offset = controller.offset;
      final end = controller.position.maxScrollExtent;
      expect(offset, inInclusiveRange(-.01, end + .01), reason: why);
      for (final key in layout.between(offset - 200, offset + 400)) {
        final row = tester.getRect(find.byKey(ValueKey(key)));
        final place = layout.placeOf(key)!;
        expect(
          row.top,
          moreOrLessEquals(200 + layout.startOf(key)! - offset, epsilon: .01),
          reason: '$why $key',
        );
        expect(
          row.height,
          moreOrLessEquals(layout.extentAt(place), epsilon: .01),
          reason: '$why $key',
        );
      }
      final still = [
        for (final key in was.keys)
          if (layout.placeOf(key) != null) key,
      ];
      final places = [for (final key in still) layout.placeOf(key)!];
      final first = still.where((key) => was[key]! >= 0).firstOrNull;
      // At its ends the page can't always go as far as it would have to.
      if (first == null ||
          from <= 0 ||
          offset <= .01 ||
          offset >= end - .01 ||
          !places.isSorted((a, b) => a.compareTo(b))) {
        continue;
      }
      stayed++;
      expect(
        layout.startOf(first)! - (offset - 200),
        moreOrLessEquals(was[first]!, epsilon: .01),
        reason: '$why $first',
      );
    }
    expect(stayed, greaterThan(100));
  });

  group('in several columns', () {
    test('the rows go across and then down, and each head starts under all of '
        'the section before it', () {
      expect(_placesIn(_in(3, 'AbcdeBfg', high: {'c': 160})), {
        'A': (null, 0),
        'b': (0, 100),
        'c': (1, 100),
        'd': (2, 100),
        'e': (0, 200),
        'B': (null, 300),
        'f': (0, 400),
        'g': (1, 400),
      });
      expect(_in(3, 'AbcdeBfg', high: {'c': 260}).extent, 560);
      expect(_in(3, 'AbcdeBfg').extent, 500);
    });

    test('a show that opens lengthens its own column, and no other row goes to '
        'another one', () {
      final shut = _in(3, 'Abcdefg'), open = _in(3, 'Ab.x.y.zcdefg');
      for (final key in ['b', 'c', 'd', 'f', 'g']) {
        expect(_placesIn(open)[key], _placesIn(shut)[key], reason: key);
      }
      expect(_placesIn(open), containsPair('x', (0, 200)));
      expect(_placesIn(open), containsPair('z', (0, 400)));
      expect(_placesIn(open), containsPair('e', (0, 500)));
      expect(open.extent, 600);
    });

    test('a row that goes moves up only those after it', () {
      final full = _placesIn(_in(3, 'Abcdefg'));
      final less = _placesIn(_in(3, 'Abcdfg'));
      expect(
        [for (final key in 'Abcd'.split('')) less[key]],
        [for (final key in 'Abcd'.split('')) full[key]],
      );
      expect([less['f'], less['g']], [full['e'], full['f']]);
    });

    test('what is in view of all columns is told from the top', () {
      final rows = _in(3, 'Ab.x.y.zcdefg', high: {'c': 350});
      expect(rows.between(0, 100), ['A']);
      expect(rows.between(210, 290), ['c', 'x', 'g']);
      expect(rows.between(420, 480), ['c', 'z', 'f']);
      expect(rows.between(520, 900), ['f', 'e']);
      expect(rows.between(-50, 0), isEmpty);
    });

    test('a list that opens a show, loses rows or gets some keeps what is in '
        'view', () {
      final shut = _in(2, 'Abcdefghijklm'), all = shut.keys.length;
      expect(all, 13);
      // The first whole rows in view are f and g. A show above one of them
      // opens: the other column stays.
      expect(_move(shut, _in(2, 'Abc.x.y.zdefghijklm')), 0);
      expect(_move(shut, _in(2, 'Ab.x.y.zcdefghijklm')), 0);
      // A whole line comes or goes above.
      expect(_move(shut, _in(2, 'Axybcdefghijklm')), 100);
      expect(_move(shut, _in(2, 'Adefghijklm')), -100);
      // One alone: half of them only change their column.
      expect(_move(shut, _in(2, 'Axbcdefghijklm')), 0);
      expect(_move(shut, _in(2, 'Acdefghijklm')), 0);
      // The row with focus stays whatever the others do.
      expect(_move(shut, _in(2, 'Acdefghijklm'), held: 'f'), -100);
      // A head in view has all of its section under it.
      final two = _in(2, 'AbcdeBfghijklm');
      expect(_move(two, _in(2, 'Ab.x.ycdeBfghijklm')), 200);
    });

    for (final direction in TextDirection.values) {
      testWidgets('${direction.name}: whatever comes, goes, opens and grows, '
          'each row is drawn where it lies, and none that is out of view is '
          'built for long', (tester) async {
        final random = math.Random(5);
        final controller = ScrollController();
        addTearDown(controller.dispose);
        double height() => 60.0 + random.nextInt(80);
        var next = 0, stayed = 0;
        (String, double, RowLies) made() => (
          'k${next++}',
          height(),
          switch (random.nextInt(10)) {
            0 => RowLies.across,
            1 || 2 || 3 => RowLies.under,
            _ => RowLies.next,
          },
        );
        final rows = [for (var i = 0; i < 90; i++) made()];
        var columns = 3;
        RowsLayout layoutOf() => RowsLayout(
          [for (final (key, _, _) in rows) key],
          [for (final (_, height, _) in rows) height],
          columns: columns,
          lies: [
            for (final (index, (_, _, lies)) in rows.indexed)
              // The first of a section has nothing to be under.
              lies == RowLies.under &&
                      (index == 0 || rows[index - 1].$3 == RowLies.across)
                  ? RowLies.next
                  : lies,
          ],
        );
        Widget page() =>
            _page(layoutOf(), controller, direction: direction, gap: 20);
        await tester.pumpWidget(page());
        for (var round = 0; round < 200; round++) {
          final max = controller.position.maxScrollExtent;
          // So that no row is the one because it stayed before.
          controller.jumpTo(max / 2);
          await tester.pump();
          controller.jumpTo(switch (random.nextInt(6)) {
            0 => 0,
            1 => max,
            _ => random.nextDouble() * max,
          });
          await tester.pump();
          final was = layoutOf(), from = controller.offset - 200;
          final whole = [
            for (final key in was.between(from, from + 600))
              if (was.startOf(key)! >= from) key,
          ];
          final others = random.nextInt(8) == 0;
          if (others) {
            columns = 1 + random.nextInt(5);
          } else {
            final at = random.nextInt(rows.length);
            switch (random.nextInt(3)) {
              case 0:
                rows.insert(at, made());
              case 1 when rows.length > 40:
                rows.removeAt(at);
              default:
                rows[at] = (rows[at].$1, height(), rows[at].$3);
            }
          }
          final layout = layoutOf();
          await tester.pumpWidget(page());
          final why = 'round $round, $columns columns';
          expect(tester.takeException(), isNull, reason: why);
          final offset = controller.offset;
          final end = controller.position.maxScrollExtent;
          expect(
            end,
            moreOrLessEquals(
              math.max(200 + layout.extent + 80 - 600, 0),
              epsilon: .01,
            ),
            reason: why,
          );
          expect(offset, inInclusiveRange(-.01, end + .01), reason: why);
          // What is built is a run of the rows from the top down. The first one
          // reaches into what is to be built, and a low one beside it can end
          // above that.
          var highest = double.infinity, reach = 0.0;
          for (final element
              in find
                  .byWidgetPredicate(
                    (it) => it is SizedBox && it.key is ValueKey<String>,
                    skipOffstage: false,
                  )
                  .evaluate()) {
            final key = (element.widget.key! as ValueKey<String>).value;
            final top = layout.startOf(key)! - (offset - 200);
            final height = layout.extentAt(layout.placeOf(key)!);
            if (top < highest) (highest, reach) = (top, top + height);
            if (top == highest) reach = math.max(reach, top + height);
            expect(top, lessThan(600 + 250 + .01), reason: '$why $key');
          }
          expect(reach, greaterThan(-250 - .01), reason: why);
          final cell = (400 - 20 * (columns - 1)) / columns;
          for (final key in layout.between(offset - 200, offset + 400)) {
            final place = layout.placeOf(key)!, column = layout.columnAt(place);
            final left = column == null ? 0.0 : column * (cell + 20);
            final width = column == null ? 400.0 : cell;
            final box = tester.getRect(find.byKey(ValueKey(key)));
            final said = Rect.fromLTWH(
              direction == TextDirection.ltr ? left : 400 - left - width,
              200 + layout.startOf(key)! - offset,
              width,
              layout.extentAt(place),
            );
            expect(
              (box.topLeft - said.topLeft).distance +
                  (box.bottomRight - said.bottomRight).distance,
              lessThan(.01),
              reason: '$why $key: $box, not $said',
            );
          }
          double moved(String key) =>
              (layout.startOf(key)! - (offset - 200)) -
              (was.startOf(key)! - from);
          final still = whole.where((key) => layout.placeOf(key) != null);
          if (still.isEmpty ||
              from <= 0 ||
              offset <= .01 ||
              offset >= end - .01) {
            continue;
          }
          stayed++;
          // The first one, as the rows go into other columns. Else one of them,
          // whichever moves the page least.
          expect(
            others
                ? moved(still.first)
                : still.map(moved).reduce((a, b) => a.abs() < b.abs() ? a : b),
            moreOrLessEquals(0, epsilon: .01),
            reason: why,
          );
        }
        expect(stayed, greaterThan(80));
      });
    }

    for (final (small, are) in [(130.0, 'higher'), (100.0, 'as high')]) {
      testWidgets('one column in a window of another width, where the rows are '
          '$are and less stands over them: the first row stays, and is back '
          'where it was in the old one', (tester) async {
        final controller = ScrollController();
        addTearDown(controller.dispose);
        final keys = [for (var i = 0; i < 100; i++) 'k$i'];
        Future<void> show({required bool isSmall}) => tester.pumpWidget(
          _page(
            RowsLayout(keys, List.filled(100, isSmall ? small : 100)),
            controller,
            width: isSmall ? 300 : 400,
            above: isSmall ? 20 : 200,
          ),
        );
        double top(String key) => tester.getRect(find.byKey(ValueKey(key))).top;
        await show(isSmall: false);
        controller.jumpTo(2550);
        await tester.pump();
        expect(top('k24'), 50);
        for (var i = 0; i < 3; i++) {
          await show(isSmall: true);
          expect(top('k24'), 50);
          await show(isSmall: false);
          expect(top('k24'), 50);
          expect(controller.offset, 2550);
        }
      });
    }

    group('many changes one after the other, with no scroll between', () {
      late ScrollController controller;
      setUp(() => controller = ScrollController());
      tearDown(() => controller.dispose());

      Future<void> show(
        WidgetTester tester,
        List<String> keys, {
        int columns = 3,
        double height = 600,
        String? held,
      }) => tester.pumpWidget(
        _page(
          RowsLayout(
            // The list knows what was there before by it.
            [...keys],
            List.filled(keys.length, 100),
            columns: columns,
            lies: List.filled(keys.length, RowLies.next),
          ),
          controller,
          height: height,
          held: held,
        ),
      );

      double topOf(WidgetTester tester, String key) =>
          tester.getRect(find.byKey(ValueKey(key))).top;

      for (final columns in [2, 3, 5]) {
        testWidgets('$columns columns: whatever goes or comes above, one by '
            'one, what is in view is never more than a line away, and is back '
            'after each whole line', (tester) async {
          final keys = [for (var i = 0; i < 400; i++) 'k$i'];
          await show(tester, keys, columns: columns);
          controller.jumpTo(3050);
          await tester.pump();
          final was = {
            for (var i = 0; i < 400; i++)
              if (find.byKey(ValueKey('k$i')).evaluate().isNotEmpty)
                if (topOf(tester, 'k$i') case final top
                    when top >= 100 && top < 400)
                  'k$i': top,
          };
          expect(was.length, greaterThanOrEqualTo(2 * columns));
          void look(int changes) {
            for (final MapEntry(:key, value: top) in was.entries) {
              final now = topOf(tester, key);
              final why = '$key after $changes';
              expect(now, inInclusiveRange(top - 100, top + 100), reason: why);
              if (changes % columns == 0) expect(now, top, reason: why);
            }
          }

          for (var gone = 1; gone <= 4 * columns; gone++) {
            keys.removeAt(0);
            await show(tester, keys, columns: columns);
            look(gone);
          }
          controller.jumpTo(controller.offset + 1);
          await tester.pump();
          controller.jumpTo(controller.offset - 1);
          await tester.pump();
          for (var come = 1; come <= 4 * columns; come++) {
            keys.insert(0, 'n$come');
            await show(tester, keys, columns: columns);
            look(come);
          }
        });
      }

      testWidgets(
        'the arrows have gone on without a scroll: the row with focus '
        'stays, and not the one that stayed before',
        (tester) async {
          final keys = [for (var i = 0; i < 200; i++) 'k$i'];
          await show(tester, keys, held: 'k93');
          controller.jumpTo(3050);
          await tester.pump();
          expect(topOf(tester, 'k93'), 250);
          await show(tester, keys, columns: 2, held: 'k93');
          expect(topOf(tester, 'k93'), 250);
          final next = keys.lastWhere(
            (key) =>
                find.byKey(ValueKey(key)).evaluate().isNotEmpty &&
                topOf(tester, key) <= 500,
          );
          final top = topOf(tester, next);
          expect(top, greaterThan(400));
          await show(tester, keys, columns: 1, held: next);
          expect(topOf(tester, next), top);
          await show(tester, keys, columns: 5, held: next);
          expect(topOf(tester, next), top);
        },
      );

      testWidgets('in a lower window the row with focus stays in sight, and is '
          'where it was in the high one', (tester) async {
        final keys = [for (var i = 0; i < 200; i++) 'k$i'];
        await show(tester, keys, held: 'k99');
        controller.jumpTo(3050);
        await tester.pump();
        expect(topOf(tester, 'k99'), 450);
        for (final (columns, height) in [(2, 300.0), (1, 200.0), (2, 300.0)]) {
          await show(
            tester,
            keys,
            columns: columns,
            height: height,
            held: 'k99',
          );
          expect(topOf(tester, 'k99'), height - 100, reason: '$columns');
        }
        await show(tester, keys, held: 'k99');
        expect(topOf(tester, 'k99'), 450);
        expect(controller.offset, moreOrLessEquals(3050));
      });

      testWidgets(
        'the page has got shorter and stops at its end: what makes it '
        'longer again moves nothing',
        (tester) async {
          final keys = [for (var i = 0; i < 90; i++) 'k$i'];
          Map<String, double> tops() => {
            for (final key in keys)
              if (find.byKey(ValueKey(key)).evaluate().isNotEmpty)
                if (topOf(tester, key) case final top
                    when top > -100 && top < 600)
                  key: top,
          };
          void look(Map<String, double> was) {
            final now = tops();
            expect(was, isNotEmpty);
            for (final MapEntry(:key, :value) in was.entries) {
              expect(now[key], value, reason: key);
            }
          }

          await show(tester, keys);
          controller.jumpTo(controller.position.maxScrollExtent);
          await tester.pump();
          keys.removeRange(81, 90);
          await show(tester, keys);
          expect(controller.offset, controller.position.maxScrollExtent);
          var was = tops();
          keys.addAll([for (var i = 0; i < 12; i++) 'n$i']);
          await show(tester, keys);
          look(was);

          // The same where a wide window has made it shorter; and in the narrow one
          // the row with focus is where it was.
          await show(tester, keys, columns: 1);
          controller.jumpTo(controller.position.maxScrollExtent - 200);
          await tester.pump();
          final held = keys[keys.length - 5], top = topOf(tester, held);
          await show(tester, keys, columns: 1, held: held);
          await show(tester, keys, held: held);
          expect(controller.offset, controller.position.maxScrollExtent);
          was = tops();
          expect(was[held], isNot(top));
          keys.addAll([for (var i = 0; i < 12; i++) 'm$i']);
          await show(tester, keys, held: held);
          look(was);
          await show(tester, keys, columns: 1, held: held);
          expect(topOf(tester, held), top);
        },
      );

      testWidgets('the page was scrolled away and back to the very place: the '
          'first row in view now stays, and not the one from before', (
        tester,
      ) async {
        final keys = [for (var i = 0; i < 200; i++) 'k$i'];
        await show(tester, keys);
        controller.jumpTo(controller.position.maxScrollExtent);
        await tester.pump();
        await show(tester, keys, columns: 5);
        final end = controller.position.maxScrollExtent;
        expect(controller.offset, end);
        controller.jumpTo(end - 500);
        await tester.pump();
        controller.jumpTo(end);
        await tester.pump();
        final first = keys.firstWhere(
          (key) =>
              find.byKey(ValueKey(key)).evaluate().isNotEmpty &&
              topOf(tester, key) >= 0,
        );
        final top = topOf(tester, first);
        await show(tester, keys, columns: 2);
        expect(topOf(tester, first), top);
      });

      testWidgets('all of it was in view, and the row with focus would go past '
          'the end: the page stops there', (tester) async {
        final keys = [for (var i = 0; i < 12; i++) 'k$i'];
        _makeHigh(tester);
        await show(tester, keys, height: 1200, held: 'k5');
        expect(controller.position.maxScrollExtent, 0);
        await show(tester, keys, columns: 1, height: 1200, held: 'k5');
        expect(controller.position.maxScrollExtent, 280);
        // While all of it is in view, nothing says how high all is that stands
        // under the rows: it stops where these end.
        expect(controller.offset, 200);
        expect(topOf(tester, 'k5'), 500);
      });

      testWidgets('a list that all was in view of is never put past its '
          'end', (tester) async {
        final keys = [for (var i = 0; i < 12; i++) 'k$i'];
        _makeHigh(tester);
        for (final held in ['k11', 'k5', null]) {
          await show(tester, keys, height: 700, held: held);
          expect(controller.position.maxScrollExtent, 0);
          await show(tester, keys, columns: 1, height: 600, held: held);
          final ScrollPosition(:pixels, :maxScrollExtent) = controller.position;
          expect(pixels, inInclusiveRange(0, maxScrollExtent));
          if (held != null) {
            expect(topOf(tester, held), inInclusiveRange(0, 500));
          }
          await tester.pumpWidget(const SizedBox());
        }
      });

      testWidgets(
        'the first row in view goes in the frame in which the columns '
        'change: the next one stays',
        (tester) async {
          final keys = [for (var i = 0; i < 200; i++) 'k$i'];
          await show(tester, keys);
          controller.jumpTo(3050);
          await tester.pump();
          final first = keys.firstWhere(
            (key) =>
                find.byKey(ValueKey(key)).evaluate().isNotEmpty &&
                topOf(tester, key) >= 0,
          );
          final next = keys[keys.indexOf(first) + 1], top = topOf(tester, next);
          keys.remove(first);
          await show(tester, keys, columns: 1);
          expect(topOf(tester, next), top);
        },
      );
    });

    testWidgets(
      'a window dragged wide and back ends where it began, and a page '
      'scrolled since has another first row',
      (tester) async {
        final controller = ScrollController();
        addTearDown(controller.dispose);
        final keys = [for (var i = 0; i < 200; i++) 'k$i'];
        Future<void> show(int columns, double height) => tester.pumpWidget(
          _page(
            RowsLayout(
              keys,
              [for (var i = 0; i < 200; i++) 100.0 + i % 3 * 20],
              columns: columns,
              lies: List.filled(200, RowLies.next),
            ),
            controller,
            height: height,
          ),
        );
        double top(String key) => tester.getRect(find.byKey(ValueKey(key))).top;
        await show(1, 600);
        controller.jumpTo(9000);
        await tester.pump();
        final first = keys.firstWhere(
          (key) =>
              find.byKey(ValueKey(key)).evaluate().isNotEmpty && top(key) >= 0,
        );
        final was = top(first);
        for (final (columns, height) in [
          (2, 500.0),
          (3, 400.0),
          (5, 600.0),
          (3, 300.0),
          (2, 600.0),
        ]) {
          await show(columns, height);
          expect(top(first), moreOrLessEquals(was), reason: '$columns');
        }
        await show(1, 600);
        expect(controller.offset, moreOrLessEquals(9000));
        await show(5, 600);
        controller.jumpTo(controller.offset + 700);
        await tester.pump();
        expect(find.byKey(ValueKey(first), skipOffstage: false), findsNothing);
        final then = controller.offset;
        await show(4, 600);
        await show(5, 600);
        expect(controller.offset, moreOrLessEquals(then));
      },
    );
  });
}
