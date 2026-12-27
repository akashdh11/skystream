/// The sources that the proxy serves under a prefix of their own: what the app
/// says of one, and what its servers set meanwhile.
library;

import 'package:sky_net/sky_net.dart';

import 'cookie_jar.dart';
import 'facade_headers.dart';
import 'interceptor_fetch.dart' show ProxyInterceptorRoute;
import 'proxy_addresses.dart';
import 'proxy_options.dart';
import 'trusted_servers.dart';
import 'upstream.dart' show sameOrigin;

/// What a plugin's address says beside its headers: its options, and which of
/// its cookies are a bot check's.
typedef PluginRules = ({ProxyOptions? options, List<String> clearance});

/// What the app says of a source. All of it are plain values, which can go to
/// another isolate.
final class ProxySessionSpec {
  const ProxySessionSpec({
    required this.source,
    this.headers = const {},
    this.subtitleHeaders = const {},
    this.httpsOnly = const {},
    this.plugin,
    this.interceptor,
    this.overIPv4 = false,
    this.isFile = false,
  });

  /// The source's own address. Its server alone gets a `Host` from [headers].
  final Uri source;

  /// Sent with every request for the source, whichever host serves its
  /// playlist, its segments or a redirect's end; but for an `Authorization`,
  /// which goes to [ProxySession.trusted] alone.
  final Map<String, String> headers;

  /// By a subtitle's address its headers, which take the place of [headers].
  final Map<Uri, Map<String, String>> subtitleHeaders;

  /// Those cookies in [headers] and [subtitleHeaders] that never go over plain
  /// http, each a name and its value: a site check's `Secure` ones.
  final Set<(String, String)> httpsOnly;

  /// Set when [source] is a plugin's address: then [facadeHeaders] says what is
  /// sent, as for that address itself.
  final PluginRules? plugin;

  /// Set when an extension's interceptor has to see each request: the engine
  /// then asks the site, for the subtitles too, as in CloudStream.
  final ProxyInterceptorRoute? interceptor;

  /// Whether nothing has come of [source] over IPv6, as far as anybody knows: its
  /// server is asked over IPv4 first then.
  final bool overIPv4;

  /// Whether [source] is a film in one file, and no playlist.
  final bool isFile;
}

/// Where a session answers.
final class ProxySessionAddress {
  const ProxySessionAddress({
    required this.port,
    required this.token,
    required this.sessionId,
  });

  final int port;
  final String token;
  final String sessionId;

  /// What to ask instead of [upstream].
  Uri of(Uri upstream) => Uri.parse(
    sessionAddress(
      port: port,
      token: token,
      sessionId: sessionId,
      upstream: upstream,
    ),
  );
}

/// Not the source's to say: how a request is sent, whether its answer is
/// packed, and which part of a file the player wants.
const Set<String> _notTheSources = {
  ...framingHeaders,
  'accept-encoding',
  'if-range',
  'range',
};

/// One source that the proxy serves.
final class ProxySession {
  ProxySession(
    this.id,
    this._spec,
    this._siteOf, {
    SessionCookieJar? jar,
    TrustedServers? trusted,
  }) : jar = jar ?? SessionCookieJar(_siteOf),
       trusted = _spec.headers.keys.any(isAuthorization)
           ? trusted ?? TrustedServers(_spec.source)
           : null,
       _subtitles = {
         for (final MapEntry(:key, :value) in _spec.subtitleHeaders.entries)
           _asAskedFor(key): value,
       };

  /// What its addresses carry. Nobody can guess it.
  final String id;

  /// The cookies that its servers set.
  final SessionCookieJar jar;

  /// The servers that get the source's `Authorization`; null when it has none.
  final TrustedServers? trusted;

  final ProxySessionSpec _spec;
  final SiteOf _siteOf;
  final Map<String, Map<String, String>> _subtitles;

  /// Who asks the site instead of the proxy.
  ProxyInterceptorRoute? get interceptor => _spec.interceptor;

  late final String _sourceAsked = _asAskedFor(_spec.source);

  /// [asked] as the source writes it, when it is the source's own address: an
  /// interceptor may read a `#…`, which a session's address doesn't carry.
  Uri asWritten(Uri asked) => '$asked' == _sourceAsked ? _spec.source : asked;

