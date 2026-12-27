/// Cookies on the way to a source: how a `Cookie` header is read, and what the
/// source's servers set.
library;

import 'dart:io';

import 'package:sky_net/sky_net.dart' show isCheckCookie;

final RegExp _unwritable = RegExp(r'[^\t\x20-\x7e]');

/// Whether a header can hold [text]: visible ASCII, spaces and tabs. dart:io
/// refuses a whole header for one other letter.
bool canBeInHeader(String text) => !_unwritable.hasMatch(text);

/// The `name=value` pairs of a `Cookie` header, in order. A part with no name
/// or no `=` is dropped, and so is one that no header can hold: it would cost
/// all the others.
List<(String, String)> cookiePairs(String? header) {
  final pairs = <(String, String)>[];
  for (final part in (header ?? '').split(';')) {
    final equals = part.indexOf('=');
    if (equals < 0 || !canBeInHeader(part)) continue;
    final name = part.substring(0, equals).trim();
    if (name.isEmpty) continue;
    pairs.add((name, part.substring(equals + 1).trim()));
  }
  return pairs;
}

/// Whether a source's [headers] have a cookie that a site's check gave. It holds
/// only together with the name of who has earned it.
bool holdsCheckCookie(Map<String, String> headers) => headers.entries.any(
  (header) =>
      header.key.toLowerCase() == HttpHeaders.cookieHeader &&
      cookiePairs(header.value).any((cookie) => isCheckCookie(cookie.$1)),
);

/// [header], a request's `Cookie` header, without [cookies]. What stays is as
/// it was written; null when nothing does.
String? withoutCookies(String header, Set<(String, String)> cookies) {
  final kept = [
    for (final part in header.split(';'))
      if (!cookiePairs(part).any(cookies.contains)) part.trim(),
  ].join('; ');
  return kept.isEmpty ? null : kept;
}

/// Gives the site that a host belongs to, which is the domain that one owner
/// registered: `site.co.uk` for `cdn.site.co.uk`. The app's `SiteKeys` knows
/// what is open to everyone, like `co.uk` and `pages.dev`.
typedef SiteOf = String Function(String host);

/// The [SiteOf] of a proxy that wasn't told the sites: each host is its own.
String everyHostItsOwn(String host) => host;

/// How an IP address with dots ends, in any way a system reads one. No
/// domain's name ends with a number.
final RegExp _endOfAddress = RegExp(r'\.(\d+|0x[\da-f]*)$');

/// [name] without its case, and without the dot that a full name may end with.
String _bare(String name) {
  final lower = name.toLowerCase();
  return lower.endsWith('.') ? lower.substring(0, lower.length - 1) : lower;
}

/// [plain] is one that came over plain http. Without an [end] it lasts as long
/// as its jar.
typedef _Kept = ({String value, bool secure, bool plain, DateTime? end});

/// The cookies that the servers of a stream set, in memory alone. Streams that
/// a plugin gives the same headers share one jar, for as long as the proxy
/// runs.
///
/// It is small on purpose: a name, a value, where it goes and when it ends. Of
/// a cookie's attributes `Domain`, `Secure`, `Max-Age` and `Expires` count;
/// `Path` doesn't. A cookie that can't be kept changes nothing.
final class SessionCookieJar {
  /// [siteOf] says how far up a server speaks for its domains, and [now] what
  /// time it is.
  SessionCookieJar([
    SiteOf siteOf = everyHostItsOwn,
    DateTime Function() now = DateTime.now,
  ]) : _siteOf = siteOf,
       _now = now;

  static const int _maxPlaces = 50;
  static const int _maxCookiesAtPlace = 50;

  /// Of a name and its value together, as in browsers.
  static const int _maxLength = 4096;

  final SiteOf _siteOf;
  final DateTime Function() _now;

  /// By where a cookie goes, then by name. `cdn.test` is that host alone,
  /// `.cdn.test` the domain and all below it. The place used last is the last,
  /// and at each the cookie set last: [_firstToGo] relies on it.
  final Map<String, Map<String, _Kept>> _places = {};

  bool get isEmpty => _places.isEmpty;

  /// Forgets every cookie.
  void clear() => _places.clear();

