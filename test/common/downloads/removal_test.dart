// Plan 5A (Task 5A-4; 5A-R2 and R12): removing downloads with their files, over
// real files and a real database. What may be deleted of a disk is in
// file_remover_test.dart.
import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sky_core/sky_core.dart' show DownloadPhase, MultimediaItem;
import 'package:sky_data/sky_data.dart'
    show
        DownloadFile,
        DownloadLink,
        DownloadNamesake,
        DownloadRecord,
        DownloadRecordStore,
        DownloadRemoval,
        DownloadRoot,
        DownloadSideFile;
import 'package:skystream/common/downloads/file_remover.dart';
import 'package:skystream/common/downloads/removal.dart';
import 'package:skystream/common/downloads/saved_files.dart';
import 'package:skystream/common/downloads/v2_tasks.dart';

import 'support/saved_device.dart';

/// Keeps count of its writes, and lets a test do something at a file.
class _Store extends DownloadRecordStore {
  _Store(super.db);

  final writes = <String>[];

  /// Runs before the store says who else has a file.
  Future<void> Function(DownloadFile file)? beforeFile;

  /// Runs before the store says what is being removed.
  Future<void> Function()? beforeRemoving;

  @override
  Future<void> markRemoving(Iterable<String> taskIds) {
    writes.add('mark ${taskIds.length}');
    return super.markRemoving(taskIds);
  }

  @override
  Future<void> unmark(Iterable<String> taskIds) {
    writes.add('unmark ${taskIds.length}');
    return super.unmark(taskIds);
  }

  @override
  Future<void> removeAll(
    Iterable<String> taskIds, {
    bool onlyMarked = false,
    bool filesStay = false,
  }) {
    writes.add('remove ${taskIds.length}');
    return super.removeAll(
      taskIds,
      onlyMarked: onlyMarked,
      filesStay: filesStay,
    );
  }

  @override
  Future<List<DownloadRemoval>> removing() async {
    await beforeRemoving?.call();
    return super.removing();
  }

  @override
  Future<List<DownloadNamesake>> othersWith(
    DownloadFile file, {
    Iterable<String> except = const [],
  }) async {
    await beforeFile?.call(file);
    return super.othersWith(file, except: except);
  }
}

/// Keeps what it is asked for beyond the path of a file.
class _Remover extends FileRemover {
  static final unlessSameAs = <String, List<String>>{};

  @override
  Future<FileRemoval> remove(
    String path, {
    int? writtenSinceMs,
    int? writtenUntilMs,
    int? unlessBytes,
    List<String> unlessSameAs = const [],
  }) {
    _Remover.unlessSameAs[path] = unlessSameAs;
    return super.remove(
      path,
      writtenSinceMs: writtenSinceMs,
      writtenUntilMs: writtenUntilMs,
      unlessBytes: unlessBytes,
      unlessSameAs: unlessSameAs,
    );
  }
}

