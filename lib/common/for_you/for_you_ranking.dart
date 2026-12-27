/// Which titles "For you" suggests, and in which order (batch 2, part E).
library;

import 'dart:math' as math;

import 'package:sky_data/sky_data.dart'
    show ForYouTitle, TmdbListItem, TmdbRelated, TmdbRelatedTitle;

/// The most titles that are kept, which "View all" shows.
const int kForYouMax = 60;

/// How much of a title's score comes from the seeds that point to it, from its
/// genres and from its language.
const double _byPoints = 0.7;
const double _byGenres = 0.2;
const double _byLanguage = 0.1;

/// The best [max] titles that TMDB recommends after [seeds], the best first.
///
/// A title gets points from each seed that points to it: as much as the seed
/// counts, and the last of its twenty half as much as the first. Then come the
/// genres and the languages of the seeds themselves.
///
/// Left out are the seeds, what has no poster, what isn't out by [now] or doesn't
/// say when it is, and what [isLeftOut] says, which is asked as few times as can
/// be.
List<ForYouTitle> forYouTitlesOf(
  List<({TmdbRelated title, double weight})> seeds, {
  required bool Function(TmdbListItem item) isLeftOut,
  required DateTime now,
  int max = kForYouMax,
}) {
  final own = {
    for (final (:title, weight: _) in seeds)
      ForYouTitle.keyOf(title.kind, title.id),
  };
  final found = <String, ({TmdbRelatedTitle title, double points})>{};
  final genres = <int, double>{};
  final languages = <String, double>{};
  for (final (:title, :weight) in seeds) {
    for (final genre in title.genres) {
      genres[genre] = (genres[genre] ?? 0) + weight;
    }
    if (title.originalLanguage case final language?) {
      languages[language] = (languages[language] ?? 0) + weight;
    }
    for (final (place, other) in title.titles.indexed) {
      final key = ForYouTitle.keyOf(other.item.kind, other.item.id);
      if (own.contains(key) || !_canStand(other.item, now)) continue;
      found[key] = (
        title: other,
        points:
            (found[key]?.points ?? 0) + weight * (1 - math.min(place, 20) / 40),
      );
    }
  }
  final mostPoints = found.values.fold(
    0.0,
    (most, it) => math.max(most, it.points),
  );
  final mostGenre = genres.values.fold(0.0, math.max);
  final mostLanguage = languages.values.fold(0.0, math.max);
  double scoreOf(({TmdbRelatedTitle title, double points}) it) {
    final its = it.title.genres;
    final liked = its.fold(0.0, (sum, genre) => sum + (genres[genre] ?? 0));
    return _byPoints * it.points / mostPoints +
        (its.isEmpty || mostGenre == 0
            ? 0
            : _byGenres * liked / its.length / mostGenre) +
        (mostLanguage == 0
            ? 0
            : _byLanguage *
                  (languages[it.title.item.originalLanguage] ?? 0) /
                  mostLanguage);
  }

  final ranked =
      [
        for (final MapEntry(:key, :value) in found.entries)
          (key: key, item: value.title.item, score: scoreOf(value)),
      ]..sort((a, b) {
        final byScore = b.score.compareTo(a.score);
        return byScore != 0 ? byScore : a.key.compareTo(b.key);
      });
  return List.unmodifiable(
    ranked
        .where((it) => !isLeftOut(it.item))
        .take(max)
        .map(
          (it) => ForYouTitle(
            kind: it.item.kind,
            id: it.item.id,
            name: it.item.title,
            posterUrl: it.item.posterUrl!,
            year: it.item.year,
          ),
        ),
  );
}

bool _canStand(TmdbListItem item, DateTime now) =>
    item.posterUrl != null && !(item.releaseDate?.isAfter(now) ?? true);
