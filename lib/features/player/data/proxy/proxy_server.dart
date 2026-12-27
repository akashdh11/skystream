/// The local media proxy's server (plan NP-05): it listens on loopback, wants
/// this launch's token, and fetches from the source with pooled clients of its
/// own. It needs nothing of `LocalProxyService`, the facade that starts it.
///
/// One library in five files: the server here, what it does for a source of the
/// app's in `session_route.dart`, for a plugin's address in
/// `facade_route.dart`, and for the engine's requests in `outlet_route.dart`.
/// `relay.dart` is how an answer goes to the player.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:sky_net/sky_net.dart' show DohResolver, DohSettings;

import '../../domain/written_uri.dart';
import 'cookie_jar.dart';
import 'dash_rewrite.dart';
import 'facade_headers.dart';
import 'fresh_client.dart';
import 'hls_rewrite.dart';
import 'interceptor_fetch.dart';
import 'manifest_sniff.dart';
import 'named_connect.dart';
import 'other_agent.dart';
import 'peeked_body.dart';
import 'proxy_addresses.dart';
import 'proxy_connect.dart';
import 'proxy_options.dart';
import 'proxy_session.dart';
import 'server_habit.dart';
import 'several_reads.dart';
import 'single_reads.dart';
import 'speed_trial.dart';
import 'trusted_servers.dart';
import 'upstream.dart';

export 'package:sky_net/sky_net.dart' show DohProvider, DohSettings;

part 'facade_route.dart';
part 'outlet_route.dart';
part 'relay.dart';
part 'session_route.dart';

/// What a [ProxyServer] listens on and holds now, and what it has done since it
/// was made.
final class ProxyStats {
  const ProxyStats({
    required this.port,
    required this.sessions,
    required this.requests,
    required this.bytesOut,
    required this.manifests,
    required this.upstreamErrors,
    required this.relistens,
  });

  final int port;
  final int sessions;

  /// Every request that came, the refused ones too.
  final int requests;

  /// The bytes of the bodies that went out.
  final int bytesOut;

  /// The playlists and manifests it has rewritten.
  final int manifests;

  /// The answers that a source didn't give, or broke off.
  final int upstreamErrors;

  /// How often it had to listen anew.
  final int relistens;
}

class ProxyServer {
  /// [httpClientFactory] builds the pooled upstream clients; the default is
  /// the real `HttpClient`. [bindAddress] is the interface the server listens
  /// on and must stay loopback in production — [_isAllowedOrigin] rejects
  /// every non-loopback peer regardless. [siteOf] is the app's `SiteKeys`, and
  /// [dns] what [setDns] gets later. [pieces] and [trial] are for slow servers
  /// ([readsSlow] and [measure]), and [refusals] for those that refuse a request
  /// beside another. [byName] makes the connections to hosts by their names.
  ProxyServer({
    required this.token,
    this.upstreamIdleTimeout = const Duration(seconds: 30),
    this.interceptorTimeout = const Duration(seconds: 100),
    this.siteOf = everyHostItsOwn,
    this._dns = const DohSettings(),
    this._pieces = const PieceRules(),
    this._refusals = const RefusalRules(),
    FilmTrial? trial,
    NamedConnections? byName,
    InternetAddress? bindAddress,
    HttpClient Function()? httpClientFactory,
  }) : _trial = trial ?? const SpeedTrial().of,
       _byName = byName ?? NamedConnections(),
       _bindAddress = bindAddress ?? InternetAddress.loopbackIPv4,
       _httpClientFactory = httpClientFactory ?? HttpClient.new;

  final InternetAddress _bindAddress;
  final HttpClient Function() _httpClientFactory;

  /// This launch's 128-bit token: every address the proxy hands out carries
  /// it as `t`, and a request without it is refused, so another app on the
  /// device can't fetch through the proxy, nor read its playlists.
  final String token;

  /// What the outlet wants, and no other route takes. It fetches any address
  /// for whoever has this, so only the engine is told it, and no address
  /// carries it.
  final String outletToken = newLaunchToken();

