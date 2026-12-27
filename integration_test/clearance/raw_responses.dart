/// What the live clearance suite (`live_sites_test.dart`) notes of each
/// answer, as the server sent it, before the clearance layer reads it.
library;

import 'package:dio/dio.dart';
import 'package:skystream/core/network/clearance/clearance_interceptor.dart'
    show ClearanceExtra;

/// Every response as the server sent it, before the clearance layer: put
/// first among a client's interceptors, it notes each answer's status, its
/// check mark and its server, and whether it was sent again after a solve
/// and carried the site's cookies.
///
/// **Each answer is noted under the address the round asked,** as v2's suite
/// noted it. v2's request put that address in its `extra` as `test.url`. A
/// request sent through `AppExtensionHttp` carries only that port's own
/// `extra`, so this interceptor stamps it, from the request's address as it
/// first arrives here. Being first, it stamps before the clearance
/// interceptor sends a request on to where its site moved, and every request
/// the clearance layer sends again, after a solve or on to where an answer
/// ended, copies the request's `extra`, the stamp with it. So a retry is
/// noted under the address asked, never under the one the request ended at.
class RawResponses extends Interceptor {
  /// The `extra` key of the address asked: v2's.
  static const _asked = 'test.url';

  /// What each address asked was answered, in order: the status, then
  /// `cf-<mark>`, the server, `retried` and `sent-cookies` where they apply.
  final Map<String, List<String>> seen = {};

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler h) {
    options.extra.putIfAbsent(_asked, () => '${options.uri}');
    h.next(options);
  }

  @override
  void onResponse(Response<dynamic> response, ResponseInterceptorHandler h) {
    _note(response);
    h.next(response);
  }

  @override
  void onError(DioException err, ErrorInterceptorHandler h) {
    if (err.response case final response?) _note(response);
    h.next(err);
  }

  static bool _sentCookies(RequestOptions options) => options.headers.entries
      .any((e) => e.key.toLowerCase() == 'cookie' && '${e.value}'.isNotEmpty);

  void _note(Response<dynamic> response) {
    final options = response.requestOptions;
    final key = options.extra[_asked] as String? ?? '${options.uri}';
    final mitigated = response.headers.value('cf-mitigated');
    final server = response.headers.value('server') ?? '';
    seen
        .putIfAbsent(key, () => [])
        .add(
          [
            '${response.statusCode}',
            if (mitigated != null) 'cf-$mitigated',
            if (server.isNotEmpty) server,
            if (options.extra[ClearanceExtra.retried] == true) 'retried',
            // The clearance interceptor adds the site's cookies to these
            // same options before sending.
            if (_sentCookies(options)) 'sent-cookies',
          ].join(' '),
        );
  }
}
