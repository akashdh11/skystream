// The hold helper (integration_test/perf/support/held_presses.dart; plan 3F,
// Task 3F-15; Ruling 3F-23), on the host. holdReadingPresses holds a key as
// sky_test's hold does, with a wait that first waits and then reads the
// engine's record of the press just made, so it gives every press of the
// hold, the key-down's first. expectRepeatsJumped judges them as Home's and
// Explore's holds are judged: each repeat that revealed jumped, and one did.
// The key-down's press is not judged, since a single press may glide.
//
// The presses go to a list of rows that the engine reveals, on a TV's
// 960 × 540 view: each row is 300 dp tall, so row 1 is clipped from the
// start and every press reveals the row it moves to, the key-down's press
// gliding and each repeat's jumping, by the engine's run rule
// (focus_engine.dart:131-134). The wait takes no time and pumps nothing:
// every row is built, a cache past them all, so each press finds its row.
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart';
import 'package:sky_test/sky_test.dart';

import '../../integration_test/perf/support/held_presses.dart';

/// [count] rows of [height] dp in a list that the engine reveals each
/// focused row in, centred when it is clipped, the first row focused.
Widget _rows({int count = 12, double height = 300}) => FocusGroup(
  id: 'rows',
  kind: FocusGroupKind.list,
  reveal: const RevealPolicy.centreIfClipped(),
  child: ListView(
    scrollCacheExtent: const ScrollCacheExtent.pixels(10000),
    children: [
      for (var i = 0; i < count; i++)
        TestStop('row$i', order: i, autofocus: i == 0, size: Size(400, height)),
    ],
  ),
);

/// The engine's record of the last press over the list [tester] shows.
FocusPressStats? Function() _lastPressOf(WidgetTester tester) {
  final engine = FocusEngine.of(tester.element(find.byType(ListView)));
  return () => engine.debugLastPress;
}

/// A wait that takes no time.
Future<void> _noTime(Duration _) async {}

/// Each press's reveals, and whether they jumped.
List<(int, bool)> _revealsOf(List<FocusPressStats> presses) => [
  for (final press in presses) (press.reveals, press.jumped),
];

/// A [TestFailure] whose message holds each of [parts].
Matcher _failureSaying(List<String> parts) => isA<TestFailure>().having(
  (failure) => failure.message,
  'message',
  allOf([for (final part in parts) contains(part)]),
);

