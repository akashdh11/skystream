import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';

/// What a [ScriptedAdapter] does with one request: answer it, fail it, or hold
/// it until the test lets it go.
///
/// A reply or an error keeps no state, so the same one may be queued for
/// several requests. A hold waits on a gate that completes only once: give
/// each request its own.
sealed class ScriptedAnswer {
  const ScriptedAnswer._();

  /// Answers with [status] and [body] encoded as JSON.
  ///
  /// The answer says `Content-Type: application/json; charset=utf-8`, so dio
  /// parses the body, unless [headers] sets a content type of its own.
  factory ScriptedAnswer.json(
    Object body, {
    int status = 200,
    Map<String, List<String>> headers = const {},
  }) {
    final ownContentType = headers.keys.any(
      (name) => name.toLowerCase() == Headers.contentTypeHeader,
    );
    return _Reply(utf8.encode(jsonEncode(body)), status, {
      if (!ownContentType)
        Headers.contentTypeHeader: ['application/json; charset=utf-8'],
      ...headers,
    });
  }

  /// Answers with [status] and the bytes [body], as they are.
  ///
  /// The answer has no content type unless [headers] gives one. The body may
  /// be empty, as in a 304.
  factory ScriptedAnswer.bytes(
    List<int> body, {
    int status = 200,
    Map<String, List<String>> headers = const {},
  }) => _Reply(body, status, headers);

  /// Fails the request with a [DioException] of [type], as dio's own adapter
  /// does when the connection breaks or times out.
  factory ScriptedAnswer.error(DioExceptionType type) => _Failure(type);

  /// Holds the request in flight until [gate] completes, then plays the answer
  /// the gate was completed with.
  ///
  /// If the request is cancelled first, the hold ends in a cancel error, and
  /// [ScriptedAdapter.cancels] counts it.
  factory ScriptedAnswer.hold(Completer<ScriptedAnswer> gate) => _Held(gate);
}

final class _Reply extends ScriptedAnswer {
  // Copies, so that a test changing its own list or map later cannot change an
  // answer that is already queued.
  _Reply(List<int> body, this.status, Map<String, List<String>> headers)
    : _body = Uint8List.fromList(body),
      _headers = _copyOf(headers),
      super._();

  final Uint8List _body;
  final int status;
  final Map<String, List<String>> _headers;

  /// A response body of its own each time, so that what dio or an interceptor
  /// does to one cannot reach the next request this reply is queued for.
  ResponseBody toResponseBody() => ResponseBody.fromBytes(
    Uint8List.fromList(_body),
    status,
    headers: _copyOf(_headers),
  );
}

Map<String, List<String>> _copyOf(Map<String, List<String>> headers) => {
  for (final MapEntry(:key, :value) in headers.entries)
    key: List<String>.of(value),
};

final class _Failure extends ScriptedAnswer {
  const _Failure(this.type) : super._();

  final DioExceptionType type;
}

final class _Held extends ScriptedAnswer {
  const _Held(this.gate) : super._();

  final Completer<ScriptedAnswer> gate;
}

/// A dio [HttpClientAdapter] that plays the answers a test queues, one per
/// request, and records what it was asked.
///
/// It stands in for the network in tests of dio interceptors and of code built
/// on dio: set it as `Dio.httpClientAdapter`, queue the answers with [enqueue]
/// and read [calls] and [cancels] afterwards. Every request takes the next
/// answer in the order they were queued. A request that finds the queue empty
/// fails with a [StateError] instead of hanging (dio hands it to the caller as
/// the `error` of a [DioException]), so a test that sends more requests than
/// it scripted fails at once and says which request it was.
class ScriptedAdapter implements HttpClientAdapter {
  final Queue<ScriptedAnswer> _answers = Queue<ScriptedAnswer>();
  final List<RequestOptions> _calls = <RequestOptions>[];
  int _cancels = 0;

  /// Queues [answer] after the ones already queued.
  void enqueue(ScriptedAnswer answer) => _answers.addLast(answer);

  /// The options of every request that reached the adapter, in the order they
  /// arrived, the ones that found no answer included.
  ///
  /// These are the options as the last interceptor left them. The list is
  /// live and cannot be changed.
  List<RequestOptions> get calls => UnmodifiableListView(_calls);

  /// How many held requests were cancelled before their gate completed.
  int get cancels => _cancels;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    _calls.add(options);
    if (_answers.isEmpty) {
      throw StateError(
        'no scripted answer for ${options.method} ${options.uri}',
      );
    }
    return _play(_answers.removeFirst(), options, cancelFuture);
  }

  Future<ResponseBody> _play(
    ScriptedAnswer answer,
    RequestOptions options,
    Future<void>? cancelFuture,
  ) async {
    switch (answer) {
      case _Reply():
        return answer.toResponseBody();
      case _Failure(:final type):
        throw DioException(
          requestOptions: options,
          type: type,
          message: 'Scripted ${type.name}.',
        );
      case _Held(:final gate):
        final released = await _gateOrCancel(gate.future, cancelFuture);
        if (released == null) {
          _cancels++;
          throw DioException.requestCancelled(
            requestOptions: options,
            reason: null,
          );
        }
        return _play(released, options, cancelFuture);
    }
  }

  /// What [gate] completes with, or `null` if [cancelFuture] completes first.
  Future<ScriptedAnswer?> _gateOrCancel(
    Future<ScriptedAnswer> gate,
    Future<void>? cancelFuture,
  ) {
    if (cancelFuture == null) {
      return gate;
    }
    return Future.any<ScriptedAnswer?>([
      gate,
      cancelFuture.then<ScriptedAnswer?>((_) => null),
    ]);
  }

  /// Does nothing: the adapter holds no connection.
  @override
  void close({bool force = false}) {}
}
