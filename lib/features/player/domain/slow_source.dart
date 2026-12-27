/// A source that can't give what the film needs: whether it is one, and what is
/// done about it.
///
/// Pure, and without timers: the session tells what it sees, and says itself how
/// much time has passed.
library;

import 'package:flutter/foundation.dart' show immutable;

import 'picture_drops.dart' show isLighter;

/// Whether the source that plays comes too slowly: in five minutes the film has
/// waited for it three times, or has stood for half a minute in all, and its line
/// gives less than the film needs.
///
/// The second is for a server that gives so little that the film never gets out
/// of its first wait: it goes on for a second, and stands for ten.
///
/// It is one source's, from its first open on ([startOver]).
final class SlowSourceWatch {
  /// How many waits it takes, and within what time.
  static const int _waits = 3;
  static const Duration _within = Duration(minutes: 5);

  /// Or how long the film has to stand in all within that time. Only what it
  /// stands while something comes in counts: a server that is silent is another
  /// matter, and recovery's.
  static const Duration _stands = Duration(seconds: 30);

  /// Of an engine that doesn't tell what comes in: how long there may be no more
  /// of the film than before until its server counts as silent.
  static const Duration _silent = Duration(seconds: 10);

  /// How long after the viewer has asked for something a wait says nothing of
  /// the source: a jump, a pick, playing on after a pause, coming back.
  static const Duration _settles = Duration(seconds: 10);

  /// A film that goes on for less than this between two waits hasn't got out of
  /// the first.
  static const Duration _goesOn = Duration(seconds: 5);

  /// Over how much loading the line is measured.
  static const Duration _measured = Duration(seconds: 20);

  /// How much time has passed, by what was reported.
  Duration _now = Duration.zero;
  Duration _settledAt = _settles;
  Object? _asked;

  /// When the last waits that count began, and whether the film ran dry then.
  final List<({Duration at, bool dry})> _counted = [];

  /// Whether the film waits, whether that counts, and when a wait ended last.
  bool _isWaiting = false;
  bool _counts = false;
  Duration? _wentOnAt;

  /// When the film stood lately while something came in, look by look, and
  /// whether that counts now. Here each standstill is judged by itself, however
  /// shortly the film went on before it.
  final List<({Duration at, Duration lasts})> _stood = [];
  bool _standsCount = false;

  /// How far the film was there at the last look, and when that grew last.
  Duration _reach = Duration.zero;
  Duration _cameAt = Duration.zero;

  /// What the line gave and the film needed while the engine loaded, for
  /// [_measured] at the most.
  final List<({Duration since, int line, int film})> _loaded = [];

  /// Whether the engine has told both figures: it goes by them from then on,
  /// also where it leaves them out for a while.
  bool _isMeasured = false;

  /// One look at the film, [since] after the one before.
  ///
  /// - [asked] is what the viewer has asked for so far.
  /// - It [waits] in mid-film, and [runsDry] by what `SlowLoadWatch` says.
  /// - It is there up to [reach], or up to where it is, for an engine that doesn't
  ///   tell.
  /// - The engine [loads]: it doesn't rest because it has enough.
  /// - [lineBits] a second come in, and the film has [filmBits] a second. Null is
  ///   an engine that doesn't tell. As long as it has never told both of them, the
  ///   source is too slow where the film ran dry at each of the three waits, or
  ///   for all of the half minute.
  ///
  /// It is true only while the film waits, when nothing is lost by a change.
  bool reported({
    required Duration since,
    required Object asked,
    required bool paused,
    required bool waits,
    required bool runsDry,
    required Duration reach,
    required bool loads,
    int? lineBits,
    int? filmBits,
  }) {
    _now += since;
    if (paused || asked != _asked) _settledAt = _now + _settles;
    _asked = asked;
    if (lineBits != null && filmBits != null) {
      _isMeasured = true;
      if (loads) {
        _loaded.add((since: since, line: lineBits, film: filmBits));
        while (_loadedFor - _loaded.first.since >= _measured) {
          _loaded.removeAt(0);
        }
      }
    }
    if (reach > _reach) _cameAt = _now;
    _reach = reach;
    _look(waits: waits, runsDry: runsDry);
    if (_standsCount &&
        (_isMeasured || runsDry) &&
        (lineBits == null ? _now - _cameAt < _silent : lineBits > 0)) {
      _stood.add((at: _now, lasts: since));
    }
    _counted.removeWhere((wait) => _now - wait.at > _within);
    _stood.removeWhere((part) => _now - part.at > _within);
    final hasStood = _standsCount && _stoodFor >= _stands;
    final hasWaited = _counts && _counted.length >= _waits;
    if (!_isWaiting || !hasStood && !hasWaited) return false;
    if (!_isMeasured) {
      return hasStood ||
          _counted.skip(_counted.length - _waits).every((wait) => wait.dry);
    }
    return _loadedFor >= _measured &&
        _sumOf((part) => part.line) < _sumOf((part) => part.film);
  }

