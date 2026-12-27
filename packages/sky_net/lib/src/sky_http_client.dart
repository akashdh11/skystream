import 'dart:io';

import 'config/sky_http_config.dart';
import 'doh/doh_connection_factory.dart';
import 'doh/doh_resolver.dart';
import 'guarded_http_client.dart';

/// A client as [config] says, which lets go of connections that come too late
/// (see [guardedHttpClient]). With [doh] it reaches a host by the address that
/// one finds, as [dohConnectionFactory] does it.
///
/// `createSkyDio` is built on it. It is also for whoever reads an answer that is
/// too long to pass through dio, and follows its redirects alone.
HttpClient skyHttpClient(SkyHttpConfig config, {DohResolver? doh}) {
  final client = HttpClient()
    ..idleTimeout = config.idleTimeout
    ..maxConnectionsPerHost = config.maxConnectionsPerHost
    ..autoUncompress = config.gzip;
  if (doh != null) client.connectionFactory = dohConnectionFactory(doh, config);
  return guardedHttpClient(client);
}
