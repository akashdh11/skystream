import 'dart:math';

import 'package:sky_player_mpv/src/engine/line_speed.dart';
import 'package:sky_player_mpv/src/engine/mpv_quality.dart';

/// How a stream is made.
enum Kind {
  hls,
  dash,
  liveHls,
  liveDash;

  bool get isLive => this == liveHls || this == liveDash;
  bool get isDash => this == dash || this == liveDash;
}

/// What the viewer does [at] a second of the evening: a seek by so many
/// seconds, or a pause of so many.
typedef Act = ({double at, double seek, double pause});

/// A film, the line it comes over, mpv's reader, and the viewer in front of it:
/// as much of them as decides when the picture stands.
///
/// It is rough, but built on what mpv 0.42 was seen to do. The connections
/// share the line. Each holds up to 4 MiB that mpv hasn't taken. HLS loads two
/// segments at a time, and right after an open those of every quality. A change
/// of quality throws away what is loaded and goes back to the start of a
/// segment, while the old picture plays on for 0.4 s.
final class SimulatedFilm {
  SimulatedFilm(
    this.auto, {
    required this.line,
    required this.qualities,
    this.kind = Kind.hls,
    this.minutes = 60,
    this.acts = const [],
    this.segmentsAtOnce = 2,
    this.segment = 6,
    this.realNeeds = const {},
    this.startsAt = 0,
    this.from = 0,
  }) : now = startsAt;

  final AutoQuality auto;

  /// What the line carries at a second of this film, in Mbit/s.
  final double Function(double second) line;

  final List<Quality> qualities;
  final Kind kind;
  final double minutes;
  final List<Act> acts;

  /// One, as with FFmpeg's `http_multiple=0`, or two.
  final int segmentsAtOnce;

  /// How long each is, in seconds.
  final double segment;

  /// How many times as much a quality needs as it says.
  final Map<String, double> realNeeds;

  /// The second of the evening this film starts at.
  final double startsAt;

  /// The second of the film it is opened at.
  final double from;

  /// The second of the evening it is.
  double now;

  // What the viewer saw.

  /// Seconds until there was a picture.
  double? firstPicture;

  /// How often it stopped by itself.
  int stalls = 0;

  /// For how many seconds, changes of quality included.
  double stood = 0;

  /// The qualities that played, in their order.
  List<String> get path => [for (final (:to, at: _) in changes) to];
  final List<({double at, String to})> changes = [];

  /// The bitrate of what was seen, on average, in Mbit/s.
  double get meanBitrate => _seenBits / _seen / 1e6;
  double _seen = 0;
  double _seenBits = 0;

  static const _step = 0.05;
  static const _held = 4 * 1024 * 1024 * 8.0;

  late Quality _playing;
  bool _isOpen = false;
  _Load? _next;
  late _Load _current;
  final List<_Load> _others = [];

  double _position = 0;
  double _until = 0;
  double _from = 0;
  double _bits = 0;
  bool _rests = false;
  bool _done = false;

  /// Why the picture waits; null while it plays.
  _Wait? _wait = _Wait.start;
  double _oldPictureUntil = 0;
  double _pausedUntil = 0;

  // mpv's `raw-input-rate`: the mean of its last two windows.
  double _rate = 0;
  double _lastWindow = 0;
  double _window = 0;
  double _windowSince = 0;

  double get _ahead => max(0, _until - _position);
  double get _length => kind.isLive ? double.infinity : minutes * 60;
  double get _maxAhead => kind == Kind.liveDash ? 5 : 180;
  double get _readsOnAt => kind == Kind.liveDash ? 5 : 15;

  /// `cache-pause-wait`.
  double get _enough => switch (kind) {
    Kind.liveHls => 6,
    Kind.liveDash => 2,
    _ => _wait == _Wait.start || _wait == _Wait.seek ? 1 : 3,
  };

  void watch() {
    final acts = [...this.acts];
    _open(from);
    for (var n = 1; ; n++) {
      if (kind.isLive ? now - startsAt >= minutes * 60 : _position >= _length) {
        return;
      }
      now += _step;
      _load();
      if (!_isOpen && !_opens()) {
        if (firstPicture != null) stood += _step; // It opens again.
        continue;
      }
      _read();
      _play();
      if (acts.isNotEmpty && now - startsAt >= acts.first.at) {
        _act(acts.removeAt(0));
      }
      if (n % 5 == 0) {
        _change(_tick());
      } else if (auto.wantsCloserLooks(_micros(now))) {
        auto.measure(_micros(now), _buffer);
      }
    }
  }

  BufferState get _buffer => BufferState(
    loading: _done
        ? Loading.done
        : _rests
        ? Loading.rests
        : Loading.runs,
    ahead: Duration(microseconds: _micros(_ahead)),
    until: Duration(microseconds: _micros(_until)),
    bytes: _bits ~/ 8,
    bytesPerSecond: _rate ~/ 8,
  );

  QualityChange? _tick() => auto.tick(
    _micros(now),
    playing: _playing.id,
    picture: now < _pausedUntil
        ? PictureState.paused
        : _wait != null
        ? PictureState.waits
        : PictureState.plays,
    buffer: _buffer,
    isLive: kind.isLive,
    awaited: kind.isLive
        ? null
        : Duration(microseconds: _micros(_position + _enough)),
  );

  static int _micros(double seconds) => (seconds * 1e6).round();

