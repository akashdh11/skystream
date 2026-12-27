import 'package:flutter_test/flutter_test.dart';
import 'package:sky_data/in_memory.dart';
import 'package:sky_data/sky_data.dart';

final _noon = DateTime.utc(2026, 12, 28, 12);
DateTime _at(int minutes) => _noon.add(Duration(minutes: minutes));

const _first = Profile.firstId;
const _mark = 'a watched mark';

/// Reads everything there is after [after], two at a time.
Future<(List<PortableRecord>, String)> _read(
  PortableRecords from, {
  String? after,
  PortableScope scope = PortableScope.sync,
}) async {
  final records = <PortableRecord>[];
  var next = after;
  while (true) {
    final page = await from.read(
      scope: scope,
      now: _at(60),
      after: next,
      most: 2,
    );
    records.addAll(page.records);
    next = page.next;
    if (page.isLast) return (records, next);
  }
}

void main() {
  late InMemoryPortableRecords phone;
  late InMemoryPortableRecords tv;

  setUp(() {
    phone = InMemoryPortableRecords();
    tv = InMemoryPortableRecords();
  });

  void mark(InMemoryPortableRecords on, bool? watched, int minutes) =>
      on.change(
        PortableKind.watched,
        _mark,
        watched == null ? null : {'watched': watched},
        at: _at(minutes),
        profile: _first,
      );

  Object? watchedOn(InMemoryPortableRecords on) => on.records
      .where((record) => record.key == _mark)
      .map((record) => record.body!['watched'])
      .firstOrNull;

  Future<void> sync(InMemoryPortableRecords from, InMemoryPortableRecords to) =>
      _read(from).then((read) => to.mergeIn(read.$1, now: _at(60)));

  test('the newer one stands on both, whichever is told first', () async {
    mark(phone, true, 5);
    mark(tv, false, 3);
    await sync(tv, phone);
    await sync(phone, tv);
    expect([watchedOn(phone), watchedOn(tv)], [true, true]);
  });

  test('of two from one moment both devices keep the same', () async {
    mark(phone, true, 5);
    mark(tv, false, 5);
    final (ofPhone, _) = await _read(phone);
    final (ofTv, _) = await _read(tv);
    await phone.mergeIn(ofTv, now: _at(60));
    await tv.mergeIn(ofPhone, now: _at(60));
    expect(watchedOn(phone), watchedOn(tv));
  });

  test('a clock that is ahead wins no longer than until now', () async {
    mark(phone, true, 60 * 24 * 400);
    await sync(phone, tv);
    mark(tv, false, 61);
    final ofTv = await tv.read(scope: PortableScope.sync, now: _at(62));
    await phone.mergeIn(ofTv.records, now: _at(62));
    expect(watchedOn(phone), false);
  });

  test('the last page says where the changes since begin, and what a merge '
      'brought is none of them', () async {
    for (var i = 0; i < 5; i++) {
      phone.change(
        PortableKind.bookmark,
        '$i',
        {'title': 'Title $i'},
        at: _at(i),
        profile: _first,
      );
    }
    final (all, next) = await _read(phone);
    expect(all, hasLength(5));
    mark(tv, true, 7);
    await sync(tv, phone);
    expect((await _read(phone, after: next)).$1, isEmpty);
    phone.change(PortableKind.bookmark, '3', null, at: _at(9), profile: _first);
    final (since, _) = await _read(phone, after: next);
    expect(since.single.isDeleted, isTrue);
  });

  test('what was read as text is the same again, and a kind nobody knows is '
      'nothing', () {
    const record = PortableRecord(
      kind: PortableKind.title,
      key: 'k',
      profile: _first,
      changedAtMs: 1,
      body: {'position': 3, 'name': null},
    );
    final again = PortableRecord.fromJson(record.toJson())!;
    expect(again.toJson(), record.toJson());
    expect(
      PortableRecord.fromJson({...record.toJson(), 'k': 'hologram'}),
      isNull,
    );
    expect(PortableRecord.fromJson({...record.toJson()}..remove('p')), isNull);
  });

  test('a deleted profile takes what is its with it, and nothing of it comes '
      'back', () async {
    const maya = '00000000000000000000000000000001';
    for (final on in [phone, tv]) {
      on
        ..change(PortableKind.profile, maya, {'name': 'Maya'}, at: _at(1))
        ..change(
          PortableKind.bookmark,
          'b',
          {'title': 'T'},
          at: _at(2),
          profile: maya,
        );
    }
    tv.openProfile = maya;
    // Before its first sync a deletion would be said of its own things alone.
    await _read(phone);
    phone.change(PortableKind.profile, maya, null, at: _at(3));
    final (ofPhone, _) = await _read(phone);
    final told = await tv.mergeIn(ofPhone, now: _at(60));
    expect(told.isOpenProfileGone, isTrue);
    expect(tv.records, isEmpty);
    final late = PortableRecord(
      kind: PortableKind.bookmark,
      key: 'c',
      profile: maya,
      changedAtMs: _at(50).millisecondsSinceEpoch,
      body: const {'title': 'Late'},
    );
    expect((await tv.mergeIn([late], now: _at(60))).refused, 1);
  });

  group('a backup', () {
    test('"Keep and add" brings back what was deleted later, for the other '
        'devices too', () async {
      mark(phone, true, 1);
      final (_, next) = await _read(phone);
      final (backup, _) = await _read(phone, scope: PortableScope.sealedFile);
      mark(phone, null, 5);
      await phone.restore(
        Stream.value(backup),
        kinds: {PortableKind.watched},
        replaces: false,
        now: _at(60),
      );
      expect(watchedOn(phone), true);
      final (since, _) = await _read(phone, after: next);
      // Newer than the deletion, and than nothing else that others have.
      final back = since.singleWhere((record) => record.key == _mark);
      expect(back.changedAtMs, _at(5).millisecondsSinceEpoch + 1);
    });

    test('"Replace" by what is here changes nothing, and says so', () async {
      mark(phone, true, 1);
      final (backup, _) = await _read(phone, scope: PortableScope.sealedFile);
      Future<MergeOutcome> replace() => phone.restore(
        Stream.value(backup),
        kinds: PortableKind.values.toSet(),
        replaces: true,
        now: _at(60),
      );
      final told = await replace();
      expect(told.added, isEmpty);
      expect((told.changed, told.removed), (0, 0));
      expect(told.kept, backup.length);
      mark(phone, false, 70);
      expect((await replace()).changed, 1);
    });

    test('"Replace" deletes what the backup lacks, of the kinds that were '
        'chosen alone', () async {
      mark(phone, true, 1);
      final (backup, _) = await _read(phone, scope: PortableScope.sealedFile);
      void add(PortableKind kind) =>
          phone.change(kind, 'new', const {}, at: _at(5), profile: _first);
      add(PortableKind.watched);
      add(PortableKind.bookmark);
      final told = await phone.restore(
        Stream.value(backup),
        kinds: {PortableKind.watched},
        replaces: true,
        now: _at(60),
      );
      expect(told.removed, 1);
      expect(
        {for (final record in phone.records) (record.kind, record.key)},
        {(PortableKind.watched, _mark), (PortableKind.bookmark, 'new')},
      );
    });

    test(
      'an open file has no add-on address and no key, and says so when it is '
      'read',
      () async {
        phone
          ..change(PortableKind.repository, 'stremio:ref', {
            PortableFields.system: 'stremio',
            PortableFields.name: 'Add-on',
            PortableFields.addonAddress: 'https://a.test/key/manifest.json',
          }, at: _at(1))
          ..change(PortableKind.secret, 's', {'v': 'x'}, at: _at(1))
          ..change(PortableKind.setting, PrefKeys.tmdbApiKey.name, {
            'v': 'x',
          }, at: _at(1))
          ..change(PortableKind.setting, PrefKeys.themeMode.name, {
            'v': 'dark',
          }, at: _at(1));
        final (open, _) = await _read(phone, scope: PortableScope.openFile);
        expect(
          [for (final record in open) record.key],
          ['stremio:ref', PrefKeys.themeMode.name],
        );
        final told = await tv.restore(
          Stream.value(open),
          kinds: PortableKind.values.toSet(),
          replaces: false,
          now: _at(60),
        );
        expect(told.addonsWithoutAddress, {'Add-on'});
      },
    );
  });

  test('only an address that can hold nothing of a person is plain', () {
    expect(isPlainAddonAddress('https://addon.test/manifest.json'), isTrue);
    expect(
      isPlainAddonAddress('https://addon.test:7000/manifest.json'),
      isTrue,
    );
    for (final address in [
      'http://addon.test/manifest.json',
      'stremio://addon.test/manifest.json',
      'https://addon.test/key/manifest.json',
      'https://addon.test//manifest.json',
      'https://addon.test/manifest.json/',
      'https://addon.test/manifest.json?key=1',
      'https://addon.test/manifest.json?',
      'https://addon.test/manifest.json#key',
      'https://me:word@addon.test/manifest.json',
      'https://@addon.test/manifest.json',
      'https:///manifest.json',
      'https://addon.test/other.json',
      '',
    ]) {
      expect(isPlainAddonAddress(address), isFalse, reason: address);
    }
  });

  test('the sync carries a plain address alone, in a repository and in a '
      'title', () async {
    for (final (key, address) in [
      ('plain', 'https://a.test/manifest.json'),
      ('own', 'https://a.test/key/manifest.json'),
    ]) {
      final body = {PortableFields.addonAddress: address, 'x': 1};
      phone
        ..change(PortableKind.repository, key, body, at: _at(1))
        ..change(PortableKind.title, key, body, at: _at(1), profile: _first);
    }
    final (records, _) = await _read(phone);
    expect(
      {
        for (final record in records)
          if (record.body!.containsKey(PortableFields.addonAddress))
            (record.kind, record.key),
      },
      {(PortableKind.repository, 'plain'), (PortableKind.title, 'plain')},
    );
    expect(records, hasLength(4));
  });

  group('a lock', () {
    const maya = '00000000000000000000000000000001';
    const lock = {'salt': 's', 'rounds': 1, 'hash': 'h'};

    Object? lockOn(InMemoryPortableRecords on) => on.records
        .singleWhere((record) => record.key == maya)
        .body![PortableFields.lock];

    setUp(() {
      phone
        ..change(PortableKind.profile, maya, {
          PortableFields.name: 'Maya',
          PortableFields.lock: lock,
        }, at: _at(1))
        ..change(
          PortableKind.bookmark,
          'b',
          {'title': 'T'},
          at: _at(1),
          profile: maya,
        );
    });

    test('goes to the other devices, and only a record that says so takes it '
        'away', () async {
      await sync(phone, tv);
      expect(lockOn(tv), lock);
      tv.change(PortableKind.profile, maya, {'name': 'M'}, at: _at(2));
      await sync(tv, phone);
      expect(lockOn(phone), lock);
      tv.change(PortableKind.profile, maya, {
        'name': 'M',
        PortableFields.lock: null,
      }, at: _at(3));
      await sync(tv, phone);
      expect(lockOn(phone), isNull);
    });

    test('that a backup has set is known until somebody changes it, and goes '
        'when that is undone', () async {
      Future<List<PortableRecord>> file(InMemoryPortableRecords of) async =>
          (await of.read(
            scope: PortableScope.sealedFile,
            now: _at(60),
            unlocked: {maya},
          )).records;
      Future<MergeOutcome> restore(
        List<PortableRecord> records, {
        bool isUndo = false,
      }) => tv.restore(
        Stream.value(records),
        kinds: PortableKind.values.toSet(),
        replaces: true,
        isUndo: isUndo,
        now: _at(60),
      );
      const open = {PortableFields.name: 'Maya', PortableFields.lock: null};
      tv.change(PortableKind.profile, maya, open, at: _at(0));
      final (backup, before) = (await file(phone), await file(tv));
      await restore(backup);
      expect(lockOn(tv), lock);
      expect(await tv.lockedByBackup(), {maya});
      await restore(before, isUndo: true);
      expect(lockOn(tv), isNull);

      await restore(backup);
      expect(lockOn(tv), lock);
      tv.open(maya);
      expect(await tv.lockedByBackup(), isEmpty);
      expect((await restore(before, isUndo: true)).leftLocked, {maya});
      const own = {'salt': 's', 'rounds': 1, 'hash': 'own'};
      tv.change(PortableKind.profile, maya, {
        ...open,
        PortableFields.lock: own,
      }, at: _at(2));
      expect(await tv.lockedByBackup(), isEmpty);
      expect((await restore(before, isUndo: true)).leftLocked, {maya});
      expect(lockOn(tv), own);

      // One that somebody has deleted since stays so, and so does a lock.
      final locked = await file(tv);
      tv.change(PortableKind.profile, maya, null, at: _at(3));
      await restore(locked, isUndo: true);
      expect(tv.records, isEmpty);
      tv.change(PortableKind.profile, maya, open, at: _at(61));
      await restore(locked);
      expect(lockOn(tv), isNull);
    });

    test('that a backup has set comes without the profiles too, is another '
        'device\'s once that has told of it, and goes without a trace before '
        'any has', () async {
      const open = {PortableFields.name: 'Maya', PortableFields.lock: null};
      Future<List<PortableRecord>> file(InMemoryPortableRecords of) async =>
          (await of.read(
            scope: PortableScope.sealedFile,
            now: _at(60),
            unlocked: {maya},
          )).records;
      Future<void> restore(
        List<PortableRecord> records, {
        bool isUndo = false,
        Set<PortableKind> kinds = const {PortableKind.bookmark},
      }) => tv.restore(
        Stream.value(records),
        kinds: kinds,
        replaces: isUndo,
        isUndo: isUndo,
        now: _at(60),
      );
      tv.change(PortableKind.profile, maya, open, at: _at(0));
      final (backup, before) = (await file(phone), await file(tv));
      await restore(backup);
      expect(lockOn(tv), lock);
      expect(await tv.lockedByBackup(), {maya});
      await restore(before, isUndo: true, kinds: PortableKind.values.toSet());
      expect(lockOn(tv), isNull);
      expect(await tv.lockedByBackup(), isEmpty);
      final (mine, _) = await _read(tv);
      expect(mine.single.key, maya);
      expect(mine.single.changedAtMs, _at(0).millisecondsSinceEpoch);
      await sync(phone, tv);
      await sync(tv, phone);
      expect((lockOn(phone), lockOn(tv)), (lock, lock));
      expect(phone.records, hasLength(2));

      await restore(backup, kinds: PortableKind.values.toSet());
      await sync(phone, tv);
      expect(await tv.lockedByBackup(), isEmpty);

      final fresh = InMemoryPortableRecords();
      final none = await file(fresh);
      Future<void> take(List<PortableRecord> records, {bool isUndo = false}) =>
          fresh.restore(
            Stream.value(records),
            kinds: PortableKind.values.toSet(),
            replaces: isUndo,
            isUndo: isUndo,
            now: _at(60),
          );
      await take(backup);
      expect(await fresh.lockedByBackup(), {maya});
      await take(none, isUndo: true);
      expect(fresh.records, isEmpty);
      expect(await fresh.lockedByBackup(), isEmpty);
    });

    test('keeps its profile out of a file until it is named, and is never in '
        'an open one', () async {
      Future<List<PortableRecord>> file(
        PortableScope scope,
        Set<String> unlocked,
      ) async => (await phone.read(
        scope: scope,
        now: _at(60),
        unlocked: unlocked,
      )).records;
      for (final scope in [PortableScope.sealedFile, PortableScope.openFile]) {
        expect((await file(scope, {})).single.isLeftOut, isTrue);
      }
      final open = await file(PortableScope.openFile, {maya});
      expect(open, hasLength(2));
      expect(open.first.body!.containsKey(PortableFields.lock), isFalse);
      final sealed = await file(PortableScope.sealedFile, {maya});
      expect(sealed.first.body![PortableFields.lock], lock);
    });
  });

  test('every setting has a home', () {
    expect(settingHomes.keys.toSet(), PrefKeys.all.toSet());
    expect(settingHomeOf('flutter.old').travel, SettingTravel.nowhere);
    // The plain copy of a secret that the secure store refused lies there under
    // the secret's own name.
    for (final name in SecureKeys.all) {
      expect(settingHomeOf(name).travel, SettingTravel.nowhere, reason: name);
    }
  });

  test('five wrong PINs, then waits that grow', () async {
    var now = _noon;
    final profiles = InMemoryProfileStore(clock: () => now);
    await profiles.setPin(_first, '1234');
    Future<PinAnswer> wrong() => profiles.checkPin(_first, '0000');
    for (var left = 4; left > 0; left--) {
      expect((await wrong() as PinWrong).triesLeft, left);
    }
    expect((await wrong() as PinWait).left, const Duration(seconds: 30));
    expect(await profiles.checkPin(_first, '1234'), isA<PinWait>());
    now = now.add(const Duration(seconds: 31));
    expect((await wrong() as PinWait).left, const Duration(minutes: 1));
    now = now.add(const Duration(seconds: 61));
    expect(await profiles.checkPin(_first, '1234'), isA<PinRight>());
  });
}
