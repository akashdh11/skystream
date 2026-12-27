import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';
import 'package:sky_net/sky_net.dart'
    show DohResolver, SkyHttpConfig, dohConnectionFactory;

import '../data/proxy/named_connect.dart' show NamedConnections;

/// The waits of a check's connection, within its few seconds: a service that
/// doesn't answer, or an address that can't be reached from here, leaves time
/// for the system's own DNS.
const _waits = SkyHttpConfig(
  dohResolveGuard: Duration(milliseconds: 1500),
  socketConnectTimeout: Duration(seconds: 3),
);

/// A client for a request of the player's own whose connections go as
/// [connections] has them, and through the system's DNS. The caller closes it.
HttpClient clientOver(NamedConnections connections) =>
    HttpClient()..connectionFactory = connections.open;

DohResolver? _names;

/// Has the player's own requests, a source's check and a licence's fetch, find
/// hosts through [resolver] while its DNS over HTTPS is on, as the proxy and
/// the app's other requests do. Null leaves them to the system's DNS.
void useSourceDns(DohResolver? resolver) => _names = resolver;

/// A client for a source's check or a licence's fetch. The caller closes it.
///
/// With DNS over HTTPS off it is package:http's own, which a test can replace
/// through `runWithClient`.
http.Client sourceClient() {
  final names = _names;
  if (names == null || !names.enabled) return http.Client();
  return IOClient(
    HttpClient()..connectionFactory = dohConnectionFactory(names, _waits),
  );
}
