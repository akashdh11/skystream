// Plan 5B, 5B-R23: what Factory Reset asks for. After it nothing of an
// unfinished film is left on the device, and every finished one still is.
import 'dart:async' show Completer, unawaited;
import 'dart:convert' show jsonEncode;
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sky_data/sky_data.dart' show V2DownloadFolders;
import 'package:sky_downloads/sky_downloads.dart';
import 'package:sky_downloads/testing.dart';
import 'package:skystream/common/data/v2_download_folders.dart'
    show v2PartsFolder;
import 'package:skystream/common/downloads/engine_home.dart';
import 'package:skystream/common/downloads/erase_unfinished.dart';
import 'package:skystream/common/downloads/headless/engine_channel.dart'
    show downloadsChannel;
import 'package:skystream/common/downloads/ios_downloads.dart'
    show streamFolderIn;
import 'package:skystream/common/downloads/saved_files.dart'
    show DownloadFolders;
import 'package:skystream/common/downloads/v2_tasks.dart';

import '../../app/support/test_preferences.dart';
import 'support/own_stage.dart';

const _package = 'com.bbflight.background_downloader';

/// The folder that the person has chosen, on the same device.
class _Chosen implements ExecutorStage {
  _Chosen(this._stage);

  final OwnStage _stage;

  String get folder => p.join(_stage.root.path, 'Card');

  @override
  String get films => p.join(folder, 'Skystream');

  @override
  FilmServer get server => _stage.server;

  @override
  Future<Uint8List?> read(String path) => _stage.read(path);

  @override
  Future<DownloadExecutor> start(ExecutorSettings settings) =>
      throw UnsupportedError('It is only a folder.');

  @override
  Future<void> kill() => throw UnsupportedError('It is only a folder.');

  @override
  Future<List<String>> list() => throw UnsupportedError('It is only a folder.');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late OwnStage stage;
  late _Chosen chosen;

  setUp(() async {
    stage = await OwnStage.open();
    chosen = _Chosen(stage);
    await Directory(chosen.films).create(recursive: true);
  });
  tearDown(() => stage.close());

  /// The answer of v2's Android side, and whether it was asked.
  var isCleaned = true;
  var asked = 0;
  setUp(() {
    isCleaned = true;
    asked = 0;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(v2DownloaderChannel, (call) async {
          expect(call.method, 'cleanUp');
          asked++;
          return isCleaned;
        });
  });

  Future<bool> erase({
    String system = 'linux',
    Directory? support,
    Future<bool> Function()? endAll,
    Duration endsWithin = const Duration(seconds: 16),
    bool hasSettings = true,
  }) async {
    final own = support ?? stage.support;
    final data = p.dirname(own.path);
    return eraseUnfinishedDownloads(
      support: own,
      prefs: hasSettings ? await testPreferences() : null,
      atWork: stage.atWork,
      system: system,
      endAll: endAll ?? () => fail('Only iOS has them at the system.'),
      endsWithin: endsWithin,
      folders: () async => DownloadFolders(
        chosen: hasSettings ? chosen.folder : null,
        usual: stage.usual,
      ),
      foldersOfV2: () async => V2DownloadFolders(
        support: own.path,
        parts: system == 'android'
            ? [p.join(data, 'cache'), own.path]
            : [p.join(stage.root.path, 'tmp')],
        operatingSystem: system,
      ),
      tasks: V2Tasks(
        importIsDone: () => true,
        support: () => own,
        system: system,
      ),
    );
  }

  File put(String path, [String text = 'x']) => File(path)
    ..createSync(recursive: true)
    ..writeAsStringSync(text);

  /// All files on the device, by their path from its root.
  List<String> left() => [
    for (final entity in stage.root.listSync(recursive: true))
      if (entity is File) p.relative(entity.path, from: stage.root.path),
  ]..sort();

