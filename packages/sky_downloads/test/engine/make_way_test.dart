// Downloads that make way for a film that is being watched: who leaves its line,
// what that costs, and how they come back.
import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:sky_downloads/sky_downloads.dart';
import 'package:sky_downloads/testing.dart';
import 'package:test/test.dart';

import '../support/engine_stage.dart';
import '../support/examples.dart' show journalPath;
import '../support/film_bench.dart';

/// [quickLimits], with some of them changed.
EngineLimits _limits(Map<String, Duration> changes) => EngineLimits.fromPlain({
  ...quickLimits.toPlain(),
  for (final MapEntry(key: name, value: time) in changes.entries)
    name: time.inMicroseconds,
});

void main() {
  late EngineStage stage;
  setUp(() async => stage = await EngineStage.open());
  tearDown(() => stage.close());

  Future<void> aWhile([int milliseconds = 100]) =>
      Future.delayed(Duration(milliseconds: milliseconds));

  /// Waits until [isSo], ten seconds at most: what is expected then says what is
  /// wrong. A busy computer takes its time over a line that is cut.
  Future<void> soon(bool Function() isSo) async {
    final since = Stopwatch()..start();
    while (!isSo() && since.elapsed < const Duration(seconds: 10)) {
      await aWhile(5);
    }
  }

  /// How many lines are open.
  int open() =>
      stage.server.requests.where((request) => !request.isOver).length;

  /// How many bytes of all have been sent at [path].
  int sentAt(String path) => stage.server
      .requestsAt(path)
      .fold(0, (sum, request) => sum + request.sent);

  Journal journalOf(CaseFilm film) => (Journal.read(
    stage.disk.contentOf(journalPath(film.id)),
  ) as FileFound<Journal>).value;

  /// Orders [films], each with the gate that lets it arrive, and waits until
  /// some of each has come.
  Future<(PlayedExecutor, List<Valve>, List<bool>)> arriving(
    List<CaseFilm> films, {
    ExecutorSettings? settings,
    int lets = 10,
    bool ranges = true,
  }) async {
    final gates = <Valve>[];
    for (final film in films) {
      final gate = Valve()..let(lets);
      gates.add(gate);
      stage.server.at(film.path, [
        SendFilm(film.film, stretch: 4000, valve: gate.next, ranges: ranges),
      ]);
    }
    final played = await PlayedExecutor.on(stage, settings: settings);
    final madeWay = <bool>[];
    played.executor.madeWay.listen(madeWay.add);
    for (final film in films) {
      await played.executor.add(film.order);
    }
    for (final (k, film) in films.indexed) {
      await played.until<StateRunning>(film.id);
      await played.waitUntil(() => gates[k].waiting > 0, 'it waits');
    }
    return (played, gates, madeWay);
  }

  test('a film with several lines leaves all of them, and loads nothing twice '
      'but what it compares', () async {
    final film = CaseFilm(stage, 1, size: 600000);
    final (played, [gate], _) = await arriving(
      [film],
      settings: caseSettings(connections: 4),
      lets: 60,
    );
    // The first line alone has settled the film, and was left for the four.
    await played.waitUntil(() => gate.waiting == 5, 'all four lines wait');
    gate.let(5);
    await played.waitUntil(() => gate.waiting >= 4, 'each has a piece');
    await aWhile(20);
    played.executor.makeWay(wanted: true);
    await played.until<StateQueued>(film.id);
    gate.let(8);
    await played.waitUntil(() => open() == 0, 'no line is open');
    await aWhile(300);
    expect(open(), 0);
    final asked = film.asked;

    played.executor.makeWay(wanted: false);
    gate.open();
    await film.requireWhole(await played.until<StateDone>(film.id));
    expect(film.asked, greaterThan(asked));
    // Four lines, with a piece in the hand, on the way and compared each.
    expect(sentAt(film.path), lessThan(film.film.size + 4 * 24000));
    final told = played.toldOf(film.id);
    expect(told.whereType<StateStarting>(), hasLength(1));
    expect(told.whereType<StateWaiting>(), isEmpty);
    expect(stage.faults, isEmpty);
  });

  test(
    'again and again: it gets further each time, and no try counts',
    () async {
      final film = CaseFilm(stage, 1, size: 400000);
      final (played, [gate], _) = await arriving([film]);
      var bytes = 0;
      for (var i = 0; i < limitsTries + 4; i++) {
        played.executor.makeWay(wanted: true);
        final aside = await played.until<StateQueued>(film.id);
        expect(aside.bytes, greaterThanOrEqualTo(bytes), reason: 'time $i');
        bytes = aside.bytes!;
        gate.let(gate.waiting);
        await played.waitUntil(() => open() == 0, 'no line is open');
        expect(journalOf(film).tries, 0);
        played.executor.makeWay(wanted: false);
        gate.let(3);
        await played.waitUntil(() => open() == 1, 'it is asked for again');
        await played.waitUntil(() => gate.waiting > 0, 'some has come');
      }
      expect(bytes, greaterThan(60000));
      gate.open();
      await film.requireWhole(await played.until<StateDone>(film.id));
      expect(played.toldOf(film.id).whereType<StateWaiting>(), isEmpty);
    },
  );

  test('a word that is taken back at once costs one more question', () async {
    final film = CaseFilm(stage, 1, size: 200000);
    final (played, [gate], _) = await arriving([film]);
    for (var i = 0; i < limitsTries + 2; i++) {
      played.executor
        ..makeWay(wanted: true)
        ..makeWay(wanted: false);
    }
    gate.open();
    await film.requireWhole(await played.until<StateDone>(film.id));
    expect(film.asked, 2);
    expect(stage.faults, isEmpty);
  });

  test('one whose site would send all from the beginning stays', () async {
    final film = CaseFilm(stage, 1, size: 200000);
    final (played, [gate], madeWay) = await arriving([film], ranges: false);
    played.executor.makeWay(wanted: true);
    await aWhile(200);
    expect(open(), 1);
    expect(played.states[film.id], isA<StateRunning>());
    expect(madeWay, isEmpty);
    gate.open();
    await film.requireWhole(await played.until<StateDone>(film.id));
    expect(film.asked, 1);
  });

  test('one that has only just been asked for leaves too, before it has '
      'anything', () async {
    final film = CaseFilm(stage, 1, size: 200000);
    final gate = Valve();
    stage.server.at(film.path, [
      SendFilm(film.film, stretch: 4000, valve: gate.next),
    ]);
    final played = await PlayedExecutor.on(stage);
    await played.executor.add(film.order);
    await played.waitUntil(() => gate.waiting == 1, 'it is asked for');
    played.executor.makeWay(wanted: true);
    expect((await played.until<StateQueued>(film.id)).bytes, 0);
    gate.let(2);
    await played.waitUntil(() => open() == 0, 'no line is open');
    played.executor.makeWay(wanted: false);
    gate.open();
    await film.requireWhole(await played.until<StateDone>(film.id));
    expect(played.toldOf(film.id).whereType<StateWaiting>(), isEmpty);
  });

  for (final (name, order)
      in <(String, Future<void> Function(PlayedExecutor, String))>[
        ('paused', (played, id) => played.executor.pause(id)),
        ('removed', (played, id) => played.executor.remove(id)),
      ]) {
    test('a word that comes while one is being $name leaves it so', () async {
      final film = CaseFilm(stage, 1, size: 200000);
      final (played, _, madeWay) = await arriving([film]);
      final synced = Completer<void>();
      var isClosing = false;
      stage.disk.onStep = (step, _) async {
        if (step != DiskStep.sync) return;
        isClosing = true;
        await synced.future;
      };
      played.told.clear();
      final done = order(played, film.id);
      await played.waitUntil(() => isClosing, 'its files are being closed');
      played.executor.makeWay(wanted: true);
      await aWhile(20);
      synced.complete();
      await done;
      played.executor.makeWay(wanted: false);
      await aWhile(300);
      expect(played.toldOf(film.id), [
        if (name == 'paused') isA<StatePaused>(),
      ]);
      expect(madeWay, isEmpty);
      expect(film.asked, 1);
      expect(stage.needs.last, isA<NothingLeft>());
    });
  }

  test('one that only needs its name gets it', () async {
    final film = CaseFilm(stage, 1);
    final (played, [gate], madeWay) = await arriving([film]);
    final named = Completer<void>();
    var isNamed = false;
    stage.disk.onStep = (step, path) async {
      if (step != DiskStep.rename || !path.endsWith('.mp4')) return;
      isNamed = true;
      await named.future;
    };
    gate.open();
    await played.waitUntil(() => isNamed, 'it gets its name');
    played.executor.makeWay(wanted: true);
    await played.until<StateQueued>(film.id);
    named.complete();
    await film.requireWhole(await played.until<StateDone>(film.id));
    await soon(() => madeWay.length == 2);
    expect(madeWay, [true, false]);
    expect(film.asked, 1);
  });

  test('a disk that is full with what was in the hand: it says so, and nobody '
      'rests any more', () async {
    final film = CaseFilm(stage, 1, size: 200000);
    final (played, [gate], madeWay) = await arriving([film]);
    gate.let(5);
    await aWhile(50);
    stage.disk.room = 1000;
    played.executor.makeWay(wanted: true);
    final end = await played.until<StateStopped>(film.id);
    expect(end.reason, StopReason.noSpace);
    await soon(() => madeWay.length == 2);
    expect(madeWay, [true, false]);
    played.executor.makeWay(wanted: false);
    await aWhile(300);
    expect(film.asked, 1);
    expect(played.states[film.id], isA<StateStopped>());
  });

  test('one that is refused after the word came has failed', () async {
    final film = CaseFilm(stage, 1);
    final answer = Completer<void>();
    stage.server.at(film.path, [_RefusesAfter(answer.future)]);
    final played = await PlayedExecutor.on(stage);
    final madeWay = <bool>[];
    played.executor.madeWay.listen(madeWay.add);
    await played.executor.add(film.order);
    await played.waitUntil(() => film.asked == 1, 'it is asked for');
    played.executor.makeWay(wanted: true);
    await played.until<StateQueued>(film.id);
    answer.complete();
    final end = await played.until<StateStopped>(film.id);
    expect(end.reason, StopReason.refused);
    await soon(() => madeWay.length == 2);
    expect(madeWay, [true, false]);
  });

  test('they come back one after the other, the oldest first, and then those '
      'that have waited', () async {
    final films = [
      for (var i = 0; i < 5; i++) CaseFilm(stage, i, size: 200000),
    ];
    final (played, gates, madeWay) = await arriving(films.sublist(0, 3));
    for (final film in films.sublist(3)) {
      stage.server.at(film.path, [
        SendFilm(film.film, stretch: 4000, valve: (Valve()..let(5)).next),
      ]);
      await played.executor.add(film.order);
    }
    played.executor.makeWay(wanted: true);
    for (final (k, film) in films.indexed) {
      await played.until<StateQueued>(film.id);
      if (k < 3) gates[k].let();
    }
    await played.waitUntil(() => open() == 0, 'no line is open');
    expect(madeWay, [true]);
    stage.server.requests.clear();

    final since = DateTime.now();
    played.executor.makeWay(wanted: false);
    await played.waitUntil(
      () => stage.server.requests.length == 3,
      'all three',
    );
    await played.waitUntil(() => madeWay.length == 2, 'it is over');
    await aWhile(300);
    final requests = stage.server.requests;
    // The other two wait for a place, as before.
    expect([for (final it in requests) it.path], ['/0', '/1', '/2']);
    for (final (k, request) in requests.indexed) {
      final after = request.at.difference(since).inMilliseconds;
      expect(after, greaterThanOrEqualTo(k * 200 - 5), reason: 'film $k');
    }
    await played.executor.remove(films[0].id);
    await played.waitUntil(() => requests.length == 4, 'the next one');
    expect(requests.last.path, '/3');
  });

  test('what a person starts or pauses by hand meanwhile stays so', () async {
    // They come back so slowly that no other one is next.
    await stage.close();
    stage = await EngineStage.open(
      limits: _limits({'comesBackEvery': const Duration(minutes: 1)}),
    );
    final films = [
      for (var i = 0; i < 4; i++) CaseFilm(stage, i, size: 200000),
    ];
    final (played, gates, _) = await arriving(
      films.sublist(0, 3),
      settings: caseSettings(filmsAtOnce: 4),
    );
    stage.server.at(films[3].path, [SendFilm(films[3].film)]);
    played.executor.makeWay(wanted: true);
    for (final gate in gates) {
      gate.open();
    }
    await played.waitUntil(() => open() == 0, 'no line is open');
    // While the film that is being watched has too little, it is before both.
    await played.executor.pause(films[0].id);
    await played.executor.add(films[3].order);
    await aWhile(300);
    expect(films[3].asked, 0);
    expect(played.states[films[3].id], isA<StateQueued>());

    played.executor.makeWay(wanted: false);
    await films[1].requireWhole(await played.until<StateDone>(films[1].id));
    await aWhile(300);
    expect(played.states[films[0].id], isA<StatePaused>());
    expect(films[0].asked, 1);
    // The person lets it go on: it has a place at once, although the third
    // still rests, and the one after it takes its place.
    await played.executor.add(films[0].order);
    await films[0].requireWhole(await played.until<StateDone>(films[0].id));
    await films[3].requireWhole(await played.until<StateDone>(films[3].id));
    expect(films[2].asked, 1);
    expect(played.states[films[2].id], isA<StateQueued>());
  });

  test('one that a person starts while the others come back loads beside them, '
      'and not one more than may', () async {
    await stage.close();
    stage = await EngineStage.open(
      limits: _limits({'comesBackEvery': const Duration(minutes: 1)}),
    );
    final films = [
      for (var i = 0; i < 5; i++) CaseFilm(stage, i, size: 200000),
    ];
    final (played, gates, _) = await arriving(
      films.sublist(0, 3),
      settings: caseSettings(filmsAtOnce: 4),
    );
    final own = Valve()..let(10);
    stage.server
      ..at(films[3].path, [
        SendFilm(films[3].film, stretch: 4000, valve: own.next),
      ])
      ..at(films[4].path, [SendFilm(films[4].film)]);
    played.executor.makeWay(wanted: true);
    for (final film in films.sublist(0, 3)) {
      await played.until<StateQueued>(film.id);
    }
    for (final gate in gates) {
      gate.let(1);
    }
    await played.waitUntil(() => open() == 0, 'no line is open');
    played.executor.makeWay(wanted: false);
    await soon(() => films[0].asked == 2);
    expect(films[0].asked, 2);

    await played.executor.add(films[3].order);
    await played.until<StateRunning>(films[3].id);
    await played.executor.add(films[4].order);
    await aWhile(300);
    // The first is in the middle, two rest in their places, and the fourth has
    // the last place there is.
    expect(played.states[films[0].id], isNot(isA<StateDone>()));
    for (final film in films.sublist(1, 3)) {
      expect(film.asked, 1);
      expect(played.states[film.id], isA<StateQueued>());
    }
    expect(films[4].asked, 0);
    expect(played.states[films[4].id], isA<StateQueued>());
    for (final gate in [...gates, own]) {
      gate.open();
    }
  });

  test('fewer at once while they come back: those that had a place go on, and '
      'the others wait for one', () async {
    final films = [
      for (var i = 0; i < 4; i++) CaseFilm(stage, i, size: 200000),
    ];
    final (played, gates, _) = await arriving(films.sublist(0, 3));
    final last = films.last;
    stage.server.at(last.path, [SendFilm(last.film)]);
    await played.executor.add(last.order);
    played.executor.makeWay(wanted: true);
    for (final gate in gates) {
      gate.let();
    }
    await played.waitUntil(() => open() == 0, 'no line is open');
    played.executor.makeWay(wanted: false);
    await played.waitUntil(() => films[0].asked == 2, 'the first is back');
    played.executor.configure(caseSettings(filmsAtOnce: 1));
    await played.waitUntil(() => films[2].asked == 2, 'the third is back');
    await aWhile(300);
    expect(last.asked, 0);
    for (final gate in gates) {
      gate.open();
    }
    for (final film in films) {
      await film.requireWhole(await played.until<StateDone>(film.id));
    }
  });

  test('without internet when they come back: they wait for that, and no try '
      'counts', () async {
    final films = [
      for (var i = 0; i < 2; i++) CaseFilm(stage, i, size: 200000),
    ];
    final (played, gates, _) = await arriving(films);
    played.executor.makeWay(wanted: true);
    for (final gate in gates) {
      gate.open();
    }
    for (final film in films) {
      await played.until<StateQueued>(film.id);
    }
    await played.waitUntil(() => open() == 0, 'no line is open');
    // Nobody can be reached any more.
    stage.hasInternet = false;
    await stage.server.close();
    played.executor.makeWay(wanted: false);
    for (final film in films) {
      final waits = await played.until<StateWaiting>(film.id);
      expect(waits.reason, WaitReason.noNetwork);
      expect(journalOf(film).tries, 0);
    }
    expect(stage.looks, greaterThan(0));
  });

  test('one that could not leave counts: beside it, one more starts at a '
      'time', () async {
    final stays = CaseFilm(stage, 0, size: 200000);
    final (played, _, _) = await arriving([stays], ranges: false);
    played.executor.makeWay(wanted: true);
    final films = [for (var i = 1; i < 4; i++) CaseFilm(stage, i)];
    for (final film in films) {
      stage.server.at(film.path, [
        SendFilm(film.film, stretch: 4000, valve: (Valve()..let(5)).next),
      ]);
      await played.executor.add(film.order);
    }
    await aWhile();
    expect(stage.server.requests, hasLength(1));
    played.executor.makeWay(wanted: false);
    await played.waitUntil(() => films[0].asked == 1, 'the first of them');
    await aWhile(50);
    expect(films[1].asked, 0);
    await played.waitUntil(() => films[1].asked == 1, 'the second');
    await aWhile(300);
    expect(films[2].asked, 0, reason: 'three at once');
  });

  group('the word', () {
    test('counts for a while only, when nobody says it again', () async {
      await stage.close();
      stage = await EngineStage.open(
        limits: _limits({'makesWayFor': const Duration(milliseconds: 400)}),
      );
      final film = CaseFilm(stage, 1, size: 200000);
      final (played, [gate], madeWay) = await arriving([film]);
      final since = Stopwatch()..start();
      played.executor.makeWay(wanted: true);
      gate.let();
      for (var i = 0; i < 4; i++) {
        await aWhile(200);
        played.executor.makeWay(wanted: true);
      }
      expect(film.asked, 1);
      expect(madeWay, [true]);
      gate.open();
      await film.requireWhole(await played.until<StateDone>(film.id));
      expect(since.elapsedMilliseconds, greaterThanOrEqualTo(1200));
      expect(madeWay, [true, false]);
    });

    test('comes again while they come back: all leave once more', () async {
      final films = [
        for (var i = 0; i < 3; i++) CaseFilm(stage, i, size: 200000),
      ];
      final (played, gates, _) = await arriving(films);
      played.executor.makeWay(wanted: true);
      for (final gate in gates) {
        gate.let();
      }
      await played.waitUntil(() => open() == 0, 'no line is open');
      played.executor.makeWay(wanted: false);
      await played.waitUntil(() => open() == 1, 'the first is back');
      played.executor.makeWay(wanted: true);
      gates.first.let(2);
      await played.waitUntil(() => open() == 0, 'no line is open');
      final asked = stage.server.requests.length;
      await aWhile(500);
      expect(stage.server.requests, hasLength(asked));
      played.executor.makeWay(wanted: false);
      for (final (k, gate) in gates.indexed) {
        gate.open();
        await films[k].requireWhole(await played.until<StateDone>('v3-$k'));
      }
    });
  });

  group('meanwhile', () {
    late CaseFilm film;
    late PlayedExecutor played;
    late Valve gate;
    late List<bool> madeWay;

    setUp(() async {
      film = CaseFilm(stage, 1, size: 200000);
      // Less than what is synced by itself: the rest has to see to it.
      final (executor, gates, told) = await arriving([film], lets: 4);
      (played, gate, madeWay) = (executor, gates.single, told);
      played.executor.makeWay(wanted: true);
      gate.open();
      await played.until<StateQueued>(film.id);
      await played.waitUntil(() => open() == 0, 'no line is open');
    });

    test('it can be paused, and stays so when the line is free', () async {
      await played.executor.pause(film.id);
      expect(journalOf(film).phase, JournalPhase.paused);
      expect(madeWay, [true, false], reason: 'Nobody has left for it now.');
      played.executor.makeWay(wanted: false);
      await aWhile(300);
      expect(film.asked, 1);
      expect(played.states[film.id], isA<StatePaused>());
      await played.executor.add(film.order);
      await film.requireWhole(await played.until<StateDone>(film.id));
    });

    test('it can be removed, and nothing of it stays', () async {
      await played.executor.remove(film.id);
      expect(await stage.list(), isEmpty);
      played.executor.makeWay(wanted: false);
      await aWhile(300);
      expect(film.asked, 1);
    });

    test('the engine can end, and the next one goes on at once', () async {
      final since = Stopwatch()..start();
      await played.executor.close();
      expect(since.elapsedMilliseconds, lessThan(1000));
      final next = await PlayedExecutor.on(stage);
      expect(next.found[film.id], isA<StateQueued>());
      await film.requireWhole(await next.until<StateDone>(film.id));
      expect(film.asked, 2);
      expect(stage.server.requests.last.from, greaterThan(0));
    });

    test('a kill costs nothing: what had come is safe', () async {
      final there = played.states[film.id]!.bytes!;
      await soon(() => journalOf(film).have.bytes >= there);
      await stage.kill();
      final next = await PlayedExecutor.on(stage);
      expect(next.found[film.id], isA<StateQueued>());
      expect(next.found[film.id]!.bytes, greaterThanOrEqualTo(there));
      await film.requireWhole(await next.until<StateDone>(film.id));
      expect(stage.server.requests.last.from, greaterThan(0));
    });

    test(
      'neither another network nor another setting brings it back',
      () async {
        played.executor
          ..network(isThere: true)
          ..configure(caseSettings(filmsAtOnce: 10));
        await aWhile(400);
        expect(film.asked, 1);
        expect(played.states[film.id], isA<StateQueued>());
        played.executor.makeWay(wanted: false);
        await film.requireWhole(await played.until<StateDone>(film.id));
      },
    );

    test('the engine is at work, also when another one waits for its site: '
        'nobody may end it', () async {
      expect(stage.needs.last, isA<AtWork>());
      // One that waits for a time has nothing to do with it.
      await played.executor.pause(film.id);
      final other = CaseFilm(stage, 2);
      stage.server.at(other.path, [SendFilm(other.film)]);
      await played.executor.add(other.order);
      await aWhile();
      expect(other.asked, 0);
      expect(stage.needs.last, isA<AtWork>());
    });

    test('nothing is told, tick or not', () async {
      played.executor.ticks(wanted: true);
      played.told.clear();
      await aWhile(1200);
      expect(played.told, isEmpty);
    });
  });

  group('a stream', () {
    const lines = 3;

    /// Orders [stream] at [row], with its parts from the second on held back
    /// after their first half.
    Future<(PlayedExecutor, Valve)> halfway(
      CaseFilm row,
      SmallStream stream, {
      bool ranges = true,
    }) async {
      final at = '/s${row.number}';
      stream.serve(stage.server, at: at);
      final gate = Valve();
      for (var k = 1; k < stream.count; k++) {
        final bytes = stream.sent(k);
        var halves = 0;
        stage.server.at('$at/p$k.${stream.ending}', [
          SendFilm(
            SeedFilm(0, bytes.length, head: bytes),
            ranges: ranges,
            stretch: bytes.length ~/ 2 + 1,
            // The first half comes at once, whoever asks.
            valve: () => halves++ == 0 ? Future.value() : gate.next(),
          ),
        ]);
      }
      final played = await PlayedExecutor.on(
        stage,
        settings: caseSettings(connections: lines),
      );
      await played.executor.add(
        DownloadOrder(
          row.recipeAt(
            at: '${stage.server.address('$at/main.m3u8')}',
            isStream: true,
          ),
        ),
      );
      await played.waitUntil(() => gate.waiting == lines, 'three are halfway');
      await aWhile(50);
      return (played, gate);
    }

    for (final ranges in [true, false]) {
      test(
        'leaves its lines, and ${ranges ? 'its parts go on from where they '
                  'were' : 'gets only the parts on their way once more where the site '
                  'can not go on'}',
        () async {
          final row = CaseFilm(stage, 1);
          final stream = SmallStream(count: 8);
          final (played, gate) = await halfway(row, stream, ranges: ranges);
          final before = played.states[row.id]!.bytes!;
          played.executor.makeWay(wanted: true);
          final aside = await played.until<StateQueued>(row.id);
          expect(aside.bytes, greaterThanOrEqualTo(before));
          gate.open();
          await played.waitUntil(() => open() == 0, 'no line is open');
          final asked = stage.server.requests.length;
          await aWhile(300);
          expect(stage.server.requests, hasLength(asked));

          played.executor.makeWay(wanted: false);
          final done = await played.until<StateDone>(row.id);
          expect(stage.disk.contentOf(done.path), stream.joined);
          for (var k = 1; k <= lines; k++) {
            final requests = stage.server.requestsAt('/s1/p$k.ts');
            expect(requests, hasLength(2), reason: 'part $k');
            final from = requests.last.from ?? 0;
            expect(from, greaterThan(0), reason: 'part $k');
            final size = stream.sent(k).length;
            expect(requests.last.sent, ranges ? size - from : size);
          }
          expect(stage.server.requestsAt('/s1/main.m3u8'), hasLength(1));
          expect(stage.faults, isEmpty);
        },
      );
    }

    test('whose addresses have died meanwhile reads its list once more, also '
        'when no part has come yet', () async {
      final row = CaseFilm(stage, 1);
      final stream = SmallStream(count: 4)..serve(stage.server, at: '/s1');
      const type = 'application/vnd.apple.mpegurl';
      final first = stream.sent(0);
      final gate = Valve();
      stage.server
        ..at('/s1/picture.m3u8', [
          SendText(
            stream.list(before: 'old/'),
            type: type,
            when: Asked.first(),
          ),
          SendText(stream.list(), type: type),
        ])
        ..at('/s1/old/p0.ts', [
          SendFilm(
            SeedFilm(0, first.length, head: first),
            valve: gate.next,
            when: Asked.first(),
          ),
          const SendStatus(403),
        ]);
      final played = await PlayedExecutor.on(stage);
      await played.executor.add(
        DownloadOrder(
          row.recipeAt(
            at: '${stage.server.address('/s1/main.m3u8')}',
            isStream: true,
          ),
        ),
      );
      await played.waitUntil(() => gate.waiting == 1, 'the first is asked for');
      played.executor.makeWay(wanted: true);
      await played.until<StateQueued>(row.id);
      gate.open();
      await played.waitUntil(() => open() == 0, 'no line is open');
      played.executor.makeWay(wanted: false);
      final done = await played.until<StateDone>(row.id);
      expect(stage.disk.contentOf(done.path), stream.joined);
      expect(stage.server.requestsAt('/s1/picture.m3u8'), hasLength(2));
    });

    test('whose new addresses have died too, while the part that has come last '
        'was compared, reads its list again', () async {
      final row = CaseFilm(stage, 1);
      final stream = SmallStream(count: 4)..serve(stage.server, at: '/s1');
      const type = 'application/vnd.apple.mpegurl';
      final first = Valve(), second = Valve();
      stage.server.at('/s1/picture.m3u8', [
        SendText(
          stream.list(before: 'old/'),
          type: type,
          when: Asked.first(),
        ),
        SendText(
          stream.list(before: 'new/'),
          type: type,
          when: Asked.first(2),
        ),
        SendText(stream.list(), type: type),
      ]);
      for (var k = 0; k < stream.count; k++) {
        final bytes = stream.sent(k);
        final film = SeedFilm(0, bytes.length, head: bytes);
        stage.server
          ..at('/s1/old/p$k.ts', [
            if (k < 2)
              SendFilm(film)
            else
              SendFilm(film, valve: first.next, when: Asked.first()),
            const SendStatus(403),
          ])
          ..at('/s1/new/p$k.ts', [
            SendFilm(film, valve: second.next, when: Asked.first()),
            const SendStatus(403),
          ]);
      }
      final played = await PlayedExecutor.on(stage);
      await played.executor.add(
        DownloadOrder(
          row.recipeAt(
            at: '${stage.server.address('/s1/main.m3u8')}',
            isStream: true,
          ),
        ),
      );
      for (final gate in [first, second]) {
        await played.waitUntil(() => gate.waiting > 0, 'a part is on its way');
        await aWhile(50);
        played.executor.makeWay(wanted: true);
        await played.until<StateQueued>(row.id);
        gate.open();
        await played.waitUntil(() => open() == 0, 'no line is open');
        // Longer than the site may still count its own line as another one's:
        // from then on a refusal is meant as it is.
        await aWhile(quickLimits.companyLingers.inMilliseconds + 100);
        played.executor.makeWay(wanted: false);
      }
      final done = await played.until<StateDone>(row.id);
      expect(stage.disk.contentOf(done.path), stream.joined);
      expect(stage.server.requestsAt('/s1/picture.m3u8'), hasLength(3));
      // What had come was kept.
      expect(stage.server.requestsAt('/s1/old/p0.ts'), hasLength(1));
      expect(stage.server.requestsAt('/s1/p0.ts'), isEmpty);
    });

    test('keeps what it has written, so that a kill costs only the parts on '
        'their way', () async {
      final row = CaseFilm(stage, 1);
      final stream = SmallStream(count: 8);
      final (played, gate) = await halfway(row, stream);
      played.executor.makeWay(wanted: true);
      await played.until<StateQueued>(row.id);
      await soon(() => journalOf(row).stream?.parts == 1);
      expect(journalOf(row).stream?.parts, 1);
      gate.open();
      await stage.kill();
      final next = await PlayedExecutor.on(stage);
      final done = await next.until<StateDone>(row.id);
      expect(stage.disk.contentOf(done.path), stream.joined);
      expect(stage.server.requestsAt('/s1/p0.ts'), hasLength(1));
    });

    test(
      'can be paused and removed meanwhile, with all that it holds',
      () async {
        final row = CaseFilm(stage, 1);
        final (played, gate) = await halfway(row, SmallStream(count: 8));
        played.executor.makeWay(wanted: true);
        await played.until<StateQueued>(row.id);
        gate.open();
        await played.executor.pause(row.id).timeout(const Duration(seconds: 5));
        await played.until<StatePaused>(row.id);
        await played.executor.remove(row.id);
        expect(await stage.list(), isEmpty);
      },
    );
  });

  group('a run', () {
    late FilmBench bench;
    setUp(() async => bench = await FilmBench.start());
    tearDown(() => bench.close());

    test('that has no byte yet is none that ends the process while it is '
        'aside', () async {
      final film = SeedFilm(1, 20000);
      final gate = Valve();
      bench.server.at('/film', [SendFilm(film, valve: gate.next)]);
      final run = await bench.prepare();
      // The word comes before it has asked.
      run.stepAside();
      var hasBegun = false;
      bench.files.onStep = (_, _) async {
        if (bench.files.contentOf(journalPath(FilmBench.id)) == null) return;
        hasBegun |= bench.journal.begun == 1;
      };
      final end = run.run();
      await soon(() => hasBegun && bench.journal.begun == 0);
      expect((hasBegun, bench.journal.begun), (true, 0));
      expect(bench.server.requests, isEmpty);
      bench.files.onStep = null;
      run.goOn();
      await soon(() => gate.waiting > 0);
      expect(bench.journal.begun, 1, reason: 'it is at work again');
      gate.open();
      expect(await end, isA<FilmDone>());
      // From its beginning, and only once.
      expect(bench.asked(), [0]);
    });

    test(
      'that looks further back asks for nothing while it is aside',
      () async {
        final film = SeedFilm(1, 20000);
        bench.server.at('/film', [
          SendFilm(film, stretch: 1000, cutAt: 8000, when: Asked.first()),
          SendFilm(film, stretch: 1000),
        ]);
        expect(await bench.run(), isA<FilmCut>());
        // Its end is another film's, less than what is compared at first.
        final there = bench.files.contentOf(bench.part)!;
        final file = await bench.files.open(bench.part, create: false);
        await file.write(there.length - 200, Uint8List(200));
        await file.sync();
        await file.close();

        final run = await bench.prepare();
        bench.files.onStep = (step, path) async {
          if (step != DiskStep.read || path != bench.part) return;
          if (bench.server.requests.length == 2 && !run.isAside) {
            run.stepAside();
          }
        };
        final end = run.run();
        while (!run.isAside) {
          await aWhile(5);
        }
        await aWhile(100);
        expect(bench.server.requests, hasLength(2));
        bench.files.onStep = null;
        run.goOn();
        final done = await end;
        expect(done, isA<FilmDone>());
        final bytes = bench.files.contentOf((done as FilmDone).path)!;
        expect(film.firstWrong(0, bytes), isNull);
        expect(bench.server.requests, hasLength(greaterThan(2)));
      },
    );

    test('that is asked aside again as it wakes, asks for nothing then '
        'either', () async {
      final stream = SmallStream(count: 3)..serve(bench.server);
      final run = await bench.prepareStream(bench.recipe(path: '/s/main.m3u8'));
      run.stepAside();
      var hasBegun = false;
      bench.files.onStep = (_, _) async {
        if (bench.files.contentOf(journalPath(FilmBench.id)) == null) return;
        hasBegun |= bench.journal.begun == 1;
      };
      final end = run.run();
      await soon(() => hasBegun && bench.journal.begun == 0);
      expect((hasBegun, bench.journal.begun), (true, 0));
      // It notes that it is at work again, and just then the word comes.
      var times = 0;
      bench.files.onStep = (_, _) async {
        if (run.isAside || times > 0) return;
        times++;
        run.stepAside();
      };
      run.goOn();
      await soon(() => times == 1);
      // Time enough to ask for something.
      await aWhile();
      await soon(() => bench.journal.begun == 0);
      expect(times, 1);
      expect(run.isAside, isTrue);
      expect(bench.server.requests, isEmpty);
      expect(bench.journal.begun, 0);
      run.goOn();
      final done = await end;
      expect(done, isA<FilmDone>());
      expect(bench.files.contentOf((done as FilmDone).path), stream.joined);
    });

    test('of a stream reads no list while it is aside', () async {
      final stream = SmallStream(count: 3)..serve(bench.server);
      final run = await bench.prepareStream(bench.recipe(path: '/s/main.m3u8'));
      run.stepAside();
      final end = run.run();
      await aWhile();
      expect(bench.server.requests, isEmpty);
      run.goOn();
      final done = await end;
      expect(done, isA<FilmDone>());
      expect(bench.files.contentOf((done as FilmDone).path), stream.joined);
    });
  });

  test('left to itself at any moment it ends whole', () async {
    final random = math.Random(20261227);
    final film = CaseFilm(stage, 1, size: 600000);
    final stream = SmallStream(count: 12);
    stream.serve(stage.server, at: '/s2');
    final row = CaseFilm(stage, 2);
    Future<void> slowly() => aWhile(random.nextInt(4));
    stage.server.at(film.path, [
      SendFilm(film.film, stretch: 4000, valve: slowly),
    ]);
    final played = await PlayedExecutor.on(
      stage,
      settings: caseSettings(connections: 3),
    );
    await played.executor.add(film.order);
    await played.executor.add(
      DownloadOrder(
        row.recipeAt(
          at: '${stage.server.address('/s2/main.m3u8')}',
          isStream: true,
        ),
      ),
    );
    for (var i = 0; i < 40; i++) {
      await aWhile(random.nextInt(25));
      played.executor.makeWay(wanted: i.isEven);
    }
    played.executor.makeWay(wanted: false);
    await film.requireWhole(await played.until<StateDone>(film.id));
    final done = await played.until<StateDone>(row.id);
    expect(stage.disk.contentOf(done.path), stream.joined);
    for (final id in [film.id, row.id]) {
      expect(played.toldOf(id).whereType<StateWaiting>(), isEmpty);
      expect(played.toldOf(id).whereType<StateStopped>(), isEmpty);
    }
    expect(stage.faults, isEmpty);
  });
}

/// Refuses, but only once [until] is over.
final class _RefusesAfter extends ServerStep {
  const _RefusesAfter(this.until);

  final Future<void> until;

  @override
  Future<void> answer(Answer to) async {
    await Future.any([until, to.closing]);
    await const SendStatus(403).answer(to);
  }
}

/// How many tries in a row may bring nothing.
final int limitsTries = quickLimits.triesMost;
