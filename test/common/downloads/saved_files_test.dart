// Plan 5A (Task 5A-3; 5A-R4 and 5A-R13): the look at the disk, over real
// folders. The one thing a real folder can't be made to do here is hang, so a
// test that needs one gives the look its own way to ask the system.
import 'dart:io';
import 'dart:isolate';

import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderContainer;
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sky_data/sky_data.dart'
    show DownloadFile, DownloadRoot, PrefKeys;
import 'package:skystream/common/data/data_providers.dart'
    show preferencesProvider;
import 'package:skystream/common/downloads/saved_files.dart';

import '../../app/support/test_preferences.dart';

const _there = TypeMatcher<FileThere>();
const _gone = FileGone();
const _outOfReach = FileOutOfReach();

/// What the temporary folder of a test is called, so that what runs on another
/// isolate finds it in a path.
const _prefix = 'saved_files_test_';

String _rootOf(String path) {
  final parts = p.split(path);
  final at = parts.indexWhere((part) => part.startsWith(_prefix));
  return p.joinAll(parts.take(at + 1));
}

/// Asks the system, and writes down which isolate asked about which file.
FileStat _noted(String path) {
  File(p.join(_rootOf(path), 'asked')).writeAsStringSync(
    '${Isolate.current.hashCode} ${p.basename(path)}\n',
    mode: FileMode.append,
  );
  return FileStat.statSync(path);
}

/// Asks the system, and takes ten milliseconds for it.
FileStat _slow(String path) {
  sleep(const Duration(milliseconds: 10));
  return FileStat.statSync(path);
}

/// [_noted], but in a folder called `hangs` it holds its thread, as a drive
/// that is gone does, until the test makes the file `let go`.
FileStat _hangs(String path) {
  final found = _noted(path);
  if (!p.split(path).contains('hangs')) return found;
  final letGo = File(p.join(_rootOf(path), 'let go'));
  final held = Stopwatch()..start();
  while (!letGo.existsSync() && held.elapsed < const Duration(minutes: 1)) {
    sleep(const Duration(milliseconds: 5));
  }
  return FileStat.statSync(path);
}

/// Lists the folder at [path] as the app does, and writes that down.
Future<bool> _listed(String path) {
  File(p.join(_rootOf(path), 'listed'))
      .writeAsStringSync('$path\n', mode: FileMode.append);
  return folderCanTell(path);
}

