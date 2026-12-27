// What becomes of settings whose address nobody knows (plan 6C, 6C-13): v2's
// without a recorded address, and those of a swap that never ended.
//
// Every value is made up, and compared with `isTrue` only.

import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show ExtensionId, ExtensionSystem;
import 'package:sky_data/sky_data.dart';
import 'package:sky_data/src/stores/extension_settings_home.dart';

const _package = 'com.example.site';
const _id = ExtensionId(ExtensionSystem.skystream, _package);
const _password = '$_package:password';

const _old = 'https://old.example/repo.json';
const _new = 'https://new.example/repo.json';

/// Not one that the import brought.
const _stranger = 'https://stranger.example/repo.json';

/// The time of the import, and of the repositories it brought.
const _import = 5000;

final class _Rig {
  _Rig() : db = AppDatabase.memory(), _at = 100000 {
    addTearDown(db.close);
  }

  final AppDatabase db;
  late final data = ExtensionDataStore(db);
  late final plugins = ExtensionPluginStore(db);
  late final catalog = ExtensionCatalogStore(db);
  int _at;

  /// An install from [from], as `SkyStreamCatalog._put` runs one: [files] is
  /// where the files are replaced.
  Future<void> install(String from, {FutureOr<void> Function()? files}) =>
      data.replacing<ExtensionCatalogApplied>(
        _id,
        repositoryUrl: from,
        install: () async {
          await files?.call();
          final now = await plugins.get(_id);
          return catalog.apply(
            ExtensionCatalogWrite(
              system: ExtensionSystem.skystream,
              at: DateTime.fromMillisecondsSinceEpoch(_at += 1000, isUtc: true),
              installs: [
                ExtensionPluginInstall(
                  id: _id,
                  expectedVersion: now?.installedVersion,
                  expectedRepositoryUrl: now?.repositoryUrl,
                  version: '${_at ~/ 1000}',
                  repositoryUrl: from,
                ),
              ],
            ),
          );
        },
        isWritten: (applied) => applied.installed.contains(_id),
      );

  Future<void> repository(String url) => ExtensionRepositoryStore(db).upsert(
    ExtensionRepository(
      system: ExtensionSystem.skystream,
      url: url,
      kind: ExtensionRepository.repositoryKind,
      state: ExtensionRepository.activeState,
      addedAt: DateTime.fromMillisecondsSinceEpoch(_import, isUtc: true),
    ),
  );

  /// A copy that v2 installed without recording an address, whose row names
  /// [row], with a password; both repositories came with the import.
  Future<void> importedWithoutAddress({String? row}) async {
    await repository(_old);
    await repository(_new);
    await plugins.setInstalled(_id, version: '1', repositoryUrl: row);
    await data.set(_password, 'pass-v2');
    await db
        .into(db.extensionData)
        .insert(stampRow(_package, (address: kImportedStamp, atMs: _import)));
  }

  /// An install from [from] that fails on a full disk, on which it can't be
  /// undone either: the files are the old ones again.
  Future<void> failOnFullDisk(String from) async {
    await expectLater(
      install(
        from,
        files: () async {
          await db.customStatement(
            'CREATE TRIGGER full_disk BEFORE INSERT ON extension_data '
            "BEGIN SELECT RAISE(ABORT, 'database or disk is full'); END",
          );
          throw const FormatException('no');
        },
      ),
      throwsFormatException,
    );
    await db.customStatement('DROP TRIGGER full_disk');
  }

  /// What a crash leaves in an install from [to], once the settings are set
  /// aside and before its row is written.
  Future<void> crashInTheMiddle({String to = _new}) async {
    final stamp = await readStamp(db, _package);
    await db.transaction(() => takeSettings(db, _id, stamp, to: to, atMs: _at));
  }

  /// What a look at the files says: they name [address], or are those that the
  /// row [isOfRow].
  Future<bool> settle({String? address, bool isOfRow = false}) =>
      data.settle(_id, files: () async => (isOfRow: isOfRow, address: address));

