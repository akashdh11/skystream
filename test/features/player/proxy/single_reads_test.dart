// What the proxy does with a server that refuses a request beside another: the
// old connection ends first, the request goes out again, and from then on the
// server gets one at a time.
import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:clock/clock.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/features/player/data/proxy/fresh_client.dart';
import 'package:skystream/features/player/data/proxy/other_agent.dart';
import 'package:skystream/features/player/data/proxy/server_habit.dart';
import 'package:skystream/features/player/data/proxy/several_reads.dart';
import 'package:skystream/features/player/data/proxy/single_reads.dart';
import 'package:skystream/features/player/data/proxy/upstream.dart';

import 'film_origin.dart';
import 'raw_origin.dart';

const _long = 40 << 20;

/// The origin needs a moment to see that a connection has ended.
const _again = [Duration(milliseconds: 100), Duration(milliseconds: 200)];

const _rules = RefusalRules(
  again: _again,
  lingers: Duration(milliseconds: 600),
  oneFor: Duration(seconds: 20),
  patience: Duration(milliseconds: 900),
  turn: Duration(milliseconds: 150),
  parts: [9000, 4000, 1000],
);

void main() {
  late HttpClient client;
  late SingleReads reads;
  late List<(String, ServerHabit, bool)> heard;

  void start({RefusalRules rules = _rules}) {
    heard = [];
    client = HttpClient()..autoUncompress = false;
    reads = SingleReads(
      () => client,
      rules: rules,
      onHabit: (server, habit, {required isSo}) =>
          heard.add((server, habit, isSo)),
    );
    addTearDown(() {
      reads.clear();
      client.close(force: true);
    });
  }

  setUp(start);

  Future<FilmOrigin> serve({
    int length = _long,
    int? each = 200000,
    int? most,
    FutureOr<bool> Function(RawRequest request, FilmOrigin origin)? instead,
  }) async {
    final origin = await FilmOrigin.start(
      length: length,
      each: each,
      most: most,
      instead: instead,
    );
    addTearDown(origin.close);
    return origin;
  }

  Future<SourceAnswer> hear(
    FilmOrigin origin, {
    String path = '/film.mp4',
    String? range = 'bytes=0-',
    String stream = 'one',
    AskedSource? source,
    bool isTry = false,
    Map<String, String> headers = const {},
  }) => reads.send(
    SourceRequest(
      uri: origin.uri(path),
      headersFor: (_) => [
        for (final MapEntry(:key, :value) in headers.entries) (key, value),
        if (range != null) ('Range', range),
      ],
      onSetCookie: (_, _) {},
      patience: const Duration(seconds: 5),
    ),
    stream: stream,
    source: source ?? AskedSource.untried(),
    isTry: isTry,
    isFile: path.endsWith('.mp4'),
  );

  Future<UpstreamAnswer> ask(
    FilmOrigin origin, {
    String path = '/film.mp4',
    String? range = 'bytes=0-',
    String stream = 'one',
    AskedSource? source,
    bool isTry = false,
    Map<String, String> headers = const {},
  }) async => (await hear(
    origin,
    path: path,
    range: range,
    stream: stream,
    source: source,
    isTry: isTry,
    headers: headers,
  )).answer;

  /// Reads [answer] until it ends or [leave] is called, and says how it ended.
  ({Future<String> end, Future<void> Function() leave, List<int> got}) read(
    UpstreamAnswer answer,
  ) {
    final end = Completer<String>();
    final got = <int>[];
    final reading = answer.body.listen(
      got.addAll,
      onError: (Object error) {
        if (!end.isCompleted) end.complete('broke off');
      },
      onDone: () {
        if (!end.isCompleted) end.complete('whole');
      },
    );
    return (end: end.future, leave: reading.cancel, got: got);
  }

  Future<void> until(bool Function() done) async {
    while (!done()) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
  }

  String serverOf(FilmOrigin origin) => SeveralReads.serverOf(origin.uri('/'));

  /// [origin] is known to have the [habit], and [another].
  void knows(FilmOrigin origin, ServerHabit habit, [ServerHabit? another]) =>
      reads.knows({
        serverKeyOf(serverOf(origin)): {habit, ?another},
      });

  /// Refuses what is asked for at an address with [word] in it.
  FutureOr<bool> Function(RawRequest, FilmOrigin) refuses(
    String word, {
    int status = 403,
  }) => (request, _) {
    if (!request.target.contains(word)) return false;
    request.answer(['HTTP/1.1 $status No', 'Content-Length: 0']);
    return true;
  };

  /// How often [path] is asked for until the player hears that it is refused.
  Future<int> timesAsked(FilmOrigin origin, String path) async {
    origin.asked.clear();
    final answer = await ask(origin, path: path, stream: 'two');
    unawaited(answer.body.drain<void>());
    expect(answer.response.statusCode, isNot(206));
    return origin.asked.length;
  }

  test('a jump whose old connection still counts ends that one, and gets '
      'through', () async {
    final origin = await serve(most: 1);
    final before = read(await ask(origin));
    await until(() => before.got.isNotEmpty);
    // The player opens the new one first, as FFmpeg does.
    final watch = Stopwatch()..start();
    final jump = await ask(origin, range: 'bytes=20000000-');
    expect(jump.response.statusCode, 206);
    expect(origin.refused, 1);
    // It waits for nothing but the rest.
    expect(watch.elapsed, lessThan(_again.first * 3));
    expect(await before.end, 'broke off');
    final after = read(jump);
    await until(() => after.got.length > 1000);
    expect(after.got.take(1000), filmBytes(20000000, 20001000));
    expect(origin.mostUnderWay, 1);
  });

  test('the next jump there is refused no more: the old connection ends '
      'first', () async {
    final origin = await serve(most: 1);
    var playing = read(await ask(origin));
    await until(() => playing.got.isNotEmpty);
    for (final to in [10000000, 20000000, 30000000]) {
      final jump = await ask(origin, range: 'bytes=$to-');
      expect(jump.response.statusCode, 206);
      playing = read(jump);
      await until(() => playing.got.isNotEmpty);
    }
    expect(origin.asked.map((part) => part.$1).toSet(), {
      0,
      10000000,
      20000000,
      30000000,
    });
    expect(origin.mostUnderWay, 1);
    // The first for certain. The server may not have seen an end in time, and
    // then says so once more.
    expect(origin.refused, lessThanOrEqualTo(4));
  });

  test('a server that lets a jump in twice as soon as the old connection is '
      'over takes one at a time, and the app hears that once', () async {
    start(
      rules: const RefusalRules(
        again: _again,
        // The next jump comes when what the last one cut counts no more.
        lingers: Duration(milliseconds: 50),
        oneFor: Duration(milliseconds: 50),
        patience: Duration(milliseconds: 900),
      ),
    );
    final origin = await serve(most: 1);
    var playing = read(await ask(origin));
    for (final to in [10000000, 20000000, 30000000]) {
      await until(() => playing.got.isNotEmpty);
      // The time in which it gets one at a time in any case is over.
      await Future<void>.delayed(const Duration(milliseconds: 100));
      final jump = await ask(origin, range: 'bytes=$to-');
      expect(jump.response.statusCode, 206);
      playing = read(jump);
    }
    expect(heard, [(serverOf(origin), ServerHabit.oneAtATime, true)]);
    expect(reads.takesOne(origin.uri('/')), isTrue);
  });

  test('one that was known to take one at a time, and sends two films at once, '
      'is that no more', () async {
    final origin = await serve();
    knows(origin, ServerHabit.oneAtATime);
    final film = read(await ask(origin));
    await until(() => film.got.isNotEmpty);
    // Nobody waits for a film that has much to come.
    final watch = Stopwatch()..start();
    final other = read(await ask(origin, path: '/other.mp4', stream: 'two'));
    expect(watch.elapsed, lessThan(const Duration(milliseconds: 850)));
    await until(() => other.got.isNotEmpty);
    expect(heard, [(serverOf(origin), ServerHabit.oneAtATime, false)]);
    expect(reads.takesOne(origin.uri('/')), isFalse);
    // Nobody has lost anything by it.
    final had = film.got.length;
    await until(() => film.got.length > had);
  });

  for (final status in [403, 429, 503, 509]) {
    test('a $status with nothing else under way is told at once', () async {
      final origin = await serve(
        instead: (request, _) {
          request.answer(['HTTP/1.1 $status No', 'Content-Length: 0']);
          return true;
        },
      );
      final answer = await ask(origin);
      expect(answer.response.statusCode, status);
      unawaited(answer.body.drain<void>());
      expect(origin.asked, hasLength(1));
      expect(reads.takesOne(origin.uri('/')), isFalse);
    });
  }

  test('a link that has run out beside the film is asked for three times, and '
      'then once each time', () async {
    final origin = await serve(instead: refuses('gone'));
    final film = read(await ask(origin));
    await until(() => film.got.isNotEmpty);
    expect(await timesAsked(origin, '/gone.mp4'), 3);
    expect(await timesAsked(origin, '/gone.mp4'), 1);
    // It wasn't the number, so the film has lost nothing, and nobody waits.
    expect(reads.takesOne(origin.uri('/')), isFalse);
    expect(heard, isEmpty);
    final had = film.got.length;
    await until(() => film.got.length > had);
  });

  test('a part that is refused each time holds up no other one', () async {
    final origin = await serve(length: 60000, instead: refuses('gone'));
    // Two parts of a stream at a time, as players read it. One second each.
    Future<void> parts(int from) => Future.wait([
      for (var i = from; i < from + 2; i++)
        ask(origin, path: '/$i.ts', range: null).then((a) => read(a).end),
    ]);
    origin.each = 60000;
    final watch = Stopwatch()..start();
    final before = parts(1);
    await until(() => origin.underWay == 2);
    final gone = timesAsked(origin, '/gone.ts');
    await Future.wait([before, gone]);
    expect(reads.takesOne(origin.uri('/')), isFalse);
    watch.reset();
    await parts(3);
    expect(watch.elapsed, lessThan(const Duration(milliseconds: 1700)));
    expect(origin.mostUnderWay, 2);
  });

  test('a server that refuses with nothing else under way is asked once, '
      'whatever it is asked for', () async {
    final origin = await serve(
      length: 60000,
      each: 200000,
      instead: refuses('gone', status: 503),
    );
    final first = read(await ask(origin, path: '/1.ts', range: null));
    // It waits for the other part to end, and is refused all the same.
    expect(await timesAsked(origin, '/gone1.ts'), 3);
    expect(await first.end, 'whole');
    final beside = read(await ask(origin, path: '/2.ts', range: null));
    expect(await timesAsked(origin, '/gone2.ts'), 1);
    expect(await beside.end, 'whole');
  });

  test('a subtitle that is refused takes nothing from the film: its next jump '
      'gets through', () async {
    final origin = await serve(most: 1, instead: refuses('gone'));
    final film = read(await ask(origin));
    await until(() => film.got.isNotEmpty);
    await timesAsked(origin, '/gone.srt');
    final jump = await ask(origin, range: 'bytes=20000000-');
    expect(jump.response.statusCode, 206);
    unawaited(read(jump).leave());
  });

  test(
    'what was refused alone is no connection that may still count',
    () async {
      final origin = await serve(instead: refuses('gone'));
      for (var i = 0; i < 2; i++) {
        final answer = await ask(origin, path: '/gone.mp4');
        expect(answer.response.statusCode, 403);
        // Nobody reads what the server says about it.
        await answer.body.listen(null).cancel();
      }
      expect(origin.asked, hasLength(2));
    },
  );

  test('all of it together takes no longer than an engine waits', () async {
    // It lets nothing in, and the film before goes on.
    var isFull = false;
    final origin = await serve(
      instead: (request, _) {
        if (!isFull) return false;
        request.answer(['HTTP/1.1 503 No', 'Content-Length: 0']);
        return true;
      },
    );
    final film = read(await ask(origin));
    await until(() => film.got.isNotEmpty);
    isFull = true;
    for (final path in ['/2.mp4', '/3.mp4']) {
      final watch = Stopwatch()..start();
      final answer = await ask(origin, path: path, stream: 'two');
      expect(answer.response.statusCode, 503);
      unawaited(answer.body.drain<void>());
      expect(
        watch.elapsed,
        lessThan(_rules.patience + const Duration(milliseconds: 300)),
      );
    }
  });

  test('a server that wants a longer rest is not asked before that', () async {
    final origin = await serve(
      instead: (request, origin) {
        if (origin.underWay == 0) return false;
        request.answer([
          'HTTP/1.1 429 Too Many Requests',
          'Retry-After: 20',
          'Content-Length: 0',
        ]);
        return true;
      },
    );
    final film = read(await ask(origin));
    await until(() => film.got.isNotEmpty);
    final answer = await ask(origin, range: 'bytes=20000000-');
    unawaited(answer.body.drain<void>());
    expect(answer.response.statusCode, 429);
    expect(answer.response.headers.value('retry-after'), '20');
    expect(origin.asked, hasLength(2));
  });

  test('one that wants a short rest gets it', () async {
    start(
      rules: const RefusalRules(again: _again, patience: Duration(seconds: 3)),
    );
    final origin = await serve(
      instead: (request, origin) {
        if (origin.underWay == 0) return false;
        request.answer([
          'HTTP/1.1 429 Too Many Requests',
          'Retry-After: 1',
          'Content-Length: 0',
        ]);
        return true;
      },
    );
    final film = read(await ask(origin));
    await until(() => film.got.isNotEmpty);
    final watch = Stopwatch()..start();
    final jump = await ask(origin, range: 'bytes=20000000-');
    expect(jump.response.statusCode, 206);
    expect(watch.elapsed, greaterThan(const Duration(milliseconds: 950)));
    unawaited(read(jump).leave());
  });

  test("a trial ends for the player's request, and none is let through while "
      'the server gets one at a time', () async {
    final origin = await serve(most: 1);
    final trial = read(await ask(origin, range: 'bytes=5-99999', isTry: true));
    await until(() => trial.got.isNotEmpty);
    final film = await ask(origin);
    expect(film.response.statusCode, 206);
    expect(await trial.end, 'broke off');
    final playing = read(film);
    await until(() => playing.got.isNotEmpty);
    final before = origin.asked.length;
    await expectLater(
      ask(origin, range: 'bytes=5-99999', isTry: true),
      throwsA(isA<HttpException>()),
    );
    expect(origin.asked, hasLength(before));
  });

  test(
    'a trial that is refused is not repeated, and the film goes on',
    () async {
      final origin = await serve(most: 1);
      final film = read(await ask(origin));
      await until(() => film.got.isNotEmpty);
      final trial = await ask(origin, range: 'bytes=5-99999', isTry: true);
      unawaited(trial.body.drain<void>());
      expect(trial.response.statusCode, 429);
      expect(origin.refused, 1);
      final had = film.got.length;
      await until(() => film.got.length > had);
    },
  );

  test('a server is not known by the trials that it refuses: it may take the '
      'film and one of them', () async {
    final origin = await serve(most: 1);
    final film = read(await ask(origin));
    await until(() => film.got.isNotEmpty);
    for (var i = 0; i < 3; i++) {
      final trial = await ask(origin, range: 'bytes=5-99999', isTry: true);
      unawaited(trial.body.drain<void>());
      expect(trial.response.statusCode, 429);
    }
    expect(heard, isEmpty);
    expect(reads.takesOne(origin.uri('/')), isFalse);
  });

  test('a part of the film beside the film itself, as a picture over the seek '
      'bar wants it, is refused at once, and takes nothing from it', () async {
    for (final status in [403, 503]) {
      final origin = await serve(
        instead: (request, origin) {
          if (origin.underWay == 0) return false;
          request.answer(['HTTP/1.1 $status No', 'Content-Length: 0']);
          return true;
        },
      );
      final film = read(await ask(origin));
      await until(() => film.got.isNotEmpty);
      final picture = await ask(origin, range: 'bytes=9000-9999');
      unawaited(picture.body.drain<void>());
      expect(picture.response.statusCode, status);
      expect(origin.asked, hasLength(2));
      final had = film.got.length;
      await until(() => film.got.length > had);
      // And it says nothing of the film's own next request.
      final jump = await ask(origin, range: 'bytes=20000000-');
      expect(jump.response.statusCode, 206);
      unawaited(read(jump).leave());
    }
  });

  test('where a server takes one at a time such a part is not asked for, and '
      'the film goes on', () async {
    final origin = await serve(most: 1);
    knows(origin, ServerHabit.oneAtATime);
    final film = read(await ask(origin));
    await until(() => film.got.isNotEmpty);
    await expectLater(
      ask(origin, range: 'bytes=9000-9999'),
      throwsA(isA<OneAtATime>()),
    );
    expect(origin.asked, hasLength(1));
    final had = film.got.length;
    await until(() => film.got.length > had);
  });

  test('picture and sound in two files, on a server that takes two: a jump of '
      'the one waits for its own old connection only', () async {
    final origin = await serve(most: 2);
    final sound = read(await ask(origin, path: '/sound.mp4'));
    var film = read(await ask(origin));
    await until(() => sound.got.isNotEmpty && film.got.isNotEmpty);
    for (final to in [10000000, 20000000]) {
      final watch = Stopwatch()..start();
      final jump = await ask(origin, range: 'bytes=$to-');
      expect(jump.response.statusCode, 206);
      // Once more after a tenth of a second: all else would have taken 0.9 s.
      expect(watch.elapsed, lessThan(const Duration(milliseconds: 600)));
      film = read(jump);
      await until(() => film.got.isNotEmpty);
    }
    final had = sound.got.length;
    await until(() => sound.got.length > had);
    expect(reads.takesOne(origin.uri('/')), isFalse);
    expect(heard, isEmpty);
  });

  test('one part too many of a stream gets in as soon as another one is '
      'through, and the server goes on getting several at once', () async {
    start(
      rules: const RefusalRules(again: _again, patience: Duration(seconds: 5)),
    );
    // A second for each.
    final origin = await serve(length: 40000, each: 40000, most: 3);
    Future<int> part(int number) async {
      final answer = await ask(origin, path: '/$number.ts', range: null);
      await read(answer).end;
      return answer.response.statusCode;
    }

    final watch = Stopwatch()..start();
    var next = 0;
    // As players read it: the next one as soon as one is there.
    Future<List<int>> line() async => [
      for (var i = 0; i < 2; i++) await part(next++),
    ];
    final parts = await Future.wait([for (var i = 0; i < 4; i++) line()]);
    expect(parts.expand((line) => line), everyElement(200));
    expect(origin.mostUnderWay, 3);
    expect(reads.takesOne(origin.uri('/')), isFalse);
    // One after another they would take eight seconds.
    expect(watch.elapsed, lessThan(const Duration(seconds: 7)));
    expect(heard, isEmpty);
  });

  test('parts that wait for one connection go one after the other', () async {
    // The first is through by then, on a busy computer too.
    const again = Duration(seconds: 1);
    start(
      rules: const RefusalRules(
        again: [again, again],
        patience: Duration(seconds: 5),
      ),
    );
    final origin = await serve(length: 20000, most: 1);
    final parts = await Future.wait([
      for (var i = 0; i < 3; i++)
        ask(origin, path: '/$i.ts', range: null).then(
          (answer) async =>
              (answer.response.statusCode, await read(answer).end),
        ),
    ]);
    expect(parts, everyElement((200, 'whole')));
    // Two at first. Together they would be refused again.
    expect(origin.refused, 2);
  });

  test('a server that has broken the film off itself, and then has nothing for '
      'a moment, is not one that takes one at a time', () async {
    start(
      rules: const RefusalRules(
        again: _again,
        oneFor: Duration(milliseconds: 50),
      ),
    );
    var isShut = false;
    final origin = await serve(
      instead: (request, origin) async {
        if (isShut) {
          isShut = false;
          request.answer(['HTTP/1.1 503 No', 'Content-Length: 0']);
          return true;
        }
        await origin.send(request, bytes: 50000);
        request.hangUp();
        return true;
      },
    );
    for (var i = 0; i < 3; i++) {
      expect(await read(await ask(origin)).end, 'broke off');
      isShut = true;
    }
    expect(heard, isEmpty);
  });

  test('a third request that is refused beside two says nothing of whether the '
      'server takes one', () async {
    start(
      rules: const RefusalRules(
        again: _again,
        lingers: Duration(milliseconds: 600),
        oneFor: Duration(milliseconds: 50),
      ),
    );
    var isShut = false;
    final origin = await serve(
      instead: (request, _) {
        if (!isShut) return false;
        isShut = false;
        request.answer(['HTTP/1.1 429 Too Many Requests', 'Content-Length: 0']);
        return true;
      },
    );
    for (var i = 0; i < 3; i++) {
      final first = read(await ask(origin));
      final second = read(await ask(origin, range: 'bytes=10000000-'));
      await until(() => first.got.isNotEmpty && second.got.isNotEmpty);
      // The player has closed the first, and the server may not know yet.
      await first.leave();
      isShut = true;
      final third = await ask(origin, range: 'bytes=20000000-');
      expect(third.response.statusCode, 206);
      await read(third).leave();
      // What was cut counts no more.
      await Future<void>.delayed(const Duration(milliseconds: 700));
    }
    expect(heard, isEmpty);
  });

  test('a jump ends the one before it that still waits', () async {
    start(
      rules: const RefusalRules(
        again: [Duration(milliseconds: 400), Duration(milliseconds: 400)],
      ),
    );
    final origin = await serve(most: 1);
    final film = read(await ask(origin));
    await until(() => film.got.isNotEmpty);
    final first = ask(origin, range: 'bytes=10000000-');
    unawaited(expectLater(first, throwsA(isA<HttpException>())));
    await until(() => origin.refused == 1);
    await until(() => origin.underWay == 0);
    final second = read(await ask(origin, range: 'bytes=20000000-'));
    await until(() => second.got.isNotEmpty);
    // The first one would have gone out again by then.
    await Future<void>.delayed(const Duration(milliseconds: 600));
    expect(origin.asked.where((part) => part.$1 == 10000000), hasLength(1));
    unawaited(second.leave());
  });

  test('a server that hangs up before the connection is safe refuses too: it '
      'is asked again', () async {
    final server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(server.close);
    final all = <Socket>[];
    addTearDown(() {
      for (final socket in all) {
        socket.destroy();
      }
    });
    server.listen((socket) {
      socket.done.ignore();
      all.add(socket);
      if (all.length > 1) return socket.destroy();
      socket
        ..listen(null, onError: (_) {})
        ..write(
          'HTTP/1.1 206 Partial Content\r\n'
          'Content-Length: $_long\r\n'
          'Content-Range: bytes 0-${_long - 1}/$_long\r\n\r\n'
          'film',
        );
    });
    Future<UpstreamAnswer> from(String scheme) async {
      final sent = await reads.send(
        SourceRequest(
          uri: Uri.parse('$scheme://127.0.0.1:${server.port}/film.mp4'),
          headersFor: (_) => [('Range', 'bytes=0-')],
          onSetCookie: (_, _) {},
          patience: const Duration(seconds: 5),
        ),
        stream: 'one',
        source: AskedSource.untried(),
      );
      return sent.answer;
    }

    final film = read(await from('http'));
    await until(() => film.got.isNotEmpty);
    final before = all.length;
    await expectLater(from('https'), throwsA(isA<IOException>()));
    // Each of the three may go out twice: a kept connection may be closed.
    expect(all.length - before, greaterThanOrEqualTo(3));
  });

  group('a connection that says nothing after a rest', () {
    for (final (what, rest, canGoOn, ends) in [
      ('of a minute is broken off', trustedRest, true, true),
      ('of less than that is left', const Duration(seconds: 59), true, false),
      ('is left where the player could not go on', trustedRest, false, false),
    ]) {
      test(what, () async {
        start(rules: const RefusalRules(silence: Duration(milliseconds: 100)));
        var now = DateTime(2026);
        await withClock(Clock(() => now), () async {
          final origin = await serve(
            instead: (request, _) {
              if (canGoOn) return false;
              request.send('HTTP/1.1 200 OK\r\nContent-Length: 99\r\n\r\nfilm');
              return true;
            },
          );
          var got = 0;
          var isOver = false;
          final answer = await ask(origin, range: canGoOn ? 'bytes=0-' : null);
          final reading = answer.body.listen(
            (bytes) => got += bytes.length,
            onError: (Object _) => isOver = true,
          );
          await until(() => got > 0);
          reading.pause();
          origin.each = 0;
          now = now.add(rest);
          reading.resume();
          if (ends) {
            await until(() => isOver);
          } else {
            await Future<void>.delayed(const Duration(milliseconds: 400));
            expect(isOver, isFalse);
          }
          await reading.cancel();
        });
      });
    }
  });

  test(
    'ten quick jumps all get through, and none waits for its turn',
    () async {
      final origin = await serve(most: 1);
      knows(origin, ServerHabit.oneAtATime);
      final watch = Stopwatch()..start();
      for (var i = 0; i < 10; i++) {
        // Forwards, and then back.
        final to = i < 5 ? 5000000 * (i + 1) : 24000000 - 1000000 * i;
        final answer = await ask(origin, range: 'bytes=$to-');
        expect(answer.response.statusCode, 206);
        final reading = read(answer);
        await until(() => reading.got.isNotEmpty);
      }
      expect(origin.mostUnderWay, 1);
      // Ten turns would be 1.5 s, on top of the rests.
      final rests = _again.first * origin.refused;
      expect(watch.elapsed - rests, lessThan(const Duration(seconds: 1)));
    },
  );

  test('two readers of one address have the connection in turn, and none is '
      'refused', () async {
    final origin = await serve(most: 1);
    knows(origin, ServerHabit.oneAtATime);
    final had = [0, 0];
    var isOver = false;
    // Each goes on where its connection has ended, as engines do.
    Future<void> reader(int which, int from) async {
      while (!isOver) {
        try {
          final range = 'bytes=${from + had[which]}-';
          final answer = await ask(origin, range: range);
          expect(answer.response.statusCode, 206);
          final reading = read(answer);
          await reading.end;
          had[which] += reading.got.length;
        } on TestFailure {
          rethrow;
        } on Object {
          // The other one came before the answer to this.
        }
      }
    }

    final both = [reader(0, 0), reader(1, 20000000)];
    await Future<void>.delayed(const Duration(seconds: 2));
    isOver = true;
    reads.clear();
    await Future.wait(both);
    expect(origin.mostUnderWay, 1);
    // Without turns they would have asked hundreds of times.
    expect(origin.asked.length, lessThan(30));
    expect(had, everyElement(greaterThan(50000)));
  });

  test(
    'two that wait for the same connection go one after the other',
    () async {
      final origin = await serve(length: 40000, most: 1);
      knows(origin, ServerHabit.oneAtATime);
      final parts = await Future.wait([
        for (var i = 0; i < 4; i++)
          ask(origin, path: '/$i.ts', range: null).then(
            (answer) async =>
                (answer.response.statusCode, await read(answer).end),
          ),
      ]);
      expect(parts, everyElement((200, 'whole')));
      expect(origin.refused, 0);
    },
  );

  test('redirects in a circle are followed once', () async {
    final origin = await serve(
      instead: (request, origin) {
        if (!request.target.contains('round')) return false;
        request.answer([
          'HTTP/1.1 302 Found',
          'Location: /round.mp4',
          'Content-Length: 0',
        ]);
        return true;
      },
    );
    final film = read(await ask(origin));
    await until(() => film.got.isNotEmpty);
    origin.asked.clear();
    await expectLater(
      ask(origin, path: '/round.mp4', stream: 'two'),
      throwsA(isA<UselessAnswer>()),
    );
    // The request itself and five redirects.
    expect(origin.asked, hasLength(6));
  });

  group('a server that hangs up on a request without an end', () {
    Future<FilmOrigin> hangsUp({int length = 30007}) => serve(
      length: length,
      each: null,
      instead: (request, _) {
        if (!RegExp(r'bytes=\d+-$').hasMatch(request.named('range').join())) {
          return false;
        }
        request.hangUp();
        return true;
      },
    );

    test('hears where the film ends, and the player hears what it asked '
        'for', () async {
      final origin = await hangsUp();
      final answer = await ask(origin, range: 'bytes=700-');
      expect(answer.response.statusCode, 206);
      expect(
        answer.response.headers.value('content-range'),
        'bytes 700-30006/30007',
      );
      final film = read(answer);
      expect(await film.end, 'whole');
      expect(film.got, filmBytes(700, 30007));
      // From then on it isn't asked the other way.
      origin.asked.clear();
      final next = read(await ask(origin, range: 'bytes=20000-'));
      expect(await next.end, 'whole');
      expect(origin.asked, [(20000, 30006)]);
      expect(heard, [(serverOf(origin), ServerHabit.wantsEnds, true)]);
    });

    test('and is known for it is not asked the other way at all', () async {
      final origin = await hangsUp();
      knows(origin, ServerHabit.wantsEnds);
      expect(await read(await ask(origin)).end, 'whole');
      expect(origin.asked, [(0, 0), (0, 30006)]);
    });

    test('hears of the end for a part of a stream too', () async {
      final origin = await hangsUp();
      expect(await read(await ask(origin, path: '/1.ts')).end, 'whole');
      expect(heard, [(serverOf(origin), ServerHabit.wantsEnds, true)]);
      origin.asked.clear();
      // The next one is another file.
      expect(await read(await ask(origin, path: '/2.ts')).end, 'whole');
      expect(origin.asked, [(0, 0), (0, 30006)]);
    });

    test('and does so no more gets such requests again', () async {
      final origin = await serve(
        length: 30007,
        each: null,
        instead: (request, _) {
          // It says nowhere how long the film is.
          final last = RegExp(r'bytes=(\d+)-\1$');
          if (!last.hasMatch(request.named('range').join())) return false;
          request.answer(['HTTP/1.1 416 No', 'Content-Length: 0']);
          return true;
        },
      );
      knows(origin, ServerHabit.wantsEnds);
      expect(await read(await ask(origin)).end, 'whole');
      expect(heard, [(serverOf(origin), ServerHabit.wantsEnds, false)]);
      origin.asked.clear();
      expect(await read(await ask(origin)).end, 'whole');
      expect(origin.asked, [(0, null)]);
    });

    test('and on all others too gets few of them beside a film', () async {
      final origin = await serve(
        instead: (request, _) {
          if (!request.target.contains('dead')) return false;
          request.hangUp();
          return true;
        },
      );
      final film = read(await ask(origin));
      await until(() => film.got.isNotEmpty);
      origin.asked.clear();
      await expectLater(
        ask(origin, path: '/dead.mp4', stream: 'two'),
        throwsA(isA<HttpException>()),
      );
      // It is asked three times. Each of them goes out twice: a kept connection
      // may have been closed.
      expect(origin.asked.length, lessThanOrEqualTo(6));
    });

    test('beside a film only is another one: that may be about their '
        'number', () async {
      final origin = await serve(
        instead: (request, origin) {
          if (origin.underWay == 0) return false;
          // One with an end it would send.
          if (FilmOrigin.partOf(request)?.$2 != null) return false;
          request.hangUp();
          return true;
        },
      );
      final film = read(await ask(origin));
      await until(() => film.got.isNotEmpty);
      final jump = await ask(origin, range: 'bytes=20000000-');
      expect(jump.response.statusCode, 206);
      unawaited(read(jump).leave());
      expect(heard, isEmpty);
    });

    test('and says nothing of the film is as it was', () async {
      final origin = await serve(
        instead: (request, _) {
          request.hangUp();
          return true;
        },
      );
      await expectLater(ask(origin), throwsA(isA<HttpException>()));
      // Each of the two twice: a kept connection may have been closed.
      expect(origin.asked, hasLength(4));
    });

    test('and has another film there by now is asked for that one', () async {
      var length = 30007;
      final origin = await FilmOrigin.start(
        length: 30007,
        instead: (request, _) {
          final range = request.named('range').join();
          final part = RegExp(r'bytes=(\d+)-(\d+)$').firstMatch(range);
          if (part == null) {
            request.hangUp();
          } else if (int.parse(part[2]!) >= length) {
            request.answer([
              'HTTP/1.1 416 Range Not Satisfiable',
              'Content-Length: 0',
            ]);
          } else {
            final from = int.parse(part[1]!), last = int.parse(part[2]!);
            request
              ..send(
                'HTTP/1.1 206 Partial Content\r\n'
                'Content-Range: bytes $from-$last/$length\r\n'
                'Content-Length: ${last + 1 - from}\r\n\r\n',
              )
              ..send(filmBytes(from, last + 1));
          }
          return true;
        },
      );
      addTearDown(origin.close);
      expect(await read(await ask(origin)).end, 'whole');
      length = 20000;
      final again = await ask(origin);
      expect(
        again.response.headers.value('content-range'),
        'bytes 0-19999/20000',
      );
      unawaited(again.body.drain<void>());
    });
  });

  group('a server that refuses the form of a request', () {
    const length = 30007;

    /// One of which both names are [tried].
    AskedSource source({NamesTried tried = NamesTried.both}) {
      final agents = OtherAgents()
        ..opens('film', 'films.test', (habit: null, tried: tried));
      return agents.sourceOf('film');
    }

    /// What [origin] was asked for, without the second try of a request whose
    /// kept connection may have been closed.
    List<(int, int?)> asked(FilmOrigin origin) => [
      for (final (index, part) in origin.asked.indexed)
        if (index == 0 || part != origin.asked[index - 1]) part,
    ];

    /// Refuses with [status] what [isWanted] doesn't let in, or hangs up without
    /// one.
    Future<FilmOrigin> refuses(
      bool Function(int from, int? last) isWanted, {
      int? status = 403,
      bool alsoWithout = false,
      int? each,
    }) => serve(
      length: length,
      each: each,
      instead: (request, _) {
        final part = FilmOrigin.partOf(request);
        final isLetIn = part == null
            ? !alsoWithout
            : isWanted(part.$1, part.$2);
        if (isLetIn) return false;
        status == null
            ? request.hangUp()
            : request.answer([
                'HTTP/1.1 $status No',
                'Content-Length: 6',
              ], 'my own');
        return true;
      },
    );

    bool hasEnd(int from, int? last) => last != null;
    bool Function(int from, int? last) isShort(int most) =>
        (from, last) => last != null && last + 1 - from <= most;

    test(
      'hears of the last byte then, for any number that may mean it',
      () async {
        for (final status in [400, 416, 403]) {
          start();
          final origin = await refuses(hasEnd, status: status);
          final film = source();
          final habit = (serverOf(origin), ServerHabit.wantsEnds, true);
          final jump = await hear(origin, range: 'bytes=700-', source: film);
          expect(jump.answer.response.statusCode, 206, reason: '$status');
          final got = read(jump.answer);
          expect(await got.end, 'whole');
          expect(got.got, filmBytes(700, length));
          expect(asked(origin), [(700, null), (700, 700), (700, 30006)]);

          // Any refusal may pass by itself, so once is no proof.
          expect(heard, isEmpty, reason: '$status');
          for (final isKnown in [false, true]) {
            origin.asked.clear();
            final next = await ask(origin, range: 'bytes=900-', source: film);
            expect(await read(next).end, 'whole');
            expect(asked(origin), [if (!isKnown) (900, null), (900, 30006)]);
            expect(heard, [habit], reason: '$status');
          }
        }
      },
    );

    test('one that passes is no habit', () async {
      var refusals = 1;
      final origin = await serve(
        length: length,
        each: null,
        instead: (request, _) {
          if (FilmOrigin.partOf(request)?.$2 != null || refusals == 0) {
            return false;
          }
          refusals--;
          request.answer(['HTTP/1.1 400 No', 'Content-Length: 0']);
          return true;
        },
      );
      final film = source();
      for (final asks in [
        [(0, null), (0, 0), (0, 30006)],
        [(0, null)],
      ]) {
        origin.asked.clear();
        expect(await read(await ask(origin, source: film)).end, 'whole');
        expect(asked(origin), asks);
      }
      // Nor with another one after that.
      refusals = 1;
      expect(await read(await ask(origin, source: film)).end, 'whole');
      expect(heard, isEmpty);
    });

    test('a part of a stream is asked for as it is, whatever is known of its '
        'server', () async {
      for (final status in [400, 403, 416]) {
        start();
        final origin = await refuses(isShort(4000), status: status);
        final film = source();
        for (var i = 0; i < 2; i++) {
          expect(await read(await ask(origin, source: film)).end, 'whole');
        }
        expect(reads.wantsParts(origin.uri('/')), isTrue);
        origin.asked.clear();
        final part = await ask(origin, path: '/1.ts', source: film);
        expect(part.response.statusCode, status);
        expect(origin.asked, [(0, null)]);
      }
    });

    test('one that is known to want an end too gets short parts where it '
        'refuses much', () async {
      for (final status in [400, 403, 416, null]) {
        start();
        final origin = await refuses(isShort(4000), status: status);
        knows(origin, ServerHabit.wantsEnds, ServerHabit.wantsParts);
        final film = source();
        expect(await read(await ask(origin, source: film)).end, 'whole');
        expect(asked(origin).take(2), [(0, 0), (0, 30006)], reason: '$status');
        origin.asked.clear();
        expect(await read(await ask(origin, source: film)).end, 'whole');
        expect(asked(origin).first, (0, 3999), reason: '$status');
      }
    });

    test('a part of a stream hears of the end also from one that wants short '
        'parts of a film', () async {
      final origin = await refuses(hasEnd, status: null);
      knows(origin, ServerHabit.wantsParts);
      expect(await read(await ask(origin, path: '/1.ts')).end, 'whole');
      expect(asked(origin), [(0, null), (0, 0), (0, 30006)]);
    });

    test('one that is busy just then says nothing of its form', () async {
      for (final isKnown in [true, false]) {
        start();
        var isBusy = true;
        final origin = await serve(
          length: length,
          each: null,
          instead: (request, _) {
            final hasEnd = FilmOrigin.partOf(request)?.$2 != null;
            if (hasEnd && !isBusy) return false;
            request.answer([
              'HTTP/1.1 ${hasEnd ? 503 : 400} No',
              'Content-Length: 0',
            ]);
            return true;
          },
        );
        if (isKnown) knows(origin, ServerHabit.wantsEnds);
        final film = source();
        expect((await ask(origin, source: film)).response.statusCode, 400);
        isBusy = false;
        final answer = await ask(origin, source: film);
        expect(answer.response.statusCode, 206, reason: '$isKnown');
        expect(await read(answer).end, 'whole');
      }
    });

    test('that one wants short parts is seen anew each time the app runs, and '
        'taken back', () async {
      for (final wants in [true, false]) {
        start();
        final origin = await refuses(
          wants ? isShort(4000) : (_, _) => true,
          status: 400,
        );
        knows(origin, ServerHabit.wantsParts);
        for (final asks in [(0, null), (0, wants ? 3999 : null)]) {
          origin.asked.clear();
          expect(await read(await ask(origin)).end, 'whole');
          expect(origin.asked.first, asks);
        }
        final habit = (serverOf(origin), ServerHabit.wantsParts, false);
        expect(heard, [if (!wants) habit]);
      }
    });

    test(
      'each part is asked for where the first one came from, and at the link '
      'again once that is over',
      () async {
        var links = 0;
        String? over;
        final own = <String>{};
        final store = await serve(
          length: length,
          each: null,
          instead: (request, _) {
            own.addAll([
              ...request.named('authorization'),
              ...request.named('host'),
            ]);
            final (from, last) = FilmOrigin.partOf(request)!;
            if (from == 4000) over = request.target;
            final status = last == null || last + 1 - from > 4000
                ? 400
                : from >= 8000 && request.target == over
                ? 403
                : null;
            if (status == null) return false;
            request.answer(['HTTP/1.1 $status No', 'Content-Length: 0']);
            return true;
          },
        );
        final origin = await serve(
          instead: (request, _) {
            request.answer([
              'HTTP/1.1 302 Found',
              'Location: ${store.uri('/film.mp4?for=${++links}')}',
              'Content-Length: 0',
            ]);
            return true;
          },
        );
        final film = read(
          await ask(
            origin,
            source: source(),
            headers: const {'Authorization': 'mine', 'Host': 'films.test'},
          ),
        );
        expect(await film.end, 'whole');
        expect(film.got, filmBytes(0, length));
        // Four up to the first part, and one more once that link was over.
        expect(origin.asked, [
          (0, null),
          (0, 0),
          (0, 30006),
          (0, 8999),
          (0, 3999),
          (8000, 11999),
        ]);
        // Its own name, and no key of the source's.
        expect(own, {'host: ${store.uri('/').authority}'});
      },
    );

    test('a try that had no time for its answer says nothing of it', () async {
      var isSlow = true;
      final origin = await serve(
        length: length,
        each: null,
        instead: (request, _) async {
          if (FilmOrigin.partOf(request)?.$2 == null) {
            request.answer(['HTTP/1.1 400 No', 'Content-Length: 0']);
            return true;
          }
          if (isSlow) await request.gone;
          return isSlow;
        },
      );
      final film = source();
      expect((await ask(origin, source: film)).response.statusCode, 400);
      expect(film.mayChangeForm, isTrue);
      isSlow = false;
      expect(await read(await ask(origin, source: film)).end, 'whole');
    });

    test('a second request waits for what the first one finds out', () async {
      for (final isDead in [true, false]) {
        start();
        final origin = await refuses(
          isDead ? (_, _) => false : hasEnd,
          status: 400,
        );
        final film = source();
        final answers = await Future.wait([
          ask(origin, source: film),
          ask(origin, range: 'bytes=700-', stream: 'two', source: film),
        ]);
        expect(
          answers.map((it) => it.response.statusCode),
          everyElement(isDead ? 400 : 206),
        );
        await Future.wait(answers.map((it) => read(it).end));
        expect(origin.asked.where((it) => it.$1 == it.$2), hasLength(1));
      }
    });

    test('the player that has asked for the file gets the file', () async {
      for (final isWanted in [hasEnd, isShort(4000)]) {
        start();
        final origin = await refuses(isWanted, status: 400, alsoWithout: true);
        final (:answer, :head) = await hear(
          origin,
          range: null,
          source: source(),
        );
        expect(head, (status: 200, length: length, range: null));
        final film = read(answer);
        expect(await film.end, 'whole');
        expect(film.got, filmBytes(0, length));
      }
    });

    test('and sends short parts alone is asked for one after the '
        'other', () async {
      for (final status in [403, 400, 416, null]) {
        start();
        final origin = await refuses(isShort(4000), status: status);
        final film = source();
        final (:answer, :head) = await hear(
          origin,
          range: 'bytes=100-',
          source: film,
        );
        expect(head, (
          status: 206,
          length: 29907,
          range: 'bytes 100-30006/30007',
        ), reason: '$status');
        final got = read(answer);
        expect(await got.end, 'whole');
        expect(got.got, filmBytes(100, length));
        expect(origin.mostUnderWay, 1);

        // From the second time on it is asked so at once.
        unawaited(
          read(await ask(origin, range: 'bytes=300-', source: film)).leave(),
        );
        expect(heard.last, (serverOf(origin), ServerHabit.wantsParts, true));
        expect(reads.wantsParts(origin.uri('/')), isTrue);
        await until(() => origin.underWay == 0);
        origin.asked.clear();
        final next = read(await ask(origin, range: 'bytes=22000-'));
        expect(await next.end, 'whole');
        expect(asked(origin), [
          (22000, 25999),
          (26000, 29999),
          (30000, 30006),
        ], reason: '$status');
      }
    });

    test('a long part with an end comes in short ones too, and no byte '
        'more', () async {
      final origin = await refuses(isShort(4000), status: 400);
      final (:answer, :head) = await hear(
        origin,
        range: 'bytes=0-19999',
        source: source(),
      );
      expect(head, (status: 206, length: 20000, range: 'bytes 0-19999/30007'));
      final film = read(answer);
      expect(await film.end, 'whole');
      expect(film.got, filmBytes(0, 20000));
      expect(origin.asked.last, (16000, 19999));
    });

    test('and sends less than was asked for is asked for the rest', () async {
      final origin = await serve(
        length: length,
        each: null,
        instead: (request, _) {
          final (from, last) = FilmOrigin.partOf(request)!;
          if (last == null) {
            request.answer(['HTTP/1.1 400 No', 'Content-Length: 0']);
          } else {
            final end = last - from >= 5000 ? from + 4999 : last;
            request
              ..send(
                'HTTP/1.1 206 Partial Content\r\n'
                'Content-Range: bytes $from-$end/$length\r\n'
                'Content-Length: ${end + 1 - from}\r\n\r\n',
              )
              ..send(filmBytes(from, end + 1));
          }
          return true;
        },
      );
      final film = read(await ask(origin, range: 'bytes=5-', source: source()));
      expect(await film.end, 'whole');
      expect(film.got, filmBytes(5, length));
    });

    test('and ends a part at a place of its own is asked for as much as '
        'before', () async {
      final origin = await serve(
        length: length,
        each: null,
        instead: (request, _) {
          final (from, last) = FilmOrigin.partOf(request)!;
          if (last == null || last + 1 - from > 4000) {
            request.answer(['HTTP/1.1 400 No', 'Content-Length: 0']);
            return true;
          }
          final end = min(last, (from ~/ 4000 + 1) * 4000 - 1);
          request
            ..send(
              'HTTP/1.1 206 Partial Content\r\n'
              'Content-Range: bytes $from-$end/$length\r\n'
              'Content-Length: ${end + 1 - from}\r\n\r\n',
            )
            ..send(filmBytes(from, end + 1));
          return true;
        },
      );
      final film = read(
        await ask(origin, range: 'bytes=19900-', source: source()),
      );
      expect(await film.end, 'whole');
      expect(film.got, filmBytes(19900, length));
      expect(asked(origin).skip(4), [
        (19900, 23899),
        (20000, 23999),
        (24000, 27999),
        (28000, 30006),
      ]);
    });

    test('and sends another part than the next, or one of another file, breaks '
        'off there', () async {
      for (final (said, all) in [(0, length), (null, length + 1)]) {
        start();
        final origin = await serve(
          length: length,
          each: null,
          instead: (request, _) {
            final (from, last) = FilmOrigin.partOf(request)!;
            if (last == null || last - from >= 4000) {
              request.answer(['HTTP/1.1 400 No', 'Content-Length: 0']);
              return true;
            }
            final isLater = from >= 8000;
            final begins = isLater ? said ?? from : from;
            request
              ..send(
                'HTTP/1.1 206 Partial Content\r\n'
                'Content-Range: bytes $begins-${begins + last - from}/'
                '${isLater ? all : length}\r\n'
                'Content-Length: ${last + 1 - from}\r\n\r\n',
              )
              ..send(filmBytes(begins, begins + last + 1 - from));
            return true;
          },
        );
        final film = read(
          await ask(origin, range: 'bytes=0-', source: source()),
        );
        expect(await film.end, isNot('whole'), reason: '$said of $all');
        expect(film.got, filmBytes(0, 8000), reason: '$said of $all');
      }
    });

    test('a dead link costs one request more, once, and is heard with its own '
        'words', () async {
      final origin = await refuses((_, _) => false);
      final film = source();
      for (final again in [false, true]) {
        origin.asked.clear();
        final answer = await ask(origin, source: film);
        expect(answer.response.statusCode, 403);
        expect(await read(answer).end, 'whole');
        expect(origin.asked, [(0, null), if (!again) (0, 0)]);
      }
      // Nor for what nobody plays.
      origin.asked.clear();
      expect((await ask(origin)).response.statusCode, 403);
      expect(origin.asked, [(0, null)]);
      expect(heard, isEmpty);
    });

    test('so does one on a server that is known for its form', () async {
      final origin = await refuses((_, _) => false, status: 400);
      knows(origin, ServerHabit.wantsEnds, ServerHabit.wantsParts);
      final film = source();
      for (final again in [false, true]) {
        origin.asked.clear();
        final answer = await ask(origin, source: film);
        expect(answer.response.statusCode, 400);
        expect(asked(origin), [
          if (!again) ...[(0, 0), (0, null), (0, 0)] else (0, null),
        ]);
      }
    });

    test('a 403 is of the name as long as that may be, and of what is no part '
        'of a film', () async {
      final origin = await refuses(hasEnd, alsoWithout: true);
      final unnamed = source(tried: NamesTried.none);
      for (final (film, range, asks) in [
        (unnamed, 'bytes=0-', [(0, null)]),
        (source(), null, <(int, int?)>[]),
      ]) {
        origin.asked.clear();
        final answer = await ask(origin, range: range, source: film);
        expect(answer.response.statusCode, 403);
        expect(origin.asked, asks);
      }
      unnamed.shows();
      final film = await ask(origin, source: unnamed);
      expect(film.response.statusCode, 206);
      expect(await read(film).end, 'whole');
    });

    test('a refusal that says something else is one', () async {
      for (final status in [401, 404, 410, 429, 500, 503]) {
        start();
        final origin = await refuses(hasEnd, status: status);
        final answer = await ask(origin, source: source());
        expect(answer.response.statusCode, status);
        expect(origin.asked, [(0, null)], reason: '$status');
      }
    });

    test('and takes one connection has it free for that', () async {
      var isBusy = false;
      final origin = await serve(
        length: length,
        each: null,
        instead: (request, origin) async {
          if (isBusy) {
            request.answer(['HTTP/1.1 429 No', 'Content-Length: 0']);
            return true;
          }
          if (FilmOrigin.partOf(request)?.$2 != null) return false;
          isBusy = true;
          request.send('HTTP/1.1 403 No\r\nContent-Length: 6\r\n\r\nmy ');
          await Future<void>.delayed(const Duration(milliseconds: 60));
          isBusy = false;
          request.send('own');
          return true;
        },
      );
      final film = read(await ask(origin, source: source()));
      expect(await film.end, 'whole');
      expect(film.got, filmBytes(0, length));
    });

    test('a player that leaves while the next part is awaited ends that '
        'too', () async {
      var isAsked = false, isGone = false;
      final origin = await serve(
        length: length,
        each: null,
        instead: (request, _) async {
          final (from, last) = FilmOrigin.partOf(request)!;
          if (last == null || last + 1 - from > 4000) {
            request.answer(['HTTP/1.1 400 No', 'Content-Length: 0']);
            return true;
          }
          if (from != 4000) return false;
          isAsked = true;
          await request.gone;
          return isGone = true;
        },
      );
      final film = read(await ask(origin, source: source()));
      await until(() => isAsked);
      await film.leave();
      await until(() => isGone);
      expect(film.got, filmBytes(0, 4000));
    });

    test('or while one is silent', () async {
      var isGone = false;
      final origin = await serve(
        length: length,
        each: null,
        instead: (request, _) async {
          final (from, last) = FilmOrigin.partOf(request)!;
          if (last == null || last + 1 - from > 4000) {
            request.answer(['HTTP/1.1 400 No', 'Content-Length: 0']);
            return true;
          }
          if (from != 4000) return false;
          request
            ..send(
              'HTTP/1.1 206 Partial Content\r\n'
              'Content-Range: bytes 4000-7999/$length\r\n'
              'Content-Length: 4000\r\n\r\n',
            )
            ..send(filmBytes(4000, 4100));
          await request.gone;
          return isGone = true;
        },
      );
      final film = read(await ask(origin, source: source()));
      await until(() => film.got.length == 4100);
      await film.leave();
      await until(() => isGone);
    });

    test('a part that breaks off, or is shorter than it says, ends the film '
        'there, without a hole', () async {
      for (final hangsUp in [true, false]) {
        start();
        final origin = await serve(
          length: length,
          each: null,
          instead: (request, _) async {
            final (from, last) = FilmOrigin.partOf(request)!;
            if (last == null || last + 1 - from > 4000) {
              request.answer(['HTTP/1.1 400 No', 'Content-Length: 0']);
              return true;
            }
            if (from != 4000) return false;
            request
              ..send(
                'HTTP/1.1 206 Partial Content\r\n'
                'Content-Range: bytes 4000-7999/$length\r\n'
                'Content-Length: ${hangsUp ? 4000 : 100}\r\n\r\n',
              )
              ..send(filmBytes(4000, 4100));
            if (!hangsUp) return true;
            await Future<void>.delayed(const Duration(milliseconds: 30));
            request.hangUp();
            return true;
          },
        );
        final film = read(await ask(origin, source: source()));
        expect(await film.end, 'broke off', reason: '$hangsUp');
        expect(film.got, filmBytes(0, 4100), reason: '$hangsUp');
      }
    });

    test('nobody asks on for a player that has left', () async {
      final origin = await refuses(isShort(4000), status: 400, each: 20000);
      final film = read(await ask(origin, source: source()));
      await until(() => film.got.isNotEmpty);
      await film.leave();
      await until(() => origin.underWay == 0);
      final count = origin.asked.length;
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(origin.asked.length, count);
      expect(origin.asked.last.$1, lessThan(8000));
    });
  });

  test('with nothing refused, as many go out as the player wants', () async {
    final origin = await serve();
    final films = [
      for (var i = 0; i < 5; i++)
        read(await ask(origin, range: 'bytes=${i * 1000000}-')),
    ];
    await until(() => films.every((film) => film.got.isNotEmpty));
    expect(origin.underWay, 5);
    expect(origin.asked, hasLength(5));
    for (final film in films) {
      await film.leave();
    }
    await until(() => origin.underWay == 0);
  });
}
