import 'dart:async';

import 'package:dio/dio.dart';
import 'package:sky_core/sky_core.dart' show LogLevel;
import 'package:sky_net/sky_net.dart'
    show
        ChallengeTriage,
        SkyNetExtra,
        isTransientOutage,
        retryAfterOfResponse,
        triageChallengeHeaders;

import '../metadata/metadata_support.dart';
import 'tracker_failure.dart';

/// The most bytes of an answer that are read, after gzip: far more than the
/// longest list anybody has at a tracker. A longer one is
/// [TrackerUnreadable], and is left where it was when that showed.
const int kTrackerMostBytes = 4 * 1024 * 1024;

/// How long a service is asked to forget a token at the most: signing out
/// on this device doesn't wait for it.
const Duration kTrackerRevokeLimit = Duration(seconds: 5);

/// What a tracker answered with a status that isn't 2xx.
typedef TrackerAnswer = ({int status, Object? data, Duration? retryAfter});

/// The `error` of [data], a service's word in an OAuth answer (RFC 6749, 5.2),
/// or null when it has none.
String? trackerErrorOf(Object? data) =>
    data is Map<String, Object?> && data['error'] is String
    ? data['error']! as String
    : null;

/// What a sign-in address says of the app, by throwing [TrackerWrongApp], or
/// null when it says nothing of it.
///
/// Whoever is refused there is the app: a person's own code or token that isn't
/// good is `invalid_grant`, which the clients read before this.
Never? trackerAppFault(TrackerAnswer answer) => switch (trackerErrorOf(
  answer.data,
)) {
  // RFC 6749, 5.2.
  'invalid_client' || 'unauthorized_client' => throw const TrackerWrongApp(),
  _ when answer.status == 401 || answer.status == 403 =>
    throw const TrackerWrongApp(),
  _ => null,
};

/// How each tracker's client sends (plan 6E, task 6E-4a; first Trakt's, plan 3H,
/// Ruling 3H-2). It knows no service: a client gives it the address, the headers
/// and what an answer means. For one call it, in order:
///
/// 1. **marks the request** with the clearance's opt-out ([skipClearanceExtra]),
///    so a check page met on it files nothing, and with no cache policy, so
///    nothing of a person's reaches the database;
/// 2. **follows no redirect:** dart:io would carry every header but
///    `Authorization` and the cookies to another origin, the app's id among
///    them. So a 3xx is the answer, and [TrackerUnreadable];
/// 3. **sends it once** when it is a write (`once:`), since a stop that is sent
///    twice counts a second play. sky_net's client repeats a read by itself
///    after an outage, a 5xx or a short 429;
/// 4. **sends it** with a cancel token of the call's own, which the caller's
///    cancels while the call runs: dio keeps a request's options, its headers
///    with them, on the token it is given, so the caller's never holds the
///    person's token. The link ([linkCancel]) is one listener a call on the
///    caller's token, kept until that token is cancelled: so a caller passes a
///    token per request, or one it cancels when the answer is no longer wanted;
/// 5. **stops** at [kTrackerMostBytes], and when a limit of the call's own is
///    over;
/// 6. **reads the answer,** or turns it into a [TrackerFailure], as below. It
///    logs a failure once, by the service, the call and the kind alone
///    (`trakt: playback failed (refused)`), and throws it with the failed call's
///    stack, dropping the error, whose options hold the headers (Rulings 3H-9
///    and 6E-R17). A cancel is [MetadataCancelled], and logs nothing.
///
/// ## What an answer means
///
/// In this order:
///
/// 1. a bot check, by its headers, is [TrackerBlocked];
/// 2. a 5xx, an outage and a refused certificate are [TrackerOffline];
/// 3. a 3xx is [TrackerUnreadable];
/// 4. a web page is [TrackerBlocked], a 200 with one included, but for a 429,
///    which a site in front of the service often gives with a page of its own. A
///    page is told by its content type, or by its first character;
/// 5. the client's own reading of a status or of an error's text (`means:`);
/// 6. a 401 is [TrackerRefused], a 403 [TrackerWrongApp], since it is about what
///    the app may do and not about who asks, a 404 is [TrackerNotFound], and a
///    429 is [TrackerRateLimited];
/// 7. everything else is [TrackerUnreadable], a 2xx too when `read:` can't read
///    it.
final class TrackerRequests {
  /// Requests of [service], a word for the log, over the client that [dio]
  /// gives at each call.
  ///
  /// [log] is bound to the zone this is made in, and one that throws is ignored.
  TrackerRequests({
    required this._service,
    required this._dio,
    MetadataLog? log,
  }) : _log = log == null ? null : Zone.current.bindBinaryCallback(log);

  final String _service;
  final Dio Function() _dio;
  final MetadataLog? _log;