  Future<bool> reads(String value) async => await data.get(_password) == value;

  Future<bool> isAnywhere(String value) async =>
      [for (final row in await db.select(db.extensionData).get()) row.value]
          .contains(value);
}

void main() {
  test('a removed v2 copy without an address: the next install does not get '
      'its settings', () async {
    final rig = _Rig();
    await rig.importedWithoutAddress();
    await rig.plugins.setUninstalled(_id);
    await rig.install(_new);
    expect(await rig.reads('pass-v2'), isFalse, reason: 'nobody was asked');
    expect(await rig.data.keepsSettingsOf(_package), isTrue);
  });

  test('an install that fails gives back only what it took', () async {
    final rig = _Rig();
    // What v2 left of a copy that isn't installed: kept without an address.
    await rig.data.set(_password, 'pass-v2');
    await rig.install(_old);
    await rig.data.set(_password, 'pass-old');
    await rig.failOnFullDisk(_new);
    // The person tries again, and it fails once more, but can be undone.
    await expectLater(
      rig.install(_new, files: () => throw const FormatException('no')),
      throwsFormatException,
    );
    expect(
      await rig.reads('pass-v2'),
      isFalse,
      reason: 'the running copy is from the old address, not from v2\'s',
    );
  });

  test('nothing that is kept without an address is written over', () async {
    final rig = _Rig();
    await rig.data.set(_password, 'pass-v2');
    await rig.install(_old);
    await rig.failOnFullDisk(_new);
    await rig.data.set(_password, 'pass-typed-since');
    await rig.install(_new);
    expect(await rig.isAnywhere('pass-typed-since'), isTrue);
    expect(await rig.isAnywhere('pass-v2'), isTrue, reason: 'lost for good');
  });

  test('after a crash in a swap no yes can hand the old settings to code '
      'nobody can name', () async {
    final rig = _Rig();
    await rig.install(_old);
    await rig.data.set(_password, 'pass-old');
    // The files are the new code's, the row still names the old address.
    await rig.crashInTheMiddle();
    final (:code, home: _, :of) = await rig.data.keptOf(_id);
    expect(of, [_old]);
    expect(code, isNull);
    expect(await rig.data.useKept(_id, _old, code: code), isFalse);
    expect(await rig.reads('pass-old'), isFalse);
  });

  test('after a swap that could not be undone the old code gets its settings '
      'back, for good', () async {
    final rig = _Rig();
    await rig.install(_old);
    await rig.data.set(_password, 'pass-old');
    await rig.failOnFullDisk(_new);
    expect(await rig.data.unsettled(), {_package});
    // The old files are back, and say so.
    expect(await rig.settle(address: _old), isTrue);
    expect(await rig.reads('pass-old'), isTrue);
    expect(await rig.data.unsettled(), isEmpty);
    await rig.install(_old);
    expect(await rig.reads('pass-old'), isTrue, reason: 'signed out again');
  });

  // Second look at 6C-13, N2.
  test('what was typed after a swap that could not be undone is not lost when '
      'the old settings come back', () async {
    final rig = _Rig();
    await rig.install(_old);
    await rig.data.set(_password, 'pass-old');
    await rig.failOnFullDisk(_new);
    await rig.data.set(_password, 'pass-typed-since');
    expect(await rig.settle(address: _old), isTrue);
    expect(await rig.isAnywhere('pass-old'), isTrue);
    expect(await rig.isAnywhere('pass-typed-since'), isTrue);
  });

  // The same, for the mend of it: nothing comes back here, so nothing goes.
  test('what was typed into the new code stays in use where nothing is kept '
      'for it', () async {
    final rig = _Rig();
    await rig.install(_old);
    await rig.data.set(_password, 'pass-old');
    await rig.crashInTheMiddle();
    await rig.data.set(_password, 'pass-new');
    expect(await rig.settle(address: _new), isTrue);
    expect(await rig.reads('pass-new'), isTrue);
  });

  test('after a crash in a swap the new code gets none but its own, and going '
      'back brings the old ones back', () async {
    final rig = _Rig();
    await rig.install(_old);
    await rig.data.set(_password, 'pass-old');
    await rig.crashInTheMiddle();
    final hands = rig.data.handsOf(_package);
    expect(await rig.settle(address: _new), isTrue);
    expect(rig.data.handsOf(_package), greaterThan(hands));
    expect(await rig.reads('pass-old'), isFalse);
    final (:code, home: _, :of) = await rig.data.keptOf(_id);
    expect(code, _new);
    expect(of, [_old]);
    await rig.data.set(_password, 'pass-new');
    await rig.install(_old);
    expect(await rig.reads('pass-old'), isTrue);
    await rig.install(_new);
    expect(await rig.reads('pass-new'), isTrue);
  });

  test(
    "v2's own code, which records no address, gets v2's settings back after "
    'a swap that could not be undone, and its next update keeps them',
    () async {
      final rig = _Rig();
      await rig.importedWithoutAddress();
      await rig.failOnFullDisk(_stranger);
      expect(await rig.reads('pass-v2'), isFalse);
      expect(await rig.settle(isOfRow: true), isTrue);
      expect(await rig.reads('pass-v2'), isTrue);
      await rig.install(_old);
      expect(await rig.reads('pass-v2'), isTrue, reason: 'the first update');
    },
  );

  test('files that nobody can read settle nothing, and one that is settled '
      "isn't asked for its files", () async {
    final rig = _Rig();
    await rig.install(_old);
    await rig.data.set(_password, 'pass-old');
    var asked = 0;
    Future<({bool isOfRow, String? address})?> unread() async {
      asked++;
      return null;
    }

    expect(await rig.data.settle(_id, files: unread), isFalse);
    expect(asked, 0);
    await rig.crashInTheMiddle();
    expect(await rig.data.settle(_id, files: unread), isFalse);
    expect(asked, 1);
    expect(await rig.reads('pass-old'), isFalse);
    expect(await rig.data.unsettled(), {_package});
  });

  test('files that name neither of the two settle nothing, for a plugin may '
      'have written any address there', () async {
    final rig = _Rig();
    await rig.install(_old);
    await rig.data.set(_password, 'pass-old');
    await rig.install(_stranger);
    await rig.data.set(_password, 'pass-stranger');
    await rig.crashInTheMiddle();
    final hands = rig.data.handsOf(_package);
    for (final address in [_old, null, '', ' v2', 'not an address']) {
      expect(await rig.settle(address: address), isFalse, reason: '$address');
    }
    // Nor where a second import has written the row from them.
    expect(await rig.settle(address: _old, isOfRow: true), isFalse);
    expect(rig.data.handsOf(_package), hands, reason: 'nothing changed');
    expect(await rig.reads('pass-old'), isFalse);
    expect(await rig.data.unsettled(), {_package});
    expect(await rig.settle(address: _stranger), isTrue);
    expect(await rig.reads('pass-stranger'), isTrue);
  });

  test('two swaps in a row that never ended: the code from before the first '
      'gets its settings back', () async {
    final rig = _Rig();
    await rig.install(_old);
    await rig.data.set(_password, 'pass-old');
    await rig.crashInTheMiddle();
    // Its files say nothing yet: they couldn't be read.
    await rig.crashInTheMiddle(to: _stranger);
    expect(await rig.settle(address: _new), isFalse);
    expect(await rig.settle(address: _old), isTrue);
    expect(await rig.reads('pass-old'), isTrue);
    expect((await readStamp(rig.db, _package))?.address, _old);
  });

  test("a swap of settings nobody stamped goes back without a stamp", () async {
    final rig = _Rig();
    await rig.data.set(_password, 'pass-v2');
    await rig.crashInTheMiddle();
    expect(await rig.reads('pass-v2'), isFalse);
    expect(await rig.settle(isOfRow: true), isTrue);
    expect(await rig.reads('pass-v2'), isTrue);
    expect(await readStamp(rig.db, _package), isNull);
  });

  // 6C-13's review, N8.
  group('of a settling is told', () {
    Future<(_Rig, List<SettledSettings>)> open() async {
      final rig = _Rig();
      await rig.install(_old);
      await rig.data.set(_password, 'pass-old');
      await rig.crashInTheMiddle();
      final told = <SettledSettings>[];
      // Another store of the same database, as the catalog may have its own.
      final heard = ExtensionDataStore(rig.db).settled.listen(told.add);
      addTearDown(heard.cancel);
      return (rig, told);
    }

    test('that it changed something, once', () async {
      final (rig, told) = await open();
      await rig.settle(address: _new, isOfRow: false);
      await rig.settle(address: _new, isOfRow: false);
      await pumpEventQueue();
      expect(told, [(id: _id, hasMovedAddress: false)]);
    });

    test('nothing while the files say nothing, nor of a yes', () async {
      final (rig, told) = await open();
      await rig.settle(address: _stranger);
      await rig.settle(address: _new);
      await pumpEventQueue();
      told.clear();
      final (:code, home: _, :of) = await rig.data.keptOf(_id);
      expect(await rig.data.useKept(_id, of.single, code: code), isTrue);
      await pumpEventQueue();
      expect(told, isEmpty);
    });

    test('whether the website address came back with it, which its row says '
        'too', () async {
      final rig = _Rig();
      await rig.install(_old);
      await rig.plugins.setCustomBaseUrl(_id, 'https://mine.example');
      await rig.crashInTheMiddle();
      final told = <SettledSettings>[];
      final heard = rig.data.settled.listen(told.add);
      addTearDown(heard.cancel);
      await rig.settle(address: _old);
      await pumpEventQueue();
      expect(told, [(id: _id, hasMovedAddress: true)]);
      expect((await rig.plugins.get(_id))!.customBaseUrl != null, isTrue);
    });

    test(
      'by the install that settles it only where it writes no row',
      () async {
        final (rig, told) = await open();
        Future<void> installs(Future<void> Function() install) =>
            rig.data.replacing<void>(
              _id,
              repositoryUrl: _old,
              install: install,
              isWritten: (_) => true,
              files: () async => (isOfRow: false, address: _old),
            );
        await expectLater(
          installs(() => throw const FormatException('no')),
          throwsFormatException,
        );
        await pumpEventQueue();
        expect(told, hasLength(1));
        await rig.crashInTheMiddle();
        await installs(() async {});
        await pumpEventQueue();
        expect(told, hasLength(1), reason: 'the new row is what is told of');
      },
    );
  });

  test('an install settles first what the last one left open', () async {
    final rig = _Rig();
    await rig.install(_old);
    await rig.data.set(_password, 'pass-old');
    await rig.crashInTheMiddle();
    // The folder has the old code still, and the new one fails to come.
    await expectLater(
      rig.data.replacing<void>(
        _id,
        repositoryUrl: _new,
        install: () => throw const FormatException('no'),
        isWritten: (_) => false,
        files: () async => (isOfRow: false, address: _old),
      ),
      throwsFormatException,
    );
    expect(await rig.reads('pass-old'), isTrue);
  });

  test('a v2 copy without an address: going back brings its settings back, '
      'as the question says', () async {
    final rig = _Rig();
    await rig.importedWithoutAddress(row: _old);
    await rig.install(_new);
    expect(await rig.reads('pass-v2'), isFalse);
    await rig.install(_old);
    expect(await rig.reads('pass-v2'), isTrue, reason: 'extSwapKeeps');
  });
}
