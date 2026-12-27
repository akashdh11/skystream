/// The hold helper (plan 3F, Ruling 3F-23): a held key whose every press is
/// read from the focus engine, and the judgement of a hold's presses, so a
/// hold suite judges each press where it moved, never its last press alone.
///
/// A single press may glide, and only a run reveals with a jump: a key
/// repeat, or a press within `kRepeatWindow` of the last
/// (`focus_engine.dart:131-138`). So a hold's key-down press is not judged,
/// and each repeat that revealed must have jumped. A portrait phone that
/// reveals every other row passes while the app is right, and a repeat that
/// glides fails wherever it falls.
///
/// It pumps nothing itself: a hold's time is what its `wait` takes.
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart' show FocusPressStats;
import 'package:sky_test/sky_test.dart' show hold;

/// Holds [key] as sky_test's [hold] does, [repeats] repeats [interval] apart
/// after [initialDelay], each event followed by [wait], and gives every
/// press it made, as [lastPress] read each: `repeats + 1` of them, the
/// key-down's first, then each repeat's in turn.
///
/// Each of the hold's waits first waits, then reads [lastPress], the
/// engine's record of the press just made (`debugLastPress`). A device
/// suite passes `realDelay`, or `realDelayAndFrame` off a TV where a press may
/// need its own frame drawn before the next, so the frames drawn are the app's
/// own, and a [lastPress] that reads an engine found before the hold, so no
/// read walks the tree. A read that gives null fails the suite, naming the
/// press.
Future<List<FocusPressStats>> holdReadingPresses(
  WidgetTester tester,
  String key, {
  required int repeats,
  required FocusPressStats? Function() lastPress,
  required Future<void> Function(Duration) wait,
  Duration interval = const Duration(milliseconds: 50),
  Duration? initialDelay,
}) async {
  final presses = <FocusPressStats>[];
  await hold(
    tester,
    key,
    repeats: repeats,
    interval: interval,
    initialDelay: initialDelay,
    wait: (time) async {
      await wait(time);
      final press = lastPress();
      if (press == null) {
        fail(
          'The held $key: press ${presses.length + 1} of ${repeats + 1} was '
          'read as null, with no focus engine to give its record.',
        );
      }
      presses.add(press);
    },
  );
  return presses;
}

/// Fails unless [presses], a hold's as [holdReadingPresses] gives them, kept
/// up with the key: every press after the first, the key-down's, that
/// revealed (`reveals > 0`) jumped, and at least one of them revealed.
///
/// The key-down's press is not judged: a single press may glide. A repeat
/// that revealed nothing scrolled nothing, and has no jump to make. A hold
/// none of whose repeats revealed judged nothing, and fails as well. Each
/// failure starts with [reason] and names the press.
void expectRepeatsJumped(
  List<FocusPressStats> presses, {
  required String reason,
}) {
  for (var at = 1; at < presses.length; at++) {
    final press = presses[at];
    if (press.reveals > 0 && !press.jumped) {
      fail(
        '$reason: press ${at + 1} of ${presses.length}, repeat $at, revealed '
        '${press.reveals} and glided. A repeat must jump, not animate (spec '
        '§5.5).',
      );
    }
  }
  final repeats = presses.skip(1);
  if (!repeats.any((press) => press.reveals > 0)) {
    fail(
      '$reason: none of the ${repeats.length} repeats revealed, so the hold '
      'judged no jump.',
    );
  }
}
