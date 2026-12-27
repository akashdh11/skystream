/// What a press on a list of links is for (phase 4, contract 1): what the
/// person read.
///
/// Links arrive and are ranked again while a person aims, so what is lit or
/// under a finger as the press comes may not be what they chose. The list tells
/// [SourcePresses] of every change, and asks it one thing, for a key and for a
/// finger alike: what did the person read, in this element or at this point?
///
/// The list's own ([SourceList]), and plain Dart, so that it can be checked
/// without a screen.
///
/// @docImport 'package:skystream/common/sources/source_list.dart';
library;

import 'dart:async' show scheduleMicrotask;
import 'dart:ui' show Offset, Rect;

import 'package:clock/clock.dart' show clock;
import 'package:skystream/common/sources/source_places.dart';
import 'package:skystream/common/sources/source_row.dart';

/// Something to press, a link or the line of a section, by its entry's key, and
/// whether it is the button at its end that is meant.
typedef SourceChoice = ({Object key, bool download});

/// A change of the list.
typedef _Change = ({
  /// Which of all the changes it is, from 1.
  int number,
  DateTime at,

  /// How the list stood until then.
  SourceLayout before,

  /// How far the change itself scrolled it.
  double moved,

  /// The element whose button went with it, and left the focus to its row.
  Object? lost,
});

/// A finger or a button of a mouse that went down on the list.
typedef _Press = ({
  /// Where: from the screen's left, and from the top of the list's view.
  Offset at,

  /// What the person read there; null when there was nothing to press.
  SourceChoice? read,

  /// How many changes there had been when they read it.
  int after,
});

/// Finds what a press is for: the row that stood there half a second before the
/// press began. Where that has gone since, or none stood there, it is the one
/// there now, if that is a thing of the same sort.
///
/// On the row with the focus only what has changed since the focus came to it
/// counts: whoever just went there read what it says now.
final class SourcePresses {
  /// How long a change is news to nobody yet.
  static const Duration span = Duration(milliseconds: 500);

  /// The changes of the last half second, and maybe some before that.
  final List<_Change> _changes = [];

  /// How many changes there have been.
  int _count = 0;

  /// The element the focus came to last, and after how many changes.
  ({Object? element, int after}) _came = (element: null, after: 0);

  /// Where the button to save the link is on a card of each tone: on the screen
  /// from left to right, and from the card's top down.
  ///
  /// It is the same on all of a tone. The list notes it while a card that has
  /// one is built, as a press may be meant for the only one there was.
  final Map<SourceSectionTone, Rect> buttons = {};

  /// What is down, by its pointer.
  final Map<int, _Press> _down = {};

  /// The press that just came up, for as long as that is being dealt with: what
  /// taps now was tapped by it, and by a key when there is none.
  _Press? _up;

  /// Notes that the list is another one from now on, and stood as [before]
  /// until now. The change itself scrolled it by [moved].
  ///
  /// [lost] is the element whose button went, where the focus was on that.
  void note(SourceLayout before, {double moved = 0, Object? lost}) {
    final now = clock.now();
    _changes
      ..removeWhere((change) => now.difference(change.at) >= span)
      ..add((
        number: ++_count,
        at: now,
        before: before,
        moved: moved,
        lost: lost,
      ));
  }

  /// Notes that the focus is on the row that [element] draws, or, with none, on
  /// no row.
  void focusOn(Object? element) {
    if (element != _came.element) _came = (element: element, after: _count);
  }

  /// The changes a person hasn't taken in yet, but none of the first [since];
  /// the oldest first.
  List<_Change> _news({int since = 0}) {
    final now = clock.now();
    final first = _changes.indexWhere(
      (change) => change.number > since && now.difference(change.at) < span,
    );
    return first < 0 ? const [] : _changes.sublist(first);
  }

  /// Something went down [at] a point of the view, on a list that is laid out
  /// as [layout] and stands at [offset].
  void down(int pointer, Offset at, SourceLayout layout, double offset) {
    final news = _news();
    _down[pointer] = (
      at: at,
      read: _readAt(at, news, layout, offset),
      after: _count - news.length,
    );
  }