  /// [address] as it comes back from a session's address, which has no
  /// fragment and no default port, and a path in any case.
  static String _asAskedFor(Uri address) {
    final carried = sessionAddress(
      port: 1,
      token: 't',
      sessionId: 's',
      upstream: address,
    );
    final target = parseSessionAddress(Uri.parse(carried));
    return '${target?.upstream ?? address}';
  }

  /// The cookies that the source itself gives a request for [asked]: a
  /// subtitle's own, or else those that go to every address.
  String? _cookieFor(Uri asked) => (_subtitles['$asked'] ?? _spec.headers)
      .entries
      .where((header) => header.key.toLowerCase() == 'cookie')
      .lastOrNull
      ?.value;

  /// What the source and its subtitles have as their own, whichever of them a
  /// request is for. A server that sets one of them again doesn't make it its.
  late final Set<(String, String)> _own = {
    for (final headers in [_spec.headers, ..._spec.subtitleHeaders.values])
      for (final MapEntry(:key, :value) in headers.entries)
        if (key.toLowerCase() == 'cookie') ...cookiePairs(value),
  };

  /// [cookies], the source's or a subtitle's own, as far as they may go to
  /// [hop].
  String? _asMayGo(Uri hop, String? cookies) =>
      cookies == null || _spec.httpsOnly.isEmpty || hop.isScheme('https')
      ? cookies
      : withoutCookies(cookies, _spec.httpsOnly);

  /// Whether [asked] is a subtitle's own address, and none of the film's.
  bool isSubtitle(Uri asked) => _subtitles.containsKey('$asked');

  /// Whether [asked] is a film in one file.
  bool isFile(Uri asked) => _spec.isFile && '$asked' == _sourceAsked;

  /// Whether the source sends something to [asked] that a site's check gave for
  /// one User-Agent alone. What its servers set later is none of that.
  bool holdsAgent(Uri asked) =>
      (_spec.plugin?.clearance.isNotEmpty ?? false) ||
      cookiePairs(_cookieFor(asked) ?? '').any(
        (cookie) =>
            isCheckCookie(cookie.$1) || _spec.httpsOnly.contains(cookie),
      );

  /// Those of [jar]'s that an interceptor was given, the newest last: they come
  /// back to the outlet, also after the jar has another in their place. Each
  /// with the source's own ([_cookieFor]) that it went out beside.
  final Map<(String, String), String?> _lent = {};
  static const int _maxLent = 256;

  /// [headers], which [headersFor] made for [asked], as an interceptor gets
  /// them: from here on [asSentTo] knows the servers' cookies in them.
  List<(String, String)> lend(
    List<(String, String)> headers, {
    required Uri asked,
  }) {
    final source = _cookieFor(asked);
    for (final (name, value) in headers) {
      if (name.toLowerCase() != 'cookie') continue;
      for (final cookie in cookiePairs(value)) {
        if (_own.contains(cookie)) continue;
        _lent.remove(cookie);
        _lent[cookie] = source;
      }
    }
    while (_lent.length > _maxLent) {
      _lent.remove(_lent.keys.first);
    }
    return headers;
  }

  /// [cookie], a name and its value, as [hop] gets it from an interceptor's
  /// request. One that a server set is what a request without an interceptor
  /// would send there now, and null when that sends none, as for one of the
  /// source's that may not go there.
  (String, String)? asSentTo(Uri hop, (String, String) cookie) {
    if (!hop.isScheme('https') && _spec.httpsOnly.contains(cookie)) return null;
    if (!_lent.containsKey(cookie)) return cookie;
    return cookiePairs(jar.header(hop, source: _asMayGo(hop, _lent[cookie])))
        .where((sent) => sent.$1 == cookie.$1)
        .firstOrNull;
  }

