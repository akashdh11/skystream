import 'dart:math';

import 'package:collection/collection.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show ExtensionSystem;
import 'package:sky_data/in_memory.dart';
import 'package:sky_data/sky_data.dart';

import '../support/one_device.dart';

/// What an undo of a backup leaves on this device and on the others: what each of
/// them would have if the backup had never been taken in.
///
/// One table for each sync, each way of restoring and each kind of thing, over the
/// database and over the stand-in alike.

const _first = Profile.firstId;

/// Where the TV stands in a sync when its backup is undone.
enum _Sync {
  none('in no sync'),
  between('between two readings of a sync'),
  told('after a sync has told of it'),
  joined('after it has joined a sync'),
  met('after a sync has brought something, and told nothing'),
  echoed('after a sync has told of it, and all of it came back');

  const _Sync(this.words);
  final String words;

  /// Whether it was in one before the backup.
  bool get isOld => this == between || this == told || this == echoed;
}

enum _What { row, setting, repository }

void main() {
  var now = DateTime.utc(2026, 12, 28, 12);
  void later() => now = now.add(const Duration(minutes: 1));
  DateTime clock() => now = now.add(const Duration(milliseconds: 1));

  setUp(() => now = DateTime.utc(2026, 12, 28, 12));

  for (final isStandIn in [false, true]) {
    test(
      '${isStandIn ? 'the stand-in, ' : ''}a profile that the backup brought '
      'goes with an undo unless somebody has made it theirs, and then without '
      'what the backup had put there',
      () async {
        Future<_Side> side() async => isStandIn
            ? _InMemory(_What.row, clock)
            : _OnDatabase(_What.row, clock, await OneDevice.open(clock: clock));
        for (final replaces in [false, true]) {
          for (final isTold in [false, true]) {
            for (final (theirs, isNamed) in [
              (const <String>{}, false),
              (const {'own'}, false),
              (const {'film', 'own'}, false),
              (const <String>{}, true),
            ]) {
              final (tv, phone, maker) = (
                await side(),
                await side(),
                await side(),
              );
              await maker.nameMaya('Maya');
              await maker.bookmarkIn('film');
              await maker.bookmarkIn('show');
              final before = await tv.file();
              await tv.tell(phone);
              later();
              await tv.restore(await maker.file(), replaces: replaces);
              expect(await tv.bookmarksOfMaya(), {'film', 'show'});
              later();
              if (isTold) await tv.tell(phone);
              for (final thing in theirs) {
                await tv.bookmarkIn(thing);
              }
              if (isNamed) await tv.nameMaya('M');
              later();
              await tv.undo(before);
              final isLeft = theirs.isNotEmpty || isNamed;
              await tv.tell(phone);
              for (final device in [tv, phone]) {
                expect(await device.bookmarksOfMaya(), isLeft ? theirs : null);
              }
            }
          }
        }
      },
    );

    test(
      '${isStandIn ? 'the stand-in, ' : ''}the sound that was chosen in a title '
      'goes with the backup that brought it, comes back with the undo of one '
      'that had none, and is not kept beside one that has none',
      () async {
        for (final replaces in [false, true]) {
          for (final (here, there) in [(null, 'ja'), ('ja', null)]) {
            final [tv, phone, maker] = [
              for (var i = 0; i < 3; i++)
                isStandIn
                    ? _InMemory(_What.row, clock)
                    : _OnDatabase(
                        _What.row,
                        clock,
                        await OneDevice.open(clock: clock),
                      ),
            ];
            await tv.choose('film', here);
            await tv.tell(phone);
            later();
            await maker.choose('film', there);
            later();
            final before = await tv.file();
            await tv.restore(await maker.file(), replaces: replaces);
            await tv.tell(phone);
            final reason = '$here, then $there, replaces: $replaces';
            for (final device in [tv, phone]) {
              expect(await device.chosen('film'), there, reason: reason);
            }
            later();
            await tv.undo(before);
            await tv.tell(phone);
            for (final device in [tv, phone]) {
              expect(await device.chosen('film'), here, reason: reason);
            }
          }
        }
      },
    );

    for (final what in _What.values) {
      for (final replaces in [false, true]) {
        for (final sync in _Sync.values) {
          test('${isStandIn ? 'the stand-in, ' : ''}a ${what.name}, '
              '${replaces ? '"Replace"' : '"Keep and add"'} undone '
              '${sync.words}', () async {
            Future<_Side> side() async => isStandIn
                ? _InMemory(what, clock)
                : _OnDatabase(what, clock, await OneDevice.open(clock: clock));
            final (tv, phone) = (await side(), await side());
            final (maker, origin) = (await side(), await side());

            for (final thing in ['both', 'here', 'gone', 'mine', 'mineGone']) {
              await tv.put(thing, 1);
            }
            if (sync.isOld) {
              for (final thing in ['goneThere', 'moved', 'dropped']) {
                await tv.put(thing, 1);
              }
            } else {
              await tv.put('theirsToo', 1);
            }
            later();
            // The backup is another device's, and newer than what is here.
            await origin.put('same', 2);
            await origin.tell(maker);
            for (final thing in [
              ...['backup', 'both', 'gone', 'mine', 'mineGone'],
              if (sync.isOld) ...[
                'goneThere',
                'moved',
                'dropped',
              ] else ...[
                'theirs',
                'theirsToo',
              ],
            ]) {
              await maker.put(thing, 2);
            }
            final backup = await maker.file();
            later();
            if (sync.isOld) {
              await tv.tell(phone);
              await phone.tell(tv);
              await phone.delete('goneThere');
              await phone.tell(tv);
            } else {
              await origin.tell(phone);
              await phone.put('theirs', 3);
              await phone.put('theirsToo', 3);
              if (sync == _Sync.none) await phone.put('gone', 3);
              // It is in a sync already.
              await phone.records.read(scope: PortableScope.sync, now: clock());
            }
            later();
            await tv.delete('gone');
            final before = await tv.file();
            final had = await tv.things();
            later();
            await tv.restore(backup, replaces: replaces);
            expect(await tv.things(), containsPair('backup', 2));
            expect((await tv.things()).containsKey('here'), !replaces);
            later();
            switch (sync) {
              case _Sync.none || _Sync.between:
                break;
              case _Sync.told:
                await tv.tell(phone);
                await phone.put('moved', 3);
                await phone.delete('dropped');
                await phone.tell(tv);
              case _Sync.joined:
                await phone.tell(tv);
                await tv.tell(phone);
              case _Sync.met:
                await phone.tell(tv);
              case _Sync.echoed:
                await tv.tell(phone);
                await phone.tell(tv, isWhole: true);
            }
            later();
            await tv.put('mine', 3);
            await tv.delete('mineGone');
            later();
            await tv.undo(before);

            final left = {
              ...had,
              'mine': 3,
              if (sync == _Sync.told) 'moved': 3,
              if (sync == _Sync.joined || sync == _Sync.met) ...{
                'same': 2,
                'theirs': 3,
                'theirsToo': 3,
              },
            }..remove('mineGone');
            if (sync == _Sync.told) left.remove('dropped');
            expect(await tv.things(), left);

            later();
            if (sync == _Sync.none) {
              await phone.tell(tv);
              left.addAll({'same': 2, 'theirs': 3, 'theirsToo': 3, 'gone': 3});
            }
            await tv.tell(phone);
            await phone.tell(tv);
            expect(await phone.things(), left, reason: 'on the phone');
            expect(await tv.things(), left, reason: 'after a sync');
          });
        }
      }
    }
  }

  /// A new device of the test's, over the database or over the stand-in.
  Future<_Side> device(_What what, {required bool isStandIn}) async => isStandIn
      ? _InMemory(what, clock)
      : _OnDatabase(what, clock, await OneDevice.open(clock: clock));

  /// Three devices that have told each other of [things], each of them 1, with a
  /// backup that has [ofBackup], each of them 2, and is newer.
  Future<({List<_Side> all, List<PortableRecord> backup})> three(
    _What what, {
    required bool isStandIn,
    required List<String> things,
    required List<String> ofBackup,
  }) async {
    final all = [
      for (var i = 0; i < 3; i++) await device(what, isStandIn: isStandIn),
    ];
    for (final thing in things) {
      await all.first.put(thing, 1);
    }
    await _tellAll(all);
    later();
    final maker = await device(what, isStandIn: isStandIn);
    for (final thing in ofBackup) {
      await maker.put(thing, 2);
    }
    // So that each of them has a time.
    await maker.records.read(scope: PortableScope.sync, now: clock());
    final backup = await maker.file();
    later();
    return (all: all, backup: backup);
  }

  for (final isStandIn in [false, true]) {
    for (final what in _What.values) {
      for (final replaces in [false, true]) {
        final words =
            '${isStandIn ? 'the stand-in, ' : ''}a ${what.name}, '
            '${replaces ? '"Replace"' : '"Keep and add"'}: ';

        test(
          '${words}what another device had changed and not told yet comes back '
          'there and goes to all',
          () async {
            final (:all, :backup) = await three(
              what,
              isStandIn: isStandIn,
              things: ['both', 'here', 'gone'],
              ofBackup: ['backup', 'both', 'gone'],
            );
            final [tv, phone, tablet] = all;
            // Without a network.
            await phone.put('here', 3);
            await phone.put('backup', 3);
            await phone.put('phone', 3);
            await phone.delete('gone');
            await phone.records.mergeIn(const [], now: clock());
            later();
            final before = await tv.file();
            await tv.restore(backup, replaces: replaces);
            await tv.tell(phone);
            await tv.tell(tablet);
            if (replaces) {
              expect(await phone.things(), {
                'backup': 2,
                'both': 2,
                'gone': 2,
                'phone': 3,
              });
            }
            later();
            await tv.undo(before);
            await tv.tell(phone);
            await tv.tell(tablet);
            const left = {'both': 1, 'here': 3, 'backup': 3, 'phone': 3};
            expect(await phone.things(), left);
            expect(await tablet.things(), {'both': 1, 'here': 1, 'gone': 1});
            await _tellAll(all);
            for (final device in all) {
              expect(await device.things(), left);
            }
          },
        );

        test('${words}what another device has put by itself after it was told '
            'stays there', () async {
          final (:all, :backup) = await three(
            what,
            isStandIn: isStandIn,
            things: ['here'],
            ofBackup: ['backup', 'other'],
          );
          final [tv, phone, tablet] = all;
          final before = await tv.file();
          await tv.restore(backup, replaces: replaces);
          later();
          // It hasn't heard of the backup.
          await tablet.put('backup', 4);
          await tablet.records.mergeIn(const [], now: clock());
          await tv.tell(phone);
          later();
          await tv.undo(before);
          await _tellAll(all);
          for (final device in all) {
            expect(await device.things(), {'here': 1, 'backup': 4});
          }
        });

        test(
          '${words}one that was undone never comes back, however late a device '
          'tells of it',
          () async {
            final (:all, :backup) = await three(
              what,
              isStandIn: isStandIn,
              things: ['both', 'here'],
              ofBackup: ['backup', 'both'],
            );
            final [tv, phone, tablet] = all;
            final before = await tv.file();
            await tv.restore(backup, replaces: replaces);
            await tv.tell(tablet);
            later();
            await tv.undo(before);
            await tv.tell(phone);
            // All that it has, as a whole copy.
            await tablet.tell(phone, isWhole: true);
            await tablet.tell(tv, isWhole: true);
            expect(await phone.things(), {'both': 1, 'here': 1});
            final late = await device(what, isStandIn: isStandIn);
            await phone.tell(late);
            await tablet.tell(late, isWhole: true);
            for (final device in [tv, late]) {
              expect(await device.things(), {'both': 1, 'here': 1});
            }
          },
        );

        test('${words}two of them on two devices, whichever is undone '
            'first', () async {
          for (final isFirst in [true, false]) {
            final (:all, :backup) = await three(
              what,
              isStandIn: isStandIn,
              things: ['both', 'here'],
              ofBackup: ['backup', 'both'],
            );
            final [tv, phone, tablet] = all;
            final maker = await device(what, isStandIn: isStandIn);
            await maker.put('both', 5);
            await maker.put('more', 5);
            await maker.records.read(scope: PortableScope.sync, now: clock());
            final other = await maker.file();
            later();
            final before = await tv.file();
            await tv.restore(backup, replaces: replaces);
            await _tellAll(all);
            later();
            final beforePhone = await phone.file();
            await phone.restore(other, replaces: replaces);
            await _tellAll(all);
            for (final device in all) {
              expect(await device.things(), {
                'both': 5,
                'more': 5,
                if (!replaces) ...{'backup': 2, 'here': 1},
              });
            }
            later();
            await (isFirst ? tv.undo(before) : phone.undo(beforePhone));
            await _tellAll(all);
            for (final device in all) {
              expect(await device.things(), {
                if (isFirst) ...{
                  'both': 5,
                  'more': 5,
                  // The second "Replace" found it gone already, by the first one:
                  // that word alone had taken it away.
                  'here': 1,
                } else ...{
                  'both': 2,
                  'backup': 2,
                  if (!replaces) 'here': 1,
                },
              }, reason: isFirst ? 'the first is undone' : 'the second is');
            }
            later();
            await (isFirst ? phone.undo(beforePhone) : tv.undo(before));
            await _tellAll(all);
            for (final device in [...all, tablet]) {
              expect(await device.things(), {'both': 1, 'here': 1});
            }
          }
        });
      }

      test('${isStandIn ? 'the stand-in, ' : ''}a ${what.name}: whatever three '
          'devices do, the newest that nobody has undone stands on all of '
          'them', () async {
        for (var seed = 0; seed < (isStandIn ? 60 : 25); seed++) {
          now = DateTime.utc(2026, 12, 28, 12);
          await _anything(
            Random(seed),
            clock,
            () => device(what, isStandIn: isStandIn),
            reason: 'seed $seed',
            // Every other time over a server, where each word is told once.
            space: seed.isEven ? _Space() : null,
          );
        }
      });
    }

    test(
      '${isStandIn ? 'the stand-in, ' : ''}what somebody has in a profile that '
      'the backup had brought stays with it on a device that has not told of it '
      'yet',
      () async {
        for (final replaces in [false, true]) {
          final [tv, phone, maker] = [
            for (var i = 0; i < 3; i++)
              await device(_What.row, isStandIn: isStandIn),
          ];
          await maker.nameMaya('Maya');
          await maker.bookmarkIn('film');
          final before = await tv.file();
          await tv.tell(phone);
          later();
          await tv.restore(await maker.file(), replaces: replaces);
          await tv.tell(phone);
          later();
          await phone.bookmarkIn('own');
          later();
          await tv.undo(before);
          expect(await tv.bookmarksOfMaya(), isNull);
          await tv.tell(phone);
          expect(await phone.bookmarksOfMaya(), {'own'});
          await phone.tell(tv);
          for (final device in [tv, phone]) {
            expect(await device.bookmarksOfMaya(), {'own'});
            expect(await device.nameOfMaya(), 'Maya');
          }
        }
      },
    );
  }

  for (final what in _What.values) {
    for (final replaces in [false, true]) {
      test(
        'a ${what.name}, ${replaces ? '"Replace"' : '"Keep and add"'}: when an '
        'undo breaks off, and a backup is taken in after that, the next undo '
        'still brings back what was there before the first one',
        () async {
          for (final isTold in [true, false]) {
            for (var parts = 0; parts < 3; parts++) {
              final (:all, :backup) = await three(
                what,
                isStandIn: false,
                things: ['both', 'here', 'a', 'b', 'c', 'd', 'e'],
                ofBackup: ['backup', 'both', 'a', 'c', 'e'],
              );
              final tv = all.first as _OnDatabase;
              Future<Map<String, int>> alike() async {
                await _tellAll(all);
                final things = await tv.things();
                for (final device in all) {
                  expect(
                    await device.things(),
                    things,
                    reason: '$isTold, $parts',
                  );
                }
                return things;
              }

              final first = await alike();
              final before = await tv.file();
              await tv.restore(backup, replaces: replaces);
              if (isTold) await alike();
              later();
              await expectLater(
                tv.records.restore(
                  () async* {
                    for (final part in before.slices(3).take(parts)) {
                      yield part;
                    }
                    throw StateError('it has broken off');
                  }(),
                  kinds: PortableKind.values.toSet(),
                  replaces: true,
                  isUndo: true,
                  now: clock(),
                ),
                throwsStateError,
              );
              // The others hear that it was undone. Here it can still be asked for
              // once more.
              await _tellAll(all);
              later();
              final maker = await device(what, isStandIn: false);
              await maker.put('next', 7);
              await tv.restore(await maker.file(), replaces: replaces);
              expect(await alike(), containsPair('next', 7));
              later();
              await tv.undo(before);
              expect(await alike(), first, reason: '$isTold, $parts');
            }
          }
        },
      );
    }
  }

  for (final what in _What.values) {
    for (final replaces in [false, true]) {
      test(
        'a ${what.name}, ${replaces ? '"Replace"' : '"Keep and add"'}: an undo '
        'that the end of the app breaks off leaves all devices alike, and the '
        'next backup reaches them',
        () async {
          for (final isTold in [true, false]) {
            for (var parts = 0; parts < 3; parts++) {
              final (:all, :backup) = await three(
                what,
                isStandIn: false,
                things: ['both', 'here', 'a', 'b', 'c', 'd', 'e'],
                ofBackup: ['backup', 'both', 'a', 'c', 'e'],
              );
              final [tv, phone, tablet] = all.cast<_OnDatabase>();
              final before = await tv.file();
              await tv.restore(backup, replaces: replaces);
              if (isTold) await tv.tell(phone);
              later();
              await expectLater(
                tv.records.restore(
                  () async* {
                    for (final part in before.slices(3).take(parts)) {
                      yield part;
                    }
                    throw StateError('the app has ended');
                  }(),
                  kinds: PortableKind.values.toSet(),
                  replaces: true,
                  isUndo: true,
                  now: clock(),
                ),
                throwsStateError,
              );
              final again = _OnDatabase(
                what,
                clock,
                await OneDevice.open(clock: clock, again: tv.device),
              ).._told.addAll(tv._told);
              final now = [again, phone, tablet];
              await _tellAll(now);
              final left = await again.things();
              for (final device in now) {
                expect(await device.things(), left, reason: '$isTold, $parts');
              }
              later();
              final maker = await device(what, isStandIn: false);
              await maker.put('next', 7);
              final next = await again.file();
              await again.restore(await maker.file(), replaces: false);
              await _tellAll(now);
              for (final device in now) {
                expect(await device.things(), {...left, 'next': 7});
              }
              later();
              await again.undo(next);
              await _tellAll(now);
              for (final device in now) {
                expect(await device.things(), left);
              }
            }
          }
        },
      );
    }
  }

  for (final isAsked in [true, false]) {
    test('a backup that breaks off as it takes over what an undo has left '
        '${isAsked ? 'goes with the next undo' : 'is cleared up by the next '
                  'start'}', () async {
      final (:all, :backup) = await three(
        _What.row,
        isStandIn: false,
        things: ['both', 'here', 'a'],
        ofBackup: ['backup', 'both', 'a'],
      );
      final tv = all.first as _OnDatabase;
      final first = await tv.things();
      final before = await tv.file();
      await tv.restore(backup, replaces: true);
      await _tellAll(all);
      later();
      await expectLater(
        tv.records.restore(
          Stream.error(StateError('it has broken off')),
          kinds: PortableKind.values.toSet(),
          replaces: true,
          isUndo: true,
          now: clock(),
        ),
        throwsStateError,
      );
      final log = ChangeLog.of(tv.device.shared);
      const next = '0123456789abcdef';
      await log.noteNext(next);
      await log.handOn((await log.lastRestore())!, next);
      await _tellAll(all);
      later();
      final _OnDatabase own;
      if (isAsked) {
        own = tv;
        await tv.undo(before);
      } else {
        own = _OnDatabase(
          _What.row,
          clock,
          await OneDevice.open(clock: clock, again: tv.device),
        ).._told.addAll(tv._told);
      }
      final devices = [own, ...all.skip(1)];
      await _tellAll(devices);
      final left = await own.things();
      if (isAsked) expect(left, first);
      for (final device in devices) {
        expect(await device.things(), left);
      }
      expect(await ChangeLog.of(own.device.shared).next(), isNull);
      now = now.add(const Duration(days: 8));
      await _tellAll(devices);
      final under = await own.device.shared
          .customSelect(
            "SELECT backup FROM change_marks WHERE backup LIKE '%\"u\":%'",
          )
          .get();
      expect(
        [for (final row in under) row.data],
        isEmpty,
        reason: 'nobody clears that up later',
      );
    });
  }

  test('an address that was never told outlives a newer word of another device '
      'under a backup that is undone', () async {
    const own = 'https://addon.test/my-key/manifest.json';
    final [tv, phone, tablet, maker] = [
      for (var i = 0; i < 4; i++) await OneDevice.open(clock: clock),
    ];
    Future<void> tellAll() async {
      for (var i = 0; i < 2; i++) {
        for (final one in [tv, phone, tablet]) {
          for (final other in [tv, phone, tablet]) {
            if (one != other) await one.tell(other);
          }
        }
      }
    }

    for (final one in [tv, phone, tablet]) {
      await one.addon(own, name: 'Mine');
    }
    await tellAll();
    later();
    // Without a network.
    await tablet.repositories.setEnabled(ExtensionSystem.stremio, own, false);
    await tablet.read();
    later();
    await maker.bookmark('film');
    final before = (await tv.read(scope: PortableScope.sealedFile)).records;
    Future<void> restore(List<PortableRecord> file, {bool isUndo = false}) =>
        tv.records.restore(
          Stream.value(file),
          kinds: PortableKind.values.toSet(),
          replaces: true,
          isUndo: isUndo,
          now: clock(),
        );
    await restore((await maker.read(scope: PortableScope.sealedFile)).records);
    await tv.tell(phone);
    expect(
      (await phone.repositories.list(ExtensionSystem.stremio)).single.state,
      ExtensionRepository.removedState,
    );
    await tablet.tell(phone);
    later();
    await restore(before, isUndo: true);
    await tellAll();
    for (final one in [tv, phone, tablet]) {
      final row = (await one.repositories.list(ExtensionSystem.stremio)).single;
      expect(
        (row.url, row.state, row.enabled),
        (own, ExtensionRepository.activeState, false),
      );
    }
  });

  test('what lies under a backup of another device goes after a week, also what '
      'has come to lie there since', () async {
    const own = 'https://addon.test/my-key/manifest.json';
    final [tv, phone, maker] = [
      for (var i = 0; i < 3; i++) await OneDevice.open(clock: clock),
    ];
    for (final one in [tv, phone]) {
      await one.addon(own);
    }
    await phone.watch('film', 5);
    await phone.tell(tv);
    await tv.tell(phone);
    later();
    await maker.watch('film', 9);
    await tv.records.restore(
      Stream.value((await maker.read(scope: PortableScope.sealedFile)).records),
      kinds: PortableKind.values.toSet(),
      replaces: true,
      now: clock(),
    );
    await tv.tell(phone);
    Future<List<String>> under() async => [
      for (final row
          in await phone.shared
              .customSelect(
                "SELECT backup FROM change_marks WHERE backup LIKE '%\"u\":%'",
              )
              .get())
        row.read<String>('backup'),
    ];
    expect(await under(), hasLength(greaterThan(1)));
    expect(await under(), contains(contains('my-key')));
    now = now.add(const Duration(days: 6));
    await phone.read();
    expect(await under(), isNotEmpty);
    now = now.add(const Duration(days: 2));
    await phone.read();
    expect(await under(), isEmpty);
    // It is told of late, and is older than the backup.
    await phone.take([
      PortableRecord(
        kind: PortableKind.title,
        key: 'film',
        profile: Profile.firstId,
        changedAtMs: now
            .subtract(const Duration(days: 9))
            .millisecondsSinceEpoch,
        body: (await phone.read()).records
            .firstWhere((one) => one.kind == PortableKind.title)
            .body,
      ),
    ]);
    expect(await under(), hasLength(1));
    await phone.read();
    expect(await under(), isEmpty);
  });

  test('no hash of a PIN stands beside a mark', () async {
    final [tv, phone, maker] = [
      for (var i = 0; i < 3; i++) await OneDevice.open(clock: clock),
    ];
    await phone.profiles.setPin(Profile.firstId, '1234');
    await phone.tell(tv);
    later();
    await maker.bookmark('film');
    await maker.profiles.rename(Profile.firstId, 'Other');
    await phone.records.restore(
      Stream.value((await maker.read(scope: PortableScope.sealedFile)).records),
      kinds: PortableKind.values.toSet(),
      replaces: true,
      profiles: const {Profile.firstId},
      now: clock(),
    );
    await phone.tell(tv);
    await phone.profiles.rename(Profile.firstId, 'Newer');
    await phone.tell(tv);
    for (final one in [tv, phone]) {
      final notes = await one.shared
          .customSelect(
            "SELECT backup FROM change_marks WHERE backup LIKE '%salt%' "
            "OR backup LIKE '%hash%' OR backup LIKE '%lock%'",
          )
          .get();
      expect(notes, isEmpty);
    }
  });
}

