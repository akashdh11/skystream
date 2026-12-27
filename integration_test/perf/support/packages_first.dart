/// Search's own sources with the SkyStream packages answering first (plan 3I,
/// decision 6): the results show in the order the answers come, and a suite
/// that walks or holds through them needs the same rows on every run.
library;

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart' show Ref;
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:sky_core/sky_core.dart' show ExtensionId;
import 'package:sky_extensions/sky_extensions.dart'
    show CallPriority, CallResult, CallScope, FanOutPacer, StremioSearchBatch;
import 'package:skystream/common/extensions/search_sources.dart'
    show
        ProviderAnswer,
        SearchHit,
        SearchSources,
        searchSources,
        searchSourcesProvider;
import 'package:skystream/common/extensions/searchable_providers.dart'
    show SearchableProvider;

/// `searchSourcesProvider` overridden with the app's own sources, TMDB's and
/// Stremio's answers held back until [packages] packages have ended
/// ([PackagesFirstSources]).
Override packagesFirst(int packages) => searchSourcesProvider.overrideWith(
  (Ref ref) => PackagesFirstSources(searchSources(ref), packages: packages),
);

/// [SearchSources] that ask TMDB and Stremio once every package's search of the
/// query has ended, whatever it came to. The fan-out asks the packages through
/// their lane, and TMDB and Stremio in the turn of the submit, so the first of
/// those two opens the wait. The rest goes through as it is.
final class PackagesFirstSources implements SearchSources {
  /// [_sources], waiting for [packages] searches.
  PackagesFirstSources(this._sources, {required this.packages});

  final SearchSources _sources;

  /// How many packages' searches a query asks.
  final int packages;

  /// How many of them the query's wait still needs.
  int _left = 0;
  Completer<void> _ended = Completer<void>();

  Future<void> _packagesEnded() {
    if (_left == 0) {
      _left = packages;
      _ended = Completer<void>();
    }
    return _ended.future;
  }

  @override
  Future<ProviderAnswer> search(
    SearchableProvider provider,
    String query, {
    required CallScope scope,
    CallPriority priority = CallPriority.onScreen,
  }) => _sources
      .search(provider, query, scope: scope, priority: priority)
      .whenComplete(() {
        if (_left > 0 && --_left == 0) _ended.complete();
      });

  @override
  List<ExtensionId> stremioCatalogs(Set<ExtensionId> addons) =>
      _sources.stremioCatalogs(addons);

  @override
  Stream<CallResult<StremioSearchBatch>> searchStremio(
    String query, {
    required Set<ExtensionId> addons,
    required CallScope scope,
    required FanOutPacer pacer,
  }) => Stream.fromFuture(_packagesEnded()).asyncExpand(
    (_) => _sources.searchStremio(
      query,
      addons: addons,
      scope: scope,
      pacer: pacer,
    ),
  );

  @override
  List<SearchHit> stremioHits(StremioSearchBatch batch) =>
      _sources.stremioHits(batch);

  @override
  bool get canSearchTmdb => _sources.canSearchTmdb;

  @override
  Future<List<SearchHit>> searchTmdb(
    String query, {
    required CallScope scope,
  }) => _packagesEnded().then((_) => _sources.searchTmdb(query, scope: scope));
}
