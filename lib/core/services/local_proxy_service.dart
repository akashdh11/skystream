import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../../features/player/data/proxy/cookie_jar.dart'
    show SiteOf, everyHostItsOwn;
import '../../features/player/data/proxy/proxy_addresses.dart';
import '../../features/player/data/proxy/proxy_isolate.dart';
import '../../features/player/data/proxy/proxy_options.dart';
import '../../features/player/data/proxy/proxy_server.dart';
import '../../features/player/data/proxy/proxy_session.dart';
import '../../features/player/data/proxy/server_habit.dart';
import '../../features/player/data/proxy/several_reads.dart' show SlowWay;
import '../../features/player/data/proxy/speed_trial.dart';
import '../../features/player/domain/written_uri.dart';

export '../../common/net/local_proxy_provider.dart' show localProxyProvider;
export '../../features/player/data/proxy/interceptor_fetch.dart'
    show ProxyInterceptorRoute;
export '../../features/player/data/proxy/proxy_options.dart'
    show ProxyOptions, mirrorHostMatches;
export '../../features/player/data/proxy/proxy_server.dart'
    show DohProvider, DohSettings, ProxyStats;
export '../../features/player/data/proxy/proxy_session.dart'
    show ProxySessionAddress, ProxySessionSpec;
export '../../features/player/domain/source_client.dart' show useSourceDns;

/// A facade address of this launch, taken apart: the source, its headers, what
/// the proxy's options meant for its cookies, and whether it is a playlist this
/// proxy holds ([LocalProxyService.serveM3u8]), which nobody but the proxy has.
typedef LocalProxyUnwrapped = ({
  Uri url,
  Map<String, String> headers,
  ProxyCookieRules rules,
  bool inline,
});

/// What the proxy does with a source's cookies and its Referer, from a plugin's
/// options ([ProxyOptions]) and the bot check. A download and another player ask
/// the source without the proxy, and go by them.
@immutable
class ProxyCookieRules {
  const ProxyCookieRules({
    this.keep = const [],
    this.mirrorHosts = const [],
    this.referer,
    this.hdOn = false,
  });

  /// The names of the cookies that go on to every host.
  final List<String> keep;

  /// The hosts that get all of the source's cookies ([mirrorHostMatches]).
  final List<String> mirrorHosts;

  /// The Referer to send where the headers have none.
  final String? referer;

  /// Whether the cookie `hd=on` is sent too.
  final bool hdOn;
}

/// The local media proxy as the app sees it. Its server runs in an isolate of
/// its own (`proxy_isolate.dart`), which starts with the first [startServer].
///
/// An address is made here, at once. So the server has to be up by then, or the
/// address would have no port: [getProxyUrl] and its like throw a [StateError]
/// while it isn't.
class LocalProxyService {
  /// Constructs a proxy. Production uses the [instance] singleton; the
  /// constructor is public so a test can stand up its own isolated proxy —
  /// its own port, its own connection pool — instead of mutating the shared
  /// one (audit W14: no seam is why the pooling and TLS defects went
  /// unnoticed for so long).
  ///
  /// [httpClientFactory] and [bindAddress] are the [ProxyServer]'s, and so are
  /// their defaults. With a factory the server runs on the calling isolate:
  /// what a test counts there can't be counted in another. A server that says
  /// nothing for longer than [patience] doesn't answer.
  LocalProxyService({
    HttpClient Function()? httpClientFactory,
    InternetAddress? bindAddress,
    Duration patience = const Duration(seconds: 5),
  }) : _httpClientFactory = httpClientFactory,
       _bindAddress = bindAddress,
       _patience = patience;

  static final LocalProxyService _instance = LocalProxyService();

  static LocalProxyService get instance => _instance;

  final HttpClient Function()? _httpClientFactory;
  final InternetAddress? _bindAddress;
  final Duration _patience;

  /// Called each time a server has started.
  void Function()? onStarted;

  /// Hears what the proxy finds out about servers.
  HabitFound? onHabit;

  /// This launch's 128-bit token: every address the proxy hands out carries
  /// it as `t`, and a request without it is refused, so another app on the
  /// device can't fetch through the proxy, nor read its playlists.
  final String _launchToken = newLaunchToken();

  /// Where the server runs, while it does.
  ProxyHost? _host;
  int _port = 0;
  Future<void>? _starting;

  DohSettings _dns = const DohSettings();
  SiteOf _siteOf = everyHostItsOwn;

