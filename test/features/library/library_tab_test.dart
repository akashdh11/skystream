// Plan 5A, task 5A-5 (5A-R20): what Library's tabs hold, which of them the
// first opening shows, and the tab chosen in a run of the app. The numbers run
// over the real stores, on a database in memory that notes what it is asked.

// Library's tab and its ticks can lie in a scope of their own, over a title. These
// tests read the app's own.
// ignore_for_file: riverpod_lint/provider_dependencies

@Timeout(Duration(seconds: 60))
library;

import 'dart:async';

import 'package:drift/drift.dart'
    show ApplyInterceptor, QueryExecutor, QueryInterceptor;
import 'package:drift/native.dart' show NativeDatabase;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show LibraryTab, MultimediaContentType;
import 'package:sky_data/sky_data.dart';
import 'package:skystream/common/data/data_providers.dart';
import 'package:skystream/features/library/application/library_downloads.dart';
import 'package:skystream/features/library/application/library_tab.dart';

import 'support/library_harness.dart' show countsOf;

import '../../app/support/test_preferences.dart';
import '../../support/first_profile.dart';

/// The queries the database was asked, in order.
final class _Asked extends QueryInterceptor {
  final queries = <String>[];

  @override
  Future<List<Map<String, Object?>>> runSelect(
    QueryExecutor executor,
    String statement,
    List<Object?> args,
  ) {
    if (statement.startsWith('SELECT')) queries.add(statement);
    return super.runSelect(executor, statement, args);
  }
}

/// A database that can't read [table] while [isBroken], and counts how often
/// it was asked to.
final class _Broken extends QueryInterceptor {
  _Broken(this.table);

  final String table;
  bool isBroken = true;
  int asked = 0;

  @override
  Future<List<Map<String, Object?>>> runSelect(
    QueryExecutor executor,
    String statement,
    List<Object?> args,
  ) async {
    if (statement.startsWith('SELECT') && statement.contains(table)) {
      asked++;
      if (isBroken) throw Exception('made to fail');
    }
    return super.runSelect(executor, statement, args);
  }
}

/// Bookmarks whose number [answer] gives, each time it is asked for.
final class _Bookmarks extends Fake implements BookmarkStore {
  _Bookmarks(this.answer);

  Stream<int> Function() answer;

  @override
  Stream<int> watchCount() => answer();
}

/// A container over [db]'s stores, whose data layer is ready with [ready], or
/// at once.
ProviderContainer _container(
  AppDatabase db, {
  Future<void>? ready,
  List<Override> overrides = const [],
}) {
  final container = ProviderContainer(
    overrides: [
      appDatabaseProvider.overrideWithValue(db),
      firstProfileOpen,
      dataReadyProvider.overrideWith((ref) => ready ?? Future<void>.value()),
      ...overrides,
    ],
  );
  addTearDown(() async {
    container.dispose();
    await db.close();
  });
  return container;
}

/// Watches the counts until they are [counts], and goes on watching them. The
/// test fails after ten seconds without.
Future<ProviderSubscription<LibraryCounts>> _until(
  ProviderContainer container,
  LibraryCounts counts,
) async {
  final there = Completer<void>();
  final subscription = container.listen(libraryCountsProvider, (_, now) {
    if (now == counts && !there.isCompleted) there.complete();
  }, fireImmediately: true);
  await there.future.timeout(
    const Duration(seconds: 10),
    onTimeout: () => fail('$counts never came, but ${subscription.read()}'),
  );
  return subscription;
}

DownloadRecord _download(String task, {int? episode}) => DownloadRecord(
  taskId: task,
  title: DownloadTitle(
    url: 'https://made.test/show',
    title: 'A show',
    posterUrl: '',
    contentType: MultimediaContentType.series,
  ),
  episode: episode == null
      ? null
      : DownloadEpisode(
          name: 'Episode $episode',
          url: 'https://made.test/show/$episode',
          season: 1,
          episode: episode,
        ),
  createdAtMs: episode ?? 0,
);

final _bookmark = Bookmark(
  url: 'https://made.test/film',
  title: 'A film',
  posterUrl: '',
  contentType: 'movie',
  addedAtMs: 1,
);

