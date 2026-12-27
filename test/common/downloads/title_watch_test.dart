// Plan 5B (Task 5B-8; 5B-R3 and R17): what a title's page and a row are told while
// downloads run, and what that costs.
import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderContainer;
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sky_core/sky_core.dart';
import 'package:sky_data/sky_data.dart';
import 'package:sky_downloads/sky_downloads.dart';
import 'package:skystream/common/downloads/download_ticks.dart';
import 'package:skystream/common/downloads/saved_files.dart';
import 'package:skystream/common/downloads/title_downloads.dart';
import 'package:skystream/common/downloads/title_watch.dart';

import 'support/download_bench.dart';

StateRunning _runs(int bytes, {int? speed, Duration? timeLeft}) =>
    StateRunning(bytes: bytes, total: 10, speed: speed, timeLeft: timeLeft);

void main() {
  late DownloadBench bench;
  setUp(() => bench = DownloadBench());

  final series = seriesOf(1);
  final [one, two] = [
    for (final episode in series.episodes!) DownloadId.of(series, episode),
  ];

  /// Two episodes that run, a page of theirs, and what it was told.
  Future<
    (AppRun, StreamSubscription<void>, List<Map<DownloadId, DownloadState>>)
  >
  page() async {
    for (final (index, episode) in series.episodes!.indexed) {
      await bench.row('v3-$index', item: series, episode: episode);
      bench.world.states['v3-$index'] = _runs(5);
    }
    final run = bench.open();
    final told = <Map<DownloadId, DownloadState>>[];
    final listening = run.manager.watchTitle(series).listen(told.add);
    addTearDown(listening.cancel);
    await until(() => bench.world.told.contains('ticks true'));
    await run.manager.attend();
    return (run, listening, told);
  }

  test('a tick is one event for one download: no write, and the state objects '
      'of the others stay', () async {
    final (run, _, told) = await page();
    expect(told, hasLength(1));
    run.store.writes.clear();
    var ofFirst = 0;
    var ofSecond = 0;
    addTearDown(run.ticks.listen('v3-0', () => ofFirst++));
    addTearDown(run.ticks.listen('v3-1', () => ofSecond++));

    bench.world.say(
      'v3-0',
      _runs(6, speed: 2, timeLeft: const Duration(seconds: 2)),
      isTick: true,
    );
    await until(() => told.length == 2);
    expect((ofFirst, ofSecond), (1, 0));
    expect(told.last[one], isNot(told.first[one]));
    expect(
      told.last[one],
      const DownloadState(
        phase: DownloadPhase.running,
        progress: 0.6,
        receivedBytes: 6,
        totalBytes: 10,
        bytesPerSecond: 2,
        left: Duration(seconds: 2),
      ),
    );
    expect(told.last[two], same(told.first[two]));
    // The same numbers again are no news.
    bench.world.say(
      'v3-0',
      _runs(6, speed: 2, timeLeft: const Duration(seconds: 2)),
      isTick: true,
    );
    await pumpEventQueue(times: 50);
    expect(ofFirst, 1);
    expect(run.store.writes, isEmpty);
  });

  test('the numbers come twice a second at most, all together; a new phase '
      'comes at once', () async {
    final (_, _, told) = await page();
    final start = told.length;
    final watch = Stopwatch()..start();
    for (var bytes = 0; bytes < 30; bytes++) {
      bench.world
        ..say('v3-0', _runs(bytes % 10), isTick: true)
        ..say('v3-1', _runs((bytes + 1) % 10), isTick: true);
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    final slots = watch.elapsedMilliseconds ~/ 500 + 2;
    expect(told.length - start, lessThanOrEqualTo(slots));
    bench.world.say('v3-0', const StateStopped(StopReason.busy));
    await until(() => told.last[one]!.phase == DownloadPhase.failed);
  });

  test('nothing is counted when nobody listens, or while the page is '
      'behind another; when it is back it hears how things stand', () async {
    final (run, listening, told) = await page();
    bench.world.say('v3-0', _runs(6, speed: 3), isTick: true);
    await until(() => told.last[one]!.receivedBytes == 6);
    listening.pause();
    await until(() => bench.world.told.last == 'ticks false');
    expect(run.ticks['v3-0'], const DownloadTick(bytes: 6, total: 10));
    final before = told.length;
    bench.world.say('v3-0', const StateWaiting(WaitReason.busy, bytes: 7));
    await until(
      () async => await bench.phaseOf('v3-0') == DownloadPhase.waiting,
    );
    await pumpEventQueue(times: 50);
    expect(told, hasLength(before));
    listening.resume();
    await until(() => told.last[one]!.phase == DownloadPhase.waiting);
    await until(() => bench.world.told.last == 'ticks true');
    await listening.cancel();
    await until(() => bench.world.told.last == 'ticks false');
  });

  test('the first answer is there at once, with a drive that is away and an '
      'executor that never answers', () async {
    final disk = Completer<void>();
    addTearDown(disk.complete);
    bench.device.files.meanwhile = () => disk.future;
    bench.world.meanwhile = (_, _) => Completer<void>().future;
    await bench.row('v3-0', item: series, episode: series.episodes!.first);
    await bench.row(
      'v3-1',
      item: series,
      episode: series.episodes!.last,
      phase: DownloadPhase.done,
      file: DownloadFile(p.join(bench.device.card, 'Skystream', 'a', 'a.mkv')),
    );
    final run = bench.open();
    final first = await run.manager.watchTitle(series).first;
    expect(first.keys, unorderedEquals([one, two]));
    // Its last phase, without a speed.
    expect(first[one]!.phase, DownloadPhase.running);
    expect(first[one]!.bytesPerSecond, isNull);
    expect(first[two]!.phase, DownloadPhase.done);
  });

  test('a finished one whose film is gone leaves with the next answer, and is '
      'back when it was fetched anew', () async {
    final path = '${bench.target('v3-0')}.mkv';
    Future<void> save() => bench.row(
      'v3-0',
      item: series,
      episode: series.episodes!.first,
      phase: DownloadPhase.done,
      file: DownloadFile(path),
    );
    await save();
    final run = bench.open();
    final told = <Map<DownloadId, DownloadState>>[];
    final listening = run.manager.watchTitle(series).listen(told.add);
    addTearDown(listening.cancel);
    await until(() => told.length == 2);
    expect(told.first.keys, [one]);
    expect(told.last, isEmpty);
    bench.film('v3-0');
    bench.now = bench.now.add(const Duration(minutes: 1));
    await save();
    await until(() => told.last.keys.contains(one));
  });

  test('downloadTickProvider: the numbers of one download, and the executor '
      'counts only while somebody listens', () async {
    final ticks = DownloadTicks();
    final asked = <bool>[];
    ticks.onWanted = ({required wanted}) => asked.add(wanted);
    final container = ProviderContainer(
      overrides: [downloadTicksProvider.overrideWithValue(ticks)],
    );
    addTearDown(container.dispose);
    final told = <DownloadTick?>[];
    final listening = container.listen(
      downloadTickProvider('v3-a'),
      (_, tick) => told.add(tick),
      fireImmediately: true,
    );
    await pumpEventQueue();
    ticks
      ..put('v3-a', const DownloadTick(bytes: 1))
      ..put('v3-b', const DownloadTick(bytes: 2))
      ..put('v3-a', null);
    await pumpEventQueue();
    expect(told, [null, const DownloadTick(bytes: 1), null]);
    listening.close();
    await pumpEventQueue();
    expect(asked, [true, false]);
  });

  test('a page that leaves and one that comes at once are no news to the '
      'executor', () async {
    final ticks = DownloadTicks();
    final asked = <bool>[];
    ticks.onWanted = ({required wanted}) => asked.add(wanted);
    var stop = ticks.listen('a', () {});
    await pumpEventQueue();
    stop();
    stop = ticks.listen('b', () {});
    await pumpEventQueue();
    stop();
    // Called twice, it takes nobody else's place away.
    stop();
    await pumpEventQueue();
    expect(asked, [true, false]);
  });

  group('what a row says', () {
    DownloadRow row(
      DownloadPhase? phase, {
      DownloadProblem? problem,
      int? bytes = 5,
      int? total = 10,
      bool isSizeGuess = false,
      bool hasNoLink = false,
    }) => DownloadRow(
      taskId: 'a',
      titleUrl: '',
      title: '',
      posterUrl: '',
      contentType: MultimediaContentType.movie,
      phase: phase,
      problem: problem,
      receivedBytes: bytes,
      totalBytes: total,
      isSizeGuess: isSizeGuess,
      hasNoLink: hasNoLink,
      createdAtMs: 0,
    );

    test('without a phase it says nothing; a failed one always has a '
        'reason', () {
      expect(downloadStateOf(row(null), null), isNull);
      expect(
        downloadStateOf(row(DownloadPhase.failed), null)!.problem,
        DownloadProblem.other,
      );
    });

    test('the numbers of now count, but for a finished one', () {
      const tick = DownloadTick(bytes: 8, total: 16, speed: 4);
      final running = downloadStateOf(row(DownloadPhase.running), tick)!;
      expect((running.progress, running.bytesPerSecond), (0.5, 4));
      final paused = downloadStateOf(row(DownloadPhase.paused), tick)!;
      expect((paused.receivedBytes, paused.bytesPerSecond), (8, null));
      final done = downloadStateOf(row(DownloadPhase.done, bytes: 10), tick)!;
      expect((done.receivedBytes, done.progress), (10, 1));
    });

    test('that it has no link yet, while it waits for its turn or '
        'begins', () {
      for (final phase in DownloadPhase.values) {
        bool of({required bool hasNoLink}) => downloadStateOf(
          row(phase, hasNoLink: hasNoLink),
          null,
        )!.isWithoutLink;
        expect(of(hasNoLink: false), isFalse);
        expect(
          of(hasNoLink: true),
          phase == DownloadPhase.queued || phase == DownloadPhase.starting,
          reason: phase.name,
        );
      }
    });

    test('a guessed size is said to be one, until the film is there', () {
      final tick = DownloadTick.of(
        const StateRunning(bytes: 8, total: 16, isSizeGuess: true),
      );
      expect(tick.isTotalGuess, isTrue);
      expect(tick.atRest.isTotalGuess, isTrue);
      expect(tick, isNot(const DownloadTick(bytes: 8, total: 16)));
      bool of(DownloadPhase phase) =>
          downloadStateOf(row(phase, bytes: 16), tick)!.isSizeGuess;
      expect(of(DownloadPhase.running), isTrue);
      expect(of(DownloadPhase.paused), isTrue);
      expect(of(DownloadPhase.done), isFalse);

      // Nothing runs, as after a new start: the row knows it.
      bool alone(DownloadPhase phase, [DownloadTick? tick]) =>
          downloadStateOf(row(phase, isSizeGuess: true), tick)!.isSizeGuess;
      expect(alone(DownloadPhase.paused), isTrue);
      expect(alone(DownloadPhase.done), isFalse);
      expect(
        alone(DownloadPhase.running, const DownloadTick(bytes: 1, total: 9)),
        isFalse,
        reason: 'what the engine says now counts',
      );
      expect(
        alone(DownloadPhase.queued, const DownloadTick(bytes: 1)),
        isTrue,
        reason: 'and what it says nothing of, the row knows',
      );
    });

    test('a share is only said of a known size, and never above one', () {
      DownloadState of({int? bytes, int? total}) => downloadStateOf(
        row(DownloadPhase.running, bytes: bytes, total: total),
        null,
      )!;
      expect(of(bytes: 5).progress, isNull);
      expect(of(total: 5).progress, isNull);
      expect(of(bytes: 5, total: 0).progress, isNull);
      expect(of(bytes: 7, total: 5).progress, 1);
    });
  });

  test('an entry of a long list is found by its number, by its address, and '
      'by its name when its id has changed', () {
    final item = seriesOf(
      1,
      episodes: [
        for (var number = 1; number <= 500; number++) episodeOf(number),
        episodeOf(7, name: 'Episode 7 Hindi'),
        for (final name in ['Special', 'Extra'])
          Episode(
            name: name,
            url: 'https://site.test/$name',
            numberIsPlace: true,
          ),
      ],
    );
    DownloadRow row(String taskId, Episode episode, MultimediaItem savedFrom) {
      final id = DownloadId.of(savedFrom, episode);
      return DownloadRow(
        taskId: taskId,
        key: (title: id.title, episode: id.episode),
        titleUrl: item.url,
        title: item.title,
        posterUrl: '',
        contentType: item.contentType,
        episode: DownloadEpisode.fromEpisode(episode),
        phase: DownloadPhase.running,
        createdAtMs: 0,
      );
    }

    final special = item.episodes!.firstWhere((it) => it.name == 'Special');
    final found = TitleEntries(item).among([
      row('by number', episodeOf(3), item),
      // Saved before the second language came.
      row('by name', episodeOf(7), seriesOf(1)),
      row('by address', special, item),
    ]);
    expect(
      {for (final MapEntry(:key, :value) in found.entries) value.taskId: key},
      {
        'by number': DownloadId.of(item, episodeOf(3)),
        'by name': DownloadId.of(item, episodeOf(7)),
        'by address': DownloadId.of(item, special),
      },
    );
  });

  test('a title that is known by its address alone is told every download of '
      'it, by the id it was saved with (contract 2)', () async {
    for (final (index, episode) in series.episodes!.indexed) {
      await bench.row(
        'v3-$index',
        item: series,
        episode: episode,
        phase: DownloadPhase.paused,
      );
    }
    await bench.row('v3-film', item: filmOf(9), phase: DownloadPhase.paused);
    await bench.row('v3-other', item: seriesOf(2), phase: DownloadPhase.paused);
    final run = bench.open();
    Future<Set<DownloadId>> toldOf(String url) async {
      final item = MultimediaItem(title: '', url: url, posterUrl: '');
      return (await run.manager.watchTitle(item).first).keys.toSet();
    }

    expect(await toldOf(series.url), {one, two});
    expect(await toldOf(filmOf(9).url), {DownloadId.of(filmOf(9))});
    expect(await toldOf('https://site.test/nobody'), isEmpty);
    // A page that has loaded, and lists nothing, gets nothing it doesn't list.
    final empty = seriesOf(1, episodes: const []);
    expect(await run.manager.watchTitle(empty).first, isEmpty);
    await run.manager.close();
  });

  test('looks at the disk are asked once for a film', () async {
    await bench.row(
      'v3-0',
      item: series,
      episode: series.episodes!.first,
      phase: DownloadPhase.done,
      file: DownloadFile(bench.film('v3-0')),
    );
    final run = bench.open();
    final listening = run.manager.watchTitle(series).listen((_) {});
    addTearDown(listening.cancel);
    await until(() => bench.device.files.looked.isNotEmpty);
    await bench.row('v3-x', item: filmOf(9), phase: DownloadPhase.paused);
    await pumpEventQueue(times: 100);
    expect(bench.device.files.looked.expand((it) => it), hasLength(1));
    expect(
      (await bench.device.files.look([DownloadFile(bench.film('v3-0'))]))
          .values
          .single,
      isA<FileThere>(),
    );
  });
}