/// Each of [all] tells every other one what it doesn't know yet, until nobody has
/// anything new, or with [isWhole] all that it has.
Future<void> _tellAll(List<_Side> all, {bool isWhole = false}) async {
  for (var round = 0; round < 2; round++) {
    for (final one in all) {
      for (final other in all) {
        if (one != other) await one.tell(other, isWhole: isWhole);
      }
    }
  }
}

/// What the devices of a sync have told, each word once, as it lies on the server.
final class _Space {
  final List<(_Side, List<PortableRecord>)> _log = [];
  final Map<_Side, int> _heard = {};

  /// [side] hears what is new, and tells what it has to say by itself.
  Future<void> sync(_Side side) async {
    for (final (from, page) in _log.skip(_heard[side] ?? 0).toList()) {
      if (from != side) {
        await side.records.mergeIn(page, now: side.clock());
      }
    }
    await for (final page in side._news(this)) {
      if (page.isNotEmpty) _log.add((side, page));
    }
    _heard[side] = _log.length;
  }
}

/// What was said of a thing: its number, or null for one that is gone, when, and by
/// which restore.
typedef _Word = ({String thing, int? number, int atMs, String? restore});

/// Three devices do thirty things by [chance], and tell each other of some of it.
/// Then all of them have what the newest word says that was not undone.
Future<void> _anything(
  Random chance,
  DateTime Function() clock,
  Future<_Side> Function() device, {
  required String reason,
  _Space? space,
}) async {
  const things = ['a', 'b', 'c', 'd'];
  T one<T>(List<T> of) => of[chance.nextInt(of.length)];
  final all = [for (var i = 0; i < 3; i++) await device()];
  final words = <_Word>[];
  final undone = <String?>{};
  final done = <String>[];
  Future<void> hear(_Side side) async => words.addAll(await side.words());
  for (final side in all) {
    await side.put(one(things), 1);
    await hear(side);
  }
  Future<void> syncAll() async {
    for (var round = 0; round < 2; round++) {
      for (final side in all) {
        await space!.sync(side);
      }
    }
  }

  await (space == null ? _tellAll(all) : syncAll());
  // The file of the undo of each, once it has taken a backup in.
  final before = <_Side, List<PortableRecord>>{};
  for (var step = 2; step < 32; step++) {
    final side = one(all);
    final name = all.indexOf(side);
    switch (chance.nextInt(10)) {
      case 0 || 1 || 2:
        final thing = one(things);
        await side.put(thing, step);
        done.add('$name puts $thing $step');
        await hear(side);
      case 3:
        final thing = one(things);
        if (!(await side.things()).containsKey(thing)) continue;
        await side.delete(thing);
        done.add('$name deletes $thing');
        await hear(side);
      case 4 || 5:
        final maker = await device();
        for (final thing in things.where((_) => chance.nextBool())) {
          await maker.put(thing, 100 + step);
        }
        await maker.words();
        final file = await maker.file();
        // Some of what is here may be newer than the backup.
        if (chance.nextBool()) {
          await side.put(one(things), step);
          await hear(side);
        }
        before[side] = await side.file();
        final replaces = chance.nextBool();
        await side.restore(file, replaces: replaces);
        done.add('$name ${replaces ? 'replaces' : 'adds'}');
        await hear(side);
      case 6:
        final file = before.remove(side);
        if (file == null) continue;
        undone.add(await side.lastRestore());
        await side.undo(file);
        done.add('$name undoes');
      case _ when space != null:
        await space.sync(side);
        done.add('$name syncs');
      default:
        final other = one(all);
        if (other == side) continue;
        await side.tell(other, isWhole: chance.nextInt(4) == 0);
        done.add('$name tells ${all.indexOf(other)}');
    }
  }
  // What one has told stands in the space for all, and nobody tells it again. Here
  // one of them alone has heard it: that one passes it on.
  await (space == null ? _tellAll(all, isWhole: true) : syncAll());
  final left = <String, int>{};
  for (final thing in things) {
    final stands = words
        .where((word) => word.thing == thing && !undone.contains(word.restore))
        .sortedBy<num>((word) => word.atMs)
        .lastOrNull;
    if (stands?.number case final number?) left[thing] = number;
  }
  for (final (i, side) in all.indexed) {
    expect(
      await side.things(),
      left,
      reason: '$reason, device $i: ${done.join(', ')}',
    );
  }
}

