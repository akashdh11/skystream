// Rows in columns beside each other (FocusGroupKind.columns): where an arrow
// goes from a row that is as high as it needs, and from its actions.
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nightfall/nightfall.dart';
import 'package:sky_test/sky_test.dart';

const double _width = 200, _gap = 20;

/// A row with its own stop, `<id>0`, and [actions] over its end, `<id>1` and on.
Widget _row(
  String id, {
  required int order,
  required int column,
  required double top,
  double height = 100,
  int actions = 2,
}) => PositionedDirectional(
  start: column * (_width + _gap),
  top: top,
  width: _width,
  height: height,
  child: FocusGroup(
    id: id,
    kind: FocusGroupKind.row,
    entry: FocusEntry.sameOrder,
    order: order,
    child: Stack(
      children: [
        TestStop(
          '${id}0',
          order: 0,
          autofocus: id == 'a',
          size: Size(_width, height),
        ),
        for (var i = 1; i <= actions; i++)
          PositionedDirectional(
            end: (actions - i) * 30,
            top: (height - 20) / 2,
            child: TestStop('$id$i', order: i, size: const Size(20, 20)),
          ),
      ],
    ),
  ),
);

/// Three columns under a bar: b is higher than its neighbours, and has small rows
/// of its own under it, x and y, that begin beside a. The last column is short.
Widget _page({bool Function(TraversalDirection)? onEdge}) => Column(
  children: [
    const FocusGroup(
      id: 'bar',
      kind: FocusGroupKind.row,
      child: TestStop('bar', size: Size(640, 30)),
    ),
    SizedBox(
      width: 3 * _width + 2 * _gap,
      height: 400,
      child: FocusGroup(
        id: 'rows',
        kind: FocusGroupKind.columns,
        onEdge: onEdge,
        child: Stack(
          children: [
            _row('a', order: 0, column: 0, top: 10, height: 120),
            _row('b', order: 1, column: 1, top: 10, height: 80),
            _row('x', order: 2, column: 1, top: 95, height: 40, actions: 1),
            _row('y', order: 3, column: 1, top: 140, height: 40, actions: 1),
            _row('c', order: 4, column: 2, top: 10),
            _row('d', order: 5, column: 0, top: 140),
            _row('e', order: 6, column: 1, top: 190),
          ],
        ),
      ),
    ),
  ],
);

void main() {
  Future<void> focusOn(WidgetTester tester, String stop) async {
    final context = tester.element(findStop(stop));
    final route = FocusMemory.routeKeyOf(context);
    expect(FocusEngine.of(context).focusStop(route, stop), isTrue);
    await tester.pumpAndSettle();
  }

  /// Presses each of [keys] in turn, which goes to the stop it is named with.
  Future<void> walk(WidgetTester tester, List<(String, String)> keys) async {
    for (final (key, stop) in keys) {
      await press(tester, key);
      expectFocus(stop);
    }
  }

  testWidgets('Up and Down keep to the column, whatever lies nearer beside it, '
      'and go from an action to the same one', (tester) async {
    await pumpNf(tester, _page(), preset: FormFactorPreset.desktop);
    // x begins higher than d, beside a.
    await walk(tester, [('D', 'd0'), ('U', 'a0')]);
    await walk(tester, [('R', 'a1'), ('R', 'a2'), ('D', 'd2'), ('U', 'a2')]);
    await walk(tester, [
      ...[('R', 'b0'), ('D', 'x0'), ('D', 'y0'), ('D', 'e0')],
      ...[('U', 'y0'), ('U', 'x0'), ('U', 'b0')],
    ]);
  });

  testWidgets(
    'at the top they leave for what lies above, from every column, and '
    'below a short column goes to what is nearest',
    (tester) async {
      await pumpNf(tester, _page(), preset: FormFactorPreset.desktop);
      await walk(tester, [('U', 'bar'), ('D', 'a0')]);
      await walk(tester, [('R', 'a1'), ('R', 'a2'), ('R', 'b0'), ('U', 'bar')]);
      await focusOn(tester, 'c0');
      await walk(tester, [('U', 'bar')]);
      await focusOn(tester, 'c0');
      await walk(tester, [('D', 'x0')]);
      await focusOn(tester, 'e0');
      await walk(tester, [('D', 'e0')]);
    },
  );

  testWidgets(
    'Right goes on from the last action to the row beside, never to an '
    'action of it, and Left back to the row before',
    (tester) async {
      final edges = <TraversalDirection>[];
      await pumpNf(
        tester,
        _page(
          onEdge: (direction) {
            edges.add(direction);
            return false;
          },
        ),
        preset: FormFactorPreset.desktop,
      );
      await walk(tester, [
        ...[('R', 'a1'), ('R', 'a2'), ('R', 'b0'), ('R', 'b1'), ('R', 'b2')],
        ...[('R', 'c0'), ('R', 'c1'), ('R', 'c2'), ('R', 'c2')],
        ...[('L', 'c1'), ('L', 'c0'), ('L', 'b0'), ('L', 'a0')],
      ]);
      expect(edges, isEmpty);
      // The edge of the page is the shell's, as for any row.
      await walk(tester, [('L', 'a0')]);
      expect(edges, [TraversalDirection.left]);
    },
  );

  testWidgets(
    'right to left the columns lie the other way, and so do the arrows',
    (tester) async {
      await pumpNf(
        tester,
        _page(),
        preset: FormFactorPreset.desktop,
        textDirection: TextDirection.rtl,
      );
      await walk(tester, [
        ...[('L', 'a1'), ('L', 'a2'), ('L', 'b0'), ('D', 'x0'), ('U', 'b0')],
        ...[('R', 'a0'), ('D', 'd0')],
      ]);
    },
  );

  testWidgets('Tab goes through every row and its actions before the next', (
    tester,
  ) async {
    await pumpNf(tester, _page(), preset: FormFactorPreset.desktop);
    final met = <String>[];
    while (met.length < 19) {
      met.add(focusedStopId()!);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
    }
    // By rows: the letter of each, once.
    final rows = <String>[
      for (final (i, stop) in met.indexed)
        if (i == 0 || met[i - 1][0] != stop[0]) stop[0],
    ];
    expect(rows.toSet(), {'a', 'b', 'c', 'd', 'e', 'x', 'y'});
    expect(rows, hasLength(7));
    for (final row in rows) {
      final stops = met.where((stop) => stop[0] == row).toList();
      expect(stops, [for (var i = 0; i < stops.length; i++) '$row$i']);
    }
  });
}
