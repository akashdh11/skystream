import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_data/sky_data.dart';
import 'package:skystream/common/profiles/last_restore.dart';
import 'package:skystream/features/backup/application/backup_contents.dart';
import 'package:skystream/features/backup/application/backups.dart';

import '../../../packages/sky_data/test/support/one_device.dart';
import 'support.dart';

const _first = Profile.firstId;

/// What stands in the body of the file with [bytes], as text.
String _bodyOf(Uint8List bytes, {String? password}) =>
    utf8.decode(BackupFile.parse(bytes).open(password: password));

void main() {
  group('the parts', () {
    test('hold every kind of a file but the profiles once', () {
      for (final kind in PortableKind.values) {
        expect(
          BackupPart.values.where((part) => part.kinds.contains(kind)),
          hasLength(
            kind == PortableKind.profile || kind == PortableKind.undone ? 0 : 1,
          ),
          reason: kind.name,
        );
      }
    });

    test('bring the profiles along where one of them needs them', () {
      expect(
        BackupPart.kindsOf({BackupPart.extensions}),
        isNot(contains(PortableKind.profile)),
      );
      expect(
        BackupPart.kindsOf({BackupPart.extensions, BackupPart.bookmarks}),
        contains(PortableKind.profile),
      );
    });
  });

  group('a backup', () {
    late Household home;
    setUp(() => home = Household.full());

    Future<Uint8List> bytesOf({
      Set<String> profiles = everybody,
      String? password,
    }) async => (await home.backups().make(
      profiles: profiles,
      unlocked: const {mayaId},
      password: password,
    )).bytes;

    test('says what is in it, for the profiles that are ticked', () async {
      final contents = await home.backups().open(await bytesOf());
      expect(
        [for (final profile in contents.profiles) profile.name],
        ['Akira', 'Maya', 'Ravi'],
      );
      expect(
        contents.parts,
        BackupPart.values.toSet().difference({BackupPart.accounts}),
      );
      (int, int, int, int, int) counts(Set<String> ids) {
        final it = contents.countsWith(ids);
        return (
          it.titles,
          it.episodes,
          it.bookmarks,
          it.repositories,
          it.extensions,
        );
      }

      expect(counts(everybody), (4, 4, 3, 1, 2));
      expect(counts({_first}), (1, 1, 1, 1, 2));
      expect(counts({}), (0, 0, 0, 1, 2));
      expect((contents.unknown, contents.isShort), (0, false));
    });

    test('that is open to all says nothing that must stay hidden', () async {
      final open = _bodyOf(await bytesOf());
      for (final hidden in ['made-up', 'addon.example', 'lock', 'salt']) {
        expect(open.contains(hidden), isFalse, reason: hidden);
      }
      final bytes = await bytesOf(password: backupPassword);
      final sealed = _bodyOf(bytes, password: backupPassword);
      for (final kept in ['made-up-value', 'addon.example', 'salt']) {
        expect(sealed.contains(kept), isTrue, reason: kept);
      }
      // What can be read without the password tells nothing of anybody.
      expect(BackupFile.parse(bytes).about.keys, {
        'madeAt',
        'system',
        'version',
      });
      expect(latin1.decode(bytes), isNot(contains('Akira')));
    });

    test('has nothing of a profile that was left out', () async {
      final bytes = await bytesOf(profiles: {_first});
      final contents = await home.backups().open(bytes);
      expect([for (final it in contents.profiles) it.id], [_first]);
      final body = _bodyOf(bytes);
      expect(body, isNot(contains('Ravi')));
      expect(body, isNot(contains(raviId)));
    });

    test('has no deletions', () async {
      home.add(PortableKind.bookmark, 'film-a', null, profile: _first);
      final contents = await home.backups().open(await bytesOf());
      expect(contents.countsWith({_first}).bookmarks, 0);
      expect(
        await contents.records().expand((some) => some).toList(),
        everyElement(
          isA<PortableRecord>().having((it) => it.isDeleted, 'gone', isFalse),
        ),
      );
    });

    test('that somebody else wrote is read as far as it makes sense, once '
        'each', () async {
      PortableRecord bookmark(String name) => PortableRecord(
        kind: PortableKind.bookmark,
        key: 'film',
        profile: _first,
        changedAtMs: 5,
        body: {'name': name},
      );
      final bytes = writeBackupFile(
        about: const {'madeAt': 7, 'system': 'toaster', 'version': '<b>'},
        body: Uint8List.fromList([
          ...backupLineOf(bookmark('old')),
          ...utf8.encode('{"kind":"from later"}\nnot json\n\n'),
          0xFF,
          0x0A,
          ...backupLineOf(bookmark('new')),
        ]),
      );
      final contents = await home.backups().open(bytes);
      final about = contents.about;
      expect((about.madeAt, about.system, about.version), (null, null, null));
      expect(contents.unknown, 3);
      final records = await contents.records().expand((some) => some).toList();
      expect(records.single.body, {'name': 'new'});
    });

    test(
      'that somebody else wrote brings nothing that an open one never has',
      () async {
        PortableRecord shared(
          PortableKind kind,
          String key,
          Map<String, Object?> body,
        ) => PortableRecord(kind: kind, key: key, changedAtMs: 5, body: body);
        final bytes = writeBackupFile(
          about: const {},
          body: [
            for (final record in [
              shared(PortableKind.profile, _first, {
                PortableFields.name: 'Akira',
                PortableFields.lock: {'salt': 'theirs'},
                PortableFields.lockedAt: 5,
              }),
              shared(PortableKind.repository, 'stremio:a1', {
                PortableFields.name: 'An add-on',
                PortableFields.addonAddress: 'https://theirs.example/x',
              }),
              shared(PortableKind.setting, PrefKeys.themeMode.name, {
                'v': 'dark',
              }),
              shared(PortableKind.setting, PrefKeys.tmdbApiKey.name, {
                'v': 'x',
              }),
              shared(PortableKind.setting, 'nobody_knows_it', {'v': 1}),
              shared(PortableKind.secret, 'made-up', {'v': 'x'}),
              shared(PortableKind.extensionData, 'made-up', {'v': 'x'}),
            ])
              ...backupLineOf(record),
          ],
        );
        final contents = await home.backups().open(bytes);
        expect(contents.parts, isNot(contains(BackupPart.accounts)));
        expect(contents.unknown, 4);
        final records = await contents
            .records()
            .expand((some) => some)
            .toList();
        expect(
          {for (final record in records) record.key: record.body},
          {
            _first: {PortableFields.name: 'Akira'},
            'stremio:a1': {PortableFields.name: 'An add-on'},
            PrefKeys.themeMode.name: {'v': 'dark'},
          },
        );
      },
    );

    test('without a line that can be read is damaged', () {
      final bytes = writeBackupFile(
        about: const {},
        body: Uint8List.fromList(utf8.encode('nothing\n')),
      );
      expect(
        home.backups().open(bytes),
        throwsA(
          isA<BackupFileException>().having(
            (it) => it.fault,
            'fault',
            BackupFault.damaged,
          ),
        ),
      );
    });

    test('of more records than a device can take in is none, neither to open '
        'nor to make', () async {
      final tooLarge = throwsA(
        isA<BackupFileException>().having(
          (it) => it.fault,
          'fault',
          BackupFault.tooLarge,
        ),
      );
      final many = writeBackupFile(
        about: const {},
        body: Uint8List(kBackupMostRecords + 1)
          ..fillRange(0, kBackupMostRecords + 1, 0x0A),
      );
      await expectLater(home.backups().open(many), tooLarge);
      await expectLater(
        home
            .backups(mostRecords: 3)
            .make(profiles: everybody, unlocked: const {mayaId}),
        tooLarge,
      );
    });

    test('is named by the day', () {
      expect(home.backups().newName(), 'SkyStream backup 2026-12-28.skybackup');
    });
  });

  // From here on it goes over the app's own databases.
  group('between two devices', () {
    var now = DateTime.utc(2026, 12, 28, 12);
    DateTime clock() => now = now.add(const Duration(milliseconds: 1));

    late OneDevice phone;
    late OneDevice tv;

    setUp(() async {
      now = DateTime.utc(2026, 12, 28, 12);
      addTearDown(LastRestore.forget);
      phone = await OneDevice.open(clock: clock);
      tv = await OneDevice.open(clock: clock);
    });

    Backups of(
      OneDevice device, {
      bool isInline = true,
      PortableRecords? records,
      void Function(MergeOutcome outcome)? merged,
    }) => isInline
        ? Backups(
            records: records ?? device.records,
            profiles: device.profiles,
            secrets: device.secrets,
            system: BackupSystem.linux,
            version: () async => '3.0.0',
            now: clock,
            run: runHere,
            merged: merged,
          )
        : Backups(
            records: device.records,
            profiles: device.profiles,
            secrets: device.secrets,
            system: BackupSystem.linux,
            version: () async => '3.0.0',
            now: clock,
          );

    Future<BackupContents> backupOf(
      OneDevice device, {
      Set<String> profiles = const {_first},
      Set<String> unlocked = const {},
      String? password,
    }) async {
      final backups = of(device);
      final made = await backups.make(
        profiles: profiles,
        unlocked: unlocked,
        password: password,
      );
      return backups.open(made.bytes, password: password);
    }

    RestoreChoice all({
      Set<String> profiles = const {_first},
      Set<BackupPart>? parts,
      bool replaces = true,
    }) => RestoreChoice(
      parts: parts ?? BackupPart.values.toSet(),
      profiles: profiles,
      replaces: replaces,
    );

    /// Everything that a backup with a password would hold.
    Future<Map<String, String>> stateOf(OneDevice device) async => {
      for (final record in (await device.read(
        scope: PortableScope.sealedFile,
        unlocked: {
          for (final profile in await device.profiles.list()) profile.id,
        },
        most: 100,
      )).records)
        if (!record.isDeleted)
          '${record.id}': PortableRecord.textOf(
            {...record.body!}
              ..removeWhere((key, _) => PortableFields.own.contains(key)),
          ),
    };

    test('everything comes over, sealed, through isolates of its own, and the '
        'undo leaves what was there', () async {
      await phone.bookmark('film', title: 'फ़िल्म');
      await phone.watch('film', 5);
      final maya = await phone.profiles.make(name: 'Maya');
      await phone.files.on(maya.id, (data) => phone.bookmark('hers', on: data));
      await phone.profiles.setPin(maya.id, '4711');
      await phone.settings.set(PrefKeys.themeMode, 'dark');
      phone.secrets.values[SecureKeys.traktAccessToken] = 'made-up';
      final everyone = {_first, maya.id};

      final made = await of(
        phone,
        isInline: false,
      ).make(profiles: everyone, unlocked: {maya.id}, password: backupPassword);
      expect(made.isShort, isFalse);

      await tv.bookmark('own');
      await tv.watch('film', 9);
      final before = await stateOf(tv);
      final backups = of(tv, isInline: false);
      await expectLater(
        backups.open(made.bytes, password: 'another one'),
        throwsA(isA<BackupFileException>()),
      );
      final contents = await backups.open(made.bytes, password: backupPassword);
      final told = await backups.restore(
        contents,
        all(profiles: everyone),
        unlocked: const {},
      );
      expect(told.haveSecretsChanged, isTrue);
      expect(await tv.bookmarks(), {'film'});
      expect(await tv.minutesOf('film'), 5);
      expect(await tv.bookmarks(maya.id), {'hers'});
      expect(await stateOf(tv), await stateOf(phone));

      final last = LastRestore.last.value!;
      expect(last.leavesSecrets, isFalse);
      // She is locked here too now, by the backup: whoever has only the file and
      // its password can't give her PIN, and still gets back what was here.
      expect(await backups.lockedFor(last), isEmpty);
      // Once she has opened her profile with it, it is hers.
      expect(await tv.profiles.checkPin(maya.id, '4711'), isA<PinRight>());
      expect(
        [for (final it in await backups.lockedFor(last)) it.id],
        [maya.id],
      );
      await expectLater(
        backups.undo(last, unlocked: const {}),
        throwsA(isA<ProfileIsLocked>()),
      );
      await backups.undo(last, unlocked: {maya.id});
      expect(await stateOf(tv), before);
      expect(tv.secrets.values, isEmpty);
      expect(LastRestore.last.value, isNull);
    });

    test('"Keep and add" lets the newer one stand', () async {
      await phone.watch('film', 5);
      await phone.watch('other', 6);
      await phone.bookmark('b');
      final backup = await backupOf(phone);
      now = now.add(const Duration(hours: 1));
      await tv.watch('film', 9);
      await tv.bookmark('own');
      await of(tv).restore(backup, all(replaces: false), unlocked: const {});
      expect(await tv.minutesOf('film'), 9);
      expect(await tv.minutesOf('other'), 6);
      expect(await tv.bookmarks(), {'b', 'own'});
    });

    test(
      'what can not be read of a file, or is missing in it, is not taken for '
      'deleted',
      () async {
        await phone.bookmark('film');
        final file = BackupFile.parse(
          (await of(phone).make(profiles: {_first}, unlocked: const {})).bytes,
        );
        await tv.bookmark('own');
        final body = file.open();
        final later = utf8.encode('{"kind":"later","key":"x"}\n');
        for (final (about, lines, unknown) in [
          (file.about, [...body, ...later], 1),
          ({...file.about, 'isShort': true}, body, 0),
        ]) {
          final backups = of(tv);
          final backup = await backups.open(
            writeBackupFile(about: about, body: Uint8List.fromList(lines)),
          );
          expect((backup.unknown, backup.isWhole), (unknown, false));
          await backups.restore(backup, all(), unlocked: const {});
          expect(await tv.bookmarks(), {'film', 'own'});
          await backups.undo(LastRestore.last.value!, unlocked: const {});
          expect(await tv.bookmarks(), {'own'});
        }
      },
    );

    test('brings only the parts and the profiles that were ticked', () async {
      await phone.bookmark('film');
      await phone.watch('film', 5);
      final ravi = await phone.profiles.make(name: 'Ravi');
      await phone.files.on(ravi.id, (data) => phone.bookmark('his', on: data));
      await phone.settings.set(PrefKeys.themeMode, 'dark');
      final backup = await backupOf(phone, profiles: {_first, ravi.id});
      await tv.watch('own', 3);
      await of(
        tv,
      ).restore(backup, all(parts: {BackupPart.bookmarks}), unlocked: const {});
      expect(await tv.bookmarks(), {'film'});
      expect(await tv.minutesOf('own'), 3);
      expect(await tv.minutesOf('film'), isNull);
      expect(await tv.profiles.list(), hasLength(1));
      expect(tv.settings.get(PrefKeys.themeMode), isNot('dark'));
    });

    test('a restore that changes nothing leaves nothing to undo', () async {
      await tv.bookmark('own');
      final same = await backupOf(tv);
      await of(tv).restore(same, all(replaces: false), unlocked: const {});
      expect(await tv.bookmarks(), {'own'});
      expect(LastRestore.last.value, isNull);
    });

    test('what a restore and its undo have done is told once, and nothing of '
        'one that did not go through', () async {
      await phone.bookmark('film');
      final backup = await backupOf(phone);
      final told = <MergeOutcome>[];
      final records = _BreaksOff(tv.records, _first)..breaks = true;
      final backups = of(tv, records: records, merged: told.add);
      await expectLater(
        backups.restore(backup, all(), unlocked: const {}),
        throwsStateError,
      );
      expect(told, isEmpty);

      records.breaks = false;
      await backups.restore(backup, all(), unlocked: const {});
      expect(told.single.added[PortableKind.bookmark], 1);

      final last = LastRestore.last.value!;
      records.breaks = true;
      await expectLater(
        backups.undo(last, unlocked: const {}),
        throwsStateError,
      );
      expect(told, hasLength(1));
      records.breaks = false;
      await backups.undo(last, unlocked: const {});
      expect(told, hasLength(2));
      expect(told.last.removed, greaterThan(0));
    });

    test('nothing of a profile with a PIN is read or changed without it, '
        'whatever the page says', () async {
      await tv.bookmark('own');
      final empty = await backupOf(phone);
      await tv.profiles.setPin(_first, '1234');
      final backups = of(tv);
      final locked = throwsA(isA<ProfileIsLocked>());
      await expectLater(
        backups.make(profiles: {_first}, unlocked: const {}),
        locked,
      );
      await expectLater(
        backups.restore(empty, all(), unlocked: const {}),
        locked,
      );
      expect(await tv.bookmarks(), {'own'});
      expect(LastRestore.last.value, isNull);

      // A PIN that was set after a restore guards its undo as well.
      await tv.profiles.setPin(_first, null);
      await backups.restore(empty, all(), unlocked: const {});
      await tv.profiles.setPin(_first, '1234');
      await expectLater(
        backups.undo(LastRestore.last.value!, unlocked: const {}),
        locked,
      );
      expect(await tv.profiles.checkPin(_first, '1234'), isA<PinRight>());
    });

    test('the undo asks for a PIN that somebody has set in the place of the '
        "backup's", () async {
      await phone.bookmark('film');
      await phone.profiles.setPin(_first, '4711');
      final backup = await backupOf(
        phone,
        unlocked: {_first},
        password: backupPassword,
      );
      await tv.bookmark('own');
      final backups = of(tv);
      await backups.restore(backup, all(), unlocked: const {});
      final last = LastRestore.last.value!;
      expect(await backups.lockedFor(last), isEmpty);

      await tv.profiles.setPin(_first, '1234');
      expect([for (final it in await backups.lockedFor(last)) it.id], [_first]);
      await expectLater(
        backups.undo(last, unlocked: const {}),
        throwsA(isA<ProfileIsLocked>()),
      );
      expect(LastRestore.last.value, same(last));
      expect(await tv.bookmarks(), {'film'});
      await backups.undo(last, unlocked: {_first});
      expect(await tv.bookmarks(), {'own'});
    });

    test('a profile that a backup was made without, for want of its PIN, is in '
        'no list, and the restore is told of it', () async {
      final maya = await phone.profiles.make(name: 'Maya');
      await phone.files.on(maya.id, (data) => phone.bookmark('hers', on: data));
      await phone.profiles.setPin(maya.id, '4711');
      await phone.bookmark('film');
      for (final password in [null, backupPassword]) {
        final backup = await backupOf(phone, password: password);
        expect([for (final it in backup.profiles) it.id], [_first]);
        final hers = [
          for (final record
              in await backup.records().expand((it) => it).toList())
            if (record.key == maya.id || record.profile == maya.id) record,
        ];
        expect(hers.single.isLeftOut, isTrue);
        expect(hers.single.body, {PortableFields.leftOut: true});
      }
    });

    test('a file without a password puts no PIN on anybody', () async {
      await tv.bookmark('own');
      final crafted = await of(tv).open(
        writeBackupFile(
          about: const {},
          body: Uint8List.fromList(
            backupLineOf(
              PortableRecord(
                kind: PortableKind.profile,
                key: _first,
                changedAtMs: now
                    .add(const Duration(days: 9))
                    .millisecondsSinceEpoch,
                body: await _lockOf(phone),
              ),
            ),
          ),
        ),
      );
      for (final replaces in [false, true]) {
        await of(tv)
            .restore(crafted, all(replaces: replaces), unlocked: const {});
        expect((await tv.profiles.list()).single.hasPin, isFalse);
      }
    });

    test('a restore that broke off is tried again, with more of it, and the '
        'undo still brings back what was there before the first', () async {
      await phone.bookmark('film');
      await phone.watch('film', 5);
      final ravi = await phone.profiles.make(name: 'Ravi');
      await phone.files.on(ravi.id, (data) => phone.bookmark('his', on: data));
      final everyone = {_first, ravi.id};
      final backup = await backupOf(phone, profiles: everyone);
      await tv.bookmark('own');
      await tv.watch('film', 9);
      final before = await stateOf(tv);
      final records = _BreaksOff(tv.records, ravi.id);
      final backups = of(tv, records: records);

      Future<void> breaksOff(Future<Object?> Function() work) async {
        records.breaks = true;
        await expectLater(work(), throwsStateError);
        records.breaks = false;
        expect(LastRestore.last.value!.isUnfinished, isTrue);
      }

      await breaksOff(
        () => backups.restore(
          backup,
          all(profiles: everyone, parts: {BackupPart.bookmarks}),
          unlocked: const {},
        ),
      );
      // Half of it is there, and nothing is deleted yet: this is what must not be
      // taken for what was here.
      expect(await tv.bookmarks(), {'own', 'film'});
      expect(await tv.minutesOf('film'), 9);

      final whole = all(profiles: everyone);
      await backups.restore(backup, whole, unlocked: const {});
      expect(await tv.minutesOf('film'), 5);
      expect(await tv.bookmarks(ravi.id), {'his'});
      expect(LastRestore.last.value!.isUnfinished, isFalse);

      await breaksOff(
        () => backups.undo(LastRestore.last.value!, unlocked: const {}),
      );
      await backups.restore(backup, whole, unlocked: const {});
      await backups.undo(LastRestore.last.value!, unlocked: const {});
      expect(await stateOf(tv), before);

      // One that went through is what the next one finds.
      await backups.restore(backup, whole, unlocked: const {});
      final restored = await stateOf(tv);
      await phone.bookmark('later');
      await backups.restore(await backupOf(phone), all(), unlocked: const {});
      expect(await stateOf(tv), isNot(restored));
      await backups.undo(LastRestore.last.value!, unlocked: const {});
      expect(await stateOf(tv), restored);
    });

    test('what was taken out of the undo for good stays away, also when the '
        'restore broke off and is tried again', () async {
      final ravi = await tv.profiles.make(name: 'Ravi');
      Future<void> his(String name) =>
          tv.files.on(ravi.id, (data) => tv.bookmark(name, on: data));
      await his('forgotten');
      await tv.bookmark('own');
      final backup = await backupOf(phone);
      final records = _BreaksOff(tv.records, ravi.id)..breaks = true;
      final backups = of(tv, records: records);
      final both = all(profiles: {_first, ravi.id}, replaces: false);
      await expectLater(
        backups.restore(backup, both, unlocked: const {}),
        throwsStateError,
      );
      records.breaks = false;
      await tv.files.on(ravi.id, (data) => data.bookmarks.remove('forgotten'));
      LastRestore.leaveOut(ravi.id);
      await his('new');
      await backups.restore(backup, both, unlocked: const {});
      await backups.undo(LastRestore.last.value!, unlocked: const {});
      expect(await tv.bookmarks(), {'own'});
      expect(await tv.bookmarks(ravi.id), {'new'});
    });

    test(
      'a sign-in that somebody has made since stays with the undo, one that '
      'the app has renewed goes, and without either the old one is back',
      () async {
        const trakt = SecureKeys.traktAccessToken,
            mal = SecureKeys.malAccessToken;
        for (final (made, isMade) in [('new', true), ('gone again', false)]) {
          phone.secrets.values
            ..[trakt] = 'of the backup'
            ..[mal] = 'of the backup'
            ..[SecureKeys.playerSubdlPass] = 'of the backup';
          final backup = await backupOf(phone, password: backupPassword);
          tv.secrets.values
            ..clear()
            ..[trakt] = 'old';
          final backups = of(tv);
          await backups.restore(backup, all(), unlocked: const {});
          expect(tv.secrets.values[trakt], 'of the backup');
          tv.secrets.values
            ..[trakt] = made
            ..[mal] = 'renewed'
            ..[SecureKeys.playerSubdlPass] = 'my own';
          LastRestore.noteSignIn(trakt);
          if (!isMade) LastRestore.noteSignOut(trakt);
          LastRestore.noteSignIn(SecureKeys.playerSubdlPass);
          await backups.undo(LastRestore.last.value!, unlocked: const {});
          expect(tv.secrets.values, {
            trakt: isMade ? made : 'old',
            SecureKeys.playerSubdlPass: 'my own',
          });
        }
      },
    );

    test('a sign-in from between a restore that broke off and the next one '
        'stays with the undo, unless that has written it too', () async {
      const trakt = SecureKeys.traktAccessToken,
          mal = SecureKeys.malAccessToken;
      final ravi = await phone.profiles.make(name: 'Ravi');
      await phone.files.on(ravi.id, (data) => phone.bookmark('his', on: data));
      phone.secrets.values
        ..[trakt] = 'of the backup'
        ..[mal] = 'of the backup';
      final everyone = {_first, ravi.id};
      final backup = await backupOf(
        phone,
        profiles: everyone,
        password: backupPassword,
      );
      phone.secrets.values.remove(mal);
      final other = await backupOf(phone, password: backupPassword);
      tv.secrets.values
        ..[trakt] = 'old'
        ..[mal] = 'old';
      final records = _BreaksOff(tv.records, ravi.id)..breaks = true;
      final backups = of(tv, records: records);
      await expectLater(
        backups.restore(backup, all(profiles: everyone), unlocked: const {}),
        throwsStateError,
      );
      records.breaks = false;
      expect(tv.secrets.values[mal], 'of the backup');
      for (final name in [trakt, mal]) {
        tv.secrets.values[name] = 'my own';
        LastRestore.noteSignIn(name);
      }
      await backups.restore(other, all(), unlocked: const {});
      expect(tv.secrets.values[trakt], 'of the backup');
      expect(tv.secrets.values[mal], 'my own');
      await backups.undo(LastRestore.last.value!, unlocked: const {});
      expect(tv.secrets.values[trakt], 'old');
      expect(tv.secrets.values[mal], 'my own');
    });

    test('the undo leaves a profile that was deleted since, and the sign-ins '
        'that the store did not give', () async {
      final ravi = await tv.profiles.make(name: 'Ravi');
      await tv.files.on(ravi.id, (data) => tv.bookmark('his', on: data));
      await phone.bookmark('film');
      phone.secrets.values[SecureKeys.traktAccessToken] = 'made-up';
      final backup = await backupOf(phone, password: backupPassword);
      tv.secrets.values[SecureKeys.traktAccessToken] = 'made-up of the TV';
      tv.secrets.answers = false;
      final backups = of(tv);
      final made = await backups.make(
        profiles: {_first},
        unlocked: const {},
        password: backupPassword,
      );
      expect(made.isShort, isTrue);
      expect(
        (await backups.open(made.bytes, password: backupPassword)).isShort,
        isTrue,
      );
      await backups.restore(
        backup,
        all(profiles: {_first, ravi.id}),
        unlocked: const {},
      );
      expect(LastRestore.last.value!.leavesSecrets, isTrue);
      tv.secrets.answers = true;
      final kept = {...tv.secrets.values};
      await tv.profiles.remove(ravi.id);
      await backups.undo(LastRestore.last.value!, unlocked: const {});
      expect(await tv.profiles.list(), hasLength(1));
      expect(tv.secrets.values, kept);
    });
  });
}

