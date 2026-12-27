/// What feeds Library's Bookmarks (plan 5A, 5A-R18): the newest bookmarks, as
/// many as its grid has come to.
library;

import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_core/sky_core.dart' show LibraryTab;
import 'package:sky_data/sky_data.dart' show ListedBookmark;
import 'package:skystream/common/data/data_providers.dart'
    show bookmarkStoreProvider;
import 'package:skystream/common/riverpod/never_retry.dart';
import 'package:skystream/features/library/application/once_ready.dart';
import 'package:skystream/features/library/application/saved_limit.dart';

part 'library_bookmarks.g.dart';

/// The newest bookmarks, [savedLimitProvider] of them at most.
/// Invalidating it asks the store again.
///
/// It is kept, so the tab comes back with its cards in its first frame
/// ([onceReadyList]), and the store is asked nothing while nobody looks. While
/// more are read, those that were there stay.
@Riverpod(keepAlive: true, retry: neverRetry)
Stream<List<ListedBookmark>> libraryBookmarks(Ref ref) {
  final limit = ref.watch(savedLimitProvider(LibraryTab.bookmarks));
  return onceReadyList(
    ref,
    () => ref.watch(bookmarkStoreProvider).watchNewest(limit: limit),
  );
}
