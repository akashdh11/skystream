// A list whose rows have changed their height while the page was at its foot, and
// a page that then goes to its start in one step (phase 4: the page that came to
// rest too low). Rows that have shrunk never moved it: they stand here for where
// each row is then.
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/features/title/presentation/settled_sliver_list.dart';

const int _count = 20;

void main() {
  late ScrollController scroll;
  late ValueNotifier<double> height;

  setUp(() {
    scroll = ScrollController();
    height = ValueNotifier(100);
    addTearDown(scroll.dispose);
    addTearDown(height.dispose);
  });

  /// A page in a window 600 high: [head] of something, and twenty rows.
  Future<void> pump(WidgetTester tester, {required double head}) =>
      tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: CustomScrollView(
            controller: scroll,
            physics: const BouncingScrollPhysics(),
            slivers: [
              SliverToBoxAdapter(child: SizedBox(height: head)),
              SettledSliverList.builder(
                itemCount: _count,
                itemBuilder: (_, index) => ValueListenableBuilder(
                  key: ValueKey(index),
                  valueListenable: height,
                  builder: (_, height, _) => SizedBox(height: height),
                ),
              ),
            ],
          ),
        ),
      );

  double topOf(WidgetTester tester, int row) =>
      tester.getTopLeft(find.byKey(ValueKey(row))).dy;

  /// The page goes to its foot, the rows become [to] high there, and it goes to
  /// [start] in one step.
  Future<void> changeAtTheFoot(
    WidgetTester tester,
    double to, {
    required double start,
  }) async {
    scroll.jumpTo(scroll.position.maxScrollExtent);
    await tester.pump();
    expect(find.byKey(const ValueKey(0)), findsNothing);
    height.value = to;
    await tester.pump();
    scroll.jumpTo(start);
    await tester.pump();
    expect(tester.takeException(), isNull);
  }

  for (final to in [103.0, 180.0, 60.0]) {
    for (final (where, head) in [
      ('far under the view', 2000.0),
      ('a little under it', 700.0),
      ('in it', 300.0),
    ]) {
      testWidgets(
        'rows that are $to high since, $where: the page stands at its '
        'start',
        (tester) async {
          await pump(tester, head: head);
          await changeAtTheFoot(tester, to, start: 0);
          expect(scroll.offset, 0);
          // And every row where it belongs.
          scroll.jumpTo(head - 100);
          await tester.pump();
          for (final row in [0, 1, 2]) {
            expect(topOf(tester, row), 100 + row * to, reason: 'row $row');
          }
        },
      );
    }

    testWidgets(
      'rows that are $to high since: the page goes to the head of the '
      'list, and stands there',
      (tester) async {
        await pump(tester, head: 700);
        await changeAtTheFoot(tester, to, start: 700);
        expect(scroll.offset, 700);
        expect(topOf(tester, 0), 0);
        expect(topOf(tester, 1), to);
      },
    );

    testWidgets('rows that are $to high since: pulled far past its start, the '
        'page comes back to it', (tester) async {
      await pump(tester, head: 300);
      await changeAtTheFoot(tester, to, start: -3000);
      expect(scroll.offset, -3000);
      var last = scroll.offset;
      for (var frame = 0; frame < 200; frame++) {
        await tester.pump(const Duration(milliseconds: 16));
        expect(tester.takeException(), isNull, reason: 'frame $frame');
        expect(scroll.offset, greaterThanOrEqualTo(last - 0.01));
        last = scroll.offset;
      }
      expect(last, closeTo(0, 0.5));
      expect(topOf(tester, 0), closeTo(300, 0.5));
      expect(topOf(tester, 1), closeTo(300 + to, 0.5));
    });
  }
}
