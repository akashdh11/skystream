// Plan 5C, R1, R4 and R9: the download manager beside an engine that goes on
// without the app. What the person wants reaches it, whichever of the two was
// there first, and it hears of what only the app can do.
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_data/sky_data.dart'
    show DownloadFile, DownloadLink, DownloadRoot;
import 'package:sky_downloads/sky_downloads.dart';
import 'package:skystream/common/downloads/download_link.dart';
import 'package:skystream/common/downloads/link_finder.dart';
import 'package:skystream/common/downloads/title_downloads.dart';

import 'support/download_bench.dart';

const _byNotice = StatePaused(PausedBy.notification);
const _running = StateRunning(bytes: 1, total: 10);

/// The same pause as the next engine tells of it, which knows other numbers.
const _byNoticeAnew = StatePaused(PausedBy.notification, bytes: 1, total: 99);

/// A row's link that is dead, and whose file debrid fetches anew.
DownloadLink _fetchedBy(DownloadBench bench) => DebridFetch.on(
  SavedLink.of(linkTo('v3-b'), siteOf: bench.sites.siteOf)!.toLink(),
  DebridFetch(sinceMs: DateTime.now().millisecondsSinceEpoch),
);

/// What was said, without what says the same once more: that only has the engine
/// wait for longer.
List<bool> _changes(List<bool> said) => [
  for (final (i, more) in said.indexed)
    if (i == 0 || said[i - 1] != more) more,
];

