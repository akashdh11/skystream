// The engine behind a port (plan 5C, R1): both ends in one process, on the real
// engine, a real disk and the film server. The app's end does what every executor
// does, whatever happens to the engine meanwhile.
import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:path/path.dart' as p;
import 'package:sky_downloads/sky_downloads.dart';
import 'package:sky_downloads/testing.dart';
import 'package:test/test.dart';

const _limits = EngineLimits(
  syncBytes: 8000,
  compareBytes: 2000,
  cutPause: Duration(milliseconds: 10),
  busyWaits: [Duration(milliseconds: 50)],
  noNetworkAgain: Duration.zero,
  noInternetWaits: [Duration(milliseconds: 50)],
  isolateStays: Duration(milliseconds: 300),
);

void main() {
  late _Stage stage;
  setUp(() async => stage = await _Stage.open());
  tearDown(() => stage.close());

  Future<void> aWhile([int milliseconds = 100]) =>
      Future.delayed(Duration(milliseconds: milliseconds));

  /// A film that arrives slowly, until its valve is opened.
  Valve slowly(CaseFilm film) {
    final gate = Valve()..let(5);
    stage.server.at(film.path, [
      SendFilm(film.film, stretch: 4000, valve: gate.next),
    ]);
    return gate;
  }

  /// The app with a [film] that is running there.
  Future<PlayedExecutor> running(CaseFilm film) async {
    final played = await PlayedExecutor.on(stage);
    await played.executor.add(film.order);
    await played.until<StateRunning>(film.id);
    return played;
  }

  group('as every executor:', () {
    for (final each in executorCases) {
      test(each.name, () => each.run(stage));
    }
  });

  group('the app', () {
    test('needs no engine before the first order, and asks for one', () async {
      final remote = await stage.start(caseSettings());
      await aWhile(20);
      expect(stage.door.asked, 0);
      await [remote.attach(), remote.pause('v3-1'), remote.pause('v3-2')].wait;
      expect(stage.door.asked, 1);
    });

    test('lets go, and the film loads on. Whoever comes later finds it, also '
        'when it was done meanwhile', () async {
      final [film, long] = [CaseFilm(stage, 1), CaseFilm(stage, 2)];
      final gate = slowly(film);
      slowly(long);
      final played = await running(film);
      await played.executor.add(long.order);
      await played.until<StateRunning>(long.id);
      await played.executor.close();
      expect(() => played.executor.pause(film.id), throwsStateError);
      gate.open();
      await _until(() => File(film.place).existsSync());
      expect(stage.engines, hasLength(1));

      var next = await PlayedExecutor.on(stage);
      // It has its name a moment before the engine says that it is done, and
      // whoever attaches in that very moment is told so once more.
      while (next.found[film.id] is! StateDone) {
        await next.executor.close();
        next = await PlayedExecutor.on(stage);
        await aWhile(20);
      }
      await film.requireWhole(next.found[film.id]! as StateDone);
      expect(next.found[long.id], isA<StateRunning>());
      expect(next.told.where((it) => it.state is! StateDone), isEmpty);
      next.told.clear();
      await next.executor.remove(film.id);
      // The film is the app's to delete, and it hears where that is.
      expect((next.toldOf(film.id).single as StateDone).path, film.place);
      await next.executor.forget(film.id);
      expect(await next.executor.attach(), {long.id: isA<StateRunning>()});
      expect(stage.engines, hasLength(1));
    });

    test(
      'hears where a film is that gets its name while it is removed',
      () async {
        for (var i = 0; i < 12; i++) {
          final film = CaseFilm(stage, i, size: 9000);
          final gate = Valve()..let(2);
          stage.server.at(film.path, [
            SendFilm(film.film, stretch: 4000, valve: gate.next),
          ]);
          final played = await PlayedExecutor.on(stage);
          await played.executor.add(film.order);
          await played.until<StateRunning>(film.id);
          gate.open();
          await aWhile(i);
          await played.executor.remove(film.id);
          final isThere = File(film.place).existsSync();
          final said = played.toldOf(film.id).lastOrNull;
          expect(said is StateDone, isThere, reason: 'run $i: $said');
          if (isThere) File(film.place).deleteSync();
          await played.executor.forget(film.id);
          expect(await stage.list(), isEmpty, reason: 'run $i');
          await played.executor.close();
        }
      },
    );

    test('says how many and who looks before there is an engine', () async {
      final films = [for (var i = 0; i < 3; i++) CaseFilm(stage, i)];
      films.forEach(slowly);
      final remote = await stage.start(caseSettings());
      final told = <ExecutorEvent>[];
      remote.events.listen(told.add);
      remote
        ..configure(caseSettings(filmsAtOnce: 1))
        ..ticks(wanted: true);
      await [
        remote.attach(),
        for (final film in films) remote.add(film.order),
      ].wait;
      await _until(() => told.any((event) => event.isTick));
      await aWhile();
      expect(stage.server.requests, hasLength(1));

      // The next engine begins with what stands in its file, and hears it too.
      stage.server.at(films[0].path, [
        SendFilm(films[0].film, stretch: 4000, valve: (Valve()..let(3)).next),
      ]);
      stage.settings = caseSettings(filmsAtOnce: 1);
      await stage.engineLeaves();
      told.clear();
      await stage.engine();
      stage.door.say(stage.port);
      await _until(() => told.any((event) => event.isTick));
      expect(stage.server.requests, hasLength(2));
    });

    test('two of them at one engine: both hear it, and only the one that came '
        'last gets the numbers', () async {
      final film = CaseFilm(stage, 1);
      final gate = slowly(film);
      final first = await running(film);
      first.executor.ticks(wanted: true);
      await first.waitUntil(() => first.told.any((it) => it.isTick), 'a tick');

      // It was started anew inside its process, and nobody has let go.
      final second = await PlayedExecutor.on(stage);
      expect(stage.engines, hasLength(1));
      expect(second.found[film.id], isA<StateRunning>());
      await aWhile(50);
      first.told.clear();
      await aWhile(1100);
      expect([...first.told, ...second.told], isEmpty);
      second.executor.ticks(wanted: true);
      gate.let(2);
      await second.waitUntil(
        () => second.told.any((it) => it.isTick),
        'a tick',
      );
      expect(first.told, isEmpty);
      await second.executor.pause(film.id);
      await first.until<StatePaused>(film.id);

      // The last one leaves, and the first one counts again.
      await second.executor.close();
      gate.open();
      await first.executor.add(film.order);
      await film.requireWhole(await first.until<StateDone>(film.id));
    });
  });

  group('a film that is being watched needs the line', () {
    test('while the engine goes: the next one hears it as soon as it is '
        'there', () async {
      final film = CaseFilm(stage, 1);
      slowly(film);
      final played = await running(film);
      final madeWay = <bool>[];
      played.executor
        ..madeWay.listen(madeWay.add)
        ..makeWay(wanted: true);
      await _until(() => madeWay.length == 1);
      await stage.engineLeaves();
      await _until(() => madeWay.length == 2);
      stage.server.at(film.path, [SendFilm(film.film, stretch: 4000)]);
      await stage.engine();
      stage.door.say(stage.port);
      await _until(() => madeWay.length == 3);
      expect(madeWay, [true, false, true]);
      expect(played.states[film.id], isA<StateQueued>());
      played.executor.makeWay(wanted: false);
      await film.requireWhole(await played.until<StateDone>(film.id));
    });

    test('at one of two apps: the other one hears it, and when the first has '
        'gone the film goes on', () async {
      final film = CaseFilm(stage, 1);
      final gate = slowly(film);
      final watches = await running(film);
      final looks = await PlayedExecutor.on(stage);
      final madeWay = <bool>[];
      looks.executor.madeWay.listen(madeWay.add);
      watches.executor.makeWay(wanted: true);
      await looks.until<StateQueued>(film.id);
      await _until(() => madeWay.length == 1);
      // That this one needs nothing says nothing of the other.
      looks.executor.makeWay(wanted: false);
      gate.open();
      await aWhile(300);
      expect(film.asked, 1);
      await watches.executor.close();
      await film.requireWhole(await looks.until<StateDone>(film.id));
      expect(madeWay, [true, false]);
    });
  });

  group('the engine goes', () {
    test(
      'and the film waits for the next one, which goes on with it',
      () async {
        final film = CaseFilm(stage, 1);
        slowly(film);
        final played = await running(film);
        await stage.engineLeaves();
        final queued = await played.until<StateQueued>(film.id);
        expect(queued.bytes, greaterThan(0));
        await aWhile();
        expect(stage.engines, hasLength(1), reason: 'Nobody has ordered one.');

        // The system starts one.
        stage.server.at(film.path, [SendFilm(film.film)]);
        await stage.engine();
        stage.door.say(stage.port);
        await film.requireWhole(await played.until<StateDone>(film.id));
        expect(stage.door.asked, 1);
      },
    );

    test(
      'and one comes by itself: only an app that has attached hears it',
      () async {
        final film = CaseFilm(stage, 1);
        slowly(film);
        final played = await running(film);
        final remote = await stage.start(caseSettings());
        final told = <ExecutorEvent>[];
        remote.events.listen(told.add);
        // It has said something, but nobody wanted to know what there is.
        remote.ticks(wanted: false);
        await stage.engineLeaves();
        await stage.engine();
        stage.server.at(film.path, [SendFilm(film.film)]);
        for (final door in stage.doors) {
          door.say(stage.port);
        }
        await played.until<StateDone>(film.id);
        expect(told, isEmpty);
      },
    );

    test('while something is ordered: the next one does it', () async {
      // Some of it arrives each time, and it is never whole.
      final film = CaseFilm(stage, 1, size: 2000000);
      slowly(film);
      final played = await running(film);
      for (var i = 0; i < 12; i++) {
        final leaving = stage.engineLeaves();
        if (i.isOdd) await aWhile(i);
        final answers = [
          played.executor.pause(film.id),
          played.executor.add(film.order),
          played.executor.pause(film.id),
        ];
        await answers.wait.timeout(const Duration(seconds: 20));
        await leaving;
        expect(played.states[film.id], isA<StatePaused>(), reason: 'run $i');
        slowly(film);
        await played.executor.add(film.order);
        await played.until<StateRunning>(film.id);
      }
    });

    test('while a film is removed: nothing of it stays', () async {
      for (var i = 0; i < 8; i++) {
        final film = CaseFilm(stage, i);
        slowly(film);
        final played = await running(film);
        final removal = played.executor.remove(film.id);
        await aWhile(i);
        await stage.engineLeaves();
        await removal.timeout(const Duration(seconds: 20));
        expect(await stage.list(), isEmpty, reason: 'run $i');
        expect(await played.executor.attach(), isEmpty, reason: 'run $i');
        await played.executor.close();
      }
    });

    test('without a word: the app hears that too', () async {
      final port = ReceivePort();
      final isolate = await Isolate.spawn(_headless, [
        port.sendPort,
        stage.folder,
      ]);
      final engine = await port.first as SendPort;
      final door = _Door(() async => engine);
      final remote = RemoteExecutor(
        door,
        settings: caseSettings(),
        pause: const Duration(milliseconds: 20),
      );
      expect(await remote.attach(), isEmpty);
      isolate.kill(priority: Isolate.immediate);
      await aWhile(50);
      final answer = remote.pause('v3-1');
      await aWhile(50);
      expect(door.asked, 2);
      // The next one is there by now.
      final next = await stage.engine();
      door.opens = () async => next;
      door.say(next);
      await answer;
      await remote.close();
    });
  });

  group('there is no engine', () {
    test(
      'in all that time: an order says so, and can be given again',
      () async {
        final film = CaseFilm(stage, 1);
        stage.server.at(film.path, [SendFilm(film.film)]);
        for (final open in <Future<SendPort> Function()>[
          () => Completer<SendPort>().future,
          () => throw StateError('not now'),
        ]) {
          final remote = await stage.start(
            caseSettings(),
            within: const Duration(milliseconds: 200),
          );
          stage.door.opens = open;
          final since = Stopwatch()..start();
          await expectLater(remote.attach(), throwsA(isA<ExecutorAway>()));
          expect(since.elapsedMilliseconds, inInclusiveRange(190, 2000));
          final before = stage.door.asked;
          await expectLater(
            remote.add(film.order),
            throwsA(isA<ExecutorAway>()),
          );
          expect(stage.door.asked, greaterThan(before));

          stage.door.opens = stage.engine;
          await remote.attach();
          await remote.close();
        }
      },
    );

    test('what was on has not failed: it waits', () async {
      final film = CaseFilm(stage, 1);
      slowly(film);
      final remote = await stage.start(
        caseSettings(),
        within: const Duration(milliseconds: 200),
      );
      final states = <String, ExecutorState>{};
      remote.events.listen((event) => states[event.id] = event.state);
      await remote.add(film.order);
      await _until(() => states[film.id] is StateRunning);
      stage.door.opens = () => Completer<SendPort>().future;
      await stage.engineLeaves();
      await expectLater(remote.pause(film.id), throwsA(isA<ExecutorAway>()));
      expect(states[film.id], isA<StateQueued>());
    });
  });

  test('one that is told of and never answers: an order says so in time, and '
      'the next one takes it', () async {
    final film = CaseFilm(stage, 1);
    stage.server.at(film.path, [SendFilm(film.film)]);
    final remote = await stage.start(
      caseSettings(),
      within: const Duration(milliseconds: 200),
    );
    await remote.attach();
    await stage.engineLeaves();
    final silent = ReceivePort();
    stage.door.say(silent.sendPort);
    await aWhile(20);
    await expectLater(remote.add(film.order), throwsA(isA<ExecutorAway>()));
    silent.close();
    await remote.add(film.order);
    await _until(() => File(film.place).existsSync());
  });

  test('one that died without a word and still has its name: the order goes to '
      'the next one, whoever told of the dead one', () async {
    for (final isTold in [false, true]) {
      final film = CaseFilm(stage, isTold ? 2 : 1);
      stage.server.at(film.path, [SendFilm(film.film)]);
      final remote = await stage.start(
        caseSettings(),
        answersWithin: const Duration(milliseconds: 100),
      );
      final dead = ReceivePort();
      stage.door.opens = () async {
        if (stage.door.asked == 1) return dead.sendPort;
        return stage.engine();
      };
      if (isTold) {
        await remote.attach();
        await stage.engineLeaves();
        stage.door.say(dead.sendPort);
        await aWhile(20);
      }
      final since = Stopwatch()..start();
      await remote.add(film.order);
      expect(since.elapsed, lessThan(const Duration(seconds: 20)));
      await _until(() => File(film.place).existsSync());
      expect(stage.door.asked, greaterThan(1));
      await remote.close();
      dead.close();
    }
  });

  group('never two at a time:', () {
    test('one that is still there is asked to leave, and has closed its files '
        'before the next one takes them', () async {
      final film = CaseFilm(stage, 1);
      slowly(film);
      final played = await running(film);
      final old = stage.engines.single;
      final before = stage.port;
      stage.server.at(film.path, [SendFilm(film.film)]);
      // Nobody but the next one ends it.
      final wasAtHome = await stage.anotherEngine(() => old.loader.isAtHome);
      expect(wasAtHome, isFalse);
      expect(stage.port, isNot(before));
      await film.requireWhole(await played.until<StateDone>(film.id));
      expect(stage.server.requestsAt(film.path).last.from, isNotNull);
    });

    test(
      'a name whose engine is dead stays for a while, and is taken',
      () async {
        final dead = ReceivePort();
        stage.name.give(dead.sendPort);
        dead.close();
        final since = Stopwatch()..start();
        final film = CaseFilm(stage, 1);
        stage.server.at(film.path, [SendFilm(film.film)]);
        final played = await PlayedExecutor.on(stage);
        expect(since.elapsedMilliseconds, greaterThan(190));
        await played.executor.add(film.order);
        await film.requireWhole(await played.until<StateDone>(film.id));
      },
    );

    test('and its button brings no second one while that one leaves', () async {
      final film = CaseFilm(stage, 1);
      slowly(film);
      final played = await running(film);
      final asked = stage.server.requests.length;
      final next = stage.make();
      final paused = next.server.pauseAll();
      await aWhile(50);
      expect(next.loader.isAtHome, isFalse);
      final begins = next.server.start();
      await begins;
      stage.door.say(stage.port);
      await paused;
      final said = await played.until<StatePaused>(film.id);
      expect(said.by, PausedBy.notification);
      expect(stage.server.requests.length, lessThanOrEqualTo(asked + 1));
    });

    test('and one that leaves before it has begun pauses nothing, and says '
        'so', () async {
      final engine = stage.make();
      final paused = expectLater(engine.server.pauseAll(), throwsStateError);
      final begins = engine.server.start();
      await engine.server.leave();
      await [begins, paused].wait;
      expect(engine.loader.isAtHome, isFalse);
      // Nor one that never began.
      final other = stage.make();
      final never = expectLater(other.server.pauseAll(), throwsStateError);
      await other.server.leave();
      await never;
    });

    test(
      'one whose loader had to be ended says so, and the next one waits',
      () async {
        stage.closesWithin = Duration.zero;
        final film = CaseFilm(stage, 1);
        slowly(film);
        final played = await running(film);
        final old = stage.engines.single;
        final since = Stopwatch()..start();
        stage.server.at(film.path, [SendFilm(film.film)]);
        final next = stage.make();
        final begins = next.server.start();
        expect(await old.server.leave(), isFalse);
        await begins;
        expect(since.elapsedMilliseconds, greaterThan(190));
        stage.door.say(stage.port);
        await film.requireWhole(await played.until<StateDone>(film.id));
        stage.closesWithin = const Duration(seconds: 10);
        expect(await stage.make().server.leave(), isTrue);
      },
    );

    test('one that is ended before it has begun takes no name', () async {
      final dead = ReceivePort();
      stage.name.give(dead.sendPort);
      final engine = stage.make();
      final begins = engine.server.start();
      await engine.server.leave();
      await begins;
      expect(stage.name.lookUp(), dead.sendPort);
      dead.close();
    });
  });

  group('for whoever keeps it running', () {
    test('it says what there is to do, and that more is coming', () async {
      // The film may take its time.
      stage.expectsFor = const Duration(minutes: 1);
      final film = CaseFilm(stage, 1);
      final gate = slowly(film);
      final played = await running(film);
      final needs = stage.engines.single.needs;
      expect(needs.last, const AtWork());
      played.executor.expects(more: true);
      gate.open();
      await played.until<StateDone>(film.id);
      await aWhile(50);
      expect(needs.last, const AtWork());
      played.executor.expects(more: false);
      await _until(() => needs.last is NothingLeft);
      // Until the app goes.
      played.executor.expects(more: true);
      await _until(() => needs.last is AtWork);
      await played.executor.close();
      await _until(() => needs.last is NothingLeft);
    });

    test('and that not for ever: the app may hang', () async {
      final film = CaseFilm(stage, 1);
      final gate = slowly(film);
      final played = await running(film);
      final needs = stage.engines.single.needs;
      gate.open();
      await _until(() => needs.last is NothingLeft);
      played.executor.expects(more: true);
      await _until(() => needs.last is AtWork);
      await _until(() => needs.last is NothingLeft);
    });

    test('it says whether the app looks for more, or only sees what becomes of '
        'one that has ended', () async {
      final film = CaseFilm(stage, 1);
      slowly(film);
      final played = await running(film);
      final engine = stage.engines.single;
      expect(engine.server.isSearching, isFalse);
      expect(engine.needs.last, const AtWork());
      // It has said once already that it expects nothing, as it came.
      engine.searches.clear();
      engine.needs.clear();
      played.executor
        ..expects(more: true, isSearching: false)
        ..expects(more: true)
        ..expects(more: false)
        ..expects(more: true);
      await _until(() => engine.searches.length == 4);
      expect(engine.searches, [false, true, false, true]);
      // A film is running, so whoever keeps the engine hears nothing new by it.
      expect(engine.needs, isEmpty);
      // Not for ever: the app may hang.
      await _until(() => !engine.server.isSearching);
    });

    test('that nothing is left it says once the app has heard why: it may '
        'have more', () async {
      for (var i = 0; i < 20; i++) {
        final film = CaseFilm(stage, 100 + i);
        final gate = slowly(film);
        final played = await running(film);
        final needs = stage.engines.single.needs;
        // As the app does it: whether it goes on with this one, or another is
        // next, it has to read first.
        final more = played.executor.events.listen((event) {
          if (event.state is StateDone) played.executor.expects(more: true);
        });
        final before = needs.length;
        gate.open();
        await played.until<StateDone>(film.id);
        await aWhile(20);
        expect(needs.skip(before), isEmpty);
        played.executor.expects(more: false);
        await _until(() => needs.last is NothingLeft);
        expect(needs.skip(before), hasLength(1));
        await more.cancel();
        await played.executor.close();
      }
    });

    test('it does not wait for an app that is silent, or has gone', () async {
      final film = CaseFilm(stage, 1);
      final gate = slowly(film);
      final played = await running(film);
      final needs = stage.engines.single.needs;
      final silent = ReceivePort();
      stage.port.send(['hello', silent.sendPort, Isolate.current.controlPort]);
      await silent.first;
      gate.open();
      await played.until<StateDone>(film.id);
      expect(needs.last, const AtWork());
      await _until(() => needs.last is NothingLeft);
      // The same with nobody there at all.
      final next = CaseFilm(stage, 2);
      final nextGate = slowly(next);
      await played.executor.add(next.order);
      await played.until<StateRunning>(next.id);
      expect(needs.last, const AtWork());
      await played.executor.close();
      stage.port.send(['bye', silent.sendPort]);
      nextGate.open();
      await _until(() => needs.last is NothingLeft);
    });

    test('one without the app begins with what is to go on', () async {
      final film = CaseFilm(stage, 1);
      slowly(film);
      final played = await running(film);
      await stage.kill();
      await played.executor.close();
      stage.server.at(film.path, [SendFilm(film.film)]);
      await stage.engine();
      await _until(() => File(film.place).existsSync());
      final needs = stage.engines.last.needs;
      await _until(() => needs.last is NothingLeft);
      expect(needs.first, const AtWork());
      expect(stage.door.asked, 1);
    });

    test(
      'one with nothing that goes on never says that there is work',
      () async {
        final film = CaseFilm(stage, 1);
        slowly(film);
        final played = await running(film);
        await played.executor.pause(film.id);
        await played.executor.close();
        await stage.engineLeaves();
        await stage.engine();
        final needs = stage.engines.last.needs;
        await _until(() => needs.isNotEmpty);
        await aWhile();
        expect(needs, everyElement(isA<NothingLeft>()));
      },
    );

    test('its loader answers, also when it has nothing to do', () async {
      final film = CaseFilm(stage, 1);
      slowly(film);
      final played = await running(film);
      final engine = stage.engines.single;
      await engine.server.answers().timeout(const Duration(seconds: 5));
      await played.executor.pause(film.id);
      await _until(() => !engine.loader.isAtHome);
      await engine.server.answers().timeout(const Duration(seconds: 5));
      expect(engine.loader.isAtHome, isFalse);
      // It was asked in the moment in which it went.
      for (var i = 0; i < 12; i++) {
        await played.executor.attach();
        await aWhile(_limits.isolateStays.inMilliseconds - 6 + i);
        await engine.server.answers().timeout(const Duration(seconds: 5));
      }
    });

    test('its button pauses all, and the app hears it', () async {
      final films = [for (var i = 0; i < 4; i++) CaseFilm(stage, i)];
      films.forEach(slowly);
      final played = await running(films[0]);
      for (final film in films.skip(1)) {
        await played.executor.add(film.order);
      }
      await stage.engines.single.server.pauseAll();
      for (final film in films) {
        final paused = await played.until<StatePaused>(film.id);
        expect(paused.by, PausedBy.notification);
      }
    });

    test(
      'its network is what the system says, not what the app says',
      () async {
        final film = CaseFilm(stage, 1);
        stage.server.at(film.path, [const HangsUp()]);
        final played = await PlayedExecutor.on(stage);
        final engine = stage.engines.single;
        engine.server.network(isThere: false);
        await played.executor.add(film.order);
        await played.until<StateWaiting>(film.id);
        await _until(() => engine.needs.last is AllWait);
        expect(engine.needs.last, const AllWait(forNetwork: true));
        stage.server.at(film.path, [SendFilm(film.film)]);
        played.executor.network(isThere: true);
        await aWhile();
        expect(played.states[film.id], isA<StateWaiting>());
        engine.server.network(isThere: true);
        await film.requireWhole(await played.until<StateDone>(film.id));
      },
    );

    test('it hears which one an app has had forgotten or removed', () async {
      final [done, half] = [CaseFilm(stage, 1), CaseFilm(stage, 2)];
      stage.server.at(done.path, [SendFilm(done.film)]);
      slowly(half);
      final played = await running(half);
      await played.executor.add(done.order);
      await played.until<StateDone>(done.id);
      final engine = stage.engines.single;
      expect(engine.gone, isEmpty);
      await played.executor.forget(done.id);
      await played.executor.remove(half.id);
      expect(engine.gone, [done.id, half.id]);
      expect(await engine.loader.attach(), isEmpty);
    });

    test('whoever finds its name can ask whether it is there', () async {
      await stage.engine();
      final answer = ReceivePort();
      stage.port.send(['there', answer.sendPort]);
      await answer.first.timeout(const Duration(seconds: 20));
    });

    test('somebody there looks at the numbers, and no app does', () async {
      final film = CaseFilm(stage, 1);
      slowly(film);
      final played = await running(film);
      final engine = stage.engines.single;
      final there = <ExecutorEvent>[];
      engine.server.events.listen(there.add);
      engine.server.ticks(wanted: true);
      await _until(() => there.any((event) => event.isTick));
      expect(played.told.where((event) => event.isTick), isEmpty);
    });
  });

  test(
    'an error that nobody has thought of reaches the app without its text',
    () async {
      final film = CaseFilm(stage, 1);
      slowly(film);
      await running(film);
      stage.engines.single.loader.die(isByError: true);
      await _until(() => stage.faults.isNotEmpty);
      expect(
        stage.faults.single,
        matches(RegExp(r'^StateError at isolate_executor\.dart:\d+$')),
      );
    },
  );

  test(
    'a disk that refuses, and another copy of the app, are told as they are',
    () async {
      final above = p.dirname(stage.folder);
      Directory(above).deleteSync();
      File(above).writeAsStringSync('no folder');
      final remote = await stage.start(caseSettings());
      await expectLater(remote.attach(), throwsA(isA<DiskException>()));
      File(above).deleteSync();
      Directory(above).createSync();
      expect(await remote.attach(), isEmpty);
      for (final error in <Object>[
        const ExecutorInUse(),
        const DiskException(DiskTrouble.noSpace, code: 28),
      ]) {
        final back = ExecutorClient.errorOf(ExecutorClient.troubleOf(error));
        expect('$back', '$error');
      }
    },
  );
}

