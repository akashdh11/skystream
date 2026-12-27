import 'dart:async';
import 'dart:io';

import 'package:clock/clock.dart';
import 'package:dio/dio.dart' show CancelToken, RedirectRecord, RequestOptions;
import 'package:dio_http2_adapter/dio_http2_adapter.dart';
import 'package:http2/http2.dart';

import 'doh_race.dart';

/// The HTTP/2 connections to DNS over HTTPS services, one for each.
///
/// dio's own manager dials by name only, keeps a connection that has fallen
/// silent, and has an idle timer that stands still while the device sleeps. This
/// one
///
/// * connects through a [DohRace], once for all questions that wait for it;
/// * closes a connection after [idle] without a question, and uses none again
///   that was idle for longer by the clock, whatever its timer says;
/// * asks a connection for a sign of life (an HTTP/2 ping) when questions wait
///   and nothing has come for [silence], and breaks it off when nothing comes
///   for as long again. A service may take its time to look a name up, and is
///   still there;
/// * lets go of what a question holds soon after that ends, however it ends;
/// * opens a new connection beside one that takes no more questions, and lets
///   those that are on that one finish;
/// * remembers which services speak no HTTP/2, until [forget]. For those, for
///   an address without TLS or with a user name in it, and for whoever has a
///   proxy in the environment it says so with a [DioH2NotSupportedException],
///   and HTTP/1.1 takes over.
final class DohConnections implements ConnectionManager {
  /// Connections opened through [race].
  DohConnections(
    this._race, {
    this.idle = const Duration(seconds: 3),
    this.silence = const Duration(seconds: 1),
  });

  final DohRace _race;

  /// How long a connection stays open without a question.
  final Duration idle;

  /// How long nothing may come while questions wait, before the connection has
  /// to show that it is alive, and how long it has for that. It is also how long
  /// what was on its way to a question may still come after that was given up.
  final Duration silence;

  /// The connection that the next question to each service goes over.
  final Map<String, _Line> _lines = {};

  /// Every connection that isn't closed.
  final Set<_Line> _open = {};
  final Map<String, Future<_Line>> _connecting = {};
  final Map<String, ConnectionTask<SecureSocket>> _races = {};
  final Set<String> _withoutHttp2 = {};
  bool _closed = false;

  @override
  int get cachedConnectionsCount => _open.length;

  @override
  Future<ClientTransportConnection> getConnection(
    RequestOptions options,
    List<RedirectRecord> redirects,
  ) async {
    if (_closed) throw const SocketException('The client is closed');
    final uri = redirects.isEmpty
        ? options.uri
        : Http2Adapter.resolveRedirectUri(options.uri, redirects.last.location);
    final service = '${uri.scheme}://${uri.host}:${uri.port}';
    if (!uri.isScheme('https') ||
        // dart:io makes a header of it, and dio's adapter doesn't.
        uri.userInfo.isNotEmpty ||
        _withoutHttp2.contains(service) ||
        HttpClient.findProxyFromEnvironment(uri) != 'DIRECT') {
      throw DioH2NotSupportedException(uri, null);
    }
    if (_lines[service] case final line? when !line.isGood) {
      _lines.remove(service);
      if (line.rests) line.end();
    }
    final line =
        _lines[service] ??
        await (_connecting[service] ??= _connect(uri, service));
    return _Asking(line, options.cancelToken);
  }

  Future<_Line> _connect(Uri uri, String service) async {
    final race = _races[service] = _race.connect(
      uri,
      protocols: const ['h2', 'http/1.1'],
    );
    try {
      final socket = await race.socket;
      if (socket.selectedProtocol != 'h2') {
        socket.destroy();
        _withoutHttp2.add(service);
        throw DioH2NotSupportedException(uri, socket.selectedProtocol);
      }
      final line = _lines[service] = _Line(
        socket,
        idle: idle,
        silence: silence,
        onEnd: (line) {
          _open.remove(line);
          if (identical(_lines[service], line)) _lines.remove(service);
        },
      );
      _open.add(line);
      return line;
    } finally {
      // Another race may be on for it by now, if everything was forgotten.
      if (identical(_races[service], race)) {
        _races.remove(service);
        unawaited(_connecting.remove(service));
      }
    }
  }

  @override
  void removeConnection(ClientTransportConnection transport) {
    if (transport case _Asking(:final line)) line.end();
  }

  /// Ends every connection and every race, and forgets who speaks what. The
  /// questions that wait for them fail.
  void forget() {
    _withoutHttp2.clear();
    final races = _races.values.toList();
    _races.clear();
    _connecting.clear();
    for (final race in races) {
      race.cancel();
    }
    for (final line in _open.toList()) {
      line.end();
    }
  }

  @override
  void close({bool force = false}) {
    _closed = true;
    forget();
  }
}

/// One connection, from its TLS handshake to its end.
final class _Line {
  _Line(
    this._socket, {
    required this._idle,
    required this._silence,
    required this._onEnd,
  }) : transport = ClientTransportConnection.viaSocket(_socket) {
    transport.onActiveStateChanged = _changed;
    _frames = transport.onFrameReceived.listen((_) => _heard());
    _rest();
  }