  /// Three that run and one that is paused, in the folder that was chosen, each
  /// beside a film that is finished.
  Future<List<CaseFilm>> begin() async {
    final films = [
      for (var i = 1; i <= 3; i++) CaseFilm(stage, i),
      CaseFilm(chosen, 4),
    ];
    final played = await PlayedExecutor.on(stage);
    stage.filmsAtOnce = 4;
    stage.changes.add(null);
    for (final film in films) {
      stage.hold(film);
      put(p.join(p.dirname(film.recipe.target), 'Another film.mp4'));
      put(p.join(p.dirname(film.recipe.target), 'Another film.en.srt'));
      await played.executor.add(film.order);
    }
    for (final film in films) {
      await played.until<StateRunning>(film.id);
      await played.waitUntil(
        () => File(film.recipe.part).existsSync(),
        'the part of ${film.id}',
      );
    }
    await played.executor.pause(films.last.id);
    return films;
  }

  final finished = [
    for (var i = 1; i <= 3; i++)
      for (final ending in ['en.srt', 'mp4'])
        'Downloads/Skystream/A title $i/Another film.$ending',
    for (final ending in ['en.srt', 'mp4'])
      'Card/Skystream/A title 4/Another film.$ending',
  ]..sort();

  test('three that run and one that is paused go, wherever they are, and what '
      'is finished stays', () async {
    final films = await begin();
    // One whose recipe is damaged, and one of another computer.
    put(
      p.join(engineFolderIn(stage.support), 'v3-broken', 'recipe.json'),
      'no recipe',
    );
    final ofBroken = put(
      partPath((
        folder: chosen.films,
        installation: 'com.example.app-0123456789ab',
        id: 'v3-broken',
      )),
    );
    final elsewhere = put(
      partPath((
        folder: chosen.films,
        installation: 'com.example.app-ba9876543210',
        id: 'v3-1',
      )),
    );
    expect(await erase(), isTrue);
    expect(ofBroken.existsSync(), isFalse);
    expect(
      left(),
      [...finished, p.relative(elsewhere.path, from: stage.root.path)]..sort(),
    );
    expect(Directory(engineFolderIn(stage.support)).existsSync(), isFalse);
    expect(
      Directory(partsFolder(stage.films)).existsSync(),
      isFalse,
      reason: 'the hidden folder goes with the last part',
    );

    // Nothing starts again, and to ask once more does no harm.
    expect(stage.engine().make, throwsStateError);
    final before = stage.server.requests.length;
    expect(await erase(), isTrue);
    expect(stage.server.requests, hasLength(before));
    expect(films, hasLength(4));
  });

  test('says so when a part will not go, and gets it the next time', () async {
    final films = await begin();
    final parts = p.dirname(films.last.recipe.part);
    Process.runSync('chmod', ['555', parts]);
    addTearDown(() {
      if (Directory(parts).existsSync()) {
        Process.runSync('chmod', ['755', parts]);
      }
    });
    expect(await erase(), isFalse);
    expect(
      left(),
      contains(p.relative(films.last.recipe.part, from: stage.root.path)),
    );
    for (final film in films.take(3)) {
      expect(File(film.recipe.part).existsSync(), isFalse);
    }
    // Where it is, is still known.
    expect(Directory(engineFolderIn(stage.support)).existsSync(), isTrue);

    Process.runSync('chmod', ['755', parts]);
    expect(await erase(), isTrue);
    expect(left(), finished);
  }, skip: Platform.isWindows ? 'It has no chmod.' : null);

