// A server that never says how long its films are: they have no length, no size
// and no last line. And the channels that such a film must not be taken for.
import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

import 'fetcher.dart';
import 'harness.dart';

final class Endless {
  Endless._(this._server, this._origin) {
    _server.listen((request) => unawaited(_answer(request)));
    addTearDown(() async {
      _isOver = true;
      await _server.close(force: true);
      await _fetcher.close();
    });
  }

  static Future<Endless> open(Origin origin) async =>
      Endless._(await HttpServer.bind(InternetAddress.loopbackIPv4, 0), origin);

  final HttpServer _server;
  final Origin _origin;
  final _fetcher = Fetcher();
  final _open = Stopwatch()..start();
  bool _isOver = false;

  /// What its addresses say, as at a door.
  String host = '127.0.0.1';

  /// How often [channel] was asked for.
  int askedForChannel = 0;

  /// For so long the channel sends nothing, on lines that stay open.
  void hush(Duration time) => _hushedUntil = _open.elapsed + time;
  Duration _hushedUntil = Duration.zero;

  /// Before each answer but a playlist's.
  Duration wait = Duration.zero;

  /// A pack of files, and no film. A few of its bytes look like the beginning of
  /// a sound to FFmpeg, by chance, and it finds neither a picture nor a length.
  Uri get pack => _uri('pack');

  /// An MKV without its length. With [hasRanges] the server says how large it
  /// is, and sends any part of it; without them it sends all of it, and no size.
  Uri film({required bool hasRanges}) => _uri(hasRanges ? 'film' : 'film-pipe');

  /// A minute of a transport stream, as fast as it goes. Nothing says that it is
  /// a film.
  Uri get recording => _uri('recording');

  /// The same bytes as a channel sends them: the last seconds at once, and then
  /// no faster than they are played.
  Uri get channel => _uri('channel');

  /// A minute as a playlist, whose last line is missing.
  Uri get listed => _uri('listed.m3u8');

  /// The same, and its segments are counted from 5 on: a film may do that.
  Uri get counted => _uri('counted.m3u8');

  /// The same two, with a picture that AVPlayer can't show there.
  Uri listedForMpv(String format) => _uri('listed-$format.m3u8');
  Uri countedForMpv(String format) => _uri('counted-$format.m3u8');

  /// The playlist of a film that is made while one looks: a minute at first, and
  /// from then on it grows three times as fast as it is played. Its segments are
  /// counted from 5 on.
  Uri get growing => _uri('growing.m3u8');

  /// The playlist of a channel that is a minute old and keeps all it has shown.
  /// Its segments are shorter than it says, as those of many encoders are.
  Uri get young => _uri('young.m3u8');

  static const _segment = 6;
  static const _parts = 10;

  Uri _uri(String path) =>
      Uri(scheme: 'http', host: host, port: _server.port, path: '/$path');

  Future<void> _answer(HttpRequest request) async {
    final response = request.response;
    try {
      final path = request.uri.path.substring(1);
      if (!path.endsWith('.m3u8')) await Future<void>.delayed(wait);
      switch (path) {
        case 'listed.m3u8':
          await _list(response, _parts);
        case 'counted.m3u8':
          await _list(response, _parts, first: 5);
        case 'listed-hevc.m3u8' || 'listed-mpeg2.m3u8' || 'counted-hevc.m3u8':
          final [name, format] = path.split('.').first.split('-');
          await _list(
            response,
            _parts,
            first: name == 'counted' ? 5 : 0,
            part: (i) => _formatPart(format, i),
          );
        case 'growing.m3u8':
          await _list(
            response,
            _parts + _open.elapsed.inSeconds ~/ 2,
            first: 5,
          );
        case 'young.m3u8':
          await _list(
            response,
            _parts + _open.elapsed.inSeconds ~/ _segment,
            target: _segment * 3 ~/ 2,
          );
        case 'pack':
          await _send(request, _pack);
        case 'film':
          await _sendFilm(request);
        case 'film-pipe':
          response.headers.contentType = ContentType.binary;
          await _pour(response, _film);
        case 'recording':
          response.headers.contentType = ContentType.binary;
          for (var i = 0; i < _parts; i++) {
            await _pour(response, _part(i));
          }
        case 'channel':
          askedForChannel++;
          await _broadcast(response);
        default:
          response.statusCode = HttpStatus.notFound;
      }
      await response.close();
    } on Exception {
      // The player has gone away in the middle, which it may.
    } on StateError {
      // So has the test, and its fetcher is closed.
      if (!_isOver) rethrow;
    }
  }

  Future<void> _list(
    HttpResponse response,
    int length, {
    int target = _segment,
    int first = 0,
    Uri Function(int number)? part,
  }) async {
    response.headers.set('content-type', 'application/vnd.apple.mpegurl');
    response.write(
      '#EXTM3U\n#EXT-X-VERSION:3\n#EXT-X-TARGETDURATION:$target\n'
      '#EXT-X-MEDIA-SEQUENCE:$first\n',
    );
    for (var i = 0; i < min(length, 100); i++) {
      response.write('#EXTINF:$_segment.0,\n${(part ?? _part)(i)}\n');
    }
  }

  Uri _part(int number) =>
      _origin.media('hls/v480/seg${'$number'.padLeft(3, '0')}.ts');

  Uri _formatPart(String format, int number) =>
      _origin.media('formats/${format}_ts/seg${'$number'.padLeft(3, '0')}.ts');

  Uri get _film => _origin.media('prog.mkv');

