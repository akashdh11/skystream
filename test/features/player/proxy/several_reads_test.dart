// A film read in pieces, without a proxy around it: which pieces are asked for
// and when, what a server may do to them, and that the bytes are the film's.
import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:clock/clock.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/features/player/data/proxy/several_reads.dart';

import 'film_origin.dart';
import 'raw_origin.dart';

/// The parts of whole pieces: the [first]th up to the [last]th.
List<Part> _pieces(int first, int last) => [
  for (var piece = first; piece <= last; piece++)
    (piece * 1000, piece * 1000 + 999),
];

/// A server that gives several connections more than one.
const _overSeveral = SlowWay(inPieces: true, one: 1000, need: 2600);

/// One that also answers at once.
const _soon = SlowWay(
  inPieces: true,
  one: 1000,
  need: 2600,
  start: Duration.zero,
);

/// One of which four connections bring too little.
const _tooLittle = SlowWay(inPieces: true, one: 2000, need: 26000);

/// The film as far as a player got it.
final class _Player {
  _Player(this.answer) {
    reading = answer.answer.body.listen(
      bytes.addAll,
      onError: (Object error) {
        this.error = error;
        if (!_over.isCompleted) _over.complete();
      },
      onDone: () {
        if (!_over.isCompleted) _over.complete();
      },
    );
  }

  final SourceAnswer answer;
  late final StreamSubscription<List<int>> reading;
  final List<int> bytes = [];
  Object? error;
  final Completer<void> _over = Completer();

  /// The body's end, or its error.
  Future<void> get over => _over.future;
}

/// Waits for [done], and says where it was for nothing. With [player] that is
/// also when the player has heard of an error by then.
Future<void> _until(bool Function() done, {_Player? player}) async {
  final watch = Stopwatch()..start();
  while (!done()) {
    if (player?.error case final error?) fail('The player heard: $error');
    if (watch.elapsed > const Duration(seconds: 25)) fail('It never came');
    await Future<void>.delayed(const Duration(milliseconds: 5));
  }
}

/// Long enough for a request to come that shouldn't.
Future<void> _aWhile() =>
    Future<void>.delayed(const Duration(milliseconds: 80));