  /// What [readSlow] was told, by the server: an address there, and the way.
  final Map<String, (Uri, SlowWay)> _slow = <String, (Uri, SlowWay)>{};

  /// What is known of servers: what [knows] was told, and what the proxy has
  /// found out since.
  final ServerHabits _habits = {};

  /// How many servers were started.
  @visibleForTesting
  int debugStarts = 0;

  @visibleForTesting
  DohSettings get debugDns => _dns;

  /// What [call] gives where the server runs.
  @visibleForTesting
  Future<T> debugAsk<T>(ProxyCall<T> call) => _running('debugAsk').ask(call);

  /// Where the server listens; 0 while it doesn't run.
  int get port => _port;

  /// Starts the server unless it runs. All who ask meanwhile wait for the one
  /// start. It never throws: a server that can't listen leaves [port] at 0.
  Future<void> startServer() async {
    if (_host != null) return;
    await (_starting ??= _start().whenComplete(() => _starting = null));
  }

  Future<void> _start() async {
    late final ProxyHost host;
    void down() {
      if (!identical(_host, host)) return;
      _host = null;
      _port = 0;
    }

    void found(String server, ServerHabit habit, {required bool isSo}) {
      final has = _habits[serverKeyOf(server)] ??= {};
      isSo ? has.add(habit) : has.remove(habit);
      onHabit?.call(server, habit, isSo: isSo);
    }

    host = _httpClientFactory == null
        ? ProxyIsolate(onDown: down, onHabit: found, patience: _patience)
        : ProxyInProcess(onDown: down, onHabit: found);
    final (dns, siteOf) = (_dns, _siteOf);
    debugStarts++;
    final port = await host.start(
      _server(
        token: _launchToken,
        bindAddress: _bindAddress,
        httpClientFactory: _httpClientFactory,
        dns: dns,
        siteOf: siteOf,
      ),
    );
    if (port == 0) return;
    _host = host;
    _port = port;
    // What was set while it started.
    if (_dns != dns) host.tell(_setDns(_dns));
    if (_siteOf != siteOf) host.tell(_setSites(_siteOf));
    // What the one before it was told.
    for (final (source, way) in _slow.values) {
      host.tell(_readSlow(source, way));
    }
    if (_habits.isNotEmpty) host.tell(_knows(_habits));
    onStarted?.call();
  }

  /// [startServer], and a [StateError] when it doesn't run after that either.
  ///
  /// [verify] also has a look whether the server is still heard, and lets it
  /// listen again if not: iOS takes a suspended app's listener away without a
  /// word. Once for each stream that is opened is enough.
  Future<void> ensureStarted({bool verify = false}) async {
    await startServer();
    final host = _host;
    if (verify && host != null) {
      final port = await _lookAt(host);
      if (identical(_host, host)) {
        _port = port;
        if (port == 0) {
          _host = null;
          // One that hangs takes its time, and the next needn't wait for it.
          unawaited(host.stop());
        }
      }
      await startServer();
    }
    if (_host == null) throw StateError('the local proxy did not start');
  }

  /// Where [host] listens; 0 when it has gone, can't listen any more, or hangs.
  /// Every stream it serves ends with it, so one that doesn't answer is asked
  /// again: it may only be busy.
  Future<int> _lookAt(ProxyHost host) async {
    for (var look = 0; look < 2 && identical(_host, host); look++) {
      try {
        return await host.ask(_checkListener);
      } on StateError {
        // It has gone, or is silent.
      }
    }
    return 0;
  }

  ProxyHost _running(String what) =>
      _host ?? (throw StateError('$what needs startServer() first'));

  /// Stop the proxy and release the bound port. The proxy is a singleton
  /// reused across player sessions, so this is normally only called on app
  /// shutdown (audit B4 — port stays bound for the app lifetime otherwise,
  /// which only matters on desktop / long-running app processes).
  Future<void> shutdown() async {
    await _starting;
    final host = _host;
    _host = null;
    _port = 0;
    await host?.stop();
  }

  /// Looks names up as [settings] say, from the next request on. They are kept
  /// for every later start too.
  void configureDns(DohSettings settings) {
    if (settings == _dns) return;
    _dns = settings;
    _host?.tell(_setDns(settings));
  }

  /// The device is in another network: see [ProxyServer.changesNetwork].
  void changesNetwork() => _host?.tell(_changesNetwork);

  /// Lets a cookie go as far as the site that [siteOf] gives for its host.
  /// Until this is called, each host is a site of its own. [siteOf] is copied
  /// to the server's isolate, with what it reads.
  void configureSites(SiteOf siteOf) {
    if (siteOf == _siteOf) return;
    _siteOf = siteOf;
    _host?.tell(_setSites(siteOf));
  }

