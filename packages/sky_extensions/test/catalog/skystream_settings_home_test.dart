// Whose settings a SkyStream extension has after each way its code can come
// from another address than before (plan 6C, 6C-13; the table of 6C-7's
// review), and of which of them a person is told (6C-13c), over a database and
// folders. Two hosts offer the same package name.
// Every value here is made up; they are compared with `isTrue` only.

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_data/sky_data.dart';
import 'package:sky_extensions/sky_extensions.dart';

import 'catalog_race_rig.dart';
import 'catalog_rig.dart' show FakeAnswer;

const _a = 'a.test';
const _b = 'b.test';
const _package = 'com.example.same';
const _namespace = 'com_example_same';

/// Two repositories that offer the same package at version 1, both read.
Future<SkyStreamRace> _rig({bool mirrors = false}) async {
  final rig = SkyStreamRace();
  if (mirrors) rig.mirrorOf[_b] = _a;
  for (final (position, host) in [_a, _b].indexed) {
    rig.packages[host] = _package;
    await rig.seed(host, position: position);
    rig.serve(host);
  }
  return rig;
}

extension on SkyStreamRace {
  ExtensionDataStore get data => ExtensionDataStore(stores.db);

  /// The catalog, for what its extensions keep.
  CatalogData get keeper => catalog as CatalogData;

  /// Writes a password, a stored token, a switch and the person's website
  /// address, each with [mark] in it.
  Future<void> use(String mark) async {
    await data.set('$_package:password', 'pass-$mark');
    await data.set('$_namespace::token', 'token-$mark');
    await data.set('$_package:_provider_enabled_one', 'false');
    await stores.plugins.setCustomBaseUrl(one(_a), 'https://$mark.example');
  }

  /// Whether the extension has all [use] wrote with [mark], and with null
  /// nothing.
  Future<bool> has(String? mark) async {
    final own = {
      ...await data.valuesOf(_package),
      ...await data.valuesOf(_namespace),
    };
    final address = (await plugin(_a))?.customBaseUrl;
    if (mark == null) return own.isEmpty && address == null;
    return own['$_package:password'] == 'pass-$mark' &&
        own['$_namespace::token'] == 'token-$mark' &&
        own['$_package:_provider_enabled_one'] == 'false' &&
        address == 'https://$mark.example';
  }

  /// The copy v2 left, with its settings, whose address v2 recorded as
  /// [recorded], or, with null, didn't; the import ran [before] the clock's
  /// time. See `kImportedStamp`.
  Future<void> imported(
    String? recorded, {
    String? row,
    Duration before = Duration.zero,
  }) async {
    await stores.plugins.setInstalled(
      one(_a),
      version: '1',
      repositoryUrl: row,
      name: 'One of $_a',
      detailsJson: jsonEncode({
        'packageName': _package,
        'name': 'One of $_a',
        'version': 1,
        'repositoryId': 'repo.$_a',
        'repositoryUrl': ?row,
      }),
    );
    putFiles(_a, 1);
    await use('v2');
    await stores.db.customStatement(
      'INSERT INTO extension_data (key, owner, value, updated_at_ms) '
      'VALUES (?, ?, ?, ?)',
      [
        '/from/$_package',
        '/$_package',
        recorded ?? ' v2',
        raceTime.subtract(before).millisecondsSinceEpoch,
      ],
    );
  }
}

