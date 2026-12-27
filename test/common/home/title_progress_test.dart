// Plan 3D (Task 3D-8; Ruling 3D-19; R3-8, HOME-23): a title's progress by
// its history key, one provider per title: its row's position over its
// duration, held to 0..1, for a row that holds one title's own progress (a
// film, or an `other` row); none for a series' or an anime's row, which
// holds one episode's, for a live channel's 0/0, for a row with no duration,
// or for no row. Each value once: a write that leaves the progress as it was
// gives nothing new. A row that can't be read gives none, and no error.
//
// The provider runs over the real history store on a database in memory.
//
// Every title and address is made up.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_data/sky_data.dart'
    show AppDatabase, HistoryEntry, HistoryStore;
import 'package:skystream/common/data/data_providers.dart'
    show appDatabaseProvider, historyStoreProvider;
import 'package:skystream/common/home/title_progress.dart';

import '../../support/first_profile.dart';

/// A history whose rows can't be read: each ask fails.
final class _BrokenHistory extends Fake implements HistoryStore {
  int asked = 0;

  @override
  Stream<HistoryEntry?> watchTitle(String titleUrl) {
    asked++;
    return Stream.error(StateError('a broken row'));
  }
}

/// A container whose history store is the real one over a database in
/// memory, both gone at the test's end.
ProviderContainer _container() {
  final db = AppDatabase.memory();
  addTearDown(db.close);
  final container = ProviderContainer(
    overrides: [appDatabaseProvider.overrideWithValue(db), firstProfileOpen],
  );
  addTearDown(container.dispose);
  return container;
}

/// The history row of the title at [key]: [contentType], played to
/// [positionMs] of [durationMs], written at [updatedAtMs].
HistoryEntry _row(
  String key, {
  required String contentType,
  required int positionMs,
  required int durationMs,
  int updatedAtMs = 1764147600000,
}) => HistoryEntry(
  titleUrl: key,
  title: 'A title',
  posterUrl: 'https://art.test/poster.jpg',
  contentType: contentType,
  provider: 'dev.skystream.home.alpha',
  positionMs: positionMs,
  durationMs: durationMs,
  updatedAtMs: updatedAtMs,
);

/// Each value [titleProgressProvider] gives for [key], from its first.
List<AsyncValue<double?>> _listen(ProviderContainer container, String key) {
  final heard = <AsyncValue<double?>>[];
  container.listen(
    titleProgressProvider(key),
    (_, next) => heard.add(next),
    fireImmediately: true,
  );
  return heard;
}

/// The values [heard] holds, in order: no loading state among them.
List<double?> _values(List<AsyncValue<double?>> heard) => [
  for (final value in heard)
    if (value case AsyncData(:final value)) value,
];

void main() {
  test("a film's progress is its position over its duration, as it "
      'changes', () async {
    final container = _container();
    final history = container.read(historyStoreProvider);
    const key = 'https://alpha.test/title/film';
    await history.saveProgress(
      _row(key, contentType: 'movie', positionMs: 1800000, durationMs: 7200000),
    );
    final heard = _listen(container, key);
    await pumpEventQueue();
    expect(_values(heard), [0.25]);

    await history.saveProgress(
      _row(
        key,
        contentType: 'movie',
        positionMs: 3600000,
        durationMs: 7200000,
        updatedAtMs: 1764147660000,
      ),
    );
    await pumpEventQueue();
    expect(_values(heard), [0.25, 0.5]);

    // A write that leaves the progress as it was, at a newer time, gives
    // nothing new.
    await history.touch(key, timestampMs: 1764147720000, positionMs: 3600000);
    await pumpEventQueue();
    expect(_values(heard), [0.25, 0.5]);
  });

  test('no progress for a series, an anime or a live row, for a row with no '
      'duration, or for no row', () async {
    final container = _container();
    final history = container.read(historyStoreProvider);
    final rows = {
      'series': _row(
        'https://alpha.test/title/series',
        contentType: 'series',
        positionMs: 600000,
        durationMs: 1200000,
      ),
      'anime': _row(
        'https://alpha.test/title/anime',
        contentType: 'anime',
        positionMs: 600000,
        durationMs: 1200000,
      ),
      // A live channel's row is written at 0/0; one with a duration still
      // shows none.
      'live': _row(
        'https://alpha.test/title/live',
        contentType: 'livestream',
        positionMs: 600000,
        durationMs: 1200000,
      ),
      'no duration': _row(
        'https://alpha.test/title/film',
        contentType: 'movie',
        positionMs: 600000,
        durationMs: 0,
      ),
    };
    for (final row in rows.values) {
      await history.saveProgress(row);
    }
    final heard = {
      for (final MapEntry(key: name, value: row) in rows.entries)
        name: _listen(container, row.titleUrl),
      'no row': _listen(container, 'https://alpha.test/title/none'),
    };
    await pumpEventQueue();
    for (final MapEntry(key: name, value: values) in heard.entries) {
      expect(_values(values), [null], reason: name);
    }
  });

  test('a finished film has none, with its mark or by its place', () async {
    final container = _container();
    const key = 'https://alpha.test/title/film';
    await container
        .read(historyStoreProvider)
        .saveProgress(
          _row(
            key,
            contentType: 'movie',
            positionMs: 7500000,
            durationMs: 7200000,
          ),
        );
    final heard = _listen(container, key);
    await pumpEventQueue();
    expect(_values(heard), [null]);
  });

  // The program lead's note of 12-23: an error that one provider hands to the
  // next builds that one again, and asks the database again, without end.
  test("a row that can't be read gives no progress, once, and asks once, under "
      'a provider that watches it too', () async {
    final history = _BrokenHistory();
    final container = ProviderContainer(
      overrides: [historyStoreProvider.overrideWithValue(history)],
    );
    addTearDown(container.dispose);
    final reader = Provider.autoDispose<AsyncValue<double?>>(
      (ref) => ref.watch(titleProgressProvider('https://alpha.test/broken')),
    );
    final heard = <AsyncValue<double?>>[];
    container.listen(
      reader,
      (_, next) => heard.add(next),
      fireImmediately: true,
    );
    await pumpEventQueue(times: 50);
    expect(_values(heard), [null]);
    expect(heard.where((value) => value.hasError), isEmpty);
    expect(history.asked, 1);
  });

  test("an other row's progress shows", () async {
    final container = _container();
    const key = 'https://alpha.test/title/other';
    await container
        .read(historyStoreProvider)
        .saveProgress(
          _row(
            key,
            contentType: 'other',
            positionMs: 900000,
            durationMs: 1800000,
          ),
        );
    final heard = _listen(container, key);
    await pumpEventQueue();
    expect(_values(heard), [0.5]);
  });
}