void main() {
  testWidgets('a hold whose key-down glides and whose repeats jump passes', (
    tester,
  ) async {
    await pumpNf(tester, _rows(), preset: FormFactorPreset.tv);
    final presses = await holdReadingPresses(
      tester,
      'D',
      repeats: 3,
      lastPress: _lastPressOf(tester),
      wait: _noTime,
    );
    expectFocus('row4');
    // Every press revealed the row it moved to: the key-down's glided, as a
    // single press does, and each repeat's jumped.
    expect(_revealsOf(presses), [(1, false), (1, true), (1, true), (1, true)]);
    expectRepeatsJumped(presses, reason: 'Down held');
  });

  testWidgets('a repeat that revealed and glided fails, naming the press', (
    tester,
  ) async {
    await pumpNf(tester, _rows(), preset: FormFactorPreset.tv);
    final engine = _lastPressOf(tester);
    var reads = 0;
    final presses = await holdReadingPresses(
      tester,
      'D',
      repeats: 3,
      wait: _noTime,
      // The third press, the second repeat, as an engine that glided it
      // would record it.
      lastPress: () {
        final press = engine()!;
        return ++reads == 3
            ? FocusPressStats(
                visited: press.visited,
                reveals: press.reveals,
                jumped: false,
              )
            : press;
      },
    );
    expect(_revealsOf(presses), [(1, false), (1, true), (1, false), (1, true)]);
    expect(
      () => expectRepeatsJumped(presses, reason: 'Down held'),
      throwsA(_failureSaying(['Down held', 'press 3 of 4', 'glided'])),
    );
    // A repeat that revealed nothing is not judged, nor is the key-down's
    // glide: such a hold passes.
    expectRepeatsJumped([
      presses[0],
      presses[1],
      const FocusPressStats(visited: 2, reveals: 0, jumped: false),
      presses[3],
    ], reason: 'a repeat that scrolled nothing');
    // The first repeat, the second press, is judged too (Ruling 3F-84): Down
    // held again from row 4, once the engine's repeat window has passed, so
    // its first press is a single one again, and its second read glided.
    await tester.pump(const Duration(seconds: 1));
    var again = 0;
    final early = await holdReadingPresses(
      tester,
      'D',
      repeats: 3,
      wait: _noTime,
      lastPress: () {
        final press = engine()!;
        return ++again == 2
            ? FocusPressStats(
                visited: press.visited,
                reveals: press.reveals,
                jumped: false,
              )
            : press;
      },
    );
    expectFocus('row8');
    expect(_revealsOf(early), [(1, false), (1, false), (1, true), (1, true)]);
    expect(
      () => expectRepeatsJumped(early, reason: 'Down held again'),
      throwsA(
        _failureSaying(['Down held again', 'press 2 of 4, repeat 1', 'glided']),
      ),
    );
  });

  testWidgets('a hold that never revealed fails', (tester) async {
    // Five rows of 60 dp, all in the 540 dp view: no press scrolls.
    await pumpNf(
      tester,
      _rows(count: 5, height: 60),
      preset: FormFactorPreset.tv,
    );
    final presses = await holdReadingPresses(
      tester,
      'D',
      repeats: 3,
      lastPress: _lastPressOf(tester),
      wait: _noTime,
    );
    expectFocus('row4');
    expect(_revealsOf(presses), [
      (0, false),
      (0, false),
      (0, false),
      (0, false),
    ]);
    expect(
      () => expectRepeatsJumped(presses, reason: 'Down held'),
      throwsA(_failureSaying(['Down held', 'revealed'])),
    );
    // Nor does a hold whose key-down's press alone revealed pass, nor one of
    // no repeat: neither judged a repeat.
    expect(
      () => expectRepeatsJumped([
        const FocusPressStats(visited: 2, reveals: 1, jumped: false),
        ...presses.skip(1),
      ], reason: 'the key-down alone'),
      throwsA(_failureSaying(['the key-down alone', 'revealed'])),
    );
    expect(
      () => expectRepeatsJumped(presses.take(1).toList(), reason: 'no repeat'),
      throwsA(_failureSaying(['no repeat', 'revealed'])),
    );
  });

  testWidgets(
    "it returns repeats + 1 presses, the key-down's first, and wait gets the "
    "hold's delays in order",
    (tester) async {
      await pumpNf(tester, _rows(), preset: FormFactorPreset.tv);
      final engine = _lastPressOf(tester);
      final events = <String>[];
      final presses = await holdReadingPresses(
        tester,
        'D',
        repeats: 3,
        initialDelay: const Duration(milliseconds: 400),
        wait: (time) async => events.add('wait ${time.inMilliseconds} ms'),
        lastPress: () {
          events.add('read');
          return engine();
        },
      );
      // sky_test's hold: the key-down, its first repeat after the initial
      // delay and each next after the interval, 50 ms; each wait followed
      // by a read of the press just made.
      expect(events, [
        'wait 400 ms',
        'read',
        'wait 50 ms',
        'read',
        'wait 50 ms',
        'read',
        'wait 50 ms',
        'read',
      ]);
      expect(presses, hasLength(3 + 1));
      // The key-down's press first, the one that glided, then each repeat's
      // in turn.
      expect(_revealsOf(presses), [
        (1, false),
        (1, true),
        (1, true),
        (1, true),
      ]);
      expectFocus('row4');

      // With no initial delay the first repeat comes after the interval, and
      // the interval given spaces every wait.
      events.clear();
      final more = await holdReadingPresses(
        tester,
        'D',
        repeats: 2,
        interval: const Duration(milliseconds: 30),
        wait: (time) async => events.add('wait ${time.inMilliseconds} ms'),
        lastPress: () {
          events.add('read');
          return engine();
        },
      );
      expect(events, [
        'wait 30 ms',
        'read',
        'wait 30 ms',
        'read',
        'wait 30 ms',
        'read',
      ]);
      expect(more, hasLength(2 + 1));
      expectFocus('row7');
    },
  );

  testWidgets('a press read as null fails', (tester) async {
    await pumpNf(tester, _rows(), preset: FormFactorPreset.tv);
    final engine = _lastPressOf(tester);
    var reads = 0;
    // Caught here, not by expectLater: the hold's key events are guarded
    // calls of their own, which no other guarded call may overlap.
    TestFailure? failure;
    try {
      await holdReadingPresses(
        tester,
        'D',
        repeats: 3,
        wait: _noTime,
        // The third read finds no engine.
        lastPress: () => ++reads == 3 ? null : engine(),
      );
    } on TestFailure catch (caught) {
      failure = caught;
    }
    expect(failure, _failureSaying(['press 3 of 4', 'null']));
    expect(reads, 3, reason: 'the hold stopped at the null read');
  });
}