  /// How long a source may be silent, before its answer or in the middle of
  /// it, until it is given up. The time a reader takes doesn't count.
  final Duration upstreamIdleTimeout;

  /// How long an extension's interceptor may take for an answer. A browser
  /// check behind it may take 90 s.
  final Duration interceptorTimeout;

  /// How far a cookie may go: no further than its own site. It may be set
  /// anew at any time.
  SiteOf siteOf;

  String _siteNow(String host) => siteOf(host);

  final PieceRules _pieces;
  final RefusalRules _refusals;
  final FilmTrial _trial;
  final NamedConnections _byName;

  /// What is read from the servers that [readsSlow] has named.
  late final SeveralReads _several = SeveralReads(_newClient, rules: _pieces);

  /// The names under which the servers are asked.
  late final OtherAgents _agents = OtherAgents(onHabit: _found);

  /// What is read as the player asks for it.
  late final SingleReads _single = SingleReads(
    // Pooled, long-lived, and TLS-validating.
    () => _toSources,
    rules: _refusals,
    onHabit: _found,
  );

  /// Hears what it finds out about servers.
  HabitFound? onHabit;

  void _found(String server, ServerHabit habit, {required bool isSo}) =>
      onHabit?.call(server, habit, isSo: isSo);

  /// Takes in what was known of servers before.
  void knows(ServerHabits habits) {
    _single.knows(habits);
    _agents.knows(habits);
  }

  /// Opens a session for [spec], as [SessionStore.open] says. [names] is what the
  /// app knows of its source's name; who only [joins] says nothing new of it.
  void openSession(
    ProxySessionSpec spec, {
    required String id,
    bool joins = false,
    KnownNames? names,
  }) {
    sessions.open(spec, id: id, joins: joins);
    if (spec.overIPv4) _byName.isSilentNow(spec.source.host);
    if (names != null && !joins) {
      _agents.opens(id, SeveralReads.serverOf(spec.source), names);
    }
  }

  /// The trials that run, by the server, and what ends each.
  final Map<String, ({Future<TrialResult?> found, Completer<void> end})>
  _trials = {};

  /// The sources that are served under a prefix of their own.
  late final SessionStore sessions = SessionStore(_siteNow);

  /// Called when the listener is gone and can't be opened again.
  void Function()? onDown;

  HttpServer? _server;

  /// While it isn't 0 and there is no [_server], [_reopening] is under way.
  int _port = 0;

  /// How often it was closed: what is still under way from before gives up.
  int _closes = 0;

  int _requests = 0;
  int _bytesOut = 0;
  int _manifests = 0;
  int _upstreamErrors = 0;
  int _relistens = 0;

  /// The connections that [_send] has taken from [_server].
  final Set<Socket> _streaming = {};
  final Map<String, String> _playlists = {};

  static const int _maxPlaylists = 50;

  /// By what [jarFor] is asked for. The one used last is the last.
  final Map<String, SessionCookieJar> _jars = {};

  static const int _maxJars = 32;

  /// By what [trustedFor] is asked for. The one used last is the last.
  final Map<String, TrustedServers> _trusted = {};

  /// Bound the upstream so a stuck CDN can't freeze the player UI
  /// indefinitely (audit B4). These cover the long tail of slow but
  /// eventually-responsive providers without hanging on truly dead hosts.
  static const Duration _upstreamConnectionTimeout = Duration(seconds: 10);

  /// Long enough that consecutive HLS segments (typically 6 s apart) find the
  /// pooled connection still open, so the second segment costs no handshake.
  static const Duration _pooledIdleTimeout = Duration(seconds: 30);

  /// The pooled client that asks the sources.
  ///
  /// Dart pools keep-alive connections **per HttpClient instance**, so a
  /// client built per request can never reuse a socket: a two-hour HLS film at
  /// six-second segments meant ~1200 cold TCP+TLS handshakes, which on mobile
  /// data is latency the user sees as stalling (audit W14). This one lives as
  /// long as the server does, and [close] closes it.
  late final FreshClient _sources = FreshClient(_newClient);

