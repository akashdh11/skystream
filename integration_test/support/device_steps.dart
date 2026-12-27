/// The device suites' shared steps (plan 3G, Task 3G-17; Ruling 3G-26, M8;
/// Ruling 3H-42's carry), each shaped as the suites used their own copies:
/// - [pumpUntil]: pumps until a condition holds, running a step of the
///   caller's before each pump when given, and fails at its timeout naming
///   what it waited for and the texts on screen;
/// - [keepAwake]: keeps the Mac's display awake while the app runs;
/// - [holdTouch]: a touch held on a target, with the pass-on (Ruling 3H-51);
/// - [typeInto]: text entered into a field as the onscreen keyboard enters
///   it, and the screen settled, or a failure that names what was typed;
/// - [typeWithAction]: text written into a field opened holding text and an
///   action sent, in one turn (Ruling 3T-62).
///
/// The core loop, the title kinds suite, Home's screen suite and Search's
/// screen suite use them. home_data, home_upgrade and synced_row keep their
/// own copies, carried to the next plan that edits them (Ruling 3G-26).
///
/// They run under the binding a suite installs, `flutter test -d`'s live one
/// on a device, and on the host under two: flutter_test's own, whose clock is
/// the fake one its pumps move (`device_steps_test.dart`), and a live one
/// with no test text input, as a device's has it
/// (`device_steps_live_test.dart`; Ruling 3G-117). [pumpUntil] times its wait
/// by a monotonic watch on a live binding and by the binding's clock on any
/// other (Ruling 3G-116); [typeInto]'s settling goes by the binding's clock,
/// as `pumpAndSettle` does.
// keepAwake's failure line is the suite's log, as the copies printed theirs.
// ignore_for_file: avoid_print
library;

import 'dart:async';
import 'dart:io';

import 'package:flutter/widgets.dart' show FlutterError, Text;
import 'package:flutter_test/flutter_test.dart';

/// How long a wait looks before it looks again, and the pump between.
const _step = Duration(milliseconds: 100);

/// How many of the texts on screen a wait that times out names.
const _shownTexts = 60;

/// How long [typeInto] lets the screen take to settle: [pumpUntil]'s own
/// default, so a screen that never settles fails the step within a suite's
/// guard, never at flutter_test's 10 minutes.
const _settleBound = Duration(seconds: 30);

/// Pumps every 100 ms until [done] holds, and returns at the first look that
/// sees it. [between], when given, runs before each pump, as the core loop's
/// re-scroll does (`core_loop_test.dart`'s `_scrollTo`). At [timeout] it
/// fails with a [TestFailure] naming [reason], what it waited for, and up to
/// 60 of the texts on screen (Ruling 3G-26; M8), as the core loop's own copy
/// did.
///
/// It times the wait by one of two watches (Ruling 3G-116):
/// - on a live binding, a device's, by a monotonic [Stopwatch], as the
///   suites' own copies did: a device's wall clock can jump during a wait,
///   as an emulator's does when it syncs its time after the host wakes, and
///   a wait timed by it would end early or late;
/// - on any other binding, the host's, by the binding's clock
///   (`clock.stopwatch()`), the fake one its pumps move, so a host test's
///   timeouts take no real time and come out the same on every run.
Future<void> pumpUntil(
  WidgetTester tester,
  bool Function() done, {
  Duration timeout = const Duration(seconds: 30),
  String? reason,
  Future<void> Function()? between,
}) async {
  final watch = tester.binding is LiveTestWidgetsFlutterBinding
      ? (Stopwatch()..start())
      : (tester.binding.clock.stopwatch()..start());
  while (!done()) {
    if (watch.elapsed >= timeout) {
      throw TestFailure(
        'Timed out after ${timeout.inSeconds} s waiting for '
        '${reason ?? 'its condition'}. On screen: ${_textsOnScreen()}',
      );
    }
    if (between != null) await between();
    await tester.pump(_step);
  }
}

/// Up to 60 of the texts on screen, ` | ` between them: what a step that
/// fails names, so its failure shows where the screen stood.
String _textsOnScreen() => find
    .byType(Text)
    .evaluate()
    .map((element) => (element.widget as Text).data)
    .whereType<String>()
    .take(_shownTexts)
    .join(' | ');

/// Keeps the Mac's display awake while the app runs: a pump waits for a
/// frame, and on a Mac frames stop while the display sleeps
/// (`integration_test/cloudstream/support.dart`), the app's first frame
/// among them. On macOS it starts `/usr/bin/caffeinate -di -w <pid>`,
/// detached and not waited for, so it goes with the app's process; a start
/// that fails prints `DEVICE_AWAKE not kept, the display may sleep: <error>`.
/// Elsewhere it does nothing (Ruling 3G-26; M8). A suite calls it once, as
/// its test begins.
void keepAwake() {
  if (!Platform.isMacOS) return;
  unawaited(
    Process.start('/usr/bin/caffeinate', [
      '-di',
      '-w',
      '$pid',
    ], mode: ProcessStartMode.detached).then(
      (_) {},
      onError: (Object error) =>
          print('DEVICE_AWAKE not kept, the display may sleep: $error'),
    ),
  );
}

