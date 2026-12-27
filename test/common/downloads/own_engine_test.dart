// Plan 5B, 5B-14: what the app gives our own engine, with the real one in its
// isolate, on the real disk.
import 'dart:async' show unawaited;
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sky_downloads/sky_downloads.dart';
import 'package:sky_downloads/testing.dart';
import 'package:skystream/common/downloads/downloads_at_work.dart';
import 'package:skystream/common/downloads/engine_home.dart';

import 'support/own_stage.dart';

void main() {
  test('its folder is where no backup gets at it, and each app has a name of '
      'its own', () {
    final android = Directory('/data/user/0/com.example.app.preview/files');
    expect(
      engineFolderIn(android, operatingSystem: 'android'),
      '/data/user/0/com.example.app.preview/no_backup/download_engine',
    );
    expect(
      appNameIn(android, operatingSystem: 'android'),
      'com.example.app.preview',
    );
    final linux = Directory('/home/me/.local/share/com.example.app');
    expect(
      engineFolderIn(linux, operatingSystem: 'linux'),
      '${linux.path}/download_engine',
    );
    for (final (name, wanted) in [
      ('com.example.app', 'com.example.app'),
      ('An App (Preview)', 'An-App-Preview-'),
      ('.hidden', 'hidden'),
      ('नमस्ते', 'app'),
      ('a' * 300, 'a' * 100),
    ]) {
      expect(
        appNameIn(Directory('/x/$name'), operatingSystem: 'windows'),
        wanted,
      );
    }
  });

  group('the engine', () {
    late OwnStage stage;
    setUp(() async => stage = await OwnStage.open());
    tearDown(() => stage.close());

    test('has a folder once it was needed, and keeps its name', () async {
      // As on a phone where nobody has asked the system for the folder above.
      await stage.support.delete();
      final engine = stage.engine();
      expect(await engine.hasFolder(), isFalse);
      expect(await engine.hasFolder(), isFalse);
      final name = await engine.installation();
      expect(name, startsWith('${appNameIn(stage.support)}-'));
      expect(await engine.hasFolder(), isTrue);
      expect(await stage.engine().installation(), name);
      expect(engine.isForPaused, isFalse);
    });

    test('sweeps away what no download has, and nothing of another '
        "computer's", () async {
      final engine = stage.engine();
      final name = await engine.installation();
      String put(String installation, String id) {
        final path = partPath((
          folder: stage.films,
          installation: installation,
          id: id,
        ));
        File(path).createSync(recursive: true);
        return path;
      }

      final wanted = put(name, 'v3-wanted');
      final gone = put(name, 'v3-gone');
      final others = put('com.example.other-0123456789ab', 'v3-gone');
      await engine.sweep({'v3-wanted'});
      expect(File(wanted).existsSync(), isTrue);
      expect(File(gone).existsSync(), isFalse);
      expect(File(others).existsSync(), isTrue);
    });

    test('leaves no hidden folder where films go, once it is empty', () async {
      final engine = stage.engine();
      final name = await engine.installation();
      final part = File(
        partPath((folder: stage.films, installation: name, id: 'v3-a')),
      )..createSync(recursive: true);
      final film = File(p.join(stage.films, 'A film', 'A film.mp4'))
        ..createSync(recursive: true);
      await engine.tidy();
      expect(part.existsSync(), isTrue);
      part.deleteSync();
      await engine.tidy();
      expect(Directory(partsFolder(stage.films)).existsSync(), isFalse);
      expect(film.existsSync(), isTrue);
      await engine.tidy();
    });

    test('finds what was removed while its card was out, though films go '
        'elsewhere by now', () async {
      final engine = stage.engine();
      final name = await engine.installation();
      final card = p.join(stage.support.parent.path, 'card', 'Skystream');
      File part(String id) =>
          File(partPath((folder: card, installation: name, id: id)));
      final own = EngineFolder(const RealDisk(), engineFolderIn(stage.support));
      await own.take();
      await own.noteAway('v3-gone', card);
      await own.letGo();
      // It is still out.
      await engine.sweep(const {});
      expect(await own.away(), {'v3-gone': card});

      part('v3-gone').createSync(recursive: true);
      part('v3-wanted').createSync();
      await engine.sweep(const {'v3-wanted'});
      expect(part('v3-gone').existsSync(), isFalse);
      expect(part('v3-wanted').existsSync(), isTrue);
      expect(await own.away(), isEmpty);
    });

    test('takes what one that goes elsewhere now has left on its card, but not '
        'from one that has come back to it', () async {
      final engine = stage.engine();
      final name = await engine.installation();
      final card = p.join(stage.support.parent.path, 'card', 'Skystream');
      final own = EngineFolder(const RealDisk(), engineFolderIn(stage.support));
      await own.take();
      final parts = <String, File>{};
      for (final (id, folder) in [
        ('v3-moved', stage.films),
        ('v3-back', card),
      ]) {
        String part(String folder) =>
            partPath((folder: folder, installation: name, id: id));
        parts[id] = File(part(card))..createSync(recursive: true);
        await own.noteAway(id, card);
        await own.writeRecipe(
          Recipe.fromPlain({
            ...CaseFilm(stage, 1).recipe.toPlain(),
            'id': id,
            'target': p.join(folder, 'Film'),
            'part': part(folder),
          }),
        );
      }
      await own.letGo();
      await engine.sweep(const {'v3-moved', 'v3-back'});
      expect(parts['v3-moved']!.existsSync(), isFalse);
      expect(parts['v3-back']!.existsSync(), isTrue);
      expect(await own.away(), isEmpty);
    });

    test('follows a setting while it runs', () async {
      stage.filmsAtOnce = 1;
      final films = [for (var i = 1; i <= 4; i++) CaseFilm(stage, i)];
      final played = await PlayedExecutor.on(stage);
      for (final film in films) {
        stage.hold(film);
        await played.executor.add(film.order);
      }
      await played.until<StateRunning>(films.first.id);
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(stage.server.requests, hasLength(1));

      stage
        ..filmsAtOnce = 3
        ..changes.add(null);
      await played.waitUntil(
        () => played.states.values.whereType<StateRunning>().length == 3,
        'three of them',
      );
      // Fewer stop none of them.
      stage
        ..filmsAtOnce = 1
        ..changes.add(null);
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(played.states.values.whereType<StateRunning>(), hasLength(3));
      expect(played.states[films.last.id], isA<StateQueued>());
    });

    test('hears of the network from its first download on, and an error there '
        'ends nothing', () async {
      final engine = stage.engine();
      expect(stage.network.hasListener, isFalse);
      final executor = engine.make();
      expect(stage.network.hasListener, isTrue);
      stage.network.addError(StateError('No such thing here.'));
      stage.network.add(true);
      final film = CaseFilm(stage, 1);
      stage.server.at(film.path, [SendFilm(film.film)]);
      final told = <ExecutorEvent>[];
      executor.events.listen(told.add);
      await executor.add(film.order);
      while (told.lastOrNull?.state is! StateDone) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
      // A second one takes the place of the first.
      await executor.close();
      await engine.make().close();
      engine.dispose();
      expect(stage.network.hasListener, isFalse);
    });

    test('is made no more once all was stopped', () async {
      final film = CaseFilm(stage, 1);
      stage.hold(film);
      final played = await PlayedExecutor.on(stage);
      await played.executor.add(film.order);
      await played.until<StateRunning>(film.id);
      await stage.atWork.stopAll();
      expect(stage.atWork.isOver, isTrue);
      expect(() => played.executor.add(film.order), throwsStateError);
      expect(stage.engine().make, throwsStateError);
      // Its part is still there: only the erasing takes that.
      expect(File(film.recipe.part).existsSync(), isTrue);
    });
  });

  test('after a Restart the new engine waits until the old one has closed its '
      'files', () async {
    final stage = await OwnStage.open();
    addTearDown(stage.close);
    final film = CaseFilm(stage, 1);
    stage.hold(film);
    final old = stage.engine();
    final executor = old.make();
    await executor.add(film.order);
    var isClosed = false;
    unawaited(executor.close().then((_) => isClosed = true));
    old.dispose();
    expect(isClosed, isFalse);
    expect(await stage.engine().hasFolder(), isTrue);
    expect(isClosed, isTrue);
    expect(stage.atWork.isOver, isFalse);
  });

  test('stopping goes on past one that fails', () async {
    final atWork = DownloadsAtWork();
    final stopped = <String>[];
    Future<void> gone() async => stopped.add('gone');
    atWork
      ..add(() => throw StateError('No.'))
      ..add(() async => stopped.add('second'))
      ..add(gone)
      ..remove(gone);
    await atWork.stopAll();
    expect(stopped, ['second']);
    expect(atWork.isOver, isTrue);
  });
}
