// Plan 5B, 5B-R19: a part that v2's downloader left is what somebody has waited
// hours for. So every way it can go to the engine's place is cut off behind
// each of its steps, by a kill and by a power cut that keeps any part of what
// wasn't synced, and then goes on: the part arrives whole, or it is still where
// it was.

import 'dart:typed_data';

import 'package:sky_downloads/sky_downloads.dart';
import 'package:sky_downloads/testing.dart';
import 'package:test/test.dart';

const _home = '/data/no_backup';
const _cache = '/data/cache';
const _stick = '/drive/Skystream';
const _name = 'com.example.loader-123';
const _to = '$_stick/.parts/app/1.part';

final _film = SeedFilm(1, 5000);
final _part = Uint8List.fromList(_film.bytes(0, 4321));

bool _isPart(String name) => name.startsWith('com.example.loader');

/// A disk with [_part] in the cache. With [isOneDrive] the film goes to the
/// drive that it lies on; else no rename leads there, as on Android.
Future<LossyDisk> _disk({bool isOneDrive = false, Uint8List? part}) async {
  final disk = LossyDisk(folders: [_cache, _home, _stick], block: 256);
  await _put(disk, '$_cache/$_name', part ?? _part);
  if (!isOneDrive) {
    disk.onStep = (step, path) async {
      if (step == DiskStep.rename && path.startsWith(_stick)) {
        throw const DiskException(DiskTrouble.other, code: 18);
      }
    };
  }
  return disk;
}

Future<void> _put(LossyDisk disk, String path, Uint8List bytes) async {
  final file = await disk.open(path, create: true);
  await file.write(0, bytes);
  await file.sync();
  await file.close();
}

LeftParts _parts(LossyDisk disk) =>
    LeftParts(disk, '$_home/left', pieceBytes: 1000, stretchBytes: 300);

/// All of it, from the gathering on, as one look after another does it.
Future<int> _all(LossyDisk disk, {int? free}) async {
  final parts = _parts(disk);
  await parts.gather([_cache], _isPart);
  if (await parts.of('1') == null) {
    await parts.give('1', own: '$_home/left/$_name');
  }
  return _bring(parts, free: free);
}

Future<int> _bring(LeftParts parts, {String id = '1', int? free}) async {
  var safe = 0;
  while (true) {
    final (:isOver, :bytes) = await parts.bring(
      id,
      to: _to,
      below: _stick,
      free: free,
      safe: safe,
      pieces: 1,
    );
    if (isOver) return bytes;
    safe = bytes;
  }
}

