// The local stream addresses for the root tests of the app's wiring, which
// run no plugin's streams: the one fake the CloudStream and SkyStream test
// runtimes and the SkyStream join's tests share. (sky_extensions' own rigs are
// not exported.)
import 'package:sky_extensions/sky_extensions.dart'
    show ProxyRules, StreamAddresses;

/// Stream addresses that only a plugin's links ask for: every ask fails.
final class NoStreamAddresses implements StreamAddresses {
  @override
  Future<String> proxy(
    String url, {
    Map<String, String> headers = const {},
    ProxyRules? rules,
    List<String> clearanceCookies = const [],
  }) => throw StateError('no stream addresses in these tests');

  @override
  Future<String> servePlaylist(String m3u8) =>
      throw StateError('no stream addresses in these tests');
}
