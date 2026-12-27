// The site that the device round of plan 5B downloads from. It runs on the
// computer; an emulator reaches it at 10.0.2.2, a simulator and a desktop at
// 127.0.0.1. Nobody outside this computer reaches it.
//
//   dart run tool/film_site.dart PORT [FOLDER]
//
// /film?i=3&mb=40       the film number 3, 40 MB: each byte is a function of its
//                       place, so the app can tell whether what it has is right
// /files/A/a.m3u8       what is in FOLDER: streams, each in a folder of its own.
//                       For /ctl and /log its number is that folder's name
// /ctl?i=3&how=gone     what it does from now on, for one film or for all (i=*):
//                       plain, noranges, gone, busy, cut, still
// /ctl?kbps=2000        how fast each connection is, 0 for as fast as it goes
// /log                  what was asked, as JSON
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:sky_downloads/testing.dart';

const _piece = 64 * 1024;

final _how = <String, String>{};
final _log = <Map<String, Object?>>[];
int _bytesASecond = 0;
Directory? _files;

Future<void> main(List<String> arguments) async {
  final server = await HttpServer.bind(
    InternetAddress.loopbackIPv4,
    int.parse(arguments.first),
  );
  if (arguments.length > 1) _files = Directory(arguments[1]).absolute;
  stdout.writeln('ready');
  await for (final request in server) {
    unawaited(_answer(request).catchError((Object _) {}));
  }
}

Future<void> _answer(HttpRequest request) async {
  final asked = request.uri.queryParameters;
  final response = request.response;
  switch (request.uri.path) {
    case '/ctl':
      if (asked['how'] case final how?) _how[asked['i'] ?? '*'] = how;
      if (asked['kbps'] case final speed?) {
        _bytesASecond = int.parse(speed) * 1000 ~/ 8;
      }
      if (asked['how'] == 'plain' && asked['i'] == '*') _how.clear();
    case '/log':
      response.write(jsonEncode(_log));
    case '/film':
      final number = asked['i']!;
      final size = int.parse(asked['mb']!) << 20;
      return _send(
        request,
        number,
        size,
        SeedFilm(int.parse(number), size).bytes,
        type: ContentType('video', 'mp4'),
      );
    case final path when path.startsWith('/files/') && _files != null:
      final names = request.uri.pathSegments.skip(1).toList();
      final file = File([_files!.path, ...names].join('/'));
      if (!names.contains('..') && names.length > 1 && file.existsSync()) {
        final bytes = file.readAsBytesSync();
        return _send(
          request,
          names.first,
          bytes.length,
          (from, to) => Uint8List.sublistView(bytes, from, to),
          type: path.endsWith('.m3u8')
              ? ContentType('application', 'vnd.apple.mpegurl')
              : ContentType.binary,
        );
      }
      response.statusCode = 404;
    default:
      response.statusCode = 404;
  }
  await response.close();
}

/// Sends the [size] bytes of the film or the stream [number], of which [of]
/// gives a stretch.
Future<void> _send(
  HttpRequest request,
  String number,
  int size,
  Uint8List Function(int from, int to) of, {
  required ContentType type,
}) async {
  final how = _how[number] ?? _how['*'] ?? 'plain';
  final range = how == 'noranges'
      ? null
      : RegExp(r'^bytes=(\d+)-(\d*)$')
            .firstMatch(request.headers.value('range') ?? '');
  final from = int.tryParse(range?[1] ?? '') ?? 0;
  final to = math.min((int.tryParse(range?[2] ?? '') ?? size) + 1, size);
  final line = <String, Object?>{
    'at': DateTime.now().millisecondsSinceEpoch,
    'i': int.tryParse(number) ?? number,
    'how': how,
    'from': range == null ? null : from,
    'open': _log.where((line) => line['over'] == null).length + 1,
    'sent': 0,
  };
  _log.add(line);
  final response = request.response;
  try {
    switch (how) {
      case 'gone':
        response.statusCode = 403;
      case 'busy':
        response
          ..statusCode = 429
          ..headers.set('retry-after', '30');
      case _:
        if (range != null) {
          response
            ..statusCode = 206
            ..headers.set('content-range', 'bytes $from-${to - 1}/$size');
        }
        response
          ..headers.contentType = type
          ..persistentConnection = false
          ..contentLength = to - from;
        if (how != 'noranges') response.headers.set('accept-ranges', 'bytes');
        // Only a line of our own can be cut once its headers are out.
        final socket = await response.detachSocket();
        // Whoever goes is heard here alone: a flush after that never ends.
        final gone = Completer<void>();
        void goes([Object? _]) => gone.isCompleted ? null : gone.complete();
        socket.listen((_) {}, onError: goes, onDone: goes);
        unawaited(socket.done.then(goes, onError: goes));
        final since = Stopwatch()..start();
        for (var at = from; at < to; at += _piece) {
          // It changes while it sends, as a link that dies half-way does.
          final now = _how[number] ?? _how['*'] ?? 'plain';
          if (now == 'cut' || now == 'gone') return socket.destroy();
          while ((_how[number] ?? _how['*']) == 'still') {
            await Future<void>.delayed(const Duration(milliseconds: 200));
          }
          final bytes = of(at, math.min(at + _piece, to));
          socket.add(bytes);
          await Future.any([socket.flush(), gone.future]);
          if (gone.isCompleted) return socket.destroy();
          final sent = line['sent']! as int;
          line['sent'] = sent + bytes.length;
          if (_bytesASecond > 0) {
            final due = (sent + bytes.length) * 1000 ~/ _bytesASecond;
            final early = due - since.elapsedMilliseconds;
            if (early > 0) {
              await Future.any([
                Future<void>.delayed(Duration(milliseconds: early)),
                gone.future,
              ]);
            }
          }
        }
        return await socket.close();
    }
    await response.close();
  } finally {
    line['over'] = DateTime.now().millisecondsSinceEpoch;
  }
}
