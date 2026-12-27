import 'dart:async';
import 'dart:convert';
import 'dart:io' show gzip;
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show ExtensionId, ExtensionSystem;
import 'package:sky_data/in_memory.dart';
import 'package:sky_data/seal.dart' show pairSalt, showCode, slowKey;
import 'package:sky_data/sky_data.dart';
import 'package:sky_data/src/sync/sync_bundle.dart';
import 'package:sky_data/src/sync/sync_client.dart';
import 'package:sky_data/sync.dart';

const _me = Profile.firstId;

/// The time of the server, which every test sets forward itself.
DateTime _time = DateTime.utc(2026, 12, 28, 12);

/// One of a person's devices.
final class _Device {
  _Device(
    InMemorySyncServer server, {
    this.name = 'Phone',
    this.off = Duration.zero,
    int? mostCopy,
    SyncClient Function(SyncClient way)? around,
  }) : way = server.device() {
    engine = SyncEngine(
      client: around?.call(way) ?? way,
      records: seen,
      shelf: shelf,
      device: () => (name: name, kind: SyncDeviceKind.phone),
      appVersion: () => '3.0.0',
      clock: () => _time.add(off),
      newStopwatch: _Watch.new,
      onMerged: (outcome) async {
        if (failsToHear) throw StateError('made up');
        wanted.addAll(outcome.wantedFrom);
      },
      slowKey: (code) async {
        counted.add(code);
        await holdsKey?.future;
        return slowKey(code, salt: pairSalt, rounds: 1);
      },
      mostCopy: mostCopy ?? 750000,
    );
  }

  /// What the merges have asked for, and whether hearing that fails.
  final Map<ExtensionId, String> wanted = {};
  bool failsToHear = false;

  /// The codes whose key was computed, and what that waits for.
  final List<String> counted = [];
  Completer<void>? holdsKey;

  final String name;

  /// How wrong its clock is.
  final Duration off;
  final SyncClient way;
  final InMemoryPortableRecords records = InMemoryPortableRecords();
  late final _Seen seen = _Seen(records);
  final _Shelf shelf = _Shelf();
  late final SyncEngine engine;

  SyncMemory get memory => shelf.memory()!;

  void watch(String title, {int place = 1, bool isGone = false}) =>
      records.change(
        PortableKind.title,
        title,
        isGone ? null : {'place': place},
        at: _time,
        profile: _me,
      );

  /// The places of all titles that are here.
  Map<String, Object?> get titles => {
    for (final record in records.records)
      if (record.kind == PortableKind.title) record.key: record.body!['place'],
  };

  Future<SyncResult> sync() async => (await engine.round()).result;
}

/// A shelf whose secure half can be locked, or lose what it had.
final class _Shelf implements SyncShelf {
  final InMemorySyncShelf _shelf = InMemorySyncShelf();
  bool isLocked = false;
  bool hasLostKey = false;

  @override
  Future<SyncSpace?> space() async {
    if (isLocked) throw StateError('locked');
    return hasLostKey ? null : await _shelf.space();
  }

  @override
  SyncMemory? memory() => _shelf.memory();

  @override
  Future<void> begin(SyncSpace space, SyncMemory memory) =>
      _shelf.begin(space, memory);

  @override
  Future<void> keep(SyncMemory memory) => _shelf.keep(memory);

  @override
  Future<void> clear() => _shelf.clear();
}

/// A stopwatch that runs with [_time].
final class _Watch implements Stopwatch {
  final DateTime _start = _time;

  @override
  Duration get elapsed => _time.difference(_start);

