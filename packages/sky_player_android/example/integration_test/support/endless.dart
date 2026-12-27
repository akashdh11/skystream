// A server that never says how long its films are: they have no length, no size
// and no last line. And the channels that such a film must not be taken for.
// `sky_player_darwin` has the same ones.
import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

import 'origin.dart';

/// It runs in the test itself, and has its pictures from the origin.
final class Endless {
  Endless._(this._server) {
    _server.listen((request) => unawaited(_answer(request)));
    addTearDown(() async {
      _isOver = true;
      await _server.close(force: true);
      _client.close();
    });
  }

  static Future<Endless> open() async =>
      Endless._(await HttpServer.bind(InternetAddress.loopbackIPv4, 0));

  final HttpServer _server;
  final _client = HttpClient();
  final _open = Stopwatch()..start();
  bool _isOver = false;

  /// What was asked for, in order.
  final asked = <String>[];

  /// A pack of files, and no film. A few of its bytes look like the beginning of
  /// a sound, by chance, and nothing says how long that would be.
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

  /// The playlist of a film that is made while one looks: a minute at first, and
  /// from then on it grows three times as fast as it is played.
  Uri get growing => _uri('growing.m3u8');

  /// The playlist of a channel that has begun just now, and still has its
  /// beginning.
  Uri get young => _uri('young.m3u8');

  static const _segment = 6;
  static const _parts = 10;

  Uri _uri(String path) => Uri(
    scheme: 'http',
    host: '127.0.0.1',
    port: _server.port,
    path: '/$path',
  );

  Future<HttpClientResponse> _ask(Uri uri) async =>
      (await _client.getUrl(uri)).close();

  Future<Uint8List> _bytesOf(Uri uri) async {
    final bytes = BytesBuilder(copy: false);
    await (await _ask(uri)).forEach(bytes.add);
    return bytes.takeBytes();
  }

  Future<void> _answer(HttpRequest request) async {
    final response = request.response;
    try {
      final path = request.uri.path.substring(1);
      asked.add(path);
      switch (path) {
        case 'listed.m3u8':
          _list(response, _parts);
        case 'growing.m3u8':
          _list(response, _parts + _open.elapsed.inSeconds ~/ 2);
        case 'young.m3u8':
          _list(response, 4 + _open.elapsed.inSeconds ~/ _segment);
        case 'pack':
          _send(request, _pack);
        case 'film':
          await _sendFilm(request);
        case 'film-pipe':
          response.headers.contentType = ContentType.binary;
          await response.addStream(_withoutLength(await _ask(_film)));
        case 'recording':
          response.headers.contentType = ContentType.binary;
          // The origin hangs up on whoever takes longer than half a minute.
          final parts = [
            for (var i = 0; i < _parts; i++) await _bytesOf(_part(i)),
          ];
          parts.forEach(response.add);
        case 'channel':
          await _broadcast(response);
        default:
          response.statusCode = HttpStatus.notFound;
      }
      await response.close();
    } on Exception {
      // The player has gone away in the middle, which it may.
    }
  }

  void _list(HttpResponse response, int length) {
    response.headers.set('content-type', 'application/vnd.apple.mpegurl');
    response.write(
      '#EXTM3U\n#EXT-X-VERSION:3\n#EXT-X-TARGETDURATION:$_segment\n'
      '#EXT-X-MEDIA-SEQUENCE:0\n',
    );
    for (var i = 0; i < min(length, 100); i++) {
      response.write('#EXTINF:$_segment.0,\n${_part(i)}\n');
    }
  }

  Uri _part(int number) =>
      mediaUri('endless', 'hls/v480/seg${'$number'.padLeft(3, '0')}.ts');

  Uri get _film => mediaUri('endless', 'prog.mkv');

  Future<void> _broadcast(HttpResponse response) async {
    response.headers.contentType = ContentType('video', 'mp2t');
    response.bufferOutput = false;
    const before = 2;
    for (var i = _open.elapsed.inSeconds ~/ _segment; !_isOver; i++) {
      final bytes = await _bytesOf(_part(i % 100));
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
    final asking = await _client.getUrl(_film);
    final range = request.headers.value('range');
    if (range != null) asking.headers.set('range', range);
    final answer = await asking.close();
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
    final head = BytesBuilder();
    var isGiven = false;
    await for (final some in film) {
      if (isGiven) {
        yield some;
        continue;
      }
      head.add(some);
      if (head.length < 4096) continue;
      isGiven = true;
      final bytes = head.takeBytes();
      var found = 0;
      for (var i = 0; i < 4096 - 11; i++) {
        if (bytes[i] == 0x44 && bytes[i + 1] == 0x89 && bytes[i + 2] == 0x88) {
          bytes.setRange(i, i + 11, [0xec, 0x89, ...Uint8List(9)]);
          found++;
        }
      }
      if (found != 1) throw StateError('$found lengths in the head of the MKV');
      yield bytes;
    }
    if (!isGiven) yield head.takeBytes();
  }

  static void _send(HttpRequest request, Uint8List bytes) {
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
    response
      ..contentLength = to + 1 - from
      ..add(Uint8List.sublistView(bytes, from, to + 1));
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
