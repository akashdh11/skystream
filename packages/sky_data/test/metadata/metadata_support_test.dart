// What the metadata clients share about a failure (Rulings 3A-6 to 3A-8): one
// classification for both clients, which never throws (Ruling 3A-35, N6); the
// one line a failure logs, by its kind alone; and the clearance's opt-out
// that every request carries.
import 'dart:convert' show jsonDecode;
import 'dart:io' show HandshakeException, HttpException, SocketException;

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show LogLevel;
import 'package:sky_data/sky_data.dart'
    show MetadataCancelled, MetadataLog, RequestGateHeld, skipClearanceExtra;
// The package's inside names: the classification and the log line.
import 'package:sky_data/src/metadata/metadata_support.dart'
    show MetadataOutcome, MetadataOutcomeKind, logFailure, metadataOutcomeOf;

const _cancelled = MetadataOutcomeKind.cancelled;
const _refused = MetadataOutcomeKind.refused;
const _rateLimited = MetadataOutcomeKind.rateLimited;
const _offline = MetadataOutcomeKind.offline;
const _notFound = MetadataOutcomeKind.notFound;
const _unreadable = MetadataOutcomeKind.unreadable;

/// A failure of [type] that came with no answer, holding [error] when given.
DioException _failed(DioExceptionType type, {Object? error}) => DioException(
  requestOptions: RequestOptions(path: '/x'),
  type: type,
  error: error,
);

/// A failure that came as an answer of [status], with [headers], to a
/// request for [path].
DioException _answered(
  int status, {
  Map<String, List<String>> headers = const {},
  String path = '/x',
}) => _answeredWith(status, Headers.fromMap(headers), path: path);

DioException _answeredWith(int status, Headers headers, {String path = '/x'}) {
  final options = RequestOptions(path: path);
  return DioException.badResponse(
    statusCode: status,
    requestOptions: options,
    response: Response<dynamic>(
      requestOptions: options,
      statusCode: status,
      headers: headers,
    ),
  );
}

/// The `TypeError` a failed cast throws, as a read of an answer of the wrong
/// shape would. In the VM it is an instance of a private subclass.
TypeError _castFailure() {
  final Object? decoded = jsonDecode('{"results": "none"}');
  try {
    final results =
        (decoded! as Map<String, Object?>)['results']! as List<Object?>;
    throw StateError('read ${results.length} results');
  } on TypeError catch (error) {
    return error;
  }
}

/// Expects [error] to be classified as [kind], with [retryAfter] and
/// [parseError]; [what] names the row.
void _expectOutcome(
  String what,
  Object error,
  MetadataOutcomeKind kind, {
  Duration? retryAfter,
  Type? parseError,
}) {
  final outcome = metadataOutcomeOf(error);
  expect(
    (outcome.kind, outcome.retryAfter, outcome.parseError),
    (kind, retryAfter, parseError),
    reason: what,
  );
}

/// A log that keeps each line it is given, with its level, in [lines].
MetadataLog _keepingIn(List<(LogLevel, String)> lines) =>
    (level, message) => lines.add((level, message));

/// Headers that throw on every read, as a header no rule foresaw might.
final class _ThrowingHeaders extends Headers {
  static Never _refuse() => throw StateError('this header cannot be read');

  @override
  List<String>? operator [](String name) => _refuse();

  @override
  String? value(String name) => _refuse();

  @override
  Map<String, List<String>> get map => _refuse();

  @override
  void forEach(HeaderForEachCallback f) => _refuse();

  @override
  bool get isEmpty => _refuse();
}

