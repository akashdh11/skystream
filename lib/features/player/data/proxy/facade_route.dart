part of 'proxy_server.dart';

/// What a source's answer to a plugin's address doesn't tell the player. A
/// `Location` is one that led to no web address, and the player would go there
/// past the proxy.
const Set<String> _notForThePlayer = {
  'access-control-allow-origin',
  'location',
};

/// What the server does for a plugin's address: `/proxy?url=…`, fetched with
/// the headers and the cookie rules the address carries. A playlist's own
/// addresses come back the same way, and a DASH manifest's through a session
/// with the same rules. And the inline playlists it holds.
extension _FacadeRoute on ProxyServer {
  Future<void> _handlePlaylistRequest(HttpRequest request, String path) async {
    final playlist = _playlists[_playlistId(path)];
    if (playlist == null) return _refuse(request, HttpStatus.notFound);
    _givePlaylist(request, () => safeHls(playlist));
  }

  String _playlistId(String path) => path.substring(1).replaceAll('.m3u8', '');

  /// Whether [address] is one that this proxy gave a playlist it holds
  /// ([inlineAddress]). It doesn't ask for the port, which may have changed when
  /// the session was opened: the token says whose address it is.
  bool _isOwnPlaylist(Uri address) =>
      address.isScheme('http') &&
      address.host == '127.0.0.1' &&
      address.path.endsWith('.m3u8') &&
      tokenMatches(address.queryParameters['t'], token);

  /// Answers [request] with a playlist that the proxy holds, as [write] makes
  /// it for the player.
  void _givePlaylist(HttpRequest request, String Function() write) {
    final String content;
    try {
      content = write();
    } on FormatException catch (error) {
      return _failed(request, error);
    }
    request.response.headers.contentType = ContentType(
      'application',
      'vnd.apple.mpegurl',
      charset: 'utf-8',
    );
    // Scope CORS to the local proxy origin. The player requests these
    // in-process; no legitimate cross-origin browser should be hitting
    // these URLs. Audit B4.
    request.response.headers.add(
      'Access-Control-Allow-Origin',
      'http://127.0.0.1:$_port',
    );
    request.response.add(utf8.encode(content));
    unawaited(request.response.close());
  }

  Future<void> _handleProxyRequest(HttpRequest request) async {
    final query = request.uri.queryParameters;
    final targetUrl = query['url'];
    if (targetUrl == null) return _refuse(request, HttpStatus.badRequest);

    // Scheme / shape validation — block file://, javascript:, data: and any
    // other non-network scheme that a malicious plugin could embed in a
    // stream URL it returns to us. Audit B4.
    if (!isProxyableUrl(targetUrl)) {
      if (kDebugMode) {
        debugPrint("[PROXY] Rejecting a non-proxyable URL");
      }
      return _refuse(request, HttpStatus.badRequest);
    }

    if (kDebugMode) debugPrint("[PROXY] Incoming Request");

    final stickyHeaders = stickyHeadersOf(query['h']);
    final options = optionsOf(query['o']);
    final clearance = clearanceNamesOf(query['c']);
    // A playlist's addresses carry the same two, and so get its cookies.
    final stream = '${query['h']}|${query['o']}';
    final jar = jarFor(stream);
    // The player sends what the plugin gave it beside the address, to whatever
    // a playlist names too. The address's own counts more.
    final playersOwn = request.headers[HttpHeaders.authorizationHeader];
    final servers = stickyHeaders.keys.any(isAuthorization)
        ? trustedFor('${query['h']}')
        : playersOwn == null
        ? null
        : trustedFor('${query['h']}|$playersOwn');

    // A playlist is read whole, whatever range the player asks for.
    final isRequestM3u8 = targetUrl.toLowerCase().contains(".m3u8");

    final requested = parseAsWritten(targetUrl)!;
    final player = <String, List<String>>{};
    request.headers.forEach((name, values) => player[name] = values);
    final isTry = player.remove(tryHeader) != null;
    if (!query.containsKey('n')) servers?.add(requested);
    final trusted = servers?.contains(requested) ?? true;
    if (!trusted) player.remove(HttpHeaders.authorizationHeader);

    // Several films may come with the same headers, so what a playlist names
    // says which film it is of.
    final film = query['f'] ?? Object.hash(stream, targetUrl).toRadixString(36);
    // A trial may be refused for being a request too many.
    final asked = isTry
        ? AskedSource.untried()
        : _agents.sourceOf('film $film');
    final holdsAgent =
        clearance.isNotEmpty ||
        holdsCheckCookie(stickyHeaders) ||
        holdsCheckCookie({
          HttpHeaders.cookieHeader:
              player[HttpHeaders.cookieHeader]?.join(';') ?? '',
        });

    final SourceAnswer source;
    try {
      source = await _fetch(
        // A GET for a HEAD too, which some sites refuse.
        SourceRequest(
          uri: requested,
          headersFor: (hop) => facadeHeaders(
            player: player,
            sticky: trusted
                ? stickyHeaders
                : withoutAuthorization(stickyHeaders),
            options: options,
            clearance: clearance,
            jar: jar,
            siteOf: siteOf,
            requested: requested,
            hop: hop,
            stripRange: isRequestM3u8,
          ),
          onSetCookie: jar.store,
          patience: upstreamIdleTimeout,
        ),
        stream: stream,
        inPieces: request.method == 'GET' && !isRequestM3u8,
        asked: asked,
        mayName: !holdsAgent,
        isTry: isTry,
        // What a playlist names is a part of its film.
        isFile: !isRequestM3u8 && !query.containsKey('f'),
      );
    } on Object catch (error) {
      return _failed(request, error);
    }
    final (:answer, :head) = source;
    if (kDebugMode) {
      debugPrint("[PROXY] Response Status: ${answer.response.statusCode}");
    }

    await _relay(
      request,
      answer,
      head: head,
      asked: asked,
      stays: _notForThePlayer,
      mendsRange: true,
      alsoHls: _isM3u8(answer.response, targetUrl) ? _isSloppyM3u8 : null,
      // Scope CORS to local proxy origin only — see _handlePlaylistRequest.
      allowedOrigin: 'http://127.0.0.1:$_port',
      rewrite: (kind, text, base) {
        if (kind == ManifestKind.hls) {
          return _underPlugin(
            text,
            base,
            stickyHeaders,
            options,
            clearance,
            requested,
            servers: servers,
            film: film,
          );
        }
        // A template of DASH's fills its addresses in by itself, so they need
        // a prefix, which a plugin's address has none of.
        final session = sessions.openKeyed(
          '${requested.origin}|${query['h']}|${query['o']}|${query['c']}',
          () => ProxySessionSpec(
            source: requested,
            headers: stickyHeaders,
            plugin: (options: options, clearance: clearance),
          ),
          jar: jar,
          trusted: servers,
        );
        // One from before [servers] were forgotten has its own.
        if (trusted) session.trusted?.add(requested);
        // It may have had another film before.
        if (!isTry) _agents.isNow(session.id, asked);
        return _underSession(session, kind, text, base);
      },
    );
  }

