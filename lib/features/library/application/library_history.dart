/// What feeds Library's History (plan 5A, 5A-R19): the newest titles that were
/// watched, as many as its grid has come to.
library;

import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_core/sky_core.dart' show LibraryTab;
import 'package:sky_data/sky_data.dart' show WatchedTitle;
import 'package:skystream/common/data/data_providers.dart'
    show historyStoreProvider;
import 'package:skystream/common/riverpod/never_retry.dart';
import 'package:skystream/features/library/application/once_ready.dart';
import 'package:skystream/features/library/application/saved_limit.dart';

part 'library_history.g.dart';

/// The newest titles that were watched, finished ones too, [savedLimitProvider]
/// of them at most. Invalidating it asks the store again.
///
/// It is kept as the bookmarks are ([onceReadyList]).
@Riverpod(keepAlive: true, retry: neverRetry)
Stream<List<WatchedTitle>> libraryHistory(Ref ref) {
  final limit = ref.watch(savedLimitProvider(LibraryTab.history));
  return onceReadyList(
    ref,
    () => ref.watch(historyStoreProvider).watchAll(limit: limit),
  );
}
