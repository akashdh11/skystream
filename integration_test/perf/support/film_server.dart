/// The film the player's idle suite plays, served from the suite's own process,
/// so that the suite needs no network, no host and nobody's film.
library;

import 'dart:convert';
import 'dart:io';

/// Serves [film], 150 s of one colour with silence. It is made for this suite:
///
/// ```
/// ffmpeg -f lavfi -i "color=c=0x305070:s=320x180:r=24" \
///   -f lavfi -i "anullsrc=r=16000:cl=mono" -t 150 -c:v libx264 \
///   -profile:v baseline -level 3.0 -preset veryslow -crf 40 -g 360 \
///   -keyint_min 360 -sc_threshold 0 -c:a aac -b:a 8k -chunk_duration 5000000 \
///   -movflags +faststart -map_metadata -1 -fflags +bitexact film.mp4
/// ```
final class FilmServer {
  FilmServer._(this._server, this._film)
    : film = Uri.parse(
        'http://${_server.address.address}:${_server.port}/film.mp4',
      ) {
    _server.listen((request) => _answer(request).ignore());
  }

  static Future<FilmServer> start() async => FilmServer._(
    await HttpServer.bind(InternetAddress.loopbackIPv4, 0),
    gzip.decode(base64.decode(_packed)),
  );

  static const Duration length = Duration(seconds: 150);

  final HttpServer _server;
  final List<int> _film;
  final Uri film;

  Future<void> close() => _server.close(force: true);

  /// The film, or the stretch of it that is asked for: a player reads an MP4 in
  /// pieces.
  Future<void> _answer(HttpRequest request) async {
    final response = request.response;
    if (request.uri.path != film.path) {
      response.statusCode = HttpStatus.notFound;
      return response.close();
    }
    final asked = RegExp(r'^bytes=(\d+)-(\d*)$')
        .firstMatch(request.headers.value(HttpHeaders.rangeHeader) ?? '');
    final from = int.parse(asked?[1] ?? '0');
    if (from >= _film.length) {
      response.statusCode = HttpStatus.requestedRangeNotSatisfiable;
      return response.close();
    }
    final last = int.tryParse(asked?[2] ?? '') ?? _film.length - 1;
    final to = last < _film.length ? last + 1 : _film.length;
    response.headers
      ..contentType = ContentType('video', 'mp4')
      ..set(HttpHeaders.acceptRangesHeader, 'bytes');
    if (asked != null) {
      response
        ..statusCode = HttpStatus.partialContent
        ..headers.set(
          HttpHeaders.contentRangeHeader,
          'bytes $from-${to - 1}/${_film.length}',
        );
    }
    response.contentLength = to - from;
    if (request.method != 'HEAD') response.add(_film.sublist(from, to));
    await response.close();
  }

  static const _packed =
      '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';
}