/// A device with things that have a name and a number.
abstract class _Side {
  _Side(this.what, this.clock);

  final _What what;
  final DateTime Function() clock;
  final Map<Object, String> _told = {};

  PortableRecords get records;
  Future<void> put(String thing, int number);
  Future<void> delete(String thing);
  Future<Map<String, int>> things();

  static const String maya = '00000000000000000000000000000001';

  /// Gives the profile [maya] this name, which it is made with.
  Future<void> nameMaya(String name);

  /// Bookmarks [thing] there.
  Future<void> bookmarkIn(String thing);

  /// What is bookmarked there, or null without the profile.
  Future<Set<String>?> bookmarksOfMaya();
  Future<String?> nameOfMaya();

  /// Watches [film] a little, and chooses the sound [audio] in it or none.
  Future<void> choose(String film, String? audio);

  /// The sound that is chosen in [film].
  Future<String?> chosen(String film);

  /// What was said here since the last time, by a person or a restore.
  Future<List<_Word>> words();

  /// The id of the last backup that was taken in here.
  Future<String?> lastRestore();

  /// Tells [other] what it doesn't know yet, as a sync does, or with [isWhole] all
  /// that is here, what [other] has told among it. Little by little: what belongs
  /// together can come in several parts.
  Future<void> tell(_Side other, {bool isWhole = false}) async {
    if (isWhole) _told.remove(other);
    await for (final page in _news(other)) {
      await other.records.mergeIn(page, now: clock());
    }
  }

