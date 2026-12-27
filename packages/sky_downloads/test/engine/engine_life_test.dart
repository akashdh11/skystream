// The engine where somebody else ends it and starts it again (plan 5C, R4 and
// R7): what it says there is to do, what the next one knows, and a film at which
// the process ends each time.
import 'dart:async';

import 'package:clock/clock.dart';
import 'package:path/path.dart' as p;
import 'package:sky_downloads/sky_downloads.dart';
import 'package:sky_downloads/testing.dart';
import 'package:test/test.dart';

import '../support/engine_stage.dart';
import '../support/examples.dart' as examples;

/// The waits of an engine without a screen, and quick where it isn't about them.
final EngineLimits _withoutScreen = EngineLimits.fromPlain({
  ...EngineLimits.withoutScreen.toPlain(),
  'cutPause': const Duration(milliseconds: 10).inMicroseconds,
});

void main() {
  late EngineStage stage;
  setUp(() async => stage = await EngineStage.open());
  tearDown(() => stage.close());

  Future<void> use(EngineLimits limits) async {
    await stage.close();
    stage = await EngineStage.open(limits: limits);
  }

  Journal journalOf(CaseFilm film) => (Journal.read(
    stage.disk.contentOf(examples.journalPath(film.id)),
  ) as FileFound<Journal>).value;

  Future<void> aWhile([int milliseconds = 100]) =>
      Future.delayed(Duration(milliseconds: milliseconds));

  /// An engine that was started without the app, and all it tells.
  Future<(EngineExecutor, Map<String, ExecutorState>)> alone({
    bool hasNetwork = true,
  }) async {
    final engine = await stage.start(
      caseSettings(),
      hasNetwork: hasNetwork,
      isAppThere: false,
    );
    final states = <String, ExecutorState>{};
    engine.events.listen((event) => states[event.id] = event.state);
    for (final MapEntry(key: id, value: state)
        in (await engine.attach()).entries) {
      states.putIfAbsent(id, () => state);
    }
    return (engine, states);
  }

  group('what a film is called', () {
    Future<String?> nameOf(CaseFilm film) =>
        EngineFolder(stage.disk, examples.engine).name(film.id);

    test('comes with its order, outlives a kill, and goes with it', () async {
      final [film, silent] = [CaseFilm(stage, 1), CaseFilm(stage, 2)];
      for (final each in [film, silent]) {
        stage.server.at(each.path, [
          SendFilm(each.film, valve: (Valve()..let(1)).next),
        ]);
      }
      final played = await PlayedExecutor.on(stage);
      await played.executor.add(film.order);
      await played.executor.add(DownloadOrder(silent.recipe));
      await stage.kill();
      expect(await nameOf(film), film.title);
      expect(await nameOf(silent), isNull);

      final (engine, _) = await alone();
      await engine.forget(film.id);
      expect(await nameOf(film), isNull);
    });

    test('stays when the film goes to another place now', () async {
      final film = CaseFilm(stage, 1);
      stage.server.at(film.path, [
        SendFilm(film.film, valve: (Valve()..let(1)).next),
      ]);
      final played = await PlayedExecutor.on(stage);
      await played.executor.add(film.order);
      await played.executor.pause(film.id);
      final elsewhere = p.join('/app', 'Skystream');
      final Recipe(:id, :added, :address, :site) = film.recipe;
      await played.executor.add(
        DownloadOrder(
          Recipe(
            id: id,
            added: added,
            address: address,
            site: site,
            target: p.join(elsewhere, film.title, film.title),
            part: partPath((
              folder: elsewhere,
              installation: examples.installation,
              id: id,
            )),
          ),
          words: film.order.words,
        ),
      );
      expect(await nameOf(film), film.title);
    });
  });

  group('what the app has left for it while there was none', () {
    EngineFolder folder() => EngineFolder(stage.disk, examples.engine);

    /// The downloads that have a file in the engine's folder.
    Set<String> known() => {
      for (final path in stage.disk.paths)
        if (p.split(p.relative(path, from: examples.engine))
            case [final String id, _] when id != '..')
          id,
    };

    /// Two films that load when the process ends.
    Future<List<CaseFilm>> cutOff() async {
      final films = [CaseFilm(stage, 1), CaseFilm(stage, 2)];
      for (final film in films) {
        stage.server.at(film.path, [
          SendFilm(film.film, stretch: 4000, valve: (Valve()..let(5)).next),
        ]);
      }
      final played = await PlayedExecutor.on(stage);
      for (final film in films) {
        await played.executor.add(film.order);
        await played.until<StateRunning>(film.id);
        await _until(() => stage.disk.contentOf(film.recipe.part) != null);
      }
      await stage.kill();
      for (final film in films) {
        stage.server.at(film.path, [SendFilm(film.film)]);
      }
      return films;
    }

    test('a Pause: it stands still, for the engine after that too, and goes on '
        'when the app says so', () async {
      final [film, other] = await cutOff();
      await folder().leaveOrder(film.id, LeftOrder.paused);
      final (engine, states) = await alone();
      expect((states[film.id]! as StatePaused).by, PausedBy.order);
      await _until(() => states[other.id] is StateDone);
      expect(journalOf(film).pausedBy, PausedBy.order);
      expect(await folder().leftOrder(film.id), isNull);
      await engine.add(film.order);
      await _until(() => states[film.id] is StateDone);
    });

    test('a Cancel: its part goes, and nothing is known of it any more, also '
        'when a Pause was left too', () async {
      final [film, other] = await cutOff();
      final part = film.recipe.part;
      expect(stage.disk.contentOf(part), isNotNull);
      await folder().leaveOrder(film.id, LeftOrder.cancelled);
      await folder().leaveOrder(film.id, LeftOrder.paused);
      final (engine, states) = await alone();
      expect(states, isNot(contains(film.id)));
      expect(stage.disk.contentOf(part), isNull);
      expect(known(), {other.id});
      // The app gives the order all the same once it finds an engine.
      await engine.remove(film.id);
    });

    test('a Cancel of a film that has its name already: it stays, and the app '
        'is told where', () async {
      final film = CaseFilm(stage, 1);
      stage.server.at(film.path, [SendFilm(film.film)]);
      final played = await PlayedExecutor.on(stage);
      await played.executor.add(film.order);
      await played.until<StateDone>(film.id);
      await stage.kill();
      await folder().leaveOrder(film.id, LeftOrder.cancelled);
      final (engine, states) = await alone();
      await film.requireWhole(states[film.id]! as StateDone);
      await engine.remove(film.id);
      await film.requireWhole(states[film.id]! as StateDone);
      await engine.forget(film.id);
      expect(known(), isEmpty);
    });

    test('nothing is left where nothing is known, and an order that an engine '
        'hears takes it away', () async {
      final [film, other] = await cutOff();
      await folder().leaveOrder('v3-unknown', LeftOrder.cancelled);
      expect(known(), hasLength(2));
      final (engine, states) = await alone();
      await folder().leaveOrder(film.id, LeftOrder.paused);
      await engine.pause(film.id);
      expect(await folder().leftOrder(film.id), isNull);
      await folder().leaveOrder(film.id, LeftOrder.paused);
      await engine.pause(film.id);
      expect(await folder().leftOrder(film.id), isNull, reason: 'It stood.');
      await folder().leaveOrder(film.id, LeftOrder.cancelled);
      await engine.add(film.order);
      expect(await folder().leftOrder(film.id), isNull);
      await _until(() => states[film.id] is StateDone);
      await _until(() => states[other.id] is StateDone);
    });

    test(
      'a disk that takes nothing: it stands still all the same, and the next '
      'engine tries again',
      () async {
        final [film, _] = await cutOff();
        await folder().leaveOrder(film.id, LeftOrder.paused);
        stage.disk.refuseNext(DiskStep.open, DiskTrouble.noSpace);
        final (_, states) = await alone();
        await aWhile();
        expect(states[film.id], isA<StatePaused>());
      },
    );

    test('a word that nobody can read: it stands still until the next engine '
        'can', () async {
      final [film, other] = await cutOff();
      await folder().leaveOrder(film.id, LeftOrder.paused);
      stage.disk.refuseNext(
        DiskStep.read,
        DiskTrouble.other,
        ending: p.join(film.id, LeftOrder.cancelled.name),
      );
      final (_, states) = await alone();
      await _until(() => states[other.id] is StateDone);
      expect(states[film.id], isA<StatePaused>());
      expect(await folder().leftOrder(film.id), LeftOrder.paused);
      expect(journalOf(film).isToGoOn, isTrue);

      await stage.kill();
      final (_, later) = await alone();
      expect(later[film.id], isA<StatePaused>());
      expect(journalOf(film).pausedBy, PausedBy.order);
      expect(await folder().leftOrder(film.id), isNull);
    });
  });

  group('what there is to do:', () {
    test('nothing, then work, then nothing', () async {
      final film = CaseFilm(stage, 1);
      final gate = Valve();
      stage.server.at(film.path, [SendFilm(film.film, valve: gate.next)]);
      final played = await PlayedExecutor.on(stage);
      await _until(() => stage.needs.isNotEmpty);
      expect(stage.needs, [const NothingLeft()]);
      await played.executor.add(film.order);
      expect(stage.needs.last, const AtWork());
      gate.open();
      await played.until<StateDone>(film.id);
      await aWhile(20);
      expect(stage.needs, const [NothingLeft(), AtWork(), NothingLeft()]);
    });

    test('a busy site is waited for, until a time', () async {
      final film = CaseFilm(stage, 1);
      stage.server.at(film.path, [const SendStatus(503, retryAfter: '1800')]);
      final played = await PlayedExecutor.on(stage);
      await played.executor.add(film.order);
      await played.until<StateWaiting>(film.id);
      await aWhile(20);
      final need = stage.needs.last as AllWait;
      expect(need.forNetwork, isFalse);
      final wait = need.until!.difference(clock.now());
      expect(wait.inSeconds, inInclusiveRange(1790, 1800));
    });

    test('one waits and one loads: that is work', () async {
      final [busy, long] = [CaseFilm(stage, 1), CaseFilm(stage, 2)];
      final gate = Valve();
      stage.server
        ..at(busy.path, [const SendStatus(500, retryAfter: '1800')])
        ..at(long.path, [SendFilm(long.film, valve: gate.next)]);
      final played = await PlayedExecutor.on(stage);
      await played.executor.add(long.order);
      await played.executor.add(busy.order);
      await played.until<StateWaiting>(busy.id);
      await aWhile(20);
      expect(stage.needs.last, const AtWork());
      gate.open();
      await played.until<StateDone>(long.id);
      await aWhile(20);
      expect(stage.needs.last, isA<AllWait>());
    });

    test('without a network only that is waited for, whatever has a time, and '
        'the word of one is enough', () async {
      await use(_withoutScreen);
      final [film, busy] = [CaseFilm(stage, 1), CaseFilm(stage, 2)];
      stage.server
        ..at(film.path, [const HangsUp()])
        ..at(busy.path, [const SendStatus(500, retryAfter: '1800')]);
      final (engine, states) = await alone();
      await engine.add(busy.order);
      await _until(() => states[busy.id] is StateWaiting);
      engine.network(isThere: false);
      await aWhile(20);
      expect(stage.needs.last, const AllWait(forNetwork: true));
      await engine.add(film.order);
      await _until(() => states[film.id] is StateWaiting);
      await aWhile(20);
      expect(stage.needs.last, const AllWait(forNetwork: true));
      final asked = film.asked;
      await aWhile(200);
      expect(film.asked, asked, reason: 'Nobody has told of a network.');
      expect(stage.looks, 0);

      stage.server.at(film.path, [SendFilm(film.film)]);
      engine.network(isThere: true);
      await _until(() => states[film.id] is StateDone);
    });

    test('a network that leads nowhere is looked at again, or at once when it '
        'is another one', () async {
      await use(_withoutScreen);
      stage.hasInternet = false;
      final film = CaseFilm(stage, 1);
      stage.server.at(film.path, [const HangsUp()]);
      final (engine, states) = await alone();
      await engine.add(film.order);
      await _until(() => states[film.id] is StateWaiting);
      await aWhile(20);
      final need = stage.needs.last as AllWait;
      expect(need.forNetwork, isTrue);
      expect(
        need.until!.difference(clock.now()).inSeconds,
        inInclusiveRange(110, 120),
      );
      stage.server.at(film.path, [SendFilm(film.film)]);
      engine.network(isThere: true);
      await _until(() => states[film.id] is StateDone);
    });

    test('all paused at once: none gets the place of another one', () async {
      final films = [for (var i = 0; i < 6; i++) CaseFilm(stage, i)];
      final gate = Valve()..let(3);
      for (final film in films) {
        stage.server.at(film.path, [
          SendFilm(film.film, stretch: 4000, valve: gate.next),
        ]);
      }
      final played = await PlayedExecutor.on(stage);
      final engine = played.executor as EngineExecutor;
      for (final film in films) {
        await engine.add(film.order);
      }
      await played.waitUntil(() => stage.server.requests.length == 3, 'three');
      await engine.pauseAll(PausedBy.notification);
      expect([
        for (final film in films) (played.states[film.id]! as StatePaused).by,
      ], everyElement(PausedBy.notification));
      await aWhile();
      expect(stage.server.requests, hasLength(3));
      expect(stage.needs.last, const NothingLeft());
    });
  });

  test('who paused it stays known, also after a kill', () async {
    final films = [for (var i = 0; i < 2; i++) CaseFilm(stage, i)];
    for (final film in films) {
      stage.server.at(film.path, [const SaysNothing()]);
    }
    var played = await PlayedExecutor.on(stage);
    for (final film in films) {
      await played.executor.add(film.order);
    }
    await played.executor.pause(films[0].id);
    await (played.executor as EngineExecutor).pauseAll(PausedBy.notification);
    // The app says it once more. That changes nothing.
    await played.executor.pause(films[1].id);
    await stage.kill();
    played = await PlayedExecutor.on(stage);
    expect(
      [for (final film in films) (played.found[film.id]! as StatePaused).by],
      [PausedBy.order, PausedBy.notification],
    );
  });

  group('the next engine knows', () {
    test(
      'that a site is busy, and asks it for one of three films when its time '
      'has come',
      () async {
        final films = [for (var i = 0; i < 3; i++) CaseFilm(stage, i)];
        for (final film in films) {
          stage.server.at(film.path, [const SendStatus(429, retryAfter: '1')]);
        }
        final (first, states) = await alone();
        await [for (final film in films) first.add(film.order)].wait;
        await _until(
          () => films.every((film) => states[film.id] is StateWaiting),
        );
        final asked = stage.server.requests.length;
        expect(asked, inInclusiveRange(1, 3));
        await first.close();

        await alone();
        await aWhile(300);
        expect(stage.server.requests, hasLength(asked));
        await _until(() => stage.server.requests.length > asked);
        await aWhile(200);
        expect(stage.server.requests, hasLength(asked + 1));
      },
    );

    test('how often each film was tried', () async {
      final films = [for (var i = 0; i < 2; i++) CaseFilm(stage, i)];
      for (final film in films) {
        stage.server.at(film.path, [const SendStatus(429)]);
      }
      // Each engine asks only a few times. All of them together are enough.
      var engines = 0;
      while (engines < 40) {
        engines++;
        final (engine, states) = await alone();
        for (final film in films) {
          if (engines == 1) await engine.add(film.order);
        }
        if (states.values.every((state) => state is StateStopped)) break;
        await aWhile(120);
        await engine.close();
      }
      expect(engines, inInclusiveRange(3, 39));
      expect(stage.server.requests.length, lessThan(12));
    });

    test('since when there has been no internet: after that day it counts, '
        'though no engine lived so long', () async {
      stage.hasInternet = false;
      final film = CaseFilm(stage, 1);
      stage.server.at(film.path, [const HangsUp()]);
      final begun = Stopwatch()..start();
      for (var engines = 0; engines < 5; engines++) {
        final (engine, _) = await alone();
        if (engines == 0) await engine.add(film.order);
        await aWhile(150);
        if (begun.elapsed < quickLimits.noInternetMost) {
          expect(journalOf(film).tries, 0);
        }
        await engine.close();
      }
      expect(journalOf(film).tries, greaterThan(0));
    });

    test('nothing of that after a kill, and that is no error', () async {
      final film = CaseFilm(stage, 1);
      stage.server.at(film.path, [
        const SendStatus(503, retryAfter: '1800', when: _isFirst),
        SendFilm(film.film),
      ]);
      final (first, states) = await alone();
      await first.add(film.order);
      await _until(() => states[film.id] is StateWaiting);
      await aWhile(20);
      await stage.kill();
      // Its own time stands in its journal.
      final (_, found) = await alone();
      expect(found[film.id], isA<StateWaiting>());
      await aWhile();
      expect(film.asked, 1);
    });
  });

  group('a film at which the process ends', () {
    /// Starts engines without the app, and kills each when it asks for [film].
    Future<void> endsAt(CaseFilm film, int times) async {
      for (var i = 0; i < times; i++) {
        final before = film.asked;
        await alone();
        await _until(() => film.asked > before);
        await stage.kill();
      }
    }

    test('three times is not begun a fourth time without the app. The others '
        'go on', () async {
      final [bad, good] = [CaseFilm(stage, 1), CaseFilm(stage, 2)];
      stage.server
        ..at(bad.path, [const SaysNothing()])
        ..at(good.path, [const SaysNothing()]);
      final (engine, _) = await alone();
      await engine.add(bad.order);
      await _until(() => bad.asked == 1);
      await stage.kill();
      await endsAt(bad, 2);
      expect(journalOf(bad).begun, 3);

      final (next, states) = await alone();
      expect(states[bad.id], isA<StateWaiting>());
      expect((states[bad.id]! as StateWaiting).reason, WaitReason.app);
      await aWhile();
      expect(bad.asked, 3);
      expect(stage.needs.last, const NothingLeft());
      stage.server.at(good.path, [SendFilm(good.film)]);
      await next.add(good.order);
      await _until(() => states[good.id] is StateDone);
      expect(bad.asked, 3);

      // The app is there. It is tried, and works this time.
      stage.server.at(bad.path, [SendFilm(bad.film)]);
      next.appIsThere();
      expect(stage.needs.last, const AtWork());
      await _until(() => states[bad.id] is StateDone);
      expect(journalOf(bad).begun, 0);
    });

    test('and with the app three times more, has failed. Started by the person '
        'it is tried again', () async {
      final film = CaseFilm(stage, 1);
      stage.server.at(film.path, [const SaysNothing()]);
      var played = await PlayedExecutor.on(stage);
      await played.executor.add(film.order);
      for (var i = 1; i <= 6; i++) {
        await _until(() => film.asked == i);
        await stage.kill();
        expect(journalOf(film).begun, i);
        played = await PlayedExecutor.on(stage);
      }
      final end = await played.until<StateStopped>(film.id);
      expect(end.reason, StopReason.other);
      await aWhile();
      expect(film.asked, 6);

      await played.executor.add(film.order);
      await _until(() => film.asked == 7);
      expect(journalOf(film).begun, 1);
    });

    test('that waits for the app can be paused and removed', () async {
      final films = [for (var i = 0; i < 2; i++) CaseFilm(stage, i)];
      for (final film in films) {
        stage.server.at(film.path, [const SaysNothing()]);
      }
      final (engine, _) = await alone();
      for (final film in films) {
        await engine.add(film.order);
      }
      await _until(() => films.every((film) => film.asked == 1));
      await stage.kill();
      for (var i = 2; i <= 3; i++) {
        await alone();
        await _until(() => films.every((film) => film.asked == i));
        await stage.kill();
      }
      final (last, states) = await alone();
      await last.pause(films[0].id);
      expect(states[films[0].id], isA<StatePaused>());
      await last.remove(films[1].id);
      last.appIsThere();
      await aWhile();
      expect([for (final film in films) film.asked], [3, 3]);
      final entries = await stage.disk.list(examples.engine);
      expect(
        [
          for (final (:name, :isFolder) in entries)
            if (isFolder) name,
        ],
        [films[0].id],
      );
    });

    test('counts from none again when a byte of it is safe, or it has come to '
        'an end', () async {
      await use(
        EngineLimits.fromPlain({...quickLimits.toPlain(), 'syncBytes': 8000}),
      );
      final [arrives, cut] = [CaseFilm(stage, 1), CaseFilm(stage, 2)];
      final gate = Valve();
      stage.server
        ..at(arrives.path, [
          SendFilm(arrives.film, stretch: 4000, valve: gate.next),
        ])
        ..at(cut.path, [const SendStatus(503, retryAfter: '1800')]);
      final (engine, states) = await alone();
      await engine.add(arrives.order);
      await engine.add(cut.order);
      await _until(() => states[cut.id] is StateWaiting);
      expect(journalOf(cut).begun, 0);
      expect(journalOf(arrives).begun, 1);
      gate.let(6);
      await _until(() => journalOf(arrives).have.bytes > 0);
      expect(journalOf(arrives).begun, 0);
    });
  });
}

bool _isFirst(ServedRequest request) => request.number == 0;

Future<void> _until(bool Function() isSo) async {
  for (var i = 0; i < 1000 && !isSo(); i++) {
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
  expect(isSo(), isTrue);
}