void main() {
  test("skipClearanceExtra holds the clearance's opt-out alone", () {
    expect(skipClearanceExtra, {'clearance.enabled': false});
  });

  test('the classification', () {
    // Ruling 3A-6's rows, in its order.
    _expectOutcome('a cancel', _failed(DioExceptionType.cancel), _cancelled);
    _expectOutcome(
      'a token cancelled while queued',
      const MetadataCancelled(),
      _cancelled,
    );

    _expectOutcome(
      'a connection error',
      _failed(DioExceptionType.connectionError),
      _offline,
    );
    for (final timeout in [
      DioExceptionType.connectionTimeout,
      DioExceptionType.sendTimeout,
      DioExceptionType.receiveTimeout,
    ]) {
      _expectOutcome('a ${timeout.name}', _failed(timeout), _offline);
    }
    _expectOutcome(
      'a socket that failed',
      _failed(
        DioExceptionType.unknown,
        error: const SocketException('Connection refused'),
      ),
      _offline,
    );
    _expectOutcome(
      'a body cut short',
      _failed(
        DioExceptionType.unknown,
        error: const HttpException('Connection closed while receiving data'),
      ),
      _offline,
    );
    _expectOutcome(
      'a refused certificate, as dio names it',
      _failed(DioExceptionType.badCertificate),
      _offline,
    );
    _expectOutcome(
      "a refused certificate, as the app's client gives it",
      _failed(
        DioExceptionType.unknown,
        error: const HandshakeException('CERTIFICATE_VERIFY_FAILED'),
      ),
      _offline,
    );
    // A 5xx is 500 to 599, a gateway's timeout among them (Ruling 3A-37, M2).
    for (final status in [500, 502, 503, 504, 599]) {
      _expectOutcome('a $status', _answered(status), _offline);
    }
    _expectOutcome(
      "a 403 with Cloudflare's check",
      _answered(
        403,
        headers: {
          'cf-mitigated': ['challenge'],
        },
      ),
      _offline,
    );
    _expectOutcome(
      "a 403 the triage reads as AWS WAF's check (M2)",
      _answered(
        403,
        headers: {
          'x-amzn-waf-action': ['challenge'],
        },
      ),
      _offline,
    );
    // The bot-check row is a 403's alone. A check's headers on any other
    // status leave it its own kind, and a 429 its wait (Ruling 3A-37, M3).
    _expectOutcome(
      "a 429 with Vercel's check",
      _answered(
        429,
        headers: {
          'x-vercel-mitigated': ['challenge'],
          'retry-after': ['30'],
        },
      ),
      _rateLimited,
      retryAfter: const Duration(seconds: 30),
    );
    _expectOutcome(
      "a 429 with Cloudflare's check",
      _answered(
        429,
        headers: {
          'cf-mitigated': ['challenge'],
        },
      ),
      _rateLimited,
    );
    _expectOutcome(
      "a 401 with Cloudflare's check",
      _answered(
        401,
        headers: {
          'cf-mitigated': ['challenge'],
        },
      ),
      _refused,
    );
    _expectOutcome(
      "a 404 with AWS WAF's check",
      _answered(
        404,
        headers: {
          'x-amzn-waf-action': ['challenge'],
        },
      ),
      _notFound,
    );
    _expectOutcome(
      "a 503 with Cloudflare's check",
      _answered(
        503,
        headers: {
          'cf-mitigated': ['challenge'],
        },
      ),
      _offline,
    );

    // A repeated header is read joined, and throws nothing (N6).
    _expectOutcome(
      'a 403 with cf-mitigated: challenge twice',
      _answered(
        403,
        headers: {
          'cf-mitigated': ['challenge', 'challenge'],
        },
      ),
      _offline,
    );
    _expectOutcome(
      'a 403 with two server lines, cloudflare and nginx',
      _answered(
        403,
        headers: {
          'server': ['cloudflare', 'nginx'],
        },
      ),
      _refused,
    );

    _expectOutcome('a 401', _answered(401), _refused);
    _expectOutcome('a plain 403', _answered(403), _refused);

    _expectOutcome('a 404', _answered(404), _notFound);

    _expectOutcome(
      'a 429 with retry-after: 30',
      _answered(
        429,
        headers: {
          'retry-after': ['30'],
        },
      ),
      _rateLimited,
      retryAfter: const Duration(seconds: 30),
    );
    _expectOutcome('a 429 without one', _answered(429), _rateLimited);
    _expectOutcome(
      "the gate's hold",
      const RequestGateHeld(Duration(seconds: 5)),
      _rateLimited,
      retryAfter: const Duration(seconds: 5),
    );

    // 600 is past the 5xx row (M2).
    for (final status in [400, 418, 422, 600]) {
      _expectOutcome('a $status', _answered(status), _unreadable);
    }
    _expectOutcome(
      'a transform timeout',
      _failed(DioExceptionType.transformTimeout),
      _unreadable,
    );
    _expectOutcome(
      'a bare FormatException',
      const FormatException('Unexpected character'),
      _unreadable,
      parseError: FormatException,
    );
    _expectOutcome(
      "a failed cast's TypeError",
      _castFailure(),
      _unreadable,
      parseError: TypeError,
    );
    _expectOutcome(
      "a FormatException dio wraps from its transformer (M3)",
      _failed(
        DioExceptionType.unknown,
        error: const FormatException('Unexpected end of input'),
      ),
      _unreadable,
      parseError: FormatException,
    );
    _expectOutcome(
      'any other error, which is no parse error',
      StateError('something else'),
      _unreadable,
    );
  });

  test('the classification never throws', () {
    // A 403's headers are read for a check, and a 429's for its wait.
    for (final status in [403, 429]) {
      final error = _answeredWith(status, _ThrowingHeaders());
      late final MetadataOutcome outcome;
      expect(
        () => outcome = metadataOutcomeOf(error),
        returnsNormally,
        reason: 'a $status',
      );
      expect(outcome.kind, _unreadable, reason: 'a $status');
    }
  });

  test(
    "a failure's line is its source, its call and its kind, and nothing else",
    () {
      final lines = <(LogLevel, String)>[];
      final toLines = _keepingIn(lines);

      logFailure(toLines, 'tmdb', 'details', const MetadataOutcome(_offline));
      logFailure(
        toLines,
        'anilist',
        'section',
        const MetadataOutcome(_unreadable, parseError: FormatException),
      );
      // A wait is no part of the line.
      logFailure(
        toLines,
        'ani.zip',
        'mapping',
        const MetadataOutcome(_rateLimited, retryAfter: Duration(seconds: 30)),
      );
      // Classified from a failure whose address holds a made-up key, and from
      // a failed cast: the line names the kind and the parse error's public
      // type alone.
      logFailure(
        toLines,
        'tmdb',
        'list',
        metadataOutcomeOf(
          _answered(404, path: '/3/movie/1?api_key=made-up-key-for-a-test'),
        ),
      );
      logFailure(
        toLines,
        'anilist',
        'details',
        metadataOutcomeOf(_castFailure()),
      );
      // A cancel logs nothing.
      logFailure(toLines, 'tmdb', 'search', const MetadataOutcome(_cancelled));
      logFailure(
        toLines,
        'anilist',
        'search',
        metadataOutcomeOf(_failed(DioExceptionType.cancel)),
      );

      expect(lines, [
        (LogLevel.warning, 'tmdb: details failed (offline)'),
        (
          LogLevel.warning,
          'anilist: section failed (unreadable: FormatException)',
        ),
        (LogLevel.warning, 'ani.zip: mapping failed (rateLimited)'),
        (LogLevel.warning, 'tmdb: list failed (notFound)'),
        (LogLevel.warning, 'anilist: details failed (unreadable: TypeError)'),
      ]);
    },
  );

  test('a log that throws is ignored', () {
    var calls = 0;
    void log(LogLevel level, String message) {
      calls++;
      throw StateError('the log is closed');
    }

    expect(
      () => logFailure(log, 'tmdb', 'list', const MetadataOutcome(_offline)),
      returnsNormally,
    );
    expect(calls, 1, reason: 'the line was given to the log');
    expect(
      () => logFailure(null, 'tmdb', 'list', const MetadataOutcome(_offline)),
      returnsNormally,
      reason: 'and no log at all is no line',
    );
  });
}
