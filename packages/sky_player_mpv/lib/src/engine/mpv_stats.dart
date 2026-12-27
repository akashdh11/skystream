import 'dart:math' as math;

import 'package:collection/collection.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

/// What `stats()` asks mpv for. Any of it may have no value.
const statsProperties = [
  'track-list',
  'hwdec-current',
  'video-bitrate',
  'audio-bitrate',
  'frame-drop-count',
  'decoder-frame-drop-count',
  'demuxer-cache-state',
  'file-size',
  'duration',
  // For the [PictureCounter].
  'vo-passes',
  // For [LostPictures].
  'estimated-vf-fps',
  'container-fps',
  'display-fps',
  'speed',
  ..._shownAsTheyAre,
  'video-params',
  'video-target-params',
];

const _shownAsTheyAre = [
  'mpv-version',
  'ffmpeg-version',
  'current-vo',
  'current-gpu-context',
  'current-ao',
];

/// The port's numbers, from the [values] of [statsProperties]. [lostFrames] are
/// what [LostPictures] has counted, and [fromNetwork] is what [RecentRate] says.
/// What mpv takes for the size of a film [isInParts] is that of its playlist.
PlaybackStats playbackStats(
  Map<String, Object?> values, {
  int? renderedFrames,
  int lostFrames = 0,
  int? fromNetwork,
  bool isInParts = false,
}) {
  int? number(String name) => switch (values[name]) {
    final num number when number.isFinite => number.round(),
    _ => null,
  };
  Object? inside(String name, String key) => switch (values[name]) {
    final Map<String, Object?> fields => fields[key],
    _ => null,
  };
  String? decoder(String type) {
    final tracks = values['track-list'];
    if (tracks is! List<Object?>) return null;
    return tracks.whereType<Map<String, Object?>>().firstWhereOrNull(
          (track) => track['type'] == type && track['selected'] == true,
        )?['decoder']
        as String?;
  }

  // "no" where the processor decodes, else the name of the way.
  final hardware = values['hwdec-current'] as String?;
  final bytesPerSecond = inside('demuxer-cache-state', 'raw-input-rate');
  final videoBitrate = number('video-bitrate');
  final audioBitrate = number('audio-bitrate');
  final filmRate = switch ((values['file-size'], values['duration'])) {
    (final num bytes, final num seconds)
        when !isInParts && bytes > 0 && seconds > 0 && seconds.isFinite =>
      (bytes * 8 / seconds).round(),
    _ => videoBitrate == null ? null : videoBitrate + (audioBitrate ?? 0),
  };
  return PlaybackStats(
    videoDecoder: decoder('video'),
    audioDecoder: decoder('audio'),
    hardwareVideo: hardware == null ? null : hardware != 'no',
    renderedFrames: renderedFrames,
    droppedFrames: lostFrames + (number('decoder-frame-drop-count') ?? 0),
    videoBitrate: videoBitrate,
    audioBitrate: audioBitrate,
    bufferedBytes: inside('demuxer-cache-state', 'total-bytes') as int?,
    route: 'mpv',
    extra: {
      for (final name in _shownAsTheyAre)
        if (values[name] case final String value) name: value,
      if (hardware != null && hardware != 'no') 'hwdec-current': hardware,
      // What the file has, and what goes to the screen.
      for (final name in ['video-params', 'video-target-params'])
        if (inside(name, 'gamma') case final String gamma)
          name: '${inside(name, 'primaries') ?? ''} $gamma'.trim(),
      if (bytesPerSecond is int)
        'cache-speed':
            '${(bytesPerSecond * 8 / 1e6).toStringAsFixed(1)} Mbit/s',
      // Whether the server gives as much as the film needs. Every engine has
      // these two by the same names.
      if (fromNetwork != null) 'networkBytesPerSecond': '$fromNetwork',
      if (filmRate != null) 'filmBitsPerSecond': '$filmRate',
    },
  );
}

/// How fast a film has come in over the last five seconds. One that has loaded
/// enough takes little, so a small number alone says nothing about the line.
final class RecentRate {
  /// What came between two looks, the newest last.
  final List<({int micros, double bytes})> _looks = [];
  int? _lookedAt;