  /// Takes in [setCookies], the `Set-Cookie` lines of an answer from [from]. A
  /// `Secure` one is set, changed, hidden and ended over https alone.
  void store(Uri from, List<String> setCookies) {
    _dropThoseOver();
    final host = _bare(from.host);
    final overHttps = from.isScheme('https');
    for (final line in setCookies) {
      final [first, ...rest] = line.split(';');
      final pairs = cookiePairs(first);
      if (pairs.isEmpty) continue;
      final (name, value) = pairs.single;
      if (name.length + value.length > _maxLength) continue;
      final attributes = {
        for (final (attribute, text) in cookiePairs(rest.join(';')))
          attribute.toLowerCase(): text,
      };
      final secure = rest.any(
        (part) => part.split('=').first.trim().toLowerCase() == 'secure',
      );
      final place = _placeOf(host, attributes['domain']);
      if (!overHttps && (secure || _meetsSecure(place, name))) continue;
      final cookies = (_places.remove(place) ?? {})..remove(name);
      final kept = (
        value: value,
        secure: secure,
        plain: !overHttps,
        end: _endOf(attributes),
      );
      if (!_isOver(kept)) cookies[name] = kept;
      if (cookies.length > _maxCookiesAtPlace) {
        cookies.remove(_firstToGo(cookies, (kept) => kept.secure));
      }
      if (cookies.isNotEmpty) _places[place] = cookies;
      if (_places.length > _maxPlaces) {
        _places.remove(
          _firstToGo(_places, (at) => at.values.any((kept) => kept.secure)),
        );
      }
    }
  }

  /// The `Cookie` header of a request to [to]: the pairs of [source] that
  /// [keep] lets through (all of them without it), then what the servers set,
  /// a `Secure` one over https alone. A later value of a name stands where the
  /// earlier one stood, and a host's own counts more than its domain's, unless
  /// it came over plain http and the domain's is `Secure`. Empty when there is
  /// none.
  String header(Uri to, {String? source, bool Function(String name)? keep}) {
    _dropThoseOver();
    final secured = <String>{};
    final sent = {
      for (final (name, value) in cookiePairs(source))
        if (keep == null || keep(name)) name: value,
    };
    final host = _bare(to.host);
    final overHttps = to.isScheme('https');
    final domains = [
      for (final place in _places.keys)
        if (place.startsWith('.') && '.$host'.endsWith(place)) place,
    ]..sort((a, b) => a.length - b.length);
    for (final place in [...domains, host]) {
      final cookies = _places.remove(place);
      if (cookies == null) continue;
      _places[place] = cookies;
      for (final MapEntry(key: name, value: kept) in cookies.entries) {
        if (kept.secure ? !overHttps : kept.plain && secured.contains(name)) {
          continue;
        }
        sent[name] = kept.value;
        if (kept.secure) secured.add(name);
      }
    }
    return [for (final MapEntry(:key, :value) in sent.entries) '$key=$value']
        .join('; ');
  }

  /// What gives way in a full [map]: the first that isn't [secure], so that
  /// many from plain http push no `Secure` one out, or else the first.
  static String _firstToGo<T>(Map<String, T> map, bool Function(T) secure) =>
      map.entries
          .firstWhere(
            (entry) => !secure(entry.value),
            orElse: () => map.entries.first,
          )
          .key;

  /// Whether a `Secure` cookie [name] is kept at [place], above it or below:
  /// one more of that name would go out in its stead somewhere.
  bool _meetsSecure(String place, String name) {
    String dotted(String place) => place.startsWith('.') ? place : '.$place';
    final here = dotted(place);
    return _places.entries.any((entry) {
      if (!(entry.value[name]?.secure ?? false)) return false;
      final there = dotted(entry.key);
      return here.endsWith(there) || there.endsWith(here);
    });
  }

  /// Where a cookie goes that [host] sets for [domain]. A server speaks for
  /// its own domain and those above it, up to its site's, and an address has
  /// no domains. Else the cookie is the host's own.
  String _placeOf(String host, String? domain) {
    if (domain == null) return host;
    final named = _bare(domain.startsWith('.') ? domain.substring(1) : domain);
    final speaksForIt =
        named.contains('.') &&
        '.$host'.endsWith('.$named') &&
        '.$named'.endsWith('.${_siteOf(host)}') &&
        !_endOfAddress.hasMatch(host);
    return speaksForIt ? '.$named' : host;
  }

  bool _isOver(_Kept kept) => kept.end != null && !kept.end!.isAfter(_now());

  void _dropThoseOver() {
    for (final cookies in _places.values) {
      cookies.removeWhere((_, kept) => _isOver(kept));
    }
    _places.removeWhere((_, cookies) => cookies.isEmpty);
  }

  /// When a cookie with [attributes] ends, null when they don't say. `Max-Age`
  /// counts more than `Expires`, and one that can't be read not at all. It is
  /// 400 days at most, as in a browser.
  DateTime? _endOf(Map<String, String> attributes) {
    const longest = Duration(days: 400);
    final seconds = int.tryParse(attributes['max-age'] ?? '', radix: 10);
    if (seconds != null) {
      final lasts = seconds.clamp(0, longest.inSeconds);
      return _now().add(Duration(seconds: lasts));
    }
    final expires = attributes['expires'];
    if (expires == null) return null;
    try {
      // dart:io reads all the dates that browsers do, but only in a cookie.
      return Cookie.fromSetCookieValue('a=b; expires=$expires').expires;
    } on Exception {
      return null;
    }
  }
}
