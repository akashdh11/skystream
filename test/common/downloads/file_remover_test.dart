// Plan 5A (Task 5A-4; 5A-R12): deleting one saved file, and what may be deleted
// at all, on real folders.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:skystream/common/downloads/file_remover.dart';

void main() {
  late Directory root;
  setUp(() => root = Directory.systemTemp.createTempSync('file_remover_'));
  tearDown(() => root.deleteSync(recursive: true));

  /// The path [parts], written with `/`, has below the test's folder.
  String at(String parts) =>
      p.joinAll([root.path, 'Download', ...parts.split('/')]);

  /// Makes that file.
  String put(String parts, {DateTime? time}) {
    final file = File(at(parts))
      ..createSync(recursive: true)
      ..writeAsStringSync('a film');
    if (time != null) file.setLastModifiedSync(time);
    return file.path;
  }

  bool isThere(String path) =>
      FileSystemEntity.typeSync(path, followLinks: false) !=
      FileSystemEntityType.notFound;

  group('removeSavedFile', () {
    test('takes the file and the empty folders up to Skystream', () async {
      final film = put('Skystream/Sample Show/Season 1/S01E01.mp4');
      expect(await removeSavedFile(film), _gone);
      expect(isThere(at('Skystream/Sample Show')), isFalse);
      expect(isThere(at('Skystream')), isTrue);
    });

    test('leaves a folder with anything in it, a hidden file too', () async {
      for (final other in ['S01E02.mp4', '.nomedia']) {
        final film = put('Skystream/$other show/Season 1/S01E01.mp4');
        final kept = put('Skystream/$other show/Season 1/$other');
        expect(await removeSavedFile(film), _gone);
        expect((isThere(film), isThere(kept)), (false, true), reason: other);
      }
    });

    test('knows its folder in any spelling, and the last one of that name '
        'stays', () async {
      final film = put('SkyStream/Sample Film/SKYSTREAM/Extras/a.mp4');
      expect(await removeSavedFile(film), _gone);
      expect(isThere(at('SkyStream/Sample Film/SKYSTREAM/Extras')), isFalse);
      expect(isThere(at('SkyStream/Sample Film/SKYSTREAM')), isTrue);
    });

    test('takes only the file where there is no Skystream', () async {
      final film = put('Films/Sample Film/Sample Film.mp4');
      expect(await removeSavedFile(film), _gone);
      expect(isThere(film), isFalse);
      expect(isThere(at('Films/Sample Film')), isTrue);
    });

    test('says that one is gone which was gone before, and tidies up after '
        'it', () async {
      Directory(at('Skystream/Sample Film')).createSync(recursive: true);
      expect(
        await removeSavedFile(at('Skystream/Sample Film/Sample Film.mp4')),
        _gone,
      );
      expect(isThere(at('Skystream/Sample Film')), isFalse);
      // All of Skystream deleted by hand.
      Directory(at('Skystream')).deleteSync();
      put('notes.txt');
      expect(await removeSavedFile(at('Skystream/Other/Other.mp4')), _gone);
    });

    test('does not say so while its card is out, nor its drive, whose folder '
        'is still there and empty', () async {
      expect(await removeSavedFile(at('Skystream/A/A.mp4')), _kept);
      Directory(at('')).createSync(recursive: true);
      expect(await removeSavedFile(at('Skystream/A/A.mp4')), _kept);
    });

    test('touches neither a folder nor a link in the place of the file, nor a '
        'link among its folders', () async {
      final folder = at('Skystream/Folder/Folder.mp4');
      Directory(folder).createSync(recursive: true);
      expect(await removeSavedFile(folder), _notItsOwn);
      expect(isThere(folder), isTrue);

      final film = put('elsewhere/film.mp4');
      final link = Link(at('Skystream/Link/Link.mp4'))
        ..createSync(film, recursive: true);
      expect(await removeSavedFile(link.path), _notItsOwn);
      expect((isThere(link.path), isThere(film)), (true, true));

      // The person's own drive, linked to under the show's name.
      Directory(at('drive/Season 1')).createSync(recursive: true);
      final linked = Link(at('Skystream/Show'))..createSync(at('drive'));
      put('drive/Season 1/S01E01.mp4');
      final episode = at('Skystream/Show/Season 1/S01E01.mp4');
      expect(await removeSavedFile(episode), _gone);
      expect(isThere(episode), isFalse);
      expect((isThere(linked.path), isThere(at('drive'))), (true, true));
    });

    test('takes no path that is not a full one or goes back up', () async {
      final film = put('Skystream/Sample Film/Sample Film.mp4');
      Directory(at('Skystream/Other')).createSync();
      for (final path in [
        '',
        ' ',
        p.relative(film),
        p.join(at('Skystream/Other'), '..', 'Sample Film', 'Sample Film.mp4'),
        // The system reads no further than this sign: up to it, it is the film.
        '$film\x00.srt',
      ]) {
        expect(await removeSavedFile(path), _notItsOwn, reason: '"$path"');
      }
      expect(isThere(film), isTrue);
    });

    test('leaves what is older than the download', () async {
      final begun = DateTime(2026, 1, 2);
      final older = put(
        'Skystream/A/A.mp4',
        time: begun.subtract(const Duration(days: 1)),
      );
      final since = begun.millisecondsSinceEpoch;
      expect(await removeSavedFile(older, writtenSinceMs: since), _notItsOwn);
      expect(isThere(older), isTrue);
      File(older).setLastModifiedSync(begun.add(const Duration(hours: 1)));
      expect(await removeSavedFile(older, writtenSinceMs: since), _gone);
      expect(isThere(older), isFalse);
    });

    test('leaves a film of just the size that is another one', () async {
      final film = put('Skystream/A/A.mp4');
      final size = File(film).lengthSync();
      expect(await removeSavedFile(film, unlessBytes: size), _notItsOwn);
      expect(isThere(film), isTrue);
      expect(await removeSavedFile(film, unlessBytes: size + 1), _gone);
    });

    test('leaves what is newer than the download', () async {
      final finished = DateTime(2026, 1, 2);
      final film = put(
        'Skystream/A/A.mp4',
        time: finished.add(const Duration(hours: 1)),
      );
      final until = finished.millisecondsSinceEpoch;
      expect(await removeSavedFile(film, writtenUntilMs: until), _notItsOwn);
      expect(isThere(film), isTrue);
      File(film).setLastModifiedSync(finished);
      expect(await removeSavedFile(film, writtenUntilMs: until), _gone);
    });

    test('leaves a file that another path leads to as well, and asks the disk '
        'which one does', () async {
      final film = put('Skystream/On/On.mp4');
      final spelled = at('Skystream/ON/ON.mp4');
      // As on this disk: two names of one file, or a name of none.
      final isOne = isThere(spelled);
      expect(isOne, isNot(Platform.isLinux));
      expect(
        await removeSavedFile(film, unlessSameAs: [spelled]),
        isOne ? _notItsOwn : _gone,
      );
      expect(isThere(film), isOne);

      // On a disk that tells them apart they are two files, or one of them
      // isn't there. Any two names do for that.
      final mine = put('Skystream/B/B.mp4');
      final other = put('Skystream/C/C.mp4');
      expect(
        await removeSavedFile(
          mine,
          unlessSameAs: [other, at('Skystream/D/D.mp4')],
        ),
        _gone,
      );
      expect((isThere(mine), isThere(other)), (false, true));
    });

    test('deletes nothing once it is too late', () async {
      final film = put('Skystream/A/A.mp4');
      expect(await removeSavedFile(film, isTooLate: () => true), _kept);
      expect(isThere(film), isTrue);
    });

    test('is refused by the system where it may not write', () async {
      final film = put('Skystream/Sample Film/Sample Film.mp4');
      final folder = p.dirname(film);
      Process.runSync('chmod', ['555', folder]);
      addTearDown(() => Process.runSync('chmod', ['755', folder]));
      expect(await removeSavedFile(film), _kept);
      expect(isThere(film), isTrue);
    }, skip: Platform.isWindows);
  });

  group('FileRemover', () {
    test('removes one after another, and an error at one is a no', () async {
      final remover = FileRemover(remove: _throwsAtTheBad);
      addTearDown(remover.close);
      final films = [
        for (final name in ['A', 'B']) put('Skystream/$name/$name.mp4'),
      ];
      expect(await remover.remove(films.first), _gone);
      expect(await remover.remove(p.join(root.path, 'bad')), _kept);
      expect(await remover.remove(films.last), _gone);
      expect(films.any(isThere), isFalse);
    });

    test('gives up on a folder that hangs, and goes on with another', () async {
      final remover = FileRemover(
        limit: const Duration(milliseconds: 300),
        remove: _hangsOnTheCard,
      );
      addTearDown(remover.close);
      final card = p.join(root.path, 'card', 'Skystream', 'A');
      File(p.join(card, 'A.mp4')).createSync(recursive: true);
      final clock = Stopwatch()..start();
      expect(await remover.remove(p.join(card, 'A.mp4')), _kept);
      final once = clock.elapsed;
      expect(once, greaterThanOrEqualTo(const Duration(milliseconds: 300)));
      // Nothing more is asked of it.
      expect(await remover.remove(p.join(card, 'B.mp4')), _kept);
      expect(clock.elapsed - once, lessThan(const Duration(milliseconds: 300)));
      expect(await remover.remove(put('Skystream/C/C.mp4')), _gone);
      // The drive answers after all. By now the person has been told that the
      // film is still there.
      await Future<void>.delayed(const Duration(milliseconds: 1500));
      expect(isThere(p.join(card, 'A.mp4')), isTrue);
    });
  });
}

const _gone = FileRemoval.gone;
const _notItsOwn = FileRemoval.notItsOwn;
const _kept = FileRemoval.kept;

Future<FileRemoval> _throwsAtTheBad(
  String path, {
  int? writtenSinceMs,
  int? writtenUntilMs,
  int? unlessBytes,
  List<String> unlessSameAs = const [],
  bool Function()? isTooLate,
}) {
  if (p.basename(path) == 'bad') throw ArgumentError('made up');
  return removeSavedFile(path);
}

/// A drive that answers after a second.
Future<FileRemoval> _hangsOnTheCard(
  String path, {
  int? writtenSinceMs,
  int? writtenUntilMs,
  int? unlessBytes,
  List<String> unlessSameAs = const [],
  bool Function()? isTooLate,
}) {
  if (p.split(path).contains('card')) sleep(const Duration(seconds: 1));
  return removeSavedFile(path, isTooLate: isTooLate);
}
