// iOS's two executors behind one port (plan 5D, 5D-R12), as the app makes them:
// a system that is played on this Mac has the films, and our own engine the
// streams. What each of the two does by itself is tested in
// package_executor_test.dart and in the engine's own package.
//
// A wait for a state gives up after 40 seconds and says what it waited for.
@Timeout(Duration(seconds: 60))
library;

import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sky_downloads/sky_downloads.dart';
import 'package:sky_downloads/testing.dart';
import 'package:sky_net/sky_net.dart' show DohResolver;
import 'package:skystream/common/downloads/downloads_at_work.dart';
import 'package:skystream/common/downloads/ios_downloads.dart';
import 'package:skystream/common/downloads/package_executor.dart';

import 'support/fake_system_downloader.dart';

const _limits = EngineLimits(
  compareBytes: 2000,
  cutPause: Duration(milliseconds: 10),
  busyWaits: [Duration(milliseconds: 60)],
  companyLingers: Duration(milliseconds: 60),
  noNetworkAgain: Duration(milliseconds: 60),
  noInternetWaits: [Duration(milliseconds: 60)],
  otherNetworkQuiet: Duration(milliseconds: 150),
);

/// What iOS can't do as the shared case wants it (package_executor_test.dart).
const _otherwiseHere = {
  'one that is starting is paused, and goes on to its end',
  'one that is starting is removed, and nothing of it stays',
  'one that was refused goes on with another link',
  'a new start after a kill finds them all, and goes on',
};