  /// What [to] wasn't told yet, page by page.
  Stream<List<PortableRecord>> _news(Object to) async* {
    while (true) {
      final page = await records.read(
        scope: PortableScope.sync,
        now: clock(),
        after: _told[to],
        most: 3,
      );
      yield page.records;
      _told[to] = page.next;
      if (page.isLast) return;
    }
  }

  Future<List<PortableRecord>> file() async => (await records.read(
    scope: PortableScope.sealedFile,
    now: clock(),
  )).records;

  Future<void> restore(List<PortableRecord> file, {required bool replaces}) =>
      _restore(file, replaces: replaces);

  Future<void> undo(List<PortableRecord> before) =>
      _restore(before, replaces: true, isUndo: true);

  Future<void> _restore(
    List<PortableRecord> file, {
    required bool replaces,
    bool isUndo = false,
  }) => records.restore(
    Stream.fromIterable([
      for (var i = 0; i < file.length; i += 4) file.skip(i).take(4).toList(),
    ]),
    kinds: PortableKind.values.toSet(),
    replaces: replaces,
    isUndo: isUndo,
    now: clock(),
  );

  static String site(String thing) => '${PrefKeys.customBaseUrlPrefix}$thing';
  static String addon(String thing) =>
      'https://${thing.toLowerCase()}.test/manifest.json';
}

