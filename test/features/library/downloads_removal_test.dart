// Plan 5A, task 5A-10 (5A-R12 and 5A-R13): what is asked before downloads are
// removed, in which words, and that the look and the question touch nothing. The
// removal itself is in test/common/downloads/removal_test.dart.
import 'dart:io';
import 'dart:ui' show Locale;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart'
    show DownloadPhase, DubStatus, MultimediaItem;
import 'package:sky_data/sky_data.dart'
    show DownloadFile, DownloadRecord, DownloadTitle;
import 'package:skystream/common/data/data_providers.dart'
    show downloadRecordStoreProvider;
import 'package:skystream/common/downloads/delete_question.dart'
    show RemovalWords;
import 'package:skystream/common/downloads/download_manager.dart'
    show downloadManagerProvider;
import 'package:skystream/common/downloads/removal.dart';
import 'package:skystream/common/downloads/saved_files.dart';
import 'package:skystream/common/downloads/saved_rows.dart';
import 'package:skystream/common/downloads/v2_tasks.dart';
import 'package:skystream/features/library/application/downloads_removal.dart';
import 'package:skystream/features/library/application/library_downloads.dart';
import 'package:skystream/features/library/presentation/download_words.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

import '../../common/downloads/support/saved_device.dart';
import '../../support/fake_download_manager.dart';
import 'support/downloads.dart';

FileThere _there(int bytes) =>
    FileThere(path: '/x', bytes: bytes, changedAtMs: 0);
const _gone = FileGone();
const _out = FileOutOfReach();

RemovableDownload _done(String task, [String? file]) => (
  taskId: task,
  isFinished: true,
  file: DownloadFile('/saved/${file ?? '$task.mp4'}'),
);
RemovableDownload _begun(String task, [String? file]) => (
  taskId: task,
  isFinished: false,
  file: DownloadFile('/saved/${file ?? '$task.mp4'}'),
);

