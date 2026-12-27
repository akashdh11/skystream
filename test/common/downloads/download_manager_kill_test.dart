// Plan 5B (Task 5B-8; 5B-R2, R12): the app is killed before and after every single
// step of every line of the table, of a start and of a removal. The next start
// of the app has to bring it to the same end: no download that nobody can see,
// and no row that nothing happens to.
import 'dart:async';
import 'dart:io';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sky_data/sky_data.dart';
import 'package:sky_downloads/sky_downloads.dart';
import 'package:skystream/common/downloads/download_link.dart';
import 'package:skystream/common/downloads/download_places.dart';
import 'package:skystream/common/downloads/downloads_at_work.dart';
import 'package:skystream/common/downloads/film_head.dart';
import 'package:skystream/common/downloads/left_films.dart';
import 'package:skystream/common/downloads/take_over.dart';
import 'package:skystream/common/downloads/title_downloads.dart';
import 'package:skystream/common/downloads/v2_parts.dart';
import 'package:skystream/common/downloads/v2_tasks.dart';

import '../../support/fake_download_executor.dart';
import 'support/download_bench.dart';

/// Asks no site for anything.
class _NoHeads implements FilmHeads {
  @override
  Duration get solveLimit => Duration.zero;

  @override
  Future<FilmHead> of(SavedLink link, {required int count}) async =>
      const HeadRefused();
}

/// What a system with our own engine has beside it, once nothing is left of
/// v2's.
LeftFilms Function(DownloadRecordStore store) _nothingOfV2(
  DownloadBench bench,
) => (store) {
  final parts = V2Parts(
    folder: p.join(bench.device.root.path, 'v2_parts'),
    atWork: DownloadsAtWork(),
  );
  return LeftFilms(
    takeOver: V2TakeOver(
      store: store,
      tasks: V2Tasks(
        importIsDone: () => false,
        support: () => bench.device.root,
      ),
      parts: parts,
      places: DownloadPlaces(),
      sites: bench.sites,
      importIsDone: () => false,
      isAllRead: () async => false,
      folders: () async => bench.device.ofV2,
      saved: bench.device.files.folders,
      installedAt: () async => null,
    ),
    parts: parts,
    heads: _NoHeads(),
    space: bench.space,
    isOnline: () async => false,
  );
};

const _id = 'v3-a';
const StateRunning _runs = StateRunning(bytes: 5, total: 10);

/// Runs [act] in one start of the app that is killed at each step in turn, then
/// [then] in the next, which has to come to [isRight].
Future<void> _killEverywhere({
  required Future<void> Function(DownloadBench bench) arrange,
  required Future<void> Function(AppRun run) act,
  required FutureOr<bool> Function(DownloadBench bench) isRight,
  Future<void> Function(DownloadBench bench, AppRun run)? then,
}) async {
  var isOver = false;
  var steps = 0;
  for (var at = 1; !isOver; at++) {
    for (final isAfter in [false, true]) {
      final bench = DownloadBench();
      await arrange(bench);
      final kill = KillSwitch(at: at, isAfter: isAfter);
      final first = bench.open(kill: kill);
      unawaited(act(first));
      await until(
        () async => kill.isDead || await isRight(bench),
        reason: 'not killed: ${kill.steps}',
      );
      // What still runs of it has the time to run into its end.
      await pumpEventQueue(times: 50);
      if (!kill.isDead) isOver = true;
      steps = kill.steps.length;

      bench.world.meanwhile = null;
      final second = bench.open();
      final where = 'killed ${isAfter ? 'after' : 'before'} ${kill.steps}';
      await second.manager.attend();
      await then?.call(bench, second);
      await until(() => isRight(bench), reason: where);
      // And it stays so.
      await second.manager.attend();
      await pumpEventQueue(times: 50);
      expect(await isRight(bench), isTrue, reason: 'later on, $where');
    }
  }
  expect(steps, greaterThan(1), reason: 'something was there to kill');
}

