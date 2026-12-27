/// The proxy's connections to hosts by their names, and what it does where IPv6
/// is there and says nothing (plan NP-05).
library;

import 'dart:async';
import 'dart:convert' show Encoding;
import 'dart:io';
import 'dart:typed_data';

import 'package:clock/clock.dart';

/// Starts a connection to a host, by name or by address.
typedef StartConnect = Future<ConnectionTask<Socket>> Function(
  Object host,
  int port,
);

/// Makes a connection one with TLS, for the host of that name.
typedef SecureConnection = Future<Socket> Function(Socket socket, String host);

/// Gives the IPv4 addresses that the system knows for a host.
typedef IPv4Lookup = Future<List<InternetAddress>> Function(String host);

/// How long a connection over IPv6 may say nothing, and what comes of it.
final class SilenceRules {
  const SilenceRules({
    this.handshake = const Duration(seconds: 5),
    this.answer = const Duration(seconds: 7),
    this.holds = const Duration(minutes: 10),
  });

  /// How long TLS may take to begin with until IPv4 is tried beside it.
  final Duration handshake;

  /// How long an answer without TLS may take until the next connection to its
  /// host goes over IPv4. Apple's engine asks once more after 8 s, and that is to
  /// go there.
  final Duration answer;

  /// For how long the host gets IPv4 first.
  final Duration holds;
}

/// Makes the connections of a client to hosts by their names, as dart:io does by
/// itself. [open] is the client's [HttpClient.connectionFactory].
///
/// dart:io tries a host's addresses until one takes the connection. On some
/// networks IPv6 does that and then nothing comes, as big packets get lost on
/// the way. So where a connection over IPv6 has said nothing for a while, one is
/// made over IPv4:
///
/// - With TLS that is while the first one still shakes hands: whichever is
///   through first is taken, so a server that is only slow isn't lost.
/// - Without it the silence is that of an answer, and a client can't have two. So
///   the first connection goes on, for as long as its client wants it, and the
///   next one goes over IPv4. A host that has spoken over IPv6 before may only be
///   slow this time: it has to be silent twice.
///
/// The host gets IPv4 first from then on, for [SilenceRules.holds], however slow
/// it is there; and IPv6 again where IPv4 takes no connection. Without an IPv4
/// address that takes one everything stays as it was.
///
/// All of that belongs to the network one is in, and nobody says here when it is
/// another one. That costs little: a host that was silent has IPv4 too, or gets
/// IPv6 back after three seconds. [forget] is for another DNS.
final class NamedConnections {
  /// [startConnect], [secure] and [lookup] are dart:io's, but for a test.
  NamedConnections({
    StartConnect? startConnect,
    SecureConnection? secure,
    IPv4Lookup? lookup,
    this.rules = const SilenceRules(),
  }) : _startConnect = startConnect ?? Socket.startConnect,
       _secure = secure ?? tls,
       _lookup = lookup ?? _ofTheSystem;

  /// How long finding and reaching an IPv4 address may take, all of them
  /// together.
  static const Duration _connectTime = Duration(seconds: 3);
  static const int _most = 512;

  final StartConnect _startConnect;
  final SecureConnection _secure;
  final IPv4Lookup _lookup;
  final SilenceRules rules;

  /// The hosts whose IPv6 is silent, and until when they get IPv4 first.
  final Map<String, DateTime> _silent = {};

  /// The hosts that have spoken over IPv6 without TLS.
  final Set<String> _spoke = {};

  /// dart:io's.
  static Future<Socket> tls(Socket socket, String host) =>
      SecureSocket.secure(socket, host: host);

  static Future<List<InternetAddress>> _ofTheSystem(String host) =>
      InternetAddress.lookup(host, type: InternetAddressType.IPv4);

  /// Forgets which hosts are silent, and which have spoken.
  void forget() {
    _silent.clear();
    _spoke.clear();
  }

  /// Starts the connection for a request to [uri]. To a proxy that the
  /// environment names it only connects: the client makes the tunnel through
  /// it, and the TLS, by itself.
  Future<ConnectionTask<Socket>> open(
    Uri uri,
    String? proxyHost,
    int? proxyPort,
  ) async => proxyHost != null
      ? _startConnect(proxyHost, proxyPort!)
      : ConnectAttempt(_startConnect).run((attempt) => reach(uri, attempt));

