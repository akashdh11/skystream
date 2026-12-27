import 'package:flutter/gestures.dart' show PointerScrollEvent;
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nightfall/nightfall.dart'
    show FocusGroup, FocusGroupKind, NfCellRow, NfContext;
import 'package:nightfall/src/kit/controls/nf_button.dart';
import 'package:nightfall/src/kit/interaction/nf_interactive.dart'
    show NfInteractionKind, NfInteractive;
import 'package:sky_test/sky_test.dart';

import '../../support/kit_harness.dart';
import '../../support/probes.dart';

/// A row of [count] cells of 96 by 130, 12 apart, which notes in [built] what it
/// builds. Its cells are stops when [stops].
Widget _cells({
  int count = 40,
  bool stops = false,
  double? arrowsOn = 72,
  EdgeInsetsDirectional inset = EdgeInsetsDirectional.zero,
  Object? generation,
  bool leavesAtEnd = false,
  List<int>? built,
}) => NfCellRow(
  id: 'cells',
  itemCount: count,
  cellWidth: 96,
  height: 130,
  gap: 12,
  arrowsOn: arrowsOn,
  inset: inset,
  generation: generation,
  leavesAtEnd: leavesAtEnd,
  itemBuilder: (context, i) {
    built?.add(i);
    final face = ColoredBox(
      color: context.nf.colors.surface3,
      child: Center(child: Text('Cell $i')),
    );
    return KeyedSubtree(
      key: ValueKey('cell.$i'),
      child: stops
          ? NfInteractive(
              kind: NfInteractionKind.row,
              shape: const RoundedRectangleBorder(),
              stopId: 'cells.$i',
              order: i,
              onTap: () {},
              builder: (_, _) => face,
            )
          : face,
    );
  },
);

/// [row] between two buttons, each a stop.
Widget _between(Widget row) => FocusGroup(
  id: 'page',
  kind: FocusGroupKind.list,
  child: Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      NfButton(
        label: 'Above',
        onPressed: () {},
        stopId: 'above',
        autofocus: true,
      ),
      row,
      NfButton(label: 'Below', onPressed: () {}, stopId: 'below'),
    ],
  ),
);

Finder _cell(int i) => find.byKey(ValueKey('cell.$i'), skipOffstage: false);

final Finder _start = find.byKey(const ValueKey('nf.arrowStart'));
final Finder _end = find.byKey(const ValueKey('nf.arrowEnd'));

ScrollPosition _scroll(WidgetTester tester) => tester
    .state<ScrollableState>(
      find.descendant(
        of: find.byType(NfCellRow),
        matching: find.byType(Scrollable),
      ),
    )
    .position;

