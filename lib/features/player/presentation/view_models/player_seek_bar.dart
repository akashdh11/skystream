import 'dart:math' as math;
import 'dart:typed_data' show Uint8List;

import 'package:flutter/foundation.dart' show immutable, listEquals;
import 'package:flutter/painting.dart' show Color, Offset, Rect, Size;

import '../../../../l10n/generated/app_localizations.dart';
import '../../../skip/skip.dart' show SkipSegment;
import '../../domain/live_window.dart';
import '../../domain/playback_value.dart';
import 'player_clock.dart';
import 'player_metrics.dart';

/// What the seek bar depends on beside what the engine reports.
@immutable
final class SeekFacts {
  const SeekFacts({
    required this.device,
    this.live = false,
    this.segments = const [],
    this.step = const Duration(seconds: 10),
    this.pictures = true,
  });

  final DeviceClass device;

  /// Whether the app knows it for a live stream. An engine that is given a live
  /// window may call it a film.
  final bool live;

  /// The parts one may skip.
  final List<SkipSegment> segments;

  /// How far one key, one notch of a wheel or one swipe of a screen reader goes.
  final Duration step;

  /// Whether the viewer wants to see the film over the thumb while dragging it.
  final bool pictures;

  /// A remote drags nothing, and at a desk the film itself or the time will do.
  bool get showsPictures =>
      pictures && (device == DeviceClass.phone || device == DeviceClass.tablet);

  List<Object?> get _fields => [device, live, step, pictures, ...segments];

  @override
  bool operator ==(Object other) =>
      other is SeekFacts && listEquals(other._fields, _fields);

  @override
  int get hashCode => Object.hashAll(_fields);
}

/// A small picture of the film and the place it is of.
@immutable
final class SeekPicture {
  const SeekPicture(this.bytes, this.of);

  /// A JPEG or a PNG.
  final Uint8List bytes;
  final Duration of;

  @override
  bool operator ==(Object other) =>
      other is SeekPicture && identical(other.bytes, bytes) && other.of == of;

  @override
  int get hashCode => Object.hash(identityHashCode(bytes), of);
}

/// Whether a finger or a mouse drags the thumb, and where it is by now.
@immutable
final class ScrubState {
  const ScrubState(double this.place, this.target, {this.picture});

  const ScrubState.off() : place = null, target = Duration.zero, picture = null;

  /// Where on the bar, 0 to 1, or null while nobody drags.
  final double? place;

  /// The same in the film's own time.
  final Duration target;

  /// The last picture there was, of [target] or of a place before.
  final SeekPicture? picture;

  bool get on => place != null;

  /// Whether [picture] shows another part of the film than [target].
  bool get pictureIsOld => switch (picture) {
    final picture? => (picture.of - target).abs() > const Duration(seconds: 10),
    null => false,
  };

  @override
  bool operator ==(Object other) =>
      other is ScrubState &&
      other.place == place &&
      other.target == target &&
      other.picture == picture;

  @override
  int get hashCode => Object.hash(place, target, picture);
}

/// A piece of the bar: the film, or a part to [skip].
typedef SeekPiece = ({double start, double end, bool skip});

/// What the seek bar shows and what can be done with it. Places on it are 0 at
/// its start and 1 at its end, which for a live stream is the live edge.
@immutable
final class SeekBarModel {
  /// [target] is where a seek is going that [value] doesn't know of yet.
  /// [loaded] are places from and to.
  factory SeekBarModel({
    required PlaybackValue value,
    required SeekFacts facts,
    Duration? target,
    ScrubState scrub = const ScrubState.off(),
    List<(double, double)> loaded = const [],
  }) {
    // Before its picture an engine may not know yet what it opens.
    final live = facts.live || value.live && value.pictured;
    final window = live ? LiveWindow.of(value) : null;
    final length = live ? window?.length ?? Duration.zero : value.duration;
    // Without a length another film is under way, and the target was the old
    // one's.
    final known = length > Duration.zero;
    final stretch = live || known ? null : value.stretch;
    final position = !known && stretch == null
        ? value.position
        : scrub.on
        ? scrub.target
        : target ?? value.position;
    final double? place;
    if (!known) {
      place = null;
    } else if (scrub.on) {
      place = scrub.place;
    } else if (window == null) {
      place = position.inMicroseconds / length.inMicroseconds;
    } else {
      place = target == null ? window.fraction : window.fractionAt(target);
    }
    return SeekBarModel._(
      live: live,
      length: length,
      position: position,
      place: place?.clamp(0, 1).toDouble(),
      seekable: live ? window != null : value.seekable && known,
      stretch: stretch,
      step: facts.step,
      pieces: _pieces(live ? const [] : facts.segments, length),
      // An engine that plays from a live window keeps nothing of it.
      loaded: live || !known ? const [] : loaded,
      scrub: scrub,
      window: window,
    );
  }

