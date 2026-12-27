/// Where everything in a list of links stands (phase 4, 4A-R2), and where the
/// list goes as that changes (4A-R6).
///
/// Links arrive and are ranked again while a person reads, so the list knows
/// every place before it builds anything: the card with the focus can then stay
/// where it is on the screen, and a press can find what stood under it
/// (`source_presses.dart`). Both are sums over one run of entries, each as high
/// as its kind says.
///
/// The list's own ([SourceList]), and plain Dart, so that its sums can be
/// checked without a screen.
///
/// @docImport 'package:skystream/common/sources/source_list.dart';
library;

import 'dart:math' as math;
import 'dart:typed_data' show Float64List;

import 'package:flutter/foundation.dart'
    show clampDouble, immutable, precisionErrorTolerance;
import 'package:skystream/common/sources/source_row.dart';

/// One thing in the list, from top to bottom.
///
/// Two are equal when they are drawn alike: a heading is not another one
/// because a row under it changed.
@immutable
sealed class SourceEntry {
  const SourceEntry();

  /// What it is known by while others come, go and change places: a link by its
  /// number, anything else by words of its own.
  Object get key;
}

/// A link.
final class SourceCardEntry extends SourceEntry {
  const SourceCardEntry(this.row, this.tone);

  final SourceRow row;
  final SourceSectionTone tone;

  @override
  int get key => row.id;

  @override
  bool operator ==(Object other) =>
      other is SourceCardEntry && other.tone == tone && other.row == row;

  @override
  int get hashCode => Object.hash(row, tone);
}

/// The heading over a section's rows. Not something to press.
final class SourceHeadingEntry extends SourceEntry {
  const SourceHeadingEntry(this.section);

  final SourceSection section;

  @override
  String get key => 'heading.${section.id}';

  @override
  bool operator ==(Object other) =>
      other is SourceHeadingEntry && _drawnAlike(other.section, section);

  @override
  int get hashCode => Object.hash(key, section.heading, section.tone);
}

/// The line of a section that opens and closes, in place of its heading.
final class SourceFoldEntry extends SourceEntry {
  const SourceFoldEntry(this.section);

  final SourceSection section;

  @override
  String get key => 'fold.${section.id}';

  @override
  bool operator ==(Object other) =>
      other is SourceFoldEntry && _drawnAlike(other.section, section);

  @override
  int get hashCode =>
      Object.hash(key, section.heading, section.tone, section.open);
}

bool _drawnAlike(SourceSection a, SourceSection b) =>
    a.id == b.id &&
    a.heading == b.heading &&
    a.tone == b.tone &&
    a.open == b.open;

/// One of the still cards that wait for the first link.
final class SourceGhostEntry extends SourceEntry {
  const SourceGhostEntry(this.index);

  final int index;

  @override
  String get key => 'waiting.$index';

  @override
  bool operator ==(Object other) =>
      other is SourceGhostEntry && other.index == index;

  @override
  int get hashCode => Object.hash(SourceGhostEntry, index);
}

/// How many still cards wait for the first link.
const int _ghosts = 3;

/// [sections] as one run. A section with no row shows nothing at all, a closed
/// one its line alone, and with no row anywhere there are the still cards when
/// the list is [waiting], else nothing.
List<SourceEntry> sourceEntriesOf(
  List<SourceSection> sections, {
  required bool waiting,
}) {
  final entries = <SourceEntry>[];
  for (final section in sections) {
    if (section.rows.isEmpty) continue;
    if (section.open != null) {
      entries.add(SourceFoldEntry(section));
    } else if (section.heading != null) {
      entries.add(SourceHeadingEntry(section));
    }
    if (section.open == false) continue;
    for (final row in section.rows) {
      entries.add(SourceCardEntry(row, section.tone));
    }
  }
  if (entries.isEmpty && waiting) {
    for (var i = 0; i < _ghosts; i++) {
      entries.add(SourceGhostEntry(i));
    }
  }
  return entries;
}

/// A run of entries and the place of each, from the start of the first.
@immutable
final class SourcePlaces {
  /// [entries], each as high as [heightOf] says and with [gap] under it, and
  /// drawn by the element that [elementOf] names for its key.
  factory SourcePlaces(
    List<SourceEntry> entries, {
    required double Function(SourceEntry entry) heightOf,
    required double gap,
    required Object Function(Object key) elementOf,
  }) {
    final starts = Float64List(entries.length + 1);
    final elements = List<Object>.filled(entries.length, 0);
    for (var i = 0; i < entries.length; i++) {
      starts[i + 1] = starts[i] + heightOf(entries[i]) + gap;
      elements[i] = elementOf(entries[i].key);
    }
    return SourcePlaces._(entries, elements, starts, gap);
  }

