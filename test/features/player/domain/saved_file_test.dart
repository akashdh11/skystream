import 'dart:async';
import 'dart:io';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/features/player/domain/playback_source_mapping.dart';

void main() {
  late Directory folder;
  setUp(() => folder = Directory.systemTemp.createTempSync('saved'));
  tearDown(() => folder.deleteSync(recursive: true));

  test('a saved file is gone once nothing is at its path', () {
    final film = File('${folder.path}/Film #1, 100%.mkv')..createSync();

    for (final name in [film.path, film.uri.toString()]) {
      expect(savedFileIsGone(name, windowsPaths: false), isFalse);
    }
    film.deleteSync();
    for (final name in [film.path, film.uri.toString()]) {
      expect(savedFileIsGone(name, windowsPaths: false), isTrue);
    }
  });

  // Windows signs in to a machine to look for a file there, and the link may be
  // an extension's.
  test('a file on another machine is not looked for', () {
    final looked = <String>[];
    IOOverrides.runZoned(
      () {
        for (final link in [
          '//host/share/film.mkv',
          r'\\host\share\film.mkv',
          'file://host/share/film.mkv',
          'file:////host/share/film.mkv',
          'file:///%5C%5Chost/share/film.mkv',
          'smb://host/share/film.mkv',
          'https://cdn.test/film.mkv',
          'content://media/film',
        ]) {
          for (final windows in [true, false]) {
            expect(
              savedFileIsGone(link, windowsPaths: windows),
              isFalse,
              reason: '$link, windows: $windows',
            );
          }
        }
      },
      createFile: (path) {
        looked.add(path);
        return File(path);
      },
    );
    expect(looked, isEmpty);
  });

  test('what no file can be called is not there', () {
    for (final link in ['file:///film.mkv?x=1', 'file:///%E4.mkv']) {
      expect(savedFileIsGone(link, windowsPaths: false), isTrue, reason: link);
    }
  });

  group("the app's own file on another machine", () {
    const path = r'\\nas\films\a.mkv';

    /// What comes of looking for the file at [path], after [wait] on a clock of
    /// its own, and which files were looked for. The machine says [answer].
    (bool?, List<String>) look(
      String path,
      Future<bool> Function() answer, {
      Duration wait = Duration.zero,
    }) => fakeAsync((async) {
      final looked = <String>[];
      bool? there;
      IOOverrides.runZoned(
        () => unawaited(sharedFileIsThere(path).then((is_) => there = is_)),
        createFile: (path) {
          looked.add(path);
          return _Share(answer);
        },
      );
      async
        ..flushMicrotasks()
        ..elapse(wait);
      return (there, looked);
    });

    test('is looked for there', () {
      for (final (name, answer) in [
        (path, true),
        (path, false),
        (r'\\?\UNC\nas\films\a.mkv', true),
      ]) {
        final (there, looked) = look(name, () async => answer);
        expect(there, answer, reason: name);
        expect(looked, [path]);
      }
    });

    test('is not there when its machine is off', () {
      Future<bool> none() => Completer<bool>().future;
      expect(look(path, none, wait: const Duration(seconds: 4)).$1, isNull);
      expect(look(path, none, wait: const Duration(seconds: 6)).$1, isFalse);
      Future<bool> refused() async => throw const FileSystemException();
      expect(look(path, refused).$1, isFalse);
    });

    test('is no other', () {
      for (final other in [
        'file://nas/films/a.mkv',
        r'\\nas\films\a:b.mkv',
        r'\\?\Volume{1}\a.mkv',
      ]) {
        final (there, looked) = look(other, () async => true);
        expect(there, isFalse, reason: other);
        expect(looked, isEmpty, reason: other);
      }
    });
  });
}

final class _Share extends Fake implements File {
  _Share(this.answer);
  final Future<bool> Function() answer;

  @override
  Future<bool> exists() => answer();
}
