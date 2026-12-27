import 'dart:async';
import 'dart:io';

import 'package:meta/meta.dart';

import '../config/sky_http_config.dart';
import '../connect_try.dart';
import 'doh_blocked_exception.dart';
import 'doh_resolver.dart';

/// The type of `HttpClient.connectionFactory`: opens the socket for a request
/// to [uri]. [proxyHost] and [proxyPort] name the proxy the client chose, if
/// any.
typedef SkyConnectionFactory = Future<ConnectionTask<Socket>> Function(
  Uri uri,
  String? proxyHost,
  int? proxyPort,
);

/// A connection factory that opens each socket to the address [doh] resolves
/// for the host, for users whose system resolver is blocked.
///
/// Set it as `HttpClient.connectionFactory`. It works at the socket, not in an
/// interceptor, because a rewritten URL would break the `Host` header and the
/// TLS server name. For an `https` URL it upgrades the socket to TLS itself,
/// naming the original host, so that the server name sent in the handshake and
/// the certificate check are the host's whichever address it is reached by.
///
/// A connection goes through these steps, in order:
///
/// 1. If the host is an IP address or a name of the home network (`localhost`,
///    `nas`, `nas.local`), it connects to it directly and skips the rest of the
///    steps. DoH has nothing to add, and asking would tell a public resolver what
///    somebody's own devices are called, and connect to wherever that says. Such a
///    connection does not wait for [DohResolver.ready] and never calls [doh].
/// 2. It waits for [DohResolver.ready], at most `config.dohReadyGuard`. The
///    first requests after launch can run before the DoH settings are loaded,
///    and without the wait they would go to the blocked system resolver.
/// 3. If DoH is off, it connects by host name.
/// 4. Otherwise it asks [doh] for the address, at most
///    `config.dohResolveGuard`. The guard is part of the client's connect
///    timeout, not on top of it: dio's connect timeout wraps the whole
///    `HttpClient.openUrl` call, and this function runs inside that call. So the
///    guard sits inside the connect budget and must stay below it, or dio would
///    fail the request before the fallback in step 5 could start. It is a
///    backstop behind [DohResolver.kResolveTimeout].
/// 5. If DoH has no address, because it failed, took too long or does not know
///    the name, it connects by host name, as without DoH.
/// 6. If the address is `0.0.0.0`, the DoH service blocks the name: that is how
///    a filtering service says it. The connection fails at once with a
///    [DohBlockedException], which is not tried again. The system resolver is
///    not asked, or the filter would be worth nothing.
/// 7. It connects to the address, and gives that half of
///    `config.socketConnectTimeout` at most. If it fails, it connects by host
///    name after all, in the time that is left: the system resolver may know an
///    address that can be reached from here, an IPv6 one for example. If that
///    connects, and for `https` its handshake succeeds as well, [doh] forgets
///    the address for a while ([DohResolver.forgetAddress]), so that the next
///    connections to the host don't pay for it again. A handshake that fails
///    there says that somebody else answers by the name, as where the
///    provider's DNS lies: the address is the right one, and stays.
///
/// Every connection, direct or not, is upgraded to TLS for an `https` URL as
/// above. Before that, it has `config.socketConnectTimeout` to connect, both
/// tries of step 7 together. The bound covers the TCP connection and, for a
/// host name, the system resolver's lookup too, which `Socket.startConnect`
/// makes inside the socket and not before it. When it runs out, the attempt is
/// cancelled and the connection fails with a `SocketException` whose message
/// says it timed out, which dio reports as a connection timeout. Every other
/// failure is whatever dart:io raises: a `SocketException` for a connection that
/// cannot be made, or an error from the TLS handshake. After two tries it is the
/// second one's, unless that was a handshake: then it is the first one's, so that
/// the address gets another try. A handshake that fails at the address is not
/// tried again by host name: there was a connection. dio reports a
/// `SocketException` as a connection error or a timeout, so the retry and
/// stale-if-error interceptors know it for an outage; a `TimeoutException` would
/// come out of dio as `unknown`, which they do not.
///
/// A connection that is cancelled starts no further try, and a socket that
/// still comes of the one that was running is closed.
///
/// The waits of steps 2 and 4 and the socket's bound can add up to more than
/// dio's connect timeout. dio then fails the request first, and the client
/// that `createSkyDio` builds closes the connection if it comes after that.
///
/// The factory ignores the proxy it is given and connects straight to the
/// site, as `dioClientProvider` did before `sky_net`, and both of the app's
/// clients install it. `createSkyDio` leaves `HttpClient.findProxy` at dart:io's
/// default, which reads the proxy environment variables. With `https_proxy`
/// set, dart:io then asks for a `CONNECT` tunnel over the TLS socket this
/// factory opened to the site itself, which likely fails. v2's client behaved
/// the same. Whether the factory should honour a proxy is an open decision,
/// the owner's to make.
SkyConnectionFactory dohConnectionFactory(
  DohResolver doh,
  SkyHttpConfig config,
) => dohConnectionFactoryOver(doh, config, Socket.startConnect);

