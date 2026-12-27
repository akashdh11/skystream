/// Where the proxy's connections go while DNS over HTTPS is on.
library;

import 'dart:async';
import 'dart:io';

import 'package:clock/clock.dart';

import 'named_connect.dart';

/// Gives the address of a host: nothing but zeros for one that the service
/// blocks, and null when it has none to give.
typedef AddressLookup = Future<String?> Function(String host);

/// Makes the connections of a client at the addresses that a DNS service
/// gives, and never at the price of the stream. [open] is the client's
/// [HttpClient.connectionFactory].
///
/// - Without an answer within 5 s, or with one that is no address, the
///   system's DNS finds the host.
/// - An address that takes no connection, refused or silent for 3 s, gives way
///   to the system's DNS at once: it may be out of reach from here, as all of
///   IPv4 is on some networks. Where that way leads to the host, the host
///   stays with it for ten minutes. Only TCP counts: a network that cuts TLS
///   by the site's name must not get the host back. The service gives IPv4
///   alone, so IPv6 is only met on that way, as [NamedConnections] has it.
/// - A block fails at once, and nobody else is asked. Nothing connects to its
///   zeros either, which are this device on Linux and Android.
///
/// The client's own limit, 10 s, is on all of it together.
final class DohConnections {
  /// [byName] makes the connections that the system's DNS is asked for.
  /// [startConnect] and [secure] are dart:io's, but for a test.
  DohConnections(
    this._lookup, {
    NamedConnections? byName,
    StartConnect? startConnect,
    SecureConnection? secure,
  }) : _byName =
           byName ??
           NamedConnections(startConnect: startConnect, secure: secure),
       _startConnect = startConnect ?? Socket.startConnect,
       _secure = secure ?? NamedConnections.tls;

  static const Duration _lookupTime = Duration(seconds: 5);
  static const Duration _connectTime = Duration(seconds: 3);
  static const Duration _restTime = Duration(minutes: 10);
  static const int _maxResting = 512;

  /// The endings of the names that only this device or its network knows.
  static const List<String> _near = [
    '.localhost', '.local', '.lan', '.home.arpa', '.internal', //
  ];

  final AddressLookup _lookup;
  final NamedConnections _byName;
  final StartConnect _startConnect;
  final SecureConnection _secure;

  /// The hosts that are left to the system's DNS, and until when.
  final Map<String, DateTime> _resting = {};

  /// Starts the connection for a request to [uri]. To a proxy that the
  /// environment names it only connects: the client makes the tunnel through
  /// it, and the TLS, by itself.
  Future<ConnectionTask<Socket>> open(
    Uri uri,
    String? proxyHost,
    int? proxyPort,
  ) async => proxyHost != null
      ? _startConnect(proxyHost, proxyPort!)
      : ConnectAttempt(_startConnect).run((attempt) => _reach(uri, attempt));

  Future<Socket> _reach(Uri uri, ConnectAttempt attempt) async {
    final host = uri.host;
    final lower = host.toLowerCase();
    final name = lower.endsWith('.')
        ? lower.substring(0, lower.length - 1)
        : lower;
    final address = _isAskedFor(host, name) ? await _addressOf(name) : null;
    if (address != null) {
      if (address.rawAddress.every((byte) => byte == 0)) {
        throw const SocketException('The DNS service blocks this host');
      }
      final socket = await attempt.connects(address, uri.port, _connectTime);
      if (socket != null) {
        return uri.isScheme('https') ? _secure(socket, host) : socket;
      }
    }
    try {
      final socket = await _byName.reach(uri, attempt);
      if (address != null) _rest(name);
      return socket;
    } on Object {
      if (!attempt.isOver) _resting.remove(name);
      rethrow;
    }
  }

  /// Whether the service is asked for [host], which is [name] when it is one.
  bool _isAskedFor(String host, String name) =>
      InternetAddress.tryParse(host) == null &&
      name.contains('.') &&
      !_near.any(name.endsWith) &&
      !(_resting[name]?.isAfter(clock.now()) ?? false);

  /// What the service says of [name], if it says it in time and in numbers.
  Future<InternetAddress?> _addressOf(String name) async {
    try {
      final answer = await _lookup(name).timeout(_lookupTime);
      return answer == null ? null : InternetAddress.tryParse(answer);
    } on Object {
      return null;
    }
  }

  void _rest(String name) {
    _resting.remove(name);
    if (_resting.length >= _maxResting) _resting.remove(_resting.keys.first);
    _resting[name] = clock.now().add(_restTime);
  }
}
