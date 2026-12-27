/// A film from a server that sends no more than so many bytes for a request
/// (plan NP-05).
library;

import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'upstream.dart' show UpstreamAnswer, headerOf;

/// The part of a file that an answer says it is: from its first byte to its
/// [last], of [all] in the file.
typedef PartOfFile = ({int from, int last, int all});

final RegExp _said = RegExp(r'^bytes (\d{1,18})-(\d{1,18})/(\d{1,18})$');

/// What [response] says that it brings; null when that is no part, or one of a
/// file whose length it doesn't say.
PartOfFile? partOf(HttpClientResponse response) {
  if (response.statusCode != HttpStatus.partialContent) return null;
  final said = _said.firstMatch(
    headerOf(response, HttpHeaders.contentRangeHeader),
  );
  if (said == null) return null;
  final [from, last, all] = [for (var i = 1; i <= 3; i++) int.parse(said[i]!)];
  return from <= last && last < all ? (from: from, last: last, all: all) : null;
}

/// The film from where [first] begins up to its byte [last]: [first], which is
/// [part], and then what [ask] brings from a byte on, one after the other, over
/// the connection that the one before has left. Each time [size] bytes are asked
/// for, however many the server sends of them.
///
/// It breaks off where the server sends something else than what comes next, or
/// less of a part than it says. Its reader asks anew then, as after any line that
/// broke. When that one leaves, the part that is under way ends at once.
Stream<List<int>> inParts(
  UpstreamAnswer first,
  PartOfFile part, {
  required int last,
  required int size,
  required Future<UpstreamAnswer> Function(int from, int last) ask,
}) => _Parts(first, part, last: last, size: size, ask: ask)._film.stream;

/// No `async*`: that hears of a reader who has left only with the next bytes,
/// and a silent server sends none.
final class _Parts {
  _Parts(
    UpstreamAnswer first,
    this._whole, {
    required this.last,
    required this.size,
    required this.ask,
  }) {
    _film
      ..onListen = (() => _reads(first, _whole))
      ..onPause = (() => _body?.pause())
      ..onResume = (() => _body?.resume())
      ..onCancel = (() => _body?.cancel());
  }

  final PartOfFile _whole;
  final int last;
  final int size;
  final Future<UpstreamAnswer> Function(int from, int last) ask;

  final StreamController<List<int>> _film = StreamController(sync: true);

  /// The part that is under way. Null while the next one's answer is awaited.
  StreamSubscription<List<int>>? _body;

  void _reads(UpstreamAnswer answer, PartOfFile here) {
    var left = here.last + 1 - here.from;
    final body = _body = answer.body.listen(
      (bytes) {
        left -= bytes.length;
        _film.add(bytes);
      },
      onError: _breaksOff,
      onDone: () {
        _body = null;
        final next = here.last + 1;
        if (left != 0) {
          _breaksOff(const HttpException('The server broke a part off'));
        } else if (next > last) {
          unawaited(_film.close());
        } else {
          unawaited(_asksFor(next));
        }
      },
      cancelOnError: true,
    );
    if (_film.isPaused) body.pause();
  }

  Future<void> _asksFor(int next) async {
    final UpstreamAnswer answer;
    try {
      answer = await ask(next, min(next + size - 1, last));
    } on Object catch (error, stack) {
      return _breaksOff(error, stack);
    }
    final came = partOf(answer.response);
    final isLeft = !_film.hasListener;
    if (isLeft || came == null || came.from != next || came.all != _whole.all) {
      unawaited(answer.body.listen(null).cancel());
      return _breaksOff(const HttpException('The server sent another part'));
    }
    _reads(answer, came);
  }

  void _breaksOff(Object error, [StackTrace? stack]) {
    // Whoever has left hears nothing more.
    if (_film.hasListener) _film.addError(error, stack);
    unawaited(_film.close());
  }
}
