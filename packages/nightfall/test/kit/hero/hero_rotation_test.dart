import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/src/kit/hero/hero_rotation.dart';

// Plan 3C, Task 3C-10 (Rulings 3C-4, 3C-5 and 3C-31): the hero's dwell, a
// one-shot timer armed only once the rotation has started, held by its
// pauses. Driven inside `testWidgets` with `tester.pump` for fake time: the kit
// has no `fake_async` dependency (M13).

/// A rotation of [slides] slides whose calls are noted in [calls]. A test
/// disposes it before it ends: the test binding fails a test that leaves a
/// timer pending, and checks before any tear-down runs.
HeroRotation _rotation(List<String> calls, {int slides = 3}) => HeroRotation(
  onDwellStart: () => calls.add('start'),
  onDwellEnd: () => calls.add('end'),
)..slideCount = slides;

const Duration _dwell = Duration(seconds: 5);
const Duration _justShort = Duration(milliseconds: 4999);
const Duration _oneMs = Duration(milliseconds: 1);

void main() {
  testWidgets('nothing is armed before start()', (tester) async {
    final calls = <String>[];
    final rotation = _rotation(calls);
    // A slide that becomes current, and a pause that comes and goes, arm
    // nothing while the rotation has not started.
    rotation
      ..slideBecameCurrent()
      ..hold(HeroPause.idle)
      ..release(HeroPause.idle)
      ..slideCount = 4;
    expect(rotation.rotating, isFalse);
    await tester.pump(const Duration(seconds: 12));
    expect(calls, isEmpty);
    // Started, it rotates: one dwell, armed now.
    rotation.start();
    expect(
      [rotation.rotating, calls],
      [
        true,
        ['start'],
      ],
    );
    await tester.pump(_justShort);
    expect(calls, ['start']);
    await tester.pump(_oneMs);
    expect(calls, ['start', 'end']);
    // A second start arms nothing more.
    rotation.start();
    expect(calls, ['start', 'end']);
    rotation.dispose();
  });

  testWidgets(
    'a slide that becomes current while rotating arms one 5 s one-shot timer and calls onDwellStart',
    (tester) async {
      final calls = <String>[];
      final rotation = _rotation(calls)..start();
      expect(calls, ['start']);
      await tester.pump(const Duration(seconds: 2));
      // A change's start: the dwell starts again, 5 s from now, and the one
      // armed by start() goes.
      rotation.slideBecameCurrent();
      expect(calls, ['start', 'start']);
      await tester.pump(_justShort);
      expect(calls, [
        'start',
        'start',
      ], reason: 'the first dwell was cancelled');
      await tester.pump(_oneMs);
      expect(calls, ['start', 'start', 'end']);
      // One-shot: nothing more comes.
      await tester.pump(const Duration(seconds: 20));
      expect(calls, ['start', 'start', 'end']);
      // Paused, a slide that becomes current arms nothing.
      rotation
        ..hold(HeroPause.focused)
        ..slideBecameCurrent();
      await tester.pump(const Duration(seconds: 6));
      expect(calls, ['start', 'start', 'end']);
      rotation.dispose();
    },
  );

  testWidgets(
    'a hold cancels the dwell; the last release arms a fresh 5 s; an earlier release arms nothing',
    (tester) async {
      final calls = <String>[];
      final rotation = _rotation(calls)..start();
      await tester.pump(const Duration(seconds: 2));
      rotation
        ..hold(HeroPause.focused)
        ..hold(HeroPause.idle);
      expect(rotation.rotating, isFalse);
      // The dwell armed at the start is gone: its end never comes.
      await tester.pump(const Duration(seconds: 10));
      expect(calls, ['start']);
      // A pause held twice is held once, and a pause that is not held
      // releases nothing.
      rotation
        ..hold(HeroPause.idle)
        ..release(HeroPause.person);
      expect(calls, ['start']);
      // An earlier release: still paused, nothing armed.
      rotation.release(HeroPause.focused);
      expect(
        [rotation.rotating, calls],
        [
          false,
          ['start'],
        ],
      );
      await tester.pump(const Duration(seconds: 10));
      expect(calls, ['start']);
      // The last release arms a fresh 5 s from now.
      rotation.release(HeroPause.idle);
      expect(
        [rotation.rotating, calls],
        [
          true,
          ['start', 'start'],
        ],
      );
      await tester.pump(_justShort);
      expect(calls, ['start', 'start']);
      await tester.pump(_oneMs);
      expect(calls, ['start', 'start', 'end']);
      // Every pause holds it, each on its own.
      for (final why in HeroPause.values) {
        calls.clear();
        rotation
          ..hold(why)
          ..slideBecameCurrent();
        expect([rotation.rotating, calls], [false, isEmpty], reason: why.name);
        rotation.release(why);
        expect(calls, ['start'], reason: why.name);
      }
      rotation.dispose();
    },
  );

  testWidgets('one slide never rotates', (tester) async {
    final calls = <String>[];
    final rotation = _rotation(calls, slides: 1)
      ..start()
      ..slideBecameCurrent();
    expect([rotation.rotating, calls], [false, isEmpty]);
    await tester.pump(const Duration(seconds: 12));
    expect(calls, isEmpty);
    // A second slide comes: a dwell starts. It goes again: it ends nothing.
    rotation.slideCount = 2;
    expect(
      [rotation.rotating, calls],
      [
        true,
        ['start'],
      ],
    );
    rotation.slideCount = 1;
    expect(rotation.rotating, isFalse);
    await tester.pump(const Duration(seconds: 12));
    expect(calls, ['start']);
    // None at all.
    rotation.slideCount = 0;
    expect(rotation.rotating, isFalse);
    rotation.dispose();
  });

  testWidgets(
    "the dwell's end is reported once, and nothing is pending after dispose",
    (tester) async {
      final calls = <String>[];
      final rotation = HeroRotation(
        onDwellStart: () => calls.add('start'),
        onDwellEnd: () => calls.add('end'),
      );
      rotation
        ..slideCount = 2
        ..start();
      await tester.pump(_dwell);
      expect(calls, ['start', 'end']);
      await tester.pump(const Duration(seconds: 20));
      expect(calls, ['start', 'end']);
      // Armed again, then disposed: its end never comes, and nothing it does
      // after arms or reports anything.
      rotation.slideBecameCurrent();
      expect(calls, ['start', 'end', 'start']);
      rotation.dispose();
      expect(rotation.rotating, isFalse);
      await tester.pump(const Duration(seconds: 10));
      rotation
        ..release(HeroPause.idle)
        ..hold(HeroPause.idle)
        ..release(HeroPause.idle)
        ..slideBecameCurrent()
        ..slideCount = 3;
      await tester.pump(const Duration(seconds: 10));
      expect(calls, ['start', 'end', 'start']);
      // The test binding fails a test that leaves a timer pending: none is.
    },
  );
}