  /// A look at the film at [now], in microseconds, when it came in at so many
  /// [bytesPerSecond].
  void saw(int bytesPerSecond, int now) {
    final last = _lookedAt;
    _lookedAt = now;
    if (last == null || now <= last) return;
    final micros = now - last;
    _looks.add((micros: micros, bytes: bytesPerSecond * micros / _second));
    while (_micros - _looks.first.micros >= _window) {
      _looks.removeAt(0);
    }
  }

  /// Null when nobody has looked for a second yet.
  int? get bytesPerSecond {
    final micros = _micros;
    if (micros < _second) return null;
    final bytes = _looks.fold(0.0, (sum, look) => sum + look.bytes);
    return (bytes * _second / micros).round();
  }

  int get _micros => _looks.fold(0, (sum, look) => sum + look.micros);

  static const _second = Duration.microsecondsPerSecond;
  static const _window = 5 * _second;
}

/// Counts the pictures that came too late for the screen.
///
/// mpv counts those with them that the screen has no time for: of a film with 60
/// a second, a screen with 30 shows every second one, however quick the computer
/// is.
final class LostPictures {
  int _dropped = 0;
  int? _shown = 0;
  double _lost = 0;

  /// Up to here the difference is that of 60 and 59.94, and the film's speed is
  /// brought into line with the screen.
  static const _same = 1.05;

  /// Counts what is new in the [values] of [statsProperties] since the last look.
  /// The [PictureCounter] has counted [shown].
  int add(Map<String, Object?> values, {required int? shown}) {
    double number(String name) => switch (values[name]) {
      final num number when number.isFinite => number.toDouble(),
      _ => 0,
    };
    final dropped = number('frame-drop-count').round();
    final more = dropped - _dropped;
    final drawn = switch ((shown, _shown)) {
      (final now?, final before?) => now - before,
      _ => null,
    };
    _dropped = dropped;
    _shown = shown;
    if (more < 0) {
      // mpv has begun to count anew.
      _lost = dropped.toDouble();
      return dropped;
    }
    final estimated = number('estimated-vf-fps');
    final speed = number('speed');
    final wanted =
        (estimated > 0 ? estimated : number('container-fps')) *
        (speed > 0 ? speed : 1);
    final possible = number('display-fps');
    var surplus = 0.0;
    if (possible > 0 && wanted > possible * _same) {
      // Where nobody knows what was shown, nobody can tell them apart.
      surplus = drawn == null
          ? more.toDouble()
          : (more + drawn) * (1 - possible / wanted);
    }
    _lost += math.max(0, more - surplus);
    return _lost.round();
  }
}

/// Counts the pictures mpv has drawn. mpv has no such number, but it keeps how
/// long the graphics card took for each of the last 256 (`vo-passes`).
final class PictureCounter {
  var _count = 0;
  String? _pass;
  var _times = const <Object?>[];

  /// Counts what is new in [voPasses] since the last look. Null when the driver
  /// doesn't say how long it took.
  ///
  /// While [paused] nothing counts: a control drawn over the picture is a time
  /// too.
  int? add(Object? voPasses, {required bool paused}) {
    final passes = switch (voPasses) {
      {'fresh': final List<Object?> passes} => passes,
      _ => null,
    };
    if (passes == null) return null;
    if (passes.isEmpty) return _count;
    for (final pass in passes) {
      if (pass
          case {'desc': final String name, 'samples': final List<Object?> times}
          when times.isNotEmpty) {
        if (!paused) _count += name == _pass ? _new(times) : times.length;
        _pass = name;
        _times = times;
        return _count;
      }
    }
    return null;
  }

  /// How many of [times] came after the ones of the last look: the oldest leave
  /// at the front, the new ones join at the end.
  int _new(List<Object?> times) {
    for (var left = 0; left < _times.length; left++) {
      final still = _times.length - left;
      if (still <= times.length &&
          _areEqual(_times.sublist(left), times.sublist(0, still))) {
        return times.length - still;
      }
    }
    return times.length;
  }

  static final _areEqual = const ListEquality<Object?>().equals;
}
