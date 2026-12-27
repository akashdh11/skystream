import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:path/path.dart' as p;
import 'package:sky_downloads/sky_downloads.dart';
import 'package:sky_downloads/testing.dart';
import 'package:test/test.dart';

import '../support/dart_program.dart';
import '../support/disk_contract.dart';
import '../support/examples.dart';

void main() {
  late LossyDisk disk;
  late EngineFolder folder;

  setUp(() {
    disk = LossyDisk(folders: ['/app', films, '/stick/Skystream']);
    folder = EngineFolder(disk, engine);
  });

  Future<void> put(String path, List<int> bytes) async {
    final file = await disk.open(path, create: true);
    await file.cutTo(0);
    await file.write(0, bytesOf(bytes));
    await file.sync();
    await file.close();
  }

  group('what it knows', () {
    setUp(() => folder.take());

    test('is every download with its files, for good', () async {
      final a = recipeOf('v3-a');
      final b = recipeOf('v3-b', folder: '/stick/Skystream');
      await folder.writeRecipe(a);
      await folder.writeRecipe(b);
      final opened = await folder.openPart(a) as PartReady;
      await opened.record.close(change: (it) => it.sized(9).paused());
      disk.powerCut();

      final all = {
        for (final it in await EngineFolder(disk, engine).all()) it.id: it,
      };
      expect(all.keys, unorderedEquals(['v3-a', 'v3-b']));
      expect((all['v3-a']!.recipe as FileFound<Recipe>).value, a);
      expect(
        (all['v3-a']!.journal as FileFound<Journal>).value,
        const Journal().sized(9).paused(),
      );
      expect(all['v3-b']!.journal, isA<FileMissing<Journal>>());
      expect(all['v3-b']!.part, b.part);
    });

    test('is every part, also where a file can not be read', () async {
      for (final id in ['a', 'b', 'c', 'd', 'e', 'f', 'g']) {
        await folder.writeRecipe(recipeOf('v3-$id'));
      }
      await put(journalPath('v3-a'), utf8.encode('{"version":1,"ha'));
      await put(journalPath('v3-b'), utf8.encode('{"version":2}'));
      await put(recipePath('v3-c'), const []);
      await put(recipePath('v3-d'), utf8.encode('{"version":9}'));
      // The recipe of another one.
      await put(recipePath('v3-e'), recipeOf('v3-a').toBytes());
      await disk.delete(recipePath('v3-f'));
      disk.refuseNext(
        DiskStep.read,
        DiskTrouble.gone,
        ending: 'v3-g/recipe.json',
      );
      // What isn't one of ours hides nothing either.
      await disk.makeFolder('$engine/.Trash', below: engine);
      await put('$engine/thumbs.db', const [1]);

      final all = {for (final it in await folder.all()) it.id: it};
      expect(all.keys, hasLength(7));
      expect(
        {for (final it in all.values) it.id: it.part},
        {
          'v3-a': recipeOf('v3-a').part,
          'v3-b': recipeOf('v3-b').part,
          for (final id in ['c', 'd', 'e', 'f', 'g']) 'v3-$id': null,
        },
      );
      expect(all['v3-a']!.journal, isA<FileBroken<Journal>>());
      expect(all['v3-b']!.journal, isA<FileNewer<Journal>>());
      expect(all['v3-c']!.recipe, isA<FileBroken<Recipe>>());
      expect(all['v3-d']!.recipe, isA<FileNewer<Recipe>>());
      expect(all['v3-e']!.recipe, isA<FileBroken<Recipe>>());
      expect(all['v3-f']!.recipe, isA<FileMissing<Recipe>>());
      expect(all['v3-g']!.recipe, isA<FileBroken<Recipe>>());
    });

    test('is nothing when it was never made, but an error is none', () async {
      expect(await EngineFolder(disk, '/app/never').all(), isEmpty);
      disk.refuseNext(DiskStep.list, DiskTrouble.refused);
      await expectLater(folder.all(), throwsTrouble(DiskTrouble.refused));
    });

    test('is a new link beside the old journal', () async {
      await folder.writeRecipe(recipeOf('v3-a'));
      final opened = await folder.openPart(recipeOf('v3-a')) as PartReady;
      await opened.record.close(change: (it) => it.withTries(3));
      final other = recipeOf('v3-a', address: 'https://films.example/b');
      await folder.writeRecipe(other);
      final known = (await folder.all()).single;
      expect((known.recipe as FileFound<Recipe>).value, other);
      expect((known.journal as FileFound<Journal>).value.tries, 3);
    });

    test('is never written over by the recipe of another part, or of an older '
        'app', () async {
      final recipe = recipeOf('v3-a');
      await folder.writeRecipe(recipe);
      await expectLater(
        folder.writeRecipe(recipeOf('v3-a', folder: '/drive/elsewhere')),
        throwsStateError,
      );
      expect(disk.contentOf(recipePath('v3-a')), recipe.toBytes());
      await put(recipePath('v3-a'), '{"version":99}'.codeUnits);
      await expectLater(folder.writeRecipe(recipe), throwsStateError);
      expect(disk.contentOf(recipePath('v3-a')), '{"version":99}'.codeUnits);
    });

    test(
      'is forgotten without a trace of its link, and its part stays',
      () async {
        final recipe = recipeOf('v3-a');
        await folder.writeRecipe(recipe);
        final opened = await folder.openPart(recipe) as PartReady;
        await opened.record.close();
        await folder.writeRecipe(recipeOf('v3-b'));
        await put('${recipePath('v3-a')}.new', recipe.toBytes());
        await folder.forget('v3-a');
        expect(await disk.hasFolder('$engine/v3-a'), isFalse);
        expect(disk.paths.where((path) => path.contains('v3-a')), [
          recipe.part,
        ]);
        expect((await folder.all()).single.id, 'v3-b');
        // Twice is fine.
        await folder.forget('v3-a');
      },
    );

    test('is named by nothing that leads elsewhere', () async {
      for (final id in ['..', '.', '', 'a/b', r'a\b', 'V3-a', 'a.b']) {
        expect(isDownloadId(id), isFalse);
        await expectLater(folder.forget(id), throwsArgumentError);
      }
      expect(isDownloadId('v3-0f'), isTrue);
    });
  });

  group('a journal that changes while nobody has the part open', () {
    Future<Journal> read() async =>
        ((await folder.known('v3-a')).journal as FileFound<Journal>).value;

    setUp(() => folder.take());

    test('says something else, and never of the bytes', () async {
      await folder.writeRecipe(recipeOf('v3-a'));
      await folder.changeJournal('v3-a', (it) => it.paused());
      expect((await read()).phase, JournalPhase.paused);
      await folder.changeJournal(
        'v3-a',
        (it) => it.having(ByteRanges.none.add(0, 9)).going(),
      );
      expect((await read()).phase, JournalPhase.going);
      expect((await read()).have, ByteRanges.none);
    });

    test('is not begun where another downloader has left bytes', () async {
      await folder.writeRecipe(recipeOf('v3-a', there: 9));
      await folder.changeJournal('v3-a', (it) => it.paused());
      expect((await folder.known('v3-a')).journal, isA<FileMissing<Journal>>());
    });
  });

  test('two installations are of one app, or not', () {
    const one = 'com.example.app-0123456789ab';
    for (final (other, isSame) in [
      (one, true),
      ('com.example.app-ba9876543210', true),
      ('com.example.app.preview-0123456789ab', false),
      ('com.example.app-0123456789abc', false),
      ('com.example.app', false),
    ]) {
      expect(EngineFolder.areOfOneApp(one, other), isSame, reason: other);
    }
    expect(EngineFolder.areOfOneApp('short', one), isFalse);
  });

  test('is told where the files lie after an update of the app, and goes on '
      'from what is there', () async {
    await folder.take();
    final a = recipeOf('v3-a', there: 0);
    final b = recipeOf('v3-b');
    await folder.writeRecipe(a);
    await folder.writeRecipe(b);
    final opened = await folder.openPart(a) as PartReady;
    await opened.record.close(change: (it) => it.sized(9).paused());
    await folder.changeJournal('v3-a', (it) => it.named('$films/A/A.ts'));
    final broken = recipePath('v3-broken');
    await disk.makeFolder(p.dirname(broken), below: engine);
    await put(broken, utf8.encode('no recipe'));

    String today(String path) => path.replaceFirst(films, '/new/Skystream');
    await folder.moveBy(today);
    // Once more, as at the next start.
    await folder.moveBy(today);
    disk.powerCut();
    final all = {
      for (final it in await EngineFolder(disk, engine).all()) it.id: it,
    };
    expect(
      (all['v3-a']!.recipe as FileFound<Recipe>).value,
      recipeOf('v3-a', folder: '/new/Skystream'),
    );
    expect(
      (all['v3-a']!.journal as FileFound<Journal>).value,
      const Journal().sized(9).paused().named('/new/Skystream/A/A.ts'),
    );
    expect(all['v3-b']!.part, recipeOf('v3-b', folder: '/new/Skystream').part);
    expect(all['v3-b']!.journal, isA<FileMissing<Journal>>());
    expect(all['v3-broken']!.recipe, isA<FileBroken<Recipe>>());
  });

  group('the installation', () {
    const app = 'com.example.app';

    test('is drawn once, and is another one elsewhere', () async {
      final name = await folder.installation(app);
      expect(name, matches(RegExp(r'^com\.example\.app-[0-9a-f]{12}$')));
      disk.powerCut();
      expect(await EngineFolder(disk, engine).installation(app), name);
      final other = LossyDisk(folders: ['/app']);
      expect(await EngineFolder(other, engine).installation(app), isNot(name));
    });

    test('is still the same when its file is gone or damaged', () async {
      await folder.take();
      await folder.writeRecipe(recipeOf('v3-a'));
      for (final damage in <List<int>?>[
        null,
        const [],
        const [0, 0, 0],
        utf8.encode('com.example.app-0123'),
        utf8.encode('com.example.app-../../../etc'),
      ]) {
        if (damage == null) {
          await disk.delete('$engine/installation');
        } else {
          await put('$engine/installation', damage);
        }
        // Else its own parts would look like an earlier installation's, which
        // are deleted.
        expect(await folder.installation(app), installation);
      }
      // Another app's folder tells nothing.
      final other = await folder.installation('com.example.app-beta');
      expect(other, isNot(installation));
      expect(other, startsWith('com.example.app-beta-'));
    });

    test('is not drawn anew because the disk does not answer', () async {
      await folder.installation(app, random: math.Random(1));
      disk.refuseNext(DiskStep.read, DiskTrouble.gone);
      await expectLater(
        folder.installation(app),
        throwsTrouble(DiskTrouble.gone),
      );
    });

    test('names an app that can be a folder', () async {
      for (final name in ['', '../a', 'a/b', '.a']) {
        await expectLater(folder.installation(name), throwsArgumentError);
      }
    });
  });

  group('two copies of the app', () {
    test('the second gets nothing and changes nothing', () async {
      await folder.take();
      await folder.writeRecipe(recipeOf('v3-a'));
      final before = {
        for (final path in disk.paths) path: disk.contentOf(path),
      };
      final steps = disk.steps;

      disk.lockedByAnother = true;
      final second = EngineFolder(disk, engine);
      expect(await second.take(), FolderHold.inUse);
      for (final attempt in <Future<void> Function()>[
        () => second.writeRecipe(recipeOf('v3-b')),
        () => second.openPart(recipeOf('v3-a')),
        () => second.forget('v3-a'),
      ]) {
        await expectLater(attempt(), throwsStateError);
      }
      expect({
        for (final path in disk.paths) path: disk.contentOf(path),
      }, before);
      expect(disk.steps, steps);
    });

    group('for real', () {
      late Directory root;
      late EngineFolder real;
      late String path;
      final copies = <Process>[];

      setUp(() async {
        root = await Directory.systemTemp.createTemp('copies_');
        path = p.join(await root.resolveSymbolicLinks(), 'engine');
        real = EngineFolder(const RealDisk(), path);
      });
      tearDown(() async {
        for (final copy in copies) {
          copy.kill(ProcessSignal.sigkill);
          await copy.exitCode;
        }
        copies.clear();
        await real.letGo();
        await root.delete(recursive: true);
      });

      /// Starts another process and waits for what it got.
      Future<String> another() async {
        final copy = await Process.start(dartProgram, [
          p.join('test', 'support', 'second_copy.dart'),
          path,
        ]);
        copies.add(copy);
        copy.stderr.listen(stderr.add);
        return copy.stdout
            .transform(utf8.decoder)
            .transform(const LineSplitter())
            .first;
      }

      /// What is in the folder. The lock's file isn't opened for it: on a Mac
      /// and on Linux, closing it anywhere in this process ends the lock.
      Map<String, Object> look() => {
        for (final file in Directory(path).listSync(recursive: true))
          file.path: (
            file.statSync().modified,
            file.statSync().size,
            file is File && p.basename(file.path) != 'engine.lock'
                ? base64.encode(file.readAsBytesSync())
                : '',
          ),
      };

      test('the second finds it in use, until the first has ended', () async {
        expect(await real.take(), FolderHold.ours);
        await real.installation('com.example.app');
        final before = look();
        expect(await another(), 'inUse');
        expect(look(), before);
        await real.letGo();

        expect(await another(), 'ours');
        expect(await real.take(), FolderHold.inUse);
        expect(look(), before);
        // A copy that was killed holds nothing any more.
        copies.last.kill(ProcessSignal.sigkill);
        await copies.last.exitCode;
        expect(await real.take(), FolderHold.ours);
      });

      test('two in one process both get it, and share its end', () async {
        final beside = EngineFolder(const RealDisk(), path);
        expect(await real.take(), FolderHold.ours);
        expect(await beside.take(), FolderHold.ours);
        await beside.letGo();
        // What the port says about it: the system counts by process, so the
        // first one's lock went with the second one's.
        expect(await another(), 'ours');
      }, testOn: '!windows');
    });
  });
}