/// [dohConnectionFactory] over [startConnect] instead of `Socket.startConnect`
/// and [secure] instead of `SecureSocket.secure`, so that a test can run the
/// waits in fake time: real sockets do not complete inside `fakeAsync`.
@visibleForTesting
SkyConnectionFactory dohConnectionFactoryOver(
  DohResolver doh,
  SkyHttpConfig config,
  Future<ConnectionTask<Socket>> Function(Object host, int port) startConnect, {
  Future<Socket> Function(Socket socket, {Object? host}) secure =
      SecureSocket.secure,
}) => (Uri uri, String? proxyHost, int? proxyPort) async {
  final host = uri.host;
  // A WebSocket's address that names no port comes from the SDK with port 0, which
  // its own client takes for the scheme's.
  final port = switch (uri.port) {
    0 when uri.isScheme('https') => HttpClient.defaultHttpsPort,
    0 => HttpClient.defaultHttpPort,
    final named => named,
  };
  final address = _isAddressOrAtHome(host)
      ? null
      : await _addressFor(doh, config, host);
  if (address == _blockedAddress) {
    throw DohBlockedException(host: host, port: port);
  }

  SocketException tooLate(Duration limit) => SocketException(
    'Connection timed out after $limit, host: $host, port: $port',
  );

  ConnectTry? running;
  var cancelled = false;
  Future<Socket> tryTo(String destination) =>
      (running = ConnectTry(startConnect(destination, port))).socket;
  void cancel() {
    cancelled = true;
    running?.giveUp();
  }

  // What the try to connect to the address ended with, when it failed.
  (Object, StackTrace)? unreached;

  Future<Socket> connect() async {
    if (address != null) {
      final half = config.socketConnectTimeout ~/ 2;
      try {
        return await tryTo(address)
            .timeout(half, onTimeout: () => throw tooLate(half));
      } catch (error, stack) {
        if (cancelled) rethrow;
        running?.giveUp();
        unreached = (error, stack);
      }
    }
    return tryTo(host);
  }

  final connected = connect().timeout(
    config.socketConnectTimeout,
    onTimeout: () {
      cancel();
      throw tooLate(config.socketConnectTimeout);
    },
  );

  // Upgrades to TLS naming the original host. Without `host:`, a socket
  // connected by address sends no server name at all.
  Future<Socket> upgraded() async {
    final socket = await connected;
    try {
      return await secure(socket, host: host);
    } catch (_) {
      if (unreached case (final error, final stack)) {
        Error.throwWithStackTrace(error, stack);
      }
      rethrow;
    }
  }

  final socket = (uri.scheme == 'https' ? upgraded() : connected).then((
    socket,
  ) {
    if (unreached != null) doh.forgetAddress(host, address!);
    return socket;
  });
  return ConnectionTask.fromSocket(socket, () {
    cancel();
    // Nothing stops a TLS handshake that has begun, so this waits for its end.
    socket.then((socket) => socket.destroy(), onError: (_) {});
  });
};

/// The address with which a filtering service blocks a name.
const String _blockedAddress = '0.0.0.0';

/// Whether [host] is an IP address, or a name that only the home network knows: one
/// without a dot, or one that ends in `.local` (RFC 6762, section 3).
bool _isAddressOrAtHome(String host) =>
    !host.contains('.') ||
    host.endsWith('.local') ||
    host.endsWith('.local.') ||
    InternetAddress.tryParse(host) != null;

/// The address [doh] resolves for [host], or null when DoH is off or has none.
///
/// DoH is an aid, so nothing it does fails the connection: an error from
/// [doh] counts as having no address.
Future<String?> _addressFor(
  DohResolver doh,
  SkyHttpConfig config,
  String host,
) async {
  try {
    await doh.ready.timeout(config.dohReadyGuard, onTimeout: () {});
    if (!doh.enabled) {
      return null;
    }
    return await doh
        .resolve(host)
        .timeout(config.dohResolveGuard, onTimeout: () => null);
  } catch (_) {
    return null;
  }
}