  group('a part on a card that is out', () {
    late String away;
    late String card;
    setUp(() {
      card = chosen.folder;
      away = p.join(stage.root.path, 'Card in a drawer');
    });

    test('is said, all others go, and it goes once the card is back', () async {
      final films = await begin();
      Directory(card).renameSync(away);
      expect(await erase(), isFalse);
      for (final film in films.take(3)) {
        expect(File(film.recipe.part).existsSync(), isFalse);
      }
      expect(Directory(card).existsSync(), isFalse, reason: 'nothing makes it');
      expect(await erase(), isFalse, reason: 'it is still out');

      // By now the app starts anew, and the settings are gone.
      Directory(away).renameSync(card);
      expect(File(films.last.recipe.part).existsSync(), isTrue);
      expect(await erase(hasSettings: false), isTrue);
      expect(left(), finished);
    });

    test('is out also where an empty folder stands in its place', () async {
      await begin();
      Directory(card).renameSync(away);
      Directory(card).createSync();
      expect(await erase(), isFalse);
      Directory(card).deleteSync();
      Directory(away).renameSync(card);
      expect(await erase(), isTrue);
      expect(left(), finished);
    });

    test('is none when the person has deleted the folder themselves', () async {
      await begin();
      put(p.join(card, 'a letter.txt'));
      Directory(chosen.films).deleteSync(recursive: true);
      expect(await erase(), isTrue);
      expect(Directory(engineFolderIn(stage.support)).existsSync(), isFalse);
    });

    test('is said also of one that came from v2', () async {
      for (final system in ['linux', 'android']) {
        final own = Directory(p.join(stage.root.path, system, 'files'))
          ..createSync(recursive: true);
        final below = p.join(card, 'Skystream');
        final to = p.join(below, '.parts', 'app-1', '71.part');
        final from = put(p.join(stage.root.path, 'tmp', '${_package}55'));
        final folder = v2PartsFolder(own, operatingSystem: system);
        Directory(p.dirname(folder)).createSync(recursive: true);
        final parts = LeftParts(const RealDisk(), folder);
        await parts.give('71', own: from.path);
        await parts.bring('71', to: to, below: below, free: null);
        Directory(card).renameSync(away);
        expect(await erase(system: system, support: own), isFalse);
        expect(Directory(folder).existsSync(), isTrue, reason: 'it knows it');

        Directory(away).renameSync(card);
        expect(await erase(system: system, support: own), isTrue);
        expect(File(to).existsSync(), isFalse, reason: system);
        expect(Directory(folder).existsSync(), isFalse);
      }
    });
  });

  test('a part whose place nobody knows any more is said, and what is known of '
      'it stays', () async {
    final installation = await stage.engine().installation();
    final recipe = put(
      p.join(engineFolderIn(stage.support), 'v3-broken', 'recipe.json'),
      'no recipe',
    );
    final part = put(
      partPath((
        folder: p.join(stage.root.path, 'Old', 'Skystream'),
        installation: installation,
        id: 'v3-broken',
      )),
    );
    for (var i = 0; i < 2; i++) {
      expect(await erase(), isFalse);
      expect(recipe.existsSync(), isTrue);
      expect(part.existsSync(), isTrue);
    }
  });

  test('one that was never begun has no part to look for', () async {
    await stage.engine().installation();
    Directory(p.join(engineFolderIn(stage.support), 'v3-empty'))
        .createSync(recursive: true);
    expect(await erase(), isTrue);
    expect(left(), isEmpty);
  });

  group('without the settings', () {
    test('each download says itself where its part is', () async {
      final films = await begin();
      expect(await erase(hasSettings: false), isTrue);
      expect(films, hasLength(4));
      expect(left(), finished);
      expect(Directory(engineFolderIn(stage.support)).existsSync(), isFalse);
    });

    test('a damaged one in the folder nobody can name is said', () async {
      final installation = await stage.engine().installation();
      put(
        p.join(engineFolderIn(stage.support), 'v3-broken', 'recipe.json'),
        'no recipe',
      );
      final part = put(
        partPath((
          folder: chosen.films,
          installation: installation,
          id: 'v3-broken',
        )),
      );
      expect(await erase(hasSettings: false), isFalse);
      expect(part.existsSync(), isTrue);
      expect(await erase(), isTrue, reason: 'now the folder is known');
      expect(left(), isEmpty);
    });

    test('a device that has never downloaded anything has nothing to '
        'erase', () async {
      await stage.support.delete();
      expect(await erase(hasSettings: false), isTrue);
      expect(stage.support.existsSync(), isFalse);
    });
  });

  test('changes nothing while another copy of the app downloads', () async {
    final film = CaseFilm(stage, 1);
    final folder = engineFolderIn(stage.support);
    await Directory(folder).create(recursive: true);
    final part = put(film.recipe.part);
    expect(
      await eraseUnfinishedDownloads(
        support: stage.support,
        prefs: await testPreferences(),
        atWork: stage.atWork,
        disk: _InUse(),
        system: 'linux',
        folders: () async => DownloadFolders(usual: stage.usual),
        foldersOfV2: () async => V2DownloadFolders(
          support: stage.support.path,
          operatingSystem: 'linux',
        ),
      ),
      isFalse,
    );
    expect(part.existsSync(), isTrue);
  });

