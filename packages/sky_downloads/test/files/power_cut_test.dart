// The one promise that the whole engine stands on: the journal never names a
// byte that the disk doesn't have after a power cut, nor two films in one part.
//
// A run does everything that a download does with its two files: two
// connections, syncs, writes during a sync, going back to a place in the
// middle, and giving the part up for another film. It is cut off behind each of
// its steps, and of what wasn't synced any part is left. Then the disk is held
// against its journal, and the download goes on to its end.

import 'dart:math' as math;

import 'package:sky_downloads/sky_downloads.dart';
import 'package:sky_downloads/testing.dart';
import 'package:test/test.dart';

import '../support/examples.dart';

/// The film that the download begins with.
final _first = SeedFilm(1, 12345);

/// The same film up to the byte [_same]. The site serves this one later on.
final _changed = _first.differing(_same);
const int _same = 5000;

/// Quite another one, smaller, with which it ends.
final _last = SeedFilm(2, 9077);

final _recipe = recipeOf('v3-a');
final _journalAt = journalPath('v3-a');
const _file = '$films/A title.mp4';

final Map<SeedFilm, List<int>> _whole = {
  for (final film in [_first, _changed, _last]) film: film.bytes(0),
};

/// How many writes into a part began while that part was synced.
int _writesInSync = 0;

/// A disk that takes its time for a sync, so that others write meanwhile.
/// [before] comes first at each step.
LossyDisk _disk({Future<void> Function(DiskStep step)? before}) {
  final disk = LossyDisk(folders: ['/app', films]);
  var syncing = 0;
  return disk
    ..onStep = (step, path) async {
      await before?.call(step);
      if (path != _recipe.part) return;
      if (step == DiskStep.write && syncing > 0) _writesInSync++;
      if (step != DiskStep.sync) return;
      syncing++;
      await _rounds(30);
      syncing--;
    };
}

/// Lets everybody else go on, so many times.
Future<void> _rounds(int count) async {
  for (var i = 0; i < count; i++) {
    await null;
  }
}

Future<PartRecord?> _open(LossyDisk disk) async {
  final folder = EngineFolder(disk, engine);
  await folder.take();
  await folder.writeRecipe(_recipe);
  return switch (await folder.openPart(_recipe)) {
    PartReady(:final record) => record,
    PartRenamed() || PartOfNewerApp() => null,
  };
}

/// A download from its beginning.
Future<void> _run(LossyDisk disk) async {
  final record = (await _open(disk))!;
  await record.note((it) => it.sized(_first.size).withRanges(true));
  final a = await record.writer();
  final b = await record.writer();
  Future<void> write(PartWriter to, SeedFilm film, int from, int end) =>
      to.write(from, film.bytes(from, end));

  /// Writes when a sync that was just asked for is under way.
  Future<void> inSync(PartWriter to, SeedFilm film, int from, int end) =>
      _rounds(10).then((_) => write(to, film, from, end));

  await Future.wait([write(a, _first, 0, 1700), write(b, _first, 6000, 7000)]);
  await write(a, _first, 1700, 3000);
  await Future.wait([
    record.sync(),
    write(a, _first, 3000, 4500),
    inSync(b, _first, 7000, 8200),
  ]);
  await write(a, _first, 4500, 6000);
  await record.sync();

  // From a place in the middle on it is another film.
  await write(b, _first, 8200, 9000);
  await record.cutBackTo(_same);
  await write(a, _changed, _same, 7300);
  await Future.wait([record.sync(), inSync(b, _changed, 9000, 9900)]);
  await write(a, _changed, 7300, 8000);
  await record.sync();

  await _finish(record, a, startOver: true);
}

/// Loads the last film to its end, from the start or what is missing of it.
Future<void> _finish(
  PartRecord record,
  PartWriter writer, {
  required bool startOver,
}) async {
  if (startOver) {
    await record.cutBackTo(
      0,
      change: (it) => it.going().sized(_last.size).startedOver(),
    );
  }
  var writes = 0;
  while (true) {
    final gap = record.have.firstGap(_last.size);
    if (gap == null) break;
    final (:from, to: end) = gap;
    await writer.write(from, _last.bytes(from, math.min(from + 1500, end!)));
    if (++writes % 2 == 0) await record.sync();
  }
  // Only what is on the disk for sure can be done.
  await record.sync();
  await writer.close();
  await record.close(change: (it) => it.named(_file).done());
}

/// Goes on after a kill or a power cut, as an engine would.
Future<void> _goOn(LossyDisk disk) async {
  final record = (await _open(disk))!;
  await _finish(
    record,
    await record.writer(),
    startOver: record.journal.size != _last.size,
  );
}