const _watched = HistoryEntry(
  titleUrl: 'https://made.test/film',
  title: 'A film',
  posterUrl: '',
  contentType: 'movie',
  positionMs: 1,
  durationMs: 2,
  updatedAtMs: 1,
);

void main() {
  const failed = AsyncError<int>('gone', StackTrace.empty);

  test('the first opening shows the first tab that has something, else '
      'Downloads, once each tab before it has answered', () {
    for (final (counts, tab) in [
      (
        countsOf(downloads: 2, bookmarks: 3, history: true),
        LibraryTab.downloads,
      ),
      (
        countsOf(downloads: 0, bookmarks: 3, history: true),
        LibraryTab.bookmarks,
      ),
      (countsOf(downloads: 0, bookmarks: 0, history: true), LibraryTab.history),
      (
        countsOf(downloads: 0, bookmarks: 0, history: false),
        LibraryTab.downloads,
      ),
      // What comes after it isn't waited for.
      (countsOf(downloads: 2), LibraryTab.downloads),
      (countsOf(downloads: 0, bookmarks: 3), LibraryTab.bookmarks),
      // What comes before it is.
      (countsOf(), null),
      (countsOf(bookmarks: 3, history: true), null),
      (countsOf(downloads: 0, history: true), null),
      (countsOf(downloads: 0, bookmarks: 0), null),
      // One that can't be read holds up nothing.
      (
        const LibraryCounts(downloads: failed, bookmarks: AsyncData(3)),
        LibraryTab.bookmarks,
      ),
      (
        const LibraryCounts(
          downloads: failed,
          bookmarks: failed,
          history: AsyncError('gone', StackTrace.empty),
        ),
        LibraryTab.downloads,
      ),
    ]) {
      expect(counts.first, tab, reason: '$counts');
    }
  });

  test('a badge has the number of downloads and of bookmarks, and there is '
      'none at 0, before the number is known, or on History', () {
    final counts = countsOf(downloads: 12, bookmarks: 0, history: true);
    expect(LibraryTab.values.map(counts.badgeOf), [12, null, null]);
    expect(LibraryTab.values.map(countsOf().badgeOf), [null, null, null]);
    expect(
      const LibraryCounts(downloads: failed).badgeOf(LibraryTab.downloads),
      isNull,
    );
  });

  test(
    'the tab chosen stays until another is, with nobody listening',
    () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      expect(container.read(libraryTabProvider), isNull);
      container.read(libraryTabProvider.notifier).choose(LibraryTab.history);
      await container.pump();
      expect(container.read(libraryTabProvider), LibraryTab.history);
    },
  );

  test('the counts follow the stores, each episode a download of its '
      'own', () async {
    final container = _container(
      AppDatabase(NativeDatabase.memory()),
      // What the player keeps of a title goes with the history.
      overrides: [
        preferencesProvider.overrideWithValue(await testPreferences()),
      ],
    );
    await _until(
      container,
      countsOf(downloads: 0, bookmarks: 0, history: false),
    );

    final downloads = container.read(downloadRecordStoreProvider);
    await downloads.save(_download('a', episode: 1));
    await downloads.save(_download('b', episode: 2));
    await container.read(bookmarkStoreProvider).add(_bookmark);
    await container.read(historyStoreProvider).saveProgress(_watched);
    await _until(
      container,
      countsOf(downloads: 2, bookmarks: 1, history: true),
    );

    await downloads.remove('a');
    await container.read(bookmarkStoreProvider).remove(_bookmark.url);
    await container.read(historyStoreProvider).clear();
    await _until(
      container,
      countsOf(downloads: 1, bookmarks: 0, history: false),
    );
  });

  test('nothing is read before the data layer is ready', () async {
    final asked = _Asked();
    final ready = Completer<void>();
    final container = _container(
      AppDatabase(NativeDatabase.memory().interceptWith(asked)),
      ready: ready.future,
    );
    container.listen(libraryCountsProvider, (_, _) {});
    await pumpEventQueue();
    expect(asked.queries, isEmpty);
    expect(container.read(libraryCountsProvider), countsOf());

    ready.complete();
    await _until(
      container,
      countsOf(downloads: 0, bookmarks: 0, history: false),
    );
  });

  test('an empty list is read once, however long somebody looks at '
      'it', () async {
    final asked = _Asked();
    final container = _container(
      AppDatabase(NativeDatabase.memory().interceptWith(asked)),
    );
    await _until(
      container,
      countsOf(downloads: 0, bookmarks: 0, history: false),
    );
    asked.queries.clear();
    // Longer than the second after which a list nobody looks at is forgotten.
    final watch = Stopwatch()..start();
    while (watch.elapsed < const Duration(milliseconds: 1300)) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
      await container.pump();
    }
    expect(asked.queries, isEmpty);
    expect(
      container.read(libraryCountsProvider),
      countsOf(downloads: 0, bookmarks: 0, history: false),
    );
  });

  test('while nobody looks the stores are asked nothing, and the numbers are '
      'there at once for who comes back', () async {
    final asked = _Asked();
    final container = _container(
      AppDatabase(NativeDatabase.memory().interceptWith(asked)),
    );
    final looking = await _until(
      container,
      countsOf(downloads: 0, bookmarks: 0, history: false),
    );
    looking.close();
    await container.pump();

    asked.queries.clear();
    await container.read(bookmarkStoreProvider).add(_bookmark);
    await pumpEventQueue();
    // The first change in a run of the app asks once for the time of the last.
    expect(asked.queries, [contains('FROM "change_marks"')]);
    asked.queries.clear();
    await container.read(bookmarkStoreProvider).add(_bookmark);
    await pumpEventQueue();
    expect(asked.queries, isEmpty);

    expect(
      container.read(libraryCountsProvider),
      countsOf(downloads: 0, bookmarks: 0, history: false),
      reason: 'the last answers, before anything is asked again',
    );
    await _until(
      container,
      countsOf(downloads: 0, bookmarks: 1, history: false),
    );
  });

  test('a store that fails says so at once and is asked again when told to, '
      'and until it answers it stays failed', () async {
    final store = _Bookmarks(() => Stream.error(Exception('gone')));
    final container = _container(
      AppDatabase(NativeDatabase.memory()),
      overrides: [bookmarkStoreProvider.overrideWithValue(store)],
    );
    container.listen(libraryCountsProvider, (_, _) {});
    await container.pump();
    await pumpEventQueue();
    final shown = container.read(libraryCountsProvider).bookmarks;
    expect((shown.hasError, shown.isLoading), (true, false));

    final answer = StreamController<int>();
    addTearDown(answer.close);
    store.answer = () => answer.stream;
    container.invalidate(libraryBookmarkCountProvider);
    await pumpEventQueue();
    expect(container.read(libraryCountsProvider).bookmarks.hasError, isTrue);
    answer.add(2);
    await _until(
      container,
      countsOf(downloads: 0, bookmarks: 2, history: false),
    );
  });

  // A provider that watches another lets go of it when it changes, until it is
  // made again. Its stream rests meanwhile, and drift reads again when it goes
  // on: a second error, and so on without end.
  for (final (table, shown)
      in <(String, AsyncValue<Object?> Function(LibraryCounts))>[
        ('download_records', (counts) => counts.downloads),
        ('bookmarks', (counts) => counts.bookmarks),
        ('history_entries', (counts) => counts.history),
      ]) {
    test('a database that cannot read its $table is not asked without end, and '
        'its answer is shown once it can', () async {
      final broken = _Broken(table);
      final container = _container(
        AppDatabase(NativeDatabase.memory().interceptWith(broken)),
      );
      var told = 0;
      container.listen(libraryCountsProvider, (_, _) => told++);
      final clock = Stopwatch()..start();
      while (clock.elapsedMilliseconds < 400) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      final state = shown(container.read(libraryCountsProvider));
      expect((state.hasError, state.isLoading), (true, false));
      expect(broken.asked, lessThan(5));
      expect(told, lessThan(10));

      broken.isBroken = false;
      container
        ..invalidate(libraryDownloadsProvider)
        ..invalidate(libraryBookmarkCountProvider)
        ..invalidate(libraryHasHistoryProvider);
      await _until(
        container,
        countsOf(downloads: 0, bookmarks: 0, history: false),
      );
    });
  }
}
