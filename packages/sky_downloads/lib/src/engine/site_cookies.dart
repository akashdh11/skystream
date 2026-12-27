import 'dart:io';

/// The cookies that sites have set while a film is fetched, in memory alone.
///
/// Each goes back to the host that has set it. One whose site says that it is
/// for the hosts below too goes to those as well, but only within the link's own
/// site: nobody here knows of another domain whether it has one owner.
final class SiteCookies {
  final Map<String, _Kept> _all = {};

  /// Takes those that the [answer] sets, which came from [at]. [site] is the
  /// link's.
  void take(
    HttpClientResponse answer, {
    required Uri at,
    required String site,
  }) {
    for (final line
        in answer.headers[HttpHeaders.setCookieHeader] ?? const <String>[]) {
      final [pair, ...says] = line.split(';');
      final equals = pair.indexOf('=');
      if (equals <= 0 || line.length > _lengthMost) continue;
      final name = pair.substring(0, equals).trim();
      final domain = _domainIn(says);
      final isWide =
          domain != null &&
          _isBelow(at.host, domain) &&
          _isBelow(domain, site.toLowerCase());
      final host = isWide ? domain : at.host;
      final key = '$name $host $isWide';
      if (_all.length >= _most && !_all.containsKey(key)) continue;
      _all[key] = _Kept(
        name,
        pair.substring(equals + 1).trim(),
        host: host,
        isWide: isWide,
        isForHttps: at.isScheme('https'),
      );
    }
  }

  /// Those that go to [address], by their names. What was set over https never
  /// goes to http.
  Map<String, String> at(Uri address) => {
    for (final it in _all.values)
      if ((address.isScheme('https') || !it.isForHttps) &&
          (it.isWide
              ? _isBelow(address.host, it.host)
              : it.host == address.host))
        it.name: it.value,
  };

  static String? _domainIn(List<String> says) {
    for (final one in says) {
      final equals = one.indexOf('=');
      if (equals < 0) continue;
      if (one.substring(0, equals).trim().toLowerCase() != 'domain') continue;
      final domain = one.substring(equals + 1).trim().toLowerCase();
      return domain.startsWith('.') ? domain.substring(1) : domain;
    }
    return null;
  }

  /// Whether [host] is [domain] or a host of it.
  static bool _isBelow(String host, String domain) =>
      domain.isNotEmpty && (host == domain || host.endsWith('.$domain'));

  /// A site has a few. More were made to hurt.
  static const int _most = 200;
  static const int _lengthMost = 4096;

  @override
  String toString() => 'SiteCookies(${_all.length})';
}

final class _Kept {
  const _Kept(
    this.name,
    this.value, {
    required this.host,
    required this.isWide,
    required this.isForHttps,
  });

  final String name;
  final String value;
  final String host;
  final bool isWide;
  final bool isForHttps;
}