  const SourcePlaces._(this.entries, this.elements, this._starts, this.gap);

  /// The places of nothing.
  static final SourcePlaces none = SourcePlaces._(
    const [],
    const [],
    Float64List(1),
    0,
  );

  final List<SourceEntry> entries;

  /// Which element draws each entry. It is the entry's own key, until the focus
  /// is handed from one entry to another together with its element.
  final List<Object> elements;

  /// Where each entry starts, and last where they all end.
  final Float64List _starts;

  /// The room under each entry.
  final double gap;

  int get length => entries.length;

  /// How long the whole run is.
  double get extent => _starts[length];

  double startOf(int index) => _starts[index];

  /// How far it is from the entry at [index] to the next one.
  double stepOf(int index) => _starts[index + 1] - _starts[index];

  double heightOf(int index) => stepOf(index) - gap;

  /// The entry that [offset] lies on, or in the gap under; past either end the
  /// first or the last one.
  int indexAt(double offset) {
    var low = 0;
    var high = length;
    while (high - low > 1) {
      final middle = (low + high) >> 1;
      if (_starts[middle] <= offset) {
        low = middle;
      } else {
        high = middle;
      }
    }
    return low;
  }

  /// The place of the entry known by [key], or null when it isn't here. A walk
  /// over the run: made on a press and on a change, never for each frame.
  int? indexOf(Object key) => _indexWhere((i) => entries[i].key == key);

  /// The place of the entry that [element] draws, or null.
  int? indexOfElement(Object element) =>
      _indexWhere((i) => elements[i] == element);

  int? _indexWhere(bool Function(int index) test) {
    for (var i = 0; i < length; i++) {
      if (test(i)) return i;
    }
    return null;
  }
}

/// How a list stands in its view: at which offset of its own, and with how much
/// blank room over its start and past its end.
typedef SourceStand = ({double at, double lead, double tail});

/// The [places] under what scrolls over them, [head] high, and over the room at
/// the list's end, [foot]. Every offset here is from the list's own start.
@immutable
final class SourceLayout {
  const SourceLayout(this.places, {required this.head, required this.foot});

  final SourcePlaces places;
  final double head;
  final double foot;

  /// Whether there is anything to read yet: a still card is none.
  bool get hasRows =>
      places.length > 0 && places.entries.first is! SourceGhostEntry;

  /// How long the list is.
  double get length => head + places.extent + foot;

  /// The furthest a list scrolls in a view [view] high.
  double furthest(double view) => math.max(0, length - view);

  double topOf(int index) => head + places.startOf(index);

  double bottomOf(int index) => topOf(index) + places.heightOf(index);

  /// The entry at [offset]; null in a gap, over the first and past the last.
  SourceEntry? entryAt(double offset) {
    if (places.length == 0 || offset < head) return null;
    final index = places.indexAt(offset - head);
    return offset < bottomOf(index) ? places.entries[index] : null;
  }

  /// Where a view [view] high at [at] has to scroll as the focus comes to the
  /// entry at [index], or null when it is right where it is.
  ///
  /// The entry shows whole, with [edge] of its neighbours, so that a person
  /// sees there is more; the first one with everything over it, and one under
  /// a heading with that. While all of that shows, nothing moves. Else the
  /// entry goes to the middle, as the kit's lists do it, and where not all of
  /// it fits, the entry goes first, then the next one's edge, then what is over
  /// it.
  double? revealOf(
    int index, {
    required double at,
    required double view,
    required double edge,
  }) {
    final entries = places.entries;
    var over = index;
    while (over > 0 && entries[over - 1] is SourceHeadingEntry) {
      over--;
    }
    final top = topOf(index), bottom = bottomOf(index);
    final start = over == 0 ? 0.0 : topOf(over) - places.gap - edge;
    final end = index == entries.length - 1
        ? length
        : bottom + places.gap + edge;

    var target = at;
    if (at > start || at + view < end) {
      target = math.max((top + bottom - view) / 2, end - view);
      target = math.min(target, math.max(start, end - view));
      target = math.min(target, top);
    }
    target = clampDouble(target, 0, furthest(view));
    return (target - at).abs() < 0.5 ? null : target;
  }

