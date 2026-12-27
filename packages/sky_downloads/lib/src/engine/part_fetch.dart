import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import '../hls/hls_list.dart';
import '../hls/joiner.dart';
import '../hls/unlock.dart';
import '../limits.dart';
import 'ahead_room.dart';
import 'answer.dart';
import 'aside.dart';
import 'asker.dart';
import 'connection.dart';
import 'film_body.dart';
import 'site_cookies.dart';
import 'stop_sign.dart';

/// What fetching something of a stream has come to.
sealed class Fetched<T extends Object> {
  const Fetched();
}

/// It is here, whole.
final class Came<T extends Object> extends Fetched<T> {
  const Came(this.it);

  final T it;

  @override
  String toString() => 'Came';
}

/// It isn't here.
sealed class NotHere extends Fetched<Never> {
  const NotHere();
}

/// The site hasn't given it. The [verdict] is that on a film.
final class NotCame extends NotHere {
  const NotCame(this.verdict, {this.isHeldBack = false});

  final Verdict verdict;

  /// See [Answered.isHeldBack].
  final bool isHeldBack;

  @override
  String toString() => 'NotCame($verdict)';
}

/// It is larger than it may be.
final class CameTooLarge extends NotHere {
  const CameTooLarge();

  @override
  String toString() => 'CameTooLarge';
}

/// All of it came, and it can't be right.
final class CameDamaged extends NotHere {
  const CameDamaged();

  @override
  String toString() => 'CameDamaged';
}

/// Somebody has stopped it.
final class NotWanted extends NotHere {
  const NotWanted();

  @override
  String toString() => 'NotWanted';
}

/// Fetches the parts of one stream, with the headers and the keys that they
/// need. What several parts share is fetched once.
final class PartSource {
  PartSource(
    this._asker,
    this._link, {
    required this._cookies,
    required this._room,
    required this._isInCompany,
    required this._onBytes,
    this._limits = const EngineLimits(),
    Aside? aside,
  }) : _aside = aside ?? Aside();

  final Asker _asker;

  /// The stream's own link, by which each of its addresses is asked.
  final SiteLink _link;
  final SiteCookies _cookies;
  final AheadRoom _room;

  /// Whether the stream leaves its lines to somebody else for a while.
  final Aside _aside;
  final EngineLimits _limits;
  final bool Function() _isInCompany;

  /// Hears of each byte that comes over a line.
  final void Function(int count) _onBytes;

  final Map<HlsHead, Future<Fetched<Uint8List>>> _heads = {};
  final Map<Uri, Future<Fetched<Uint8List>>> _keys = {};
  final Set<Connection> _lines = {};
  StopSign _sign = StopSign();

  /// Begins to fetch [part], which begins at [at] by its list and has [stretch]
  /// breaks before it.
  PartFetch fetch(
    HlsPart part, {
    int stretch = 0,
    Duration at = Duration.zero,
  }) => PartFetch._(this, part, stretch: stretch, at: at).._begin();

  /// The header [head], unlocked. [isBeside] is as in [_bytes].
  Future<Fetched<Uint8List>> head(
    HlsHead head, {
    bool Function() isBeside = _alone,
  }) => _once(_heads, head, most: _headsMost, () async {
    final line = _lineTo(head.address);
    try {
      final fetched = await _bytes(
        line,
        range: head.range,
        most: _headBytesMost,
        isBeside: isBeside,
      );
      return switch (fetched) {
        Came(:final it) => await opened(it, head.lock),
        NotHere() => fetched,
      };
    } finally {
      await _close(line);
    }
  });

  /// Ends all that is on its way. What is asked for later is fetched as before.
  Future<void> leave() async {
    _sign.give();
    _sign = StopSign();
    for (final line in _lines) {
      line.stop();
    }
    await Future.wait([for (final line in _lines) line.leave()]);
  }

  /// Leaves the lines for as long as the stream is aside. What is on its way
  /// goes on after that, from where it was.
  void leaveLines() {
    for (final line in _lines) {
      line.hangUp();
    }
  }

  /// Fetches the headers and the keys anew when they are needed: something isn't
  /// right with one of them, or they have other addresses now.
  void forget() {
    _heads.clear();
    _keys.clear();
  }

