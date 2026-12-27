import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:dio/io.dart';
import 'package:dio_http2_adapter/dio_http2_adapter.dart';

import '../guarded_http_client.dart';
import 'doh_connections.dart';
import 'doh_race.dart';

/// What the questions to DNS over HTTPS services go through: HTTP/2, which some
/// of them insist on, and HTTP/1.1 for a service that has nothing else.
///
/// Both connect through one [DohRace]. A connection that breaks under a question
/// is replaced, and the question asked once more: a question changes nothing at
/// the service, and the caller hears of one try only.
final class DohAdapter implements HttpClientAdapter {
  /// [race], [idle] and [silence] are for a test: see [DohConnections].
  DohAdapter({DohRace? race, Duration? idle, Duration? silence})
    : this._(
        race ?? DohRace(),
        idle: idle ?? const Duration(seconds: 3),
        silence: silence ?? const Duration(seconds: 1),
      );

  DohAdapter._(this._race, {required Duration idle, required Duration silence})
    : _connections = DohConnections(_race, idle: idle, silence: silence) {
    // The guard closes a connection that comes after dio has given up on it,
    // which would else stay in the pool until the client is closed.
    overHttp1 = IOHttpClientAdapter(
      createHttpClient: () => guardedHttpClient(
        HttpClient()
          ..idleTimeout = idle
          ..connectionFactory = _connect,
      ),
    );
    _http2 = Http2Adapter(_connections, fallbackAdapter: overHttp1);
  }

  final DohRace _race;
  final DohConnections _connections;
  late final Http2Adapter _http2;
  bool _closed = false;

  /// What a service without HTTP/2 is asked through.
  late final IOHttpClientAdapter overHttp1;

  Future<ConnectionTask<Socket>> _connect(
    Uri uri,
    String? proxyHost,
    int? proxyPort,
  ) async {
    if (proxyHost != null) return Socket.startConnect(proxyHost, proxyPort!);
    if (!uri.isScheme('https')) return Socket.startConnect(uri.host, uri.port);
    return _race.connect(uri, protocols: const ['http/1.1']);
  }

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    var cancelled = false;
    unawaited(cancelFuture?.whenComplete(() => cancelled = true));
    try {
      return await _http2.fetch(options, requestStream, cancelFuture);
    } on DioException {
      rethrow;
    } on IOException {
      rethrow;
    } catch (_) {
      // The HTTP/2 connection broke, or its server said goodbye.
      if (cancelled || _closed) rethrow;
      return _http2.fetch(options, requestStream, cancelFuture);
    }
  }

  /// Ends the HTTP/2 connections, and forgets how the services were reached and
  /// which of them have no HTTP/2: another service is in force from now on, or the
  /// device has another network.
  void forget() {
    _race.forget();
    _connections.forget();
  }

  @override
  void close({bool force = false}) {
    _closed = true;
    _http2.close(force: force);
    overHttp1.close(force: force);
  }
}
