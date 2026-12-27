import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import 'real_evening.dart';

/// Films whose server doesn't say how long they are, a file that is none, and the
/// channels that nobody may take them for. They are made of the films of
/// [makeFilms] in [folder].
///
/// The engine for macOS has the same sources in its example.
final class EndlessFilms {
  EndlessFilms._(this.folder, this._server) {
    _server.listen((request) => unawaited(_answer(request).catchError((_) {})));
  }

  static Future<EndlessFilms> open(String folder) async {
    final it = EndlessFilms._(
      folder,
      await HttpServer.bind(InternetAddress.loopbackIPv4, 0),
    );
    if (!File(p.join(folder, 'endless.mkv')).existsSync()) {
      await makeWithFfmpeg(folder, [
        ...['-i', 'channel.ts', '-c', 'copy', '-bsf:a', 'aac_adtstoasc'],
        'endless.mkv',
      ]);
    }
    addTearDown(it._end);
    return it;
  }

  final String folder;
  final HttpServer _server;
  final _open = Stopwatch()..start();
  bool _isOver = false;

  double get _second => _open.elapsedMilliseconds / 1000;

  Future<void> _end() async {
    _isOver = true;
    await _server.close(force: true);
  }

  /// A pack of files, and no film. By chance a few of its bytes look like the
  /// beginning of a sound to FFmpeg, which finds neither a picture nor a length.
  /// With [hasRanges] the server says how large it is, and sends any part of it.
  String pack({required bool hasRanges}) =>
      _uri(hasRanges ? 'pack' : 'pack-pipe');

  /// An MKV without its length.
  String film({required bool hasRanges}) =>
      _uri(hasRanges ? 'film' : 'film-pipe');

  /// Two minutes of a transport stream, as fast as it goes. Nothing says that it
  /// is a film.
  String get recording => _uri('recording');

  /// The same bytes as a channel sends them: the last seconds at once, and then
  /// no faster than they are played.
  String get channel => _uri('channel');

  /// Two minutes as a playlist, whose last line is missing.
  String get listed => _uri('listed.m3u8');

  /// The playlist of a film that is made while one looks: half a minute at first,
  /// and from then on it grows three times as fast as it is played.
  String get growing => _uri('growing.m3u8');

  /// A channel whose playlist still has its first part.
  String get begun => _uri('begun.m3u8');

  /// A channel whose playlist has dropped its first parts.
  String get sliding => _uri('sliding.m3u8');

  String _uri(String path) => 'http://127.0.0.1:${_server.port}/$path';

  Future<void> _answer(HttpRequest request) async {
    final response = request.response;
    final path = request.uri.path.substring(1);
    try {
      switch (path) {
        case 'listed.m3u8':
          _list(response, 0, 60);
        case 'growing.m3u8':
          _list(response, 0, 15 + (_second * 3) ~/ 2);
        case 'begun.m3u8':
          _list(response, 0, 6 + _second ~/ 2);
        case 'sliding.m3u8':
          _list(response, 7 + _second ~/ 2, 6);
        case 'pack' || 'film':
          await _sendParts(request, path == 'pack' ? _pack : _film);
        case 'pack-pipe':
          response.add(_pack);
        case 'film-pipe':
          response.add(_film);
        case 'recording':
          response.add(_read('channel.ts'));
        case 'channel':
          await _broadcast(response);
        default:
          final file = File(p.join(folder, path));
          if (!file.existsSync()) {
            response.statusCode = HttpStatus.notFound;
          } else {
            response.contentLength = file.lengthSync();
            await response.addStream(file.openRead());
          }
      }
    } finally {
      await response.close();
    }
  }

  Uint8List _read(String name) => File(p.join(folder, name)).readAsBytesSync();

  /// Parts of two seconds each, from [first] on.
  void _list(HttpResponse response, int first, int count) {
    response.headers.contentType = ContentType('application', 'x-mpegurl');
    response.write(
      '#EXTM3U\n#EXT-X-VERSION:3\n#EXT-X-TARGETDURATION:2\n'
      '#EXT-X-MEDIA-SEQUENCE:$first\n',
    );
    for (var i = first; i < min(first + count, 60); i++) {
      response.write('#EXTINF:2.0,\nhls/$i.ts\n');
    }
  }

  Future<void> _broadcast(HttpResponse response) async {
    final film = _read('channel.ts');
    response
      ..headers.contentType = ContentType('video', 'mp2t')
      ..bufferOutput = false;
    final since = _second;
    final second = film.length / 120;
    const before = 6;
    for (var sent = 0; !_isOver && sent < film.length;) {
      final due = min(
        film.length,
        ((_second - since + before) * second).ceil(),
      );
      response.add(Uint8List.sublistView(film, sent, due));
      await response.flush();
      sent = due;
      await Future<void>.delayed(const Duration(milliseconds: 200));
    }
  }

  Future<void> _sendParts(HttpRequest request, Uint8List bytes) async {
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
    response.headers.set('accept-ranges', 'bytes');
    response.contentLength = to + 1 - from;
    if (request.method != 'HEAD') {
      response.add(Uint8List.sublistView(bytes, from, to + 1));
    }
  }

  /// The MKV with its length taken out. Something that means nothing stands
  /// there, so that all else keeps its place.
  late final Uint8List _film = () {
    final bytes = _read('endless.mkv');
    for (var i = 0; i < 4096; i++) {
      if (bytes[i] == 0x44 && bytes[i + 1] == 0x89 && bytes[i + 2] == 0x88) {
        bytes.setRange(i, i + 11, [0xec, 0x89, ...Uint8List(9)]);
        return bytes;
      }
    }
    throw StateError('The film has no length to take out.');
  }();

  /// The head of a ZIP with one file in it, and noise. In that stand six frames
  /// of E-AC-3, with their checksums, and nowhere else the mark of one.
  static final Uint8List _pack = () {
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
