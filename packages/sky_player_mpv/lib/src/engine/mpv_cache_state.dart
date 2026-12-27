import 'package:collection/collection.dart';
import 'package:meta/meta.dart';

/// A stretch of a film, in mpv's time.
typedef MpvStretch = ({double start, double end});

/// What mpv's cache holds and what its reader does, as `demuxer-cache-state`
/// tells it.
@immutable
final class MpvCacheState {
  factory MpvCacheState.of(Object? node) => switch (node) {
    final Map<Object?, Object?> map => MpvCacheState._(
      end: _seconds(map['cache-end']),
      pictureEnd: _onMpvsClock(_tracksIn(map)['video']?.end, map),
      soundEnd: _onMpvsClock(_tracksIn(map)['audio']?.end, map),
      readTo: _onMpvsClock(
        maxBy(
          _tracksIn(map).entries.where((track) => track.key != 'subtitle'),
          (track) => track.value.end,
        )?.value.end,
        map,
      ),
      stretches: [
        if (map['seekable-ranges'] case final List<Object?> ranges)
          for (final range in ranges)
            if (range case {'start': final num start, 'end': final num end}
                when start.isFinite && end.isFinite)
              (start: start.toDouble(), end: end.toDouble()),
      ],
      isIdle: map['idle'] == true,
      changes: map['changes-ahead'] as int? ?? 0,
      hasReadAll: map['eof'] == true,
      hasStart: map['bof-cached'] == true,
      hasEnd: map['eof-cached'] == true,
      bytes: switch (map['total-bytes']) {
        final num bytes when bytes.isFinite => bytes.toInt(),
        _ => 0,
      },
      ahead: switch (map['cache-duration']) {
        final num seconds when seconds.isFinite => seconds.toDouble(),
        _ => 0,
      },
      bytesPerSecond: switch (map['raw-input-rate']) {
        final num bytes when bytes.isFinite => bytes.toInt(),
        _ => 0,
      },
      seeks: map['debug-low-level-seeks'] as int?,
      lineRate: switch (map) {
        {'line-rate': final int bytes, 'num-line-rates': final int number} => (
          number: number,
          bytesPerSecond: bytes,
        ),
        _ => null,
      },
    ),
    _ => const MpvCacheState._(),
  };

  const MpvCacheState._({
    this.end,
    this.pictureEnd,
    this.soundEnd,
    this.readTo,
    this.stretches = const [],
    this.isIdle = false,
    this.changes = 0,
    this.hasReadAll = false,
    this.hasStart = false,
    this.hasEnd = false,
    this.bytes = 0,
    this.ahead = 0,
    this.bytesPerSecond = 0,
    this.seeks,
    this.lineRate,
  });

  /// How far the film is there from where it plays: as far as the track that has
  /// the least left.
  final double? end;

  /// The same for the picture alone. Null when nothing of one is there.
  final double? pictureEnd;
  final double? soundEnd;

  /// The same for that of picture and sound which reaches farther.
  ///
  /// Not mpv's `debug-ts-last`: captions inside the picture count there as well,
  /// at the moment they are decoded.
  final double? readTo;

  /// What mpv can go to without asking the server, in no order. Each ends a
  /// little before what is there of it.
  final List<MpvStretch> stretches;

  /// Whether the reader has nothing to do: the cache is full, or has read all.
  final bool isIdle;

  /// How often mpv went over to another quality while the old one played on.
  final int changes;

  /// Whether the reader has come to the end of the film.
  final bool hasReadAll;

  /// Whether one of the [stretches] begins with the film, and whether one ends with
  /// it.
  final bool hasStart;
  final bool hasEnd;

  /// How much is held now. It gets less when old parts go.
  final int bytes;

  /// How many seconds are left to play before more has to come.
  final double ahead;

  /// How fast more comes: a mean over two seconds.
  final int bytesPerSecond;

  /// How fast files have come lately while they came, and how many times that has
  /// been measured. Null if there was too little for it, and with an mpv that
  /// isn't ours.
  final ({int number, int bytesPerSecond})? lineRate;

  /// How many times the reader has gone to another place, for whatever reason.
  final int? seeks;

  /// Whether what was held at [before] still is, and nothing was read again. The
  /// tracks don't end at the same time, and now others may be the ones that count.
  bool goesOnFrom(MpvCacheState before) => switch ((before.end, end)) {
    (final then?, final now?) => now > then - 1 && seeks == before.seeks,
    _ => false,
  };

  /// How far each kind of track is there, and how much is left of it to play.
  static Map<String, ({double end, double left})> _tracksIn(
    Map<Object?, Object?> map,
  ) => {
    if (map['ts-per-stream'] case final List<Object?> tracks)
      for (final track in tracks)
        if (track
            case {
              'type': final String type,
              'cache-end': final num end,
              'cache-duration': final num left,
            }
            when end.isFinite)
          type: (end: end.toDouble(), left: left.toDouble()),
  };

  /// The [time] that mpv says of a single track is on the film's own clock. That
  /// may have begun an hour before the film, where mpv's own is at zero.
  /// `cache-end` is on mpv's, and is the end of the track with the least left: so
  /// that one says how far the two are apart.
  static double? _onMpvsClock(double? time, Map<Object?, Object?> map) {
    final end = _seconds(map['cache-end']);
    ({double end, double left})? least;
    for (final MapEntry(key: type, value: track) in _tracksIn(map).entries) {
      if (least != null && track.left > least.left) continue;
      // mpv passes over subtitles that have come to their end.
      if (least != null && type == 'subtitle' && track.left == 0) continue;
      least = track;
    }
    if (time == null || end == null || least == null) return null;
    return time - least.end + end;
  }

  static double? _seconds(Object? value) =>
      value is num && value.isFinite ? value.toDouble() : null;

  /// The one that reaches farthest.
  MpvStretch? get farthest => maxBy(stretches, (stretch) => stretch.end);

  /// The one that holds [time].
  MpvStretch? around(double time) => stretches.firstWhereOrNull(
    (stretch) => stretch.start <= time && time <= stretch.end,
  );

  /// Whether mpv goes to [time] without asking the server. The first picture of a
  /// film can come a little behind its start, and the last one before its end.
  bool holds(double time) =>
      around(time) != null ||
      stretches.isNotEmpty &&
          (hasStart && stretches.every((stretch) => time < stretch.start) ||
              hasEnd && stretches.every((stretch) => time > stretch.end));
}
