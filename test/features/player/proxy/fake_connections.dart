// A network of the test's: connections that are made, refused or stay silent as
// it says. Nothing leaves the Mac, and nothing here waits.
import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

/// A connection that was made. [secured] is the name that TLS was made for.
final class Made extends Stream<Uint8List> implements Socket {
  Made(this.to, this.remoteAddress);

  final String to;
  String? secured;
  bool destroyed = false;
  final StreamController<Uint8List> _said = StreamController();

  /// Something comes over it.
  void says() => _said.add(Uint8List(1));

  @override
  final InternetAddress remoteAddress;

  @override
  StreamSubscription<Uint8List> listen(
    void Function(Uint8List event)? onData, {
    Function? onError,
    void Function()? onDone,
    bool? cancelOnError,
  }) => _said.stream.listen(
    onData,
    onError: onError,
    onDone: onDone,
    cancelOnError: cancelOnError,
  );

  @override
  void destroy() => destroyed = true;

  @override
  Object? noSuchMethod(Invocation invocation) =>
      throw UnsupportedError('${invocation.memberName}');
}

/// One start of a connection.
final class Try {
  Try(this.to, this._from) {
    // It may end before anyone looks.
    _socket.future.ignore();
  }

  final String to;
  final InternetAddress _from;
  final Completer<Socket> _socket = Completer();
  bool cancelled = false;
  Made? made;

  void connects() => _socket.complete(made = Made(to, _from));

  void refuses() =>
      _socket.completeError(const SocketException('Connection refused'));
}

final class FakeNet {
  /// Every connection that was started, in order.
  final List<Try> tries = [];

  /// What becomes of a connection by itself, by the host or the address it goes
  /// to; one that isn't there stays silent.
  final Map<String, bool> reachable = {};

  /// The names that lead to an IPv6 address.
  final Set<String> overIPv6 = {};

  /// The names whose TLS fails.
  final Set<String> badTls = {};

  /// How long TLS takes by where the connection goes, null for ever. It takes no
  /// time where nothing is said.
  final Map<String, Duration?> handshakes = {};

  /// Whether a connection comes in the very moment in which it is cancelled.
  bool comesLate = false;

  Future<ConnectionTask<Socket>> startConnect(Object host, int port) async {
    final to = host is InternetAddress ? host.address : '$host';
    final one = Try(
      '$to:$port',
      InternetAddress.tryParse(to) ??
          InternetAddress(overIPv6.contains(to) ? '2001:db8::1' : '192.0.2.1'),
    );
    tries.add(one);
    switch (reachable[to]) {
      case true:
        one.connects();
      case false:
        one.refuses();
      case null:
    }
    return ConnectionTask.fromSocket(one._socket.future, () {
      one.cancelled = true;
      if (one._socket.isCompleted) return;
      comesLate ? one.connects() : one.refuses();
    });
  }

  Future<Socket> secure(Socket socket, String host) async {
    final made = socket as Made;
    made.secured = host;
    if (handshakes.containsKey(made.to)) {
      final time = handshakes[made.to];
      await (time == null
          ? Completer<void>().future
          : Future<void>.delayed(time));
    }
    if (badTls.contains(host)) {
      throw const HandshakeException('Handshake error in client');
    }
    return socket;
  }

  /// The addresses that connections were started to since the last look.
  List<String> started() {
    final now = [for (final one in tries) one.to];
    tries.clear();
    return now;
  }
}
