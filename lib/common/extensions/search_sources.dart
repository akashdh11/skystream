/// The seam the search fan-out reads the runtimes through (plan 2J-6,
/// Ruling 2J-5): one SkyStream or CloudStream provider's search, Stremio's
/// search over its add-ons' catalogs, and their items as hits; and TMDB's
/// search, Nuvio's section (Ruling 3G-5).
library;

import 'package:flutter/foundation.dart' show immutable, mapEquals;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_core/sky_core.dart'
    show
        ExtensionId,
        ExtensionSystem,
        MultimediaContentType,
        MultimediaItem,
        ProviderTitle,
        TitleTarget,
        TmdbKind,
        TmdbTitle,
        redactAddresses;
import 'package:sky_data/sky_data.dart' show MetadataCancelled, TmdbClient;
import 'package:sky_extensions/sky_extensions.dart'
    show
        CallPriority,
        CallResult,
        CallScope,
        CloudStreamProviderId,
        CloudStreamRuntime,
        ExtensionCancelled,
        FanOutPacer,
        SkyStreamRuntime,
        StremioRuntime,
        StremioSearchBatch;
import 'package:skystream/common/browse/browse_item.dart';
import 'package:skystream/common/extensions/cloudstream_providers.dart'
    show cloudStreamRuntimeProvider;
import 'package:skystream/common/extensions/extension_providers.dart'
    show skyStreamRuntimeProvider;
import 'package:skystream/common/extensions/metadata_titles.dart'
    show withScopeToken;
import 'package:skystream/common/extensions/searchable_providers.dart';
import 'package:skystream/common/extensions/stremio_addon_ref.dart';
import 'package:skystream/common/extensions/stremio_browse_items.dart';
import 'package:skystream/common/extensions/stremio_providers.dart'
    show stremioRuntimeProvider;
import 'package:skystream/common/metadata/metadata_providers.dart'
    show tmdbClientProvider;

part 'search_sources.g.dart';

/// The most hits a search section holds. Its row shows the first `NfRail`'s
/// `maxItems` (20) of them, and its View all and one provider's grid show them
/// all (SRCH-13). What an answer has past them is dropped: a provider answers a
/// search with a page or two, and forty of them at once must stay small.
///
/// Ruling 2J-5 held what the row shows alone, so the 21st title a provider
/// found could be reached nowhere, as it can in v2 (plan 3I, Task 3I-7c).
const int kSearchSectionMax = 100;

/// One title a search found: what its section's card shows, and opens.
///
/// A hand-written value (Ruling 2J-11): equal by every field, its
/// [posterHeaders] by `mapEquals`, so a widget's `select` sees an unchanged
/// section as unchanged (Ruling 2J-23, M16). Its [toString] holds its title
/// and its target alone, every address cut to its host: a poster's address
/// or its headers can hold a key.
@immutable
final class SearchHit {
  const SearchHit({
    required this.title,
    required this.target,
    this.posterUrl,
    this.posterHeaders,
    this.type,
    this.year,
  });

  /// The title's name, as its provider listed it.
  final String title;

  /// What its card opens (`AppNavigator.openTitle`).
  final TitleTarget target;

  /// Its poster's address, or null for none.
  final String? posterUrl;

  /// The headers its poster is fetched with, or null for none.
  final Map<String, String>? posterHeaders;

  /// Its type, from its item's own type field, or null for none (R3-5).
  final MultimediaContentType? type;

  /// Its year, from its item's own field, or null for none (R3-5).
  final int? year;

  @override
  bool operator ==(Object other) =>
      other is SearchHit &&
      other.title == title &&
      other.target == target &&
      other.posterUrl == posterUrl &&
      mapEquals(other.posterHeaders, posterHeaders) &&
      other.type == type &&
      other.year == year;

  @override
  int get hashCode {
    final headers = posterHeaders;
    return Object.hash(
      title,
      target,
      posterUrl,
      headers == null
          ? null
          : Object.hashAllUnordered([
              for (final MapEntry(:key, :value) in headers.entries)
                Object.hash(key, value),
            ]),
      type,
      year,
    );
  }

  @override
  String toString() => redactAddresses('SearchHit($title, $target)');
}

/// One SkyStream or CloudStream provider's answer, in its order, uncut: its
/// titles, and each item made a hit only when asked.
abstract interface class ProviderAnswer {
  /// Every item's title, in the provider's order: up to its runtime's cap
  /// (5,000), which the search feature's title words judge.
  List<String> get titles;

  /// The item at [index] of [titles], made a hit.
  SearchHit hitAt(int index);
}

/// What the search fan-out asks of the runtimes.
abstract interface class SearchSources {
  /// [provider]'s answer to [query], under [scope], asked of its runtime at
  /// [priority]: a ready SkyStream or CloudStream provider of the
  /// searchable-providers view. It fails with the runtime's
  /// `ExtensionFailure`; a provider its runtime no longer serves fails
  /// `ExtensionCancelled`.
  Future<ProviderAnswer> search(
    SearchableProvider provider,
    String query, {
    required CallScope scope,
    CallPriority priority = CallPriority.onScreen,
  });

