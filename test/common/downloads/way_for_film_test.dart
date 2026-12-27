// What the player and the downloads tell each other about the line, on the
// downloads' side: with a stand-in for the executor, and through the manager
// with a film that really leaves its line.
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show StreamResult;
import 'package:sky_downloads/sky_downloads.dart';
import 'package:sky_downloads/testing.dart' show SeedFilm, SendFilm, Valve;
import 'package:skystream/common/downloads/title_downloads.dart';
import 'package:skystream/common/downloads/way_for_film.dart';
import 'package:skystream/common/playback/player_line.dart';

import '../../support/fake_download_executor.dart';
import 'support/download_bench.dart';
import 'support/own_stage.dart';

void main() {
  late FakeExecutorWorld world;
  late PlayerLine line;
  late WayForFilm way;
  late DownloadExecutor executor;

  setUp(() {
    world = FakeExecutorWorld();
    line = PlayerLine();
    way = WayForFilm(line);
    executor = world.handle().make();
  });

  test('says it at once, again every 30 seconds, and when it is over', () {
    fakeAsync((time) {
      way.serve(executor);
      time.elapse(const Duration(minutes: 5));
      expect(world.told, isEmpty);

      line.ask();
      expect(world.told, ['makeWay true']);
      for (var i = 0; i < 3; i++) {
        time.elapse(const Duration(seconds: 30));
        line.ask();
      }
      expect(world.told, List.filled(4, 'makeWay true'));

      line.giveBack();
      expect(world.told.last, 'makeWay false');
      time.elapse(const Duration(minutes: 5));
      expect(world.told, hasLength(5));
      way.close();
      expect(world.told, hasLength(5));
    });
  });

  test('an executor that comes later hears it at once', () {
    fakeAsync((time) {
      line.ask();
      time.elapse(const Duration(seconds: 40));
      expect(world.told, isEmpty);
      way.serve(executor);
      expect(world.told, ['makeWay true']);
      way.close();
      expect(world.told, ['makeWay true', 'makeWay false']);
      time.elapse(const Duration(minutes: 5));
      expect(world.told, hasLength(2));
    });
  });

  test('tells the player whether a download has left the line', () async {
    way.serve(executor);
    line.ask();
    expect(line.downloadRests.value, isFalse);
    world.madeWay.add(true);
    await pumpEventQueue();
    expect(line.downloadRests.value, isTrue);
    world.madeWay.add(false);
    await pumpEventQueue();
    expect(line.downloadRests.value, isFalse);

    world.madeWay.add(true);
    await pumpEventQueue();
    var changes = 0;
    line.downloadRests.addListener(() => changes++);
    way.close();
    world.madeWay.add(false);
    await pumpEventQueue();
    way.serve(executor);
    expect(
      changes,
      0,
      reason: 'It ends with a provider, where none may change.',
    );
    WayForFilm(line).serve(executor);
    expect(line.downloadRests.value, isFalse, reason: 'Nobody knows of one.');
    line.dispose();
  });

  test('when there is no executor any more, nothing rests, and the next one '
      'hears it', () async {
    way.serve(executor);
    line.ask();
    world.madeWay.add(true);
    await pumpEventQueue();
    way.serve(null);
    expect(line.downloadRests.value, isFalse);
    expect(world.told, ['makeWay true']);
    way.serve(executor);
    expect(world.told, ['makeWay true', 'makeWay true']);
    way.close();
  });

  test('through the manager: a film that is low already is said before the '
      'engine begins, and what the engine says at once is heard', () async {
    final bench = DownloadBench();
    var isServed = false;
    bench.world.whileAttaching = () {
      isServed = bench.world.told.contains('makeWay true');
      // As one that has made way for another start of the app.
      bench.world.madeWay.add(true);
    };
    bench.line.ask();
    final run = bench.open();
    await run.manager.start(
      DownloadRequest(item: filmOf(1), link: linkTo('film')),
    );
    await until(() => bench.line.downloadRests.value);
    expect(isServed, isTrue);
    bench.line.giveBack();
  });

  test('through the manager: a film that arrives leaves its line, and is whole '
      'in the end', () async {
    final bench = DownloadBench();
    final stage = await OwnStage.open(usual: bench.device.usual);
    addTearDown(stage.close);
    bench.engine = (_) => stage.engine();
    final film = SeedFilm(1, 400000);
    final gate = Valve()..let(20);
    stage.server.at('/film', [SendFilm(film, stretch: 4000, valve: gate.next)]);
    final run = bench.open();
    final started = await run.manager.start(
      DownloadRequest(
        item: filmOf(1),
        link: StreamResult(
          url: '${stage.server.address('/film')}',
          source: '1080p',
        ),
        bytes: film.size,
      ),
    );
    expect(started, DownloadStart.started);
    final id = (await bench.rows()).single.taskId;
    await until(() => gate.waiting == 1, reason: 'it arrives');

    bench.line.ask();
    await until(() => bench.line.downloadRests.value, reason: 'it rests');
    gate.open();
    await until(
      () => stage.server.requests.every((request) => request.isOver),
      reason: 'its line is closed',
    );
    // It waits, as one that has no turn yet.
    await until(
      () async => await bench.phaseOf(id) == DownloadPhase.queued,
      reason: 'its row says that it waits',
    );
    final asked = stage.server.requestsAt('/film').length;
    await Future<void>.delayed(const Duration(milliseconds: 300));
    expect(stage.server.requestsAt('/film'), hasLength(asked));

    bench.line.giveBack();
    await until(
      () async => await bench.phaseOf(id) == DownloadPhase.done,
      reason: 'it is whole',
    );
    await until(() => !bench.line.downloadRests.value, reason: 'none rests');
    expect(stage.server.requestsAt('/film').last.from, greaterThan(0));
  });
}
