// The engine in an isolate of its own, on a real disk (plan 5B, R3): its life,
// its deaths, and that it does what every executor does.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:path/path.dart' as p;
import 'package:sky_downloads/sky_downloads.dart';
import 'package:sky_downloads/testing.dart';
import 'package:test/test.dart';

import 'support/dart_program.dart';
import 'support/engine_stage.dart' show quickLimits;

const _limits = EngineLimits(
  compareBytes: 2000,
  cutPause: Duration(milliseconds: 10),
  busyWaits: [Duration(milliseconds: 50)],
  noNetworkAgain: Duration(milliseconds: 50),
  noInternetWaits: [Duration(milliseconds: 50)],
  isolateStays: Duration(milliseconds: 300),
);

/// Whoever has the engine: an isolate that a test can kill, with one film.
Future<void> _owner(List<Object?> message) async {
  final [begun as SendPort, folder as String, order] = message;
  final executor = IsolateExecutor(
    folder: folder,
    settings: caseSettings(),
    limits: _limits,
    witnesses: const [],
    onFault: (_) {},
  );
  await executor.attach();
  await executor.add(DownloadOrder.fromPlain(order));
  begun.send(null);
}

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

  group('as every executor:', () {
    for (final each in executorCases) {
      test(each.name, () => each.run(stage));
    }
  });

  group('its isolate', () {
    // On Android an app's screen can go while another one lives: then the
    // process stays, and with it whatever Flutter doesn't end. The next engine
    // would write into the same part.
    test('ends when its owner is killed, and the next one goes on', () async {
      final film = CaseFilm(stage, 1);
      final gate = slowly(film);
      final begun = ReceivePort(), gone = ReceivePort();
      final owner = await Isolate.spawn(_owner, [
        begun.sendPort,
        stage.engine,
        film.order.toPlain(),
      ], onExit: gone.sendPort);
      await begun.first;
      await _until(() => gate.waiting > 0);
      owner.kill(priority: Isolate.immediate);
      await gone.first;
      await aWhile(500);
      gate.open();
      await aWhile(1500);
      expect(await stage.list(), isNot(contains(film.place)));

      stage.server.at(film.path, [SendFilm(film.film)]);
      final executor = await stage.start(caseSettings());
      final told = <ExecutorEvent>[];
      executor.events.listen(told.add);
      final found = await executor.attach();
      expect(found.keys, [film.id]);
      await _until(() => told.any((it) => it.state is StateDone));
      await film.requireWhole(told.last.state as StateDone);
    });

    test('begins with the first order, and ends a while after it', () async {
      final film = CaseFilm(stage, 1);
      stage.server.at(film.path, [SendFilm(film.film)]);
      final executor = await stage.start(caseSettings());
      expect(executor.isAtHome, isFalse);
      await executor.attach();
      expect(executor.isAtHome, isTrue);
      await _until(() => !executor.isAtHome);

      // It comes back with the next one, and stays as long as it is needed.
      final told = <ExecutorEvent>[];
      executor.events.listen(told.add);
      await executor.add(film.order);
      await _until(() => told.lastOrNull?.state is StateDone);
      await _until(() => !executor.isAtHome);
      final found = await executor.attach();
      await film.requireWhole(found[film.id]! as StateDone);
    });

    test('that is woken by a removal does not say what it knew before: by now '
        "another one's film can lie there", () async {
      final film = CaseFilm(stage, 1);
      stage.server.at(film.path, [SendFilm(film.film)]);
      final executor = await stage.start(caseSettings());
      final told = <ExecutorEvent>[];
      executor.events.listen(told.add);
      await executor.add(film.order);
      await _until(() => told.lastOrNull?.state is StateDone);
      final done = told.last.state as StateDone;
      await _until(() => !executor.isAtHome);
      final others = File(done.path)..writeAsStringSync('of another one');

      told.clear();
      await executor.remove(film.id);
      expect(told, isEmpty);
      await executor.forget(film.id);
      expect(others.readAsStringSync(), 'of another one');
      expect(await executor.attach(), isEmpty);
    });

    test('loses no order that comes while it goes', () async {
      final executor = await stage.start(caseSettings());
      await executor.attach();
      for (var i = 0; i < 24; i++) {
        await aWhile(_limits.isolateStays.inMilliseconds - 12 + i);
        await executor.pause('v3-nobody').timeout(const Duration(seconds: 10));
      }
    });

    test('knows what was said before it was there', () async {
      final films = [for (var i = 0; i < 3; i++) CaseFilm(stage, i)];
      final gates = [for (final film in films) slowly(film)];
      final executor = await stage.start(caseSettings());
      final told = <ExecutorEvent>[];
      executor.events.listen(told.add);
      final orders = [for (final film in films) executor.add(film.order)];
      // It is being started.
      executor
        ..configure(caseSettings(filmsAtOnce: 1))
        ..ticks(wanted: true);
      await orders.wait;
      await _until(() => told.any((event) => event.isTick));
      await aWhile();
      expect(stage.server.requests, hasLength(1));
      for (final gate in gates) {
        gate.open();
      }
      await _until(
        () => told.where((event) => event.state is StateDone).length == 3,
      );
    });

    test('stays while something is to go on', () async {
      final film = CaseFilm(stage, 1);
      final gate = slowly(film);
      final played = await PlayedExecutor.on(stage);
      await played.executor.add(film.order);
      await played.until<StateRunning>(film.id);
      await aWhile(_limits.isolateStays.inMilliseconds * 2);
      expect(stage.executor.isAtHome, isTrue);
      expect(film.asked, 1);
      gate.open();
      await film.requireWhole(await played.until<StateDone>(film.id));
    });
  });

  test('that a film needs the line it hears before it is there, and once more '
      'when it has died', () async {
    final film = CaseFilm(stage, 1);
    final gate = slowly(film);
    final played = await PlayedExecutor.on(stage);
    await _until(() => !stage.executor.isAtHome);
    final madeWay = <bool>[];
    played.executor
      ..madeWay.listen(madeWay.add)
      ..makeWay(wanted: true);
    await played.executor.add(film.order);
    await aWhile(200);
    expect(film.asked, 0);
    expect(played.states[film.id], isA<StateQueued>());
    // It waits for its turn, and has left no line.
    expect(madeWay, isEmpty);

    played.executor.makeWay(wanted: false);
    await played.until<StateRunning>(film.id);
    played.executor.makeWay(wanted: true);
    await _until(() => madeWay.length == 1);
    stage.executor.die(isByError: false);
    await _until(() => madeWay.length == 2);
    gate.open();
    // The next one is there, and knows it before it starts anything.
    await _until(() => played.states[film.id] is StateQueued);
    await aWhile(300);
    expect(stage.executor.isAtHome, isTrue);
    expect(film.asked, 1);
    // One that had begun first, and heard it then, would have left its line.
    expect(madeWay, [true, false]);
    played.executor.makeWay(wanted: false);
    await film.requireWhole(await played.until<StateDone>(film.id));
  });

  test('when it dies while they come back, the next one goes on with all of '
      'them', () async {
    final films = [CaseFilm(stage, 1), CaseFilm(stage, 2)];
    final gates = [for (final film in films) slowly(film)];
    final played = await PlayedExecutor.on(stage);
    for (final film in films) {
      await played.executor.add(film.order);
      await played.until<StateRunning>(film.id);
    }
    played.executor.makeWay(wanted: true);
    for (final film in films) {
      await played.until<StateQueued>(film.id);
    }
    played.executor.makeWay(wanted: false);
    // The other one comes half a minute later.
    await _until(() => films.first.asked == 2);
    expect(films.last.asked, 1);
    for (final gate in gates) {
      gate.open();
    }
    stage.executor.die(isByError: false);
    for (final film in films) {
      await film.requireWhole(await played.until<StateDone>(film.id));
    }
  });

  group('when it dies', () {
    for (final isByError in [false, true]) {
      final how = isByError ? 'by an error' : 'without a word';
      test('$how, its film goes on by itself', () async {
        final [film, paused] = [CaseFilm(stage, 1), CaseFilm(stage, 2)];
        slowly(film);
        slowly(paused);
        final played = await PlayedExecutor.on(stage);
        for (final each in [paused, film]) {
          await played.executor.add(each.order);
          await played.until<StateRunning>(each.id);
        }
        await played.executor.pause(paused.id);
        stage.executor.die(isByError: isByError);
        stage.server.at(film.path, [SendFilm(film.film)]);
        await film.requireWhole(await played.until<StateDone>(film.id));
        expect(played.states[paused.id], isA<StatePaused>());
        expect(film.asked, 2);
        expect(paused.asked, 1);
        expect(stage.faults, [
          if (isByError)
            matches(RegExp(r'^StateError at isolate_executor\.dart:\d+$')),
        ]);
      });

      test('$how, what was ordered is done by the next one', () async {
        final film = CaseFilm(stage, 1);
        stage.server.at(film.path, [SendFilm(film.film)]);
        final played = await PlayedExecutor.on(stage);
        final answer = played.executor.add(film.order);
        stage.executor.die(isByError: isByError);
        await answer;
        await film.requireWhole(await played.until<StateDone>(film.id));
      });

      test('$how three times at one film, that one has failed', () async {
        final [bad, good] = [CaseFilm(stage, 1), CaseFilm(stage, 2)];
        stage.server
          ..at(bad.path, [const SaysNothing()])
          ..at(good.path, [SendFilm(good.film)]);
        final played = await PlayedExecutor.on(
          stage,
          settings: caseSettings(filmsAtOnce: 1),
        );
        await played.executor.add(bad.order);
        await played.executor.add(good.order);
        for (var deaths = 0; deaths < 3; deaths++) {
          await played.waitUntil(
            () =>
                bad.asked == deaths + 1 &&
                played.states[bad.id] is StateStarting,
            'it is asked for the ${deaths + 1}th time',
          );
          stage.executor.die(isByError: isByError);
        }
        final end = await played.until<StateStopped>(bad.id);
        expect(end.reason, StopReason.other);
        await good.requireWhole(await played.until<StateDone>(good.id));
        expect(bad.asked, 3);

        // The person wants it once more.
        stage.server.at(bad.path, [SendFilm(bad.film)]);
        await played.executor.add(bad.order);
        await bad.requireWhole(await played.until<StateDone>(bad.id));
      });
    }

    test('and can not come back, what was going on has stopped', () async {
      final film = CaseFilm(stage, 1);
      slowly(film);
      final played = await PlayedExecutor.on(stage);
      await played.executor.add(film.order);
      await played.until<StateRunning>(film.id);
      final above = Directory(p.dirname(stage.engine));
      final aside = '${above.path}-aside';
      above.renameSync(aside);
      stage.executor.die(isByError: true);
      final end = await played.until<StateStopped>(film.id);
      expect(end.reason, StopReason.other);
      expect(film.asked, 1);

      Directory(aside).renameSync(above.path);
      stage.server.at(film.path, [SendFilm(film.film)]);
      await played.executor.attach();
      await film.requireWhole(await played.until<StateDone>(film.id));
    });

    test('with nothing to do, it stays away', () async {
      final executor = await stage.start(caseSettings());
      await executor.attach();
      executor.die(isByError: false);
      await _until(() => !executor.isAtHome);
      await aWhile();
      expect(executor.isAtHome, isFalse);
      expect(await executor.attach(), isEmpty);
    });
  });

  group('its folder', () {
    test('belongs to one copy of the app', () async {
      final other = await Process.start(dartProgram, [
        p.join('test', 'support', 'second_copy.dart'),
        stage.engine,
      ]);
      final said = await other.stdout
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .first;
      expect(said, FolderHold.ours.name);
      final executor = await stage.start(caseSettings());
      await expectLater(executor.attach(), throwsA(isA<ExecutorInUse>()));
      await expectLater(
        executor.add(CaseFilm(stage, 1).order),
        throwsA(isA<ExecutorInUse>()),
      );
      await other.stdin.close();
      await other.exitCode;
      expect(await executor.attach(), isEmpty);
    });

    test('that can not be made is told with its reason', () async {
      final above = p.dirname(stage.engine);
      Directory(above).deleteSync();
      File(above).writeAsStringSync('no folder');
      final executor = await stage.start(caseSettings());
      await expectLater(executor.attach(), throwsA(isA<DiskException>()));
      File(above).deleteSync();
      Directory(above).createSync();
      expect(await executor.attach(), isEmpty);
    });

    test('is free when it was closed while it began', () async {
      final film = CaseFilm(stage, 1);
      stage.server.at(film.path, [SendFilm(film.film)]);
      final first = await stage.start(caseSettings());
      final answer = expectLater(first.add(film.order), throwsStateError);
      await first.close();
      await answer;
      final played = await PlayedExecutor.on(stage);
      await played.executor.add(film.order);
      await film.requireWhole(await played.until<StateDone>(film.id));
    });

    test('is free when it was closed', () async {
      final film = CaseFilm(stage, 1);
      slowly(film);
      var played = await PlayedExecutor.on(stage);
      await played.executor.add(film.order);
      await played.until<StateRunning>(film.id);
      await played.executor.close();
      await played.executor.close();
      expect(() => played.executor.pause(film.id), throwsStateError);
      stage.server.at(film.path, [SendFilm(film.film)]);
      played = await PlayedExecutor.on(stage);
      expect(played.found.keys, [film.id]);
      await film.requireWhole(await played.until<StateDone>(film.id));
    });
  });

  group('whether the internet is there', () {
    test('is asked of two others: with neither, it waits', () async {
      final film = CaseFilm(stage, 1);
      stage.server
        ..at(film.path, [const HangsUp()])
        ..at('/one', [const HangsUp()])
        ..at('/two', [const HangsUp()]);
      final played = await PlayedExecutor.on(stage);
      await played.executor.add(film.order);
      final waiting = await played.until<StateWaiting>(film.id);
      expect(waiting.reason, WaitReason.noNetwork);
      expect(stage.server.requestsAt('/one'), isNotEmpty);
      expect(stage.server.requestsAt('/two'), isNotEmpty);
    });

    test('and a hotel that answers for everybody is none', () async {
      final film = CaseFilm(stage, 1);
      stage.server
        ..at(film.path, [const HangsUp()])
        ..at('/one', [const SendText.page()])
        ..at('/two', [const SendText.page()]);
      final played = await PlayedExecutor.on(stage);
      await played.executor.add(film.order);
      final waiting = await played.until<StateWaiting>(film.id);
      expect(waiting.reason, WaitReason.noNetwork);
    });

    test('one that answers is enough: then it is the site', () async {
      final film = CaseFilm(stage, 1);
      stage.server
        ..at(film.path, [const HangsUp()])
        ..at('/one', [const SaysNothing()])
        ..at('/two', [const SendStatus(404)]);
      final played = await PlayedExecutor.on(stage);
      await played.executor.add(film.order);
      final waiting = await played.until<StateWaiting>(film.id);
      expect(waiting.reason, WaitReason.busy);
      final end = await played.until<StateStopped>(film.id);
      expect(end.reason, StopReason.busy);
      // They were asked for what they are, and with nothing of the film's.
      for (final path in ['/one', '/two']) {
        for (final request in stage.server.requestsAt(path)) {
          expect(request.headers, isNot(contains('cookie')));
          expect(request.headers, isNot(contains('referer')));
        }
      }
    });
  });

  test('its limits are those of the tests', () {
    // The cases above run with these, the ones on the forgetful disk with the
    // others. None of them may be the plan's by mistake.
    expect(_limits, isNot(const EngineLimits()));
    expect(quickLimits, isNot(const EngineLimits()));
  });
}

