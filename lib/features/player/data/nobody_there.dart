import 'dart:io'
    show
        HttpClient,
        InternetAddress,
        InternetAddressType,
        Socket,
        SocketException;

import 'package:flutter_riverpod/flutter_riverpod.dart';

/// How long a server may take for a connection: the system sends its first ask
/// again after one second and after three, so this is the third.
const Duration _kConnects = Duration(seconds: 5);

/// Whether nobody takes a connection at a server's address. No request is sent.
typedef NobodyThere = Future<bool> Function(Uri server);

/// A provider, so a test can answer for the server.
final nobodyThereProvider = Provider<NobodyThere>((ref) => isNobodyThere);

/// Whether there is no such name, nobody listens at [server], or none of its
/// addresses answers.
///
/// Never of a server in the device's own network: another one's answer says
/// nothing of that, and one that sleeps may only have to wake. Nor where requests
/// go by way of a proxy ([proxyOf]), which alone knows the way there, or where it
/// isn't known what was wrong.
Future<bool> isNobodyThere(
  Uri server, {
  Future<List<InternetAddress>> Function(String host) lookup =
      InternetAddress.lookup,
  Future<Socket> Function(Object? host, int port, {Duration? timeout}) connect =
      Socket.connect,
  String Function(Uri server) proxyOf = HttpClient.findProxyFromEnvironment,
}) async {
  if (!server.isScheme('http') && !server.isScheme('https')) return false;
  if (proxyOf(server) != 'DIRECT') return false;
  final host = server.host;
  final given = InternetAddress.tryParse(host);
  if (host.isEmpty || given == null && _isNearName(host)) return false;
  try {
    final List<InternetAddress> addresses;
    try {
      addresses = given == null
          ? await lookup(host).timeout(_kConnects)
          : [given];
    } on SocketException {
      return true;
    }
    if (addresses.any(_isNear)) return false;
    final socket = await connect(
      given ?? host,
      server.port,
      timeout: _kConnects,
    );
    socket.destroy();
    return false;
  } on SocketException {
    return true;
  } on Object {
    return false;
  }
}

/// Whether only the device or its own network knows this name.
bool _isNearName(String host) {
  final name = host.toLowerCase();
  return !name.contains('.') ||
      const [
        '.localhost', '.local', '.lan', '.home.arpa', '.internal', //
      ].any(name.endsWith);
}

/// Whether [address] is the device's own, or one of its own network.
bool _isNear(InternetAddress address) {
  if (address.isLoopback || address.isLinkLocal) return true;
  final bytes = address.rawAddress;
  return switch (address.type) {
    InternetAddressType.IPv4 => switch ((bytes[0], bytes[1])) {
      (10, _) || (192, 168) => true,
      (172, final second) => second >= 16 && second < 32,
      (100, final second) => second >= 64 && second < 128,
      _ => false,
    },
    _ => bytes[0] & 0xfe == 0xfc,
  };
}