  @override
  void start() {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Records that say what time they are told, and can take a while.
final class _Seen implements PortableRecords {
  _Seen(this._records);

  final PortableRecords _records;
  final List<DateTime> times = [];
  Completer<void>? holdsMerge;
  int merges = 0;

  /// What this device can't keep, as an extension of a system that it lacks.
  final Set<PortableKind> refuses = {};

  @override
  Future<PortablePage> read({
    required PortableScope scope,
    required DateTime now,
    String? after,
    int most = 500,
    Set<String> unlocked = const {},
  }) {
    times.add(now);
    return _records.read(scope: scope, now: now, after: after, most: most);
  }

  @override
  Future<MergeOutcome> mergeIn(
    List<PortableRecord> records, {
    required DateTime now,
    Set<PortableId> setByOthers = const {},
  }) async {
    times.add(now);
    merges++;
    await holdsMerge?.future;
    return _records.mergeIn(
      [
        for (final record in records)
          if (!refuses.contains(record.kind)) record,
      ],
      now: now,
      setByOthers: setByOthers,
    );
  }

  @override
  Future<void> noteJoining() async {
    isJoining = true;
    await _records.noteJoining();
  }

  @override
  Future<void> noteNotJoined() async {
    isJoining = false;
    await _records.noteNotJoined();
  }

  @override
  Future<void> noteWaiting({DateTime? now}) async {
    if (now != null) waited.add(now);
  }

  @override
  Future<void> noteJoiningOther() async {}

  @override
  Future<void> noteLeft() => _records.noteLeft();

  @override
  Future<void> noteTaken(String device, int n) => _records.noteTaken(device, n);

  @override
  Future<int> takenUpTo(String device) => _records.takenUpTo(device);

  /// When they were told that nothing has come yet.
  final List<DateTime> waited = [];

  /// Whether they were told that this device is about to join, and nothing after.
  bool isJoining = false;

  @override
  Stream<Set<PortableKind>> get changes => _records.changes;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late InMemorySyncServer server;

  setUp(() {
    _time = DateTime.utc(2026, 12, 28, 12);
    server = InMemorySyncServer(clock: () => _time);
  });

  void pass(Duration time) => _time = _time.add(time);

  /// [other] comes into the space of [first], and both are up to date.
  Future<void> join(_Device first, _Device other) async {
    final (:code, until: _, :trouble) = await first.engine.invite();
    expect(trouble, isNull);
    expect(await other.engine.join(code!), isNull);
    expect(await other.sync(), SyncResult.done);
    expect(await first.sync(), SyncResult.done);
  }

  /// Tells by [phone]'s way what an app will tell that knows one kind more.
  Future<void> tellNewer(_Device phone) async {
    final space = (await phone.shelf.space())!;
    final sealed = space.key.seal(
      gzip.encode(
        utf8.encode(
          jsonEncode({
            'v': 1,
            'd': {'i': 'x', 'n': 'New', 'k': 'watch'},
            'r': [
              {'k': 'mood', 'i': 'evening', 't': 1, 'b': <String, Object>{}},
              {
                'k': 'title',
                'p': _me,
                'i': 'a new film',
                't': _time.millisecondsSinceEpoch,
                'b': {'place': 1},
              },
            ],
          }),
        ),
      ),
      of: 'sync news X 1/1',
    );
    await phone.way.ask(space, after: 0, add: 'X.$sealed');
  }

  group('a second device', () {
    test('has what the first one has, and the other way round', () async {
      final phone = _Device(server)..watch('film one', place: 5);
      final tv = _Device(server, name: 'TV')..watch('film two', place: 7);
      await join(phone, tv);
      expect(tv.titles, {'film one': 5, 'film two': 7});
      expect(phone.titles, tv.titles);
      expect(phone.memory.others.map((one) => one.name), ['TV']);
      expect(tv.memory.others.map((one) => one.name), ['Phone']);
      expect(tv.memory.isAlone, isFalse);
      expect(phone.memory.isAlone, isFalse);
    });

    test('takes the settings that are there', () async {
      void theme(_Device on, String value) => on.records.change(
        PortableKind.setting,
        PrefKeys.themeMode.name,
        {'value': value},
        at: _time,
        profile: _me,
      );
      final phone = _Device(server);
      theme(phone, 'light');
      pass(const Duration(days: 1));
      final tv = _Device(server);
      theme(tv, 'dark');
      final (:code, until: _, trouble: _) = await phone.engine.invite();
      await tv.engine.join(code!);
      final firstRead = tv.seen.times.length;
      await tv.sync();
      expect(tv.seen.merges, 1);
      expect(firstRead, 0, reason: 'it has read before it took in');
    });

    test(
      'takes them over what an earlier look of its own has stamped',
      () async {
        void theme(_Device on, String value) => on.records.change(
          PortableKind.setting,
          PrefKeys.themeMode.name,
          {'value': value},
          at: _time,
          profile: _me,
        );
        Object? themeOf(_Device on) => on.records.records
            .singleWhere((one) => one.kind == PortableKind.setting)
            .body!['value'];
        final phone = _Device(server);
        theme(phone, 'light');
        final tablet = _Device(server);
        await join(phone, tablet);
        pass(const Duration(days: 1));
        // Somebody looks for the way to add a device on the wrong one first.
        final tv = _Device(server);
        theme(tv, 'dark');
        await tv.engine.invite();
        pass(const Duration(minutes: 1));
        await join(phone, tv);
        await tablet.sync();
        expect([phone, tablet, tv].map(themeOf), everyElement('light'));
      },
    );

    test('keeps what somebody changes on it while it comes in, and tells the '
        'others', () async {
      void theme(_Device on, String value) => on.records.change(
        PortableKind.setting,
        PrefKeys.themeMode.name,
        {'value': value},
        at: _time,
        profile: _me,
      );
      Object? themeOf(_Device on) => on.records.records
          .singleWhere((one) => one.kind == PortableKind.setting)
          .body!['value'];
      final phone = _Device(server);
      theme(phone, 'light');
      pass(const Duration(days: 1));
      final tv = _Device(server);
      theme(tv, 'dark');
      final (:code, until: _, trouble: _) = await phone.engine.invite();
      tv.holdsKey = Completer();
      final joins = tv.engine.join(code!);
      await pumpEventQueue();
      // A weak device takes seconds for the code's key.
      pass(const Duration(seconds: 3));
      theme(tv, 'black');
      tv.holdsKey!.complete();
      expect(await joins, isNull);
      pass(const Duration(seconds: 1));
      expect(await tv.sync(), SyncResult.done);
      expect(themeOf(tv), 'black');
      await phone.sync();
      expect(themeOf(phone), 'black');
    });

    test('takes the others’ last word on a setting, and not a greater one from '
        'before', () async {
      void theme(_Device on, String? value) => on.records.change(
        PortableKind.setting,
        PrefKeys.themeMode.name,
        value == null ? null : {'value': value},
        at: _time,
      );
      Object? themeOf(_Device on) => on.records.records
          .where((one) => one.kind == PortableKind.setting)
          .firstOrNull
          ?.body!['value'];
      final phone = _Device(server);
      final tablet = _Device(server);
      await join(phone, tablet);
      for (final value in ['a', 'c', 'b']) {
        pass(const Duration(minutes: 1));
        theme(phone, value);
        await phone.sync();
      }
      final tv = _Device(server);
      theme(tv, 'z');
      pass(const Duration(minutes: 1));
      await join(phone, tv);
      await tablet.sync();
      expect([phone, tablet, tv].map(themeOf), everyElement('b'));

      // One that was set back to what it is at first stays so.
      pass(const Duration(minutes: 1));
      theme(phone, null);
      await phone.sync();
      final late = _Device(server);
      await join(phone, late);
      expect([phone, late].map(themeOf), everyElement(isNull));
    });

    test('takes nothing away by what was deleted before it came', () async {
      final phone = _Device(server);
      final tv = _Device(server);
      for (final device in [phone, tv]) {
        device
          ..watch('film one')
          ..watch('film two')
          ..watch('film three');
      }
      pass(const Duration(days: 30));
      phone.watch('film one', isGone: true);
      tv.watch('film two', isGone: true);
      pass(const Duration(days: 30));
      await join(phone, tv);
      // What is here meets the others, and not what no longer is.
      const all = {'film one', 'film two', 'film three'};
      expect(phone.titles.keys, all);
      expect(tv.titles.keys, all);

      // One that comes again keeps to what it has deleted meanwhile, and still
      // takes nothing away.
      await tv.engine.leave();
      pass(const Duration(days: 30));
      tv.watch('film two', isGone: true);
      pass(const Duration(days: 30));
      await join(phone, tv);
      expect(phone.titles.keys, all);
      expect(tv.titles.keys, {'film one', 'film three'});
      final late = _Device(server);
      await join(tv, late);
      expect(late.titles.keys, all);
      // From now on it counts on all.
      pass(const Duration(minutes: 1));
      tv.watch('film three', isGone: true);
      await tv.sync();
      await phone.sync();
      expect(phone.titles.keys, {'film one', 'film two'});
    });

    test('tells nothing back that it was told', () async {
      final phone = _Device(server);
      phone.records.change(PortableKind.profile, _me, const {}, at: _time);
      for (var i = 0; i < 40; i++) {
        phone.watch('film $i');
      }
      final tv = _Device(server)..watch('its own');
      await join(phone, tv);
      final key = (await tv.shelf.space())!.key;
      final told = await openSyncBundle(key, server.bodies.last).toList();
      expect(told.expand((piece) => piece.records).map((one) => one.key), [
        'its own',
      ]);
    });

    test('waits until the first one has told something', () async {
      final phone = _Device(server);
      final chance = Random(1);
      String some() => [
        for (var i = 0; i < 90; i++) chance.nextInt(1 << 16).toRadixString(16),
      ].join();
      for (var i = 0; i < 1500; i++) {
        phone.watch(some());
      }
      final tv = _Device(server)..watch('its own');
      final (:code, until: _, trouble: _) = await phone.engine.invite();
      // Too much for a space with one device.
      expect(server.bodies, hasLength(1), reason: 'only the code');
      await tv.engine.join(code!);
      expect(await tv.sync(), SyncResult.waiting);
      expect(tv.seen.times, isEmpty);
      expect(await phone.sync(), SyncResult.done);
      expect(await tv.sync(), SyncResult.done);
      expect(tv.titles, hasLength(1501));
    });

    test('takes later what somebody had changed before it came, as the others '
        'do', () async {
      void theme(_Device on, String value) => on.records.change(
        PortableKind.setting,
        PrefKeys.themeMode.name,
        {'value': value},
        at: _time,
      );
      Object? themeOf(_Device on) => on.records.records
          .singleWhere((one) => one.kind == PortableKind.setting)
          .body!['value'];
      final phone = _Device(server);
      final tablet = _Device(server);
      await join(phone, tablet);
      theme(phone, 'light');
      await phone.sync();
      pass(const Duration(hours: 1));
      // Without a network.
      theme(tablet, 'black');
      pass(const Duration(hours: 1));
      final tv = _Device(server);
      theme(tv, 'dark');
      await join(phone, tv);
      expect(themeOf(tv), 'light');
      await tablet.sync();
      await phone.sync();
      await tv.sync();
      expect([phone, tablet, tv].map(themeOf), everyElement('black'));
    });

    test('is about to join until it has, or has not after all', () async {
      final phone = _Device(server);
      final tv = _Device(server);
      expect(await tv.engine.join('AAAA-AAAA'), isNotNull);
      expect(tv.seen.isJoining, isFalse);

      final left = Completer<void>();
      tv.holdsKey = Completer();
      var (:code, until: _, trouble: _) = await phone.engine.invite();
      final joins = tv.engine.join(code!, left: left.future);
      await pumpEventQueue();
      expect(tv.seen.isJoining, isTrue);
      left.complete();
      await joins;
      expect(tv.seen.isJoining, isFalse);
      tv.holdsKey!.complete();

      (:code, until: _, trouble: _) = await phone.engine.invite();
      expect(await tv.engine.join(code!), isNull);
      expect(tv.seen.isJoining, isTrue);
      await tv.engine.endHere();
      expect(tv.seen.isJoining, isFalse);
    });

    test('needs a code that is right, unused and not too old', () async {
      final phone = _Device(server);
      final tv = _Device(server);
      expect(await tv.engine.join('K7QM'), SyncTrouble.wrongCode);
      expect(await tv.engine.join('K7QM4TXAK7QM'), SyncTrouble.wrongCode);
      final late = await phone.engine.invite();
      expect(late.until, _time.add(const Duration(minutes: 10)));
      pass(const Duration(minutes: 11));
      expect(await tv.engine.join(late.code!), SyncTrouble.wrongCode);
      expect(await tv.shelf.space(), isNull);
      final good = await phone.engine.invite();
      expect(server.spaces, 1, reason: 'a second code is for the same space');
      expect(await tv.engine.join(showCode(good.code!)), isNull);
      expect(
        await _Device(server).engine.join(good.code!),
        SyncTrouble.wrongCode,
      );
    });

    test(
      'computes the key of a code once, however often it is tried',
      () async {
        final phone = _Device(server);
        final tv = _Device(server);
        final code = (await phone.engine.invite()).code!;
        server.isAway = true;
        expect(await tv.engine.join(code), SyncTrouble.unreachable);
        expect(await tv.engine.join(showCode(code)), SyncTrouble.unreachable);
        server.isAway = false;
        expect(await tv.engine.join('K7QM4TXAK7QM'), SyncTrouble.wrongCode);
        expect(tv.counted, [code, 'K7QM4TXAK7QM']);
        expect(await tv.engine.join(code), isNull);
        expect(tv.counted, [code, 'K7QM4TXAK7QM', code]);
      },
    );

    test('comes into nothing once whoever typed the code has gone', () async {
      final phone = _Device(server);
      final tv = _Device(server);
      final code = (await phone.engine.invite()).code!;
      final hold = tv.holdsKey = Completer();
      final left = Completer<void>();
      final join = tv.engine.join(code, left: left.future);
      await Future<void>.delayed(const Duration(milliseconds: 5));
      expect(tv.counted, [code]);
      left.complete();
      expect(await join, isNotNull, reason: 'the key is still computed');
      hold.complete();
      await Future<void>.delayed(const Duration(milliseconds: 5));
      expect(server.asked, isNot(contains('take')));
      expect(tv.shelf.memory(), isNull);
      // The same code again finds the key that was begun.
      expect(await tv.engine.join(code), isNull);
      expect(tv.counted, [code]);
    });

    test('leaves no code on the server that nobody waits for', () async {
      final phone = _Device(server);
      final hold = phone.holdsKey = Completer();
      final left = Completer<void>();
      final invite = phone.engine.invite(left: left.future);
      while (phone.counted.isEmpty) {
        await Future<void>.delayed(const Duration(milliseconds: 1));
      }
      left.complete();
      expect((await invite).code, isNull);
      hold.complete();
      await Future<void>.delayed(const Duration(milliseconds: 5));
      expect(server.asked, isNot(contains('leave')));
      expect((await phone.engine.invite()).code, isNotNull);
    });

    test('waits while the copy of everything is damaged', () async {
      final phone = _Device(server)..watch('a film');
      final (:code, until: _, trouble: _) = await phone.engine.invite();
      server.damageCopy();
      final tv = _Device(server)..watch('its own');
      await tv.engine.join(code!);
      expect(await tv.sync(), SyncResult.waiting);
      expect(tv.memory.n, 0);
      expect(tv.titles.keys, ['its own']);
      expect(tv.memory.syncedAt, isNull);
    });

    test('says why there is no code', () async {
      final phone = _Device(server);
      server.isAway = true;
      expect((await phone.engine.invite()).trouble, SyncTrouble.unreachable);
      expect(await phone.shelf.space(), isNull);
      server
        ..isAway = false
        ..refusal = const SyncRefused(SyncRefusal.full);
      expect((await phone.engine.invite()).trouble, SyncTrouble.full);
      server.refusal = const SyncRefused(SyncRefusal.limit);
      expect((await phone.engine.invite()).trouble, SyncTrouble.tooMany);
      server.refusal = const SyncRefused(
        SyncRefusal.limit,
        retry: Duration(hours: 9),
      );
      expect((await phone.engine.invite()).trouble, SyncTrouble.tooManyToday);
      server.refusal = null;
      await join(phone, _Device(server));
      // The same when it has company, and asks for news first.
      server.refusal = const SyncRefused(SyncRefusal.limit);
      expect((await phone.engine.invite()).trouble, SyncTrouble.tooMany);
      expect(await _Device(server).engine.join('K7QM4TXAK7QM'), isNotNull);
    });

    test('names the add-ons whose address it isn’t told, until the person '
        'knows', () async {
      void addon(_Device on, String name, String address) => on.records.change(
        PortableKind.repository,
        'stremio:${removedKeyOf(address)}',
        {
          PortableFields.system: ExtensionSystem.stremio.name,
          PortableFields.name: name,
          PortableFields.addonAddress: address,
        },
        at: _time,
      );
      final phone = _Device(server);
      addon(phone, 'Plain', 'https://one.example/manifest.json');
      addon(phone, 'Mine', 'https://two.example/fixture-key-1/manifest.json');
      final tv = _Device(server, name: 'TV');
      await join(phone, tv);
      expect(tv.memory.addonsWithoutAddress, {'Mine'});
      await tv.engine.forgetAddons({'Mine'});
      expect(tv.memory.addonsWithoutAddress, isEmpty);
      expect(await tv.sync(), SyncResult.done);
      expect(tv.memory.addonsWithoutAddress, isEmpty);
    });
  });

  group('a round', () {
    test('asks once, and tells in the same request what changed', () async {
      final phone = _Device(server);
      final tv = _Device(server);
      await join(phone, tv);
      server.asked.clear();
      await phone.sync();
      expect(server.asked, ['ask']);
      phone
        ..watch('film one')
        ..watch('film two');
      server.asked.clear();
      pass(const Duration(minutes: 3));
      await phone.sync();
      expect(server.asked, ['add']);
      await tv.sync();
      expect(tv.titles.keys, ['film one', 'film two']);
      phone.watch('film one', isGone: true);
      await phone.sync();
      await tv.sync();
      expect(tv.titles.keys, ['film two']);
    });

    test('does nothing for a device alone', () async {
      final phone = _Device(server);
      expect(await phone.sync(), SyncResult.off);
      await phone.engine.beginHere();
      expect(await phone.sync(), SyncResult.done);
      expect(server.asked, isEmpty, reason: 'nobody can have come');
      final space = await phone.shelf.space();
      await phone.engine.beginHere();
      expect(await phone.shelf.space(), same(space));
      await phone.engine.invite();
      expect(await phone.shelf.space(), same(space));
      phone.watch('a film');
      server.asked.clear();
      expect(await phone.sync(), SyncResult.done);
      expect(server.asked, ['ask']);
    });

    test('of a device that nobody came to begins anew', () async {
      final phone = _Device(server)..watch('a film');
      await phone.engine.invite();
      // As the server does after a week.
      await phone.way.forget((await phone.shelf.space())!);
      expect(await phone.sync(), SyncResult.done);
      server.asked.clear();
      expect(await phone.sync(), SyncResult.done);
      expect(server.asked, isEmpty);
      final tv = _Device(server);
      await join(phone, tv);
      expect(tv.titles.keys, ['a film']);
    });

    test('keeps its space while the secure store is locked', () async {
      final phone = _Device(server);
      final tv = _Device(server);
      await join(phone, tv);
      tv.shelf.isLocked = true;
      expect(await tv.sync(), SyncResult.stuck);
      expect((await tv.engine.invite()).trouble, SyncTrouble.stuck);
      await tv.engine.beginHere();
      expect(await tv.engine.endEverywhere(), isFalse);
      tv.shelf.isLocked = false;
      phone.watch('a film');
      await phone.sync();
      expect(await tv.sync(), SyncResult.done);
      expect(tv.titles, hasLength(1));
      tv.shelf.hasLostKey = true;
      expect(await tv.sync(), SyncResult.gone);
      expect((await tv.engine.invite()).trouble, SyncTrouble.gone);
      expect(server.spaces, 1);
    });

    test('stamps by the time of the server', () async {
      final phone = _Device(server);
      final tv = _Device(server, off: const Duration(days: -400));
      await join(phone, tv);
      pass(const Duration(hours: 1));
      await tv.sync();
      expect(tv.seen.times.last, _time);
      expect(tv.seen.times.map((at) => at.year), everyElement(2026));
    });

    test(
      'keeps what a merge asks for before that counts as taken in',
      () async {
        const id = ExtensionId(ExtensionSystem.skystream, 'made.up');
        const from = 'removed:0123456789abcdef';
        final phone = _Device(server);
        final tv = _Device(server);
        await join(phone, tv);
        phone.records.change(PortableKind.extension, id.key, const {
          PortableFields.isInstalled: true,
          PortableFields.origin: from,
        }, at: _time);
        await phone.sync();
        tv.failsToHear = true;
        final before = tv.memory.n;
        await expectLater(tv.engine.round(), throwsStateError);
        expect(tv.memory.n, before);
        tv.failsToHear = false;
        // A code that is asked for takes in as much as a round.
        expect((await tv.engine.invite()).trouble, isNull);
        expect(tv.memory.n, greaterThan(before));
      },
    );

    test('goes on where it was after the server was away', () async {
      final phone = _Device(server);
      final tv = _Device(server);
      await join(phone, tv);
      phone.watch('a film');
      server.isAway = true;
      expect(await phone.sync(), SyncResult.later);
      server
        ..isAway = false
        ..refusal = const SyncRefused(
          SyncRefusal.limit,
          retry: Duration(hours: 2),
        );
      expect((await phone.engine.round()).retry, const Duration(hours: 2));
      server.refusal = null;
      expect(await phone.sync(), SyncResult.done);
      await tv.sync();
      expect(tv.titles.keys, ['a film']);
    });

    test('tells everything again to a server that was set back', () async {
      final phone = _Device(server)..watch('film one');
      final tv = _Device(server);
      await join(phone, tv);
      for (var i = 0; i < 5; i++) {
        phone.watch('film $i');
        await phone.sync();
      }
      await tv.sync();
      server.loseAfter(0);
      phone.watch('the last');
      expect(await phone.sync(), SyncResult.done);
      expect(await tv.sync(), SyncResult.done);
      final third = _Device(server);
      await join(tv, third);
      expect(third.titles, phone.titles);
      expect(third.titles, hasLength(7));
    });

    test('is gone when the space is', () async {
      final phone = _Device(server)..watch('a film');
      final tv = _Device(server);
      await join(phone, tv);
      server.isAway = true;
      expect(await phone.engine.endEverywhere(), isFalse);
      expect(await phone.shelf.space(), isNotNull);
      server.isAway = false;
      expect(await phone.engine.endEverywhere(), isTrue);
      expect(await phone.shelf.space(), isNull);
      expect(phone.titles, hasLength(1));
      expect(server.spaces, 0);
      expect(await tv.sync(), SyncResult.gone);
      expect((await tv.engine.invite()).trouble, SyncTrouble.gone);
      expect(tv.titles, hasLength(1));
    });
  });

  group('the log', () {
    test(
      'is put together when it is full, and nobody misses a thing',
      () async {
        server = InMemorySyncServer(clock: () => _time, tailFull: 4000);
        final phone = _Device(server);
        final tv = _Device(server, name: 'TV');
        final tablet = _Device(server, name: 'Tablet');
        await join(phone, tv);
        await join(phone, tablet);
        for (var i = 0; i < 60; i++) {
          final device = i.isEven ? phone : tv;
          device.watch('film ${i % 25}', place: i);
          pass(const Duration(minutes: 4));
          final round = await device.engine.round(mayPack: i % 3 == 0);
          expect(round.result, SyncResult.done);
        }
        expect(
          server.asked.where((word) => word == 'copy').length,
          inInclusiveRange(2, 20),
        );
        for (final device in [phone, tv, tablet, phone]) {
          await device.sync();
        }
        expect(phone.titles, hasLength(25));
        expect(tv.titles, phone.titles);
        expect(tablet.titles, phone.titles);
        expect(tablet.memory.others.map((one) => one.name), {'TV', 'Phone'});
      },
    );

    test('loses only the oldest episodes when all is too much', () async {
      final phone = _Device(server, mostCopy: 9000);
      final chance = Random(2);
      for (var i = 0; i < 400; i++) {
        pass(const Duration(minutes: 1));
        phone.records.change(
          PortableKind.episode,
          'e$i ${chance.nextInt(1 << 32)} ${chance.nextInt(1 << 32)}',
          {'place': chance.nextInt(1 << 32)},
          at: _time,
          profile: _me,
        );
      }
      phone.watch('a film');
      final tv = _Device(server);
      final (:code, until: _, trouble: _) = await phone.engine.invite();
      expect(server.bodies.first.length, inInclusiveRange(4000, 9000));
      await tv.engine.join(code!);
      await tv.sync();
      final numbers = [
        for (final one in tv.records.records)
          if (one.kind == PortableKind.episode)
            int.parse(one.key.split(' ').first.substring(1)),
      ]..sort();
      expect(numbers.last, 399);
      expect(numbers.length, inInclusiveRange(100, 390));
      expect(numbers.first, 400 - numbers.length);
      expect(tv.titles.keys, ['a film']);
    });

    test('goes without descriptions first, then without what is oldest, and '
        'keeps the titles longest', () async {
      final chance = Random(3);
      String some(int letters) => [
        for (var i = 0; i < letters ~/ 8; i++)
          chance.nextInt(1 << 32).toRadixString(16).padLeft(8, '0'),
      ].join();
      _Device full(int mostCopy) {
        final phone = _Device(server, mostCopy: mostCopy);
        for (var i = 0; i < 60; i++) {
          pass(const Duration(minutes: 1));
          phone.records
            ..change(
              PortableKind.title,
              'film $i',
              {
                'place': i,
                'poster': 'https://pictures.test/${some(40)}.jpg',
                'description': some(320),
              },
              at: _time,
              profile: _me,
            )
            ..change(
              PortableKind.watched,
              'e$i ${some(40)}',
              {'watched': true},
              at: _time,
              profile: _me,
            );
        }
        return phone;
      }

      Future<_Device> told(_Device phone) async {
        final tv = _Device(server);
        await join(phone, tv);
        return tv;
      }

      List<PortableRecord> of(_Device tv, PortableKind kind) => [
        for (final one in tv.records.records)
          if (one.kind == kind) one,
      ];

      final whole = await told(full(750000));
      expect(
        of(whole, PortableKind.title).map((one) => one.body!['description']),
        everyElement(isNotNull),
      );

      server = InMemorySyncServer(clock: () => _time);
      final short = await told(full(12000));
      expect(server.bodies.first.length, lessThanOrEqualTo(12000));
      expect(of(short, PortableKind.title), hasLength(60));
      expect(of(short, PortableKind.watched), hasLength(60));
      expect(
        of(short, PortableKind.title).map((one) => one.body!['description']),
        everyElement(isNull),
      );
      expect(
        of(short, PortableKind.title).map((one) => one.body!['poster']),
        everyElement(isNotNull),
      );

      server = InMemorySyncServer(clock: () => _time);
      final newest = await told(full(3000));
      expect(server.bodies.first.length, lessThanOrEqualTo(3000));
      final titles = of(newest, PortableKind.title);
      expect(titles.length, inInclusiveRange(5, 59));
      expect(titles.map((one) => one.key), contains('film 59'));
      expect(titles.map((one) => one.key), isNot(contains('film 0')));
    });

    test('loses nothing that the device can’t keep that puts it together, and '
        'no deletion of the others', () async {
      const id = ExtensionId(ExtensionSystem.cloudstream, 'made.up');
      server = InMemorySyncServer(clock: () => _time, tailFull: 4000);
      final phone = _Device(server)
        ..watch('a film')
        ..watch('an old one');
      final tv = _Device(server, name: 'TV');
      final away = _Device(server, name: 'Tablet');
      await join(phone, tv);
      await join(phone, away);
      tv.seen.refuses.add(PortableKind.extension);
      pass(const Duration(minutes: 1));
      phone
        ..watch('a film', isGone: true)
        ..records.change(PortableKind.extension, id.key, const {
          PortableFields.isInstalled: true,
          PortableFields.origin: 'removed:0123456789abcdef',
        }, at: _time);
      await phone.sync();
      pass(const Duration(minutes: 1));
      // One that comes later, and knows of the deletion by the log alone.
      const theirs = 'p1a2b3c4';
      phone.records
        ..change(PortableKind.profile, theirs, const {
          'name': 'Made-up name',
        }, at: _time)
        ..change(
          PortableKind.setting,
          PrefKeys.themeMode.name,
          const {'value': 'light'},
          at: _time,
          profile: theirs,
        );
      await phone.sync();
      final late = _Device(server, name: 'Computer');
      // It was in a sync before.
      await late.records.read(scope: PortableScope.sync, now: _time);
      late
        ..watch('its own')
        ..watch('an old one', isGone: true);
      late.seen.refuses.add(PortableKind.extension);
      final (:code, until: _, trouble: _) = await phone.engine.invite();
      await late.engine.join(code!);
      await late.sync();
      pass(const Duration(minutes: 1));
      phone.records.change(PortableKind.profile, theirs, null, at: _time);
      await phone.sync();
      server.asked.clear();
      for (var i = 0; i < 30 && !server.asked.contains('copy'); i++) {
        pass(const Duration(minutes: 1));
        late.watch('film $i');
        await late.sync();
      }
      expect(server.asked, contains('copy'));
      final space = (await late.shelf.space())!;
      final copy = [
        await for (final piece in openSyncBundle(
          space.key,
          server.bodies.first,
          isCopy: true,
        ))
          ...piece.records,
      ];
      expect(
        copy.where((one) => one.profile == theirs),
        isEmpty,
        reason: 'it would make that profile anew',
      );
      final last = _Device(server, name: 'Second phone');
      await join(late, last);
      expect(last.wanted, {id: 'removed:0123456789abcdef'});
      expect(late.titles.keys, isNot(contains('an old one')));
      expect(last.titles.keys, contains('an old one'));
      await away.sync();
      expect(away.titles.keys, isNot(contains('a film')));
      expect(away.titles.keys, contains('film 0'));
    });

    test('is never put together by an app that is too old for it', () async {
      server = InMemorySyncServer(clock: () => _time, tailFull: 1500);
      final phone = _Device(server);
      final tv = _Device(server);
      await join(phone, tv);
      await tellNewer(phone);
      final round = await tv.engine.round();
      expect(round.merged.unknown, 1);
      expect(tv.titles.keys, ['a new film']);
      expect(tv.memory.newerSince, '3.0.0');
      expect(tv.memory.others.map((one) => one.name), contains('New'));
      server.asked.clear();
      var last = SyncResult.done;
      for (var i = 0; i < 20 && last == SyncResult.done; i++) {
        tv.watch('film $i');
        last = await tv.sync();
      }
      expect(last, SyncResult.tooOld);
      expect(server.asked, isNot(contains('copy')));

      // The same device after an update reads it all again, and may.
      final updated = SyncEngine(
        client: tv.way,
        records: tv.seen,
        shelf: tv.shelf,
        device: () => (name: 'TV', kind: SyncDeviceKind.tv),
        appVersion: () => '3.1.0',
        clock: () => _time,
        newStopwatch: _Watch.new,
      );
      server.asked.clear();
      expect((await updated.round()).result, SyncResult.tooOld);
      expect(
        tv.memory.newerSince,
        '3.1.0',
        reason: 'it doesn’t know it either',
      );
    });

    test('isn’t put together over what a newer app told first', () async {
      final phone = _Device(server);
      final tv = _Device(server)..watch('film one');
      await join(phone, tv);
      server.loseAfter(0);
      await tv.engine.stop();
      // The server is empty when the TV asks, and isn't when it tells.
      _Between.before = () => tellNewer(phone);
      addTearDown(() => _Between.before = null);
      final again = SyncEngine(
        client: _Between(tv.way),
        records: tv.seen,
        shelf: tv.shelf,
        device: () => (name: 'TV', kind: SyncDeviceKind.tv),
        appVersion: () => '3.0.0',
        clock: () => _time,
        newStopwatch: _Watch.new,
      );
      expect((await again.round()).result, SyncResult.done);
      expect(tv.titles.keys, {'film one', 'a new film'});
      expect(tv.memory.newerSince, '3.0.0');
      final space = (await phone.shelf.space())!;
      final all = await phone.way.ask(space, after: 0) as SyncTold;
      expect(all.copy, isNull);
      expect(all.news.first.body, startsWith('X.'));
      expect(all.news, hasLength(2), reason: 'it has told what is here');
    });

    test('goes on after a bundle that is broken', () async {
      final phone = _Device(server);
      final tv = _Device(server);
      await join(phone, tv);
      phone.watch('film one');
      await phone.sync();
      server.damageLast();
      phone.watch('film two');
      await phone.sync();
      expect(await tv.sync(), SyncResult.done);
      expect(tv.titles.keys, ['film two']);
      expect(tv.memory.n, phone.memory.n);
      expect(tv.memory.newerSince, isNull);
    });

    test('of a server that lost all of it is made by two at once', () async {
      final phone = _Device(server)..watch('film one');
      final tv = _Device(server)..watch('film two');
      await join(phone, tv);
      phone.watch('film three');
      tv.watch('film four');
      server.loseAfter(0);
      await Future.wait([phone.sync(), tv.sync()]);
      final third = _Device(server);
      await join(phone, third);
      await tv.sync();
      await phone.sync();
      await third.sync();
      expect(third.titles, hasLength(4));
      expect(phone.titles, third.titles);
      expect(tv.titles, third.titles);
    });
  });

  group('the end', () {
    test('here stops what runs, at once', () async {
      final phone = _Device(server);
      final tv = _Device(server);
      await join(phone, tv);
      for (var i = 0; i < 3; i++) {
        phone.watch('film $i');
        await phone.sync();
      }
      final before = tv.seen.merges;
      final hold = tv.seen.holdsMerge = Completer();
      final round = tv.engine.round();
      while (tv.seen.merges == before) {
        await Future<void>.delayed(const Duration(milliseconds: 1));
      }
      var hasEnded = false;
      final end = tv.engine.endHere().then((_) => hasEnded = true);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(hasEnded, isFalse, reason: 'something is being written');
      hold.complete();
      await end;
      expect((await round).result, SyncResult.off);
      expect(tv.seen.merges, before + 1);
      expect(await tv.shelf.space(), isNull);
      expect(tv.shelf.memory(), isNull);
      expect(await tv.sync(), SyncResult.off);
      expect(phone.titles, hasLength(3));
    });

    test('doesn’t wait for a server that is away', () async {
      final phone = _Device(server);
      final hold = Completer<SyncAnswer>();
      final tv = _Device(server, around: (way) => _Held(way, hold));
      await join(phone, tv);
      _Held.isHolding = true;
      addTearDown(() => _Held.isHolding = false);
      final round = tv.engine.round();
      await Future<void>.delayed(const Duration(milliseconds: 5));
      await tv.engine.endHere();
      expect(await tv.shelf.space(), isNull);
      expect((await round).result, SyncResult.off);
    });

    test('takes this device off the list of the others', () async {
      final phone = _Device(server);
      final tv = _Device(server, name: 'TV');
      await join(phone, tv);
      await tv.engine.leave();
      expect(await tv.shelf.space(), isNull);
      await phone.sync();
      expect(phone.memory.others, isEmpty);
    });
  });

  test('nothing that a person has can be read on the server', () async {
    final phone = _Device(server, name: 'Kitchen')..watch('a secret film');
    final tv = _Device(server);
    await join(phone, tv);
    final secret = (await phone.shelf.space())!.toSecret();
    expect(server.bodies, isNotEmpty);
    for (final body in server.bodies) {
      expect(body, matches(RegExp(r'^[A-Za-z0-9_.-]+$')));
      for (final word in ['secret', 'Kitchen', secret]) {
        expect(body, isNot(contains(word)));
      }
    }
    expect('${await phone.shelf.space()}', 'SyncSpace');
    expect(phone.memory.toText(), isNot(contains(secret)));
  });
}

/// A way on which something happens before the first copy arrives.
final class _Between implements SyncClient {
  _Between(this._way);

  static Future<void> Function()? before;

  final SyncClient _way;

  @override
  Future<SyncAnswer> ask(
    SyncSpace space, {
    required int after,
    bool make = false,
    String? add,
    ({int upto, String body})? copy,
  }) async {
    if (copy != null) {
      final first = before;
      before = null;
      await first?.call();
    }
    return _way.ask(space, after: after, make: make, add: add, copy: copy);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// A way to a server that doesn't answer until it is given up.
final class _Held implements SyncClient {
  _Held(this._way, this._hold);

  static bool isHolding = false;

  final SyncClient _way;
  final Completer<SyncAnswer> _hold;

  @override
  void giveUp() {
    if (!_hold.isCompleted) _hold.complete(const SyncUnreachable());
  }

  @override
  Future<SyncAnswer> ask(
    SyncSpace space, {
    required int after,
    bool make = false,
    String? add,
    ({int upto, String body})? copy,
  }) => isHolding
      ? _hold.future
      : _way.ask(space, after: after, make: make, add: add, copy: copy);

  @override
  Future<SyncAnswer?> forget(SyncSpace space) => _way.forget(space);

  @override
  Future<SyncAnswer?> leave(SyncSpace space, String id, String body) =>
      _way.leave(space, id, body);

  @override
  Future<(String?, SyncAnswer?)> take(String id) => _way.take(id);
}