void main() {
  late Directory root;

  setUp(() => root = Directory.systemTemp.createTempSync(_prefix));
  tearDown(() => root.deleteSync(recursive: true));

  /// Makes a file of [bytes] at [parts] below the test's folder.
  DownloadFile put(List<String> parts, {int bytes = 3}) {
    final file = File(p.joinAll([root.path, ...parts]));
    file.parent.createSync(recursive: true);
    file.writeAsBytesSync(List.filled(bytes, 0));
    return DownloadFile(file.path);
  }

  DownloadFile at(List<String> parts) =>
      DownloadFile(p.joinAll([root.path, ...parts]));

  SavedFiles lookers({
    FileStat Function(String path) stat = FileStat.statSync,
    Duration limit = const Duration(seconds: 3),
    String? documents,
  }) => SavedFiles(
    folders: () async => DownloadFolders(documents: documents),
    limit: limit,
    stat: stat,
  );

  Future<FileLook?> look(DownloadFile file) async =>
      (await lookers().look([file]))[file];

  /// The isolates that asked, each once, in the order they came.
  List<String> askers() => {
    for (final line in File(p.join(root.path, 'asked')).readAsLinesSync())
      line.split(' ').first,
  }.toList();

  group('the folder that holds Skystream', () {
    final posix = p.posix;
    final windows = p.windows;
    for (final (path, context, folder) in [
      ('/dl/Skystream/A/A.mp4', posix, '/dl'),
      ('/dl/Skystream/A/Season 2/S2-E1 B.mkv', posix, '/dl'),
      // A title whose name has nothing left has no folder of its own.
      ('/dl/Skystream/S1-E1 .mp4', posix, '/dl'),
      // The last one: the person chose a folder of that name, or one in it.
      ('/dl/Skystream/more/Skystream/A/A.mp4', posix, '/dl/Skystream/more'),
      // As a card or a person spells it.
      ('/dl/SkyStream/A/A.mp4', posix, '/dl'),
      // A whole name, and not the film's own.
      ('/dl/My Skystream/A/A.mp4', posix, '/dl/My Skystream'),
      ('/dl/A/Skystream', posix, '/dl'),
      ('/Skystream/A/A.mp4', posix, '/'),
      (r'E:\Skystream\A\A.mp4', windows, r'E:\'),
      (r'\\nas\media\Skystream\A\A.mp4', windows, r'\\nas\media'),
      // Without one, the parent of the film's own folder.
      ('/films/A/A.mp4', posix, '/films'),
      ('/A.mp4', posix, '/'),
    ]) {
      test('$path: $folder', () {
        expect(folderAboveSkystream(path, context: context), folder);
      });
    }
  });

  group('one file', () {
    test('there, with its path, its length and its time', () async {
      final file = put(['Skystream', 'A', 'A.mp4'], bytes: 1234);
      final time = DateTime(2024, 3, 9, 20, 15);
      File(file.path).setLastModifiedSync(time);

      expect(
        await look(file),
        FileThere(
          path: file.path,
          bytes: 1234,
          changedAtMs: time.millisecondsSinceEpoch,
        ),
      );
    });

    test('gone, when its folder is there', () async {
      put(['Skystream', 'A', 'A other.mp4']);
      expect(await look(at(['Skystream', 'A', 'A.mp4'])), _gone);
    });

    test("gone, when the title's whole folder is", () async {
      put(['Skystream', 'B', 'B.mp4']);
      expect(await look(at(['Skystream', 'A', 'A.mp4'])), _gone);
      expect(
        await look(at(['Skystream', 'A', 'Season 2', 'S2-E1 B.mp4'])),
        _gone,
      );
    });

    test('gone, when all of Skystream is, and other things are left', () async {
      put(['notes.txt']);
      expect(await look(at(['Skystream', 'A', 'A.mp4'])), _gone);
    });

    test('out of reach, when the folder above Skystream is empty: a drive that '
        'is mounted there may be out', () async {
      expect(await look(at(['Skystream', 'A', 'A.mp4'])), _outOfReach);
      expect(
        await lookAtSavedFile(at(['Skystream', 'A', 'A.mp4']).path),
        _outOfReach,
      );
    });

    test('out of reach, when whoever asks need not know which: then no '
        'folder is listed', () async {
      put(['dl', 'other.txt']);
      final (gone, there) = (
        at(['dl', 'Skystream', 'A', 'A.mp4']),
        put(['dl', 'Skystream', 'B', 'B.mp4']),
      );
      final files = SavedFiles(
        folders: () async => const DownloadFolders(),
        canTell: _listed,
      );
      final listed = File(p.join(root.path, 'listed'));

      expect(await files.look([gone, there], saysGone: false), {
        gone: _outOfReach,
        there: _there,
      });
      expect(listed.existsSync(), isFalse);
      expect(await files.look([gone, there]), {gone: _gone, there: _there});
      expect(listed.readAsLinesSync(), [p.join(root.path, 'dl')]);
    });

    test('gone, when it is empty', () async {
      expect(await look(put(['Skystream', 'A', 'A.mp4'], bytes: 0)), _gone);
    });

    test('gone, when a folder has its name', () async {
      Directory(at(['Skystream', 'A', 'A.mp4']).path)
          .createSync(recursive: true);
      expect(await look(at(['Skystream', 'A', 'A.mp4'])), _gone);
    });

    test('gone, when no file can have its name', () async {
      put(['Skystream', 'A', 'A.mp4']);
      expect(
        await look(at(['Skystream', 'A', '${'n' * 300}.mp4'])),
        _gone,
        reason: 'the name is too long for the system',
      );
      expect(
        await look(at(['Skystream', 'A', 'A.mp4', 'B.mp4'])),
        _gone,
        reason: 'what should be its folder is a file',
      );
    });

    test('out of reach, when the folder above Skystream is not there, as '
        'when the card is out', () async {
      expect(await look(at(['card', 'Skystream', 'A', 'A.mp4'])), _outOfReach);
    });

    test("without a Skystream, its own folder's parent says it", () async {
      put(['films', 'B', 'B.mp4']);
      expect(await look(at(['films', 'A', 'A.mp4'])), _gone);
      expect(await look(at(['card', 'A', 'A.mp4'])), _outOfReach);
    });

    test('out of reach, when the app may not read the folder above '
        "Skystream, or the title's own", () async {
      /// Looks while [folder] has no rights, or null when that stops nobody.
      Future<FileLook?> lookWithout(List<String> folder) async {
        final path = p.joinAll([root.path, ...folder]);
        Process.runSync('chmod', ['000', path]);
        addTearDown(() => Process.runSync('chmod', ['755', path]));
        try {
          Directory(path).listSync();
          return null;
        } on FileSystemException {
          return await look(at(['dl', 'Skystream', 'A', 'A.mp4']));
        } finally {
          Process.runSync('chmod', ['755', path]);
        }
      }

      put(['dl', 'Skystream', 'A', 'A.mp4']);
      final above = await lookWithout(['dl']);
      if (above == null) return markTestSkipped('this user may read all');
      expect(above, _outOfReach);
      expect(await lookWithout(['dl', 'Skystream', 'A']), _outOfReach);
    }, skip: Platform.isWindows ? 'no chmod there' : null);
  });

  group('many files', () {
    test('of one folder go a hundred at a time, off the isolate that '
        'asks', () async {
      final files = [
        for (var i = 1; i <= 500; i++)
          if (i.isEven)
            put(['Skystream', 'Show ${i % 40}', 'S1-E$i.mp4'], bytes: i)
          else
            at(['Skystream', 'Show ${i % 40}', 'S1-E$i.mp4']),
      ];

      final looks = await lookers(stat: _noted).look(files);

      expect(looks.keys, files);
      for (final (i, file) in files.indexed) {
        expect(
          looks[file],
          (i + 1).isEven
              ? _there.having((it) => it.bytes, 'bytes', i + 1)
              : _gone,
          reason: file.path,
        );
      }
      expect(askers().toSet(), isNot(contains('${Isolate.current.hashCode}')));
      expect(askers(), hasLength(5));
    });

    test('of a slow disk are waited for as long as it goes on answering, and a '
        'look at one other file comes in between', () async {
      final files = [
        for (var i = 1; i <= 160; i++)
          put(['slow', 'Skystream', 'Show', 'S1-E$i.mp4']),
      ];
      final film = put(['slow', 'Skystream', 'B', 'B.mp4']);
      // Ten milliseconds for each: far longer than the limit for all of them.
      final slow = lookers(
        stat: _slow,
        limit: const Duration(milliseconds: 500),
      );
      final order = <String>[];
      final list = slow.look(files).whenComplete(() => order.add('list'));
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(await slow.look([film], within: const Duration(seconds: 5)), {
        film: _there,
      });
      order.add('film');
      expect(await list, {for (final file in files) file: _there});
      expect(order, ['film', 'list']);
    });

    test('one that is asked for twice is looked at once', () async {
      final file = put(['Skystream', 'A', 'A.mp4']);
      final looks = await lookers(stat: _noted)
          .look([file, DownloadFile(file.path)]);
      expect(looks, {file: _there});
      expect(File(p.join(root.path, 'asked')).readAsLinesSync(), hasLength(1));
    });

    test('none is no work', () async {
      final files = SavedFiles(
        folders: () => throw StateError('nobody needs the folders'),
      );
      expect(await files.look(const []), isEmpty);
    });
  });

  group('a folder that never answers', () {
    const limit = Duration(seconds: 2);

    /// Lets the look go on, and waits until its isolate has ended.
    Future<void> letGo(SavedFiles files, DownloadFile there) async {
      File(p.join(root.path, 'let go')).createSync();
      while ((await files.look([there]))[there] is! FileThere) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
    }

    test('is out of reach after the limit, and holds up no other', () async {
      final hanging = put(['hangs', 'Skystream', 'A', 'A.mp4']);
      final other = put(['Skystream', 'B', 'B.mp4']);
      final missing = at(['Skystream', 'C', 'C.mp4']);
      final files = lookers(stat: _hangs, limit: limit);

      expect(await files.look([hanging, other, missing]), {
        hanging: _outOfReach,
        other: _there,
        missing: _gone,
      });
      await letGo(files, hanging);
    });

    test('is given up sooner when who asks says so', () async {
      final film = put(['hangs', 'Skystream', 'A', 'A.mp4']);
      final files = lookers(stat: _hangs, limit: const Duration(minutes: 1));
      final clock = Stopwatch()..start();
      expect(
        await files.look([film], within: const Duration(milliseconds: 100)),
        {film: _outOfReach},
      );
      expect(clock.elapsed, lessThan(const Duration(seconds: 20)));
      await letGo(files, film);
    });

    test('counts what it answered before', () async {
      final first = put(['late', 'Skystream', 'A', 'A.mp4']);
      final second = put(['late', 'Skystream', 'hangs', 'B.mp4']);
      final files = lookers(stat: _hangs, limit: limit);

      expect(await files.look([first, second]), {
        first: _there,
        second: _outOfReach,
      });
      await letGo(files, second);
    });

    test(
      'is not asked again while it hangs, and is once it has ended',
      () async {
        final film = put(['hangs', 'Skystream', 'A', 'A.mp4']);
        final other = put(['hangs', 'Skystream', 'B', 'B.mp4']);
        final files = lookers(stat: _hangs, limit: limit);
        expect(await files.look([film]), {film: _outOfReach});

        final clock = Stopwatch()..start();
        expect(await files.look([other, film]), {
          other: _outOfReach,
          film: _outOfReach,
        });
        expect(clock.elapsed, lessThan(limit), reason: 'it is known to hang');
        expect(askers(), hasLength(1));

        await letGo(files, film);
        expect(await files.look([other]), {other: _there});
      },
    );

    test('makes a second look wait no longer than itself, and then asks '
        'nothing for it', () async {
      final film = put(['hangs', 'Skystream', 'A', 'A.mp4']);
      final late = put(['hangs', 'Skystream', 'B', 'B.mp4']);
      final files = lookers(stat: _hangs, limit: limit);
      final clock = Stopwatch()..start();
      expect(
        await Future.wait([
          files.look([film]),
          files.look([late]),
        ]),
        [
          {film: _outOfReach},
          {late: _outOfReach},
        ],
      );
      expect(clock.elapsed, lessThan(limit * 1.5));
      await letGo(files, film);
      expect(
        File(p.join(root.path, 'asked')).readAsStringSync(),
        isNot(contains('B.mp4')),
        reason: 'nobody waits for it any more',
      );
    });

    test('ends by itself: what it was still to look at is left', () async {
      final film = put(['hangs', 'Skystream', 'A', 'A.mp4']);
      final rest = [
        for (var i = 0; i < 5; i++) put(['hangs', 'Skystream', 'B$i', 'B.mp4']),
      ];
      final files = lookers(stat: _hangs, limit: limit);
      await files.look([film, ...rest]);
      await letGo(files, film);

      expect(
        File(p.join(root.path, 'asked'))
            .readAsLinesSync()
            .where((line) => line.startsWith('${askers().first} ')),
        hasLength(1),
        reason: 'nobody waits for the others any more',
      );
    });
  });

  test('two looks at one folder take turns, and each gets its own', () async {
    final first = [
      for (var i = 0; i < 200; i++) put(['Skystream', 'A', 'S1-E$i.mp4']),
    ];
    final film = put(['Skystream', 'B', 'B.mp4'], bytes: 9);
    final files = lookers(stat: _noted);

    final both = await Future.wait([
      files.look(first),
      files.look([film]),
    ]);

    expect(both.first, {for (final file in first) file: _there});
    expect(both.last, {film: _there.having((it) => it.bytes, 'bytes', 9)});
    expect(askers(), hasLength(3));
    final asked = File(p.join(root.path, 'asked')).readAsLinesSync();
    expect(asked, hasLength(201));
    // Whoever came first, the film isn't asked for amid another's hundred.
    final place = asked.indexWhere((line) => line.endsWith(' B.mp4'));
    expect(place % 100, 0, reason: 'never two at a time, but at $place');
  });

  group('a path below the documents folder', () {
    const inside = DownloadFile(
      'Skystream/A/A.mp4',
      root: DownloadRoot.documents,
    );

    test('starts there', () async {
      put(['app', 'Documents', 'Skystream', 'A', 'A.mp4']);
      final documents = p.join(root.path, 'app', 'Documents');
      final looks = await lookers(documents: documents).look([inside]);
      expect(looks, {
        inside: _there.having(
          (it) => it.path,
          'path',
          p.join(documents, 'Skystream', 'A', 'A.mp4'),
        ),
      });
    });

    test('is out of reach on a device without one', () async {
      expect(const DownloadFolders().pathOf(inside), isNull);
      expect(await lookers().look([inside]), {inside: _outOfReach});
    });
  });

  group('the folders of a device', () {
    Future<Directory?> downloads() async => Directory('/home/a/Downloads');
    Future<Directory?> documents() async => Directory('/home/a/Documents');
    Future<Directory?> none() async => null;
    Future<Directory?> refused() => throw UnsupportedError('no such folder');

    test(
      "are v2's: the chosen one, then the usual one of its system",
      () async {
        for (final (os, usual, own) in [
          ('android', '/storage/emulated/0/Download', null),
          ('ios', '/home/a/Documents', '/home/a/Documents'),
          ('macos', '/home/a/Downloads', null),
          ('windows', '/home/a/Downloads', null),
          ('linux', '/home/a/Downloads', null),
        ]) {
          final folders = await downloadFoldersOn(
            os,
            chosen: ' /card ',
            downloads: downloads,
            documents: documents,
          );
          expect(folders.ofV2, ['/card', usual], reason: os);
          expect(folders.documents, own, reason: os);
        }
      },
    );

    test('on an iPhone move with the app: a folder of its own that v2 was set '
        'to is the same one in the container of today', () async {
      const data = '/private/var/mobile/Containers/Data/Application';
      const today = '/var/mobile/Containers/Data/Application/B2/Documents';
      for (final (chosen, now, isLost) in [
        ('$data/A1/Documents/Films', '$today/Films', false),
        ('$data/A1/Documents', today, false),
        ('$data/B2/Documents/Films/', '$today/Films', false),
        // Nothing gets in there, but v2's films are looked for as before.
        ('/storage/emulated/0/Films', '/storage/emulated/0/Films', true),
        (null, null, false),
        ('  ', null, false),
      ]) {
        final folders = await downloadFoldersOn(
          'ios',
          chosen: chosen,
          documents: () async => Directory(today),
        );
        expect(folders.chosen, now, reason: '"$chosen"');
        expect(folders.hasLostChosen, isLost, reason: '"$chosen"');
        expect(folders.usual, today);
        expect(folders.ofV2, {?now, today});
      }
    });

    test('elsewhere are lost to nobody: a card comes back', () async {
      for (final os in ['android', 'macos', 'windows', 'linux']) {
        final folders = await downloadFoldersOn(
          os,
          chosen: '/card',
          downloads: downloads,
          documents: documents,
        );
        expect(folders.hasLostChosen, isFalse, reason: os);
      }
    });

    test('are one when nobody chose another', () async {
      for (final chosen in [null, '', '  ', '/home/a/Downloads']) {
        final folders = await downloadFoldersOn(
          'linux',
          chosen: chosen,
          downloads: downloads,
          documents: documents,
        );
        expect(folders.ofV2, ['/home/a/Downloads'], reason: '"$chosen"');
      }
    });

    test('go on without one that the system does not give', () async {
      for (final missing in [none, refused]) {
        final folders = await downloadFoldersOn(
          'windows',
          downloads: missing,
          documents: documents,
        );
        expect(folders.usual, '/home/a/Documents');
      }
      final phone = await downloadFoldersOn('ios', documents: refused);
      expect((phone.usual, phone.documents), (null, null));
      expect(phone.ofV2, isEmpty);
    });

    test('are asked for at each look: the person can choose another', () async {
      final prefs = await testPreferences({'download_directory': '/card'});
      final container = ProviderContainer(
        overrides: [preferencesProvider.overrideWithValue(prefs)],
      );
      addTearDown(container.dispose);
      final files = container.read(savedFilesProvider);
      expect((await files.folders()).chosen, '/card');
      await prefs.set(PrefKeys.downloadDirectory, '/drive');
      expect((await files.folders()).chosen, '/drive');
      await prefs.set(PrefKeys.downloadDirectory, null);
      expect((await files.folders()).chosen, isNull);
    });
  });

  test('what a look found is equal by value, and says what it is', () {
    FileThere there({String path = '/a', int bytes = 1, int at = 2}) =>
        FileThere(path: path, bytes: bytes, changedAtMs: at);
    expect(there(), there());
    expect(there().hashCode, there().hashCode);
    expect(there(), isNot(there(path: '/b')));
    expect(there(), isNot(there(bytes: 9)));
    expect(there(), isNot(there(at: 9)));
    expect('${there()}', 'FileThere(/a, 1 bytes)');
    expect(_gone, isNot(_outOfReach));
    expect('$_gone $_outOfReach', 'FileGone FileOutOfReach');
  });
}