  group("of v2's downloader", () {
    test('all goes on Android, and nothing else in its folders', () async {
      final data = p.join(stage.root.path, 'data');
      final support = Directory(p.join(data, 'files'));
      for (final path in [
        'cache/$_package-123',
        'cache/${_package}456',
        'files/${_package}789',
        'app_flutter/$_package.12',
        'no_backup/v2_parts/${_package}5',
        'no_backup/v2_parts/task.json',
        'files/backgroundDownloaderTaskRecords/1',
        'files/backgroundDownloaderResumeData/1',
        'cache/a picture.jpg',
        'files/skystream.db',
      ]) {
        put(p.join(data, path));
      }
      expect(await erase(system: 'android', support: support), isTrue);
      expect(asked, 1);
      expect(left(), ['data/cache/a picture.jpg', 'data/files/skystream.db']);

      // Its jobs are the system's. When they stay, that is said.
      isCleaned = false;
      expect(await erase(system: 'android', support: support), isFalse);
    });

    test('its records of finished films go too, on each system, though they '
        'stay in the app', () async {
      for (final system in ['android', 'ios', 'linux']) {
        final support = Directory(p.join(stage.root.path, system, 'files'));
        put(
          p.join(support.path, 'backgroundDownloaderTaskRecords', '1'),
          jsonEncode({
            'taskId': '1',
            'taskType': 'DownloadTask',
            'filename': 'Sample Film.mp4',
            'status': 2,
          }),
        );
        final tasks = V2Tasks(
          importIsDone: () => true,
          support: () => support,
          system: system,
        );
        expect(await tasks.cleanUp(finished: {'1'}), isTrue);
        expect(await tasks.hasLeftAnything(), isFalse);
        expect(left(), hasLength(2), reason: 'the record and our note');
        expect(
          await erase(
            system: system,
            support: support,
            endAll: () async => true,
          ),
          isTrue,
        );
        expect(left(), isEmpty, reason: system);
      }
    });

    test('a clean-up that is under way ends first, and none begins after '
        'that', () async {
      final folder = p.join(
        stage.support.path,
        'backgroundDownloaderTaskRecords',
      );
      final ids = {for (var i = 1; i <= 60; i++) '$i'};
      for (final id in ids) {
        put(
          p.join(folder, id),
          jsonEncode({'taskId': id, 'taskType': 'DownloadTask'}),
        );
      }
      // v2 makes this folder at every start.
      put(p.join(stage.support.path, 'backgroundDownloaderDatabase', 'v'));
      final tasks = V2Tasks(
        importIsDone: () => true,
        support: () => stage.support,
        system: 'linux',
        atWork: stage.atWork,
      );
      final cleaned = tasks.cleanUp(finished: ids);
      var hasCleaned = false;
      unawaited(cleaned.then((_) => hasCleaned = true));
      final erased = erase();
      await stage.atWork.othersAreGone;
      // Whoever waited for the same is told one after the other.
      await Future<void>(() {});
      expect(hasCleaned, isTrue);
      expect(await cleaned, isTrue, reason: 'nobody was in its way');
      expect(await erased, isTrue);
      expect(await tasks.cleanUp(finished: ids), isFalse);
      expect(left(), isEmpty);
    });

    test('on a computer only that goes which it has written down', () async {
      final tmp = p.join(stage.root.path, 'tmp');
      final own = put(p.join(tmp, '${_package}55'));
      put(p.join(tmp, '${_package}77'));
      put(p.join(tmp, 'a letter.txt'));
      for (final (id, data) in [
        ('1', own.path),
        ('2', p.join(tmp, 'a letter.txt')),
      ]) {
        put(
          p.join(stage.support.path, 'backgroundDownloaderResumeData', id),
          jsonEncode({
            'task': {'taskId': id},
            'data': data,
            'requiredStartByte': 1,
          }),
        );
      }
      expect(await erase(), isTrue);
      expect(asked, 0);
      expect(left(), ['tmp/a letter.txt', 'tmp/${_package}77']);
    });

    test('on a computer a part that will not go is found again', () async {
      final tmp = p.join(stage.root.path, 'tmp');
      final part = put(p.join(tmp, '${_package}55'));
      final note = put(
        p.join(stage.support.path, 'backgroundDownloaderResumeData', '1'),
        jsonEncode({
          'task': {'taskId': '1'},
          'data': part.path,
          'requiredStartByte': 1,
        }),
      );
      Process.runSync('chmod', ['555', tmp]);
      addTearDown(() => Process.runSync('chmod', ['755', tmp]));
      expect(await erase(), isFalse);
      expect(part.existsSync(), isTrue);
      expect(
        note.existsSync(),
        isTrue,
        reason: 'only it says whose part it is',
      );

      Process.runSync('chmod', ['755', tmp]);
      expect(await erase(), isTrue);
      expect(left(), isEmpty);
    }, skip: Platform.isWindows ? 'It has no chmod.' : null);

    test('on a computer a part goes that was taken over and is not brought '
        'yet, and one that will not go is found again', () async {
      final tmp = p.join(stage.root.path, 'tmp');
      final parts = v2PartsFolder(stage.support, operatingSystem: 'linux');
      final part = put(p.join(tmp, '${_package}55'));
      put(p.join(tmp, '${_package}77'));
      await LeftParts(const RealDisk(), parts).give('71', own: part.path);
      if (!Platform.isWindows) {
        Process.runSync('chmod', ['555', tmp]);
        addTearDown(() => Process.runSync('chmod', ['755', tmp]));
        expect(await erase(), isFalse);
        expect(part.existsSync(), isTrue);
        expect(Directory(parts).existsSync(), isTrue, reason: 'it knows it');
        Process.runSync('chmod', ['755', tmp]);
      }
      expect(await erase(), isTrue);
      expect(left(), ['tmp/${_package}77']);
      expect(Directory(parts).existsSync(), isFalse);
    });

    test('a part that was brought goes too, also where films no longer '
        'go', () async {
      for (final system in ['linux', 'android']) {
        final own = Directory(p.join(stage.root.path, system, 'files'))
          ..createSync(recursive: true);
        final below = p.join(stage.root.path, 'Old', 'Skystream');
        final to = p.join(below, '.parts', 'app-1', '71.part');
        final film = put(p.join(below, 'A film', 'A film.mp4'));
        final from = put(p.join(stage.root.path, 'tmp', '${_package}55'));
        final folder = v2PartsFolder(own, operatingSystem: system);
        Directory(p.dirname(folder)).createSync(recursive: true);
        final parts = LeftParts(const RealDisk(), folder);
        await parts.give('71', own: from.path);
        await parts.bring('71', to: to, below: below, free: null);
        expect(File(to).existsSync(), isTrue);
        expect(await erase(system: system, support: own), isTrue);
        expect(File(to).existsSync(), isFalse, reason: system);
        expect(film.existsSync(), isTrue);
      }
    });

    test('all ends at the system first on iOS, then what it has written down '
        'goes', () async {
      final note = put(
        p.join(stage.support.path, 'backgroundDownloaderResumeData', '1'),
      );
      // One that wouldn't end keeps it: the next try has to find it.
      expect(await erase(system: 'ios', endAll: () async => false), isFalse);
      expect(left(), hasLength(1));

      // A film that arrives in the last moment is a part of nobody's.
      final engine = stage.engine();
      final late = partPath((
        folder: stage.films,
        installation: await engine.installation(),
        id: 'v3-late',
      ));
      expect(
        await erase(
          system: 'ios',
          endAll: () async {
            expect(note.existsSync(), isTrue);
            put(late);
            return true;
          },
        ),
        isTrue,
      );
      expect(left(), isEmpty);
      expect(asked, 0, reason: "that is Android's");
    });
  });

