/// Measuring what a server gives one connection, and what it gives three (plan
/// NP-05).
library;

import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:clock/clock.dart';

import 'several_reads.dart' show SlowWay, needOf;
import 'upstream.dart' show headerOf;

/// Tells the proxy that a request is a trial's: it gives way to the player's
/// where a server takes few. The server hears nothing of it.
const String tryHeader = 'x-sky-try';

/// What a [SpeedTrial] has found.
final class TrialResult {
  const TrialResult({
    required this.length,
    required this.one,
    this.three,
    this.start,
    this.isUnsure = false,
  }) : _known = null,
       wasRefused = false,
       isFirst = false;

  /// Of a server that is read [way] already: that is the better way for any
  /// film there, and nothing had to be measured.
  TrialResult.known(SlowWay way)
    : length = 0,
      one = way.one,
      three = null,
      start = way.start,
      _known = way,
      wasRefused = false,
      isFirst = false,
      isUnsure = false;

  /// Of a server that has refused one of them: it was one too many. With
  /// [isFirst] that was one beside nothing but the film.
  const TrialResult.refused({this.isFirst = false})
    : length = 0,
      one = 0,
      three = null,
      start = null,
      _known = null,
      wasRefused = true,
      isUnsure = false;

  /// Of a line that stood still on the way, and nothing was found.
  const TrialResult.unsure() : this(length: 0, one: 0, isUnsure: true);

  final SlowWay? _known;
  final bool wasRefused;
  final bool isFirst;

  /// Whether the line stood still for a moment on the way. Each connection makes
  /// up for that in its own time, some seconds long, and one that still does
  /// looks like a good one beside the others: a no may be wrong then.
  final bool isUnsure;

  /// The film's length in bytes.
  final int length;

  /// What one connection brings, in bytes a second: the best of those that were
  /// tried.
  final double one;

  /// What three bring together. Null when they weren't asked for: one brings
  /// enough for the film.
  final double? three;

  /// How long the first one took to get going ([SlowWay.start]). Null when nobody
  /// has looked.
  final Duration? start;

  /// How much more three connections have to bring than one.
  ///
  /// The film plays meanwhile, over a connection of its own. A server that
  /// slows each one gives three of them three times as much. On a line that
  /// they share it is one and a half times: first one of two shares, then three
  /// of four.
  static const double _gain = 2.2;

  /// How much more three connections have to bring than the film had without
  /// them.
  ///
  /// Where a line is shared, one now and then loses most of its share for some
  /// seconds. When that is the film's, three bring more than [_gain] times one.
  /// But they never bring more than the whole line, and the film had that unless
  /// the line was silent or somebody else used it.
  static const double _more = 1.5;

  /// How a film that [lasts] so long, and doesn't get what it needs, is read
  /// better from there. It [had] so many bytes a second before anything was
  /// tried, if that is known. Null where nothing helps.
  ///
  /// Never in pieces where one new connection brings enough: the one that plays
  /// is only a bad one, and each piece would have to start anew.
  SlowWay? wayFor(Duration? lasts, {int? had}) {
    if (_known case final way?) return way;
    if (wasRefused || length == 0) return null;
    final need = needOf(length, lasts);
    final enough = need != null && one >= SlowWay.enough * need;
    final adds =
        three != null && three! >= _gain * one && three! >= _more * (had ?? 0);
    return enough || adds
        ? SlowWay(inPieces: !enough, one: one, need: need, start: start)
        : null;
  }

  @override
  String toString() => 'TrialResult($length, one: $one, three: $three)';
}

/// A part of the film on its way, whose bytes are counted.
abstract interface class TrialRead {
  /// The film's length.
  int get length;

  /// How many bytes have come.
  int get bytes;

  /// Ends in an error with the last byte, or when the source breaks off.
  Future<Never> get end;
}

/// Asks for [film] from the byte [from] up to the one before [to], and throws
/// when the answer is another.
typedef StartsRead = Future<TrialRead> Function(
  HttpClient client,
  Uri film,
  int from,
  int to,
);

/// What connections to a film bring: a [SpeedTrial]'s.
typedef FilmTrial = Future<TrialResult?> Function(
  Uri film, {
  required double at,
  Duration? lasts,
  Duration? within,
  Future<void>? gone,
});

/// Reads a film over one connection, and then over three.
///
/// Many servers start a connection slowly, over some seconds, and what it
/// brings by then says nothing. So each is looked at in [window]s, until it is
/// past its start: until two windows in a row have each brought about as much
/// as the one before, or both together about as much as the two before them.
/// Some servers send in lumps, and then one window has more of them than the
/// next. One without a byte is none: it hasn't started.
final class SpeedTrial {
  const SpeedTrial({
    this.window = const Duration(milliseconds: 500),
    this.patience = const Duration(seconds: 12),
    this.start = _Reading.start,
  });

  final Duration window;

  /// How long all of it may take.
  final Duration patience;

  final StartsRead start;