/// Records whose restore breaks off, while it [breaks], after everything but what
/// the profile [_last] has, and the first record of that.
final class _BreaksOff implements PortableRecords {
  _BreaksOff(this._records, this._last);

  final PortableRecords _records;
  final String _last;
  bool breaks = false;

  @override
  Stream<Set<PortableKind>> get changes => _records.changes;

  @override
  Future<Set<String>> lockedByBackup() => _records.lockedByBackup();

  @override
  Future<PortablePage> read({
    required PortableScope scope,
    required DateTime now,
    String? after,
    int most = 500,
    Set<String> unlocked = const {},
  }) => _records.read(
    scope: scope,
    now: now,
    after: after,
    most: most,
    unlocked: unlocked,
  );

  @override
  Future<MergeOutcome> mergeIn(
    List<PortableRecord> records, {
    required DateTime now,
    Set<PortableId> setByOthers = const {},
  }) => _records.mergeIn(records, now: now, setByOthers: setByOthers);

  @override
  Future<void> noteJoining() => _records.noteJoining();

  @override
  Future<void> noteNotJoined() => _records.noteNotJoined();

  @override
  Future<void> noteLeft() => _records.noteLeft();

  @override
  Future<void> noteTaken(String device, int n) => _records.noteTaken(device, n);

