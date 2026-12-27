/// What feeds the collections in Library's Bookmarks and the page of each (batch 1,
/// part 12).
library;

import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_data/sky_data.dart' show ListedBookmark, TitleCollection;
import 'package:skystream/common/data/data_providers.dart'
    show collectionStoreProvider;
import 'package:skystream/common/riverpod/never_retry.dart';
import 'package:skystream/features/library/application/once_ready.dart';

part 'library_collections.g.dart';

/// The person's collections, in the order they were made. Invalidating it asks the
/// store again.
///
/// It is kept, as the bookmarks are, so that the tab comes back whole.
@Riverpod(keepAlive: true, retry: neverRetry)
Stream<List<TitleCollection>> libraryCollections(Ref ref) =>
    onceReady(ref, () => ref.watch(collectionStoreProvider).watchAll());

/// The titles of the collection [id], in the person's order.
///
/// It is kept, so that the page comes back with its cards, and its place among
/// them, when another tab was looked at.
@Riverpod(keepAlive: true, retry: neverRetry)
Stream<List<ListedBookmark>> collectionTitles(Ref ref, String id) =>
    onceReady(ref, () => ref.watch(collectionStoreProvider).watchTitles(id));