  /// How much more than the window before one may have brought, for a connection
  /// that is past its start.
  static const double _about = 1.3;

  /// What connections to [film] bring. It is an address of the proxy's, which
  /// asks the source as it does for the player. [at] is the place in the film,
  /// from 0 to 1, near which is read, and [lasts] how long the film is, if that
  /// is known. It takes no longer than [within], nor than [patience], and ends
  /// when nobody waits for it any more ([gone]).
  ///
  /// It ends at once with a connection that brings [SlowWay.enough] for the film, also
  /// while that still gets faster.
  ///
  /// [TrialResult.refused] where the server says that it is one too many. Null
  /// when it refuses one otherwise, sends no parts of the film, or takes too
  /// long; but [TrialResult.isUnsure] where the line stood still on the way,
  /// also when nothing was found. No connection is left when the answer is there.
  Future<TrialResult?> of(
    Uri film, {
    required double at,
    Duration? lasts,
    Duration? within,
    Future<void>? gone,
  }) async {
    // Never by a proxy that the environment names: the address has the token.
    final client = HttpClient()
      ..findProxy = ((_) => 'DIRECT')
      ..autoUncompress = false;
    final over = Completer<Never>()..future.ignore();
    final line = _Line(window);
    TrialResult? found;
    var isLeft = false;
    try {
      found =
          await Future.any([
            _measure(client, film, at, lasts, over.future, line),
            ?gone?.then((_) {
              isLeft = true;
              return null;
            }),
          ]).timeout(
            within == null || within > patience ? patience : within,
            onTimeout: () => null,
          );
    } on _TooMany catch (refusal) {
      return TrialResult.refused(isFirst: refusal.isFirst);
    } on Object {
      // Nothing was found.
    } finally {
      line.leave();
      over.completeError(const HttpException('The time for it is over'));
      client.close(force: true);
    }
    if (isLeft || !line.stoodStill) return found;
    return found == null
        ? const TrialResult.unsure()
        : TrialResult(
            length: found.length,
            one: found.one,
            three: found.three,
            start: found.start,
            isUnsure: true,
          );
  }

  Future<TrialResult?> _measure(
    HttpClient client,
    Uri film,
    double at,
    Duration? lasts,
    Future<Never> over,
    _Line line,
  ) async {
    var isAlone = true;
    Future<TrialRead> begin(int from, int to) async {
      try {
        return await start(client, film, from, to);
      } on _TooMany {
        throw _TooMany(isFirst: isAlone);
      }
    }

    final length = (await begin(0, 1)).length;
    final need = needOf(length, lasts);
    final plenty = need == null ? double.infinity : SlowWay.enough * need;
    // One place in each third of the film, and half a third at most from there:
    // so none touches another.
    final third = length ~/ 3;
    final first = min((at * 3).floor(), 2);
    final within = min((at * length).floor() - first * third, third ~/ 2);
    Future<_Flow> read(int number) async {
      final from = (first + number) % 3 * third + within;
      final asked = clock.stopwatch()..start();
      final part = await begin(from, from + third ~/ 2);
      line.add(part);
      return _Flow(part, asked);
    }

    final one = await read(0);
    await _settle([one], plenty, over);
    final alone = one.rate, started = one.start;
    if (alone >= plenty) {
      return TrialResult(length: length, one: alone, start: started);
    }
    isAlone = false;
    final all = [
      one,
      ...await Future.wait([read(1), read(2)]),
    ];
    await _settle(all, plenty, over);
    final best = all.fold(alone, (most, flow) => max(most, flow.rate));
    return TrialResult(
      length: length,
      one: best,
      three: best >= plenty
          ? null
          : all.fold(0, (sum, flow) => sum! + flow.rate),
      start: started,
    );
  }

  /// Waits until all [flows] are past their start, or one of them brings
  /// [plenty]. It throws when one ends, and when it is [over].
  Future<void> _settle(
    List<_Flow> flows,
    double plenty,
    Future<Never> over,
  ) async {
    final done = Completer<void>();
    final watch = clock.stopwatch()..start();
    for (final flow in flows) {
      flow.startOver();
    }
    var before = 0;
    final looks = Timer.periodic(window, (_) {
      // A busy device's timers come late.
      final now = watch.elapsedMicroseconds;
      final seconds = (now - before) / Duration.microsecondsPerSecond;
      before = now;
      if (seconds <= 0 || done.isCompleted) return;
      for (final flow in flows) {
        flow.look(seconds, plenty);
      }
      if (flows.any((flow) => flow.hasPlenty) ||
          flows.every((flow) => flow.isSettled)) {
        done.complete();
      }
    });
    try {
      await Future.any([
        done.future,
        over,
        for (final flow in flows) flow.read.end,
      ]);
    } finally {
      looks.cancel();
    }
  }
}

