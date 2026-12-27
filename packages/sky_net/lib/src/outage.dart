import 'dart:io' show HttpException, RedirectException, SocketException;

import 'package:dio/dio.dart';

import 'doh/doh_blocked_exception.dart';

/// Whether [err] says the server could not be reached, or that the connection
/// to it broke: a failure that another try may cure, and that a stored answer
/// may stand in for.
///
/// It is the one rule `RetryInterceptor` and `StaleIfErrorInterceptor` share.
/// Each adds its own rule for statuses: retry its policy's statuses,
/// stale-if-error a 5xx.
///
/// A failure is such an outage when it is:
///
/// * a connection error;
/// * a connect, send or receive timeout;
/// * `unknown` with a [SocketException] or an [HttpException] inside. dio
///   reports a connection that breaks after the request has gone out that way:
///   a peer that resets it (`HttpException: Connection reset by peer`), or one
///   that hangs up in the middle of the body (`HttpException: Connection
///   closed while receiving data`). A [RedirectException] is an
///   [HttpException] too, but a redirect loop or a redirect limit is never an
///   outage: it is what the server answers, every time.
///
/// Nothing else is: no status, no refused certificate, no cancel, no decode
/// that ran out of time, no other error inside `unknown`, and no connection that
/// the person's DNS over HTTPS service blocks ([DohBlockedException]).
bool isTransientOutage(DioException err) => switch (err.type) {
  _ when err.error is DohBlockedException => false,
  DioExceptionType.connectionError ||
  DioExceptionType.connectionTimeout ||
  DioExceptionType.sendTimeout ||
  DioExceptionType.receiveTimeout => true,
  DioExceptionType.unknown => switch (err.error) {
    RedirectException() => false,
    SocketException() || HttpException() => true,
    _ => false,
  },
  DioExceptionType.badResponse ||
  DioExceptionType.badCertificate ||
  DioExceptionType.cancel ||
  DioExceptionType.transformTimeout => false,
};