final class _OnDatabase extends _Side {
  _OnDatabase(super.what, super.clock, this.device);

  final OneDevice device;

  @override
  PortableRecords get records => device.records;

  @override
  Future<void> put(String thing, int number) => switch (what) {
    _What.row => device.watch(thing, number),
    _What.setting => device.settings.setRaw(
      _Side.site(thing),
      'https://site.test/$number',
    ),
    _What.repository => device.repositories.upsert(
      ExtensionRepository(
        system: ExtensionSystem.stremio,
        url: _Side.addon(thing),
        kind: ExtensionRepository.addonKind,
        state: ExtensionRepository.activeState,
        name: thing,
        position: number,
        addedAt: clock(),
      ),
    ),
  };

  @override
  Future<void> delete(String thing) => switch (what) {
    _What.row => device.data.history.remove(thing),
    _What.setting => device.settings.setRaw(_Side.site(thing), null),
    _What.repository => device.repositories.setState(
      ExtensionSystem.stremio,
      _Side.addon(thing),
      ExtensionRepository.removedState,
    ),
  };

  @override
  Future<void> nameMaya(String name) async {
    final all = await device.profiles.list();
    if (all.any((profile) => profile.id == _Side.maya)) {
      return device.profiles.rename(_Side.maya, name);
    }
    await device.take([
      PortableRecord(
        kind: PortableKind.profile,
        key: _Side.maya,
        changedAtMs: clock().millisecondsSinceEpoch,
        body: {PortableFields.name: name},
      ),
    ]);
  }