  /// For the engine's endpoint, which closes each connection by itself. Never
  /// by a proxy that the environment names: that one would get the token.
  HttpClient? _engineClient;

  HttpClient get _toEngine => _engineClient ??= HttpClient()
    ..findProxy = ((_) => 'DIRECT')
    ..connectionTimeout = const Duration(seconds: 5)
    ..autoUncompress = false;

  DohSettings _dns;

  /// What the clients look names up with while DNS over HTTPS is on, made with
  /// the first of them.
  DohResolver? _resolver;
  DohConnections? _connections;

  /// The port the server listens on; 0 while it doesn't.
  int get port => _port;

  @visibleForTesting
  DohSettings get debugDns => _dns;

  @visibleForTesting
  SeveralReads get debugSeveral => _several;

  @visibleForTesting
  SingleReads get debugSingle => _single;

  /// How many readers' connections it holds.
  @visibleForTesting
  int get readers =>
      (_server?.connectionsInfo().total ?? 0) + _streaming.length;

  /// The client that asks the sources, built on first use.
  ///
  /// It unpacks nothing, so that Dart never puts "Accept-Encoding: gzip" into a
  /// request. CDNs treat gzip and a Range as incompatible and answer 200 (the
  /// whole file) instead of 206 (the part), which breaks seeking.
  ///
  /// Note what is deliberately *absent*: no `badCertificateCallback`. It used
  /// to be `(cert, host, port) => true`, which accepted any certificate on the
  /// path that also replays the plugin's session cookies upstream — an on-path
  /// attacker on café Wi-Fi could harvest those cookies and substitute the
  /// video, with playback simply working (audit W14). Dart's default rejects a
  /// chain or hostname that does not validate, and that is now the behaviour.
  ///
  /// [_byName] makes its connections, and with DNS over HTTPS on
  /// [DohConnections] before it.
  HttpClient get _toSources => _sources.now;

  HttpClient _newClient() {
    final client = _httpClientFactory()
      ..connectionTimeout = _upstreamConnectionTimeout
      ..idleTimeout = _pooledIdleTimeout
      ..autoUncompress = false
      ..connectionFactory = _byName.open;
    if (_dns.enabled) {
      final resolver = _resolver ??= DohResolver()..apply(_dns);
      final connections = _connections ??= DohConnections(
        resolver.resolve,
        byName: _byName,
      );
      client.connectionFactory = connections.open;
    }
    return client;
  }

  /// Sends [source] for the player, over several connections at once where that
  /// helps: then [inPieces], unless the player wants something else than a film.
  /// [stream] is what the connections are counted by, and [isTry] says that
  /// nobody plays it: a [SpeedTrial] asks.
  ///
  /// A server that refuses it is asked under another name, where [mayName] and
  /// [asked] say that this may help ([OtherAgents]). Without that it goes out as
  /// it is, and from a server that is read in pieces no other name is tried.
  /// What [_single] asks again by itself, beside other requests or in another
  /// form, comes before that: only a refusal that stays is taken for one of the
  /// name. [isFile] says that it is for a film in one file.
  Future<SourceAnswer> _fetch(
    SourceRequest source, {
    required String stream,
    required bool inPieces,
    required AskedSource asked,
    required bool mayName,
    required bool isTry,
    required bool isFile,
  }) async {
    HttpClient? pooled;
    Future<SourceAnswer> send(SourceRequest request) async {
      // One that wants parts sends nobody the rest of a film, which several
      // connections end in where they are of no use.
      if (_several.knows(request.uri) && !_single.wantsParts(request.uri)) {
        return _several.send(
          request,
          stream: stream,
          inPieces: inPieces,
          isFile: isFile,
        );
      }
      final answer = await _single.send(
        request,
        stream: stream,
        source: asked,
        isTry: isTry,
        isFile: isFile,
      );
      pooled = _toSources;
      return answer;
    }

    if (!mayName) return send(source);
    return _agents.send(
      source,
      asked,
      by: send,
      mayTry: !_several.knows(source.uri),
      // What is read from a slow server has a client of its own, which ends its
      // connections with the last request.
      hangUp: (answer) async {
        if (pooled case final client?) await endIdle(client, answer);
      },
    );
  }

