// Whose settings a SkyStream extension's are (plan 6C, 6C-13): they belong to
// the address its code came from. Every value here is made up, and none is in a
// message of an `expect`: they are compared with `isTrue` only.

import 'dart:async';

import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show ExtensionId, ExtensionSystem;
import 'package:sky_data/sky_data.dart';
import 'package:sky_data/src/db/app_database.dart';
import 'package:sky_data/src/stores/extension_data_store.dart'
    show extensionDataRow;
import 'package:sky_data/src/stores/extension_settings_home.dart';
import 'package:sky_test/sky_test.dart';

import '../support/open_file.dart';

const _package = 'com.example.site';
const _namespace = 'com_example_site';
const _id = ExtensionId(ExtensionSystem.skystream, _package);

const _old = 'https://old.example/repo.json';
const _new = 'https://new.example/repo.json';
const _third = 'https://third.example/repo.json';

/// The time of the first install; each later one is a second after.
const _start = 100000;

/// Every store over one database, and what a catalog does with them.
final class _Rig {
  _Rig(this.db)
    : data = ExtensionDataStore(db),
      plugins = ExtensionPluginStore(db),
      repositories = ExtensionRepositoryStore(db),
      catalog = ExtensionCatalogStore(db);

  factory _Rig.memory() {
    final db = AppDatabase.memory();
    addTearDown(db.close);
    return _Rig(db);
  }

  final AppDatabase db;
  final ExtensionDataStore data;
  final ExtensionPluginStore plugins;
  final ExtensionRepositoryStore repositories;
  final ExtensionCatalogStore catalog;

  int _at = _start;

  /// The write of an install of [id] from [from], over the row as it is.
  Future<ExtensionCatalogApplied> row(ExtensionId id, String from) async {
    final now = await plugins.get(id);
    return catalog.apply(
      ExtensionCatalogWrite(
        system: id.system,
        at: DateTime.fromMillisecondsSinceEpoch(_at += 1000, isUtc: true),
        installs: [
          ExtensionPluginInstall(
            id: id,
            expectedVersion: now?.installedVersion,
            expectedRepositoryUrl: now?.repositoryUrl,
            version: '${_at ~/ 1000}',
            repositoryUrl: from,
          ),
        ],
      ),
    );
  }

  /// An install of [id] from [from], as the catalog runs one: [files] is where
  /// it replaces the files.
  Future<ExtensionCatalogApplied> install(
    String from, {
    ExtensionId id = _id,
    FutureOr<void> Function()? files,
  }) => data.replacing(
    id,
    repositoryUrl: from,
    install: () async {
      await files?.call();
      return row(id, from);
    },
    isWritten: (applied) => applied.installed.contains(id),
  );

  /// Writes one setting, one stored value and one switch of [id], each
  /// with [mark] in it, and its website address.
  Future<void> use(String mark, {ExtensionId id = _id}) async {
    final package = id.id;
    final storage = ExtensionDataStore.skyStreamOwners(package).last;
    await data.set('$package:password', 'pass-$mark');
    await data.set('$storage::token', 'token-$mark');
    await data.set('$package:_provider_enabled_one', 'false');
    await plugins.setCustomBaseUrl(id, 'https://$mark.example');
  }

  /// The addresses that settings are kept for.
  Future<List<String>> kept() async => (await data.keptOf(_id)).of;

  /// Whether [id] has exactly what [use] wrote with [mark]; with null, nothing.
  Future<bool> has(String? mark, {ExtensionId id = _id}) async {
    final package = id.id;
    final storage = ExtensionDataStore.skyStreamOwners(package).last;
    final own = await data.valuesOf(package);
    final kept = await data.valuesOf(storage);
    final site = (await plugins.get(id))?.customBaseUrl;
    if (mark == null) {
      return !own.containsKey('$package:password') &&
          !own.containsKey('$package:_provider_enabled_one') &&
          !kept.containsKey('$storage::token') &&
          site == null;
    }
    return own['$package:password'] == 'pass-$mark' &&
        own['$package:_provider_enabled_one'] == 'false' &&
        kept['$storage::token'] == 'token-$mark' &&
        site == 'https://$mark.example';
  }

  /// Every key of the table with its owner.
  Future<Map<String, String?>> owners() async => {
    for (final row in await db.select(db.extensionData).get())
      row.key: row.owner,
  };

  /// The address the settings of [package] belong to, as the database has it.
  Future<String?> stampOf([String package = _package]) async =>
      (await readStamp(db, package))?.address;

