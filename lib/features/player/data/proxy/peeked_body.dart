/// A body that is looked at before it goes on.
library;

import 'dart:async';
import 'dart:typed_data';

/// Reads the start of a body for as long as it takes to know what it is, and
/// then gives the whole body on, that start first.
///
/// Whoever makes one listens to [stream], or calls [cancel]: until then the
/// body waits, and its source with it.
final class PeekedBody {
  PeekedBody(Stream<List<int>> body) : _reading = body.listen(null) {
    _reading.pause();
  }

  final StreamSubscription<List<int>> _reading;
  final BytesBuilder _start = BytesBuilder(copy: false);
  bool _ended = false;

  /// How much of it was read so far.
  int get length => _start.length;

  /// What was read of it so far.
  Uint8List get start => _start.toBytes();

  /// Reads one piece more. False when there is none, and [start] is all of it.
  /// Throws the body's error, and a [TimeoutException] when nothing comes
  /// [within] that time.
  Future<bool> readOn({required Duration within}) {
    if (_ended) return Future.value(false);
    final piece = Completer<bool>();
    _reading
      ..onData((bytes) {
        _reading.pause();
        _start.add(bytes);
        piece.complete(true);
      })
      ..onError((Object error, StackTrace trace) {
        _reading.pause();
        piece.completeError(error, trace);
      })
      ..onDone(() {
        _ended = true;
        piece.complete(false);
      })
      ..resume();
    return piece.future.timeout(within);
  }

  /// The whole body. A listener that pauses or leaves does so to the source,
  /// at once.
  Stream<List<int>> get stream {
    final whole = StreamController<List<int>>(sync: true);
    whole
      ..onListen = () {
        if (_start.isNotEmpty) whole.add(_start.takeBytes());
        if (_ended) {
          unawaited(whole.close());
          return;
        }
        _reading
          ..onData(whole.add)
          ..onError(whole.addError)
          ..onDone(whole.close)
          ..resume();
      }
      ..onPause = _reading.pause
      ..onResume = _reading.resume
      ..onCancel = _reading.cancel;
    return whole.stream;
  }

  /// Lets go of a body that nobody will read.
  Future<void> cancel() => _reading.cancel();
}