void main() {
  late _Phone phone;
  setUp(() async => phone = await _Phone.open());
  tearDown(() => phone.close());

  String at(CaseFilm row) => '/s${row.number}';

  int asked(CaseFilm row, String file) =>
      phone.server.requestsAt('${at(row)}/$file').length;

  /// An order for [row] whose link leads to a list.
  DownloadOrder toList(CaseFilm row, {bool isKnown = true}) => DownloadOrder(
    row.recipeAt(
      at: '${phone.server.address('${at(row)}/main.m3u8')}',
      isStream: isKnown,
    ),
  );

  /// [stream] at [row], with its part [k] held back until the gate opens.
  Valve hold(CaseFilm row, SmallStream stream, int k) {
    stream.serve(phone.server, at: at(row));
    final gate = Valve();
    phone.server.at('${at(row)}/p$k.${stream.ending}', [
      sendBytes(stream.sent(k), valve: gate.next, when: Asked.first()),
      sendBytes(stream.sent(k)),
    ]);
    return gate;
  }

  Future<void> expectWhole(
    CaseFilm row,
    StateDone state,
    SmallStream stream,
  ) async {
    expect(
      state.path,
      p.setExtension(p.join(phone.films, row.title, row.title), '.ts'),
    );
    expect(await File(state.path).readAsBytes(), stream.joined);
  }

  /// Orders [stream] at [row], and waits until all before its part [k] is
  /// written. Asked for is too early: what has come and isn't written yet is
  /// loaded again after a kill, and a Mac with much to do writes late.
  Future<void> beginUntil(
    PlayedExecutor played,
    CaseFilm row,
    SmallStream stream,
    int k, {
    bool isKnown = true,
  }) async {
    hold(row, stream, k);
    await played.executor.add(toList(row, isKnown: isKnown));
    await played.waitUntil(() => asked(row, 'p$k.ts') == 1, 'the part $k');
    final part = File(row.recipe.part);
    await played.waitUntil(
      () => part.existsSync() && part.lengthSync() >= stream.lengthUntil(k),
      'all before the part $k in its file',
    );
  }

  /// The ids that the system was given.
  List<String> ofSystem() => [
    for (final it in phone.system.orders) it.order.id,
  ];

  group('as every executor:', () {
    for (final each in executorCases) {
      if (each.isOfTheQueue || _otherwiseHere.contains(each.name)) continue;
      test(each.name, () => each.run(phone));
    }
  });

  test('a film goes to the system, a stream to our engine, and both arrive '
      'side by side', () async {
    final film = CaseFilm(phone, 1);
    final row = CaseFilm(phone, 2);
    final stream = SmallStream()..serve(phone.server, at: at(row));
    phone.server.at(film.path, [SendFilm(film.film, mark: '"a"')]);
    final played = await PlayedExecutor.on(phone);
    expect(Directory(streamFolderIn(phone.support)).existsSync(), isFalse);
    await played.executor.add(film.order);
    expect(
      Directory(streamFolderIn(phone.support)).existsSync(),
      isFalse,
      reason: 'who saves films alone has none of this',
    );
    await played.executor.add(toList(row));
    await film.requireWhole(await played.until<StateDone>(film.id));
    await expectWhole(row, await played.until<StateDone>(row.id), stream);
    expect(ofSystem(), [film.id]);
    expect(phone.unbacked.last, streamFolderIn(phone.support));
  });

  group('a link that said nothing of a list', () {
    test('is handed on by the system without a word', () async {
      final row = CaseFilm(phone, 1);
      final stream = SmallStream()..serve(phone.server, at: at(row));
      final played = await PlayedExecutor.on(phone);
      await played.executor.add(toList(row, isKnown: false));
      await expectWhole(row, await played.until<StateDone>(row.id), stream);
      expect(ofSystem(), [row.id]);
      final told = played.toldOf(row.id);
      expect(told.whereType<StateStopped>(), isEmpty);
      expect(told.whereType<StateCancelled>(), isEmpty);
      expect(phone.progress.ended, {row.id: true});
    });

    test('is handed on at the next start, when the app ended before', () async {
      final row = CaseFilm(phone, 1);
      final stream = SmallStream()..serve(phone.server, at: at(row));
      final alone = phone.systemAlone();
      await alone.attach();
      final stopped = alone.events.firstWhere(
        (event) => event.state is StateStopped,
      );
      await alone.add(toList(row, isKnown: false));
      final state = (await stopped).state as StateStopped;
      expect(state.reason, StopReason.playlist);
      await phone.untilStopped(row.id);
      await alone.close();

      final played = await PlayedExecutor.on(phone);
      expect(played.found, {row.id: isA<StateQueued>()});
      await expectWhole(row, await played.until<StateDone>(row.id), stream);
    });

    test('is still known as one after a kill, whatever the row says', () async {
      final row = CaseFilm(phone, 1);
      final stream = SmallStream();
      final first = await PlayedExecutor.on(phone);
      await beginUntil(first, row, stream, 3, isKnown: false);
      expect(ofSystem(), [row.id]);
      await phone.kill();

      final played = await PlayedExecutor.on(phone);
      expect(played.found.keys, [row.id]);
      await played.executor.add(toList(row, isKnown: false));
      await expectWhole(row, await played.until<StateDone>(row.id), stream);
      expect(ofSystem(), [row.id], reason: 'not a second time');
      expect(asked(row, 'p0.ts'), 1);
    });

    test('is given to nobody once it was removed', () async {
      final row = CaseFilm(phone, 1);
      SmallStream().serve(phone.server, at: at(row));
      final played = await PlayedExecutor.on(phone);
      await played.executor.add(toList(row, isKnown: false));
      await played.executor.remove(row.id);
      await Future<void>.delayed(const Duration(milliseconds: 300));
      expect(await phone.list(), isEmpty);
      expect(phone.streams(), isEmpty);
    });
  });

  test('after a kill each is where it was, and goes on there', () async {
    final film = CaseFilm(phone, 1, size: 600000);
    final row = CaseFilm(phone, 2);
    final stream = SmallStream();
    final gate = Valve()..let(5);
    phone.server.at(film.path, [
      SendFilm(film.film, mark: '"a"', stretch: 40000, valve: gate.next),
    ]);
    final first = await PlayedExecutor.on(phone);
    await first.executor.add(film.order);
    await first.until<StateRunning>(film.id);
    await first.executor.pause(film.id);
    await beginUntil(first, row, stream, 3);
    await phone.kill();
    gate.open();

    final played = await PlayedExecutor.on(phone);
    expect(played.found.keys, unorderedEquals([film.id, row.id]));
    expect(played.found[film.id], isA<StatePaused>());
    await expectWhole(row, await played.until<StateDone>(row.id), stream);
    expect(asked(row, 'p0.ts'), 1);
    await played.executor.add(film.order);
    await film.requireWhole(await played.until<StateDone>(film.id));
    expect(ofSystem().toSet(), {film.id});
  });

  test('both are paused, removed and forgotten where they are', () async {
    final film = CaseFilm(phone, 1, size: 600000);
    final row = CaseFilm(phone, 2);
    final gate = Valve()..let(5);
    phone.server.at(film.path, [
      SendFilm(film.film, mark: '"a"', stretch: 40000, valve: gate.next),
    ]);
    final played = await PlayedExecutor.on(phone);
    await played.executor.add(film.order);
    await beginUntil(played, row, SmallStream(), 3);
    expect(phone.streams(), [row.id]);
    for (final id in [film.id, row.id]) {
      await played.until<StateRunning>(id);
      await played.executor.pause(id);
      expect(
        played.states[id],
        isA<StatePaused>().having((it) => it.by, 'by', PausedBy.order),
      );
    }
    for (final id in [film.id, row.id]) {
      await played.executor.remove(id);
    }
    expect(await phone.list(), isEmpty);
    expect(phone.streams(), isEmpty);
    expect(phone.system.parts, isEmpty);

    // One that is done stays until it is forgotten, and its film for good.
    await played.executor.add(toList(row));
    final done = await played.until<StateDone>(row.id);
    await played.executor.remove(row.id);
    expect(played.states[row.id], done);
    await played.executor.forget(row.id);
    expect(phone.streams(), isEmpty);
    expect(await phone.list(), [done.path]);
  });

  test('films go on when our engine can not begin, and a stream does as soon '
      'as it can', () async {
    final film = CaseFilm(phone, 1, size: 600000);
    final row = CaseFilm(phone, 2);
    final stream = SmallStream();
    final gate = Valve()..let(5);
    phone.server.at(film.path, [
      SendFilm(film.film, mark: '"a"', stretch: 40000, valve: gate.next),
    ]);
    final first = await PlayedExecutor.on(phone);
    await first.executor.add(film.order);
    await first.until<StateRunning>(film.id);
    await first.executor.pause(film.id);
    await beginUntil(first, row, stream, 3);
    await phone.kill();
    // An update moves everything, and what was written down can't follow.
    await phone.move();
    final notes = p.join(streamFolderIn(phone.support), row.id);
    Future<void> allow(String rights) => Process.run('chmod', [rights, notes]);
    await allow('555');
    addTearDown(() => allow('755'));

    final played = await PlayedExecutor.on(phone);
    expect(played.found.keys, [film.id]);
    gate.open();
    // The rows' own orders name the new place.
    final filmNow = CaseFilm(phone, 1, size: 600000);
    await played.executor.add(filmNow.order);
    await filmNow.requireWhole(await played.until<StateDone>(film.id));
    final order = toList(CaseFilm(phone, 2));
    await expectLater(
      played.executor.add(order),
      throwsA(isA<DiskException>()),
      reason: 'the row then says why',
    );
    expect(phone.streams(), [row.id]);

    await allow('755');
    await played.executor.add(order);
    await expectWhole(row, await played.until<StateDone>(row.id), stream);
    expect(asked(row, 'p0.ts'), 1, reason: 'its part was still there');
  }, testOn: '!windows');

  group('another link, of which nobody knows where it leads,', () {
    test('leaves what is there of a stream alone until it has shown '
        'something', () async {
      final row = CaseFilm(phone, 1);
      final played = await PlayedExecutor.on(phone);
      final stream = SmallStream();
      await beginUntil(played, row, stream, 3);
      phone.server.at(row.path, [const SendStatus(410)]);
      await played.executor.add(DownloadOrder(row.recipeAt()));
      final stopped = await played.until<StateStopped>(row.id);
      expect(stopped.reason, StopReason.refused);
      expect(ofSystem(), isEmpty);
      await played.executor.add(toList(row));
      await expectWhole(row, await played.until<StateDone>(row.id), stream);
      expect(asked(row, 'p0.ts'), 1, reason: 'its part was still there');
    });

    test('goes on with the stream when it is the same one', () async {
      final row = CaseFilm(phone, 1);
      final stream = SmallStream();
      final played = await PlayedExecutor.on(phone);
      await beginUntil(played, row, stream, 3);
      stream.serve(phone.server, at: '/again');
      final again = DownloadOrder(
        row.recipeAt(at: '${phone.server.address('/again/main.m3u8')}'),
      );
      await played.executor.add(again);
      await expectWhole(row, await played.until<StateDone>(row.id), stream);
      expect(phone.server.requestsAt('/again/p0.ts'), isEmpty);
      expect(phone.server.requestsAt('/again/p5.ts'), hasLength(1));
      expect(ofSystem(), isEmpty);
    });

    for (final isAfterKill in [false, true]) {
      test('goes to the system when it is a film'
          '${isAfterKill ? ', also after a kill' : ''}', () async {
        final row = CaseFilm(phone, 1, size: 600000);
        final gate = Valve();
        // Slow, so that our engine doesn't have all of it before the system
        // gets it: 150 passes, so 15 seconds for a busy machine. They aren't
        // counted: a line that was left takes some.
        Future<void> slowly() async {
          await gate.next();
          if (ofSystem().isEmpty) {
            await Future<void>.delayed(const Duration(milliseconds: 100));
          }
        }

        phone.server.at(row.path, [
          SendFilm(row.film, mark: '"a"', stretch: 4000, valve: slowly),
        ]);
        var played = await PlayedExecutor.on(phone);
        await beginUntil(played, row, SmallStream(), 3);
        await played.executor.add(DownloadOrder(row.recipeAt()));
        if (isAfterKill) {
          await phone.kill();
          played = await PlayedExecutor.on(phone);
          expect(played.found.keys, [row.id]);
        }
        expect(ofSystem(), isEmpty);
        gate.open();
        await played.waitUntil(() => ofSystem().isNotEmpty, 'the system');
        await row.requireWhole(await played.until<StateDone>(row.id));
        expect(ofSystem(), [row.id]);
        expect(phone.streams(), isEmpty);
        final told = played.toldOf(row.id);
        expect(told.whereType<StateCancelled>(), isEmpty);
        expect(told.whereType<StateStopped>(), isEmpty);
      });
    }

    test('stays paused when that comes before the film is handed '
        'over', () async {
      final row = CaseFilm(phone, 1, size: 600000);
      final gate = Valve();
      phone.server.at(row.path, [
        SendFilm(row.film, mark: '"a"', stretch: 40000, valve: gate.next),
      ]);
      final played = await PlayedExecutor.on(phone);
      await beginUntil(played, row, SmallStream(), 3);
      await played.executor.add(DownloadOrder(row.recipeAt()));
      await played.executor.pause(row.id);
      gate.open();
      await Future<void>.delayed(const Duration(milliseconds: 300));
      expect(played.states[row.id], isA<StatePaused>());
      expect(ofSystem(), isEmpty);
    });
  });

  group('another link', () {
    test('from a stream to a film: our engine gives it up first', () async {
      final row = CaseFilm(phone, 1);
      final played = await PlayedExecutor.on(phone);
      await beginUntil(played, row, SmallStream(), 3);
      phone.server.at(row.path, [SendFilm(row.film, mark: '"a"')]);
      played.told.clear();
      // A check has said how large it is, as it does of a film.
      final size = row.film.size;
      await played.executor.add(DownloadOrder(row.recipeAt(size: size)));
      await row.requireWhole(await played.until<StateDone>(row.id));
      expect(phone.streams(), isEmpty);
      expect(played.toldOf(row.id).whereType<StateCancelled>(), isEmpty);
      expect(asked(row, 'p3.ts'), 1, reason: 'nothing of it goes on');
    });

    test('from a film to a stream: the system gives it up first', () async {
      final row = CaseFilm(phone, 1, size: 600000);
      final stream = SmallStream()..serve(phone.server, at: at(row));
      final gate = Valve()..let(5);
      phone.server.at(row.path, [
        SendFilm(row.film, mark: '"a"', stretch: 40000, valve: gate.next),
      ]);
      final played = await PlayedExecutor.on(phone);
      await played.executor.add(row.order);
      await played.until<StateRunning>(row.id);
      played.told.clear();
      await played.executor.add(toList(row));
      await expectWhole(row, await played.until<StateDone>(row.id), stream);
      expect(phone.system.tasks, isEmpty);
      expect(phone.system.parts, isEmpty);
      expect(played.toldOf(row.id).whereType<StateCancelled>(), isEmpty);
    });
  });

  test('after an update, which gives the app another folder, a stream goes on '
      'where it stood', () async {
    final row = CaseFilm(phone, 1);
    final stream = SmallStream();
    final first = await PlayedExecutor.on(phone);
    await beginUntil(first, row, stream, 3);
    final part = row.recipe.part;
    await phone.kill();
    await phone.move();
    expect(File(part).existsSync(), isFalse);

    final played = await PlayedExecutor.on(phone);
    // The row's own order names the new place.
    await played.executor.add(toList(CaseFilm(phone, 1)));
    await expectWhole(row, await played.until<StateDone>(row.id), stream);
    expect(asked(row, 'p0.ts'), 1);
    expect(asked(row, 'p2.ts'), 1);
  });

  test('a line that has died while the app slept is asked again when it is '
      'back', () async {
    final row = CaseFilm(phone, 1);
    final stream = SmallStream();
    final played = await PlayedExecutor.on(phone);
    await beginUntil(played, row, stream, 3);
    await Future<void>.delayed(const Duration(milliseconds: 400));
    expect(asked(row, 'p3.ts'), 1);
    phone.returns.add(null);
    await expectWhole(row, await played.until<StateDone>(row.id), stream);
    expect(asked(row, 'p3.ts'), 2);
  });

  group("the system's progress", () {
    test('shows a stream while it runs, also when nobody looks, and says how '
        'it ended', () async {
      final row = CaseFilm(phone, 1);
      final played = await PlayedExecutor.on(phone);
      final gate = hold(row, SmallStream(), 5);
      final before = hold(row, SmallStream(), 3);
      await played.executor.add(toList(row));
      await played.waitUntil(
        () => phone.progress.shown.containsKey(row.id),
        'it is shown',
      );
      expect(phone.progress.isAwake, isTrue);
      final first = phone.progress.shown[row.id]!;
      expect(first.words.name, 'The film ${row.id}');
      // It runs as soon as its first part comes, before that is written.
      expect(first.bytes, inInclusiveRange(0, first.total));
      before.open();
      gate.open();
      await played.until<StateDone>(row.id);
      expect(phone.progress.shown, isEmpty);
      expect(phone.progress.ended, {row.id: true});
      expect(phone.progress.isAwake, isFalse);
      expect(played.told.where((event) => event.isTick), isEmpty);
    });

    test('pauses it with its Cancel, for good, and answers when it stands '
        'still', () async {
      final row = CaseFilm(phone, 1);
      final stream = SmallStream();
      final first = await PlayedExecutor.on(phone);
      await beginUntil(first, row, stream, 3);
      phone.progress.cancels.add(row.id);
      final state = await first.until<StatePaused>(row.id);
      expect(state.by, PausedBy.systemProgress);
      await first.waitUntil(() => phone.progress.paused.isNotEmpty, 'a word');
      expect(phone.progress.paused, [row.id], reason: 'once');
      expect(phone.progress.ended, {row.id: null});
      expect(phone.progress.isAwake, isFalse);
      await phone.kill();

      final played = await PlayedExecutor.on(phone);
      expect(
        played.found[row.id],
        isA<StatePaused>().having((it) => it.by, 'by', PausedBy.systemProgress),
      );
      await played.executor.add(toList(row));
      await expectWhole(row, await played.until<StateDone>(row.id), stream);
    });

    test("leaves the system's own to the system, and answers for one that "
        'nobody has', () async {
      final film = CaseFilm(phone, 1, size: 600000);
      final gate = Valve()..let(5);
      phone.server.at(film.path, [
        SendFilm(film.film, mark: '"a"', stretch: 40000, valve: gate.next),
      ]);
      final played = await PlayedExecutor.on(phone);
      await played.executor.add(film.order);
      await played.until<StateRunning>(film.id);
      final standsStill = <bool>[];
      phone.progress.onPaused = (id) {
        if (id == film.id) {
          standsStill.add(!phone.system.tasks.containsKey(film.id));
        }
      };
      phone.progress.cancels
        ..add(film.id)
        ..add('v3-gone');
      await played.until<StatePaused>(film.id);
      await played.waitUntil(() => phone.progress.paused.length > 1, 'both');
      expect(phone.progress.paused, unorderedEquals([film.id, 'v3-gone']));
      // Told any sooner, iOS puts the app to sleep before the film has stopped.
      expect(standsStill, [isTrue]);
      expect(phone.progress.isAwake, isFalse);
    });

    test('begins anew when the app is back', () async {
      final row = CaseFilm(phone, 1);
      final stream = SmallStream(count: 30);
      final slow = Valve()..let(3);
      stream.serve(phone.server, at: at(row));
      for (var k = 0; k < 30; k++) {
        phone.server.at('${at(row)}/p$k.ts', [
          sendBytes(stream.sent(k), valve: slow.next),
        ]);
      }
      final played = await PlayedExecutor.on(phone);
      await played.executor.add(toList(row));
      await played.waitUntil(
        () => phone.progress.shown.containsKey(row.id),
        'it is shown',
      );
      expect(phone.progress.anew, isEmpty);
      phone.returns.add(null);
      slow.let(5);
      await played.waitUntil(
        () => phone.progress.anew.isNotEmpty,
        'it is shown anew',
      );
      slow.open();
      await expectWhole(row, await played.until<StateDone>(row.id), stream);
    });
  });
}

