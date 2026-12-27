/// The genres a mode's filters offer (plan 3F, Rulings 3F-9 and 3F-11):
/// TMDB's, asked in the app's language and merged, and AniList's fixed 18.
library;

import 'package:flutter/foundation.dart' show SynchronousFuture;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_core/sky_core.dart' show TmdbKind;
import 'package:sky_data/sky_data.dart' show TmdbGenreItem;
import 'package:sky_extensions/sky_extensions.dart' show CallScope;
import 'package:skystream/common/extensions/metadata_titles.dart'
    show withScopeToken;
import 'package:skystream/common/l10n/app_locale.dart' show appLocaleProvider;
import 'package:skystream/common/metadata/explore_words.dart';
import 'package:skystream/common/metadata/metadata_providers.dart'
    show tmdbClientProvider;
import 'package:skystream/common/riverpod/never_retry.dart';

part 'explore_genres.g.dart';

/// [mode]'s genres, which the filters' Genre tab lists after "Any genre"
/// (Rulings 3F-9 and 3F-11): auto-dispose, so the overlay's watch is what
/// keeps a member, one a mode.
///
/// - **Anime's** are AniList's fixed 18 ([kExploreAniListGenres]), at once,
///   and ask nothing.
/// - **TMDB's** are films' and series' (`TmdbClient.genres`), named in the
///   app's language ([appLocaleProvider], through [exploreGenreLanguageOf]),
///   never in the Explore language, which filters titles and names no genre.
///   The app's language is one it ships, so a device's raw locale never
///   reaches TMDB. In en-US that is two lists, and in any other language
///   four: the language's two and en-US's two, which fill their blanks. They
///   are asked at once and merged by [mergeTmdbGenres]. TMDB's client keeps
///   an answer in its memo, so a member built again asks again only once
///   that has gone.
/// - **Each build asks under a scope of its own** ([CallScope]), each list
///   with a token of its own ([withScopeToken]), and cancels the scope at
///   its dispose, which riverpod brings when the member goes, as when the
///   overlay closes mid-load, or when it builds again: no list it asked
///   keeps running, and none lands (Ruling 3A-25; Ruling 3F-33, M4).
/// - **A failure fails the member,** no key among them (`TmdbNoKey`): the
///   error is TMDB's client's failure, which names its kind and holds no key
///   and no address. Riverpod never runs it again by itself ([neverRetry]):
///   the Genre tab shows the failure and a Retry row, which invalidates the
///   member.
@Riverpod(retry: neverRetry)
Future<List<ExploreGenre>> exploreGenres(Ref ref, ExploreMode mode) =>
    switch (mode) {
      ExploreMode.anime => SynchronousFuture(kExploreAniListGenres),
      ExploreMode.tmdb => _tmdbGenresOf(ref),
      ExploreMode.stremio => SynchronousFuture(const []),
    };

/// TMDB's genres in the app's language, asked under a scope that the
/// member's dispose cancels.
Future<List<ExploreGenre>> _tmdbGenresOf(Ref ref) async {
  final client = ref.watch(tmdbClientProvider);
  final language = exploreGenreLanguageOf(ref.watch(appLocaleProvider));
  final scope = CallScope();
  ref.onDispose(scope.cancel);
  Future<List<TmdbGenreItem>> genres(TmdbKind kind, String language) =>
      withScopeToken(
        scope,
        (token) => client.genres(kind, language: language, cancelToken: token),
      );
  final english = language == kExploreDefaultLanguage;
  final lists = await Future.wait([
    genres(TmdbKind.movie, language),
    genres(TmdbKind.tv, language),
    if (!english) ...[
      genres(TmdbKind.movie, kExploreDefaultLanguage),
      genres(TmdbKind.tv, kExploreDefaultLanguage),
    ],
  ]);
  return mergeTmdbGenres(
    films: lists[0],
    series: lists[1],
    filmsInEnglish: english ? const [] : lists[2],
    seriesInEnglish: english ? const [] : lists[3],
  );
}

/// TMDB's genres as the filters list them (Ruling 3F-9): [films]' and
/// [series]' in the app's language, merged by id, each an [ExploreGenre] of
/// its id in decimal and its name.
///
/// - A genre takes its first name that is not blank (empty, or spaces
///   alone), [films]' before [series]'.
/// - One with none there takes its first from en-US's lists,
///   [filmsInEnglish] before [seriesInEnglish], which a language other than
///   English asks beside its own. A genre in en-US's lists alone is filled
///   so too: TMDB's client leaves out a genre whose name is blank in the
///   language asked.
/// - One blank everywhere is dropped.
///
/// They are sorted by name, and by id where two share one, and can't be
/// changed.
List<ExploreGenre> mergeTmdbGenres({
  required List<TmdbGenreItem> films,
  required List<TmdbGenreItem> series,
  List<TmdbGenreItem> filmsInEnglish = const [],
  List<TmdbGenreItem> seriesInEnglish = const [],
}) {
  final names = <int, String>{};
  void fill(List<TmdbGenreItem> genres) {
    for (final genre in genres) {
      if (genre.name.trim().isEmpty) continue;
      names.putIfAbsent(genre.id, () => genre.name);
    }
  }

  // The language's names first, films' before series'; then en-US's, for
  // the genres still without one.
  fill(films);
  fill(series);
  fill(filmsInEnglish);
  fill(seriesInEnglish);
  final merged = names.entries.toList()
    ..sort((a, b) {
      final byName = a.value.compareTo(b.value);
      return byName != 0 ? byName : a.key.compareTo(b.key);
    });
  return List.unmodifiable([
    for (final MapEntry(:key, :value) in merged) ExploreGenre('$key', value),
  ]);
}
