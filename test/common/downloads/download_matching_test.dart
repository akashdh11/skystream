// Plan 5B (Task 5B-8; 5B-R2): every line of the table that matches a row with
// what the executor says, and every pair that the table leaves open.
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show DownloadPhase;
import 'package:sky_downloads/sky_downloads.dart';
import 'package:skystream/common/downloads/download_matching.dart';

const _atWork = <ExecutorState>[
  StateQueued(),
  StateStarting(),
  StateRunning(bytes: 1),
  StateWaiting(WaitReason.noNetwork),
  StateWaiting(WaitReason.busy),
  StateWaiting(WaitReason.app),
];
const _paused = [
  StatePaused(PausedBy.order),
  StatePaused(PausedBy.systemProgress),
  StatePaused(PausedBy.nobody),
  StatePaused(PausedBy.notification),
];
const _done = StateDone('/films/a.mkv', size: 3);
const _stopped = StateStopped(StopReason.refused);
const _all = <ExecutorState?>[
  null,
  ..._atWork,
  ..._paused,
  StateCancelled(),
  _done,
  _stopped,
];

void main() {
  void expectStep(
    DownloadWish wish,
    Iterable<ExecutorState?> states,
    DownloadStep step, {
    bool wasAsked = false,
    bool isFromBefore = false,
    bool isOutdated = false,
    bool isOurs = true,
  }) {
    for (final state in states) {
      expect(
        stepFor(
          wish,
          state,
          wasAsked: wasAsked,
          isFromBefore: isFromBefore,
          isOutdated: isOutdated,
          isOurs: isOurs,
        ),
        step,
        reason: '$wish, $state',
      );
    }
  }

  test('what a row wants', () {
    expect(
      {for (final phase in DownloadPhase.values) phase: DownloadWish.of(phase)},
      {
        DownloadPhase.queued: DownloadWish.goesOn,
        DownloadPhase.starting: DownloadWish.goesOn,
        DownloadPhase.running: DownloadWish.goesOn,
        DownloadPhase.waiting: DownloadWish.goesOn,
        DownloadPhase.paused: DownloadWish.paused,
        DownloadPhase.failed: DownloadWish.failed,
        DownloadPhase.done: DownloadWish.done,
      },
    );
    expect(DownloadWish.of(null), DownloadWish.notOurs);
  });

  group('is to go on', () {
    const wish = DownloadWish.goesOn;
    test('at work: it is followed', () {
      expectStep(wish, _atWork, DownloadStep.follow);
      expectStep(wish, _atWork, DownloadStep.follow, wasAsked: true);
    });
    test("stopped in the system's own progress, or with the button of the "
        'notification: paused', () {
      expectStep(wish, [_paused[1], _paused[3]], DownloadStep.pause);
    });
    test('paused or cancelled, and nobody asked: it goes on', () {
      expectStep(wish, [
        _paused[0],
        _paused[2],
        const StateCancelled(),
      ], DownloadStep.goOn);
    });
    test(
      'paused or cancelled because we asked: nothing, the order goes on',
      () {
        expectStep(
          wish,
          [..._paused, const StateCancelled()],
          DownloadStep.nothing,
          wasAsked: true,
        );
      },
    );
    test('done: the file is looked at', () {
      expectStep(wish, [_done], DownloadStep.lookAtFile);
      expectStep(wish, [_done], DownloadStep.lookAtFile, wasAsked: true);
    });
    test('stopped: it has failed', () {
      expectStep(wish, [_stopped], DownloadStep.fail);
    });
    test('stopped before the row was ordered to begin: it goes on', () {
      expectStep(wish, [_stopped], DownloadStep.goOn, isFromBefore: true);
      // Whatever else it says counts as always.
      expectStep(wish, _atWork, DownloadStep.follow, isFromBefore: true);
      expectStep(wish, [_done], DownloadStep.lookAtFile, isFromBefore: true);
    });
    test('ordered since, and no engine has heard it: whatever stood still goes '
        'on, also what the notification had paused', () {
      expectStep(
        wish,
        [..._paused, const StateCancelled(), _stopped],
        DownloadStep.goOn,
        isOutdated: true,
      );
      expectStep(wish, _atWork, DownloadStep.follow, isOutdated: true);
      expectStep(wish, [_done], DownloadStep.lookAtFile, isOutdated: true);
    });
    test('unknown there: it is handed over again', () {
      expectStep(wish, [null], DownloadStep.goOn);
    });
  });

  test('paused or failed: at work is stopped there, done is looked at, and '
      'what stands still is left', () {
    for (final wish in [DownloadWish.paused, DownloadWish.failed]) {
      expectStep(wish, _atWork, DownloadStep.stopThere);
      expectStep(wish, [_done], DownloadStep.lookAtFile);
      expectStep(wish, [
        null,
        ..._paused,
        const StateCancelled(),
        _stopped,
      ], DownloadStep.nothing);
    }
  });

  test('done: what is left there goes', () {
    const wish = DownloadWish.done;
    expectStep(wish, [null], DownloadStep.nothing);
    expectStep(wish, [_done], DownloadStep.forgetThere);
    expectStep(wish, [
      ..._atWork,
      ..._paused,
      const StateCancelled(),
      _stopped,
    ], DownloadStep.removeThere);
  });

  test('being removed: whatever it does, its removal is finished', () {
    expectStep(DownloadWish.removed, _all, DownloadStep.finishRemoval);
  });

  test("no row: ours is removed there, one of v2's is left alone", () {
    const known = [..._atWork, ..._paused, StateCancelled(), _stopped];
    expectStep(DownloadWish.none, known, DownloadStep.removeThere);
    // Whoever took its row left the film, or it is gone.
    expectStep(DownloadWish.none, [_done], DownloadStep.forgetThere);
    expectStep(DownloadWish.none, _all, DownloadStep.nothing, isOurs: false);
    expectStep(DownloadWish.none, [null], DownloadStep.nothing);
  });

  test("a row of v2's or without a phase is never touched", () {
    expectStep(DownloadWish.notOurs, _all, DownloadStep.nothing);
    expectStep(DownloadWish.notOurs, _all, DownloadStep.nothing, isOurs: false);
  });
}