/// All connections of a trial, also while the later ones are asked for: whether
/// the line stood still under them.
///
/// It did where nothing came for two windows in a row, though something had come
/// in two before. One alone says nothing: some servers send in lumps, and some
/// begin with a good lot and then start slowly.
final class _Line {
  _Line(Duration window) {
    _looks = Timer.periodic(window, (_) => _look());
  }

  late final Timer _looks;
  final List<TrialRead> _reads = [];
  int _seen = 0;
  int _full = 0;
  int _empty = 0;

  bool get stoodStill => _stoodStill;
  bool _stoodStill = false;

  void add(TrialRead read) {
    _reads.add(read);
    // From one that has ended nothing comes either.
    read.end.then<void>((_) {}, onError: (Object _) => leave()).ignore();
  }

  void _look() {
    final bytes = _reads.fold(0, (sum, read) => sum + read.bytes);
    if (bytes > _seen) {
      _full++;
      _empty = 0;
    } else if (_full >= 2 && ++_empty >= 2) {
      _stoodStill = true;
    }
    _seen = bytes;
  }

  void leave() => _looks.cancel();
}

/// A connection, and what it has brought in the last windows.
final class _Flow {
  _Flow(this.read, this._asked) : _seen = read.bytes;

  final TrialRead read;

  /// Runs since it was asked for.
  final Stopwatch _asked;

  int _seen;

  /// What the last windows have brought, in bytes a second: the newest first.
  final List<double> _came = [];
  int _alike = 0;
  int _full = 0;

  /// How many windows ago it was settled the last time.
  int? _settled;

  /// Bytes a second, over the last two windows.
  double get rate => switch (_came) {
    [] => 0,
    [final only] => only,
    [final last, final before, ...] => (last + before) / 2,
  };

  /// What it has lost by now to one that brought [rate] from the first moment on.
  /// None for one that began with a good lot.
  Duration? get start {
    if (rate <= 0) return null;
    final steady = read.bytes * Duration.millisecondsPerSecond ~/ rate;
    final lost = Duration(milliseconds: _asked.elapsedMilliseconds - steady);
    return lost.isNegative ? Duration.zero : lost;
  }

  /// At the last look, or the one before: each has its own beat.
  bool get isSettled => (_settled ?? 2) < 2;
  bool get hasPlenty => _full >= 2;

  void startOver() {
    _seen = read.bytes;
    _came.clear();
    _alike = _full = 0;
    _settled = null;
  }

  void look(double seconds, double plenty) {
    final came = (read.bytes - _seen) / seconds;
    _seen = read.bytes;
    _alike = _came.isNotEmpty && _isLike(came, _came.first) ? _alike + 1 : 0;
    _full = came >= plenty ? _full + 1 : 0;
    _came.insert(0, came);
    if (_came.length > 4) _came.removeLast();
    final settles =
        _alike >= 2 ||
        _came.length == 4 && _isLike(_came[0] + _came[1], _came[2] + _came[3]);
    _settled = settles
        ? 0
        : switch (_settled) {
            final ago? => ago + 1,
            null => null,
          };
  }

  static bool _isLike(double now, double before) =>
      now > 0 && before > 0 && now <= SpeedTrial._about * before;
}

/// The server has said that a request is one too many: with [isFirst] it had
/// nothing but the film beside it.
final class _TooMany implements Exception {
  const _TooMany({this.isFirst = false});

  final bool isFirst;
}

/// A part of the film on its way. Its bytes are counted and thrown away.
final class _Reading implements TrialRead {
  _Reading._(HttpClientResponse response, this.length) {
    _end.future.ignore();
    void ended([Object? _]) {
      if (!_end.isCompleted) _end.completeError(_noMore);
    }

    response.listen(
      (piece) => bytes += piece.length,
      onError: ended,
      onDone: ended,
    );
  }

  static const _noMore = HttpException('The part has ended');

  /// Not 403: that may be a link that has run out.
  static const _tooMany = {
    HttpStatus.tooManyRequests,
    HttpStatus.serviceUnavailable,
    509, // Bandwidth limit exceeded.
  };

  /// A [StartsRead].
  static Future<_Reading> start(
    HttpClient client,
    Uri film,
    int from,
    int to,
  ) async {
    final request = await client.getUrl(film);
    request.followRedirects = false;
    request.headers
      ..set(HttpHeaders.rangeHeader, 'bytes=$from-${to - 1}')
      ..set(tryHeader, '1');
    final response = await request.close();
    final range = RegExp('^bytes $from-${to - 1}/(\\d{1,18})\$')
        .firstMatch(headerOf(response, HttpHeaders.contentRangeHeader));
    if (_tooMany.contains(response.statusCode)) throw const _TooMany();
    if (response.statusCode != HttpStatus.partialContent ||
        response.contentLength != to - from ||
        range == null) {
      throw const HttpException('The source sent no such part');
    }
    return _Reading._(response, int.parse(range[1]!));
  }

  @override
  final int length;

  @override
  int bytes = 0;

  final Completer<Never> _end = Completer();

  @override
  Future<Never> get end => _end.future;
}