void main() {
  // Each kill has a device of its own.
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  /// Whether [_id] is in [phase], and the executor has it as [isThere] says.
  Future<bool> stands(
    DownloadBench bench,
    DownloadPhase phase, {
    bool Function(ExecutorState? state)? isThere,
    DownloadProblem? problem,
  }) async {
    final record = await bench.store.record(_id);
    return record?.phase == phase &&
        record?.problem == problem &&
        (isThere?.call(bench.world.states[_id]) ?? true);
  }

  void line(
    String name, {
    required Future<void> Function(DownloadBench bench) arrange,
    required FutureOr<bool> Function(DownloadBench bench) isRight,
  }) => test(
    name,
    () => _killEverywhere(
      arrange: arrange,
      act: (run) => run.manager.attend(),
      isRight: isRight,
    ),
  );

  group('each line of the table', () {
    line(
      'to go on, and at work there: followed',
      arrange: (bench) async {
        await bench.row(_id, phase: DownloadPhase.queued);
        bench.world.states[_id] = _runs;
      },
      isRight: (bench) =>
          stands(bench, DownloadPhase.running, isThere: (it) => it == _runs),
    );
    line(
      "to go on, stopped in the system's progress: paused",
      arrange: (bench) async {
        await bench.row(_id);
        bench.world.states[_id] = const StatePaused(PausedBy.systemProgress);
      },
      isRight: (bench) => stands(bench, DownloadPhase.paused),
    );
    for (final state in const [
      StatePaused(PausedBy.nobody),
      StatePaused(PausedBy.order),
      StateCancelled(),
    ]) {
      line(
        'to go on, there $state, and nobody asked: it goes on',
        arrange: (bench) async {
          await bench.row(_id);
          bench.world.states[_id] = state;
        },
        isRight: (bench) => stands(
          bench,
          DownloadPhase.queued,
          isThere: (it) => it is StateQueued,
        ),
      );
    }
    for (final phase in [DownloadPhase.running, DownloadPhase.paused]) {
      line(
        '${phase.name}, and done there: done, and forgotten there',
        arrange: (bench) async {
          await bench.row(_id, phase: phase);
          // Another one is the reason to look at all: what is left at the
          // downloader of one that has ended waits for that.
          await bench.row('v3-b', item: filmOf(2));
          bench.world.states[_id] = StateDone(bench.film(_id), size: 10);
        },
        isRight: (bench) =>
            stands(bench, DownloadPhase.done, isThere: (it) => it == null),
      );
    }
    line(
      'to go on, done there, and the film is not: failed, and forgotten there',
      arrange: (bench) async {
        await bench.row(_id);
        await bench.row('v3-b', item: filmOf(2));
        bench.world.states[_id] = StateDone(
          '${bench.target(_id)}.mkv',
          size: 10,
        );
      },
      isRight: (bench) =>
          stands(bench, DownloadPhase.failed, isThere: (it) => it == null),
    );
    line(
      'to go on, stopped there: failed, with its reason',
      arrange: (bench) async {
        await bench.row(_id);
        bench.world.states[_id] = const StateStopped(StopReason.noSpace);
      },
      isRight: (bench) => stands(
        bench,
        DownloadPhase.failed,
        problem: DownloadProblem.noSpace,
        isThere: (it) => it is StateStopped,
      ),
    );
    for (final bytes in [9, 10]) {
      line(
        'to go on, unknown there: handed over again, under the same id, and a '
        'file of $bytes of its 10 bytes at its place is not taken for its film',
        arrange: (bench) async {
          await bench.row(_id);
          bench.film(_id, bytes: bytes);
        },
        isRight: (bench) async =>
            await stands(
              bench,
              DownloadPhase.queued,
              isThere: (it) => it is StateQueued,
            ) &&
            File('${bench.target(_id)}.mkv').lengthSync() == bytes,
      );
    }
    line(
      'to go on, unknown there, and without a link: the link is dead',
      arrange: (bench) => bench.row(_id, hasLink: false),
      isRight: (bench) => stands(
        bench,
        DownloadPhase.failed,
        problem: DownloadProblem.linkExpired,
      ),
    );
    for (final (phase, problem) in [
      (DownloadPhase.paused, null),
      (DownloadPhase.failed, DownloadProblem.siteBusy),
    ]) {
      line(
        '${phase.name}, and at work there: stopped there too, its part kept',
        arrange: (bench) async {
          await bench.row(_id, phase: phase, problem: problem);
          // Another one is the reason to look at all.
          await bench.row('v3-b', item: filmOf(2));
          bench.world.states[_id] = _runs;
        },
        isRight: (bench) => stands(
          bench,
          phase,
          problem: problem,
          isThere: (it) => it is StatePaused,
        ),
      );
    }
    line(
      'done, and still there: gone there',
      arrange: (bench) async {
        await bench.row(
          _id,
          phase: DownloadPhase.done,
          file: DownloadFile(bench.film(_id)),
        );
        await bench.row('v3-b', item: filmOf(2));
        bench.world.states[_id] = _runs;
      },
      isRight: (bench) =>
          stands(bench, DownloadPhase.done, isThere: (it) => it == null),
    );
    for (final state in <ExecutorState?>[
      null,
      _runs,
      const StatePaused(PausedBy.order),
      const StateStopped(StopReason.refused),
    ]) {
      line(
        'being removed, there $state: nothing is left of it',
        arrange: (bench) async {
          await bench.row(_id);
          await bench.store.markRemoving([_id]);
          if (state != null) bench.world.states[_id] = state;
        },
        isRight: (bench) async =>
            await bench.store.isEmpty() && bench.world.states.isEmpty,
      );
    }
    line(
      'being removed, and done there: its film goes too',
      arrange: (bench) async {
        await bench.row(_id);
        await bench.store.markRemoving([_id]);
        await bench.row('v3-b', item: filmOf(2));
        bench.world.states[_id] = StateDone(bench.film(_id), size: 10);
      },
      isRight: (bench) async =>
          (await bench.rows()).length == 1 &&
          (await bench.store.removing()).isEmpty &&
          !bench.world.states.containsKey(_id) &&
          !File('${bench.target(_id)}.mkv').existsSync(),
    );
    line(
      "no row: ours is removed there, and where the package itself downloads, "
      "one of v2's is left alone",
      arrange: (bench) async {
        await bench.row('v3-b', item: filmOf(2));
        bench.world.states[_id] = _runs;
        bench.world.states['8a1e'] = _runs;
      },
      isRight: (bench) =>
          !bench.world.states.containsKey(_id) &&
          bench.world.isAtWork('v3-b') &&
          bench.world.isAtWork('8a1e'),
    );
    line(
      "no row: at our own engine one that was taken over from v2 is ours too",
      arrange: (bench) async {
        bench.left = _nothingOfV2(bench);
        await bench.row('v3-b', item: filmOf(2));
        bench.world.states[_id] = _runs;
        bench.world.states['8a1e'] = _runs;
      },
      isRight: (bench) =>
          bench.world.states.length == 1 && bench.world.isAtWork('v3-b'),
    );
    line(
      'no row, and done there: only forgotten, and its film stays',
      arrange: (bench) async {
        await bench.row('v3-b', item: filmOf(2));
        bench.world.states[_id] = StateDone(bench.film(_id), size: 10);
      },
      isRight: (bench) =>
          !bench.world.states.containsKey(_id) &&
          !bench.world.toldTo('remove').contains(_id) &&
          File('${bench.target(_id)}.mkv').existsSync(),
    );
  });

  test('a start: afterwards there is one download that goes on, or none and '
      'nothing there', () async {
    Future<bool> isWhole(DownloadBench bench) async {
      final rows = await bench.rows();
      return rows.length == 1 &&
          rows.single.phase == DownloadPhase.queued &&
          bench.world.states.length == 1 &&
          bench.world.isAtWork(rows.single.taskId);
    }

    final request = DownloadRequest(
      item: filmOf(1),
      link: linkTo('a'),
      bytes: 10,
    );
    var none = 0;
    await _killEverywhere(
      arrange: (_) async {},
      act: (run) => run.manager.start(request),
      isRight: isWhole,
      then: (bench, run) async {
        await pumpEventQueue(times: 50);
        if ((await bench.rows()).isEmpty) {
          none++;
          expect(bench.world.states, isEmpty);
        } else {
          await until(() => isWhole(bench));
        }
        // Whoever presses Download again has one download, not two.
        final answer = await run.manager.start(request);
        expect(
          answer,
          isIn([DownloadStart.started, DownloadStart.alreadyThere]),
        );
      },
    );
    expect(none, greaterThan(0));
  });

  for (final isKnown in [false, true]) {
    test(
      'a failed one${isKnown ? ', that the executor still knows,' : ''} with '
      'a new link: it goes on, or is as it was',
      () async {
        final request = DownloadRequest(
          item: filmOf(1),
          link: linkTo('new'),
          bytes: 10,
        );
        const refused = StateStopped(StopReason.refused);
        await _killEverywhere(
          arrange: (bench) async {
            await bench.row(
              _id,
              phase: DownloadPhase.failed,
              problem: DownloadProblem.linkExpired,
            );
            if (isKnown) bench.world.states[_id] = refused;
          },
          act: (run) => run.manager.start(request),
          isRight: (bench) async =>
              await stands(
                bench,
                DownloadPhase.queued,
                isThere: (it) => it is StateQueued,
              ) &&
              bench.world.orders[_id]!.recipe.address.contains('/new.mkv') &&
              bench.world.orders[_id]!.recipe.justChosen,
          then: (bench, run) async {
            final row = (await bench.store.record(_id))!;
            if (row.phase != DownloadPhase.failed) return;
            expect(bench.world.states[_id], isKnown ? refused : null);
            // It hasn't failed with the new link, which nobody has asked.
            final link = SavedLink.read(row.link)!;
            expect(link.address.path, isNot('/new.mkv'));
            await run.manager.start(request);
          },
        );
      },
    );
  }

  test('a pause and a resume: it ends as the row says', () async {
    for (final isPause in [true, false]) {
      final own = DownloadId.of(filmOf(1));
      final wanted = isPause ? DownloadPhase.paused : DownloadPhase.queued;
      await _killEverywhere(
        arrange: (bench) async {
          await bench.row(
            _id,
            phase: isPause ? DownloadPhase.running : DownloadPhase.paused,
          );
          bench.world.states[_id] = isPause
              ? _runs
              : const StatePaused(PausedBy.order, bytes: 5, total: 10);
          // Keeps the executor needed whatever became of the order.
          await bench.row('v3-b', item: filmOf(2));
        },
        act: (run) async {
          await run.manager.attend();
          await (isPause ? run.manager.pause(own) : run.manager.resume(own));
        },
        isRight: (bench) async =>
            await bench.phaseOf(_id) == wanted &&
            bench.world.isAtWork(_id) != isPause,
        then: (bench, run) async {
          final isAtWork = bench.world.isAtWork(_id);
          final phase = await bench.phaseOf(_id);
          // Whatever the kill has left, the two say the same.
          expect(isAtWork, phase != DownloadPhase.paused);
          await (isPause ? run.manager.pause(own) : run.manager.resume(own));
        },
      );
    }
  });

  for (final finishes in [false, true]) {
    test('a removal${finishes ? ' while it finishes' : ''}: it is there as '
        'before, or nothing is left', () async {
      late String film;
      await _killEverywhere(
        arrange: (bench) async {
          film = '${bench.target(_id)}.mkv';
          await bench.row(_id);
          bench.world.states[_id] = _runs;
          bench.world.meanwhile = (order, id) async {
            if (!finishes || order != 'remove') return;
            bench.film(_id);
            bench.world.say(id, StateDone(film, size: 10));
          };
        },
        act: (run) async {
          await run.manager.attend();
          await run.manager.cancel(DownloadId.of(filmOf(1)));
        },
        isRight: (bench) async =>
            await bench.store.isEmpty() &&
            bench.world.states.isEmpty &&
            !File(film).existsSync(),
        then: (bench, run) async {
          if ((await bench.rows()).isNotEmpty) {
            expect(bench.world.isAtWork(_id), isTrue);
            await run.manager.cancel(DownloadId.of(filmOf(1)));
          }
        },
      );
    });
  }

  test("a removal beside somebody else's film at its place: that one stays, "
      'whenever the app is killed', () async {
    late File other;
    await _killEverywhere(
      arrange: (bench) async {
        await bench.row(_id);
        bench.world.states[_id] = _runs;
        other = File(bench.film(_id));
      },
      act: (run) async {
        await run.manager.attend();
        await run.manager.cancel(DownloadId.of(filmOf(1)));
      },
      isRight: (bench) async {
        expect(other.lengthSync(), 10);
        return await bench.store.isEmpty() && bench.world.states.isEmpty;
      },
      then: (bench, run) async {
        if ((await bench.rows()).isNotEmpty) {
          await run.manager.cancel(DownloadId.of(filmOf(1)));
        }
      },
    );
  });

  test('one that fetches a film anew in its own row keeps its id through a '
      'kill', () async {
    await _killEverywhere(
      arrange: (bench) => bench.row(
        _id,
        phase: DownloadPhase.done,
        file: DownloadFile(p.join(bench.device.usual, 'Skystream', 'x.mkv')),
      ),
      act: (run) => run.manager.start(
        DownloadRequest(item: filmOf(1), link: linkTo('a'), bytes: 10),
      ),
      isRight: (bench) => stands(
        bench,
        DownloadPhase.queued,
        isThere: (it) => it is StateQueued,
      ),
      then: (bench, run) async {
        if (await bench.phaseOf(_id) == DownloadPhase.done) {
          await run.manager.start(
            DownloadRequest(item: filmOf(1), link: linkTo('a'), bytes: 10),
          );
        }
      },
    );
  });
}
