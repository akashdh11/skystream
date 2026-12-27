/// Which title of TMDB's a seed of "For you" is, and what TMDB recommends after it
/// (batch 2, part E).
library;

import 'package:dio/dio.dart' show CancelToken;
import 'package:sky_core/sky_core.dart'
    show AniListTitle, TitleTarget, TmdbKind, TmdbTitle;
import 'package:sky_data/sky_data.dart'
    show
        AniListClient,
        AniListFailure,
        TmdbClient,
        TmdbNotFound,
        TmdbRef,
        TmdbRelated;
import 'package:skystream/common/for_you/for_you_seeds.dart';
import 'package:skystream/common/metadata/title_ids.dart' show sameTitleIn;
import 'package:skystream/common/search/title_closeness.dart'
    show TitleNames, bareNameOf, isCloseTitle;

/// Sends one request, when its turn has come.
typedef ForYouAsk = Future<T> Function<T>(
  Future<T> Function(CancelToken token) request,
);

/// What TMDB says of [seed], which opens as [target], or null when it isn't
/// certain which title it is, TMDB has none, or it is one for adults: a suggestion
/// after a wrong title is worse than none.
///
/// - **A title of TMDB's** is itself.
/// - **One with an IMDb id** is what TMDB finds by it, if that is of its kind.
/// - **One with TMDB's id from an extension** has to have the name that TMDB gives
///   the id: an extension can send a wrong number.
/// - **AniList's** goes by the IMDb id that ani.zip has for it.
/// - **A bookmark without ids** goes by its name, by the rule for the ids of what
///   plays ([sameTitleIn]). A row of the history without ids doesn't: its page
///   has looked for them already, with more to go by.
///
/// It throws what TMDB's client throws, but for a title that TMDB doesn't have.
Future<TmdbRelated?> relatedToSeed(
  ForYouSeed seed,
  TitleTarget target, {
  required TmdbClient tmdb,
  required AniListClient aniList,
  required ForYouAsk ask,
}) async {
  Future<TmdbRelated?> of(TmdbRef? ref, {bool byName = false}) async {
    if (ref == null) return null;
    final related = await ask(
      (token) => tmdb.related(ref.kind, ref.id, cancelToken: token),
    );
    if (related.isAdult) return null;
    final isIt =
        !byName ||
        isCloseTitle(
          seed.saved.title,
          names: TitleNames(
            related.title,
            others: [?related.originalTitle],
            isFilm: related.kind == TmdbKind.movie,
          ),
          year: related.year,
        );
    return isIt ? related : null;
  }

  Future<TmdbRef?> found(String imdbId) async {
    final ref = await ask(
      (token) => tmdb.find(imdbId, prefer: seed.kind, cancelToken: token),
    );
    return ref == null || (seed.isKindSure && ref.kind != seed.kind)
        ? null
        : ref;
  }

  try {
    switch (target) {
      case TmdbTitle(:final kind, :final id):
        return await of(TmdbRef(kind, id));
      case AniListTitle(:final id):
        final imdbId = (await ask(
          (token) => aniList.mapping(id, cancelToken: token),
        )).imdbId;
        return imdbId == null ? null : await of(await found(imdbId));
      case _:
    }
    if (seed.imdbId case final imdbId?) return await of(await found(imdbId));
    if (seed.tmdbId case final id?) {
      return await of(TmdbRef(seed.kind, id), byName: true);
    }
    if (seed.fromHistory) return null;
    final title = seed.saved.title;
    final name = bareNameOf(title, isFilm: seed.kind == TmdbKind.movie);
    if (name.isEmpty) return null;
    final page = await ask((token) => tmdb.search(name, cancelToken: token));
    final it = sameTitleIn(
      page.items,
      name: title,
      kind: seed.kind,
      isAll: !page.hasMore,
    );
    return it == null ? null : await of(TmdbRef(it.kind, it.id));
  } on TmdbNotFound {
    return null;
  } on AniListFailure {
    return null;
  }
}
