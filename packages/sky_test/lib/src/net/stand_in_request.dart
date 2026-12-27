/// One request a stand-in served: what arrived, when, and the status it was
/// answered with.
///
/// TMDB's, AniList's, Trakt's and Stremio's stand-ins keep one for each
/// request they answer, so a test reads from their log what reached the server
/// and how it went: a call that sent nothing, one that was asked again with
/// `If-None-Match` and answered 304, one that was answered 200.
final class StandInRequest {
  /// A record of one request. [query] and [headers] are copied, and cannot be
  /// changed through the record.
  StandInRequest({
    required this.method,
    required this.path,
    required Map<String, String> query,
    required Map<String, String> headers,
    this.body,
    required this.at,
    required this.status,
  }) : query = Map.unmodifiable(query),
       headers = Map.unmodifiable(headers);

  /// The HTTP method as the client sent it, such as `GET`.
  final String method;

  /// The request path without its query, such as `/3/movie/1`.
  final String path;

  /// The query's parameters by name, decoded, read-only. A name given more
  /// than once holds its last value, and an address whose query is not UTF-8
  /// holds none.
  ///
  /// It holds each parameter as the client sent it, a key among them, such as
  /// TMDB's `api_key`: a test may read it, to check the key a request carried,
  /// but must never log or write it. [toString] leaves every value out.
  final Map<String, String> query;

  /// The request's headers by lower-case name, read-only. A header sent more
  /// than once is joined with `, `.
  final Map<String, String> headers;

  /// The request's body as text, or null when it had none.
  final String? body;

  /// When the request arrived, by the clock of the process the stand-in runs
  /// in.
  final DateTime at;

  /// The status the stand-in answered the request with.
  final int status;

  /// The method, the path, the names of the query's parameters and the status.
  ///
  /// No value of the query or the headers is in it, so a key a test planted
  /// never reaches the test's output.
  @override
  String toString() => '$method $path (${query.keys.join(', ')}): $status';
}
