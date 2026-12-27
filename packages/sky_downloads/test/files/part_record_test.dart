import 'dart:typed_data';

import 'package:clock/clock.dart';
import 'package:sky_downloads/sky_downloads.dart';
import 'package:sky_downloads/testing.dart';
import 'package:test/test.dart';

import '../support/disk_contract.dart';
import '../support/examples.dart';

Future<PartRecord> _openWith(EngineFolder folder, Recipe recipe) async =>
    (await folder.openPart(recipe) as PartReady).record;

void main() {
  late LossyDisk disk;
  late EngineFolder folder;
  final recipe = recipeOf('v3-a');
  final journalAt = journalPath('v3-a');
  final film = SeedFilm(1, 10000);
  final other = SeedFilm(2, 9000);

  ByteRanges ranges(List<(int, int)> pairs) =>
      pairs.fold(ByteRanges.none, (sum, pair) => sum.add(pair.$1, pair.$2));

  /// The journal as it is on the disk now.
  Journal onDisk() =>
      (Journal.read(disk.contentOf(journalAt)) as FileFound<Journal>).value;

  Future<PartRecord> open({EngineLimits limits = const EngineLimits()}) async =>
      (await folder.openPart(recipe, limits: limits) as PartReady).record;

  Future<void> put(String path, List<int> bytes) async {
    final file = await disk.open(path, create: true);
    await file.cutTo(0);
    await file.write(0, bytesOf(bytes));
    await file.sync();
    await file.close();
  }

  setUp(() async {
    disk = LossyDisk(folders: ['/app', films]);
    folder = EngineFolder(disk, engine);
    await folder.take();
    await folder.writeRecipe(recipe);
  });

  /// A record in which the first 4000 bytes are there for good.
  Future<(PartRecord, PartWriter)> begun() async {
    final record = await open();
    final writer = await record.writer();
    await writer.write(0, film.bytes(0, 4000));
    await record.sync(change: (it) => it.sized(film.size));
    return (record, writer);
  }

  test('a byte is in the journal when it was synced, and not before', () async {
    final record = await open();
    final writer = await record.writer();
    await writer.write(0, film.bytes(0, 500));
    expect(record.have, ranges([(0, 500)]));
    expect(record.journal.have, ByteRanges.none);
    expect(onDisk().have, ByteRanges.none);
    await record.sync(change: (it) => it.sized(film.size).withRanges(true));
    expect(record.journal.have, ranges([(0, 500)]));
    expect(onDisk(), record.journal);
    disk.powerCut();
    expect(onDisk().have, ranges([(0, 500)]));
    expect(onDisk().ranges, isTrue);
    expect(disk.contentOf(recipe.part), film.bytes(0, 500));
  });

  test('a note writes the rest of the journal, and no byte', () async {
    final (record, writer) = await begun();
    await writer.write(4000, film.bytes(4000, 5000));
    await record.note((it) => it.withTries(2));
    expect(onDisk().tries, 2);
    expect(onDisk().have, ranges([(0, 4000)]));
    await record.close(change: (it) => it.paused());
    expect(onDisk().have, ranges([(0, 5000)]));
    expect(onDisk().phase, JournalPhase.paused);
  });

  test('a sync writes nothing when there is nothing new', () async {
    final (record, _) = await begun();
    final steps = disk.steps;
    await record.sync();
    await record.close();
    expect(disk.steps, steps);
  });

  test('what is written during a sync waits for the next one', () async {
    final (record, writer) = await begun();
    final second = await record.writer();
    final valve = Valve();
    disk.onStep = (step, path) async {
      if (step == DiskStep.sync && path == recipe.part) await valve.next();
    };
    await writer.write(4000, film.bytes(4000, 5000));
    final sync = record.sync();
    while (valve.waiting == 0) {
      await null;
    }
    // It is there while it is synced: nobody has to load it again.
    expect(record.have, ranges([(0, 5000)]));
    await expectLater(
      second.write(4000, film.bytes(4000, 5000)),
      throwsStateError,
    );
    await second.write(7000, film.bytes(7000, 8000));
    expect(record.have, ranges([(0, 5000), (7000, 8000)]));
    valve.open();
    await sync;
    expect(onDisk().have, ranges([(0, 5000)]));
    expect(record.have, ranges([(0, 5000), (7000, 8000)]));
    disk.powerCut();
    expect(onDisk().have, ranges([(0, 5000)]));
    expect(film.firstWrong(0, disk.contentOf(recipe.part)!), isNull);
  });

  test('a sync that fails loses all since the last good one, also when the '
      'next one succeeds', () async {
    final (record, writer) = await begun();
    final second = await record.writer();
    await writer.write(4000, film.bytes(4000, 5000));
    final valve = Valve();
    disk.onStep = (step, path) async {
      if (path != recipe.part) return;
      if (step == DiskStep.write) await valve.next();
      if (step == DiskStep.sync) {
        await valve.next();
        throw const DiskException(DiskTrouble.gone, code: 5);
      }
    };
    // One that is on its way when it fails, and ends after it.
    final sync = expectLater(record.sync(), throwsTrouble(DiskTrouble.gone));
    while (valve.waiting == 0) {
      await null;
    }
    final late = second.write(7000, film.bytes(7000, 8000));
    while (valve.waiting == 1) {
      await null;
    }
    valve.let();
    await sync;
    disk.onStep = null;
    valve.open();
    await late;
    expect(record.have, ranges([(0, 4000)]));

    await writer.write(5000, film.bytes(5000, 6000));
    await record.sync();
    expect(onDisk().have, ranges([(0, 4000), (5000, 6000)]));
    expect(record.have.firstGap(film.size), (from: 4000, to: 5000));
    disk.powerCut();
    final part = disk.contentOf(recipe.part)!;
    expect(film.firstWrong(0, part.sublist(0, 4000)), isNull);
    expect(film.firstWrong(5000, part.sublist(5000, 6000)), isNull);
    // And these really were lost.
    expect(film.firstWrong(4000, part.sublist(4000, 5000)), isNotNull);
  });

  test('a journal that can not be written loses nothing: the next sync does '
      'it', () async {
    final (record, writer) = await begun();
    for (final trouble in [DiskTrouble.heldUp, DiskTrouble.noSpace]) {
      final from = record.have.end;
      await writer.write(from, film.bytes(from, from + 1000));
      // One that is only held up is tried again for a second.
      final times = trouble == DiskTrouble.heldUp ? 10 : 1;
      disk.refuseNext(DiskStep.rename, trouble, times: times);
      await expectLater(
        record.sync(change: (it) => it.withTries(it.tries + 1)),
        throwsTrouble(trouble),
      );
      expect(onDisk().have, ranges([(0, from)]));
      expect(record.have, ranges([(0, from + 1000)]));
      await record.sync();
      expect(onDisk().have, ranges([(0, from + 1000)]));
    }
    expect(onDisk().tries, 2);
  });

  group('a full drive', () {
    const limits = EngineLimits(roomBytes: 600);
    Journal full(Journal journal) => journal.stopped(StopReason.noSpace);

    /// One of whose bytes the first 4000 are there for good, and that leaves
    /// 600 of them behind.
    Future<(PartRecord, PartWriter)> begunSmall() async {
      final (first, _) = await begun();
      await first.close();
      final record = await open(limits: limits);
      return (record, await record.writer());
    }

    test('stops it, and it makes room for what is to be said of that', () async {
      final (record, writer) = await begunSmall();
      disk.room = 0;
      // Right after a sync, so that nothing lies there which no journal lists.
      await expectLater(
        writer.write(4000, film.bytes(4000, 5000)),
        throwsTrouble(DiskTrouble.noSpace),
      );
      expect(record.have, ranges([(0, 4000)]));
      await writer.close();
      await record.close(change: full);
      expect(onDisk().have, ranges([(0, 3400)]));
      expect(onDisk().stoppedBy, StopReason.noSpace);
      disk.room = 100000;
      final again = await open();
      expect(again.have, ranges([(0, 3400)]));
      expect(disk.contentOf(recipe.part), film.bytes(0, 3400));
    });

    test('that only the journal finds: the same', () async {
      final (record, writer) = await begunSmall();
      await writer.write(4000, film.bytes(4000, 5000));
      disk.room = 0;
      await expectLater(record.sync(), throwsTrouble(DiskTrouble.noSpace));
      // Nothing is lost yet: there may be room again at the next sync.
      expect(record.have, ranges([(0, 5000)]));
      expect(onDisk().have, ranges([(0, 4000)]));
      await writer.close();
      await expectLater(
        record.close(change: full),
        throwsTrouble(DiskTrouble.noSpace),
      );
      expect(onDisk().have, ranges([(0, 4400)]));
      expect(onDisk().stoppedBy, StopReason.noSpace);
    });

    test('gets its room once, and not more', () async {
      final (record, writer) = await begunSmall();
      disk.room = 200;
      await expectLater(
        writer.write(4000, film.bytes(4000, 5000)),
        throwsTrouble(DiskTrouble.noSpace),
      );
      disk.refuseNext(
        DiskStep.write,
        DiskTrouble.noSpace,
        ending: 'journal.json.new',
        times: 2,
      );
      await writer.close();
      // The journal may lie on a drive of its own, where this helps nobody.
      await expectLater(
        record.close(change: full),
        throwsTrouble(DiskTrouble.noSpace),
      );
      expect(onDisk().have, ranges([(0, 4000)]));
      expect(disk.contentOf(recipe.part), hasLength(3400));
      disk.room = 100000;
      expect((await open()).have, ranges([(0, 3400)]));
    });

    test('takes nothing of a stream that it stands on', () async {
      StreamStand after(int parts, int length) => StreamStand(
        list: 'a',
        parts: parts,
        length: length,
        joiner: const {},
      );
      final (record, writer) = await begunSmall();
      await record.note((it) => it.withStream(after(4, 4000)));
      await writer.write(4000, film.bytes(4000, 5000));
      disk.room = 0;
      Journal further(Journal journal) => after(5, 5000).isIn(journal.have)
          ? journal.withStream(after(5, 5000))
          : journal;
      await expectLater(
        record.sync(change: further),
        throwsTrouble(DiskTrouble.noSpace),
      );
      await writer.close();
      await expectLater(
        record.close(change: (it) => full(further(it))),
        throwsTrouble(DiskTrouble.noSpace),
      );
      // The fifth part isn't whole any more, so it stands where it stood.
      expect(onDisk().have, ranges([(0, 4400)]));
      expect(onDisk().stream, after(4, 4000));

      // And with nothing behind that there is nothing to give.
      disk.room = 100000;
      final again = await open(limits: limits);
      final hand = await again.writer();
      await again.cutBackTo(4000);
      disk.room = 0;
      await expectLater(
        hand.write(4000, film.bytes(4000, 5000)),
        throwsTrouble(DiskTrouble.noSpace),
      );
      await hand.close();
      await again.close();
      expect(disk.contentOf(recipe.part), hasLength(4000));
      expect(onDisk().stream, after(4, 4000));
    });
  });

  test('a disk that is full during a sync: nothing is listed that made room '
      'for the journal', () async {
    final (first, _) = await begun();
    await first.close();
    final record = await open(limits: const EngineLimits(roomBytes: 500));
    final writer = await record.writer();
    final second = await record.writer();
    final valve = Valve();
    disk.onStep = (step, path) async {
      if (step == DiskStep.sync && path == recipe.part) await valve.next();
    };
    await writer.write(4000, film.bytes(4000, 5000));
    final sync = record.sync();
    while (valve.waiting == 0) {
      await null;
    }
    disk.room = 0;
    await expectLater(
      second.write(5000, film.bytes(5000, 6000)),
      throwsTrouble(DiskTrouble.noSpace),
    );
    expect(record.have, ranges([(0, 4500)]));
    expect(disk.contentOf(recipe.part), hasLength(4500));
    valve.open();
    await sync;
    expect(record.have, ranges([(0, 4500)]));
    expect(onDisk().have, ranges([(0, 4500)]));
  });

  group('cut back', () {
    test('the journal goes back first, then the bytes', () async {
      final (record, writer) = await begun();
      final done = <String>[];
      disk.onStep = (step, path) async {
        if (step.changes) done.add('${step.name} ${path.split('/').last}');
        if (step == DiskStep.cut && path == recipe.part) {
          expect(onDisk().have, ranges([(0, 1000)]));
        }
      };
      await writer.write(4000, film.bytes(4000, 5000));
      done.clear();
      await record.cutBackTo(1000);
      expect(done, [
        'make journal.json.new',
        'write journal.json.new',
        'sync journal.json.new',
        'rename journal.json',
        'sync journal.json',
        'cut v3-a.part',
      ]);
      expect(record.have, ranges([(0, 1000)]));
      expect(disk.contentOf(recipe.part), film.bytes(0, 1000));
      await writer.write(1000, other.bytes(1000, 2000));
      expect(record.have, ranges([(0, 2000)]));
    });

    test('nobody writes over a byte that the journal lists', () async {
      final (record, writer) = await begun();
      for (final (from, to) in [(0, 10), (3999, 4001), (0, 9000)]) {
        await expectLater(
          writer.write(from, other.bytes(from, to)),
          throwsStateError,
        );
      }
      expect(disk.contentOf(recipe.part), film.bytes(0, 4000));
      // Behind the film's end there is nothing to write either.
      await expectLater(
        writer.write(film.size - 1, Uint8List(2)),
        throwsStateError,
      );
      expect(record.have, ranges([(0, 4000)]));
    });

    test('that fails keeps the bytes closed, until it works', () async {
      final (record, writer) = await begun();
      for (final step in [DiskStep.rename, DiskStep.sync]) {
        // The second sync is the one after the rename. A rename is tried more
        // than once.
        disk.refuseNext(
          step,
          DiskTrouble.heldUp,
          ending: 'journal.json',
          times: step == DiskStep.rename ? 10 : 1,
        );
        await expectLater(
          record.cutBackTo(1000),
          throwsTrouble(DiskTrouble.heldUp),
        );
        await expectLater(
          writer.write(1000, other.bytes(1000, 2000)),
          throwsStateError,
        );
        expect(disk.contentOf(recipe.part), film.bytes(0, 4000));
      }
      await record.cutBackTo(1000);
      await writer.write(1000, other.bytes(1000, 2000));
      expect(record.have, ranges([(0, 2000)]));
    });

    test('waits for who is writing, and holds up who begins', () async {
      final (record, writer) = await begun();
      final second = await record.writer();
      final valve = Valve();
      disk.onStep = (step, path) async {
        if (step == DiskStep.write && path == recipe.part) await valve.next();
      };
      final early = writer.write(5000, film.bytes(5000, 6000));
      while (valve.waiting == 0) {
        await null;
      }
      final cut = record.cutBackTo(1000);
      await pumpEventQueue();
      final late = second.write(1000, other.bytes(1000, 2000));
      expect(onDisk().have, ranges([(0, 4000)]));
      valve.open();
      await Future.wait([early, cut, late]);
      expect(record.have, ranges([(0, 2000)]));
      expect(disk.contentOf(recipe.part), [
        ...film.bytes(0, 1000),
        ...other.bytes(1000, 2000),
      ]);
    });

    test('during a sync, the bytes do not come back', () async {
      final (record, writer) = await begun();
      await writer.write(4000, film.bytes(4000, 5000));
      await Future.wait([record.sync(), record.cutBackTo(1000)]);
      expect(onDisk().have, ranges([(0, 1000)]));
      await record.sync();
      expect(onDisk().have, ranges([(0, 1000)]));
    });

    test('to nothing, for another film of another size', () async {
      final (record, writer) = await begun();
      await record.cutBackTo(
        0,
        change: (it) => it.sized(other.size).startedOver(),
      );
      expect((onDisk().size, onDisk().restarts), (other.size, 1));
      await writer.write(0, other.bytes(0));
      await record.sync(change: (it) => it.named('$films/a.mp4').done());
      expect(onDisk().phase, JournalPhase.done);
      expect(disk.contentOf(recipe.part), other.bytes(0));
    });
  });

  group('opened again', () {
    test('it has what the journal lists', () async {
      final (_, writer) = await begun();
      await writer.write(4000, film.bytes(4000, 5000));
      disk.kill();
      final record = await open();
      expect(record.have, ranges([(0, 4000)]));
      expect(record.journal.size, film.size);
      expect(await record.read(3990, 10), film.bytes(3990, 4000));
    });

    test('bytes behind the real end do not count, and the journal says so '
        'before they are written', () async {
      final (record, _) = await begun();
      await record.close();
      final file = await disk.open(recipe.part, create: false);
      await file.cutTo(1500);
      await file.close();
      final again = await open();
      expect(again.have, ranges([(0, 1500)]));
      expect(onDisk().have, ranges([(0, 1500)]));
      final writer = await again.writer();
      await writer.write(1500, film.bytes(1500, 2000));
    });

    test('a part that is gone is begun anew', () async {
      final (record, _) = await begun();
      await record.close();
      await disk.delete(recipe.part);
      final again = await open();
      expect(again.have, ByteRanges.none);
      expect(onDisk().have, ByteRanges.none);
      expect(again.journal.size, film.size);
    });

    test('a drive that is gone changes nothing', () async {
      final (record, _) = await begun();
      await record.close();
      final before = disk.contentOf(journalAt);
      disk.takeAway('/drive');
      final steps = disk.steps;
      await expectLater(
        folder.openPart(recipe),
        throwsTrouble(DiskTrouble.gone),
      );
      expect(disk.steps, steps);
      expect(disk.contentOf(journalAt), before);
      disk.bringBack('/drive');
      expect((await open()).have, ranges([(0, 4000)]));
    });

    test('a part that may have been renamed is not begun anew', () async {
      final (record, _) = await begun();
      await record.close(change: (it) => it.named('$films/a.mp4'));
      await disk.rename(recipe.part, '$films/a.mp4');
      final before = disk.contentOf(journalAt);
      final found = await folder.openPart(recipe);
      expect((found as PartRenamed).journal.file, '$films/a.mp4');
      expect(disk.contentOf(journalAt), before);
      expect(disk.paths, isNot(contains(recipe.part)));
      // Whoever has looked there, and found nothing, says so.
      final anew = await folder.openPart(recipe, isNotRenamed: true);
      expect((anew as PartReady).record.have, ByteRanges.none);
    });

    test('a part that is a link leading out is not written to', () async {
      await disk.makeFolder('$films/.parts/$installation', below: films);
      await put(recipe.part, other.bytes(0, 9000));
      disk.leadOut(recipe.part);
      await expectLater(
        open(),
        throwsA(
          isA<DiskException>().having(
            (it) => it.trouble,
            'trouble',
            DiskTrouble.refused,
          ),
        ),
      );
      expect(disk.contentOf(recipe.part), other.bytes(0, 9000));
    });

    test("a newer app's journal is left alone, and so is the part", () async {
      final (record, _) = await begun();
      await record.close();
      final newer = '{"version":2,"have":"all"}'.codeUnits;
      await put(journalAt, newer);
      final steps = disk.steps;
      expect(await folder.openPart(recipe), isA<PartOfNewerApp>());
      expect(disk.steps, steps);
      expect(disk.contentOf(journalAt), newer);
      expect(disk.contentOf(recipe.part), film.bytes(0, 4000));
    });

    test('a damaged journal lists nothing, and costs no part', () async {
      final (record, _) = await begun();
      await record.close();
      await put(journalAt, '{"version":1,"have":[[0,'.codeUnits);
      final again = await open();
      expect(again.have, ByteRanges.none);
      expect(disk.contentOf(recipe.part), film.bytes(0, 4000));
    });

    test('a journal that the disk does not give is no damaged one', () async {
      final (record, _) = await begun();
      await record.close();
      disk.refuseNext(DiskStep.read, DiskTrouble.gone, ending: 'journal.json');
      await expectLater(
        folder.openPart(recipe),
        throwsTrouble(DiskTrouble.gone),
      );
      expect((await open()).have, ranges([(0, 4000)]));
    });
  });

  test('a part that is whole is no longer than its film', () async {
    // What a power cut can bring back, or what lies under a lost journal: a
    // larger film that was given up.
    await disk.makeFolder('$films/.parts/$installation', below: films);
    await put(recipe.part, film.bytes(0));
    final record = await open();
    final writer = await record.writer();
    await writer.write(0, other.bytes(0, 8999));
    await record.sync(change: (it) => it.sized(other.size));
    // Nothing is taken away before that: it could still be this film.
    expect(await disk.length(recipe.part), film.size);
    await writer.write(8999, other.bytes(8999));
    await record.sync();
    disk.powerCut();
    expect(onDisk().isWhole, isTrue);
    expect(disk.contentOf(recipe.part), other.bytes(0));
  });

  group('its place', () {
    const file = '$films/A title/A title.mp4';

    /// A record with all of the film, whose name is claimed.
    Future<PartRecord> whole() async {
      final record = await open(
        // Time for a few tries, also on a computer that is busy.
        limits: const EngineLimits(renameWithin: Duration(seconds: 2)),
      );
      final writer = await record.writer();
      await writer.write(0, film.bytes(0));
      await writer.close();
      await record.sync(change: (it) => it.sized(film.size).named(file));
      await disk.makeFolder('$films/A title', below: films);
      await disk.claim(file);
      return record;
    }

    test('is taken for good, and the journal says so', () async {
      await (await whole()).moveTo(file);
      disk.powerCut();
      expect(disk.contentOf(file), film.bytes(0));
      expect(disk.contentOf(recipe.part), isNull);
      expect(onDisk().phase, JournalPhase.done);
      expect(onDisk().file, file);
    });

    test('is taken by nothing that is not whole, or not named so', () async {
      final (record, _) = await begun();
      await record.note((it) => it.named(file));
      await expectLater(record.moveTo(file), throwsStateError);
      expect(disk.contentOf(recipe.part), hasLength(4000));
      disk = LossyDisk(folders: ['/app', films]);
      folder = EngineFolder(disk, engine);
      await folder.take();
      await folder.writeRecipe(recipe);
      final other = await whole();
      await expectLater(other.moveTo('$file.mkv'), throwsStateError);
    });

    test('is tried again while something holds the part', () async {
      final record = await whole();
      disk.refuseNext(
        DiskStep.rename,
        DiskTrouble.heldUp,
        ending: file,
        times: 3,
      );
      await record.moveTo(file);
      expect(onDisk().phase, JournalPhase.done);
    });

    test('that can not be taken leaves the part where it is', () async {
      final record = await whole();
      disk.refuseNext(DiskStep.rename, DiskTrouble.gone, ending: file);
      await expectLater(record.moveTo(file), throwsTrouble(DiskTrouble.gone));
      expect(disk.contentOf(recipe.part), film.bytes(0));
      // Closed is closed, and the journal still learns why it stopped.
      await record.close(change: (it) => it.stopped(StopReason.noAccess));
      expect(onDisk().stoppedBy, StopReason.noAccess);
      expect(onDisk().file, file);
      expect(await open(), isNotNull);
    });
  });

  group('what another downloader has left', () {
    test('counts for as long as there is no journal', () async {
      await folder.writeRecipe(recipeOf('v3-a', there: 3000));
      await disk.makeFolder('$films/.parts/$installation', below: films);
      await put(recipe.part, film.bytes(0, 5000));
      final record = await _openWith(folder, recipeOf('v3-a', there: 3000));
      expect(record.have, ranges([(0, 3000)]));
      expect(onDisk().have, ranges([(0, 3000)]));
      await record.cutBackTo(1000);
      await record.close();
      // It counts once, and not again when some of it was given up.
      final again = await _openWith(folder, recipeOf('v3-a', there: 3000));
      expect(again.have, ranges([(0, 1000)]));
    });

    test('counts only as far as the part goes', () async {
      final order = recipeOf('v3-a', there: 3000);
      await folder.writeRecipe(order);
      expect((await _openWith(folder, order)).have, ByteRanges.none);

      disk = LossyDisk(folders: ['/app', films]);
      folder = EngineFolder(disk, engine);
      await folder.take();
      await folder.writeRecipe(order);
      await disk.makeFolder('$films/.parts/$installation', below: films);
      await put(recipe.part, film.bytes(0, 800));
      expect((await _openWith(folder, order)).have, ranges([(0, 800)]));
    });

    test('does not count under a damaged journal', () async {
      final order = recipeOf('v3-a', there: 3000);
      await folder.writeRecipe(order);
      await disk.makeFolder('$films/.parts/$installation', below: films);
      await put(recipe.part, film.bytes(0, 5000));
      await put(journalAt, [1, 2, 3]);
      expect((await _openWith(folder, order)).have, ByteRanges.none);
    });
  });

  test('and says so only once what was cut off is gone for good', () async {
    await disk.makeFolder('$films/.parts/$installation', below: films);
    await put(recipe.part, film.bytes(0));
    final record = await open();
    final writer = await record.writer();
    await writer.write(0, other.bytes(0));
    await record.sync();
    // Its size is known only now, so nothing but the cut is left to sync.
    disk.refuseNext(DiskStep.sync, DiskTrouble.other, ending: recipe.part);
    await expectLater(
      record.note((it) => it.sized(other.size)),
      throwsA(isA<DiskException>()),
    );
    expect(onDisk().isWhole, isFalse);
    await record.note((it) => it);
    disk.powerCut();
    expect(onDisk().isWhole, isTrue);
    expect(disk.contentOf(recipe.part), other.bytes(0));
  });

  test('a part that is whole is made as long as its film before it goes to its '
      'place, and lasts so', () async {
    final record = await open();
    final writer = await record.writer();
    await writer.write(0, other.bytes(0));
    await writer.close();
    await record.close(change: (it) => it.sized(other.size));
    expect(onDisk().isWhole, isTrue);
    // The end of a larger film that was given up comes back.
    await put(recipe.part, [...other.bytes(0), ...film.bytes(other.size)]);
    disk.refuseNext(DiskStep.sync, DiskTrouble.other, ending: recipe.part);
    await expectLater(open(), throwsTrouble(DiskTrouble.other));
    // It is short enough by now, but not for good.
    expect((await open()).have, ranges([(0, other.size)]));
    disk.powerCut();
    expect(disk.contentOf(recipe.part), other.bytes(0));
  });

  group('while it runs', () {
    test('a part that somebody cuts short takes nothing more, until a sync has '
        'seen it', () async {
      final (record, writer) = await begun();
      await writer.write(4000, film.bytes(4000, 6000));
      final file = await disk.open(recipe.part, create: false);
      await file.cutTo(3000);
      await file.close();
      await expectLater(
        writer.write(6000, film.bytes(6000, 7000)),
        throwsA(isA<PartCutShort>()),
      );
      expect(disk.contentOf(recipe.part), hasLength(3000));
      await record.sync();
      expect(record.have, ranges([(0, 3000)]));
      expect(onDisk().have, ranges([(0, 3000)]));
      await writer.write(3000, film.bytes(3000, 7000));
      await record.sync();
      expect(disk.contentOf(recipe.part), film.bytes(0, 7000));
    });

    test('a part that somebody deletes is noticed at the next sync', () async {
      final (record, writer) = await begun();
      await disk.delete(recipe.part);
      await writer.write(4000, film.bytes(4000, 5000));
      await expectLater(record.sync(), throwsA(isA<PartDeleted>()));
      expect(onDisk().have, ByteRanges.none);
      await expectLater(
        writer.write(5000, film.bytes(5000, 6000)),
        throwsStateError,
      );
      await record.close();
      final again = await open();
      await (await again.writer()).write(0, film.bytes(0, 10));
      await again.sync();
      expect(onDisk().have, ranges([(0, 10)]));
    });

    test('a drive that is pulled out costs what was not synced', () async {
      final (record, writer) = await begun();
      await writer.write(4000, film.bytes(4000, 5000));
      disk.takeAway('/drive');
      await expectLater(record.sync(), throwsTrouble(DiskTrouble.gone));
      expect(onDisk().have, ranges([(0, 4000)]));
      await expectLater(record.close(), throwsA(isA<DiskException>()));
      disk.bringBack('/drive');
      expect((await open()).have, ranges([(0, 4000)]));
    });

    test('a sync is due after so many bytes, or so long', () async {
      var now = DateTime(2026);
      await withClock(Clock(() => now), () async {
        final record = await open(
          limits: const EngineLimits(
            syncBytes: 1000,
            syncEvery: Duration(seconds: 5),
          ),
        );
        final writer = await record.writer();
        now = now.add(const Duration(minutes: 1));
        // There is nothing to sync.
        expect(record.syncIsDue, isFalse);
        await record.sync();
        await writer.write(0, film.bytes(0, 999));
        expect(record.syncIsDue, isFalse);
        await writer.write(999, film.bytes(999, 1000));
        expect(record.syncIsDue, isTrue);
        await record.sync();
        await writer.write(1000, film.bytes(1000, 1001));
        now = now.add(const Duration(milliseconds: 4999));
        expect(record.syncIsDue, isFalse);
        now = now.add(const Duration(milliseconds: 1));
        expect(record.syncIsDue, isTrue);
      });
    });
  });
}
