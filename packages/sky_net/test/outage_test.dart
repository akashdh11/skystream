// The one rule of an outage, which RetryInterceptor and StaleIfErrorInterceptor
// share (1H's Ruling 35 (c)): each kind of failure, read straight off the rule,
// and not only through the two interceptors that use it.
import 'dart:io' show HttpException, RedirectException, SocketException;

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_net/src/doh/doh_blocked_exception.dart';
import 'package:sky_net/src/outage.dart';

/// A failure of [type], with [error] inside.
DioException _failure(DioExceptionType type, {Object? error}) {
  final options = RequestOptions(path: '/x');
  return DioException(
    requestOptions: options,
    type: type,
    error: error,
    response: type == DioExceptionType.badResponse
        ? Response<void>(requestOptions: options, statusCode: 503)
        : null,
  );
}

void main() {
  final rows = <(String, DioException, bool)>[
    ('a connection error', _failure(DioExceptionType.connectionError), true),
    (
      'a name that the DNS over HTTPS service blocks',
      _failure(
        DioExceptionType.connectionError,
        error: DohBlockedException(host: 'site.test', port: 443),
      ),
      false,
    ),
    ('a connect timeout', _failure(DioExceptionType.connectionTimeout), true),
    ('a send timeout', _failure(DioExceptionType.sendTimeout), true),
    ('a receive timeout', _failure(DioExceptionType.receiveTimeout), true),
    (
      'a peer that resets the connection',
      _failure(
        DioExceptionType.unknown,
        error: const HttpException('Connection reset by peer'),
      ),
      true,
    ),
    (
      'a peer that hangs up in the middle of the body',
      _failure(
        DioExceptionType.unknown,
        error: const HttpException('Connection closed while receiving data'),
      ),
      true,
    ),
    (
      'a socket that fails',
      _failure(
        DioExceptionType.unknown,
        error: const SocketException('Connection reset by peer'),
      ),
      true,
    ),
    (
      'a redirect loop, an HttpException too',
      _failure(
        DioExceptionType.unknown,
        error: const RedirectException('Redirect loop detected', []),
      ),
      false,
    ),
    (
      'any other error inside unknown',
      _failure(DioExceptionType.unknown, error: StateError('a bug')),
      false,
    ),
    ('unknown with nothing inside', _failure(DioExceptionType.unknown), false),
    ('a 503, a status', _failure(DioExceptionType.badResponse), false),
    ('a refused certificate', _failure(DioExceptionType.badCertificate), false),
    ('a cancel', _failure(DioExceptionType.cancel), false),
    (
      'a decode that ran out of time',
      _failure(DioExceptionType.transformTimeout),
      false,
    ),
  ];

  for (final (name, failure, outage) in rows) {
    test('$name ${outage ? 'is' : 'is not'} an outage', () {
      expect(isTransientOutage(failure), outage);
    });
  }

  test('the table holds every type of failure dio has', () {
    expect({
      for (final (_, failure, _) in rows) failure.type,
    }, DioExceptionType.values.toSet());
  });
}
