import 'dart:async';
import 'dart:collection';
import 'dart:typed_data';

import 'package:clock/clock.dart';
import 'package:meta/meta.dart';

import '../limits.dart';

/// The line was cut: it broke, fell silent, or was as good as silent; or
/// whoever read here has stopped.
final class CutLine implements Exception {
  const CutLine();

  @override
  String toString() => 'CutLine';
}

/// The bytes of an answer, one piece at a time.
///
/// Nothing is read ahead: while nobody asks for the [next] piece, the site
/// waits. So a slow disk holds up the line and fills no memory, and the time
/// that it takes is none of the site's.
final class FilmBody {
  /// The body in [bytes]. The site [hasLength] when it has said how long the
  /// body is, and it [saysItsEnd] also when it marks the end in another way.
  FilmBody(
    Stream<List<int>> bytes, {
    required this._limits,
    this._hasLength = false,
    bool saysItsEnd = false,
  }) : _bytes = StreamIterator(bytes),
       _saysItsEnd = _hasLength || saysItsEnd;

  final StreamIterator<List<int>> _bytes;
  final EngineLimits _limits;
  final bool _hasLength;

  /// What was looked at already, and comes first.
  final Queue<Uint8List> _seen = Queue();

  /// How many bytes are still to come, when the site has said it.
  int? _left;
  bool _saysItsEnd;
  bool _isClosed = false;

  /// How long the site was waited for since it last brought enough, and how
  /// much came in that time.
  Duration _waited = Duration.zero;
  int _brought = 0;

  /// Whether an end of these bytes is the end that the site has named. If not,
  /// a cut looks the same, and only asking for the end once more tells.
  bool get isEndSure => _saysItsEnd;

  /// The next bytes, or null when all have come that the site had promised.
  ///
  /// Throws a [CutLine] when the line ends before that, brings nothing for as
  /// long as the limits allow, or too little for longer.
  Future<Uint8List?> next() async {
    final left = _left;
    if (left == 0) {
      await _end();
      return null;
    }
    if (_isClosed) throw const CutLine();
    final piece = _seen.isEmpty ? await _read() : _seen.removeFirst();
    if (left == null) return piece;
    if (piece == null) throw const CutLine();
    final wanted = piece.length <= left
        ? piece
        : Uint8List.sublistView(piece, 0, left);
    _left = left - wanted.length;
    return wanted;
  }

  /// The first [most] bytes, or all when there are fewer. They come again with
  /// [next].
  @internal
  Future<Uint8List> lookAt(int most) async {
    final seen = BytesBuilder(copy: false);
    while (seen.length < most) {
      final piece = await _read();
      if (piece == null) break;
      seen.add(piece);
      _seen.add(piece);
    }
    final all = seen.takeBytes();
    return all.length <= most ? all : Uint8List.sublistView(all, 0, most);
  }

  /// What [lookAt] has seen, also when it failed: enough of an answer whose
  /// rest doesn't matter.
  @internal
  List<int> get seen => [for (final piece in _seen) ...piece];

  /// From here on the body has exactly [bytes] bytes.
  @internal
  void promise(int bytes) {
    _left = bytes;
    _saysItsEnd = true;
  }

  /// Hangs up. A [next] that still waits throws a [CutLine].
  Future<void> close() async {
    if (_isClosed) return;
    _isClosed = true;
    try {
      await _bytes.cancel();
    } on Object {
      // It is gone, one way or the other.
    }
  }

  /// Ends a body that has brought all it had promised.
  ///
  /// The next request can take over the line, but only of a body that was read
  /// to its very end. With a length that end comes at once.
  Future<void> _end() async {
    if (_isClosed) return;
    try {
      if (_hasLength && _seen.isEmpty && await _read() == null) return;
    } on CutLine {
      return;
    }
    // What still comes was never promised, and is none of the film.
    unawaited(close());
  }

  Future<Uint8List?> _read() async {
    if (_isClosed) throw const CutLine();
    final watch = clock.stopwatch()..start();
    final bool isMore;
    try {
      isMore = await _bytes.moveNext().timeout(_limits.quietMost);
    } on Object {
      // What dart:io says of it names the address.
      unawaited(close());
      throw const CutLine();
    }
    if (_isClosed) throw const CutLine();
    if (!isMore) return null;
    final piece = _bytes.current;
    _waited += watch.elapsed;
    _brought += piece.length;
    if (_waited >= _limits.slowWithin) {
      if (_brought < _limits.slowBytes) {
        unawaited(close());
        throw const CutLine();
      }
      _waited = Duration.zero;
      _brought = 0;
    }
    return piece is Uint8List ? piece : Uint8List.fromList(piece);
  }

  @override
  String toString() => 'FilmBody';
}