  @override
  Future<void> bookmarkIn(String thing) =>
      device.files.on(_Side.maya, (data) => device.bookmark(thing, on: data));

  @override
  Future<Set<String>?> bookmarksOfMaya() async {
    final all = await device.profiles.list();
    if (all.every((profile) => profile.id != _Side.maya)) return null;
    return device.bookmarks(_Side.maya);
  }

  @override
  Future<String?> nameOfMaya() async => (await device.profiles.list())
      .singleWhere((profile) => profile.id == _Side.maya)
      .name;

  @override
  Future<void> choose(String film, String? audio) async {
    await device.watch(film, 5);
    await device.data.history.keepTracks(film, (audio: audio, subtitle: null));
  }

  @override
  Future<String?> chosen(String film) async {
    await device.data.history.warm();
    return device.data.history.peekTracks(film)?.audio;
  }

  int _heard = 0;

  @override
  Future<List<_Word>> words() async {
    // So that everything has its time.
    await _isRead;
    await device.take(const []);
    final log = ChangeLog.of(device.shared);
    final marks = await log.all(switch (what) {
      _What.row => PortableKind.title,
      _What.setting => PortableKind.setting,
      _What.repository => PortableKind.repository,
    });
    final from = _heard;
    _heard = await log.lastSeq();
    final here = await things();
    return [
      for (final thing in ['a', 'b', 'c', 'd'])
        if (marks[switch (what) {
              _What.row => thing,
              _What.setting => _Side.site(thing),
              _What.repository =>
                '${ExtensionSystem.stremio.name}:${removedKeyOf(_Side.addon(thing))}',
            }]
            case final mark? when mark.seq > from && !mark.isMerged)
          (
            thing: thing,
            number: here[thing],
            atMs: mark.atMs,
            restore: mark.backup?.restore,
          ),
    ];
  }