  void _look({required bool waits, required bool runsDry}) {
    if (!waits) {
      if (_isWaiting) _wentOnAt = _now;
      _isWaiting = _standsCount = false;
      return;
    }
    if (!_isWaiting) {
      _isWaiting = true;
      _standsCount = _now >= _settledAt;
      final wentOnAt = _wentOnAt;
      if (_now < _settledAt) {
        _counts = false;
      } else if (wentOnAt == null || _now - wentOnAt >= _goesOn) {
        _counts = true;
        _counted.add((at: _now, dry: false));
      }
    } else if (_now < _settledAt) {
      // Whatever it waited for, it is another place now.
      _counts = _standsCount = false;
    }
    if (_counts && runsDry && _counted.isNotEmpty) {
      _counted.last = (at: _counted.last.at, dry: true);
    }
  }

  /// Whether the film has waited lately, so that what the engine tells of the line
  /// is worth asking for.
  bool get hasWaited =>
      _counted.isNotEmpty || _stood.isNotEmpty || _standsCount;

  /// What the line gives, in bits a second. Null until it is measured.
  int? get lineBits => _loadedFor < _measured
      ? null
      : _sumOf((part) => part.line) ~/ _loadedFor.inMicroseconds;

  Duration get _stoodFor =>
      _stood.fold(Duration.zero, (sum, part) => sum + part.lasts);

  Duration get _loadedFor =>
      _loaded.fold(Duration.zero, (sum, part) => sum + part.since);

  int _sumOf(int Function(({Duration since, int line, int film}) part) bits) =>
      _loaded.fold(
        0,
        (sum, part) => sum + bits(part) * part.since.inMicroseconds,
      );

  /// Nobody watched, or the film stood still for a reason that isn't the
  /// source's, or the same source opens again. What it does next has to settle
  /// first, and the waits so far still count.
  void interrupted() {
    _settledAt = _now + _settles;
    _counts = _standsCount = false;
  }

  /// Another source, or the same one read in another way: it is judged by itself.
  void startOver() {
    _now = Duration.zero;
    _settledAt = _settles;
    _asked = null;
    _counted.clear();
    _stood.clear();
    _loaded.clear();
    _isWaiting = _counts = _standsCount = _isMeasured = false;
    _wentOnAt = null;
    _reach = _cameAt = Duration.zero;
  }
}

/// A source of the film, as far as another one's slowness concerns it.
@immutable
final class SlowSourceRow {
  const SlowSourceRow({
    required this.lines,
    required this.host,
    this.needs,
    this.usable = true,
    this.speaksAlike = true,
    this.isTorrent = false,
    this.isStream = false,
  });

  /// How tall its picture is, or null where nobody knows.
  final int? lines;

  /// The host and the port that it comes from.
  final String host;

  /// The bits a second it needs, or null where nobody knows.
  final int? needs;

  /// Whether the film can go on in it, at the same place: it hasn't failed, and
  /// it doesn't begin at its start.
  final bool usable;

  /// Whether the film keeps its language in it, as far as the lists say. One that
  /// names another isn't taken by itself.
  final bool speaksAlike;

  /// A torrent isn't left by itself, for more peers may come, and none is taken by
  /// itself, for it has to find its peers first.
  final bool isTorrent;

  /// Whether it is a stream and no file: it may come in several qualities.
  final bool isStream;
}

/// What is done about a source that comes too slowly.
@immutable
sealed class SlowSourceStep {
  const SlowSourceStep();
}

/// Nothing, or nothing more.
final class SlowSourceStays extends SlowSourceStep {
  const SlowSourceStays();
}

/// The film goes on in the source at [to], at the same second. It has a smaller
/// picture, or else the same one from another host.
final class SlowSourceChanges extends SlowSourceStep {
  const SlowSourceChanges(this.to, {required this.isSmaller});

  final int to;
  final bool isSmaller;

  @override
  bool operator ==(Object other) =>
      other is SlowSourceChanges &&
      other.to == to &&
      other.isSmaller == isSmaller;

  @override
  int get hashCode => Object.hash(to, isSmaller);

  @override
  String toString() =>
      'SlowSourceChanges(to: $to, ${isSmaller ? 'smaller' : 'another host'})';
}

/// The viewer is told that there are others.
final class SlowSourceOffers extends SlowSourceStep {
  const SlowSourceOffers();
}

/// Decides it, for one film.
final class SlowSourcePolicy {
  /// How often a source is changed in one film.
  static const int _most = 2;

  /// The smallest picture that anybody gets without having asked for it.
  static const int _leastLines = 480;

  /// How much a source may need, in percent of the line, or of what the slow one
  /// needs where nobody has measured the line.
  static const int _fits = 70;

  int _changes = 0;

