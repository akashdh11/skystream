/// The note a Factory Reset hangs on, and the start that finishes it (plan 6F,
/// Task 6F-9b): cut off anywhere, the next start gets it done, and a finished one
/// never comes back.
library;

import 'dart:io';

import 'package:flutter/foundation.dart' show TargetPlatform;
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sky_data/sky_data.dart';
import 'package:skystream/app/storage/own_files.dart';
import 'package:skystream/app/storage/reset_note.dart';
import 'package:skystream/core/logger/app_logger.dart' show talker;

import '../support/test_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory root;
  late Directory support;
  late Directory cache;
  late ResetNoteFile note;

  File at(String name) => File(p.join(support.path, name));

  Set<String> left() => {
    for (final entry in support.listSync()) p.basename(entry.path),
  };

  void lock({bool locked = true}) =>
      Process.runSync('chmod', [locked ? '555' : '755', support.path]);

  setUp(() {
    root = Directory.systemTemp.createTempSync('sky_reset_note_');
    support = Directory(p.join(root.path, 'files'))..createSync();
    cache = Directory(p.join(root.path, 'cache'))..createSync();
    note = ResetNoteFile(support);
    addTearDown(() {
      lock(locked: false);
      root.deleteSync(recursive: true);
    });
  });

  Future<ResetRest?> finish([TargetPlatform platform = TargetPlatform.linux]) =>
      finishReset(
        support,
        platform: platform,
        files: (support, platform) async =>
            OwnFiles(support: support.path, cache: cache.path),
        patience: Duration.zero,
      );

  final someNames = SecureKeys.all.take(2).toSet();

  group('the note', () {
    test('comes back as it was written', () async {
      expect(await note.read(), isNull);
      await note.write(ResetNote.clearing(someNames));
      final clearing = (await note.read())!;
      expect([clearing.isDone, clearing.owed], [false, someNames]);
      await note.write(const ResetNote.done());
      final done = (await note.read())!;
      expect([done.isDone, done.owed], [true, isEmpty]);
      await note.delete();
      expect(await note.read(), isNull);
    });

    for (final text in [
      '',
      '{',
      '[]',
      '{"state": 3}',
      '{"state": "clearing"}',
    ]) {
      test('that can\'t be understood owes everything: $text', () async {
        at('factory_reset.json').writeAsStringSync(text);
        final read = (await note.read())!;
        expect([read.isDone, read.owed], [false, SecureKeys.all]);
      });
    }

    test('of bytes that are no text owes everything too', () async {
      at('factory_reset.json').writeAsBytesSync([0xff, 0xfe, 0x00, 0xc3]);
      final read = (await note.read())!;
      expect([read.isDone, read.owed], [false, SecureKeys.all]);
    });

    test(
      'can be tried out: none is left, and one that is there stays',
      () async {
        await note.tryOut();
        expect(left(), isEmpty);
        await note.write(ResetNote.clearing(someNames));
        await note.tryOut();
        expect((await note.read())!.owed, someNames);
      },
    );

    test(
      'owes those of each profile too that has a file or a setting',
      () async {
        final ids = ['1' * 32, '2' * 32];
        at(ProfileNames.file(ids.first)).writeAsStringSync('x');
        final names = await note.signIns(
          settings: [
            'default_home_screen',
            ProfileNames.own(ids.last, SecureKeys.traktAccessToken),
          ],
        );
        expect(names, {
          ...SecureKeys.all,
          for (final id in ids) ...SecureKeys.ofProfile(id),
        });
        await note.write(ResetNote.clearing(names));
        expect((await note.read())!.owed, names);
      },
    );

    test('knows only names of the app\'s', () async {
      at('factory_reset.json').writeAsStringSync(
        '{"state": "clearing", "owed": ["${someNames.first}", "x", 4]}',
      );
      expect((await note.read())!.owed, {someNames.first});
    });
  });

  group('a start', () {
    test(
      'that finds none touches nothing, and never asks where the files are',
      () async {
        at('skystream.db').writeAsStringSync('x');
        expect(
          await finishReset(
            support,
            platform: TargetPlatform.linux,
            files: (_, _) => throw StateError('asked'),
          ),
          isNull,
        );
        expect(left(), {'skystream.db'});
      },
    );

    test('that finds "done" deletes only the note', () async {
      at('skystream.db').writeAsStringSync('x');
      await note.write(const ResetNote.done());
      expect(await finish(), isNull);
      expect(left(), {'skystream.db'});
    });

    test('after a reset that was cut off right after the note deletes '
        'everything, and keeps the note until the settings have it', () async {
      at('skystream.db').writeAsStringSync('x');
      at('skystream_preferences.json').writeAsStringSync('{}');
      File(p.join(cache.path, 'a')).writeAsStringSync('x');
      await note.write(ResetNote.clearing(someNames));
      final rest = (await finish())!;
      expect([rest.owed, rest.hasV2Boxes], [someNames, false]);
      expect(left(), {'factory_reset.json'});
      expect(cache.listSync(), isEmpty);

      // Cut off here: the next one does it once more.
      at('skystream.db').writeAsStringSync('new');
      expect((await finish())!.owed, someNames);
      expect(left(), {'factory_reset.json'});
    });

    group('after a reset, and v2 since then,', () {
      /// A box of v2's that was written [after] the note.
      Future<void> put(Duration after) async {
        await note.write(ResetNote.clearing(someNames));
        final written = at('factory_reset.json').lastModifiedSync();
        at('favorites.hive')
          ..writeAsStringSync('x')
          ..setLastModifiedSync(written.add(after));
        at('shared_preferences.json').writeAsStringSync('{}');
        File(p.join(cache.path, 'a')).writeAsStringSync('x');
      }

      test('keeps what was made there, and never comes back to it', () async {
        await put(const Duration(minutes: 5));
        expect(await finish(), isNull);
        expect(left(), {'favorites.hive', 'shared_preferences.json'});
        expect(cache.listSync(), hasLength(1));
        expect(await finish(), isNull);
        expect(left(), {'favorites.hive', 'shared_preferences.json'});
      });

      test('deletes a box that was there before the reset', () async {
        await put(const Duration(minutes: -5));
        expect(await finish(), isNotNull);
        expect(left(), {'factory_reset.json'});
      });
    });

    test(
      'that can\'t delete the library fails, and the next one tries again',
      () async {
        at('skystream.db').writeAsStringSync('x');
        await note.write(ResetNote.clearing(someNames));
        lock();
        await expectLater(finish(), throwsA(isA<ResetUnfinished>()));
        expect(left(), contains('factory_reset.json'));
        lock(locked: false);
        expect(await finish(), isNotNull);
        expect(left(), {'factory_reset.json'});
      },
      skip: Platform.isWindows ? 'it locks the folder by chmod' : null,
    );
  });

  group('what is left for the settings', () {
    Future<ResetRest> rest({
      Set<String>? owed,
      TargetPlatform platform = TargetPlatform.linux,
    }) async {
      await note.write(ResetNote.clearing(owed ?? someNames));
      return (await finish(platform))!;
    }

    test('an empty copy for each sign-in that is still owed, and then the note '
        'goes', () async {
      final settings = await testPreferences();
      await (await rest()).settle(settings);
      expect(
        {for (final name in settings.names) name: settings.peekRaw(name)},
        {for (final name in someNames) name: ''},
      );
      expect(left(), isEmpty);
      expect(await finish(), isNull, reason: 'it never comes back');
    });

    test('nothing when nothing is owed', () async {
      final settings = await testPreferences();
      await (await rest(owed: {})).settle(settings);
      expect(settings.names, isEmpty);
      expect(left(), isEmpty);
    });

    test("a file of v2's that stays isn't imported once more", () async {
      at('favorites.hive').writeAsStringSync('x');
      await note.write(const ResetNote.clearing({}));
      lock();
      final stays = (await finish())!;
      expect(stays.hasV2Boxes, isTrue);
      lock(locked: false);
      final settings = await testPreferences();
      await stays.settle(settings);
      expect(settings.peek(PrefKeys.v2ImportVersion), V2Importer.version);
      expect(
        talker.history.last.message,
        'Factory Reset: still there: favorites.hive',
      );
      expect(left(), {'favorites.hive'});
    }, skip: Platform.isWindows ? 'it locks the folder by chmod' : null);

    test("on a Mac every setting of the app's goes by name, v2's too, and the "
        "system's own stay", () async {
      final settings = await testPreferences({
        'language': 'hi',
        'flutter.language': 'hi',
        'AppleLanguages': <String>['hi'],
        'NSWindow Frame main': 'x',
        'NSNavLastRootDirectory': '~/Films',
        'com.apple.trackpad': true,
      });
      await (await rest(
        platform: TargetPlatform.macOS,
        owed: {},
      )).settle(settings);
      expect(settings.names, {
        'AppleLanguages',
        'NSWindow Frame main',
        'com.apple.trackpad',
      });
    });

    test(
      'a note that can\'t be taken away fails, and once more it works',
      () async {
        final settings = await testPreferences();
        final stays = await rest();
        lock();
        await expectLater(
          stays.settle(settings),
          throwsA(isA<FileSystemException>()),
        );
        lock(locked: false);
        await stays.settle(settings);
        expect(left(), isEmpty);
      },
      skip: Platform.isWindows ? 'it locks the folder by chmod' : null,
    );
  });

  test('on iOS and a Mac they go by name, and so does what no list of them '
      'names; elsewhere they are a file', () {
    for (final platform in TargetPlatform.values) {
      expect(ownSettings(['language'], platform: platform), switch (platform) {
        // Orders of downloads that the package couldn't tell the app of.
        TargetPlatform.iOS => [
          'language',
          for (final what in ['resumeData', 'statusUpdate', 'progressUpdate'])
            'com.bbflight.background_downloader.${what}Map.v2',
        ],
        // The folders that a person was in last in a file window.
        TargetPlatform.macOS => [
          'language',
          for (final form in ['NSNav', 'NSOSP'])
            for (final what in [
              'LastRootDirectory',
              'LastCurrentDirectory',
              'RecentPlaces',
            ])
              '$form$what',
        ],
        _ => isEmpty,
      });
    }
  });
}