  Connection _lineTo(Uri address) {
    final line = Connection(
      _asker,
      _link.at(address),
      cookies: _cookies,
      limits: _limits,
    );
    _lines.add(line);
    return line;
  }

  Future<void> _close(Connection line) {
    _lines.remove(line);
    return line.leave();
  }

  /// What [fetch] gives for [name], or has given before. What went wrong is
  /// tried anew by whoever asks next.
  static Future<Fetched<Uint8List>> _once<K>(
    Map<K, Future<Fetched<Uint8List>>> all,
    K name,
    Future<Fetched<Uint8List>> Function() fetch, {
    required int most,
  }) {
    if (all[name] case final before?) return before;
    if (all.length >= most) all.remove(all.keys.first);
    final fetching = all[name] = fetch();
    return fetching.then((fetched) {
      if (fetched is! Came && identical(all[name], fetching)) all.remove(name);
      return fetched;
    });
  }

  /// The first bytes of [part], unlocked, [most] of them or somewhat more. What
  /// a part says of itself stands there.
  Future<Fetched<StreamPart>> beginning(
    HlsPart part, {
    int most = 64 * 1024,
  }) async {
    Uint8List? head;
    if (part.head case final needed?) {
      switch (await this.head(needed)) {
        case Came(:final it):
          head = it;
        case final NotHere not:
          return not;
      }
    }
    await _aside.over;
    final asides = _aside.times;
    final line = _lineTo(part.address);
    try {
      final range = part.range;
      final answered = await line.ask(
        range == null
            ? Standing.nothing(inCompany: _isInCompany())
            : Standing.part(inCompany: _isInCompany()),
        from: range?.from,
        until: range == null ? null : range.from + math.min(range.length, most),
      );
      if (line.isStopped) return const NotWanted();
      if (_aside.times != asides) line.hangUp();
      final film = answered.verdict;
      if (film is! FilmFollows) {
        return NotCame(film, isHeldBack: answered.isHeldBack);
      }
      if (film.from != (range?.from ?? 0)) return const CameDamaged();
      final all = BytesBuilder(copy: false);
      try {
        while (all.length < most) {
          final piece = await line.next();
          if (piece == null) break;
          _onBytes(piece.length);
          all.add(piece);
        }
      } on CutLine {
        // What has come can be enough.
      }
      if (line.isStopped) return const NotWanted();
      if (_aside.times != asides) {
        await _close(line);
        return await beginning(part, most: most);
      }
      final bytes = all.takeBytes();
      // A lock goes over 16 bytes at a time.
      final whole = bytes.length - (part.lock == null ? 0 : bytes.length % 16);
      switch (await opened(Uint8List.sublistView(bytes, 0, whole), part.lock)) {
        case Came(:final it):
          return Came(StreamPart(it, head: head));
        case final NotHere not:
          return not;
      }
    } finally {
      await _close(line);
    }
  }

  /// [bytes] without their [lock].
  Future<Fetched<Uint8List>> opened(Uint8List bytes, HlsLock? lock) async {
    if (lock == null) return Came(bytes);
    switch (await _key(lock.key!)) {
      case final NotHere not:
        return not;
      case Came(it: final key):
        final open = unlock(bytes, key: key, start: lock.start!);
        return open == null ? const CameDamaged() : Came(open);
    }
  }

  Future<Fetched<Uint8List>> _key(
    Uri address, {
    bool Function() isBeside = _alone,
  }) => _once(_keys, address, most: _keysMost, () async {
    if (address.isScheme('data')) return _asKey(_inAddress(address));
    final sign = _sign;
    for (var tries = 1; ; tries++) {
      await _aside.over;
      if (sign.isGiven) return const NotWanted();
      final whole = await sign.during(
        (stopped) => _asker.whole(
          _link.at(address),
          most: _keyBytesMost,
          isAsItComes: true,
          inCompany: _isInCompany(),
          cookies: _cookies,
          stopped: stopped,
        ),
      );
      if (sign.isGiven) return const NotWanted();
      switch (whole) {
        case WholeCame(:final bytes):
          _onBytes(bytes.length);
          return _asKey(bytes);
        case WholeTooLong():
          return _asKey(null);
        case WholeNot(:final verdict)
            when (_isCut(verdict) || isBeside() && _isStumble(verdict)) &&
                tries < _tries:
          await sign.rest(_limits.cutPause);
        case WholeNot(:final verdict, :final isHeldBack):
          return NotCame(verdict, isHeldBack: isHeldBack);
      }
    }
  });

