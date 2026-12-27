import 'package:flutter/foundation.dart' show immutable, listEquals;
import 'package:nightfall/nightfall.dart' show NfRowPlace;
import 'package:skystream/features/extensions/domain/hub_rows.dart';
import 'package:skystream/features/extensions/domain/hub_system.dart';
import 'package:skystream/features/extensions/presentation/hub_row.dart';

/// What a line of a hub's list is.
enum HubLineKind {
  /// "In use · 3", over a section.
  caption,

  /// An extension, a repository or a collection.
  row,

  /// A row that stands still where one will be, while the lists are read.
  still,

  /// "All installed", the first row of a hub: it opens all that is installed.
  installed,

  /// "Nothing installed yet. …", in its place.
  nothing,

  /// A line of the page's own, which says itself how high it is and what stands
  /// there: Stremio's add-ons and what goes with them.
  own,
}

/// One line of a hub's list: what it is and how much room it takes, and nothing
/// of what it says.
@immutable
final class HubLine {
  const HubLine(
    this.kind, {
    required this.id,
    this.section,
    this.index = 0,
    this.count = 0,
    this.place = NfRowPlace.only,
    this.shape = const HubShape(),
    this.isStop = false,
    this.isWide = false,
  });

  final HubLineKind kind;

  /// Its own in the list, and no other's: a line keeps its element by it.
  final String id;

  final HubSectionKind? section;

  /// A [HubLineKind.row]'s place in its section.
  final int index;

  /// What a caption counts. It reads that again by itself as it changes.
  final int count;

  /// Where it lies in its card.
  final NfRowPlace place;

  /// How much a row has room for.
  final HubShape shape;

  /// Whether the focus can go to a [HubLineKind.own]. Of the others their kind
  /// says it (`HubTvWalk.isStop`).
  final bool isStop;

  /// Whether a [HubLineKind.own] has the list's whole width where the others stand
  /// in columns (`HubColumns`).
  final bool isWide;

  /// This line in a card of its own.
  HubLine get apart => HubLine(
    kind,
    id: id,
    section: section,
    index: index,
    count: count,
    shape: shape,
    isStop: isStop,
    isWide: isWide,
  );

  /// Whether [other] is the same line at the same place. Its height may be
  /// another, and so may what a caption counts, which draws that by itself.
  bool isSameAs(HubLine other) =>
      other.kind == kind &&
      other.id == id &&
      other.section == section &&
      other.index == index &&
      (kind == HubLineKind.caption || other.count == count) &&
      other.place == place &&
      other.isStop == isStop &&
      other.isWide == isWide;

  @override
  bool operator ==(Object other) =>
      other is HubLine && isSameAs(other) && other.shape == shape;

  @override
  int get hashCode => Object.hash(kind, id, index, place, shape);

  @override
  String toString() => 'HubLine($id)';
}

/// Which list of a hub it is.
enum HubList {
  /// The hub's own: what is installed in one row, and the repositories.
  hub,

  /// The repositories alone, beside what is open: all that is installed has a row
  /// over them that stays.
  beside,

  /// What a search found in all of it.
  results,

  /// A repository's page, or all that is installed: extensions, and nothing over
  /// them.
  page,
}

/// How a hub's list stands: its lines from the top down.
///
/// The list is built from this alone, and each row reads by itself what it
/// says, and its shape ([shapeOf]). So as long as no row comes, goes or takes
/// another height, what happens on the page builds the rows it happens to, and
/// never the list.
@immutable
final class HubLayout {
  const HubLayout._(this.lines, this._shapes);

  /// Nothing yet.
  static const HubLayout none = HubLayout._([], {});

  /// [lines] that a page has laid itself.
  HubLayout.own(this.lines)
    : _shapes = {for (final line in lines) line.id: line.shape};

