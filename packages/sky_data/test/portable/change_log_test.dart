import 'package:flutter_test/flutter_test.dart';
import 'package:sky_data/sky_data.dart';
import 'package:sky_data/src/portable/backup_note.dart';
import 'package:sky_data/src/portable/merge.dart';

void main() {
  late AppDatabase db;
  late ChangeLog log;
  var now = DateTime.utc(2026, 12, 28);

  setUp(() {
    now = DateTime.utc(2026, 12, 28);
    db = AppDatabase.memory();
    addTearDown(db.close);
    log = ChangeLog.of(db, clock: ChangeClock(clock: () => now));
  });

  Future<int> timeOf(String key) async =>
      (await log.marksOf(PortableKind.bookmark, [key]))[key]!.atMs;

  test('a clock that stands still or runs behind still gives each change a '
      'later time', () async {
    await log.changed(PortableKind.bookmark, ['a']);
    await log.changed(PortableKind.bookmark, ['b']);
    now = now.subtract(const Duration(days: 9000));
    await log.deleted(PortableKind.bookmark, ['c']);
    expect(await timeOf('b'), await timeOf('a') + 1);
    expect(await timeOf('c'), await timeOf('b') + 1);
  });

  test("the server's time puts back what was stamped ahead of it, and what "
      'comes after is later than that', () async {
    await log.changed(PortableKind.bookmark, ['a']);
    final right = now.subtract(const Duration(days: 30));
    await log.settle(right);
    expect(await timeOf('a'), right.millisecondsSinceEpoch);
    await log.changed(PortableKind.bookmark, ['b']);
    expect(await timeOf('b'), right.millisecondsSinceEpoch + 1);
  });

  test('a deletion is forgotten after a year, and nothing else is', () async {
    await log.changed(PortableKind.bookmark, ['here']);
    await log.deleted(PortableKind.bookmark, ['gone']);
    now = now.add(const Duration(days: 364));
    final told = await log.lastSeq();
    await log.forgetOldDeletions(told: told);
    expect(await log.all(PortableKind.bookmark), hasLength(2));
    now = now.add(const Duration(days: 2));
    // Nor before it was told.
    await log.forgetOldDeletions(told: told - 1);
    expect(await log.all(PortableKind.bookmark), hasLength(2));
    await log.forgetOldDeletions(told: told);
    expect((await log.all(PortableKind.bookmark)).keys, ['here']);
    // The number goes on: whoever read up to it misses nothing.
    final last = await log.lastSeq();
    expect(last, 2);
    await log.changed(PortableKind.bookmark, ['next']);
    expect((await log.after(last, most: 9)).single.key, 'next');
  });

  test(
    'no more deletions stay than two whole histories have, the newest',
    () async {
      await log.changed(PortableKind.bookmark, ['here']);
      await db.transaction(
        () => log.deleted(PortableKind.episode, [
          for (var i = 0; i < ChangeLog.mostDeletions + 3; i++) 'e$i',
        ]),
      );
      // Nobody has heard of them yet.
      await log.forgetOldDeletions(told: 0);
      expect(
        await log.all(PortableKind.episode),
        hasLength(ChangeLog.mostDeletions + 3),
      );
      await log.forgetOldDeletions(told: await log.lastSeq());
      final left = (await log.all(PortableKind.episode)).keys.toSet();
      expect(left, hasLength(ChangeLog.mostDeletions));
      expect(left, isNot(contains('e2')));
      expect(left, contains('e3'));
      expect(await log.all(PortableKind.bookmark), hasLength(1));
    },
  );

  test('what the log notes for itself is nobody else to read', () async {
    await log.noteRead();
    await log.noteLock(Profile.firstId);
    expect(await log.wasRead(), isTrue);
    expect(await log.lockedAtMs(Profile.firstId), greaterThan(0));
    expect(await log.lockedAtMs('another'), 0);
    await log.noteLock('another', atMs: 7, isByBackup: true);
    expect(await log.lockedByBackup(), {'another'});
    await log.forgetBackup('00000000000000a1');
    expect(await log.lockedByBackup(), isEmpty);
    expect(await log.lockedAtMs('another'), 7);
    await log.forgetLock('another');
    expect(await log.lockedAtMs('another'), 0);
    expect(await log.after(0, most: 9), isEmpty);
  });

  test('how two of one thing meet, by where the other one comes from', () {
    const own = '00000000000000a1', other = '00000000000000b2';
    PortableRecord at(int ms, {bool isDeleted = false, String? restore}) =>
        PortableRecord(
          kind: PortableKind.bookmark,
          key: 'k',
          profile: Profile.firstId,
          changedAtMs: ms,
          body: isDeleted ? null : const {'title': 'T'},
          restore: restore,
        );
    const nothing = Pile([]);
    Pile here(int ms, {bool isDeleted = false}) =>
        nothing.lay(Layer.of(at(ms, isDeleted: isDeleted), nowMs: 100));
    List<(int, String?)> met(
      Pile here,
      PortableRecord coming,
      MergeWay way, {
      bool tells = false,
      bool isAnew = false,
    }) => [
      for (final one in meet(
        here,
        coming,
        way == MergeWay.sync
            ? const Taking.sync(nowMs: 100)
            : Taking.backup(way, own, nowMs: 100, tells: tells),
        isAnew: isAnew,
      ).layers)
        (one.atMs, one.restore),
    ];

    expect(met(nothing, at(5), MergeWay.sync), [(5, null)]);
    expect(met(here(5), at(4), MergeWay.sync), [(5, null)]);
    expect(met(here(5), at(6, isDeleted: true), MergeWay.sync), [(6, null)]);
    // A time that is still to come is now.
    expect(met(here(5), at(500), MergeWay.sync), [(100, null)]);
    // What a restore has said lies over what was there, which stays known.
    expect(met(here(5), at(6, restore: other), MergeWay.sync), [
      (6, other),
      (5, null),
    ]);
    expect(met(here(5), at(4, restore: other), MergeWay.sync), [(5, null)]);

    // Newer than the deletion, and than nothing else.
    final gone = here(9, isDeleted: true);
    expect(met(gone, at(4), MergeWay.keepAndAdd), [(10, own), (9, null)]);
    expect(met(gone, at(40), MergeWay.keepAndAdd), [(40, own), (9, null)]);
    expect(met(here(5), at(5), MergeWay.keepAndAdd), [(5, null)]);
    expect(met(here(5), at(9, isDeleted: true), MergeWay.keepAndAdd), [
      (5, null),
    ]);

    // What was here stands in the file of the undo, and nowhere else.
    final replaced = meet(
      here(50),
      at(4),
      const Taking.backup(MergeWay.replace, own, nowMs: 100),
    );
    expect(replaced.layers.single, isA<Layer>());
    expect(replaced.top!.atMs, 100);
    expect(replaced.top!.lacksFormer, isTrue);
    expect(met(here(5), at(9, isDeleted: true), MergeWay.replace), [(5, null)]);

    // An undo touches what the backup did alone.
    const undo = MergeWay.undo;
    expect(met(here(50), at(4), undo), [(50, null)]);
    expect(met(here(50, isDeleted: true), at(4), undo), [(50, null)]);
    expect(met(replaced, at(4), undo), [(4, null)]);
    // Somebody has deleted it since, unless its whole profile comes back.
    expect(met(nothing, at(4), undo), isEmpty);
    expect(met(nothing, at(4), undo, isAnew: true), [(4, null)]);
  });

  test('the words on one thing lie by their time, whichever comes first, and '
      'each restore goes out alone', () {
    const one = '00000000000000a1', two = '00000000000000b2';
    Layer word(int ms, {String? restore, bool isDeleted = false}) => Layer(
      atMs: ms,
      body: isDeleted ? null : {'at': ms},
      restore: restore,
      isMerged: true,
    );
    final words = [
      word(3),
      word(5),
      word(6, restore: one),
      word(8, restore: two, isDeleted: true),
    ];
    List<int> times(Pile pile) => [for (final one in pile.layers) one.atMs];
    for (final order in [
      [0, 1, 2, 3],
      [3, 2, 1, 0],
      [2, 0, 3, 1],
      [1, 3, 0, 2],
    ]) {
      final all = [for (final i in order) words[i]];
      final pile = all.fold(const Pile([]), (pile, one) => pile.lay(one));
      // Nothing counts that lies under a person's word.
      expect(times(pile), [8, 6, 5]);
      expect(identical(pile.lay(words[2]), pile), isTrue);
      expect(times(pile.without(one, tells: false)), [8, 5]);
      final left = pile.without(two, tells: true);
      expect(times(left), [6, 5]);
      // It was the others' word, and they may have it no more.
      expect(left.top!.isMerged, isFalse);
      expect(pile.without(one, tells: true).top!.isMerged, isTrue);
      // A person's word over them ends it.
      expect(times(pile.lay(word(9))), [9]);
      // Nobody undoes it any more.
      expect(times(pile.settle(one)), [8, 6]);
      expect(times(pile.settle(two)), [8]);

      final note = BackupNote.parse(pile.note!.text)!;
      expect(note.restore, two);
      expect(BackupNote.restoreIn(note.text), two);
      expect(times(Pile(note.under)), [6, 5]);
      expect(note.under.first.restore, one);
      expect(note.under.first.body, {'at': 6});
    }
  });

  test('what stands beside a mark and nobody can read counts as nothing', () {
    for (final text in [
      '',
      '{}',
      '[]',
      '{"r":1}',
      '{"deletedAtMs":4}',
      '{"r"',
    ]) {
      expect(BackupNote.parse(text), isNull);
      expect(BackupNote.restoreIn(text), isNull);
    }
    final some = BackupNote.parse('{"r":"00000000000000a1","u":[[1],7,null]}');
    expect(some!.under, isEmpty);
  });
}
