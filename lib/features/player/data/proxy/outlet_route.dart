part of 'proxy_server.dart';

/// The outlet, `/out`: where the engine's requests for a stream leave, so that
/// the app's own TLS, DNS and redirects serve them.
///
/// The engine's endpoint asks here for what an extension's interceptor has
/// made of a GET or a HEAD: the address in `X-Sky-Url`, the headers in
/// `X-Sky-Headers`. The site gets just that, as OkHttp would send it: no agent
/// of the app's, no cookie kept, twenty redirects at most.
///
/// Two kinds of cookies don't follow every redirect: those that `X-Sky-Secure`
/// names (packed as the headers are) go over https alone, and one that a server
/// set in the session `X-Sky-Session` goes only where that session sends it. A
/// session that is gone is a 410: nobody could tell its cookies any more.
///
/// It fetches any http(s) address, one on this device or its network too,
/// since extensions do that in CloudStream. [ProxyServer.outletToken] is the
/// only gate, so it is looked at before anything else.
///
/// What the site says goes back inside `X-Sky-Headers`. On the answer itself
/// `Content-Encoding`, `Set-Cookie` or `Location` would make OkHttp act on
/// them; it has the site's status and body alone, and `X-Sky-Final-Url`, by
/// which the engine tells a site's 403 from the outlet's own.
extension _OutletRoute on ProxyServer {
  Future<void> _handleOutletRequest(HttpRequest request) async {
    if (!tokenMatches(_only(request, 'x-sky-token'), outletToken)) {
      return _refuse(request, HttpStatus.forbidden);
    }
    if (request.method != 'GET' && request.method != 'HEAD') {
      return _refuse(request, HttpStatus.methodNotAllowed);
    }
    final url = _only(request, 'x-sky-url');
    final headers = _pairs(request, 'x-sky-headers');
    final secure = _pairs(request, 'x-sky-secure');
    if (url == null ||
        !_visibleAscii.hasMatch(url) ||
        !isProxyableUrl(url) ||
        headers == null ||
        secure == null) {
      return _refuse(request, HttpStatus.badRequest);
    }

    final named = request.headers['x-sky-session'];
    if (named != null && named.length > 1) {
      return _refuse(request, HttpStatus.badRequest);
    }
    final session = named == null ? null : sessions.find(named.single);
    if (named != null && session == null) {
      return _refuse(request, HttpStatus.gone);
    }

    UpstreamAnswer? answer;
    try {
      answer = await fetchUpstream(
        _toSources,
        method: request.method,
        uri: parseAsWritten(url)!,
        headersFor: (hop) => _withCookies(headers, (cookie) {
          if (secure.contains(cookie) && !hop.isScheme('https')) return null;
          return session == null ? cookie : session.asSentTo(hop, cookie);
        }),
        maxRedirects: 20,
        keepSpelling: true,
        ignoreUserInfo: true,
        within: upstreamIdleTimeout,
      );
      final site = answer.response;
      final status = site.statusCode;
      final length =
          status == HttpStatus.noContent || status == HttpStatus.notModified
          ? 0
          : site.contentLength;
      request.response.statusCode = status;
      request.response.headers
        ..clear()
        ..set('X-Sky-Final-Url', '${answer.finalUri}')
        ..set('X-Sky-Headers', _packed(site.headers))
        // Without a length this throws for an HTTP/1.0 reader, who knows no
        // chunks and couldn't tell half a body from a whole one.
        ..contentLength = length;
    } on Object catch (error) {
      if (kDebugMode) debugPrint('[OUT] 502: ${error.runtimeType}');
      unawaited(answer?.body.listen(null).cancel());
      // This one is the outlet's own.
      request.response.headers.clear();
      return _refuse(request, HttpStatus.badGateway);
    }
    try {
      await _send(request, answer.body);
    } on Object catch (error) {
      // The source broke off or fell silent, and the engine was told.
      if (kDebugMode) debugPrint('[OUT] cut: ${error.runtimeType}');
    }
  }

  /// All an address is made of on the wire. Any other letter stands for a byte
  /// that dart:io has read in its own way.
  static final RegExp _visibleAscii = RegExp(r'^[\x21-\x7e]+$');

  /// The one value of [request]'s header [name]; null when it has none or
  /// several.
  static String? _only(HttpRequest request, String name) =>
      switch (request.headers[name]) {
        [final value] => value,
        _ => null,
      };

  /// [headers] with each cookie as [sent] gives it, or without it. A `Cookie`
  /// in which none changes is as it was written.
  static List<(String, String)> _withCookies(
    List<(String, String)> headers,
    (String, String)? Function((String, String) cookie) sent,
  ) {
    final left = <(String, String)>[];
    for (final (name, value) in headers) {
      final cookies = name.toLowerCase() == HttpHeaders.cookieHeader
          ? cookiePairs(value)
          : const <(String, String)>[];
      final now = [for (final cookie in cookies) sent(cookie)];
      if (listEquals(now, cookies)) {
        left.add((name, value));
        continue;
      }
      final others = [
        for (final cookie in now)
          if (cookie != null) '${cookie.$1}=${cookie.$2}',
      ];
      if (others.isNotEmpty) left.add((name, others.join('; ')));
    }
    return left;
  }

  /// The pairs in [request]'s header [name]: none without it, and null when it
  /// can't be read or came more than once.
  static List<(String, String)>? _pairs(HttpRequest request, String name) =>
      switch (request.headers[name]) {
        null => const [],
        [final packed] => _unpacked(packed),
        _ => null,
      };

  /// Reads `X-Sky-Headers`, a JSON list of `[name, value]` pairs in base64url,
  /// with padding or without; null when [packed] isn't that.
  static List<(String, String)>? _unpacked(String packed) {
    try {
      final pairs = jsonDecode(
        utf8.decode(base64Url.decode(base64Url.normalize(packed))),
      );
      if (pairs is! List<Object?>) return null;
      return [
        for (final pair in pairs)
          switch (pair) {
            [final String name, final String value] => (name, value),
            _ => throw const FormatException('Not a name and a value'),
          },
      ];
    } on FormatException {
      return null;
    }
  }

  /// Writes [headers] as [_unpacked] reads them, with padding, as okio's
  /// `base64Url()` does. A header that came twice is two pairs.
  static String _packed(HttpHeaders headers) {
    final pairs = <List<String>>[];
    headers.forEach((name, values) {
      for (final value in values) {
        pairs.add([name, _textOf(value)]);
      }
    });
    return base64Url.encode(utf8.encode(jsonEncode(pairs)));
  }

  /// The text of a header's [value], which dart:io gives with a letter for
  /// every byte: UTF-8 where it is that, else the Latin-1 it looks like.
  static String _textOf(String value) {
    try {
      return utf8.decode(latin1.encode(value));
    } on FormatException {
      return value;
    }
  }
}
