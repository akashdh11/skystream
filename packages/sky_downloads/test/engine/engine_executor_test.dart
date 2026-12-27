// The engine as the app sees it (plan 5B, 5B-7): the queue, the waiting and what
// is ordered, with real answers from a server and a disk that forgets. What only
// decides is tested by itself, in queue_test.dart and waiting_test.dart.
import 'dart:async';
import 'dart:convert';

import 'package:path/path.dart' as p;
import 'package:sky_downloads/sky_downloads.dart';
import 'package:sky_downloads/testing.dart';
import 'package:test/test.dart';

import '../support/engine_stage.dart';
import '../support/examples.dart' show engine, journalPath, recipePath;

void main() {
  late EngineStage stage;
  setUp(() async => stage = await EngineStage.open());
  tearDown(() => stage.close());

  Journal journalOf(CaseFilm film) => (Journal.read(
    stage.disk.contentOf(journalPath(film.id)),
  ) as FileFound<Journal>).value;

  Future<void> aWhile([int milliseconds = 100]) =>
      Future.delayed(Duration(milliseconds: milliseconds));

  group('as every executor:', () {
    for (final each in executorCases) {
      test(each.name, () => each.run(stage));
    }
  });

  group('a site that is busy', () {
    test(
      'is asked a few times for 24 films, and then all have failed',
      () async {
        final films = [for (var i = 0; i < 24; i++) CaseFilm(stage, i)];
        final played = await PlayedExecutor.on(stage);
        for (final film in films) {
          stage.server.at(film.path, [const SendStatus(429)]);
        }
        await [for (final film in films) played.executor.add(film.order)].wait;
        for (final film in films) {
          final end = await played.until<StateStopped>(film.id);
          expect(end.reason, StopReason.busy);
        }
        // Three at the beginning, and then one each time.
        expect(stage.server.requests.length, inInclusiveRange(8, 12));
        expect(stage.rests.last, isTrue);

        // A person tries one again. It counts from the beginning.
        stage.server.at('/7', [SendFilm(films[7].film)]);
        await played.executor.add(films[7].order);
        await films[7].requireWhole(await played.until<StateDone>('v3-7'));
      },
    );

    test('gives again, and all of them go on', () async {
      final films = [for (var i = 0; i < 6; i++) CaseFilm(stage, i)];
      final played = await PlayedExecutor.on(stage);
      bool isBusy(ServedRequest _) => stage.server.requests.length < 7;
      for (final film in films) {
        stage.server.at(film.path, [
          SendStatus(503, when: isBusy),
          SendFilm(film.film),
        ]);
      }
      await [for (final film in films) played.executor.add(film.order)].wait;
      for (final film in films) {
        await film.requireWhole(await played.until<StateDone>(film.id));
      }
    });

    test('is not asked again before its time, but for a person', () async {
      final [one, two] = [CaseFilm(stage, 1), CaseFilm(stage, 2)];
      stage.server
        ..at(one.path, [
          const SendStatus(503, retryAfter: '1800', when: _isFirst),
          SendFilm(one.film),
        ])
        ..at(two.path, [SendFilm(two.film)]);
      final played = await PlayedExecutor.on(stage);
      await played.executor.add(one.order);
      final waiting = await played.until<StateWaiting>(one.id);
      expect(waiting.reason, WaitReason.busy);
      await aWhile();
      expect(stage.server.requests, hasLength(1));
      // Another one of the site. It is served, so the first goes on too.
      await played.executor.add(two.order);
      await two.requireWhole(await played.until<StateDone>(two.id));
      await one.requireWhole(await played.until<StateDone>(one.id));
    });

    test('costs the others no try when a person starts one', () async {
      await stage.close();
      // The plan's own waits: a minute, two, five.
      stage = await EngineStage.open(
        limits: const EngineLimits(cutPause: Duration(milliseconds: 10)),
      );
      final films = [for (var i = 0; i < 9; i++) CaseFilm(stage, i)];
      final played = await PlayedExecutor.on(stage);
      for (final film in films) {
        stage.server.at(film.path, [const SendStatus(429)]);
        await played.executor.add(film.order);
        await played.waitUntil(() => film.asked == 1, 'it was asked for');
        await played.until<StateWaiting>(film.id);
      }
      await aWhile(30);
      expect([
        for (final film in films) played.states[film.id],
      ], everyElement(isA<StateWaiting>()));
      expect(stage.server.requests, hasLength(9));
    });

    test('while it gives a long film: the next waits for as long as it takes, '
        'and then has its turn', () async {
      final films = [for (var i = 0; i < 4; i++) CaseFilm(stage, i)];
      final valve = Valve();
      stage.server.at(films[0].path, [
        SendFilm(films[0].film, stretch: 4000, valve: valve.next),
      ]);
      for (final film in films.skip(1)) {
        stage.server.at(film.path, [
          const SendStatus(503, when: Asked.withAnotherFilm),
          SendFilm(film.film),
        ]);
      }
      final played = await PlayedExecutor.on(stage);
      await played.executor.add(films[0].order);
      valve.let();
      await played.until<StateRunning>(films[0].id);
      for (final film in films.skip(1)) {
        await played.executor.add(film.order);
      }
      // More than eight tries, had they counted.
      await played.waitUntil(
        () => stage.server.requests.length > 12,
        'it was asked often',
      );
      valve.open();
      for (final film in films) {
        await film.requireWhole(await played.until<StateDone>(film.id));
      }
    });

    test(
      'and the other one ends while it is noted that this one waits',
      () async {
        final [one, two] = [CaseFilm(stage, 1), CaseFilm(stage, 2)];
        final valve = Valve();
        stage.server
          ..at(one.path, [SendFilm(one.film, stretch: 4000, valve: valve.next)])
          ..at(two.path, [
            const SendStatus(503, when: Asked.withAnotherFilm),
            SendFilm(two.film),
          ]);
        final played = await PlayedExecutor.on(stage);
        final isNoting = Completer<void>();
        final gate = Completer<void>();
        stage.disk.onStep = (step, path) async {
          if (step != DiskStep.write || isNoting.isCompleted) return;
          if (!path.startsWith(journalPath(two.id))) return;
          if (played.states[two.id] is! StateWaiting) return;
          isNoting.complete();
          await gate.future;
        };
        await played.executor.add(one.order);
        valve.let();
        await played.until<StateRunning>(one.id);
        await played.executor.add(two.order);
        await isNoting.future;
        valve.open();
        await one.requireWhole(await played.until<StateDone>(one.id));
        await aWhile(50);
        gate.complete();
        // Two that write one journal would have ended as "no access".
        await two.requireWhole(await played.until<StateDone>(two.id));
      },
    );

    test('and one that counts a line that has just gone, is asked again '
        'before a link counts as dead', () async {
      await stage.close();
      // Long enough for a busy computer.
      stage = await EngineStage.open(
        limits: const EngineLimits(companyLingers: Duration(seconds: 1)),
      );
      final [one, two] = [CaseFilm(stage, 1), CaseFilm(stage, 2)];
      stage.server
        ..at(one.path, [SendFilm(one.film)])
        ..at(two.path, [
          const SendStatus(403, when: _isFirst),
          SendFilm(two.film),
        ]);
      final played = await PlayedExecutor.on(
        stage,
        settings: caseSettings(filmsAtOnce: 1),
      );
      await played.executor.add(one.order);
      await played.executor.add(two.order);
      await one.requireWhole(await played.until<StateDone>(one.id));
      await two.requireWhole(await played.until<StateDone>(two.id));
      expect(two.asked, 2);
      // One that is dead is found out all the same.
      final three = CaseFilm(stage, 3);
      stage.server.at(three.path, [const SendStatus(403)]);
      await played.executor.add(three.order);
      final end = await played.until<StateStopped>(three.id);
      expect(end.reason, StopReason.refused);
      expect(three.asked, lessThanOrEqualTo(2));
    });

    test('holds no other site up', () async {
      final [busy, other] = [CaseFilm(stage, 1), CaseFilm(stage, 2)];
      stage.server
        ..at(busy.path, [const SendStatus(503, retryAfter: '600')])
        ..at(other.path, [SendFilm(other.film)]);
      final played = await PlayedExecutor.on(
        stage,
        settings: caseSettings(filmsAtOnce: 1),
      );
      await played.executor.add(busy.order);
      await played.until<StateWaiting>(busy.id);
      await played.executor.add(
        DownloadOrder(_withSite(other.recipe, 'other.example')),
      );
      await other.requireWhole(await played.until<StateDone>(other.id));
    });
  });

  group('a line that is cut', () {
    test('again and again, but always further: it arrives', () async {
      final film = CaseFilm(stage, 1, size: 200000);
      stage.server.at(film.path, [SendFilm(film.film, cutAfter: 15000)]);
      final played = await PlayedExecutor.on(stage);
      await played.executor.add(film.order);
      await film.requireWhole(await played.until<StateDone>(film.id));
      expect(film.asked, greaterThan(limitsTries));
      // The person hears nothing of it.
      expect(played.toldOf(film.id).whereType<StateWaiting>(), isEmpty);
      expect(played.toldOf(film.id).whereType<StateStarting>(), hasLength(1));
    });

    test('and rests before the next one: meanwhile it is not said to be as '
        'fast as before', () async {
      await stage.close();
      stage = await EngineStage.open(
        limits: const EngineLimits(
          cutPause: Duration(minutes: 5),
          cutPauseMost: Duration(minutes: 5),
          tickEvery: Duration(milliseconds: 50),
          speedOver: Duration(seconds: 1),
          timeLeftAfter: Duration.zero,
        ),
      );
      final film = CaseFilm(stage, 1, size: 800000);
      final valve = Valve();
      stage.server.at(film.path, [
        SendFilm(film.film, cutAfter: 600000, stretch: 4000, valve: valve.next),
      ]);
      final played = await PlayedExecutor.on(stage);
      played.executor.ticks(wanted: true);
      await played.executor.add(film.order);
      StateRunning? running() => switch (played.states[film.id]) {
        final StateRunning state => state,
        _ => null,
      };
      final drip = Timer.periodic(
        const Duration(milliseconds: 30),
        (_) => valve.let(),
      );
      addTearDown(drip.cancel);
      await played.waitUntil(
        () => (running()?.speed ?? 0) > 0 && running()?.timeLeft != null,
        'it arrives, and says how fast',
      );
      valve.open();
      await played.waitUntil(
        () => running()?.speed == 0 && running()?.timeLeft == null,
        'nothing arrives, and it says so',
      );
      expect(running()!.bytes, 600000);
      expect(film.asked, 1);
    });

    test('and whose part opens slowly after it: what had arrived is told all '
        'the while', () async {
      await stage.close();
      stage = await EngineStage.open(
        limits: const EngineLimits(
          cutPause: Duration(milliseconds: 10),
          tickEvery: Duration(milliseconds: 20),
        ),
      );
      final film = CaseFilm(stage, 1, size: 200000);
      stage.server.at(film.path, [
        SendFilm(film.film, cutAfter: 120000, when: Asked.first()),
        SendFilm(film.film),
      ]);
      final played = await PlayedExecutor.on(stage);
      final opens = Completer<void>();
      var opened = 0;
      stage.disk.onStep = (step, path) async {
        if (step == DiskStep.open &&
            path.contains('/.parts/') &&
            played.states[film.id] is StateRunning) {
          opened++;
          await opens.future;
        }
      };
      played.executor.ticks(wanted: true);
      await played.executor.add(film.order);
      await played.waitUntil(() => opened > 0, 'its part is opened again');
      played.told.clear();
      await aWhile(200);
      for (final state in [
        played.states[film.id],
        for (final event in played.told) event.state,
      ]) {
        expect((state! as StateRunning).bytes, 120000);
        expect(state.total, 200000);
      }
      opens.complete();
      await film.requireWhole(await played.until<StateDone>(film.id));
    });

    test('without getting further, eight times: it has failed', () async {
      final film = CaseFilm(stage, 1);
      stage.server.at(film.path, [
        SendFilm(film.film, cutAfter: 30000, when: Asked.first()),
        const HangsUp(),
      ]);
      final played = await PlayedExecutor.on(stage);
      await played.executor.add(film.order);
      final end = await played.until<StateStopped>(film.id);
      expect(end.reason, StopReason.busy);
      expect(end.bytes, 30000);
      expect(film.asked, 1 + limitsTries * _requestsOfATry);
      await aWhile(20);
      expect(journalOf(film).phase, JournalPhase.stopped);
      expect(journalOf(film).stoppedBy, StopReason.busy);
    });

    test('counts over a new start', () async {
      final film = CaseFilm(stage, 1);
      stage.server.at(film.path, [const HangsUp()]);
      var played = await PlayedExecutor.on(stage);
      await played.executor.add(film.order);
      await played.waitUntil(
        () => film.asked >= 5 * _requestsOfATry,
        'five tries',
      );
      await aWhile(30);
      await stage.kill();
      expect(journalOf(film).tries, greaterThanOrEqualTo(4));
      played = await PlayedExecutor.on(stage);
      expect(played.found[film.id], isA<StateWaiting>());
      await played.until<StateStopped>(film.id);
      expect(
        film.asked,
        inInclusiveRange(
          limitsTries * _requestsOfATry,
          (limitsTries + 1) * _requestsOfATry,
        ),
      );
    });
  });

  test('how fast it is counts from when somebody looks', () async {
    await stage.close();
    stage = await EngineStage.open(
      limits: const EngineLimits(tickEvery: Duration(milliseconds: 50)),
    );
    final film = CaseFilm(stage, 1, size: 200000);
    final valve = Valve();
    stage.server.at(film.path, [
      SendFilm(film.film, stretch: 4000, valve: valve.next),
    ]);
    final played = await PlayedExecutor.on(stage);
    played.executor.ticks(wanted: true);
    await played.executor.add(film.order);
    valve.let(20);
    await played.until<StateRunning>(film.id);
    await aWhile(200);
    played.executor.ticks(wanted: false);
    // It stands still for as long as nobody looks.
    await aWhile(1200);
    played.told.clear();
    played.executor.ticks(wanted: true);
    await aWhile(300);
    final speeds = [
      for (final event in played.told)
        if (event.state case final StateRunning state when event.isTick)
          state.speed,
    ];
    expect(speeds, everyElement(isNull));
    valve.open();
    await film.requireWhole(await played.until<StateDone>(film.id));
  });

  group('the network', () {
    test('is gone for long, which costs no try, and comes back', () async {
      final film = CaseFilm(stage, 1);
      stage.server.at(film.path, [
        SendFilm(film.film, cutAfter: 30000, when: Asked.first()),
        const HangsUp(),
      ]);
      final played = await PlayedExecutor.on(stage);
      await played.executor.add(film.order);
      played.executor.network(isThere: false);
      final waiting = await played.until<StateWaiting>(film.id);
      expect(waiting.reason, WaitReason.noNetwork);
      expect(waiting.bytes, 30000);
      await played.waitUntil(() => film.asked > 12, 'more tries than count');
      expect(played.states[film.id], isA<StateWaiting>());
      expect(journalOf(film).tries, 0);

      stage.server.at(film.path, [SendFilm(film.film)]);
      played.executor.network(isThere: true);
      await film.requireWhole(await played.until<StateDone>(film.id));
      expect(stage.looks, 0, reason: 'The system had said it.');
    });

    test('comes back: one that waits is asked for at once', () async {
      await stage.close();
      stage = await EngineStage.open(
        limits: const EngineLimits(cutPause: Duration(milliseconds: 10)),
      );
      final film = CaseFilm(stage, 1);
      stage.server.at(film.path, [const HangsUp()]);
      final engine = await stage.start(caseSettings(), hasNetwork: false);
      final told = <ExecutorEvent>[];
      engine.events.listen(told.add);
      await engine.attach();
      await engine.add(film.order);
      await _until(() => told.lastOrNull?.state is StateWaiting);
      stage.server.at(film.path, [SendFilm(film.film)]);
      engine.network(isThere: true);
      // In two minutes it would have looked by itself.
      await _until(() => told.last.state is StateDone);
    });

    test('is there without internet: it waits, and is no fault', () async {
      final film = CaseFilm(stage, 1);
      stage.hasInternet = false;
      stage.server.at(film.path, [const HangsUp()]);
      final played = await PlayedExecutor.on(stage);
      await played.executor.add(film.order);
      final waiting = await played.until<StateWaiting>(film.id);
      expect(waiting.reason, WaitReason.noNetwork);
      await aWhile(200);
      expect(journalOf(film).tries, 0);
      expect(stage.looks, greaterThan(1));

      // For more than a day, and the site stays dead: those who were asked may
      // be blocked where the person lives. Then it counts.
      final end = await played.until<StateStopped>(film.id);
      expect(end.reason, StopReason.busy);
    });

    test('several that fail together ask once whether it is there', () async {
      final films = [for (var i = 0; i < 3; i++) CaseFilm(stage, i)];
      final gate = Completer<void>();
      for (final film in films) {
        stage.server.at(film.path, [_HangsUpAfter(gate.future)]);
      }
      stage.hasInternet = false;
      final played = await PlayedExecutor.on(stage);
      await [for (final film in films) played.executor.add(film.order)].wait;
      await played.waitUntil(() => stage.server.requests.length == 3, 'three');
      final look = Completer<void>();
      stage.lookTakes = look.future;
      gate.complete();
      await played.waitUntil(
        () => stage.server.requests.length == 3 * _requestsOfATry,
        'all three have failed',
      );
      await aWhile(50);
      expect(stage.looks, 1);
      look.complete();
      for (final film in films) {
        await played.until<StateWaiting>(film.id);
      }
    });

    test('is another one: a line that stands still is given up', () async {
      final [stuck, runs] = [
        CaseFilm(stage, 1),
        CaseFilm(stage, 2, size: 400000),
      ];
      final gate = Valve()..let(4);
      stage.server
        ..at(stuck.path, [
          SendFilm(
            stuck.film,
            stretch: 8000,
            valve: gate.next,
            when: Asked.first(),
          ),
          SendFilm(stuck.film),
        ])
        ..at(runs.path, [
          SendFilm(
            runs.film,
            stretch: 4000,
            valve: () => Future.delayed(const Duration(milliseconds: 5)),
          ),
        ]);
      final played = await PlayedExecutor.on(stage);
      await played.executor.add(stuck.order);
      await played.executor.add(runs.order);
      await played.until<StateRunning>(runs.id);
      await played.waitUntil(() => gate.waiting == 1, 'it stands still');
      played.executor.network(isThere: true);
      await stuck.requireWhole(await played.until<StateDone>(stuck.id));
      expect(stuck.asked, 2);
      await runs.requireWhole(await played.until<StateDone>(runs.id));
      expect(runs.asked, 1, reason: 'It was arriving.');
      expect(
        played.toldOf(stuck.id).whereType<StateWaiting>(),
        isEmpty,
        reason: 'It is no fault, and nobody has to hear of it.',
      );
    });
  });

  group('orders', () {
    test('of one film wait for each other, and for no other film', () async {
      final [held, free] = [CaseFilm(stage, 1), CaseFilm(stage, 2)];
      for (final film in [held, free]) {
        stage.server.at(film.path, [SendFilm(film.film)]);
      }
      final played = await PlayedExecutor.on(stage);
      final gate = Completer<void>();
      stage.disk.onStep = (step, path) async {
        if (path.contains(held.id)) await gate.future;
      };
      var isAnswered = false;
      final both = [
        played.executor.add(held.order),
        played.executor.pause(held.id).whenComplete(() => isAnswered = true),
      ].wait;
      await played.executor.add(free.order);
      await free.requireWhole(await played.until<StateDone>(free.id));
      expect(isAnswered, isFalse);
      gate.complete();
      await both;
      expect(played.states[held.id], isA<StatePaused>());
    });

    test('a pause is answered when the files are closed', () async {
      final film = CaseFilm(stage, 1);
      final gate = Valve()..let(5);
      stage.server.at(film.path, [
        SendFilm(film.film, stretch: 4000, valve: gate.next),
      ]);
      final played = await PlayedExecutor.on(stage);
      await played.executor.add(film.order);
      await played.until<StateRunning>(film.id);
      await played.waitUntil(() => gate.waiting == 1, 'its part has come');
      await played.executor.pause(film.id);
      final steps = stage.disk.steps;
      // What it says is safe: all of it outlives a power cut now.
      final said = played.states[film.id]!.bytes;
      stage.disk.powerCut();
      expect(journalOf(film).have.bytes, said);
      expect(journalOf(film).phase, JournalPhase.paused);
      await aWhile();
      expect(stage.disk.steps, steps);
    });

    test('a film removed while it gets its name is told as done first, since '
        'only the app may delete it', () async {
      final film = CaseFilm(stage, 1);
      stage.server.at(film.path, [SendFilm(film.film)]);
      final played = await PlayedExecutor.on(stage);
      final (reached, goOn) = (Completer<void>(), Completer<void>());
      stage.disk.onStep = (step, path) async {
        if (step != DiskStep.rename || path != film.place) return;
        reached.complete();
        await goOn.future;
      };
      await played.executor.add(film.order);
      await reached.future;
      final removed = played.executor.remove(film.id);
      goOn.complete();
      await removed;
      final last = played.told.last;
      expect(last.id, film.id);
      await film.requireWhole(last.state as StateDone);
      expect(await stage.list(), [film.place]);
      // It keeps its word until it is told to forget it.
      expect((await played.executor.attach())[film.id], isA<StateDone>());
      await played.executor.forget(film.id);
      expect(await played.executor.attach(), isEmpty);
    });

    test(
      'a film removed after a kill between its name and the last word of its '
      'journal is told as done, and stays',
      () async {
        final film = CaseFilm(stage, 1);
        stage.server.at(film.path, [SendFilm(film.film)]);
        final played = await PlayedExecutor.on(stage);
        final reached = Completer<void>();
        var isNamed = false;
        stage.disk.onStep = (step, path) async {
          if (isNamed && !reached.isCompleted) {
            reached.complete();
            throw const DiskException(DiskTrouble.other);
          }
          isNamed |= step == DiskStep.rename && path == film.place;
        };
        await played.executor.add(film.order);
        await reached.future;
        stage.disk.onStep = null;
        await stage.kill();
        expect(await stage.list(), [film.place]);

        final again = await PlayedExecutor.on(stage);
        await again.executor.remove(film.id);
        final last = again.told.last;
        expect(last.id, film.id);
        await film.requireWhole(last.state as StateDone);
        expect((await again.executor.attach())[film.id], isA<StateDone>());
        await stage.kill();
        final third = await PlayedExecutor.on(stage);
        expect(third.found[film.id], isA<StateDone>());
        await third.executor.forget(film.id);
        expect(await third.executor.attach(), isEmpty);
        expect(await stage.list(), [film.place]);
      },
    );

    test('the same one twice changes nothing', () async {
      final film = CaseFilm(stage, 1);
      final gate = Valve()..let(5);
      stage.server.at(film.path, [
        SendFilm(film.film, stretch: 4000, valve: gate.next),
      ]);
      final played = await PlayedExecutor.on(stage);
      await played.executor.add(film.order);
      await played.until<StateRunning>(film.id);
      await played.executor.add(film.order);
      expect(played.states[film.id], isA<StateRunning>());
      gate.open();
      await film.requireWhole(await played.until<StateDone>(film.id));
      expect(film.asked, 1);
    });

    test('that the engine has no room for are answered with why', () async {
      final film = CaseFilm(stage, 1);
      final played = await PlayedExecutor.on(stage);
      stage.disk.room = 0;
      await expectLater(
        played.executor.add(film.order),
        throwsA(
          isA<DiskException>().having(
            (error) => error.trouble,
            'trouble',
            DiskTrouble.noSpace,
          ),
        ),
      );
      stage.disk.room = 1 << 30;
      stage.server.at(film.path, [SendFilm(film.film)]);
      await played.executor.add(film.order);
      await film.requireWhole(await played.until<StateDone>(film.id));
    });

    test('before it is attached are refused', () async {
      final executor = await stage.start(caseSettings());
      await expectLater(
        executor.add(CaseFilm(stage, 1).order),
        throwsStateError,
      );
    });
  });

  group('several connections', () {
    test('are 16 in all, and each film has one at least', () async {
      final films = [
        for (var i = 0; i < 3; i++) CaseFilm(stage, i, size: 900000),
      ];
      final gate = Valve();
      for (final film in films) {
        stage.server.at(film.path, [
          SendFilm(film.film, stretch: 8000, valve: gate.next),
        ]);
      }
      int open() => stage.server.requests.where((it) => !it.isOver).length;
      final played = await PlayedExecutor.on(
        stage,
        settings: caseSettings(connections: 8),
      );
      var most = 0;
      final watch = Timer.periodic(const Duration(milliseconds: 1), (_) {
        if (open() > most) most = open();
        // Slowly, until all lines are there: a busy computer opens them late.
        if (gate.waiting > 0) gate.let(most < 16 ? 1 : gate.waiting);
      });
      addTearDown(watch.cancel);
      for (final film in films) {
        await played.executor.add(film.order);
      }
      for (final film in films) {
        await film.requireWhole(await played.until<StateDone>(film.id));
      }
      // One that is being closed can still stand open at the server's side.
      expect(most, inInclusiveRange(16, 19));
      for (final film in films) {
        expect(film.asked, greaterThan(1));
      }
    });
  });

  group('what nobody has thought of', () {
    test('stops one film alone, after three times', () async {
      final [bad, good] = [CaseFilm(stage, 1), CaseFilm(stage, 2)];
      for (final film in [bad, good]) {
        stage.server.at(film.path, [SendFilm(film.film)]);
      }
      final played = await PlayedExecutor.on(stage);
      stage.disk.onStep = (step, path) async {
        if (step == DiskStep.write && path.contains('${bad.id}.')) {
          throw StateError('nobody has thought of this');
        }
      };
      await played.executor.add(bad.order);
      await played.executor.add(good.order);
      final end = await played.until<StateStopped>(bad.id);
      expect(end.reason, StopReason.other);
      expect(bad.asked, 3);
      await good.requireWhole(await played.until<StateDone>(good.id));
      // Its type and where it was, and nothing that it says itself.
      expect(stage.faults, hasLength(3));
      expect(stage.faults.toSet(), {
        matches(RegExp(r'^StateError at [\w/]+\.dart:\d+$')),
      });

      stage.disk.onStep = null;
      await played.executor.add(bad.order);
      await bad.requireWhole(await played.until<StateDone>(bad.id));
    });

    for (final (name, isTheRuns) in [
      ('that nobody waited for', false),
      ('beside one that ends the run', true),
    ]) {
      test('and an error $name, stops it as well', () async {
        final [bad, good] = [CaseFilm(stage, 1), CaseFilm(stage, 2)];
        for (final film in [bad, good]) {
          stage.server.at(film.path, [SendFilm(film.film, stretch: 1000)]);
        }
        final played = await PlayedExecutor.on(stage);
        var strays = 0;
        stage.disk.onStep = (step, path) async {
          // Before anything has arrived. A film that gets further goes on.
          final isIts = isTheRuns
              ? step == DiskStep.write
              : step == DiskStep.make || step == DiskStep.open;
          if (!isIts || path != bad.recipe.part) return;
          strays++;
          unawaited(Future<void>.error(StateError('stray')));
          if (isTheRuns) throw StateError('nobody has thought of this');
        };
        await played.executor.add(bad.order);
        await played.executor.add(good.order);
        final end = await played.until<StateStopped>(bad.id);
        expect(end.reason, StopReason.other);
        expect(strays, 3);
        await good.requireWhole(await played.until<StateDone>(good.id));
      });
    }

    test('counts anew when the film got further', () async {
      // It is written in ten pieces, and each of the first seven ends its run.
      final film = CaseFilm(stage, 1, size: 2500000);
      stage.server.at(film.path, [
        // At once Linux takes all of it, and a run writes what has come before it
        // ends.
        SendFilm(
          film.film,
          valve: () => Future.delayed(const Duration(milliseconds: 10)),
        ),
      ]);
      final played = await PlayedExecutor.on(stage);
      var faults = 0;
      stage.disk.onStep = (step, path) async {
        if (step != DiskStep.write || path != film.recipe.part) return;
        if (faults >= 7) return;
        faults++;
        unawaited(Future<void>.error(StateError('stray')));
      };
      await played.executor.add(film.order);
      await film.requireWhole(await played.until<StateDone>(film.id));
      expect(faults, 7);
      expect(film.asked, greaterThan(3));
    });

    test('at which the engine has died too often, that has failed', () async {
      final film = CaseFilm(stage, 1);
      stage.server.at(film.path, [const SaysNothing()]);
      var played = await PlayedExecutor.on(stage);
      await played.executor.add(film.order);
      await played.waitUntil(() => film.asked == 1, 'it was asked for');
      await stage.kill();
      final executor = await stage.start(caseSettings(), givenUp: {film.id});
      final found = await executor.attach();
      expect(
        found[film.id],
        isA<StateStopped>().having((it) => it.reason, 'why', StopReason.other),
      );
      await aWhile(50);
      expect(film.asked, 1);
      expect(journalOf(film).phase, JournalPhase.stopped);
      // Nothing that a new start would bring back.
      await stage.kill();
      played = await PlayedExecutor.on(stage);
      expect(played.found[film.id], isA<StateStopped>());
    });
  });

  group('what is there', () {
    test('and was written by a newer app is left alone', () async {
      final film = CaseFilm(stage, 1);
      final gate = Valve()..let(5);
      stage.server.at(film.path, [
        SendFilm(film.film, stretch: 4000, valve: gate.next),
      ]);
      var played = await PlayedExecutor.on(stage);
      await played.executor.add(film.order);
      await played.until<StateRunning>(film.id);
      await played.executor.pause(film.id);
      await stage.kill();
      final file = await stage.disk.open(journalPath(film.id), create: true);
      await file.cutTo(0);
      await file.write(0, utf8.encode('{"version":99}'));
      await file.close();

      played = await PlayedExecutor.on(stage);
      expect(played.found[film.id], isA<StateStopped>());
      final files = stage.disk.paths;
      await played.executor.add(film.order);
      expect(played.states[film.id], isA<StateStopped>());
      await aWhile(50);
      expect(stage.disk.paths, files);
      expect(film.asked, 1);
      // Only the person can throw it away.
      await played.executor.remove(film.id);
      expect(await stage.list(), isEmpty);
    });

    test('without a recipe is not known, and comes with a new order', () async {
      final film = CaseFilm(stage, 1);
      stage.server.at(film.path, [
        SendFilm(film.film, cutAfter: 30000, when: Asked.first()),
        SendFilm(film.film),
      ]);
      var played = await PlayedExecutor.on(stage);
      played.executor.network(isThere: false);
      await played.executor.add(film.order);
      await played.until<StateRunning>(film.id);
      await played.waitUntil(() => film.asked == 1, 'it was asked for');
      await played.executor.pause(film.id);
      await stage.kill();
      await stage.disk.delete(recipePath(film.id));
      played = await PlayedExecutor.on(stage);
      expect(played.found, isEmpty);
      await played.executor.add(film.order);
      await film.requireWhole(await played.until<StateDone>(film.id));
    });

    test('and is ordered to another folder begins there anew, and leaves no '
        'part behind', () async {
      final film = CaseFilm(stage, 1);
      final gate = Valve()..let(5);
      stage.server.at(film.path, [
        SendFilm(
          film.film,
          stretch: 4000,
          valve: gate.next,
          when: Asked.first(),
        ),
        SendFilm(film.film),
      ]);
      final played = await PlayedExecutor.on(stage);
      await played.executor.add(film.order);
      await played.waitUntil(
        () => (played.states[film.id]?.bytes ?? 0) > 0,
        'something has arrived',
      );
      await played.executor.pause(film.id);
      expect(stage.disk.paths, contains(film.recipe.part));

      final folder = p.join(stage.films, 'Elsewhere');
      await stage.disk.makeFolder(folder, below: stage.films);
      final there = Recipe.fromPlain({
        ...film.recipe.toPlain(),
        'target': p.join(folder, film.title),
        'part': partPath((
          folder: folder,
          installation: 'com.example.app-0123456789ab',
          id: film.id,
        )),
      });
      await played.executor.add(DownloadOrder(there));
      final done = await played.until<StateDone>(film.id);
      expect(done.path, p.join(folder, '${film.title}.mp4'));
      expect(stage.disk.contentOf(done.path), film.film.bytes(0));
      expect(stage.disk.paths, isNot(contains(film.recipe.part)));
    });

    for (final trouble in [DiskTrouble.gone, DiskTrouble.refused]) {
      test(
        'and is ordered to another folder begins there, though the old drive '
        'says "${trouble.name}"',
        () async {
          final film = CaseFilm(stage, 1);
          final gate = Valve()..let(5);
          stage.server.at(film.path, [
            SendFilm(
              film.film,
              stretch: 4000,
              valve: gate.next,
              when: Asked.first(),
            ),
            SendFilm(film.film),
          ]);
          final played = await PlayedExecutor.on(stage);
          await played.executor.add(film.order);
          await played.waitUntil(
            () => (played.states[film.id]?.bytes ?? 0) > 0,
            'something has arrived',
          );
          await played.executor.pause(film.id);
          final folder = p.join(stage.films, 'Elsewhere');
          await stage.disk.makeFolder(folder, below: stage.films);
          stage.disk.refuseNext(DiskStep.delete, trouble, ending: '.part');
          await played.executor.add(
            DownloadOrder(
              Recipe.fromPlain({
                ...film.recipe.toPlain(),
                'target': p.join(folder, film.title),
                'part': partPath((
                  folder: folder,
                  installation: 'com.example.app-0123456789ab',
                  id: film.id,
                )),
              }),
            ),
          );
          final done = await played.until<StateDone>(film.id);
          expect(done.path, p.join(folder, '${film.title}.mp4'));
          // What it has left goes when the drive is swept.
          expect(await EngineFolder(stage.disk, engine).away(), {
            film.id: film.recipe.place.folder,
          });
        },
      );
    }

    test('belongs to one copy of the app', () async {
      stage.disk.lockedByAnother = true;
      final executor = await stage.start(caseSettings());
      await expectLater(executor.attach(), throwsA(isA<ExecutorInUse>()));
    });

    test(
      'is safe when it is closed, and goes on with the next start',
      () async {
        final films = [for (var i = 0; i < 4; i++) CaseFilm(stage, i)];
        // One for each: the first film would take what is let through for all.
        final gates = [for (final _ in films) Valve()..let(4)];
        for (final (i, film) in films.indexed) {
          stage.server.at(film.path, [
            SendFilm(film.film, stretch: 4000, valve: gates[i].next),
          ]);
        }
        var played = await PlayedExecutor.on(stage);
        for (final film in films) {
          await played.executor.add(film.order);
        }
        await played.waitUntil(
          () => gates.where((gate) => gate.waiting == 1).length == 3,
          'they stand still',
        );
        // What has only been sent isn't there yet.
        for (final film in films.take(3)) {
          await played.until<StateRunning>(film.id);
        }
        await played.executor.close();
        stage.disk.powerCut();
        for (final film in films.take(3)) {
          expect(journalOf(film).phase, JournalPhase.going);
          expect(journalOf(film).have.bytes, greaterThan(0));
          stage.server.at(film.path, [SendFilm(film.film)]);
        }
        stage.server.at(films.last.path, [SendFilm(films.last.film)]);
        played = await PlayedExecutor.on(stage);
        for (final film in films) {
          await film.requireWhole(await played.until<StateDone>(film.id));
        }
        expect(p.isWithin(engine, journalPath(films.first.id)), isTrue);
      },
    );

    test('and has nothing to go on with is at rest', () async {
      final film = CaseFilm(stage, 1);
      final gate = Valve();
      stage.server.at(film.path, [SendFilm(film.film, valve: gate.next)]);
      final played = await PlayedExecutor.on(stage);
      await aWhile(20);
      expect(stage.rests, [true]);
      await played.executor.add(film.order);
      await aWhile(20);
      expect(stage.rests, [true, false]);
      gate.open();
      await played.until<StateDone>(film.id);
      await aWhile(20);
      expect(stage.rests, [true, false, true]);
    });
  });

  test('200 that wait cost no more than ten', () async {
    final films = [for (var i = 0; i < 200; i++) CaseFilm(stage, i, size: 500)];
    for (final film in films) {
      stage.server.at(film.path, [SendFilm(film.film)]);
    }
    final played = await PlayedExecutor.on(stage);
    await [for (final film in films) played.executor.add(film.order)].wait;
    await played.waitUntil(
      () => played.states.values.whereType<StateDone>().length == 200,
      'all of them',
    );
    expect(stage.server.requests, hasLength(200));
  });
}

/// How often one is tried that gets no further.
final int limitsTries = quickLimits.triesMost;

bool _isFirst(ServedRequest request) => request.number == 0;

Recipe _withSite(Recipe recipe, String site) =>
    Recipe.fromPlain({...recipe.toPlain(), 'site': site});

Future<void> _until(bool Function() isSo) async {
  for (var i = 0; i < 1000 && !isSo(); i++) {
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
  expect(isSo(), isTrue);
}

/// A site that hangs up before it has answered is asked once more at once: it
/// may have been a line that was closed for being idle (`Asker`).
const int _requestsOfATry = 2;

/// Takes the request, and cuts the line when a test says so.
final class _HangsUpAfter extends ServerStep {
  const _HangsUpAfter(this.until);

  final Future<void> until;

  @override
  Future<void> answer(Answer to) => Future.any([until, to.closing]);
}
