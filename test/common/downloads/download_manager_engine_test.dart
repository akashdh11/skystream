// Plan 5B (Task 5B-8): the manager over our own engine, as the app has it, with
// a site and a disk that are real. What the two only do together is proved here;
// each line of what the manager does stands in download_manager_test.dart.
import 'dart:async';
import 'dart:io';

import 'package:collection/collection.dart' show ListEquality;
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sky_core/sky_core.dart';
import 'package:sky_data/sky_data.dart';
import 'package:sky_downloads/sky_downloads.dart';
import 'package:sky_downloads/testing.dart';
import 'package:skystream/common/downloads/download_executor.dart';
import 'package:skystream/common/downloads/download_folder.dart';
import 'package:skystream/common/downloads/download_link.dart';
import 'package:skystream/common/downloads/engine_home.dart';
import 'package:skystream/common/downloads/link_finder.dart'
    show LinkFound, NoLinkFound;
import 'package:skystream/common/downloads/title_downloads.dart';
import 'package:skystream/core/services/local_proxy_service.dart'
    show LocalProxyService;

import '../../support/fake_download_executor.dart';
import 'support/download_bench.dart';
import 'support/own_stage.dart';

/// Our own engine, whose orders a [KillSwitch] can cut off.
class _Cut implements ExecutorMaker {
  _Cut(this._engine, this._kill);

  final ExecutorMaker _engine;
  final KillSwitch _kill;

  @override
  bool get isForPaused => _engine.isForPaused;
  @override
  Future<bool> hasFolder() => _engine.hasFolder();
  @override
  Future<String> installation() => _engine.installation();
  @override
  Future<void> sweep(Set<String> ids) => _engine.sweep(ids);
  @override
  Future<void> tidy() => _engine.tidy();
  @override
  DownloadExecutor make() => _CutExecutor(_engine.make(), _kill);
}

class _CutExecutor implements DownloadExecutor {
  _CutExecutor(this._executor, this._kill);

  final DownloadExecutor _executor;
  final KillSwitch _kill;

  @override
  Stream<ExecutorEvent> get events =>
      _executor.events.where((_) => !_kill.isDead);
  @override
  Future<Map<String, ExecutorState>> attach() =>
      _kill.step('attach', _executor.attach);
  @override
  Future<void> add(DownloadOrder order) =>
      _kill.step('add there', () => _executor.add(order));
  @override
  Future<void> pause(String id) =>
      _kill.step('pause there', () => _executor.pause(id));
  @override
  Future<void> remove(String id) =>
      _kill.step('remove there', () => _executor.remove(id));
  @override
  Future<void> forget(String id) =>
      _kill.step('forget there', () => _executor.forget(id));
  @override
  void configure(ExecutorSettings settings) => _executor.configure(settings);
  @override
  void network({required bool isThere}) => _executor.network(isThere: isThere);
  @override
  void expects({required bool more, bool isSearching = true}) =>
      _executor.expects(more: more, isSearching: isSearching);
  @override
  void ticks({required bool wanted}) => _executor.ticks(wanted: wanted);
  @override
  void makeWay({required bool wanted}) => _executor.makeWay(wanted: wanted);
  @override
  Stream<bool> get madeWay => _executor.madeWay;
  @override
  Future<void> close() => _executor.close();
}

/// A device with our own engine, and a site with one film.
class _Device {
  _Device._(this.bench, this.stage);

  static Future<_Device> open() async {
    final bench = DownloadBench();
    final stage = await OwnStage.open(usual: bench.device.usual);
    addTearDown(stage.close);
    bench
      ..engine = ((kill) => _Cut(stage.engine(), kill))
      ..ownFolder = DownloadFolder(leave: const NoStorageLeave());
    return _Device._(bench, stage);
  }

  final DownloadBench bench;
  final OwnStage stage;
  late final CaseFilm film = CaseFilm(stage, 1);
  final item = filmOf(1);
  late final DownloadId own = DownloadId.of(item);

  /// The site sends a little of the film, and then nothing more for now.
  void hold() => stage.hold(film);

  /// The site sends all of it.
  void serve() => stage.server.at(film.path, [SendFilm(film.film)]);

  late final StreamResult link = StreamResult(
    url: '${stage.server.address(film.path)}',
    source: '1080p',
  );

  Future<DownloadStart> start(AppRun run) => run.manager.start(
    DownloadRequest(item: item, link: link, bytes: film.film.size),
  );