void main() {
  late DownloadBench bench;
  setUp(() => bench = DownloadBench()..world.isAlone = true);

  final series = seriesOf(
    1,
    episodes: [for (var n = 1; n <= 6; n++) episodeOf(n)],
  );

  /// The ids of the six episodes, in their order.
  Future<List<String>> ids() async {
    final records = [
      for (final row in await bench.rows())
        (await bench.store.record(row.taskId))!,
    ]..sort((a, b) => a.episode!.episode.compareTo(b.episode!.episode));
    return [for (final it in records) it.taskId];
  }

  /// The app with a season of which one runs, the next one waits for its place,
  /// and four have no link yet.
  Future<AppRun> season() async {
    bench.finder.onFind = (wanted, _) =>
        LinkFound(linkTo('e${wanted.episode!.episode}'));
    final run = bench.open();
    for (final episode in series.episodes!) {
      final request = DownloadRequest(
        item: series,
        episode: episode,
        like: linkTo('picked'),
      );
      expect(await run.manager.start(request), DownloadStart.started);
    }
    await until(() => bench.world.toldTo('add').length == 1);
    bench.world.say(bench.world.toldTo('add').single, _running);
    await until(() => bench.world.toldTo('add').length == 2);
    await pumpEventQueue(times: 50);
    return run;
  }

  Future<List<DownloadPhase?>> phases() async => [
    for (final id in await ids()) await bench.phaseOf(id),
  ];

  group('"Pause all" in the notification', () {
    test('while the app hears it: all of a season is paused, and no other link '
        'is looked for. One goes on alone', () async {
      final run = await season();
      final all = await ids();
      for (final id in all.take(2)) {
        bench.world.say(id, _byNotice);
      }
      await until(
        () async =>
            (await phases()).every((phase) => phase == DownloadPhase.paused),
      );
      await run.manager.attend();
      await pumpEventQueue(times: 100);
      expect(await phases(), everyElement(DownloadPhase.paused));
      expect(bench.world.toldTo('add'), hasLength(2));
      expect(bench.finder.asked, hasLength(2));

      expect(await run.manager.resumeTask(all[3]), isTrue);
      await until(() => bench.world.toldTo('add').length == 3);
      expect(bench.world.toldTo('add').last, all[3]);
      await pumpEventQueue(times: 100);
      expect(
        (await phases()).where((phase) => phase == DownloadPhase.paused),
        hasLength(5),
      );
    });

    test('while no engine is there: the app pauses all itself, and what is '
        'asked for after that goes on', () async {
      final run = await season();
      final all = await ids();
      for (final id in all.take(2)) {
        bench.world.say(id, const StateWaiting(WaitReason.noNetwork));
      }
      await until(
        () async => await bench.phaseOf(all.first) == DownloadPhase.waiting,
      );
      bench.world.isAway = true;
      await bench.world.pauseAll!();
      expect(await phases(), everyElement(DownloadPhase.paused));
      expect(bench.world.left[all.first], LeftOrder.paused);
      expect(
        bench.world.inVain,
        0,
        reason: 'An engine that came for this would say that nothing is left.',
      );
      await until(() => bench.world.withoutLink == 0);
      await until(() => !run.manager.isAtWork.value);
      // The page opens, and an engine comes.
      bench.world
        ..isAway = false
        ..ready.add(null);
      await run.manager.attend();
      await pumpEventQueue(times: 100);
      expect(await phases(), everyElement(DownloadPhase.paused));
      expect(await run.manager.resumeTask(all[3]), isTrue);
      await until(() => bench.world.toldTo('add').contains(all[3]));
      expect(await bench.phaseOf(all.first), DownloadPhase.paused);
      await run.manager.close();
      expect(bench.world.pauseAll, isNull);
    });

    test('while an engine comes: the app tells it, and when it cannot, the '
        'next one has to hear of it', () async {
      final run = await season();
      final all = await ids();
      bench.world
        ..isEngineThere = true
        ..isAway = true;
      await expectLater(bench.world.pauseAll!(), throwsStateError);
      expect(await phases(), everyElement(DownloadPhase.paused));
      bench.world.isAway = false;
      expect(await run.manager.resumeTask(all.first), isTrue);
      await bench.world.pauseAll!();
      expect(bench.world.toldTo('pause'), contains(all.first));
    });

    test('in the app that ended before the engine heard of it: the next one '
        'looks at that engine though all rows are paused', () async {
      await bench.row('v3-a', phase: DownloadPhase.paused);
      bench.world.states['v3-a'] = _running;
      final idle = bench.open();
      await idle.manager.attend();
      expect(bench.world.made, 0, reason: 'No engine, and nothing to do.');
      bench.world.isEngineThere = true;
      await idle.manager.attend();
      await until(() => bench.world.toldTo('pause').contains('v3-a'));
      expect(await bench.phaseOf('v3-a'), DownloadPhase.paused);
    });

    test(
      'while the app was closed: the next start pauses the rest too, but not '
      'what the person has asked for since',
      () async {
        final before = await season();
        final all = await ids();
        await before.manager.pauseTask(all[4]);
        await before.manager.close();
        for (final id in all.take(2)) {
          bench.world.states[id] = _byNotice;
        }
        final run = bench.open();
        expect(await run.manager.resumeTask(all[4]), isTrue);
        await until(() => bench.world.toldTo('add').length == 3);
        await run.manager.attend();
        await pumpEventQueue(times: 100);
        expect(bench.world.toldTo('add').last, all[4]);
        for (final id in all) {
          expect(
            await bench.phaseOf(id) == DownloadPhase.paused,
            id != all[4],
            reason: id,
          );
        }
      },
    );

    test('told once more with other numbers, as by the next engine, is no new '
        'one: what was resumed since goes on. The next press counts', () async {
      final run = await season();
      final all = await ids();
      for (final id in all.take(2)) {
        bench.world.say(id, _byNotice);
      }
      Future<bool> allArePaused() async =>
          (await phases()).every((phase) => phase == DownloadPhase.paused);
      await until(allArePaused);
      // Neither gets as far as the engine.
      bench.finder.onFind = (_, _) => const NotNow(NotNowReason.noInternet);
      final resumed = all.sublist(4);
      for (final id in resumed) {
        await run.manager.resumeTask(id);
      }
      await pumpEventQueue(times: 50);
      bench.world.say(all.first, _byNoticeAnew);
      await pumpEventQueue(times: 100);
      for (final id in all) {
        expect(
          await bench.phaseOf(id) == DownloadPhase.paused,
          !resumed.contains(id),
          reason: id,
        );
      }

      await run.manager.resumeTask(all.first);
      bench.world
        ..say(all.first, _running)
        ..say(all.first, _byNotice);
      await until(allArePaused);
    });

    test('told once more by the engine that a "Resume all" has brought: what '
        'has no link yet goes on too', () async {
      final run = await season();
      final all = await ids();
      for (final id in all.take(2)) {
        bench.world.say(id, _byNotice);
      }
      await until(
        () async =>
            (await phases()).every((phase) => phase == DownloadPhase.paused),
      );
      bench.finder.onFind = (_, _) => const NotNow(NotNowReason.noInternet);
      // It says how things stood before it takes the order. By then the person
      // has resumed them all.
      bench.world.meanwhile = (order, id) async {
        if (order != 'add' || id != all.first) return;
        await until(
          () async => !(await phases()).contains(DownloadPhase.paused),
        );
        bench.world.say(id, _byNoticeAnew);
        await pumpEventQueue(times: 50);
      };
      await run.manager.resumeAll();
      await until(() => bench.world.toldTo('add').contains(all.first));
      await pumpEventQueue(times: 200);
      expect(await phases(), isNot(contains(DownloadPhase.paused)));

      // From then on a press is a press.
      bench.world.say(all.first, _byNotice);
      await until(
        () async =>
            (await phases())
                .sublist(2)
                .every((phase) => phase == DownloadPhase.paused) &&
            await bench.phaseOf(all.first) == DownloadPhase.paused,
      );
    });

    test('is older than a Resume that found no engine, also when the next one '
        'tells of it with other numbers', () async {
      await bench.row('v3-a');
      final run = bench.open();
      await run.manager.attend();
      bench.world
        ..say('v3-a', _running)
        ..say('v3-a', _byNotice);
      await until(
        () async => await bench.phaseOf('v3-a') == DownloadPhase.paused,
      );
      bench.world.isAway = true;
      expect(await run.manager.resumeTask('v3-a'), isTrue);
      bench.world
        ..isAway = false
        ..told.clear()
        ..say('v3-a', _byNoticeAnew);
      await until(() => bench.world.toldTo('add').isNotEmpty);
      await pumpEventQueue(times: 100);
      expect(await bench.phaseOf('v3-a'), DownloadPhase.queued);
    });

    test('counts for one that the app has paused and resumed while there was no '
        'engine: it was at work since', () async {
      await bench.row('v3-a');
      bench.world.isAway = true;
      final run = bench.open();
      await run.manager.attend();
      await run.manager.pauseTask('v3-a');
      expect(await run.manager.resumeTask('v3-a'), isTrue);
      // The engine that comes goes on with it by itself, and it waits its turn.
      bench.world.states['v3-a'] = const StateQueued();
      bench.world
        ..isAway = false
        ..ready.add(null);
      await until(() => bench.world.made > 0);
      await pumpEventQueue(times: 100);
      bench.world
        ..told.clear()
        ..say('v3-a', _byNotice);
      await until(
        () async => await bench.phaseOf('v3-a') == DownloadPhase.paused,
      );
      await pumpEventQueue(times: 100);
      expect(await bench.phaseOf('v3-a'), DownloadPhase.paused);
      expect(bench.world.toldTo('add'), isEmpty);
    });

    test(
      'while the app was closed: also one for which debrid still fetches the '
      'file, whichever of the two is older',
      () async {
        for (final debridsAge in [1, 200]) {
          final bench = DownloadBench()..world.isAlone = true;
          bench.finder.onFind = (_, _) => const NotNow(NotNowReason.noInternet);
          await bench.row('v3-a', age: 100);
          await bench.row(
            'v3-b',
            item: filmOf(2),
            age: debridsAge,
            phase: DownloadPhase.waiting,
            problem: DownloadProblem.debridFetches,
            link: _fetchedBy(bench),
          );
          bench.world.states['v3-a'] = _byNotice;
          final run = bench.open();
          await run.manager.attend();
          await pumpEventQueue(times: 100);
          for (final id in ['v3-a', 'v3-b']) {
            expect(
              await bench.phaseOf(id),
              DownloadPhase.paused,
              reason: '$id, debrid age $debridsAge',
            );
          }
        }
      },
    );

    test('of a week ago pauses nothing that was started since', () async {
      final before = await season();
      final all = await ids();
      for (final id in all.take(2)) {
        bench.world.say(id, _byNotice);
      }
      await until(
        () async =>
            (await phases()).every((phase) => phase == DownloadPhase.paused),
      );
      bench.world.onAdd = (_, _) => _running;
      bench.finder.onFind = (_, _) => const NotNow(NotNowReason.noInternet);
      await before.manager.resumeTask(all[5]);
      await before.manager.close();
      final run = bench.open();
      await run.manager.attend();
      await pumpEventQueue(times: 100);
      expect(await bench.phaseOf(all[5]), isNot(DownloadPhase.paused));
    });
  });

  group('the engine hears', () {
    test('that more is coming while a link is looked for, until it is handed '
        'over', () async {
      final gate = Completer<LinkSearch>();
      final run = bench.open();
      await bench.row('v3-a');
      await run.manager.attend();
      bench.finder.onFind = (_, _) => gate.future;
      expect(bench.world.expected, isEmpty);
      bench.world.say('v3-a', const StateStopped(StopReason.refused));
      await until(() => bench.finder.asked.isNotEmpty);
      expect(_changes(bench.world.expected), [true]);
      expect(bench.world.isSearching, isTrue);
      var whenAdded = <bool>[];
      bench.world.meanwhile = (order, _) async =>
          whenAdded = _changes(bench.world.expected);
      gate.complete(LinkFound(linkTo('new')));
      await until(() => !bench.world.expected.last);
      expect(_changes(bench.world.expected), [true, false]);
      expect(whenAdded, [true]);
      expect(bench.world.toldTo('add'), hasLength(2));
    });

    test('the same while a bot check is solved', () async {
      final gate = Completer<Map<String, String>?>();
      bench.sites.onSolve = (_) => gate.future;
      final run = bench.open();
      await bench.row('v3-a');
      await run.manager.attend();
      bench.world.say('v3-a', const StateStopped(StopReason.botCheck));
      await until(() => bench.sites.solved.isNotEmpty);
      expect(_changes(bench.world.expected), [true]);
      expect(bench.world.isSearching, isTrue);
      gate.complete({'cf_clearance': 'made-up-cookie'});
      await until(() => bench.world.toldTo('add').length == 2);
      await until(() => !bench.world.expected.last);
      expect(_changes(bench.world.expected), [true, false]);
    });

    test('that more may come as soon as one has stopped or is done, before '
        'anything is read', () async {
      final run = bench.open();
      await bench.row('v3-a');
      await run.manager.attend();
      for (final state in [
        const StateStopped(StopReason.noSpace),
        const StateStopped(StopReason.botCheck),
        StateDone(bench.film('v3-a'), size: 10),
      ]) {
        bench.world
          ..expected.clear()
          ..say('v3-a', state);
        await null;
        expect(bench.world.expected, [true]);
        expect(bench.world.isSearching, isFalse, reason: 'No link is wanted.');
        await until(() => !bench.world.expected.last);
        expect(_changes(bench.world.expected), [true, false]);
      }
      bench.world.expected.clear();
      bench.world.say('v3-a', const StateWaiting(WaitReason.busy));
      await pumpEventQueue();
      expect(bench.world.expected, isEmpty);
    });

    test('it anew when one is done while a search is under way: that one may '
        'have used up its time', () async {
      final gate = Completer<LinkSearch>();
      final run = bench.open();
      await bench.row('v3-a');
      await bench.row('v3-b');
      await run.manager.attend();
      bench.finder.onFind = (_, _) => gate.future;
      bench.world.say('v3-a', const StateStopped(StopReason.refused));
      await until(() => bench.finder.asked.isNotEmpty);
      await pumpEventQueue();
      bench.world
        ..expected.clear()
        ..say('v3-b', StateDone(bench.film('v3-b'), size: 10));
      await null;
      expect(bench.world.expected, [true]);
      expect(bench.world.isSearching, isTrue, reason: 'For the other one.');
      gate.complete(const NoLinkFound());
      await until(() => !bench.world.expected.last);
    });

    test('of one for which debrid still fetches the file, too', () async {
      bench.finder.onFind = (_, _) => const NotNow(NotNowReason.noInternet);
      await bench.row(
        'v3-b',
        phase: DownloadPhase.waiting,
        problem: DownloadProblem.debridFetches,
        link: _fetchedBy(bench),
      );
      final run = bench.open();
      await run.manager.attend();
      await until(() => bench.world.withoutLink == 1);
      await run.manager.pauseTask('v3-b');
      await until(() => bench.world.withoutLink == 0);
    });

    test('how many need a link before it can go on with them', () async {
      final run = await season();
      final all = await ids();
      await until(() => bench.world.withoutLink == 4);
      await run.manager.pauseTask(all[5]);
      await until(() => bench.world.withoutLink == 3);
      await run.manager.remove([all[4]]);
      await until(() => bench.world.withoutLink == 2);
      bench.world.say(all[1], _running);
      await until(() => bench.world.withoutLink == 1);
      await run.manager.pauseAll();
      await until(() => bench.world.withoutLink == 0);
    });
  });

  group('an engine that comes late', () {
    test('gets what waits for it at once, also before the app has reached '
        'any', () async {
      for (final hasReached in [true, false]) {
        final bench = DownloadBench()..world.isAlone = true;
        final run = bench.open();
        await bench.row('v3-a');
        if (hasReached) await run.manager.attend();
        await run.manager.pauseTask('v3-a');
        bench.world
          ..isAway = true
          ..told.clear();
        expect(await run.manager.resumeTask('v3-a'), isTrue);
        await pumpEventQueue(times: 50);
        expect(await bench.phaseOf('v3-a'), DownloadPhase.queued);
        bench.world
          ..isAway = false
          ..ready.add(null);
        await until(() => bench.world.toldTo('add').isNotEmpty);
        await pumpEventQueue(times: 50);
        expect(bench.world.toldTo('add'), ['v3-a']);
      }
    });

    test('is asked for once more after a while, and then no more', () async {
      bench.engineAgain = const Duration(milliseconds: 50);
      bench.world.isAway = true;
      await bench.row('v3-a');
      final run = bench.open();
      await run.manager.attend();
      expect(bench.world.made, 1);
      await until(() => bench.world.made == 2);
      await Future<void>.delayed(const Duration(milliseconds: 300));
      expect(bench.world.made, 2);

      // The next one that is asked for in vain is tried again too.
      await run.manager.attend();
      expect(bench.world.made, 3);
      bench.world.isAway = false;
      await until(() => bench.world.toldTo('add').isNotEmpty);
      expect(bench.world.made, 4);
    });

    test('hears of a Pause then. Until that it is asked for once more after a '
        'while, and not on and on', () async {
      bench.engineAgain = const Duration(milliseconds: 300);
      await bench.row('v3-a');
      final run = bench.open();
      await run.manager.attend();
      bench.world.say('v3-a', _running);
      // Matched before the Pause, or that match would be an order of its own.
      await pumpEventQueue(times: 50);
      bench.world.isAway = true;
      await run.manager.pauseTask('v3-a');
      await run.manager.attend();
      expect(bench.world.inVain, 2, reason: 'The Pause, and the look.');
      await until(() => bench.world.inVain == 3);
      await Future<void>.delayed(const Duration(milliseconds: 800));
      expect(bench.world.inVain, 3);

      // The same when it says something itself as it goes.
      bench.world.say('v3-a', const StateQueued());
      await Future<void>.delayed(const Duration(milliseconds: 800));
      expect(bench.world.inVain, 5);

      bench.world
        ..isAway = false
        ..ready.add(null);
      await until(() => bench.world.toldTo('pause').isNotEmpty);
      expect(bench.world.states['v3-a'], isA<StatePaused>());
      expect(await bench.phaseOf('v3-a'), DownloadPhase.paused);
    });

    test('is not waited for by the Cancel of an episode that never had a '
        'link', () async {
      final run = await season();
      final last = (await ids()).last;
      bench.world.isAway = true;
      final inVain = bench.world.inVain;
      expect((await run.manager.remove([last])).gone, {last});
      expect(await bench.store.removing(), isEmpty);
      expect(await ids(), hasLength(5));
      expect(bench.world.left, isEmpty);
      expect(bench.world.inVain, inVain);
    });

    test('one without a link that has to stay is paused by its Cancel: nothing '
        'looks for a link on its own', () async {
      await bench.row(
        'v3-a',
        phase: DownloadPhase.queued,
        link: LinkPattern.of(linkTo('picked')).toLink(),
        // A folder that this device doesn't have.
        file: const DownloadFile('a.mkv', root: DownloadRoot.documents),
      );
      final run = bench.open(goesOnByItself: false);
      expect((await run.manager.remove(['v3-a'])).refused, {'v3-a'});
      expect(await bench.phaseOf('v3-a'), DownloadPhase.paused);
      expect(bench.world.made, 0);
    });

    test('asks for nothing when there is nothing to do', () async {
      bench.world.isAway = true;
      await bench.row('v3-a');
      final run = bench.open();
      await run.manager.attend();
      await run.manager.pauseTask('v3-a');
      final made = bench.world.made;
      bench.world
        ..isAway = false
        ..ready.add(null);
      await pumpEventQueue(times: 50);
      expect(bench.world.made, made);
    });
  });
}
