import 'dart:math';

import 'package:meta/meta.dart';

/// How fast the line is. [shared] lives as long as the process, so the next
/// film starts at the right quality.
final class LineSpeed {
  /// One that has measured nothing yet.
  LineSpeed();

  /// The way to what this computer has or serves itself: nothing is too much for
  /// it, and it says nothing of the line.
  LineSpeed.local() : _seconds = List.filled(_length, _most), _known = _length;

  /// The one every player learns from and starts with. A test puts one of its
  /// own here.
  static LineSpeed shared = LineSpeed();

  /// What counts before anything was loaded.
  static const _assumed = 8000000;

  /// More than any film needs. mpv's `hls-bitrate` ends at 2^31.
  static const _most = 1000000000;

  static const _length = 16;

  /// What came in each of the last sixteen seconds of loading.
  List<int> _seconds = List.filled(_length, _assumed);

  /// How many of them are more than a guess, the newest.
  int _known = 0;

  /// Whether any is.
  bool get isKnown => _known > 0;

  /// The mean of those alone. Null with fewer than three: a second or two may
  /// have been lucky.
  int? get measured => measuredFor(3);

  /// The same with fewer than so many [seconds].
  int? measuredFor(int seconds) => _known < seconds
      ? null
      : _seconds.skip(_length - _known).reduce((a, b) => a + b) ~/ _known;

  /// Their mean. A film comes in bursts, so its best second says as little as
  /// its last one.
  int get bitsPerSecond => _seconds.reduce((a, b) => a + b) ~/ _length;

  /// So many bits came in a second of loading.
  void learn(int bits) {
    _seconds = [..._seconds.skip(1), min(bits, _most)];
    _known = min(_known + 1, _length);
  }

  /// The line has just carried this much, if not more.
  void carried(int bitsPerSecond) {
    if (bitsPerSecond > this.bitsPerSecond) _fill(bitsPerSecond);
  }

  /// A film has just come no faster than this, though it was wanted.
  void fell(int bitsPerSecond) {
    if (bitsPerSecond < this.bitsPerSecond) _fill(bitsPerSecond);
  }

  /// It was this fast before the app was started. What a film has shown since
  /// is newer.
  void recall(int bitsPerSecond) {
    if (!isKnown && bitsPerSecond > 0) _fill(bitsPerSecond);
  }

  void _fill(int bitsPerSecond) {
    _seconds = List.filled(_length, min(bitsPerSecond, _most));
    _known = _length;
  }
}

/// What mpv's reader is doing.
enum Loading {
  /// It loads, or would if something came.
  runs,

  /// It has all it may hold.
  rests,

  /// It has the rest of the film.
  done,
}

/// What is loaded, all from one reading of `demuxer-cache-state`. What mpv
/// leaves out is zero.
@immutable
final class BufferState {
  const BufferState({
    required this.loading,
    required this.ahead,
    required this.until,
    required this.bytes,
    required this.bytesPerSecond,
    this.lineRate,
  });

  /// [Loading.done] with `eof`, else [Loading.rests] with `idle`.
  final Loading loading;

  /// `cache-duration`: what is left to play.
  final Duration ahead;

  /// `cache-end`: where in the film that ends.
  final Duration until;

  /// `total-bytes`: all that is held, before and behind the picture.
  final int bytes;

  /// `raw-input-rate`.
  final int bytesPerSecond;

  /// `line-rate`, and how many times mpv has measured it.
  final ({int number, int bytesPerSecond})? lineRate;
}

/// Sees from what a film loads how fast the line is, and tells a [LineSpeed].
///
/// It learns only from the time in which data comes. A line that is down isn't
/// a slow line, and neither is one that nobody asks for more.
final class LineGauge {
  LineGauge(this._line);

  final LineSpeed _line;

  static const _second = 1000000;

  /// After so long without data the line counts as down. On slow lines it
  /// takes breaks too, up to 1.5 s as measured.
  static const _outage = 2 * _second;

  /// mpv's rate is a mean over two seconds, so behind a break it is too low
  /// for a while.
  static const _settling = 3 * _second;

