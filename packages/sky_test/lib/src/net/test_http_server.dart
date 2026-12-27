import 'dart:async';
import 'dart:io';

/// One request a [TestHttpServer] received.
class RecordedRequest {
  const RecordedRequest({
    required this.method,
    required this.path,
    required this.headers,
  });

  /// The HTTP method as the client sent it, such as `GET`.
  final String method;

  /// The request path without its query, such as `/dns-query`.
  final String path;

  /// The request's headers by lower-case name, read-only. A header sent more
  /// than once is joined with `, `.
  final Map<String, String> headers;

  @override
  String toString() => '$method $path $headers';
}

/// A real HTTP server on the loopback interface, for tests that need bytes on
/// a socket: the app's own client against a gzip body, a DoH answer, a host
/// that never replies.
///
/// A route is an exact path ([route]), or every path under a prefix
/// ([routeUnder]). A request for a path nobody routed answers 404. Every
/// request is recorded, routed or not.
class TestHttpServer {
  TestHttpServer._(this._server) {
    _server.listen((request) => unawaited(_serve(request)));
  }

  /// Starts a server on the IPv4 loopback address, on a port the system picks.
  static Future<TestHttpServer> start() async =>
      TestHttpServer._(await HttpServer.bind(InternetAddress.loopbackIPv4, 0));

  final HttpServer _server;
  final Map<String, Future<void> Function(HttpRequest request)> _routes = {};
  final Map<String, Future<void> Function(HttpRequest request)> _under = {};
  final List<RecordedRequest> _requests = [];

  /// Where the server listens: `http://127.0.0.1:<port>/`.
  Uri get base => Uri(
    scheme: 'http',
    host: _server.address.address,
    port: _server.port,
    path: '/',
  );

  /// Answers requests for [path] (such as `/dns-query`, query ignored) with
  /// [handler], which writes the response and closes it. A later route for the
  /// same path replaces the earlier one.
  void route(String path, Future<void> Function(HttpRequest request) handler) {
    assert(path.startsWith('/'), 'A route path starts with "/", not "$path".');
    _routes[path] = handler;
  }

  /// Answers requests for every path that starts with [prefix] (such as
  /// `/catalog/`) and has no [route] of its own with [handler], which writes
  /// the response and closes it. A path under two prefixes takes the one that
  /// was routed first.
  void routeUnder(
    String prefix,
    Future<void> Function(HttpRequest request) handler,
  ) {
    assert(
      prefix.startsWith('/') && prefix.endsWith('/'),
      'A prefix starts and ends with "/".',
    );
    _under[prefix] = handler;
  }

  /// Every request received so far, in the order it arrived.
  List<RecordedRequest> get requests => List.unmodifiable(_requests);

  /// Stops listening and drops the connections still open.
  Future<void> close() async {
    await _server.close(force: true);
  }

  Future<void> _serve(HttpRequest request) async {
    final headers = <String, String>{};
    request.headers.forEach((name, values) {
      headers[name] = values.join(', ');
    });
    final path = request.uri.path;
    _requests.add(
      RecordedRequest(
        method: request.method,
        path: path,
        headers: Map.unmodifiable(headers),
      ),
    );
    final handler = _routes[path] ?? _handlerUnder(path);
    if (handler == null) {
      request.response.statusCode = HttpStatus.notFound;
      await request.response.close();
      return;
    }
    await handler(request);
  }

  Future<void> Function(HttpRequest request)? _handlerUnder(String path) {
    for (final MapEntry(key: prefix, value: handler) in _under.entries) {
      if (path.startsWith(prefix)) return handler;
    }
    return null;
  }
}