  /// Before the first reading for a sync a setting has no time.
  late final Future<void> _isRead = device.records.read(
    scope: PortableScope.sync,
    now: clock(),
  );

  @override
  Future<String?> lastRestore() => ChangeLog.of(device.shared).lastRestore();

  @override
  Future<Map<String, int>> things() async => switch (what) {
    _What.row => {
      for (final entry in await device.data.history.recent(limit: 100))
        entry.titleUrl: entry.positionMs ~/ 60000,
    },
    _What.setting => {
      for (final name in device.settings.names)
        if (name.startsWith(PrefKeys.customBaseUrlPrefix))
          name.substring(PrefKeys.customBaseUrlPrefix.length): int.parse(
            '${device.settings.peekRaw(name)}'.split('/').last,
          ),
    },
    _What.repository => {
      for (final row in await device.repositories.list(ExtensionSystem.stremio))
        if (row.state == ExtensionRepository.activeState)
          row.name!: row.position,
    },
  };
}

final class _InMemory extends _Side {
  _InMemory(super.what, super.clock);

  @override
  final InMemoryPortableRecords records = InMemoryPortableRecords();

  PortableKind get _kind => switch (what) {
    _What.row => PortableKind.title,
    _What.setting => PortableKind.setting,
    _What.repository => PortableKind.repository,
  };