  /// Opens a session for the source that [spec] tells of. A [StateError] when
  /// the server doesn't run.
  ///
  /// [id] is for whoever wants the same address for the same [spec] again, and
  /// [joins] for who leaves it its cookies (see [SessionStore.open]). They close
  /// it too when this throws. [names] is what the app knows of the source's name.
  Future<ProxySessionAddress> openSession(
    ProxySessionSpec spec, {
    String? id,
    bool joins = false,
    KnownNames? names,
  }) async {
    final host = _running('openSession');
    final port = _port;
    final session = id ?? newSessionId();
    try {
      await host.ask(_openSession(session, spec, joins: joins, names: names));
    } on StateError {
      // A server that is only slow opens it all the same, for nobody.
      if (id == null) host.tell(_closeSession(session));
      rethrow;
    }
    return ProxySessionAddress(
      port: port,
      token: _launchToken,
      sessionId: session,
    );
  }

  /// Ends session [id] (see [ProxyServer.closeSession]).
  void closeSession(String id) => _host?.tell(_closeSession(id));

  /// The session that [address] is of; null when it is of none that this proxy
  /// has opened since the app's launch.
  String? sessionIdOf(Uri address) {
    final target = parseSessionAddress(address);
    return target != null && tokenMatches(target.token, _launchToken)
        ? target.sessionId
        : null;
  }

  /// What connections to the film at [address] bring, one of this proxy's (see
  /// [ProxyServer.measure]). Null too when the server doesn't run, or doesn't
  /// answer.
  Future<TrialResult?> measure(
    Uri address, {
    required double at,
    Duration? lasts,
    Duration? within,
  }) async {
    try {
      return await _host?.ask(
        _measure(address, at, lasts, within),
        takes: const SpeedTrial().patience,
      );
    } on StateError {
      return null;
    }
  }

  /// Ends the trial that [measure] has begun at [source]'s server, which then
  /// gives null.
  void endTrial(Uri source) => _host?.tell(_endTrial(_behind(source)));

  /// From now on [source]'s server is read as [way] says, also by every server
  /// that is started later. [source] is an address on the web, or one of this
  /// proxy's for it.
  void readSlow(Uri source, SlowWay way) {
    final asked = _behind(source);
    _slow['${asked.host}:${asked.port}'] = (asked, way);
    _host?.tell(_readSlow(asked, way));
  }

  /// Takes in what was known of servers before, for this proxy server and every
  /// later one.
  void knows(ServerHabits habits) {
    for (final MapEntry(:key, :value) in habits.entries) {
      _habits.putIfAbsent(key, () => {...value});
    }
    _host?.tell(_knows(_habits));
  }

  /// Whether [source]'s server is still read as [readSlow] has said. The server
  /// here ends that where it hasn't helped; then no later one is told either.
  /// [source] is a film that [lasts] so long, and is read by what it needs from
  /// now on.
  Future<bool> stillSlow(Uri source, {required Duration lasts}) async {
    final asked = _behind(source), server = '${asked.host}:${asked.port}';
    if (!_slow.containsKey(server)) return false;
    try {
      if (await _host?.ask(_stillSlow(asked, lasts)) ?? true) return true;
    } on StateError {
      return true;
    }
    _slow.remove(server);
    return false;
  }

  /// The address on the web behind [source], which may be one of this proxy's.
  Uri _behind(Uri source) =>
      parseSessionAddress(source)?.upstream ??
      unwrapAddress(source)?.url ??
      source;

  /// What the server has done since it started; null when it doesn't run.
  Future<ProxyStats?> stats() async {
    try {
      return await _host?.ask(_stats);
    } on StateError {
      return null;
    }
  }

  // What crosses to the server's isolate is made in static functions, which
  // have nothing of this object that could go along.

  static ProxyServer Function() _server({
    required String token,
    required InternetAddress? bindAddress,
    required HttpClient Function()? httpClientFactory,
    required DohSettings dns,
    required SiteOf siteOf,
  }) =>
      () => ProxyServer(
        token: token,
        bindAddress: bindAddress,
        httpClientFactory: httpClientFactory,
        dns: dns,
        siteOf: siteOf,
      );

  static ProxyCall<void> _setDns(DohSettings settings) =>
      (server) => server.setDns(settings);

  static void _changesNetwork(ProxyServer server) => server.changesNetwork();

