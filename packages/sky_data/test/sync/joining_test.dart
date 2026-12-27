// A device comes into the sync of others, the engine over the real records on both
// sides. What has a time and what has none, whose word it is and what a person
// changes in the midst of it: the stand-in of the records knows none of that.
import 'dart:async';
import 'dart:io' show File;
import 'dart:math' show Random;

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show ExtensionSystem;
import 'package:sky_data/in_memory.dart';
import 'package:sky_data/seal.dart' show pairSalt, slowKey;
import 'package:sky_data/sky_data.dart';
import 'package:sky_data/sync.dart';

import '../support/one_device.dart';

const _addon = 'https://addon.test/manifest.json';

/// A stopwatch that runs with the test's clock.
final class _Watch implements Stopwatch {
  _Watch(this._clock) : _start = _clock();

  final DateTime Function() _clock;
  final DateTime _start;

  @override
  Duration get elapsed => _clock().difference(_start);

  @override
  void start() {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// The records of a device, where somebody does something between two merges.
final class _Between implements PortableRecords {
  _Between(this._records);

  final PortableRecords _records;

  /// How often something was taken in.
  int merges = 0;

  /// Done once, after the next merge.
  Future<void> Function()? afterMerge;

  @override
  Future<PortablePage> read({
    required PortableScope scope,
    required DateTime now,
    String? after,
    int most = 500,
    Set<String> unlocked = const {},
  }) => _records.read(scope: scope, now: now, after: after, most: most);

  @override
  Future<MergeOutcome> mergeIn(
    List<PortableRecord> records, {
    required DateTime now,
    Set<PortableId> setByOthers = const {},
  }) async {
    merges++;
    final merged = await _records.mergeIn(
      records,
      now: now,
      setByOthers: setByOthers,
    );
    final work = afterMerge;
    afterMerge = null;
    await work?.call();
    return merged;
  }

  @override
  Future<void> noteJoining() => _records.noteJoining();

  @override
  Future<void> noteWaiting({DateTime? now}) => _records.noteWaiting(now: now);

  @override
  Future<void> noteJoiningOther() => _records.noteJoiningOther();

  @override
  Future<void> noteNotJoined() => _records.noteNotJoined();

  @override
  Future<void> noteLeft() => _records.noteLeft();

  @override
  Future<void> noteTaken(String device, int n) => _records.noteTaken(device, n);

  @override
  Future<int> takenUpTo(String device) => _records.takenUpTo(device);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// A device with its sync.
final class _Synced {
  _Synced(
    this.device,
    InMemorySyncServer server,
    DateTime Function() clock, {
    InMemorySyncShelf? shelf,
  }) : records = _Between(device.records),
       _shelf = shelf ?? InMemorySyncShelf() {
    engine = SyncEngine(
      client: server.device(),
      records: records,
      shelf: _shelf,
      device: () => (name: 'Device', kind: SyncDeviceKind.phone),
      appVersion: () => '3.0.0',
      clock: () => clock().add(_slept),
      newStopwatch: () => _Watch(clock),
      slowKey: (code) async {
        await whileKey?.call();
        return slowKey(code, salt: pairSalt, rounds: 1);
      },
    );
  }

  final OneDevice device;
  final _Between records;
  final InMemorySyncShelf _shelf;
  SyncMemory? get memory => _shelf.memory();
  late final SyncEngine engine;

  /// Done while the key of a code is computed.
  Future<void> Function()? whileKey;

  Future<SyncResult> sync() async => (await engine.round()).result;

  /// How long it has slept, which its stopwatches don't know.
  Duration _slept = Duration.zero;
  void sleep(Duration time) => _slept += time;

  /// A round in which [work] is done after its first merge, and then the app ends.
  Future<void> syncBreaksOff(Future<void> Function() work) async {
    records.afterMerge = () async {
      await work();
      throw StateError('the app has ended');
    };
    await expectLater(engine.round(), throwsStateError);
  }

  String? get theme => device.settings.get(PrefKeys.themeMode);
  Future<void> setTheme(String value) =>
      device.settings.set(PrefKeys.themeMode, value);

  Future<String?> addonState() async =>
      (await device.repositories.list(ExtensionSystem.stremio))
          .singleOrNull
          ?.state;
  Future<void> removeAddon([String address = _addon]) =>
      device.repositories.setState(
        ExtensionSystem.stremio,
        address,
        ExtensionRepository.removedState,
      );
}

void main() {
  var now = DateTime.utc(2026, 12, 28, 12);
  void later([Duration by = const Duration(minutes: 1)]) => now = now.add(by);
  // Every look at the clock is a moment later, as in life.
  DateTime clock() => now = now.add(const Duration(milliseconds: 1));

  late InMemorySyncServer server;
  late _Synced phone;
  late _Synced tv;

  Future<_Synced> open() async =>
      _Synced(await OneDevice.open(clock: clock), server, clock);

  setUp(() async {
    now = DateTime.utc(2026, 12, 28, 12);
    server = InMemorySyncServer(clock: clock);
    phone = await open();
    tv = await open();
  });

  Future<void> join(_Synced first, _Synced other) async {
    final (:code, until: _, :trouble) = await first.engine.invite();
    expect(trouble, isNull);
    expect(await other.engine.join(code!), isNull);
  }

  /// Both are told of everything.
  Future<void> syncAll(List<_Synced> all) async {
    for (var i = 0; i < 2; i++) {
      for (final one in all) {
        expect(await one.sync(), SyncResult.done);
        later();
      }
    }
  }

  /// The [phone] has more than a space takes in which it is alone, so that whoever
  /// joins has to wait for it.
  Future<void> fillPhone() async {
    await phone.device.bookmark('b');
    final like = (await phone.device.read()).records.singleWhere(
      (one) => one.kind == PortableKind.bookmark,
    );
    final chance = Random(1);
    String text() =>
        [for (var i = 0; i < 90; i++) chance.nextInt(1 << 16).toRadixString(16)]
            .join();
    await phone.device.take([
      for (var i = 0; i < 1500; i++)
        PortableRecord(
          kind: like.kind,
          key: 'film $i',
          profile: like.profile,
          changedAtMs: like.changedAtMs,
          body: {...like.body!, 'title': text()},
        ),
    ]);
  }

  test('takes what a backup has brought to the others too, which has no '
      'time', () async {
    final old = await open();
    // Its text is the smaller one of the two.
    await old.setTheme('dark');
    await old.device.addon(_addon);
    final (:records, next: _) = await old.device.read(
      scope: PortableScope.sealedFile,
    );
    expect(records.map((one) => one.changedAtMs), everyElement(0));
    await phone.device.records.restore(
      Stream.value(records),
      kinds: PortableKind.values.toSet(),
      replaces: false,
      now: clock(),
    );
    expect(phone.theme, 'dark');
    later();
    await tv.setTheme('light');
    await tv.device.addon(_addon);
    await tv.removeAddon();
    await join(phone, tv);
    await syncAll([tv, phone]);
    for (final one in [phone, tv]) {
      expect(one.theme, 'dark');
      expect(await one.addonState(), ExtensionRepository.activeState);
    }
  });

  test("lets go of what another sync had brought, where the others have their "
      'own word', () async {
    await phone.setTheme('dark');
    await phone.device.addon(_addon);
    await phone.device.read();
    later(const Duration(days: 30));
    final tablet = await open();
    await tablet.device.addon(_addon);
    await tablet.setTheme('light');
    await join(tablet, tv);
    await syncAll([tv, tablet]);
    await tablet.removeAddon();
    await syncAll([tablet, tv]);
    expect(await tv.addonState(), ExtensionRepository.removedState);
    await tv.engine.endHere();

    await join(phone, tv);
    await syncAll([tv, phone]);
    for (final one in [phone, tv]) {
      expect(one.theme, 'dark');
      expect(await one.addonState(), ExtensionRepository.activeState);
    }
  });

  test("never takes away the others' add-on whose address holds a key, which "
      'was removed on it once', () async {
    const own = 'https://addon.test/my-key/manifest.json';
    for (final hasSynced in [false, true]) {
      phone = await open();
      tv = await open();
      await phone.device.addon(own);
      await tv.device.addon(own);
      await tv.removeAddon(own);
      if (hasSynced) {
        final tablet = await open();
        await tablet.setTheme('light');
        await join(tablet, tv);
        await syncAll([tv, tablet]);
        await tv.engine.endHere();
      }
      later();
      await join(phone, tv);
      await syncAll([tv, phone]);
      expect(await phone.addonState(), ExtensionRepository.activeState);
      expect(await tv.addonState(), isNull, reason: 'it lacks the address');
      // Typed there by hand it is the same one.
      await tv.device.addon(own);
      await syncAll([tv, phone]);
      later();
      await tv.removeAddon(own);
      await syncAll([tv, phone]);
      expect(await phone.addonState(), ExtensionRepository.removedState);
    }
  });

  test('wants an extension of theirs that another sync had told of, and that '
      'was never installed here', () async {
    final id = plugin('com.example.told');
    final tablet = await open();
    await tablet.device.plugins.setInstalled(id, version: '1');
    await tablet.device.plugins.setPinned(id, true);
    await join(tablet, tv);
    await syncAll([tv, tablet]);
    expect((await tv.device.plugins.get(id))!.installed, isFalse);
    await tv.engine.endHere();

    await phone.device.plugins.setInstalled(id, version: '1');
    await join(phone, tv);
    final round = await tv.engine.round();
    expect(round.result, SyncResult.done);
    expect(round.merged.wantedExtensions, {id});
  });

  test('gives way to those whom it joins, and not to others whose code was '
      'typed before', () async {
    final tablet = await open();
    await tablet.device.addon(_addon);
    await tablet.device.read();
    later();
    await tablet.removeAddon();
    await tablet.device.read();
    // A day before that.
    later(const Duration(days: -1));
    await phone.device.addon(_addon);
    await phone.device.read();
    later(const Duration(days: 2));
    await tv.device.addon(_addon);
    await join(tablet, tv);
    await tv.syncBreaksOff(() async {});
    expect(await tv.addonState(), ExtensionRepository.removedState);
    await join(phone, tv);
    await syncAll([tv, phone]);
    for (final one in [phone, tv]) {
      expect(await one.addonState(), ExtensionRepository.activeState);
    }
  });

  test('keeps what somebody changes while it waits, also when they type '
      'another code meanwhile', () async {
    await fillPhone();
    await phone.setTheme('dark');
    await tv.setTheme('light');
    await join(phone, tv);
    expect(await tv.sync(), SyncResult.waiting);
    await tv.setTheme('black');
    expect(await tv.engine.join('AAAA-AAAA'), SyncTrouble.wrongCode);
    await syncAll([phone, tv]);
    expect([phone.theme, tv.theme], ['black', 'black']);
  });

  test('gives what somebody changed while it was about to join the time of '
      'that, not of the first news', () async {
    for (final isReached in [true, false]) {
      phone = await open();
      tv = await open();
      await fillPhone();
      await phone.setTheme('light');
      tv.whileKey = () => tv.setTheme('black');
      await join(phone, tv);
      if (isReached) expect(await tv.sync(), SyncResult.waiting);
      later(const Duration(hours: 5));
      await phone.setTheme('dark');
      await phone.device.read();
      later(const Duration(hours: 5));
      await syncAll([phone, tv]);
      expect([phone.theme, tv.theme], ['dark', 'dark']);
    }
  });

  test('tells what somebody deletes on it before all has come in, and nothing '
      'that was deleted before', () async {
    for (final film in ['one', 'two']) {
      await phone.device.bookmark(film);
    }
    // It has met others before, so it still knows of its own deletion.
    final tablet = await open();
    await tablet.device.bookmark('tablet');
    await join(tablet, tv);
    await syncAll([tv, tablet]);
    await tv.engine.endHere();
    await tv.device.bookmark('one');
    later();
    await tv.device.data.bookmarks.remove('one');
    later();

    // A copy of the phone's, and news after it.
    final guest = await open();
    await join(phone, guest);
    await syncAll([guest, phone]);
    await phone.device.bookmark('three');
    expect(await phone.sync(), SyncResult.done);
    await join(phone, tv);
    tv.records.afterMerge = () async {
      expect(await tv.device.bookmarks(), contains('two'));
      expect(await tv.device.bookmarks(), isNot(contains('three')));
      later();
      await tv.device.data.bookmarks.remove('two');
    };
    await syncAll([tv, phone]);
    expect(await phone.device.bookmarks(), {'one', 'three', 'tablet'});
    expect(await tv.device.bookmarks(), isNot(contains('two')));
  });

  test('tells such a deletion too when the rest comes only later, and after '
      'the device has slept', () async {
    for (final sleeps in [false, true]) {
      phone = await open();
      tv = await open();
      await phone.device.bookmark('film');
      final guest = await open();
      await join(phone, guest);
      await syncAll([guest, phone]);
      await phone.device.bookmark('another');
      expect(await phone.sync(), SyncResult.done);
      await join(phone, tv);
      Future<void> delete() async {
        later();
        await tv.device.data.bookmarks.remove('film');
      }

      if (sleeps) {
        tv.records.afterMerge = () async {
          await delete();
          // A stopwatch stands still meanwhile.
          tv.sleep(const Duration(minutes: 5));
        };
        // It has to ask what time it is, which is the next round's.
        expect(await tv.sync(), SyncResult.later);
      } else {
        await tv.syncBreaksOff(delete);
        later(const Duration(minutes: 5));
      }
      await syncAll([tv, phone]);
      expect(await phone.device.bookmarks(), {'another'});
      expect(await tv.device.bookmarks(), {'another'});
    }
  });

  group('a backup that was undone', () {
    /// Takes the backup of [from] in on [on], and gives what takes it back.
    Future<Future<void> Function()> restore(
      _Synced on,
      _Synced from, {
      bool replaces = true,
    }) async {
      Future<List<PortableRecord>> file(_Synced of) async =>
          (await of.device.read(scope: PortableScope.sealedFile)).records;
      Future<void> take(List<PortableRecord> records, {bool isUndo = false}) =>
          on.device.records.restore(
            Stream.value(records),
            kinds: PortableKind.values.toSet(),
            replaces: replaces,
            isUndo: isUndo,
            now: clock(),
          );
      final before = await file(on);
      await take(await file(from));
      return () => take(before, isUndo: true);
    }

    test('counts for nothing with one that joins, whose own setting is newer '
        'than the last word of the others', () async {
      await phone.setTheme('dark');
      await join(phone, tv);
      await syncAll([tv, phone]);
      await phone.device.settings.setRaw(PrefKeys.themeMode.name, null);
      await syncAll([phone, tv]);
      expect(tv.theme, isNull);

      // It was in a sync before.
      final tablet = await open();
      await tablet.device.read();
      await tablet.setTheme('light');
      await tablet.device.read();
      later();
      final maker = await open();
      await maker.setTheme('system');
      final undo = await restore(phone, maker);
      await syncAll([phone, tv]);
      expect(tv.theme, 'system');
      later();
      await undo();
      await syncAll([phone, tv]);
      expect(tv.theme, isNull);

      await join(phone, tablet);
      await syncAll([tablet, phone, tv]);
      for (final one in [phone, tv, tablet]) {
        expect(one.theme, 'light');
      }
    });

    test(
      'gives way with all that lies under it to what others have set',
      () async {
        await tv.setTheme('light');
        await tv.device.read();
        later();
        final tablet = await open();
        await join(tablet, phone);
        await syncAll([phone, tablet]);
        await phone.setTheme('dark');
        await syncAll([phone, tablet]);
        later();
        final maker = await open();
        await maker.setTheme('system');
        await restore(phone, maker);
        await syncAll([phone, tablet]);
        await phone.engine.endHere();
        later();
        await join(tv, phone);
        await syncAll([phone, tv]);
        expect((phone.theme, tv.theme), ('light', 'light'));
      },
    );

    test('leaves the add-on that it had taken away known to all, also once the '
        'log is put together by one that lacks its address', () async {
      const own = 'https://addon.test/my-key/manifest.json';
      server = InMemorySyncServer(clock: clock, tailFull: 6000);
      phone = await open();
      tv = await open();
      await phone.device.addon(own, name: 'Mine');
      await join(phone, tv);
      await syncAll([tv, phone]);
      expect(await tv.addonState(), isNull);
      later();
      final maker = await open();
      await maker.device.bookmark('of the backup');
      final undo = await restore(phone, maker);
      expect(await phone.addonState(), ExtensionRepository.removedState);
      await syncAll([phone, tv]);
      later();
      await undo();
      await syncAll([phone, tv]);
      expect(await phone.addonState(), ExtensionRepository.activeState);
      server.asked.clear();
      for (var i = 0; i < 60 && !server.asked.contains('copy'); i++) {
        await tv.device.bookmark('film $i');
        expect(await tv.sync(), SyncResult.done);
        later();
      }
      expect(server.asked, contains('copy'));
      final late = await open();
      await join(tv, late);
      await syncAll([late, tv]);
      expect(late.memory?.addonsWithoutAddress, {'Mine'});
    });

    test(
      'is no longer waited for once this device has left the sync',
      () async {
        const own = 'https://addon.test/my-key/manifest.json';
        final maker = await open();
        await maker.device.bookmark('of the backup');
        await phone.device.addon(own);
        await tv.device.addon(own);
        await join(phone, tv);
        await syncAll([tv, phone]);
        later();
        await restore(phone, maker);
        await syncAll([phone, tv]);
        expect(await tv.addonState(), ExtensionRepository.removedState);
        Future<bool> isKnown() async =>
            (await tv.device.shared
                    .customSelect(
                      "SELECT * FROM change_marks WHERE backup LIKE '%my-key%'",
                    )
                    .get())
                .isNotEmpty;
        expect(await isKnown(), isTrue, reason: 'for an undo');
        await tv.engine.leave();
        expect(await isKnown(), isFalse);
        expect(await tv.device.bookmarks(), {'of the backup'});
      },
    );
  });

  group('the database', () {
    /// The TV with the same settings and what its sync remembers, as its app starts
    /// anew. Its database is the file [old], or as it was.
    Future<_Synced> startAgain({File? old}) async {
      final OneDevice(:directory) = tv.device;
      await tv.engine.stop();
      await tv.device.close();
      if (old != null) {
        final path = '${directory.path}/${ProfileNames.file(Profile.firstId)}';
        for (final beside in ['-wal', '-shm']) {
          final file = File('$path$beside');
          if (file.existsSync()) file.deleteSync();
        }
        old.copySync(path);
      }
      return _Synced(
        await OneDevice.open(clock: clock, again: tv.device),
        server,
        clock,
        shelf: tv._shelf,
      );
    }

    Future<File> copyOf(OneDevice device) async {
      final file = File('${device.directory.path}/copy.db');
      await device.shared.customStatement('VACUUM INTO ?', [file.path]);
      return file;
    }

    test(
      'that an older copy was put in the place of has everything again after '
      'the next round, also what this device had told itself',
      () async {
        await phone.device.bookmark('both');
        later();
        // Before it came: that was never meant for the phone.
        await tv.device.bookmark('both');
        await tv.device.data.bookmarks.remove('both');
        await tv.device.read();
        final empty = await copyOf(tv.device);
        await tv.device.bookmark('early');
        await join(phone, tv);
        await syncAll([tv, phone]);
        empty.renameSync('${empty.path}.empty');
        final old = await copyOf(tv.device);
        for (final file in [old, File('${empty.path}.empty')]) {
          await phone.device.bookmark("the phone's");
          await tv.device.bookmark("the TV's");
          await tv.device.data.bookmarks.remove('early');
          await syncAll([tv, phone]);
          final now = await phone.device.bookmarks();
          expect(now, {'both', "the phone's", "the TV's"});
          expect(await tv.device.bookmarks(), now);

          tv = await startAgain(old: file);
          expect(
            await tv.device.bookmarks(),
            file == old ? {'both', 'early'} : isEmpty,
            reason: 'as in the older file',
          );
          // Before the first round.
          await tv.device.bookmark('since');
          await syncAll([tv, phone]);
          for (final one in [tv, phone]) {
            expect(await one.device.bookmarks(), {...now, 'since'});
          }
          expect(tv.memory!.n, phone.memory!.n);
          await tv.device.data.bookmarks.remove('since');
          await syncAll([tv, phone]);
        }
      },
    );

    test('from another sync than this one counts as an older one', () async {
      final tablet = await open();
      await join(tablet, tv);
      for (var i = 0; i < 6; i++) {
        await tablet.device.bookmark('of the tablet $i');
        await syncAll([tablet, tv]);
      }
      final old = await copyOf(tv.device);
      final n = tv.memory!.n;
      await tv.engine.leave();
      await phone.device.bookmark('film');
      await join(phone, tv);
      await syncAll([tv, phone]);
      expect(tv.memory!.n, lessThan(n));
      tv = await startAgain(old: old);
      expect(await tv.device.bookmarks(), isNot(contains('film')));
      await syncAll([tv, phone]);
      expect(await tv.device.bookmarks(), contains('film'));
    });

    test('that is still the same takes nothing in twice', () async {
      await phone.device.bookmark('film');
      await join(phone, tv);
      await syncAll([tv, phone]);
      expect(tv.records.merges, isPositive);
      tv = await startAgain();
      await syncAll([tv, phone]);
      expect(tv.records.merges, 0);
      expect(await tv.device.bookmarks(), {'film'});
    });

    test('goes on where it was when the app ends in the midst of a long '
        'join', () async {
      await fillPhone();
      await join(phone, tv);
      await phone.sync();
      await phone.device.bookmark('more');
      await phone.sync();
      await tv.sync();
      final all = tv.records.merges;
      final n = tv.memory!.n;
      expect(await tv.device.records.takenUpTo(tv.memory!.deviceId), n);
      await phone.device.bookmark('last');
      await phone.sync();
      tv = await startAgain();
      expect(await tv.sync(), SyncResult.done);
      expect(tv.records.merges, lessThan(all));
      expect(await tv.device.bookmarks(), containsAll(['more', 'last']));
    });
  });
}