  /// What connections to the film at [address] bring, a session's or a plugin's
  /// address of this proxy (see [SpeedTrial]). [at] is the place that plays, from
  /// 0 to 1, and [lasts] how long the film is, if that is known.
  ///
  /// Null when that can't be told. Nothing changes by it: see [readsSlow].
  Future<TrialResult?> measure(
    Uri address, {
    required double at,
    Duration? lasts,
    Duration? within,
  }) {
    final source = _sourceAt(address);
    if (source == null) return Future.value();
    // What is read in pieces brings more than one connection does: a trial would
    // measure that.
    if (_several.wayOf(source) case final way?) {
      return Future.value(TrialResult.known(way));
    }
    // Two trials at once would measure each other.
    final server = SeveralReads.serverOf(source);
    if (_trials[server] case final runs?) return runs.found;
    final end = Completer<void>();
    final found = _measure(address, at, lasts, within, end.future).whenComplete(
      () {
        _trials.remove(server);
      },
    );
    _trials[server] = (found: found, end: end);
    return found;
  }

  /// Ends the trial that runs at [source]'s server, if one does: nobody wants to
  /// know any more.
  void endTrial(Uri source) {
    final end = _trials[SeveralReads.serverOf(source)]?.end;
    if (end != null && !end.isCompleted) end.complete();
  }

  Future<TrialResult?> _measure(
    Uri address,
    double at,
    Duration? lasts,
    Duration? within,
    Future<void> gone,
  ) async {
    final closes = _closes;
    final found = await _trial(
      address,
      at: at,
      lasts: lasts,
      within: within,
      gone: gone,
    );
    return closes == _closes ? found : null;
  }

  /// Ends the session [id]: its addresses answer 410 from then on, and what it
  /// still asks servers for ends at once.
  void closeSession(String id) {
    sessions.close(id);
    _single.leave(id);
    _several.leave(id);
  }

  /// From now on [source]'s server is read as [way] says, until [close].
  void readsSlow(Uri source, SlowWay way) => _several.add(source, way);

  /// Whether that still holds: it ends where it hasn't helped. [source] is a
  /// film that [lasts] so long, and is read by what it needs from now on.
  bool stillSlow(Uri source, Duration lasts) {
    _several.tell(source, lasts);
    return _several.knows(source);
  }

  /// The address on the web that [address], one of this proxy's, fetches by
  /// itself; null for any other.
  Uri? _sourceAt(Uri address) {
    if (_port == 0 || !'$address'.startsWith('http://127.0.0.1:$_port/')) {
      return null;
    }
    if (parseSessionAddress(address) case final target?) {
      if (!tokenMatches(target.token, token)) return null;
      final session = sessions.find(target.sessionId);
      return session == null || session.interceptor != null
          ? null
          : target.upstream;
    }
    final query = address.queryParameters;
    final url = query['url'];
    return address.path == '/proxy' &&
            tokenMatches(query['t'], token) &&
            url != null &&
            isProxyableUrl(url)
        ? parseAsWritten(url)
        : null;
  }

  /// Looks names up as [settings] say, from the next request on. A change
  /// forgets every answer, and which hosts are silent over IPv6, and leaves the
  /// idle connections behind. What is under way goes on, and follows its
  /// redirects.
  void setDns(DohSettings settings) {
    if (settings == _dns) return;
    _dns = settings;
    _resolver?.apply(settings);
    _connections = null;
    _byName.forget();
    // A client keeps the factory it has connected with.
    _sources.letGo();
  }

  /// The device is in another network. Which hosts were silent over IPv6 in the
  /// one before says nothing of this, and its idle connections are left behind.
  void changesNetwork() {
    _byName.forget();
    _sources.letGo();
  }

