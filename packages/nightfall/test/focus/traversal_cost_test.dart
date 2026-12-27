import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart';
import 'package:sky_test/sky_test.dart';

Widget _page(int rows) => FocusGroup(
  id: 'page',
  kind: FocusGroupKind.list,
  child: ListView(
    scrollCacheExtent: const ScrollCacheExtent.pixels(100000),
    children: [
      for (var r = 0; r < rows; r++)
        FocusGroup(
          id: 'row$r',
          kind: FocusGroupKind.row,
          order: r,
          child: SizedBox(
            height: 120,
            child: ListView(
              scrollDirection: Axis.horizontal,
              scrollCacheExtent: const ScrollCacheExtent.pixels(100000),
              children: [
                for (var c = 0; c < 20; c++)
                  TestStop(
                    'r$r-c$c',
                    order: c,
                    autofocus: r == 0 && c == 0,
                    size: const Size(80, 110),
                  ),
              ],
            ),
          ),
        ),
    ],
  ),
);

void main() {
  testWidgets('the cost of a press does not grow with the page', (
    tester,
  ) async {
    Future<List<int>> visits(int rows) async {
      await pumpNf(tester, _page(rows), preset: FormFactorPreset.tv);
      final engine = FocusEngine.of(
        tester.element(find.byType(ListView).first),
      );
      return [
        for (final k in ['R', 'D', 'L', 'U'])
          await press(tester, k).then((_) => engine.debugLastPress.visited),
      ];
    }

    final small = await visits(4);
    final large = await visits(40); // 800 stops mounted
    expect(large, small);
    expect(small, everyElement(lessThanOrEqualTo(3)));
  });

  // The tests below pin what the brief states in prose: the work of a press is
  // bounded by the group it is in and the children of the groups it crosses,
  // never by the route.

  testWidgets('a move by order measures no box at all', (tester) async {
    await pumpNf(tester, _page(40), preset: FormFactorPreset.tv);
    final engine = FocusEngine.of(tester.element(find.byType(ListView).first));
    for (final key in ['R', 'R', 'D', 'U', 'L']) {
      await press(tester, key);
      expect(engine.debugLastPress.visited, 0, reason: key);
    }
    // Up went back to the card the first row remembers.
    expectFocus('r0-c1');
  });

  testWidgets(
    'a search in a grid measures the stop and the grid\'s children, however many stops the route has',
    (tester) async {
      Future<int> visitedGoingDown(int others) async {
        await pumpNf(
          tester,
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              FocusGroup(
                id: 'grid',
                kind: FocusGroupKind.grid,
                child: SizedBox(
                  width: 330,
                  child: Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: [
                      for (var i = 0; i < 6; i++)
                        TestStop(
                          'g$i',
                          order: i,
                          autofocus: i == 1,
                          size: const Size(100, 60),
                        ),
                    ],
                  ),
                ),
              ),
              Expanded(
                child: ListView(
                  scrollCacheExtent: const ScrollCacheExtent.pixels(100000),
                  children: [
                    for (var i = 0; i < others; i++)
                      TestStop('o$i', size: const Size(100, 20)),
                  ],
                ),
              ),
            ],
          ),
          preset: FormFactorPreset.tv,
        );
        await press(tester, 'D');
        expectFocus('g4');
        return FocusEngine.of(tester.element(find.byType(Wrap)))
            .debugLastPress
            .visited;
      }

      expect(await visitedGoingDown(10), 6);
      expect(await visitedGoingDown(200), 6);
    },
  );

  testWidgets(
    'a search at the root measures a group once, not the stops inside it',
    (tester) async {
      await pumpNf(
        tester,
        Column(
          children: [
            const TestStop('header', autofocus: true, size: Size(200, 40)),
            Expanded(
              child: FocusGroup(
                id: 'list',
                kind: FocusGroupKind.list,
                child: ListView(
                  scrollCacheExtent: const ScrollCacheExtent.pixels(100000),
                  children: [
                    for (var i = 0; i < 100; i++)
                      TestStop('row$i', order: i, size: const Size(200, 40)),
                  ],
                ),
              ),
            ),
          ],
        ),
        preset: FormFactorPreset.tv,
      );
      await press(tester, 'D');
      expectFocus('row0');
      expect(
        FocusEngine.of(tester.element(find.byType(ListView)))
            .debugLastPress
            .visited,
        2,
        reason: 'the header and the list',
      );
    },
  );
}