  bool _isM3u8(HttpClientResponse response, String url) {
    // dart:io's `contentType` throws at a quote that nobody closed.
    final mimeType = headerOf(response, 'content-type').split(';').first.trim();
    final lowerUrl = url.toLowerCase();
    return (mimeType == "application/vnd.apple.mpegurl" ||
        mimeType == "application/x-mpegurl" ||
        mimeType == "audio/x-mpegurl" ||
        mimeType == "video/x-mpegurl" ||
        lowerUrl.contains(".m3u8") ||
        lowerUrl.contains(".m3u") ||
        lowerUrl.contains("play.php") ||
        lowerUrl.contains("index.php") ||
        lowerUrl.contains("playlist.php"));
  }

  /// The playlist [text], which came from [base], with its addresses made this
  /// route's own. One that the [clearance] of [requested] doesn't reach goes
  /// without it. What it names joins [servers] when [base] is one of them, and
  /// says that it doesn't when not. All of it is of [film].
  String _underPlugin(
    String text,
    Uri base,
    Map<String, String> stickyHeaders,
    ProxyOptions? options,
    List<String> clearance,
    Uri requested, {
    required TrustedServers? servers,
    required String film,
  }) {
    final vouches = servers?.contains(base) ?? true;
    // A redirect often leads to an address without the query that the site
    // wants to see with its segments.
    final query = base.query.isEmpty && base.host == requested.host
        ? requested.query
        : base.query;
    return rewriteHls(
      text,
      base: base,
      through: (absolute, {required segment}) {
        if (vouches) servers?.add(absolute);
        // Generic Mirror Security: If the resolved URL is relative (same host) OR on a mirror host
        // and has no query, it MUST inherit the query params from the parent playlist.
        final isHostMatch =
            options != null &&
            options.mirrorHosts.any(
              (host) => mirrorHostMatches(absolute.host, host),
            );
        final inherits =
            absolute.query.isEmpty &&
            query.isNotEmpty &&
            (absolute.host == base.host || isHostMatch);
        final target = inherits
            ? resolveAsWritten(absolute, '?$query') ?? absolute
            : absolute;
        final proxyUrl = facadeAddress(
          port: _port,
          token: token,
          target: '$target',
          headers: stickyHeaders,
          options: options,
          clearanceCookies: clearanceBelow(
            absolute,
            asked: requested,
            names: clearance,
            siteOf: siteOf,
          ),
          trusted: vouches,
          film: film,
        );
        // FFmpeg's HLS demuxer calls av_match_ext(url, allowed_extensions) on
        // segment URLs. It uses strrchr(url, '.') to extract the extension, so
        // the LAST dot in the full proxy URL string determines what extension
        // FFmpeg sees. Without this suffix the last dot lands inside the
        // percent-encoded CDN path (e.g. ...5795_000.js%3Fin%3D...&h=BASE64)
        // giving an extension like "js%3F..." which matches nothing.
        // Appending &_ext=.ts makes strrchr find ".ts" — which IS in FFmpeg's
        // default allowed_extensions whitelist. Audio rendition segments skip
        // this check (separate child AVFormatContext path), explaining why audio
        // worked but video was silently blocked.
        // The proxy ignores _ext.
        return segment ? '$proxyUrl&_ext=.ts' : proxyUrl;
      },
    );
  }

  /// Whether an answer whose type or address says playlist is one, though it
  /// doesn't start with `#EXTM3U`: [looked] is what is known of it.
  bool _isSloppyM3u8(List<int> looked) {
    final text = visibleText(looked);
    final at = text.indexOf('#EXT');
    if (at >= 0 && at < 50) return true;
    if (!text.startsWith('#')) return false;
    // Comments, and more of them than were looked at. One in nine bytes of an
    // encrypted film is a control character, and hardly one of a text.
    bool isControl(int byte) =>
        byte < 0x20 && !const [9, 10, 13].contains(byte);
    return at >= 0 ||
        looked.length >= _Relay._longestLook &&
            looked.where(isControl).length < looked.length ~/ 20;
  }
}