void main() {
  late SeveralReads several;

  /// New connections are only tried with [draws]: a server here often takes its
  /// time, and each wait would bring some. And a film begins with whole pieces,
  /// which are easier to count, unless it has [steps].
  void start({
    Duration silence = const Duration(seconds: 5),
    Duration fewerFor = const Duration(minutes: 1),
    Duration trial = const Duration(seconds: 20),
    int draws = 0,
    int vain = 16,
    int longer = 1,
    int steps = 1,
    Duration again = const Duration(milliseconds: 100),
    Duration look = const Duration(milliseconds: 20),
    Duration drawsFor = const Duration(seconds: 10),
  }) {
    several = SeveralReads(
      () => HttpClient()
        ..findProxy = ((_) => 'DIRECT')
        ..autoUncompress = false,
      rules: PieceRules(
        size: 1000,
        longer: longer,
        steps: steps,
        silence: silence,
        fewerFor: fewerFor,
        again: again,
        patience: again * 2.5,
        look: look,
        trial: trial,
        drawsFor: drawsFor,
        draws: draws,
        vain: vain,
      ),
    );
    addTearDown(several.clear);
  }

  setUp(start);

  /// A film's server that is known to be slow.
  Future<FilmOrigin> serve({
    int length = 10007,
    int? each,
    int? most,
    int? all,
    int? Function(int connection)? lot,
    int Function(Duration age)? ramp,
    SlowWay way = _overSeveral,
    FutureOr<bool> Function(RawRequest request, FilmOrigin origin)? instead,
  }) async {
    final origin = await FilmOrigin.start(
      length: length,
      each: each,
      all: all,
      most: most,
      lot: lot,
      ramp: ramp,
      instead: instead,
    );
    addTearDown(origin.close);
    several.add(origin.uri('/'), way);
    return origin;
  }

  Future<_Player> play(
    Uri uri, {
    String? range,
    String stream = 'one',
    List<(String, String)> headers = const [],
    bool inPieces = true,
    bool isFile = true,
    bool namesTheHop = false,
  }) async => _Player(
    await several.send(
      SourceRequest(
        uri: uri,
        headersFor: (hop) => [
          ('User-Agent', 'Sky/1'),
          if (namesTheHop) ('X-Hop', '$hop'),
          ...headers,
          if (range != null) ('Range', range),
        ],
        onSetCookie: (_, _) {},
        patience: const Duration(seconds: 5),
        keepSpelling: true,
      ),
      stream: stream,
      inPieces: inPieces,
      isFile: isFile,
    ),
  );

  /// How long the parts are that were asked for, in the film's order.
  List<int> lengthsOf(FilmOrigin origin) => [
    for (final (from, last) in [
      ...origin.asked,
    ]..sort((a, b) => a.$1.compareTo(b.$1)))
      last! + 1 - from,
  ];

  group('a film', () {
    test('comes in order, over four connections and no more, whichever piece '
        'is there first', () async {
      final waiting = <Completer<void>>[];
      final origin = await serve(
        instead: (_, origin) async {
          // The last who came goes first.
          final turn = Completer<void>();
          waiting.add(turn);
          await turn.future;
          return false;
        },
      );
      final answering = play(origin.uri('/film.mp4'));
      await _until(() => waiting.length == 1);
      waiting.removeLast().complete();
      final player = await answering;
      var over = false;
      unawaited(player.over.whenComplete(() => over = true));
      while (!over) {
        await _aWhile();
        while (waiting.isNotEmpty) {
          waiting.removeLast().complete();
          await Future<void>.delayed(const Duration(milliseconds: 10));
        }
      }
      expect(player.error, isNull);
      expect(player.bytes, filmBytes(0, 10007));
      expect(player.answer.head, (status: 200, length: 10007, range: null));
      expect(origin.asked.toSet(), {..._pieces(0, 9), (10000, 10006)});
      expect(origin.asked, hasLength(11));
      expect(origin.raw.connections, 4);
      // None stays, the ones that wait for another request neither.
      await _until(() => origin.raw.open == 0);
    });

    test(
      'begins with three shorter pieces when it is opened, each a step longer '
      'than the one before, and goes on in whole ones, also after a '
      'jump',
      () async {
        start(steps: 4);
        final origin = await serve(way: _soon);
        for (final (stream, from, begins) in [
          ('one', 0, [250, 500, 750, 1000]),
          ('one', 4000, [1000, 1000, 1000, 1000]),
          // It is opened again, at its place.
          ('two', 4007, [250, 500, 750, 1000]),
        ]) {
          final player = await play(
            origin.uri('/film.mp4'),
            range: 'bytes=$from-',
            stream: stream,
          );
          await player.over;
          expect(player.bytes, filmBytes(from, 10007));
          expect(lengthsOf(origin).take(4), begins);
          expect(lengthsOf(origin).reduce(max), 1000);
          origin.asked.clear();
        }
        several.leave('one');
        final again = await play(origin.uri('/film.mp4'));
        await again.over;
        expect(lengthsOf(origin).first, 250);
      },
    );

    test(
      'begins in whole pieces where nobody knows how long a request takes to '
      'get going',
      () async {
        start(steps: 4);
        final origin = await serve();
        final film = await play(origin.uri('/film.mp4'));
        await film.over;
        expect(film.bytes, filmBytes(0, 10007));
        expect(lengthsOf(origin).take(10), List.filled(10, 1000));
      },
    );

    test("that is a playlist's part goes in whole pieces", () async {
      start(steps: 4);
      final origin = await serve(length: 900, way: _soon);
      final part = await play(origin.uri('/7.ts'), isFile: false);
      await part.over;
      expect(part.bytes, filmBytes(0, 900));
      expect(origin.asked, [(0, 999)]);
    });

    test('refused beside the pieces of the film before goes out again after a '
        'moment', () async {
      start(again: const Duration(seconds: 2));
      final asked = <Duration>[];
      final watch = Stopwatch()..start();
      final origin = await serve(
        length: 40000,
        each: 4000,
        instead: (request, _) {
          if (FilmOrigin.partOf(request)?.$1 != 36000) return false;
          asked.add(watch.elapsed);
          if (asked.length > 1) return false;
          request.answer(['HTTP/1.1 429 Too Many', 'Content-Length: 0']);
          return true;
        },
      );
      final before = await play(origin.uri('/film.mp4'));
      await _until(() => origin.underWay == 4, player: before);
      final jump = await play(origin.uri('/film.mp4'), range: 'bytes=36000-');
      expect(jump.answer.answer.response.statusCode, 206);
      expect(asked, hasLength(2));
      expect(
        asked.last - asked.first,
        greaterThanOrEqualTo(const Duration(milliseconds: 190)),
      );
      several.clear();
    });

    for (final (range, from, to) in [
      ('bytes=0-', 0, 10007),
      ('bytes=2503-', 2503, 10007),
      ('bytes=10006-', 10006, 10007),
      ('bytes=100-2100', 100, 2101),
      ('bytes=5000-99999', 5000, 10007),
    ]) {
      test('comes from "$range" with that range', () async {
        final origin = await serve();
        final player = await play(origin.uri('/film.mp4'), range: range);
        await player.over;
        expect(player.error, isNull);
        expect(player.bytes, filmBytes(from, to));
        expect(player.answer.head, (
          status: 206,
          length: to - from,
          range: 'bytes $from-${to - 1}/10007',
        ));
        for (final (first, last) in origin.asked) {
          expect(last! - first, lessThan(1000));
        }
      });
    }

    test('is asked for as the player did when it wants two pieces or less, '
        'another kind of range, or no film', () async {
      final origin = await serve();
      for (final (range, inPieces) in [
        ('bytes=100-2099', true),
        ('bytes=-500', true),
        ('bytes=0-10,5000-9000', true),
        ('bytes=0-', false),
      ]) {
        final player = await play(
          origin.uri('/film.mp4'),
          range: range,
          inPieces: inPieces,
        );
        await player.over;
        expect(player.answer.head, isNull, reason: range);
        expect(origin.raw.seen.last.named('range'), ['Range: $range']);
      }
      expect(origin.raw.seen, hasLength(4));
    });

    test('goes over one connection, as the player asked, when the server '
        'sends anything but the first piece', () async {
      final whole = filmBytes(0, 1000);
      for (final head in [
        ['HTTP/1.1 200 OK'],
        ['HTTP/1.1 404 Not Found'],
        ['HTTP/1.1 206 Partial Content'],
        ['HTTP/1.1 206 Partial Content', 'Content-Range: bytes 0-999/*'],
        ['HTTP/1.1 206 Partial Content', 'Content-Range: bytes 1-1000/10007'],
        // It goes on past the piece.
        ['HTTP/1.1 206 Partial Content', 'Content-Range: bytes 0-10006/10007'],
        // It says two lengths.
        ['HTTP/1.1 206 Partial Content', 'Content-Range: bytes 0-998/10007'],
        [
          'HTTP/1.1 206 Partial Content',
          'Content-Range: bytes 0-999/10007',
          'Content-Encoding: gzip',
        ],
      ]) {
        final origin = await serve(
          instead: (request, _) {
            if (request.named('range').single != 'Range: bytes=0-999') {
              return false;
            }
            request
              ..send(
                '${[...head, 'Content-Length: 1000'].join('\r\n')}\r\n\r\n',
              )
              ..send(whole);
            return true;
          },
        );
        final player = await play(origin.uri('/film.mp4'), range: 'bytes=0-');
        await player.over;
        expect(player.answer.head, isNull, reason: '$head');
        expect(player.bytes, filmBytes(0, 10007), reason: '$head');
        expect(origin.asked, [(0, 999), (0, null)], reason: '$head');
        expect(
          origin.raw.seen.last.lines.skip(1),
          unorderedEquals([
            'Host: 127.0.0.1:${origin.raw.port}',
            'User-Agent: Sky/1',
            'Range: bytes=0-',
          ]),
        );
      }
    });

    test('is whole when the server sends less at a time than it is asked '
        'for', () async {
      final origin = await serve(
        instead: (request, _) {
          final (from, last) = FilmOrigin.partOf(request)!;
          final to = last! < from + 299 ? last : from + 299;
          request
            ..send(
              'HTTP/1.1 206 Partial Content\r\n'
              'Content-Range: bytes $from-$to/10007\r\n'
              'Content-Length: ${to + 1 - from}\r\n\r\n',
            )
            ..send(filmBytes(from, to + 1));
          return true;
        },
      );
      final player = await play(origin.uri('/film.mp4'));
      await player.over;
      expect(player.error, isNull);
      expect(player.bytes, filmBytes(0, 10007));
      expect(several.atOnce(origin.uri('/')), 4);
    });
  });

  group('a player', () {
    test('who stops reading has six pieces held, and nothing more is asked '
        'for until they go on', () async {
      final origin = await serve(length: 20000);
      final player = await play(origin.uri('/film.mp4'));
      player.reading.pause();
      final got = player.bytes.length ~/ 1000;
      await _until(() => origin.asked.length >= got + 6);
      await _aWhile();
      // Four go out at once, and any of them may be there first.
      expect(origin.asked, unorderedEquals(_pieces(0, got + 5)));
      expect(several.held, 6);
      player.reading.resume();
      await player.over;
      expect(player.bytes, filmBytes(0, 20000));
    });

    test('who leaves ends every piece at once, and no connection '
        'stays', () async {
      final origin = await serve(
        length: 20000,
        instead: (request, origin) async {
          final (from, _) = FilmOrigin.partOf(request)!;
          // The third is there, the others are on their way.
          if (from == 2000) return false;
          await origin.send(request, bytes: 500);
          return true;
        },
      );
      final player = await play(origin.uri('/film.mp4'));
      await _until(() => origin.asked.length == 5);
      await player.reading.cancel();
      expect(several.held, 0);
      await _until(() => origin.raw.open == 0);
      await _aWhile();
      expect(origin.asked, hasLength(5));
    });

    test('who leaves something that is not read in pieces gives its place '
        'back', () async {
      final origin = await serve(
        length: 20000,
        instead: (request, origin) async {
          await origin.send(request, bytes: 500);
          return true;
        },
      );
      final index = await play(
        origin.uri('/film.mp4'),
        range: 'bytes=19000-19999',
      );
      final film = await play(origin.uri('/film.mp4'));
      await _until(() => origin.asked.length == 4);
      await index.reading.cancel();
      await _until(() => origin.asked.length == 5);
      expect(origin.asked.skip(1).toSet(), _pieces(0, 3).toSet());
      await film.reading.cancel();
      await _until(() => origin.raw.open == 0);
    });

    test(
      'who jumps has the new place at once: of four pieces under way the '
      'one needed the latest stops, and goes on later where it was',
      () async {
        final waiting = <Completer<void>>[];
        final origin = await serve(
          length: 20000,
          instead: (request, origin) async {
            final (from, _) = FilmOrigin.partOf(request)!;
            if (from >= 4000 || from % 1000 != 0) return false;
            // The first four send a little, and then wait.
            await origin.send(request, bytes: 300);
            origin.underWay++;
            final turn = Completer<void>();
            waiting.add(turn);
            await Future.any([turn.future, request.gone]);
            origin.underWay--;
            request.send(filmBytes(from + 300, from + 1000));
            return true;
          },
        );
        final first = await play(origin.uri('/film.mp4'));
        await _until(() => waiting.length == 4);
        await _aWhile();
        final second = await play(
          origin.uri('/film.mp4'),
          range: 'bytes=19000-',
        );
        await second.over;
        expect(second.bytes, filmBytes(19000, 20000));
        for (final turn in waiting) {
          turn.complete();
        }
        await first.over;
        expect(first.error, isNull);
        expect(first.bytes, filmBytes(0, 20000));
        expect(origin.asked, contains((3300, 3999)));
        expect(origin.asked, isNot(contains((2300, 2999))));
        expect(origin.mostUnderWay, 4);
      },
    );

    test('who has stopped at one place holds up none at another: that one '
        'takes the pieces that are needed the latest', () async {
      final origin = await serve(length: 20000);
      final still = await play(origin.uri('/film.mp4'));
      still.reading.pause();
      await _until(() => several.held == 6);
      final other = await play(origin.uri('/film.mp4'), range: 'bytes=0-');
      var most = 0;
      other.reading.onData((bytes) {
        other.bytes.addAll(bytes);
        if (several.held > most) most = several.held;
      });
      await other.over;
      expect(other.bytes, filmBytes(0, 20000));
      expect(most, lessThanOrEqualTo(6));
      still.reading.resume();
      await still.over;
      expect(still.bytes, filmBytes(0, 20000));
    });

    test('has four requests under way in all, with the ones that are no '
        'film', () async {
      final origin = await serve(length: 30000, each: 20000);
      final film = await play(origin.uri('/film.mp4'));
      final end = await play(
        origin.uri('/film.mp4'),
        range: 'bytes=29000-29999',
      );
      final subtitle = await play(
        origin.uri('/en.vtt'),
        range: 'bytes=0-499',
        inPieces: false,
      );
      await Future.wait([film.over, end.over, subtitle.over]);
      expect(film.bytes, filmBytes(0, 30000));
      expect(end.bytes, filmBytes(29000, 30000));
      expect(subtitle.bytes, filmBytes(0, 500));
      expect(origin.mostUnderWay, 4);
    });
  });

  group('a server', () {
    test('that refuses the fourth has three from then on, and the piece is '
        'asked for again before any later one', () async {
      final origin = await serve(length: 30000, each: 20000, most: 3);
      final player = await play(origin.uri('/film.mp4'));
      await player.over;
      expect(player.error, isNull);
      expect(player.bytes, filmBytes(0, 30000));
      expect(origin.refused, 1);
      expect(several.atOnce(origin.uri('/')), 3);
      expect(origin.asked.take(5).toSet(), _pieces(0, 3).toSet());
      // It holds for the next film from there too.
      final next = await play(origin.uri('/film.mp4'), stream: 'two');
      await next.over;
      expect(next.bytes, filmBytes(0, 30000));
      expect(origin.refused, 1);
      // Another film's trial may tell of it once more.
      several.add(origin.uri('/'), _tooLittle);
      expect(several.atOnce(origin.uri('/')), 3, reason: 'it still refuses');
    });

    test('that has refused one is asked for as many as before after a '
        'while', () async {
      start(fewerFor: const Duration(milliseconds: 300));
      final origin = await serve(length: 40000, each: 20000, most: 3);
      final player = await play(origin.uri('/film.mp4'));
      await _until(() => origin.refused == 1);
      await _until(() => several.atOnce(origin.uri('/')) == 3);
      await _until(() => several.atOnce(origin.uri('/')) == 4);
      await _until(() => origin.refused >= 2);
      await player.over;
      expect(player.error, isNull);
      expect(player.bytes, filmBytes(0, 40000));
      expect(origin.mostUnderWay, 3);
    });

    for (final (status, times, atOnce) in [
      (429, 1, 3),
      (503, 1, 3),
      (403, 3, 4),
      (404, 3, 4),
    ]) {
      test('that answers $status to another address beside a film has $atOnce '
          'at once from then on', () async {
        final origin = await serve(
          length: 20000,
          instead: (request, origin) async {
            if (request.target == '/film.mp4') {
              await origin.send(request, bytes: 500);
            } else {
              request.answer(['HTTP/1.1 $status No', 'Content-Length: 0']);
            }
            return true;
          },
        );
        final film = await play(origin.uri('/film.mp4'));
        await _until(() => origin.asked.length == 4);
        for (var time = 0; time < times; time++) {
          final other = await play(origin.uri('/en.vtt'));
          expect(other.answer.answer.response.statusCode, status);
          await other.over;
          expect(several.atOnce(origin.uri('/')), atOnce);
        }
        expect(film.error, isNull);
        await film.reading.cancel();
      });
    }

    test('that takes one at a time sends the film over one', () async {
      final origin = await serve(length: 8000, each: 20000, most: 1);
      final player = await play(origin.uri('/film.mp4'));
      await player.over;
      expect(player.error, isNull);
      expect(player.bytes, filmBytes(0, 8000));
      expect(several.atOnce(origin.uri('/')), 1);
    });

    for (final (what, breaks) in [
      ('breaks a piece off', true),
      ('falls silent in a piece', false),
    ]) {
      test('that $what is asked for the rest of it, once', () async {
        if (!breaks) start(silence: const Duration(milliseconds: 300));
        var broken = 0;
        final origin = await serve(
          instead: (request, origin) async {
            final (from, _) = FilmOrigin.partOf(request)!;
            if (from != 2000) return false;
            broken++;
            await origin.send(request, bytes: 300);
            if (breaks) request.finish();
            return true;
          },
        );
        final player = await play(origin.uri('/film.mp4'));
        await player.over;
        expect(player.error, isNull);
        expect(player.bytes, filmBytes(0, 10007));
        expect(broken, 1);
        expect(origin.asked, contains((2300, 2999)));
        expect(several.atOnce(origin.uri('/')), 4);
      });
    }

    test('that takes the request for a piece and says nothing is asked '
        'again', () async {
      start(silence: const Duration(seconds: 1));
      var heard = 0;
      final origin = await serve(
        instead: (request, _) =>
            FilmOrigin.partOf(request)!.$1 == 2000 && heard++ == 0,
      );
      final player = await play(origin.uri('/film.mp4'));
      await player.over;
      expect(player.error, isNull);
      expect(player.bytes, filmBytes(0, 10007));
      expect(heard, 2);
      expect(several.atOnce(origin.uri('/')), 4);
    });

    test('that breaks a piece off twice has refused it: it wants fewer at '
        'once', () async {
      final turn = Completer<void>();
      final origin = await serve(
        instead: (request, origin) async {
          switch (FilmOrigin.partOf(request)!.$1) {
            case 2000 || 2300:
              await origin.send(request, bytes: 300);
              request.finish();
              return true;
            case 1000 || 3000:
              await turn.future;
          }
          return false;
        },
      );
      final player = await play(origin.uri('/film.mp4'));
      await _until(() => several.atOnce(origin.uri('/')) < 4);
      turn.complete();
      await player.over;
      expect(player.error, isNull);
      expect(player.bytes, filmBytes(0, 10007));
      expect(origin.asked, contains((2600, 2999)));
      // As many as were under way beside it.
      expect(several.atOnce(origin.uri('/')), inInclusiveRange(2, 3));
    });

    test('that answers 403 beside others gets one request for the rest of the '
        'film, and pieces again when its time is over and that is too '
        'little', () async {
      start(
        fewerFor: const Duration(milliseconds: 1500),
        trial: const Duration(milliseconds: 400),
      );
      var refused = 0;
      final origin = await serve(
        length: 90000,
        each: 20000,
        way: const SlowWay(inPieces: true, one: 20000, need: 52000),
        instead: (request, origin) async {
          if (FilmOrigin.partOf(request)!.$1 != 5000 || refused > 0) {
            return false;
          }
          // Not before a later one is under way: then it is one of several.
          await _until(() => origin.asked.any((part) => part.$1 > 5000));
          refused++;
          request.answer(['HTTP/1.1 403 Forbidden', 'Content-Length: 0']);
          return true;
        },
      );
      final player = await play(origin.uri('/film.mp4'));
      await _until(() => refused == 1);
      final before = origin.asked.length;
      await _until(() => origin.asked.length > before + 1);
      expect(origin.asked[before], (5000, 5999));
      final (from, last) = origin.asked[before + 1];
      expect(last, isNull);
      expect(from, lessThan(10000));
      // New connections may be tried first, which ask for the rest too.
      Iterable<Part> pieces() =>
          origin.asked.skip(before + 2).where((part) => part.$2 != null);
      await _until(() => pieces().length > 4);
      expect([
        for (final (from, last) in pieces()) last! - from,
      ], everyElement(lessThan(1000)));
      origin.each = null;
      await player.over;
      expect(player.error, isNull);
      expect(player.bytes, filmBytes(0, 90000));
    });

    test('that says for how long it wants to be left alone gets one until '
        'then, and that is a minute at most', () async {
      for (final (said, atOnce) in [('0', 4), ('3600', 1)]) {
        start();
        var refused = 0;
        final origin = await serve(
          length: 30000,
          instead: (request, origin) async {
            if (FilmOrigin.partOf(request)!.$1 != 3000 || refused++ > 0) {
              await origin.send(request, bytes: 500);
              return true;
            }
            request.answer([
              'HTTP/1.1 503 Service Unavailable',
              'Retry-After: $said',
              'Content-Length: 0',
            ]);
            return true;
          },
        );
        final player = await play(origin.uri('/film.mp4'));
        await _until(() => refused >= 1);
        // No less than it takes to ask a server again.
        await Future<void>.delayed(const Duration(milliseconds: 200));
        expect(several.atOnce(origin.uri('/')), atOnce, reason: said);
        await player.reading.cancel();
      }
    });

    test('that refuses the only request is asked again while the player can '
        'wait, and nobody hears of it', () async {
      start(again: const Duration(milliseconds: 400));
      var refused = 0;
      final origin = await serve(
        way: const SlowWay(inPieces: false, one: 9000, need: 2600),
        instead: (request, origin) async {
          final (from, _) = FilmOrigin.partOf(request)!;
          if (from == 0) {
            await origin.send(request, bytes: 4000);
            request.finish();
            return true;
          }
          if (refused == 2) return false;
          refused++;
          request.answer(['HTTP/1.1 403 Forbidden', 'Content-Length: 0']);
          return true;
        },
      );
      final player = await play(origin.uri('/film.mp4'));
      await player.over;
      expect(player.error, isNull);
      expect(player.bytes, filmBytes(0, 10007));
      expect(origin.asked, [
        (0, null),
        for (var i = 0; i < 3; i++) (4000, null),
      ]);
    });

    test('that refuses the only request is asked again within a second, twice: '
        'it may not have seen yet that the one before is over', () async {
      start(again: const Duration(seconds: 5));
      var refused = 0;
      final origin = await serve(
        way: const SlowWay(inPieces: false, one: 9000, need: 2600),
        instead: (request, origin) async {
          final (from, _) = FilmOrigin.partOf(request)!;
          if (from == 0) {
            await origin.send(request, bytes: 4000);
            request.finish();
            return true;
          }
          if (refused == 2) return false;
          refused++;
          request.answer(['HTTP/1.1 503 Busy', 'Content-Length: 0']);
          return true;
        },
      );
      final player = await play(origin.uri('/film.mp4'));
      final watch = Stopwatch()..start();
      await player.over;
      expect(player.error, isNull);
      expect(player.bytes, filmBytes(0, 10007));
      expect(watch.elapsed, lessThan(const Duration(milliseconds: 4500)));
    });

    for (final (rest, what, isNew) in [
      (const Duration(seconds: 59), 'goes on over the same connection', false),
      (const Duration(hours: 1), 'gets the rest over a new one', true),
    ]) {
      test('whose player is back after ${rest.inSeconds} s $what', () async {
        var now = DateTime(2026);
        final origin = await serve(
          length: 60000,
          each: 200000,
          way: const SlowWay(inPieces: false, one: 200000, need: 2600),
        );
        await withClock(Clock(() => now), () async {
          final player = await play(origin.uri('/film.mp4'));
          player.reading.pause();
          // As much as it holds.
          await _until(() => several.unread >= 6000);
          await _aWhile();
          expect(origin.asked, [(0, null)]);
          final held = several.unread;
          expect(held, lessThan(60000));
          now = now.add(rest);
          player.reading.resume();
          await player.over;
          expect(player.error, isNull);
          expect(player.bytes, filmBytes(0, 60000));
          expect(origin.asked, [(0, null), if (isNew) (held, null)]);
          // The one that isn't trusted is ended, not kept beside the new one.
          expect(origin.mostUnderWay, 1);
        });
      });
    }

    test('that has nothing there is not asked again', () async {
      final origin = await serve(
        way: const SlowWay(inPieces: false, one: 9000, need: 2600),
        instead: (request, origin) async {
          if (FilmOrigin.partOf(request)!.$1 > 0) {
            request.answer(['HTTP/1.1 404 Not Found', 'Content-Length: 0']);
          } else {
            await origin.send(request, bytes: 4000);
            request.finish();
          }
          return true;
        },
      );
      final player = await play(origin.uri('/film.mp4'));
      await player.over;
      expect(player.error, isA<HttpException>());
      expect(player.bytes, filmBytes(0, 4000));
      expect(origin.asked, hasLength(2));
    });

    test('whose new connections are good enough gets one request for each '
        'place, and no more is held than six pieces have', () async {
      final origin = await serve(
        length: 9000000,
        way: const SlowWay(inPieces: false, one: 9000, need: 2600),
      );
      final film = await play(origin.uri('/film.mp4'), range: 'bytes=7-');
      expect(film.answer.head, (
        status: 206,
        length: 9000000 - 7,
        range: 'bytes 7-8999999/9000000',
      ));
      film.reading.pause();
      final end = await play(origin.uri('/film.mp4'), range: 'bytes=8900000-');
      await end.over;
      expect(end.bytes, filmBytes(8900000, 9000000));
      // One arrival may go past that, and it may be all that the system holds for
      // a connection.
      final held = several.unread;
      expect(held, lessThan(4500000));
      await _aWhile();
      expect(several.unread, held);
      expect(origin.asked, [(7, null), (8900000, null)]);
      film.reading.resume();
      await film.over;
      expect(film.bytes.length, 9000000 - 7);
      expect(film.bytes.sublist(8000000), filmBytes(8000007, 9000000));
      expect(origin.asked, hasLength(2));
    });

    test('where several have not brought more than one is read over one again, '
        'without a gap; not one where they have, or where that is all that the '
        'film needs', () async {
      for (final (one, need, stays) in [
        (1e12, 1e13, false),
        (1.0, 1e13, true),
        (1e12, 1.0, true),
      ]) {
        start(trial: const Duration(milliseconds: 200));
        final length = stays ? 60000 : 400000;
        final origin = await serve(
          length: length,
          each: 20000,
          way: SlowWay(inPieces: true, one: one, need: need),
        );
        final player = await play(origin.uri('/film.mp4'));
        if (!stays) await _until(() => !several.knows(origin.uri('/')));
        if (!stays) origin.each = null;
        await player.over;
        expect(player.error, isNull);
        expect(player.bytes, filmBytes(0, length));
        expect(several.knows(origin.uri('/')), stays, reason: '$one $need');
      }
    });

    test('that refuses always is asked now and then, by two at different '
        'places too', () async {
      for (final said in ['', 'Retry-After: 0']) {
        start(again: const Duration(milliseconds: 100));
        final origin = await serve(
          length: 900000,
          way: const SlowWay(inPieces: false, one: 9000, need: 2600),
          instead: (request, origin) async {
            final (from, _) = FilmOrigin.partOf(request)!;
            if (from == 800000) {
              await origin.send(request, bytes: 10);
              return true;
            }
            if (from == 0) {
              await origin.send(request, bytes: 4000);
              request.finish();
              return true;
            }
            request.answer([
              'HTTP/1.1 429 Too Many Requests',
              if (said.isNotEmpty) said,
              'Content-Length: 0',
            ]);
            return true;
          },
        );
        final end = await play(origin.uri('/film.mp4'), range: 'bytes=800000-');
        final film = await play(origin.uri('/film.mp4'));
        await film.over;
        expect(film.error, isA<HttpException>());
        expect(film.bytes, filmBytes(0, 4000));
        // Within a quarter of a second, a fifth of [again] apart at the least.
        expect(origin.asked.length, lessThan(17), reason: said);
        expect(end.error, isNull, reason: 'the other goes on');
        await end.reading.cancel();
      }
    });

    test('that refuses while the player has enough is asked again once that '
        'one waits', () async {
      start(
        again: const Duration(milliseconds: 5),
        fewerFor: const Duration(milliseconds: 5),
      );
      var lets = false;
      final origin = await serve(
        length: 30000,
        way: const SlowWay(inPieces: false, one: 9000, need: 2600),
        instead: (request, origin) async {
          final (from, _) = FilmOrigin.partOf(request)!;
          if (from == 0) {
            await origin.send(request, bytes: 4000);
            request.finish();
            return true;
          }
          if (lets) return false;
          request.answer(['HTTP/1.1 403 Forbidden', 'Content-Length: 0']);
          return true;
        },
      );
      final player = await play(origin.uri('/film.mp4'));
      player.reading.pause();
      await _until(() => origin.asked.length > 12);
      await _aWhile();
      final asked = origin.asked.length;
      await _aWhile();
      expect(origin.asked, hasLength(asked));
      lets = true;
      player.reading.resume();
      await player.over;
      expect(player.error, isNull);
      expect(player.bytes, filmBytes(0, 30000));
    });

    test('is read by what this film needs, once somebody has said how long it '
        'lasts', () async {
      start(trial: const Duration(milliseconds: 400));
      final origin = await serve(
        length: 60000,
        each: 9000,
        way: const SlowWay(inPieces: false, one: 9000, need: 2600),
      );
      final player = await play(origin.uri('/film.mp4'));
      await _aWhile();
      expect(origin.asked, [(0, null)]);
      several.tell(origin.uri('/film.mp4'), const Duration(seconds: 2));
      await player.over;
      expect(player.bytes, filmBytes(0, 60000));
      expect(
        origin.asked.where((part) => part.$2 != null),
        hasLength(greaterThan(10)),
      );
    });

    test('may do what it likes: the film comes whole and in order, or ends '
        'there', () async {
      for (var seed = 1; seed <= 24; seed++) {
        final random = Random(seed);
        several = SeveralReads(
          () => HttpClient()..findProxy = ((_) => 'DIRECT'),
          rules: const PieceRules(
            size: 1000,
            silence: Duration(milliseconds: 400),
            fewerFor: Duration(milliseconds: 60),
            again: Duration(milliseconds: 20),
            patience: Duration(milliseconds: 300),
            look: Duration(milliseconds: 10),
            trial: Duration(milliseconds: 80),
            vain: 4,
            drawsRest: Duration(milliseconds: 100),
          ),
        );
        addTearDown(several.clear);
        final trouble = random.nextInt(30);
        final origin = await serve(
          length: 40007,
          lot: (connection) =>
              switch (Random(seed * 99 + connection).nextInt(6)) {
                0 => null,
                1 => 200000,
                _ => 8000,
              },
          way: SlowWay(
            inPieces: random.nextBool(),
            one: random.nextBool() ? 8000 : 60000,
            need: 90000,
          ),
          instead: (request, origin) async {
            // The first answer has to be the film.
            if (origin.asked.length == 1 || random.nextInt(100) >= trouble) {
              return false;
            }
            switch (random.nextInt(4)) {
              case 0:
                await origin.send(request, bytes: random.nextInt(900));
                request.hangUp();
              case 1:
                request.hangUp(reset: true);
              case final kind:
                request.answer([
                  'HTTP/1.1 ${kind == 2 ? '403 Forbidden' : '503 Busy'}',
                  if (random.nextBool()) 'Retry-After: 0',
                  'Content-Length: 0',
                ]);
            }
            return true;
          },
        );
        final player = await play(origin.uri('/film.mp4'));
        // It stops now and then, and looks at the end meanwhile.
        final end = play(origin.uri('/film.mp4'), range: 'bytes=36000-');
        for (var stop = 0; stop < 3; stop++) {
          await Future<void>.delayed(
            Duration(milliseconds: random.nextInt(60)),
          );
          player.reading.pause();
          await Future<void>.delayed(
            Duration(milliseconds: random.nextInt(60)),
          );
          player.reading.resume();
        }
        for (final (one, from) in [(player, 0), (await end, 36000)]) {
          // Its first request may be refused too, and then it hears that.
          final status = one.answer.answer.response.statusCode;
          if (one.answer.head == null && status != 206) {
            expect(status, anyOf(403, 503), reason: 'seed $seed');
            continue;
          }
          await one.over.timeout(
            const Duration(seconds: 20),
            onTimeout: () => fail('seed $seed hangs at ${one.bytes.length}'),
          );
          final last = from + one.bytes.length;
          expect(one.bytes, filmBytes(from, last), reason: 'seed $seed');
          expect(
            last == 40007,
            one.error == null,
            reason: 'seed $seed, from $from to $last',
          );
        }
        expect(several.held, 0, reason: 'seed $seed');
        expect(origin.asked.length, lessThan(400), reason: 'seed $seed');
        several.clear();
        await origin.close();
      }
    });

    test('whose connections have their speed by lot has new ones tried until '
        'one is fast, and that gets the rest of the film', () async {
      for (final inPieces in [true, false]) {
        start(draws: 2);
        // The eight slow ones would need 17 seconds for it: also on a busy
        // computer the ninth is there long before that.
        final origin = await serve(
          length: 270000,
          lot: (connection) => connection < 9 ? 2000 : null,
          way: SlowWay(inPieces: inPieces, one: 2000, need: 26000),
        );
        final player = await play(origin.uri('/film.mp4'));
        await player.over;
        expect(player.error, isNull);
        expect(player.bytes, filmBytes(0, 270000));
        // Two at a time, and each over a connection of its own.
        final draws = [
          for (final (at, part) in origin.asked.indexed)
            if (part.$2 == null && (inPieces || at > 0)) origin.askedOver[at],
        ];
        expect(draws, unorderedEquals({...draws}));
        expect(draws, contains(9));
        expect(draws.length, inInclusiveRange(inPieces ? 6 : 9, 10));
        // It hears of the end of two a moment after the next two.
        expect(origin.mostUnderWay, lessThanOrEqualTo(inPieces ? 8 : 5));
        expect(several.knows(origin.uri('/')), isTrue);
      }
    });

    test('whose good new connection has the missing piece before anybody can '
        'judge it sends the rest of the film over that', () async {
      // It has brought that within 20 ms, and nothing counts as judged before
      // 400 ms: a busy computer holds one up for longer than 100. No other
      // connection is good, or the pieces would come as fast by then.
      start(draws: 1, look: const Duration(milliseconds: 400));
      final origin = await serve(
        length: 60000,
        lot: (connection) => connection == 4 ? 60000 : 1000,
        way: const SlowWay(inPieces: true, one: 1000, need: 9000),
      );
      final player = await play(origin.uri('/film.mp4'));
      await player.over;
      expect(player.error, isNull);
      expect(player.bytes, filmBytes(0, 60000));
      // The first one that was tried, and no other after it.
      expect(origin.asked.where((part) => part.$2 == null), hasLength(1));
    });

    test('that has given one of the four a fast connection sends the rest of '
        'the film over that', () async {
      // Long enough to see that this one is fast, on a busy computer too: before
      // that it tries a new one, as it should.
      start(draws: 2, look: const Duration(milliseconds: 100));
      final origin = await serve(
        length: 90000,
        lot: (connection) => connection == 3 ? null : 2000,
        way: _tooLittle,
      );
      final player = await play(origin.uri('/film.mp4'));
      await player.over;
      expect(player.bytes, filmBytes(0, 90000));
      final first = origin.asked.indexWhere((part) => part.$2 == null);
      expect(origin.askedOver[first], 3);
      expect(origin.raw.connections, lessThanOrEqualTo(5));
    });

    test('has no more new connections tried after so many in vain', () async {
      start(draws: 2, vain: 4);
      final origin = await serve(length: 90000, each: 2000, way: _tooLittle);
      final player = await play(origin.uri('/film.mp4'));
      int draws() => origin.asked.where((part) => part.$2 == null).length;
      await _until(() => draws() >= 4);
      await _aWhile();
      await _aWhile();
      // Two were on their way when it was enough.
      expect(draws(), inInclusiveRange(4, 5));
      expect(player.error, isNull);
      await player.reading.cancel();
    });

    for (final (what, no, most) in [
      ('answers 403 to', '403 Forbidden', 2),
      ('answers 500 to', '500 Internal Server Error', 2),
      ('answers 416 to', '416 Range Not Satisfiable', 2),
      // A request without an answer goes out once more, whatever it is for.
      ('breaks off', null, 4),
    ]) {
      test(
        'that $what a new connection has no more tried, and the pieces go on '
        'as many at once as before',
        () async {
          start(draws: 2, again: const Duration(seconds: 3));
          final origin = await serve(
            length: 90000,
            each: 2000,
            way: _tooLittle,
            instead: (request, _) {
              if (FilmOrigin.partOf(request)!.$2 != null) return false;
              if (no == null) {
                request.hangUp(reset: true);
              } else {
                request.answer(['HTTP/1.1 $no', 'Content-Length: 0']);
              }
              return true;
            },
          );
          final player = await play(origin.uri('/film.mp4'));
          int draws() => origin.asked.where((part) => part.$2 == null).length;
          await _until(() => draws() >= 1);
          await _aWhile();
          await _aWhile();
          expect(draws(), inInclusiveRange(1, most));
          expect(origin.underWay, 4);
          expect(several.atOnce(origin.uri('/')), 4);
          expect(player.error, isNull);
          await player.reading.cancel();
        },
      );
    }

    test('that sends one piece slowly has a new connection bring that one, and '
        'nothing is asked for twice that is there', () async {
      start(draws: 2);
      final origin = await serve(
        length: 30000,
        lot: (connection) => connection == 1 ? 200 : 20000,
        way: const SlowWay(inPieces: true, one: 20000, need: 52000),
      );
      final player = await play(origin.uri('/film.mp4'));
      await player.over.timeout(const Duration(seconds: 4));
      expect(player.error, isNull);
      expect(player.bytes, filmBytes(0, 30000));
      final pieces = [
        for (final (from, last) in origin.asked)
          if (last != null) from,
      ];
      expect(pieces, unorderedEquals({...pieces}));
      expect(origin.asked.where((part) => part.$2 == null), isNotEmpty);
      expect(several.atOnce(origin.uri('/')), 4);
    });

    // Pieces that begin together end together. A new connection may begin at any
    // moment between, and reach the end of the missing piece while it grows.
    for (final late in [0, 50, 100]) {
      test(
        'that starts each request slowly gives the rest of the film to a new '
        'connection as soon as that has grown to be enough ($late)',
        () async {
          // A second is 160 ms here, and a megabyte 500 bytes: a piece never gets
          // past the slow start of its request, and one connection would soon
          // bring five times what the film needs.
          const second = 160;
          start(draws: 2, look: const Duration(milliseconds: second ~/ 2));
          const steps = [0.0, 0.0, 0.4, 2, 4.5, 9.9, 13.6];
          var isFirst = true;
          final origin = await serve(
            length: 200000,
            ramp: (age) {
              final step = age.inMilliseconds ~/ second;
              final megabytes = step < steps.length ? steps[step] : steps.last;
              return megabytes * 500 * 1000 ~/ second;
            },
            way: const SlowWay(inPieces: true, one: 3100, need: 8250),
            instead: (_, _) async {
              if (isFirst) {
                isFirst = false;
                await Future<void>.delayed(Duration(milliseconds: late));
              }
              return false;
            },
          );
          final player = await play(origin.uri('/film.mp4'));
          await player.over;
          expect(player.error, isNull);
          expect(player.bytes, filmBytes(0, 200000));
          // Else it would have been read in two hundred pieces.
          final pieces = origin.asked.where((part) => part.$2 != null);
          expect(pieces.length, lessThan(40));
          expect(several.knows(origin.uri('/')), isTrue);
        },
      );
    }

    test('that takes long to start each request has a film begin in whole '
        'pieces: the first would be over before the next one comes', () async {
      start(longer: 2, steps: 4);
      final origin = await serve(
        length: 40000,
        each: 5000,
        way: const SlowWay(
          inPieces: true,
          one: 5000,
          need: 13000,
          start: Duration(milliseconds: 200),
        ),
        instead: (_, _) async {
          await Future<void>.delayed(const Duration(milliseconds: 200));
          return false;
        },
      );
      for (final (stream, begins) in [
        ('one', [1000, 1000, 1000, 1000]),
        ('two', [2000, 2000, 2000, 2000]),
      ]) {
        final player = await play(origin.uri('/film.mp4'), stream: stream);
        await player.over;
        expect(player.error, isNull);
        expect(player.bytes, filmBytes(0, 40000));
        final lengths = lengthsOf(origin);
        expect(lengths.take(4), begins);
        expect(lengths.reduce(max), 2000);
        expect(origin.mostUnderWay, 4);
        origin.asked.clear();
      }
    });

    for (final (what, waits, longer) in [
      (
        'takes long to start each request is asked for longer pieces',
        200,
        true,
      ),
      ('starts each request at once gets pieces as before', 0, false),
    ]) {
      test('that $what', () async {
        start(longer: 2);
        final origin = await serve(
          length: 40000,
          // A busy computer takes a while for each start as well: it has a
          // quarter of a piece's time for that.
          each: longer ? 5000 : 2500,
          instead: (_, _) async {
            await Future<void>.delayed(Duration(milliseconds: waits));
            return false;
          },
        );
        final player = await play(origin.uri('/film.mp4'));
        await player.over;
        expect(player.error, isNull);
        expect(player.bytes, filmBytes(0, 40000));
        expect(origin.mostUnderWay, 4);
        final lengths = [
          for (final (from, last) in origin.asked) last! + 1 - from,
        ];
        expect(lengths.take(4), everyElement(1000));
        expect(lengths.reduce(max), longer ? 2000 : 1000);
        if (longer) {
          expect(lengths.where((length) => length == 2000).length, 16);
          // The next film from there has them from its start on.
          origin.asked.clear();
          final next = await play(origin.uri('/2.mp4'), stream: 'two');
          await _until(() => origin.asked.length >= 4);
          expect([
            for (final (from, last) in origin.asked.take(4)) last! + 1 - from,
          ], everyElement(2000));
          await next.over;
        }
      });
    }

    test(
      'whose new connection has brought no more than its first bytes at once '
      'goes on in pieces',
      () async {
        start(draws: 2);
        final origin = await serve(
          length: 40000,
          way: _tooLittle,
          instead: (request, origin) async {
            final (from, last) = FilmOrigin.partOf(request)!;
            await Future<void>.delayed(const Duration(milliseconds: 100));
            origin.each = 2000;
            if (last != null) return false;
            var isGone = false;
            unawaited(request.gone.whenComplete(() => isGone = true));
            // As much as the others bring in a quarter of a second.
            request.send(
              'HTTP/1.1 206 Partial Content\r\nETag: "film"\r\n'
              'Content-Length: ${40000 - from}\r\n'
              'Content-Range: bytes $from-39999/40000\r\n\r\n',
            );
            request.send(filmBytes(from, min(from + 2000, 40000)));
            for (var at = from + 2000; at < 40000; at += 20) {
              await Future<void>.delayed(const Duration(milliseconds: 10));
              if (isGone) return true;
              request.send(filmBytes(at, min(at + 20, 40000)));
            }
            return true;
          },
        );
        final player = await play(origin.uri('/film.mp4'));
        await player.over;
        expect(player.error, isNull);
        expect(player.bytes, filmBytes(0, 40000));
        final pieces = origin.asked.where((part) => part.$2 != null);
        expect(pieces.length, greaterThan(30));
      },
    );

    test('whose new connection is ahead of the one that the player waits for '
        'lets it bring that, however long it takes', () async {
      start(draws: 2, drawsFor: const Duration(milliseconds: 300));
      final origin = await serve(
        length: 4000,
        // Half a second for a piece. The first would take most of a minute.
        lot: (connection) => connection == 0 ? 20 : 2000,
        way: _tooLittle,
      );
      final player = await play(origin.uri('/film.mp4'));
      await _until(() => player.bytes.length == 4000, player: player);
      expect(player.bytes, filmBytes(0, 4000));
      expect(origin.asked.length, lessThanOrEqualTo(6));
    });

    test('that breaks off each new connection is left alone after so many, and '
        'not only for a moment', () async {
      start(draws: 2, vain: 4, again: const Duration(milliseconds: 20));
      final origin = await serve(
        length: 90000,
        each: 2000,
        way: _tooLittle,
        instead: (request, _) {
          if (FilmOrigin.partOf(request)!.$2 != null) return false;
          request.hangUp(reset: true);
          return true;
        },
      );
      final player = await play(origin.uri('/film.mp4'));
      int draws() => origin.asked.where((part) => part.$2 == null).length;
      // Each goes out twice before it counts as broken.
      await _until(() => draws() >= 8, player: player);
      await _aWhile();
      final tried = draws();
      expect(tried, inInclusiveRange(8, 10));
      await _aWhile();
      await _aWhile();
      expect(draws(), tried);
      expect(player.error, isNull);
      await player.reading.cancel();
    });

    test(
      'that sends a few bytes and breaks off, each time, has the player hear '
      'of it',
      () async {
        start(again: const Duration(milliseconds: 500));
        final origin = await serve(
          length: 20000,
          instead: (request, origin) async {
            final (from, _) = FilmOrigin.partOf(request)!;
            if (from == 0) return false;
            await origin.send(request, bytes: 10);
            request.finish();
            return true;
          },
        );
        final player = await play(origin.uri('/film.mp4'));
        await player.over.timeout(const Duration(seconds: 20));
        expect(player.error, isA<HttpException>());
        expect(player.bytes, filmBytes(0, player.bytes.length));
        expect(player.bytes.length, greaterThanOrEqualTo(1000));
      },
    );

    test('that breaks off each time after a part of a piece is read to the end '
        'all the same', () async {
      start(again: const Duration(milliseconds: 500));
      final origin = await serve(
        length: 20000,
        instead: (request, origin) async {
          final (from, last) = FilmOrigin.partOf(request)!;
          if ((last ?? 19999) + 1 - from <= 300) return false;
          await origin.send(request, bytes: 300);
          request.finish();
          return true;
        },
      );
      final player = await play(origin.uri('/film.mp4'));
      await player.over.timeout(const Duration(seconds: 25));
      expect(player.error, isNull);
      expect(player.bytes, filmBytes(0, 20000));
    });

    test('that has answered 403 keeps its one connection when that breaks off '
        'later', () async {
      start(again: const Duration(seconds: 2));
      var refused = false, breaks = 0;
      final origin = await serve(
        length: 20000,
        each: 20000,
        instead: (request, _) {
          final (from, last) = FilmOrigin.partOf(request)!;
          if (from == 2000 && !refused) {
            refused = true;
            request.answer(['HTTP/1.1 403 Forbidden', 'Content-Length: 0']);
            return true;
          }
          // The one for the rest of the film, as often as it is asked for before
          // it counts as broken.
          if (last != null || breaks >= 4) return false;
          breaks++;
          request.hangUp(reset: true);
          return true;
        },
      );
      final player = await play(origin.uri('/film.mp4'));
      await player.over;
      expect(player.error, isNull);
      expect(player.bytes, filmBytes(0, 20000));
      expect((refused, breaks), (true, 4));
      expect(several.atOnce(origin.uri('/')), 1);
    });

    test('that has no place for a request that is no film, while others are '
        'tried, is asked once more for it', () async {
      start(draws: 2);
      var refused = 0;
      final origin = await serve(
        length: 90000,
        each: 2000,
        way: _tooLittle,
        instead: (request, _) {
          final (from, last) = FilmOrigin.partOf(request)!;
          if (last == null) return true;
          if (from != 50000 || refused > 0) return false;
          refused++;
          request.answer([
            'HTTP/1.1 429 Too Many Requests',
            'Content-Length: 0',
          ]);
          return true;
        },
      );
      final film = await play(origin.uri('/film.mp4'));
      await _until(() => origin.asked.any((part) => part.$2 == null));
      final part = await play(
        origin.uri('/film.mp4'),
        range: 'bytes=50000-50099',
      );
      await part.over;
      expect(refused, 1);
      expect(part.answer.answer.response.statusCode, 206);
      expect(part.bytes, filmBytes(50000, 50100));
      expect(film.error, isNull);
      await film.reading.cancel();
    });

    test('has two new connections tried at once and no more, also for two who '
        'wait', () async {
      start(draws: 2);
      final origin = await serve(
        length: 90000,
        each: 2000,
        way: _tooLittle,
        instead: (request, _) => FilmOrigin.partOf(request)!.$2 == null,
      );
      final film = await play(origin.uri('/film.mp4'));
      final sound = await play(origin.uri('/film.mp4'), range: 'bytes=40000-');
      int draws() => origin.asked.where((part) => part.$2 == null).length;
      await _until(() => draws() >= 2);
      await _aWhile();
      await _aWhile();
      expect(draws(), 2);
      await film.reading.cancel();
      await sound.reading.cancel();
    });

    test('that has no place for a new one while others are tried is asked once '
        'more for what the player wants', () async {
      start(draws: 2);
      var refused = 0;
      final origin = await serve(
        length: 90000,
        each: 2000,
        way: _tooLittle,
        instead: (request, _) {
          final (from, last) = FilmOrigin.partOf(request)!;
          if (last == null) return true;
          if (from != 50000 || refused > 0) return false;
          refused++;
          request.answer([
            'HTTP/1.1 429 Too Many Requests',
            'Content-Length: 0',
          ]);
          return true;
        },
      );
      final film = await play(origin.uri('/film.mp4'));
      await _until(() => origin.asked.any((part) => part.$2 == null));
      final place = await play(origin.uri('/film.mp4'), range: 'bytes=50000-');
      expect(refused, 1);
      expect(place.answer.head?.status, 206);
      await _until(() => place.bytes.length > 500);
      expect(place.bytes, filmBytes(50000, 50000 + place.bytes.length));
      expect(film.error, isNull);
      await film.reading.cancel();
      await place.reading.cancel();
    });

    for (final (what, inPieces) in [
      ('several connections', true),
      ('a good one', false),
    ]) {
      test(
        'whose line is gone for a moment is read over $what as before',
        () async {
          start(draws: 2, trial: const Duration(milliseconds: 400));
          final way = SlowWay(
            inPieces: inPieces,
            one: inPieces ? 10000 : 40000,
            need: 26000,
          );
          final origin = await serve(
            length: 80000,
            each: inPieces ? 10000 : 40000,
            way: way,
          );
          final player = await play(origin.uri('/film.mp4'));
          await _until(() => player.bytes.length > 20000);
          final speed = origin.each;
          origin.each = 0;
          await Future<void>.delayed(const Duration(milliseconds: 600));
          origin.each = speed;
          await player.over;
          expect(player.error, isNull);
          expect(player.bytes, filmBytes(0, 80000));
          expect(several.wayOf(origin.uri('/')), way);
          if (!inPieces) {
            expect(origin.asked.where((part) => part.$2 != null), isEmpty);
          }
        },
      );
    }

    test('whose connections all break at once is asked again until the line is '
        'back, and then for as many as before', () async {
      // The player may wait five seconds in all here, and the line is gone for
      // half a one: a busy computer has the time it needs.
      start(draws: 2, again: const Duration(seconds: 5));
      final open = <Future<void>, RawRequest>{};
      var isGone = false;
      final origin = await serve(
        length: 60000,
        each: 10000,
        instead: (request, _) {
          if (isGone) {
            request.hangUp(reset: true);
          } else if (!open.containsKey(request.gone)) {
            open[request.gone] = request;
            unawaited(
              request.gone.whenComplete(() => open.remove(request.gone)),
            );
          }
          return isGone;
        },
      );
      final player = await play(origin.uri('/film.mp4'));
      await _until(() => player.bytes.length > 8000);
      isGone = true;
      for (final request in [...open.values]) {
        request.hangUp(reset: true);
      }
      final before = origin.asked.length;
      await Future<void>.delayed(const Duration(milliseconds: 500));
      expect(player.error, isNull);
      final whileGone = origin.asked.skip(before).toList();
      expect(whileGone.length, lessThan(20));
      // One may have been on its way as the line broke, and is asked for again
      // by the client itself.
      expect({
        for (final (from, last) in whileGone)
          if (last == null) from,
      }, hasLength(lessThan(2)));
      final back = origin.asked.length;
      origin.mostUnderWay = 0;
      isGone = false;
      await _until(() => origin.mostUnderWay >= 4, player: player);
      // None is tried yet: any one would look better than those that have just
      // begun again. Some looks pass, in which one could be.
      await Future<void>.delayed(const Duration(milliseconds: 300));
      expect(origin.asked.skip(back).where((part) => part.$2 == null), isEmpty);
      expect(several.atOnce(origin.uri('/')), 4);
      origin.each = null;
      await player.over;
      expect(player.error, isNull);
      expect(player.bytes, filmBytes(0, 60000));
    });

    test('whose line is gone for some is asked for as many as before, though '
        'one still waits for its answer', () async {
      start(again: const Duration(seconds: 5));
      final back = Completer<void>();
      final hungUp = <int, int>{2000: 0, 3000: 0, 4000: 0};
      final origin = await serve(
        instead: (request, _) async {
          final from = FilmOrigin.partOf(request)!.$1;
          if (back.isCompleted) return false;
          if (from == 1000) await back.future;
          if (hungUp[from] case final times?) {
            hungUp[from] = times + 1;
            request.hangUp(reset: true);
            return true;
          }
          return false;
        },
      );
      final player = await play(origin.uri('/film.mp4'));
      // Each is asked for twice before it counts as broken off.
      await _until(() => hungUp.values.every((times) => times > 1));
      await _aWhile();
      await _until(() => several.atOnce(origin.uri('/')) == 4);
      back.complete();
      await player.over;
      expect(player.error, isNull);
      expect(player.bytes, filmBytes(0, 10007));
      expect(several.atOnce(origin.uri('/')), 4);
    });

    test('whose line is back for a request that is no film goes on with the '
        'film too', () async {
      start(again: const Duration(seconds: 5));
      var isGone = true;
      final holds = Completer<void>();
      final origin = await serve(
        instead: (request, _) async {
          final (from, last) = FilmOrigin.partOf(request)!;
          if (last == from + 99) {
            await holds.future;
            return false;
          }
          if (from == 0 || !isGone) return false;
          request.hangUp(reset: true);
          return true;
        },
      );
      final film = await play(origin.uri('/film.mp4'));
      await _until(() => film.bytes.length == 1000, player: film);
      await _aWhile();
      final asking = play(origin.uri('/film.mp4'), range: 'bytes=5000-5099');
      await _aWhile();
      isGone = false;
      holds.complete();
      final part = await asking;
      part.reading.pause();
      await _until(() => film.bytes.length == 10007, player: film);
      expect(film.bytes, filmBytes(0, 10007));
      await part.reading.cancel();
    });

    test('whose line is all there is has no more tried once new connections '
        'take from the one that plays', () async {
      start(draws: 2, vain: 1000);
      final origin = await serve(
        length: 900000,
        all: 20000,
        way: const SlowWay(inPieces: false, one: 40000, need: 26000),
      );
      final player = await play(origin.uri('/film.mp4'));
      await _until(() => origin.asked.length > 1);
      for (var before = 0; before < origin.asked.length;) {
        before = origin.asked.length;
        await Future<void>.delayed(const Duration(milliseconds: 400));
      }
      expect(origin.underWay, 1);
      expect(player.error, isNull);
      await player.reading.cancel();
    });

    test('whose line stands still for a moment while new connections are tried '
        'has more tried afterwards, until one is fast', () async {
      for (final still in [30, 45, 60, 100]) {
        start(draws: 2);
        final origin = await serve(
          length: 270000,
          lot: (connection) => connection < 9 ? 2000 : null,
          way: const SlowWay(inPieces: false, one: 2000, need: 26000),
        );
        final player = await play(origin.uri('/film.mp4'));
        // The first two new ones, and the next.
        for (final asked in [3, 5]) {
          await _until(() => origin.asked.length >= asked, player: player);
          await Future<void>.delayed(const Duration(milliseconds: 70));
          origin.standsStill = true;
          await Future<void>.delayed(Duration(milliseconds: still));
          origin.standsStill = false;
        }
        // It would take the first connection two minutes.
        await _until(() => origin.askedOver.contains(9), player: player);
        await player.over;
        expect(player.error, isNull, reason: 'still for $still ms');
        expect(player.bytes, filmBytes(0, 270000));
      }
    });

    test('that sends no more at all has the player hear of it, who gets what '
        'has come and then asks anew', () async {
      var gone = false;
      final origin = await serve(
        length: 20000,
        instead: (request, _) {
          final (from, _) = FilmOrigin.partOf(request)!;
          if (!gone && from < 5000) return false;
          gone = true;
          request.answer(['HTTP/1.1 403 Forbidden', 'Content-Length: 0']);
          return true;
        },
      );
      final player = await play(origin.uri('/film.mp4'));
      await player.over;
      expect(player.error, isA<HttpException>());
      expect('${player.error}', isNot(contains('127.0.0.1')));
      expect(player.bytes.length, greaterThanOrEqualTo(1000));
      expect(player.bytes, filmBytes(0, player.bytes.length));
      await _until(() => origin.raw.open == 0);
      // It was the link, and not the number.
      expect(several.atOnce(origin.uri('/')), 4);

      final again = await play(origin.uri('/film.mp4'), range: 'bytes=3000-');
      await again.over;
      expect(again.answer.answer.response.statusCode, 403);
      expect(origin.asked.last, (3000, null));
    });

    test('whose film is another one meanwhile sends nothing of that', () async {
      final origin = await serve(
        instead: (request, _) {
          final (from, last) = FilmOrigin.partOf(request)!;
          if (from == 0) return false;
          request
            ..send(
              'HTTP/1.1 206 Partial Content\r\n'
              'Content-Range: bytes $from-$last/99999\r\n'
              'Content-Length: ${last! + 1 - from}\r\n\r\n',
            )
            ..send(List.filled(last + 1 - from, 1));
          return true;
        },
      );
      final player = await play(origin.uri('/film.mp4'));
      await player.over;
      expect(player.error, isA<HttpException>());
      expect(player.bytes, filmBytes(0, 1000));
    });
  });

  group('after a redirect', () {
    const signIn = [
      ('Authorization', 'made-up'),
      ('Host', 'film.test'),
      ('Cookie', 'sid=1'),
    ];

    /// Sends a request on to [to].
    bool redirect(RawRequest request, Uri to) {
      request.answer([
        'HTTP/1.1 302 Found',
        'Location: $to',
        'Content-Length: 0',
      ]);
      return true;
    }

    test('the later pieces are asked for where it led, and another server '
        'gets neither the Authorization nor the Host', () async {
      final cdn = await serve();
      final source = await serve(
        instead: (request, _) => redirect(request, cdn.uri('/cdn/film.mp4')),
      );
      final player = await play(
        source.uri('/film.mp4'),
        headers: signIn,
        namesTheHop: true,
      );
      await player.over;
      expect(player.bytes, filmBytes(0, 10007));
      expect(player.answer.answer.finalUri, cdn.uri('/cdn/film.mp4'));
      expect(source.raw.seen, hasLength(1));
      expect(
        source.raw.seen.single.lines,
        containsAll([
          'Authorization: made-up',
          'Host: film.test',
          'X-Hop: ${source.uri('/film.mp4')}',
        ]),
      );
      expect(cdn.asked, hasLength(11));
      for (final request in cdn.raw.seen) {
        expect(request.named('authorization'), isEmpty);
        expect(request.named('host'), ['Host: 127.0.0.1:${cdn.raw.port}']);
        expect(request.named('cookie'), ['Cookie: sid=1']);
        // What goes along is chosen for where it goes.
        expect(request.named('x-hop'), ['X-Hop: ${cdn.uri('/cdn/film.mp4')}']);
      }
    });

    test('at the same server they are signed in, but not once another has '
        'been on the way', () async {
      late final FilmOrigin source;
      final other = await serve(
        instead: (request, _) => redirect(request, source.uri('/c')),
      );
      source = await serve(
        instead: (request, origin) => switch (request.target) {
          '/a' => redirect(request, origin.uri('/b')),
          '/far' => redirect(request, other.uri('/')),
          _ => false,
        },
      );
      await (await play(source.uri('/a'), headers: signIn)).over;
      await (await play(source.uri('/far'), headers: signIn)).over;
      for (final request in source.raw.seen) {
        expect(
          request.named('authorization'),
          request.target == '/c' ? isEmpty : ['Authorization: made-up'],
          reason: request.target,
        );
      }
      expect(
        source.raw.seen.where((request) => request.target == '/c'),
        hasLength(11),
      );
    });

    test('an address that has run out is replaced by the one that the '
        "source's own leads to", () async {
      var links = 0;
      final cdn = await serve(
        instead: (request, _) {
          final (from, _) = FilmOrigin.partOf(request)!;
          if (request.target != '/1' || from < 3000) return false;
          request.answer(['HTTP/1.1 403 Forbidden', 'Content-Length: 0']);
          return true;
        },
      );
      final source = await serve(
        instead: (request, _) => redirect(request, cdn.uri('/${++links}')),
      );
      final player = await play(source.uri('/film.mp4'));
      await player.over;
      expect(player.error, isNull);
      expect(player.bytes, filmBytes(0, 10007));
      expect(several.atOnce(source.uri('/')), 4);
      // Each piece that was refused has asked once, and no other.
      final refused = cdn.raw.seen.where(
        (request) =>
            request.target == '/1' && FilmOrigin.partOf(request)!.$1 >= 3000,
      );
      // Those that were on their way at once. The later ones know better.
      expect(refused.length, inInclusiveRange(1, 4));
      expect(source.raw.seen, hasLength(1 + refused.length));
    });
  });

  test('its end ends what is under way, and forgets the servers', () async {
    final origin = await serve(
      length: 20000,
      instead: (request, origin) async {
        await origin.send(request, bytes: 500);
        return true;
      },
    );
    final player = await play(origin.uri('/film.mp4'));
    await _until(() => origin.asked.length == 4);
    several.clear();
    await player.over;
    expect(player.error, isA<HttpException>());
    expect(several.knows(origin.uri('/')), isFalse);
    expect(several.held, 0);
    await _until(() => origin.raw.open == 0);
    await _aWhile();
    expect(origin.asked, hasLength(4));
  });
}
