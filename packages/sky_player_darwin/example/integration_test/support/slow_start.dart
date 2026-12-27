// A server that begins each answer slowly, as many that carry films do. Whoever
// asks for a film in many parts never gets to its full speed.
import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fetcher.dart';
import 'harness.dart';
import 'pieces.dart';

enum LongOnes {
  served,

  /// It hangs up without a word.
  cutOff,

  /// It says nothing.
  ignored,
}

final class SlowStart {
  SlowStart._(this._server, this._origin) {
    _server.listen((request) => unawaited(_answer(request)));
    addTearDown(() async {
      _isOver = true;
      for (final it in _silent) {
        it.destroy();
      }
      await _server.close(force: true);
      await _fetcher.close();
    });
  }

  static Future<SlowStart> open(Origin origin) async => SlowStart._(
    await HttpServer.bind(InternetAddress.loopbackIPv4, 0),
    origin,
  );

  /// In MB, for the first second of an answer, the second one, and so on. The
  /// last one stays.
  static const _speeds = [0.0, 0.4, 2.0, 4.5, 10.0, 20.0];

  /// The engine knows the numbers of this device, and asks it in its own way.
  /// Another name for it is another server.
  String host = '127.0.0.1';

  /// Else it is at its full speed at once.
  bool isSlowAtFirst = true;

  /// Nothing of an answer comes before.
  Duration thinks = Duration.zero;

  /// The same, only for who reads a film from its beginning.
  Duration thinksAtTheBeginning = Duration.zero;

  /// It says 429 so often to who reads a film from its beginning, and to come
  /// back after five seconds.
  int refusesBeginnings = 0;

  /// In MB a second, on each line from its first byte on.
  double? steady;

  /// The bytes of the film that are not as they were, by their places.
  final _changed = <int, int>{};

  /// The index of the Matroska film [path], and its entry in the list at the
  /// head, get a name that nobody knows.
  Future<void> hideIndex(String path) async {
    const name = [0x1C, 0x53, 0xBB, 0x6B];
    for (final range in ['0-65535', '-2097152']) {
      final question = await _fetcher.ask(_origin.media(path));
      question.headers.set('range', 'bytes=$range');
      final answer = await question.close();
      final says = answer.headers.value('content-range')!;
      final first = int.parse(says.split(' ').last.split('-').first);
      final bytes = [for (final some in await answer.toList()) ...some];
      for (var i = 0; i + 3 < bytes.length; i++) {
        if (listEquals(bytes.sublist(i, i + 4), name)) {
          _changed[first + i + 3] = 0x6C;
        }
      }
    }
    expect(_changed, hasLength(2), reason: 'its entry and the index itself');
  }

  /// Every line falls silent after so many bytes, and stays open.
  int? hushesAfter;

  final HttpServer _server;
  final Origin _origin;
  final _fetcher = Fetcher();
  final _silent = <Socket>[];
  bool _isOver = false;

  /// It makes up its byte ranges, see `pieces.dart`.
  int? piece;

  /// What it does with whoever asks as only one long request does.
  LongOnes longOnesAre = LongOnes.served;

  Duration? _refusal;
  final _refusing = Stopwatch();

  /// How often it has said no.
  int refused = 0;

  /// It ends the answers that it gives, and says 403 to every question for so
  /// [long]. That begins with the next question, which may come much later:
  /// whoever has enough in hand doesn't ask.
  void refuse(Duration long) {
    _refusal = long;
    _refusing
      ..stop()
      ..reset();
  }

  bool get _refuses {
    final long = _refusal;
    return long != null && _refusing.elapsed < long;
  }

  /// It says 429 to whoever wants a part, as a server does that takes one
  /// connection at a time and has the film's.
  bool refusesParts = false;

  int _hushes = 0;

  /// What it sends now breaks off, and the line stays open. Nobody hears of it.
  void hush() => _hushes++;

  int _cuts = 0;

  /// It hangs up on whoever it sends something.
  void cut() => _cuts++;

  /// The first byte of each part of a film that was asked for, and its last one.
  /// Null: as far as the film goes.
  final asked = <({String path, int from, int? to})>[];

  /// How many bytes went out.
  int sent = 0;

  /// Those that a film was read with.
  int get longOnes => asked.where((it) => it.from >= 0 && it.to == null).length;