  const SeekBarModel._({
    required this.live,
    required this.length,
    required this.position,
    required this.place,
    required this.seekable,
    required ({Duration from, Duration to})? stretch,
    required this.step,
    required this.pieces,
    required this.loaded,
    required this.scrub,
    required LiveWindow? window,
  }) : _window = window,
       _stretch = stretch;

  final bool live;

  /// The film's length, or how far back a live stream goes. Zero when it isn't
  /// known, and for a channel one can't go back in.
  final Duration length;

  /// What the clock says: where the finger is, where a seek is going, or where
  /// the film is.
  final Duration position;

  /// Where the thumb is. Null: there is none, and nothing is drawn as played.
  final double? place;

  /// Whether anything at all can move the thumb.
  final bool seekable;

  /// What the steps go in while there is no thumb: see [PlaybackValue.stretch].
  final ({Duration from, Duration to})? _stretch;

  /// Whether a step goes anywhere. In a film in the making it does, though its
  /// bar has no thumb yet.
  bool get canStep => seekable || _stretch != null;

  /// How far it is from a place of 0 to one of 1. Without a length places are
  /// hours of the film, and nothing is drawn at them.
  Duration get measure => _stretch == null ? length : const Duration(hours: 1);
  final Duration step;

  /// One after the other, without a gap between them.
  final List<SeekPiece> pieces;

  /// What is in memory or on the disk, from and to.
  final List<(double, double)> loaded;
  final ScrubState scrub;
  final LiveWindow? _window;

  /// How far a live stream can be gone back in, or null.
  Duration? get window => _window?.length;

  /// How far behind live the thumb is. Null at the edge, and for a film.
  Duration? get behind => place == null ? null : _behindAt(place!);

  Duration? _behindAt(double place) {
    final window = _window;
    if (window == null) return null;
    final behind = window.length * (1 - place);
    return LiveWindow.countsAsLive(behind) ? null : behind;
  }

  /// The nearest to [place] on the bar, or in what there is of a film in the
  /// making.
  double nearest(double place) => switch (_stretch) {
    null => place.clamp(0, 1).toDouble(),
    (:final from, :final to) =>
      place.clamp(_placeOf(from), _placeOf(to)).toDouble(),
  };

  double _placeOf(Duration time) =>
      time.inMicroseconds / measure.inMicroseconds;

  /// Where [by] from the thumb is. Null when that is where it is already: a step
  /// back at the start, or any step where nothing can be sought in.
  double? stepped(Duration by) {
    if (_stretch != null) {
      final to = nearest(_placeOf(position + by));
      // Behind the beginning of its last part a step on would go back.
      final gone = (measure * to - position) * by.inMicroseconds.sign;
      return gone < const Duration(milliseconds: 500) ? null : to;
    }
    final from = place;
    if (from == null || !seekable) return null;
    if (_window case final window?) return window.step(by, from: from);
    final to = nearest(from + by.inMicroseconds / length.inMicroseconds);
    return to == from ? null : to;
  }

  /// The time at [place]: "41:19", "−0:42", or LIVE.
  String labelAt(double place, AppLocalizations l10n) {
    if (!live) return clockText(length * place);
    final behind = _behindAt(place);
    return behind == null ? l10n.live : behindText(behind);
  }

  /// The same for a screen reader.
  String spokenAt(double place, AppLocalizations l10n) {
    if (!live) {
      return l10n.playerSpokenPlace(
        spokenTime(length * place, l10n),
        spokenTime(length, l10n),
      );
    }
    final behind = _behindAt(place);
    return behind == null
        ? l10n.live
        : l10n.playerBehindLive(spokenTime(behind, l10n));
  }

  /// The clock beside the buttons. [remaining]: it counts down.
  PlayerClock clock(AppLocalizations l10n, {bool remaining = false}) => live
      ? LiveClock(behind: behind, window: window, l10n: l10n)
      : FilmClock(position: position, length: length, remaining: remaining);