  ProxyStats stats() => ProxyStats(
    port: _port,
    sessions: sessions.length,
    requests: _requests,
    bytesOut: _bytesOut,
    manifests: _manifests,
    upstreamErrors: _upstreamErrors,
    relistens: _relistens,
  );

  /// Listens on a port the system picks, and gives it; 0 when it could not
  /// listen. It never throws.
  Future<int> bind() async {
    if (_port == 0) await _listen(0, _closes);
    return _port;
  }

  /// Listens on [port], 0 for any, and says whether it does now. Not when it
  /// was closed since [closes] was read.
  Future<bool> _listen(int port, int closes) async {
    if (closes != _closes) return false;
    final HttpServer server;
    try {
      server = await HttpServer.bind(_bindAddress, port);
    } on Object catch (error) {
      if (kDebugMode) {
        debugPrint('LocalProxyService: not listening: ${error.runtimeType}');
      }
      return false;
    }
    if (closes != _closes || _server != null) {
      await _end(server);
      return false;
    }
    _server = server;
    _port = server.port;
    if (kDebugMode) debugPrint('LocalProxyService: Started on port $_port');
    server.listen(
      _handleRequest,
      onError: (Object _) {},
      onDone: () {
        if (identical(_server, server)) unawaited(_reopening = _reopen());
      },
    );
    return true;
  }

  /// What [_reopen] did last, or is still doing.
  Future<void> _reopening = Future.value();

  /// The listener has ended and nobody closed it: the system took it. It is
  /// opened on the same port again, or the addresses that were handed out would
  /// lead nowhere; three tries, a second apart.
  Future<void> _reopen() async {
    _server = null;
    final closes = _closes;
    for (var again = 2; ; again--) {
      if (await _listen(_port, closes)) {
        _relistens++;
        return;
      }
      if (closes != _closes) return;
      if (again == 0) break;
      await Future<void>.delayed(const Duration(seconds: 1));
    }
    // Nobody can come any more. Who is still here would wait for good once the
    // isolate has gone: a dead one's sockets stay open.
    await close();
    onDown?.call();
  }

  /// The port that takes connections now; 0 when it doesn't listen. A listener
  /// that takes none, as after iOS has suspended the app, is replaced: on the
  /// same port, and if that can't be, on another.
  Future<int> checkListener() =>
      _looking ??= _look().whenComplete(() => _looking = null);

  Future<int>? _looking;

  Future<int> _look() async {
    await _reopening;
    final server = _server;
    if (server == null) return _port;
    final closes = _closes;
    try {
      final knock = await Socket.connect(
        _bindAddress,
        _port,
        timeout: const Duration(milliseconds: 500),
      );
      knock.destroy();
      return _port;
    } on Object {
      // Nobody is there.
    }
    if (!identical(server, _server)) {
      await _reopening;
      return _port;
    }
    _server = null;
    await _end(server);
    if (await _listen(_port, closes) || await _listen(0, closes)) {
      _relistens++;
    } else if (closes == _closes) {
      _port = 0;
    }
    return _port;
  }

  /// Closes [server] with its connections. One that iOS has taken may never say
  /// that it has closed, and nobody waits longer than a second for it.
  static Future<void> _end(HttpServer server) async {
    try {
      await server.close(force: true).timeout(const Duration(seconds: 1));
    } on Object catch (error) {
      if (kDebugMode) {
        debugPrint('LocalProxyService: shutdown error: ${error.runtimeType}');
      }
    }
  }

  /// Ends the listener as the system may, and not as [close] does.
  @visibleForTesting
  Future<void> debugDropListener() async {
    await _server?.close(force: true);
  }

  /// The cookies that the servers of the stream [key] set. The 32 jars used
  /// last are kept, until [close].
  SessionCookieJar jarFor(String key) {
    final jar = _jars.remove(key) ?? SessionCookieJar(_siteNow);
    if (_jars.length >= _maxJars) _jars.remove(_jars.keys.first);
    return _jars[key] = jar;
  }

