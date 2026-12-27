// What a person is to be told of an extension's source that a pass changed by
// itself (plan 6C, 6C-13c), as the stores keep it: `ExtensionDataStore.
// newSources`.
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show ExtensionId, ExtensionSystem;
import 'package:sky_data/sky_data.dart';

const _package = 'com.example.one';
const _id = ExtensionId(ExtensionSystem.skystream, _package);
const _old = 'https://old.example/k3y7q2m9x/repo.json';
const _new = 'https://new.example/k3y7q2m9x/repo.json';

/// What a hub knows [_new] by. It has nothing of the address.
const _token = '0123456789abcdef';

final class _Rig {
  _Rig(this.db)
    : data = ExtensionDataStore(db),
      plugins = ExtensionPluginStore(db),
      catalog = ExtensionCatalogStore(db);

  factory _Rig.memory() {
    final db = AppDatabase.memory();
    addTearDown(db.close);
    return _Rig(db);
  }

  final AppDatabase db;
  final ExtensionDataStore data;
  final ExtensionPluginStore plugins;
  final ExtensionCatalogStore catalog;

  static final _at = DateTime.utc(2026, 12, 24);

  /// An install or an update from [from]; [tellAs] for a pass's.
  Future<void> install(
    String from, {
    String? tellAs,
    String version = '2',
  }) async {
    final now = await plugins.get(_id);
    await catalog.apply(
      ExtensionCatalogWrite(
        system: ExtensionSystem.skystream,
        at: _at,
        installs: [
          ExtensionPluginInstall(
            id: _id,
            expectedVersion: now?.installedVersion,
            expectedRepositoryUrl: now?.repositoryUrl,
            version: version,
            repositoryUrl: from,
            tellAs: tellAs,
          ),
        ],
      ),
    );
  }

  Future<void> move({required String? to, String? tellAs}) async {
    final now = await plugins.get(_id);
    await catalog.apply(
      ExtensionCatalogWrite(
        system: ExtensionSystem.skystream,
        at: _at,
        moves: [
          ExtensionSourceMove(
            id: _id,
            from: now?.repositoryUrl,
            to: to,
            tellAs: tellAs,
          ),
        ],
      ),
    );
  }

  Future<void> there({String? from = _old}) =>
      plugins.setInstalled(_id, version: '1', repositoryUrl: from);

  Future<Map<String, String>> get told => data.newSources.first;
}

void main() {
  group('is kept, once a pass by itself', () {
    test('moved its source', () async {
      final rig = _Rig.memory();
      await rig.there();
      expect(await rig.told, isEmpty);
      await rig.move(to: _new, tellAs: _token);
      expect(await rig.told, {_package: _token});
    });

    test('found the source of a copy that had none', () async {
      final rig = _Rig.memory();
      await rig.there(from: null);
      await rig.move(to: _new, tellAs: _token);
      expect(await rig.told, {_package: _token});
    });

    test('installed its next version from another one', () async {
      final rig = _Rig.memory();
      await rig.there();
      await rig.install(_new, tellAs: _token);
      expect(await rig.told, {_package: _token});
      // The next one from there says nothing new, and takes nothing back.
      await rig.install(_new, tellAs: _token, version: '3');
      expect(await rig.told, {_package: _token});
    });
  });

  group('is not kept', () {
    test('of an update from its own source, though it is written another '
        'way', () async {
      final rig = _Rig.memory();
      await rig.there();
      await rig.install('$_old/', tellAs: _token);
      await rig.move(to: _old, tellAs: _token);
      expect(await rig.told, isEmpty);
    });

    test('of what a person did', () async {
      final rig = _Rig.memory();
      await rig.there();
      await rig.install(_new);
      await rig.move(to: _old);
      expect(await rig.told, isEmpty);
    });

    for (final (what, act) in <(String, Future<void> Function(_Rig rig))>[
      ('the person took another copy', (rig) => rig.install(_old)),
      ('a removal of its repository moved it', (rig) => rig.move(to: _old)),
      ('it has no source any more', (rig) => rig.move(to: null)),
      (
        'it was removed',
        (rig) => rig.catalog.apply(
          ExtensionCatalogWrite(
            system: ExtensionSystem.skystream,
            at: DateTime.utc(2026, 12, 24),
            removals: const [
              ExtensionPluginRemoval(id: _id, expectedVersion: '1'),
            ],
          ),
        ),
      ),
      (
        'its settings were deleted',
        (rig) => rig.data.removeSettingsOf(_package),
      ),
    ]) {
      test('any more once $what', () async {
        final rig = _Rig.memory();
        await rig.there();
        await rig.move(to: _new, tellAs: _token);
        await act(rig);
        expect(await rig.told, isEmpty);
      });
    }
  });

  test('outlives the end of the app, until the person has seen it', () async {
    final folder = Directory.systemTemp.createTempSync('new_sources');
    addTearDown(() => folder.deleteSync(recursive: true));
    final file = File('${folder.path}/one.sqlite');
    final first = AppDatabase(NativeDatabase(file));
    final before = _Rig(first);
    await before.there();
    await before.move(to: _new, tellAs: _token);
    await first.close();

    final second = AppDatabase(NativeDatabase(file));
    addTearDown(second.close);
    final after = _Rig(second);
    expect(await after.told, {_package: _token});
    await after.data.sawSources({_package: _token});
    expect(await after.told, isEmpty);
  });

  test(
    'what was seen of one that has changed again since is not that',
    () async {
      final rig = _Rig.memory();
      await rig.there();
      await rig.move(to: _new, tellAs: _token);
      await rig.data.sawSources({_package: 'fedcba9876543210'});
      expect(await rig.told, {_package: _token});
    },
  );

  test('a listener is told of each change, and of no other write', () async {
    final rig = _Rig.memory();
    await rig.there();
    final told = <Map<String, String>>[];
    final heard = rig.data.newSources.listen(told.add);
    addTearDown(heard.cancel);
    await pumpEventQueue();
    await rig.data.set('$_package:quality', 'high');
    await pumpEventQueue();
    await rig.move(to: _new, tellAs: _token);
    await pumpEventQueue();
    await rig.data.sawSources({_package: _token});
    await pumpEventQueue();
    expect(told, [
      <String, String>{},
      {_package: _token},
      <String, String>{},
    ]);
  });

  test(
    'is no setting: nobody reads it, writes it, or is asked about it',
    () async {
      final rig = _Rig.memory();
      await rig.there();
      await rig.move(to: _new, tellAs: _token);
      const key = '/moved/$_package';
      final rows = await rig.db.select(rig.db.extensionData).get();
      expect([for (final row in rows) row.key], [key]);
      expect(rows.single.value, _token);
      await rig.data.warm();
      expect(await rig.data.get(key), isNull);
      expect(rig.data.peek(key), isNull);
      expect(() => rig.data.set(key, 'x'), throwsArgumentError);
      expect(await rig.data.keepsSettingsOf(_package), isFalse);
    },
  );
}
