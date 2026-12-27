import 'dart:async' show unawaited;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/semantics.dart' show SemanticsAction;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart';
import 'package:sky_test/sky_test.dart';
import 'package:sky_test/src/dpad.dart' show remotePhysicalKeys;

Widget _grid(List<String> log) => Column(
  children: [
    for (final r in const ['a', 'b'])
      Row(
        children: [
          for (var i = 1; i <= 3; i++)
            TestStop(
              '$r$i',
              autofocus: r == 'a' && i == 1,
              onActivate: () => log.add('$r$i'),
            ),
        ],
      ),
  ],
);

void main() {
  testWidgets('arrows move focus and O activates', (tester) async {
    final log = <String>[];
    await pumpNf(tester, _grid(log), preset: FormFactorPreset.tv);
    expectFocus('a1');
    await press(tester, 'R D L');
    expectFocus('b1');
    await press(tester, 'O');
    expect(log, ['b1']);
  });
  testWidgets(
    'B pops the top route like the system Back; a widget that handles Go Back keeps it',
    (tester) async {
      await pumpNf(
        tester,
        Builder(
          builder: (context) => TextButton(
            autofocus: true,
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const Text('second')),
            ),
            child: const Text('first'),
          ),
        ),
        preset: FormFactorPreset.tv,
      );
      await press(tester, 'O');
      await tester.pumpAndSettle();
      await press(tester, 'B');
      await tester.pumpAndSettle();
      expect(find.text('second'), findsNothing);
      var handled = 0;
      await pumpNf(
        tester,
        Focus(
          autofocus: true,
          onKeyEvent: (_, e) {
            if (e is KeyDownEvent &&
                e.logicalKey == LogicalKeyboardKey.goBack) {
              handled++;
              return KeyEventResult.handled;
            }
            return KeyEventResult.ignored;
          },
          child: const Text('kept'),
        ),
      );
      await press(tester, 'B', systemBack: false);
      expect(handled, 1);
      await press(tester, 'B', systemBack: true);
      expect(handled, 1);
    },
  );
  testWidgets("the system's own Back pops the top route, and is no key", (
    tester,
  ) async {
    final keys = <LogicalKeyboardKey>[];
    await pumpNf(
      tester,
      Builder(
        builder: (context) => TextButton(
          autofocus: true,
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => Focus(
                autofocus: true,
                onKeyEvent: (_, event) {
                  keys.add(event.logicalKey);
                  return KeyEventResult.ignored;
                },
                child: const Text('second'),
              ),
            ),
          ),
          child: const Text('first'),
        ),
      ),
      preset: FormFactorPreset.tv,
    );
    await press(tester, 'O');
    await tester.pumpAndSettle();
    keys.clear();
    await press(tester, 'B', systemBack: true);
    await tester.pumpAndSettle();
    expect(find.text('second'), findsNothing);
    expect(keys, isEmpty);
  });
  testWidgets('hold sends repeats; M sends Menu; unknown letters throw', (
    tester,
  ) async {
    final keys = <String>[];
    await pumpNf(
      tester,
      Focus(
        autofocus: true,
        onKeyEvent: (_, e) {
          keys.add('${e.runtimeType}:${e.logicalKey.keyLabel}');
          return KeyEventResult.handled;
        },
        child: const SizedBox(),
      ),
    );
    await hold(tester, 'R', repeats: 2);
    await press(tester, 'M');
    expect(keys.where((k) => k.startsWith('KeyRepeatEvent')), hasLength(2));
    expect(
      keys.where((k) => k.startsWith('KeyDownEvent')).last,
      contains('Context Menu'),
    );
    await expectLater(press(tester, 'X'), throwsArgumentError);
  });
  testWidgets('expectFocus names the stop that has focus', (tester) async {
    await pumpNf(tester, _grid(<String>[]), preset: FormFactorPreset.tv);
    expect(
      () => expectFocus('a3'),
      throwsA(
        isA<TestFailure>().having((e) => e.message, 'message', contains('a1')),
      ),
    );
  });

  // The tests below pin what the brief states in prose and the four above leave
  // open.

  testWidgets(
    'each letter is its remote key, pressed and released, and spaces are skipped',
    (tester) async {
      final seen = await _recordKeys(tester);
      await press(tester, ' L R  U D O B M ');
      const remote = [
        (LogicalKeyboardKey.arrowLeft, PhysicalKeyboardKey.arrowLeft),
        (LogicalKeyboardKey.arrowRight, PhysicalKeyboardKey.arrowRight),
        (LogicalKeyboardKey.arrowUp, PhysicalKeyboardKey.arrowUp),
        (LogicalKeyboardKey.arrowDown, PhysicalKeyboardKey.arrowDown),
        (LogicalKeyboardKey.select, PhysicalKeyboardKey.enter),
        (LogicalKeyboardKey.goBack, PhysicalKeyboardKey.escape),
        (LogicalKeyboardKey.contextMenu, PhysicalKeyboardKey.contextMenu),
      ];
      expect(seen, [
        for (final (logical, physical) in remote) ...[
          (KeyDownEvent, logical, physical),
          (KeyUpEvent, logical, physical),
        ],
      ]);
    },
  );

  // A profile build has no debug names, so the test framework cannot look up a
  // physical key that is not given (event_simulation.dart:689-693): the device
  // suites could send no key that named none. A host run looks up the same keys,
  // so only the table shows it.
  test('every key in the remote table names its physical key', () {
    expect(remotePhysicalKeys, {
      'L': PhysicalKeyboardKey.arrowLeft,
      'R': PhysicalKeyboardKey.arrowRight,
      'U': PhysicalKeyboardKey.arrowUp,
      'D': PhysicalKeyboardKey.arrowDown,
      'O': PhysicalKeyboardKey.enter,
      'B': PhysicalKeyboardKey.escape,
      'M': PhysicalKeyboardKey.contextMenu,
    });
  });

  testWidgets('a letter that is not a key throws before any key is sent', (
    tester,
  ) async {
    final seen = await _recordKeys(tester);
    for (final keys in ['X', 'R X', 'r', 'R D l']) {
      await expectLater(press(tester, keys), throwsArgumentError, reason: keys);
    }
    expect(seen, isEmpty);
  });

  testWidgets('the keys are Android keys on whatever platform the test runs', (
    tester,
  ) async {
    final seen = await _recordKeys(tester);
    await press(tester, 'O B M');
    await hold(tester, 'O', repeats: 1);
    const select = LogicalKeyboardKey.select;
    expect(
      [
        for (final (type, logical, _) in seen)
          if (type != KeyUpEvent) (type, logical),
      ],
      [
        (KeyDownEvent, select),
        (KeyDownEvent, LogicalKeyboardKey.goBack),
        (KeyDownEvent, LogicalKeyboardKey.contextMenu),
        (KeyDownEvent, select),
        (KeyRepeatEvent, select),
      ],
    );
  }, variant: TargetPlatformVariant.only(TargetPlatform.linux));

  testWidgets('each key gets a frame of its own, and then the time between', (
    tester,
  ) async {
    final pressed = ValueNotifier<int>(0);
    addTearDown(pressed.dispose);
    final drawn = <DateTime>[];
    await pumpNf(
      tester,
      Focus(
        autofocus: true,
        onKeyEvent: (_, e) {
          if (e is KeyDownEvent) pressed.value++;
          return KeyEventResult.handled;
        },
        child: ValueListenableBuilder<int>(
          valueListenable: pressed,
          builder: (_, _, _) {
            drawn.add(tester.binding.clock.now());
            return const SizedBox();
          },
        ),
      ),
    );
    drawn.clear();
    final start = tester.binding.clock.now();
    await press(tester, 'R', between: const Duration(milliseconds: 40));
    // What the key changed was drawn when it was pressed, and then 40 ms
    // went by.
    expect(drawn, [start]);
    expect(
      tester.binding.clock.now().difference(start),
      const Duration(milliseconds: 40),
    );
    await press(tester, 'L R', between: const Duration(milliseconds: 25));
    expect(drawn, [
      start,
      start.add(const Duration(milliseconds: 40)),
      start.add(const Duration(milliseconds: 65)),
    ]);
    expect(
      tester.binding.clock.now().difference(start),
      const Duration(milliseconds: 90),
    );
  });

  testWidgets(
    'Back is delivered after the key is released, and only when no widget used the key',
    (tester) async {
      final log = <String>[];
      final observer = _PopLog(log);
      tester.binding.addObserver(observer);
      addTearDown(() => tester.binding.removeObserver(observer));
      var used = false;
      await pumpNf(
        tester,
        Focus(
          autofocus: true,
          onKeyEvent: (_, e) {
            log.add('${e.runtimeType}');
            return used && e is KeyDownEvent
                ? KeyEventResult.handled
                : KeyEventResult.ignored;
          },
          child: const SizedBox(),
        ),
      );
      await press(tester, 'B');
      expect(log, ['KeyDownEvent', 'KeyUpEvent', 'pop']);
      log.clear();
      used = true;
      await press(tester, 'B');
      expect(log, ['KeyDownEvent', 'KeyUpEvent']);
    },
  );

  testWidgets('Back on the first route asks the app to exit', (tester) async {
    final calls = <String>[];
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      calls.add(call.method);
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );
    await pumpNf(tester, const Focus(autofocus: true, child: SizedBox()));
    await press(tester, 'B');
    expect(calls, contains('SystemNavigator.pop'));
  });

  testWidgets('hold sends down, the repeats and up, one interval apart', (
    tester,
  ) async {
    final seen = <(Type, LogicalKeyboardKey, DateTime)>[];
    await pumpNf(
      tester,
      Focus(
        autofocus: true,
        onKeyEvent: (_, e) {
          seen.add((e.runtimeType, e.logicalKey, tester.binding.clock.now()));
          return KeyEventResult.handled;
        },
        child: const SizedBox(),
      ),
    );
    final start = tester.binding.clock.now();
    await hold(
      tester,
      'O',
      repeats: 2,
      interval: const Duration(milliseconds: 100),
    );
    const select = LogicalKeyboardKey.select;
    expect(seen, [
      (KeyDownEvent, select, start),
      (KeyRepeatEvent, select, start.add(const Duration(milliseconds: 100))),
      (KeyRepeatEvent, select, start.add(const Duration(milliseconds: 200))),
      (KeyUpEvent, select, start.add(const Duration(milliseconds: 300))),
    ]);
  });

  testWidgets(
    'with a wait, hold never pumps, and waits initialDelay, then interval',
    (tester) async {
      final seen = <Type>[];
      final waits = <Duration>[];
      var frames = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Focus(
            autofocus: true,
            onKeyEvent: (n, e) {
              seen.add(e.runtimeType);
              return KeyEventResult.handled;
            },
            child: const SizedBox(),
          ),
        ),
      );
      tester.binding.addPersistentFrameCallback((_) => frames++);
      await hold(
        tester,
        'R',
        repeats: 3,
        initialDelay: const Duration(milliseconds: 400),
        wait: (d) async => waits.add(d),
      );
      expect(seen, [
        KeyDownEvent,
        KeyRepeatEvent,
        KeyRepeatEvent,
        KeyRepeatEvent,
        KeyUpEvent,
      ]);
      expect(waits, const [
        Duration(milliseconds: 400),
        Duration(milliseconds: 50),
        Duration(milliseconds: 50),
        Duration(milliseconds: 50),
      ]);
      expect(frames, 0, reason: 'a hold with a wait never pumps');
    },
  );

  testWidgets(
    'without a wait, initialDelay takes the place of the first interval only',
    (tester) async {
      final seen = <(Type, DateTime)>[];
      final events = ValueNotifier<int>(0);
      addTearDown(events.dispose);
      final drawn = <DateTime>[];
      await pumpNf(
        tester,
        Focus(
          autofocus: true,
          onKeyEvent: (_, e) {
            seen.add((e.runtimeType, tester.binding.clock.now()));
            events.value++;
            return KeyEventResult.handled;
          },
          child: ValueListenableBuilder<int>(
            valueListenable: events,
            builder: (_, _, _) {
              drawn.add(tester.binding.clock.now());
              return const SizedBox();
            },
          ),
        ),
      );
      drawn.clear();
      final start = tester.binding.clock.now();
      await hold(
        tester,
        'R',
        repeats: 2,
        interval: const Duration(milliseconds: 100),
        initialDelay: const Duration(milliseconds: 400),
      );
      expect(seen, [
        (KeyDownEvent, start),
        (KeyRepeatEvent, start.add(const Duration(milliseconds: 400))),
        (KeyRepeatEvent, start.add(const Duration(milliseconds: 500))),
        (KeyUpEvent, start.add(const Duration(milliseconds: 600))),
      ]);
      // What each event changed is drawn as it is sent, before the time passes.
      expect(drawn, [for (final (_, at) in seen) at]);
      // The release still gets its frame and the interval after it.
      expect(
        tester.binding.clock.now().difference(start),
        const Duration(milliseconds: 700),
      );
    },
  );

  testWidgets(
    'with a wait and no initialDelay, the first wait is the interval',
    (tester) async {
      await _recordKeys(tester);
      final waits = <Duration>[];
      await hold(
        tester,
        'L',
        repeats: 2,
        interval: const Duration(milliseconds: 80),
        wait: (d) async => waits.add(d),
      );
      expect(waits, const [
        Duration(milliseconds: 80),
        Duration(milliseconds: 80),
        Duration(milliseconds: 80),
      ]);
    },
  );

  testWidgets('hold takes one key, and throws for what is not one', (
    tester,
  ) async {
    final seen = await _recordKeys(tester);
    for (final key in ['X', 'RL', '']) {
      await expectLater(
        hold(tester, key, repeats: 1),
        throwsArgumentError,
        reason: '"$key"',
      );
    }
    expect(seen, isEmpty);
  });

  testWidgets('L and R are the left and right arrows in right-to-left too', (
    tester,
  ) async {
    await pumpNf(
      tester,
      _grid(<String>[]),
      preset: FormFactorPreset.tv,
      textDirection: TextDirection.rtl,
    );
    expectFocus('a1');
    // The row starts at the right edge, so its next stop is on the left.
    await press(tester, 'L');
    expectFocus('a2');
    await press(tester, 'R');
    expectFocus('a1');
  });

  testWidgets('expectFocus says "nothing" only when no node has focus', (
    tester,
  ) async {
    await tester.pumpWidget(const SizedBox());
    expect(FocusManager.instance.primaryFocus, isNull);
    expect(focusedStopId(), isNull);
    expect(
      () => expectFocus('a1'),
      _failsWith('expected focus on a1, but it is on nothing'),
    );
  });

  testWidgets('focus in no stop is named by the debug label of its node', (
    tester,
  ) async {
    await pumpNf(
      tester,
      const Focus(
        autofocus: true,
        debugLabel: 'Search field',
        child: SizedBox(),
      ),
    );
    expect(focusedStopId(), isNull);
    expect(
      () => expectFocus('a1'),
      _failsWith(
        'expected focus on a1, but it is on Search field, which is in no stop',
      ),
    );
  });

  testWidgets('a scope that has focus by itself is named by its own label', (
    tester,
  ) async {
    await tester.pumpWidget(const SizedBox());
    FocusManager.instance.rootScope.requestFocus();
    await tester.pump();
    expect(
      () => expectFocus('a3'),
      _failsWith(
        'expected focus on a3, but it is on Root Focus Scope, which is in no stop',
      ),
    );
  });

  testWidgets('a node with no debug label is named by its type', (
    tester,
  ) async {
    for (final (focus, type) in const [
      (Focus(autofocus: true, child: SizedBox()), 'FocusNode'),
      (FocusScope(autofocus: true, child: SizedBox()), 'FocusScopeNode'),
      // A label that is empty names nothing, so it is no label.
      (Focus(autofocus: true, debugLabel: '', child: SizedBox()), 'FocusNode'),
    ]) {
      await pumpNf(tester, focus);
      expect(
        () => expectFocus('a1'),
        _failsWith(
          'expected focus on a1, but it is on $type, which is in no stop',
        ),
        reason: type,
      );
    }
  });

  testWidgets('expectFocus fails with the id of the stop that has focus', (
    tester,
  ) async {
    await pumpNf(tester, _grid(<String>[]), preset: FormFactorPreset.tv);
    expect(focusedStopId(), 'a1');
    expect(
      () => expectFocus('a3'),
      throwsA(
        isA<TestFailure>().having(
          (e) => e.message,
          'message',
          'expected focus on a3, but it is on a1',
        ),
      ),
    );
    expectFocus('a1');
  });

  testWidgets('the stop that has focus is the nearest one around the focus', (
    tester,
  ) async {
    await pumpNf(
      tester,
      const TestStop(
        'card',
        child: TestStop(
          'play',
          child: Focus(autofocus: true, child: SizedBox.expand()),
        ),
      ),
    );
    // The focus is on a node of no stop, inside the stop `play`, which is
    // inside the stop `card`.
    expect(FocusStop.idOf(FocusManager.instance.primaryFocus), isNull);
    expect(focusedStopId(), 'play');
  });

  // Plan 3K (Ruling 3K-19; Ruling 3B-68's carry): the finder the title tests
  // shared as a private copy each.
  testWidgets('findStop finds a stop by its id, and none for another', (
    tester,
  ) async {
    await pumpNf(
      tester,
      Column(
        children: [
          _grid(<String>[]),
          const TestStop('card', child: TestStop('play')),
        ],
      ),
    );
    expect(findStop('b2'), findsOneWidget);
    expect(tester.widget<FocusStop>(findStop('b2')).id, 'b2');
    // A stop inside another is found by its own id alone.
    expect(tester.widget<FocusStop>(findStop('card')).id, 'card');
    expect(tester.widget<FocusStop>(findStop('play')).id, 'play');
    // No stop has these ids: one that isn't there, and the start of one.
    expect(findStop('c1'), findsNothing);
    expect(findStop('b'), findsNothing);
  });

  testWidgets('findStop passes over an offstage stop unless told not to', (
    tester,
  ) async {
    await pumpNf(
      tester,
      const Column(
        children: [
          TestStop('shown'),
          Offstage(child: TestStop('hidden')),
        ],
      ),
    );
    expect(findStop('hidden'), findsNothing);
    expect(findStop('hidden', skipOffstage: false), findsOneWidget);
    expect(findStop('shown'), findsOneWidget);
    expect(findStop('shown', skipOffstage: false), findsOneWidget);
  });

  // Plan 3E (Ruling 3E-27, M16; Ruling 3B-68's carry): the chrome's tests
  // read a stop's node wherever it is, a pill's under a pushed page among them.
  testWidgets("stopNode finds a stop's node anywhere in the focus tree, and "
      "none for an id that isn't there", (tester) async {
    await pumpNf(
      tester,
      Column(
        children: [
          _grid(<String>[]),
          const TestStop('card', child: TestStop('play')),
        ],
      ),
    );
    FocusNode nodeOf(String id) =>
        tester.widget<FocusStop>(findStop(id, skipOffstage: false)).focusNode;
    expect(stopNode('b2'), same(nodeOf('b2')));
    expect(FocusStop.idOf(stopNode('b2')), 'b2');
    // A stop inside another is found by its own id alone.
    expect(stopNode('card'), same(nodeOf('card')));
    expect(stopNode('play'), same(nodeOf('play')));
    // Under a page pushed over it, where a finder passes over it as offstage,
    // its node is still in the focus tree, and found; so is the page's.
    final navigator = Navigator.of(tester.element(findStop('b2')));
    unawaited(
      navigator.push(
        MaterialPageRoute<void>(builder: (_) => const TestStop('page')),
      ),
    );
    await tester.pumpAndSettle();
    expect(findStop('b2'), findsNothing);
    expect(stopNode('b2'), same(nodeOf('b2')));
    expect(stopNode('page'), same(nodeOf('page')));
    // No stop has these ids: one that isn't there, and the start of one.
    expect(stopNode('c1'), isNull);
    expect(stopNode('b'), isNull);
    // Popped, the page's stop leaves the tree, and its node with it.
    navigator.pop();
    await tester.pumpAndSettle();
    expect(stopNode('page'), isNull);
  });

  // Plan 3E (Ruling 3E-27, M16; Ruling 3B-68's carries): the key-press helper
  // and the scroll probe the grid's tests shared as a private copy each.
  testWidgets(
    'tabTo sends Tab until the stop has focus, and fails naming it past max',
    (tester) async {
      final tabs = <String>[];
      await pumpNf(
        tester,
        Focus(
          // Sees each Tab on its way to the stops, and leaves it to them; Tab
          // never lands on it.
          skipTraversal: true,
          onKeyEvent: (_, e) {
            if (e is KeyDownEvent && e.logicalKey == LogicalKeyboardKey.tab) {
              tabs.add('${focusedStopId()}');
            }
            return KeyEventResult.ignored;
          },
          child: _grid(<String>[]),
        ),
        preset: FormFactorPreset.desktop,
      );
      expectFocus('a1');
      // Tab follows the reading order: a1 a2 a3, then b1.
      await tabTo(tester, 'b1');
      expectFocus('b1');
      expect(tabs, ['a1', 'a2', 'a3'], reason: 'one Tab at a time, no more');
      // A stop that has focus already takes no Tab.
      await tabTo(tester, 'b1');
      expect(tabs, hasLength(3));
      // Within max: b1 to b3 is two presses.
      await tabTo(tester, 'b3', max: 2);
      expectFocus('b3');
      // Past max: b3 to a3 is three presses, round to a1, so two fail,
      // naming the stop, with focus where the presses left it.
      tabs.clear();
      expect(
        await _failureOf(tabTo(tester, 'a3', max: 2)),
        'expected focus on a3 within 2 presses of Tab, but it is on a2',
      );
      expect(tabs, ['b3', 'a1'], reason: 'max presses, and then it stops');
      // A stop that isn't there fails as well, after max presses.
      tabs.clear();
      expect(
        await _failureOf(tabTo(tester, 'c1')),
        startsWith('expected focus on c1 within 20 presses of Tab, but it is '),
      );
      expect(tabs, hasLength(20));
    },
  );

  test("recordOffsets notes each offset the position takes, and nothing after the test's end", () {
    final position = _StandalonePosition();
    late final List<double> offsets;
    // Added before recordOffsets adds its own, so it runs after that one:
    // the position moves once the test has ended, and nothing is noted.
    addTearDown(() {
      position.placeAt(900);
      expect(offsets, [120, 480, 480.5, 0]);
      position.dispose();
    });
    position.placeAt(60);
    offsets = recordOffsets(position);
    expect(offsets, isEmpty, reason: 'from now on: not the offset it had');
    position.placeAt(120);
    position.placeAt(480);
    position.placeAt(480.5);
    position.placeAt(0);
    expect(offsets, [120, 480, 480.5, 0]);
  });
}