  /// The add-on of each catalog a Stremio search of [addons] asks, one per
  /// catalog, in order: what [searchStremio] owes an answer for.
  List<ExtensionId> stremioCatalogs(Set<ExtensionId> addons);

  /// Stremio's search of [query], narrowed to [addons], under [scope], each
  /// catalog's request entering [pacer] on the `http` lane.
  Stream<CallResult<StremioSearchBatch>> searchStremio(
    String query, {
    required Set<ExtensionId> addons,
    required CallScope scope,
    required FanOutPacer pacer,
  });

  /// [batch]'s items as hits, in its order: at most [kSearchSectionMax].
  List<SearchHit> stremioHits(StremioSearchBatch batch);

  /// Whether TMDB's search can be asked: whether TMDB's client has a key,
  /// read at each use (Ruling 3G-5). Without one, Nuvio's section is in no
  /// query.
  bool get canSearchTmdb;

  /// TMDB's search of [query], under [scope]: Nuvio's section, whose scrapers
  /// have no search (Ruling 3G-5). One request, its hits in TMDB's order, at
  /// most [kSearchSectionMax], each with a year: never judged by the title
  /// words. A cancel of [scope] fails it `MetadataCancelled`, a scope
  /// cancelled already before TMDB's client is read. A client that can't be
  /// read fails as itself, and any other failure is one of `TmdbFailure`'s
  /// kinds.
  Future<List<SearchHit>> searchTmdb(String query, {required CallScope scope});
}

/// [SearchSources] over the app's runtimes and TMDB's client, each read at
/// each call, so a runtime or a client built again is the one asked.
///
/// - **SkyStream:** `provider(namespace).search`, the namespace of the
///   plugin's base provider or of its sub-provider. Each item is a hit of
///   `ProviderTitle(plugin, item.url, provider: subId, name: item.title)`.
/// - **CloudStream:** `provider(id).search`. Each item is a hit of
///   `ProviderTitle(plugin, item.url, provider: info.name, name:
///   item.title)`.
/// - **Stremio:** `search(only:, pacer:)`, its catalogs
///   `searchCatalogsFor`'s. Each item is a hit of
///   `StremioTitle(type, id, addonRef: stremioAddonRef(addon), name:)`: the
///   add-on by its ref alone, never its address (Review Focus 5).
/// - **TMDB,** Nuvio's section (Ruling 3G-5): [TmdbClient.search], page 1,
///   in `en-US`, with a cancel token [withScopeToken] gives, so the call's
///   scope cancels the request. An item with no year is dropped, as v2
///   dropped it, and the rest are kept in TMDB's order, unjudged by the
///   title words. Each is a hit of `TmdbTitle(kind, id, name: title)`. It
///   asks TMDB's API alone, with the clearance skipped, as 3A's client
///   does, and never a Nuvio scraper.
///
/// SkyStream's and CloudStream's searches are asked at the call's priority;
/// Stremio's takes none, so its catalogs are asked at `onScreen`. TMDB's is
/// one HTTP request, which no lane holds.
///
/// A hit's poster is the item's (a blank one is none), with the item's
/// headers. Stremio's previews carry none, nor do TMDB's items.
///
/// A hit's type and year are its item's own (Ruling 3G-4): a SkyStream or
/// CloudStream item's `contentType`, `other` read as none, and its `year`; a
/// Stremio preview's `contentType`, which is none for a type nobody knows, and
/// its `year` (its year field, else its release's first four digits); a TMDB
/// item's kind, a film as a movie and a series as a series, and its year.
final class AppSearchSources implements SearchSources {
  /// Sources over the runtimes [skyStream], [cloudStream] and [stremio]
  /// give, and the client [tmdb] gives, each read at each call.
  AppSearchSources({
    required SkyStreamRuntime Function() skyStream,
    required CloudStreamRuntime Function() cloudStream,
    required StremioRuntime Function() stremio,
    required TmdbClient Function() tmdb,
  }) : _skyStream = skyStream,
       _cloudStream = cloudStream,
       _stremio = stremio,
       _tmdb = tmdb;

  final SkyStreamRuntime Function() _skyStream;
  final CloudStreamRuntime Function() _cloudStream;
  final StremioRuntime Function() _stremio;
  final TmdbClient Function() _tmdb;

