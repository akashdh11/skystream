// What a catalog's commits compare with (plan 6C-3, R6): the ledger's count,
// and the length of the stored listings, which it keeps for them.

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_data/sky_data.dart';
import 'package:sky_extensions/sky_extensions.dart';
import 'package:sky_extensions/src/catalog/catalog_ledger.dart';

import 'catalog_rig.dart';

const _sky = ExtensionSystem.skystream;
const _a = 'https://a.test/repo.json';
const _b = 'https://b.test/repo.json';
const _one = ExtensionId(_sky, 'com.example.one');

void main() {
  test('what nobody touched is unchanged since any moment, and what changed '
      'hands since every later one', () {
    final ledger = CatalogLedger(_sky, () => throw StateError('no row read'));
    final start = ledger.moment;
    expect(ledger.repositoryUnchanged(_a, since: start), isTrue);
    expect(ledger.extensionUnchanged(_one, since: start), isTrue);

    ledger.repositoryChanged(_a);
    final added = ledger.moment;
    expect(added, greaterThan(start));
    expect(ledger.repositoryUnchanged(_a, since: start), isFalse);
    expect(ledger.repositoryUnchanged(_a, since: added), isTrue);
    expect(ledger.repositoryUnchanged(_b, since: start), isTrue);
    expect(ledger.extensionUnchanged(_one, since: start), isTrue);

    ledger.extensionChanged(_one);
    expect(ledger.extensionUnchanged(_one, since: added), isFalse);
    expect(ledger.repositoryUnchanged(_a, since: added), isTrue);
  });

  test('a removal and an add again are two changes, though the row reads as '
      'before', () {
    final ledger = CatalogLedger(_sky, () => throw StateError('no row read'))
      ..repositoryChanged(_a);
    final asked = ledger.moment;
    ledger
      ..repositoryChanged(_a)
      ..repositoryChanged(_a);
    expect(ledger.moment, asked + 2);
    expect(ledger.repositoryUnchanged(_a, since: asked), isFalse);
  });

  test(
    'the total is read from the rows once, and follows what is written',
    () async {
      final stores = catalogRig();
      var reads = 0;
      final ledger = CatalogLedger(_sky, () {
        reads++;
        return stores.repositories;
      });
      Future<void> store(String url, String? listing) async {
        await stores.repositories.upsert(
          ExtensionRepository(
            system: _sky,
            url: url,
            kind: ExtensionRepository.repositoryKind,
            state: ExtensionRepository.activeState,
            addedAt: DateTime.utc(2026),
          ),
        );
        if (listing == null) return;
        await stores.repositories.recordCheck(
          _sky,
          url,
          at: DateTime.utc(2026),
          listingJson: listing,
        );
      }

      await store(_a, 'x' * 30);
      await store(_b, null);
      // Told before anybody asked for the total: the rows say it.
      ledger.listingWritten(_a, 30);
      expect((await ledger.total()).length, 30);
      ledger
        ..listingWritten(_b, 12)
        ..listingWritten(_a, 7);
      expect((await ledger.total()).length, 19);
      ledger.listingWritten(_a, 0);
      expect((await ledger.total()).length, 12);
      expect(reads, 1);
    },
  );

  group('a batch counts what it wrote once that is written', () {
    ExtensionPluginRemoval removal() =>
        const ExtensionPluginRemoval(id: _one, expectedVersion: '1');

    test('so who read the count, and then a row as it was before, finds it '
        'changed', () async {
      final stores = catalogRig();
      final ledger = CatalogLedger(_sky, () => stores.repositories);
      await stores.plugins.setInstalled(_one, version: '1');
      // Other writes go first: this one waits behind them.
      final others = [
        for (var i = 0; i < 20; i++)
          stores.plugins.setInstalled(
            ExtensionId(_sky, 'com.example.other$i'),
            version: '1',
          ),
      ];
      var isWritten = false;
      final writing = (CatalogBatch(_sky, ledger: ledger)..remove(removal()))
          .commit(
            store: stores.writes,
            repositories: stores.repositories,
            plugins: stores.plugins,
            at: DateTime.utc(2026),
          )
          .whenComplete(() => isWritten = true);
      final readBefore = <int>[];
      while (!isWritten) {
        final since = ledger.moment;
        final row = await stores.plugins.get(_one);
        if (row!.installed) readBefore.add(since);
      }
      await writing;
      await Future.wait(others);
      expect(readBefore, isNotEmpty);
      expect([
        for (final since in readBefore)
          if (ledger.extensionUnchanged(_one, since: since)) since,
      ], isEmpty);
    });

    test('and one that could not be written counts for nothing', () async {
      final stores = catalogRig();
      final ledger = CatalogLedger(_sky, () => stores.repositories);
      await stores.plugins.setInstalled(_one, version: '1');
      await stores.closeOther();
      await expectLater(
        (CatalogBatch(_sky, ledger: ledger)..remove(removal())).commit(
          store: stores.otherWrites,
          repositories: stores.repositories,
          plugins: stores.plugins,
          at: DateTime.utc(2026),
        ),
        throwsA(anything),
      );
      expect(ledger.extensionUnchanged(_one, since: 0), isTrue);
    });
  });

  test('one action\'s total is its own: what it admits and never writes '
      'leaves the next one\'s', () async {
    final stores = catalogRig();
    final ledger = CatalogLedger(_sky, () => stores.repositories);
    expect((await ledger.total()).admit(0, 40), isTrue);
    expect((await ledger.total()).length, 0);
  });
}
