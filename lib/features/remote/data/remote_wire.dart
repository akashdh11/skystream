/// What goes over the home network between a phone and the device it steers:
/// frames ([RemoteWire]), and frames that nobody else can read or make
/// ([SealedLine]).
library;

import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:pointycastle/export.dart';
import 'package:skystream/features/remote/data/pairing_exchange.dart' show hkdf;

/// The longest frame that somebody unknown may send, and the longest one on a
/// line that stands.
const int kOpeningFrame = 1024;
const int kLineFrame = 64 * 1024;

/// A connection in frames: four bytes for the length, the highest first, and
/// as many bytes. It is a plain connection and no web one, so that no web page
/// in a browser can speak to it.
final class RemoteWire {
  RemoteWire(this._socket) {
    _socket.setOption(SocketOption.tcpNoDelay, true);
    _heard = _socket.listen(
      _read,
      onError: (Object _) => _end(),
      onDone: _end,
      cancelOnError: true,
    );
    // An error of writing comes here; the reading side ends with it.
    unawaited(_socket.done.then((_) {}, onError: (Object _) => _end()));
  }

  final Socket _socket;
  late final StreamSubscription<Uint8List> _heard;

  /// The longest frame that is taken.
  int limit = kOpeningFrame;

  /// So many frames may wait to be read before the other side has to.
  static const _mostWaiting = 64;

  Uint8List _rest = Uint8List(0);
  final Queue<Uint8List> _frames = Queue();
  Completer<Uint8List?>? _asked;
  bool _isClosed = false;

  bool get isClosed => _isClosed;

  void _read(Uint8List bytes) {
    if (_isClosed) return;
    final all = _rest.isEmpty
        ? bytes
        : (BytesBuilder(copy: false)
                ..add(_rest)
                ..add(bytes))
              .takeBytes();
    var at = 0;
    while (all.length - at >= 4) {
      final length = ByteData.sublistView(all, at, at + 4).getUint32(0);
      if (length == 0 || length > limit) return close();
      if (all.length - at - 4 < length) break;
      _frames.add(Uint8List.sublistView(all, at + 4, at + 4 + length));
      at += 4 + length;
    }
    _rest = Uint8List.fromList(Uint8List.sublistView(all, at));
    _handOut();
    if (_frames.length > _mostWaiting && !_heard.isPaused) _heard.pause();
  }

  void _handOut() {
    final asked = _asked;
    if (asked == null || _frames.isEmpty) return;
    _asked = null;
    asked.complete(_frames.removeFirst());
    if (_heard.isPaused && _frames.length < _mostWaiting ~/ 2) _heard.resume();
  }

  /// The next frame; null once the connection has ended, or where none came
  /// [within] that time, which ends it. One asks at a time.
  Future<Uint8List?> next({Duration? within}) async {
    assert(_asked == null, 'one asks at a time');
    if (_frames.isNotEmpty) {
      final frame = _frames.removeFirst();
      if (_heard.isPaused && _frames.length < _mostWaiting ~/ 2) {
        _heard.resume();
      }
      return frame;
    }
    if (_isClosed) return null;
    final asked = _asked = Completer();
    final late = within == null ? null : Timer(within, close);
    final frame = await asked.future;
    late?.cancel();
    return frame;
  }

  /// Sends [frame], or nothing where the connection has ended.
  void send(List<int> frame) {
    if (_isClosed) return;
    final length = Uint8List(4)..buffer.asByteData().setUint32(0, frame.length);
    _socket
      ..add(length)
      ..add(frame);
  }

  /// Ends the connection from this side: what has come and wasn't read yet is
  /// thrown away too, so a phone that is taken off the list has done its last.
  void close() {
    _frames.clear();
    _rest = Uint8List(0);
    _end();
  }

  /// The connection is over. What the other side had sent until then can still
  /// be read.
  void _end() {
    if (_isClosed) return;
    _isClosed = true;
    unawaited(_heard.cancel());
    _asked?.complete(null);
    _asked = null;
    // What was sent last still goes out; then the socket goes.
    unawaited(
      _socket
          .flush()
          .timeout(const Duration(seconds: 1))
          .then((_) {}, onError: (Object _) {})
          .whenComplete(_socket.destroy),
    );
  }

  // The opening's own frames are JSON, in the clear.

  void sendOpen(Map<String, Object?> message) =>
      send(utf8.encode(jsonEncode(message)));

  Future<Map<String, Object?>?> nextOpen({required Duration within}) async =>
      _mapOf(await next(within: within));
}

Map<String, Object?>? _mapOf(Uint8List? bytes) {
  if (bytes == null) return null;
  try {
    return switch (jsonDecode(utf8.decode(bytes))) {
      final Map<String, Object?> map => map,
      _ => null,
    };
  } on FormatException {
    return null;
  }
}

/// A line that stands: JSON messages, sealed with AES-256-GCM.
///
/// Each direction has a key of its own, new for each connection: from the key
/// of the pairing and a random number of each side. A frame's nonce is its
/// number, which isn't sent: so a frame that was heard before, left out or
/// changed on the way doesn't open, and ends the line.
final class SealedLine {
  SealedLine({
    required this._wire,
    required Uint8List key,
    required Uint8List phoneNonce,
    required Uint8List hostNonce,
    required bool isPhone,
  }) {
    final both = hkdf(
      key,
      info: 'skystream remote line',
      length: 64,
      salt: Uint8List.fromList([...phoneNonce, ...hostNonce]),
    );
    final ofPhone = KeyParameter(Uint8List.sublistView(both, 0, 32));
    final ofHost = KeyParameter(Uint8List.sublistView(both, 32));
    _sending = isPhone ? ofPhone : ofHost;
    _hearing = isPhone ? ofHost : ofPhone;
    _wire.limit = kLineFrame;
  }

  final RemoteWire _wire;
  late final KeyParameter _sending;
  late final KeyParameter _hearing;
  int _sent = 0;
  int _heard = 0;

  bool get isClosed => _wire.isClosed;

  void send(Map<String, Object?> message) => _wire.send(
    _cipher(
      sealing: true,
      key: _sending,
      number: _sent++,
    ).process(utf8.encode(jsonEncode(message))),
  );

  /// The next message; null once the line has ended, as it does with a frame
  /// that doesn't open, and with none [within] that time.
  Future<Map<String, Object?>?> next({Duration? within}) async {
    final frame = await _wire.next(within: within);
    if (frame == null) return null;
    Map<String, Object?>? message;
    try {
      message = _mapOf(
        _cipher(sealing: false, key: _hearing, number: _heard++).process(frame),
      );
    } on Object {
      // Not ours, or changed. Which one is nobody's business.
    }
    if (message == null) close();
    return message;
  }

  void close() => _wire.close();

  static GCMBlockCipher _cipher({
    required bool sealing,
    required KeyParameter key,
    required int number,
  }) {
    final nonce = Uint8List(12);
    ByteData.sublistView(nonce)
      ..setUint32(4, number ~/ 0x100000000)
      ..setUint32(8, number % 0x100000000);
    return GCMBlockCipher(AESEngine())
      ..init(sealing, AEADParameters(key, 128, nonce, Uint8List(0)));
  }

  @override
  String toString() => 'SealedLine';
}
