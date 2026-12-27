part of 'proxy_server.dart';

/// What a server says for its own address, and nothing that the player should
/// act on for the proxy's. Its cookies are in the session's jar.
const Set<String> _ofTheServer = {
  'access-control-allow-origin',
  'alt-svc',
  'clear-site-data',
  'link',
  'location',
  'nel',
  'refresh',
  'report-to',
  'set-cookie',
  'strict-transport-security',
  // The engine's word, for the proxy.
  'x-sky-final-url',
};

/// A session's addresses, `/s/<token>/<session>/<the source's address>`: the
/// source's headers go with every request, its `Authorization` to
/// [TrustedServers] alone, its manifests lead back here, and everything else is
/// as the source has it. The source may be a playlist that the proxy holds
/// itself: that one isn't fetched.
extension _SessionRoute on ProxyServer {
  Future<void> _handleSessionRequest(HttpRequest request) async {
    final target = parseSessionAddress(request.uri);
    if (target == null || !tokenMatches(target.token, token)) {
      return _refuse(request, HttpStatus.forbidden);
    }
    // An engine reports this one as a link that has expired, and the app then
    // asks for the link again.
    final session = sessions.find(target.sessionId);
    if (session == null) return _refuse(request, HttpStatus.gone);
    if (request.method != 'GET' && request.method != 'HEAD') {
      return _refuse(request, HttpStatus.methodNotAllowed);
    }
    if (_isOwnPlaylist(target.upstream)) {
      final playlist = _playlists[_playlistId(target.upstream.path)];
      // It has let go of it. A new link brings a new one.
      if (playlist == null) return _refuse(request, HttpStatus.gone);
      return _givePlaylist(
        request,
        // Made safe first: its address, which a tag may ask about, has the
        // token in it.
        () => _underSession(
          session,
          ManifestKind.hls,
          safeHls(playlist),
          target.upstream,
        ),
      );
    }
    // A subtitle's refusal says nothing of the film, nor does a trial's: that
    // one may have been a request too many.
    final asked =
        session.isSubtitle(target.upstream) ||
            request.headers[tryHeader] != null
        ? AskedSource.untried()
        : _agents.sourceOf(session.id);
    final SourceAnswer source;
    try {
      source = await _answerFor(session, target.upstream, request, asked);
    } on InterceptorGone {
      return _refuse(request, HttpStatus.gone);
    } on Object catch (error) {
      return _failed(request, error);
    }
    // The player hears what the source says, and nothing of dart:io's.
    request.response.headers.clear();
    await _relay(
      request,
      source.answer,
      head: source.head,
      asked: asked,
      stays: _ofTheServer,
      rewrite: (kind, text, base) => _underSession(session, kind, text, base),
    );
  }

  /// What the source, or the engine for it, answers the player's [request] for
  /// [asked]. [known] is what is known of the source.
  Future<SourceAnswer> _answerFor(
    ProxySession session,
    Uri asked,
    HttpRequest request,
    AskedSource known,
  ) async {
    List<(String, String)> headersFor(Uri hop) => session.headersFor(
      hop,
      asked: asked,
      range: request.headers[HttpHeaders.rangeHeader]?.first,
      ifRange: request.headers[HttpHeaders.ifRangeHeader]?.first,
    );

    final interceptor = session.interceptor;
    if (interceptor == null) {
      return _fetch(
        SourceRequest(
          method: request.method,
          uri: asked,
          headersFor: headersFor,
          onSetCookie: session.jar.store,
          keepSpelling: true,
          patience: upstreamIdleTimeout,
        ),
        stream: session.id,
        inPieces: request.method == 'GET',
        asked: known,
        mayName: !session.holdsAgent(asked),
        isTry: request.headers[tryHeader] != null,
        isFile: session.isFile(asked),
      );
    }
    final answer = await fetchIntercepted(
      _toEngine,
      route: interceptor,
      outlet: '$_port $outletToken',
      session: session.id,
      method: request.method,
      uri: session.asWritten(asked),
      headers: session.lend(headersFor(asked), asked: asked),
      patience: interceptorTimeout,
    );
    final cookies = answer.response.headers[HttpHeaders.setCookieHeader];
    if (cookies != null) session.jar.store(answer.finalUri, cookies);
    return (answer: answer, head: null);
  }

  /// The manifest [text], which came from [base], with its addresses below
  /// [session]'s prefix.
  String _underSession(
    ProxySession session,
    ManifestKind kind,
    String text,
    Uri base,
  ) {
    final trusted = session.trusted;
    final vouches = trusted != null && trusted.contains(base);
    String through(Uri absolute) {
      if (vouches) trusted.add(absolute);
      return sessionAddress(
        port: _port,
        token: token,
        sessionId: session.id,
        upstream: absolute,
      );
    }

    String? throughText(String absolute) {
      if (vouches) {
        if (serverOfText(absolute) case final server?) trusted.add(server);
      }
      return sessionAddressOfText(
        port: _port,
        token: token,
        sessionId: session.id,
        absolute: absolute,
      );
    }

    return kind == ManifestKind.dash
        ? rewriteDash(
            text,
            base: base,
            through: through,
            throughText: throughText,
          )
        : rewriteHls(
            text,
            base: base,
            through: (absolute, {required segment}) => through(absolute),
            throughText: throughText,
          );
  }
}
