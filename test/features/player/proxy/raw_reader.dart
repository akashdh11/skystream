// A reader that speaks HTTP by hand, the other end of raw_origin.dart: for an
// answer's exact lines, how it ends, and a reader who leaves.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'raw_origin.dart' show resetConnection;

final class RawReader {
  RawReader._(this._socket) {
    // What is written after the other end has left fails there.
    _socket.done.ignore();
    _socket.listen(
      (bytes) {
        _text += latin1.decode(bytes);
        _wake();
      },
      onDone: _end,
      onError: (Object _) => _end(),
    );
  }

  static Future<RawReader> connect(int port) async =>
      RawReader._(await Socket.connect(InternetAddress.loopbackIPv4, port));

  final Socket _socket;
  String _text = '';
  bool _ended = false;
  Completer<void> _news = Completer();

  void _wake() {
    final waiting = _news;
    _news = Completer();
    waiting.complete();
  }

  void _end() {
    _ended = true;
    _wake();
  }

  /// Sends a request's head: [lines], without their ends.
  void send(List<String> lines) =>
      _socket.add(latin1.encode('${lines.join('\r\n')}\r\n\r\n'));

  /// Waits for [end], and takes what has come up to it, one letter a byte.
  Future<String> read(String end) async {
    while (!_text.contains(end)) {
      if (_ended) throw StateError('The connection ended first');
      await _news.future;
    }
    final at = _text.indexOf(end) + end.length;
    final taken = _text.substring(0, at);
    _text = _text.substring(at);
    return taken;
  }

  /// The next answer's head, its lines without their ends.
  Future<List<String>> head() async =>
      (await read('\r\n\r\n')).trimRight().split('\r\n');

  /// What comes until the other end closes the connection.
  Future<String> rest() async {
    while (!_ended) {
      await _news.future;
    }
    return _text;
  }

  /// Leaves: in good order, or with a [reset], as a process that dies may.
  void leave({bool reset = false}) =>
      reset ? resetConnection(_socket) : _socket.destroy();
}
