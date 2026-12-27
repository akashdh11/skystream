/// The grid of an AniList section (plan 3F, Ruling 3F-4): all of an Anime
/// row of Explore's, as its View all or a link opens it.
library;

import 'dart:ui' show Locale;

import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_core/sky_core.dart'
    show AniListSectionGrid, redactAddresses;
import 'package:sky_data/sky_data.dart'
    show
        AniListClient,
        AniListFailure,
        AniListFilters,
        AniListNotFound,
        AniListOffline,
        AniListSection,
        AniListTitleLanguage;
import 'package:skystream/common/browse/grid_source.dart';
import 'package:skystream/common/extensions/failure_reason.dart'
    show FailureReason;
import 'package:skystream/common/extensions/metadata_titles.dart'
    show withScopeToken;
import 'package:skystream/common/l10n/app_locale.dart' show appLocaleProvider;
import 'package:skystream/common/l10n/app_texts.dart' show textsIn;
import 'package:skystream/common/metadata/explore_items.dart'
    show aniListBrowseItemOf;
import 'package:skystream/common/metadata/explore_row_titles.dart'
    show exploreAnimeRowTitleOf;
import 'package:skystream/common/metadata/explore_words.dart'
    show aniListTitleLanguageOf;
import 'package:skystream/common/metadata/metadata_providers.dart'
    show aniListClientProvider;

/// The source of [target]'s grid, `gridSourceProvider`'s case for an
/// [AniListSectionGrid] (Ruling 3F-4): an [AniListSectionGridSource], or
/// [UnavailableGridSource] when `target.section` names no [AniListSection].
///
/// It listens to nothing, so the case is never built again (3E's rule,
/// Ruling 3B-33): the source reads AniList's client and the app's language
/// through the container at each call.
GridSource aniListSectionGridSourceOf(Ref ref, AniListSectionGrid target) {
  final section = AniListSection.values.asNameMap()[target.section];
  if (section == null) return const UnavailableGridSource();
  // The container, not this build's ref, which can't be used once the source
  // is disposed: a page in flight then still reads the client, and a client
  // built again is the next call's.
  final container = ref.container;
  return AniListSectionGridSource(
    target: target,
    section: section,
    client: () => container.read(aniListClientProvider),
    locale: () => container.read(appLocaleProvider),
  );
}

/// An AniList section's grid (Ruling 3F-4): page n is AniList's page n + 1
/// of [section], with the target's filters, its titles in the target's title
/// language.
///
/// - **The header:** the target's name, else the row's title in the app's
///   language as it is read, so a language change reaches a page that stays
///   mounted with no new source; no subtitle, no filter, and two caption
///   lines, a card's year under its title.
/// - **A page:** asked under `withScopeToken(request.scope, …)`, its filters
///   the target's genre, year and least score. Its items are
///   `aniListBrowseItemOf`'s in the target's title language, English while it
///   names none or one AniList has not (`aniListTitleLanguageOf`); more is
///   AniList's `hasNextPage` (R3-49).
/// - **`request.background`** is not mapped: AniList's client has no priority
///   lane, and its memo answers a fresh page, with no turn of its queue.
/// - **A failure:** [AniListOffline] is [GridFetchFailed] offline; a
///   not-found is [GridUnavailable], as TMDB's is; any other failure, a rate
///   limit among them, [GridFetchFailed] other. A cancel goes on as it is:
///   the page drops what comes under a scope it cancelled.
///
/// It is equal by its target, as each of its fields follows from it.
final class AniListSectionGridSource implements GridSource {
  /// [target]'s source over [section], read from it, with AniList's client
  /// read through [client] and the app's language through [locale], each at
  /// each call.
  AniListSectionGridSource({
    required this.target,
    required AniListSection section,
    required AniListClient Function() client,
    required Locale Function() locale,
  }) : _section = section,
       _language = aniListTitleLanguageOf(target.titleLanguage ?? _english),
       _client = client,
       _locale = locale;

  /// The grid's target: its section, its filters, its title language and its
  /// name.
  final AniListSectionGrid target;

  final AniListSection _section;
  final AniListTitleLanguage _language;
  final AniListClient Function() _client;
  final Locale Function() _locale;

  /// The target's name, else the row's title in the app's language as it is
  /// read (`appLocaleProvider`, kept alive, so the read makes nothing).
  @override
  String get title =>
      target.name ?? exploreAnimeRowTitleOf(_section, textsIn(_locale()));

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
        (token) => _client().section(
          _section,
          filters: AniListFilters(
            genre: target.genre,
            year: target.year,
            minScore: target.minScore,
          ),
          page: request.page + 1,
          cancelToken: token,
        ),
      );
      return GridBatch(
        items: List.unmodifiable(
          page.items.map((media) => aniListBrowseItemOf(media, _language)),
        ),
        more: page.hasNextPage,
      );
    } on AniListFailure catch (failure) {
      throw aniListGridFailureOf(failure);
    }
  }

  @override
  bool operator ==(Object other) =>
      other is AniListSectionGridSource && other.target == target;

  @override
  int get hashCode => Object.hash(AniListSectionGridSource, target);

  /// Its target, every address cut to its host.
  @override
  String toString() => redactAddresses('AniListSectionGridSource($target)');
}

/// The title language a target that names none is shown in: English's name,
/// as Ruling 3F-4 reads one.
const String _english = 'english';

/// What a grid's page fails with when AniList failed with [failure]: see
/// [AniListSectionGridSource]. Explore's search says the same.
GridFailure aniListGridFailureOf(AniListFailure failure) => switch (failure) {
  AniListOffline() => const GridFetchFailed(FailureReason.offline),
  AniListNotFound() => const GridUnavailable(),
  _ => const GridFetchFailed(FailureReason.other),
};
