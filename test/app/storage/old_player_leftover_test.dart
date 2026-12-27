/// What v2's player left behind goes, and nothing beside it (plan 7A, Task 8),
/// in real folders.
library;

import 'dart:io';

import 'package:flutter/foundation.dart' show TargetPlatform;
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:skystream/app/storage/old_player_leftover.dart';

void main() {
  late Directory root;

  File put(String path) => File(p.join(root.path, path))
    ..createSync(recursive: true)
    ..writeAsStringSync('x');

  Set<String> left() => {
    for (final entry in root.listSync(recursive: true, followLinks: false))
      if (entry is! Directory) p.relative(entry.path, from: root.path),
  };

  setUp(() {
    root = Directory.systemTemp.createTempSync('sky_old_player_');
    addTearDown(() {
      Process.runSync('chmod', ['-R', 'u+rwx', root.path]);
      root.deleteSync(recursive: true);
    });
  });

  OldPlayerLeftover android() => OldPlayerLeftover.on(
    TargetPlatform.android,
    support: p.join(root.path, 'files'),
  )!;

  OldPlayerLeftover mac() => OldPlayerLeftover.on(
    TargetPlatform.macOS,
    library: root.path,
    id: 'com.example.app',
  )!;

  test(
    "on Android the old player's home goes, and every other folder stays",
    () async {
      put('app_vlc/.cache/fontconfig/a.cache');
      put('app_vlc/b');
      const others = {
        'files/app_vlc/c',
        'app_flutter/d',
        'app_vlc2/e',
        'vlc/f',
      };
      others.forEach(put);
      await android().delete();
      expect(left(), others);
      expect(Directory(p.join(root.path, 'app_vlc')).existsSync(), isFalse);
    },
  );

  test("on a Mac the player's settings go, and those of the VLC app and of "
      'every other app stay', () async {
    put('Preferences/com.example.app/vlcrc');
    const others = {
      'Preferences/org.videolan.vlc/vlcrc',
      'Preferences/com.example.app/vlcrc.1234',
      'Preferences/com.example.app.plist',
      'Preferences/com.example.app.beta/vlcrc',
      'Preferences/vlcrc',
      'vlcrc',
    };
    others.forEach(put);
    await mac().delete();
    expect(left(), others);
  });

  test('a device that never had it is left as it is', () async {
    put('files/a');
    await android().delete();
    await mac().delete();
    expect(left(), {'files/a'});
  });

  test('a link in its place stays, and what it leads to', () async {
    final folder = put('elsewhere/a').parent;
    Link(p.join(root.path, 'app_vlc')).createSync(folder.path);
    final file = put('elsewhere/b');
    Link(p.join(root.path, 'Preferences', 'com.example.app', 'vlcrc'))
        .createSync(file.path, recursive: true);
    final before = left();
    await android().delete();
    await mac().delete();
    expect(left(), before);
    expect(before, containsAll(['elsewhere/a', 'elsewhere/b', 'app_vlc']));
  });

  test("a link in the place of the app's own folder leads to somebody "
      "else's settings: they stay", () async {
    final other = put('Preferences/org.videolan.vlc/vlcrc').parent;
    Link(p.join(root.path, 'Preferences', 'com.example.app'))
        .createSync(other.path);
    final before = left();
    await mac().delete();
    expect(left(), before);
    expect(before, contains('Preferences/org.videolan.vlc/vlcrc'));
  });

  test(
    'a file where the folder was, and a folder where the file was, stay',
    () async {
      put('app_vlc');
      put('Preferences/com.example.app/vlcrc/a');
      final before = left();
      await android().delete();
      await mac().delete();
      expect(left(), before);
    },
  );

  test('it says so when it may not be deleted', () async {
    final folder = put('Preferences/com.example.app/vlcrc').parent;
    Process.runSync('chmod', ['555', folder.path]);
    await expectLater(mac().delete(), throwsA(isA<FileSystemException>()));
    expect(left(), {'Preferences/com.example.app/vlcrc'});
  }, skip: Platform.isWindows ? 'folders have no such right there' : null);

  test('without an id of its own, and on the other systems, there is none', () {
    for (final id in [
      '',
      '.',
      '..',
      'app',
      'a/b.c',
      '../org.videolan.vlc',
      'a.b/',
    ]) {
      expect(
        OldPlayerLeftover.on(TargetPlatform.macOS, library: root.path, id: id),
        isNull,
        reason: '"$id"',
      );
    }
    expect(
      OldPlayerLeftover.on(TargetPlatform.iOS, id: 'com.example.app'),
      isNull,
    );
    expect(OldPlayerLeftover.on(TargetPlatform.android), isNull);
    for (final platform in [TargetPlatform.windows, TargetPlatform.linux]) {
      expect(
        OldPlayerLeftover.on(
          platform,
          support: root.path,
          library: root.path,
          id: 'com.example.app',
        ),
        isNull,
      );
    }
  });
}
