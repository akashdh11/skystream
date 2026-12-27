/// What Explore's search shows (plan 3S, Task 3S-11).
library;

import 'package:flutter/foundation.dart' show immutable, listEquals;
import 'package:sky_core/sky_core.dart' show ExploreSearchGrid;
import 'package:skystream/common/browse/browse_item.dart';

/// Explore's search at one moment: what the field holds, the lines under it,
/// and the grid of what was searched for last.
///
/// Equal by every field. Its [toString] holds counts alone: what a person
/// types never reaches a log.
@immutable
final class ExploreSearchState {
  const ExploreSearchState({
    this.text = '',
    this.recents = const [],
    this.suggestions = const [],
    this.asking = false,
    this.none = false,
    this.results,
    this.lines = true,
  });

  /// The field's text.
  final String text;

  /// The recent searches the lines show: the newest, or those that match
  /// [text].
  final List<String> recents;

  /// The titles suggested for the text, or for the one before it until the
  /// next answer.
  final List<BrowseItem> suggestions;

  /// Whether a request for suggestions runs.
  final bool asking;

  /// Whether the source has nothing for the text, as its answer said.
  final bool none;

  /// The grid of the query searched for last, or null before the first.
  final ExploreSearchGrid? results;

  /// Whether the lines show: before the first submit, and over the grid while
  /// the person types again.
  final bool lines;

  ExploreSearchState copyWith({
    String? text,
    List<String>? recents,
    List<BrowseItem>? suggestions,
    bool? asking,
    bool? none,
    ExploreSearchGrid? results,
    bool? lines,
  }) => ExploreSearchState(
    text: text ?? this.text,
    recents: recents ?? this.recents,
    suggestions: suggestions ?? this.suggestions,
    asking: asking ?? this.asking,
    none: none ?? this.none,
    results: results ?? this.results,
    lines: lines ?? this.lines,
  );

  /// The same with no grid, and the lines: as before the first search.
  ExploreSearchState withoutResults() => ExploreSearchState(
    text: text,
    recents: recents,
    suggestions: suggestions,
    asking: asking,
    none: none,
  );

  @override
  bool operator ==(Object other) =>
      other is ExploreSearchState &&
      other.text == text &&
      listEquals(other.recents, recents) &&
      listEquals(other.suggestions, suggestions) &&
      other.asking == asking &&
      other.none == none &&
      other.results == results &&
      other.lines == lines;

  @override
  int get hashCode => Object.hash(
    text,
    Object.hashAll(recents),
    Object.hashAll(suggestions),
    asking,
    none,
    results,
    lines,
  );

  @override
  String toString() =>
      'ExploreSearchState(${text.length} characters, '
      '${recents.length} recents, ${suggestions.length} suggestions, '
      'asking: $asking, none: $none, results: ${results != null}, '
      'lines: $lines)';
}