  void _change(String thing, Map<String, Object?>? body) => records.change(
    _kind,
    what == _What.setting ? _Side.site(thing) : thing,
    body,
    at: clock(),
    profile: what == _What.row ? _first : null,
  );

  @override
  Future<void> put(String thing, int number) async =>
      _change(thing, {'number': number});

  @override
  Future<void> delete(String thing) async => _change(thing, null);

  @override
  Future<void> nameMaya(String name) async => records.change(
    PortableKind.profile,
    _Side.maya,
    {PortableFields.name: name},
    at: clock(),
  );

  @override
  Future<void> bookmarkIn(String thing) async => records.change(
    PortableKind.bookmark,
    thing,
    const {},
    at: clock(),
    profile: _Side.maya,
  );

  @override
  Future<Set<String>?> bookmarksOfMaya() async =>
      records.records.any((record) => record.key == _Side.maya)
      ? {
          for (final record in records.records)
            if (record.kind == PortableKind.bookmark) record.key,
        }
      : null;

  @override
  Future<String?> nameOfMaya() async =>
      records.records
              .singleWhere((record) => record.key == _Side.maya)
              .body![PortableFields.name]
          as String?;

  @override
  Future<void> choose(String film, String? audio) async =>
      _change(film, {'number': 5, 'chosenAudio': audio});

  @override
  Future<String?> chosen(String film) async =>
      records.records
              .singleWhere((record) => record.key == film)
              .body!['chosenAudio']
          as String?;

  final Set<(String, int)> _heard = {};

  @override
  Future<List<_Word>> words() async => [
    for (final (record, :isMerged) in records.words)
      if (record.kind == _kind &&
          _heard.add((record.key, record.changedAtMs)) &&
          !isMerged)
        (
          thing: what == _What.setting
              ? record.key.substring(PrefKeys.customBaseUrlPrefix.length)
              : record.key,
          number: record.body?['number'] as int?,
          atMs: record.changedAtMs,
          restore: record.restore,
        ),
  ];

  @override
  Future<String?> lastRestore() async => records.lastRestore;

  @override
  Future<Map<String, int>> things() async => {
    for (final PortableRecord(:kind, :key, :body) in records.records)
      if (kind == _kind)
        what == _What.setting
                ? key.substring(PrefKeys.customBaseUrlPrefix.length)
                : key:
            body!['number']! as int,
  };
}