  static ProxyCall<void> _setSites(SiteOf siteOf) =>
      (server) => server.siteOf = siteOf;

  static ProxyCall<void> _storePlaylist(String id, String content) =>
      (server) => server.storePlaylist(id, content);

  // The session stays there: it can't be copied.
  static ProxyCall<void> _openSession(
    String id,
    ProxySessionSpec spec, {
    required bool joins,
    required KnownNames? names,
  }) => (server) {
    server.openSession(spec, id: id, joins: joins, names: names);
  };

  static ProxyCall<void> _closeSession(String id) =>
      (server) => server.closeSession(id);

  static ProxyCall<TrialResult?> _measure(
    Uri address,
    double at,
    Duration? lasts,
    Duration? within,
  ) =>
      (server) => server.measure(address, at: at, lasts: lasts, within: within);

  static ProxyCall<void> _knows(ServerHabits habits) =>
      (server) => server.knows(habits);

  static ProxyCall<void> _endTrial(Uri source) =>
      (server) => server.endTrial(source);

  static ProxyCall<void> _readSlow(Uri source, SlowWay way) =>
      (server) => server.readsSlow(source, way);

  static ProxyCall<bool> _stillSlow(Uri source, Duration lasts) =>
      (server) => server.stillSlow(source, lasts);

  static Future<int> _checkListener(ProxyServer server) =>
      server.checkListener();

  static ProxyStats _stats(ProxyServer server) => server.stats();

  int _playlists = 0;

  /// Stores a generated M3U8 content and returns the local URL to access it.
  String serveM3u8(String content) {
    final host = _running('serveM3u8');
    final id = '${DateTime.now().millisecondsSinceEpoch}_${++_playlists}';
    // It gets there before any request for the address, which nobody has yet.
    host.tell(_storePlaylist(id, content));
    return inlineAddress(port: port, token: _launchToken, id: id);
  }

  /// Returns a proxied URL for the given target URL, with optional sticky headers and options.
  ///
  /// [clearanceCookies] names the bot-check clearance's cookies in [headers].
  String getProxyUrl(
    String targetUrl, {
    Map<String, String>? headers,
    ProxyOptions? options,
    bool forceM3u8Extension = false,
    List<String>? clearanceCookies,
  }) {
    _running('getProxyUrl');
    return facadeAddress(
      port: port,
      token: _launchToken,
      target: targetUrl,
      headers: headers,
      options: options,
      clearanceCookies: clearanceCookies,
      forceM3u8Extension: forceM3u8Extension,
    );
  }

  /// [uri] taken apart when it is a facade address of this launch: a `/proxy`
  /// address (its source, headers and cookie rules: the options' kept cookies
  /// plus the clearance's, its mirror hosts and Referer, and `hd=on` when `hd`
  /// is kept) or an inline playlist's (`inline`: only this proxy has it). Null
  /// for anything else: another launch's address, any other URL.
  LocalProxyUnwrapped? unwrapAddress(Uri uri) {
    if (uri.scheme != 'http' ||
        uri.host != '127.0.0.1' ||
        port == 0 ||
        uri.port != port ||
        !tokenMatches(uri.queryParameters['t'], _launchToken)) {
      return null;
    }
    final path = uri.path;
    if (path.length > 1 && path.endsWith('.m3u8')) {
      return (
        url: uri,
        headers: const <String, String>{},
        rules: const ProxyCookieRules(),
        inline: true,
      );
    }
    if (path != '/proxy') return null;
    final target = uri.queryParameters['url'];
    if (target == null || !isProxyableUrl(target)) return null;
    final options = optionsOf(uri.queryParameters['o']);
    final kept = options?.keepCookies ?? const <String>[];
    final clearance = clearanceNamesOf(uri.queryParameters['c']);
    final url = parseAsWritten(target)!;
    return (
      url: url,
      headers: stickyHeadersOf(uri.queryParameters['h']),
      rules: ProxyCookieRules(
        keep: [...kept, ...clearance.where((name) => !kept.contains(name))],
        mirrorHosts: options?.mirrorHosts ?? const [],
        // As the server does: the options' Referer, else the
        // source's own origin.
        referer: options?.referer ?? '${url.scheme}://${url.host}/',
        hdOn: kept.contains('hd'),
      ),
      inline: false,
    );
  }

  /// [unwrapAddress] on the app's proxy.
  static LocalProxyUnwrapped? unwrap(Uri uri) => _instance.unwrapAddress(uri);
}