  /// The connection for a request to [uri], made with [attempt].
  Future<Socket> reach(Uri uri, ConnectAttempt attempt) async {
    final host = uri.host;
    final name = host.toLowerCase();
    final isSecure = uri.isScheme('https');
    if (_isSilent(name)) {
      final socket = await _overIPv4(uri, attempt);
      if (socket != null) {
        try {
          return isSecure ? await _secure(socket, host) : socket;
        } on Object {
          if (!attempt.isOver) _silent.remove(name);
          rethrow;
        }
      }
      if (!attempt.isOver) _silent.remove(name);
    }
    final socket = await attempt.connect(host, uri.port);
    final hasOther =
        InternetAddress.tryParse(host) == null &&
        socket.remoteAddress.type == InternetAddressType.IPv6;
    if (!hasOther) return isSecure ? _secure(socket, host) : socket;
    return isSecure
        ? _shakesHands(socket, uri, name, attempt)
        : _listensTo(socket, name);
  }

  /// [socket], which goes over IPv6, with TLS; or one over IPv4 that is through
  /// with it before. Only that one says that the host is silent: where neither
  /// gets through it isn't for IPv6.
  Future<Socket> _shakesHands(
    Socket socket,
    Uri uri,
    String name,
    ConnectAttempt attempt,
  ) async {
    final first = _secure(socket, uri.host);
    try {
      return await first.timeout(rules.handshake);
    } on TimeoutException {
      // It goes on.
    }
    final beside = attempt.beside();
    final found = Completer<Socket>();
    void takes(Socket socket) =>
        found.isCompleted ? socket.destroy() : found.complete(socket);
    // The first one's error, when both fail.
    var hasFailed = false;
    void fails(Object _) {
      if (hasFailed && !found.isCompleted) found.complete(first);
      hasFailed = true;
    }

    Future<Socket> overIPv4() async {
      final socket = await _overIPv4(uri, beside);
      if (socket == null) throw const SocketException('No IPv4 there');
      final secured = await _secure(socket, uri.host);
      if (!found.isCompleted) isSilentNow(name);
      return secured;
    }

    unawaited(
      first.then((socket) {
        takes(socket);
        beside.giveUp();
      }, onError: fails),
    );
    unawaited(overIPv4().then(takes, onError: fails));
    return found.future;
  }

  /// [socket], which goes over IPv6 without TLS, and is listened to until
  /// something comes.
  Socket _listensTo(Socket socket, String name) => _Listened(
    socket,
    silence: Timer(rules.answer, () {
      if (!_spoke.remove(name)) isSilentNow(name);
    }),
    onHeard: () {
      if (_spoke.length >= _most) _spoke.remove(_spoke.first);
      _spoke.add(name);
    },
  );

  bool _isSilent(String name) => _silent[name]?.isAfter(clock.now()) ?? false;

  /// [host] says nothing over IPv6: it gets IPv4 first from now on.
  void isSilentNow(String host) {
    final name = host.toLowerCase();
    _silent.remove(name);
    if (_silent.length >= _most) _silent.remove(_silent.keys.first);
    _silent[name] = clock.now().add(rules.holds);
  }

  /// A connection for [uri] over IPv4. Null when its host has no such address, or
  /// none that takes a connection in time.
  Future<Socket?> _overIPv4(Uri uri, ConnectAttempt attempt) async {
    if (attempt.isOver) return null;
    final since = clock.stopwatch()..start();
    try {
      final addresses = await _lookup(uri.host).timeout(_connectTime);
      for (final (index, address) in addresses.indexed) {
        final left = _connectTime - since.elapsed;
        final socket = await attempt.connects(
          address,
          uri.port,
          left ~/ (addresses.length - index),
        );
        if (socket != null) return socket;
      }
    } on Exception {
      // It has none.
    }
    return null;
  }
}

/// A connection of which nobody knows yet whether anything comes over it.
final class _Listened extends StreamView<Uint8List> implements Socket {
  /// [silence] ends with the first that comes, which [onHeard] hears of, and as
  /// soon as our side ends the connection.
  _Listened(
    this._socket, {
    required this._silence,
    required void Function() onHeard,
  }) : super(_heard(_socket, onHeard, _silence));