/// The message of the [TestFailure] that [run] ends with, or null when it
/// ends without one. Awaited, not handed to `expectLater`: a helper that
/// sends keys is in a guarded call of the tester's when it fails.
Future<String?> _failureOf(Future<void> run) async {
  try {
    await run;
  } on TestFailure catch (failure) {
    return failure.message;
  }
  return null;
}

/// A scroll position on its own, with no scroll view: one a test keeps past
/// its end, as no scroll view's position outlives it. It is 1,000 dp long in
/// a view of 600.
class _StandalonePosition extends ScrollPositionWithSingleContext {
  _StandalonePosition()
    : super(
        physics: const ClampingScrollPhysics(),
        context: _NoScrollContext(),
        keepScrollOffset: false,
      ) {
    applyViewportDimension(600);
    applyContentDimensions(0, 1000);
  }

  /// Takes [pixels] as a scroll does, and tells its listeners.
  void placeAt(double pixels) {
    correctPixels(pixels);
    notifyListeners();
  }
}

/// What a [_StandalonePosition] scrolls in: nothing, which asks no frame and
/// stores no offset.
class _NoScrollContext implements ScrollContext {
  @override
  BuildContext? get notificationContext => null;

  @override
  BuildContext get storageContext =>
      throw UnsupportedError('a position on its own stores no offset');