  /// What a person reads [at] a point who hasn't taken in the [news] yet.
  SourceChoice? _readAt(
    Offset at,
    List<_Change> news,
    SourceLayout layout,
    double offset,
  ) {
    if (news.isNotEmpty) {
      final before = news.first.before;
      // What the person has scrolled since isn't taken back: they saw where that
      // took the rows.
      final then = offset - news.fold(0.0, (sum, change) => sum + change.moved);
      // They aim at what scrolls over the rows, a chip or a note, and want no
      // link that has come to its place.
      if (then + at.dy < before.head) return null;
      if (_lyingAt(at, before, then) case final read?) return read;
    }
    return _lyingAt(at, layout, offset);
  }

  void up(int pointer) {
    _up = _down.remove(pointer);
    // The tap it makes is told of in this same event.
    scheduleMicrotask(() => _up = null);
  }

  void cancel(int pointer) => _down.remove(pointer);

  /// What a tap is for that no widget of a row took, as the row it went down on
  /// has gone since or another thing has come under it. The list is laid out as
  /// [layout] and stands at [offset].
  SourceChoice? tapped(SourceLayout layout, double offset) {
    final press = _up;
    return press == null
        ? null
        : _tapped(press, _lyingAt(press.at, layout, offset), layout.places);
  }

  /// What a press is for that the widget of [now] took, drawn by [element] in a
  /// list of [places]: a tap, or a press of a key or by a screen reader.
  SourceChoice? pressed(Object element, SourceChoice now, SourcePlaces places) {
    if (_up case final press?) return _tapped(press, now, places);
    final news = _news(since: element == _came.element ? _came.after : 0);
    final before = news.firstOrNull?.before.places;
    final index = before?.indexOfElement(element);
    if (before == null || index == null) return now;
    final read = before.entries[index];
    // In the place of a link that was still to come there was nothing to read.
    if (read is! SourceCardEntry && read is! SourceFoldEntry) return now;
    final lost = news.any((change) => change.lost == element);
    return _whileThere(
      (key: read.key, download: now.download || lost),
      now,
      places,
    );
  }

  SourceChoice? _tapped(_Press press, SourceChoice? now, SourcePlaces places) {
    // With nothing new, the widget that took it knows best.
    if (press.after == _count) return now;
    final read = press.read;
    // Who pressed beside the rows wanted none that came under it meanwhile.
    return read == null ? null : _whileThere(read, now, places);
  }

  /// What was [read], while that is there to press, else what is there [now], if
  /// it is of the same sort: who asked to save a link, or for the line of a
  /// section, doesn't want another link played, nor the other way round.
  static SourceChoice? _whileThere(
    SourceChoice read,
    SourceChoice? now,
    SourcePlaces places,
  ) {
    if (places.indexOf(read.key) != null) return read;
    if (now == null || now.download != read.download) return null;
    return _isLink(now) == _isLink(read) ? now : null;
  }

  /// Whether [choice] is of a link, whose entry's key is its number, and not of
  /// the line of a section.
  static bool _isLink(SourceChoice choice) => choice.key is int;

  /// What there is to press at a point of the view, in a list that is laid out
  /// as [layout] and stands at [offset].
  SourceChoice? _lyingAt(Offset point, SourceLayout layout, double offset) {
    final y = offset + point.dy;
    switch (layout.entryAt(y)) {
      case SourceCardEntry(:final key, :final row, :final tone):
        final top = layout.topOf(layout.places.indexOf(key)!);
        final button = row.download.isShown ? buttons[tone] : null;
        return (
          key: key,
          download: button?.contains(Offset(point.dx, y - top)) ?? false,
        );
      case SourceFoldEntry(:final key):
        return (key: key, download: false);
      case SourceHeadingEntry() || SourceGhostEntry() || null:
        return null;
    }
  }
}