void main() {
  group('what is asked', () {
    RemovalQuestion ask(
      List<RemovableDownload> all,
      Set<String> chosen,
      Map<String, FileLook> looks,
    ) => removalQuestionOf(all, chosen: chosen, looks: looks)!;

    test('to delete, when one file is there: those gone go along', () {
      final question = ask([_done('a'), _done('b'), _done('c')], {'a', 'b'}, {
        'a': _there(700),
        'b': _gone,
      });
      expect(question.form, RemovalForm.delete);
      expect(question.taskIds, {'a', 'b'});
      expect(question.bytes, 700);
      expect(question.staying, 0);
      expect(question.isUnfinished, isFalse);
    });

    test('to take out of the list, when every file is gone', () {
      final question = ask([_done('a'), _done('b')], {'a', 'b'}, {
        'a': _gone,
        'b': _gone,
      });
      expect(question.form, RemovalForm.removeGone);
      expect(question.taskIds, {'a', 'b'});
      expect(question.bytes, isNull);
    });

    test('to take out of the list, when all that is not gone is out of reach, '
        'or nobody has said a word of it', () {
      final question = ask(
        [_done('a'), _done('b'), _done('c')],
        {'a', 'b', 'c'},
        {'a': _gone, 'b': _out},
      );
      expect(question.form, RemovalForm.removeOutOfReach);
      expect(question.taskIds, {'a', 'b', 'c'});
      expect(question.staying, 0);
    });

    test('to delete what can be reached: the rest stays, and is counted', () {
      final question = ask(
        [_done('a'), _done('b'), _done('c'), _done('d')],
        {'a', 'b', 'c', 'd'},
        {'a': _there(5), 'b': _out, 'c': _out, 'd': _gone},
      );
      expect(question.form, RemovalForm.delete);
      expect(question.taskIds, {'a', 'd'});
      expect(question.staying, 2);
      expect(question.bytes, 5);
    });

    test('of one that is not finished to delete it, without a size', () {
      final question = ask([_begun('a'), _done('b')], {'a'}, {});
      expect(question.form, RemovalForm.delete);
      expect(question.isUnfinished, isTrue);
      expect(question.bytes, isNull);
      // Beside one whose card is out as well.
      final both = ask([_begun('a'), _done('b')], {'a', 'b'}, {'b': _out});
      expect(both.form, RemovalForm.delete);
      expect(both.taskIds, {'a'});
      expect(both.staying, 1);
    });

    test('of nobody when none is left', () {
      expect(removalQuestionOf([_done('b')], chosen: {'a'}, looks: {}), isNull);
    });

    test('a file that two of them have counts once, whatever its case, and one '
        'that a row that stays names not at all', () {
      final dubs = [_done('dub', 'On.mp4'), _done('sub', 'on.mp4')];
      final looks = {'dub': _there(9), 'sub': _there(9)};
      expect(ask(dubs, {'dub', 'sub'}, looks).bytes, 9);
      expect(ask(dubs, {'dub'}, looks).bytes, isNull);
      expect(
        ask(
          [_done('dub', 'On.mp4'), _begun('sub', 'on.mp4')],
          {'dub'},
          looks,
        ).bytes,
        9,
        reason: "one that isn't finished keeps no film",
      );
      // It stays because its card is out, as the other look of the same place
      // may still say.
      expect(
        ask(dubs, {'dub', 'sub'}, {'dub': _there(9), 'sub': _out}).bytes,
        isNull,
      );
    });
  });

  group('the words', () {
    final en = lookupAppLocalizations(const Locale('en'));

    RemovalWords words(
      List<RemovableDownload> all,
      Map<String, FileLook> looks, {
      String name = '',
      bool areEpisodes = false,
    }) => en.removalWords(
      removalQuestionOf(
        all,
        chosen: {for (final download in all) download.taskId},
        looks: looks,
      )!,
      name: name,
      areEpisodes: areEpisodes,
    );

    test('of the forms', () {
      expect(words([_done('a')], {'a': _there(1900000000)}, name: 'A Film'), (
        title: 'Delete this download?',
        body: 'A Film will be deleted from this device. That frees 1.9 GB.',
        confirm: 'Delete',
        cancel: null,
        danger: true,
      ));
      expect(
        words([_begun('a')], {}, name: 'A Film').body,
        'What has arrived of A Film will be deleted.',
      );
      final two = [_done('a'), _done('b')];
      final there = {'a': _there(5000000), 'b': _there(6000000)};
      expect(words(two, there, areEpisodes: true).title, 'Delete 2 episodes?');
      expect(words(two, there), (
        title: 'Delete 2 downloads?',
        body: 'They will be deleted from this device. That frees 11 MB.',
        confirm: 'Delete',
        cancel: null,
        danger: true,
      ));
      expect(
        words([_begun('a'), _begun('b')], {}).body,
        'What has arrived of them will be deleted.',
      );
      expect(words([_done('a')], {'a': _gone}), (
        title: 'Remove from the list?',
        body: "Its file isn't there any more.",
        confirm: 'Remove',
        cancel: null,
        danger: false,
      ));
      expect(
        words([_done('a')], {'a': _out}).body,
        "Its file can't be reached now, so it stays where it is.",
      );
      expect(
        words(two, {'a': _gone, 'b': _out}).body,
        "Their files can't be reached now, so they stay where they are.",
      );
    });

    test('what frees nothing says nothing of a size', () {
      expect(
        words([_done('a')], {'a': _there(0)}, name: 'A').body,
        'A will be deleted from this device.',
      );
    });

    test('of a name: none, a long one, and one in another script', () {
      expect(
        words([_done('a')], {'a': _there(5000000)}).body,
        'It will be deleted from this device. That frees 5 MB.',
      );
      expect(
        words([_begun('a')], {}).body,
        'What has arrived of it will be deleted.',
      );
      String name(
        String title, {
        bool episode = false,
        DubStatus voice = DubStatus.none,
      }) => en.downloadName(
        rowOf(
          'a',
          title: title,
          episode: episode
              ? episodeOf(1, 6, name: 'Low Tide', dub: voice)
              : null,
        ),
      );
      expect(name('  '), '');
      expect(
        name('Glass Harbor', episode: true),
        '\u2068Glass Harbor · S1 E6: Low Tide\u2069',
      );
      // Whoever has both has to see which of the two goes.
      expect(
        name('Glass Harbor', episode: true, voice: DubStatus.dubbed),
        '\u2068Glass Harbor · S1 E6 (Dub): Low Tide\u2069',
      );
      expect(
        name('Glass Harbor', episode: true, voice: DubStatus.subbed),
        '\u2068Glass Harbor · S1 E6 (Sub): Low Tide\u2069',
      );
      expect(name('مسلسل 🎬 & Co'), '\u2068مسلسل 🎬 & Co\u2069');
      final long = name('👩‍👩‍👧 ' * 150);
      expect(long, endsWith('👩‍👩‍👧…\u2069'));
      expect(long.length, lessThan(1200));
    });
  });

  group('on a disk', () {
    late SavedDevice device;
    late ProviderContainer container;

    /// The app over [device], with the list read.
    Future<DownloadsRemover> open() async {
      final store = device.store;
      container = ProviderContainer.test(
        overrides: [
          downloadRecordStoreProvider.overrideWithValue(store),
          libraryDownloadsProvider.overrideWith((_) => store.watchList()),
          savedFilesProvider.overrideWithValue(device.files),
          savedRowsProvider.overrideWithValue(
            SavedRows(
              store: store,
              files: device.files,
              arrivals: device.arrivals.look,
            ),
          ),
          downloadManagerProvider.overrideWith(
            (ref) => FakeDownloadManager(
              removal: () => ref.read(savedRemovalProvider),
            ),
          ),
          savedRemovalProvider.overrideWithValue(
            SavedRemoval(
              store: store,
              folders: device.files.folders,
              v2Tasks: V2Tasks(
                importIsDone: () => true,
                support: () => device.root,
                end: (_) async => true,
              ),
            ),
          ),
        ],
      )..listen(downloadsListProvider, (_, _) {});
      await container.read(libraryDownloadsProvider.future);
      return container.read(downloadsRemoverProvider);
    }

    Future<void> save(
      String task,
      DownloadFile? file, {
      DownloadPhase? phase = DownloadPhase.done,
    }) => device.store.save(
      DownloadRecord(
        taskId: task,
        title: DownloadTitle.fromItem(
          MultimediaItem(
            title: 'Film $task',
            url: 'https://made.test/$task',
            posterUrl: '',
          ),
        ),
        createdAtMs: 0,
        key: (title: 'https://made.test/$task', episode: null),
        phase: phase,
        file: file,
        finishedAtMs: phase == DownloadPhase.done
            ? DateTime.now().millisecondsSinceEpoch
            : null,
      ),
    );

    /// Everything on the device's disk: its bytes and its time.
    Map<String, Object> disk() => {
      for (final file
          in device.root.listSync(recursive: true).whereType<File>())
        file.path: (file.readAsBytesSync().join(','), file.lastModifiedSync()),
    };

    setUp(() => device = SavedDevice());

    test('the look before the question changes no byte and no time, and '
        'without a yes nothing goes', () async {
      final a = device.put('Skystream/Movies/A/A.mp4', bytes: 40);
      final b = device.put('Skystream/Movies/B/B.mp4', bytes: 2);
      device.put('Skystream/Movies/A/A.srt');
      await save('a', a);
      await save('b', b);
      await save('gone', device.at('Skystream/Movies/C/C.mp4'));
      final before = disk();
      final remover = await open();
      final question = await remover.look({'a', 'gone'});
      expect(question!.taskIds, {'a', 'gone'});
      expect(question.bytes, 40);
      expect(disk(), before);
      expect(await device.store.watchList().first, hasLength(3));
    });

    test('a yes deletes what was asked, and no other file', () async {
      final a = device.put('Skystream/Movies/A/A.mp4');
      final b = device.put('Skystream/Movies/B/B.mp4');
      await save('a', a);
      await save('b', b);
      final remover = await open();
      final question = (await remover.look({'a'}))!;
      // One that comes while it is asked isn't in it.
      await save('c', device.put('Skystream/Movies/A/C.mp4'));
      final before = disk();
      final removal = remover.remove(question);
      expect(container.read(downloadsListProvider).value!.tasks, ['b']);
      expect((await removal)!.gone, {'a'});
      expect(disk(), {...before}..remove(a.path));
    });

    test('of one from before schema 4 it finds the file first, so that it is '
        'not left behind unsaid', () async {
      final file = device.put('Skystream/Film old/Film old.mp4');
      await save('old', null, phase: null);
      await device.age('old');
      final remover = await open();
      final question = (await remover.look({'old'}))!;
      if (question.form == RemovalForm.delete) {
        expect((await remover.remove(question))!.gone, {'old'});
        expect(File(file.path).existsSync(), isFalse);
      } else {
        fail('it said ${question.form.name} of a file that is there');
      }
    });

    test('one from before schema 4 that stays keeps the film that it has '
        'together with the one that goes', () async {
      final film = device.put('Skystream/Film old/Film old.mp4');
      await save('old', null, phase: null);
      await device.age('old');
      await save('new', film);
      final remover = await open();
      final question = (await remover.look({'new'}))!;
      expect(question.taskIds, {'new'});
      expect(question.bytes, isNull);
      expect((await remover.remove(question))!.gone, {'new'});
      expect(File(film.path).existsSync(), isTrue);
    });

    test(
      'one whose card is out goes from the list alone, and its file is there '
      'when the card is back',
      () async {
        device.insert();
        final film = device.put(
          'Skystream/Movies/A/A.mp4',
          folder: device.card,
        );
        await save('a', film);
        final out = Directory(device.card)
            .renameSync('${device.root.path}/out');
        final remover = await open();
        final question = (await remover.look({'a'}))!;
        expect(question.form, RemovalForm.removeOutOfReach);
        // It is put back in while the question is asked.
        out.renameSync(device.card);
        expect((await remover.remove(question))!.gone, {'a'});
        expect(File(film.path).existsSync(), isTrue);
      },
    );

    test('when the list cannot be written the rows come back', () async {
      await save('a', device.put('Skystream/Movies/A/A.mp4'));
      final remover = await open();
      final question = (await remover.look({'a'}))!;
      await device.db.customStatement(
        'CREATE TRIGGER full BEFORE UPDATE ON download_records '
        "BEGIN SELECT RAISE(FAIL, 'made up'); END",
      );
      final before = disk();
      expect(await remover.remove(question), isNull);
      expect(container.read(downloadsListProvider).value!.tasks, ['a']);
      expect(disk(), before);
    });
  });
}