  /// The headers of a request for [asked] to [hop], which is [asked] itself or
  /// where a redirect led. [range] and [ifRange] are the player's.
  ///
  /// Each name comes once, spelled as the source spells it, and a value that
  /// no header can hold counts as not given. Without an agent of the source's
  /// it is the app's browser agent.
  List<(String, String)> headersFor(
    Uri hop, {
    required Uri asked,
    String? range,
    String? ifRange,
  }) {
    final common = trusted?.contains(asked) ?? true
        ? _spec.headers
        : withoutAuthorization(_spec.headers);
    if (_spec.plugin case (:final options, :final clearance)) {
      return facadeHeaders(
        player: {
          'range': [?range],
          'if-range': [?ifRange],
        }..removeWhere((_, values) => values.isEmpty),
        sticky: common,
        options: options,
        clearance: clearanceBelow(
          asked,
          asked: _spec.source,
          names: clearance,
          siteOf: _siteOf,
        ),
        jar: jar,
        siteOf: _siteOf,
        requested: asked,
        hop: hop,
        stripRange: false,
      );
    }
    final headers = <String, (String, String)>{};
    void put(String name, String? value) {
      if (value == null || !canBeInHeader(value)) return;
      headers[name.toLowerCase()] = (name, value);
    }

    final own = _subtitles['$asked'];
    final home = own == null ? _spec.source : asked;
    String? cookie;
    put('User-Agent', kDefaultBrowserUserAgent);
    (own ?? common).forEach((name, value) {
      final key = name.toLowerCase();
      if (key == 'cookie') {
        cookie = _asMayGo(hop, value);
        put(name, cookie);
      } else if (!_notTheSources.contains(key)) {
        put(name, value);
      }
    });
    if (!sameOrigin(hop, home)) headers.remove('host');
    put('Accept-Encoding', 'identity');
    put('Range', range);
    put('If-Range', ifRange);
    // The source's go out as they are written, unless there is something to
    // add, or something in them that no header can hold.
    if (!jar.isEmpty || (cookie != null && !headers.containsKey('cookie'))) {
      final all = jar.header(hop, source: cookie);
      if (all.isNotEmpty) put('Cookie', all);
    }
    return [...headers.values];
  }
}

/// The sessions that the proxy knows: the [max] used last.
final class SessionStore {
  SessionStore(this._siteOf, {this.max = 32});

  final SiteOf _siteOf;
  final int max;

  /// The one used last is the last.
  final Map<String, ProxySession> _sessions = {};

  /// The ids of those that [openKeyed] has opened.
  final Map<String, String> _keyed = {};

  int get length => _sessions.length;

  /// Opens a session for the source that [spec] tells of.
  ///
  /// Its id can't be guessed. A stream's manifest can name any address below
  /// the proxy's token, and with the id of another stream's session it would
  /// send that one's cookies to a server of its choice.
  ///
  /// [jar] and [trusted] are the source's when it has them already.
  ///
  /// An [id] is for one [spec] alone. When its session is there, that one goes
  /// on, but without the cookies that its servers have set: whoever opens a
  /// source again begins anew, and a server may have refused it for one of
  /// them. They stay when somebody only [joins] what plays.
  ProxySession open(
    ProxySessionSpec spec, {
    String? id,
    bool joins = false,
    SessionCookieJar? jar,
    TrustedServers? trusted,
  }) {
    final known = id == null ? null : find(id);
    if (known != null) {
      if (!joins) known.jar.clear();
      return known;
    }
    id ??= newSessionId();
    if (_sessions.length >= max) close(_sessions.keys.first);
    return _sessions[id] = ProxySession(
      id,
      spec,
      _siteOf,
      jar: jar,
      trusted: trusted,
    );
  }

  /// The session that was opened under [key], which is used with that. Without
  /// one, or when it is gone, it opens one for [spec].
  ProxySession openKeyed(
    String key,
    ProxySessionSpec Function() spec, {
    SessionCookieJar? jar,
    TrustedServers? trusted,
  }) {
    final known = _keyed[key];
    final session = known == null ? null : find(known);
    if (session != null) return session;
    final opened = open(spec(), jar: jar, trusted: trusted);
    _keyed[key] = opened.id;
    return opened;
  }

  /// The session [id], which is used with that; null when it is gone.
  ProxySession? find(String id) {
    final session = _sessions.remove(id);
    if (session != null) _sessions[id] = session;
    return session;
  }

  void close(String id) {
    _sessions.remove(id);
    _keyed.removeWhere((_, of) => of == id);
  }

  void clear() {
    _sessions.clear();
    _keyed.clear();
  }
}