  final ClientTransportConnection transport;
  final SecureSocket _socket;
  final Duration _idle;
  final Duration _silence;
  final void Function(_Line line) _onEnd;
  late final StreamSubscription<void> _frames;

  /// While questions wait: runs until the connection has to show that it lives,
  /// and then until it is broken off. Else: until it is closed.
  Timer? _timer;

  /// Since when it has had no question, or null while it has one.
  DateTime? _restsSince;

  /// Whether nothing has come since questions began to wait.
  bool _unheard = false;

  bool _ended = false;

  /// Whether no question is on it.
  bool get rests => _restsSince != null;

  /// Whether it can take a question.
  bool get isGood {
    final since = _restsSince;
    return !_ended &&
        transport.isOpen &&
        (since == null || clock.now().difference(since) <= _idle);
  }

  void _changed(bool active) {
    if (_ended) return;
    if (!active) return _rest();
    _restsSince = null;
    _unheard = true;
    _listen();
  }

  void _heard() {
    _unheard = false;
    if (_restsSince == null) _listen();
  }

  void _listen() {
    _timer?.cancel();
    _timer = Timer(_silence, () {
      transport.ping().ignore();
      _timer = Timer(_silence, end);
    });
  }

  void _rest() {
    // Whoever asked has given up: nothing came at all.
    if (_unheard || !transport.isOpen) return end();
    _restsSince = clock.now();
    _timer?.cancel();
    _timer = Timer(_idle, _finish);
  }

  /// Says goodbye and closes it.
  Future<void> _finish() async {
    if (!_leave()) return;
    try {
      await transport.finish().timeout(const Duration(seconds: 1));
    } catch (_) {
      // Nobody there to say goodbye to.
    }
    _socket.destroy();
  }

  /// Breaks it off. The questions that wait for it fail at once.
  void end() {
    if (!_leave()) return;
    transport.terminate().ignore();
    _socket.destroy();
  }

  bool _leave() {
    if (_ended) return false;
    _ended = true;
    _timer?.cancel();
    unawaited(_frames.cancel());
    _onEnd(this);
    return true;
  }
}

/// A connection as one question sees it, which takes everything it holds there
/// along when it ends.
///
/// http2 tells the service that nobody listens to a stream any more, and then
/// keeps the stream. With one of those the connection would never rest: see
/// [_AskingStream].
final class _Asking implements ClientTransportConnection {
  _Asking(this.line, this._cancel);

  final _Line line;
  final CancelToken? _cancel;

  @override
  ClientTransportStream makeRequest(
    List<Header> headers, {
    bool endStream = false,
  }) {
    if (!isOpen) throw StateError('The connection takes no more questions');
    return _AskingStream(
      line.transport.makeRequest(headers, endStream: endStream),
      // dio's adapter doesn't look at it before the answer begins.
      _cancel?.whenCancel,
      line._silence,
    );
  }

  @override
  bool get isOpen => line.transport.isOpen;

  @override
  Future<void> ping() => line.transport.ping();

  @override
  set onActiveStateChanged(ActiveStateHandler callback) =>
      throw UnsupportedError('The connection listens to that itself');

  @override
  Future<void> get onInitialPeerSettingsReceived =>
      line.transport.onInitialPeerSettingsReceived;

  @override
  Stream<int> get onPingReceived => line.transport.onPingReceived;

  @override
  Stream<void> get onFrameReceived => line.transport.onFrameReceived;

  @override
  Future<void> finish() => line.transport.finish();

  @override
  Future<void> terminate([int? errorCode]) =>
      line.transport.terminate(errorCode);
}

/// A stream that ends once nobody listens to it any more, or once its question
/// is given up.
///
/// The service hears that at once, and http2 forgets the stream only after
/// [_grace]. Frames may be on their way to it still, and one for a stream that
/// http2 doesn't know costs everybody the connection: http2 takes the head of an
/// answer for a fault of the service's, and answers an empty last frame with
/// something that the service takes for a fault of ours.
final class _AskingStream extends ClientTransportStream {
  _AskingStream(this._stream, Future<void>? givenUp, this._grace) {
    unawaited(givenUp?.then((_) => _leave()));
  }

  final ClientTransportStream _stream;
  final Duration _grace;

  StreamSubscription<StreamMessage>? _listening;
  bool _over = false;

  late final StreamController<StreamMessage> _messages = StreamController(
    onListen: _listen,
    onCancel: _leave,
  );

  @override
  int get id => _stream.id;

  @override
  Stream<StreamMessage> get incomingMessages => _messages.stream;

  void _listen() {
    if (_over) return;
    _listening = _stream.incomingMessages.listen(
      _messages.add,
      onError: _messages.addError,
      onDone: () {
        _over = true;
        unawaited(_messages.close());
      },
    );
  }

  void _leave() {
    if (_over) return;
    _over = true;
    // http2 tells the service.
    unawaited(_listening?.cancel());
    unawaited(_messages.close());
    Timer(_grace, _stream.terminate);
  }

  @override
  StreamSink<StreamMessage> get outgoingMessages => _stream.outgoingMessages;

  @override
  Stream<TransportStreamPush> get peerPushes => _stream.peerPushes;

  @override
  set onTerminated(void Function(int?) value) => _stream.onTerminated = value;

  @override
  void terminate() => _stream.terminate();
}