  /// A live stream's reader without data for so long has all there is.
  static const _liveEdge = _second;

  /// So far a live stream that comes without a break may fall behind the clock
  /// before the line is why.
  static const _behind = 2 * _second;

  /// How far the end of what is loaded can go back without anything beginning
  /// anew. mpv says where the track ends that has the least left, and that is
  /// now the picture, now the sound.
  static const _otherTrack = Duration(seconds: 1);

  /// A channel's clock can go a little slower than ours: in parts of the time
  /// that passes.
  static const _drift = 0.02;

  /// A load that took longer has told enough second by second, and its
  /// beginning says nothing of the line today.
  static const _shortLoad = 16 * _second;

  static const _halfMinute = 30 * _second;

  /// Four looks a second are too few to time a load as short as this.
  static const _quickLoad = _second ~/ 2;

  /// What may have come while the reader rested, up to two segments. It says
  /// nothing of the line's speed.
  static const _cameBefore = Duration(seconds: 20);

  /// When an HLS stream opens at its beginning, mpv loads the start of every
  /// quality, and all of them share the line. They are through once this much
  /// of the right one is there: a connection holds 4 MiB
  /// (`curl-buffer-size`), and each quality has up to two.
  static const _crowd = 8 * 1024 * 1024;

  // The last reading, and the farthest end since the reader began.
  int? _tick;
  Duration _until = Duration.zero;
  int _bytes = 0;

  /// When data came last, or wasn't asked for.
  int? _data;

  /// Since when data comes without a break.
  int? _flowing;

  /// How far the end of what is loaded was before the clock at best, in the load
  /// under way, and how much it has lost of that.
  double _best = 0;
  double _lost = 0;

  int? _learnt;

  // The load under way: since when, where in the film it begins to count, and
  // what came from there on.
  int? _since;
  Duration? _countsFrom;
  int _came = 0;

  /// Whether the last load was over so soon that its time says little of the
  /// line, unless somebody looked more often.
  bool get wasQuick => _wasQuick;
  bool _wasQuick = false;

  int _othersLoad = 0;

  /// The last rates that mpv has measured by itself, in bits a second, and the
  /// number of the newest.
  List<int> _rates = const [];
  int? _lastRate;

  /// So many in a row have to be fast before the line is.
  static const _enoughRates = 3;

  /// Whether the load under way began at the edge of a live stream, where the
  /// reader had to wait for it.
  bool _isFromEdge = false;

  /// Whether it has shown as it came, from its beginning on.
  bool _edgeTells = true;

  /// How fast each of the last loads was, and when it was over.
  List<({int at, int bits})> _loads = const [];

  /// The middle one of the loads of the last half minute, in bits a second. A few
  /// lucky ones say nothing here. Zero if there was none.
  ///
  /// A part that had to wait for another counts too, and then this is more than
  /// the line carries, never less. So it can hold a change back, but not be the
  /// reason for one.
  int usualLoad(int now) {
    final inOrder = [
      for (final (:at, :bits) in _loads)
        if (now - at < _halfMinute) bits,
    ]..sort();
    return inOrder.isEmpty ? 0 : inOrder[(inOrder.length - 1) ~/ 2];
  }

  /// The reader begins anew, after a change of quality or with a stream that
  /// [opens]. [crowded] if other qualities may load beside it.
  void restart(int now, {bool opens = false, bool crowded = false}) {
    _data = _flowing = null;
    _until = Duration.zero;
    _bytes = _came = 0;
    _since = now;
    _countsFrom = opens ? Duration.zero : null;
    _isFromEdge = false;
    _loads = const [];
    _othersLoad = crowded ? _crowd : 0;
  }

  /// No other quality loads beside this one after all.
  void alone() => _othersLoad = 0;

  /// Whether other qualities may still load beside this one.
  bool get isCrowded => _othersLoad > 0;

  /// Whether a live stream comes more slowly than it is made.
  bool get fallsBehind => _lost >= _behind;

  /// Whether nothing comes although the reader asks.
  bool isDown(int now) {
    final data = _data;
    return data != null && now - data >= _outage;
  }

