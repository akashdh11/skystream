// The device suites' shared steps under a live binding, on the host (plan 3G,
// Task 3G-17's fix round; Ruling 3G-117). A device suite runs under
// `flutter test -d`'s IntegrationTestWidgetsFlutterBinding, a
// LiveTestWidgetsFlutterBinding that leaves flutter_test's own text input
// unregistered. This file installs a LiveTestWidgetsFlutterBinding that does
// the same, so the steps take a device's branches here, where
// device_steps_test.dart's plain binding takes the others:
// - holdTouch sets the pass-on (Ruling 3H-51) from before its touch goes
//   down until after the lift, and then puts the binding's own value back, in
//   a `finally`, so also when `during` throws. No device run reaches that
//   path: no suite passes `during`;
// - typeInto types into a field with no test text input, through the client
//   id debug builds take from tests, and the field's onChanged hears it. What
//   a real keyboard does with its own state stays the device round's;
// - pumpUntil times its wait by a monotonic watch (Rulings 3G-116 and
//   3G-117): the binding's clock here is the wall clock plus a jump the case
//   moves, as a device's wall clock can jump mid-wait, and a jump of an hour
//   ends no wait.
@Timeout(Duration(seconds: 60))
library;

import 'package:clock/clock.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../integration_test/support/device_steps.dart';

/// A live binding that leaves flutter_test's own text input unregistered, as
/// `IntegrationTestWidgetsFlutterBinding` does on a device, and whose clock
/// the cases can move.
final class _DeviceLike extends LiveTestWidgetsFlutterBinding {
  @override
  bool get registerTestTextInput => false;

  /// How far the binding's clock runs ahead of the wall clock: zero unless a
  /// case moves it, and a case that moves it puts it back in a `finally`.
  Duration jump = Duration.zero;

  @override
  Clock get clock => Clock(() => DateTime.now().add(jump));
}

/// A 100 dp square, keyed `target`, that tells [heard] the kind of change of
/// each pointer event it gets: down, up or cancel.
Widget _target(void Function(String change) heard) => Directionality(
  textDirection: TextDirection.ltr,
  child: Center(
    child: Listener(
      onPointerDown: (_) => heard('down'),
      onPointerUp: (_) => heard('up'),
      onPointerCancel: (_) => heard('cancel'),
      child: const SizedBox(
        key: ValueKey('target'),
        width: 100,
        height: 100,
        child: ColoredBox(color: Color(0xFF000000)),
      ),
    ),
  ),
);

void main() {
  final binding = _DeviceLike();
  final target = find.byKey(const ValueKey('target'));

  testWidgets('under a live binding, holdTouch sets the pass-on for its hold '
      'alone and puts it back', (tester) async {
    expect(
      binding.shouldPropagateDevicePointerEvents,
      isFalse,
      reason:
          "a live binding keeps a device's own pointer events from the app "
          'until it is told',
    );
    // The pass-on as each event of the touch reaches the app.
    final passOn = <String, bool>{};
    await tester.pumpWidget(
      _target(
        (change) => passOn[change] = binding.shouldPropagateDevicePointerEvents,
      ),
    );
    bool? held;
    await holdTouch(
      tester,
      target,
      hold: const Duration(milliseconds: 100),
      during: () async => held = binding.shouldPropagateDevicePointerEvents,
    );

    expect(passOn.keys, [
      'down',
      'up',
    ], reason: 'one touch, held and then lifted, never cancelled');
    expect(passOn['down'], isTrue, reason: 'set before the touch goes down');
    expect(held, isTrue, reason: 'set while the touch is held');
    expect(passOn['up'], isTrue, reason: 'still set as the touch lifts');
    expect(
      binding.shouldPropagateDevicePointerEvents,
      isFalse,
      reason: "the binding's own value is back once the hold is over",
    );
  });

  testWidgets('under a live binding, holdTouch puts the pass-on back when '
      'during throws', (tester) async {
    await tester.pumpWidget(_target((_) {}));
    final own = binding.shouldPropagateDevicePointerEvents;
    bool? held;
    Object? caught;
    try {
      await holdTouch(
        tester,
        target,
        hold: const Duration(milliseconds: 100),
        during: () async {
          held = binding.shouldPropagateDevicePointerEvents;
          throw StateError('during failed');
        },
      );
    } on StateError catch (error) {
      caught = error;
    }

    expect(held, isTrue, reason: 'set while the touch is held');
    expect(
      caught,
      isA<StateError>(),
      reason: "during's own error comes out of the step",
    );
    expect(
      binding.shouldPropagateDevicePointerEvents,
      own,
      reason:
          "the binding's own value is back even when during throws: the "
          'step puts it back in a finally',
    );
  });

  testWidgets('under a live binding with no test text input, typeInto types '
      'into a field and its onChanged hears the text', (tester) async {
    expect(
      tester.testTextInput.isRegistered,
      isFalse,
      reason: "flutter_test's own text input is unregistered, as on a device",
    );
    final controller = TextEditingController();
    addTearDown(controller.dispose);
    final changed = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Material(
          child: TextField(controller: controller, onChanged: changed.add),
        ),
      ),
    );
    // A tap gives the field its connection to the keyboard, as a person's
    // does, and as the suites tap a field before they type into it.
    await tester.tap(find.byType(TextField));
    await tester.pump();

    await typeInto(tester, find.byType(TextField), 'Stand');

    expect(
      controller.text,
      'Stand',
      reason:
          'the text reaches the field through the client id debug builds '
          'take from tests',
    );
    expect(changed, [
      'Stand',
    ], reason: "the field's onChanged hears it, as Search's field needs");
  });

  testWidgets("under a live binding, a jump of the clock ends no pumpUntil's "
      'wait', (tester) async {
    await tester.pumpWidget(
      const Directionality(
        textDirection: TextDirection.ltr,
        child: Text('waiting'),
      ),
    );
    // The condition holds at the fourth look. Before each pump the binding's
    // clock jumps an hour ahead of the wall clock: a watch read from that
    // clock would see the 10 s timeout long past at the first look and fail.
    var looks = 0;
    Object? failed;
    try {
      await pumpUntil(
        tester,
        () => ++looks > 3,
        timeout: const Duration(seconds: 10),
        reason: 'three looks',
        between: () async => binding.jump = const Duration(hours: 1),
      );
    } on TestFailure catch (error) {
      failed = error;
    } finally {
      binding.jump = Duration.zero;
    }

    expect(
      failed,
      isNull,
      reason:
          "the binding's clock jumped an hour, and the wait went on: on a "
          'device pumpUntil times its wait by a monotonic watch',
    );
    expect(looks, 4, reason: 'it returns at the first look that sees it');
  });
}