  Uri film(String path) =>
      Uri(scheme: 'http', host: host, port: _server.port, path: '/$path');

  Future<void> _answer(HttpRequest request) async {
    final response = request.response;
    try {
      final range = request.headers.value('range') ?? 'bytes=0-';
      final [from, to] = range.split('=').last.split('-');
      asked.add((
        path: request.uri.path.substring(1),
        from: int.tryParse(from) ?? -1,
        to: int.tryParse(to),
      ));
      if (from.isNotEmpty && to.isEmpty) {
        switch (longOnesAre) {
          case LongOnes.served:
            break;
          case LongOnes.cutOff:
            (await response.detachSocket(writeHeaders: false)).destroy();
            return;
          case LongOnes.ignored:
            _silent.add(await response.detachSocket(writeHeaders: false));
            return;
        }
      }
      if (_refuses) {
        _refusing.start();
        refused++;
        response.statusCode = HttpStatus.forbidden;
        await response.close();
        return;
      }
      if (refusesParts && to.isNotEmpty) {
        refused++;
        response.statusCode = HttpStatus.tooManyRequests;
        await response.close();
        return;
      }
      if (from == '0') {
        if (refusesBeginnings > 0) {
          refusesBeginnings--;
          refused++;
          response
            ..statusCode = HttpStatus.tooManyRequests
            ..headers.set('retry-after', '5');
          await response.close();
          return;
        }
        await Future<void>.delayed(thinksAtTheBeginning);
      }
      final question = await _fetcher.ask(
        _origin.media(request.uri.path.substring(1)),
      );
      await Future<void>.delayed(thinks);
      final piece = this.piece;
      question.headers.set(
        'range',
        piece == null ? range : rangeInPieces(range, piece),
      );
      final answer = await question.close();
      response.statusCode = answer.statusCode;
      for (final name in ['content-range', 'accept-ranges', 'content-type']) {
        final value = answer.headers.value(name);
        if (value != null) response.headers.set(name, value);
      }
      final wrong = piece == null ? null : answerInPieces(range, answer);
      if (wrong != null) response.headers.set('content-range', wrong.says);
      response.contentLength = wrong?.length ?? answer.contentLength;
      response.bufferOutput = false;
      final says = answer.headers.value('content-range');
      final first = int.tryParse(says?.split(' ').last.split('-').first ?? '');
      await response.addStream(
        _slowly(wrong?.body ?? _asChanged(answer, first ?? 0)),
      );
      await response.close();
    } on Exception {
      // The player has gone away in the middle, which it may.
    } on StateError {
      // So has the test, and its fetcher is closed.
      if (!_isOver) rethrow;
    }
  }

  Stream<List<int>> _asChanged(Stream<List<int>> film, int first) async* {
    var place = first;
    await for (final bytes in film) {
      for (final MapEntry(key: at, :value) in _changed.entries) {
        if (at >= place && at < place + bytes.length) bytes[at - place] = value;
      }
      yield bytes;
      place += bytes.length;
    }
  }

  Stream<List<int>> _slowly(Stream<List<int>> film) async* {
    final time = Stopwatch()..start();
    final (hushes, cuts) = (_hushes, _cuts);
    var mine = 0;
    await for (final bytes in film) {
      if (_refuses || cuts != _cuts) return;
      while ((hushes != _hushes || mine >= (hushesAfter ?? mine + 1)) &&
          !_isOver) {
        await Future<void>.delayed(const Duration(milliseconds: 100));
      }
      // What is as small as a file's head comes at once.
      while (mine > (256 << 10) + _allowed(time.elapsedMilliseconds / 1000)) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
      yield bytes;
      mine += bytes.length;
      sent += bytes.length;
    }
  }

  /// So many bytes an answer may have sent after so many [seconds].
  double _allowed(double seconds) {
    if (steady case final speed?) return seconds * speed * 1e6;
    if (!isSlowAtFirst) return seconds * _speeds.last * 1e6;
    var bytes = 0.0;
    for (var second = 0; second < seconds; second++) {
      final speed = _speeds[min(second, _speeds.length - 1)];
      bytes += speed * 1e6 * min(1, seconds - second);
    }
    return bytes;
  }
}