  /// Takes in one reading, and returns whether more has come since the last.
  /// [waits] while the picture stands until the line brings more.
  ///
  /// [edgeTells] if a part of a live stream shows as soon as it comes. Where the
  /// sound has parts of its own, one waits for the other, and then all is there
  /// at once, however slow the line is.
  bool tick(
    int now,
    BufferState buffer, {
    required bool isLive,
    required bool waits,
    bool edgeTells = true,
  }) {
    _edgeTells = edgeTells && (_since == null || _edgeTells);
    _takeRate(buffer.lineRate);
    // While more comes, the oldest is thrown out.
    final bytes = max(0, buffer.bytes - _bytes);
    final more = bytes > 0 || buffer.until > _until;
    _compare(now, buffer, counts: isLive && !waits && !isCrowded);
    if (more) {
      _since ??= _tick;
      final countsFrom = _countsFrom ??= buffer.until + _cameBefore;
      if (buffer.until > countsFrom) _came += bytes;
      _othersLoad -= bytes;
    }
    _tick = now;
    _bytes = buffer.bytes;
    if (_goesBack(buffer) || buffer.until > _until) _until = buffer.until;
    if (buffer.loading != Loading.runs) {
      _loadEnds(now);
      _data = now;
    } else if (more) {
      if (isDown(now)) _flowing = null;
      _data = now;
      final flowing = _flowing ??= now;
      // A live stream comes no faster than it is made, unless it lags behind.
      final tells =
          now - flowing >= _settling && (!isLive || waits || fallsBehind);
      if (tells) _learn(now, buffer.bytesPerSecond * 8);
    } else {
      final data = _data ??= now;
      if (isLive && now - data >= _liveEdge) {
        _loadEnds(data);
        _countsFrom = Duration.zero;
        _isFromEdge = true;
      }
    }
    return more;
  }

  /// With a small buffer a load is over before it tells anything: all of it may
  /// have come while the reader rested. mpv measures each file as it comes.
  void _takeRate(({int number, int bytesPerSecond})? rate) {
    // What was measured before the first look is of another film.
    final last = _lastRate ??= rate?.number ?? 0;
    if (rate == null || rate.number == last) return;
    _lastRate = rate.number;
    _rates = [
      ..._rates.skip(max(0, _rates.length - _enoughRates + 1)),
      rate.bytesPerSecond * 8,
    ];
    if (_rates.length == _enoughRates) _line.carried(_rates.reduce(min));
  }

  bool _goesBack(BufferState buffer) => buffer.until < _until - _otherTrack;

  /// A live stream gets longer as fast as the clock goes, if the line carries it.
  /// Not while the picture waits, or other qualities load beside it.
  void _compare(int now, BufferState buffer, {required bool counts}) {
    final lead = (buffer.until.inMicroseconds - now).toDouble();
    final startsAnew = !counts || _flowing == null || _goesBack(buffer);
    final best = startsAnew ? lead : _best - (now - _tick!) * _drift;
    _best = max(lead, best);
    _lost = _best - lead;
  }

  void _learn(int now, int bits) {
    final second = now ~/ _second;
    // Once a channel falls behind, the line has to be known within seconds: each
    // look counts then.
    if (second == _learnt && !fallsBehind) return;
    _learnt = second;
    if (bits > (isCrowded ? _line.bitsPerSecond : 0)) _line.learn(bits);
  }

  /// A load can be over before its seconds have told much. But its size and its
  /// time show what the line carries at least.
  void _loadEnds(int at) {
    final since = _since;
    if (since != null && at > since && at - since <= _shortLoad) {
      final bits = _came * 8 * _second ~/ (at - since);
      if (bits > 0) {
        _loads = [
          for (final load in _loads)
            if (at - load.at < _halfMinute) load,
          (at: at, bits: bits),
        ];
      }
      if (_edgeTells || !_isFromEdge) {
        _line.carried(bits);
        _wasQuick = at - since <= _quickLoad;
      }
    }
    _since = _countsFrom = _flowing = null;
    _came = 0;
  }
}
