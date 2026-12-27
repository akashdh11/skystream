import 'dart:async' show TimeoutException, unawaited;
import 'dart:io';

import 'config/sky_http_config.dart';
import 'doh/doh_resolver.dart';
import 'sky_http_client.dart';

/// A connection that stays open, over which a server and the app write to each
/// other: a watch party's. [address] is `ws` or `wss`.
///
/// It reaches the server as every request of the app does, by the same DNS
/// settings ([doh]). The protocol's own pings keep it up, one each [heartbeat],
/// and end it when none is answered. Whoever closes it sets its `pingInterval` to
/// null before: the SDK's timer runs on for two of them else.
///
/// It goes to [address] alone: a server that sends it elsewhere has refused, for
/// the person was told of no other.
///
/// It fails with [LiveSocketRefused] when it doesn't come about, whatever the
/// reason, and says no address: that one can name what is private.
Future<WebSocket> openLiveSocket(
  Uri address, {
  Map<String, String> headers = const {},
  DohResolver? doh,
  SkyHttpConfig config = const SkyHttpConfig(),
  Duration heartbeat = const Duration(seconds: 25),
  Duration timeout = const Duration(seconds: 10),
}) async {
  final client = skyHttpClient(config, doh: doh)..connectionTimeout = timeout;
  Future<WebSocket>? opening;
  try {
    // It fails at once, and not later, for an address of another kind.
    opening = WebSocket.connect(
      '$address',
      headers: headers,
      customClient: _Straight(client),
      // What goes over it is sealed, which nothing makes shorter; and a few bytes
      // that unpack to many would fill the memory.
      compression: CompressionOptions.compressionOff,
    );
    final socket = await opening.timeout(timeout);
    // The socket is the client's no more: this closes what else it holds.
    client.close();
    return socket..pingInterval = heartbeat;
  } on Object catch (error) {
    client.close(force: true);
    // One that comes too late all the same has nobody left.
    if (error is TimeoutException) {
      unawaited(
        opening?.then<void>(
          (late) => late.close().ignore(),
          onError: (Object _) {},
        ),
      );
    }
    throw LiveSocketRefused(
      error is WebSocketException ? error.httpStatusCode : null,
    );
  }
}

/// The client as a socket is opened with it, which is this one method: by itself it
/// would follow an answer that names another address.
final class _Straight implements HttpClient {
  const _Straight(this._client);

  final HttpClient _client;

  @override
  Future<HttpClientRequest> openUrl(String method, Uri url) async =>
      (await _client.openUrl(method, url))..followRedirects = false;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Why an [openLiveSocket] didn't come about.
final class LiveSocketRefused implements Exception {
  const LiveSocketRefused([this.status]);

  /// What the server answered instead, or null when it wasn't reached.
  final int? status;

  @override
  String toString() => 'LiveSocketRefused(${status ?? 'not reached'})';
}
