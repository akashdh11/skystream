import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_data/sky_data.dart';
import 'package:sky_data/src/stores/removed_repositories.dart'
    show concealImported;

import '../support/open_file.dart';
import '../support/rows_text.dart';

// What stays of a repository that was removed: that it was, and no address
// (plan 6C, 6C-R20). The addresses here hold a word each that stands nowhere
// else, for which every column and every byte of the file is looked through.

const _sky = ExtensionSystem.skystream;
const _cs = ExtensionSystem.cloudstream;
const _nuvio = ExtensionSystem.nuvio;

const _word = 'k3y0fmine';
const _otherWord = 'k3y0fothers';
const _one = 'https://one.invalid/$_word/repo.json';
const _oneSpelledAnew = 'HTTPS://One.INVALID/$_word/repo.json/';
const _other = 'https://other.invalid/$_otherWord/repo.json';
const _package = 'com.made.up';

final _at = DateTime.utc(2026, 12, 27);

ExtensionRepository _repo(
  String url, {
  ExtensionSystem system = _sky,
  int position = 0,
  bool enabled = true,
  String state = ExtensionRepository.activeState,
}) => ExtensionRepository(
  system: system,
  url: url,
  kind: ExtensionRepository.repositoryKind,
  state: state,
  position: position,
  enabled: enabled,
  addedAt: _at,
);

/// The stores over one file, as the app has them.
final class _Stores {
  _Stores([AppDatabase? db]) : db = db ?? openFile('removed.db');

  final AppDatabase db;
  late final repositories = ExtensionRepositoryStore(db);
  late final catalog = ExtensionCatalogStore(db);
  late final plugins = ExtensionPluginStore(db);
  late final failures = ExtensionFailureStore(db);
  late final data = ExtensionDataStore(db);

  Future<ExtensionCatalogApplied> write({
    ExtensionSystem system = _sky,
    Map<String, String> states = const {},
    List<ExtensionRepository> added = const [],
    List<ExtensionRepositoryCheck> checks = const [],
    List<ExtensionPluginInstall> installs = const [],
    List<ExtensionPluginRemoval> removals = const [],
    Map<String, Set<String>> seenPackages = const {},
    Map<String, String> leadsTo = const {},
  }) => catalog.apply(
    ExtensionCatalogWrite(
      system: system,
      at: _at,
      states: states,
      added: added,
      checks: checks,
      installs: installs,
      removals: removals,
      seenPackages: seenPackages,
      leadsTo: leadsTo,
    ),
  );

  Future<void> remove(String url, {ExtensionSystem system = _sky}) =>
      write(system: system, states: {url: ExtensionRepository.removedState});

  Future<void> addAgain(String url, {ExtensionSystem system = _sky}) =>
      write(system: system, states: {url: ExtensionRepository.activeState});

  Future<List<ExtensionRepository>> rows([ExtensionSystem system = _sky]) =>
      repositories.list(system);

  /// The listing of [url], too long for one page, of which each entry names it.
  Future<void> check(
    String url, {
    ExtensionSystem system = _sky,
    int entries = 400,
    int day = 1,
  }) => write(
    system: system,
    checks: [
      ExtensionRepositoryCheck(
        url: url,
        at: _at,
        etag: '"$url"',
        name: 'Repository of $url',
        updatedAt: _at.add(Duration(days: day)),
        listingJson: '[${List.filled(entries, '"$url"').join(',')}]',
        sharedIds: const [],
      ),
    ],
  );

  /// Installs [id] from [url], and removes it again unless it [stays].
  Future<void> install(ExtensionId id, String url, {bool stays = false}) async {
    final row = await plugins.get(id);
    await write(
      system: id.system,
      installs: [
        ExtensionPluginInstall(
          id: id,
          expectedVersion: row?.installedVersion,
          expectedRepositoryUrl: row?.repositoryUrl,
          version: '1',
          repositoryUrl: url,
          name: 'Made up',
          detailsJson: '{"repositoryUrl":"$url"}',
        ),
      ],
    );
    if (stays) return;
    await write(
      system: id.system,
      removals: [ExtensionPluginRemoval(id: id, expectedVersion: '1')],
    );
  }

