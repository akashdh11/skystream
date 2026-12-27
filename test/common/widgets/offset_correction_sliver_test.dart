// Plan 2J (Task 2J-9's fix round 1; Ruling 2J-53, I2): the offset-correction
// sliver that Search's sections (Ruling 2J-25, C-I2) and the sources panel
// keep their anchor with. A new serial moves its viewport's offset by its
// amount, once, in the layout it is laid out in, and notifies no scroll; the
// same serial built again moves nothing; moves asked for before a layout add
// up.
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/common/widgets/offset_correction_sliver.dart';

/// A list of a hundred rows 50 high under the sliver, its serial and amount
/// set by the [_List.set] its builder hands out.
class _List extends StatefulWidget {
  const _List({required this.controller, required this.onScroll});

  final ScrollController controller;
  final VoidCallback onScroll;

  @override
  State<_List> createState() => _ListState();
}

class _ListState extends State<_List> {
  int serial = 0;
  double amount = 0;

  void ask(int serial, double amount) => setState(() {
    this.serial = serial;
    this.amount = amount;
  });

  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: TextDirection.ltr,
    child: NotificationListener<ScrollNotification>(
      onNotification: (_) {
        widget.onScroll();
        return false;
      },
      child: CustomScrollView(
        controller: widget.controller,
        slivers: [
          OffsetCorrectionSliver(serial: serial, amount: amount),
          SliverFixedExtentList.builder(
            itemExtent: 50,
            itemCount: 100,
            itemBuilder: (_, index) => Text('$index'),
          ),
        ],
      ),
    ),
  );
}

void main() {
  late ScrollController controller;
  late int scrolls;

  Future<_ListState> pumpList(WidgetTester tester) async {
    controller = ScrollController();
    addTearDown(controller.dispose);
    scrolls = 0;
    await tester.pumpWidget(
      _List(controller: controller, onScroll: () => scrolls++),
    );
    return tester.state<_ListState>(find.byType(_List));
  }

  testWidgets('a new serial moves the offset by its amount, once, and '
      'notifies no scroll', (tester) async {
    final list = await pumpList(tester);
    expect(controller.offset, 0);

    list.ask(1, 120);
    await tester.pump();
    expect(controller.offset, 120);
    expect(find.text('2'), findsOneWidget, reason: 'row 2 is at the top');
    expect(scrolls, 0);

    // Built again with the same serial: nothing moves.
    list.ask(1, 120);
    await tester.pump();
    expect(controller.offset, 120);

    // A new one moves it again, either way.
    list.ask(2, -70);
    await tester.pump();
    expect(controller.offset, 50);
    expect(scrolls, 0);
  });

  testWidgets('moves asked for before a layout add up', (tester) async {
    final list = await pumpList(tester);
    // Two builds, and one layout after them.
    list.ask(1, 30);
    tester.binding.buildOwner!.buildScope(tester.binding.rootElement!);
    list.ask(2, 40);
    await tester.pump();
    expect(controller.offset, 70);
  });
}
