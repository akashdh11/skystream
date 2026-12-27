// HeroChanges on the host, its hook driven by hand: what the kit idle and
// decode suites read of the hero's slide changes (plan 3C, Rulings 3C-3,
// 3C-25 and 3C-30). The hero calls the hook at a change's start, its fade's
// end and once it has settled; here each phase is heard as the test says.

import 'dart:developer' show Timeline;

import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart' show NfHero, NfHeroTransitionPhase;

import '../../integration_test/perf/support/hero_changes.dart';

/// Tells the installed hook of [phase], as a hero does.
void _hear(NfHeroTransitionPhase phase) => NfHero.transitionHook!(phase);

/// Lets the futures that are ready run.
Future<void> _settleFutures() => Future<void>.delayed(Duration.zero);

void main() {
  // A hook left by a failed test would be heard by the next one.
  tearDown(() => NfHero.transitionHook = null);

  test('changing is true from start to settled', () {
    final changes = HeroChanges.install();
    addTearDown(changes.uninstall);
    expect((changes.changing, changes.started), (false, 0));
    _hear(NfHeroTransitionPhase.start);
    expect((changes.changing, changes.started), (true, 1));
    _hear(NfHeroTransitionPhase.fadeEnd);
    expect(
      (changes.changing, changes.started),
      (true, 1),
      reason: 'the settle frame is part of the change (Ruling 3C-30)',
    );
    _hear(NfHeroTransitionPhase.settled);
    expect((changes.changing, changes.started), (false, 1));
    // A hero removed in the middle of its fade reports settled with no
    // fadeEnd (Ruling 3C-3). One removed between its fadeEnd and its settled
    // reports settled after its fadeEnd, as the first change here does.
    _hear(NfHeroTransitionPhase.start);
    expect((changes.changing, changes.started), (true, 2));
    _hear(NfHeroTransitionPhase.settled);
    expect((changes.changing, changes.started), (false, 2));
  });

  // Plan 3C (Ruling 3C-65): the rotating idle test compares the settled
  // count with the started one over its window, so a change that never
  // settles, whose open span would hide every request after it, fails it.
  test('settled counts every settled heard, with or without a fadeEnd', () {
    final changes = HeroChanges.install();
    addTearDown(changes.uninstall);
    expect(changes.settled, 0);
    _hear(NfHeroTransitionPhase.start);
    _hear(NfHeroTransitionPhase.fadeEnd);
    expect(changes.settled, 0, reason: 'a change that faded in is not over');
    _hear(NfHeroTransitionPhase.settled);
    expect(changes.settled, 1);
    // A hero removed in the middle of its fade: settled with no fadeEnd,
    // which leaves no entry in settles, and is counted all the same.
    _hear(NfHeroTransitionPhase.start);
    _hear(NfHeroTransitionPhase.settled);
    expect((changes.settled, changes.settles.length), (2, 1));
    // A change still open is started and not settled.
    _hear(NfHeroTransitionPhase.start);
    expect((changes.started, changes.settled, changes.changing), (3, 2, true));
    _hear(NfHeroTransitionPhase.fadeEnd);
    _hear(NfHeroTransitionPhase.settled);
    expect((changes.started, changes.settled, changes.changing), (3, 3, false));
  });

  // Plan 3B (Ruling 3B-23): cache_cap_test takes the decode audit's length at
  // each change's start, and reads it again at its settled, through onPhase.
  // So onPhase hears each phase as it comes, in order, once the counts have
  // taken it in.
  test('onPhase hears start, fadeEnd and settled in order', () {
    final heard =
        <(NfHeroTransitionPhase, {bool changing, int started, int settled})>[];
    late final HeroChanges changes;
    changes = HeroChanges.install(
      onPhase: (phase) => heard.add((
        phase,
        changing: changes.changing,
        started: changes.started,
        settled: changes.settled,
      )),
    );
    addTearDown(changes.uninstall);
    expect(heard, isEmpty);
    _hear(NfHeroTransitionPhase.start);
    expect(heard, [
      (NfHeroTransitionPhase.start, changing: true, started: 1, settled: 0),
    ]);
    _hear(NfHeroTransitionPhase.fadeEnd);
    expect(heard, [
      (NfHeroTransitionPhase.start, changing: true, started: 1, settled: 0),
      (NfHeroTransitionPhase.fadeEnd, changing: true, started: 1, settled: 0),
    ]);
    _hear(NfHeroTransitionPhase.settled);
    expect(heard, [
      (NfHeroTransitionPhase.start, changing: true, started: 1, settled: 0),
      (NfHeroTransitionPhase.fadeEnd, changing: true, started: 1, settled: 0),
      (NfHeroTransitionPhase.settled, changing: false, started: 1, settled: 1),
    ]);
    // A hero removed in the middle of its fade: start, then settled, with no
    // fadeEnd between them.
    _hear(NfHeroTransitionPhase.start);
    _hear(NfHeroTransitionPhase.settled);
    expect(heard.skip(3), [
      (NfHeroTransitionPhase.start, changing: true, started: 2, settled: 1),
      (NfHeroTransitionPhase.settled, changing: false, started: 2, settled: 2),
    ]);
  });

  test('settleMs holds settled − fadeEnd for each change', () async {
    final changes = HeroChanges.install();
    addTearDown(changes.uninstall);
    // Each phase is read on the timeline's clock as it is heard, so each time
    // lies between what the test reads round its call, and each span between
    // the two calls.
    final bounds = <(double, double)>[];
    final heard = <({(int, int) fadeEnd, (int, int) settled})>[];
    for (final wait in const [
      Duration(milliseconds: 20),
      Duration(milliseconds: 45),
    ]) {
      _hear(NfHeroTransitionPhase.start);
      final beforeFadeEnd = Timeline.now;
      _hear(NfHeroTransitionPhase.fadeEnd);
      final afterFadeEnd = Timeline.now;
      await Future<void>.delayed(wait);
      final beforeSettled = Timeline.now;
      _hear(NfHeroTransitionPhase.settled);
      final afterSettled = Timeline.now;
      bounds.add((
        (beforeSettled - afterFadeEnd) / 1000,
        (afterSettled - beforeFadeEnd) / 1000,
      ));
      heard.add((
        fadeEnd: (beforeFadeEnd, afterFadeEnd),
        settled: (beforeSettled, afterSettled),
      ));
    }
    // A change with no fadeEnd has no span to hold.
    _hear(NfHeroTransitionPhase.start);
    _hear(NfHeroTransitionPhase.settled);
    final spans = changes.settleMs;
    expect(spans, hasLength(2), reason: '$spans');
    for (var i = 0; i < 2; i++) {
      final (low, high) = bounds[i];
      expect(
        spans[i],
        inInclusiveRange(low, high),
        reason: 'change ${i + 1}: in milliseconds',
      );
    }
    expect(
      spans.first,
      greaterThanOrEqualTo(20),
      reason: 'the first change waited 20 ms between the two',
    );
    expect(spans.last, greaterThanOrEqualTo(45));
    // The times themselves, on the clock the engine's frame timings use, so a
    // suite can count the frames begun between the two.
    final times = changes.settles;
    expect(times, hasLength(2), reason: '$times');
    for (var i = 0; i < 2; i++) {
      final (:fadeEnd, :settled) = times[i];
      expect(
        fadeEnd,
        inInclusiveRange(heard[i].fadeEnd.$1, heard[i].fadeEnd.$2),
        reason: 'change ${i + 1}: its fadeEnd, in microseconds',
      );
      expect(
        settled,
        inInclusiveRange(heard[i].settled.$1, heard[i].settled.$2),
        reason: 'change ${i + 1}: its settled, in microseconds',
      );
      expect(spans[i], (settled - fadeEnd) / 1000);
    }
  });

  test('untilSettled completes at the next settled, and times out naming the '
      'changes seen', () async {
    final changes = HeroChanges.install();
    addTearDown(changes.uninstall);
    // A change that settled before the call is not the one it waits for.
    _hear(NfHeroTransitionPhase.start);
    _hear(NfHeroTransitionPhase.fadeEnd);
    _hear(NfHeroTransitionPhase.settled);
    var done = false;
    final waited = changes
        .untilSettled(within: const Duration(seconds: 10))
        .then((_) => done = true);
    await _settleFutures();
    expect(done, isFalse, reason: 'a change settled before the call');
    _hear(NfHeroTransitionPhase.start);
    _hear(NfHeroTransitionPhase.fadeEnd);
    await _settleFutures();
    expect(done, isFalse, reason: 'the next change has not settled');
    _hear(NfHeroTransitionPhase.settled);
    await waited;
    expect(done, isTrue);

    // A change that starts and never settles: the wait gives up, and says
    // what it saw.
    _hear(NfHeroTransitionPhase.start);
    await expectLater(
      changes.untilSettled(within: const Duration(milliseconds: 50)),
      throwsA(
        isA<TestFailure>().having(
          (failure) => failure.message,
          'message',
          allOf(
            contains('0.05 s'),
            contains('3 started'),
            contains('2 faded in'),
            contains('2 settled'),
            contains('one in progress'),
          ),
        ),
      ),
    );
    // The wait that gave up is not held: a later settled completes the next
    // wait alone.
    final next = changes.untilSettled(within: const Duration(seconds: 10));
    _hear(NfHeroTransitionPhase.settled);
    await next;
  });

  test('uninstall clears the hook', () {
    final changes = HeroChanges.install();
    expect(NfHero.transitionHook, isNotNull);
    changes.uninstall();
    expect(NfHero.transitionHook, isNull);
    // A hook installed since is another's, and stays.
    final later = HeroChanges.install();
    changes.uninstall();
    expect(NfHero.transitionHook, isNotNull);
    later.uninstall();
    expect(NfHero.transitionHook, isNull);
  });
}