  @override
  Future<ProviderAnswer> search(
    SearchableProvider provider,
    String query, {
    required CallScope scope,
    CallPriority priority = CallPriority.onScreen,
  }) async {
    final plugin = provider.plugin;
    switch (provider.system) {
      case ExtensionSystem.skystream:
        final subId = provider.provider;
        final namespace = subId == null
            ? SkyStreamRuntime.baseNamespaceOf(plugin.id)
            : SkyStreamRuntime.subNamespaceOf(plugin.id, subId);
        final served = _skyStream().provider(namespace);
        if (served == null) throw ExtensionCancelled(plugin);
        final items = await served.search(
          query,
          scope: scope,
          priority: priority,
        );
        return _ItemsAnswer(
          items,
          (item) => ProviderTitle(
            plugin,
            item.url,
            provider: subId,
            name: item.title,
          ),
        );
      case ExtensionSystem.cloudstream:
        final name = provider.provider;
        final served = name == null
            ? null
            : _cloudStream().provider(
                CloudStreamProviderId.format(plugin, name),
              );
        if (served == null) throw ExtensionCancelled(plugin);
        final found = await served.search(
          query,
          scope: scope,
          priority: priority,
        );
        return _ItemsAnswer(
          found.items,
          (item) => ProviderTitle(
            served.plugin,
            item.url,
            provider: served.info.name,
            name: item.title,
          ),
        );
      case ExtensionSystem.stremio || ExtensionSystem.nuvio:
        throw ArgumentError.value(
          provider,
          'provider',
          'a Stremio add-on is searched by searchStremio, a Nuvio scraper not '
              'at all',
        );
    }
  }

  @override
  List<ExtensionId> stremioCatalogs(Set<ExtensionId> addons) => [
    for (final (addon, _) in _stremio().searchCatalogsFor(addons)) addon.id,
  ];

  @override
  Stream<CallResult<StremioSearchBatch>> searchStremio(
    String query, {
    required Set<ExtensionId> addons,
    required CallScope scope,
    required FanOutPacer pacer,
  }) => _stremio().search(query, scope: scope, only: addons, pacer: pacer);

  @override
  List<SearchHit> stremioHits(StremioSearchBatch batch) {
    final addonRef = stremioAddonRef(batch.addon.id);
    return [
      for (final preview in batch.items.take(kSearchSectionMax))
        _hitOf(stremioBrowseItemOf(preview, addonRef: addonRef)),
    ];
  }

  static SearchHit _hitOf(BrowseItem item) => SearchHit(
    title: item.title,
    target: item.target,
    posterUrl: item.posterUrl,
    type: item.type,
    year: item.year,
  );

  /// [TmdbClient.hasKey], of the client read now. A client that can't be
  /// read can't search.
  @override
  bool get canSearchTmdb {
    try {
      return _tmdb().hasKey;
    } on Object {
      return false;
    }
  }

  @override
  Future<List<SearchHit>> searchTmdb(
    String query, {
    required CallScope scope,
  }) async {
    // A cancelled scope fails MetadataCancelled before the client is read,
    // whatever the client (3G-4's review, M8).
    if (scope.isCancelled) throw const MetadataCancelled();
    final client = _tmdb();
    final page = await withScopeToken(
      scope,
      (token) =>
          client.search(query, page: 1, language: 'en-US', cancelToken: token),
    );
    final hits = <SearchHit>[];
    for (final item in page.items) {
      if (hits.length == kSearchSectionMax) break;
      final year = item.year;
      if (year == null) continue;
      hits.add(
        SearchHit(
          title: item.title,
          target: TmdbTitle(item.kind, item.id, name: item.title),
          posterUrl: item.posterUrl,
          type: _tmdbTypeOf(item.kind),
          year: year,
        ),
      );
    }
    return List.unmodifiable(hits);
  }
}

/// A provider's items as an answer: their titles, and an item made a hit,
/// its target by [_targetOf], only when asked.
final class _ItemsAnswer implements ProviderAnswer {
  _ItemsAnswer(this._items, this._targetOf);

  final List<MultimediaItem> _items;
  final TitleTarget Function(MultimediaItem item) _targetOf;

  @override
  late final List<String> titles = List.unmodifiable([
    for (final item in _items) item.title,
  ]);

  @override
  SearchHit hitAt(int index) {
    final item = _items[index];
    final headers = item.headers;
    return SearchHit(
      title: item.title,
      target: _targetOf(item),
      posterUrl: _posterOf(item.posterUrl),
      posterHeaders: headers == null ? null : Map.unmodifiable(headers),
      type: _typeOf(item.contentType),
      year: item.year,
    );
  }
}

/// [address], or null when it is missing or blank.
String? _posterOf(String? address) =>
    address == null || address.trim().isEmpty ? null : address;

/// An item's [type] as its hit's: `other`, which no card names, is none.
MultimediaContentType? _typeOf(MultimediaContentType type) =>
    type == MultimediaContentType.other ? null : type;

/// A TMDB item's [kind] as its hit's type: a film is a movie, a series a
/// series.
MultimediaContentType _tmdbTypeOf(TmdbKind kind) => switch (kind) {
  TmdbKind.movie => MultimediaContentType.movie,
  TmdbKind.tv => MultimediaContentType.series,
};

/// The search fan-out's sources (plan 2J-6): [AppSearchSources] over the
/// runtimes' providers and TMDB's client's (Ruling 3G-5), read at each call.
/// A test replaces it.
@Riverpod(keepAlive: true)
SearchSources searchSources(Ref ref) => AppSearchSources(
  skyStream: () => ref.read(skyStreamRuntimeProvider),
  cloudStream: () => ref.read(cloudStreamRuntimeProvider),
  stremio: () => ref.read(stremioRuntimeProvider),
  tmdb: () => ref.read(tmdbClientProvider),
);
