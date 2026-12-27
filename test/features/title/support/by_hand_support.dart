/// TMDB as the tests of the search by hand need it (plan 4D, Task 4D-9): a wire
/// that answers a name with the titles a test gives for it.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:sky_core/sky_core.dart' show TmdbKind;
import 'package:sky_data/sky_data.dart' show TmdbClient;

/// A title TMDB knows: its kind, its id, its name and its year.
typedef TmdbRow = (TmdbKind, int, String, int?);

final class TmdbNames implements HttpClientAdapter {
  /// What each name finds; nothing for one that isn't here.
  final found = <String, List<TmdbRow>>{};

  /// The names whose answers wait for the test.
  final held = <String, Completer<void>>{};

  /// Whether nobody gets through, and whether there is a key to ask with.
  bool isDown = false;
  bool hasKey = true;

  /// The names it was asked for, in order, and how many of those were ended.
  final asked = <String>[];
  int ended = 0;

  /// A client that asks it.
  TmdbClient client() => TmdbClient(
    dio: () => Dio()..httpClientAdapter = this,
    apiKey: () => hasKey ? 'made-up-key' : ' ',
    log: (_, _) {},
  );

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final name = options.uri.queryParameters['query']!;
    asked.add(name);
    if (isDown) {
      throw DioException(
        requestOptions: options,
        type: DioExceptionType.connectionError,
      );
    }
    if (held[name] case final gate?) {
      var isEnded = false;
      await Future.any([
        gate.future,
        if (cancelFuture != null) cancelFuture.then((_) => isEnded = true),
      ]);
      if (isEnded) {
        ended++;
        throw DioException.requestCancelled(
          requestOptions: options,
          reason: null,
        );
      }
    }
    final rows = found[name] ?? const [];
    return ResponseBody.fromString(
      jsonEncode({
        'page': 1,
        'total_pages': 1,
        'total_results': rows.length,
        'results': [
          for (final (kind, id, title, year) in rows)
            {
              'media_type': kind.name,
              'id': id,
              (kind == TmdbKind.movie ? 'title' : 'name'): title,
              if (year != null)
                (kind == TmdbKind.movie ? 'release_date' : 'first_air_date'):
                    '$year-06-01',
            },
        ],
      }),
      200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}