  /// Where the thumb is, for a screen reader. Without a length, how long the
  /// film has played. [remaining]: of a film, what is left of it.
  String spoken(AppLocalizations l10n, {bool remaining = false}) {
    if (!live && place == null) return spokenTime(position, l10n);
    if (live || !remaining) return spokenAt(place ?? 1, l10n);
    return l10n.playerSpokenLeft(
      spokenTime(length - position, l10n),
      spokenTime(length, l10n),
    );
  }

  /// What a press on the clock does, for a screen reader: [spoken] alone says
  /// nothing of it.
  String clockDoes(AppLocalizations l10n, {bool remaining = false}) => live
      ? l10n.playerGoLive
      : remaining
      ? l10n.playerShowTimePlayed
      : l10n.playerShowTimeLeft;

  /// Whether [next], some moments later of the same film, says no more than this
  /// does: its clock reads the same, and what is new is a hair's breadth of the
  /// line and how much is loaded.
  bool saysAsMuch(SeekBarModel next) =>
      next.position.inSeconds == position.inSeconds &&
      next.length.inSeconds == length.inSeconds &&
      next.behind?.inSeconds == behind?.inSeconds &&
      _isNear(next.place) &&
      next.loaded.isEmpty == loaded.isEmpty &&
      listEquals(next._still, _still) &&
      listEquals(next.pieces, pieces);

  /// Whether [other] is less than a second of the line from the thumb.
  bool _isNear(double? other) {
    final place = this.place;
    if (place == null || other == null) return place == other;
    return length * (other - place).abs() < const Duration(seconds: 1);
  }

  /// What stays as it is while the film only plays.
  List<Object?> get _still => [live, seekable, canStep, step, scrub];

  List<Object?> get _fields => [..._still, length, position, place];

  @override
  bool operator ==(Object other) =>
      other is SeekBarModel &&
      listEquals(other._fields, _fields) &&
      listEquals(other.pieces, pieces) &&
      listEquals(other.loaded, loaded);

  @override
  int get hashCode => Object.hash(
    Object.hashAll(_fields),
    Object.hashAll(pieces),
    Object.hashAll(loaded),
  );
}

/// The bar in pieces. The services that know the parts to skip send some that
/// overlap, that end before they start, or that lie past the end.
List<SeekPiece> _pieces(List<SkipSegment> segments, Duration length) {
  const whole = [(start: 0.0, end: 1.0, skip: false)];
  if (segments.isEmpty || length <= Duration.zero) return whole;
  double place(double seconds) =>
      (seconds * Duration.microsecondsPerSecond / length.inMicroseconds)
          .clamp(0, 1)
          .toDouble();
  final skips = [
    for (final segment in segments)
      (start: place(segment.startTime), end: place(segment.endTime)),
  ]..sort((a, b) => a.start.compareTo(b.start));
  final pieces = <SeekPiece>[];
  var at = 0.0;
  for (final skip in skips) {
    final start = math.max(at, skip.start);
    if (skip.end <= start) continue;
    if (start > at) pieces.add((start: at, end: start, skip: false));
    pieces.add((start: start, end: skip.end, skip: true));
    at = skip.end;
  }
  if (at < 1) pieces.add((start: at, end: 1, skip: false));
  return pieces;
}

/// One [SeekPiece] as it is drawn: [line] in the colour of what is to come,
/// [loaded] over it and [played] over that, all with the line's round ends.
typedef SeekRun = ({Rect line, bool skip, List<Rect> loaded, Rect? played});