  /// Sends [method] to [address] and gives [read]'s reading of a 2xx.
  ///
  /// [call] is the log's word for the call. [means] gives what another status
  /// says: an answer of the call's own, a [TrackerFailure] by throwing it, or
  /// null for the reading above. [read] may throw a failure too. With [form] the
  /// [body] goes as a form, else as JSON.
  Future<T> send<T extends Object?>(
    String call,
    String method,
    Uri address, {
    required T Function(Object? data) read,
    T? Function(TrackerAnswer answer)? means,
    Map<String, String> headers = const {},
    Object? body,
    bool form = false,
    bool once = false,
    Duration? limit,
    CancelToken? cancelToken,
  }) async {
    // dio keeps a request's options on the token it is given, and builds a
    // cancel's error from them. So the call has a token of its own: the
    // caller's holds nothing of the request, and its cancel reaches the call's
    // through a listener, whose closure holds nothing else of the call's.
    final own = CancelToken();
    final unlink = linkCancel(cancelToken, own);
    var tooLong = false;
    var tooLate = false;
    final timer = limit == null
        ? null
        : Timer(limit, () {
            tooLate = true;
            own.cancel();
          });
    try {
      try {
        final response = await _dio().requestUri<Object?>(
          address,
          data: body,
          options: Options(
            method: method,
            headers: headers,
            contentType: form ? Headers.formUrlEncodedContentType : null,
            // The opt-out, and no SkyNetExtra.cache: nothing is stored.
            extra: {...skipClearanceExtra, if (once) SkyNetExtra.noRetry: true},
            followRedirects: false,
          ),
          cancelToken: own,
          onReceiveProgress: (received, _) {
            if (received <= kTrackerMostBytes) return;
            tooLong = true;
            own.cancel();
          },
        );
        if (_isPage(response.data, response.headers)) {
          throw const TrackerBlocked();
        }
        return read(response.data);
      } on DioException catch (error) {
        if (tooLong) throw const TrackerUnreadable();
        if (tooLate) throw const TrackerOffline();
        if (error.type == DioExceptionType.cancel) {
          throw const MetadataCancelled();
        }
        final response = error.response;
        if (response == null || error.type != DioExceptionType.badResponse) {
          throw _failureWithout(error);
        }
        final T meaning = _meaningOf(response, means);
        return meaning;
      }
    } on MetadataCancelled {
      rethrow;
    } catch (error, stackTrace) {
      final failure = switch (error) {
        TrackerFailure() => error,
        _ => const TrackerUnreadable(),
      };
      _tell(call, failure, error);
      Error.throwWithStackTrace(failure, stackTrace);
    } finally {
      timer?.cancel();
      unlink();
    }
  }

  /// What [response], one that isn't a 2xx, says.
  T _meaningOf<T extends Object?>(
    Response<Object?> response,
    T? Function(TrackerAnswer answer)? means,
  ) {
    final status = response.statusCode ?? 0;
    if (_isBotCheck(status, response.headers)) throw const TrackerBlocked();
    if (status >= 500) throw const TrackerOffline();
    if (status < 400) throw const TrackerUnreadable();
    if (status != 429 && _isPage(response.data, response.headers)) {
      throw const TrackerBlocked();
    }
    final retryAfter = status == 429 ? retryAfterOfResponse(response) : null;
    if (means?.call((
          status: status,
          data: response.data,
          retryAfter: retryAfter,
        ))
        case final answer?) {
      return answer;
    }
    throw switch (status) {
      401 => const TrackerRefused(),
      403 => const TrackerWrongApp(),
      404 => const TrackerNotFound(),
      429 => TrackerRateLimited(retryAfter: retryAfter),
      _ => const TrackerUnreadable(),
    };
  }

  /// What [error] is, which came without an answer that has a status to go by.
  Object _failureWithout(DioException error) {
    final cause = error.error;
    // Data by its label, and no data by what it holds.
    if (cause is FormatException && _startsAPage(cause.source)) {
      return const TrackerBlocked();
    }
    if (isTransientOutage(error) || isRefusedCertificate(error)) {
      return const TrackerOffline();
    }
    return cause ?? const TrackerUnreadable();
  }

  /// One line for [failure]; an answer of the wrong shape, [error], is named by
  /// its type.
  void _tell(String call, TrackerFailure failure, Object error) {
    final shape = switch (error) {
      FormatException() => ': FormatException',
      TypeError() => ': TypeError',
      _ => '',
    };
    try {
      _log?.call(
        LogLevel.warning,
        '$_service: $call failed (${failure.kind}$shape)',
      );
    } on Object {
      // Nothing to tell it with.
    }
  }
}

/// Whether an answer with [status] is a bot check, by its [headers]. Each is
/// read as its values joined: dio's `Headers.value` throws on a repeated one.
bool _isBotCheck(int status, Headers headers) {
  String? header(String name) => headers[name]?.join(',');
  return header('cf-mitigated') != null ||
      triageChallengeHeaders(status, header) == ChallengeTriage.challenge;
}

/// Whether an answer of [data] with [headers] is a web page: text, labelled so
/// or beginning like one. An answer that says nothing is none.
bool _isPage(Object? data, Headers headers) {
  if (data is! String || data.isEmpty) return false;
  final type = headers[Headers.contentTypeHeader]?.join(',').toLowerCase();
  if (type != null &&
      (type.contains('text/html') || type.contains('application/xhtml'))) {
    return true;
  }
  return _startsAPage(data);
}

/// Whether [source], a text or its UTF-8 bytes, begins with `<` after white
/// space. It looks at the beginning alone.
bool _startsAPage(Object? source) {
  final units = switch (source) {
    final String text => text.codeUnits,
    final List<int> bytes => bytes,
    _ => const <int>[],
  };
  for (final unit in units) {
    switch (unit) {
      // White space, and a byte order mark in either form.
      case 0x20 || 0x09 || 0x0A || 0x0D || 0xFEFF || 0xEF || 0xBB || 0xBF:
        continue;
      default:
        return unit == 0x3C;
    }
  }
  return false;
}