/// An iPhone with the app's own [IosDownloads], a system that is played, and a
/// site.
final class _Phone implements ExecutorStage {
  _Phone._(this.server, this._root, this.system);

  static Future<_Phone> open() async {
    final folder = await Directory.systemTemp.createTemp('phone');
    final root = Directory(await folder.resolveSymbolicLinks());
    final system = Directory(p.join(root.path, 'system'))..createSync();
    final phone = _Phone._(await FilmServer.start(), root, FakeSystem(system));
    Directory(phone.films).createSync(recursive: true);
    return phone;
  }

  @override
  final FilmServer server;
  final Directory _root;
  final FakeSystem system;
  final progress = FakeProgress();
  final returns = StreamController<void>.broadcast();

  /// The folders that no backup takes along, in the order in which that was
  /// said.
  final List<String> unbacked = [];
  final DohResolver _names = DohResolver();
  late final Asker _asker = Asker.through(_names, limits: _limits);
  DownloadExecutor? _executor;
  int _moves = 0;

  /// The app's own folder, which iOS names anew with each update.
  String get _own => p.join(_root.path, 'app-$_moves');
  Directory get support =>
      Directory(p.join(_own, 'Library', 'Application Support'));

  @override
  String get films => p.join(documentsBeside(support), 'Skystream');

