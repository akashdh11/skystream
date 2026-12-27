import 'package:collection/collection.dart' show ListEquality, SetEquality;
import 'package:meta/meta.dart';
import 'package:sky_core/sky_core.dart' show TmdbKind;

import 'tmdb_models.dart' show TmdbListItem;

/// What TMDB says a title is, and the titles it recommends after it: what "For
/// you" reckons with (batch 2, part E).
@immutable
final class TmdbRelated {
  /// [genres] and [titles] are held as they are given: the client gives ones
  /// that can't be changed.
  const TmdbRelated({
    required this.kind,
    required this.id,
    required this.title,
    this.originalTitle,
    this.year,
    this.originalLanguage,
    this.genres = const {},
    this.isAdult = false,
    this.titles = const [],
  });

  final TmdbKind kind;
  final int id;
  final String title;

  /// Its name in [originalLanguage], or null where that is [title].
  final String? originalTitle;

  /// The year it came out, or began.
  final int? year;

  /// The ISO 639-1 code of its own language, such as `kn`.
  final String? originalLanguage;

  /// TMDB's ids of its genres.
  final Set<int> genres;

  /// Whether TMDB marks it as one for adults.
  final bool isAdult;

  /// What TMDB recommends after it, the best first, without titles for adults.
  final List<TmdbRelatedTitle> titles;

  @override
  bool operator ==(Object other) =>
      other is TmdbRelated &&
      other.kind == kind &&
      other.id == id &&
      other.title == title &&
      other.originalTitle == originalTitle &&
      other.year == year &&
      other.originalLanguage == originalLanguage &&
      const SetEquality<int>().equals(other.genres, genres) &&
      other.isAdult == isAdult &&
      const ListEquality<TmdbRelatedTitle>().equals(other.titles, titles);

  @override
  int get hashCode => Object.hash(
    kind,
    id,
    title,
    originalTitle,
    year,
    originalLanguage,
    const SetEquality<int>().hash(genres),
    isAdult,
    const ListEquality<TmdbRelatedTitle>().hash(titles),
  );

  @override
  String toString() => 'TmdbRelated(${kind.name} $id, ${titles.length} titles)';
}

/// One that TMDB recommends: [item], and TMDB's ids of its genres.
@immutable
final class TmdbRelatedTitle {
  const TmdbRelatedTitle(this.item, {this.genres = const {}});

  final TmdbListItem item;
  final Set<int> genres;

  @override
  bool operator ==(Object other) =>
      other is TmdbRelatedTitle &&
      other.item == item &&
      const SetEquality<int>().equals(other.genres, genres);

  @override
  int get hashCode => Object.hash(item, const SetEquality<int>().hash(genres));

  @override
  String toString() => 'TmdbRelatedTitle(${item.kind.name} ${item.id})';
}