  /// How a list is to stand from this layout on, in a view [view] high. Until
  /// now it [was] laid out in another way, null for not at all, and [stood] in a
  /// view [viewWas] high.
  ///
  /// - With its first rows it shows the one it opens on: that of the key
  ///   [opensOn], else the one that [lit], the element with the focus, draws.
  ///   So does a list at its very top for as long as the person hasn't [moved]:
  ///   what comes in over the first row then shows at once.
  /// - From then on the row with the focus stays where it is on the screen,
  ///   with blank room where there is nothing left to scroll.
  /// - With none to keep there, a list at its very top stays there, and any
  ///   other keeps what is at the view's upper edge. It ends where its last row
  ///   does, but for how far a finger has [pulled] it.
  ///
  /// While a list is on its way somewhere, [stood] is where that ends, and
  /// [here] where the list is now. Else they are the same.
  SourceStand settle(
    SourceLayout? was,
    SourceStand stood, {
    required double here,
    required double viewWas,
    required double view,
    required double edge,
    required bool moved,
    Object? lit,
    Object? opensOn,
    double pulled = 0,
  }) {
    final at = stood.at;
    final changed = !identical(was, this) || view != viewWas;
    var to = at;
    double? held;
    if (changed) {
      if (was == null || !was.hasRows || (!moved && at <= 0)) {
        final index =
            (opensOn == null ? null : places.indexOf(opensOn)) ??
            (lit == null ? null : places.indexOfElement(lit));
        if (index != null) to = _shownFrom(at, index, view, edge);
      } else {
        held = lit == null ? null : _heldAt(was, lit, at, viewWas, view, edge);
        to = held ?? _keptAt(was, at, viewWas);
      }
    }
    if (to.abs() < precisionErrorTolerance) to = 0;

    // A row that holds its place gets the blank room it needs for that, also on
    // the way there. Else none is added, and what there was goes as soon as it
    // is out of view.
    final now = here + to - at;
    var lead = math.max(0.0, -math.min(to, now));
    var tail = math.max(_roomUnder(to, view), _roomUnder(now, view));
    if (held == null) {
      lead = math.min(lead, stood.lead);
      tail = math.min(tail, stood.tail);
      if (changed) {
        to = clampDouble(
          to,
          math.min(0, pulled) - lead,
          math.max(furthest(view), length + tail - view) + math.max(0, pulled),
        );
      }
    }
    return (at: to, lead: lead, tail: tail);
  }

  /// How much blank room a view at [at] needs under the list. One that stands
  /// over the list's start needs enough to scroll down to it.
  double _roomUnder(double at, double view) =>
      at == 0 ? 0 : math.max(0, math.max(0, at) + view - length);

  double _shownFrom(double at, int index, double view, double edge) =>
      revealOf(index, at: at, view: view, edge: edge) ?? at;

  /// Where the list has to stand so that the row that [lit] draws stays where it
  /// is on the screen, or null when there is none to keep there.
  double? _heldAt(
    SourceLayout was,
    Object lit,
    double at,
    double viewWas,
    double view,
    double edge,
  ) {
    final from = was.places.indexOfElement(lit);
    final to = places.indexOfElement(lit);
    if (from == null || to == null) return null;
    final top = was.topOf(from), bottom = was.bottomOf(from);
    // Scrolled out of sight.
    if (bottom <= at || top >= at + viewWas) return null;

    // Whoever got the focus stands where the one before had it. But the last
    // row's heir is the one over it, which is on the screen and stays there.
    final heir = was.places.indexOf(places.entries[to].key);
    var held =
        at + topOf(to) - (heir != null && heir < from ? was.topOf(heir) : top);
    if (top >= at && bottom <= at + viewWas) {
      // It was whole, so it stays whole, also as a higher card.
      held = math.min(math.max(held, bottomOf(to) - view), topOf(to));
    }
    return view == viewWas ? held : _shownFrom(held, to, view, edge);
  }

  /// Where the list has to stand so that what is at the view's upper edge stays
  /// there.
  double _keptAt(SourceLayout was, double at, double viewWas) {
    if (at <= 0) return at;
    if (at < was.head) {
      // A part of what is over the rows. If that got so much shorter that the
      // part has gone, the rows stay instead.
      return at <= head ? at : at + head - was.head;
    }
    final rows = was.places;
    for (
      var i = rows.indexAt(at - was.head);
      i < rows.length && was.topOf(i) < at + viewWas;
      i++
    ) {
      final entry = rows.entries[i];
      if (entry is SourceHeadingEntry || was.bottomOf(i) <= at) continue;
      final to = places.indexOf(entry.key);
      if (to != null) return at + topOf(to) - was.topOf(i);
    }
    return at;
  }
}