  /// The sources that were too slow, and those of which the viewer was told.
  final Set<int> _slow = {};
  final Set<int> _told = {};

  /// The smaller one it went to. There is no second step down by itself.
  int? _smaller;

  /// The stream that is about to be left at its smallest quality, and by each
  /// source that the film went to from such a one, which that was.
  int? _atLowest;
  final Map<int, int> _insteadOf = {};

  /// What to do now that [source], one of [rows], comes too slowly. An offer that
  /// is answered here is taken for made. A change counts once the film [went]:
  /// whoever asks may find out first that nothing is there, and ask again.
  ///
  /// - [changesByItself]: the engine chooses among several qualities.
  /// - [isAtLowest]: it is at the smallest of them.
  /// - [isPicked]: the viewer has picked this source, or its quality.
  /// - [hasLower]: it has a lower quality than the one they picked.
  /// - [lineBits]: what the line gives, in bits a second, or null.
  SlowSourceStep next({
    required int source,
    required List<SlowSourceRow> rows,
    required bool changesByItself,
    bool isAtLowest = false,
    required bool isPicked,
    bool hasLower = false,
    required int? lineBits,
  }) {
    if (changesByItself && !isAtLowest) return const SlowSourceStays();
    if (!isPicked &&
        !rows[source].isTorrent &&
        _changes < _most &&
        source != _smaller) {
      _slow.add(source);
      _atLowest = changesByItself ? source : null;
      final to = changesByItself
          ? _streamElsewhere(source, rows)
          : _backFrom(source, rows) ?? _nextFor(source, rows, lineBits);
      if (to != null) return to;
    }
    final hasOthers =
        hasLower ||
        rows.indexed.any((row) => row.$1 != source && row.$2.usable);
    return hasOthers && _told.add(source)
        ? const SlowSourceOffers()
        : const SlowSourceStays();
  }

  /// The film has gone on as [change] says.
  void went(SlowSourceChanges change) {
    _changes++;
    if (change.isSmaller) _smaller = change.to;
    if (_atLowest case final before?) _insteadOf[change.to] = before;
  }

  SlowSourceChanges? _nextFor(
    int source,
    List<SlowSourceRow> rows,
    int? lineBits,
  ) {
    final now = rows[source];
    final lines = now.lines;
    if (lines == null) return null;
    final most = lineBits ?? now.needs;
    int? unknown, smaller, elsewhere;
    // In the list's order, from this one on.
    for (var step = 1; step < rows.length; step++) {
      final at = (source + step) % rows.length;
      final row = rows[at];
      final its = row.lines;
      if (!row.usable || !row.speaksAlike || row.isTorrent) continue;
      if (_slow.contains(at) || its == null) continue;
      if (isLighter(its, than: lines)) {
        if (its < _leastLines) continue;
        final needs = row.needs;
        if (needs == null || most == null) {
          unknown ??= at;
        } else if (needs * 100 <= most * _fits) {
          if (lineBits != null) return SlowSourceChanges(at, isSmaller: true);
          // It needs clearly less. Whether that is enough, nobody knows.
          unknown ??= at;
        } else if (row.host != now.host) {
          // What the slow host gives says little of this one.
          smaller ??= at;
        }
      } else if (!isLighter(lines, than: its) && row.host != now.host) {
        elsewhere ??= at;
      }
    }
    if (unknown ?? smaller case final to?) {
      return SlowSourceChanges(to, isSmaller: true);
    }
    return elsewhere == null
        ? null
        : SlowSourceChanges(elsewhere, isSmaller: false);
  }

  /// Where the smallest quality of a stream comes too slowly, any file needs more,
  /// and the line may be to blame. Only a stream from another host can't be
  /// worse: it has small ones of its own.
  SlowSourceChanges? _streamElsewhere(int source, List<SlowSourceRow> rows) {
    for (var step = 1; step < rows.length; step++) {
      final at = (source + step) % rows.length;
      final row = rows[at];
      if (row.isStream &&
          row.usable &&
          row.speaksAlike &&
          !row.isTorrent &&
          !_slow.contains(at) &&
          row.host != rows[source].host &&
          (row.lines ?? _leastLines) >= _leastLines) {
        return SlowSourceChanges(at, isSmaller: false);
      }
    }
    return null;
  }

  /// Back to the stream that [source] was taken instead of, where that turns out
  /// to have one quality only and to come too slowly as well: the other one had a
  /// smaller picture.
  SlowSourceChanges? _backFrom(int source, List<SlowSourceRow> rows) =>
      switch (_insteadOf[source]) {
        final before? when rows[before].usable => SlowSourceChanges(
          before,
          isSmaller: true,
        ),
        _ => null,
      };

  /// Another film.
  void startOver() {
    _changes = 0;
    _slow.clear();
    _told.clear();
    _insteadOf.clear();
    _smaller = _atLowest = null;
  }
}
