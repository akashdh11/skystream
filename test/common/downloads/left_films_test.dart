// Plan 5B, 5B-R19: what v2 had begun goes on in our own engine. The manager with
// the real take-over, on real files and a real database, and an engine that is
// played by hand: what it is told, and what lies where it looks, is what counts.
import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sky_data/sky_data.dart';
import 'package:sky_downloads/sky_downloads.dart';
import 'package:sky_downloads/testing.dart' show SeedFilm;
import 'package:skystream/common/downloads/download_link.dart';
import 'package:skystream/common/downloads/download_places.dart';
import 'package:skystream/common/downloads/downloads_at_work.dart';
import 'package:skystream/common/downloads/film_head.dart';
import 'package:skystream/common/downloads/left_films.dart';
import 'package:skystream/common/downloads/take_over.dart';
import 'package:skystream/common/downloads/title_downloads.dart';
import 'package:skystream/common/downloads/v2_parts.dart';
import 'package:skystream/common/downloads/v2_tasks.dart';

import 'support/download_bench.dart';

const _package = 'com.bbflight.background_downloader';

/// The site, which says what a film begins with.
class _Heads implements FilmHeads {
  FilmHead Function(SavedLink link) answer = (_) => const HeadRefused();
  int asked = 0;

  @override
  Duration get solveLimit => Duration.zero;

  @override
  Future<FilmHead> of(SavedLink link, {required int count}) async {
    asked++;
    return answer(link);
  }
}

/// The disk, on which the drive with the films can be full.
class _Disk implements EngineDisk {
  final _disk = const RealDisk();

  /// As another drive: nothing is renamed to there, and what is copied there
  /// finds it full while this is true.
  bool isFull = false;

  void _check(String path) {
    if (isFull && path.contains('Skystream')) {
      throw const DiskException(DiskTrouble.noSpace);
    }
  }

  @override
  Future<DiskFile> open(String path, {required bool create}) async {
    _check(path);
    return _disk.open(path, create: create);
  }

  @override
  Future<void> rename(String from, String to) async {
    _check(to);
    await _disk.rename(from, to);
  }

  @override
  Future<Uint8List?> read(String path) => _disk.read(path);
  @override
  Future<int?> length(String path) => _disk.length(path);
  @override
  Future<bool> hasFolder(String path) => _disk.hasFolder(path);
  @override
  Future<List<DiskEntry>> list(String folder) => _disk.list(folder);
  @override
  Future<bool> claim(String path) => _disk.claim(path);
  @override
  Future<void> delete(String path) => _disk.delete(path);
  @override
  Future<void> deleteFolder(String path) => _disk.deleteFolder(path);
  @override
  Future<void> makeFolder(String path, {required String below}) =>
      _disk.makeFolder(path, below: below);
  @override
  Future<bool> staysWithin(String folder, String path) =>
      _disk.staysWithin(folder, path);
  @override
  Future<DiskLock?> lock(String path) => _disk.lock(path);
}

Future<R> _here<R>(FutureOr<R> Function() work) async => work();

/// A device that v2 was used on.
class _Device {
  _Device({this.system = 'android'}) {
    bench.world.hasFolder = false;
    bench.left = (store) {
      final parts = V2Parts(
        folder: moved,
        disk: disk,
        runInWorker: _here,
        wait: const Duration(milliseconds: 5),
        atWork: DownloadsAtWork(),
      );
      return LeftFilms(
        takeOver: V2TakeOver(
          store: store,
          tasks: V2Tasks(
            importIsDone: () => true,
            support: () => Directory(support),
            system: 'linux',
            end: (id) => onEnd(id),
          ),
          parts: parts,
          places: DownloadPlaces(),
          sites: bench.sites,
          importIsDone: () => true,
          isAllRead: () async => true,
          folders: () async => V2DownloadFolders(
            support: support,
            parts: [cache],
            moved: system == 'android' ? moved : null,
            downloads: [bench.device.usual],
            operatingSystem: system,
          ),
          saved: bench.device.files.folders,
          installedAt: () async => installedAt,
          stillFor: const Duration(milliseconds: 20),
          pause: const Duration(milliseconds: 5),
        ),
        parts: parts,
        heads: heads,
        space: bench.space,
        isOnline: () async => isOnline,
        isAtOnce: system != 'android',
      );
    };
  }

  final String system;
  final bench = DownloadBench();
  final heads = _Heads();
  final disk = _Disk();
  bool isOnline = false;
  DateTime? installedAt;
  Future<bool> Function(String id) onEnd = (_) async => true;