  /// A key has 16 bytes, whatever they begin with. Some sites pack it. A page in
  /// its place is as good as a refusal.
  Fetched<Uint8List> _asKey(Uint8List? bytes) {
    var key = bytes;
    if (bytes != null && bytes.length != 16 && isPacked(bytes)) {
      try {
        key = unpacked(bytes, most: _keyBytesMost);
      } on FormatException {
        // It is damaged, and no key.
      }
    }
    return key?.length == 16
        ? Came(key!)
        : NotCame(Refused(status: 200, inCompany: _isInCompany()));
  }

  static Uint8List? _inAddress(Uri address) {
    try {
      return address.data?.contentAsBytes();
    } on FormatException {
      return null;
    }
  }

  /// All bytes at the address of [line], or those of the [range] there.
  ///
  /// A line that is cut goes on where it was, for as long as each brings
  /// something. One that stumbles at the beginning is tried as often while it
  /// [isBeside] others of the stream: they go on meanwhile. Alone, that is for
  /// whoever runs the film.
  ///
  /// [mayRead] says before each piece whether there is room for it, and
  /// [onPiece] hears how much there is by now.
  Future<Fetched<Uint8List>> _bytes(
    Connection line, {
    required HlsRange? range,
    required int most,
    bool Function() isBeside = _alone,
    Future<void> Function()? mayRead,
    void Function(int all)? onPiece,
  }) async {
    final start = range?.from ?? 0;
    final goal = range?.length;
    if (goal != null && goal > most) return const CameTooLarge();
    final all = BytesBuilder(copy: false);
    int? size;
    // Where an answer has ended, when nobody has said that this is the end.
    int? endedAt;
    var cuts = 0;
    while (true) {
      await _aside.over;
      final asides = _aside.times;
      var begun = all.length;
      final isFirst = range == null && begun == 0;
      // Whether an end that nobody has named is one: then the last byte is all
      // that comes once more. An answer without a byte proves nothing: a site
      // that is busy now gives none either.
      final isEndAsked = goal == null && begun > 0 && endedAt == start + begun;
      final answered = await line.ask(
        isFirst
            ? Standing.nothing(inCompany: _isInCompany())
            : Standing.part(size: size, inCompany: _isInCompany()),
        from: isFirst ? null : start + begun - (isEndAsked ? 1 : 0),
        until: goal == null ? null : start + goal,
      );
      if (line.isStopped) return const NotWanted();
      if (_aside.times != asides) line.hangUp();
      final film = answered.verdict;
      if (film is! FilmFollows) {
        // Without a byte of it nothing is lost when somebody else tries again.
        final isToTry =
            _isCut(film) && begun > 0 || isBeside() && _isStumble(film);
        if (isToTry && ++cuts < _tries) {
          await line.rest(_limits.cutPause);
          continue;
        }
        return NotCame(film, isHeldBack: answered.isHeldBack);
      }
      if (film is AnotherFilm) {
        all.clear();
        begun = 0;
        size = null;
        endedAt = null;
      }
      size ??= film.size;
      // A site without ranges sends all from the beginning.
      var skip = start + all.length - film.from;
      if (skip > most) return const CameTooLarge();
      try {
        while (goal == null || all.length < goal) {
          await mayRead?.call();
          final piece = await line.next();
          if (line.isStopped) return const NotWanted();
          if (piece == null) break;
          _onBytes(piece.length);
          final from = math.min(skip, piece.length);
          skip -= from;
          final left = goal == null ? piece.length : goal - all.length;
          final to = math.min(piece.length, from + left);
          if (from == to) continue;
          all.add(Uint8List.sublistView(piece, from, to));
          if (all.length > most) return const CameTooLarge();
          onPiece?.call(all.length);
        }
      } on CutLine {
        if (line.isStopped) return const NotWanted();
        if (_aside.times != asides) {
          await line.leave();
          continue;
        }
        cuts = all.length > begun ? 1 : cuts + 1;
        if (cuts >= _tries) {
          return const NotCame(TryAgain(TryAgainReason.cut));
        }
        await line.rest(_limits.cutPause);
        continue;
      }
      final isSure = line.isEndSure && film.until == null;
      await line.leave();
      if (goal != null && all.length == goal) return Came(all.takeBytes());
      final end = start + all.length;
      final isNew = all.length > begun;
      if (goal == null &&
          (size == null ? isSure || endedAt == end : end >= size)) {
        return Came(all.takeBytes());
      }
      if (goal != null && size != null && end >= size) {
        // The file is shorter than its list says.
        return const CameDamaged();
      }
      if (!isNew && (size != null || goal != null)) {
        return const NotCame(TryAgain(TryAgainReason.notUnderstood));
      }
      endedAt = end;
    }
  }

