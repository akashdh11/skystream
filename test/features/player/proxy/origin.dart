// A loopback origin for the proxy's tests. It records every request it gets.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

/// One request the origin got. Header names are lower case, as dart:io gives
/// them; a header that came twice has both values, joined with a comma.
typedef Seen = ({
  String method,
  String path,
  String query,
  Map<String, String> headers,
});

final class Origin {
  Origin._(this._server);

  /// Starts an origin. [handler] answers each request; the response is closed
  /// for it.
  static Future<Origin> start(
    FutureOr<void> Function(HttpRequest request, Origin origin) handler,
  ) async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final origin = Origin._(server);
    server.listen(
      (request) async {
        final headers = <String, String>{};
        request.headers.forEach(
          (name, values) => headers[name] = values.join(', '),
        );
        origin.seen.add((
          method: request.method,
          path: request.uri.path,
          query: request.uri.query,
          headers: headers,
        ));
        try {
          await handler(request, origin);
        } finally {
          try {
            await request.response.close();
          } on Object {
            // The client hung up.
          }
        }
      },
      // A TLS client that knocks, or a connection cut in the middle.
      onError: (Object _) {},
    );
    return origin;
  }

  final HttpServer _server;

  /// Every request, in the order they came.
  final List<Seen> seen = [];

  int get port => _server.port;

  /// This origin's address for [path].
  String url(String path) => 'http://127.0.0.1:$port$path';

  /// The requests for [path], in order.
  List<Seen> at(String path) => [
    for (final s in seen)
      if (s.path == path) s,
  ];

  Future<void> close() => _server.close(force: true);
}

/// Answers [request] with [body], a String or bytes.
void answer(
  HttpRequest request,
  Object body, {
  int status = 200,
  String type = 'application/octet-stream',
  Map<String, String> headers = const {},
}) {
  final bytes = body is String ? utf8.encode(body) : body as List<int>;
  request.response
    ..statusCode = status
    ..headers.set(HttpHeaders.contentTypeHeader, type)
    ..headers.contentLength = bytes.length;
  headers.forEach(request.response.headers.add);
  request.response.add(bytes);
}

/// Asks [url] with a client of its own, so the test's connections are never
/// the proxy's. It follows no redirect. `bytes` is the body as it came, `body`
/// the same as text.
Future<({int status, String body, List<int> bytes, HttpHeaders headers})> fetch(
  String url, {
  Map<String, String> headers = const {},
  String method = 'GET',
}) async {
  final client = HttpClient()..findProxy = (_) => 'DIRECT';
  try {
    final request = await client.openUrl(method, Uri.parse(url));
    request.followRedirects = false;
    headers.forEach(request.headers.set);
    final response = await request.close();
    final bytes = await response.expand((chunk) => chunk).toList();
    return (
      status: response.statusCode,
      body: utf8.decode(bytes, allowMalformed: true),
      bytes: bytes,
      headers: response.headers,
    );
  } finally {
    client.close(force: true);
  }
}

/// The addresses in a rewritten playlist, in order: its address lines, and its
/// `URI="…"` values.
List<Uri> addressesIn(String playlist) => [
  for (final line in playlist.split('\n').map((line) => line.trim()))
    if (line.startsWith('#'))
      for (final match in RegExp('URI="([^"]+)"').allMatches(line))
        Uri.parse(match[1]!)
    else if (line.isNotEmpty)
      Uri.parse(line),
];
