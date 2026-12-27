import 'package:collection/collection.dart';
import 'package:flutter/widgets.dart' show StringCharacters;
import 'package:meta/meta.dart';

/// A collection that a person made of their bookmarks, as a list shows it.
@immutable
final class TitleCollection {
  /// The collection [id], called [name], of [count] titles.
  TitleCollection({
    required this.id,
    required this.name,
    required this.count,
    required List<CollectionPoster> first,
  }) : first = List.unmodifiable(first);

  /// The most characters a name may have, as a person counts them.
  static const int longestName = 50;

  /// Whether a collection can be called [name], without the space around it. One of
  /// signs that nobody sees is none. One character can be made of any number of
  /// signs, so a name from elsewhere has a second bound.
  static bool isName(String name) {
    final trimmed = name.trim();
    return trimmed.replaceAll(_unseen, '').trim().isNotEmpty &&
        trimmed.length <= 1000 &&
        trimmed.characters.length <= longestName;
  }

  /// Marks of direction and joiners, which take no room.
  static final RegExp _unseen = RegExp(
    r'[\u00AD\u061C\u200B-\u200F\u202A-\u202E\u2060-\u206F\uFEFF]',
  );

  /// How many titles [first] has at most: a collection's picture is made of them.
  static const int mostFirst = 3;

  final String id;
  final String name;

  /// How many titles it has.
  final int count;

  /// Its first titles, in the person's order.
  final List<CollectionPoster> first;

  @override
  bool operator ==(Object other) =>
      other is TitleCollection &&
      other.id == id &&
      other.name == name &&
      other.count == count &&
      const ListEquality<CollectionPoster>().equals(other.first, first);

  @override
  int get hashCode => Object.hash(id, name, count, Object.hashAll(first));

  /// Its size alone: a name that somebody gave is theirs.
  @override
  String toString() => 'TitleCollection(of $count)';
}

/// The title that a poster in a collection's picture is of. [posterUrl] is empty
/// for one that has none.
typedef CollectionPoster = ({String title, String posterUrl});
