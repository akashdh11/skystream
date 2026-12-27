import 'dart:async';
import 'dart:io';

import '../connect_try.dart';
import 'doh_provider.dart';

/// Opens the connections to DNS over HTTPS services, each by whichever way gets
/// there first.
///
/// A provider that blocks sites by their names often blocks the names of these
/// services too, and then DNS over HTTPS would never start where it is needed
/// most. So a built-in service is also tried at the addresses it publishes
/// (`DohProvider.addresses`).
///
/// It is a race with head starts, as RFC 8305 has it. The first address starts,
/// which asks nobody and tells the system's DNS nothing. The name starts
/// [kHeadStart] later, and so on through the other addresses, each [kHeadStart]
/// after the one before, or at once when one that is running fails. The first
/// that has a TLS connection for the service's **name** wins, and the others are
/// dropped. So a name that leads to another server loses like a dead one. The
/// way that won goes first from then on, until [forget].
///
/// Any other service has one way: its host, a name or an address.
final class DohRace {
  /// [startConnect] and [secure] are dart:io's, unless a test has its own.
  DohRace({
    this._startConnect = Socket.startConnect,
    this._secure = SecureSocket.secure,
  });

  /// How long a way runs before the next one starts beside it.
  static const Duration kHeadStart = Duration(milliseconds: 300);

  /// How long a race lasts at most: as long as a question may take
  /// (`DohClient.kTimeout`).
  static const Duration kLimit = Duration(seconds: 5);

  final Future<ConnectionTask<Socket>> Function(String host, int port)
  _startConnect;
  final Future<SecureSocket> Function(
    Socket socket, {
    String? host,
    List<String>? supportedProtocols,
  })
  _secure;

  /// The way that won last, by the service's host.
  final Map<String, String> _first = {};

  /// Forgets which ways won.
  void forget() => _first.clear();

  /// Connects to the https [service], which may pick one of [protocols] (ALPN).
  ///
  /// It fails with a [SocketException], whatever kept each way from getting
  /// there: with that of the first that failed, or one that says it timed out.
  /// Cancelled, it fails at once. No socket is left open but the one it gives.
  /// Only a TLS handshake that is running can't be stopped: its socket is closed
  /// as soon as that ends, or by the system [kLimit] after what it sent has
  /// stopped arriving.
  ConnectionTask<SecureSocket> connect(
    Uri service, {
    required List<String> protocols,
  }) {
    final host = service.host;
    final port = service.port;
    final ways = _waysTo(host);
    final running = <ConnectTry>{};
    final end = Completer<SecureSocket>();
    SocketException? failure;
    Timer? next;
    Timer? limit;

    void stop() {
      next?.cancel();
      limit?.cancel();
      for (final one in running) {
        one.giveUp();
      }
    }

    void fail(SocketException error) {
      if (end.isCompleted) return;
      stop();
      end.completeError(error);
    }

    void start() {
      next?.cancel();
      if (end.isCompleted) return;
      if (ways.isEmpty) {
        if (running.isEmpty) fail(failure!);
        return;
      }
      final way = ways.removeAt(0);
      final one = ConnectTry(Future.sync(() => _startConnect(way, port)));
      running.add(one);
      next = Timer(kHeadStart, start);
      one.socket
          .then((socket) {
            _setUp(socket);
            return _secure(socket, host: host, supportedProtocols: protocols);
          })
          .then(
            (socket) {
              running.remove(one);
              if (end.isCompleted) return socket.destroy();
              stop();
              _first[host] = way;
              end.complete(socket);
            },
            onError: (Object error) {
              running.remove(one);
              failure ??= error is SocketException
                  ? error
                  : SocketException('$error, host: $host, port: $port');
              start();
            },
          );
    }

    limit = Timer(
      kLimit,
      () => fail(
        SocketException(
          'Connection timed out after $kLimit, host: $host, port: $port',
        ),
      ),
    );
    start();
    return ConnectionTask.fromSocket(
      end.future,
      () => fail(
        SocketException(
          'Connection attempt cancelled, host: $host, port: $port',
        ),
      ),
    );
  }

  /// The ways to [host], in the order in which they start.
  List<String> _waysTo(String host) {
    final addresses = DohProvider.addressesOf(host);
    final ways = [...addresses.take(1), host, ...addresses.skip(1)];
    final first = _first[host];
    return first != null && ways.remove(first) ? [first, ...ways] : ways;
  }

  /// Sends what [socket] gets at once, as dart:io's own client does, and has the
  /// system close it when nothing of that arrives for [kLimit].
  ///
  /// A network that blocks a service often drops the first message of its TLS
  /// handshake. dart:io can't end that one, and left alone the system tries for
  /// a quarter of an hour.
  static void _setUp(Socket socket) {
    socket.setOption(SocketOption.tcpNoDelay, true);
    final seconds = kLimit.inSeconds;
    final (option, value) = Platform.isAndroid || Platform.isLinux
        ? (18, seconds * 1000) // TCP_USER_TIMEOUT
        : Platform.isWindows
        ? (5, seconds) // TCP_MAXRT
        : (0x80, seconds); // TCP_RXT_CONNDROPTIME
    try {
      socket.setRawOption(
        RawSocketOption.fromInt(RawSocketOption.levelTcp, option, value),
      );
    } on Exception {
      // Then it stays for as long as the system tries.
    }
  }
}