Future<void> _until(bool Function() isSo) async {
  for (var i = 0; i < 2000 && !isSo(); i++) {
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
  expect(isSo(), isTrue);
}

/// The engine as the app has it: in an isolate, on this computer's disk.
final class _Stage implements ExecutorStage {
  _Stage._(this.server, this.root);

  static Future<_Stage> open() async {
    final folder = await Directory.systemTemp.createTemp('executor');
    final root = Directory(await folder.resolveSymbolicLinks());
    for (final name in ['films', 'app']) {
      Directory(p.join(root.path, name)).createSync();
    }
    return _Stage._(await FilmServer.start(), root);
  }

  @override
  final FilmServer server;
  final Directory root;
  late IsolateExecutor executor;
  final List<IsolateExecutor> _all = [];
  final List<String> faults = [];

  String get engine => p.join(root.path, 'app', 'engine');

  @override
  String get films => p.join(root.path, 'films');

  @override
  Future<IsolateExecutor> start(ExecutorSettings settings) async {
    executor = IsolateExecutor(
      folder: engine,
      settings: settings,
      limits: _limits,
      witnesses: ['${server.address('/one')}', '${server.address('/two')}'],
      onFault: faults.add,
    );
    _all.add(executor);
    return executor;
  }

  @override
  Future<void> kill() async {
    executor.die(isByError: false);
    // It would come back by itself. A killed app doesn't.
    await executor.close();
  }

  Future<void> close() async {
    for (final executor in _all) {
      await executor.close();
    }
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