  @override
  TickerProvider get vsync => const TestVSync();

  @override
  AxisDirection get axisDirection => AxisDirection.down;

  @override
  double get devicePixelRatio => 1;

  @override
  void setIgnorePointer(bool value) {}

  @override
  void setCanDrag(bool value) {}

  @override
  void setSemanticsActions(Set<SemanticsAction> actions) {}

  @override
  void saveOffset(double offset) {}
}

/// Matches a call that fails with [message], as `expectFocus` does.
Matcher _failsWith(String message) =>
    throwsA(isA<TestFailure>().having((e) => e.message, 'message', message));

/// A key event as a focused node sees it: its kind and its two keys.
typedef _Seen = (Type, LogicalKeyboardKey, PhysicalKeyboardKey);

/// Pumps a focus that uses every key it is sent, and returns the list it
/// writes them to.
Future<List<_Seen>> _recordKeys(WidgetTester tester) async {
  final seen = <_Seen>[];
  await pumpNf(
    tester,
    Focus(
      autofocus: true,
      onKeyEvent: (_, e) {
        seen.add((e.runtimeType, e.logicalKey, e.physicalKey));
        return KeyEventResult.handled;
      },
      child: const SizedBox(),
    ),
  );
  return seen;
}

/// Says `pop` when the system asks the app to go back, and takes the request.
class _PopLog with WidgetsBindingObserver {
  _PopLog(this.log);

  final List<String> log;

  @override
  Future<bool> didPopRoute() async {
    log.add('pop');
    return true;
  }
}
