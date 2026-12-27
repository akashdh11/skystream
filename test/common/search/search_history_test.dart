// Plan 3G (Task 3G-1; Ruling 3G-2; R3-57): one search history, on sky_data's
// store. v2's two rules for what the panel shows of it, with v2's cases: the
// head of the list for a blank query, else the entries that start with the
// query, then those that hold it, lower-cased, at most the limit (10 with the
// field empty, 4 while typing); and suggestions without the repeat of a shown
// recent, in any case. Then `SearchHistory`: the store's recents, newest
// first, at most 50; a query trimmed, a blank one ignored, a repeat in another
// case folded to the front, the 51st dropping the oldest; a remove and a clear
// reaching the store, whose every reader sees the same list (Explore search's
// share, 3S).
//
// The provider runs over the real store on a database in memory.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_data/sky_data.dart' show AppDatabase, SearchHistoryStore;
import 'package:skystream/common/data/data_providers.dart'
    show appDatabaseProvider, searchHistoryStoreProvider;
import 'package:skystream/common/search/search_history.dart';

import '../../support/first_profile.dart';

/// A container whose search history store is the real one over a database in
/// memory, both gone at the test's end; and the database.
(ProviderContainer, AppDatabase) _container() {
  final db = AppDatabase.memory();
  addTearDown(db.close);
  final container = ProviderContainer(
    overrides: [appDatabaseProvider.overrideWithValue(db), firstProfileOpen],
  );
  addTearDown(container.dispose);
  return (container, db);
}

/// Each list [searchHistoryProvider] gives, from its first. The listening
/// keeps the provider, which is auto-dispose, alive until the test ends.
List<List<String>> _listen(ProviderContainer container) {
  final heard = <List<String>>[];
  container.listen<AsyncValue<List<String>>>(searchHistoryProvider, (_, next) {
    if (next case AsyncData(:final value)) heard.add(value);
  }, fireImmediately: true);
  return heard;
}

