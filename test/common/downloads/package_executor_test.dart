// iOS's executor against a system that is played on this Mac
// (`FakeSystem`): what it hands over, what it asks before, and what it does with
// each end (plan 5B, R21). The real system is
// `integration_test/library/ios_downloads_test.dart`.
//
// A wait for a state gives up after 40 seconds and says what it waited for.
@Timeout(Duration(seconds: 60))
library;

import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sky_downloads/sky_downloads.dart';
import 'package:sky_downloads/testing.dart';
import 'package:sky_net/sky_net.dart' show DohResolver;
import 'package:skystream/common/downloads/package_executor.dart';

import 'support/fake_system_downloader.dart';

const _limits = EngineLimits(
  compareBytes: 2000,
  cutPause: Duration(milliseconds: 10),
  busyWaits: [Duration(milliseconds: 60)],
  companyLingers: Duration(milliseconds: 60),
  noNetworkAgain: Duration(milliseconds: 60),
  noInternetWaits: [Duration(milliseconds: 60)],
);

/// The same, for a site that is busy as long as the test wants it to be. With
/// 60 ms between two tries a film's eight are over in half a second, and a Mac
/// with much to do needs longer for twelve orders.
const _neverGivesUp = EngineLimits(
  compareBytes: 2000,
  cutPause: Duration(milliseconds: 10),
  busyWaits: [Duration(milliseconds: 60)],
  companyLingers: Duration(milliseconds: 60),
  triesMost: 100000,
);

/// What iOS can't do as the shared case wants it, each with a test of its own
/// below: it never says that it has begun, it keeps no part of a site that gives
/// no mark, as the server of the third one, and after a kill it goes on with the
/// request that it has, which the server of the last one leaves without an end.
const _otherwiseHere = {
  'one that is starting is paused, and goes on to its end',
  'one that is starting is removed, and nothing of it stays',
  'one that was refused goes on with another link',
  'a new start after a kill finds them all, and goes on',
};