Future<void> _until(bool Function() isSo) async {
  for (var i = 0; i < 2000 && !isSo(); i++) {
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
  expect(isSo(), isTrue);
}

/// An engine in an isolate that a test can kill.
Future<void> _headless(List<Object?> message) async {
  final [test as SendPort, folder as String] = message;
  final name = _Name();
  final server = ExecutorServer(
    ({required onFault, required onNeed}) => IsolateExecutor(
      folder: folder,
      settings: caseSettings(),
      limits: _limits,
      witnesses: const [],
      isAppThere: false,
      onFault: onFault,
      onNeed: onNeed,
    ),
    name: name,
  );
  await server.start();
  test.send(name.lookUp());
}

/// A name as `IsolateNameServer` keeps it.
final class _Name implements EngineName {
  SendPort? _port;

  @override
  SendPort? lookUp() => _port;

  @override
  bool give(SendPort port) {
    if (_port != null) return false;
    _port = port;
    return true;
  }

  @override
  void take() => _port = null;
}

/// The app's way to an engine, as Kotlin will be.
final class _Door implements EngineDoor {
  _Door(this.opens);

  Future<SendPort> Function() opens;

  /// How often somebody has asked for an engine.
  int asked = 0;
  final StreamController<SendPort?> _engines = StreamController.broadcast();

  @override
  Stream<SendPort?> get engines => _engines.stream;

  @override
  Future<SendPort> open() async {
    asked++;
    return opens();
  }

  void say(SendPort? engine) => _engines.add(engine);
}

/// An engine of the stage.
final class _Engine {
  _Engine(this.server, this.loader, this.needs, this.gone, this.searches);

  final ExecutorServer server;
  final IsolateExecutor loader;
  final List<EngineNeed> needs;

  /// Whether an app looks for more, each time that one has said what it expects.
  final List<bool> searches;

  /// What the apps have had removed or forgotten.
  final List<String> gone;

  Future<bool> leave() => server.leave();
}

/// The app, and an engine that comes and goes.
final class _Stage implements ExecutorStage {
  _Stage._(this.server, this.root);

  static Future<_Stage> open() async {
    final folder = await Directory.systemTemp.createTemp('remote');
    final root = Directory(await folder.resolveSymbolicLinks());
    for (final name in ['films', 'app']) {
      Directory(p.join(root.path, name)).createSync();
    }
    return _Stage._(await FilmServer.start(), root);
  }

  @override
  final FilmServer server;
  final Directory root;
  final _Name name = _Name();
  final List<_Engine> engines = [];
  final List<_Door> doors = [];

  /// What the app has left for engines that begin without it.
  ExecutorSettings settings = caseSettings();

  /// How long a loader may take to close its files.
  Duration closesWithin = const Duration(seconds: 10);

  /// How long an app that expects more is believed.
  Duration expectsFor = const Duration(milliseconds: 300);
  final List<RemoteExecutor> _apps = [];
  final List<String> faults = [];
  Future<SendPort>? _coming;
  Future<void>? _going;

  _Door get door => doors.last;

  String get folder => p.join(root.path, 'app', 'engine');

  @override
  String get films => p.join(root.path, 'films');

  /// Where the engine is that has the name.
  SendPort get port => name.lookUp()!;

  @override
  Future<RemoteExecutor> start(
    ExecutorSettings settings, {
    Duration within = const Duration(seconds: 40),
    Duration answersWithin = const Duration(seconds: 8),
  }) async {
    doors.add(_Door(engine));
    final remote = RemoteExecutor(
      door,
      settings: settings,
      within: within,
      answersWithin: answersWithin,
      pause: const Duration(milliseconds: 20),
      onFault: faults.add,
    );
    _apps.add(remote);
    return remote;
  }

  _Engine make({Duration leavesWithin = const Duration(milliseconds: 200)}) {
    final needs = <EngineNeed>[];
    final searches = <bool>[];
    final gone = <String>[];
    late final IsolateExecutor loader;
    late final ExecutorServer server;
    server = ExecutorServer(
      ({required onFault, required onNeed}) => loader = IsolateExecutor(
        folder: folder,
        settings: settings,
        limits: _limits,
        witnesses: [
          '${this.server.address('/one')}',
          '${this.server.address('/two')}',
        ],
        isAppThere: false,
        closesWithin: closesWithin,
        onFault: onFault,
        onNeed: onNeed,
      ),
      name: name,
      onNeed: needs.add,
      onGone: gone.add,
      onExpects: () => searches.add(server.isSearching),
      leavesWithin: leavesWithin,
      expectsFor: expectsFor,
      hearsWithin: const Duration(milliseconds: 200),
    );
    final engine = _Engine(server, loader, needs, gone, searches);
    engines.add(engine);
    return engine;
  }

  /// The engine that there is, or a new one, as soon as the last one has gone.
  Future<SendPort> engine() => _coming ??= () async {
    await _going;
    await make().server.start();
    return port;
  }();

  /// Somebody ends the engine.
  Future<void> engineLeaves() async {
    if (engines.isEmpty) return;
    _coming = null;
    await (_going = engines.last.leave());
    for (final door in doors) {
      door.say(null);
    }
  }

  /// Starts another one although there is one, and gives what [look] says in the
  /// moment in which that has begun.
  Future<T> anotherEngine<T>(T Function() look) async {
    // The last one has its files to close, and a busy computer takes its time.
    final next = make(leavesWithin: const Duration(seconds: 20));
    late final T seen;
    _coming = next.server.start().then((_) {
      seen = look();
      return port;
    });
    await _coming;
    for (final door in doors) {
      door.say(port);
    }
    return seen;
  }

  @override
  Future<void> kill() async {
    for (final app in _apps) {
      await app.close();
    }
    for (final engine in engines) {
      engine.loader.die(isByError: false);
      await engine.leave();
    }
    _coming = null;
  }

  Future<void> close() async {
    await kill();
    await server.close();
    await root.delete(recursive: true);
  }

  @override
  Future<Uint8List?> read(String path) async {
    final file = File(path);
    return file.existsSync() ? file.readAsBytes() : null;
  }

  @override
  Future<List<String>> list() async => [
    for (final entry in Directory(films).listSync(recursive: true))
      if (entry is File) entry.path,
  ];
}
