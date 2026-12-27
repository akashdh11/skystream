import 'package:path/path.dart' as p;
import 'package:sky_downloads/sky_downloads.dart';
import 'package:sky_downloads/testing.dart';
import 'package:test/test.dart';

import '../support/disk_contract.dart';
import '../support/examples.dart';

/// What a test's file holds.
const _some = [1, 2, 3];

/// The film of `v3-a` under its name.
const _film = '$films/A title/A title.mp4';

void main() {
  late LossyDisk disk;
  late EngineFolder folder;

  setUp(() async {
    disk = LossyDisk(folders: ['/app', films]);
    folder = EngineFolder(disk, engine);
    await folder.take();
  });

  Future<void> put(String path, [List<int> bytes = _some]) async {
    final below = p.isWithin(films, path) ? films : '/app';
    if (p.dirname(path) != below) {
      await disk.makeFolder(p.dirname(path), below: below);
    }
    final file = await disk.open(path, create: true);
    await file.write(0, bytesOf(bytes));
    await file.close();
  }

  group('a download that is removed', () {
    test('takes its part, its claimed name and its link along', () async {
      final recipe = recipeOf('v3-a');
      const claimed = '$films/A title/A title.mp4';
      await folder.writeRecipe(recipe);
      await put(recipe.part);
      await put(claimed, const []);
      await put(
        journalPath('v3-a'),
        const Journal().sized(3).named(claimed).toBytes(),
      );
      await put(recipeOf('v3-b').part);
      await Part.remove(folder, 'v3-a');
      expect(disk.paths, ['/app/engine/engine.lock', recipeOf('v3-b').part]);
      // It is fine when nothing is left.
      await Part.remove(folder, 'v3-a');
    });

    /// The notes of a film of three bytes that goes to [_film], which [change]
    /// says how far it is.
    Future<void> noted([Journal Function(Journal journal)? change]) async {
      final journal = const Journal()
          .having(ByteRanges.none.add(0, 3))
          .sized(3)
          .named(_film);
      await folder.writeRecipe(recipeOf('v3-a'));
      await put(
        journalPath('v3-a'),
        (change?.call(journal) ?? journal).toBytes(),
      );
    }

    for (final (what, isDone) in [
      ('is done', true),
      (
        'was killed between its new name and the last word of its journal',
        false,
      ),
    ]) {
      test('and $what leaves its film, says where it is, and is only forgotten '
          'when somebody says so', () async {
        await noted(isDone ? (journal) => journal.done() : null);
        await put(_film);
        for (var times = 0; times < 2; times++) {
          final film = await Part.remove(folder, 'v3-a');
          expect(film?.path == _film && film?.size == 3, isTrue);
          expect(disk.contentOf(_film), _some);
          final journal = (await folder.known('v3-a')).journal;
          expect(
            journal is FileFound<Journal> &&
                journal.value.phase == JournalPhase.done,
            isTrue,
          );
        }
        await folder.forget('v3-a');
        expect(await folder.all(), isEmpty);
        expect(await Part.remove(folder, 'v3-a'), isNull);
      });
    }

    for (final (at, theirs, hasPart) in [
      ('while its own part is still there', _some, true),
      ('when its own film is gone', const [1, 2], false),
    ]) {
      test("never takes another one's film for its own, $at", () async {
        for (final isDone in [false, true]) {
          await noted(isDone ? (journal) => journal.done() : null);
          await put(_film, theirs);
          if (hasPart) await put(recipeOf('v3-a').part);
          expect(await Part.remove(folder, 'v3-a'), isNull);
          expect(await folder.all(), isEmpty);
          expect(disk.paths, ['/app/engine/engine.lock', _film]);
          expect(disk.contentOf(_film), theirs);
        }
      });
    }

    test('and is cut off behind its part takes nothing for its own that comes '
        'to its place later', () async {
      await noted();
      await put(recipeOf('v3-a').part);
      disk.onStep = (step, path) async {
        if (step == DiskStep.delete && path.startsWith('/app/engine/v3-a')) {
          throw const DiskException(DiskTrouble.other);
        }
      };
      await expectLater(
        Part.remove(folder, 'v3-a'),
        throwsA(isA<DiskException>()),
      );
      disk.onStep = null;
      expect(disk.contentOf(recipeOf('v3-a').part), isNull);
      await put(_film);
      expect(await Part.remove(folder, 'v3-a'), isNull);
      expect(disk.contentOf(_film), _some);
    });

    test(
      'while its drive is out leaves its folder behind, by which its part is '
      'found once the drive is back',
      () async {
        final recipe = recipeOf('v3-a');
        await folder.writeRecipe(recipe);
        await put(recipe.part);
        final part = await disk.open(recipe.part, create: false);
        await part.sync();
        await part.close();
        disk.takeAway(films);
        expect(await Part.remove(folder, 'v3-a'), isNull);
        expect(await folder.all(), isEmpty);
        expect(await folder.away(), {'v3-a': films});
        Future<bool> sweep() => sweepParts(
          disk,
          folder: films,
          installation: recipe.place.installation,
          ids: const {},
          isOurs: false,
        );
        expect(await sweep(), isFalse);

        disk
          ..bringBack(films)
          ..refuseNext(
            DiskStep.delete,
            DiskTrouble.heldUp,
            ending: 'v3-a.part',
          );
        expect(await sweep(), isFalse);
        expect(disk.contentOf(recipe.part), isNotNull);
        expect(await sweep(), isTrue);
        expect(disk.contentOf(recipe.part), isNull);
        await folder.forgetAway('v3-a');
        expect(await folder.away(), isEmpty);
        expect(disk.paths, ['/app/engine/engine.lock']);
      },
    );

    test('and whose drive is there leaves nothing behind', () async {
      await folder.writeRecipe(recipeOf('v3-a'));
      await Part.remove(folder, 'v3-a');
      expect(await folder.away(), isEmpty);
    });

    test('whose film may lie on a drive that is away stays known', () async {
      await noted((journal) => journal.done());
      await put(_film);
      disk.takeAway(films);
      await expectLater(
        Part.remove(folder, 'v3-a'),
        throwsA(
          isA<DiskException>().having(
            (it) => it.trouble,
            'trouble',
            DiskTrouble.gone,
          ),
        ),
      );
      expect(await folder.all(), hasLength(1));
    });

    test('is forgotten also when its drive is away', () async {
      await folder.writeRecipe(recipeOf('v3-a'));
      await put(recipeOf('v3-a').part);
      disk.takeAway(films);
      await Part.remove(folder, 'v3-a');
      expect(await folder.all(), isEmpty);
    });
  });

  group('the parts that nobody wants', () {
    const earlier = 'com.example.app-ba9876543210';
    const preview = 'com.example.app.preview-0123456789ab';
    const other = 'org.other-0123456789ab';
    String part(String installation, String id) =>
        partPath((folder: films, installation: installation, id: id));

    final own = part(installation, 'v3-a');
    final orphan = part(installation, 'v3-gone');
    final old = part(earlier, 'v3-a');
    final others = [
      part(preview, 'v3-a'),
      part(other, 'v3-a'),
      '$films/.parts/$installation/notes.txt',
      '$films/A title/A title.mp4',
    ];

    setUp(() async {
      for (final path in [own, orphan, old, ...others]) {
        await put(path);
      }
    });

    Future<void> sweep({
      required bool isOurs,
      Set<String>? ids = const {'v3-a'},
    }) => sweepParts(
      disk,
      folder: films,
      installation: installation,
      ids: ids,
      isOurs: isOurs,
    );

    List<String> left() => [
      for (final path in disk.paths)
        if (p.isWithin(films, path)) path,
    ];

    test(
      'go, with those of an earlier installation in our own folder',
      () async {
        await sweep(isOurs: true);
        expect(left(), unorderedEquals([own, ...others]));
        expect(await disk.hasFolder(p.dirname(old)), isFalse);
      },
    );

    test('in a chosen folder are only those of this installation', () async {
      await sweep(isOurs: false);
      expect(left(), unorderedEquals([own, old, ...others]));
    });

    test('are not known when the rows could not be read', () async {
      await sweep(isOurs: true, ids: null);
      expect(left(), unorderedEquals([own, orphan, old, ...others]));
    });

    test('are none outside, where a link leads', () async {
      disk.leadOut('$films/.parts');
      await sweep(isOurs: true);
      expect(left(), unorderedEquals([own, orphan, old, ...others]));
    });

    test('one that can not be deleted keeps none of the others', () async {
      disk.refuseNext(DiskStep.delete, DiskTrouble.heldUp, ending: 'gone.part');
      await sweep(isOurs: true);
      expect(left(), unorderedEquals([own, orphan, ...others]));
    });

    test('a folder without parts, or a drive that is away, is fine', () async {
      disk.takeAway(films);
      await sweep(isOurs: true);
      disk = LossyDisk(folders: [films]);
      await sweep(isOurs: true);
    });
  });

  group('the hidden folder of the parts', () {
    const parts = '$films/.parts';
    final own = recipeOf('v3-a').part;

    Future<void> drop() =>
        dropPartsFolder(disk, folder: films, installation: installation);

    /// What is left of it: that of all, and our own in it.
    Future<(bool, bool)> left() async =>
        (await disk.hasFolder(parts), await disk.hasFolder(p.dirname(own)));

    setUp(() async {
      await put(own);
      await disk.delete(own);
    });

    test('goes when it is empty, and the folder of the films stays', () async {
      await put(_film);
      await drop();
      expect(await left(), (false, false));
      expect(disk.contentOf(_film), _some);
      // It is fine when there is none.
      await drop();
      disk.takeAway(films);
      await drop();
    });

    test('stays with whatever is in it', () async {
      for (final path in [own, '${p.dirname(own)}/notes.txt']) {
        await put(path);
        await drop();
        expect(disk.contentOf(path), _some);
        await disk.delete(path);
      }
    });

    test("only our own goes while another installation's is there", () async {
      const other = 'org.other-0123456789ab';
      final theirs = partPath((folder: films, installation: other, id: 'v3-a'));
      await put(theirs);
      await drop();
      expect(await left(), (true, false));
      expect(disk.contentOf(theirs), _some);
    });

    test('is let be where it is a link that leads elsewhere', () async {
      disk.leadOut(parts);
      await drop();
      expect(await left(), (true, true));
    });

    test('is made again for a download that begins at the same '
        'moment', () async {
      final recipe = recipeOf('v3-a');
      await folder.writeRecipe(recipe);
      var drops = 0, atMost = 1;
      // Its folder was just made, and its file isn't there yet.
      disk.onStep = (step, path) async {
        if (step == DiskStep.make && path == own && drops < atMost) {
          drops++;
          await drop();
          throw const DiskException(DiskTrouble.missing);
        }
      };
      final part = await PartRecord.open(
        disk,
        recipe,
        journalPath: journalPath('v3-a'),
      );
      expect(part, isA<PartReady>());
      expect(drops, 1);
      expect(await disk.length(own), 0);

      // But not for ever.
      (drops, atMost) = (0, 9);
      await disk.delete(own);
      await expectLater(
        PartRecord.open(disk, recipe, journalPath: journalPath('v3-a')),
        throwsA(
          isA<DiskException>().having(
            (it) => it.trouble,
            'trouble',
            DiskTrouble.missing,
          ),
        ),
      );
      expect(drops, 2);
    });
  });
}
