// A loopback origin that speaks HTTP by hand, for what dart:io's own server
// hides: how a request is spelled on the wire, an answer's exact bytes, and
// when a client ends its connection.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

/// Ends [socket]'s connection with a reset, as a process that dies may.
void resetConnection(Socket socket) {
  // SO_LINGER, on and with no time.
  final TypedData onWithNoTime = Platform.isWindows
      ? Uint16List.fromList([1, 0])
      : Int32List.fromList([1, 0]);
  try {
    socket.setRawOption(
      RawSocketOption(
        RawSocketOption.levelSocket,
        Platform.isLinux ? 13 : 0x80,
        onWithNoTime.buffer.asUint8List(),
      ),
    );
  } on OSError {
    // The other side has ended it a moment ago.
  }
  socket.destroy();
}

/// One request without a body, as it came.
final class RawRequest {
  RawRequest._(this.lines, this._socket, this.gone);

  /// The request line, then the header lines, as they were sent.
  final List<String> lines;

  final Socket _socket;

  /// Completes when the client has ended the connection this came on.
  final Future<void> gone;

  /// The address asked for, as the request line has it.
  String get target => lines.first.split(' ')[1];

  /// The header lines named [name], whatever their case.
  List<String> named(String name) => [
    for (final line in lines.skip(1))
      if (line.toLowerCase().startsWith('${name.toLowerCase()}:')) line,
  ];

  /// Sends [data] at once: a String as UTF-8, or bytes.
  void send(Object data) =>
      _socket.add(data is String ? utf8.encode(data) : data as List<int>);

  /// Sends a whole answer: [head], its lines without their ends, and [body].
  void answer(List<String> head, [String body = '']) =>
      send('${head.join('\r\n')}\r\n\r\n$body');

  /// Sends [piece] again and again, 20 ms apart, until the client has gone.
  Future<void> drip(Object piece) async {
    var going = true;
    unawaited(gone.whenComplete(() => going = false));
    while (going) {
      send(piece);
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
  }

  /// Ends the connection once everything is sent: an answer's end where it has
  /// given no length.
  void finish() => unawaited(_socket.close());

  /// Ends the connection in mid-answer: in good order, or with a [reset].
  void hangUp({bool reset = false}) =>
      reset ? resetConnection(_socket) : _socket.destroy();
}

final class RawOrigin {
  RawOrigin._(this._server);

  /// Starts an origin. [handler] answers each request, on a connection that
  /// stays open for the next one. It listens on 127.0.0.1 and any port, unless
  /// [at] and [port] say otherwise.
  static Future<RawOrigin> start(
    FutureOr<void> Function(RawRequest request) handler, {
    InternetAddress? at,
    int port = 0,
  }) async {
    final server = await ServerSocket.bind(
      at ?? InternetAddress.loopbackIPv4,
      port,
      v6Only: at?.type == InternetAddressType.IPv6,
    );
    final origin = RawOrigin._(server);
    server.listen((socket) {
      origin.connections++;
      origin._open.add(socket);
      final gone = Completer<void>();
      void end() {
        origin._open.remove(socket);
        if (!gone.isCompleted) gone.complete();
      }

      // What is written after the client has left fails there.
      socket.done.ignore();
      var text = '';
      socket.listen(
        (bytes) {
          text += latin1.decode(bytes);
          final end = text.indexOf('\r\n\r\n');
          if (end < 0) return;
          final request = RawRequest._(
            text.substring(0, end).split('\r\n'),
            socket,
            gone.future,
          );
          text = text.substring(end + 4);
          origin.seen.add(request);
          handler(request);
        },
        onDone: end,
        onError: (Object _) => end(),
      );
    });
    return origin;
  }

  final ServerSocket _server;
  final Set<Socket> _open = {};

  /// Every request, in the order they came.
  final List<RawRequest> seen = [];

  /// How many connections were made to it.
  int connections = 0;

  /// How many of them are open now.
  int get open => _open.length;

  int get port => _server.port;

  /// This origin's address for [path].
  String url(String path) => 'http://127.0.0.1:$port$path';

  Future<void> close() async {
    for (final socket in _open.toList()) {
      socket.destroy();
    }
    await _server.close();
  }
}