  /// Adds a repository row at [url], added at [at] milliseconds.
  Future<void> repository(String url, {required int at}) => repositories.upsert(
    ExtensionRepository(
      system: ExtensionSystem.skystream,
      url: url,
      kind: ExtensionRepository.repositoryKind,
      state: ExtensionRepository.activeState,
      addedAt: DateTime.fromMillisecondsSinceEpoch(at, isUtc: true),
    ),
  );

  /// Makes the table's inserts fail with a full disk from now on.
  Future<void> fill(String table) => db.customStatement(
    'CREATE TRIGGER full_$table BEFORE INSERT ON $table '
    "BEGIN SELECT RAISE(ABORT, 'database or disk is full'); END",
  );

  Future<void> empty(String table) =>
      db.customStatement('DROP TRIGGER full_$table');
}

void main() {
  group('an install from another address', () {
    test('there and back again: each source finds its own again', () async {
      final rig = _Rig.memory();
      await rig.install(_old);
      await rig.use('old');
      await rig.data.warm();

      await rig.install(_new);
      expect(await rig.has(null), isTrue, reason: 'the new code has none');
      expect(rig.data.peek('$_package:password') == null, isTrue);
      await rig.use('new');

      await rig.install(_old);
      expect(await rig.has('old'), isTrue, reason: 'back at the old one');
      expect(
        rig.data.peek('$_package:password') == 'pass-old',
        isTrue,
        reason: 'the view holds them again',
      );

      await rig.install(_new);
      expect(await rig.has('new'), isTrue, reason: 'and at the new one');
      await rig.install(_third);
      expect(await rig.has(null), isTrue, reason: 'a third one has none');
      await rig.install(_old);
      expect(await rig.has('old'), isTrue, reason: 'from the third one back');
    });

    test('an uninstall leaves whose they are', () async {
      final rig = _Rig.memory();
      await rig.install(_old);
      await rig.use('old');
      await rig.catalog.apply(
        ExtensionCatalogWrite(
          system: ExtensionSystem.skystream,
          at: DateTime.fromMillisecondsSinceEpoch(1, isUtc: true),
          removals: [
            ExtensionPluginRemoval(
              id: _id,
              expectedVersion: (await rig.plugins.get(_id))!.installedVersion!,
            ),
          ],
        ),
      );
      expect((await rig.plugins.get(_id))?.installed ?? false, isFalse);
      expect(await rig.stampOf(), _old);

      await rig.install(_new);
      expect(await rig.has(null), isTrue);
      await rig.install(_old);
      expect(await rig.has('old'), isTrue);
    });

    test('the same address written another way is the same one', () async {
      final rig = _Rig.memory();
      await rig.install(_old);
      await rig.use('old');
      final hands = rig.data.handsOf(_package);
      for (final spelling in [
        'https://OLD.example/repo.json',
        'https://old.example/repo.json/',
        'HTTPS://old.example/repo.json',
      ]) {
        await rig.install(spelling);
        expect(await rig.has('old'), isTrue, reason: spelling);
      }
      expect(rig.data.handsOf(_package), hands, reason: 'and nothing moved');
    });

    test('the app\'s own two keys go: they are no settings', () async {
      final rig = _Rig.memory();
      await rig.install(_old);
      for (final key in ExtensionDataStore.appsOwnKeys) {
        await rig.data.set('$_package:$key', '[]');
      }
      expect(await rig.data.keepsSettingsOf(_package), isFalse);
      await rig.install(_new);
      expect(await rig.data.valuesOf(_package), isEmpty);
      await rig.install(_old);
      expect(await rig.data.valuesOf(_package), isEmpty);
    });

    test('keys of any shape come back as they were', () async {
      final rig = _Rig.memory();
      await rig.install(_old);
      final odd = {
        '$_package:': 'a',
        '$_package:a\u0000b': 'b',
        '$_package:a%2Fb/_%': 'c',
        '$_package:/kept/$_package/': 'd',
        '$_package:\u{1F600}': 'e',
        '$_namespace::': 'f',
        '$_namespace::x\u0000': 'g',
        '$_namespace::a:b::c': 'h',
      };
      for (final MapEntry(:key, :value) in odd.entries) {
        await rig.data.set(key, value);
      }
      await rig.install(_new);
      expect(await rig.data.valuesOf(_package), isEmpty);
      expect(await rig.data.valuesOf(_namespace), isEmpty);
      await rig.install(_old);
      final back = {
        ...await rig.data.valuesOf(_package),
        ...await rig.data.valuesOf(_namespace),
      };
      expect(back.keys.toSet(), odd.keys.toSet());
      expect(odd.keys.every((key) => back[key] == odd[key]), isTrue);
    });

    test('leaves what another extension has', () async {
      final rig = _Rig.memory();
      const other = ExtensionId(
        ExtensionSystem.skystream,
        'com.example.site.two',
      );
      await rig.install(_old);
      await rig.install(_old, id: other);
      await rig.use('one');
      await rig.use('two', id: other);
      await rig.data.setOwned('nuvio/one', 'x', owner: 'nuvio/one');
      await rig.install(_new);
      expect(await rig.has(null), isTrue);
      expect(await rig.has('two', id: other), isTrue);
      expect(await rig.data.get('nuvio/one') == 'x', isTrue);
    });
  });

  group('what is set aside', () {
    late _Rig rig;
    setUp(() async {
      rig = _Rig.memory();
      await rig.data.warm();
      await rig.install(_old);
      await rig.use('old');
      await rig.install(_new);
    });

    test('is read by nobody', () async {
      final kept = [
        for (final key in (await rig.owners()).keys)
          if (isKeptKey(key)) key,
      ];
      expect(kept, hasLength(greaterThanOrEqualTo(5)));
      final again = ExtensionDataStore(rig.db);
      await again.warm();
      for (final key in kept) {
        for (final store in [rig.data, again]) {
          expect(store.peek(key) == null, isTrue, reason: 'the view');
          expect(await store.get(key) == null, isTrue, reason: 'a read');
        }
      }
      expect(await rig.data.valuesOf(keptOwnerOf(_package)), isEmpty);
      expect(await rig.data.valuesOf(_package), isEmpty);
      expect(await rig.data.valuesOf(_namespace), isEmpty);
      expect(await rig.data.providersOff.first, isEmpty);
      for (final prefix in ['/', '/kept/', '/from/']) {
        expect(await rig.data.keysUnder(prefix), isEmpty, reason: prefix);
      }
    });

    test('is written by nobody', () async {
      for (final key in ['/kept/$_package//x', '/from/$_package']) {
        expect(() => rig.data.set(key, 'x'), throwsArgumentError);
        expect(
          () => rig.data.setOwned(key, 'x', owner: 'nuvio/x'),
          throwsArgumentError,
        );
        var asked = false;
        expect(
          () => rig.data.change(key, (old) {
            asked = true;
            return null;
          }),
          throwsArgumentError,
        );
        expect(asked, isFalse, reason: 'what is kept is told to nobody');
      }
      expect(await rig.stampOf(), _new);
    });

    test(
      'counts and goes with "Delete its settings", every address of it',
      () async {
        await rig.use('new');
        await rig.install(_third);
        await rig.use('third');
        expect(await rig.data.keepsSettingsOf(_package), isTrue);
        await rig.data.removeSettingsOf(_package);
        expect(await rig.data.keepsSettingsOf(_package), isFalse);
        expect(await rig.owners(), isEmpty, reason: 'the stamp too');
        for (final from in [_old, _new, _third]) {
          await rig.install(from);
          final own = await rig.data.valuesOf(_package);
          expect(own, isEmpty);
        }
      },
    );

    test('alone it is reason enough to ask', () async {
      expect(await rig.data.valuesOf(_package), isEmpty);
      expect(await rig.data.keepsSettingsOf(_package), isTrue);
      expect(await rig.data.keepsSettingsOf('com.example.none'), isFalse);
    });
  });

  // What a removed repository leaves is all but this (plan 6C, 6C-14).
  group('what belongs to a repository that is still followed', () {
    Future<_Rig> both() async {
      final rig = _Rig.memory();
      await rig.install(_old);
      await rig.use('old');
      await rig.install(_new);
      return rig;
    }

    Future<bool> counts(_Rig rig, List<String> butFor) async =>
        (await rig.data.keepingSettings([
          _package,
        ], butFor: butFor)).contains(_package);

    test('set aside for its copy, is not counted and stays', () async {
      final rig = await both();
      // Another spelling of the address is the same one.
      const followed = ['HTTPS://Old.example/repo.json'];
      expect(await counts(rig, const []), isTrue);
      expect(await counts(rig, followed), isFalse);
      await rig.use('new');
      expect(await counts(rig, followed), isTrue);

      await rig.data.removeSettingsOf(_package, butFor: followed);
      expect(await rig.has(null), isTrue);
      expect(await rig.stampOf(), isNull);
      expect(await rig.kept(), hasLength(1));
      expect(await counts(rig, followed), isFalse);
      await rig.install(_old);
      expect(await rig.has('old'), isTrue);
    });

    test('in use of its copy, is not counted and stays', () async {
      final rig = await both();
      await rig.use('new');
      expect(await counts(rig, [_new]), isTrue, reason: 'the old one\'s');
      expect(await counts(rig, [_new, _old]), isFalse);

      await rig.data.removeSettingsOf(_package, butFor: [_new]);
      expect(await rig.has('new'), isTrue);
      expect(await rig.stampOf(), _new);
      expect(await rig.kept(), isEmpty);
      expect(await counts(rig, [_new]), isFalse);
    });

    test('its website address too', () async {
      final rig = _Rig.memory();
      await rig.install(_old);
      await rig.plugins.setCustomBaseUrl(_id, 'https://own.example');
      expect(await counts(rig, const []), isTrue);
      expect(await counts(rig, [_old]), isFalse);
      await rig.data.removeSettingsOf(_package, butFor: [_old]);
      expect((await rig.plugins.get(_id))?.customBaseUrl, isNotNull);
      await rig.data.removeSettingsOf(_package, butFor: [_new]);
      expect((await rig.plugins.get(_id))?.customBaseUrl, isNull);
      expect(await counts(rig, const []), isFalse);
    });
  });

  group('two names with one storage in v2', () {
    const dots = ExtensionId(ExtensionSystem.skystream, 'com.foo.bar');
    const dash = ExtensionId(ExtensionSystem.skystream, 'com.foo-bar');
    const line = ExtensionId(ExtensionSystem.skystream, 'com_foo_bar');
    const names = [dots, dash, line];

    test('have one each', () {
      expect(ExtensionDataStore.skyStreamOwners(dots.id), [
        'com.foo.bar',
        'com_foo_bar',
      ]);
      expect(ExtensionDataStore.skyStreamOwners(dash.id), [
        'com.foo-bar',
        'com.foo-bar/',
      ]);
      expect(ExtensionDataStore.skyStreamOwners(line.id), [
        'com_foo_bar',
        'com_foo_bar/',
      ]);
      expect(ExtensionDataStore.isAnothersStorage(line.id), isTrue);
      expect(ExtensionDataStore.isAnothersStorage(dots.id), isFalse);
      expect(ExtensionDataStore.isAnothersStorage('site'), isFalse);
    });

    test('installed side by side, none reads the others\'', () async {
      final rig = _Rig.memory();
      for (final (at, id) in names.indexed) {
        await rig.install(_old, id: id);
        expect(await rig.has(null, id: id), isTrue, reason: id.id);
        await rig.use('n$at', id: id);
      }
      for (final (at, id) in names.indexed) {
        expect(await rig.has('n$at', id: id), isTrue, reason: id.id);
      }
    });

    for (final gone in names) {
      test('"Delete its settings" of ${gone.id} leaves the others\'', () async {
        final rig = _Rig.memory();
        for (final (at, id) in names.indexed) {
          await rig.install(_old, id: id);
          await rig.use('n$at', id: id);
        }
        await rig.data.removeSettingsOf(gone.id);
        for (final (at, id) in names.indexed) {
          final storage = ExtensionDataStore.skyStreamOwners(id.id).last;
          final values = [
            await rig.data.get('${id.id}:password') == 'pass-n$at',
            await rig.data.get('$storage::token') == 'token-n$at',
          ];
          expect(values, [id != gone, id != gone], reason: id.id);
          expect(
            await rig.data.keepsSettingsOf(id.id),
            id != gone,
            reason: id.id,
          );
        }
      });

      test('a swap of ${gone.id} leaves the others\'', () async {
        final rig = _Rig.memory();
        for (final (at, id) in names.indexed) {
          await rig.install(_old, id: id);
          await rig.use('n$at', id: id);
        }
        await rig.install(_new, id: gone);
        for (final (at, id) in names.indexed) {
          expect(
            await rig.has(id == gone ? null : 'n$at', id: id),
            isTrue,
            reason: id.id,
          );
        }
        await rig.install(_old, id: gone);
        for (final (at, id) in names.indexed) {
          expect(await rig.has('n$at', id: id), isTrue, reason: id.id);
        }
      });
    }
  });

  group('settings that came from v2', () {
    /// A copy v2 left: a row, its settings, and [stamp] as the import wrote it.
    Future<_Rig> imported(SettingsStamp? stamp, {String? from = _old}) async {
      final rig = _Rig.memory();
      await rig.repository(_old, at: 5000);
      await rig.plugins.setInstalled(_id, version: '1', repositoryUrl: from);
      await rig.use('v2');
      if (stamp != null) {
        await rig.db
            .into(rig.db.extensionData)
            .insert(stampRow(_package, stamp));
      }
      return rig;
    }

    test('with an address: only that one\'s code keeps them', () async {
      final rig = await imported((address: _old, atMs: 5000));
      await rig.install(_old);
      expect(await rig.has('v2'), isTrue, reason: 'its update');
      await rig.repository(_new, at: 5000);
      await rig.install(_new);
      expect(await rig.has(null), isTrue, reason: 'another\'s update');
      await rig.install(_old);
      expect(await rig.has('v2'), isTrue);
    });

    test('without one: a repository of the import keeps them, once', () async {
      final rig = await imported((address: kImportedStamp, atMs: 5000));
      await rig.repository(_new, at: 5000);
      await rig.install(_old);
      expect(await rig.has('v2'), isTrue);
      expect(await rig.stampOf(), _old);
      await rig.install(_new);
      expect(await rig.has(null), isTrue, reason: 'they are stamped by then');
    });

    test('without one: a repository added since is a stranger', () async {
      final rig = await imported((
        address: kImportedStamp,
        atMs: 5000,
      ), from: null);
      await rig.repository(_new, at: 5001);
      await rig.install(_new);
      expect(await rig.has(null), isTrue);
      expect(await rig.data.keepsSettingsOf(_package), isTrue);
      await rig.install(_old);
      expect(
        await rig.has(null),
        isTrue,
        reason: 'they are set aside without an address',
      );
    });

    // A code can lead elsewhere tomorrow.
    test(
      'without one: a repository of the import that was removed is a stranger '
      'when it is back by its other address, and by its own it is none',
      () async {
        for (final (back, isOwn) in [(_new, false), (_old, true)]) {
          final rig = await imported((
            address: kImportedStamp,
            atMs: 5000,
          ), from: null);
          // The one is a short code that leads to the other.
          Future<void> write(String url, String state) => rig.catalog.apply(
            ExtensionCatalogWrite(
              system: ExtensionSystem.skystream,
              at: DateTime.fromMillisecondsSinceEpoch(9000, isUtc: true),
              states: {url: state},
              leadsTo: {url: removedKeyOf(url == _old ? _new : _old)},
            ),
          );
          await write(_old, ExtensionRepository.removedState);
          await write(back, ExtensionRepository.activeState);
          await rig.install(back);
          expect(await rig.has(isOwn ? 'v2' : null), isTrue, reason: back);
        }
      },
    );

    test('without one: a swap to another one than the row names leaves them '
        'behind', () async {
      final rig = await imported((address: kImportedStamp, atMs: 5000));
      await rig.repository(_new, at: 5000);
      await rig.install(_new);
      expect(await rig.has(null), isTrue, reason: 'as its question says');
      expect(await rig.kept(), [_old]);
      await rig.install(_old);
      expect(
        await rig.has('v2'),
        isTrue,
        reason: 'and as it says of going back',
      );
    });

    // 6C-13's review, N6: `home` is where going back brings them back from.
    test('without one: their home is the repository its row names, where that '
        'came with the import', () async {
      final rig = await imported((address: kImportedStamp, atMs: 5000));
      final (:code, :home, :of) = await rig.data.keptOf(_id);
      expect((code, home, of.length), (null, _old, 0));
      await rig.repository(_new, at: 5000);
      await rig.install(_new);
      expect((await rig.data.keptOf(_id)).home, _new);
      await rig.install(home!);
      expect(await rig.has('v2'), isTrue);
    });

    for (final (what, stamp, from, addedAt) in <(String, int, String?, int)>[
      ('names a repository added since', 5000, _new, 5001),
      ('names none', 5000, null, 5000),
    ]) {
      test(
        'without one: nobody knows their home where its row $what',
        () async {
          final rig = await imported((
            address: kImportedStamp,
            atMs: stamp,
          ), from: from);
          await rig.repository(_new, at: addedAt);
          expect((await rig.data.keptOf(_id)).home == null, isTrue);
          // And it is so: another copy comes, and going back brings nothing.
          await rig.install(_third);
          await rig.install(from ?? _old);
          expect(await rig.has(null), isTrue);
        },
      );
    }

    test('with an address: that one is their home', () async {
      final rig = await imported((address: _old, atMs: 5000));
      expect((await rig.data.keptOf(_id)).home, _old);
    });

    test('of something not installed: set aside at the next install', () async {
      final rig = _Rig.memory();
      await rig.data.set('$_package:password', 'pass-v2');
      await rig.data.set('$_namespace::token', 'token-v2');
      await rig.install(_old);
      expect(await rig.has(null), isTrue);
      expect(await rig.data.keepsSettingsOf(_package), isTrue);
      final kept = [
        for (final key in (await rig.owners()).keys)
          if (key.startsWith('/kept/')) key,
      ];
      expect(
        kept,
        unorderedEquals([
          '/kept/$_package//$_package:password',
          '/kept/$_package//$_namespace::token',
        ]),
      );
    });

    test('a copy of a build from before the stamp goes by its row', () async {
      final same = await imported(null);
      await same.install(_old);
      expect(await same.has('v2'), isTrue);
      final other = await imported(null);
      await other.install(_new);
      expect(await other.has(null), isTrue);
    });

    test('the import moves a storage to its own name', () async {
      final rig = _Rig.memory();
      await rig.db
          .into(rig.db.extensionData)
          .insert(
            extensionDataRow(
              'com_foo_bar::token',
              'token-v2',
              updatedAtMs: 1,
              owner: 'com_foo_bar',
            ),
          );
      await rig.db
          .into(rig.db.extensionData)
          .insert(
            extensionDataRow(
              'com_foo_bar:password',
              'pass-v2',
              updatedAtMs: 1,
              owner: 'com_foo_bar',
            ),
          );
      await adoptStorage(rig.db, 'com.foo-bar');
      expect(await rig.data.get('com.foo-bar/::token') == 'token-v2', isTrue);
      expect(await rig.owners(), {
        'com.foo-bar/::token': 'com.foo-bar/',
        'com_foo_bar:password': 'com_foo_bar',
      });
    });
  });

  group('settings that are kept, which the person takes', () {
    test(
      'are listed by their address, and read by nobody until then',
      () async {
        final rig = _Rig.memory();
        await rig.data.set('$_package:password', 'pass-v2');
        await rig.install(_old);
        expect(await rig.kept(), ['']);
        await rig.use('old');
        await rig.install(_new);
        expect(await rig.kept(), ['', _old]);
        expect((await rig.data.keptOf(_id)).code, _new);
        const other = ExtensionId(ExtensionSystem.skystream, 'com.example');
        expect((await rig.data.keptOf(other)).of, isEmpty);
        expect(await rig.has(null), isTrue);
      },
    );

    test('become those of the code that is there, whose own go', () async {
      final rig = _Rig.memory();
      await rig.install(_old);
      await rig.use('old');
      await rig.install(_new);
      await rig.use('new');
      await rig.data.set('$_package:more', 'x');
      await rig.data.warm();
      final hands = rig.data.handsOf(_package);

      expect(await rig.data.useKept(_id, _old, code: _new), isTrue);
      expect(await rig.has('old'), isTrue);
      expect(await rig.data.get('$_package:more') == null, isTrue);
      expect(rig.data.peek('$_package:password') == 'pass-old', isTrue);
      expect(rig.data.handsOf(_package), hands + 2);
      expect(await rig.stampOf(), _new, reason: 'they are its own from now');
      expect(await rig.kept(), isEmpty);

      await rig.install(_old);
      expect(await rig.has(null), isTrue, reason: 'handed over, not copied');
      await rig.install(_new);
      expect(await rig.has('old'), isTrue);
    });

    test('where there are none, or on a full disk, nothing changes', () async {
      final rig = _Rig.memory();
      await rig.install(_old);
      await rig.use('old');
      await rig.install(_new);
      await rig.use('new');
      final hands = rig.data.handsOf(_package);
      expect(await rig.data.useKept(_id, _third, code: _new), isFalse);
      expect(await rig.has('new'), isTrue);
      expect(rig.data.handsOf(_package), hands, reason: 'the copy runs on');

      await rig.db.customStatement(
        'CREATE TRIGGER full_kept BEFORE UPDATE ON extension_data '
        "BEGIN SELECT RAISE(ABORT, 'database or disk is full'); END",
      );
      await expectLater(
        rig.data.useKept(_id, _old, code: _new),
        throwsA(anything),
      );
      await rig.db.customStatement('DROP TRIGGER full_kept');
      expect(await rig.has('new'), isTrue);
      expect(await rig.kept(), [_old]);
    });

    test('are not handed to other code than the person said yes to', () async {
      final rig = _Rig.memory();
      await rig.install(_old);
      await rig.use('old');
      await rig.install(_new);
      expect((await rig.data.keptOf(_id)).code, _new);
      // A mirror's version comes while the question is open.
      await rig.install(_third);
      final hands = rig.data.handsOf(_package);
      expect(await rig.data.useKept(_id, _old, code: _new), isFalse);
      expect(await rig.data.useKept(_id, _old, code: null), isFalse);
      expect(await rig.has(null), isTrue);
      expect(await rig.kept(), [_old]);
      expect(rig.data.handsOf(_package), hands);
      expect(await rig.data.useKept(_id, _old, code: _third), isTrue);
      expect(await rig.has('old'), isTrue);
    });
  });

  group('an install that doesn\'t end well', () {
    test('one that fails gives them back, and says why itself', () async {
      final rig = _Rig.memory();
      await rig.data.warm();
      await rig.install(_old);
      await rig.use('old');
      await expectLater(
        rig.install(_new, files: () => throw const FormatException('no')),
        throwsFormatException,
      );
      expect(await rig.has('old'), isTrue);
      expect(rig.data.peek('$_package:password') == 'pass-old', isTrue);
      expect(await rig.stampOf(), _old);
      expect(
        (await rig.owners()).keys.where((key) => key.startsWith('/kept/')),
        isEmpty,
      );
    });

    test('one that writes no row gives them back', () async {
      final rig = _Rig.memory();
      await rig.install(_old);
      await rig.use('old');
      final applied = await rig.data.replacing(
        _id,
        repositoryUrl: _new,
        install: () async => const ExtensionCatalogApplied(),
        isWritten: (applied) => applied.installed.contains(_id),
      );
      expect(applied.installed, isEmpty);
      expect(await rig.has('old'), isTrue);
      expect(await rig.stampOf(), _old);
    });

    test('one that fails once its row is written has its own', () async {
      final rig = _Rig.memory();
      await rig.install(_old);
      await rig.use('old');
      await expectLater(
        rig.data.replacing<ExtensionCatalogApplied>(
          _id,
          repositoryUrl: _new,
          install: () async {
            await rig.row(_id, _new);
            throw const FormatException('after the row');
          },
          isWritten: (_) => true,
        ),
        throwsFormatException,
      );
      expect(await rig.stampOf(), _new);
      expect(await rig.has(null), isTrue);
      await rig.install(_old);
      expect(await rig.has('old'), isTrue);
    });

    test('settings nobody stamped go back without a stamp', () async {
      final rig = _Rig.memory();
      await rig.data.set('$_package:password', 'pass-v2');
      await expectLater(
        rig.install(_new, files: () => throw const FormatException('no')),
        throwsFormatException,
      );
      expect(await rig.owners(), {'$_package:password': _package});
    });

    // A process that ends here: the files are the new code's, the row isn't
    // written, and nothing is undone. The next start is a new store.
    test('a crash between the files and the row gives the new code nothing, '
        'and loses nothing', () async {
      final file = openFile('crash.db');
      final rig = _Rig(file);
      await rig.install(_old);
      await rig.use('old');
      final reached = Completer<void>();
      final never = Completer<void>();
      unawaited(
        rig
            .install(
              _new,
              files: () {
                reached.complete();
                return never.future;
              },
            )
            .then((_) {}, onError: (_) {}),
      );
      await reached.future;

      final next = _Rig(file);
      expect(await next.data.get('$_package:password') == null, isTrue);
      expect(await next.data.get('$_namespace::token') == null, isTrue);
      expect((await next.plugins.get(_id))?.customBaseUrl == null, isTrue);
      expect(await next.data.unsettled(), {
        _package,
      }, reason: 'nobody\'s, for now');
      final rows = await next.owners();
      final kept = [
        for (final key in rows.keys)
          if (key.startsWith('/kept/')) key,
      ];
      expect(kept, hasLength(4));

      // Installed again from either address, each has what is its own.
      await next.install(_new);
      expect(await next.has(null), isTrue);
      await next.install(_old);
      expect(await next.has('old'), isTrue);
    });

    test('a full disk at the install\'s row gives them back', () async {
      final rig = _Rig.memory();
      await rig.install(_old);
      await rig.use('old');
      await rig.db.customStatement(
        'CREATE TRIGGER full_row BEFORE UPDATE OF installed_version '
        'ON extension_plugins '
        "BEGIN SELECT RAISE(ABORT, 'database or disk is full'); END",
      );
      await expectLater(rig.install(_new), throwsA(anything));
      expect(await rig.has('old'), isTrue);
      expect(await rig.stampOf(), _old);
      await rig.db.customStatement('DROP TRIGGER full_row');
      await rig.install(_new);
      expect(await rig.has(null), isTrue);
    });

    test('a full disk before the files leaves all as it was', () async {
      final rig = _Rig.memory();
      await rig.install(_old);
      await rig.use('old');
      await rig.fill('extension_data');
      var replaced = false;
      await expectLater(
        rig.install(_new, files: () => replaced = true),
        throwsA(anything),
      );
      expect(replaced, isFalse, reason: 'no file was replaced');
      expect(await rig.has('old'), isTrue);
      expect(await rig.stampOf(), _old);
      await rig.empty('extension_data');
      await rig.install(_new);
      expect(await rig.has(null), isTrue);
      await rig.install(_old);
      expect(await rig.has('old'), isTrue);
    });

    test('one that fails on a disk still full keeps them set aside', () async {
      final rig = _Rig.memory();
      await rig.install(_old);
      await rig.use('old');
      await expectLater(
        rig.install(
          _new,
          files: () async {
            await rig.fill('extension_data');
            throw const FormatException('no');
          },
        ),
        throwsFormatException,
      );
      expect(await rig.has(null), isTrue, reason: 'nobody\'s');
      expect(await rig.data.keepsSettingsOf(_package), isTrue);
      await rig.empty('extension_data');
      await rig.install(_old);
      expect(await rig.has('old'), isTrue, reason: 'its own address again');
    });
  });

  group('the running copy', () {
    test(
      'what it wrote before goes along, what it writes after is dropped',
      () async {
        final rig = _Rig.memory();
        await rig.install(_old);
        await rig.use('old');
        final hands = rig.data.handsOf(_package);
        bool stillMine() => rig.data.handsOf(_package) == hands;

        final before = rig.data.set(
          '$_package:late',
          'before',
          onlyIf: stillMine,
        );
        final swap = rig.install(
          _new,
          files: () {
            // The old code's slot goes on, while its files are replaced.
            unawaited(
              rig.data.set('$_package:late', 'during', onlyIf: stillMine),
            );
          },
        );
        await before;
        await swap;
        await rig.data.set('$_package:late', 'after', onlyIf: stillMine);
        expect(await rig.data.get('$_package:late') == null, isTrue);

        await rig.install(_old);
        expect(await rig.data.get('$_package:late') == 'before', isTrue);
      },
    );

    test(
      'the number tells every store over the database, twice a change',
      () async {
        final rig = _Rig.memory();
        final other = ExtensionDataStore(rig.db);
        await rig.install(_old);
        final before = other.handsOf(_package);
        await rig.install(_old);
        expect(other.handsOf(_package), before, reason: 'an update of its own');
        int? during;
        int? withItsRow;
        await rig.data.replacing(
          _id,
          repositoryUrl: _new,
          install: () async {
            during = other.handsOf(_package);
            final applied = await rig.row(_id, _new);
            withItsRow = other.handsOf(_package);
            return applied;
          },
          isWritten: (applied) => applied.installed.contains(_id),
        );
        expect(during, before + 1);
        expect(other.handsOf(_package), before + 2);
        // Whoever follows the rows opens the new code from here on.
        expect(withItsRow, before + 2, reason: 'and none after its row');
        expect(other.handsOf('com.example.other'), 0);
      },
    );

    test('a form\'s save of what another source had is refused', () async {
      final rig = _Rig.memory();
      await rig.install(_old);
      await rig.use('old');
      final hands = rig.data.handsOf(_package);
      await rig.install(_new);
      await expectLater(
        rig.data.saveForm(
          _id,
          {'password': 'pass-typed'},
          address: (url: 'https://typed.example'),
          hands: hands,
        ),
        throwsStateError,
      );
      expect(await rig.has(null), isTrue);
      await rig.data.saveForm(
        _id,
        {'password': 'pass-typed'},
        address: (url: 'https://typed.example'),
        hands: rig.data.handsOf(_package),
      );
      expect(await rig.data.get('$_package:password') == 'pass-typed', isTrue);
    });
  });

  test(
    'an extension with 5,000 stored keys doesn\'t hold the isolate',
    () async {
      final file = openFile('many.db');
      final rig = _Rig(file);
      await rig.install(_old);
      final value = 'v' * 512;
      await file.batch((b) {
        b.insertAll(file.extensionData, [
          for (var i = 0; i < 5000; i++)
            ExtensionDataCompanion.insert(
              key: '$_namespace::key$i',
              owner: const Value(_namespace),
              value: value,
              updatedAtMs: 1,
            ),
        ]);
      });
      await rig.data.warm();
      final gap = await lowestMaxHold(() async {
        await rig.install(_new);
        await rig.install(_old);
      });
      expect(gap, lessThan(kFrameBudget));
      expect(await rig.data.valuesOf(_namespace), hasLength(5000));
      expect(rig.data.peek('$_namespace::key4999') == value, isTrue);
    },
  );
}