/// Where all of the seek bar is in the window, for whoever draws it. It is the
/// same in every language: the bar follows the film and not the script.
final class SeekBarShapes {
  /// [pointer] is where a mouse rests on the bar, in the window's own dp.
  /// [timed] shows the time over the thumb though nobody touches the bar: while
  /// a remote seeks with the bar alone.
  factory SeekBarShapes(
    SeekBarModel bar,
    PlayerMetrics metrics, {
    double? pointer,
    bool focused = false,
    bool timed = false,
  }) {
    final track = metrics.seekTrack;
    double xOf(double place) => track.left + place * track.width;
    final place = bar.place;
    final hovers = pointer != null && bar.seekable && !bar.scrub.on;
    final aimed = hovers ? bar.nearest(placeAt(pointer, metrics)) : null;
    final told =
        bar.scrub.place ??
        aimed ??
        (timed || (focused && metrics.device == DeviceClass.tv) ? place : null);
    final held = bar.scrub.place;
    final thumb = held != null
        ? metrics.thumbHeld
        : focused && aimed == null
        ? metrics.thumbFocused
        : metrics.thumb;
    // How high a piece is: more with the mouse or the dragged thumb on it.
    double height(SeekPiece piece) {
      bool has(double? place) =>
          place != null &&
          place >= piece.start &&
          (place < piece.end || piece.end == 1);
      return has(held)
          ? metrics.trackHeld
          : has(aimed)
          ? metrics.trackAimed
          : track.height;
    }

    return SeekBarShapes._(
      metrics,
      runs: [
        for (final piece in bar.pieces)
          _run(
            metrics,
            from: xOf(piece.start),
            to: xOf(piece.end),
            last: piece.end == 1,
            skip: piece.skip,
            height: height(piece),
            played: place == null ? null : xOf(place),
            loaded: [for (final (from, to) in bar.loaded) (xOf(from), xOf(to))],
          ),
      ],
      thumb: place == null
          ? null
          : Rect.fromCenter(
              center: Offset(xOf(place), track.center.dy),
              width: thumb.width,
              height: thumb.height,
            ),
      ringed: focused && held == null && aimed == null,
      line: aimed == null
          ? null
          : Rect.fromCenter(
              center: Offset(xOf(aimed), track.center.dy),
              width: metrics.pointerLine,
              height: metrics.trackAimed,
            ),
      told: told,
    );
  }

  const SeekBarShapes._(
    this._metrics, {
    required this.runs,
    required this.thumb,
    required this.ringed,
    required this.line,
    required this.told,
  });

  final PlayerMetrics _metrics;
  final List<SeekRun> runs;
  final Rect? thumb;

  /// Whether the ring of the focus stands round [thumb].
  final bool ringed;

  /// What marks the place of a mouse that rests on the bar.
  final Rect? line;

  /// The colour of [line]: white, but black over what is played, which is nearly
  /// white itself.
  Color get lineColor =>
      line!.center.dx < thumb!.center.dx ? _metrics.gap : _metrics.icon;

  /// The place whose time stands over the bar, or null for none.
  final double? told;

  /// The place under [x], a distance from the window's left side.
  static double placeAt(double x, PlayerMetrics metrics) {
    final track = metrics.seekTrack;
    return ((x - track.left) / track.width).clamp(0, 1).toDouble();
  }

  /// The bubble round a time that is [width] wide. Over [told].
  Rect bubble(double width) => _above(
    Size(width + 2 * _metrics.bubbleInset, _metrics.bubble),
    _metrics.bubbleAbove,
  );

  /// The film's picture, over the bubble.
  Rect get picture => _above(
    _metrics.picture,
    _metrics.bubbleAbove + _metrics.bubble + _metrics.pictureGap,
  );

  /// A box of [size] over [told], [above] the middle of the line, inside the
  /// window.
  Rect _above(Size size, double above) {
    final track = _metrics.seekTrack;
    final left = _metrics.safeArea.left + _metrics.bubbleMargin;
    final right =
        _metrics.window.width -
        _metrics.safeArea.right -
        _metrics.bubbleMargin -
        size.width;
    final middle = track.left + told! * track.width - size.width / 2;
    return Offset(
          math.max(left, math.min(middle, right)),
          track.center.dy - above - size.height,
        ) &
        size;
  }

  static SeekRun _run(
    PlayerMetrics metrics, {
    required double from,
    required double to,
    required bool last,
    required bool skip,
    required double height,
    required double? played,
    required List<(double, double)> loaded,
  }) {
    // A short intro in a long film would be all gap.
    final end = last ? to : math.max(from + 2, to - metrics.pieceGap);
    final top = metrics.seekTrack.center.dy - height / 2;
    Rect? part(double left, double right) {
      final (l, r) = (math.max(left, from), math.min(right, end));
      return r > l ? Rect.fromLTRB(l, top, r, top + height) : null;
    }

    return (
      line: Rect.fromLTRB(from, top, end, top + height),
      skip: skip,
      loaded: [for (final (left, right) in loaded) ?part(left, right)],
      played: played == null ? null : part(from, played),
    );
  }
}
