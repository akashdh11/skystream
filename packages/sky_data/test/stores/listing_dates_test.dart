// A changed Stremio or Nuvio listing comes with another `lastUpdatedAt`
// (6G-R11, Ruling 2G-32 made narrower): the joins read the rows again by that
// time alone, so one written without it would never reach the runtime. An
// assertion holds whoever writes to it.
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_data/sky_data.dart';

const _url = 'https://r.invalid/made-up-key/manifest.json';

DateTime _ms(int ms) => DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true);

ExtensionRepository _row(ExtensionSystem system, {DateTime? lastUpdatedAt}) =>
    ExtensionRepository(
      system: system,
      url: _url,
      kind: ExtensionRepository.repositoryKind,
      state: ExtensionRepository.activeState,
      position: 0,
      enabled: true,
      addedAt: _ms(1),
      lastUpdatedAt: lastUpdatedAt,
    );

void main() {
  late AppDatabase db;
  late ExtensionRepositoryStore store;
  late ExtensionCatalogStore writes;

  setUp(() {
    db = AppDatabase.memory();
    store = ExtensionRepositoryStore(db);
    writes = ExtensionCatalogStore(db);
  });
  tearDown(() => db.close());

  for (final system in [ExtensionSystem.stremio, ExtensionSystem.nuvio]) {
    group(system.name, () {
      test('a listing that changed is refused with no update time, or with '
          'the one its row has, and nothing is written', () async {
        await store.upsert(_row(system));
        await store.recordCheck(
          system,
          _url,
          at: _ms(5),
          listingJson: 'one',
          updatedAt: _ms(5),
        );
        for (final updatedAt in [null, _ms(5)]) {
          Object? thrown;
          try {
            await store.recordCheck(
              system,
              _url,
              at: _ms(9),
              listingJson: 'two',
              updatedAt: updatedAt,
            );
          } on Object catch (error) {
            thrown = error;
          }
          expect(thrown, isA<AssertionError>());
          expect(
            '$thrown'.contains('made-up-key'),
            isFalse,
            reason: 'an address can hold a key',
          );
          expect(await store.listing(system, _url), 'one');
          expect((await store.list(system)).single.lastCheckedAt, _ms(5));
        }
        // The queue goes on after a refusal.
        await store.recordCheck(
          system,
          _url,
          at: _ms(9),
          listingJson: 'two',
          updatedAt: _ms(9),
        );
        expect(await store.listing(system, _url), 'two');
      });

      test('a first listing needs its time too', () async {
        await store.upsert(_row(system));
        await expectLater(
          store.recordCheck(system, _url, at: _ms(9), listingJson: 'one'),
          throwsA(isA<AssertionError>()),
        );
      });

      test('a check needs none for the listing the row has, for no listing, '
          'or for a failure', () async {
        await store.upsert(_row(system));
        await store.recordCheck(
          system,
          _url,
          at: _ms(5),
          listingJson: 'one',
          updatedAt: _ms(5),
        );
        await store.recordCheck(system, _url, at: _ms(6), listingJson: 'one');
        await store.recordCheck(system, _url, at: _ms(7));
        await store.recordCheck(system, _url, at: _ms(8), error: 'down');
        final row = (await store.list(system)).single;
        expect((row.lastCheckedAt, row.lastUpdatedAt), (_ms(8), _ms(5)));
      });

      test('a row added with its first listing, in one write, may share its '
          'time with it: the row itself is new', () async {
        await writes.apply(
          ExtensionCatalogWrite(
            system: system,
            at: _ms(5),
            added: [_row(system, lastUpdatedAt: _ms(5))],
            checks: [
              ExtensionRepositoryCheck(
                url: _url,
                at: _ms(5),
                listingJson: 'one',
                updatedAt: _ms(5),
              ),
            ],
          ),
        );
        expect(await store.listing(system, _url), 'one');
      });
    });
  }

  test("the other systems' joins read no listing by its time: theirs is not "
      'held to it', () async {
    for (final system in [
      ExtensionSystem.skystream,
      ExtensionSystem.cloudstream,
    ]) {
      await store.upsert(_row(system));
      await store.recordCheck(system, _url, at: _ms(9), listingJson: 'one');
      expect(await store.listing(system, _url), 'one');
    }
  });
}
