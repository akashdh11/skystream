import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/source_client.dart' show clientOver;
import 'proxy/named_connect.dart';

/// How long the system has to name a server's addresses.
const Duration _kNames = Duration(seconds: 3);

/// How long the server has to answer.
const Duration _kAnswers = Duration(seconds: 5);

/// Whether a server that may have been silent over IPv6 answers over IPv4.
typedef AnswersOverIPv4 = Future<bool> Function(Uri server);

/// A provider, so a test can answer for the server.
final answersOverIPv4Provider = Provider<AnswersOverIPv4>(
  (ref) => answersOverIPv4,
);

/// Whether the host of [server] has addresses of both kinds and answers over
/// IPv4, whatever it says: it is asked for the first byte at [server], without
/// anything that the source would send and without a name. Not where requests go
/// by way of a proxy ([proxyOf]), which chooses for itself.
Future<bool> answersOverIPv4(
  Uri server, {
  Future<List<InternetAddress>> Function(String host) lookup =
      InternetAddress.lookup,
  StartConnect start = Socket.startConnect,
  String Function(Uri server) proxyOf = HttpClient.findProxyFromEnvironment,
  Duration answers = _kAnswers,
}) async {
  if (!server.isScheme('http') && !server.isScheme('https')) return false;
  final host = server.host;
  if (host.isEmpty || InternetAddress.tryParse(host) != null) return false;
  HttpClient? client;
  try {
    if (proxyOf(server) != 'DIRECT') return false;
    final found = await lookup(host).timeout(_kNames);
    final overIPv4 = [
      for (final it in found)
        if (it.type == InternetAddressType.IPv4) it,
    ];
    if (overIPv4.isEmpty || overIPv4.length == found.length) return false;
    final asks = client = clientOver(
      NamedConnections(
        // By the name it could be IPv6 again.
        startConnect: (to, port) => to is InternetAddress
            ? start(to, port)
            : throw const SocketException('It takes none over IPv4'),
        lookup: (_) async => overIPv4,
      )..isSilentNow(host),
    )..userAgent = null;
    Future<void> ask() async {
      final request = await asks.getUrl(server);
      request.headers
        ..set(HttpHeaders.rangeHeader, 'bytes=0-0')
        ..set(HttpHeaders.acceptEncodingHeader, 'identity');
      request.followRedirects = false;
      await request.close();
    }

    await ask().timeout(answers);
    return true;
  } on Object {
    return false;
  } finally {
    client?.close(force: true);
  }
}