void main() {
  testWidgets('each cell has just the size it was given, the gap lies between '
      'them, and the first starts on the gutter inside the inset', (
    tester,
  ) async {
    for (final direction in TextDirection.values) {
      await pumpKit(
        tester,
        Align(
          alignment: Alignment.topCenter,
          child: _cells(inset: const EdgeInsetsDirectional.only(start: 30)),
        ),
        direction: direction,
      );
      final row = tester.getRect(find.byType(NfCellRow));
      expect(row.size, const Size(390, 130), reason: '$direction');
      final first = tester.getRect(_cell(0)), second = tester.getRect(_cell(1));
      expect([first.size, second.size], [const Size(96, 130), first.size]);
      const from = 30.0 + 20;
      expect(
        direction == TextDirection.ltr
            ? [first.left, second.left - first.right]
            : [390 - first.right, first.left - second.right],
        [from, 12.0],
        reason: '$direction',
      );
    }
  });

  testWidgets('the last cell ends on the gutter inside the inset', (
    tester,
  ) async {
    await pumpKit(
      tester,
      _cells(count: 12, inset: const EdgeInsetsDirectional.only(end: 30)),
    );
    final scroll = _scroll(tester);
    scroll.jumpTo(scroll.maxScrollExtent);
    await tester.pump();
    expect(tester.getRect(_cell(11)).right, 390 - 30 - 20);
  });

  testWidgets('it builds the cells in view and one more past each edge, and '
      'lets the others go', (tester) async {
    final built = <int>[];
    await pumpKit(tester, _cells(count: 200, built: built));
    expect(built, [0, 1, 2, 3, 4]);
    _scroll(tester).jumpTo(20 * 108);
    await tester.pump();
    expect(_cell(0), findsNothing);
    expect(_cell(20), findsOneWidget);
    expect(built.length, lessThan(15));
  });

  testWidgets('with a generation it keeps its cells until that changes or the '
      'count shrinks', (tester) async {
    final built = <int>[];
    late StateSetter rebuild;
    Object? made;
    var cells = 8;
    await pumpKit(
      tester,
      StatefulBuilder(
        builder: (context, setState) {
          rebuild = setState;
          return _cells(count: cells, generation: made, built: built);
        },
      ),
    );
    Future<List<int>> show({required Object? generation, int count = 8}) async {
      built.clear();
      rebuild(() {
        made = generation;
        cells = count;
      });
      await tester.pump();
      return [...built];
    }

    expect(await show(generation: ('en', 1)), [0, 1, 2, 3, 4]);
    // Another value that is equal, and a longer list.
    expect(await show(generation: ('en', 1)), isEmpty);
    expect(await show(generation: ('en', 1), count: 12), isEmpty);
    expect(await show(generation: ('hi', 1), count: 12), [0, 1, 2, 3, 4]);
    expect(await show(generation: ('hi', 1), count: 9), [0, 1, 2, 3, 4]);
    // And with none it builds them each time.
    expect(await show(generation: null, count: 9), [0, 1, 2, 3, 4]);
    expect(await show(generation: null, count: 9), [0, 1, 2, 3, 4]);
  });

  group('focus', () {
    for (final preset in [FormFactorPreset.desktop, FormFactorPreset.tv]) {
      testWidgets(
        '${preset.name}: the arrows and Tab go past a row whose cells '
        'are no stops',
        (tester) async {
          await pumpKit(tester, _between(_cells()), preset: preset);
          expect(focusedStopId(), 'above');
          await press(tester, 'D');
          expect(focusedStopId(), 'below');
          await press(tester, 'U');
          expect(focusedStopId(), 'above');
          await tester.sendKeyEvent(LogicalKeyboardKey.tab);
          await tester.pump();
          expect(focusedStopId(), 'below');
          expect(_scroll(tester).pixels, 0);
        },
      );
    }

    testWidgets('cells that are stops are walked, and the last one is found '
        'again, also when the row has let it go', (tester) async {
      await pumpKit(
        tester,
        _between(_cells(stops: true)),
        preset: FormFactorPreset.desktop,
      );
      await press(tester, 'D${'R' * 20}');
      expect(focusedStopId(), 'cells.20');
      await press(tester, 'U');
      _scroll(tester).jumpTo(0);
      await tester.pumpAndSettle();
      expect(_cell(20), findsNothing);
      await press(tester, 'D');
      expect(focusedStopId(), 'cells.20');
    });
  });

  group('a pointer', () {
    testWidgets(
      'gets arrows in the middle of what they are centred on, else of '
      'the whole cell',
      (tester) async {
        for (final (arrowsOn, middle) in [(72.0, 36.0), (null, 65.0)]) {
          await pumpKit(
            tester,
            Align(
              alignment: Alignment.topCenter,
              child: _cells(arrowsOn: arrowsOn),
            ),
            preset: FormFactorPreset.desktop,
          );
          await hover(tester, _cell(1));
          expect(_start, findsNothing);
          final row = tester.getRect(find.byType(NfCellRow));
          expect(tester.getCenter(_end).dy - row.top, middle);
        }
      },
    );

    testWidgets('scrolls it by what is in view less a cell, and with the wheel '
        'and Shift', (tester) async {
      await pumpKit(tester, _cells(), preset: FormFactorPreset.desktop);
      await hover(tester, _cell(1));
      await tester.tap(_end);
      await tester.pumpAndSettle();
      final gutter = tester.element(find.byType(NfCellRow)).nf.spacing.gutter;
      final page = 1440 - 2 * gutter - 108;
      expect(_scroll(tester).pixels, page);
      expect(_start, findsOneWidget);

      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      tester.binding.handlePointerEvent(
        PointerScrollEvent(
          position: tester.getCenter(find.byType(NfCellRow)),
          scrollDelta: const Offset(0, 80),
        ),
      );
      await tester.pumpAndSettle();
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      expect(_scroll(tester).pixels, page + 80);
    });

    testWidgets('gets no arrows on a phone held upright', (tester) async {
      await pumpKit(tester, _cells());
      await hover(tester, _cell(1));
      expect(_end, findsNothing);
    });
  });

  testWidgets(
    'the end arrow stays on its last cell, and goes on to what stands '
    'after the row when it leaves at its end',
    (tester) async {
      for (final leaves in [false, true]) {
        await pumpKit(
          tester,
          FocusGroup(
            key: ValueKey(leaves),
            id: 'band',
            kind: FocusGroupKind.band,
            child: Row(
              children: [
                NfButton(
                  label: 'Before',
                  onPressed: () {},
                  stopId: 'before',
                  autofocus: true,
                ),
                SizedBox(
                  width: 260,
                  child: _cells(count: 2, stops: true, leavesAtEnd: leaves),
                ),
                NfButton(label: 'After', onPressed: () {}, stopId: 'after'),
              ],
            ),
          ),
          preset: FormFactorPreset.tv,
        );
        await tester.pump();
        expectFocus('before');
        await press(tester, 'RR');
        expectFocus('cells.1');
        await press(tester, 'R');
        expectFocus(leaves ? 'after' : 'cells.1');
      }
    },
  );

  testWidgets('a row that its page builds anew is where it was', (
    tester,
  ) async {
    late StateSetter rebuild;
    var isThere = true;
    await pumpKit(
      tester,
      StatefulBuilder(
        builder: (context, setState) {
          rebuild = setState;
          return isThere ? _cells() : const SizedBox.shrink();
        },
      ),
    );
    _scroll(tester).jumpTo(500);
    await tester.pump();
    rebuild(() => isThere = false);
    await tester.pump();
    rebuild(() => isThere = true);
    await tester.pump();
    expect(_scroll(tester).pixels, 500);
  });

  kitGolden(
    'nf_cell_row',
    () => Column(
      mainAxisSize: MainAxisSize.min,
      spacing: 24,
      children: [
        _cells(count: 3),
        _cells(inset: const EdgeInsetsDirectional.only(start: 40)),
      ],
    ),
  );
}