  /// The list of [rows], as [list] has them.
  ///
  /// [before] is how it stood: a row at work keeps its height by it. With
  /// [goesOnOver] the row of all that is installed ends a card that begins over
  /// the list.
  factory HubLayout.of(
    HubRows rows, {
    required HubList list,
    required HubLayout before,
    bool goesOnOver = false,
  }) {
    final lines = <HubLine>[];
    final shapes = <String, HubShape>{};

    void addSections(List<HubSectionKind> kinds, {bool captioned = true}) {
      final sections = [for (final kind in kinds) ?rows.section(kind)];
      if (sections.isEmpty) return;
      if (captioned) {
        final HubSection(:kind, :count) = sections.first;
        lines.add(
          HubLine(
            HubLineKind.caption,
            id: 'caption-${kind.name}',
            section: kind,
            count: count,
          ),
        );
      }
      final many = sections.fold(0, (sum, one) => sum + one.rows.length);
      var at = 0;
      for (final section in sections) {
        for (final (index, row) in section.rows.indexed) {
          final shape = shapes[row.key] = HubShape.of(
            row,
            before: before._shapes[row.key],
          );
          lines.add(
            HubLine(
              HubLineKind.row,
              id: row.key,
              section: section.kind,
              index: index,
              place: _placeOf(at++, many),
              shape: shape,
            ),
          );
        }
      }
    }

    switch (list) {
      case HubList.hub || HubList.beside:
        if (list == HubList.beside) {
          // It has them over it.
        } else if (rows.installed > 0) {
          lines.add(
            HubLine(
              HubLineKind.installed,
              id: installedLine,
              place: goesOnOver ? NfRowPlace.last : NfRowPlace.only,
            ),
          );
        } else if (!rows.isReading) {
          lines.add(const HubLine(HubLineKind.nothing, id: 'nothing'));
        }
        addSections(const [HubSectionKind.inUse]);
        addSections(const [HubSectionKind.repositories]);
        // A collection is no repository, and none of the numbers over those
        // count it: it stands below them under a caption of its own (6C-R11).
        addSections(const [HubSectionKind.collections]);
      case HubList.results:
        addSections(const [HubSectionKind.installed]);
        // They are few, and what the repositories list is often hundreds.
        addSections(const [HubSectionKind.repositories]);
        addSections(const [HubSectionKind.listed]);
      case HubList.page:
        addSections(const [
          HubSectionKind.installed,
          HubSectionKind.listed,
        ], captioned: false);
    }
    if (rows.isReading) {
      if (list == HubList.hub || list == HubList.beside) {
        lines.add(
          const HubLine(
            HubLineKind.caption,
            id: 'caption-repositories',
            section: HubSectionKind.repositories,
          ),
        );
      }
      for (var i = 0; i < _stillRows; i++) {
        lines.add(
          HubLine(
            HubLineKind.still,
            id: 'still-$i',
            index: i,
            place: _placeOf(i, _stillRows),
            shape: list == HubList.page ? _extension : const HubShape(),
          ),
        );
      }
    }
    return HubLayout._(lines, shapes);
  }

  /// The id of the line that opens all that is installed, which is the name of
  /// its page too: closing that goes back to it.
  static const String installedLine = HubRepositoryPage.installed;

  /// What the caption over the section [kind] of [rows] counts: 0 for nothing
  /// said, as while the list is read.
  static int countOf(HubRows rows, HubSectionKind kind) =>
      kind == HubSectionKind.repositories && rows.isReading
      ? 0
      : rows.section(kind)?.count ?? 0;

  final List<HubLine> lines;

  /// The shape of the row with the key [key].
  HubShape shapeOf(String key) => _shapes[key] ?? const HubShape();

  /// Whether the lines of [other] are these, each at its place. Their heights
  /// may be others.
  bool hasSameLinesAs(HubLayout other) {
    if (other.lines.length != lines.length) return false;
    for (var i = 0; i < lines.length; i++) {
      if (!lines[i].isSameAs(other.lines[i])) return false;
    }
    return true;
  }

  /// Each row's shape, by its key.
  final Map<String, HubShape> _shapes;

  static const int _stillRows = 3;

  static const HubShape _extension = HubShape(noteLines: 1);

  static NfRowPlace _placeOf(int index, int count) => switch (index) {
    0 => count == 1 ? NfRowPlace.only : NfRowPlace.first,
    _ => index == count - 1 ? NfRowPlace.last : NfRowPlace.middle,
  };

  @override
  bool operator ==(Object other) =>
      identical(other, this) ||
      other is HubLayout && listEquals(other.lines, lines);

  @override
  int get hashCode => Object.hashAll(lines.take(8));

  @override
  String toString() => 'HubLayout($lines)';
}