void main() {
  test(
    'a swap gives the new source none, and going back brings them back',
    () async {
      final rig = await _rig();
      await rig.install(_a);
      await rig.use('a');

      await rig.install(_b);
      expect(rig.codeOf(_a), _b);
      expect(await rig.has(null), isTrue, reason: 'at the new source');
      await rig.use('b');

      await rig.install(_a);
      expect(rig.codeOf(_a), _a);
      expect(await rig.has('a'), isTrue, reason: 'back at the old one');
      await rig.install(_b);
      expect(await rig.has('b'), isTrue, reason: 'and at the new one');
    },
  );

  test('an install after a removal: from where it was they are there, from '
      'elsewhere not', () async {
    final rig = await _rig();
    await rig.install(_a);
    await rig.use('a');
    await rig.uninstall(_a);
    await rig.install(_a);
    expect(await rig.has('a'), isTrue);

    await rig.uninstall(_a);
    await rig.install(_b);
    expect(rig.codeOf(_a), _b);
    expect(await rig.has(null), isTrue);
    expect(await rig.keeper.keepsData(rig.one(_a)), isTrue);
  });

  test(
    'an install under New, a later visit, once its repository is gone',
    () async {
      final rig = await _rig();
      await rig.install(_a);
      await rig.use('a');
      await rig.uninstall(_a);
      await rig.remove(_a);

      final later = rig.started();
      await later.install(
        rig.one(_b),
        repositoryUrl: rig.at(_b),
        scope: CallScope(),
      );
      expect(rig.codeOf(_a), _b);
      expect(await rig.has(null), isTrue);
    },
  );

  test('a mirror\'s next version, which a pass installs', () async {
    final rig = await _rig(mirrors: true);
    await rig.install(_a);
    await rig.use('a');
    await rig.remove(_a);
    expect((await rig.plugin(_a))!.repositoryUrl, rig.at(_b));
    expect(
      await rig.has('a'),
      isTrue,
      reason: 'a move changes no code, so it changes no settings',
    );

    rig.serve(_b, version: 2);
    await rig.catalog.update(racePass());
    expect(await rig.installed(_a), '2');
    expect(rig.codeOf(_a), _b);
    expect(await rig.has(null), isTrue);
  });

  test('an update from its own repository, and a repair, leave them', () async {
    final rig = await _rig();
    await rig.install(_a);
    await rig.use('a');
    rig.serve(_a, version: 2);
    await rig.catalog.update(racePass());
    expect(await rig.installed(_a), '2');
    expect(await rig.has('a'), isTrue);

    rig.loseFiles(_a);
    await rig.lookAtFiles();
    await rig.install(_a);
    expect(rig.onDisk(_a), 2);
    expect(await rig.has('a'), isTrue);
  });

  group('a copy v2 left', () {
    test('with its address keeps them at that one\'s update', () async {
      final rig = await _rig();
      await rig.imported(rig.at(_a), row: rig.at(_a));
      rig.serve(_a, version: 2);
      await rig.catalog.update(racePass());
      expect(rig.codeOf(_a), _a);
      expect(await rig.installed(_a), '2');
      expect(await rig.has('v2'), isTrue);
    });

    test('with its address gives another one none', () async {
      final rig = await _rig();
      await rig.imported(rig.at(_a), row: rig.at(_a));
      await rig.install(_b);
      expect(await rig.has(null), isTrue);
      await rig.install(_a);
      expect(await rig.has('v2'), isTrue);
    });

    // The pass finds the source by the id v2 recorded.
    test('without one keeps them at its first update from a repository of the '
        'import, and for that one alone', () async {
      final rig = await _rig();
      await rig.imported(null);
      rig.serve(_a, version: 2);
      await rig.catalog.update(racePass());
      expect(await rig.installed(_a), '2');
      expect((await rig.plugin(_a))!.repositoryUrl, rig.at(_a));
      expect(await rig.has('v2'), isTrue);

      await rig.install(_b);
      expect(await rig.has(null), isTrue);
    });

    test('without one gives them to no repository that was added since, '
        'though the pass takes it for the source', () async {
      final rig = await _rig();
      // Its repositories came a second after the import.
      await rig.imported(null, before: const Duration(seconds: 1));
      rig.serve(_a, version: 2);
      await rig.catalog.update(racePass());
      expect(await rig.installed(_a), '2');
      expect((await rig.plugin(_a))!.repositoryUrl, rig.at(_a));
      expect(await rig.has(null), isTrue);
      expect(await rig.keeper.keepsData(rig.one(_a)), isTrue);
    });
  });

  test('a retry of an install that failed goes by where it is from', () async {
    final rig = await _rig();
    await rig.install(_a);
    await rig.use('a');
    await rig.uninstall(_a);
    // As one is left whose install failed: a row from there, not installed.
    await rig.stores.plugins.setInstalled(
      rig.one(_b),
      version: '1',
      repositoryUrl: rig.at(_b),
    );
    await rig.stores.plugins.setUninstalled(rig.one(_b));
    await rig.stores.failures.record(
      rig.one(_b),
      ExtensionFailureKinds.install,
      'it failed',
    );
    await rig.catalog.update(racePass(retryFailed: true));
    expect(rig.codeOf(_a), _b);
    expect(await rig.has(null), isTrue);
  });

  group('a swap that doesn\'t end well', () {
    test('whose download fails changes nothing', () async {
      final rig = await _rig();
      await rig.install(_a);
      await rig.use('a');
      rig.holdFile(_b, 1, fails: true, count: 9).release();
      await expectLater(rig.install(_b), throwsA(anything));
      expect(rig.codeOf(_a), _a);
      expect(await rig.has('a'), isTrue);
    });

    test('whose files can\'t be put in place gives them back', () async {
      final rig = await _rig();
      await rig.install(_a);
      await rig.use('a');
      rig.obstruct(_a, 1);
      await expectLater(rig.install(_b), throwsA(anything));
      expect(rig.codeOf(_a), _a);
      expect(await rig.has('a'), isTrue);
      expect(rig.data.handsOf(_package).isEven, isTrue);
    });

    test('whose row a full disk refuses gives back both', () async {
      final rig = await _rig();
      await rig.install(_a);
      await rig.use('a');
      await rig.stores.db.customStatement(
        'CREATE TRIGGER full BEFORE UPDATE OF details_json '
        'ON extension_plugins '
        "BEGIN SELECT RAISE(ABORT, 'database or disk is full'); END",
      );
      await expectLater(rig.install(_b), throwsA(anything));
      expect(rig.codeOf(_a), _a);
      expect(await rig.has('a'), isTrue);

      await rig.stores.db.customStatement('DROP TRIGGER full');
      await rig.install(_b);
      expect(rig.codeOf(_a), _b);
      expect(await rig.has(null), isTrue);
    });

    // The process ends once the new files stand: the row's write is reached and
    // never made. What the disk and the database hold then is what the next
    // start finds.
    test('that a crash ends between the files and the row leaves the new code '
        'without them', () async {
      final rig = await _rig();
      await rig.install(_a);
      await rig.use('a');
      // The row's write waits for a database that is never free.
      unawaited(
        rig.stores.otherDb
            .transaction(() => Completer<void>().future)
            .then((_) {}, onError: (_) {}),
      );
      rig.writes = rig.stores.otherWrites;
      unawaited(rig.install(_b).then((_) {}, onError: (_) {}));
      final waited = Stopwatch()..start();
      while (rig.codeOf(_a) != _b && waited.elapsed < raceLimit) {
        await Future<void>.delayed(const Duration(milliseconds: 1));
      }

      expect(rig.codeOf(_a), _b, reason: 'the new files stand');
      expect((await rig.plugin(_a))!.repositoryUrl, rig.at(_a));
      expect(await rig.has(null), isTrue, reason: 'and get nothing');
      expect(await rig.keeper.keepsData(rig.one(_a)), isTrue);
    });
  });

  group('a swap that never ended', () {
    /// The new row was refused, and so was the undo; the old files are back.
    Future<SkyStreamRace> stuck() async {
      final rig = await _rig();
      await rig.install(_a);
      await rig.use('a');
      await rig.stores.db.customStatement(
        'CREATE TRIGGER full BEFORE INSERT ON extension_data '
        "WHEN NEW.key LIKE '/from/%' AND NEW.value NOT LIKE ' was %' "
        "BEGIN SELECT RAISE(ABORT, 'database or disk is full'); END",
      );
      await expectLater(rig.install(_b), throwsA(anything));
      await rig.stores.db.customStatement('DROP TRIGGER full');
      expect(rig.codeOf(_a), _a);
      expect(await rig.has(null), isTrue);
      expect(await rig.data.unsettled(), {_package});
      return rig;
    }

    test('gives the old code its settings back at the next look at the files, '
        'and its own update leaves them', () async {
      final rig = await stuck();
      await rig.lookAtFiles();
      expect(await rig.has('a'), isTrue);
      expect(await rig.data.unsettled(), isEmpty);
      rig.serve(_a, version: 2);
      await rig.catalog.update(racePass());
      expect(await rig.installed(_a), '2');
      expect(await rig.has('a'), isTrue);
    });

    test(
      'is settled before a person is told whose settings are kept',
      () async {
        final rig = await stuck();
        final (:code, home: _, :of) = await rig.keeper.keptFrom(rig.one(_a));
        expect(sameAddress(code!, rig.at(_a)), isTrue);
        expect(of, isEmpty);
        expect(await rig.has('a'), isTrue);
      },
    );

    // As a crash leaves it between the files and the row.
    test('gives the new code none, says whose code it is, and the next version '
        'of the old one gets its settings back', () async {
      final rig = await stuck();
      final folder = rig.folderOf(_a).path;
      File('$folder/plugin.js').writeAsStringSync('// $_b v1');
      File('$folder/meta.json')
          .writeAsStringSync(jsonEncode({'repositoryUrl': rig.at(_b)}));
      await rig.lookAtFiles();
      expect(await rig.has(null), isTrue);
      final (:code, home: _, :of) = await rig.keeper.keptFrom(rig.one(_a));
      expect(sameAddress(code!, rig.at(_b)), isTrue);
      expect(sameAddress(of.single, rig.at(_a)), isTrue);
      // The row says A still, whose next version puts it right.
      rig.serve(_a, version: 2);
      await rig.catalog.update(racePass());
      expect(await rig.installed(_a), '2');
      expect(rig.codeOf(_a), _a);
      expect(await rig.has('a'), isTrue);
    });

    // Second look at 6C-13, N1: a pass found where v2's copy is from and wrote
    // it into the row's details; its folder has none until the next install.
    test("gives v2's code without an address its settings back, once a pass "
        'has found its source', () async {
      final rig = await _rig();
      await rig.install(_a);
      await rig.use('a');
      final db = rig.stores.db;
      final file = File('${rig.folderOf(_a).path}/meta.json');
      final meta = jsonDecode(file.readAsStringSync()) as Map<String, Object?>;
      file.writeAsStringSync(jsonEncode({...meta, 'repositoryUrl': null}));
      await db.customStatement(
        'UPDATE extension_data SET value = ? WHERE key = ?',
        [' v2', '/from/$_package'],
      );
      await db.customStatement(
        'CREATE TRIGGER full BEFORE INSERT ON extension_data '
        "WHEN NEW.key LIKE '/from/%' AND NEW.value NOT LIKE ' was %' "
        "BEGIN SELECT RAISE(ABORT, 'database or disk is full'); END",
      );
      await expectLater(rig.install(_b), throwsA(anything));
      await db.customStatement('DROP TRIGGER full');
      expect(rig.codeOf(_a), _a);
      expect(await rig.has(null), isTrue);
      await rig.lookAtFiles();
      expect(await rig.has('a'), isTrue);
    });

    // Second look at 6C-13, N4: a second import writes the row anew from the
    // folder, which has the new code's files since the crash.
    test("gives the new code none of the old one's settings after a second "
        'import', () async {
      final rig = await stuck();
      final folder = rig.folderOf(_a).path;
      final text = jsonEncode({
        'packageName': _package,
        'repositoryUrl': rig.at(_b),
      });
      File('$folder/plugin.js').writeAsStringSync('// $_b v1');
      File('$folder/meta.json').writeAsStringSync(text);
      await rig.stores.db.customStatement(
        'UPDATE extension_plugins SET details_json = ?, repository_url = ? '
        "WHERE system = 'skystream' AND package_name = ?",
        [text, rig.at(_b), _package],
      );
      await rig.lookAtFiles();
      expect(await rig.has('a'), isFalse);
      expect(await rig.has(null), isTrue);
    });

    // A plugin that v2 installed may have written its own.
    for (final (what, text) in [
      ('its files are cut off', '{"repositoryUrl": '),
      (
        'they name an address that is neither of the two',
        jsonEncode({'repositoryUrl': 'https://other.test/repo.json'}),
      ),
    ]) {
      test('stays as it is while $what', () async {
        final rig = await stuck();
        File('${rig.folderOf(_a).path}/meta.json').writeAsStringSync(text);
        await rig.lookAtFiles();
        expect(await rig.has(null), isTrue);
        final (:code, home: _, :of) = await rig.keeper.keptFrom(rig.one(_a));
        expect(code, isNull);
        expect(
          await rig.keeper.useKept(rig.one(_a), of.single, code: code),
          isFalse,
        );
        expect(await rig.has(null), isTrue);
      });
    }
  });

  test('"Use them here" gives the copy that is there what is kept, and only an '
      'installed one', () async {
    final rig = await _rig();
    await rig.install(_a);
    await rig.use('a');
    await rig.install(_b);
    await rig.use('b');
    final one = rig.one(_a);
    final (:code, :home, :of) = await rig.keeper.keptFrom(one);
    expect(sameAddress(code!, rig.at(_b)), isTrue);
    expect(home != null && sameAddress(home, rig.at(_b)), isTrue);
    expect(of.length, 1);
    expect(sameAddress(of.single, rig.at(_a)), isTrue);
    expect(await rig.keeper.useKept(one, of.single, code: code), isTrue);
    expect(rig.codeOf(_a), _b);
    expect(await rig.has('a'), isTrue);
    expect((await rig.keeper.keptFrom(one)).of, isEmpty);
    await rig.uninstall(_a);
    expect(await rig.keeper.useKept(one, of.single, code: code), isFalse);
  });

  test(
    '"Use them here" gives nothing to another copy than the one it was asked '
    'for',
    () async {
      final rig = await _rig();
      await rig.install(_b);
      await rig.use('b');
      await rig.install(_a);
      await rig.use('a');
      final one = rig.one(_a);
      // The question is open for the copy from here, and the other one comes.
      final asked = await rig.keeper.keptFrom(one);
      expect(sameAddress(asked.code!, rig.at(_a)), isTrue);
      await rig.install(_b);
      expect(await rig.has('b'), isTrue);
      final now = await rig.keeper.keptFrom(one);
      expect(sameAddress(now.of.single, rig.at(_a)), isTrue);
      expect(
        await rig.keeper.useKept(one, now.of.single, code: asked.code),
        isFalse,
      );
      expect(await rig.has('b'), isTrue);
      expect((await rig.keeper.keptFrom(one)).of.length, 1);
    },
  );

  // Their rows say it once: `ExtensionDataStore.newSources`.
  group('a person is told where the updates come from now', () {
    Future<Map<String, String>> told(SkyStreamRace rig) =>
        rig.data.newSources.first;

    /// By the token the hub has for its address, which is all that is kept.
    Map<String, String> tellsOf(SkyStreamRace rig, String host) => {
      _package: shelfTokenOf(rig.at(host)),
    };

    for (final (what, version) in [
      ('finds the source of a copy that v2 left without one', 1),
      ('installs its next version too', 2),
    ]) {
      test('once a pass $what', () async {
        final rig = await _rig();
        await rig.imported(null);
        expect(await told(rig), isEmpty);
        rig.serve(_a, version: version);
        await rig.catalog.update(racePass());
        expect(await rig.installed(_a), '$version');
        expect((await rig.plugin(_a))!.repositoryUrl, rig.at(_a));
        expect(await told(rig), tellsOf(rig, _a));
        // The next pass changes nothing, so it says nothing more.
        await rig.data.sawSources(await told(rig));
        await rig.catalog.update(racePass());
        expect(await told(rig), isEmpty);
      });
    }

    test('once a pass takes another repository for its source than its row '
        'names', () async {
      final rig = await _rig();
      await rig.imported(null);
      await rig.stores.db.customStatement(
        'UPDATE extension_plugins SET repository_url = ? '
        "WHERE system = 'skystream' AND package_name = ?",
        ['https://gone.test/repo.json', _package],
      );
      await rig.catalog.update(racePass());
      expect((await rig.plugin(_a))!.repositoryUrl, rig.at(_a));
      expect(await told(rig), tellsOf(rig, _a));
    });

    test(
      'but not of an update from its own, nor of what a person did',
      () async {
        final rig = await _rig(mirrors: true);
        await rig.install(_a);
        rig.serve(_a, version: 2);
        await rig.catalog.update(racePass());
        expect(await rig.installed(_a), '2');
        expect(await told(rig), isEmpty);
        // Its removal is asked about, and the question says where they go.
        await rig.remove(_a);
        expect((await rig.plugin(_a))!.repositoryUrl, rig.at(_b));
        expect(await told(rig), isEmpty);
        rig.serve(_b, version: 3);
        await rig.catalog.update(racePass());
        expect(await rig.installed(_a), '3');
        expect(await told(rig), isEmpty);
      },
    );

    test('no more once the person has taken another copy', () async {
      final rig = await _rig();
      await rig.imported(null);
      await rig.catalog.update(racePass());
      expect(await told(rig), tellsOf(rig, _a));
      await rig.install(_b);
      expect(await told(rig), isEmpty);
    });
  });

  test('"Delete its settings" takes those of every source', () async {
    final rig = await _rig();
    await rig.install(_a);
    await rig.use('a');
    await rig.install(_b);
    await rig.use('b');
    await rig.uninstall(_a);
    expect(await rig.keeper.keepsData(rig.one(_a)), isTrue);
    await rig.keeper.removeData(rig.one(_a));
    expect(await rig.keeper.keepsData(rig.one(_a)), isFalse);
    await rig.install(_a);
    expect(await rig.has(null), isTrue);
  });

  // What a removed repository leaves behind (plan 6C, 6C-14).
  group('"Delete their settings"', () {
    test('takes those of every source that has gone, and the mark of a new '
        'one', () async {
      final rig = await _rig();
      await rig.install(_a);
      await rig.use('a');
      await rig.install(_b);
      await rig.use('b');
      await rig.remove(_a);
      await rig.remove(_b);
      expect(await rig.installed(_a), isNull);
      await rig.stores.db.customStatement(
        'INSERT INTO extension_data (key, owner, value, updated_at_ms) '
        'VALUES (?, ?, ?, ?)',
        ['/moved/$_package', '/$_package', 'a-token', 1],
      );
      expect(await rig.keeper.removeLeftData(rig.one(_a)), isTrue);
      final left = await rig.stores.db
          .customSelect('SELECT key FROM extension_data')
          .get();
      expect(left, isEmpty);
      expect((await rig.plugin(_a))?.customBaseUrl, isNull);
    });

    // What the question of the swap said: they come back if you go back.
    test('leaves what is kept for a source that is still followed', () async {
      final rig = await _rig();
      await rig.install(_b);
      await rig.use('b');
      await rig.install(_a);
      await rig.use('a');
      final one = rig.one(_a);
      expect(await rig.keeper.leavingData([one], goesWith: rig.at(_a)), {one});
      await rig.remove(_a);
      expect(await rig.installed(_a), isNull);
      expect(await rig.keeper.leavingData([one]), {one});
      expect(await rig.keeper.removeLeftData(one), isTrue);
      expect(await rig.keeper.leavingData([one]), isEmpty);
      expect(await rig.keeper.keepsData(one), isTrue);
      await rig.install(_b);
      expect(await rig.has('b'), isTrue);
    });

    test('offers that once the other source goes too', () async {
      final rig = await _rig();
      await rig.install(_b);
      await rig.use('b');
      await rig.install(_a);
      await rig.use('a');
      final one = rig.one(_a);
      // It is installed, and stays: its own removal offers all of it.
      expect(
        await rig.keeper.leavingData(const [], goesWith: rig.at(_b)),
        isEmpty,
      );
      await rig.remove(_a);
      expect(await rig.keeper.removeLeftData(one), isTrue);
      expect(await rig.keeper.leavingData(const [], goesWith: rig.at(_b)), {
        one,
      });
      await rig.remove(_b);
      expect(await rig.keeper.leavingData([one]), {one});
      expect(await rig.keeper.removeLeftData(one), isTrue);
      expect(await rig.keeper.keepsData(one), isFalse);
    });

    test('offers what an uninstall kept once its repository goes', () async {
      final rig = await _rig();
      await rig.install(_a);
      await rig.use('a');
      await rig.uninstall(_a);
      expect(
        await rig.keeper.leavingData(const [], goesWith: rig.at(_b)),
        isEmpty,
      );
      expect(await rig.keeper.leavingData(const [], goesWith: rig.at(_a)), {
        rig.one(_a),
      });
    });

    test('is not offered where nothing else is left', () async {
      final rig = await _rig();
      await rig.install(_b);
      await rig.use('b');
      await rig.install(_a);
      final one = rig.one(_a);
      expect(
        await rig.keeper.leavingData([one], goesWith: rig.at(_a)),
        isEmpty,
      );
      await rig.remove(_a);
      expect(await rig.installed(_a), isNull);
      expect(await rig.keeper.leavingData([one]), isEmpty);
    });

    test('deletes nothing of one whose install is under way', () async {
      final rig = await _rig();
      await rig.install(_a);
      await rig.use('a');
      await rig.uninstall(_a);
      final file = Uri.parse(rig.fileAt(_a, 1));
      final download = rig.stores.http.hold(file);
      final installing = rig.install(_a);
      await download.reached;
      final one = rig.one(_a);
      expect(await rig.keeper.leavingData([one]), isEmpty);
      expect(await rig.keeper.removeLeftData(one), isFalse);
      await expectLater(rig.keeper.removeData(one), throwsStateError);
      download.release.complete(FakeAnswer(body: rig.fileBody(_a, 1)));
      await installing;
      expect(await rig.installed(_a), isNotNull);
      expect(await rig.has('a'), isTrue);
    });

    test('deletes nothing of a copy that came back', () async {
      final rig = await _rig();
      await rig.install(_a);
      await rig.use('a');
      await rig.uninstall(_a);
      await rig.install(_a);
      expect(await rig.keeper.removeLeftData(rig.one(_a)), isFalse);
      expect(await rig.has('a'), isTrue);
    });

    test('nor of one that came back while it waited for the lock', () async {
      final rig = await _rig();
      await rig.install(_a);
      await rig.use('a');
      await rig.uninstall(_a);
      final hold = rig.takeLock([_a, _b]);
      await hold.reached;
      final deleted = rig.keeper.removeLeftData(rig.one(_a));
      await rig.stores.plugins.setInstalled(
        rig.one(_a),
        version: '1',
        repositoryUrl: rig.at(_a),
        name: 'One of $_a',
      );
      hold.release();
      expect(await deleted, isFalse);
      expect(await rig.has('a'), isTrue);
    });

    // The hub looks before the removal, and offers by that what is left after.
    test(
      'has the same to do after a repository was removed as before',
      () async {
        final rig = await _rig();
        await rig.install(_a);
        await rig.use('a');
        final before = await rig.keeper.leavingData([
          rig.one(_a),
        ], goesWith: rig.at(_a));
        expect(before, {rig.one(_a)});
        await rig.remove(_a);
        expect(await rig.installed(_a), isNull);
        expect(await rig.keeper.leavingData(before), before);
        expect(await rig.has('a'), isTrue);
      },
    );

    test('is for those that keep something, installed or not, by one reading '
        'of the rows', () async {
      final rig = await _rig();
      final there = ExtensionIds.skyStream('com.example.there');
      final site = ExtensionIds.skyStream('com.example.address');
      final none = ExtensionIds.skyStream('com.example.none');
      for (final id in [there, site, none]) {
        await rig.stores.plugins.setInstalled(
          id,
          version: '1',
          repositoryUrl: rig.at(_a),
          name: 'Made up',
        );
      }
      await rig.data.set('com.example.there:password', 'made-up');
      await rig.stores.plugins.setCustomBaseUrl(site, 'https://own.example');
      await rig.stores.plugins.setUninstalled(site);
      await rig.stores.plugins.setUninstalled(none);
      await rig.use('a');

      final all = [there, site, none, rig.one(_a)];
      final before = rig.plugins.wholeReads;
      expect(await rig.keeper.leavingData(all, goesWith: rig.at(_a)), {
        there,
        site,
        rig.one(_a),
      });
      // Before the removal all of them are there: nobody is asked.
      expect(rig.plugins.wholeReads, before);
      expect(await rig.keeper.leavingData(all), {site, rig.one(_a)});
      expect(await rig.keeper.leavingData(const []), isEmpty);
      expect(rig.plugins.wholeReads, before + 1);
    });
  });
}