void main() {
  late _Stage stage;
  setUp(() async => stage = await _Stage.open());
  tearDown(() => stage.close());

  Future<void> aWhile([int milliseconds = 150]) =>
      Future.delayed(Duration(milliseconds: milliseconds));

  /// A film with a mark that arrives up to a third, until its valve is opened.
  Valve slowly(CaseFilm film, {Map<String, String> headers = const {}}) {
    final gate = Valve()..let(5);
    stage.server.at(film.path, [
      SendFilm(
        film.film,
        mark: '"a"',
        stretch: film.film.size ~/ 15,
        valve: gate.next,
        headers: headers,
      ),
    ]);
    return gate;
  }

  SendFilm whole(CaseFilm film, {When? when}) =>
      SendFilm(film.film, mark: '"a"', when: when);

  /// The bytes from which each request for [film] was asked for.
  List<int?> asked(CaseFilm film) => [
    for (final request in stage.server.requestsAt(film.path)) request.from,
  ];

  Future<PlayedExecutor> running(CaseFilm film) async {
    slowly(film);
    final played = await PlayedExecutor.on(stage);
    await played.executor.add(film.order);
    await played.until<StateRunning>(film.id);
    await played.waitUntil(
      () => stage.server.requestsAt(film.path).last.sent >= film.film.size ~/ 3,
      'a third of it',
    );
    await aWhile(50);
    return played;
  }

  group('as every executor:', () {
    for (final each in executorCases) {
      if (each.isOfTheQueue || _otherwiseHere.contains(each.name)) continue;
      test(each.name, () => each.run(stage));
    }
  });

  group('one that the system has and that brought nothing yet', () {
    for (final isRemoved in [false, true]) {
      test(isRemoved ? 'is removed' : 'is paused, and goes on', () async {
        final film = CaseFilm(stage, 5);
        stage.server.at(film.path, [const SaysNothing()]);
        final played = await PlayedExecutor.on(stage);
        await played.executor.add(film.order);
        await played.waitUntil(() => film.asked == 1, 'it is asked for');
        // Nobody says when the system begins: it stays in the queue.
        expect(played.states[film.id], isA<StateQueued>());
        if (isRemoved) {
          await played.executor.remove(film.id);
        } else {
          await played.executor.pause(film.id);
          expect(played.states[film.id], isA<StatePaused>());
        }
        await aWhile();
        expect(film.asked, 1);
        expect(stage.system.tasks, isEmpty);
        stage.server.at(film.path, [whole(film)]);
        if (isRemoved) return;
        await played.executor.add(film.order);
        await film.requireWhole(await played.until<StateDone>(film.id));
      });
    }
  });

  group('the next request asks', () {
    /// [film], paused at `/old`, to which its link led. Now it leads to `/now`,
    /// and `/old` is over.
    Future<PlayedExecutor> pausedBeforeItMoved(
      CaseFilm film, {
      required SendFilm now,
    }) async {
      final gate = Valve()..let(5);
      stage.server
        ..at(film.path, [SendElsewhere('${stage.server.address('/old')}')])
        ..at('/old', [
          SendFilm(film.film, mark: '"a"', stretch: 40000, valve: gate.next),
        ]);
      final played = await PlayedExecutor.on(stage);
      await played.executor.add(film.order);
      await played.until<StateRunning>(film.id);
      await played.waitUntil(
        () => stage.server.requestsAt('/old').last.sent >= 200000,
        'a third of it',
      );
      await aWhile(50);
      await played.executor.pause(film.id);
      stage.server
        ..at(film.path, [SendElsewhere('${stage.server.address('/now')}')])
        ..at('/old', [const SendStatus(403)])
        ..at('/now', [now]);
      return played;
    }

    List<int?> from(String path) => [
      for (final it in stage.server.requestsAt(path)) it.from,
    ];

    test("from where it stood where today's link leads, and not where it had "
        'led', () async {
      final film = CaseFilm(stage, 1, size: 600000);
      final played = await pausedBeforeItMoved(film, now: whole(film));
      final there = played.states[film.id]!.bytes!;
      expect(there, greaterThan(0));
      await played.executor.add(film.order);
      await film.requireWhole(await played.until<StateDone>(film.id));
      expect(from('/old'), [null]);
      expect(from('/now'), [there, there]);
    });

    test('from the start where the site has another film now', () async {
      final film = CaseFilm(stage, 1, size: 600000);
      final played = await pausedBeforeItMoved(
        film,
        now: SendFilm(film.film, mark: '"b"'),
      );
      await played.executor.add(film.order);
      await film.requireWhole(await played.until<StateDone>(film.id));
      expect(from('/old'), [null]);
      expect(stage.server.requestsAt('/now').last.status, 200);
    });

    test('from the start, and never there where it had led, when iOS keeps '
        'its request in a way that is new', () async {
      final film = CaseFilm(stage, 1, size: 600000);
      final played = await pausedBeforeItMoved(film, now: whole(film));
      final there = played.states[film.id]!.bytes!;
      stage.system.keepsRequestsClosed = true;
      await played.executor.add(film.order);
      await film.requireWhole(await played.until<StateDone>(film.id));
      expect(from('/old'), [null]);
      expect(from('/now'), [there, null]);
    });

    test('after a pause from where it stood, once Dart was served', () async {
      final film = CaseFilm(stage, 1, size: 600000);
      final played = await running(film);
      await played.executor.pause(film.id);
      final there = played.states[film.id]!.bytes!;
      expect(there, greaterThan(0));
      stage.server.at(film.path, [whole(film)]);
      await played.executor.add(film.order);
      await film.requireWhole(await played.until<StateDone>(film.id));
      expect(asked(film), [null, there, there]);
      expect(stage.system.orders.last.withPart, isTrue);
    });

    test('from where it stood when the address is only written in another way '
        'now', () async {
      final film = CaseFilm(stage, 1, size: 600000);
      final played = await running(film);
      await played.executor.pause(film.id);
      final there = played.states[film.id]!.bytes!;
      stage.server.at(film.path, [whole(film)]);
      final other = film.recipe.address.replaceFirst('http:', 'HTTP:');
      expect(other, isNot(film.recipe.address));
      await played.executor.add(DownloadOrder(film.recipeAt(at: other)));
      await film.requireWhole(await played.until<StateDone>(film.id));
      expect(asked(film), [null, there, there]);
    });

    test('after a swipe from where it stood, when the app is open', () async {
      final film = CaseFilm(stage, 1, size: 600000);
      await running(film);
      await stage.kill();
      await stage.system.swipe();
      final there = await stage.system.parts[film.id]!.file.length();

      stage.server.at(film.path, [whole(film)]);
      final again = await PlayedExecutor.on(stage);
      final found = again.found[film.id]! as StatePaused;
      expect((found.by, found.bytes), (PausedBy.nobody, there));
      await aWhile();
      // The manager knows whether the person still wants it.
      expect(film.asked, 1);
      await again.executor.add(film.order);
      await film.requireWhole(await again.until<StateDone>(film.id));
      expect(asked(film), [null, there, there]);
    });

    test('from the start when only new cookies are served', () async {
      final film = CaseFilm(stage, 1, size: 600000);
      final played = await running(film);
      await played.executor.pause(film.id);
      stage.server.at(film.path, [
        SendStatus(403, when: Asked.without('cookie', 'new=1')),
        whole(film),
      ]);
      await played.executor.add(
        DownloadOrder(_with(film, headers: {'Cookie': 'new=1'})),
      );
      await film.requireWhole(await played.until<StateDone>(film.id));
      final all = stage.server.requestsAt(film.path);
      expect([for (final it in all) it.status], [200, 403, 206, 200]);
      expect(all.last.from, isNull);
      expect(stage.system.orders.last.withPart, isFalse);
    });

    test('after a 503 from where it stood: the part is not used up', () async {
      final film = CaseFilm(stage, 1, size: 600000);
      final played = await running(film);
      await played.executor.pause(film.id);
      final there = played.states[film.id]!.bytes!;
      stage.server.at(film.path, [
        SendStatus(503, when: Asked.first(3)),
        whole(film),
      ]);
      await played.executor.add(film.order);
      final waiting = await played.until<StateWaiting>(film.id);
      expect((waiting.reason, waiting.bytes), (WaitReason.busy, there));
      await film.requireWhole(await played.until<StateDone>(film.id));
      expect(asked(film), [null, there, there, there, there]);
      expect(stage.system.orders, hasLength(2));
    });

    test('after a cut from where it was, and no row shows it', () async {
      final film = CaseFilm(stage, 1, size: 600000);
      stage.server.at(film.path, [
        SendFilm(
          film.film,
          mark: '"a"',
          stretch: 40000,
          cutAfter: 400000,
          valve: () => aWhile(40),
          when: Asked.first(),
        ),
        whole(film),
      ]);
      final played = await PlayedExecutor.on(stage);
      await played.executor.add(film.order);
      await film.requireWhole(await played.until<StateDone>(film.id));
      expect(asked(film), [null, 400000, 400000]);
      expect(played.toldOf(film.id).whereType<StateWaiting>(), isEmpty);
    });

    test('from the start at a new address, whatever is there', () async {
      final film = CaseFilm(stage, 1, size: 600000);
      final played = await running(film);
      await played.executor.pause(film.id);
      stage.server.at('/another', [whole(film)]);
      await played.executor.add(
        DownloadOrder(
          film.recipeAt(
            at: '${stage.server.address('/another')}',
            justChosen: true,
          ),
        ),
      );
      await film.requireWhole(await played.until<StateDone>(film.id));
      expect(asked(film), [null]);
      expect(stage.server.requestsAt('/another').last.from, isNull);
      expect(stage.system.orders.last.withPart, isFalse);
    });

    test('and a dead new address costs nothing of the part', () async {
      final film = CaseFilm(stage, 1, size: 600000);
      final played = await running(film);
      await played.executor.pause(film.id);
      final there = played.states[film.id]!.bytes!;
      stage.server.at('/dead', [const SendStatus(410)]);
      await played.executor.add(
        DownloadOrder(film.recipeAt(at: '${stage.server.address('/dead')}')),
      );
      final stopped = await played.until<StateStopped>(film.id);
      expect((stopped.reason, stopped.bytes), (StopReason.refused, there));
      expect(stage.system.parts, contains(film.id));
    });

    test('from the start where the site gives no ranges', () async {
      final film = CaseFilm(stage, 1, size: 600000);
      final played = await running(film);
      await played.executor.pause(film.id);
      stage.server.at(film.path, [
        SendFilm(film.film, mark: '"a"', ranges: false),
      ]);
      await played.executor.add(film.order);
      await film.requireWhole(await played.until<StateDone>(film.id));
      expect(stage.system.orders.last.withPart, isFalse);
    });
  });

  group('what belongs to the site alone', () {
    const own = {'Cookie': 'sid=1; own=2', 'Referer': 'https://films.example/'};

    DownloadOrder ofBrowser(CaseFilm film) => DownloadOrder(
      _with(film, headers: own, homeCookies: {'sid'}),
      words: film.order.words,
    );

    /// The link leads to another host, whose film comes slowly.
    (String, Valve) elsewhere(CaseFilm film, {String path = '/cdn'}) {
      final there = '${stage.server.address(path, onAnotherHost: true)}';
      final gate = Valve()..let(5);
      stage.server
        ..at(film.path, [SendElsewhere(there)])
        ..at(path, [
          // Dart's question, which must not take of what the valve lets through.
          whole(film, when: Asked.first()),
          SendFilm(
            film.film,
            mark: '"a"',
            stretch: film.film.size ~/ 15,
            valve: gate.next,
          ),
        ]);
      return (there, gate);
    }

    /// The cookies with which each request came to [path].
    List<String?> cookiesAt(String path) => [
      for (final it in stage.server.requestsAt(path)) it.headers['cookie'],
    ];

    Future<PlayedExecutor> pausedElsewhere(CaseFilm film) async {
      elsewhere(film);
      final played = await PlayedExecutor.on(stage);
      await played.executor.add(ofBrowser(film));
      await played.until<StateRunning>(film.id);
      await played.waitUntil(
        () => stage.server.requestsAt('/cdn').last.sent >= film.film.size ~/ 3,
        'a third of it',
      );
      await aWhile(50);
      await played.executor.pause(film.id);
      expect(stage.system.parts, contains(film.id));
      return played;
    }

    test('stays there: the system gets the address where the redirects '
        'end', () async {
      final film = CaseFilm(stage, 1);
      final (there, gate) = elsewhere(film);
      gate.open();
      final played = await PlayedExecutor.on(stage);
      await played.executor.add(ofBrowser(film));
      await film.requireWhole(await played.until<StateDone>(film.id));
      final order = stage.system.orders.single.order;
      expect(order.address, there);
      expect(order.headers['Cookie'], 'own=2');
      expect(order.headers['Referer'], 'https://films.example/');
      expect(order.headers, isNot(contains('Range')));
      // Dart alone has asked the link itself.
      expect(cookiesAt(film.path), ['sid=1; own=2']);
      expect(cookiesAt('/cdn'), ['own=2', 'own=2']);
    });

    test('goes along where nothing leads away, once Dart has asked', () async {
      final film = CaseFilm(stage, 1);
      stage.server.at(film.path, [whole(film)]);
      final played = await PlayedExecutor.on(stage);
      await played.executor.add(ofBrowser(film));
      await film.requireWhole(await played.until<StateDone>(film.id));
      expect(stage.system.orders.single.order.address, film.recipe.address);
      expect(cookiesAt(film.path), ['sid=1; own=2', 'sid=1; own=2']);
    });

    test('is an Authorization too', () async {
      final film = CaseFilm(stage, 1);
      final (there, gate) = elsewhere(film);
      gate.open();
      final played = await PlayedExecutor.on(stage);
      await played.executor.add(
        DownloadOrder(_with(film, headers: {'authorization': 'Bearer 1'})),
      );
      await film.requireWhole(await played.until<StateDone>(film.id));
      final order = stage.system.orders.single.order;
      expect(order.address, there);
      expect([
        for (final name in order.headers.keys) name.toLowerCase(),
      ], isNot(contains('authorization')));
      expect(
        [
          for (final it in stage.server.requestsAt('/cdn'))
            it.headers['authorization'],
        ],
        [null, null],
      );
    });

    test('is nothing of any other link: it goes over without a '
        'question', () async {
      final film = CaseFilm(stage, 1);
      final (_, gate) = elsewhere(film);
      gate.open();
      final played = await PlayedExecutor.on(stage);
      await played.executor.add(
        DownloadOrder(_with(film, headers: {'Cookie': 'own=2'})),
      );
      await film.requireWhole(await played.until<StateDone>(film.id));
      expect(stage.system.orders.single.order.address, film.recipe.address);
      expect(film.asked, 1);
      expect(stage.server.requestsAt('/cdn'), hasLength(1));
    });

    test('is not needed to go on with a part where it came from', () async {
      final film = CaseFilm(stage, 1, size: 600000);
      final played = await pausedElsewhere(film);
      final there = played.states[film.id]!.bytes!;
      stage.server.at('/cdn', [whole(film)]);
      await played.executor.add(ofBrowser(film));
      await film.requireWhole(await played.until<StateDone>(film.id));
      expect(stage.system.orders.last.withPart, isTrue);
      expect(film.asked, 1, reason: 'the link is not asked again');
      expect(
        [for (final it in stage.server.requestsAt('/cdn')) it.from],
        [0, null, there, there],
      );
    });

    test('asks the link anew when that address is over', () async {
      final film = CaseFilm(stage, 1, size: 600000);
      final played = await pausedElsewhere(film);
      final (there, gate) = elsewhere(film, path: '/new');
      gate.open();
      stage.server.at('/cdn', [const SendStatus(410)]);
      await played.executor.add(ofBrowser(film));
      await film.requireWhole(await played.until<StateDone>(film.id));
      final (:order, :withPart) = stage.system.orders.last;
      expect((order.address, withPart), (there, false));
      expect(cookiesAt('/new'), ['own=2', 'own=2']);
    });

    test('and so when the system finds it over', () async {
      final film = CaseFilm(stage, 1);
      elsewhere(film);
      stage.server.at('/cdn', [
        // After Dart's question comes the system.
        SendStatus(404, when: (request) => request.number == 1),
        whole(film),
      ]);
      final played = await PlayedExecutor.on(stage);
      await played.executor.add(ofBrowser(film));
      await film.requireWhole(await played.until<StateDone>(film.id));
      expect(film.asked, 2);
      expect(stage.system.orders, hasLength(2));
    });

    test('is not sent after a redirect that is new', () async {
      final film = CaseFilm(stage, 1, size: 600000);
      final slow = Valve()..let(5);
      stage.server.at(film.path, [
        whole(film, when: Asked.first()),
        SendFilm(film.film, mark: '"a"', stretch: 40000, valve: slow.next),
      ]);
      final played = await PlayedExecutor.on(stage);
      await played.executor.add(ofBrowser(film));
      await played.until<StateRunning>(film.id);
      await played.waitUntil(
        () => stage.server.requestsAt(film.path).last.sent >= 200000,
        'a third of it',
      );
      await aWhile(50);
      await played.executor.pause(film.id);
      expect(stage.system.parts, contains(film.id));
      final (there, gate) = elsewhere(film);
      gate.open();
      await played.executor.add(ofBrowser(film));
      await film.requireWhole(await played.until<StateDone>(film.id));
      final (:order, :withPart) = stage.system.orders.last;
      expect((order.address, withPart), (there, false));
      expect(cookiesAt('/cdn'), everyElement('own=2'));
    });

    test('is asked for once more when the system does not take the '
        'part', () async {
      final film = CaseFilm(stage, 1, size: 600000);
      final played = await pausedElsewhere(film);
      stage.server.at('/cdn', [whole(film)]);
      stage.system.refusesParts = true;
      await played.executor.add(ofBrowser(film));
      await film.requireWhole(await played.until<StateDone>(film.id));
      expect(
        [for (final it in stage.system.orders) it.withPart],
        [false, true, false],
      );
      expect(cookiesAt('/cdn'), everyElement('own=2'));
      expect(cookiesAt(film.path), ['sid=1; own=2', 'sid=1; own=2']);
    });
  });

  group('an end that nobody heard is found, once:', () {
    test('a film that came while the app was away', () async {
      final film = CaseFilm(stage, 1, size: 600000);
      final gate = slowly(film);
      final played = await PlayedExecutor.on(stage);
      await played.executor.add(film.order);
      await played.until<StateRunning>(film.id);
      await stage.kill();
      gate.open();
      while (stage.system.tasks.isNotEmpty) {
        await aWhile(20);
      }
      final again = await PlayedExecutor.on(stage);
      await film.requireWhole(again.found[film.id]! as StateDone);
      // Nothing older comes behind that answer.
      await aWhile(50);
      expect(again.toldOf(film.id), isEmpty);
      expect(await stage.list(), [film.place]);
      expect(film.asked, 1);
    });

    test('one of which nobody knows how long it is: its end is asked for, and '
        'nothing else', () async {
      final film = CaseFilm(stage, 1);
      final gate = Valve();
      stage.server.at(film.path, [
        SendFilm(
          film.film,
          mark: '"a"',
          saysSize: false,
          valve: gate.next,
          when: Asked.first(),
        ),
        SendFilm(film.film, mark: '"a"', saysSize: false),
      ]);
      final played = await PlayedExecutor.on(stage);
      await played.executor.add(film.order);
      await played.waitUntil(() => film.asked == 1, 'the system has it');
      await stage.kill();
      gate.open();
      while (stage.system.tasks.isNotEmpty) {
        await aWhile(20);
      }
      final again = await PlayedExecutor.on(stage);
      await film.requireWhole(switch (again.found[film.id]) {
        final StateDone done => done,
        _ => await again.until<StateDone>(film.id),
      });
      expect(asked(film), [null, film.film.size - 1]);
    });

    test('one that runs on, beside a paused and a refused one', () async {
      final [going, paused, refused] = [
        for (var i = 1; i < 4; i++) CaseFilm(stage, i, size: 600000),
      ];
      stage.server.at(refused.path, [const SendStatus(410)]);
      final played = await running(paused);
      await played.executor.pause(paused.id);
      await played.executor.add(refused.order);
      await played.until<StateStopped>(refused.id);
      // By the system, and then by Dart, which believes it.
      expect(refused.asked, 2);
      final gate = slowly(going);
      await played.executor.add(going.order);
      await played.until<StateRunning>(going.id);
      await stage.kill();

      final again = await PlayedExecutor.on(stage);
      expect(again.found.keys, unorderedEquals(['v3-1', 'v3-2', 'v3-3']));
      expect(again.found[going.id], isA<StateQueued>());
      expect(again.found[paused.id], isA<StatePaused>());
      expect(
        (again.found[refused.id]! as StateStopped).reason,
        StopReason.refused,
      );
      gate.open();
      await going.requireWhole(await again.until<StateDone>(going.id));
      expect(going.asked, 1);
      expect(again.states[paused.id], isA<StatePaused>());
      expect(paused.asked, 1);
      expect(refused.asked, 2);
    });

    test('a page that came in its place: the site is asked', () async {
      final film = CaseFilm(stage, 1);
      stage.server.at(film.path, [const SaysNothing()]);
      final played = await PlayedExecutor.on(stage);
      await played.executor.add(film.order);
      await played.waitUntil(() => film.asked == 1, 'the system has it');
      await stage.kill();
      await stage.system.tasks[film.id]!.stop(keepsPart: false);
      await File(film.recipe.part).create(recursive: true);
      await File(film.recipe.part).writeAsString('<!doctype html><html>No');
      stage.server.at(film.path, [const SendStatus(410)]);
      final again = await PlayedExecutor.on(stage);
      final stopped = await again.until<StateStopped>(film.id);
      expect(stopped.reason, StopReason.refused);
      expect(await stage.list(), isEmpty);
    });

    test('one that has its name already, and was not written down', () async {
      final film = CaseFilm(stage, 1);
      stage.server.at(film.path, [const SaysNothing()]);
      final played = await PlayedExecutor.on(stage);
      await played.executor.add(film.order);
      await played.waitUntil(() => film.asked == 1, 'the system has it');
      await stage.kill();
      await stage.system.tasks[film.id]!.stop(keepsPart: false);
      final folder = EngineFolder(const RealDisk(), stage.engine);
      await folder.take();
      await folder.changeJournal(film.id, (it) => it.named(film.place));
      await folder.letGo();
      await File(film.place).create(recursive: true);
      await File(film.place).writeAsBytes(film.film.bytes(0, film.film.size));
      final again = await PlayedExecutor.on(stage);
      await film.requireWhole(again.found[film.id]! as StateDone);
    });

    test('and a start that failed is in the way of no other', () async {
      final film = CaseFilm(stage, 1);
      stage.server.at(film.path, [whole(film)]);
      stage.system.failsToOpen = true;
      final failed = await stage.start(caseSettings());
      await expectLater(failed.attach(), throwsStateError);
      expect(stage.app.isClosed, isTrue);
      stage.system.failsToOpen = false;
      final played = await PlayedExecutor.on(stage);
      await played.executor.add(film.order);
      await film.requireWhole(await played.until<StateDone>(film.id));
    });

    test('one that has its name is not forgotten when it is removed', () async {
      final film = CaseFilm(stage, 1);
      stage.server.at(film.path, [const SaysNothing()]);
      final played = await PlayedExecutor.on(stage);
      await played.executor.add(film.order);
      await played.waitUntil(() => film.asked == 1, 'the system has it');
      await played.executor.pause(film.id);
      await stage.kill();
      // A pause, and a full drive in the moment it got its name.
      final folder = EngineFolder(const RealDisk(), stage.engine);
      await folder.take();
      await folder.changeJournal(film.id, (it) => it.named(film.place));
      await folder.letGo();
      await File(film.place).create(recursive: true);
      await File(film.place).writeAsBytes(film.film.bytes(0, film.film.size));

      final again = await PlayedExecutor.on(stage);
      await again.executor.remove(film.id);
      await film.requireWhole(again.states[film.id]! as StateDone);
      await stage.kill();
      final later = await PlayedExecutor.on(stage);
      expect(later.found[film.id], isA<StateDone>());
      await later.executor.forget(film.id);
      expect(await later.executor.attach(), isEmpty);
      expect(await stage.list(), [film.place]);
    });

    test('nothing at all is left: it was cancelled outside', () async {
      final film = CaseFilm(stage, 1);
      stage.server.at(film.path, [const SaysNothing()]);
      final played = await PlayedExecutor.on(stage);
      await played.executor.add(film.order);
      await played.waitUntil(() => film.asked == 1, 'the system has it');
      await stage.kill();
      await stage.system.tasks[film.id]!.stop(keepsPart: false);
      final again = await PlayedExecutor.on(stage);
      expect(again.found[film.id], isA<StateCancelled>());
    });
  });

  test('the app has another folder after an update', () async {
    final [done, going] = [CaseFilm(stage, 1), CaseFilm(stage, 2)];
    stage.server.at(done.path, [whole(done)]);
    final gate = slowly(going);
    final played = await PlayedExecutor.on(stage);
    await played.executor.add(done.order);
    await played.until<StateDone>(done.id);
    await played.executor.add(going.order);
    await played.until<StateRunning>(going.id);
    await played.executor.pause(going.id);
    await stage.kill();
    gate.open();
    final old = stage.films;
    await stage.move();
    final again = await PlayedExecutor.on(stage);
    final found = again.found[done.id]! as StateDone;
    expect(found.path, startsWith(stage.films));
    expect(found.path, isNot(startsWith(old)));
    expect(File(found.path).existsSync(), isTrue);
    // The recipe names today's folder now, and the part goes on.
    stage.server.at(going.path, [whole(going)]);
    final other = CaseFilm(stage, 2);
    await again.executor.add(other.order);
    await other.requireWhole(await again.until<StateDone>(other.id));
    expect(stage.system.orders.last.withPart, isTrue);
  });

  test('one that is done is fetched anew after an update, when its file is '
      'gone', () async {
    final film = CaseFilm(stage, 1);
    stage.server.at(film.path, [whole(film)]);
    final played = await PlayedExecutor.on(stage);
    await played.executor.add(film.order);
    await played.until<StateDone>(film.id);
    await stage.kill();
    await stage.move();
    final other = CaseFilm(stage, 1);
    await File(other.place).delete();
    final again = await PlayedExecutor.on(stage);
    await again.executor.add(other.order);
    await again.waitUntil(() => other.asked == 2, 'it is asked for again');
    await other.requireWhole(await again.until<StateDone>(other.id));
    expect(await stage.list(), [other.place]);
  });

  group("the system's own progress", () {
    test('shows what runs, and how it ended', () async {
      final film = CaseFilm(stage, 1, size: 600000);
      final gate = slowly(film);
      final played = await PlayedExecutor.on(stage);
      await played.executor.add(film.order);
      await played.until<StateRunning>(film.id);
      await aWhile(50);
      final shown = stage.progress.shown[film.id]!;
      expect((shown.words.name, shown.total), (film.title, 600000));
      gate.open();
      await played.until<StateDone>(film.id);
      expect(stage.progress.shown, isEmpty);
      expect(stage.progress.ended, {film.id: true});
    });

    test('shows none whose size nobody knows: iOS would end it', () async {
      final film = CaseFilm(stage, 1, size: 600000);
      final gate = Valve()..let(5);
      stage.server.at(film.path, [
        SendFilm(
          film.film,
          mark: '"a"',
          saysSize: false,
          stretch: 40000,
          valve: gate.next,
        ),
      ]);
      final played = await PlayedExecutor.on(stage);
      await played.executor.add(film.order);
      await played.until<StateRunning>(film.id);
      await aWhile(50);
      expect(stage.progress.shown, isEmpty);
      gate.open();
      await played.until<StateDone>(film.id);
    });

    test('a Cancel there pauses, also after a kill', () async {
      final film = CaseFilm(stage, 1, size: 600000);
      final played = await running(film);
      stage.progress.cancels.add(film.id);
      final paused = await played.until<StatePaused>(film.id);
      expect(paused.by, PausedBy.systemProgress);
      expect(paused.bytes, greaterThan(0));
      await played.waitUntil(
        () => stage.progress.paused.contains(film.id),
        'the system is told, and may put the app to sleep',
      );
      expect(stage.system.tasks, isEmpty);
      await stage.kill();
      final again = await PlayedExecutor.on(stage);
      final found = again.found[film.id]! as StatePaused;
      expect((found.by, found.bytes), (paused.by, paused.bytes));

      // The person starts it, and pauses it here: that is another thing.
      stage.server.at(film.path, [const SaysNothing()]);
      await again.executor.add(film.order);
      await again.executor.pause(film.id);
      await stage.kill();
      final third = await PlayedExecutor.on(stage);
      expect((third.found[film.id]! as StatePaused).by, PausedBy.order);
    });
  });

  group('the words of a notification', () {
    test('a first try says that it stopped, one of its own does not', () async {
      final film = CaseFilm(stage, 1);
      stage.server.at(film.path, [
        SendStatus(503, when: Asked.first()),
        whole(film),
      ]);
      final played = await PlayedExecutor.on(stage);
      await played.executor.add(film.order);
      await played.until<StateDone>(film.id);
      expect(
        [for (final it in stage.system.orders) it.order.words],
        [
          (title: film.title, finished: 'Downloaded', stopped: 'Stopped'),
          (title: film.title, finished: 'Downloaded', stopped: null),
        ],
      );
    });

    test('are asked for when an order brings none', () async {
      final film = CaseFilm(stage, 1);
      stage.server.at(film.path, [whole(film)]);
      stage.words = (id) async => OrderWords(
        name: 'Name of $id',
        running: 'r',
        finished: 'f',
        stopped: 's',
      );
      final played = await PlayedExecutor.on(stage);
      await played.executor.add(DownloadOrder(film.recipe));
      await played.until<StateDone>(film.id);
      expect(stage.system.orders.single.order.words!.title, 'Name of v3-1');
    });
  });

  group('a site', () {
    test('that is busy is asked by one film at a time', () async {
      final films = [for (var i = 0; i < 12; i++) CaseFilm(stage, i)];
      var isBusy = true;
      stage.limits = _neverGivesUp;
      for (final film in films) {
        stage.server.at(film.path, [
          SendStatus(503, when: (_) => isBusy),
          whole(film),
        ]);
      }
      final played = await PlayedExecutor.on(stage);
      for (final film in films) {
        await played.executor.add(film.order);
      }
      for (final film in films) {
        await played.until<StateWaiting>(film.id);
      }
      final before = stage.server.requests.length;
      await aWhile(200);
      // Every 60 ms one of them, and not all twelve.
      expect(stage.server.requests.length - before, lessThanOrEqualTo(5));
      isBusy = false;
      for (final film in films) {
        await film.requireWhole(await played.until<StateDone>(film.id));
      }
    });

    test('that refuses a second film gives it when it is alone', () async {
      final [first, second] = [
        CaseFilm(stage, 1, size: 600000),
        CaseFilm(stage, 2),
      ];
      final gate = slowly(first);
      stage.server.at(second.path, [
        const SendStatus(403, when: Asked.withAnotherFilm),
        whole(second),
      ]);
      final played = await PlayedExecutor.on(stage);
      await played.executor.add(first.order);
      await played.until<StateRunning>(first.id);
      await played.executor.add(second.order);
      await played.until<StateWaiting>(second.id);
      await aWhile();
      expect(second.asked, 1);
      gate.open();
      await second.requireWhole(await played.until<StateDone>(second.id));
    });

    test('that serves one film at a time is believed only when it is asked for '
        'one', () async {
      final films = [for (var i = 0; i < 3; i++) CaseFilm(stage, i)];
      for (final film in films) {
        stage.server.at(film.path, [
          const SendStatus(403, when: Asked.withAnotherFilm),
          SendFilm(
            film.film,
            mark: '"a"',
            stretch: film.film.size ~/ 4,
            valve: () => aWhile(20),
          ),
        ]);
      }
      final played = await PlayedExecutor.on(stage);
      // Dart asks for each of them first, and all at once.
      await Future.wait([
        for (final film in films)
          played.executor.add(
            DownloadOrder(
              _with(film, headers: {'Cookie': 'sid=1'}, homeCookies: {'sid'}),
            ),
          ),
      ]);
      for (final film in films) {
        await film.requireWhole(await played.until<StateDone>(film.id));
        expect(played.toldOf(film.id).whereType<StateStopped>(), isEmpty);
      }
      expect(
        stage.server.requests.where((it) => it.status == 403),
        isNotEmpty,
        reason: 'they did come at once',
      );
    });

    test(
      'is asked by Dart when the system finds nothing at an address',
      () async {
        final [gone, moved] = [CaseFilm(stage, 1), CaseFilm(stage, 2)];
        stage.server
          ..at(gone.path, [const SendStatus(404)])
          // An ordinary link, whose last address was over once.
          ..at(moved.path, [SendElsewhere('${stage.server.address('/cdn')}')])
          ..at('/cdn', [SendStatus(404, when: Asked.first()), whole(moved)]);
        final played = await PlayedExecutor.on(stage);
        await played.executor.add(gone.order);
        final stopped = await played.until<StateStopped>(gone.id);
        expect(stopped.reason, StopReason.refused);
        expect(gone.asked, 2);
        await played.executor.add(moved.order);
        await moved.requireWhole(await played.until<StateDone>(moved.id));
        expect(played.toldOf(moved.id).whereType<StateStopped>(), isEmpty);
      },
    );

    test('that wants to see a browser says so', () async {
      final film = CaseFilm(stage, 1);
      stage.server.at(film.path, [const SendText.page(status: 403).withCheck]);
      final played = await PlayedExecutor.on(stage);
      await played.executor.add(film.order);
      final stopped = await played.until<StateStopped>(film.id);
      expect(stopped.reason, StopReason.botCheck);
    });
  });

  group('what has arrived', () {
    for (final (name, step, reason) in [
      ('a playlist', const SendText.playlist(), StopReason.playlist),
    ]) {
      test('is looked at: $name is no film', () async {
        final film = CaseFilm(stage, 1);
        stage.server.at(film.path, [step]);
        final played = await PlayedExecutor.on(stage);
        await played.executor.add(film.order);
        final stopped = await played.until<StateStopped>(film.id);
        expect(stopped.reason, reason);
        expect(await stage.list(), isEmpty);
      });
    }

    group('without a size', () {
      SendFilm sizeless(CaseFilm film, {When? when, int? cutAfter}) => SendFilm(
        film.film,
        mark: '"a"',
        saysSize: false,
        cutAfter: cutAfter,
        when: when,
      );

      test('is asked for its last byte, once', () async {
        final film = CaseFilm(stage, 1);
        stage.server.at(film.path, [sizeless(film)]);
        final played = await PlayedExecutor.on(stage);
        await played.executor.add(film.order);
        await film.requireWhole(await played.until<StateDone>(film.id));
        expect(asked(film), [null, film.film.size - 1]);
      });

      test('is not asked for when its size was known before', () async {
        final film = CaseFilm(stage, 1);
        stage.server.at(film.path, [sizeless(film)]);
        final played = await PlayedExecutor.on(stage);
        final recipe = film.recipe;
        await played.executor.add(
          DownloadOrder(
            Recipe(
              id: film.id,
              added: recipe.added,
              address: recipe.address,
              site: recipe.site,
              headers: recipe.headers,
              target: recipe.target,
              part: recipe.part,
              size: film.film.size,
            ),
          ),
        );
        await film.requireWhole(await played.until<StateDone>(film.id));
        expect(asked(film), [null]);
      });

      test('is done though its link was good for one time', () async {
        final film = CaseFilm(stage, 1);
        stage.server.at(film.path, [
          sizeless(film, when: Asked.first()),
          const SendStatus(403),
        ]);
        final played = await PlayedExecutor.on(stage);
        await played.executor.add(film.order);
        await film.requireWhole(await played.until<StateDone>(film.id));
      });

      test('is not taken for whole on the word of another link', () async {
        final film = CaseFilm(stage, 1);
        stage.server
          ..at(film.path, [
            // Cut, and then nobody says so.
            SendFilm(
              SeedFilm(8, 60000),
              saysSize: false,
              cutAfter: 50000,
              when: Asked.first(),
            ),
            const SendStatus(503),
          ])
          // Shorter than what is there, so it has no such last byte.
          ..at('/another', [
            SendFilm(SeedFilm(film.number, 40000), mark: '"b"'),
          ]);
        final played = await PlayedExecutor.on(stage);
        await played.executor.add(film.order);
        final stopped = await played.until<StateStopped>(film.id);
        expect((stopped.reason, stopped.bytes), (StopReason.busy, 50000));

        final shorter = CaseFilm(stage, 1, size: 40000);
        await played.executor.add(
          DownloadOrder(
            film.recipeAt(
              at: '${stage.server.address('/another')}',
              justChosen: true,
            ),
          ),
        );
        await shorter.requireWhole(await played.until<StateDone>(film.id));
      });

      test('waits for a site that is busy, and is not fetched again', () async {
        final film = CaseFilm(stage, 1);
        stage.server.at(film.path, [
          sizeless(film, when: Asked.first()),
          SendStatus(503, when: Asked.first(2)),
          sizeless(film),
        ]);
        final played = await PlayedExecutor.on(stage);
        await played.executor.add(film.order);
        await film.requireWhole(await played.until<StateDone>(film.id));
        final last = film.film.size - 1;
        expect(asked(film), [null, last, last]);
      });

      test(
        'is paused while its end is asked for, and nothing of it is lost',
        () async {
          final film = CaseFilm(stage, 1);
          final never = Valve();
          stage.server.at(film.path, [
            sizeless(film, when: Asked.first()),
            SendFilm(film.film, mark: '"a"', valve: never.next),
          ]);
          final played = await PlayedExecutor.on(stage);
          await played.executor.add(film.order);
          await played.waitUntil(() => asked(film).length == 2, 'the question');
          await played.executor
              .pause(film.id)
              .timeout(const Duration(seconds: 2));
          final paused = played.states[film.id];
          expect(paused, isA<StatePaused>());
          expect(paused!.bytes, film.film.size);

          await stage.kill();
          final again = await PlayedExecutor.on(stage);
          expect(again.found[film.id], isA<StatePaused>());
          stage.server.at(film.path, [sizeless(film)]);
          await again.executor.add(film.order);
          await film.requireWhole(await again.until<StateDone>(film.id));
          expect(asked(film).where((from) => from == null), hasLength(1));
        },
      );
    });

    test('never takes the place of a file that is there', () async {
      final film = CaseFilm(stage, 1);
      stage.server.at(film.path, [whole(film)]);
      await File(film.place).create(recursive: true);
      await File(film.place).writeAsString("somebody's");
      final played = await PlayedExecutor.on(stage);
      await played.executor.add(film.order);
      final done = await played.until<StateDone>(film.id);
      expect(done.path, isNot(film.place));
      expect(await File(film.place).readAsString(), "somebody's");
      expect(File(done.path).lengthSync(), film.film.size);
    });

    test('is told again by a removal, and known until forgotten', () async {
      final film = CaseFilm(stage, 1);
      stage.server.at(film.path, [whole(film)]);
      final played = await PlayedExecutor.on(stage);
      await played.executor.add(film.order);
      await played.until<StateDone>(film.id);
      played.told.clear();
      await played.executor.remove(film.id);
      expect(played.told.single.state, isA<StateDone>());
      await stage.kill();
      final again = await PlayedExecutor.on(stage);
      expect(again.found[film.id], isA<StateDone>());
      await again.executor.forget(film.id);
      await stage.kill();
      expect((await PlayedExecutor.on(stage)).found, isEmpty);
    });
  });

  test('without a network it waits, though the system says nothing', () async {
    final film = CaseFilm(stage, 1, size: 600000);
    final gate = slowly(film);
    final played = await PlayedExecutor.on(stage);
    await played.executor.add(film.order);
    await played.until<StateRunning>(film.id);
    played.executor.network(isThere: false);
    final waiting = await played.until<StateWaiting>(film.id);
    expect(waiting.reason, WaitReason.noNetwork);
    played.executor.network(isThere: true);
    gate.open();
    await film.requireWhole(await played.until<StateDone>(film.id));
    expect(film.asked, 1);
  });

  test('what an earlier hand-over says late is not heard', () async {
    final film = CaseFilm(stage, 1, size: 600000);
    final played = await running(film);
    final number = stage.system.orders.single.order.number;
    stage.app.say(SystemFailed(film.id, number - 1, status: 410));
    await aWhile();
    expect(played.states[film.id], isA<StateRunning>());
  });
}

