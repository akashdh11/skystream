/// Which of its tabs Library shows, and what each of them holds (plan 5A,
/// 5A-R20).
library;

import 'package:flutter/foundation.dart' show immutable;
import 'package:flutter_riverpod/flutter_riverpod.dart'
    show ProviderListenableSelect;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_core/sky_core.dart' show LibraryTab;
import 'package:skystream/common/data/data_providers.dart'
    show bookmarkStoreProvider, historyStoreProvider;
import 'package:skystream/common/riverpod/never_retry.dart';
import 'package:skystream/features/library/application/library_downloads.dart';
import 'package:skystream/features/library/application/once_ready.dart';

part 'library_tab.g.dart';

/// The tab of Library chosen in this run of the app, or null while none has
/// been: Library then shows the first tab that has something
/// ([LibraryCounts.first]) and chooses it.
///
/// It lives as long as the app and is never saved, so Library opens where it
/// was left, and the next run starts with what there is then. After the first
/// opening nothing but the person, `AppNavigator.openLibrary` and a link
/// chooses.
///
/// Library over a title has one of its own (`LibraryOverPage`).
@Riverpod(keepAlive: true, dependencies: [])
class LibraryTabNotifier extends _$LibraryTabNotifier {
  @override
  LibraryTab? build() => null;

  /// Chooses [tab]. The choice stands until the next one.
  void choose(LibraryTab tab) => state = tab;
}

/// The tab Library shows: the one chosen, else the first that has something
/// ([LibraryCounts.first]). Null while neither is known.
///
/// Library chooses the first one as it shows it, which changes nothing here.
@Riverpod(dependencies: [LibraryTabNotifier])
LibraryTab? libraryShownTab(Ref ref) =>
    ref.watch(libraryTabProvider) ??
    ref.watch(libraryCountsProvider.select((counts) => counts.first));

/// What Library's tabs hold, each as far as its store has said.
@immutable
final class LibraryCounts {
  /// What the stores have said of each tab. A count that isn't given is still
  /// to come.
  const LibraryCounts({
    this.downloads = const AsyncLoading(),
    this.bookmarks = const AsyncLoading(),
    this.history = const AsyncLoading(),
  });

  /// How many downloads there are, each episode one of its own.
  final AsyncValue<int> downloads;

  /// How many titles are bookmarked.
  final AsyncValue<int> bookmarks;

  /// Whether anything was watched.
  final AsyncValue<bool> history;

  /// Whether [tab] has something in it. What was known of a store that can't
  /// be read any more is forgotten.
  AsyncValue<bool> holds(LibraryTab tab) => switch (tab) {
    LibraryTab.downloads => downloads.whenData((count) => count > 0),
    LibraryTab.bookmarks => bookmarks.whenData((count) => count > 0),
    LibraryTab.history => history.whenData((some) => some),
  };

  /// The number on [tab]: none while it is empty, not known or can't be read,
  /// and never one on History.
  int? badgeOf(LibraryTab tab) {
    final count = switch (tab) {
      LibraryTab.downloads => downloads,
      LibraryTab.bookmarks => bookmarks,
      LibraryTab.history => null,
    };
    return switch (count) {
      AsyncData(:final value) when value > 0 => value,
      _ => null,
    };
  }

  /// The tab a first opening shows: the first that has something, else
  /// Downloads. Null while a tab before it hasn't answered. One that can't be
  /// read counts as having nothing.
  LibraryTab? get first {
    for (final tab in LibraryTab.values) {
      final held = holds(tab);
      if (held.value case final holds?) {
        if (holds) return tab;
      } else if (!held.hasError) {
        return null;
      }
    }
    return LibraryTab.downloads;
  }

  @override
  bool operator ==(Object other) =>
      other is LibraryCounts &&
      other.downloads == downloads &&
      other.bookmarks == bookmarks &&
      other.history == history;

  @override
  int get hashCode => Object.hash(downloads, bookmarks, history);

  @override
  String toString() =>
      'LibraryCounts(downloads: $downloads, bookmarks: $bookmarks, '
      'history: $history)';
}

/// [LibraryCounts] as the stores change.
///
/// What the stores answered is kept, so Library comes back with its numbers in
/// its first frame, and they are asked nothing while nobody looks: a stream's
/// subscription is paused while its provider has no listener, or none that is
/// on show.
@riverpod
LibraryCounts libraryCounts(Ref ref) => LibraryCounts(
  downloads: ref.watch(libraryDownloadCountProvider),
  bookmarks: ref.watch(libraryBookmarkCountProvider),
  history: ref.watch(libraryHasHistoryProvider),
);

/// [LibraryCounts.downloads], of the list its tab shows
/// ([libraryDownloadsProvider], which asks the store again).
@riverpod
AsyncValue<int> libraryDownloadCount(Ref ref) =>
    ref.watch(libraryDownloadsProvider).whenData((rows) => rows.length);

/// [LibraryCounts.bookmarks]. Invalidating it asks the store again.
@Riverpod(keepAlive: true, retry: neverRetry)
Stream<int> libraryBookmarkCount(Ref ref) =>
    onceReady(ref, () => ref.watch(bookmarkStoreProvider).watchCount());

/// [LibraryCounts.history]. Invalidating it asks the store again.
@Riverpod(keepAlive: true, retry: neverRetry)
Stream<bool> libraryHasHistory(Ref ref) => onceReady(
  ref,
  () => ref
      .watch(historyStoreProvider)
      .watchAll(limit: 1)
      .map((newest) => newest.isNotEmpty)
      .distinct(),
);