  /// All of [uri], and in it no length.
  Future<void> _pour(HttpResponse response, Uri uri) async {
    final answer = await (await _fetcher.ask(uri)).close();
    await response.addStream(_withoutLength(answer));
  }

  Future<void> _broadcast(HttpResponse response) async {
    response.headers.contentType = ContentType('video', 'mp2t');
    response.bufferOutput = false;
    const before = 2;
    for (var i = _open.elapsed.inSeconds ~/ _segment; !_isOver; i++) {
      final answer = await (await _fetcher.ask(_part(i % 100))).close();
      final bytes = Uint8List.fromList(
        await answer.expand((it) => it).toList(),
      );
      // Its last byte is due when its last picture is, by the channel's clock.
      const pieces = 24;
      final step = (bytes.length / pieces).ceil();
      for (var piece = 0; piece < pieces; piece++) {
        final due = Duration(
          milliseconds: ((i - before + (piece + 1) / pieces) * _segment * 1000)
              .round(),
        );
        if (due > _open.elapsed) {
          await response.flush();
          await Future<void>.delayed(due - _open.elapsed);
        }
        while (_open.elapsed < _hushedUntil && !_isOver) {
          await Future<void>.delayed(const Duration(milliseconds: 100));
        }
        response.add(
          Uint8List.sublistView(
            bytes,
            min(piece * step, bytes.length),
            min((piece + 1) * step, bytes.length),
          ),
        );
      }
    }
  }

  Future<void> _sendFilm(HttpRequest request) async {
    final asked = await _fetcher.ask(_film);
    final range = request.headers.value('range');
    if (range != null) asked.headers.set('range', range);
    final answer = await asked.close();
    final response = request.response..statusCode = answer.statusCode;
    for (final name in ['content-range', 'accept-ranges']) {
      final value = answer.headers.value(name);
      if (value != null) response.headers.set(name, value);
    }
    response.headers.contentType = ContentType.binary;
    response.contentLength = answer.contentLength;
    final isItsHead = range == null || range.startsWith('bytes=0-');
    await response.addStream(isItsHead ? _withoutLength(answer) : answer);
  }

  /// Its first bytes with the length taken out. Something that means nothing
  /// stands there, so that all else keeps its place.
  static Stream<List<int>> _withoutLength(Stream<List<int>> film) async* {
    var isFirst = true;
    await for (final some in film) {
      if (!isFirst) {
        yield some;
        continue;
      }
      isFirst = false;
      final bytes = Uint8List.fromList(some);
      for (var i = 0; i < min(bytes.length - 11, 4096); i++) {
        if (bytes[i] == 0x44 && bytes[i + 1] == 0x89 && bytes[i + 2] == 0x88) {
          bytes.setRange(i, i + 11, [0xec, 0x89, ...Uint8List(9)]);
        }
      }
      yield bytes;
    }
  }

  static Future<void> _send(HttpRequest request, Uint8List bytes) async {
    final response = request.response;
    final asked = RegExp(r'^bytes=(\d+)-(\d*)$')
        .firstMatch(request.headers.value('range') ?? '');
    final from = int.parse(asked?[1] ?? '0');
    final last = bytes.length - 1;
    final to = min(int.tryParse(asked?[2] ?? '') ?? last, last);
    if (from > to) {
      response.statusCode = HttpStatus.requestedRangeNotSatisfiable;
      return;
    }
    if (asked != null) {
      response.statusCode = HttpStatus.partialContent;
      response.headers.set('content-range', 'bytes $from-$to/${bytes.length}');
    }
    response.headers
      ..contentType = ContentType.binary
      ..set('accept-ranges', 'bytes');
    response.contentLength = to + 1 - from;
    if (request.method != 'HEAD') {
      response.add(Uint8List.sublistView(bytes, from, to + 1));
    }
  }

  /// The head of a ZIP with one file in it, and noise. In that stand six frames
  /// of E-AC-3, with their checksums, and nowhere else the mark of one.
  static final _pack = () {
    final random = Random(1);
    const name = 'A.Made.Up.Film.mkv';
    final bytes = Uint8List(6 << 20);
    for (var i = 0; i < bytes.length; i++) {
      bytes[i] = random.nextInt(256);
      if (i > 0 && bytes[i] == 0x77 && bytes[i - 1] == 0x0b) bytes[i] = 0;
    }
    bytes.setAll(0, [
      ...[0x50, 0x4b, 3, 4, 45, 0, 8, 8, 8, 0, 0xd1, 0x7c, 0x97, 0x5d],
      ...[0, 0, 0, 0, 255, 255, 255, 255, 255, 255, 255, 255],
      ...[name.length, 0, 0, 0],
      ...name.codeUnits,
    ]);
    for (var i = 0; i < 6; i++) {
      _writeFrame(Uint8List.sublistView(bytes, 3048 + i * 256, 3304 + i * 256));
    }
    return bytes;
  }();

  /// [frame] holds noise. Two channels at 48 kHz, in six blocks.
  static void _writeFrame(Uint8List frame) {
    frame.setAll(0, [0x0b, 0x77, 0, frame.length ~/ 2 - 1, 0x34, 0x87]);
    var sum = 0;
    for (var i = 2; i < frame.length - 2; i++) {
      sum ^= frame[i] << 8;
      for (var bit = 0; bit < 8; bit++) {
        sum = (sum << 1) ^ (sum & 0x8000 == 0 ? 0 : 0x18005);
      }
    }
    frame
      ..[frame.length - 2] = sum >> 8
      ..[frame.length - 1] = sum & 255;
  }
}
