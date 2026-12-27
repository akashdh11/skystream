import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart' show DeviceClass, NfTheme;
import 'package:sky_test/sky_test.dart' show pumpNf;
import 'package:skystream/common/widgets/busy_for_a_turn.dart';

// The owner, 29 December 2026: Refresh is the loader itself, and turns once at least.

void main() {
  testWidgets('work that is done at once keeps its button busy for one turn, longer work for as '
      'long as it takes, and nothing is left behind', (tester) async {
    final busy = ValueNotifier(false);
    addTearDown(busy.dispose);
    final seen = <bool>[];
    await pumpNf(
      tester,
      ValueListenableBuilder(
        valueListenable: busy,
        builder: (_, busy, _) => BusyForATurn(
          busy: busy,
          builder: (_, busy) {
            seen.add(busy);
            return const SizedBox.shrink();
          },
        ),
      ),
      theme: NfTheme.build(device: DeviceClass.phone),
    );
    Future<void> now(bool value) async {
      busy.value = value;
      await tester.pump();
    }

    expect(seen, [false]);
    await now(true);
    await now(false);
    expect(seen.last, isTrue);
    await tester.pump(const Duration(milliseconds: 700));
    expect(seen.last, isTrue);
    await tester.pump(const Duration(milliseconds: 101));
    expect(seen.last, isFalse);

    await now(true);
    await tester.pump(const Duration(seconds: 5));
    expect(seen.last, isTrue);
    await now(false);
    expect(seen.last, isFalse, reason: 'it has turned long enough');

    // Again within the turn: one turn from the first press on.
    await now(true);
    await now(false);
    await tester.pump(const Duration(milliseconds: 400));
    await now(true);
    await now(false);
    await tester.pump(const Duration(milliseconds: 401));
    expect(seen.last, isFalse);

    // It goes away in the middle: no timer is left.
    await now(true);
    await tester.pumpWidget(const SizedBox());
  });
}
