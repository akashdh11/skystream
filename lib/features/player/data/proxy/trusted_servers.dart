/// Where a source's `Authorization` may go.
library;

import 'upstream.dart' show sameOrigin;

bool isAuthorization(String name) => name.toLowerCase() == 'authorization';

Map<String, String> withoutAuthorization(Map<String, String> headers) => {
  for (final MapEntry(:key, :value) in headers.entries)
    if (!isAuthorization(key)) key: value,
};

/// The servers that may get a source's `Authorization`, each by its scheme, its
/// host and its port.
///
/// The source's own is one, and so is each that a manifest from such a server
/// names. One that only a redirect led to isn't, nor is what it names, unless a
/// trusted one names it too.
final class TrustedServers {
  /// [home], if there is one, is trusted for good.
  TrustedServers([this._home]);

  static const int _max = 4096;

  final Uri? _home;

  /// The one named last is the last.
  final Set<(String, String, int)> _named = {};

  static (String, String, int) _serverOf(Uri uri) =>
      (uri.scheme, uri.host, uri.port);

  bool contains(Uri uri) {
    final home = _home;
    return home != null && sameOrigin(uri, home) ||
        _named.contains(_serverOf(uri));
  }

  void add(Uri uri) {
    final server = _serverOf(uri);
    _named.remove(server);
    if (_named.length >= _max) _named.remove(_named.first);
    _named.add(server);
  }
}