  late final String data = p.join(bench.device.root.path, 'data');
  late final String support = p.join(data, 'files');
  late final String cache = p.join(data, 'cache');
  late final String moved = p.join(data, 'no_backup', 'v2_parts');

  /// One of v2's downloads, of film [id], as the import has left it. When it
  /// [isNamed], what the package wrote down says which part is its own.
  Future<SeedFilm> begun(
    int id, {
    DownloadPhase phase = DownloadPhase.queued,
    int part = 200000,
    bool isNamed = true,
    String? path,
  }) async {
    final film = SeedFilm(id, 300000);
    final name = '$_package-$id';
    if (part > 0) {
      File(p.join(cache, name))
        ..createSync(recursive: true)
        ..writeAsBytesSync(film.bytes(0, part));
    }
    final to =
        path ??
        p.join(bench.device.usual, 'Skystream', 'Film $id', 'Film $id.mp4');
    await bench.store.save(
      DownloadRecord.of(
        taskId: '$id',
        item: filmOf(id),
        createdAtMs: DateTime.utc(2026, 12).millisecondsSinceEpoch,
        phase: phase,
        problem: phase == DownloadPhase.failed ? DownloadProblem.other : null,
        file: DownloadFile(to),
        link: DownloadLink({
          'v2': {
            'task': {
              'taskId': '$id',
              'url': 'https://cdn.site.test/$id.mp4',
              'headers': const <String, String>{},
              'filename': p.basename(to),
              'directory': p.dirname(to).substring(1),
              'baseDirectory': 4,
              'creationTime': DateTime.utc(2026, 12).millisecondsSinceEpoch,
            },
            if (isNamed && part > 0) 'part': p.join(cache, name),
            'size': film.size,
          },
        }),
      ),
    );
    return film;
  }

  Future<Recipe> told(int id) async {
    await until(
      () => bench.world.toldTo('add').contains('$id'),
      reason: 'the order of $id',
    );
    return bench.world.orders['$id']!.recipe;
  }

  Future<void> isOurs(int id) => until(
    () async =>
        !((await bench.store.record('$id'))!.link?.holdsV2Task ?? false),
    reason: 'the take-over of $id',
  );

  /// All parts there are, wherever they lie.
  List<String> parts() => [
    for (final root in [data, bench.device.usual])
      if (Directory(root).existsSync())
        for (final entity in Directory(root).listSync(recursive: true))
          if (entity is File &&
              (p.basename(entity.path).startsWith(_package) ||
                  entity.path.endsWith('.part')))
            entity.path,
  ];
}