Recipe _with(
  CaseFilm film, {
  required Map<String, String> headers,
  Set<String> homeCookies = const {},
}) {
  final Recipe(:id, :added, :address, :site, :target, :part) = film.recipe;
  return Recipe(
    id: id,
    added: added,
    address: address,
    site: site,
    headers: headers,
    homeCookies: homeCookies,
    target: target,
    part: part,
  );
}

extension on SendText {
  /// With the mark by which a bot check is known.
  SendText get withCheck => SendText(
    text,
    status: status,
    headers: const {'cf-mitigated': 'challenge', 'server': 'cloudflare'},
  );
}

final class _Stage implements ExecutorStage {
  _Stage._(this.server, this._root, this.system);

  static Future<_Stage> open() async {
    final folder = await Directory.systemTemp.createTemp('ios');
    final root = Directory(await folder.resolveSymbolicLinks());
    final system = Directory(p.join(root.path, 'system'))..createSync();
    final stage = _Stage._(await FilmServer.start(), root, FakeSystem(system));
    Directory(stage.films).createSync(recursive: true);
    return stage;
  }

  @override
  final FilmServer server;
  final Directory _root;
  final FakeSystem system;
  final FakeProgress progress = FakeProgress();
  final List<String> faults = [];

  /// What the next executor goes by.
  EngineLimits limits = _limits;
  final DohResolver _names = DohResolver();
  late final Asker _asker = Asker.through(_names, limits: _limits);
  late FakeSystemDownloader app;
  Future<OrderWords?> Function(String id)? words;
  PackageExecutor? _executor;
  int _moves = 0;

  /// The app's own folder, which iOS names anew with each update.
  String get _own => p.join(_root.path, 'app-$_moves');
  String get engine => p.join(_own, 'Library', 'engine');
  String get documents => p.join(_own, 'Documents');

  @override
  String get films => p.join(documents, 'Skystream');

  /// Installs an update.
  Future<void> move() async {
    final before = _own;
    _moves++;
    await Directory(before).rename(_own);
  }

  @override
  Future<PackageExecutor> start(ExecutorSettings settings) async {
    await Directory(p.dirname(engine)).create(recursive: true);
    return _executor = PackageExecutor(
      system: app = system.connect(),
      folder: engine,
      documents: documents,
      asker: _asker,
      isInternetThere: () async => true,
      wordsOf: (id) async => words?.call(id),
      progress: progress,
      limits: limits,
      onFault: faults.add,
    );
  }

  /// The system goes on with what it has.
  @override
  Future<void> kill() async {
    await _executor?.close();
    _executor = null;
  }

  Future<void> close() async {
    await kill();
    await system.close();
    _asker.close();
    await server.close();
    await _root.delete(recursive: true);
    expect(faults, isEmpty);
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
