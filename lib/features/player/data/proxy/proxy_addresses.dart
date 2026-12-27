/// The proxy's addresses and its token (plan NP-05), as pure functions: the
/// addresses are built on the app's isolate and read in the proxy's.
///
/// A facade address is for one target, which it carries as `url=`, and it is
/// what plugins are handed. A session address mirrors its upstream under a
/// prefix, so whatever is relative to it leads to the same session:
///
///     http://127.0.0.1:<port>/s/<token>/<session>/<scheme>/<host>/<port>/<path>?<query>
library;

import 'dart:convert';
import 'dart:math';

import '../../domain/written_uri.dart';
import 'proxy_options.dart';

/// A fresh 128-bit token, as 32 lowercase hex characters.
String newLaunchToken() {
  final random = Random.secure();
  return [
    for (var i = 0; i < 16; i++)
      random.nextInt(256).toRadixString(16).padLeft(2, '0'),
  ].join();
}

/// A fresh session's id.
String newSessionId() => newLaunchToken().substring(0, 16);

/// Whether [presented] is [token], compared in constant time: the time taken
/// says nothing about how many characters were right.
bool tokenMatches(String? presented, String token) {
  if (presented == null || presented.length != token.length) return false;
  var diff = 0;
  for (var i = 0; i < presented.length; i++) {
    diff |= presented.codeUnitAt(i) ^ token.codeUnitAt(i);
  }
  return diff == 0;
}

/// Whether the proxy may fetch [url]: http or https, with a host. Audit B4.
bool isProxyableUrl(String url) {
  final uri = Uri.tryParse(url);
  return uri != null && _isOnTheWeb(uri);
}

/// [reference], from a manifest, resolved against [base], with every escape as
/// it is written. Null when it can't be read, or the proxy could never ask for
/// it ([isProxyable]).
Uri? resolveProxyable(Uri base, String reference) {
  final absolute = resolveAsWritten(base, reference);
  return absolute != null && isProxyable(absolute) ? absolute : null;
}

/// Whether the proxy could ask for [uri]. Not when it is no http(s) address
/// (`skd://`, `data:`), or has no host or no real port.
bool isProxyable(Uri uri) {
  if (!_isOnTheWeb(uri)) return false;
  try {
    // Dart reads a port only here, and throws at one with too many digits.
    final port = uri.port;
    return port > 0 && port <= 0xFFFF;
  } on FormatException {
    return false;
  }
}

bool _isOnTheWeb(Uri uri) =>
    (uri.isScheme('http') || uri.isScheme('https')) && uri.host.isNotEmpty;

/// The headers a facade address carries as [h]; none when it can't be read.
Map<String, String> stickyHeadersOf(String? h) {
  if (h == null) return {};
  try {
    final headers =
        jsonDecode(utf8.decode(base64Url.decode(h))) as Map<String, dynamic>;
    return {
      for (final MapEntry(:key, :value) in headers.entries) key: '$value',
    };
  } on Object {
    return {};
  }
}

/// The options a facade address carries as [o]; null when it can't be read.
ProxyOptions? optionsOf(String? o) {
  if (o == null) return null;
  try {
    return ProxyOptions.fromJson(
      jsonDecode(utf8.decode(base64Url.decode(o))) as Map<String, dynamic>,
    );
  } on Object {
    return null;
  }
}

/// The names of the bot-check clearance's cookies, which a facade address
/// carries as [c].
List<String> clearanceNamesOf(String? c) => [
  for (final name in (c ?? '').split(','))
    if (name.isNotEmpty) name,
];

/// The facade address for [target]. The format is v2's and must not change.
///
/// Without [trusted] it says that being named doesn't make its server one of
/// the `TrustedServers`. [headers] hold an `Authorization` all the same, since
/// a stream's cookies are kept by them.
String facadeAddress({
  required int port,
  required String token,
  required String target,
  Map<String, String>? headers,
  ProxyOptions? options,
  List<String>? clearanceCookies,
  bool forceM3u8Extension = false,
  bool trusted = true,
  String? film,
}) {
  final address = StringBuffer(
    'http://127.0.0.1:$port/proxy?url=${Uri.encodeComponent(target)}&t=$token',
  );
  if (headers != null && headers.isNotEmpty) {
    address.write('&h=${base64Url.encode(utf8.encode(jsonEncode(headers)))}');
  }
  if (options != null) {
    final json = jsonEncode({
      'mirrorHosts': options.mirrorHosts,
      'keepCookies': options.keepCookies,
      'referer': options.referer,
    });
    address.write('&o=${base64Url.encode(utf8.encode(json))}');
  }
  if (clearanceCookies != null && clearanceCookies.isNotEmpty) {
    address.write('&c=${Uri.encodeComponent(clearanceCookies.join(','))}');
  }
  if (!trusted) address.write('&n=1');
  if (film != null) address.write('&f=$film');
  if (forceM3u8Extension) address.write('&extension=.m3u8');
  return address.toString();
}

