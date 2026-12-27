import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart';
import 'package:sky_test/sky_test.dart';

/// A row of a list, entered by the same order: a stop for each of [orders],
/// named by the row and the order, "b20".
Widget _row(
  String id,
  int order,
  List<int> orders, {
  bool autofocus = false,
  Set<int> off = const {},
  FocusEntry entry = FocusEntry.sameOrder,
}) => FocusGroup(
  key: ValueKey(id),
  id: id,
  kind: FocusGroupKind.row,
  entry: entry,
  order: order,
  child: Row(
    children: [
      for (final at in orders)
        ExcludeFocus(
          excluding: off.contains(at),
          child: TestStop(
            '$id$at',
            order: at,
            autofocus: autofocus && at == orders.first,
            size: const Size(80, 40),
          ),
        ),
    ],
  ),
);

Widget _list(List<Widget> rows, {FocusEntry entry = FocusEntry.first}) =>
    FocusGroup(
      id: 'list',
      kind: FocusGroupKind.list,
      entry: entry,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: rows,
      ),
    );

void main() {
  testWidgets(
    'sameOrder: a press from the row beside lands on the child of that order, else on the last, both ways',
    (tester) async {
      await pumpNf(
        tester,
        _list([
          _row('a', 0, const [0, 10, 20], autofocus: true),
          _row('b', 1, const [0, 10, 20]),
          // Its only action is the second of the others: the order is its name.
          _row('c', 2, const [0, 20]),
          _row('d', 3, const [0, 10]),
          _row('e', 4, const [0]),
          _row('f', 5, const [0, 10, 20]),
        ]),
        preset: FormFactorPreset.tv,
      );
      Future<void> walk(String keys, List<String> stops) async {
        for (final (i, key) in keys.split('').indexed) {
          await press(tester, key);
          expectFocus(stops[i]);
        }
      }

      // The bodies.
      await walk('DDDDDUUUUU', [
        ...['b0', 'c0', 'd0', 'e0', 'f0'],
        ...['e0', 'd0', 'c0', 'b0', 'a0'],
      ]);
      // The first action: c has none of that name, so its last.
      await walk('RDD', ['a10', 'b10', 'c20']);
      await walk('UU', ['b20', 'a20']);
      // The second: d has none, so its last, and e has its body alone.
      await walk('DDDDD', ['b20', 'c20', 'd10', 'e0', 'f0']);
      await walk('RRUU', ['f10', 'f20', 'e0', 'd0']);
    },
  );

  testWidgets(
    'sameOrder: a child that cannot take focus is no landing, neither the same nor the last',
    (tester) async {
      await pumpNf(
        tester,
        _list([
          _row('a', 0, const [0, 10, 20], autofocus: true),
          _row('b', 1, const [0, 10, 20, 30], off: const {10, 30}),
        ]),
        preset: FormFactorPreset.tv,
      );
      await press(tester, 'RD');
      expectFocus('b20');
    },
  );

  testWidgets(
    'sameOrder: a press from anywhere else lands on the first, and so does a request to enter',
    (tester) async {
      late BuildContext page;
      await pumpNf(
        tester,
        FocusGroup(
          id: 'page',
          kind: FocusGroupKind.list,
          child: Builder(
            builder: (context) {
              page = context;
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // The toolbar over the list: beside the list, not the row.
                  _row('bar', 0, const [0, 20], entry: FocusEntry.first),
                  FocusGroup(
                    id: 'rows',
                    kind: FocusGroupKind.list,
                    entry: FocusEntry.first,
                    order: 1,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _row('a', 0, const [0, 20]),
                        // A stop of the list itself, in no row.
                        const TestStop('loose', order: 1, size: Size(80, 40)),
                        _row('b', 2, const [0, 1, 20]),
                        // A stop deeper than the row's own children.
                        FocusGroup(
                          id: 'c',
                          kind: FocusGroupKind.row,
                          order: 3,
                          child: _row('inner', 0, const [20]),
                        ),
                        _row('d', 4, const [0, 20]),
                        // A stop with no order has no name to go by.
                        const FocusGroup(
                          id: 'e',
                          kind: FocusGroupKind.row,
                          order: 5,
                          child: TestStop('plain', size: Size(80, 40)),
                        ),
                        _row('f', 6, const [0, 20]),
                      ],
                    ),
                  ),
                ],
              );
            },
          ),
        ),
        preset: FormFactorPreset.tv,
      );
      Future<void> from(String stop, String key, String lands) async {
        stopNode(stop)!.requestFocus();
        await tester.pump();
        await press(tester, key);
        expectFocus(lands);
      }

      await from('bar20', 'D', 'a0');
      await from('loose', 'D', 'b0');
      await from('loose', 'U', 'a0');
      await from('inner20', 'D', 'd0');
      await from('inner20', 'U', 'b0');
      await from('plain', 'D', 'f0');
      // Entered by name, with a stop of the row beside focused.
      await from('a0', 'R', 'a20');
      expect(FocusEngine.of(page).requestEntry('b'), isTrue);
      await tester.pump();
      expectFocus('b0');
    },
  );

  testWidgets(
    'sameOrder: a group beside it that is entered another way has places for orders, no names, so a press from there lands on the first',
    (tester) async {
      for (final entry in [FocusEntry.first, FocusEntry.remembered]) {
        await pumpNf(
          tester,
          _list([
            _row('bar', 0, const [1, 2], entry: entry, autofocus: true),
            _row('a', 1, const [0, 2, 20]),
            _row('b', 2, const [0, 2, 20]),
          ]),
          preset: FormFactorPreset.tv,
        );
        await press(tester, 'D');
        expectFocus('a0');
        stopNode('bar2')!.requestFocus();
        await tester.pump();
        await press(tester, 'D');
        expectFocus('a0');
        // Between the rows the orders are names, as ever.
        await press(tester, 'RD');
        expectFocus('b2');
      }
    },
  );

  testWidgets(
    'sameOrder: rows that stand in the route itself are entered on their first',
    (tester) async {
      await pumpNf(
        tester,
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _row('a', 0, const [0, 10, 20], autofocus: true),
            _row('b', 1, const [0, 10, 20]),
          ],
        ),
        preset: FormFactorPreset.tv,
      );
      await press(tester, 'RD');
      expectFocus('b0');
    },
  );

  testWidgets(
    'sameOrder: focus that lost its row goes to the next row\'s first, whatever it was on',
    (tester) async {
      final gone = ValueNotifier(false);
      addTearDown(gone.dispose);
      await pumpNf(
        tester,
        ValueListenableBuilder(
          valueListenable: gone,
          builder: (_, gone, _) => _list([
            _row('a', 0, const [0, 20], autofocus: true),
            if (!gone) _row('b', 1, const [0, 20]),
            _row('c', 2, const [0, 20]),
          ]),
        ),
        preset: FormFactorPreset.tv,
      );
      await press(tester, 'RD');
      expectFocus('b20');
      gone.value = true;
      await tester.pumpAndSettle();
      expectFocus('c0');
    },
  );

  testWidgets(
    'sameOrder: a child that is a group is entered by its own rule, and columns side by side go across the same way',
    (tester) async {
      Widget column(String id, int order, Widget third) => FocusGroup(
        id: id,
        kind: FocusGroupKind.list,
        entry: FocusEntry.sameOrder,
        order: order,
        child: Column(
          children: [
            TestStop('${id}0', order: 0, autofocus: id == 'a'),
            TestStop('${id}1', order: 1),
            third,
          ],
        ),
      );
      await pumpNf(
        tester,
        FocusGroup(
          id: 'columns',
          kind: FocusGroupKind.row,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              column('a', 0, const TestStop('a2', order: 2)),
              column('b', 1, _row('g', 2, const [5, 6])),
            ],
          ),
        ),
        preset: FormFactorPreset.tv,
      );
      await press(tester, 'DR');
      expectFocus('b1');
      await press(tester, 'LDR');
      expectFocus('g5');
    },
  );
}