void main() {
  group('a part arrives whole, wherever it is cut off:', () {
    for (final (way, isOneDrive, int? free) in [
      ('renamed on one drive', true, null),
      ('copied from the front', false, null),
      ('copied from the back, for want of room', false, 0),
    ]) {
      test('$way, by a kill', () async {
        final whole = await _disk(isOneDrive: isOneDrive);
        final before = whole.steps;
        expect(await _all(whole, free: free), _part.length);
        final steps = whole.steps - before;
        expect(steps, greaterThan(5));
        for (var step = 0; step < steps; step++) {
          final disk = await _disk(isOneDrive: isOneDrive);
          disk.powerFailsAfter = step;
          await expectLater(
            _all(disk, free: free),
            throwsA(isA<PowerFailure>()),
          );
          disk.powerFailsAfter = null;
          disk.powerCut(Survivors.everything);
          await _arrives(disk, free: free, reason: 'after step $step');
        }
      });

      test('$way, by a power cut', () async {
        final whole = await _disk(isOneDrive: isOneDrive);
        final before = whole.steps;
        await _all(whole, free: free);
        final steps = whole.steps - before;
        for (var step = 0; step < steps; step++) {
          for (final (name, survives) in [
            ('nothing', Survivors.nothing),
            ('names', Survivors.names),
            ('contents', Survivors.contents),
            ('lengths', Survivors.lengths),
            ('some', Survivors.everyOther()),
            ('others', Survivors.everyOther(first: false)),
            for (var seed = 0; seed < 4; seed++)
              ('chance $seed', Survivors.byChance(seed)),
          ]) {
            final disk = await _disk(isOneDrive: isOneDrive);
            disk.powerFailsAfter = step;
            await expectLater(
              _all(disk, free: free),
              throwsA(isA<PowerFailure>()),
            );
            disk.powerFailsAfter = null;
            disk.powerCut(survives);
            await _arrives(
              disk,
              free: free,
              reason: 'after step $step, with $name left',
            );
          }
        }
      });
    }
  });

  group('on the way', () {
    test('what is known to be safe is not copied again', () async {
      final disk = await _disk();
      var written = 0;
      final onStep = disk.onStep!;
      disk.onStep = (step, path) async {
        if (step == DiskStep.write && path == _to) written++;
        await onStep(step, path);
      };
      await _all(disk);
      // Pieces of 1,000 in stretches of 300, and the last 321.
      expect(written, 4 * 4 + 2);
    });

    test('when somebody takes the room, it goes on from the back', () async {
      final disk = await _disk();
      final parts = _parts(disk);
      await parts.gather([_cache], _isPart);
      await parts.give('1', own: '$_home/left/$_name');
      final onStep = disk.onStep!;
      disk.onStep = (step, path) async {
        if (step == DiskStep.write && path == _to) {
          final length = await disk.length(_to) ?? 0;
          if (length > 1200 && (await parts.of('1'))?.step == LeftStep.front) {
            throw const DiskException(DiskTrouble.noSpace);
          }
        }
        await onStep(step, path);
      };
      expect(await _bring(parts), _part.length);
      expect(await disk.read(_to), _part);
    });

    test('with no room for a piece it says so, and nothing is lost', () async {
      final disk = await _disk();
      final parts = _parts(disk);
      await parts.gather([_cache], _isPart);
      await parts.give('1', own: '$_home/left/$_name');
      disk.refuseNext(DiskStep.write, DiskTrouble.noSpace, ending: '.part');
      await expectLater(
        _bring(parts, free: 0),
        throwsA(
          isA<DiskException>().having(
            (it) => it.trouble,
            'trouble',
            DiskTrouble.noSpace,
          ),
        ),
      );
      expect(await disk.read('$_home/left/$_name'), _part);
      expect(await disk.length(_to), isNull);
      expect(await _bring(parts, free: 0), _part.length);
      expect(await disk.read(_to), _part);
    });

    test('a drive that is gone keeps the part where it is', () async {
      final disk = await _disk();
      final parts = _parts(disk);
      await parts.gather([_cache], _isPart);
      await parts.give('1', own: '$_home/left/$_name');
      disk.takeAway(_stick);
      await expectLater(_bring(parts), throwsA(isA<DiskException>()));
      disk.bringBack(_stick);
      expect(await _bring(parts), _part.length);
    });

    test('a copy that somebody deletes half-way: from the back what is still '
        'there arrives', () async {
      final disk = await _disk();
      final parts = _parts(disk);
      await parts.gather([_cache], _isPart);
      await parts.give('1', own: '$_home/left/$_name');
      await parts.bring('1', to: _to, below: _stick, free: 0, pieces: 2);
      expect(await disk.length('$_home/left/$_name'), 3000);
      await disk.delete(_to);
      expect(await _bring(parts, free: 0), 3000);
      expect(await disk.read(_to), _part.sublist(0, 3000));
    });

    test('where the engine has begun, nothing is touched', () async {
      final disk = await _disk();
      final parts = _parts(disk);
      await parts.gather([_cache], _isPart);
      await parts.give('1', own: '$_home/left/$_name');
      await disk.makeFolder('$_stick/.parts/app', below: _stick);
      await _put(disk, _to, Uint8List(7));
      expect(await _bring(parts), 0);
      expect(await disk.length(_to), 7);
      expect((await parts.nameless()).single.bytes, _part.length);
    });
  });

  group('gathering', () {
    test('takes what has the name, and nothing else', () async {
      final disk = await _disk();
      await disk.makeFolder('$_cache/com.example.loader-9', below: _cache);
      await _put(disk, '$_cache/com.example.other', Uint8List(3));
      await _put(disk, '$_cache/a.com.example.loader', Uint8List(3));
      final parts = _parts(disk);
      expect(await parts.gather([_cache, '/data/none'], _isPart), isEmpty);
      expect(await disk.list(_cache), hasLength(3));
      expect(await parts.nameless(), [
        (path: '$_home/left/$_name', bytes: _part.length),
      ]);
    });

    test('never puts one in the place of another', () async {
      final disk = await _disk();
      await disk.makeFolder('/data/files', below: '/data');
      await _put(disk, '/data/files/$_name', Uint8List(9));
      final parts = _parts(disk);
      await parts.gather([_cache, '/data/files'], _isPart);
      expect([
        for (final part in await parts.nameless()) part.bytes,
      ], unorderedEquals([_part.length, 9]));
    });

    test('says which it could not take, and why', () async {
      final disk = await _disk();
      disk.refuseNext(DiskStep.rename, DiskTrouble.refused);
      final parts = _parts(disk);
      expect(await parts.gather([_cache], _isPart), {
        '$_cache/$_name': DiskTrouble.refused,
      });
      expect(await disk.read('$_cache/$_name'), _part);
      expect(await parts.nameless(), isEmpty);
    });
  });

  group('a part that nobody can name', () {
    /// What the download [id] has once the first bytes of [film] are known.
    Future<LeftPart> found(LeftParts parts, String id, SeedFilm film) async {
      await parts.match(id, film.bytes(0, 700));
      return (await parts.of(id))!;
    }

    test(
      'is found by the first bytes of its film, the longest first',
      () async {
        final disk = await _disk();
        final other = SeedFilm(2, 9000);
        for (final (name, bytes) in [
          ('-short', _film.bytes(0, 1500)),
          ('-other', other.bytes(0, 8000)),
          ('-tiny', _film.bytes(0, 90)),
        ]) {
          await _put(disk, '$_cache/com.example.loader$name', bytes);
        }
        final parts = _parts(disk);
        await parts.gather([_cache], _isPart);
        for (final id in ['1', '2', '3', '4']) {
          await parts.give(id, mayBeNameless: true);
          expect((await parts.of(id))!.step, LeftStep.looks);
        }
        expect((await found(parts, '1', _film)).from, endsWith(_name));
        expect(await _bring(parts), _part.length);
        // The next one gets the next, and nobody the same.
        expect((await found(parts, '2', _film)).from, endsWith('-short'));
        expect((await found(parts, '3', _film)).step, LeftStep.none);
        await parts.match('4', Uint8List(0));
        expect((await parts.of('4'))!.step, LeftStep.none);
        // What was found once is not looked for again.
        await parts.match('2', other.bytes(0, 700));
        expect((await parts.of('2'))!.from, endsWith('-short'));
      },
    );

    test("can be the file at the other downloader's place, but only when that "
        'begins as the film does and is longer than its own', () async {
      const place = '$_stick/Film/Film.mp4';
      const gathered = '$_home/left/$_name';
      final others = SeedFilm(2, 9000).bytes(0, 9000);
      final another = SeedFilm(3, 9000).bytes(0, 4321);
      for (final (reason, bytes, own, part, expected) in [
        ('longer', _film.bytes(0, 4900), true, _part, place),
        ('shorter', _film.bytes(0, 4000), true, _part, gathered),
        ("somebody's film", others, true, _part, gathered),
        ('none of its own', _film.bytes(0, 4900), false, _part, place),
        (
          'a longer one that nobody names',
          _film.bytes(0, 4000),
          false,
          _part,
          gathered,
        ),
        (
          "somebody's, and one that nobody names",
          others,
          false,
          _part,
          gathered,
        ),
        ("both somebody's", others, false, another, null),
      ]) {
        final disk = await _disk(part: part);
        await disk.makeFolder('$_stick/Film', below: _stick);
        await _put(disk, place, bytes);
        final parts = _parts(disk);
        await parts.gather([_cache], _isPart);
        await parts.give(
          '1',
          own: own ? '$_home/left/$_name' : null,
          maybe: place,
        );
        expect((await found(parts, '1', _film)).from, expected, reason: reason);
        expect(await disk.read(place), bytes, reason: reason);
      }
    });

    test('is not taken by a guess: before the first bytes are known it stays '
        'nameless', () async {
      final disk = await _disk();
      final parts = _parts(disk);
      await parts.gather([_cache], _isPart);
      await parts.give('1', mayBeNameless: true);
      expect(await _bring(parts), 0);
      expect((await parts.of('1'))!.step, LeftStep.looks);
      expect(await parts.nameless(), hasLength(1));
    });

    test('of a download that has none for sure, nobody looks', () async {
      final parts = _parts(await _disk());
      await parts.give('1');
      expect((await parts.of('1'))!.step, LeftStep.none);
    });
  });

  group("a part at a film's place, where another film can come to lie:", () {
    const place = '$_stick/Film/Film.mp4';
    final another = SeedFilm(9, 7000).bytes(0, 7000);

    /// The part of download 1 lies at [place], and its first bytes have said so.
    Future<(LossyDisk, LeftParts)> found({required bool isOneDrive}) async {
      final disk = await _disk(isOneDrive: isOneDrive);
      await disk.makeFolder('$_stick/Film', below: _stick);
      await _put(disk, place, _part);
      final parts = _parts(disk);
      await parts.give('1', maybe: place);
      await parts.match('1', _film.bytes(0, 700));
      expect((await parts.of('1'))!.step, LeftStep.waits);
      return (disk, parts);
    }

    for (final (way, isOneDrive, int? free) in [
      ('renamed', true, null),
      ('copied from the front', false, null),
      ('copied from the back', false, 0),
    ]) {
      test('$way, it leaves the place for good', () async {
        final (disk, parts) = await found(isOneDrive: isOneDrive);
        expect(await _bring(parts, free: free), _part.length);
        expect(await disk.read(_to), _part);
        expect(await disk.length(place), isNull);
        for (final (bytes, reason) in [
          (another, 'another film'),
          (_part, 'one of the same length'),
        ]) {
          await _put(disk, place, bytes);
          expect(await _bring(parts, free: free), _part.length);
          expect(await disk.read(place), bytes, reason: '$reason, brought');
          await disk.delete(place);
        }
        // The film itself, finished, where its part was left: that is the same
        // drive.
        disk.onStep = null;
        await disk.rename(_to, place);
        await parts.drop('1', evenThere: true);
        expect(await disk.read(place), _part);
      });

      test('$way, and cut off behind any step, it takes no other film '
          'along', () async {
        final (whole, wholeParts) = await found(isOneDrive: isOneDrive);
        final before = whole.steps;
        await _bring(wholeParts, free: free);
        final steps = whole.steps - before;
        var replaced = 0;
        for (var step = 0; step < steps; step++) {
          for (final isDropped in [false, true]) {
            final (disk, parts) = await found(isOneDrive: isOneDrive);
            disk.powerFailsAfter = step;
            await expectLater(
              _bring(parts, free: free),
              throwsA(isA<PowerFailure>()),
            );
            disk.powerFailsAfter = null;
            disk.powerCut(Survivors.everything);
            // The person has deleted it, or it is on its way: the next film of
            // this name gets the place.
            await disk.delete(place);
            await _put(disk, place, another);
            replaced++;
            isDropped
                ? await _parts(disk).drop('1', evenThere: true)
                : await _bring(_parts(disk), free: free);
            expect(await disk.read(place), another, reason: 'step $step');
          }
        }
        expect(replaced, greaterThan(5));
      });
    }

    test('it is not the part any more when it has changed since', () async {
      final longer = _film.bytes(0, 4900);
      final disk = await _disk();
      await disk.makeFolder('$_stick/Film', below: _stick);
      await _put(disk, place, _part);
      final parts = _parts(disk);
      await parts.give('1', maybe: place);
      // The same film, downloaded anew meanwhile and whole by now.
      await _put(disk, place, longer);
      await parts.match('1', _film.bytes(0, 700));
      expect((await parts.of('1'))!.step, LeftStep.none);
      expect(await disk.read(place), longer);

      final (later, laterParts) = await found(isOneDrive: true);
      await _put(later, place, longer);
      expect(await _bring(laterParts), 0);
      expect(await later.read(place), longer);
    });
  });

  group('what the engine has begun before anybody knew the part', () {
    Future<(LossyDisk, LeftParts)> begun(int bytes) async {
      final disk = await _disk();
      final parts = _parts(disk);
      await parts.gather([_cache], _isPart);
      await parts.give('1', mayBeNameless: true);
      await disk.makeFolder('$_stick/.parts/app', below: _stick);
      await _put(disk, _to, _film.bytes(0, bytes));
      expect(await parts.isInTheWay('1', to: _to), isFalse);
      await parts.match('1', _film.bytes(0, 700));
      return (disk, parts);
    }

    test('is in the way while it is shorter', () async {
      for (final bytes in [0, 1, _part.length - 1]) {
        final (disk, parts) = await begun(bytes);
        expect(await parts.isInTheWay('1', to: _to), isTrue, reason: '$bytes');
        // The engine gives it up.
        await disk.delete(_to);
        expect(await parts.isInTheWay('1', to: _to), isFalse);
        expect(await _bring(parts), _part.length);
        expect(await parts.isInTheWay('1', to: _to), isFalse);
      }
    });

    test('is what goes on once it is as long', () async {
      for (final bytes in [_part.length, _part.length + 1]) {
        final (disk, parts) = await begun(bytes);
        expect(await parts.isInTheWay('1', to: _to), isFalse, reason: '$bytes');
        expect(await _bring(parts), 0);
        expect(await disk.length(_to), bytes);
      }
    });
  });

  group('sweeping', () {
    test('deletes what belongs to nobody, and keeps the rest', () async {
      final disk = await _disk();
      await _put(disk, '$_cache/com.example.loader-b', Uint8List(2000));
      await _put(disk, '$_cache/com.example.loader-c', Uint8List(3000));
      final parts = _parts(disk);
      await parts.gather([_cache], _isPart);
      await parts.give('1', own: '$_home/left/$_name');
      await parts.give('2', own: '$_home/left/com.example.loader-b');

      final now = DateTime.utc(2026, 12, 22);
      await parts.sweep(ids: {'1', '2'}, keepNameless: true, now: now);
      expect(await parts.nameless(), hasLength(1));

      await parts.sweep(ids: {'1'}, keepNameless: false, now: now);
      expect(await parts.nameless(), isEmpty);
      expect(await parts.of('2'), isNull);
      expect(await disk.length('$_home/left/com.example.loader-b'), isNull);
      expect(await _bring(parts), _part.length);
    });

    test('what nobody can name stays while a download looks for its own, for '
        'two weeks', () async {
      final parts = _parts(await _disk());
      await parts.gather([_cache], _isPart);
      await parts.give('1', mayBeNameless: true);
      final first = DateTime.utc(2026, 12, 22);
      Future<int> leftAfter(Duration time) async {
        await parts.sweep(
          ids: {'1'},
          keepNameless: false,
          now: first.add(time),
        );
        return (await parts.nameless()).length;
      }

      expect(await leftAfter(Duration.zero), 1);
      expect(await leftAfter(const Duration(days: 13)), 1);
      expect(await leftAfter(const Duration(days: 14)), 0);
    });

    test("a file that may be somebody's is never deleted", () async {
      final disk = await _disk();
      const place = '$_stick/Film.mp4';
      await _put(disk, place, Uint8List(9));
      final parts = _parts(disk);
      await parts.give('1', maybe: place);
      await parts.drop('1');
      expect(await disk.length(place), 9);
      expect(await parts.of('1'), isNull);
    });

    test('of one that is half copied both go, of one that is there the '
        "engine's stays", () async {
      final disk = await _disk();
      final parts = _parts(disk);
      await parts.gather([_cache], _isPart);
      await parts.give('1', own: '$_home/left/$_name');
      await parts.bring('1', to: _to, below: _stick, free: null, pieces: 2);
      expect(await disk.length(_to), 2000);
      await parts.drop('1');
      expect(disk.paths, isEmpty);

      await _put(disk, '$_cache/$_name', _part);
      expect(await _all(disk), _part.length);
      await parts.drop('1');
      expect(disk.paths, [_to]);

      // The engine knows nothing of the download any more.
      await _put(disk, '$_cache/$_name', _part);
      await disk.delete(_to);
      expect(await _all(disk), _part.length);
      await parts.drop('1', evenThere: true);
      expect(disk.paths, isEmpty);
    });
  });

  test('one that is on its way is not given anew', () async {
    final disk = await _disk();
    final parts = _parts(disk);
    await parts.gather([_cache], _isPart);
    await parts.give('1', own: '$_home/left/$_name');
    await parts.bring('1', to: _to, below: _stick, free: 0, pieces: 1);
    await parts.give('1');
    expect((await parts.of('1'))!.step, LeftStep.back);
  });

  test(
    'a file of its own that is damaged loses the name, not the part',
    () async {
      final disk = await _disk();
      final parts = _parts(disk);
      await parts.gather([_cache], _isPart);
      await parts.give('1', own: '$_home/left/$_name');
      await _put(disk, '$_home/left/1.json', Uint8List.fromList([1, 2, 3]));
      expect(await parts.of('1'), isNull);
      expect(await parts.nameless(), hasLength(1));
    },
  );

  test('it remembers when it was first asked', () async {
    final disk = await _disk();
    final first = DateTime.utc(2026, 12, 22);
    expect(await _parts(disk).since(first), first);
    expect(
      (await _parts(disk).since(first.add(const Duration(days: 3)))).toUtc(),
      first,
    );
  });

  test('no text shows a path', () {
    const left = LeftPart(
      LeftStep.looks,
      from: '/a/sesame',
      maybe: '/c/sesame',
      to: '/b/sesame',
    );
    expect('$left', isNot(contains('sesame')));
  });
}

/// After a cut the whole thing is done once more, and the part is whole at its
/// place. Only what a power cut took back to the beginning is there again.
Future<void> _arrives(
  LossyDisk disk, {
  required int? free,
  required String reason,
}) async {
  expect(await _all(disk, free: free), _part.length, reason: reason);
  expect(await disk.read(_to), _part, reason: reason);
  expect(await disk.read('$_home/left/$_name'), isNull, reason: reason);
  expect(await disk.read('$_cache/$_name'), isNull, reason: reason);
}
