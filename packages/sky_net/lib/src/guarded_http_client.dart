import 'dart:async';
import 'dart:io';

/// [client], made to let go of a connection that comes after the caller has
/// given up on it.
///
/// dio's `IOHttpClientAdapter` sets the client's `connectionTimeout` before
/// each request, calls `openUrl`, and waits for it at most that long. When the
/// time is up it fails the request and never looks at that call again. But
/// the call goes on. A connection held up in the connection factory (by the
/// wait for the DoH settings, or a slow lookup), or a request queued behind
/// `maxConnectionsPerHost` for a free connection, still gets its connection
/// in the end. dart:io hands it over in an `HttpClientRequest` that nobody
/// sends or aborts, and the connection stays taken until the client is closed.
/// Each one takes one of the host's places in the pool for good. Once they are
/// all taken, every request to that host fails with a connection timeout.
///
/// The client this returns times `open` and `openUrl` itself, against the
/// `connectionTimeout` set when they are called:
///
/// * When that runs out, the call fails with a [SocketException] whose message
///   says the connection timed out. dio reports it as a connection timeout,
///   with the exception as the error.
/// * A request that comes after that is aborted at once. It was never sent,
///   and aborting it closes its connection, which frees the place for the next
///   request. A failure that comes after that is dropped, because nobody is
///   waiting for it.
/// * With no `connectionTimeout`, or one that is not positive, the calls are
///   [client]'s own, with no timer.
///
/// `get`, `getUrl`, `post` and the other shortcuts go through the guarded
/// `open` and `openUrl`, as dart:io's own shortcuts do. Every other member is
/// [client]'s.
HttpClient guardedHttpClient(HttpClient client) => _GuardedHttpClient(client);

class _GuardedHttpClient implements HttpClient {
  _GuardedHttpClient(this._inner);

  final HttpClient _inner;

  @override
  Future<HttpClientRequest> openUrl(String method, Uri url) =>
      _guard(_inner.openUrl(method, url), url.host, url.port);

  @override
  Future<HttpClientRequest> open(
    String method,
    String host,
    int port,
    String path,
  ) => _guard(_inner.open(method, host, port, path), host, port);

  /// [opening], given up on when the client's `connectionTimeout` runs out.
  Future<HttpClientRequest> _guard(
    Future<HttpClientRequest> opening,
    String host,
    int port,
  ) {
    final Duration? timeout = _inner.connectionTimeout;
    if (timeout == null || timeout <= Duration.zero) {
      return opening;
    }
    // dio waits on what this returns with a timer of the same length, which it
    // starts after this call returns. This timer was started first, so it
    // fires first, and dio reports the exception below.
    return opening.timeout(
      timeout,
      onTimeout: () {
        // Nobody is waiting for the request now. If it comes, abort it so that
        // its connection goes back to the pool, and drop a failure.
        unawaited(
          opening.then<void>(
            (HttpClientRequest request) => request.abort(),
            onError: (Object _) {},
          ),
        );
        throw SocketException(
          'Connection timed out after $timeout, host: $host, port: $port',
        );
      },
    );
  }

  @override
  Future<HttpClientRequest> get(String host, int port, String path) =>
      open('get', host, port, path);

  @override
  Future<HttpClientRequest> getUrl(Uri url) => openUrl('get', url);

  @override
  Future<HttpClientRequest> post(String host, int port, String path) =>
      open('post', host, port, path);

  @override
  Future<HttpClientRequest> postUrl(Uri url) => openUrl('post', url);

  @override
  Future<HttpClientRequest> put(String host, int port, String path) =>
      open('put', host, port, path);

  @override
  Future<HttpClientRequest> putUrl(Uri url) => openUrl('put', url);

  @override
  Future<HttpClientRequest> delete(String host, int port, String path) =>
      open('delete', host, port, path);

  @override
  Future<HttpClientRequest> deleteUrl(Uri url) => openUrl('delete', url);

  @override
  Future<HttpClientRequest> patch(String host, int port, String path) =>
      open('patch', host, port, path);

  @override
  Future<HttpClientRequest> patchUrl(Uri url) => openUrl('patch', url);

  @override
  Future<HttpClientRequest> head(String host, int port, String path) =>
      open('head', host, port, path);

  @override
  Future<HttpClientRequest> headUrl(Uri url) => openUrl('head', url);

  @override
  Duration get idleTimeout => _inner.idleTimeout;

  @override
  set idleTimeout(Duration timeout) => _inner.idleTimeout = timeout;

  @override
  Duration? get connectionTimeout => _inner.connectionTimeout;

  @override
  set connectionTimeout(Duration? timeout) =>
      _inner.connectionTimeout = timeout;

  @override
  int? get maxConnectionsPerHost => _inner.maxConnectionsPerHost;

  @override
  set maxConnectionsPerHost(int? connections) =>
      _inner.maxConnectionsPerHost = connections;

  @override
  bool get autoUncompress => _inner.autoUncompress;

  @override
  set autoUncompress(bool uncompress) => _inner.autoUncompress = uncompress;

  @override
  String? get userAgent => _inner.userAgent;

  @override
  set userAgent(String? agent) => _inner.userAgent = agent;

  @override
  set authenticate(
    Future<bool> Function(Uri url, String scheme, String? realm)? f,
  ) => _inner.authenticate = f;

  @override
  void addCredentials(
    Uri url,
    String realm,
    HttpClientCredentials credentials,
  ) => _inner.addCredentials(url, realm, credentials);

  @override
  set connectionFactory(
    Future<ConnectionTask<Socket>> Function(
      Uri url,
      String? proxyHost,
      int? proxyPort,
    )?
    f,
  ) => _inner.connectionFactory = f;

  @override
  set findProxy(String Function(Uri url)? f) => _inner.findProxy = f;

  @override
  set authenticateProxy(
    Future<bool> Function(String host, int port, String scheme, String? realm)?
    f,
  ) => _inner.authenticateProxy = f;

  @override
  void addProxyCredentials(
    String host,
    int port,
    String realm,
    HttpClientCredentials credentials,
  ) => _inner.addProxyCredentials(host, port, realm, credentials);

  @override
  set badCertificateCallback(
    bool Function(X509Certificate cert, String host, int port)? callback,
  ) => _inner.badCertificateCallback = callback;

  @override
  set keyLog(dynamic Function(String line)? callback) =>
      _inner.keyLog = callback;

  @override
  void close({bool force = false}) => _inner.close(force: force);
}