  final Socket _socket;
  final Timer _silence;

  static Stream<Uint8List> _heard(
    Socket socket,
    void Function() onHeard,
    Timer silence,
  ) {
    var isHeard = false;
    return socket.map((bytes) {
      if (!isHeard) {
        isHeard = true;
        silence.cancel();
        onHeard();
      }
      return bytes;
    });
  }

  @override
  void destroy() {
    _silence.cancel();
    _socket.destroy();
  }

  @override
  Encoding get encoding => _socket.encoding;

  @override
  set encoding(Encoding value) => _socket.encoding = value;

  @override
  void add(List<int> data) => _socket.add(data);

  @override
  void addError(Object error, [StackTrace? stackTrace]) =>
      _socket.addError(error, stackTrace);

  @override
  Future<dynamic> addStream(Stream<List<int>> stream) =>
      _socket.addStream(stream);

  @override
  void write(Object? object) => _socket.write(object);

  @override
  void writeln([Object? object = '']) => _socket.writeln(object);

  @override
  void writeAll(Iterable<dynamic> objects, [String separator = '']) =>
      _socket.writeAll(objects, separator);

  @override
  void writeCharCode(int charCode) => _socket.writeCharCode(charCode);

  @override
  Future<dynamic> flush() => _socket.flush();

  @override
  Future<dynamic> close() => _socket.close();

  @override
  Future<dynamic> get done => _socket.done;

  @override
  int get port => _socket.port;

  @override
  int get remotePort => _socket.remotePort;

  @override
  InternetAddress get address => _socket.address;

  @override
  InternetAddress get remoteAddress => _socket.remoteAddress;

  @override
  bool setOption(SocketOption option, bool enabled) =>
      _socket.setOption(option, enabled);

  @override
  Uint8List getRawOption(RawSocketOption option) =>
      _socket.getRawOption(option);

  @override
  void setRawOption(RawSocketOption option) => _socket.setRawOption(option);
}

/// One connection on its way. It can be given up at any moment, and then
/// leaves no socket behind; but for one on which TLS has begun, which dart:io
/// lets nobody end. That one stays, as those of its own do, until the server
/// answers or leaves.
final class ConnectAttempt {
  ConnectAttempt(this._startConnect);

  static const _over = SocketException('The connection was given up');

  final StartConnect _startConnect;
  final Completer<Never> _givenUp = Completer()..future.ignore();
  ConnectionTask<Socket>? _task;
  ConnectAttempt? _beside;

  bool get isOver => _givenUp.isCompleted;

  /// What [reach] makes with this, for a client that may give it up.
  ConnectionTask<Socket> run(
    Future<Socket> Function(ConnectAttempt attempt) reach,
  ) {
    final socket = Future.any([
      _givenUp.future,
      reach(this).then(_keep),
      // The client looks at it a moment later, when it may have failed.
    ])..ignore();
    return ConnectionTask.fromSocket(socket, giveUp);
  }

  /// Another one for the same client. It can be given up by itself, and is with
  /// this one.
  ConnectAttempt beside() {
    final other = _beside = ConnectAttempt(_startConnect);
    if (isOver) other.giveUp();
    return other;
  }

  void giveUp() {
    if (isOver) return;
    _givenUp.completeError(_over);
    _task?.cancel();
    _beside?.giveUp();
  }

  Future<Socket> connect(Object to, int port) async {
    if (isOver) throw _over;
    final task = _task = await _startConnect(to, port);
    if (isOver) task.cancel();
    return _keep(await task.socket);
  }

  /// [connect], or null when [to] takes no connection within [time].
  Future<Socket?> connects(InternetAddress to, int port, Duration time) async {
    final socket = connect(to, port);
    try {
      return await socket.timeout(time);
    } on TimeoutException {
      // One that comes in this very moment has nobody to go to.
      socket.then((late) => late.destroy()).ignore();
      _task?.cancel();
      return null;
    } on SocketException {
      return null;
    }
  }

  /// Gives [socket] on, unless this was given up meanwhile.
  Socket _keep(Socket socket) {
    if (!isOver) return socket;
    socket.destroy();
    throw _over;
  }
}