/// The address of the inline playlist that the proxy holds under [id].
String inlineAddress({
  required int port,
  required String token,
  required String id,
}) => 'http://127.0.0.1:$port/$id.m3u8?t=$token';

/// The address of [upstream] in session [sessionId], its path and query
/// copied as they are written.
///
/// `HttpServer` reads a request's address with Dart's own [Uri], which writes
/// some escapes another way ([dartRespells]). An upstream with such a one is
/// marked: its scheme is `https~` or `http~`, and each `%` is written
/// `%25%25`, which Dart leaves alone. (Not `%25`: a player resolves other
/// addresses against this one, and theirs may hold that.)
String sessionAddress({
  required int port,
  required String token,
  required String sessionId,
  required Uri upstream,
}) {
  final path = upstream.path.isEmpty ? '/' : upstream.path;
  final written = upstream.hasQuery ? '$path?${upstream.query}' : path;
  final marked = dartRespells(written);
  final prefix = _sessionPrefix(port, token, sessionId, upstream, marked);
  return '$prefix${marked ? _mark(written) : written}';
}

/// [sessionAddress] for an absolute http(s) address given as text, with tokens
/// that only the player can fill in: DASH's `$Number%05d$`, HLS's `{$name}`.
/// They stay as they are. Null when [absolute] is not such an address, or has
/// a token in its server's name, which would be escaped here.
String? sessionAddressOfText({
  required int port,
  required String token,
  required String sessionId,
  required String absolute,
}) {
  final parts = _absolute.firstMatch(absolute);
  if (parts == null) return null;
  final origin = Uri.tryParse(parts[1]!);
  if (origin == null || origin.host.isEmpty) return null;
  if (origin.host.contains(RegExp(r'[%$]'))) return null;
  final rest = parts[2]!.startsWith('/') ? parts[2]! : '/${parts[2]}';
  final marked = dartRespells(rest.replaceAll(_token, ' '));
  final prefix = _sessionPrefix(port, token, sessionId, origin, marked);
  if (!marked) return '$prefix$rest';
  return prefix +
      rest.splitMapJoin(
        _token,
        onMatch: (token) => token[0]!,
        onNonMatch: _mark,
      );
}

/// The server that [absolute] names, an http(s) address as text with tokens
/// that only the player can fill in; null when it names none.
Uri? serverOfText(String absolute) {
  final server = Uri.tryParse(_absolute.firstMatch(absolute)?[1] ?? '');
  return server != null && isProxyable(server) ? server : null;
}

/// An http(s) address: its scheme and authority, and the rest up to a
/// fragment.
final RegExp _absolute = RegExp(
  r'^(https?://[^/?#]+)([^#]*)',
  caseSensitive: false,
);

/// A token that a player fills in.
final RegExp _token = RegExp(r'\{\$[^{}]*\}|\$[^$]*\$');

String _mark(String written) => written.replaceAll('%', '%25%25');

/// A session address up to the path of its [upstream]. A user part stays with
/// the host, or a source that is signed in to by its address would be lost.
String _sessionPrefix(
  int port,
  String token,
  String sessionId,
  Uri upstream,
  bool marked,
) {
  final Uri(:scheme, :userInfo, :host) = upstream;
  final server = Uri.encodeComponent(
    userInfo.isEmpty ? host : '$userInfo@$host',
  );
  return 'http://127.0.0.1:$port/s/$token/$sessionId/'
      '$scheme${marked ? '~' : ''}/$server/${upstream.port}';
}

/// What a session address names.
typedef SessionTarget = ({String token, String sessionId, Uri upstream});

/// Takes the [address] of a request apart as a session address. Null when it
/// is not one.
SessionTarget? parseSessionAddress(Uri address) {
  final parts = _session.firstMatch(address.path);
  if (parts == null) return null;
  final port = int.tryParse(parts[6]!);
  if (port == null || port <= 0 || port > 0xFFFF) return null;
  final String server;
  try {
    server = Uri.decodeComponent(parts[5]!);
  } on Object {
    return null;
  }
  final user = server.substring(0, server.lastIndexOf('@') + 1);
  final host = server.substring(user.length);
  final authority = host.contains(':') ? '$user[$host]' : '$user$host';
  var rest = parts[7] ?? '/';
  if (address.hasQuery) rest = '$rest?${address.query}';
  if (parts[4]! == '~') rest = rest.replaceAll('%25%25', '%');
  final upstream = parseAsWritten('${parts[3]}://$authority:$port$rest');
  if (upstream == null || upstream.host.isEmpty) return null;
  return (token: parts[1]!, sessionId: parts[2]!, upstream: upstream);
}

/// Token, session, scheme, mark, server, port, and the upstream's own path.
final RegExp _session = RegExp(
  r'^/s/([^/]+)/([^/]+)/(https?)(~?)/([^/]+)/(\d+)(/.*)?$',
);
