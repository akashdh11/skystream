import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import '../files/byte_ranges.dart';
import '../limits.dart';
import 'answer.dart';
import 'connection.dart';
import 'film_body.dart';
import 'part.dart';

/// Which stretch of a film of [size] bytes a connection takes next: the first
/// one that is missing and that nobody is loading ([underWay]), up to the next
/// border of a piece. Null when there is none.
///
/// From front to back, so that the holes in a part are never longer than the
/// pieces under way: a memory card fills them with zeros, which takes minutes
/// when the end of a film comes first.
ByteRange? nextPiece(
  ByteRanges have,
  Iterable<ByteRange> underWay, {
  required int size,
  required int pieceBytes,
}) {
  final taken = underWay.fold(have, (sum, it) => sum.add(it.from, it.to));
  final gap = taken.firstGap(size);
  if (gap == null) return null;
  final border = (gap.from ~/ pieceBytes + 1) * pieceBytes;
  return (from: gap.from, to: math.min(gap.to!, border));
}

/// How several connections have ended their work.
enum SideEnd {
  /// Nothing is left that nobody has taken.
  nothingLeft,

  /// One was refused, or cut, or got something else than the piece it asked
  /// for. Many sites give each film one connection only.
  fell,

  /// What was there before isn't the film that the site sends now.
  differs,

  /// [SideBySide.stop] was called.
  stopped,
}

/// Loads a film with several connections, each a piece at a time.
///
/// It is for a film that one connection alone has settled just before: the site
/// gives ranges, and what stands before the first gap is the same film. Nothing
/// that is told to one of several is a verdict on the link. When one gets
/// anything but its piece, all of them end, and one alone asks again.
final class SideBySide {
  SideBySide(
    this._part, {
    required this._connect,
    required this._mayOpen,
    this._written,
    this._limits = const EngineLimits(),
  }) : _size = _part.size!,
       _before = _part.have;

  final Part _part;
  final Connection Function() _connect;

  /// How many connections the film may have at this moment. It can change while
  /// they work.
  final int Function() _mayOpen;
  final EngineLimits _limits;
  final int _size;

  /// What was there before.
  final ByteRanges _before;

  /// The place up to which the first connection has just written. What lies
  /// before it needs no comparing.
  final int? _written;

  final Map<int, Connection> _open = {};
  final List<ByteRange> _underWay = [];
  final Completer<void> _allEnded = Completer<void>();
  SideEnd? _end;
  int? _differsAt;
  (Object, StackTrace)? _error;

  /// How many bytes have come over all of them.
  int get received => _received + inHand;
  int _received = 0;

  /// How many are open.
  int get open => _open.length;

  /// How many bytes have come that aren't written yet.
  int get inHand =>
      _open.values.fold(0, (sum, connection) => sum + connection.inHand);

  /// The place of the first byte that differs, after [SideEnd.differs].
  int get differsAt => _differsAt!;

  /// Works until nothing is left, or until one connection falls. All of them
  /// are closed by then. An error of the disk is thrown.
  Future<SideEnd> run() async {
    _openMore();
    if (_open.isNotEmpty) await _allEnded.future;
    if (_error case (final error, final trace)?) {
      Error.throwWithStackTrace(error, trace);
    }
    return _end ?? SideEnd.nothingLeft;
  }

  /// Ends it. What has come is written.
  void stop() => _finish(SideEnd.stopped);

  void _finish(SideEnd end) {
    _end ??= end;
    for (final connection in _open.values) {
      connection.stop();
    }
  }

  bool get _isOver => _end != null || _error != null;

  ByteRange? _next() => nextPiece(
    _part.have,
    _underWay,
    size: _size,
    pieceBytes: _limits.pieceBytes,
  );

  void _openMore() {
    while (!_isOver && _open.length < math.max(1, _mayOpen())) {
      final piece = _next();
      if (piece == null) return;
      var hand = 0;
      while (_open.containsKey(hand)) {
        hand++;
      }
      _open[hand] = _connect();
      _work(hand, piece).ignore();
    }
  }

  /// Lets the connection [hand] load one piece after the other, [first] first.
  Future<void> _work(int hand, ByteRange first) async {
    final connection = _open[hand]!;
    ByteRange? piece = first;
    try {
      while (piece != null) {
        _underWay.add(piece);
        try {
          await _load(connection, hand, piece);
        } finally {
          _underWay.remove(piece);
        }
        _openMore();
        final isOne = _open.length > math.max(1, _mayOpen());
        piece = _isOver || isOne ? null : _next();
      }
    } on Object catch (error, trace) {
      _error ??= (error, trace);
      _finish(SideEnd.fell);
    } finally {
      await connection.leave();
      _open.remove(hand);
      if (_open.isEmpty) _allEnded.complete();
    }
  }

  Future<void> _load(Connection connection, int hand, ByteRange piece) async {
    final (:from, :to) = _withNeighbours(piece);
    var at = from;
    while (at < to) {
      final answered = await connection.ask(
        Standing.part(size: _size, inCompany: true),
        from: at,
        until: to,
      );
      if (_isOver) return;
      final film = answered.verdict;
      final isPiece =
          film is ToCompare &&
          film.ranges &&
          film.from == at &&
          film.size == _size;
      if (!isPiece) return _finish(SideEnd.fell);
      final begun = at;
      while (at < to) {
        final Uint8List? bytes;
        try {
          bytes = await connection.next();
        } on CutLine {
          return _finish(SideEnd.fell);
        }
        if (bytes == null) break;
        _received += bytes.length;
        // Some sites send more than they were asked for.
        final count = math.min(bytes.length, to - at);
        if (!await _take(hand, at, bytes, count, piece)) return;
        at += count;
      }
      if (at == begun) return _finish(SideEnd.fell);
    }
  }

  /// The [piece] with a little of what was there before on both sides of it,
  /// which is compared. It may have come from elsewhere, and nothing is written
  /// next to it before that.
  ByteRange _withNeighbours(ByteRange piece) {
    var (:from, :to) = piece;
    for (final old in _before.all) {
      if (old.to == piece.from && old.to != _written) {
        from = math.max(old.from, old.to - _limits.compareBytes);
      }
      if (old.from <= piece.to && piece.to < old.to) {
        to = math.min(old.to, piece.to + _limits.compareBytes);
      }
    }
    return (from: from, to: to);
  }

  /// Takes the first [count] of [bytes], which stand from [at] on: what belongs
  /// to the [piece] is written, and the rest compared. False when something
  /// differs.
  Future<bool> _take(
    int hand,
    int at,
    Uint8List bytes,
    int count,
    ByteRange piece,
  ) async {
    final end = at + count;
    final from = math.min(end, math.max(at, piece.from));
    final to = math.max(from, math.min(end, piece.to));
    Uint8List between(int from, int to) =>
        Uint8List.sublistView(bytes, from - at, to - at);

    if (!await _isSame(at, between(at, from))) return false;
    if (from < to) {
      await _part.write(from, between(from, to), hand: hand);
      await _part.syncWhenDue();
    }
    return _isSame(to, between(to, end));
  }

  Future<bool> _isSame(int at, Uint8List bytes) async {
    final differs = await _part.firstDifference(at, bytes);
    if (differs == null) return true;
    _differsAt = math.min(_differsAt ?? differs, differs);
    _finish(SideEnd.differs);
    return false;
  }
}
