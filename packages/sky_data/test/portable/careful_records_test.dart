import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show ExtensionSystem;
import 'package:sky_data/sky_data.dart';
import 'package:sky_data/src/portable/change_log.dart' show ChangeMark;
import 'package:sky_data/src/portable/plain_addon_address.dart';

import '../support/one_device.dart';

const _first = Profile.firstId;
const _maya = '00000000000000000000000000000001';

/// What a backup and a sync must never do to somebody's data: take a PIN away,
/// lose or bring back something by a wrong clock or a file that somebody has
/// changed, or tell a key.
void main() {
  var now = DateTime.utc(2026, 12, 28, 12);
  void later([int minutes = 1]) => now = now.add(Duration(minutes: minutes));
  DateTime clock() => now = now.add(const Duration(milliseconds: 1));

  late OneDevice phone;
  late OneDevice tv;

  setUp(() async {
    now = DateTime.utc(2026, 12, 28, 12);
    phone = await OneDevice.open(clock: clock);
    tv = await OneDevice.open(clock: clock);
  });

  /// The profile [_maya] with the bookmark `m` on [device].
  Future<void> addMaya(OneDevice device) async {
    await device.take([
      PortableRecord(
        kind: PortableKind.profile,
        key: _maya,
        changedAtMs: clock().millisecondsSinceEpoch,
        body: const {PortableFields.name: 'Maya'},
      ),
    ]);
    await device.files.on(_maya, (data) => device.bookmark('m', on: data));
  }

  Future<List<PortableRecord>> file(
    OneDevice of, {
    PortableScope scope = PortableScope.sealedFile,
    Set<String> unlocked = const {_first, _maya},
  }) async => (await of.read(scope: scope, unlocked: unlocked)).records;

  Future<MergeOutcome> restore(
    OneDevice on,
    List<PortableRecord> records, {
    bool replaces = false,
    bool isUndo = false,
    Set<String>? profiles,
    Set<PortableKind> without = const {},
    DateTime? at,
  }) => on.records.restore(
    Stream.value(records),
    kinds: PortableKind.values.toSet().difference(without),
    replaces: replaces || isUndo,
    isUndo: isUndo,
    profiles: profiles,
    now: at ?? clock(),
  );

  Future<bool> isLocked(OneDevice device, [String id = _maya]) async =>
      (await device.profiles.list()).singleWhere((it) => it.id == id).hasPin;

  Future<Map<String, ChangeMark>> marksOf(
    OneDevice device,
    PortableKind kind,
  ) => ChangeLog.of(device.shared).all(kind);

  group('a lock', () {
    test(
      'comes back with a profile that went from this device, however old it is',
      () async {
        await addMaya(phone);
        await phone.profiles.setPin(_maya, '1234');
        await phone.tell(tv);
        later();
        await tv.profiles.forget(_maya);
        await phone.tell(tv);
        expect(await isLocked(tv), isTrue);

        later();
        await tv.profiles.remove(_maya);
        later();
        await phone.profiles.rename(_maya, 'M');
        await phone.tell(tv);
        expect(await isLocked(tv), isTrue);

        final backup = await file(tv);
        later();
        await tv.profiles.remove(_maya);
        later();
        await restore(tv, backup);
        expect(await isLocked(tv), isTrue);
        expect(await tv.profiles.checkPin(_maya, '1234'), isA<PinRight>());
      },
    );

    test('is neither taken away nor replaced by a file, whoever made it, and '
        'whether its profile was named or not', () async {
      await addMaya(phone);
      await phone.profiles.setPin(_maya, '1234');
      await phone.profiles.setPin(_first, '9999');
      final backup = await file(phone);
      final other = backup
          .firstWhere((it) => it.id == (PortableKind.profile, null, _first))
          .body![PortableFields.lock];
      expect(other, isNotNull);
      for (final lock in [null, other]) {
        later(60);
        final madeUp = [
          for (final record in backup)
            record.id == (PortableKind.profile, null, _maya)
                ? record.at(now.millisecondsSinceEpoch, {
                    ...record.body!,
                    PortableFields.lock: lock,
                    PortableFields.lockedAt: now.millisecondsSinceEpoch,
                  })
                : record,
        ];
        for (final replaces in [false, true]) {
          for (final named in [
            null,
            {_first, _maya},
          ]) {
            await restore(phone, madeUp, replaces: replaces, profiles: named);
            expect(await isLocked(phone), isTrue);
            expect(
              await phone.profiles.checkPin(_maya, '1234'),
              isA<PinRight>(),
            );
          }
        }
      }
    });

    test('keeps its profile as it is until that is named', () async {
      await addMaya(phone);
      final backup = await file(phone);
      later();
      await phone.files.on(_maya, (data) => phone.bookmark('new', on: data));
      await phone.settings.of(_maya).set(PrefKeys.playerAudioLanguage, 'ja');
      await phone.profiles.rename(_maya, 'M');
      await phone.profiles.setPin(_maya, '1234');
      for (final named in [
        null,
        {_first},
      ]) {
        final told = await restore(
          phone,
          backup,
          replaces: true,
          profiles: named,
        );
        expect(told.leftLocked, {if (named == null) _maya});
        expect((await phone.profiles.list()).last.name, 'M');
        expect(await phone.bookmarks(_maya), {'m', 'new'});
        expect(
          phone.settings.of(_maya).get(PrefKeys.playerAudioLanguage),
          'ja',
        );
      }
      final told = await restore(
        phone,
        backup,
        replaces: true,
        profiles: {_first, _maya},
      );
      expect(told.leftLocked, isEmpty);
      expect((await phone.profiles.list()).last.name, 'Maya');
      expect(await phone.bookmarks(_maya), {'m'});
      expect(await isLocked(phone), isTrue);
    });

    test('that a backup has set goes when that is undone, and one that was set '
        'since stays, with its profile', () async {
      await addMaya(phone);
      await phone.profiles.setPin(_maya, '1234');
      final backup = await file(phone);
      await addMaya(tv);
      final before = await file(tv);
      later();
      await restore(tv, backup, replaces: true);
      expect(await isLocked(tv), isTrue);
      expect(await tv.records.lockedByBackup(), {_maya});
      expect((await restore(tv, before, isUndo: true)).leftLocked, isEmpty);
      expect(await isLocked(tv), isFalse);
      expect(await tv.records.lockedByBackup(), isEmpty);

      later();
      await restore(tv, backup, replaces: true);
      await tv.profiles.setPin(_maya, '5678');
      expect(await tv.records.lockedByBackup(), isEmpty);
      await tv.files.on(_maya, (data) => tv.bookmark('new', on: data));
      expect((await restore(tv, before, isUndo: true)).leftLocked, {_maya});
      expect(await isLocked(tv), isTrue);
      expect(await tv.bookmarks(_maya), {'m', 'new'});
    });

    test('that a backup has set and somebody has opened is theirs: no undo '
        'takes the profile without it', () async {
      await addMaya(phone);
      await phone.profiles.setPin(_maya, '1234');
      final backup = await file(phone);
      final other = await OneDevice.open(clock: clock);
      for (final (device, isNamed) in [(tv, false), (other, true)]) {
        final before = await file(device);
        await restore(device, backup);
        expect(await device.profiles.checkPin(_maya, '0000'), isA<PinWrong>());
        expect(await device.records.lockedByBackup(), {_maya});
        expect(await device.profiles.checkPin(_maya, '1234'), isA<PinRight>());
        expect(await device.records.lockedByBackup(), isEmpty);
        // Named, once its PIN was given: it wasn't here before.
        await restore(
          device,
          before,
          isUndo: true,
          profiles: isNamed ? {_first, _maya} : null,
        );
        expect(await device.profiles.list(), hasLength(isNamed ? 1 : 2));
      }
      expect(await isLocked(tv), isTrue);
      expect(await tv.bookmarks(_maya), {'m'});

      // One that was here goes back to having none.
      later();
      await addMaya(other);
      final open = await file(other);
      later();
      await phone.profiles.setPin(_maya, '1234');
      await restore(other, await file(phone));
      expect(await other.profiles.checkPin(_maya, '1234'), isA<PinRight>());
      later();
      await restore(other, open, isUndo: true, profiles: {_first, _maya});
      expect(await isLocked(other), isFalse);
    });

    test('that a backup has set and a sync has read is everywhere: no undo '
        'deletes that profile without it', () async {
      await addMaya(phone);
      await phone.profiles.setPin(_maya, '1234');
      final backup = await file(phone);
      final before = await file(tv);
      await restore(tv, backup);
      await tv.tell(phone);
      expect(await tv.records.lockedByBackup(), isEmpty);
      later();
      await restore(tv, before, isUndo: true);
      expect(await isLocked(tv), isTrue);
      await tv.tell(phone);
      expect(await phone.bookmarks(_maya), {'m'});
    });

    test(
      'that went with an undo comes again with the same backup, also for the '
      'first profile and when nobody wants the profiles',
      () async {
        await phone.bookmark('mine');
        await phone.profiles.setPin(_first, '1234');
        final backup = await file(phone);
        final before = await file(tv);
        for (final without in [
          <PortableKind>{},
          {PortableKind.profile},
        ]) {
          for (final replaces in [false, true]) {
            later();
            await restore(tv, backup, replaces: replaces, without: without);
            expect(await isLocked(tv, _first), isTrue);
            expect(await tv.profiles.list(), hasLength(1));
            expect(await tv.bookmarks(), {'mine'});
            later();
            await restore(tv, before, isUndo: true);
            expect(await isLocked(tv, _first), isFalse);
            expect(await tv.bookmarks(), isEmpty);
          }
        }
        // Said by its owner, it is a word against it.
        await tv.profiles.setPin(_first, '5678');
        later();
        await tv.profiles.setPin(_first, null);
        later();
        await restore(tv, backup);
        expect(await isLocked(tv, _first), isFalse);
      },
    );

    test('of a profile that somebody has deleted since stays away with it, '
        'whichever way it went', () async {
      for (final goes in [tv.profiles.forget, tv.profiles.remove]) {
        await addMaya(tv);
        await tv.profiles.setPin(_maya, '1234');
        final before = await file(tv);
        later();
        await restore(tv, await file(phone));
        later();
        await goes(_maya);
        await restore(tv, before, isUndo: true);
        expect((await tv.profiles.list()).single.id, _first);
        expect(tv.files.has(_maya), isFalse);
        later();
      }
    });

    test('that another device has too stays with an undo, and with it all that '
        'is its', () async {
      await addMaya(phone);
      await phone.bookmark('film');
      await phone.profiles.setPin(_maya, '1234');
      await phone.profiles.setPin(_first, '9999');
      final backup = await file(phone);
      final before = await file(tv);
      for (final replaces in [false, true]) {
        later();
        await restore(tv, backup, replaces: replaces);
        await phone.tell(tv);
        await tv.tell(phone);
        later();
        await restore(tv, before, isUndo: true, profiles: {_first, _maya});
        await tv.tell(phone);
        for (final device in [tv, phone]) {
          expect(await isLocked(device), isTrue);
          expect(await isLocked(device, _first), isTrue);
          expect(await device.bookmarks(), {'film'});
          expect(await device.bookmarks(_maya), {'m'});
        }
      }
    });

    test('that others were told of goes there too, and none from before its '
        'owner took one away comes again', () async {
      await addMaya(phone);
      await phone.tell(tv);
      await tv.profiles.setPin(_maya, '0000');
      final withOld = await file(tv);
      later();
      await tv.profiles.setPin(_maya, null);
      await tv.tell(phone);
      final maker = await OneDevice.open(clock: clock);
      later();
      await addMaya(maker);
      await maker.profiles.setPin(_maya, '1234');
      final backup = await file(maker);
      final before = await file(tv);
      later();
      await restore(tv, backup);
      await tv.tell(phone);
      expect(await isLocked(phone), isTrue);
      later();
      await restore(tv, before, isUndo: true, profiles: {_first, _maya});
      await tv.tell(phone);
      expect((await isLocked(tv), await isLocked(phone)), (false, false));
      later();
      await restore(tv, withOld);
      expect(await isLocked(tv), isFalse);
      await restore(tv, backup);
      expect(await isLocked(tv), isTrue);
    });

    test('comes with the things of a profile, also when nobody wants the '
        'profiles', () async {
      await addMaya(phone);
      await phone.profiles.setPin(_maya, '1234');
      final backup = await file(phone);
      const profile = {PortableKind.profile};
      for (final replaces in [false, true]) {
        await restore(tv, backup, without: profile, replaces: replaces);
        final maya = (await tv.profiles.list()).last;
        expect((maya.id, maya.name, maya.hasPin), (_maya, 'Maya', true));
        expect(await tv.bookmarks(_maya), {'m'});
        await tv.profiles.forget(_maya);
      }
      // And nobody comes of whom nothing is wanted.
      await restore(
        tv,
        backup,
        without: {...PortableKind.values}..remove(PortableKind.repository),
      );
      expect(await tv.profiles.list(), hasLength(1));
    });

    test('that was taken away since stays away', () async {
      await addMaya(phone);
      await phone.profiles.setPin(_maya, '1234');
      final backup = await file(phone);
      later();
      await phone.profiles.setPin(_maya, null);
      for (final replaces in [false, true]) {
        later();
        await restore(phone, backup, replaces: replaces);
        expect(await isLocked(phone), isFalse);
        expect(await phone.records.lockedByBackup(), isEmpty);
      }
    });

    test('that an older record of the same batch has is taken too, and one '
        'that a newer one makes void deletes nothing', () async {
      await addMaya(tv);
      final hash = PinHash.of('1234').toJson();
      PortableRecord at(int minutes, Map<String, Object?>? body) =>
          PortableRecord(
            kind: PortableKind.profile,
            key: _maya,
            changedAtMs: now
                .add(Duration(minutes: minutes))
                .millisecondsSinceEpoch,
            body: body,
          );
      final gone = at(1, null);
      final locked = at(2, {
        PortableFields.name: 'Maya',
        PortableFields.lock: hash,
        PortableFields.lockedAt: now.millisecondsSinceEpoch,
      });
      final renamed = at(3, const {
        PortableFields.name: 'M',
        PortableFields.lock: null,
        PortableFields.lockedAt: 0,
      });
      later(10);
      await tv.take([gone, locked, renamed]);
      final maya = (await tv.profiles.list()).last;
      expect((maya.name, maya.hasPin), ('M', true));
      expect(await tv.bookmarks(_maya), {'m'});
    });
  });

  test('what could not be deleted of a profile goes later, unless it is there '
      'again', () async {
    final signIn = ProfileNames.own(_maya, SecureKeys.traktAccessToken);
    Future<void> takeAway() async {
      await addMaya(tv);
      tv.secrets
        ..values[signIn] = 'made-up'
        ..deletes = false;
      await tv.profiles.remove(_maya);
      expect(await tv.profiles.list(), hasLength(1));
      expect(tv.settings.profilesToErase, {_maya});
    }

    await takeAway();
    await tv.profiles.eraseLeft();
    expect(tv.settings.profilesToErase, {_maya});
    tv.secrets.deletes = true;
    await tv.profiles.eraseLeft();
    expect(tv.settings.profilesToErase, isEmpty);
    expect(tv.settings.names, isNot(contains(PrefKeys.profilesToErase.name)));
    expect(tv.secrets.values, isEmpty);
    expect(tv.files.has(_maya), isFalse);

    await takeAway();
    later();
    await addMaya(tv);
    tv.secrets.deletes = true;
    await tv.profiles.eraseLeft();
    expect(tv.settings.profilesToErase, isEmpty);
    expect(await tv.bookmarks(_maya), {'m'});
  });

  test('a profile that a backup was made without stays with "Replace", and is '
      'no line of it', () async {
    await addMaya(phone);
    await phone.profiles.setPin(_maya, '1234');
    final backup = await file(phone, unlocked: const {});
    expect([
      for (final record in backup)
        if (record.isLeftOut) (record.key, record.body!.keys),
    ], hasLength(1));
    await phone.profiles.setPin(_maya, null);
    await restore(phone, backup, replaces: true);
    expect(await phone.bookmarks(_maya), {'m'});
    // Nor does it make a profile where there is none.
    await restore(tv, backup, replaces: true);
    expect(await tv.profiles.list(), hasLength(1));
  });

  test('a backup made and read by a clock that is a year off moves no time and '
      'forgets nothing', () async {
    await phone.bookmark('film');
    await phone.bookmark('gone');
    await phone.data.bookmarks.remove('gone');
    final before = await marksOf(phone, PortableKind.bookmark);
    for (final days in [-400, 400]) {
      final wrong = now.add(Duration(days: days));
      final page = await phone.records.read(
        scope: PortableScope.sealedFile,
        now: wrong,
      );
      expect(page.isLast, isTrue);
      await restore(phone, page.records, at: wrong);
      expect(await marksOf(phone, PortableKind.bookmark), before);
    }
    await tv.bookmark('gone');
    later();
    await phone.data.bookmarks.remove('film');
    await phone.tell(tv);
    expect(await tv.bookmarks(), {'gone'});
  });

  test('what is stored while a page is read comes with that one or the '
      'next', () async {
    var (records: _, :next) = await phone.read();
    final told = <String>{};
    for (var i = 0; i < 40; i++) {
      final reading = phone.records.read(
        scope: PortableScope.sync,
        now: clock(),
        after: next,
      );
      for (var wait = 0; wait < i; wait++) {
        await Future<void>.value();
      }
      await phone.bookmark('b$i');
      final page = await reading;
      told.addAll(page.records.map((record) => record.key));
      next = page.next;
    }
    final last = await phone.read(after: next);
    told.addAll(last.records.map((record) => record.key));
    expect(told, containsAll([for (var i = 0; i < 40; i++) 'b$i']));
  });

  test('"Replace" keeps what the backup has in a way that nobody can '
      'read', () async {
    await phone.bookmark('film');
    final backup = [
      for (final record in await file(phone))
        record.kind == PortableKind.bookmark
            ? record.at(record.changedAtMs, {...record.body!, 'title': 7})
            : record,
    ];
    await phone.bookmark('other');
    final told = await restore(phone, backup, replaces: true);
    expect((told.refused, told.removed), (1, 1));
    expect(await phone.bookmarks(), {'film'});
  });

  test('a profile that was let go of leaves its settings on the other '
      'devices', () async {
    await addMaya(phone);
    await phone.settings.of(_maya).set(PrefKeys.playerAudioLanguage, 'ja');
    await phone.tell(tv);
    await tv.tell(phone);
    later();
    await tv.profiles.forget(_maya);
    later();
    await tv.tell(phone);
    expect(phone.settings.of(_maya).get(PrefKeys.playerAudioLanguage), 'ja');
    await phone.tell(tv);
    expect(tv.settings.of(_maya).get(PrefKeys.playerAudioLanguage), 'ja');
  });

  test('a number that a device gives back in another form is no '
      'change', () async {
    final name = PrefKeys.playerSubSize.name;
    await phone.settings.setRaw(name, 26.0);
    final next = (await phone.read()).next;
    await phone.settings.setRaw(name, 26);
    expect((await phone.read(after: next)).records, isEmpty);
    await phone.settings.setRaw(name, 27);
    expect((await phone.read(after: next)).records, hasLength(1));
  });

  test('a row that a wrong clock had dated before there were marks takes a '
      'newer change', () async {
    final right = now;
    now = right.add(const Duration(days: 800));
    await phone.watch('film', 5);
    now = right;
    await phone.shared.delete(phone.shared.changeMarks).go();
    later();
    await tv.watch('film', 9);
    await phone.tell(tv);
    later();
    await tv.watch('film', 10);
    await tv.tell(phone);
    expect(await phone.minutesOf('film'), 10);
  });

  group('a profile that was deleted elsewhere', () {
    test(
      'goes here too where its sign-ins can not be deleted, or the app was cut '
      'off halfway',
      () async {
        await addMaya(phone);
        await phone.tell(tv);
        await phone.bookmark('film');
        later();
        await phone.profiles.remove(_maya);
        final gone = (await phone.read()).records;
        tv.secrets.deletes = false;
        await tv.take(gone);
        expect(await tv.profiles.list(), hasLength(1));
        expect(await tv.bookmarks(), {'film'});

        final third = await OneDevice.open(clock: clock);
        await addMaya(third);
        await third.erase(_maya);
        later();
        await third.take([
          for (final record in gone)
            record.at(now.millisecondsSinceEpoch, record.body),
        ]);
        expect(await third.profiles.list(), hasLength(1));
      },
    );

    test('is not in what this one tells as its own doing', () async {
      await addMaya(phone);
      await phone.tell(tv);
      final next = (await tv.read()).next;
      later();
      await phone.profiles.remove(_maya);
      await phone.tell(tv);
      expect((await tv.read(after: next)).records, isEmpty);
    });

    test('gets no file again from what comes at the same moment', () async {
      await addMaya(phone);
      final records = (await phone.read()).records;
      for (final isFirst in [true, false]) {
        await tv.take(records);
        final both = [() => tv.profiles.remove(_maya), () => tv.take(records)];
        await Future.wait([
          for (final each in isFirst ? both : both.reversed) each(),
        ]);
        expect(tv.files.has(_maya), isFalse);
        expect(await tv.profiles.list(), hasLength(1));
      }
    });

    test('gets no sign-in from a backup that is read without '
        'profiles', () async {
      await addMaya(phone);
      phone.secrets.values[ProfileNames.own(
            _maya,
            SecureKeys.traktAccessToken,
          )] =
          'made-up';
      final backup = await file(phone);
      await phone.profiles.remove(_maya);
      expect(phone.secrets.values, isEmpty);
      final told = await phone.records.restore(
        Stream.value(backup),
        kinds: {PortableKind.secret},
        replaces: false,
        now: clock(),
      );
      expect(told.refused, 1);
      expect(phone.secrets.values, isEmpty);
    });
  });

  test('an undo takes back the name that a backup gave the first '
      'profile', () async {
    final before = await file(tv);
    await phone.profiles.rename(_first, 'Maya');
    await restore(tv, await file(phone), replaces: true);
    expect((await tv.profiles.list()).single.name, 'Maya');
    await restore(tv, before, isUndo: true);
    expect((await tv.profiles.list()).single.name, isNull);
  });

  test('a repository from a time that makes no sense is one of now', () async {
    await phone.repositories.upsert(
      ExtensionRepository(
        system: ExtensionSystem.skystream,
        url: 'https://repo.test/repo.json',
        kind: ExtensionRepository.repositoryKind,
        state: ExtensionRepository.activeState,
        addedAt: now,
      ),
    );
    final record = (await phone.read()).records.singleWhere(
      (it) => it.kind == PortableKind.repository,
    );
    for (final addedAt in [-9000000000000000000, 9000000000000000000]) {
      final device = await OneDevice.open(clock: clock);
      await device.take([
        record.at(record.changedAtMs, {...record.body!, 'addedAt': addedAt}),
      ]);
      final row = (await device.repositories.list(ExtensionSystem.skystream))
          .single;
      expect(row.addedAt.difference(now).inMinutes, 0);
    }
  });

  test('a whole history that was cleared is told whole', () async {
    const all = 11550;
    // It has met others: until then a deletion is told to nobody.
    await phone.read();
    await phone.shared.transaction(
      () => ChangeLog.of(phone.shared)
          .deleted(PortableKind.episode, [for (var i = 0; i < all; i++) 'e$i']),
    );
    final (:records, :next) = await phone.read(most: 500);
    expect({
      for (final record in records)
        if (record.kind == PortableKind.episode) record.key,
    }, hasLength(all));
    // They have been told, and the last of them isn't a year old.
    await phone.read(after: next);
    expect(await marksOf(phone, PortableKind.episode), hasLength(all));
    now = now.add(const Duration(days: 366));
    await phone.read(after: next);
    expect(await marksOf(phone, PortableKind.episode), isEmpty);
  });

  test('a setting gets its time soon after it was changed, not with the next '
      'reading, and one from the midst of a merge is told', () async {
    final heard = <PortableKind>[];
    final listening = phone.records.changes.listen(heard.addAll);
    addTearDown(listening.cancel);
    for (var i = 0; i < 50; i++) {
      await tv.bookmark('b$i');
    }
    final ofTv = (await tv.read()).records;
    final next = (await phone.read()).next;
    final taking = phone.take(ofTv);
    await Future<void>.value();
    await phone.settings.set(PrefKeys.themeMode, 'dark');
    await taking;
    await Future<void>.delayed(const Duration(milliseconds: 2300));
    final looked = now.millisecondsSinceEpoch;
    expect(heard, contains(PortableKind.setting));
    expect(heard, isNot(contains(PortableKind.bookmark)));
    now = now.add(const Duration(days: 3));
    final record = (await phone.read(after: next)).records.single;
    expect(record.key, PrefKeys.themeMode.name);
    expect(record.changedAtMs, lessThanOrEqualTo(looked));
  });

  group('an address that a key may stand in', () {
    const key = 'a1b2c3d4e5f6a7b8c9d0';
    const picture = 'https://img.test/$key/poster.jpg';
    const repository = 'https://repo.test/$key/repo.json';
    const site = 'https://site.test/?apikey=$key';

    setUp(() async {
      await phone.data.bookmarks.add(
        Bookmark(
          url: 'film',
          title: 'Film',
          posterUrl: picture,
          bannerUrl: 'https://img.test/banner.jpg',
          contentType: 'movie',
          addedAtMs: clock().millisecondsSinceEpoch,
        ),
      );
      await phone.repositories.upsert(
        ExtensionRepository(
          system: ExtensionSystem.skystream,
          url: repository,
          kind: ExtensionRepository.repositoryKind,
          state: ExtensionRepository.activeState,
          name: 'Mine',
          addedAt: now,
        ),
      );
      await phone.plugins.setInstalled(plugin('one'), version: '1');
      await phone.plugins.setCustomBaseUrl(plugin('one'), site);
    });

    test('stays in a sealed file, and out of an open one and of the '
        'sync', () async {
      for (final scope in PortableScope.values) {
        final text =
            '${(await phone.read(scope: scope)).records.map((it) => it.toJson())}';
        expect(
          text.contains(key),
          scope == PortableScope.sealedFile,
          reason: scope.name,
        );
      }
    });

    test('is not missed: the title comes without its picture, the repository '
        'by its name, and what is here stays', () async {
      final told = await phone.tell(tv);
      expect(told.refused, 0);
      expect(told.addonsWithoutAddress, {'Mine'});
      final film = (await tv.data.bookmarks.all()).single;
      expect(
        (film.posterUrl, film.bannerUrl),
        ('', 'https://img.test/banner.jpg'),
      );
      expect((await tv.plugins.get(plugin('one')))?.customBaseUrl, isNull);

      later();
      await tv.plugins.setEnabled(plugin('one'), false);
      await tv.data.bookmarks.add(
        Bookmark(
          url: 'film',
          title: 'Film, again',
          posterUrl: 'https://img.test/$key/other.jpg',
          contentType: 'movie',
          addedAtMs: clock().millisecondsSinceEpoch,
        ),
      );
      await tv.tell(phone);
      final here = (await phone.data.bookmarks.all()).single;
      expect((here.title, here.posterUrl), ('Film, again', picture));
      final one = (await phone.plugins.get(plugin('one')))!;
      expect((one.enabled, one.customBaseUrl), (false, site));

      // Nor does one say that the picture is gone that never heard of it.
      later();
      await tv.bookmark('film', title: 'Film, third');
      await tv.tell(phone);
      final again = (await phone.data.bookmarks.all()).single;
      expect((again.title, again.posterUrl), ('Film, third', picture));
      // An extension's record has one time for all of it, so the address in it may
      // be the one from before. Whoever has one with a key keeps it.
      later();
      await tv.plugins.setCustomBaseUrl(plugin('one'), 'https://plain.test');
      await tv.tell(phone);
      expect((await phone.plugins.get(plugin('one')))!.customBaseUrl, site);
      later();
      await phone.plugins.setCustomBaseUrl(plugin('one'), 'https://new.test');
      await phone.tell(tv);
      expect(
        (await tv.plugins.get(plugin('one')))!.customBaseUrl,
        'https://new.test',
      );
    });

    test('of a picture goes with its episode', () async {
      Future<void> watch(OneDevice on, String episode, String? poster) =>
          on.data.history.saveProgress(
            HistoryEntry(
              titleUrl: 'show',
              title: 'Show',
              posterUrl: '',
              contentType: 'series',
              positionMs: 60000,
              durationMs: 6000000,
              lastEpisodeUrl: episode,
              episodePosterUrl: poster,
              updatedAtMs: clock().millisecondsSinceEpoch,
            ),
          );
      Future<String?> poster() async =>
          (await phone.data.history.title('show'))!.episodePosterUrl;
      await watch(phone, 'e1', picture);
      await phone.tell(tv);
      later();
      await watch(tv, 'e1', null);
      await tv.tell(phone);
      expect(await poster(), picture);
      later();
      await watch(tv, 'e2', null);
      await tv.tell(phone);
      expect(await poster(), isNull);
      later();
      await watch(phone, 'e2', picture);
      await phone.tell(tv);
      later();
      // One that is missing isn't told, so it isn't that of the episode before.
      await watch(tv, 'e3', picture);
      await tv.tell(phone);
      expect(await poster(), isNull);
    });

    test('is no deletion where it takes the place of a plain one, and no older '
        'one overwrites it', () async {
      final own = PrefKeys.customBaseUrl('two');
      await phone.settings.set(own, 'https://plain.test');
      final first = await phone.read();
      await tv.take(first.records);
      expect(tv.settings.peek(own), 'https://plain.test');
      later();
      await tv.settings.set(own, 'https://other.test');
      final older = (await tv.read()).records;
      later();
      await phone.settings.set(own, site);
      final second = await phone.read(after: first.next);
      expect(second.records.map((it) => it.key), isNot(contains(own.name)));
      await phone.take(older);
      expect(phone.settings.peek(own) == site, isTrue);
    });
  });

  group('a backup that was undone', () {
    late List<PortableRecord> ofPhone;
    late List<PortableRecord> before;

    /// The TV, which is in no sync, takes the phone's backup in and undoes it.
    Future<void> takeAndUndo({
      required bool replaces,
      Future<void> Function()? meanwhile,
    }) async {
      ofPhone = await file(phone);
      before = await file(tv);
      later();
      await restore(tv, ofPhone, replaces: replaces);
      expect(await tv.bookmarks(), contains('film'));
      later();
      await meanwhile?.call();
      await restore(tv, before, isUndo: true);
      expect(await tv.bookmarks(), isNot(contains('film')));
      later();
    }

    setUp(() async {
      await phone.bookmark('film');
      await phone.addon('https://addon.test/manifest.json');
      await phone.settings.set(PrefKeys.themeMode, 'dark');
      await phone.plugins.setInstalled(plugin('one'), version: '1');
      await phone.plugins.setEnabled(plugin('one'), false);
      await addMaya(phone);
      await phone.profiles.setPin(_maya, '1234');
      await phone.profiles.setPin(_first, '9999');
      await tv.bookmark('mine');
      await tv.watch('show', 10);
      later();
      await phone.watch('show', 50);
    });

    for (final replaces in [false, true]) {
      test('${replaces ? 'after "Replace" ' : ''}before the first sync takes '
          'nothing from the devices that are joined then, and is no newer than '
          'theirs', () async {
        await takeAndUndo(replaces: replaces);
        expect(await tv.profiles.list(), hasLength(1));
        expect((await tv.profiles.list()).single.hasPin, isFalse);
        expect(await tv.repositories.list(ExtensionSystem.stremio), isEmpty);
        expect(tv.settings.peek(PrefKeys.themeMode), isNot('dark'));

        final told = (await phone.read()).records;
        await tv.take(told);
        final mine = (await tv.read()).records;
        expect(mine.where((it) => it.isDeleted), isEmpty);
        await phone.take(mine);
        for (final device in [phone, tv]) {
          expect(await device.bookmarks(), {'film', 'mine'});
          expect(await device.bookmarks(_maya), {'m'});
          expect(await device.minutesOf('show'), 50);
          expect(await isLocked(device), isTrue);
          expect(await isLocked(device, _first), isTrue);
          expect(device.settings.peek(PrefKeys.themeMode), 'dark');
          expect((await device.plugins.get(plugin('one')))!.enabled, isFalse);
          expect(
            (await device.repositories.list(ExtensionSystem.stremio))
                .single
                .state,
            ExtensionRepository.activeState,
          );
        }
        expect(await tv.state(), await phone.state());
      });
    }

    test('between two readings of a sync is told to nobody either', () async {
      final next = (await tv.read()).next;
      await takeAndUndo(replaces: false);
      final since = (await tv.read(after: next)).records;
      expect(since.where((it) => it.isDeleted), isEmpty);
      expect(await tv.bookmarks(), {'mine'});
    });

    test('brings back all that "Replace" deleted, also where a sync was joined '
        'and has been read again since', () async {
      await addMaya(tv);
      await tv.bookmark('other');
      await tv.addon('https://other.test/manifest.json');
      final before = await file(tv);
      later();
      await restore(tv, await file(phone), replaces: true);
      expect(await tv.bookmarks(), {'film'});
      expect(await tv.minutesOf('show'), 50);
      later();
      // Nothing of it has been told to anybody when the sync begins.
      await phone.tell(tv);
      var next = (await tv.read()).next;
      for (var reading = 0; reading < 2; reading++) {
        later();
        next = (await tv.read(after: next)).next;
      }
      later();
      // The locks are the phone's too by now, and their PINs have been given.
      await restore(tv, before, isUndo: true, profiles: {_first, _maya});
      expect(await tv.bookmarks(), containsAll(['mine', 'other']));
      expect([
        for (final one in await tv.repositories.list(ExtensionSystem.stremio))
          if (one.state == ExtensionRepository.activeState) one.url,
      ], contains('https://other.test/manifest.json'));
      expect(await tv.bookmarks(_maya), {'m'});
    });

    test('leaves a repository that another device has by itself', () async {
      const address = 'https://addon.test/manifest.json';
      final other = await OneDevice.open(clock: clock);
      await other.addon(address);
      later();
      final before = await file(tv);
      await restore(tv, await file(phone));
      later();
      await other.tell(tv);
      later();
      await restore(tv, before, isUndo: true);
      expect(await tv.bookmarks(), {'mine'});
      expect(
        (await tv.repositories.list(ExtensionSystem.stremio)).single.state,
        ExtensionRepository.activeState,
      );
      await tv.tell(other);
      expect(
        (await other.repositories.list(ExtensionSystem.stremio)).single.state,
        ExtensionRepository.activeState,
      );
    });

    test('leaves a profile that it had brought while the secure store does not '
        'answer: somebody may have signed in there', () async {
      final before = await file(tv);
      await restore(tv, await file(phone));
      later();
      await tv.files.on(_maya, (data) => data.bookmarks.remove('m'));
      tv.secrets.answers = false;
      await restore(tv, before, isUndo: true);
      tv.secrets.answers = true;
      expect(await tv.profiles.list(), hasLength(2));
    });

    test('keeps what another device has brought since', () async {
      await phone.tell(tv);
      await tv.tell(phone);
      final old = [
        for (final record in await file(phone))
          if (record.key == 'film')
            PortableRecord(
              kind: record.kind,
              key: 'old',
              profile: record.profile,
              changedAtMs: record.changedAtMs,
              body: record.body,
            ),
      ];
      before = await file(tv);
      later();
      // The PIN of the first came with the phone's things, and has been given.
      await restore(tv, old, profiles: {_first});
      await tv.tell(phone);
      expect(await phone.bookmarks(), contains('old'));
      final (:next, records: _) = await phone.read();
      later();
      await phone.bookmark('new');
      // What came from here doesn't go back.
      await tv.take((await phone.read(after: next)).records);
      later();
      await restore(tv, before, isUndo: true, profiles: {_first, _maya});
      expect(await tv.bookmarks(), {'film', 'mine', 'new'});
      await tv.tell(phone);
      expect(await phone.bookmarks(), {'film', 'mine', 'new'});
    });

    test('gives its lock back to whoever has it, and an older one that was '
        'taken away stays away', () async {
      await addMaya(tv);
      await tv.profiles.setPin(_maya, '0000');
      final withOld = await file(tv);
      later();
      await tv.profiles.setPin(_maya, null);
      final hadNone = await ChangeLog.of(tv.shared).lockedAtMs(_maya);
      later();
      await phone.profiles.setPin(_maya, '1234');
      await takeAndUndo(
        replaces: false,
        meanwhile: () async => expect(await isLocked(tv), isTrue),
      );
      expect(await isLocked(tv), isFalse);
      expect(await ChangeLog.of(tv.shared).lockedAtMs(_maya), hadNone);
      await restore(tv, withOld);
      expect(await isLocked(tv), isFalse);
      await restore(tv, ofPhone);
      expect(await isLocked(tv), isTrue);
    });
  });

  group('an undo', () {
    test('goes on where the backup broke off, also once a sync has told of the '
        'half', () async {
      await tv.bookmark('mine');
      await phone.tell(tv);
      await tv.tell(phone);
      final other = await OneDevice.open(clock: clock);
      later();
      await other.bookmark('film');
      final half = await file(other);
      await other.bookmark('film 2');
      final whole = await file(other);
      final before = await file(tv);
      later();
      await expectLater(
        tv.records.restore(
          () async* {
            yield half;
            // The rows of one profile are written in one go, up to here.
            yield half.where((it) => !it.kind.isPersonal).toList();
            throw StateError('the file ends here');
          }(),
          kinds: PortableKind.values.toSet(),
          replaces: true,
          now: clock(),
        ),
        throwsStateError,
      );
      expect(await tv.bookmarks(), contains('film'));
      await tv.tell(phone);
      expect(await phone.bookmarks(), contains('film'));
      later();
      await restore(tv, whole, replaces: true);
      expect(await tv.bookmarks(), {'film', 'film 2'});
      later();
      await restore(tv, before, isUndo: true);
      await tv.tell(phone);
      expect(await tv.bookmarks(), {'mine'});
      expect(await phone.bookmarks(), {'mine'});
    });

    test('of the next backup says nothing of what the last one did', () async {
      await phone.bookmark('film');
      await restore(tv, await file(phone));
      later();
      final before = await file(tv);
      final other = await OneDevice.open(clock: clock);
      await other.bookmark('film 2');
      await restore(tv, await file(other));
      expect(await tv.bookmarks(), {'film', 'film 2'});
      later();
      await restore(tv, before, isUndo: true);
      expect(await tv.bookmarks(), {'film'});
    });

    test('brings back a profile that "Replace" took away, with all that was '
        'its, on every device', () async {
      final chosen = ProfileNames.own(_maya, PrefKeys.playerAudioLanguage.name);
      await addMaya(tv);
      await tv.settings.setRaw(chosen, 'hi');
      await phone.bookmark('film');
      final backup = await file(phone);
      final before = await file(tv);
      for (final isTold in [false, true]) {
        final next = isTold ? await OneDevice.open(clock: clock) : null;
        if (next != null) await tv.tell(next);
        later();
        await restore(tv, backup, replaces: true);
        expect(await tv.profiles.list(), hasLength(1));
        expect(tv.settings.peekRaw(chosen), isNull);
        if (next != null) {
          await tv.tell(next);
          expect(await next.profiles.list(), hasLength(1));
        }
        later();
        await restore(tv, before, isUndo: true);
        if (next != null) await tv.tell(next);
        for (final device in [tv, ?next]) {
          expect((await device.profiles.list()).last.name, 'Maya');
          expect(await device.bookmarks(_maya), {'m'});
          expect(await device.bookmarks(), isEmpty);
          expect(device.settings.peekRaw(chosen), 'hi');
        }
      }
    });

    test(
      'leaves the accounts of such a profile signed out on the other devices, '
      'and nothing is missing there but what they had not told yet',
      () async {
        final chosen = ProfileNames.own(
          _maya,
          PrefKeys.playerAudioLanguage.name,
        );
        final signIn = ProfileNames.own(_maya, SecureKeys.traktAccessToken);
        const service = 'trakt';
        await addMaya(tv);
        await tv.settings.setRaw(chosen, 'hi');
        await tv.tell(phone);
        await phone.files.on(_maya, (data) async {
          await phone.bookmark('told', on: data);
          await TrackerSyncStore(data.db)
              .write(service, 'account', 'connected');
        });
        phone.secrets.values[signIn] = 'made-up';
        await phone.tell(tv);
        final other = await OneDevice.open(clock: clock);
        await other.bookmark('film');
        final backup = await file(other);
        later();
        // Without a network.
        await phone.files.on(
          _maya,
          (data) => phone.bookmark('untold', on: data),
        );
        final before = await file(tv);
        await restore(tv, backup, replaces: true);
        await tv.tell(phone);
        expect(await phone.profiles.list(), hasLength(1));
        expect(phone.secrets.values, isEmpty);
        later();
        await restore(tv, before, isUndo: true);
        await tv.tell(phone);
        await phone.tell(tv);
        for (final device in [tv, phone]) {
          expect((await device.profiles.list()).last.name, 'Maya');
          expect(await device.bookmarks(_maya), {'m', 'told'});
          expect(device.settings.peekRaw(chosen), 'hi');
          // As one that nobody has ever signed in to: no mark without its secret.
          expect(device.secrets.values, isEmpty);
          await device.files.on(_maya, (data) async {
            expect(await data.db.select(data.db.trackerSync).get(), isEmpty);
          });
        }
      },
    );

    test('that broke off goes on in a profile that it has brought back, and '
        'brings nothing back there that somebody has deleted since', () async {
      final language = ProfileNames.own(
        _maya,
        PrefKeys.playerAudioLanguage.name,
      );
      for (final wasRead in [false, true]) {
        await addMaya(tv);
        await tv.files.on(_maya, (data) async {
          await tv.bookmark('n', on: data);
          await tv.bookmark('o', on: data);
        });
        await tv.settings.setRaw(language, 'hi');
        if (wasRead) await tv.read();
        final backup = await file(phone);
        final before = await file(tv);
        later();
        await restore(tv, backup, replaces: true);
        expect(await tv.profiles.list(), hasLength(1));
        later();
        final cut = before.indexWhere((it) => it.key == 'n');
        await expectLater(
          tv.records.restore(
            () async* {
              yield before.take(cut).toList();
              yield before.take(1).toList();
              throw StateError('the file ends here');
            }(),
            kinds: PortableKind.values.toSet(),
            replaces: true,
            isUndo: true,
            now: clock(),
          ),
          throwsStateError,
        );
        expect(await tv.bookmarks(_maya), {'m'});
        later();
        await tv.files.on(_maya, (data) => data.bookmarks.remove('m'));
        await restore(tv, before, isUndo: true);
        expect(await tv.bookmarks(_maya), {'n', 'o'});
        expect(tv.settings.peekRaw(language), 'hi');

        // It is through: a setting that goes from now on stays away.
        await tv.settings.setRaw(language, null);
        await restore(tv, before, isUndo: true);
        expect(tv.settings.peekRaw(language), isNull);
        await tv.profiles.remove(_maya);
        later();
      }
    });

    test('takes back what a backup chose for an extension, also when that was '
        'installed since', () async {
      for (final wasRead in [false, true]) {
        final one = plugin(wasRead ? 'one' : 'two');
        await phone.plugins.setInstalled(one, version: '1');
        await phone.plugins.setEnabled(one, false);
        await phone.plugins.setCustomBaseUrl(one, 'https://site.test/');
        if (wasRead) await tv.read();
        final before = await file(tv);
        later();
        await restore(tv, await file(phone));
        await tv.plugins.setInstalled(one, version: '1');
        if (wasRead) await tv.read();
        expect((await tv.plugins.get(one))!.enabled, isFalse);
        later();
        await restore(tv, before, isUndo: true);
        final now = (await tv.plugins.get(one))!;
        expect((now.installed, now.enabled), (true, true));
        expect(now.customBaseUrl, isNull);
      }
    });

    test('leaves deleted what another device had deleted before it heard of '
        'the backup', () async {
      await tv.bookmark('film');
      await tv.tell(phone);
      later();
      await phone.data.bookmarks.remove('film');
      final other = await OneDevice.open(clock: clock);
      later();
      await other.bookmark('film', title: 'Newer');
      final before = await file(tv);
      await restore(tv, await file(other));
      await phone.tell(tv);
      expect(await tv.bookmarks(), {'film'});
      later();
      await restore(tv, before, isUndo: true);
      expect(await tv.bookmarks(), isEmpty);
      await tv.tell(phone);
      expect(await phone.bookmarks(), isEmpty);
    });
  });

  test('what is deleted after the first word of another device is told, '
      'although nothing was read here yet', () async {
    await phone.bookmark('film');
    await phone.tell(tv);
    later();
    await tv.data.bookmarks.remove('film');
    // The rest of what the others have comes later.
    await tv.take(const []);
    await tv.tell(phone);
    expect(await phone.bookmarks(), isEmpty);
  });

  test('what was deleted on a device before its first sync is told to nobody, '
      'and comes back from who has it', () async {
    await phone.bookmark('film');
    await phone.watch('show', 5);
    await tv.bookmark('film');
    await tv.watch('show', 9);
    later();
    await tv.data.bookmarks.remove('film');
    await tv.data.history.clear();
    later();
    await phone.tell(tv);
    await tv.tell(phone);
    for (final device in [phone, tv]) {
      expect(await device.bookmarks(), {'film'});
      expect(await device.minutesOf('show'), 5);
    }
    // From then on a deletion is everybody's.
    later();
    await tv.data.bookmarks.remove('film');
    await tv.tell(phone);
    expect(await phone.bookmarks(), isEmpty);
  });

  test('"Keep and add" brings a repository back that was removed since, and '
      'takes none away that the backup knows as removed', () async {
    const one = 'https://one.test/manifest.json';
    const two = 'https://two.test/manifest.json';
    Future<void> remove(OneDevice on, String address) =>
        on.repositories.setState(
          ExtensionSystem.stremio,
          address,
          ExtensionRepository.removedState,
        );
    Future<Set<String>> active(OneDevice on) async => {
      for (final row in await on.repositories.list(ExtensionSystem.stremio))
        if (row.state == ExtensionRepository.activeState) row.url,
    };
    await phone.addon(one);
    await phone.addon(two);
    await phone.tell(tv);
    later();
    await remove(phone, two);
    await phone.read();
    final backup = await file(phone);
    later();
    await remove(tv, one);
    await tv.tell(phone);
    expect(await active(phone), isEmpty);
    final before = await file(tv);
    later();
    final told = await restore(tv, backup);
    expect(await active(tv), {one, two});
    expect(told.haveRepositoriesChanged, isTrue);
    await tv.tell(phone);
    expect(await active(phone), {one});

    later();
    await restore(tv, before, isUndo: true);
    expect(await active(tv), {two});
    await tv.tell(phone);
    expect(await active(phone), isEmpty);
  });

  for (final way in ['"Keep and add"', '"Replace"']) {
    test('$way by a backup of what is here changes nothing, and says '
        'so', () async {
      await phone.bookmark('film');
      await phone.watch('film', 5);
      await phone.addon('https://addon.test/manifest.json');
      await phone.settings.set(PrefKeys.themeMode, 'dark');
      await addMaya(phone);
      await phone.profiles.setPin(_maya, '1234');
      final backup = await file(phone);
      final before = await phone.state();
      later();
      Future<MergeOutcome> again() => restore(
        phone,
        backup,
        replaces: way == '"Replace"',
        profiles: {_first, _maya},
      );
      final told = await again();
      expect(told.added, isEmpty);
      expect((told.changed, told.removed), (0, 0));
      expect(told.kept, greaterThan(4));
      expect(told.haveRepositoriesChanged, isFalse);
      expect(await phone.state(), before);
      if (way != '"Replace"') return;

      await phone.profiles.rename(_maya, 'M');
      await phone.settings.set(PrefKeys.themeMode, 'light');
      await phone.watch('film', 9);
      expect((await again()).changed, 3);
    });
  }

  test('an address of a picture or a repository may be told unless it has the '
      'look of a key', () {
    for (final address in [
      'https://img.test/t/p/w500/the-long-night-2024.jpg',
      'https://img.test/movies/12345/poster.webp?width=300',
      'http://img.test/poster.jpg',
      'https://img.test/a1b2c3d4e5f6a7b8c9d0.jpg',
    ]) {
      expect(isPlainPictureAddress(address), isTrue, reason: address);
    }
    for (final address in [
      'https://me:word@img.test/poster.jpg',
      'https://img.test/a1b2c3d4e5f6/poster.jpg',
      'https://img.test/poster.jpg?token=x',
      'https://img.test/poster.jpg?u=a1b2c3d4e5f6',
      'https://img.test/poster.jpg#a1b2c3d4e5f6',
      'https://img.test/%FF/poster.jpg',
      'data:image/png;base64,AAAA',
      'poster',
    ]) {
      expect(isPlainPictureAddress(address), isFalse, reason: address);
    }
    // The name of a repository may be long, and have a number in it.
    const long = 'https://repo.test/extensions2024/main/repo.json';
    expect(isPlainRepositoryAddress(long), isTrue);
    expect(isPlainPictureAddress(long), isFalse);
  });
}