  void _open(double at) {
    final rate = auto.open(
      _micros(now),
      at: Duration(microseconds: _micros(at)),
    );
    _playing = qualities.lastWhere(
      (quality) => quality.bitrate! <= rate,
      orElse: () => qualities.first,
    );
    _isOpen = false;
    _position = at;
    _wait = _Wait.start;
    _loadFrom(kind.isLive ? at : 0);
    if (kind.isDash) return;
    for (final quality in qualities) {
      if (quality == _playing) continue;
      for (var i = 0; i < segmentsAtOnce; i++) {
        _others.add(_ask(quality, _current.index + i)!);
      }
    }
  }

  /// FFmpeg looks into the first segment of every quality before the stream
  /// counts as open, wherever it is to begin.
  bool _opens() {
    final first = [
      _current,
      for (final load in _others)
        if (load.index == _current.index) load,
    ];
    if (first.any((load) => load.received < min(4.4e6, load.size - 1))) {
      return false;
    }
    _isOpen = true;
    changes.add((at: now - startsAt, to: _playing.id));
    _change(auto.opened(qualities, playing: _playing.id, isDash: kind.isDash));
    // Only now mpv goes to the place it was opened at.
    if (!kind.isLive && _position > 0) _loadFrom(_position);
    return true;
  }

  void _change(QualityChange? change) {
    if (change == null) return;
    if (change.reopen) {
      // To the live edge, three segments behind the newest.
      _open(max(_position, (now - startsAt) ~/ segment * segment));
      return;
    }
    _playing = qualities.firstWhere((quality) => quality.id == change.id);
    changes.add((at: now - startsAt, to: _playing.id));
    _loadFrom(max(0, _position - 1));
    if (firstPicture == null) return;
    _oldPictureUntil = now + 0.4;
  }

  void _act(Act act) {
    if (act.pause > 0) {
      _pausedUntil = now + act.pause;
      return;
    }
    final change = auto.seeking(_micros(now));
    _position = max(0, min(_length - 10, _position + act.seek));
    if (change == null && _position >= _from && _position <= _until) return;
    _wait = _Wait.seek;
    change == null ? _loadFrom(_position) : _change(change);
    _oldPictureUntil = 0;
  }

  _Load? _ask(Quality quality, int index) {
    if (index * segment >= _length) return null;
    final size =
        quality.bitrate! *
        (realNeeds[quality.id] ?? 1) *
        (0.8 + 0.2 * sin(index * 0.9)) * // Busy scenes and quiet ones.
        segment;
    final exists = kind.isLive ? startsAt + (index - 2) * segment : 0.0;
    return _Load(index, size, max(now + 0.1, exists));
  }

  void _loadFrom(double second) {
    final index = second ~/ segment;
    _others.clear();
    _current = _ask(_playing, index)!;
    _askNext();
    _from = _until = index * segment;
    _bits = 0;
    _rests = _done = false;
  }

  void _askNext() => _next = segmentsAtOnce == 2 && !kind.isDash
      ? _ask(_playing, _current.index + 1)
      : null;

  void _load() {
    var bits = line(now - startsAt) * 1e6 * _step;
    while (bits > 1) {
      final busy = [
        for (final load in [_current, ?_next, ..._others])
          if (load.takesMore(now)) load,
      ];
      if (busy.isEmpty) return;
      final share = bits / busy.length;
      for (final load in busy) {
        final got = [
          share,
          load.size - load.received,
          _held - load.received + load.taken,
        ].reduce(min);
        load.received += got;
        bits -= got;
      }
    }
  }

  void _read() {
    _measure();
    if (_rests && _ahead <= _readsOnAt) _rests = false;
    while (!_rests && !_done) {
      final got = _current.received - _current.taken;
      _current.taken = _current.received;
      _window += got;
      // mpv counts what it needs to keep a packet too.
      _bits += got + 0.36e6 * got / _current.size * segment;
      _until = (_current.index + _current.taken / _current.size) * segment;
      _rests = _ahead >= _maxAhead;
      if (_current.taken < _current.size - 1) return;
      final next = _next ?? _ask(_playing, _current.index + 1);
      if (next == null) {
        _done = true;
        _until = _length;
        return;
      }
      _current = next;
      _askNext();
    }
  }

  void _measure() {
    final time = now - _windowSince;
    if (time < 1 || _window == 0) return;
    final window = _window / time;
    _rate = (_lastWindow + window) / 2;
    _lastWindow = window;
    _window = 0;
    _windowSince = now;
  }

  void _play() {
    if (_wait != null) {
      if (_done || _ahead >= _enough) {
        firstPicture ??= now - startsAt;
        _wait = null;
      } else if (firstPicture != null &&
          _wait != _Wait.seek &&
          now >= _pausedUntil) {
        stood += _step;
      }
      return;
    }
    if (now < _pausedUntil) return;
    if (_position < _until || _done || now < _oldPictureUntil) {
      _position += _step;
      _seen += _step;
      _seenBits += _playing.bitrate! * _step;
      return;
    }
    _wait = _Wait.stall;
    // A change stops it too, but on purpose.
    if (now - _oldPictureUntil > 1) stalls++;
  }
}

enum _Wait { start, seek, stall }

/// A segment on its way.
class _Load {
  _Load(this.index, this.size, this.starts);

  final int index;
  final double size;
  final double starts;
  double received = 0;
  double taken = 0;

  bool takesMore(double now) =>
      now >= starts &&
      received < size - 1 &&
      received - taken < SimulatedFilm._held - 1;
}
