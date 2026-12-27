/// How the stand-ins answer: the reply each sends, the failures their
/// `failNext` arms, and the one loop that answers and logs every request a
/// route of theirs receives.
///
/// `TmdbStandIn`, `AniListStandIn`, `TraktStandIn` and `StremioStandIn` share
/// it, so that a fix to how a request is answered lands in all four.
/// sky_test's barrel does not export it.
library;

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data' show BytesBuilder;

import 'stand_in_request.dart';

/// The content type of a stand-in's JSON answers, as dart:io writes
/// `ContentType.json`.
const standInJsonType = 'application/json; charset=utf-8';

/// A request a stand-in's route refuses as malformed: answered 400, in the
/// route's error shape.
final class StandInMalformed implements Exception {
  const StandInMalformed(this.message);

  /// Why, in words of the stand-in's own: never a value from the request.
  final String message;
}

/// An answer, ready to send: a status, headers, and a body or none.
final class StandInReply {
  const StandInReply(this.status, this.headers, [this.body]);

  /// [body] as JSON, labelled [standInJsonType].
  factory StandInReply.json(int status, Object? body) => StandInReply(
    status,
    const {HttpHeaders.contentTypeHeader: standInJsonType},
    utf8.encode(jsonEncode(body)),
  );

  /// A failure a stand-in's `failNext` arms.
  ///
  /// [body] goes as it is written when it is a `String`, as JSON when it is
  /// anything else, and not at all when it is null. JSON is labelled
  /// [standInJsonType] unless [headers] give a content type of their own.
  /// [headers] is copied, so a test that changes its map later changes nothing
  /// armed.
  factory StandInReply.failure(
    int status,
    Map<String, String> headers,
    Object? body,
  ) => switch (body) {
    null => StandInReply(status, {...headers}),
    final String text => StandInReply(status, {...headers}, utf8.encode(text)),
    _ => StandInReply(status, {
      HttpHeaders.contentTypeHeader: standInJsonType,
      ...headers,
    }, utf8.encode(jsonEncode(body))),
  };

  final int status;
  final Map<String, String> headers;
  final List<int>? body;
}

/// Arms [times] failures after those already in [failures], each answering
/// [status] with [headers] and [body], as [StandInReply.failure] builds it.
///
/// [status] is an HTTP status, from 100 to 599, and [times] is at least 1:
/// anything else is a [RangeError], and arms nothing.
///
/// [headers] may hold no empty name, and neither `content-length` nor
/// `transfer-encoding`, in any case, since [serveStandIn] frames each answer
/// itself (plan 3K, Ruling 3K-20, N1). dart:io takes each of them, and the
/// answer breaks: a header line no client parses, a body labelled as encoded
/// and sent plain, or no answer at all while the log records the failure's
/// status. Any of them is an [ArgumentError], and arms nothing, whatever the
/// other headers beside it.
void armStandInFailures(
  List<StandInReply> failures,
  int status, {
  required int times,
  required Map<String, String> headers,
  required Object? body,
}) {
  if (status < 100 || status > 599) {
    throw RangeError.range(status, 100, 599, 'status');
  }
  if (times < 1) throw RangeError.range(times, 1, null, 'times');
  for (final name in headers.keys) {
    if (name.isEmpty) {
      throw ArgumentError.value(name, 'headers', 'A header has a name.');
    }
    if (_framingHeaders.contains(name.toLowerCase())) {
      throw ArgumentError.value(
        name,
        'headers',
        'The stand-in frames its answers itself.',
      );
    }
  }
  final failure = StandInReply.failure(status, headers, body);
  for (var n = 0; n < times; n++) {
    failures.add(failure);
  }
}

/// The headers that frame an answer, by their lowercase names, which
/// [serveStandIn] sets itself: a failure may not arm them.
const _framingHeaders = {'content-length', 'transfer-encoding'};

/// A route's own answer to a request no armed failure took, from the request,
/// its address's query (each name with every value it was given) and its
/// body. It throws [StandInMalformed] for a malformed request.
typedef StandInAnswer = StandInReply Function(
  HttpRequest request,
  Map<String, List<String>> query,
  List<int> body,
);

/// An error in a route's own shape, for a 400 or a 500 the stand-in answers
/// itself, with a message of its own.
typedef StandInError = StandInReply Function(int status, String message);