  /// The servers that get the `Authorization` of the stream [key]. As many are
  /// kept as jars.
  TrustedServers trustedFor(String key) {
    final trusted = _trusted.remove(key) ?? TrustedServers();
    if (_trusted.length >= _maxJars) _trusted.remove(_trusted.keys.first);
    return _trusted[key] = trusted;
  }

  /// Stops listening, and lets go of the port, the sessions, the playlists, the
  /// cookies and the pooled clients. [bind] starts it anew.
  Future<void> close() async {
    final server = _server;
    _closes++;
    _server = null;
    _port = 0;
    sessions.clear();
    _playlists.clear();
    _jars.clear();
    _trusted.clear();
    _several.clear();
    _agents.clear();
    _single.clear();
    for (final reader in _streaming.toList()) {
      reader.destroy();
    }
    // Release the pooled keep-alive sockets too, otherwise they sit open for
    // the full idle timeout after the proxy is meant to be gone.
    final toEngine = _engineClient;
    _engineClient = null;
    unawaited(_resolver?.close());
    _resolver = null;
    _connections = null;
    _byName.forget();
    _sources.close();
    toEngine?.close(force: true);
    if (server != null) await _end(server);
  }

  /// Keeps [content], a playlist, to be served at `/<id>.m3u8`.
  void storePlaylist(String id, String content) {
    // Evict oldest entries if at capacity
    while (_playlists.length >= _maxPlaylists) {
      _playlists.remove(_playlists.keys.first);
    }

    _playlists[id] = content;
  }

  /// Allow-list for incoming request schemes / hosts. We only serve to
  /// the in-process player (which connects to 127.0.0.1) — any request from
  /// another origin would mean a local web page is trying to scrape our
  /// stream URLs (audit B4). Returning false → 403 in the handler.
  bool _isAllowedOrigin(HttpRequest request) {
    // Only accept loopback connections at the socket level. The Dart
    // HttpServer is already bound to loopbackIPv4, but we double-check the
    // remote address here in case future code binds to anyAddress.
    final remote = request.connectionInfo?.remoteAddress;
    if (remote == null) return false;
    if (remote.isLoopback) return true;
    // Fail closed.
    return false;
  }

  /// Closes [request]'s connection when its reader has reset it, and says
  /// whether it did. `HttpServer` tells nobody of a reset that comes before
  /// the answer: the first write would wait for ever, and hold on to the
  /// source it writes from.
  bool _closeIfReset(HttpRequest request) {
    if (request.connectionInfo != null) return false;
    request.response.deadline = Duration.zero;
    return true;
  }

  /// Answers [request] with [status] and nothing else.
  void _refuse(HttpRequest request, int status) {
    if (_closeIfReset(request)) return;
    request.response.statusCode = status;
    unawaited(request.response.close());
  }

  /// Answers [request] that its source gave no answer, or none that can go on.
  void _failed(HttpRequest request, Object error) {
    if (error is OneAtATime) {
      return _refuse(request, HttpStatus.tooManyRequests);
    }
    if (error is StillRefused) return _refuse(request, HttpStatus.forbidden);
    _upstreamErrors++;
    // The error's text may name the address, or hold a header.
    if (kDebugMode) debugPrint('[PROXY] 502: ${error.runtimeType}');
    _refuse(request, HttpStatus.badGateway);
  }

