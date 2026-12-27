// Plan 3G's final fix wave (Ruling 3G-102): the controller of a scroll that
// comes back at a kept offset, which the grid page and Search's results
// share. Its position starts at the offset kept, in its first frame; at the
// end when that offset lies past it, taken at the first layout, with no
// scroll notified and nothing springing back, bouncing or clamping; later
// layouts are the platform's. The offset may be given until the controller
// makes its position, as Search's list gives its own at its first build
// (Ruling 3G-122), and never after. It keeps nothing in a page's storage.
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_test/sky_test.dart' show recordOffsets;
import 'package:skystream/common/widgets/kept_offset_scroll.dart';

/// The rows' extent, and the view's: 20 rows end 400 below the top.
const double _row = 50;
const double _view = 600;

/// Pumps a list of [rows] rows [_row] high in a view [_view] high, scrolled
/// by [controller] under [physics]; [notes] gets every scroll notification.
/// A list of another controller is a list of its own, so its position takes
/// nothing from the last one's.
Future<void> _pumpList(
  WidgetTester tester,
  ScrollController controller, {
  int rows = 20,
  ScrollPhysics? physics,
  List<ScrollNotification>? notes,
}) => tester.pumpWidget(
  Directionality(
    textDirection: TextDirection.ltr,
    child: Align(
      alignment: Alignment.topLeft,
      child: SizedBox(
        width: 400,
        height: _view,
        child: NotificationListener<ScrollNotification>(
          onNotification: (note) {
            notes?.add(note);
            return false;
          },
          child: ListView.builder(
            key: ObjectKey(controller),
            controller: controller,
            physics: physics,
            itemExtent: _row,
            itemCount: rows,
            itemBuilder: (_, index) => Text('$index'),
          ),
        ),
      ),
    ),
  ),
);

void main() {
  testWidgets('starts at the offset kept, in its first frame, and keeps '
      "nothing in a page's storage", (tester) async {
    final controller = KeptOffsetController(300);
    addTearDown(controller.dispose);
    expect(controller.keepScrollOffset, isFalse);
    expect(controller.initialScrollOffset, 300);

    await _pumpList(tester, controller);
    expect(controller.offset, 300);
    expect(tester.getTopLeft(find.text('6')).dy, 0, reason: 'row 6 on top');
  });

  for (final physics in const [
    BouncingScrollPhysics(),
    ClampingScrollPhysics(),
  ]) {
    testWidgets('an offset past the end starts at the end in its first frame, '
        'notifies no scroll, and nothing springs back, under '
        '${physics.runtimeType}', (tester) async {
      final controller = KeptOffsetController(900);
      addTearDown(controller.dispose);
      final notes = <ScrollNotification>[];

      await _pumpList(tester, controller, physics: physics, notes: notes);
      const end = 20 * _row - _view;
      expect(controller.offset, end, reason: 'its first frame, at the end');
      expect(controller.position.maxScrollExtent, end);
      expect(notes, isEmpty, reason: 'no scroll notified');

      final offsets = recordOffsets(controller.position);
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(offsets, isEmpty, reason: 'nothing springs back');
      expect(controller.offset, end);
      expect(notes, isEmpty);
    });
  }

  testWidgets("later layouts are the platform's: a drag past the end "
      'overscrolls under bouncing physics, laid out there, and springs back '
      'once let go', (tester) async {
    final controller = KeptOffsetController(300);
    addTearDown(controller.dispose);
    await _pumpList(tester, controller, physics: const BouncingScrollPhysics());
    expect(controller.offset, 300);

    const end = 20 * _row - _view;
    final gesture = await tester.startGesture(
      tester.getCenter(find.byType(ListView)),
    );
    await gesture.moveBy(const Offset(0, -50));
    await gesture.moveBy(const Offset(0, -200));
    // A layout past the end: the first layout's rule would take it back.
    await tester.pump();
    expect(controller.offset, greaterThan(end), reason: 'held past the end');
    await gesture.up();
    await tester.pumpAndSettle();
    expect(controller.offset, end, reason: 'sprang back once let go');
  });

  testWidgets('an offset given before the controller makes its position is '
      'where the position starts, its end rule and all', (tester) async {
    final controller = KeptOffsetController(0);
    addTearDown(controller.dispose);
    controller.initialScrollOffset = 250;
    expect(controller.initialScrollOffset, 250);
    await _pumpList(tester, controller);
    expect(controller.offset, 250);

    final past = KeptOffsetController(0)..initialScrollOffset = 2000;
    addTearDown(past.dispose);
    await _pumpList(tester, past);
    expect(past.offset, 20 * _row - _view, reason: 'past the end: at the end');
  });

  testWidgets('an offset given once the controller has made its position is '
      'a mistake, caught in a debug build', (tester) async {
    final controller = KeptOffsetController(100);
    addTearDown(controller.dispose);
    await _pumpList(tester, controller);
    expect(() => controller.initialScrollOffset = 200, throwsAssertionError);
    expect(controller.offset, 100);
  });
}