  /// What the manager would order for the row [id].
  Future<DownloadOrder> order(String id) async => DownloadOrder(
    Recipe(
      id: id,
      added: DateTime.utc(2026, 12, 22),
      address: link.url,
      site: 'films.example',
      target: (await row()).file!.path,
      part: partPath((
        folder: stage.films,
        installation: await stage.engine().installation(),
        id: id,
      )),
    ),
  );

  Future<DownloadRow> row() async => (await bench.rows()).single;

  Future<void> comesTo(DownloadPhase phase) => until(() async {
    final rows = await bench.rows();
    return rows.length == 1 && rows.single.phase == phase;
  }, reason: 'the row is ${phase.name}');

  /// A film that is arriving, in one start of the app.
  Future<AppRun> running({KillSwitch? kill}) async {
    hold();
    final run = bench.open(kill: kill);
    expect(await start(run), DownloadStart.started);
    await comesTo(DownloadPhase.running);
    // Something of it is on the disk.
    await until(() async => (await films()).isNotEmpty);
    return run;
  }

  /// The files below `Skystream`.
  Future<List<String>> films() => stage.list();

  /// Whether the engine has anything written down of a download.
  bool get hasNotes =>
      Directory(engineFolderIn(stage.support))
          .listSync()
          .any((it) => it is Directory);

  /// Whether nothing is left of the download anywhere.
  Future<bool> isGone() async => await bench.store.isEmpty() && !hasNotes;

  /// Puts films that are somebody else's where this one goes to, and answers
  /// whether they are as they were.
  Future<bool Function()> putOthers() async {
    final target = (await row()).file!.path;
    final others = {
      for (final ending in ['.mp4', '.mkv'])
        File('$target$ending'): List.generate(5000, (i) => (i * 7) % 251),
    };
    for (final MapEntry(key: file, value: bytes) in others.entries) {
      file
        ..createSync(recursive: true)
        ..writeAsBytesSync(bytes);
    }
    return () => others.entries.every(
      (it) =>
          it.key.existsSync() &&
          it.key.readAsBytesSync().join(',') == it.value.join(','),
    );
  }
}

