import 'package:collection/collection.dart' show ListEquality, SetEquality;
import 'package:meta/meta.dart';
import 'package:sky_core/sky_core.dart' show TmdbKind;

/// A title that "For you" suggests: what its card shows, and TMDB's id, by which
/// it opens (batch 2, part E).
@immutable
final class ForYouTitle {
  const ForYouTitle({
    required this.kind,
    required this.id,
    required this.name,
    required this.posterUrl,
    this.year,
  });

  final TmdbKind kind;
  final int id;
  final String name;
  final String posterUrl;
  final int? year;

  /// What `PrefKeys.forYouNot` keeps of it: `movie/603`.
  String get key => keyOf(kind, id);

  static String keyOf(TmdbKind kind, int id) => '${kind.name}/$id';

  @override
  bool operator ==(Object other) =>
      other is ForYouTitle &&
      other.kind == kind &&
      other.id == id &&
      other.name == name &&
      other.posterUrl == posterUrl &&
      other.year == year;

  @override
  int get hashCode => Object.hash(kind, id, name, posterUrl, year);

  @override
  String toString() => 'ForYouTitle($key)';
}

/// What a profile was last suggested, and what it was reckoned from.
@immutable
final class ForYouList {
  const ForYouList({
    required this.reckonedAt,
    required this.seeds,
    this.fromHistory = false,
    this.titles = const [],
  });

  final DateTime reckonedAt;

  /// A mark for each title it was reckoned from: never an address or a name.
  final Set<String> seeds;

  /// Whether any of them stood in the history.
  final bool fromHistory;

  /// The best first.
  final List<ForYouTitle> titles;

  @override
  bool operator ==(Object other) =>
      other is ForYouList &&
      other.reckonedAt == reckonedAt &&
      const SetEquality<String>().equals(other.seeds, seeds) &&
      other.fromHistory == fromHistory &&
      const ListEquality<ForYouTitle>().equals(other.titles, titles);

  @override
  int get hashCode => Object.hash(
    reckonedAt,
    const SetEquality<String>().hash(seeds),
    fromHistory,
    const ListEquality<ForYouTitle>().hash(titles),
  );

  @override
  String toString() =>
      'ForYouList(${titles.length} titles from ${seeds.length})';
}
