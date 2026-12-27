/// Which of TMDB's titles a provider's title is (plan 4G, 4G-R3 and 4G-R4).
///
/// **Another title's cast is worse than none.** An extension names its titles as it
/// likes, and thousands of films share their name with another. So here the name, the
/// kind and the year all have to be the title's, and in doubt it is none of them.
library;

import 'package:sky_core/sky_core.dart'
    show MultimediaContentType, MultimediaItem, TmdbKind;
import 'package:sky_data/sky_data.dart' show TmdbListItem, TmdbTitlePage;
import 'package:skystream/common/extensions/title_kind.dart'
    show TitleKind, titleKindOf;
import 'package:skystream/common/extensions/title_service.dart'
    show LoadedTitle;
import 'package:skystream/common/search/title_closeness.dart';

/// What TMDB calls [title], a provider's, to look it up by its name: only where what
/// the provider calls it and what came with it say the same. A film with twelve
/// episodes, a series with one, and anything else is null.
TmdbKind? namedTmdbKindOf(LoadedTitle title) =>
    switch ((title.item.contentType, titleKindOf(title))) {
      (MultimediaContentType.movie, TitleKind.film) => TmdbKind.movie,
      (
        MultimediaContentType.series || MultimediaContentType.anime,
        TitleKind.series,
      ) =>
        TmdbKind.tv,
      _ => null,
    };

/// The kind that a number a provider sent with [title] is of, since TMDB counts its
/// films and its series apart; null where the provider doesn't say it.
TmdbKind? numberedTmdbKindOf(LoadedTitle title) =>
    switch (title.item.contentType) {
      MultimediaContentType.movie => TmdbKind.movie,
      MultimediaContentType.series => TmdbKind.tv,
      MultimediaContentType.anime => namedTmdbKindOf(title),
      MultimediaContentType.livestream || MultimediaContentType.other => null,
    };

/// The year of [item], or the one that stands in its name; null without either.
int? yearOf(MultimediaItem item, {required TmdbKind kind}) {
  if (item.year case final year? when year > 0) return year;
  final isFilm = kind == TmdbKind.movie;
  final name = bareNameOf(item.title, isFilm: isFilm);
  if (name.isEmpty) return null;
  return nameIn(item.title, TitleNames(name, isFilm: isFilm))?.year;
}

/// Those of [found] that can be [item], a provider's title of [kind] and [year]:
/// called so, by their name or their original one, and of that very year. Two at the
/// most: with a second it is not clear which it is.
///
/// A film's name is taken as strictly as for a film that a press plays unseen
/// ([surelyTheFilm]). A show listed as a later season of it is none here: the year is
/// that season's then, and another show may have begun in it.
List<TmdbListItem> namedAlike(
  Iterable<TmdbListItem> found,
  MultimediaItem item, {
  required TmdbKind kind,
  required int year,
}) {
  final isFilm = kind == TmdbKind.movie;
  if (!isFilm) {
    if (seasonIn(item.title) case (:final season, :final part)?
        when season != 1 || part != null) {
      return const [];
    }
  }
  bool isIt(TmdbListItem one) {
    if (one.kind != kind || one.year != year) return false;
    final names = TitleNames(
      one.title,
      others: [?one.originalTitle],
      isFilm: isFilm,
    );
    if (!isFilm) {
      final its = nameIn(item.title, names);
      return its != null && (its.year ?? year) == year;
    }
    return surelyTheFilm(
          [(title: item.title, year: item.year, from: '')],
          names,
          year: year,
        ) !=
        null;
  }

  return found.where(isIt).take(2).toList();
}

/// Whether [page] is the one of an anime that AniList calls [names], that began in
/// [year] and that ani.zip links to [imdbId]. The IMDb ids decide where both are known.
/// Else the page has to have one of the names and to have begun in that year, or in
/// one beside it: ani.zip's number of TMDB is a guess, which can be another title's,
/// such as the older one that this is a remake of. Only what is called a later season
/// begins after its show.
bool isPageOfAnime(
  TmdbTitlePage page,
  Iterable<String> names, {
  required int? year,
  required String? imdbId,
}) {
  final details = page.details;
  if ((imdbId, details.imdbId) case (final linked?, final own?)) {
    return linked == own;
  }
  final isFilm = details.kind == TmdbKind.movie;
  if ((year, details.releaseDate?.year) case (final its?, final began?)) {
    final isLater = !isFilm && names.any((name) => seasonIn(name) != null);
    if (its < began - 1 || !isLater && its > began + 1) return false;
  }
  final own = TitleNames(
    details.title,
    others: [?page.originalTitle],
    isFilm: isFilm,
  );
  return names.any((name) => nameIn(name, own) != null);
}
