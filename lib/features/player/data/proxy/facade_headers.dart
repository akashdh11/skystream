/// What a plugin address's request says to its source.
library;

import 'package:sky_net/sky_net.dart' show kDefaultBrowserUserAgent;

import 'cookie_jar.dart';
import 'proxy_options.dart';

/// What the player says of itself, or to the proxy.
const Set<String> _playersOwn = {
  'host',
  'icy-metadata',
  'referer',
  'user-agent',
};

/// How a request is sent. That is dart:io's to say: some of these break the
/// request, and an empty name goes out as a line of its own.
const Set<String> framingHeaders = {
  '',
  'connection',
  'content-length',
  'expect',
  'transfer-encoding',
};

/// Whether the cookies of the bot check that [asked]'s site made go to [to] as
/// well. No other site knows them, and what came for https never goes out in
/// the clear.
bool clearanceReaches(Uri to, {required Uri asked, required SiteOf siteOf}) =>
    siteOf(to.host) == siteOf(asked.host) &&
    (to.isScheme('https') || !asked.isScheme('https'));

/// Before a name of the bot check's cookies in an address on another site, or
/// on plain http: the cookie goes there only because the plugin says so, and
/// over https alone. No cookie's name can hold it.
const String _overHttps = ':';

/// What an address [to] says of the bot check's cookies, when the one it was
/// found below, [asked], says [names].
List<String> clearanceBelow(
  Uri to, {
  required Uri asked,
  required List<String> names,
  required SiteOf siteOf,
}) => clearanceReaches(to, asked: asked, siteOf: siteOf)
    ? names
    : [
        for (final name in names)
          if (name.startsWith(_overHttps))
            name
          else if (asked.isScheme('https'))
            '$_overHttps$name',
      ];

/// The headers of a plugin address's request to [hop], each name once.
///
/// [player] is what the player sent, [sticky] what the plugin gave, which
/// counts more. Neither says how the request is sent, and a value that no
/// header can hold counts as not given. The `Range` is the player's when it
/// sends one, or no seek would reach the source. [stripRange] leaves the
/// player's out: a playlist is read whole.
///
/// The agent is the plugin's, or else the app's browser agent. The `Referer`
/// is the plugin's unless it names the proxy, then the one in [options], then
/// the root of [requested], which is the address before any redirect.
///
/// All cookies go to a mirror host in [options]. Any other host gets those that
/// [options] names, and where it reaches ([clearanceReaches]) the bot check's,
/// which [clearance] names. Those that came for https stay off plain http on
/// any host ([clearanceBelow]). Then come those that the source's servers set
/// for [hop]: they are in [jar].
List<(String, String)> facadeHeaders({
  required Map<String, List<String>> player,
  required Map<String, String> sticky,
  required ProxyOptions? options,
  required List<String> clearance,
  required SessionCookieJar jar,
  required SiteOf siteOf,
  required Uri requested,
  required Uri hop,
  required bool stripRange,
}) {
  final headers = <String, (String, String)>{};
  void put(String name, String value) {
    final key = name.toLowerCase();
    if (framingHeaders.contains(key) || !canBeInHeader(value)) return;
    headers[key] = (name, value);
  }

  final cookies = <String>[];
  put('User-Agent', kDefaultBrowserUserAgent);
  put('Referer', '${requested.scheme}://${requested.host}/');
  if (options?.referer case final referer?) put('Referer', referer);
  player.forEach((name, values) {
    final key = name.toLowerCase();
    if (key == 'cookie') {
      cookies.addAll(values);
    } else if (!_playersOwn.contains(key) && !(stripRange && key == 'range')) {
      put(name, values.join(', '));
    }
  });
  final playersRange = headers['range'];
  sticky.forEach((name, value) {
    final key = name.toLowerCase();
    if (key == 'cookie') {
      cookies.add(value);
    } else if (key != 'referer' || !value.contains('127.0.0.1')) {
      put(name, value);
    }
  });
  if (playersRange != null) headers['range'] = playersRange;
  put('Accept-Encoding', 'identity');

  final toMirror =
      options != null &&
      options.mirrorHosts.any((entry) => mirrorHostMatches(hop.host, entry));
  final cleared = clearanceReaches(hop, asked: requested, siteOf: siteOf);
  final kept = options?.keepCookies ?? const <String>[];
  var cookie = jar.header(
    hop,
    source: cookies.join('; '),
    keep: (name) {
      final ofTheCheck = clearance.contains(name);
      if (!hop.isScheme('https') &&
          (clearance.contains('$_overHttps$name') ||
              ofTheCheck && requested.isScheme('https'))) {
        return false;
      }
      return toMirror || kept.contains(name) || (cleared && ofTheCheck);
    },
  );
  if (kept.contains('hd') && !cookie.contains('hd=on')) {
    cookie = cookie.isEmpty ? 'hd=on' : '$cookie; hd=on';
  }
  if (cookie.isNotEmpty) put('Cookie', cookie);
  return [...headers.values];
}
