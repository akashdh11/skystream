import 'dart:async';
import 'dart:isolate';

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_data/sky_data.dart';

// What the app notes about a repository beside its row (schema 5): which
// extension brought it, and which of its extensions a person has seen.

const _system = ExtensionSystem.cloudstream;
const _a = 'https://a.test/r.json';
const _b = 'https://b.test/r.json';

ExtensionRepository _repository(
  String url, {
  ExtensionSystem system = _system,
  String state = ExtensionRepository.activeState,
}) => ExtensionRepository(
  system: system,
  url: url,
  kind: ExtensionRepository.repositoryKind,
  state: state,
  addedAt: DateTime.utc(2026),
);

void main() {
  late AppDatabase db;
  late ExtensionRepositoryStore repositories;
  late ExtensionCatalogStore catalog;
  setUp(() {
    db = AppDatabase.memory();
    addTearDown(db.close);
    repositories = ExtensionRepositoryStore(db);
    catalog = ExtensionCatalogStore(db);
  });

  Future<void> write({
    List<ExtensionRepository> added = const [],
    Map<String, String?> addedBy = const {},
    Map<String, String> states = const {},
  }) => catalog.apply(
    ExtensionCatalogWrite(
      system: _system,
      at: DateTime.utc(2026),
      added: added,
      addedBy: addedBy,
      states: states,
    ),
  );

  Future<Map<String, String>> addedBy([ExtensionSystem system = _system]) =>
      repositories.addedBy(system).first;

  Future<int> notes() async =>
      (await db.customSelect('SELECT * FROM extension_repository_notes').get())
          .length;

  group('who brought a repository', () {
    test('is written with the row, of the one that was made', () async {
      await write(
        added: [_repository(_a), _repository(_b)],
        addedBy: {_a: 'made/bringer'},
      );
      expect(await addedBy(), {_a: 'made/bringer'});
      expect(await addedBy(ExtensionSystem.skystream), isEmpty);
    });

    test('stays whose it was while the repository is in use', () async {
      await repositories.upsert(_repository(_a));
      await write(added: [_repository(_a)], addedBy: {_a: 'made/bringer'});
      expect(await addedBy(), isEmpty, reason: 'the person had it already');

      await write(added: [_repository(_b)], addedBy: {_b: 'made/first'});
      await write(
        added: [_repository(_b)],
        addedBy: {_b: 'made/second'},
        states: {_b: ExtensionRepository.activeState},
      );
      expect(await addedBy(), {_b: 'made/first'});
    });

    test('goes when a person adds the address', () async {
      await write(added: [_repository(_a)], addedBy: {_a: 'made/bringer'});
      await write(added: [_repository(_a)], addedBy: {_a: null});
      expect(await addedBy(), isEmpty);
    });

    test('goes when the repository is removed', () async {
      await write(added: [_repository(_a)], addedBy: {_a: 'made/first'});
      await write(states: {_a: ExtensionRepository.removedState});
      expect(await addedBy(), isEmpty);

      await write(added: [_repository(_b)], addedBy: {_b: 'made/second'});
      await repositories.setState(
        _system,
        _b,
        ExtensionRepository.removedState,
      );
      expect(await addedBy(), isEmpty, reason: 'by the store as well');
    });

    test('tells a watcher at once, and then only when it changed', () async {
      await write(added: [_repository(_a)], addedBy: {_a: 'made/bringer'});
      final said = <Map<String, String>>[];
      final watch = repositories.addedBy(_system).listen(said.add);
      addTearDown(watch.cancel);
      await pumpEventQueue();
      expect(said, [
        {_a: 'made/bringer'},
      ]);

      await repositories.markPackagesSeen(_system, _a, ['one']);
      await pumpEventQueue();
      expect(said, hasLength(1), reason: 'what was seen is no news here');

      await write(addedBy: {_a: null});
      await pumpEventQueue();
      expect(said, hasLength(2));
      expect(said.last, isEmpty);
    });
  });

  group('what a person has seen', () {
    const nuvio = ExtensionSystem.nuvio;
    setUp(() => repositories.upsert(_repository(_a, system: nuvio)));

    test('adds up, and tells "looked, nothing there" from "not looked at '
        'yet"', () async {
      await repositories.upsert(_repository(_b, system: nuvio));
      expect(await repositories.seenPackages(nuvio), isEmpty);

      await repositories.markPackagesSeen(nuvio, _a, []);
      await repositories.markPackagesSeen(nuvio, _b, ['one', 'two']);
      await repositories.markPackagesSeen(nuvio, _b, ['two', 'three']);
      expect(await repositories.seenPackages(nuvio), {
        _a: <String>{},
        _b: {'one', 'two', 'three'},
      });
      expect(await repositories.seenPackages(_system), isEmpty);
    });

    test("is written with a catalog's other rows, after the repository it "
        'belongs to', () async {
      ExtensionCatalogWrite writeOf(Map<String, Set<String>> seen) =>
          ExtensionCatalogWrite(
            system: nuvio,
            at: DateTime.utc(2026),
            added: [_repository(_b, system: nuvio)],
            seenPackages: seen,
          );
      await catalog.apply(
        writeOf({
          _a: {'one'},
          _b: {'two'},
          'https://nowhere.test': {'three'},
        }),
      );
      await catalog.apply(
        writeOf({
          _a: {'four'},
        }),
      );
      expect(await repositories.seenPackages(nuvio), {
        _a: {'one', 'four'},
        _b: {'two'},
      });
      expect(await repositories.seenPackages(nuvio, url: _b), {
        _b: {'two'},
      });
    });

    test('has no id that is longer than one can be', () async {
      final longest = 'x' * ExtensionIds.longestNuvioScraperId;
      await repositories.markPackagesSeen(nuvio, _a, ['one', longest]);
      await repositories.markPackagesSeen(nuvio, _a, ['${longest}y']);
      expect(await repositories.seenPackages(nuvio), {
        _a: {'one', longest},
      });
    });

    test('tells a watcher of each change, and of nothing else', () async {
      var told = 0;
      final watch = repositories.watchSeen(nuvio).listen((_) => told++);
      addTearDown(watch.cancel);
      await pumpEventQueue();
      expect(told, 1);
      await repositories.markPackagesSeen(nuvio, _a, ['one']);
      await pumpEventQueue();
      expect(told, 2);
      final before = await repositories.seenLengths(nuvio);
      await repositories.markPackagesSeen(nuvio, _a, ['one']);
      expect(await repositories.seenLengths(nuvio), before);
      await repositories.upsert(_repository(_b));
      await repositories.markPackagesSeen(_system, _b, ['one']);
      await catalog.apply(
        ExtensionCatalogWrite(
          system: nuvio,
          at: DateTime.utc(2026),
          addedBy: const {_a: 'made/bringer'},
        ),
      );
      await pumpEventQueue();
      expect(told, 2);
    });

    test('is read and joined on a worker from 16 KiB on, to the '
        'letter', () async {
      var workers = 0;
      Future<R> counted<R>(FutureOr<R> Function() work) {
        workers++;
        return Isolate.run(work);
      }

      final store = ExtensionRepositoryStore(db, runInWorker: counted);
      final writes = ExtensionCatalogStore(db, runInWorker: counted);
      // Each id of 8 characters is 11 as stored: 1,489 of them stay under.
      List<String> ids(int from, int to) => [
        for (var i = from; i < to; i++) 'id${'$i'.padLeft(6, '0')}',
      ];
      await store.markPackagesSeen(nuvio, _a, ids(0, 1400));
      expect((await store.seenPackages(nuvio))[_a], hasLength(1400));
      expect(workers, 0);

      await writes.apply(
        ExtensionCatalogWrite(
          system: nuvio,
          at: DateTime.utc(2026),
          seenPackages: {_a: ids(1300, 1600).toSet()},
        ),
      );
      expect(workers, 1);
      expect((await store.seenPackages(nuvio))[_a], ids(0, 1600).toSet());
      expect(workers, 2);
      await store.markPackagesSeen(nuvio, _a, ['one more']);
      expect(workers, 3);
      expect((await store.seenPackages(nuvio))[_a], {
        ...ids(0, 1600),
        'one more',
      });
    });

    test('is not noted of a repository that has no row', () async {
      await repositories.markPackagesSeen(nuvio, _b, ['one']);
      expect(await repositories.seenPackages(nuvio), isEmpty);
      expect(await notes(), 0);
    });

    test('outlives the removal, and goes with the row', () async {
      await repositories.markPackagesSeen(nuvio, _a, ['one']);
      await repositories.setState(nuvio, _a, ExtensionRepository.removedState);
      expect(await repositories.seenPackages(nuvio), {
        removedAddressOf(_a): {'one'},
      });
      expect(await repositories.seenPackages(nuvio, url: _a), {
        _a: {'one'},
      });
      await repositories.remove(nuvio, _a);
      expect(await notes(), 0);
    });

    test('that can\'t be read counts as not looked at', () async {
      for (final broken in ['not json', '{"a":1}', '7']) {
        await db.customStatement(
          'INSERT OR REPLACE INTO extension_repository_notes '
          '(system, url, seen_json) VALUES (?, ?, ?)',
          [nuvio.name, _a, broken],
        );
        expect(await repositories.seenPackages(nuvio), isEmpty);
      }
      await repositories.markPackagesSeen(nuvio, _a, ['one']);
      expect(await repositories.seenPackages(nuvio), {
        _a: {'one'},
      });
    });
  });
}