  group('on Android the engine without a screen', () {
    const channel = MethodChannel(downloadsChannel);
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

    /// A recipe and a journal, as an engine has left them.
    Future<File> recipe(Directory support) async {
      final folder = EngineFolder(
        const RealDisk(),
        engineFolderIn(support, operatingSystem: 'android'),
      );
      await Directory(folder.path).create(recursive: true);
      await folder.take();
      final film = CaseFilm(stage, 1);
      await folder.writeName(film.id, film.title);
      await folder.writeRecipe(film.recipe);
      await folder.letGo();
      return File(p.join(folder.path, film.id, 'recipe.json'));
    }

    /// Has Kotlin answer [stopAll], and gives what it was asked.
    List<String> kotlin(Future<bool?> Function() stopAll) {
      final asked = <String>[];
      messenger.setMockMethodCallHandler(channel, (call) {
        asked.add(call.method);
        return stopAll();
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      return asked;
    }

    late Directory support;
    late File left;
    setUp(() async {
      support = Directory(p.join(stage.root.path, 'com.example.app', 'files'));
      await support.create(recursive: true);
      left = await recipe(support);
    });

    test('has gone first, and then all is deleted', () async {
      final gone = Completer<bool>();
      final asked = kotlin(() => gone.future);
      final erased = erase(system: 'android', support: support);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(asked, ['stopAll']);
      expect(left.existsSync(), isTrue, reason: 'It still writes.');
      gone.complete(true);
      expect(await erased, isTrue);
      expect(left.parent.parent.existsSync(), isFalse);
      expect(stage.atWork.isOver, isTrue);
    });

    test('will not go: nothing is deleted, and it says so', () async {
      for (final refusal in <Future<bool?> Function()>[
        () async => false,
        () async => null,
        () => throw PlatformException(code: 'broken'),
      ]) {
        kotlin(refusal);
        expect(await erase(system: 'android', support: support), isFalse);
        expect(left.existsSync(), isTrue);
      }
      // It may be called again.
      kotlin(() async => true);
      expect(await erase(system: 'android', support: support), isTrue);
      expect(left.existsSync(), isFalse);
    });

    test('says nothing: after its time all is deleted', () async {
      kotlin(() => Completer<bool>().future);
      expect(
        await erase(
          system: 'android',
          support: support,
          endsWithin: const Duration(milliseconds: 50),
        ),
        isTrue,
      );
      expect(left.existsSync(), isFalse);
    });

    test('is not there on a system whose Kotlin knows nothing of it', () async {
      expect(await erase(system: 'android', support: support), isTrue);
      expect(left.existsSync(), isFalse);
    });

    test('is nothing that another system has', () async {
      final asked = kotlin(() async => false);
      expect(await erase(), isTrue);
      expect(asked, isEmpty);
    });
  });

  test('the streams go too on iOS, which our engine has there', () async {
    final installation = await stage.engine().installation();
    final parts = <String>[];
    for (final (folder, id) in [
      (engineFolderIn(stage.support, operatingSystem: 'ios'), 'v3-1'),
      (streamFolderIn(stage.support), 'v3-2'),
    ]) {
      final engine = EngineFolder(const RealDisk(), folder);
      expect(await engine.take(), FolderHold.ours);
      final part = partPath((
        folder: stage.films,
        installation: installation,
        id: id,
      ));
      await engine.writeRecipe(
        Recipe(
          id: id,
          added: DateTime.utc(2026),
          address: 'http://127.0.0.1/$id',
          site: '127.0.0.1',
          target: p.join(stage.films, 'A title', 'A title'),
          part: part,
          isStream: id == 'v3-2',
        ),
      );
      parts.add(put(part).path);
      await engine.letGo();
    }
    final film = put(p.join(stage.films, 'Another film', 'Another film.ts'));
    expect(await erase(system: 'ios', endAll: () async => true), isTrue);
    expect(parts.where((part) => File(part).existsSync()), isEmpty);
    expect(left(), [p.relative(film.path, from: stage.root.path)]);
    expect(Directory(streamFolderIn(stage.support)).existsSync(), isFalse);
  });

  test('a device that has never downloaded anything has nothing to erase, and '
      'no folder is made', () async {
    await stage.support.delete();
    expect(await erase(), isTrue);
    expect(stage.support.existsSync(), isFalse);
  });
}

/// The disk of a device on which another copy of the app has the engine.
class _InUse implements EngineDisk {
  final _disk = const RealDisk();

  @override
  Future<DiskLock?> lock(String path) async => null;

  @override
  Future<bool> hasFolder(String path) => _disk.hasFolder(path);

  @override
  Future<void> makeFolder(String path, {required String below}) =>
      _disk.makeFolder(path, below: below);

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw StateError('Nothing may be changed.');
}
