import 'dart:async' show Timer, unawaited;
import 'dart:io' show HttpDate, HttpException, HttpHeaders;

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show immutable;
import 'package:sky_data/sky_data.dart' show skipClearanceExtra;

/// What became of asking a service whether it takes a key or a sign-in (plan
/// 6E, Ruling 6E-R9). It holds no address, no key and no word of the service's
/// answer, so it can be logged.
@immutable
sealed class ServiceCheck {
  const ServiceCheck();
}

/// The service takes it.
final class ServiceAccepted extends ServiceCheck {
  /// The service takes it.
  const ServiceAccepted();

  @override
  String toString() => 'ServiceAccepted()';
}

/// The service says no, with an answer that it is known to give to a wrong key
/// or sign-in. This alone stops a form from keeping what was typed.
final class ServiceRefused extends ServiceCheck {
  /// The service says no to [why].
  const ServiceRefused(this.why);

  /// What it says no to.
  final ServiceRefusal why;

  @override
  String toString() => 'ServiceRefused(${why.name})';
}

/// The service hasn't said, so nobody knows whether it takes it.
final class ServiceNotChecked extends ServiceCheck {
  /// The service hasn't said, because of [why].
  const ServiceNotChecked(this.why, {this.retryAfter});

  /// Why nobody knows.
  final ServiceSilence why;

  /// How long the service wants to be left alone, where it says so.
  final Duration? retryAfter;

  @override
  String toString() => 'ServiceNotChecked(${why.name}, $retryAfter)';
}

/// What a service says no to.
enum ServiceRefusal {
  /// The key.
  key,

  /// The name, or e-mail address, or the password.
  signIn,

  /// Nothing that was typed: the account has no key to fetch.
  noKey,
}

/// Why a service hasn't said whether it takes a key.
enum ServiceSilence {
  /// Nothing came: no network, no such host, or not in time.
  noAnswer,

  /// It has been asked too often.
  tooOften,

  /// A web page came instead of data: a bot check, or a network's own page.
  blocked,

  /// Something came that says neither yes nor no.
  unreadable,
}

/// How long a service gets to answer.
const Duration kServiceCheckLimit = Duration(seconds: 8);

/// The most that is read of an answer: no check needs a hundredth of it.
const int _mostBytes = 4 << 20;

/// Has [send] ask a service, and says what became of it.
///
/// [send] gets a client that works as [client] does, sends through the same
/// connections, and is watched: whatever [send] makes of an answer, this one
/// sees it as it came. So a caller hands over the very call that the app makes
/// in earnest, and need not take it apart. It answers whether the service took
/// what was sent.
///
/// [refusal] says what a status means at this service: null for one that isn't
/// a clear no. It is asked only for an answer with data in it. A web page is
/// never a no, whatever its status.
///
/// It takes [kServiceCheckLimit] at most, reads 4 MB at most, and ends at once
/// when [stopped] completes. A bot check that it meets opens no window: the
/// person sits before a form. It never fails.
Future<ServiceCheck> askService(
  Dio client,
  Future<bool> Function(Dio client) send, {
  required ServiceRefusal? Function(int status) refusal,
  Future<void>? stopped,
}) async {
  final watch = _Watch(refusal);
  // The watch comes first, so that it sees an answer before anything that acts
  // on it does. The connections stay the client's: this one isn't closed.
  final watched = client.clone(
    interceptors: Interceptors()
      ..add(watch)
      ..addAll(client.interceptors),
  );
  final limit = Timer(kServiceCheckLimit, watch.stop);
  if (stopped != null) unawaited(stopped.then((_) => watch.stop()));
  try {
    if (await send(watched)) return const ServiceAccepted();
  } on Object {
    // What went wrong is in the watch.
  } finally {
    limit.cancel();
  }
  return watch.seen;
}

/// What [error], in which a request to a service ended, says of the service:
/// read as [askService] reads it, for a request that was made in earnest.
/// [refusal] is the one of there. A request that was cancelled got no answer.
ServiceCheck serviceCheckOf(
  DioException error, {
  required ServiceRefusal? Function(int status) refusal,
}) => switch (error.response) {
  final response? => _checkOf(response, refusal),
  // An answer that isn't what it says it is ends in an error of no known type.
  _
      when error.type == DioExceptionType.unknown &&
          error.error is FormatException =>
    const ServiceNotChecked(ServiceSilence.unreadable),
  _ => const ServiceNotChecked(ServiceSilence.noAnswer),
};

ServiceCheck _checkOf(
  Response<dynamic> response,
  ServiceRefusal? Function(int status) refusal,
) {
  if (_isPage(response)) return const ServiceNotChecked(ServiceSilence.blocked);
  final status = response.statusCode ?? 0;
  if (status == 429) {
    return ServiceNotChecked(
      ServiceSilence.tooOften,
      retryAfter: _pauseIn(response.headers),
    );
  }
  final no = refusal(status);
  return no != null
      ? ServiceRefused(no)
      : const ServiceNotChecked(ServiceSilence.unreadable);
}

bool _isPage(Response<dynamic> response) {
  final type = response.headers.value(Headers.contentTypeHeader);
  if (type != null && type.toLowerCase().contains('html')) return true;
  final data = response.data;
  return data is String && data.trimLeft().startsWith('<');
}

/// The pause that an answer asks for, if it does: in seconds, or as the moment
/// when the minute's requests are counted anew, as SubSource says it. That
/// moment helps nobody whose hour or day is used up, whose end isn't said. It is
/// counted from the answer's own time: this device's clock may be wrong.
Duration? _pauseIn(Headers headers) {
  for (final name in const ['retry-after', 'ratelimit-reset']) {
    final seconds = int.tryParse(headers.value(name) ?? '');
    if (seconds != null && seconds > 0) return Duration(seconds: seconds);
  }
  for (final longer in const ['hour', 'day']) {
    if (headers.value('x-ratelimit-remaining-$longer') == '0') return null;
  }
  final anew = DateTime.tryParse(headers.value('x-ratelimit-reset') ?? '');
  if (anew == null) return null;
  final pause = anew.difference(_saidAt(headers) ?? DateTime.now());
  return pause > Duration.zero ? pause : null;
}

/// When the answer was given, by the service's clock.
DateTime? _saidAt(Headers headers) {
  final said = headers.value(HttpHeaders.dateHeader);
  if (said == null) return null;
  try {
    return HttpDate.parse(said);
  } on HttpException {
    return null;
  } on FormatException {
    return null;
  }
}

/// Sees each answer as it comes in, and ends the question when it is over.
class _Watch extends Interceptor {
  _Watch(this._refusal);

  final ServiceRefusal? Function(int status) _refusal;

  final CancelToken _cancel = CancelToken();

  /// What the last answer says.
  ServiceCheck seen = const ServiceNotChecked(ServiceSilence.noAnswer);

  bool _tooLong = false;

  void stop() {
    if (!_cancel.isCancelled) _cancel.cancel();
  }

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    options
      ..cancelToken = _cancel
      ..extra.addAll(skipClearanceExtra)
      ..onReceiveProgress = (received, _) {
        if (received <= _mostBytes) return;
        _tooLong = true;
        stop();
      };
    handler.next(options);
  }

  @override
  void onResponse(
    Response<dynamic> response,
    ResponseInterceptorHandler handler,
  ) {
    seen = _checkOf(response, _refusal);
    handler.next(response);
  }

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) {
    seen = _tooLong
        ? const ServiceNotChecked(ServiceSilence.unreadable)
        : serviceCheckOf(err, refusal: _refusal);
    handler.next(err);
  }
}