/// Holds the part against the journal, and gives the journal, or null when
/// there is none yet.
Journal? _check(LossyDisk disk, String when) {
  final read = Journal.read(disk.contentOf(_journalAt));
  if (read is FileMissing) return null;
  // Never a broken one.
  final journal = (read as FileFound<Journal>).value;
  final part = disk.contentOf(_recipe.part) ?? const <int>[];
  if (journal.have.end > part.length) {
    fail('$when: $journal, and the part has ${part.length} bytes');
  }
  final possible = journal.size == _last.size ? [_last] : [_first, _changed];
  final isOne = possible.any((film) {
    final whole = _whole[film]!;
    for (final (:from, :to) in journal.have.all) {
      for (var at = from; at < to; at++) {
        if (part[at] != whole[at]) return false;
      }
    }
    return true;
  });
  if (!isOne) fail('$when: $journal lists bytes that are no film');
  return journal;
}

void _checkEnd(LossyDisk disk, String when) {
  final journal = _check(disk, when)!;
  expect(journal.phase, JournalPhase.done, reason: when);
  expect(disk.contentOf(_recipe.part), _whole[_last], reason: when);
}

/// Ends [run] with the power, behind [steps] more steps.
Future<void> _cutOff(
  LossyDisk disk,
  int steps,
  Future<void> Function(LossyDisk disk) run,
) async {
  disk.powerFailsAfter = steps;
  try {
    await run(disk);
  } on PowerFailure {
    // As it should be.
  }
}

void main() {
  late int steps;

  setUpAll(() async {
    final disk = _disk();
    await _run(disk);
    disk.powerCut();
    _checkEnd(disk, 'without a cut');
    steps = disk.steps;
    // Enough that the loops below say something.
    expect(steps, greaterThan(80));
    expect(_writesInSync, greaterThanOrEqualTo(2));
  });

  test('a power cut behind every step, with any part of the rest', () async {
    final listed = <int?, int>{};
    var overlapping = 0;
    for (var after = 0; after <= steps; after++) {
      final policies = <(String, Survives)>[
        ('nothing', Survivors.nothing),
        ('everything', Survivors.everything),
        ('names', Survivors.names),
        ('contents', Survivors.contents),
        ('lengths', Survivors.lengths),
        ('even', Survivors.everyOther()),
        ('odd', Survivors.everyOther(first: false)),
        for (var i = 0; i < 12; i++) ...[
          ('only $i', Survivors.only(i)),
          ('all but $i', Survivors.allBut(i)),
          ('first $i', Survivors.first(i)),
        ],
        for (var seed = 0; seed < 6; seed++)
          ('chance $seed', Survivors.byChance(seed)),
      ];
      for (final (name, survives) in policies) {
        final when = 'after $after steps, $name left';
        final disk = _disk();
        await _cutOff(disk, after, _run);
        disk.powerCut(survives);
        final journal = _check(disk, when);
        if (journal != null && journal.have.isNotEmpty) {
          listed.update(journal.size, (n) => n + 1, ifAbsent: () => 1);
          if (journal.have.end > _same && journal.size == _first.size) {
            overlapping++;
          }
        }
        // It goes on from there, and the film is right to the byte.
        if (name == 'nothing' || name == 'chance 1' || name == 'even') {
          await _goOn(disk);
          disk.powerCut();
          _checkEnd(disk, '$when, then on');
        }
      }
    }
    // A journal that says nothing would keep the promise too.
    expect(listed.keys, containsAll([_first.size, _last.size]));
    expect(overlapping, greaterThan(100));
  });

  test('a kill behind every step, and then a power cut behind every step of '
      'what follows', () async {
    // The kill takes nothing, so what follows builds on files that a power cut
    // can still take away.
    for (var after = 0; after <= steps; after++) {
      for (var then = 0; ; then++) {
        final when = 'killed after $after steps, cut after $then more';
        final disk = _disk();
        await _cutOff(disk, after, _run);
        disk.kill();
        _check(disk, when);
        await _cutOff(disk, then, _goOn);
        final ended = disk.powerFailsAfter != 0;
        disk.powerCut(switch ((after + then) % 3) {
          0 => Survivors.nothing,
          1 => Survivors.contents,
          _ => Survivors.byChance(after * 1000 + then),
        });
        _check(disk, when);
        if (ended) {
          _checkEnd(disk, when);
          break;
        }
      }
    }
  });

  test(
    'a sync that fails at any time costs no more than a repetition',
    () async {
      for (var fails = 1; ; fails++) {
        var syncs = 0;
        final disk = _disk(
          before: (step) async {
            if (step == DiskStep.sync && ++syncs == fails) {
              throw const DiskException(DiskTrouble.other, code: 5);
            }
          },
        );
        try {
          await _run(disk);
        } on DiskException {
          disk.kill();
          _check(disk, 'sync $fails failed');
          disk.powerCut(Survivors.byChance(fails));
          _check(disk, 'sync $fails failed, then a power cut');
          await _goOn(disk);
        }
        disk.powerCut();
        _checkEnd(disk, 'sync $fails failed');
        if (syncs < fails) break;
        expect(fails, lessThan(200));
      }
    },
  );
}