  static bool _isCut(Verdict verdict) => switch (verdict) {
    TryAgain(why: TryAgainReason.cut || TryAgainReason.unreachable) => true,
    _ => false,
  };

  /// Whether [verdict] is a mere hiccup: a line that was cut, no answer, or a
  /// fault of the site. That the site has had enough of us (429) is none.
  static bool _isStumble(Verdict verdict) =>
      _isCut(verdict) ||
      verdict is TryAgain &&
          verdict.why == TryAgainReason.busy &&
          verdict.status != 429;

  static bool _alone() => false;

  /// How often in a row a line may bring nothing.
  static const int _tries = 3;

  static const int _headsMost = 8;
  static const int _keysMost = 32;
  static const int _headBytesMost = 4 * 1024 * 1024;
  static const int _keyBytesMost = 1024;
}

/// One part on its way, or in memory until its turn.
final class PartFetch {
  PartFetch._(
    this._source,
    this._part, {
    required this._stretch,
    required this._at,
  }) : _line = _source._lineTo(_part.address);

  final PartSource _source;
  final HlsPart _part;
  final int _stretch;
  final Duration _at;
  final Connection _line;
  final Completer<Fetched<StreamPart>> _done = Completer();

  bool _isNext = false;

  /// How many bytes of it are in memory.
  int get held => _held;
  int _held = 0;

  /// What it has come to.
  Future<Fetched<StreamPart>> get done => _done.future;

  /// Whether that is known.
  bool get isOver => _done.isCompleted;

  /// Whether it has ended without the part.
  bool get hasFailed => _hasFailed;
  bool _hasFailed = false;

  /// Whether another line of the same stream was open meanwhile.
  bool hadCompany = false;
  bool _hadCompany() => hadCompany;

  /// Its turn has come: it needs no room any more.
  void takesItsTurn() {
    if (_isNext) return;
    _isNext = true;
    _source._room.wake();
  }

  /// Ends it, and gives back its room.
  void letGo() {
    _line.stop();
    _source._room.give(_held);
    _held = 0;
  }

  Future<void> _begin() async {
    // Nobody may be there any more when it goes wrong.
    _done.future.ignore();
    try {
      final fetched = await _fetch();
      _hasFailed = fetched is NotHere;
      _done.complete(fetched);
    } on Object catch (error, trace) {
      _done.completeError(error, trace);
    } finally {
      await _source._close(_line);
    }
  }

  Future<Fetched<StreamPart>> _fetch() async {
    Uint8List? head;
    if (_part.head case final needed?) {
      switch (await _source.head(needed, isBeside: _hadCompany)) {
        case Came(:final it):
          head = it;
        case final NotHere not:
          return not;
      }
    }
    if (_part.lock case final lock?) {
      // Before the part: without it that is of no use.
      final key = await _source._key(lock.key!, isBeside: _hadCompany);
      if (key case final NotHere not) return not;
    }
    final fetched = await _source._bytes(
      _line,
      range: _part.range,
      most: _source._limits.partBytesMost,
      isBeside: _hadCompany,
      mayRead: _forRoom,
      onPiece: _hold,
    );
    final open = switch (fetched) {
      Came(:final it) => await _source.opened(it, _part.lock),
      NotHere() => fetched,
    };
    return switch (open) {
      Came(:final it) => Came(
        StreamPart(it, stretch: _stretch, at: _at, gap: _part.gap, head: head),
      ),
      final NotHere not => not,
    };
  }

  Future<void> _forRoom() async {
    final room = _source._room;
    while (!_isNext && !_line.isStopped && room.isFull) {
      await room.change;
    }
  }

  void _hold(int all) {
    if (_line.isStopped) return;
    _source._room.take(all - _held);
    _held = all;
  }
}