/// Answers [request] for one of a stand-in's routes, and logs it in [log].
///
/// 1. The first failure armed in [failures] answers it, whatever it is.
/// 2. Otherwise [answer] does. An address whose query is not UTF-8 is
///    malformed before [answer] sees it.
///
/// A malformed request is answered [error]'s 400. Any other error in [answer]
/// is a fault of the stand-in's own, answered [error]'s 500, so that no
/// request is left waiting. So is an answer with a header dart:io refuses to
/// send, which only a header a test armed with `failNext` can be.
///
/// The request is logged before its answer goes, with the status it is
/// answered with, so a test that has the answer finds it. A query that is not
/// UTF-8 is logged as none. A request whose client goes away before its body
/// has arrived is neither answered nor logged, and a client that goes away
/// before its answer is no error.
Future<void> serveStandIn(
  HttpRequest request, {
  required List<StandInReply> failures,
  required List<StandInRequest> log,
  required StandInAnswer answer,
  required StandInError error,
}) async {
  final at = DateTime.now();
  final List<int> body;
  try {
    final bytes = BytesBuilder(copy: false);
    await request.forEach(bytes.add);
    body = bytes.takeBytes();
  } on IOException {
    // The client went away before its request was whole: nobody waits for
    // an answer.
    return;
  }
  // Null when the address's query is not UTF-8.
  Map<String, List<String>>? query;
  var recorded = const <String, String>{};
  try {
    query = request.uri.queryParametersAll;
    recorded = request.uri.queryParameters;
  } on FormatException {
    query = null;
  }
  final response = request.response;
  final sent = _head(
    response,
    failures.isNotEmpty
        ? failures.removeAt(0)
        : _answer(request, query, body, answer, error),
    error,
  );
  final headers = <String, String>{};
  request.headers.forEach((name, values) {
    headers[name] = values.join(', ');
  });
  // Logged before the answer goes, so a test that has the answer finds it.
  log.add(
    StandInRequest(
      method: request.method,
      path: request.uri.path,
      query: recorded,
      headers: headers,
      body: body.isEmpty
          ? null
          : const Utf8Decoder(allowMalformed: true).convert(body),
      at: at,
      status: sent.status,
    ),
  );
  try {
    final bytes = sent.body;
    if (bytes != null) {
      response
        ..contentLength = bytes.length
        ..add(bytes);
    }
    await response.close();
  } on IOException {
    // The client went away before its answer: there is no one to tell.
  }
}

/// [answer]'s reply to a request no armed failure took, or [error]'s: a 400
/// for a malformed request, a 500 for a fault of the stand-in's own.
StandInReply _answer(
  HttpRequest request,
  Map<String, List<String>>? query,
  List<int> body,
  StandInAnswer answer,
  StandInError error,
) {
  try {
    if (query == null) {
      throw const StandInMalformed("The address's query is not UTF-8.");
    }
    return answer(request, query, body);
  } on StandInMalformed catch (malformed) {
    return error(HttpStatus.badRequest, malformed.message);
  } on Object catch (fault) {
    return error(
      HttpStatus.internalServerError,
      'The stand-in failed (${fault.runtimeType}).',
    );
  }
}

/// Puts [reply]'s status and headers on [response], and gives the reply that
/// will go: [reply], or [error]'s 500 when dart:io refuses one of its headers.
///
/// Nothing has gone to the client yet, so the answer can still change.
StandInReply _head(
  HttpResponse response,
  StandInReply reply,
  StandInError error,
) {
  try {
    _putHead(response, reply);
    return reply;
  } on Object {
    // dart:io refused a header: a name or a value it can't send. Only
    // failNext arms one, and it arms no length (armStandInFailures).
    response.headers.clear();
    final refused = error(
      HttpStatus.internalServerError,
      'dart:io refused a header that failNext armed.',
    );
    _putHead(response, refused);
    return refused;
  }
}

void _putHead(HttpResponse response, StandInReply reply) {
  response.statusCode = reply.status;
  // dart:io labels every answer text/plain unless told otherwise. An answer
  // with no body, a 304 among them, has nothing to label.
  if (reply.body == null) {
    response.headers.removeAll(HttpHeaders.contentTypeHeader);
  }
  reply.headers.forEach(response.headers.set);
}