void main() {
  test('matchingSearchHistory gives the head of the list, at most the limit, '
      'for a blank query', () {
    const history = ['Mad Max', 'Batman', 'Marriage Story', 'Dune'];
    // v2's cases: the head of the list, and spaces alone are blank.
    expect(matchingSearchHistory(history, '', limit: 2), ['Mad Max', 'Batman']);
    expect(matchingSearchHistory(history, '  ', limit: 1), ['Mad Max']);
    // Fewer than the limit: the whole list.
    expect(
      matchingSearchHistory(history, '', limit: kSearchHistoryEmptyFieldLimit),
      ['Mad Max', 'Batman', 'Marriage Story', 'Dune'],
    );
    // Fifty stored, newest first: ten with the field empty.
    final stored = [for (var i = 50; i >= 1; i--) 'Query $i'];
    expect(
      matchingSearchHistory(stored, ' ', limit: kSearchHistoryEmptyFieldLimit),
      [
        'Query 50',
        'Query 49',
        'Query 48',
        'Query 47',
        'Query 46',
        'Query 45',
        'Query 44',
        'Query 43',
        'Query 42',
        'Query 41',
      ],
    );
    expect(matchingSearchHistory(history, '', limit: 0), isEmpty);
  });

  test('matchingSearchHistory gives prefix matches before contains matches, '
      'lower-cased, at most the limit', () {
    const history = ['Mad Max', 'Batman', 'Marriage Story', 'Dune'];
    // v2's cases. "ma" begins "Mad Max" and "Marriage Story" but only sits
    // inside "Batman": the two the person likelier means come first.
    expect(matchingSearchHistory(history, 'ma', limit: 10), [
      'Mad Max',
      'Marriage Story',
      'Batman',
    ]);
    // Recency within a tier, casing ignored on both sides, the limit kept.
    expect(matchingSearchHistory(history, 'mar', limit: 10), [
      'Marriage Story',
    ]);
    expect(matchingSearchHistory(history, 'DUNE', limit: 10), ['Dune']);
    expect(matchingSearchHistory(history, 'ma', limit: 1), ['Mad Max']);
    expect(matchingSearchHistory(history, 'ma', limit: 0), isEmpty);
    expect(matchingSearchHistory(history, 'ma', limit: -1), isEmpty);
    expect(matchingSearchHistory(history, 'zzz', limit: 10), isEmpty);
    // While typing: four of six matches, those that begin with the query
    // first, the query trimmed.
    const many = [
      'Batman',
      'Man of Steel',
      'Superman',
      'Mandalorian',
      'Iron Man',
      'Manhunter',
      'Dune',
    ];
    expect(
      matchingSearchHistory(many, '  MAN ', limit: kSearchHistoryTypingLimit),
      ['Man of Steel', 'Mandalorian', 'Manhunter', 'Batman'],
    );
  });

  test('withoutDuplicatedHistory drops a suggestion that repeats a shown '
      'recent, in any case', () {
    // v2's cases.
    expect(
      withoutDuplicatedHistory(['Dune', 'Dune: Part Two', 'Arrival'], ['dune']),
      ['Dune: Part Two', 'Arrival'],
    );
    expect(withoutDuplicatedHistory(['Dune'], const []), ['Dune']);
    // The other way round: a suggestion in lower case, a recent in capitals.
    expect(
      withoutDuplicatedHistory(
        ['dune', 'ARRIVAL', 'Alien'],
        ['DUNE', 'Arrival'],
      ),
      ['Alien'],
    );
    expect(withoutDuplicatedHistory(const [], ['Dune']), isEmpty);
  });

  test("SearchHistory streams the store's recents, newest first, at most "
      '50', () async {
    final (container, db) = _container();
    final heard = _listen(container);
    await pumpEventQueue();
    expect(heard, [<String>[]], reason: 'an empty store gives an empty list');

    // Sixty rows, which a store with a larger bound than the app's leaves in
    // the table: the history reads the newest 50.
    await SearchHistoryStore(
      db,
      maxEntries: 60,
    ).replaceAll([for (var i = 60; i >= 1; i--) 'Stored query $i']);
    await pumpEventQueue();
    expect(heard.last, hasLength(50));
    expect(heard.last.first, 'Stored query 60');
    expect(heard.last.last, 'Stored query 11');
    expect(heard.last, [for (var i = 60; i >= 11; i--) 'Stored query $i']);

    // A write through the app's store, as any of its readers makes one.
    await container.read(searchHistoryStoreProvider).add('A newer query');
    await pumpEventQueue();
    expect(heard.last, [
      'A newer query',
      for (var i = 60; i >= 12; i--) 'Stored query $i',
    ]);
  });

  test('add trims, ignores a blank query, and folds a repeat in another case '
      'to the front', () async {
    final (container, _) = _container();
    final heard = _listen(container);
    final store = container.read(searchHistoryStoreProvider);
    final history = container.read(searchHistoryProvider.notifier);

    await history.add('  Dune  ');
    await history.add('Arrival');
    await pumpEventQueue();
    expect(heard.last, ['Arrival', 'Dune']);

    await history.add('   ');
    await history.add('');
    await pumpEventQueue();
    expect(heard.last, ['Arrival', 'Dune']);
    expect(await store.recent(), ['Arrival', 'Dune']);

    // The repeat moves to the front with the casing just typed: one row.
    await history.add('dune');
    await pumpEventQueue();
    expect(heard.last, ['dune', 'Arrival']);
    expect(await store.recent(), ['dune', 'Arrival']);
  });

  test('the 51st query drops the oldest, from the table too', () async {
    final (container, db) = _container();
    final heard = _listen(container);
    final history = container.read(searchHistoryProvider.notifier);
    for (var i = 1; i <= 50; i++) {
      await history.add('Query $i');
    }
    await pumpEventQueue();
    expect(heard.last, hasLength(50));
    expect(heard.last.last, 'Query 1');

    await history.add('Query 51');
    await pumpEventQueue();
    expect(heard.last, hasLength(50));
    expect(heard.last.first, 'Query 51');
    expect(heard.last.last, 'Query 2');
    expect(heard.last, isNot(contains('Query 1')));
    // Gone from the table, not hidden by the read's limit (Ruling 3G-33).
    final rows = await db.select(db.searchHistory).get();
    expect(rows, hasLength(50));
    expect([for (final row in rows) row.query], isNot(contains('Query 1')));
  });

  test('the history is auto-dispose: it keeps nothing of its own, and its '
      'next reader reads the store again (Ruling 3G-33)', () {
    expect(searchHistoryProvider.isAutoDispose, isTrue);
  });

  test('remove and clear reach the store, and a second reader of the store '
      'sees the same list', () async {
    final (container, _) = _container();
    final heard = _listen(container);
    final store = container.read(searchHistoryStoreProvider);
    // Explore search shares the one store (3S): a second reader of it, beside
    // the history.
    final second = <List<String>>[];
    final reading = store.watchRecent().listen(second.add);
    addTearDown(reading.cancel);
    final history = container.read(searchHistoryProvider.notifier);
    for (final query in ['Dune', 'Arrival', 'Alien']) {
      await history.add(query);
    }
    await pumpEventQueue();
    expect(heard.last, ['Alien', 'Arrival', 'Dune']);
    expect(second.last, ['Alien', 'Arrival', 'Dune']);

    // The row goes whatever its casing.
    await history.remove('ARRIVAL');
    await pumpEventQueue();
    expect(heard.last, ['Alien', 'Dune']);
    expect(second.last, ['Alien', 'Dune']);
    expect(await store.recent(), ['Alien', 'Dune']);

    await history.clear();
    await pumpEventQueue();
    expect(heard.last, isEmpty);
    expect(second.last, isEmpty);
    expect(await store.recent(), isEmpty);
  });
}
