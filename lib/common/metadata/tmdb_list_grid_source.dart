/// The grid of a TMDB list (plan 3F, Ruling 3F-4): all of a TMDB row of
/// Explore's, as its View all or a link opens it.
library;

import 'dart:ui' show Locale;

import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_core/sky_core.dart' show TmdbListGrid, redactAddresses;
import 'package:sky_data/sky_data.dart'
    show
        TmdbClient,
        TmdbFailure,
        TmdbFilters,
        TmdbList,
        TmdbNoKey,
        TmdbNotFound,
        TmdbOffline,
        TmdbRefused;
import 'package:skystream/common/browse/grid_source.dart';
import 'package:skystream/common/extensions/failure_reason.dart'
    show FailureReason;
import 'package:skystream/common/extensions/metadata_titles.dart'
    show withScopeToken;
import 'package:skystream/common/l10n/app_locale.dart' show appLocaleProvider;
import 'package:skystream/common/l10n/app_texts.dart' show textsIn;
import 'package:skystream/common/metadata/explore_items.dart'
    show tmdbBrowseItemOf;
import 'package:skystream/common/metadata/explore_row_titles.dart'
    show exploreTmdbRowTitleOf;
import 'package:skystream/common/metadata/explore_words.dart'
    show exploreOriginalLanguageOf, kExploreDefaultLanguage;
import 'package:skystream/common/metadata/metadata_providers.dart'
    show tmdbClientProvider;

/// The source of [target]'s grid, `gridSourceProvider`'s case for a
/// [TmdbListGrid] (Ruling 3F-4): a [TmdbListGridSource], or
/// [UnavailableGridSource] when `target.list` names no [TmdbList], or
/// `target.genre` is given and isn't a genre's id in decimal.
///
/// It listens to nothing, so the case is never built again (3E's rule,
/// Ruling 3B-33): the source reads TMDB's client and the app's language
/// through the container at each call, and TMDB's client reads the key at
/// each call too.
GridSource tmdbListGridSourceOf(Ref ref, TmdbListGrid target) {
  final list = TmdbList.values.asNameMap()[target.list];
  final genre = target.genre;
  final genreId = genre == null ? null : _genreIdOf(genre);
  if (list == null || (genre != null && genreId == null)) {
    return const UnavailableGridSource();
  }
  // The container, not this build's ref, which can't be used once the source
  // is disposed: a page in flight then still reads the client, and a client
  // built again is the next call's.
  final container = ref.container;
  return TmdbListGridSource(
    target: target,
    list: list,
    genreId: genreId,
    client: () => container.read(tmdbClientProvider),
    locale: () => container.read(appLocaleProvider),
  );
}

/// [genre] as a TMDB genre's id: digits alone, as a location carries one,
/// else null. `int.tryParse` would take a sign, spaces about it and `0x`.
int? _genreIdOf(String genre) =>
    _decimal.hasMatch(genre) ? int.tryParse(genre) : null;

/// Digits alone, one at least.
final RegExp _decimal = RegExp(r'^[0-9]+$');

/// A TMDB list's grid (Ruling 3F-4): page n is TMDB's page n + 1 of [list],
/// with the target's filters, its titles in en-US.
///
/// - **The header:** the target's name, else the row's title in the app's
///   language as it is read, so a language change reaches a page that stays
///   mounted with no new source, and as Explore calls the row while the
///   target's filters narrow it; no subtitle, no filter, and two caption
///   lines, a card's year under its title.
/// - **A page:** asked under `withScopeToken(request.scope, …)`, its filters
///   the target's genre, year and least rating, and the Explore language's
///   part, none for en-US or a code `kExploreLanguages` doesn't list
///   (`exploreOriginalLanguageOf`); its titles in en-US whatever the app's
///   language, as Explore's rows ask them. Its items are `tmdbBrowseItemOf`'s,
///   and more is TMDB's `hasMore`.
/// - **`request.background`** is not mapped: TMDB's client has no priority
///   lane, and its drift cache answers a fresh page.
/// - **A failure:** no key, a refused key and a not-found are
///   [GridUnavailable]; [TmdbOffline], a 403 that is no bot check among
///   them, is [GridFetchFailed] offline; any other failure, a rate limit
///   among them, [GridFetchFailed] other. A cancel goes on as it is: the
///   page drops what comes under a scope it cancelled.
///
/// It is equal by its target, as each of its fields follows from it.
final class TmdbListGridSource implements GridSource {
  /// [target]'s source over [list] and the genre's id [genreId], both read
  /// from it, with TMDB's client read through [client] and the app's
  /// language through [locale], each at each call.
  TmdbListGridSource({
    required this.target,
    required TmdbList list,
    required int? genreId,
    required TmdbClient Function() client,
    required Locale Function() locale,
  }) : _list = list,
       _genreId = genreId,
       _client = client,
       _locale = locale;

  /// The grid's target: its list, its filters and its name.
  final TmdbListGrid target;

  final TmdbList _list;
  final int? _genreId;
  final TmdbClient Function() _client;
  final Locale Function() _locale;

  /// What the list is filtered by: the target's genre, year and least rating,
  /// and the Explore language's part.
  TmdbFilters get _filters => TmdbFilters(
    genreId: _genreId,
    year: target.year,
    minRating: target.minRating,
    originalLanguage: exploreOriginalLanguageOf(
      target.language ?? kExploreDefaultLanguage,
    ),
  );

  /// The target's name, else the row's title in the app's language as it is
  /// read (`appLocaleProvider`, kept alive, so the read makes nothing).
  @override
  String get title =>
      target.name ??
      exploreTmdbRowTitleOf(
        _list,
        textsIn(_locale()),
        narrowed: !_filters.isEmpty,
      );

  @override
  String? get subtitle => null;

  /// No filter: the target's are the grid's.
  @override
  List<GridFilter> get filters => const [];

  @override
  String? get initialFilter => null;

  /// Two caption lines: a card's year under its title.
  @override
  int get captionLines => 2;

  @override
  Future<GridBatch> fetch(GridRequest request) async {
    try {
      final page = await withScopeToken(
        request.scope,
        (token) => _client().list(
          _list,
          filters: _filters,
          page: request.page + 1,
          language: 'en-US',
          cancelToken: token,
        ),
      );
      return GridBatch(
        items: List.unmodifiable(page.items.map(tmdbBrowseItemOf)),
        more: page.hasMore,
      );
    } on TmdbFailure catch (failure) {
      throw tmdbGridFailureOf(failure);
    }
  }

  @override
  bool operator ==(Object other) =>
      other is TmdbListGridSource && other.target == target;

  @override
  int get hashCode => Object.hash(TmdbListGridSource, target);

  /// Its target, every address cut to its host.
  @override
  String toString() => redactAddresses('TmdbListGridSource($target)');
}

/// What a grid's page fails with when TMDB failed with [failure]: see
/// [TmdbListGridSource]. Explore's search says the same.
GridFailure tmdbGridFailureOf(TmdbFailure failure) => switch (failure) {
  TmdbNoKey() || TmdbRefused() || TmdbNotFound() => const GridUnavailable(),
  TmdbOffline() => const GridFetchFailed(FailureReason.offline),
  _ => const GridFetchFailed(FailureReason.other),
};
