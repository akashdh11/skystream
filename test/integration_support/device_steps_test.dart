// The device suites' shared steps on the host (plan 3G, Task 3G-17; Ruling
// 3G-26, M8: integration_test/support/device_steps.dart), under flutter_test's
// own binding, whose clock is the fake one its pumps move:
// - pumpUntil pumps until its condition holds, and returns at the first look
//   that sees it; at its timeout it fails, naming its reason and up to 60 of
//   the texts on screen; with between, it runs it before each pump, until
//   the condition holds;
// - holdTouch holds a touch on its target for its hold, a second unless
//   given, runs during while the touch is still down, then lifts it. Under
//   this binding, which is no live one, it leaves every binding value as it
//   was: the live binding's pass-on (Ruling 3H-51) is the device suites' to
//   prove;
// - typeInto enters its text into the field as the onscreen keyboard does,
//   and pumps until the screen settles; a screen that never settles fails
//   the step at its 30 s bound, neither before it nor long after;
// - typeWithAction writes its text and sends its action in one turn, into a
//   field opened holding text: a keyboard's own state over that text, set a
//   moment after the field takes focus, finds the answer given, and one set
//   before the text is replaced by it (Ruling 3T-62). Nothing comes between
//   the text and the action: a state set at the first yield after the text
//   finds the answer given too (Ruling 3T-63);
// - keepAwake starts nothing off macOS: on Linux, where CI runs
//   tool/check.sh, the call returns and nothing is printed, where a start of
//   caffeinate, which Linux lacks, would fail and print its DEVICE_AWAKE
//   line. On macOS, where the call starts caffeinate, the case is skipped.
@Timeout(Duration(seconds: 60))
library;

import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../integration_test/support/device_steps.dart';

/// What a holdTouch's Listener heard: the event's kind of change, when, and
/// the pointer's kind.
typedef _Heard = ({String change, DateTime at, PointerDeviceKind kind});

/// [child] in a left-to-right page, as the cases show their texts.
Widget _page(Widget child) =>
    Directionality(textDirection: TextDirection.ltr, child: child);

/// The keyboard's own state over a field opened holding "stand": that text,
/// the caret at its end and the whole word composing, as a TV's keyboard
/// sets it a moment after it starts its input on the field (Ruling 3T-62).
const _keyboardsState = TextEditingValue(
  text: 'stand',
  selection: TextSelection.collapsed(offset: 5),
  composing: TextRange(start: 0, end: 5),
);

/// Pumps a field opened holding "stand", the caret at its end, as the system
/// keyboard's entry opens holding Search's field's text, and returns its
/// finder. As the field takes focus, [land] is handed the keyboard's state
/// ([_keyboardsState]) to set over the field when it will. [submitted]
/// records what the field's onSubmitted hears; [heard] records, in order,
/// each answer and the keyboard's state landing: "keyboard" when the field
/// took it, "keyboard, unheard" when it no longer listened.
Future<Finder> _openedHolding(
  WidgetTester tester, {
  required List<String> submitted,
  required List<String> heard,
  required void Function(void Function() keyboard) land,
}) async {
  final controller = TextEditingController.fromValue(
    const TextEditingValue(
      text: 'stand',
      selection: TextSelection.collapsed(offset: 5),
    ),
  );
  addTearDown(controller.dispose);
  final focus = FocusNode();
  addTearDown(focus.dispose);
  var started = false;
  focus.addListener(() {
    if (!focus.hasFocus || started) return;
    started = true;
    land(() {
      tester.testTextInput.updateEditingValue(_keyboardsState);
      heard.add(
        controller.value.composing == _keyboardsState.composing
            ? 'keyboard'
            : 'keyboard, unheard',
      );
    });
  });
  await tester.pumpWidget(
    MaterialApp(
      home: Material(
        child: TextField(
          key: const ValueKey('the entry'),
          controller: controller,
          focusNode: focus,
          textInputAction: TextInputAction.search,
          onSubmitted: (text) {
            submitted.add(text);
            heard.add('answer');
          },
        ),
      ),
    ),
  );
  return find.byKey(const ValueKey('the entry'));
}

