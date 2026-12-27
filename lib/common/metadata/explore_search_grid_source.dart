/// Explore's search as a grid (plan 3S, Task 3S-11): its two metadata
/// services', and which source a target's name gives.
library;

import 'package:riverpod_annotation/riverpod_annotation.dart'
    show ProviderContainer, Ref;
import 'package:sky_core/sky_core.dart' show ExploreSearchGrid;
import 'package:sky_data/sky_data.dart'
    show
        AniListClient,
        AniListFailure,
        AniListTitleLanguage,
        PrefKey,
        PrefKeys,
        TmdbClient,
        TmdbFailure,
        TmdbListItem,
        TmdbPage;
import 'package:sky_extensions/sky_extensions.dart' show CallScope;
import 'package:skystream/common/browse/browse_item.dart';
import 'package:skystream/common/browse/grid_source.dart';
import 'package:skystream/common/data/data_providers.dart'
    show preferencesProvider;
import 'package:skystream/common/extensions/metadata_titles.dart'
    show withScopeToken;
import 'package:skystream/common/metadata/anilist_section_grid_source.dart'
    show aniListGridFailureOf;
import 'package:skystream/common/extensions/stremio_search_grid_source.dart'
    show stremioSearchGridSourceOf;
import 'package:skystream/common/metadata/explore_items.dart'
    show aniListBrowseItemOf, tmdbBrowseItemOf;
import 'package:skystream/common/metadata/explore_words.dart'
    show ExploreMode, aniListTitleLanguageOf, exploreLanguageOf;
import 'package:skystream/common/metadata/metadata_providers.dart'
    show aniListClientProvider, tmdbClientProvider;
import 'package:skystream/common/metadata/tmdb_list_grid_source.dart'
    show tmdbGridFailureOf;

/// The source of [target]'s grid, `gridSourceProvider`'s case for an
/// [ExploreSearchGrid]: the search of the Explore mode that `target.source`
/// names, a metadata service's or the add-ons', or [UnavailableGridSource] when
/// it names none.
///
/// It listens to nothing, so the case is never built again, but the add-ons'
/// where it found none switched on ([stremioSearchGridSourceOf]).
GridSource exploreSearchGridSourceOf(Ref ref, ExploreSearchGrid target) =>
    switch (_modeOf(target)) {
      ExploreMode.stremio => stremioSearchGridSourceOf(ref, target),
      // The container, not this build's ref, which can't be used once the
      // source is disposed.
      _ =>
        exploreServiceSearchOf(ref.container, target) ??
            const UnavailableGridSource(),
    };

/// The Explore mode that [target]'s source names, or null.
ExploreMode? _modeOf(ExploreSearchGrid target) =>
    ExploreMode.values.asNameMap()[target.source];

/// The search of a metadata service that [target]'s source names, or null when
/// it names none: the add-ons' mode has no such service. The source reads its
/// client and Explore's languages through [container] at each call.
ExploreServiceSearch? exploreServiceSearchOf(
  ProviderContainer container,
  ExploreSearchGrid target,
) {
  String stored(PrefKey<String> key) =>
      container.read(preferencesProvider).peek(key);
  return switch (_modeOf(target)) {
    ExploreMode.tmdb => TmdbSearchGridSource(
      target: target,
      client: () => container.read(tmdbClientProvider),
      language: () => exploreLanguageOf(stored(PrefKeys.exploreLanguage)),
    ),
    ExploreMode.anime => AniListSearchGridSource(
      target: target,
      client: () => container.read(aniListClientProvider),
      language: () =>
          aniListTitleLanguageOf(stored(PrefKeys.exploreAnimeTitleLanguage)),
    ),
    ExploreMode.stremio || null => null,
  };
}

