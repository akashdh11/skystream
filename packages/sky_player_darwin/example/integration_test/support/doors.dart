// A small server of a test's own, in front of the origin's files. It sees the
// headers of each request, and can send a viewer elsewhere. Two of them are two
// hosts.
import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'fetcher.dart';
import 'harness.dart';
import 'pieces.dart';

/// What a door has seen of one request. Names of headers alone: a test may print
/// it.
typedef Knock = ({String path, Set<String> headers, Set<String> cookies});

final class Door {
  Door._(this._server, this._origin) {
    _server.listen((request) => unawaited(_answer(request)));
    addTearDown(() async {
      _isOver = true;
      await _server.close(force: true);
      await _fetcher.close();
    });
  }

  static Future<Door> open(Origin origin) async =>
      Door._(await HttpServer.bind(InternetAddress.loopbackIPv4, 0), origin);

  final HttpServer _server;
  final Origin _origin;
  final _fetcher = Fetcher();
  bool _isOver = false;

  /// The headers a test sends, each with a value that no player has by itself.
  static const headers = {
    'Authorization': 'made-up-1',
    'Cookie': 'own=made-up-2',
    'Referer': 'http://made-up-3.test/',
    'User-Agent': 'made-up-4',
    'X-Made-Up': 'made-up-5',
  };

  /// Every request, in its order. [Knock.headers] has those of [headers] that came
  /// with their value.
  final knocks = <Knock>[];

  /// AVPlayer's own number for each time that it opens a film, in their order.
  final openings = <String>{};

  /// Where [sendsOn] sends a request, and where the playlists say that their
  /// segments and keys are if [namesNext].
  Door? next;
  bool Function(String path) sendsOn = (_) => false;
  bool namesNext = false;

  /// A cookie that comes with each playlist.
  String? cookie;

  /// The type of a playlist, in place of the right one.
  String playlistType = 'application/vnd.apple.mpegurl';

  /// This door sends files from the last full piece of so many bytes on, and says
  /// that it is the place that was asked for, as some TV archives do.
  int? piece;

  /// The files that nobody has put here: a 404 each time.
  bool Function(String path) lacks = (_) => false;

  /// How long it thinks before it answers.
  Duration Function(String path) thinks = (_) => Duration.zero;

  /// The master offers the sound without a picture as well, for a slow line.
  bool offersSoundAlone = false;

  /// False: a channel that began [parts] parts of six seconds before this door
  /// opened. Its playlists have no last line, and grow.
  bool hasEnd = true;
  int parts = 10;
  final _open = Stopwatch()..start();

  /// The address of [path] here. A playlist may be called anything: `as` is the
  /// name it goes by, in the same folder.
  Uri uri(String path, {String? as}) {
    if (as == null) return _uri(path);
    final name = path.substring(0, path.lastIndexOf('/') + 1) + as;
    _names[name] = path;
    return _uri(name);
  }

  final _names = <String, String>{};

  /// What its addresses say. By another name than the number it isn't the device
  /// itself to the engine.
  String host = '127.0.0.1';

  Uri _uri(String path) =>
      Uri(scheme: 'http', host: host, port: _server.port, path: '/$path');

  Future<void> _answer(HttpRequest request) async {
    final path = request.uri.path.substring(1);
    knocks.add((
      path: path,
      headers: {
        for (final MapEntry(:key, :value) in headers.entries)
          if (request.headers.value(key)?.contains(value) ?? false) key,
      },
      cookies: {for (final it in request.cookies) it.name},
    ));
    if (request.headers.value('x-playback-session-id') case final number?) {
      openings.add(number);
    }
    final response = request.response;
    try {
      // Decided when it is asked, and said later.
      final isMissing = lacks(path);
      await Future<void>.delayed(thinks(path));
      if (sendsOn(path)) {
        await response.redirect(next!._uri(path));
        return;
      }
      if (isMissing) {
        response.statusCode = HttpStatus.notFound;
        await response.close();
        return;
      }
      final file = _names[path] ?? path;
      final asked = await _fetcher.ask(_origin.media(file));
      final range = request.headers.value('range');
      if (range != null) {
        final piece = this.piece;
        asked.headers.set(
          'range',
          piece == null ? range : rangeInPieces(range, piece),
        );
      }
      final answer = await asked.close();
      response.statusCode = answer.statusCode;
      if (!file.endsWith('.m3u8')) {
        for (final name in ['content-type', 'content-range', 'accept-ranges']) {
          final value = answer.headers.value(name);
          if (value != null) response.headers.set(name, value);
        }
        final wrong = piece == null || range == null
            ? null
            : answerInPieces(range, answer);
        if (wrong case (:final says, :final length, :final body)) {
          response.headers.set('content-range', says);
          response.contentLength = length;
          await response.addStream(body);
          await response.close();
          return;
        }
        response.contentLength = answer.contentLength;
        await answer.pipe(response);
        return;
      }
      final text = String.fromCharCodes(
        await answer.expand((it) => it).toList(),
      );
      response.headers.set('content-type', playlistType);
      if (cookie case final cookie?) {
        response.headers.set('set-cookie', '$cookie=1; Path=/');
      }
      response.write(_written(text, file));
      await response.close();
    } on Exception {
      // The player has gone away in the middle, which it may.
    } on StateError {
      // So has the test, and its fetcher is closed.
      if (!_isOver) rethrow;
    }
  }

  String _written(String playlist, String file) {
    var text = playlist;
    if (offersSoundAlone && text.contains('#EXT-X-STREAM-INF')) {
      text =
          '${text.trimRight()}\n'
          '#EXT-X-STREAM-INF:BANDWIDTH=140000,CODECS="mp4a.40.2",'
          'AUDIO="aud",SUBTITLES="subs"\n'
          'aud_eng/index.m3u8\n';
    }
    if (!hasEnd && text.contains('#EXTINF')) {
      final parts = text
          .replaceAll('#EXT-X-PLAYLIST-TYPE:VOD\n', '')
          .split('#EXTINF');
      final sent = this.parts + _open.elapsed.inSeconds ~/ 6;
      text = parts.take(1 + sent).join('#EXTINF');
    }
    if (!namesNext || !text.contains('#EXTINF')) return text;
    final folder = next!._uri(file.substring(0, file.lastIndexOf('/') + 1));
    return text
        .replaceAllMapped(
          RegExp(r'^([^#\s].*)$', multiLine: true),
          (it) => '$folder${it[1]}',
        )
        .replaceAllMapped(
          RegExp('URI="([^"]+)"'),
          (it) => 'URI="$folder${it[1]}"',
        );
  }
}
