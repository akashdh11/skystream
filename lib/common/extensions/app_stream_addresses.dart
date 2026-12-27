import 'package:sky_extensions/sky_extensions.dart'
    show ProxyRules, StreamAddresses;
import 'package:skystream/core/services/local_proxy_service.dart'
    show LocalProxyService, ProxyOptions;

/// The local stream addresses a plugin's special ones resolve to (plan 2D-13,
/// facts §4.6), over v2's `LocalProxyService`: `MAGIC_PROXY_v1`,
/// `MAGIC_PROXY:` and `MAGIC_PROXY_v2` go through its `/proxy` route, and a
/// `magic_m3u8:` playlist is served from it.
///
/// - **The format is v2's.** Each address is the one `getProxyUrl` or
///   `serveM3u8` gives, unchanged, so `LocalProxyService.unwrap` reads it back
///   for a download and for another player: the source, its headers, and its
///   cookie rules, which are the [ProxyRules] as v2's `ProxyOptions` and the
///   clearance's cookie names beside them.
/// - **The server is started first,** and awaited, so no address carries
///   port 0, which v2's provider awaited too. The addresses asked for while it
///   starts share one start, so a stream's eight resolving at once bind one
///   port, and every one of them is read back. A server that cannot start
///   gives no address: a [StateError], for which the plugin's address is kept
///   as it gave it.
final class AppStreamAddresses implements StreamAddresses {
  /// Addresses on [proxy], the app's own unless given.
  AppStreamAddresses({LocalProxyService? proxy})
    : _proxy = proxy ?? LocalProxyService.instance;

  final LocalProxyService _proxy;

  /// The start that is under way, which every address asked for meanwhile
  /// waits for.
  Future<void>? _starting;

  @override
  Future<String> proxy(
    String url, {
    Map<String, String> headers = const {},
    ProxyRules? rules,
    List<String> clearanceCookies = const [],
  }) async {
    await _started();
    return _proxy.getProxyUrl(
      url,
      headers: headers,
      options: rules == null
          ? null
          : ProxyOptions(
              mirrorHosts: rules.mirrorHosts,
              keepCookies: rules.keepCookies,
              referer: rules.referer,
            ),
      clearanceCookies: clearanceCookies,
    );
  }

  @override
  Future<String> servePlaylist(String m3u8) async {
    await _started();
    return _proxy.serveM3u8(m3u8);
  }

  /// Starts the server unless it is up, once for everyone who asks while it
  /// starts, and fails when it is still not up after.
  Future<void> _started() async {
    if (_proxy.port == 0) {
      await (_starting ??= _proxy.startServer().whenComplete(
        () => _starting = null,
      ));
    }
    if (_proxy.port == 0) {
      throw StateError('the local stream proxy did not start');
    }
  }
}