void main() {
  // Each kill has a device of its own.
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  test('a film is started, paused, goes on where it stood, is done, and is '
      'deleted: then nothing is left of it anywhere', () async {
    final device = await _Device.open();
    final run = await device.running();
    await run.manager.pause(device.own);
    expect((await device.row()).phase, DownloadPhase.paused);
    expect(await device.films(), hasLength(1));

    device.serve();
    await run.manager.resume(device.own);
    await device.comesTo(DownloadPhase.done);
    final row = await device.row();
    final bytes = File(row.file!.path).readAsBytesSync();
    expect(bytes.length, device.film.film.size);
    expect(device.film.film.firstWrong(0, bytes), isNull);
    await until(() => !device.hasNotes, reason: 'the engine has forgotten it');
    // The link went with the end: nothing needs it any more.
    expect((await device.bench.store.record(row.taskId))!.link, isNull);

    expect(await run.manager.delete(device.own), isTrue);
    expect(await device.films(), isEmpty);
    expect(await device.isGone(), isTrue);
  });

  group('a stream', () {
    final proxy = LocalProxyService.instance;
    setUp(proxy.startServer);
    tearDown(proxy.shutdown);

    /// Starts [address], a site's list or one of our proxy's.
    Future<void> start(AppRun run, String address) async => expect(
      await run.manager.start(
        DownloadRequest(
          item: filmOf(1),
          link: StreamResult(url: address, source: '720p'),
        ),
      ),
      DownloadStart.started,
    );

    /// Whether the one file is there, right to the byte, and known as a film
    /// of its size.
    Future<void> isWhole(_Device device, SmallStream stream) async {
      await device.comesTo(DownloadPhase.done);
      final row = await device.row();
      expect((row.totalBytes, row.isSizeGuess), (stream.joined.length, false));
      final film = (await device.films()).single;
      expect(film, row.file!.path);
      expect(p.extension(film), stream.isMp4 ? '.mp4' : '.ts');
      expect(
        const ListEquality<int>().equals(
          File(film).readAsBytesSync(),
          stream.joined,
        ),
        isTrue,
      );
      await until(() => !device.hasNotes, reason: 'the engine has forgotten');
    }

    test('that nobody has checked becomes one film', () async {
      for (final isMp4 in [false, true]) {
        final device = await _Device.open();
        final stream = SmallStream(isMp4: isMp4)..serve(device.stage.server);
        final run = device.bench.open();
        await start(run, '${device.stage.server.address('/s/main.m3u8')}');
        await isWhole(device, stream);
        expect(await run.manager.delete(device.own), isTrue);
        expect(await device.isGone(), isTrue);
      }
    });

    test('goes on after a kill, and so does one whose list our own proxy had '
        'and has no more', () async {
      for (final isMadeUp in [false, true]) {
        final device = await _Device.open();
        final site = device.stage.server;
        final stream = SmallStream()..serve(site);
        final gate = Valve();
        addTearDown(gate.open);
        site.at('/s/p3.ts', [sendBytes(stream.sent(3), valve: gate.next)]);
        final kill = KillSwitch();
        final run = device.bench.open(kill: kill);
        await start(
          run,
          isMadeUp
              ? proxy.serveM3u8(stream.list(before: '${site.address('/s/')}'))
              : '${site.address('/s/main.m3u8')}',
        );
        await until(() => site.requestsAt('/s/p3.ts').isNotEmpty);
        await until(() async => (await device.films()).isNotEmpty);
        kill.isDead = true;
        await run.manager.close();
        await proxy.shutdown();
        await proxy.startServer();

        gate.open();
        await device.bench.open().manager.attend();
        await isWhole(device, stream);
        expect(site.requestsAt('/s/p0.ts'), hasLength(1));
      }
    });

    /// The app with a film that runs in the place of a stream, whose link has
    /// died. Its site gives the same address each time.
    Future<(_Device, AppRun, Future<void> Function(String when) isFilm)>
    mended() async {
      final device = await _Device.open();
      final site = device.stage.server;
      SmallStream().serve(site);
      site.at('/s/p3.ts', [const SendStatus(403)]);
      device.hold();
      device.bench.finder.onFind = (wanted, _) =>
          '${wanted.dead?.address}' == device.link.url
          ? const NoLinkFound()
          : LinkFound(device.link, bytes: device.film.film.size);
      final run = device.bench.open();
      await start(run, '${site.address('/s/main.m3u8')}');
      await until(() => site.requestsAt(device.film.path).isNotEmpty);

      Future<void> isFilm(String when) async {
        final row = await device.row();
        expect(row.isSizeGuess, isFalse, reason: when);
        expect(row.totalBytes, device.film.film.size, reason: when);
        final record = await device.bench.store.record(row.taskId);
        expect(SavedLink.read(record!.link)!.isStream, isFalse, reason: when);
      }

      await isFilm('ordered');
      await device.comesTo(DownloadPhase.running);
      await isFilm('it runs');
      return (device, run, isFilm);
    }

    /// The film has come, and is right.
    Future<void> isThere(_Device device) async {
      await until(
        () async => switch ((await device.row()).phase) {
          DownloadPhase.done || DownloadPhase.failed => true,
          _ => false,
        },
      );
      final row = await device.row();
      expect((row.phase, row.problem), (DownloadPhase.done, null));
      final bytes = File(row.file!.path).readAsBytesSync();
      expect(bytes.length, device.film.film.size);
      expect(device.film.film.firstWrong(0, bytes), isNull);
    }

    test('whose link dies, and a film takes its place: the row never says that '
        'this is a stream, and it goes on after a pause', () async {
      final (device, run, isFilm) = await mended();
      await run.manager.pause(device.own);
      await device.comesTo(DownloadPhase.paused);
      await isFilm('paused');
      device.serve();
      await run.manager.resume(device.own);
      await isThere(device);
    });

    test(
      'whose link dies, and a film takes its place, whose site then turns us '
      'away: Retry brings the rest once it is back',
      () async {
        final (device, run, isFilm) = await mended();
        await run.manager.pause(device.own);
        device.stage.server.at(device.film.path, [const SendStatus(403)]);
        await run.manager.resume(device.own);
        await device.comesTo(DownloadPhase.failed);
        await isFilm('failed');
        device.serve();
        await run.manager.retry(device.own);
        await isThere(device);
      },
    );
  });

  test('one that is cancelled while it runs leaves nothing', () async {
    final device = await _Device.open();
    final run = await device.running();
    await run.manager.cancel(device.own);
    expect(await device.films(), isEmpty);
    expect(await device.isGone(), isTrue);
  });

  test('after a kill the next start goes on with it', () async {
    final device = await _Device.open();
    final kill = KillSwitch();
    final run = await device.running(kill: kill);
    kill.isDead = true;
    await run.manager.close();
    device.serve();
    await device.bench.open().manager.attend();
    await device.comesTo(DownloadPhase.done);
    expect(await device.films(), hasLength(1));
  });

  group('without its folder', () {
    /// A download that came with a backup, or whose `Skystream` was deleted.
    Future<(_Device, AppRun)> paused({DownloadPhase? phase}) async {
      final device = await _Device.open();
      device.serve();
      await device.bench.row(
        'v3-a',
        phase: phase ?? DownloadPhase.paused,
        problem: phase == null ? null : DownloadProblem.noPermission,
        bytes: null,
        total: null,
        link: SavedLink.of(
          device.link,
          siteOf: device.bench.sites.siteOf,
        )!.toLink(),
      );
      Directory(device.stage.films).deleteSync(recursive: true);
      return (device, device.bench.open());
    }

    test('Resume, Try again and Resume all make it, and the film '
        'arrives', () async {
      for (final (phase, go) in [
        (null, (AppRun run) => run.manager.resumeTask('v3-a')),
        (DownloadPhase.failed, (AppRun run) => run.manager.retryTask('v3-a')),
        (null, (AppRun run) => run.manager.resumeAll()),
      ]) {
        final (device, run) = await paused(phase: phase);
        await go(run);
        await device.comesTo(DownloadPhase.done);
        expect(await device.films(), hasLength(1));
      }
    });

    test('that may not be made it has no access, and the site is never '
        'asked', () async {
      final (device, run) = await paused();
      Process.runSync('chmod', ['555', device.bench.device.usual]);
      addTearDown(
        () => Process.runSync('chmod', ['755', device.bench.device.usual]),
      );
      await run.manager.resumeTask('v3-a');
      final row = await device.row();
      expect(row.phase, DownloadPhase.failed);
      expect(row.problem, DownloadProblem.noPermission);
      expect(device.stage.server.requests, isEmpty);
    }, skip: Platform.isWindows ? 'It has no chmod.' : null);
  });

  group('a film that is not ours', () {
    test('lies where ours goes to: Cancel leaves it as it is', () async {
      final device = await _Device.open();
      final run = await device.running();
      final areAsTheyWere = await device.putOthers();
      await run.manager.cancel(device.own);
      expect(areAsTheyWere(), isTrue);
      expect(await device.films(), hasLength(2));
      expect(await device.isGone(), isTrue);
    });

    test('and stays so when the app is killed anywhere in that', () async {
      final cut = <String>{};
      var isOver = false;
      for (var at = 1; !isOver; at++) {
        for (final isAfter in [false, true]) {
          final device = await _Device.open();
          final kill = KillSwitch();
          final run = await device.running(kill: kill);
          final areAsTheyWere = await device.putOthers();
          final before = kill.steps.length;
          kill
            ..at = before + at
            ..isAfter = isAfter;
          unawaited(run.manager.cancel(device.own));
          await until(() async => kill.isDead || await device.isGone());
          if (!kill.isDead) isOver = true;
          kill.isDead = true;
          await run.manager.close();
          final steps = kill.steps.skip(before);
          cut.addAll(steps);

          final next = device.bench.open();
          await next.manager.attend();
          if ((await device.bench.rows()).isNotEmpty) {
            await next.manager.cancel(device.own);
          }
          await until(device.isGone, reason: 'killed at $steps');
          expect(areAsTheyWere(), isTrue, reason: 'killed at $steps');
          expect(await device.films(), hasLength(2));
        }
      }
      expect(cut, containsAll(['mark', 'remove there', 'remove rows']));
    });
  });

  test('a film that had its name before a kill goes with its download, and '
      'the one beside it stays', () async {
    final device = await _Device.open();
    final kill = KillSwitch();
    final run = await device.running(kill: kill);
    await run.manager.pause(device.own);
    final id = (await device.row()).taskId;
    device.serve();
    // The engine comes to the end, and the app hears nothing of it.
    kill.isDead = true;
    await run.manager.close();
    final engine = device.stage.engine().make();
    final done = engine.events.firstWhere((it) => it.state is StateDone);
    await engine.attach();
    await engine.add(await device.order(id));
    await done;
    await engine.close();
    final film = (await device.films()).single;
    final other = File(p.setExtension(film, '.mkv'))..writeAsBytesSync([1, 2]);

    // The app starts anew, at the time that it is by then. A film that is
    // younger than what the row says would be somebody else's, and stays.
    device.bench.now = DateTime.now();
    // Nobody has looked at it yet: the removal is the first to hear of it.
    await device.bench.store.markRemoving([id]);
    await device.bench.open().manager.attend();
    await until(device.isGone);
    expect(File(film).existsSync(), isFalse);
    expect(other.readAsBytesSync(), [1, 2]);
  });
}