/// A touch held on [target]'s centre for [hold], a second unless given, then
/// [during], when given, with the touch still down, then lifted, and a frame
/// pumped (Ruling 3G-26). A suite whose long press must follow the person's
/// own Touch and hold delay passes it as [hold], as Home's screen suite
/// passes `InputModality.longPressTimeout` and 300 ms more; the default is
/// twice `kLongPressTimeout`, which is no constant (M8).
///
/// While the touch is held, from before it goes down to after the lift, a
/// live binding, as a device's is, passes device-path pointer events on to
/// the app (`shouldPropagateDevicePointerEvents`; Ruling 3H-51). The one
/// that counts is the cancel the root navigator's push sends the touch as a
/// long press opens a menu, a route, while the finger is down
/// (`NavigatorState._cancelActivePointers`), from a microtask outside the
/// test's own dispatch: a person's own touch gets it, and it frees the
/// target's recognizers for a later tap. Without the pass-on the live binding
/// keeps that cancel from the app, and the later tap on the target is
/// swallowed (`synced_row_test.dart`'s phone steps). Any other binding, as the
/// host's, hands the cancel to the app, and nothing is set. For the hold
/// alone, never suite-wide: on macOS a pass-on would let the host's real
/// mouse reach the app. The binding's own value comes back in a `finally`,
/// whatever fails in between.
Future<void> holdTouch(
  WidgetTester tester,
  Finder target, {
  Duration hold = const Duration(seconds: 1),
  Future<void> Function()? during,
}) async {
  final binding = tester.binding;
  final live = binding is LiveTestWidgetsFlutterBinding;
  final own = binding.shouldPropagateDevicePointerEvents;
  if (live) binding.shouldPropagateDevicePointerEvents = true;
  try {
    final touch = await tester.startGesture(tester.getCenter(target));
    await tester.pump(hold);
    if (during != null) await during();
    await touch.up();
    await tester.pump();
  } finally {
    if (live) binding.shouldPropagateDevicePointerEvents = own;
  }
}

/// Enters [text] into [field], an `EditableText` or a widget with one under
/// it, as the onscreen keyboard enters it (`WidgetTester.enterText`), which
/// the field's `onChanged` hears; then pumps until the screen has settled,
/// no frame owed, within 30 s (Ruling 3G-26). A screen that hasn't settled
/// by then, as one with an animation that runs on, fails the step with a
/// [TestFailure] that names the text typed, [field]'s finder and up to 60 of
/// the texts on screen, as [pumpUntil]'s failure does, in place of
/// `pumpAndSettle`'s bare error (Task 3G-17's review, M5).
///
/// The text goes through flutter_test's own text input, which a device's live
/// binding leaves unregistered: it reaches the field's connection to the
/// platform's keyboard under the client id debug builds accept from tests,
/// as `flutter test -d` builds the suites. The field needs that connection
/// first, as a tap in it gives it: `enterText` asks for one only for another
/// field than the last it entered text into, so a suite taps the field, as a
/// person does, before typing into it again.
///
/// Its text reaches the framework alone: the engine's copy of the field, the
/// one the platform's keyboard reads, keeps the text the field held. A
/// keyboard that starts its input on a field opened holding text can set its
/// own state over that text a moment later, as a TV's keyboard does, and so
/// write over this text before an action that follows it. [typeWithAction]
/// writes the text and sends the action in one turn (Ruling 3T-62).
Future<void> typeInto(WidgetTester tester, Finder field, String text) async {
  await tester.enterText(field, text);
  try {
    await tester.pumpAndSettle(
      _step,
      EnginePhase.sendSemanticsUpdate,
      _settleBound,
    );
  } on FlutterError catch (error) {
    // pumpAndSettle's own failure: its bound passed with a frame still owed.
    throw TestFailure(
      'The screen did not settle within ${_settleBound.inSeconds} s once '
      '"$text" was typed into the ${field.describeMatch(Plurality.one)} '
      '(${error.message}). On screen: ${_textsOnScreen()}',
    );
  }
}

/// Enters [text] into [field] and sends [action] in one turn, with nothing
/// between them that a keyboard's update could land in (Ruling 3T-62). It
/// asks for the keyboard as `WidgetTester.enterText` does
/// (`WidgetTester.showKeyboard`), then writes [text] to the field's
/// connection (`TestTextInput.enterText`) and sends [action]
/// (`TestTextInput.receiveAction`) with nothing awaited between them, and
/// pumps one frame. The action's handler runs inside the call that sends it,
/// so no frame and no platform message comes between the text and the
/// action: a keyboard's own state that lands before the text is replaced by
/// it, and one that lands after finds the answer given.
///
/// A suite uses it for a field whose connection opened holding text,
/// followed by an action, as the system keyboard's entry on a TV opens
/// holding Search's field's text: a TV's keyboard sets its own state over
/// that text a moment after it starts its input, which can write over
/// [typeInto]'s text before the action. No frame comes between the text and
/// the action, so a step that must see the typed text settle before it acts
/// isn't one for it: [typeInto] is.
Future<void> typeWithAction(
  WidgetTester tester,
  Finder field,
  String text,
  TextInputAction action,
) async {
  await tester.showKeyboard(field);
  // One turn: enterText is synchronous, and the action's handler runs
  // inside receiveAction's call, before any frame or platform message.
  tester.testTextInput.enterText(text);
  await tester.testTextInput.receiveAction(action);
  await tester.pump();
}
