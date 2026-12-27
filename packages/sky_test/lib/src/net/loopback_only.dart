// What holds a test's sockets to the loopback interface, and keeps a shell's
// proxy off it (plan 3A, Tasks 3A-8 and 3A-10; the final fix wave, item 23):
// one guard for test/, the packages' tests and integration_test/, which
// imports nothing from test/.
import 'dart:io';

/// Plain sockets held to the loopback interface: a `Socket.connect` or a
/// `Socket.startConnect` to any other host is refused before it starts, and
/// its host is kept in [refused].
///
/// The app's clients connect through `Socket.startConnect`, sky_net's DoH
/// factory's or a test's own connection factory's, so they are held as well.
/// A `SecureSocket.connect`, a `RawSocket.connect` or a plain `HttpClient`
/// over https opens its socket beneath `IOOverrides`, unseen, as the compat
/// rig's guard notes (`test/compat/support/offline_rig.dart`). The app's
/// client is such a plain one while DoH is off: [LoopbackDirect] holds it,
/// given this guard.
///
/// Install it for a zone (`IOOverrides.runWithIOOverrides`) or for the
/// isolate (`IOOverrides.global`); the root's `holdSocketsToLoopback` does
/// the second for a test, and puts back what it found.
final class LoopbackOnly extends IOOverrides {
  final List<String> _refused = [];

  /// Each host refused so far, by its name or its address, in order.
  List<String> get refused => List.unmodifiable(_refused);

  @override
  Future<Socket> socketConnect(
    host,
    int port, {
    sourceAddress,
    int sourcePort = 0,
    Duration? timeout,
  }) {
    if (!_isLoopbackHost(host)) return Future.error(_refuse(host));
    return super.socketConnect(
      host,
      port,
      sourceAddress: sourceAddress,
      sourcePort: sourcePort,
      timeout: timeout,
    );
  }

  @override
  Future<ConnectionTask<Socket>> socketStartConnect(
    host,
    int port, {
    sourceAddress,
    int sourcePort = 0,
  }) {
    if (!_isLoopbackHost(host)) return Future.error(_refuse(host));
    return super.socketStartConnect(
      host,
      port,
      sourceAddress: sourceAddress,
      sourcePort: sourcePort,
    );
  }

  SocketException _refuse(Object? host) {
    final name = host is InternetAddress ? host.address : '$host';
    _refused.add(name);
    return SocketException('refused: $name is off the loopback interface');
  }
}

/// A proxy lookup that sends a loopback host direct, and leaves every other
/// host to dart:io's own lookup, which reads `http_proxy`, `https_proxy` and
/// `no_proxy`.
///
/// That lookup has no loopback exemption, and on macOS the app a suite runs in
/// keeps the shell's environment (3A-5's review): an exported `http_proxy`
/// would otherwise take a stand-in's request to the proxy. Installed as
/// `HttpOverrides.global`, it reaches every `HttpClient` that keeps dart:io's
/// default `findProxy`, sky_net's among them, and changes nothing else.
///
/// Given a [guard], it also refuses every other host to an `HttpClient` that
/// sets no `connectionFactory` of its own, over https as over http and through
/// a proxy as without one, and [guard] keeps the host. Such a client then
/// checks an https stand-in on the loopback by its `SecurityContext` alone,
/// without its `badCertificateCallback`.
final class LoopbackDirect extends HttpOverrides {
  /// Holds the clients it makes to the loopback for [guard]; none for null.
  LoopbackDirect([this.guard]);

  /// What keeps the hosts refused to the clients made here.
  final LoopbackOnly? guard;

  @override
  HttpClient createHttpClient(SecurityContext? context) {
    final client = super.createHttpClient(context);
    if (guard case final guard?) {
      client.connectionFactory = (url, proxyHost, proxyPort) {
        if (!_isLoopbackHost(url.host)) {
          return Future.error(guard._refuse(url.host));
        }
        if (proxyHost != null && proxyPort != null) {
          return Socket.startConnect(proxyHost, proxyPort);
        }
        return url.isScheme('https')
            ? SecureSocket.startConnect(url.host, url.port, context: context)
            : Socket.startConnect(url.host, url.port);
      };
    }
    return client;
  }

  @override
  String findProxyFromEnvironment(Uri url, Map<String, String>? environment) =>
      _isLoopbackHost(url.host)
      ? 'DIRECT'
      : super.findProxyFromEnvironment(url, environment);
}

/// Whether [host], an address or a name, is the loopback's: `localhost`, or an
/// address in 127.0.0.0/8 or ::1.
bool _isLoopbackHost(Object? host) => switch (host) {
  InternetAddress(:final isLoopback) => isLoopback,
  final String name =>
    name == 'localhost' ||
        (InternetAddress.tryParse(name)?.isLoopback ?? false),
  _ => false,
};
