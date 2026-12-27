/// Two devices over the real server of this repository, on this computer:
///
///     cd server && npm ci && npm start
///     SYNC_SERVER=http://127.0.0.1:8799 flutter test test/sync/own_server_test.dart
///
/// Without that address nothing here runs: what the app says and what the server
/// takes are each tested against a stand-in of the other.
library;

import 'dart:io' show Platform;

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_data/in_memory.dart';
import 'package:sky_data/sky_data.dart';
import 'package:sky_data/sync.dart';

final String? _server = Platform.environment['SYNC_SERVER'];

final class _Device {
  _Device(this.name, Dio dio) {
    engine = SyncEngine(
      client: HttpSyncClient(dio, (path) => Uri.parse('$_server$path')),
      records: records,
      shelf: shelf,
      device: () => (name: name, kind: SyncDeviceKind.phone),
      appVersion: () => '3.0.0',
      clock: DateTime.now,
      newStopwatch: Stopwatch.new,
    );
  }

  final String name;
  final InMemoryPortableRecords records = InMemoryPortableRecords();
  final InMemorySyncShelf shelf = InMemorySyncShelf();
  late final SyncEngine engine;

  void watch(String title) => records.change(
    PortableKind.title,
    title,
    {'place': 1, 'name': 'A made-up title that is $title'},
    at: DateTime.now(),
    profile: Profile.firstId,
  );

  Set<String> get titles => {
    for (final record in records.records)
      if (record.kind == PortableKind.title) record.key,
  };

  Future<SyncResult> sync() async => (await engine.round(mayPack: true)).result;
}

void main() => group(
  'over ${_server ?? 'the real server'}',
  _tests,
  skip: _server == null ? 'no SYNC_SERVER given' : null,
);

void _tests() {
  late Dio dio;
  late _Device phone;
  late _Device tv;

  setUp(() {
    dio = Dio();
    phone = _Device('Phone', dio);
    tv = _Device('TV', dio);
    addTearDown(() => dio.close(force: true));
  });

  Future<void> join() async {
    final (:code, until: _, :trouble) = await phone.engine.invite();
    expect(trouble, isNull);
    expect(await tv.engine.join(code!), isNull);
    expect(await tv.sync(), SyncResult.done);
    expect(await phone.sync(), SyncResult.done);
  }

  test('they get each other’s, now and later, and end it', () async {
    phone.watch('one');
    tv.watch('two');
    await join();
    expect(tv.titles, {'one', 'two'});
    expect(phone.titles, tv.titles);
    expect(phone.shelf.memory()!.others.single.name, 'TV');
    expect(tv.shelf.memory()!.others.single.name, 'Phone');

    tv.watch('three');
    expect(await tv.sync(), SyncResult.done);
    expect(await phone.sync(), SyncResult.done);
    expect(phone.titles, {'one', 'two', 'three'});

    expect(await phone.engine.endEverywhere(), isTrue);
    expect(await tv.sync(), SyncResult.gone);
  });

  test('five thousand titles come over', () async {
    for (var i = 0; i < 5000; i++) {
      phone.watch('title $i');
    }
    await join();
    expect(tv.titles, hasLength(5000));
    expect(await phone.engine.endEverywhere(), isTrue);
  });

  test('a code works once, and none that nobody made', () async {
    final (:code, until: _, trouble: _) = await phone.engine.invite();
    expect(await tv.engine.join('K7QM 4TXA 92RD'), SyncTrouble.wrongCode);
    expect(await tv.engine.join(code!), isNull);
    final third = _Device('Tablet', dio);
    expect(await third.engine.join(code), SyncTrouble.wrongCode);
    expect(await phone.engine.endEverywhere(), isTrue);
  });
}