  Future<void> expectNoTrace(String word) async {
    expect(await columnsHolding(db, word), isEmpty, reason: 'in a column');
    expect(await isOnDisk(db, word), isFalse, reason: 'in a byte of the file');
  }
}

ExtensionId _plugin(String name) => ExtensionIds.skyStream(name);

/// The database whose file is at [path], opened again.
AppDatabase _openAt(String path) {
  final db = AppDatabase.open(File(path));
  addTearDown(db.close);
  return db;
}

void main() {
  group('a repository that is removed', () {
    for (final (system, id) in [
      (_sky, _plugin(_package)),
      (_cs, ExtensionIds.cloudStream(_one, 'Made')),
      (_nuvio, ExtensionIds.nuvio(_one, 'made')),
    ]) {
      test('leaves its address nowhere: ${system.name}', () async {
        final stores = _Stores();
        await stores.write(
          system: system,
          added: [
            _repo(_one, system: system),
            _repo(_other, system: system, position: 1),
          ],
        );
        await stores.check(_one, system: system);
        await stores.check(_other, system: system);
        // The first listing's pages are free now, and nobody wiped them.
        await stores.check(_one, system: system, entries: 300, day: 2);
        if (system != _nuvio) await stores.install(id, _one);
        await stores.write(
          system: system,
          seenPackages: const {
            _one: {'made'},
          },
        );
        await stores.failures.record(id, ExtensionFailureKinds.update, 'x');
        expect(await isOnDisk(stores.db, _word), isTrue, reason: 'before');

        await stores.remove(_one, system: system);

        await stores.expectNoTrace(_word);
        expect(await isOnDisk(stores.db, _otherWord), isTrue);
        final [row, other] = await stores.rows(system);
        expect(
          [row.state, row.position, row.enabled, row.addedAt],
          [ExtensionRepository.removedState, 0, true, _at],
        );
        expect([row.name, row.etag, row.lastError], [null, null, null]);
        expect(other.url, _other);
        expect(other.name, isNotNull);
      });
    }

    test('is known by its address all the same', () async {
      final stores = _Stores();
      await stores.write(added: [_repo(_one, position: 3)]);
      await stores.remove(_one);
      for (final url in [_one, _oneSpelledAnew]) {
        final at = await stores.repositories.at(_sky, url);
        expect(at?.state, ExtensionRepository.removedState);
        expect(at?.url, url, reason: 'as it was asked for');
        expect((await stores.repositories.withListing(_sky, url))?.row, at);
      }
      expect(await stores.repositories.at(_sky, _other), isNull);
      expect(await stores.repositories.at(_cs, _one), isNull);
    });

    test('is not added by anybody but a person', () async {
      final stores = _Stores();
      await stores.write(added: [_repo(_one)]);
      await stores.remove(_one);
      final before = await stores.rows();
      for (final url in [_one, _oneSpelledAnew]) {
        final applied = await stores.write(added: [_repo(url)]);
        expect(applied.added, isEmpty);
      }
      expect(await stores.rows(), before);
      await stores.expectNoTrace(_word);
    });

    test('is still removed when the app starts again', () async {
      final path = openFile('again.db');
      final first = _Stores(path);
      await first.write(added: [_repo(_one)]);
      await first.remove(_one);
      final file = await path
          .customSelect('PRAGMA database_list')
          .getSingle()
          .then((row) => row.read<String>('file'));
      await path.close();

      final second = _Stores(_openAt(file));
      expect(
        (await second.repositories.at(_sky, _one))?.state,
        ExtensionRepository.removedState,
      );
      expect((await second.write(added: [_repo(_one)])).added, isEmpty);
    });

    test('comes back in its place, with its switch and what was seen of '
        'it', () async {
      final stores = _Stores();
      await stores.write(
        system: _nuvio,
        added: [_repo(_one, system: _nuvio, position: 4, enabled: false)],
        seenPackages: const {
          _one: {'made'},
        },
      );
      await stores.remove(_one, system: _nuvio);
      expect(await stores.repositories.seenPackages(_nuvio, url: _one), const {
        _one: {'made'},
      });

      await stores.addAgain(_one, system: _nuvio);
      expect(
        (await stores.rows(_nuvio)).single,
        _repo(_one, system: _nuvio, position: 4, enabled: false),
      );
      expect(await stores.repositories.seenPackages(_nuvio), const {
        _one: {'made'},
      });
    });

    test('comes back under the spelling it is added by', () async {
      final stores = _Stores();
      await stores.write(added: [_repo(_one, position: 2)]);
      await stores.remove(_one);
      await stores.addAgain(_oneSpelledAnew);
      expect((await stores.rows()).single, _repo(_oneSpelledAnew, position: 2));
    });

    test('can be removed and added again more than once', () async {
      final stores = _Stores();
      await stores.write(added: [_repo(_one)]);
      for (var i = 0; i < 3; i++) {
        await stores.remove(_one);
        await stores.remove(_one);
        expect(await stores.rows(), hasLength(1));
        await stores.expectNoTrace(_word);
        await stores.addAgain(_one);
        expect((await stores.rows()).single.isAt(_one), isTrue);
      }
    });

    test('leaves nothing between the rows of a page that stays', () async {
      final stores = _Stores();
      await stores.write(
        added: [
          for (var i = 0; i < 6; i++)
            _repo('https://$i.invalid/r.json', position: i),
          _repo(_one, position: 9),
        ],
      );
      await stores.remove(_one);
      await stores.expectNoTrace(_word);
    });

    test('leaves nothing in a file that keeps its free pages', () async {
      final stores = _Stores();
      // As one that was made without auto-vacuum.
      await stores.db.customStatement('PRAGMA auto_vacuum = NONE');
      await stores.db.customStatement('VACUUM');
      await stores.write(added: [_repo(_one)]);
      await stores.check(_one);
      await stores.remove(_one);
      final free = await stores.db
          .customSelect('PRAGMA freelist_count')
          .getSingle();
      expect(free.read<int>('freelist_count'), isPositive);
      await stores.expectNoTrace(_word);
    });

    test(
      'comes back as itself where it was removed in two spellings',
      () async {
        final stores = _Stores();
        await stores.write(
          system: _nuvio,
          added: [
            _repo(_one, system: _nuvio, enabled: false),
            _repo(_oneSpelledAnew, system: _nuvio, position: 1),
          ],
        );
        await stores.remove(_one, system: _nuvio);
        await stores.remove(_oneSpelledAnew, system: _nuvio);
        await stores.addAgain(_oneSpelledAnew, system: _nuvio);

        final [first, second] = await stores.rows(_nuvio);
        expect(first.state, ExtensionRepository.removedState);
        expect(second, _repo(_oneSpelledAnew, system: _nuvio, position: 1));
        // Only the scrapers of the one that is there can fail to load.
        const load = ExtensionFailureKinds.load;
        for (final url in [_one, _oneSpelledAnew]) {
          final id = ExtensionIds.nuvio(url, 'made');
          await stores.failures.record(id, load, 'x');
          expect(
            await stores.failures.has(id, kind: load),
            url == _oneSpelledAnew,
          );
        }
      },
    );

    test('is one with what was removed there before', () async {
      final stores = _Stores();
      await stores.write(added: [_repo(_one)]);
      await stores.remove(_one);
      await stores.repositories.upsert(
        _repo(_one, state: ExtensionRepository.removedState, position: 7),
      );
      expect((await stores.rows()).single.position, 7);
      await stores.expectNoTrace(_word);
    });

    test('goes whole when its row does', () async {
      final stores = _Stores();
      await stores.write(added: [_repo(_one)]);
      await stores.remove(_one);
      await stores.repositories.remove(_sky, _one);
      expect(await stores.rows(), isEmpty);
    });
  });

  group('the free pages and the log', () {
    /// The rows that say that they are still to go.
    Future<int> owed(_Stores stores) async =>
        (await stores.db
                .customSelect(
                  "SELECT key FROM extension_data WHERE key = '/unwiped'",
                )
                .get())
            .length;

    test('go with the next write of any system, when somebody was reading the '
        'file as they were to go', () async {
      final stores = _Stores();
      await stores.write(added: [_repo(_one), _repo(_other, position: 1)]);
      await stores.check(_one);
      final file = await stores.db
          .customSelect('PRAGMA database_list')
          .getSingle()
          .then((row) => row.read<String>('file'));
      final reader = _openAt(file);
      await reader.customStatement('BEGIN');
      await reader.customSelect('SELECT * FROM extension_repositories').get();

      await stores.remove(_one);
      expect(await columnsHolding(stores.db, _word), isEmpty);
      expect(await isOnDisk(stores.db, _word), isTrue, reason: 'in the log');
      expect(await owed(stores), 1);

      await reader.customStatement('COMMIT');
      await stores.write(
        system: _cs,
        added: [_repo(_other, system: _cs)],
      );
      await stores.expectNoTrace(_word);
      expect(await owed(stores), 0);
    });

    test('go with the next write after an import has taken an address '
        'out', () async {
      final stores = _Stores();
      await stores.write(added: [_repo(_other)]);
      await stores.db.customStatement(
        'INSERT INTO extension_repositories (system, url, kind, state, '
        'added_at_ms, listing_json) '
        "VALUES ('skystream', ?1, 'repository', 'removed', 1, ?2)",
        [_one, '[${List.filled(400, '"$_one"').join(',')}]'],
      );
      await stores.db.transaction(() => concealImported(stores.db));
      expect(await columnsHolding(stores.db, _word), isEmpty);
      expect(await owed(stores), 1);

      await stores.check(_other);
      await stores.expectNoTrace(_word);
      expect(await owed(stores), 0);
    });
  });

  group('the settings of its extensions', () {
    Future<Map<String, String>> kept(_Stores stores) async {
      final id = _plugin(_package);
      final now = await stores.data.keptOf(id);
      return {
        'code': '${now.code}',
        'of': '${now.of}',
        'value': '${await stores.data.get('$_package:key')}',
      };
    }

    test('come back with it, and name it nowhere meanwhile', () async {
      final stores = _Stores();
      final id = _plugin(_package);
      await stores.write(added: [_repo(_one), _repo(_other, position: 1)]);
      await stores.install(id, _one, stays: true);
      await stores.data.set('$_package:key', 'mine');
      final before = await kept(stores);
      expect(before['value'], 'mine');
      await stores.write(
        removals: [ExtensionPluginRemoval(id: id, expectedVersion: '1')],
        states: const {_one: ExtensionRepository.removedState},
      );
      await stores.expectNoTrace(_word);

      // Another one's copy doesn't get them.
      await stores.install(id, _other, stays: true);
      expect(await stores.data.get('$_package:key'), isNull);
      await stores.expectNoTrace(_word);
      final kepts = await stores.data.keptOf(id);
      expect(kepts.of.map(ExtensionDataStore.isUnknownAddress), [
        true,
      ], reason: 'nobody knows any more whose they are');

      await stores.addAgain(_one);
      await stores.install(id, _one, stays: true);
      expect(await stores.data.get('$_package:key'), 'mine');
      expect((await kept(stores))['code'], before['code']);
    });

    test('stay its own while the same address is there in another '
        'spelling', () async {
      final stores = _Stores();
      final id = _plugin(_package);
      await stores.write(
        added: [_repo(_one), _repo(_oneSpelledAnew, position: 1)],
      );
      await stores.install(id, _one);
      await stores.data.set('$_package:key', 'mine');
      final code = (await stores.data.keptOf(id)).code;
      await stores.remove(_oneSpelledAnew);
      expect((await stores.data.keptOf(id)).code, code);
      expect((await stores.plugins.get(id))?.repositoryUrl, _one);
    });

    test('that a cut-off install left open name it nowhere either', () async {
      final stores = _Stores();
      final id = _plugin(_package);
      await stores.write(added: [_repo(_one), _repo(_other, position: 1)]);
      await stores.install(id, _one, stays: true);
      await stores.data.set('$_package:key', 'mine');
      // The app ends in the middle of a swap: nothing undoes it.
      await stores.db.customStatement(
        'UPDATE extension_data SET value = ? WHERE key = ?',
        [
          ' was ${Uri.encodeComponent(_one)} ${Uri.encodeComponent(_other)} '
              '$_one',
          '/from/$_package',
        ],
      );
      await stores.write(
        removals: [ExtensionPluginRemoval(id: id, expectedVersion: '1')],
        states: const {_one: ExtensionRepository.removedState},
      );
      await stores.expectNoTrace(_word);
      expect(await stores.data.unsettled(), {_package}, reason: 'open still');
      await stores.addAgain(_one);
      final stamp = await stores.db
          .customSelect(
            "SELECT value FROM extension_data WHERE key = '/from/$_package'",
          )
          .getSingle();
      expect(
        stamp.read<String>('value'),
        ' was ${Uri.encodeComponent(_one)} ${Uri.encodeComponent(_other)} '
        '$_one',
      );
    });

    // Its files still say where they are from.
    for (final (whose, from, value) in [
      ('from before', _one, 'mine'),
      ('from before, spelled anew', _oneSpelledAnew, 'mine'),
      ('the new one', _other, null),
    ]) {
      test(
        'that a cut-off install left open are settled all the same: the code '
        'is $whose',
        () async {
          final stores = _Stores();
          final id = _plugin(_package);
          await stores.write(added: [_repo(_one), _repo(_other, position: 1)]);
          await stores.install(id, _one, stays: true);
          await stores.data.set('$_package:key', 'mine');
          // Its repository goes, and it moves to the other, whose update the app's
          // end cuts off.
          await stores.catalog.apply(
            ExtensionCatalogWrite(
              system: _sky,
              at: _at,
              states: const {_one: ExtensionRepository.removedState},
              moves: [ExtensionSourceMove(id: id, from: _one, to: _other)],
            ),
          );
          final stands = removedKeyOf(_one);
          await stores.db.customStatement(
            'UPDATE extension_data SET key = ?1, owner = ?2 WHERE key = ?3',
            [
              '/kept/$_package/${Uri.encodeComponent(stands)}/$_package:key',
              '/$_package',
              '$_package:key',
            ],
          );
          await stores.db.customStatement(
            'UPDATE extension_data SET value = ? WHERE key = ?',
            [
              ' was ${Uri.encodeComponent(stands)} '
                  '${Uri.encodeComponent(_other)} $stands',
              '/from/$_package',
            ],
          );
          expect(await stores.data.unsettled(), {_package});

          expect(
            await stores.data.settle(
              id,
              files: () async => (isOfRow: from != _other, address: from),
            ),
            isTrue,
          );
          expect(await stores.data.unsettled(), isEmpty);
          expect(await stores.data.get('$_package:key'), value);
          await stores.expectNoTrace(_word);
        },
      );
    }
  });

  group('a row that an older build left with its address', () {
    Future<_Stores> older() async {
      final stores = _Stores();
      await stores.write(added: [_repo(_other)]);
      await stores.db.customStatement(
        'INSERT INTO extension_repositories (system, url, kind, state, name, '
        'added_at_ms, position, enabled, etag, listing_json) '
        "VALUES ('skystream', ?1, 'repository', 'removed', ?1, 1, 5, 1, ?1, "
        '?2)',
        [_one, '[${List.filled(400, '"$_one"').join(',')}]'],
      );
      return stores;
    }

    test('counts as before', () async {
      final stores = await older();
      expect((await stores.write(added: [_repo(_one)])).added, isEmpty);
      expect(
        (await stores.repositories.at(_sky, _oneSpelledAnew))?.state,
        ExtensionRepository.removedState,
      );
    });

    test('is written anew by the next write of its system', () async {
      final stores = await older();
      await stores.check(_other);
      await stores.expectNoTrace(_word);
      final row = (await stores.repositories.at(_sky, _one))!;
      expect([row.state, row.position], [ExtensionRepository.removedState, 5]);
    });

    test('is left alone by a write of another system', () async {
      final stores = await older();
      await stores.write(
        system: _cs,
        added: [_repo(_other, system: _cs)],
      );
      expect((await stores.rows()).map((row) => row.url), contains(_one));
    });
  });

  group('one that was added by its short code', () {
    const link = 'https://short.invalid/sky-$_word';
    const long = 'https://long.invalid/$_word/repo.json';

    Future<_Stores> removed() async {
      final stores = _Stores();
      await stores.write(added: [_repo(link, position: 2)]);
      await stores.install(_plugin(_package), link);
      await stores.data.set('$_package:key', 'mine');
      await stores.write(
        states: const {link: ExtensionRepository.removedState},
        leadsTo: {link: removedKeyOf(long)},
      );
      return stores;
    }

    test('is removed at the address it led to as well', () async {
      final stores = await removed();
      await stores.expectNoTrace(_word);
      expect(await stores.rows(), hasLength(1));
      for (final url in [link, long]) {
        expect((await stores.write(added: [_repo(url)])).added, isEmpty);
      }
    });

    for (final (how, url, gone, isOwn) in [
      ('its code', link, long, true),
      ('the address it led to', long, link, false),
    ]) {
      test('is free again under both once it is added by $how', () async {
        final stores = await removed();
        await stores.addAgain(url);
        final row = (await stores.rows()).single;
        expect(row, _repo(url, position: 2));
        expect(await stores.repositories.at(_sky, gone), isNull);
        expect((await stores.write(added: [_repo(gone, position: 3)])).added, {
          gone,
        });
        // A code can lead elsewhere tomorrow: what was kept for one of the two
        // isn't the other's, but the person can hand it over. It has its address
        // again, as the code is there again.
        final id = _plugin(_package);
        await stores.install(id, url, stays: true);
        expect(await stores.data.get('$_package:key'), isOwn ? 'mine' : null);
        expect((await stores.data.keptOf(id)).of, isOwn ? isEmpty : [link]);
      });
    }
  });

  group('a short code and the address it leads to', () {
    const link = 'https://short.invalid/sky-c0de';
    const long = 'https://long.invalid/$_word/repo.json';

    test('are both free when the one is added that leads to the other, each '
        'removed by itself', () async {
      final stores = _Stores();
      // The code led to a third one when it was removed.
      await stores.write(added: [_repo(link), _repo(long, position: 1)]);
      await stores.write(
        states: const {link: ExtensionRepository.removedState},
        leadsTo: {link: removedKeyOf(_other)},
      );
      await stores.remove(long);
      expect(await stores.rows(), hasLength(2));

      await stores.write(
        states: const {link: ExtensionRepository.activeState},
        leadsTo: {link: removedKeyOf(long)},
      );
      expect((await stores.rows()).single, _repo(link));
      for (final url in [long, _other]) {
        expect(await stores.repositories.at(_sky, url), isNull);
      }
    });

    for (final isAlone in [false, true]) {
      test(
        'have their own settings back, though the other has taken the '
        'removed row${isAlone ? ', by a write of the row alone' : ''}',
        () async {
          final stores = _Stores();
          final id = _plugin(_package);
          await stores.write(added: [_repo(long)]);
          await stores.install(id, long);
          await stores.data.set('$_package:key', 'mine');
          await stores.remove(long);
          await stores.write(
            states: const {link: ExtensionRepository.activeState},
            leadsTo: {link: removedKeyOf(long)},
          );
          expect((await stores.rows()).single.url, link);

          // The code leads elsewhere by now, so that nobody finds the two one.
          final again = _repo(long, position: 1);
          if (isAlone) {
            await stores.repositories.upsert(again);
          } else {
            expect((await stores.write(added: [again])).added, {long});
          }
          expect((await stores.plugins.get(id))?.repositoryUrl, long);
          await stores.install(id, long, stays: true);
          expect(await stores.data.get('$_package:key'), 'mine');
        },
      );
    }
  });

  test("a Stremio add-on's row stays as it is", () async {
    const addon = ExtensionSystem.stremio;
    final stores = _Stores();
    await stores.write(
      system: addon,
      added: [_repo(_one, system: addon)],
    );
    await stores.remove(_one, system: addon);
    expect((await stores.rows(addon)).single.url, _one);
  });
}

extension on ExtensionRepository {
  bool isAt(String address) =>
      url == address && state == ExtensionRepository.activeState;
}