void main() {
  test('one that is to go on goes on by itself, with every byte, and is not '
      'taken for a backup, as an older one of ours is', () async {
    final device = _Device();
    final film = await device.begun(1);
    await device.bench.row('v3-old', item: filmOf(9));
    final run = device.bench.open();
    await run.manager.attend();
    final recipe = await device.told(1);
    expect((recipe.there, recipe.size), (200000, film.size));
    expect(File(recipe.part).readAsBytesSync(), film.bytes(0, 200000));
    expect(device.parts(), [recipe.part]);
    await until(
      () async => await device.bench.phaseOf('1') == DownloadPhase.queued,
    );
    expect(device.bench.world.toldTo('add'), ['1']);
    expect(await device.bench.phaseOf('v3-old'), DownloadPhase.paused);
    // The sweep knew of both before anything began.
    expect(run.maker.swept.first, containsAll(['1', 'v3-old']));
  });

  test('a paused one waits for the person, also when they press before it is '
      'ours: then it says at once that something happens', () async {
    final device = _Device();
    await device.begun(1, phase: DownloadPhase.paused);
    await device.begun(2, phase: DownloadPhase.paused);
    final gate = Completer<bool>();
    device.onEnd = (_) => gate.future;
    final run = device.bench.open();
    final resumed = run.manager.resume(DownloadId.of(filmOf(1)));
    await until(
      () async => await device.bench.phaseOf('1') == DownloadPhase.starting,
      reason: 'it says so',
    );
    expect(await device.bench.phaseOf('2'), DownloadPhase.paused);
    expect(device.bench.folder.asked, [device.bench.device.usual]);
    expect(device.bench.world.told, isEmpty);
    gate.complete(true);
    await resumed;
    expect((await device.told(1)).there, 200000);
    await device.isOurs(2);
    expect(await device.bench.phaseOf('2'), DownloadPhase.paused);
    expect(device.bench.world.toldTo('add'), ['1']);
  });

  test(
    'one that is started again and that its downloader does not let go of is '
    'as it was',
    () async {
      final device = _Device();
      await device.begun(1, phase: DownloadPhase.failed);
      await device.begun(2, phase: DownloadPhase.paused);
      device.onEnd = (_) async => throw StateError('made up');
      final run = device.bench.open();
      expect(await run.manager.retryTask('1'), isFalse);
      expect(await run.manager.resumeTask('2'), isFalse);
      final failed = (await device.bench.store.record('1'))!;
      expect(failed.phase, DownloadPhase.failed);
      expect(failed.problem, DownloadProblem.other);
      // The next start may not take its file for the whole film.
      expect((failed.link!.data['v2']! as Map)['failed'], isTrue);
      expect(await device.bench.phaseOf('2'), DownloadPhase.paused);
    },
  );

  test('one that is started again and then paused before it is ours stays '
      'paused', () async {
    final device = _Device();
    await device.begun(1, phase: DownloadPhase.paused);
    final gate = Completer<bool>();
    device.onEnd = (_) => gate.future;
    final run = device.bench.open();
    final resumed = run.manager.resumeTask('1');
    await until(
      () async => await device.bench.phaseOf('1') == DownloadPhase.starting,
    );
    await run.manager.pauseTask('1');
    gate.complete(true);
    await resumed;
    await device.isOurs(1);
    await pumpEventQueue(times: 50);
    expect(await device.bench.phaseOf('1'), DownloadPhase.paused);
    expect(device.bench.world.toldTo('add'), isEmpty);
  });

  test('one that came with a backup goes on when the person says so before it '
      'is ours, and no other does', () async {
    final device = _Device()..installedAt = DateTime.utc(2027);
    await device.begun(1, phase: DownloadPhase.paused);
    await device.begun(2);
    final run = device.bench.open();
    await run.manager.resumeTask('1');
    expect((await device.told(1)).there, 200000);
    await device.isOurs(2);
    expect(await device.bench.phaseOf('2'), DownloadPhase.paused);
    expect(device.bench.world.toldTo('add'), ['1']);
  });

  test('a pause of one that is not ours yet holds', () async {
    final device = _Device();
    await device.begun(1);
    await device.begun(2);
    final run = device.bench.open();
    await run.manager.pause(DownloadId.of(filmOf(1)));
    expect(await device.bench.phaseOf('1'), DownloadPhase.paused);
    await run.manager.pauseAll();
    expect(await device.bench.phaseOf('2'), DownloadPhase.paused);
    await run.manager.attend();
    await device.isOurs(1);
    await device.isOurs(2);
    await run.manager.attend();
    expect(device.bench.world.told, isEmpty);
    // And "Resume all" gets both back.
    await run.manager.resumeAll();
    expect((await device.told(1)).there, 200000);
    expect((await device.told(2)).there, 200000);
  });

  group('one whose part only its site can tell', () {
    test('waits for the network, can be paused meanwhile, and then has every '
        'byte', () async {
      final device = _Device();
      final film = await device.begun(1, isNamed: false);
      device.heads.answer = (_) => const HeadLater();
      final run = device.bench.open();
      await run.manager.attend();
      await until(
        () async => await device.bench.phaseOf('1') == DownloadPhase.waiting,
      );
      final row = await device.bench.store.record('1');
      expect(row!.problem, DownloadProblem.noNetwork);
      // Another look begins nothing anew.
      await run.manager.attend();
      expect(device.bench.world.toldTo('add'), isEmpty);

      await run.manager.pause(DownloadId.of(filmOf(1)));
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(await device.bench.phaseOf('1'), DownloadPhase.paused);
      device.heads.answer = (_) => HeadIs(film.bytes(0, V2Parts.headBytes));
      await run.manager.attend();
      expect(device.bench.world.toldTo('add'), isEmpty);

      await run.manager.resume(DownloadId.of(filmOf(1)));
      expect((await device.told(1)).there, 200000);
    });

    test('goes to the engine all the same when its site stays silent though '
        'the internet is there, and keeps the part', () async {
      final device = _Device()..isOnline = true;
      await device.begun(1, isNamed: false);
      device.heads.answer = (_) => const HeadLater();
      await device.bench.open().manager.attend();
      expect((await device.told(1)).there, 0);
      expect(device.heads.asked, LeftFilms.silentTries);
      expect(device.parts(), hasLength(1));
    });

    test(
      'that failed, and gets another source, goes on with its part',
      () async {
        final device = _Device();
        final film = await device.begun(
          1,
          phase: DownloadPhase.failed,
          isNamed: false,
        );
        final asked = <String>[];
        device.heads.answer = (link) {
          asked.add(link.address.path);
          return HeadIs(film.bytes(0, V2Parts.headBytes));
        };
        final run = device.bench.open();
        expect(
          await run.manager.start(
            DownloadRequest(
              item: filmOf(1),
              link: linkTo('new'),
              bytes: 300000,
            ),
          ),
          DownloadStart.started,
        );
        final recipe = await device.told(1);
        expect(asked, ['/new.mkv']);
        expect((recipe.there, recipe.justChosen), (200000, true));
        expect(recipe.address, contains('/new.mkv'));
      },
    );

    /// Its link is dead, and says so to the engine too. By then the engine has
    /// so many [bytes] of its own, and then another link knows the film.
    Future<(_Device, SeedFilm, Recipe)> afterDeadLink(
      int bytes, {
      required bool isNewLink,
    }) async {
      final device = _Device();
      final world = device.bench.world;
      final film = await device.begun(1, isNamed: false);
      final run = device.bench.open();
      await run.manager.attend();
      final dead = await device.told(1);
      expect(dead.there, 0);
      final begun = File(dead.part)
        ..createSync(recursive: true)
        ..writeAsBytesSync(film.bytes(0, bytes));
      world
        ..meanwhile = ((order, _) async {
          if (order == 'remove') begun.deleteSync();
        })
        ..say('1', const StateStopped(StopReason.refused));
      await until(
        () async => await device.bench.phaseOf('1') == DownloadPhase.failed,
      );
      device.heads.answer = (_) => HeadIs(film.bytes(0, V2Parts.headBytes));
      if (isNewLink) {
        final request = DownloadRequest(
          item: filmOf(1),
          link: linkTo('new'),
          bytes: film.size,
        );
        expect(await run.manager.start(request), DownloadStart.started);
      } else {
        await run.manager.retry(DownloadId.of(filmOf(1)));
      }
      await until(() => world.toldTo('add').length == 2, reason: 'the order');
      return (device, film, world.orders['1']!.recipe);
    }

    for (final isNewLink in [true, false]) {
      test('and whose link is dead keeps it for '
          '${isNewLink ? 'the next link' : 'a retry'}, though the engine has '
          'begun', () async {
        final (device, film, recipe) = await afterDeadLink(
          isNewLink ? 0 : 70000,
          isNewLink: isNewLink,
        );
        expect(recipe.there, 200000);
        expect(File(recipe.part).readAsBytesSync(), film.bytes(0, 200000));
        expect(device.parts(), [recipe.part]);
        expect(device.bench.world.toldTo('remove'), ['1']);
      });
    }

    test('gets its new link also after a kill while its part was on its '
        'way', () async {
      final device = _Device();
      final world = device.bench.world;
      final film = await device.begun(1, isNamed: false);
      final run = device.bench.open();
      await run.manager.attend();
      await device.told(1);
      world.say('1', const StateStopped(StopReason.refused));
      await until(
        () async => await device.bench.phaseOf('1') == DownloadPhase.failed,
      );
      device.heads.answer = (_) => const HeadLater();
      final request = DownloadRequest(
        item: filmOf(1),
        link: linkTo('new'),
        bytes: film.size,
      );
      expect(await run.manager.start(request), DownloadStart.started);
      await until(
        () async => await device.bench.phaseOf('1') == DownloadPhase.waiting,
      );
      await run.manager.close();
      expect(world.toldTo('add'), hasLength(1));

      device.heads.answer = (_) => HeadIs(film.bytes(0, V2Parts.headBytes));
      await device.bench.open().manager.attend();
      await until(() => world.toldTo('add').length == 2, reason: 'the order');
      final recipe = world.orders['1']!.recipe;
      expect(recipe.address, contains('/new.mkv'));
      expect(recipe.there, 200000);
    });

    test('leaves the engine what it has got by itself, when that is '
        'more', () async {
      final (device, _, recipe) = await afterDeadLink(250000, isNewLink: true);
      expect(recipe.there, 0);
      expect(File(recipe.part).lengthSync(), 250000);
      expect(device.bench.world.toldTo('remove'), isEmpty);
    });
  });

  test('a full drive is said, and a retry has every byte', () async {
    final device = _Device();
    final film = await device.begun(1);
    device.disk.isFull = true;
    final run = device.bench.open();
    await run.manager.attend();
    await until(
      () async => await device.bench.phaseOf('1') == DownloadPhase.failed,
    );
    final row = await device.bench.store.record('1');
    expect(row!.problem, DownloadProblem.noSpace);
    expect(device.bench.world.told, isEmpty);
    device.disk.isFull = false;
    await run.manager.retry(DownloadId.of(filmOf(1)));
    final recipe = await device.told(1);
    expect(File(recipe.part).readAsBytesSync(), film.bytes(0, 200000));
  });

  test('a kill between the part and the order: the next start tells the engine '
      'of all of it', () async {
    final device = _Device();
    await device.begun(1);
    final killed = Completer<void>();
    device.bench.world.meanwhile = (order, _) {
      if (!killed.isCompleted) killed.complete();
      return Completer<void>().future;
    };
    await device.bench.open().manager.attend();
    await killed.future;
    device.bench.world
      ..meanwhile = null
      ..told.clear();
    await device.bench.open().manager.attend();
    final recipe = await device.told(1);
    expect(recipe.there, 200000);
    expect(File(recipe.part).lengthSync(), 200000);
  });

  group('nothing is left behind', () {
    test('of one that is cancelled, wherever its part is by then', () async {
      final device = _Device();
      // One at the engine's place, one that waits, one that is looked for.
      await device.begun(1);
      await device.begun(2, phase: DownloadPhase.paused);
      await device.begun(3, isNamed: false);
      device.heads.answer = (_) => const HeadLater();
      final run = device.bench.open();
      await run.manager.attend();
      await device.told(1);
      for (final id in [1, 2]) {
        await device.isOurs(id);
        await run.manager.cancel(DownloadId.of(filmOf(id)));
      }
      await until(() => device.parts().length == 1, reason: 'the two parts');
      await run.manager.cancel(DownloadId.of(filmOf(3)));
      expect(await device.bench.rows(), isEmpty);
      // Nobody has said whose the last one is, so the next start takes it.
      await device.bench.open().manager.attend();
      await until(() => device.parts().isEmpty, reason: 'the last part');
    });

    test('of one that is done', () async {
      final device = _Device();
      await device.begun(1);
      final run = device.bench.open();
      await run.manager.attend();
      final recipe = await device.told(1);
      // The engine makes the title's folder when the film is whole.
      final film = File('${recipe.target}.mp4')
        ..parent.createSync(recursive: true);
      File(recipe.part).renameSync(film.path);
      device.bench.world.say('1', StateDone(film.path, size: 200000));
      await until(
        () async => await device.bench.phaseOf('1') == DownloadPhase.done,
      );
      await until(
        () => !File(p.join(device.moved, '1.json')).existsSync(),
        reason: 'its note',
      );
      expect(film.existsSync(), isTrue);
    });
  });

  test(
    'of two that v2 gave one place, the one that is removed leaves the other '
    'its film',
    () async {
      final device = _Device();
      final bench = device.bench;
      final film = bench.film('shared');
      await bench.row(
        'v3-done',
        phase: DownloadPhase.done,
        file: DownloadFile(film),
      );
      await bench.row(
        '7',
        item: filmOf(2),
        phase: DownloadPhase.paused,
        file: DownloadFile(bench.target('shared')),
      );
      bench.world.hasFolder = true;
      final run = bench.open();
      final removal = await run.manager.remove(['7']);
      expect(removal.gone, {'7'});
      expect(File(film).existsSync(), isTrue);
      expect(await bench.phaseOf('v3-done'), DownloadPhase.done);
    },
  );

  test('on a computer the part of a paused one is safe at once', () async {
    final device = _Device(system: 'linux');
    final film = await device.begun(1, phase: DownloadPhase.paused);
    final run = device.bench.open();
    await run.manager.attend();
    await device.isOurs(1);
    await until(
      () => device.parts().every((path) => !p.isWithin(device.cache, path)),
      reason: 'the part to leave the temporary folder',
    );
    expect(await device.bench.phaseOf('1'), DownloadPhase.paused);
    expect(device.bench.world.told, isEmpty);
    expect(
      File(device.parts().single).readAsBytesSync(),
      film.bytes(0, 200000),
    );
    await run.manager.resume(DownloadId.of(filmOf(1)));
    expect((await device.told(1)).there, 200000);
  });
}