void main() {
  testWidgets(
    'pumpUntil returns once done, and fails after its timeout naming its '
    'reason and the texts on screen',
    (tester) async {
      final clock = tester.binding.clock;

      // The text turns to "ready" 700 ms on: the wait returns at the first
      // look after it, long before its timeout.
      final ready = ValueNotifier(false);
      addTearDown(ready.dispose);
      await tester.pumpWidget(
        _page(
          ValueListenableBuilder<bool>(
            valueListenable: ready,
            builder: (_, isReady, _) => Text(isReady ? 'ready' : 'waiting'),
          ),
        ),
      );
      final turn = Timer(
        const Duration(milliseconds: 700),
        () => ready.value = true,
      );
      addTearDown(turn.cancel);
      final started = clock.now();
      await pumpUntil(
        tester,
        () => find.text('ready').evaluate().isNotEmpty,
        timeout: const Duration(seconds: 5),
        reason: 'the ready text',
      );
      final waited = clock.now().difference(started);
      expect(
        waited,
        greaterThanOrEqualTo(const Duration(milliseconds: 700)),
        reason: 'it waits for the condition',
      );
      expect(
        waited,
        lessThan(const Duration(seconds: 1)),
        reason: 'it returns once done, never waiting out its timeout',
      );

      // Seventy texts on screen, and a condition that never holds: at its
      // timeout the wait fails, naming its reason and the first 60 texts.
      // A look long past the timeout ends the wait itself, so a wait that
      // never failed would return, and be caught.
      final texts = [
        for (var i = 0; i < 70; i++) 'text ${i.toString().padLeft(2, '0')}',
      ];
      await tester.pumpWidget(
        _page(Wrap(children: [for (final text in texts) Text(text)])),
      );
      var looks = 0;
      TestFailure? failure;
      final from = clock.now();
      try {
        await pumpUntil(
          tester,
          () => ++looks > 400,
          timeout: const Duration(seconds: 2),
          reason: 'the text that never comes',
        );
      } on TestFailure catch (error) {
        failure = error;
      }
      final ran = clock.now().difference(from);
      expect(
        failure,
        isNotNull,
        reason: 'the wait fails at its timeout, and the condition never held',
      );
      expect(
        ran,
        greaterThanOrEqualTo(const Duration(seconds: 2)),
        reason: 'it fails at its timeout, not before',
      );
      expect(
        ran,
        lessThan(const Duration(milliseconds: 2300)),
        reason: 'it fails at its timeout, not long after',
      );
      final message = failure!.message ?? '';
      expect(
        message,
        contains('waiting for the text that never comes'),
        reason: 'the failure names its reason',
      );
      for (final text in texts.take(60)) {
        expect(
          message,
          contains(text),
          reason: 'the failure names the texts on screen, the first 60',
        );
      }
      for (final text in texts.skip(60)) {
        expect(
          message,
          isNot(contains(text)),
          reason: 'the failure names up to 60 of the texts on screen',
        );
      }
    },
  );

  testWidgets('between runs between pumps until done', (tester) async {
    // Each run of between moves the count on, as the core loop's re-scroll
    // moves its list, and the wait is for the count on screen at 3: the
    // pump after the third run draws it, and the wait ends there.
    final clock = tester.binding.clock;
    final count = ValueNotifier(0);
    addTearDown(count.dispose);
    await tester.pumpWidget(
      _page(
        ValueListenableBuilder<int>(
          valueListenable: count,
          builder: (_, value, _) => Text('count $value'),
        ),
      ),
    );
    final runs = <DateTime>[];
    final seen = <String?>[];
    await pumpUntil(
      tester,
      () => find.text('count 3').evaluate().isNotEmpty,
      timeout: const Duration(seconds: 5),
      reason: 'the count at 3',
      between: () async {
        runs.add(clock.now());
        seen.add(tester.widget<Text>(find.byType(Text)).data);
        count.value++;
      },
    );
    expect(
      runs,
      hasLength(3),
      reason: 'between runs until the condition holds, and no more',
    );
    expect(
      seen,
      ['count 0', 'count 1', 'count 2'],
      reason:
          'between runs before each pump: each run sees what the pump after '
          'the run before drew',
    );
    for (var i = 1; i < runs.length; i++) {
      expect(
        runs[i].isAfter(runs[i - 1]),
        isTrue,
        reason: 'a pump moves the clock on between two runs',
      );
    }
    expect(
      clock.now().isAfter(runs.last),
      isTrue,
      reason: 'the last run is pumped before the condition is seen to hold',
    );
  });

  testWidgets(
    'holdTouch under a plain test binding holds for its hold and lifts, and '
    'changes no binding value',
    (tester) async {
      final binding = tester.binding;
      expect(
        binding,
        isNot(isA<LiveTestWidgetsFlutterBinding>()),
        reason: "the host's binding is no live one",
      );
      final clock = binding.clock;
      final heard = <_Heard>[];
      var longPresses = 0;
      void hear(String change, PointerEvent event) =>
          heard.add((change: change, at: clock.now(), kind: event.kind));
      await tester.pumpWidget(
        _page(
          Center(
            child: Listener(
              onPointerDown: (event) => hear('down', event),
              onPointerUp: (event) => hear('up', event),
              onPointerCancel: (event) => hear('cancel', event),
              child: GestureDetector(
                onLongPress: () => longPresses++,
                child: const SizedBox(
                  key: ValueKey('target'),
                  width: 100,
                  height: 100,
                  child: ColoredBox(color: Color(0xFF000000)),
                ),
              ),
            ),
          ),
        ),
      );
      final target = find.byKey(const ValueKey('target'));
      final own = binding.shouldPropagateDevicePointerEvents;

      // Its own hold, a second, then one it is given: each a long press,
      // which fires while the touch is still down.
      for (final (hold, given) in [
        (const Duration(seconds: 1), false),
        (const Duration(milliseconds: 1500), true),
      ]) {
        heard.clear();
        longPresses = 0;
        ({bool passOn, List<String> heard, Duration down, int longPresses})?
        during;
        Future<void> look() async => during = (
          passOn: binding.shouldPropagateDevicePointerEvents,
          heard: [for (final event in heard) event.change],
          down: clock.now().difference(heard.first.at),
          longPresses: longPresses,
        );
        if (given) {
          await holdTouch(tester, target, hold: hold, during: look);
        } else {
          await holdTouch(tester, target, during: look);
        }

        expect(during, isNotNull, reason: 'during runs while it holds');
        expect(during!.heard, [
          'down',
        ], reason: 'during runs while the touch is down, before the lift');
        expect(
          during!.down,
          greaterThanOrEqualTo(hold),
          reason: 'during runs once the touch has been held its hold',
        );
        expect(
          during!.longPresses,
          1,
          reason: 'the hold is a long press, which fires before the lift',
        );
        expect(
          during!.passOn,
          own,
          reason:
              'under a binding that is no live one the pass-on is never set, '
              'during the hold either',
        );
        expect(
          [for (final event in heard) event.change],
          ['down', 'up'],
          reason: 'one touch, held and then lifted, never cancelled',
        );
        expect(heard.map((event) => event.kind).toSet(), {
          PointerDeviceKind.touch,
        }, reason: 'a touch');
        expect(
          heard.last.at.difference(heard.first.at),
          greaterThanOrEqualTo(hold),
          reason: 'the touch is held its hold, $hold, before it lifts',
        );
        expect(
          binding.shouldPropagateDevicePointerEvents,
          own,
          reason: 'it changes no binding value',
        );
      }
    },
  );

  testWidgets('typeInto enters the text and settles', (tester) async {
    // A field whose text, once there is some, fades a line in over 400 ms:
    // the screen has settled once the fade has run to its end.
    final controller = TextEditingController();
    addTearDown(controller.dispose);
    final changed = <String>[];
    final typed = ValueNotifier(false);
    addTearDown(typed.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Material(
          child: Column(
            children: [
              TextField(
                controller: controller,
                onChanged: (text) {
                  changed.add(text);
                  typed.value = text.isNotEmpty;
                },
              ),
              ValueListenableBuilder<bool>(
                valueListenable: typed,
                builder: (_, isTyped, _) => AnimatedOpacity(
                  opacity: isTyped ? 1 : 0,
                  duration: const Duration(milliseconds: 400),
                  child: const Text('typed'),
                ),
              ),
            ],
          ),
        ),
      ),
    );

    await typeInto(tester, find.byType(TextField), 'Stand');

    expect(controller.text, 'Stand', reason: 'it enters the text');
    expect(
      changed,
      ['Stand'],
      reason:
          'the field tells its onChanged, as the onscreen keyboard makes it',
    );
    expect(
      tester.binding.hasScheduledFrame,
      isFalse,
      reason: 'it settles: no frame is owed',
    );
    final fade = tester.widget<FadeTransition>(
      find.descendant(
        of: find.byType(AnimatedOpacity),
        matching: find.byType(FadeTransition),
      ),
    );
    expect(
      fade.opacity.value,
      1,
      reason: "it settles: the text's fade has run to its end",
    );
  });

  testWidgets(
    'typeInto that never settles fails naming the text, the field and the '
    'texts on screen',
    (tester) async {
      // A field beside a spinner that never stops: the screen never settles,
      // so the step fails at its 30 s bound, by the host's fake clock, and
      // says what it typed, where, and what was on screen.
      final controller = TextEditingController();
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: Material(
            child: Column(
              children: [
                TextField(
                  key: const ValueKey('the field'),
                  controller: controller,
                ),
                const Text('a text on screen'),
                const CircularProgressIndicator(),
              ],
            ),
          ),
        ),
      );
      final field = find.byKey(const ValueKey('the field'));
      final clock = tester.binding.clock;
      final from = clock.now();
      Object? caught;
      try {
        await typeInto(tester, field, 'Stand-in');
      } on Object catch (error) {
        caught = error;
      }
      final ran = clock.now().difference(from);

      expect(controller.text, 'Stand-in', reason: 'it enters the text first');
      expect(
        caught,
        isA<TestFailure>(),
        reason:
            'a screen that never settles fails the step as a test failure, '
            "not as pumpAndSettle's bare error",
      );
      expect(
        ran,
        greaterThanOrEqualTo(const Duration(seconds: 30)),
        reason: 'it fails at its 30 s bound, not before',
      );
      expect(
        ran,
        lessThan(const Duration(seconds: 31)),
        reason: 'it fails at its 30 s bound, not long after',
      );
      final message = (caught! as TestFailure).message ?? '';
      expect(
        message,
        contains('"Stand-in"'),
        reason: 'the failure names the text typed',
      );
      expect(
        message,
        contains(field.describeMatch(Plurality.one)),
        reason: "the failure names the field's finder",
      );
      expect(
        message,
        contains('a text on screen'),
        reason: 'the failure names the texts on screen, as pumpUntil does',
      );
    },
  );

  // The race the device round met on a 4 GB TV (Ruling 3T-62): the keyboard
  // sets its own state over the text the field opened with 50 ms after the
  // field takes focus, after any pump of no length, and within typeInto's
  // first 100 ms step. Its text, the framework's alone, would be written over
  // before the action; typeWithAction's answer is given by then.
  testWidgets(
    'typeWithAction answers with its text when the keyboard sets its own '
    'state over the field a moment after the field takes focus',
    (tester) async {
      final submitted = <String>[];
      final heard = <String>[];
      final field = await _openedHolding(
        tester,
        submitted: submitted,
        heard: heard,
        land: (keyboard) {
          final timer = Timer(const Duration(milliseconds: 50), keyboard);
          addTearDown(timer.cancel);
        },
      );

      await typeWithAction(tester, field, 'Stand-in', TextInputAction.search);
      // The keyboard's state lands now, after the answer.
      await tester.pump(const Duration(milliseconds: 200));

      expect(
        submitted,
        ['Stand-in'],
        reason:
            "the answer is the text typed, never the keyboard's state over "
            'the text the field opened with',
      );
      expect(heard, [
        'answer',
        startsWith('keyboard'),
      ], reason: "the keyboard's state came, and after the answer");
    },
  );

  // The keyboard's state set before the text, in showKeyboard's own pump: a
  // microtask, which that pump flushes. A timer of no length would not do,
  // since a pump given no duration moves the fake clock not at all and runs
  // no timer; it would land only at the 200 ms pump, after the answer.
  testWidgets(
    "typeWithAction's text replaces a keyboard's state that lands before it",
    (tester) async {
      final submitted = <String>[];
      final heard = <String>[];
      final field = await _openedHolding(
        tester,
        submitted: submitted,
        heard: heard,
        land: scheduleMicrotask,
      );

      await typeWithAction(tester, field, 'Stand-in', TextInputAction.search);
      await tester.pump(const Duration(milliseconds: 200));

      expect(submitted, [
        'Stand-in',
      ], reason: "the text typed replaces the keyboard's state before it");
      expect(heard, [
        'keyboard',
        'answer',
      ], reason: "the field took the keyboard's state before the text");
    },
  );

  // The keyboard's state at the first yield after the text (Ruling 3T-63): a
  // microtask scheduled as the field takes "Stand-in", which the first await
  // runs. On a device a pump's frame and enterText's idle are such yields,
  // where a keyboard's update can land; on the host neither moves the fake
  // clock, so the race case's timer misses them. Nothing may come between
  // the text and the action, not even an await of a future already complete.
  testWidgets(
    'typeWithAction answers with its text when the keyboard sets its own '
    'state at the first yield after the text',
    (tester) async {
      final submitted = <String>[];
      final heard = <String>[];
      late void Function() keyboard;
      final field = await _openedHolding(
        tester,
        submitted: submitted,
        heard: heard,
        land: (handed) => keyboard = handed,
      );
      final controller = tester.widget<TextField>(field).controller!;
      var typed = false;
      controller.addListener(() {
        if (typed || controller.text != 'Stand-in') return;
        typed = true;
        scheduleMicrotask(keyboard);
      });

      await typeWithAction(tester, field, 'Stand-in', TextInputAction.search);
      await tester.pump(const Duration(milliseconds: 200));

      expect(
        submitted,
        ['Stand-in'],
        reason:
            'nothing comes between the text and the action that the '
            "keyboard's state could land in",
      );
      expect(heard, [
        'answer',
        startsWith('keyboard'),
      ], reason: "the keyboard's state came, and after the answer");
    },
  );

  test(
    'keepAwake is a void call that starts nothing off macOS',
    () async {
      final printed = <String>[];
      await runZoned(
        () async {
          keepAwake();
          // A start of caffeinate, which Linux lacks, fails well within
          // this, and its failure prints its DEVICE_AWAKE line.
          await Future<void>.delayed(const Duration(seconds: 1));
        },
        zoneSpecification: ZoneSpecification(
          print: (_, _, _, line) => printed.add(line),
        ),
      );
      expect(
        printed,
        isEmpty,
        reason:
            'off macOS keepAwake starts nothing, so nothing fails to start '
            'and nothing is printed',
      );
    },
    skip: Platform.isMacOS
        ? 'on macOS keepAwake starts caffeinate, as the device suites need: '
              'the case runs on Linux, where CI runs tool/check.sh'
        : false,
  );
}