void main() {
  /// When every download here was begun.
  final begun = DateTime(2026, 12, 1);

  late SavedDevice device;
  late _Store store;
  late bool importIsDone;

  /// The tasks that v2's downloader was asked to end, in order, and one that it
  /// has an error for.
  late List<String> ended;
  String? endless;
  late SavedRemoval removal;

  /// The app after another start, over the same device.
  SavedRemoval started({
    DownloadFolders? folders,
    FileRemover Function() remover = FileRemover.new,
  }) => SavedRemoval(
    store: store,
    folders: () async => folders ?? await device.files.folders(),
    v2Tasks: V2Tasks(
      importIsDone: () => importIsDone,
      support: () => device.root,
      end: (id) async {
        ended.add(id);
        if (id == endless) throw StateError('made up');
        // As it answers for one that only waited.
        return false;
      },
    ),
    remover: remover,
  );

  setUp(() {
    device = SavedDevice();
    store = _Store(device.db);
    importIsDone = true;
    ended = [];
    endless = null;
    removal = started();
  });

  bool isThere(DownloadFile file) => File(file.path).existsSync();

  /// Saves the download [taskId], a finished one unless [phase] says otherwise,
  /// which was done when its file was written. One [ofV2] still has its task, and
  /// at its place the import has found a film of [foreignUntil], as large as
  /// [foreignBytes].
  Future<DownloadRecord> save(
    String taskId, {
    DownloadFile? file,
    DownloadPhase? phase = DownloadPhase.done,
    List<DownloadFile> subtitles = const [],
    bool ofV2 = false,
    DateTime? foreignUntil,
    int? foreignBytes,
  }) async {
    final record = DownloadRecord.of(
      taskId: taskId,
      item: MultimediaItem(
        title: taskId,
        url: 'https://films.example/$taskId',
        posterUrl: '',
      ),
      createdAtMs: begun.millisecondsSinceEpoch,
      finishedAtMs: phase == DownloadPhase.done && file != null && isThere(file)
          ? File(file.path).lastModifiedSync().millisecondsSinceEpoch
          : null,
      phase: phase,
      file: file,
      sideFiles: [
        for (final file in subtitles)
          DownloadSideFile(file: file, label: 'English'),
      ],
      link: ofV2
          ? DownloadLink({
              'v2': {
                'task': {'taskId': taskId},
                'other': ?foreignUntil?.millisecondsSinceEpoch,
                'otherSize': ?foreignBytes,
              },
            })
          : null,
    );
    await store.save(record);
    return record;
  }

  /// The ids that Library lists.
  Future<List<String>> listed() async =>
      [for (final row in await store.watchList().first) row.taskId]..sort();

  test('the film goes with its subtitles, its folder and its row', () async {
    final film = device.put('Skystream/A/A.mp4');
    final subtitles = [
      device.put('Skystream/A/A.en.srt'),
      device.at('Skystream/A/gone.srt'),
      device.at('Skystream/A/cut off.srt'),
    ];
    device.put('Skystream/A/cut off.srt.part');
    final other = device.put('Skystream/B/B.mp4');
    await save('a', file: film, subtitles: subtitles);
    await save('b', file: other);

    expect(await removal.remove(['a']), _removed({'a'}));
    expect(await listed(), ['b']);
    expect(await store.removing(), isEmpty);
    expect(Directory(p.dirname(film.path)).existsSync(), isFalse);
    expect(isThere(other), isTrue);
    expect(ended, isEmpty);
  });

  test('one without a file, and one whose file was deleted by hand, just '
      'go', () async {
    device.put('Skystream/kept.txt');
    await save('nowhere');
    await save('deleted', file: device.at('Skystream/A/A.mp4'));
    expect(
      await removal.remove(['nowhere', 'deleted']),
      _removed({'nowhere', 'deleted'}),
    );
    expect(await listed(), isEmpty);
  });

  test('rows are hidden at once, and 500 take three writes', () async {
    final ids = [for (var i = 0; i < 500; i++) '$i'];
    for (final id in ids) {
      await save(id, file: device.put('Skystream/$id/$id.mp4'));
    }
    await save('stays', file: device.put('Skystream/stays/stays.mp4'));
    // A card that is out keeps its file.
    await save('card', file: device.at('Skystream/A.mp4', folder: device.card));
    List<String>? meanwhile;
    store.beforeFile = (_) async => meanwhile ??= await listed();
    expect(
      await removal.remove([...ids, 'card']),
      _removed(ids.toSet(), refused: {'card'}),
    );
    expect(meanwhile, ['stays']);
    expect(store.writes, ['mark 501', 'remove 500', 'unmark 1']);
    expect(await listed(), ['card', 'stays']);
    expect(Directory(p.join(device.usual, 'Skystream')).listSync(), [
      isA<Directory>().having((it) => p.basename(it.path), 'name', 'stays'),
    ]);
  });

  group('a file that two rows have', () {
    test('stays until the second one goes, also when their paths differ in '
        'case alone', () async {
      final film = device.put('Skystream/A/A.mp4');
      await save('one', file: film);
      // One file on this Mac and on Windows. On a disk that tells them apart
      // the second row has none.
      await save('two', file: device.at('Skystream/a/A.mp4'));
      expect((await removal.remove(['two'])).gone, {'two'});
      expect(isThere(film), isTrue);
      expect((await removal.remove(['one'])).gone, {'one'});
      expect(isThere(film), isFalse);
    });

    test('is for the disk to tell where the case of letters differs, so that '
        'one that tells them apart keeps neither', () async {
      final film = device.put('Skystream/On/On.mp4');
      final other = device.at('Skystream/ON/ON.mp4');
      final failed = device.at('Skystream/on/on.mp4');
      await save('one', file: film);
      await save('two', file: other);
      await save('three', file: failed, phase: DownloadPhase.failed);
      _Remover.unlessSameAs.clear();
      await started(remover: _Remover.new).remove(['one']);
      expect(_Remover.unlessSameAs, {
        film.path: [other.path],
      });
    });

    test('goes once when both go', () async {
      final film = device.put('Skystream/A/A.mp4');
      for (final id in ['one', 'two']) {
        await save(id, file: film);
      }
      expect(await removal.remove(['one', 'two']), _removed({'one', 'two'}));
      expect(isThere(film), isFalse);
    });

    test('goes with the finished one, though one that failed has its place '
        'too', () async {
      // The first provider failed, the second one worked.
      for (final phase in [DownloadPhase.failed, DownloadPhase.paused]) {
        final film = device.put('Skystream/A/A.mp4');
        final subtitle = device.put('Skystream/A/A.en.srt');
        await save('done', file: film, subtitles: [subtitle]);
        await save('other', file: film, phase: phase);
        expect((await removal.remove(['done'])).gone, {'done'});
        expect((isThere(film), isThere(subtitle)), (false, false));
        expect(await listed(), ['other']);
        await store.remove('other');
      }
    });

    test('stays with its subtitles when it came after the finished one, which '
        'then has none', () async {
      final film = device.put('Skystream/A/A.mp4', time: begun);
      final subtitle = device.put('Skystream/A/A.en.srt');
      await save('done', file: film, subtitles: [subtitle]);
      await save('other', file: film, phase: DownloadPhase.paused);
      File(film.path)
          .setLastModifiedSync(begun.add(const Duration(seconds: 3)));
      expect((await removal.remove(['done'])).gone, {'done'});
      expect((isThere(film), isThere(subtitle)), (true, true));
      expect(await listed(), ['other']);
    });

    test('goes when it is only two seconds younger: a card counts in such '
        'steps', () async {
      final film = device.put('Skystream/A/A.mp4', time: begun);
      await save('done', file: film);
      await save('other', file: film, phase: DownloadPhase.paused);
      File(film.path)
          .setLastModifiedSync(begun.add(const Duration(seconds: 2)));
      expect((await removal.remove(['done'])).gone, {'done'});
      expect(isThere(film), isFalse);
    });

    test('stays when nobody knows since when the finished one was '
        'done', () async {
      final film = device.put('Skystream/A/A.mp4');
      await save('done', file: film, phase: null);
      await save('other', file: film, phase: DownloadPhase.failed);
      expect((await removal.remove(['done'])).gone, {'done'});
      expect(isThere(film), isTrue);
    });

    test("stays at the place of one that v3 has begun: it is somebody else's, "
        'and only what was loaded beside it goes', () async {
      final strange = device.put('Skystream/A/A');
      final subtitle = device.put('Skystream/A/A.en.srt');
      for (final phase in [DownloadPhase.paused, DownloadPhase.failed]) {
        await save('v3-a', file: strange, phase: phase, subtitles: [subtitle]);
        expect(await removal.remove(['v3-a']), _removed({'v3-a'}));
        expect((isThere(strange), isThere(subtitle)), (true, false));
        expect(await listed(), isEmpty);
      }
    });

    test('stays when neither is finished', () async {
      final film = device.put('Skystream/A/A.mp4');
      await save('one', file: film, phase: DownloadPhase.failed);
      await save('two', file: film, phase: DownloadPhase.paused);
      expect((await removal.remove(['one'])).gone, {'one'});
      expect(isThere(film), isTrue);
      expect((await removal.remove(['two'])).gone, {'two'});
      expect(isThere(film), isFalse);
    });

    test('a row that is saved anew while its film goes is another one, and '
        'stays', () async {
      final film = device.put('Skystream/A/A.mp4');
      await save('a', file: film);
      store.beforeFile = (_) =>
          save('a', file: film, phase: DownloadPhase.queued);
      await removal.remove(['a']);
      expect(await listed(), ['a']);
      expect((await store.record('a'))!.phase, DownloadPhase.queued);
    });

    test('stays for good once the row of the finished one went alone, though '
        'one that failed had its place too', () async {
      final [film, other] = [
        for (final name in ['A', 'B'])
          device.put(
            'Skystream/$name/$name.mp4',
            time: begun.add(const Duration(hours: 1)),
          ),
      ];
      await save('done', file: film);
      await save('failed', file: film, phase: DownloadPhase.failed);
      await save(
        'other letters',
        file: device.at('Skystream/A/a.MP4'),
        phase: DownloadPhase.paused,
        ofV2: true,
      );
      // Begun to be removed when the app was killed.
      await save('cut off', file: film, phase: DownloadPhase.failed);
      await store.markRemoving(['cut off']);
      await save('elsewhere', file: other, phase: DownloadPhase.failed);

      expect(await removal.removeRowsOnly(['done']), _removed({'done'}));
      expect(await started().finishLeftOvers(), isEmpty);
      final ids = {'failed', 'other letters', 'elsewhere'};
      expect(await removal.remove(ids), _removed(ids));
      expect(await listed(), isEmpty);
      expect((isThere(film), isThere(other)), (true, false));
    });

    test('stays when the second row comes while others go', () async {
      final [a, b] = [
        for (final name in ['A', 'B']) device.put('Skystream/$name/$name.mp4'),
      ];
      await save('a', file: a);
      await save('b', file: b);
      store.beforeFile = (file) async {
        if (file == a) await save('new', file: b);
      };
      expect((await removal.remove(['a', 'b'])).gone, {'a', 'b'});
      expect((isThere(a), isThere(b)), (false, true));
      expect(await listed(), ['new']);
    });
  });

  group('a film that cannot be deleted', () {
    test('keeps its row as it was, and then the row alone can go', () async {
      final film = device.put('Skystream/A/A.mp4');
      final subtitle = device.put('Skystream/A/A.en.srt');
      final record = await save('a', file: film, subtitles: [subtitle]);
      final removal = started(remover: () => FileRemover(remove: _refused));

      expect(await removal.remove(['a']), _removed({}, refused: {'a'}));
      expect(await store.record('a'), record);
      // Asked twice before the first answer: the second hears the same.
      final answers = await Future.wait([
        removal.remove(['a']),
        removal.remove(['a']),
      ]);
      expect(answers, everyElement(_removed({}, refused: {'a'})));
      expect(await store.record('a'), record);

      store.writes.clear();
      expect(await removal.removeRowsOnly(['a']), _removed({'a'}));
      // No mark: after a kill that would take the files too.
      expect(store.writes, ['remove 1']);
      expect(await listed(), isEmpty);
      expect((isThere(film), isThere(subtitle)), (true, true));
    });

    test('is one in a folder that this device does not have', () async {
      const file = DownloadFile(
        'Skystream/A.mp4',
        root: DownloadRoot.documents,
      );
      await save('a', file: file);
      expect((await removal.remove(['a'])).refused, {'a'});

      final film = device.put('Skystream/A.mp4');
      final removal2 = started(
        folders: DownloadFolders(documents: device.usual),
      );
      expect((await removal2.remove(['a'])).gone, {'a'});
      expect(isThere(film), isFalse);
    });

    test('is one on a drive that is not mounted, whose folder is still there '
        'and empty', () async {
      device.insert();
      await save(
        'a',
        file: device.at('Skystream/A/A.mp4', folder: device.card),
      );
      expect((await removal.remove(['a'])).refused, {'a'});
      expect(await listed(), ['a']);
    });

    test('keeps the row of one that is not finished as well', () async {
      final film = device.put('Skystream/A/A.mp4');
      final onCard = device.at('Skystream/B/B.mp4', folder: device.card);
      await save('refused', file: film, phase: DownloadPhase.paused);
      await save('card', file: onCard, phase: DownloadPhase.failed);
      final removal = started(remover: () => FileRemover(remove: _refused));
      expect((await removal.remove(['refused'])).refused, {'refused'});
      expect((await started().remove(['card'])).refused, {'card'});
      expect(await listed(), ['card', 'refused']);
      final ids = ['card', 'refused'];
      expect((await removal.removeRowsOnly(ids)).gone, ids.toSet());
      expect(isThere(film), isTrue);
    });

    test('is only the film: a subtitle that stays keeps no row', () async {
      final film = device.put('Skystream/A/A.mp4');
      final folder = device.at('Skystream/A/A.srt');
      Directory(folder.path).createSync();
      await save('a', file: film, subtitles: [folder]);
      expect((await removal.remove(['a'])).gone, {'a'});
      expect(isThere(film), isFalse);
      expect(Directory(folder.path).existsSync(), isTrue);
    });
  });

  group("one of v2's that is not finished", () {
    test('is ended before its file and its row go, a finished one is '
        'not', () async {
      final film = device.put('Skystream/A/A.mp4');
      for (final (id, phase) in [
        ('waiting', DownloadPhase.queued),
        ('paused', DownloadPhase.paused),
        ('failed', DownloadPhase.failed),
      ]) {
        await save(id, phase: phase, ofV2: true);
      }
      await save('done', file: film, ofV2: true);
      await save('ours', phase: DownloadPhase.queued);
      store.beforeFile = (_) async => expect(ended, hasLength(3));
      final ids = ['waiting', 'paused', 'failed', 'done', 'ours'];
      expect(await removal.remove(ids), _removed(ids.toSet()));
      expect(ended, ['failed', 'paused', 'waiting']);
      expect(isThere(film), isFalse);
    });

    test('stays when it may still run, and then its row alone can '
        'go', () async {
      await save('a', phase: DownloadPhase.running, ofV2: true);
      await save('b', phase: DownloadPhase.running, ofV2: true);
      endless = 'a';
      expect(await removal.remove(['a', 'b']), _removed({'b'}, refused: {'a'}));
      expect(await listed(), ['a']);
      expect(await removal.removeRowsOnly(['a']), _removed({'a'}));
      expect(await listed(), isEmpty);
    });

    test('takes the beginning of its film with it, and leaves what was there '
        'before', () async {
      final half = device.put(
        'Skystream/A/A.mp4',
        time: begun.add(const Duration(hours: 1)),
      );
      final older = device.put(
        'Skystream/B/B.mp4',
        time: begun.subtract(const Duration(hours: 1)),
      );
      final none = device.at('Skystream/C/C.mp4');
      for (final (id, file) in [('a', half), ('b', older), ('c', none)]) {
        await save(id, file: file, phase: DownloadPhase.paused, ofV2: true);
      }
      expect(await removal.remove(['a', 'b', 'c']), _removed({'a', 'b', 'c'}));
      expect((isThere(half), isThere(older)), (false, true));
    });

    test('leaves the film that the import has found at its place, and takes '
        'what came after that', () async {
      final at = begun.add(const Duration(hours: 1));
      final foreign = device.put('Skystream/A/A.mp4', time: at);
      final own = device.put(
        'Skystream/B/B.mp4',
        time: at.add(const Duration(seconds: 1)),
      );
      for (final (id, file) in [('a', foreign), ('b', own)]) {
        await save(
          id,
          file: file,
          phase: DownloadPhase.paused,
          ofV2: true,
          foreignUntil: at,
        );
      }
      expect(await removal.remove(['a', 'b']), _removed({'a', 'b'}));
      expect((isThere(foreign), isThere(own)), (true, false));
    });

    test("keeps a film that isn't its own, also when a card's clock has "
        'shifted', () async {
      final film = device.put('Skystream/A/A.mp4', bytes: 70);
      final at = File(film.path).lastModifiedSync();
      await save(
        'a',
        file: film,
        phase: DownloadPhase.failed,
        ofV2: true,
        foreignUntil: at.subtract(const Duration(hours: 1)),
        foreignBytes: 70,
      );
      expect(await removal.remove(['a']), _removed({'a'}));
      expect(isThere(film), isTrue);
    });

    test('stays while the import has not read what its downloader '
        'left', () async {
      final film = device.put('Skystream/A/A.mp4');
      await save('v2', phase: DownloadPhase.queued, ofV2: true);
      await save('done', file: film);
      importIsDone = false;
      for (final remove in [removal.remove, removal.removeRowsOnly]) {
        expect((await remove(['v2'])).refused, {'v2'});
      }
      expect(await listed(), ['done', 'v2']);
      expect(
        await removal.remove(['v2', 'done']),
        _removed({'done'}, refused: {'v2'}),
      );
      expect(ended, isEmpty);
      expect(isThere(film), isFalse);
    });

    test('is ended too when only its row goes', () async {
      await save('v2', phase: DownloadPhase.paused, ofV2: true);
      await save('other', phase: DownloadPhase.paused, ofV2: true);
      expect((await removal.removeRowsOnly(['v2'])).gone, {'v2'});
      expect(ended, ['v2']);
      expect(await listed(), ['other']);
    });
  });

  test('when it fails half-way the rest is listed again, and no later start '
      'deletes it', () async {
    final film = device.put('Skystream/A/A.mp4');
    await save('a', file: film);
    store.beforeFile = (_) async {
      store.beforeFile = null;
      throw StateError('made up');
    };
    await expectLater(removal.remove(['a']), throwsStateError);
    expect(await listed(), ['a']);
    expect(await started().finishLeftOvers(), isEmpty);
    expect(isThere(film), isTrue);
    // And the next try isn't held up by it.
    expect((await removal.remove(['a'])).gone, {'a'});
    expect(isThere(film), isFalse);
  });

  group('after a kill', () {
    late DownloadFile film, subtitle;
    setUp(() async {
      film = device.put('Skystream/A/A.mp4');
      subtitle = device.put('Skystream/A/A.en.srt');
      await save('a', file: film, subtitles: [subtitle]);
      await save('v2', phase: DownloadPhase.paused, ofV2: true);
      await save('stays', file: device.put('Skystream/B/B.mp4'));
      await store.markRemoving(['a', 'v2']);
    });

    final cuts = <String, void Function()>{
      'the rows were marked': () {},
      "v2's was ended": () => ended.add('v2'),
      'the film had gone': () => File(film.path).deleteSync(),
      'all files had gone': () =>
          Directory(p.dirname(film.path)).deleteSync(recursive: true),
    };
    for (final MapEntry(key: step, value: cut) in cuts.entries) {
      test('that came when $step, the rest is done', () async {
        cut();
        await removal.finishLeftOvers();
        expect(await store.removing(), isEmpty);
        expect(await listed(), ['stays']);
        expect(ended.last, 'v2');
        expect(Directory(p.dirname(film.path)).existsSync(), isFalse);
      });
    }

    test('what still cannot go is listed again', () async {
      await started(remover: () => FileRemover(remove: _refused))
          .finishLeftOvers();
      expect(await listed(), ['a', 'stays']);
      expect((isThere(film), isThere(subtitle)), (true, true));
    });

    test('a film that is two seconds younger is the same one', () async {
      final at = File(film.path).lastModifiedSync();
      File(film.path).setLastModifiedSync(at.add(const Duration(seconds: 2)));
      expect(await removal.finishLeftOvers(), isEmpty);
      expect(isThere(film), isFalse);
    });

    test('a film that has come to its place since stays, and is listed '
        'again', () async {
      final at = File(film.path).lastModifiedSync();
      File(film.path).setLastModifiedSync(at.add(const Duration(seconds: 3)));
      expect(await removal.finishLeftOvers(), {'a'});
      expect(await listed(), ['a', 'stays']);
      expect((isThere(film), isThere(subtitle)), (true, true));
      // Who sees it there and says yes means it.
      expect((await removal.remove(['a'])).gone, {'a'});
      expect(isThere(film), isFalse);
    });

    test('what is removed meanwhile gets its own answer', () async {
      await save('card', file: device.at('C/C.mp4', folder: device.card));
      final asked = Completer<Removal>();
      store.beforeRemoving = () async {
        store.beforeRemoving = null;
        final answer = removal.remove(['card']);
        // Marked by now, so that the left-overs would find it.
        while (!store.writes.contains('mark 1')) {
          await Future<void>.delayed(Duration.zero);
        }
        await store.all();
        asked.complete(answer);
      };
      store.writes.clear();
      await removal.finishLeftOvers();
      expect((await asked.future).refused, {'card'});
      expect(await listed(), ['card', 'stays']);
    });
  });

  group("v2's record of a finished film", () {
    File record(String id) =>
        File(p.join(device.root.path, 'backgroundDownloaderTaskRecords', id));

    /// Nobody waits for them to go, so the test does.
    Future<void> untilGone(File file) async {
      final clock = Stopwatch()..start();
      while (file.existsSync()) {
        if (clock.elapsed > const Duration(seconds: 20)) fail('It stays.');
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
    }

    test('goes with the film, and with the row alone; those of others '
        'stay', () async {
      for (final id in ['a', 'b', 'c']) {
        await save(id, file: device.put('Skystream/$id/$id.mp4'));
        record(id).createSync(recursive: true);
      }
      expect(await removal.remove(['a']), _removed({'a'}));
      await untilGone(record('a'));
      expect(await removal.removeRowsOnly(['b']), _removed({'b'}));
      await untilGone(record('b'));
      expect(record('c').existsSync(), isTrue);
      expect(await listed(), ['c']);
    });

    test('stays with a film that could not be deleted', () async {
      await save('a', file: device.put('Skystream/a/a.mp4'));
      record('a').createSync(recursive: true);
      final refusing = started(remover: () => FileRemover(remove: _refused));
      expect(await refusing.remove(['a']), _removed({}, refused: {'a'}));
      expect(record('a').existsSync(), isTrue);
    });

    test('holds no removal up, however long it takes', () async {
      final never = SavedRemoval(
        store: store,
        folders: device.files.folders,
        v2Tasks: _SlowTasks(device.root),
      );
      await save('a', file: device.put('Skystream/a/a.mp4'));
      await save('b', file: device.put('Skystream/b/b.mp4'));
      expect(await never.remove(['a']), _removed({'a'}));
      expect(await never.removeRowsOnly(['b']), _removed({'b'}));
      expect(await listed(), isEmpty);
    });
  });
}

/// Never ends with the records.
class _SlowTasks extends V2Tasks {
  _SlowTasks(Directory support)
    : super(importIsDone: () => true, support: () => support);

  @override
  Future<void> forgetRemoved(Iterable<String> ids) => Completer<void>().future;
}

Future<FileRemoval> _refused(
  String path, {
  int? writtenSinceMs,
  int? writtenUntilMs,
  int? unlessBytes,
  List<String> unlessSameAs = const [],
  bool Function()? isTooLate,
}) async => FileRemoval.kept;

Matcher _removed(Set<String> gone, {Set<String> refused = const {}}) =>
    isA<Removal>()
        .having((it) => it.gone, 'gone', gone)
        .having((it) => it.refused, 'refused', refused);