  @override
  Future<int> takenUpTo(String device) => _records.takenUpTo(device);

  @override
  Future<void> noteWaiting({DateTime? now}) => _records.noteWaiting(now: now);

  @override
  Future<void> noteJoiningOther() => _records.noteJoiningOther();

  @override
  Future<MergeOutcome> restore(
    Stream<List<PortableRecord>> records, {
    required Set<PortableKind> kinds,
    required bool replaces,
    required DateTime now,
    Set<String>? profiles,
    bool isUndo = false,
    Set<String> signedIn = const {},
  }) => _records.restore(
    breaks ? _few(records) : records,
    kinds: kinds,
    replaces: replaces,
    now: now,
    profiles: profiles,
    isUndo: isUndo,
    signedIn: signedIn,
  );

  Stream<List<PortableRecord>> _few(
    Stream<List<PortableRecord>> records,
  ) async* {
    final all = await records.expand((some) => some).toList();
    yield [
      for (final record in all)
        if (record.profile != _last) record,
      ...all.where((record) => record.profile == _last).take(1),
    ];
    throw StateError('broke off');
  }
}

/// The record of the first profile on [device] once it has a PIN.
Future<Map<String, Object?>> _lockOf(OneDevice device) async {
  await device.profiles.setPin(Profile.firstId, '9999');
  final page = await device.read(
    scope: PortableScope.sealedFile,
    unlocked: {Profile.firstId},
    most: 100,
  );
  final body = page.records
      .firstWhere((record) => record.kind == PortableKind.profile)
      .body!;
  expect(body, contains(PortableFields.lock));
  return body;
}