/// The search of one metadata service, as a grid's source and as what a person
/// who types is suggested ([suggestions]).
///
/// It has no header of its own, as the page's field says what the grid is of,
/// no filter, and two caption lines, a card's year under its title. Each is
/// equal by its target.
abstract base class ExploreServiceSearch implements GridSource {
  const ExploreServiceSearch(this.target);

  /// What is searched for, and where.
  final ExploreSearchGrid target;

  @override
  String? get title => null;

  @override
  String? get subtitle => null;

  @override
  List<GridFilter> get filters => const [];

  @override
  String? get initialFilter => null;

  @override
  int get captionLines => 2;

  /// The titles of the service's page 1, asked for alone and as a submit asks
  /// it (decision 27). It fails as a page of the grid does.
  Future<List<BrowseItem>> suggestions(CallScope scope) async =>
      (await fetch(GridRequest(page: 0, loaded: 0, filter: null, scope: scope)))
          .items;

  @override
  bool operator ==(Object other) =>
      other is ExploreServiceSearch &&
      other.runtimeType == runtimeType &&
      other.target == target;

  @override
  int get hashCode => Object.hash(runtimeType, target);

  /// Its target, which holds the query's length and never the query.
  @override
  String toString() => '$runtimeType($target)';
}

/// TMDB's films and series for a query, its titles in Explore's language.
///
/// - **A page** is TMDB's next one, asked under the page's scope. TMDB's client
///   drops what it can't show, a person with no title say, so a page of TMDB's
///   may give nothing while more come: the next one is asked then, up to
///   [_mostEmpty] in a row, as an empty page would end the list. The grid's
///   next page starts after all of them, as [GridBatch.sent] counts TMDB's
///   pages here. The suggestions never go past page 1: a letter asks once.
/// - **A failure** is told as a TMDB list's (`tmdbGridFailureOf`).
final class TmdbSearchGridSource extends ExploreServiceSearch {
  const TmdbSearchGridSource({
    required ExploreSearchGrid target,
    required this._client,
    required this._language,
  }) : super(target);

  final TmdbClient Function() _client;

  /// Explore's language, as its tag.
  final String Function() _language;

  static const int _mostEmpty = 4;

  /// TMDB's [page], from 1.
  Future<TmdbPage<TmdbListItem>> _ask(int page, CallScope scope) =>
      withScopeToken(
        scope,
        (token) => _client().search(
          target.query,
          page: page,
          language: _language(),
          cancelToken: token,
        ),
      );

  @override
  Future<List<BrowseItem>> suggestions(CallScope scope) async {
    try {
      final page = await _ask(1, scope);
      return List.unmodifiable(page.items.map(tmdbBrowseItemOf));
    } on TmdbFailure catch (failure) {
      throw tmdbGridFailureOf(failure);
    }
  }

  @override
  Future<GridBatch> fetch(GridRequest request) async {
    try {
      for (var asked = 0; ; asked++) {
        final page = await _ask(request.sent + 1 + asked, request.scope);
        final items = List<BrowseItem>.unmodifiable([
          for (final item in page.items.map(tmdbBrowseItemOf))
            if (!request.holds(item.target)) item,
        ]);
        if (items.isNotEmpty || !page.hasMore || asked == _mostEmpty) {
          return GridBatch(items: items, more: page.hasMore, sent: asked + 1);
        }
      }
    } on TmdbFailure catch (failure) {
      throw tmdbGridFailureOf(failure);
    }
  }
}

/// AniList's anime for a query, each named in Explore's title language. A
/// failure is told as an AniList section's (`aniListGridFailureOf`).
final class AniListSearchGridSource extends ExploreServiceSearch {
  const AniListSearchGridSource({
    required ExploreSearchGrid target,
    required this._client,
    required this._language,
  }) : super(target);

  final AniListClient Function() _client;

  final AniListTitleLanguage Function() _language;

  @override
  Future<GridBatch> fetch(GridRequest request) async {
    try {
      final page = await withScopeToken(
        request.scope,
        (token) => _client().search(
          target.query,
          page: request.page + 1,
          cancelToken: token,
        ),
      );
      final language = _language();
      return GridBatch(
        items: List.unmodifiable([
          for (final media in page.items)
            if (aniListBrowseItemOf(media, language) case final item
                when !request.holds(item.target))
              item,
        ]),
        more: page.hasNextPage,
      );
    } on AniListFailure catch (failure) {
      throw aniListGridFailureOf(failure);
    }
  }
}