  /// Answers [request] with what its response says by now, at once, and then
  /// with [body], which this reads or cancels in any case. Without a length in
  /// the response the body goes out in chunks.
  ///
  /// dart:io keeps a head back until the first byte of its body, and whoever
  /// asked would wait for a slow source twice over. Nothing but
  /// [HttpResponse.detachSocket] brings the head out, so a body goes over its
  /// reader's bare connection, which takes no other request.
  ///
  /// When [body] fails or is silent for [upstreamIdleTimeout], the connection
  /// is cut short of the length or the last chunk, which tells the reader, and
  /// the error thrown. A reader who leaves ends [body] at once, and that is no
  /// error.
  Future<void> _send(HttpRequest request, Stream<List<int>> body) async {
    final response = request.response;
    // With neither a length nor chunks, half a body would look whole. HTTP/1.0
    // has no chunks.
    final chunked =
        response.contentLength < 0 && request.protocolVersion != '1.0';
    response.headers.chunkedTransferEncoding = chunked;
    final reset = _closeIfReset(request);
    if (reset || request.method == 'HEAD' || response.contentLength == 0) {
      unawaited(body.listen(null).cancel());
      if (!reset) await response.close();
      return;
    }
    // Nothing may be awaited between that look and this, which writes the head.
    response.persistentConnection = false;
    final reader = await response.detachSocket();
    if (request.connectionInfo == null) {
      // The reader has reset it just then, and will not be heard of again.
      unawaited(body.listen(null).cancel());
      return reader.destroy();
    }
    _streaming.add(reader);
    // Its end comes in any case, from the reader or from destroy().
    reader.listen(
      null,
      onError: (_) {},
      onDone: () {
        // It cancels the body too.
        reader.destroy();
        _streaming.remove(reader);
      },
    );
    final pieces = body.timeout(upstreamIdleTimeout).map((piece) {
      _bytesOut += piece.length;
      return piece;
    });
    try {
      await reader.addStream(chunked ? _chunks.bind(pieces) : pieces);
      // Our side alone. While the player is paused, the last of the body waits
      // in the system's buffers, and a system drops that, within two minutes
      // on a Mac, from a connection that nobody holds any more.
      unawaited(reader.close());
    } on Object catch (error) {
      reader.destroy();
      // That error is a reader's leaving. No source's body has it.
      if (error is! SocketException) rethrow;
    }
  }

  /// Puts a body into HTTP's chunks, the last of which says that it is whole.
  static final StreamTransformer<List<int>, List<int>> _chunks =
      StreamTransformer.fromHandlers(
        handleData: (piece, out) {
          // One with nothing in it would be the last.
          if (piece.isEmpty) return;
          out
            ..add(ascii.encode('${piece.length.toRadixString(16)}\r\n'))
            ..add(piece)
            ..add(const [13, 10]);
        },
        handleDone: (out) => out
          ..add(ascii.encode('0\r\n\r\n'))
          ..close(),
      );

  Future<void> _handleRequest(HttpRequest request) async {
    try {
      // Reject any non-loopback caller — defence-in-depth on top of the
      // loopback bind. Audit B4.
      if (!_isAllowedOrigin(request)) {
        request.response.statusCode = HttpStatus.forbidden;
        unawaited(request.response.close());
        return;
      }

      _requests++;
      final path = request.uri.path;

      // SESSIONS: the token is in the path.
      if (path.startsWith('/s/')) {
        await _handleSessionRequest(request);
        return;
      }

      // OUTLET: the engine's alone, with a token of its own.
      if (path == '/out') {
        await _handleOutletRequest(request);
        return;
      }

      // Every route that fetches or serves media wants this launch's token:
      // without it any app on the device could fetch through the proxy.
      final routed =
          path == '/proxy' || (path.length > 1 && path.endsWith('.m3u8'));
      if (routed && !tokenMatches(request.uri.queryParameters['t'], token)) {
        request.response.statusCode = HttpStatus.forbidden;
        unawaited(request.response.close());
        return;
      }

      // PROXY HANDLER
      if (path == '/proxy') {
        await _handleProxyRequest(request);
        return;
      }

      // M3U8 HANDLER
      // Expected path: /<uuid>.m3u8
      if (path.length > 1 && path.endsWith('.m3u8')) {
        await _handlePlaylistRequest(request, path);
        return;
      }

      request.response.statusCode = HttpStatus.notFound;
      unawaited(request.response.close());
    } catch (e) {
      if (kDebugMode) {
        debugPrint("LocalProxyService: Server Error: ${e.runtimeType}");
      }
      try {
        request.response.statusCode = HttpStatus.internalServerError;
        unawaited(request.response.close());
      } catch (e) {
        if (kDebugMode) {
          debugPrint(
            'LocalProxyService._handleRequest: error response failed: ${e.runtimeType}',
          );
        }
      }
    }
  }
}
