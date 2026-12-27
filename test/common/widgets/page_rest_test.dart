// Plan 3S, Task 3S-10 (decision 21): a page tells its rows when it rests, so
// that a fast scroll asks for none of those it only passes.
import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/common/widgets/page_rest.dart';

void main() {
  testWidgets('a page nobody has scrolled rests: a row asks at once', (
    tester,
  ) async {
    final rest = PageRest();
    addTearDown(rest.dispose);
    var asked = 0;
    final forget = rest.whenAtRest(() => asked++);
    expect(asked, 1);
    forget();
    expect(asked, 1);
  });

  testWidgets('while it scrolls nothing is asked; 150 ms after its last step '
      'what still waits asks, once and in its order', (tester) async {
    final rest = PageRest();
    addTearDown(rest.dispose);
    final asked = <int>[];
    rest.moved();
    final forget = [
      for (var row = 0; row < 4; row++) rest.whenAtRest(() => asked.add(row)),
    ];
    // A held key's steps, each before the page has come to rest.
    for (var step = 0; step < 10; step++) {
      await tester.pump(const Duration(milliseconds: 149));
      expect(asked, isEmpty, reason: 'step $step');
      rest.moved();
    }
    // Two rows have gone past by then.
    forget[0]();
    forget[2]();
    await tester.pump(const Duration(milliseconds: 149));
    expect(asked, isEmpty);
    await tester.pump(const Duration(milliseconds: 1));
    expect(asked, [1, 3]);

    // At rest again: a row that comes now asks at once, and none asks twice.
    rest.whenAtRest(() => asked.add(9));
    expect(asked, [1, 3, 9]);
    forget[1]();
    await tester.pump(const Duration(seconds: 1));
    expect(asked, [1, 3, 9]);
  });

  testWidgets('what asks may scroll the page and have another wait', (
    tester,
  ) async {
    final rest = PageRest();
    addTearDown(rest.dispose);
    final asked = <String>[];
    rest
      ..moved()
      ..whenAtRest(() {
        asked.add('first');
        rest
          ..moved()
          ..whenAtRest(() => asked.add('later'));
      })
      ..whenAtRest(() => asked.add('second'));
    await tester.pump(const Duration(milliseconds: 150));
    expect(asked, ['first', 'second']);
    await tester.pump(const Duration(milliseconds: 150));
    expect(asked, ['first', 'second', 'later']);
  });

  testWidgets('a page that is gone calls nothing', (tester) async {
    final rest = PageRest();
    var asked = 0;
    rest
      ..moved()
      ..whenAtRest(() => asked++)
      ..dispose();
    await tester.pump(const Duration(seconds: 1));
    expect(asked, 0);
  });
}