  /// Installs an update.
  Future<void> move() async {
    final before = _own;
    _moves++;
    await Directory(before).rename(_own);
  }

  @override
  Future<DownloadExecutor> start(ExecutorSettings settings) async {
    final downloads = IosDownloads(
      support: support,
      system: system.connect,
      asker: () => _asker,
      isInternetThere: () async => true,
      network: () => const Stream.empty(),
      films: () async => {films: true},
      settings: () => settings,
      changes: const Stream.empty(),
      returns: returns.stream,
      wordsOf: (id) async => OrderWords(
        name: 'The film $id',
        running: 'Downloading',
        finished: 'Downloaded',
        stopped: 'Stopped',
      ),
      progress: progress,
      keepFromBackup: (folder) async {
        // It is said again at each start, for a phone set up from a backup.
        final name = p.basename(folder);
        if (!unbacked.any((it) => p.basename(it) == name)) {
          expect(Directory(folder).listSync(), isEmpty, reason: 'before all');
        }
        unbacked.add(folder);
      },
      limits: _limits,
      atWork: DownloadsAtWork(),
    );
    await support.create(recursive: true);
    return _executor = downloads.make();
  }

  /// iOS's executor without ours in front of it.
  PackageExecutor systemAlone() {
    support.createSync(recursive: true);
    return PackageExecutor(
      system: system.connect(),
      folder: p.join(support.path, 'download_engine'),
      documents: documentsBeside(support),
      asker: _asker,
      isInternetThere: () async => true,
      limits: _limits,
    );
  }

  /// Waits until it is written down that the system's download [id] has stopped.
  Future<void> untilStopped(String id) async {
    final notes = EngineFolder(
      const RealDisk(),
      p.join(support.path, 'download_engine'),
    );
    for (var times = 0; times < 200; times++) {
      if ((await notes.known(id)).journal case FileFound(
        value: Journal(phase: JournalPhase.stopped),
      )) {
        return;
      }
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    fail('It was never written down that $id has stopped.');
  }

  /// The ids that our engine has something of.
  List<String> streams() {
    final folder = Directory(streamFolderIn(support));
    return [
      if (folder.existsSync())
        for (final entry in folder.listSync())
          if (entry is Directory) p.basename(entry.path),
    ];
  }

  /// The system goes on with what it has.
  @override
  Future<void> kill() async {
    await _executor?.close();
    _executor = null;
  }

  Future<void> close() async {
    await kill();
    await returns.close();
    await system.close();
    _asker.close();
    await server.close();
    await _root.delete(recursive: true);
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
