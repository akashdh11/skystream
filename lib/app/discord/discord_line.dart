/// What this app and Discord's say to each other on one computer (Discord's "RPC",
/// over its own socket or pipe).
///
/// A frame is what it is and how long, four bytes each with the lowest first, then
/// JSON. This app says who it is, Discord says that it is ready, and from then on
/// it takes what is watched.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io' show pid;
import 'dart:typed_data';

/// The way to Discord's app.
abstract interface class DiscordPipe {
  /// What Discord says. It is done when the pipe breaks or Discord goes. Listened
  /// to once.
  Stream<List<int>> get said;

  /// Sends [frame] as a whole. Where that fails, [said] is done.
  void send(Uint8List frame);

  /// Ends it. What was sent last still goes, as far as it goes at once.
  void close();
}

/// A line to Discord that is ready to be told what is watched.
final class DiscordLine {
  DiscordLine._(this._pipe) {
    _listening = _pipe.said.listen(
      _take,
      onError: (Object _) => _end(),
      onDone: _end,
    );
  }

  /// The line over [pipe] for the app that Discord knows as [appId], or null when
  /// what is at its other end doesn't answer as Discord does [within] that time.
  /// The pipe is closed then.
  static Future<DiscordLine?> open(
    DiscordPipe pipe,
    String appId, {
    Duration within = const Duration(seconds: 5),
  }) async {
    final line = DiscordLine._(pipe)
      .._send(_Frame.hello, {'v': 1, 'client_id': appId});
    final isReady = await line._ready.future.timeout(
      within,
      onTimeout: () => false,
    );
    if (isReady && !line._isOver) return line;
    line.close();
    return null;
  }

  /// Nothing that Discord says is anywhere near as long.
  static const int longestFrame = 64 * 1024;

  /// Its questions whether anybody is there are answered with themselves. They are
  /// short, and few: these are days of them. More would only fill the memory.
  static const int longestPing = 1024;
  static const int mostPings = 256 * 1024;

  final DiscordPipe _pipe;
  late final StreamSubscription<List<int>> _listening;
  final _ready = Completer<bool>();
  final _over = Completer<void>();
  bool _isOver = false;
  var _sent = 0;
  var _pings = 0;

  /// What came of a frame that isn't whole yet.
  var _begun = Uint8List(0);

  /// Done when Discord has gone, or has refused what it was told ([refusal]).
  /// Not after [close].
  Future<void> get over => _over.future;

  /// The number Discord gave for a refusal, or null.
  int? get refusal => _refusal;
  int? _refusal;

  /// Tells Discord what is watched ([activity], as Discord names its fields), or
  /// with null that nothing is any more.
  void show(Map<String, Object?>? activity) => _send(_Frame.message, {
    'cmd': 'SET_ACTIVITY',
    'nonce': '${++_sent}',
    'args': {'pid': pid, 'activity': ?activity},
  });

  void close() {
    if (_isOver) return;
    _isOver = true;
    unawaited(_listening.cancel());
    _pipe.close();
  }

  void _end() {
    if (_isOver) return;
    close();
    if (!_ready.isCompleted) _ready.complete(false);
    _over.complete();
  }

  void _send(int kind, Object? message) {
    if (!_isOver) _pipe.send(_frame(kind, utf8.encode(jsonEncode(message))));
  }

  /// In one piece: Discord takes what comes in one go for a whole frame.
  static Uint8List _frame(int kind, List<int> body) {
    final frame = Uint8List(_Frame.head + body.length)
      ..setAll(_Frame.head, body);
    ByteData.sublistView(frame)
      ..setUint32(0, kind, Endian.little)
      ..setUint32(4, body.length, Endian.little);
    return frame;
  }

  void _take(List<int> bytes) {
    var rest = Uint8List.fromList([..._begun, ...bytes]);
    while (!_isOver && rest.length >= _Frame.head) {
      final head = ByteData.sublistView(rest);
      final length = head.getUint32(4, Endian.little);
      if (length > longestFrame) return _end();
      final end = _Frame.head + length;
      if (rest.length < end) break;
      _read(
        head.getUint32(0, Endian.little),
        Uint8List.sublistView(rest, _Frame.head, end),
      );
      rest = Uint8List.sublistView(rest, end);
    }
    _begun = rest;
  }

  /// Nothing of it is kept or logged: Discord says there whose account it is.
  void _read(int kind, Uint8List body) {
    switch (kind) {
      case _Frame.areYouThere:
        _pings += _Frame.head + body.length;
        if (body.length > longestPing || _pings > mostPings) return _end();
        _pipe.send(_frame(_Frame.stillHere, body));
      case _Frame.goodbye:
        _refusal = switch (_json(body)) {
          {'code': final int code} => code,
          _ => null,
        };
        _end();
      case _Frame.message:
        switch (_json(body)) {
          case {'evt': 'READY'}:
            if (!_ready.isCompleted) _ready.complete(true);
          case {'evt': 'ERROR', 'data': {'code': final int code}}:
            _refusal = code;
            _end();
          case {'evt': 'ERROR'} || null:
            _end();
          // What it was told, once more.
          default:
        }
    }
  }

  static Map<String, Object?>? _json(Uint8List body) {
    try {
      return jsonDecode(utf8.decode(body)) as Map<String, Object?>?;
    } on Object {
      return null;
    }
  }
}

abstract final class _Frame {
  static const int head = 8;

  static const int hello = 0;
  static const int message = 1;
  static const int goodbye = 2;
  static const int areYouThere = 3;
  static const int stillHere = 4;
}
