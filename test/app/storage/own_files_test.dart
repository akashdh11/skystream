/// What a Factory Reset deletes by hand, on every system but Android (plan 6F,
/// Task 6F-9b), in real folders.
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart' show TargetPlatform;
import 'package:flutter/services.dart' show MethodChannel;
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:skystream/app/storage/own_files.dart';

const LeftFiles _nothing = (vital: false, v2Boxes: false, names: '');

void main() {
  late Directory root;
  late Directory support;
  late Directory cache;
  late Directory temp;

  /// Writes a file at [path] below [folder].
  File put(Directory folder, String path, [String text = 'x']) =>
      File(p.join(folder.path, path))
        ..createSync(recursive: true)
        ..writeAsStringSync(text);

  /// The files below [folder].
  Set<String> filesIn(Directory folder) => {
    if (folder.existsSync())
      for (final entry in folder.listSync(recursive: true, followLinks: false))
        if (entry is! Directory) p.relative(entry.path, from: folder.path),
  };

  /// Lets nothing in [folder] be deleted, or lets it again.
  void lock(Directory folder, {bool locked = true, String as = '555'}) =>
      Process.runSync('chmod', [locked ? as : '755', folder.path]);

  setUp(() {
    root = Directory.systemTemp.createTempSync('sky_own_files_');
    support = Directory(p.join(root.path, 'support'))..createSync();
    cache = Directory(p.join(root.path, 'cache'))..createSync();
    temp = Directory(p.join(root.path, 'temp'))..createSync();
    addTearDown(() {
      Process.runSync('chmod', ['-R', 'u+rwx', root.path]);
      root.deleteSync(recursive: true);
    });
  });

  OwnFiles files({List<String> elsewhere = const []}) => OwnFiles(
    support: support.path,
    cache: cache.path,
    sharedTemp: temp.path,
    elsewhere: elsewhere,
  );

  test('everything in the two folders goes but how a second start finds the '
      "first one, and the reset's note", () async {
    for (final name in [
      'instance.lock',
      'focus.request',
      'factory_reset.json',
      'skystream.db',
      'skystream.db-wal',
      'skystream_preferences.json',
      'skystream_preferences.json.new',
      'shared_preferences.json',
      'favorites.hive',
      'diagnostics/app.log',
      'extensions/cloudstream/a/b.cs3',
      'something nobody has named',
    ]) {
      put(support, name);
    }
    put(cache, 'update/update.apk');
    put(cache, 'loader');
    // A link goes, and what it leads to stays.
    final outside = put(temp, 'film.mkv');
    Link(p.join(support.path, 'film')).createSync(outside.path);

    expect(await deleteFiles(files()), _nothing);
    expect(filesIn(support), {
      'instance.lock',
      'focus.request',
      'factory_reset.json',
    });
    expect(cache.listSync(), isEmpty);
    expect(outside.existsSync(), isTrue);
  });

  test("of the shared temporary folder only the pictures go that the app's "
      'records name', () async {
    put(
      support,
      'libCachedImageData.json',
      jsonEncode([
        {'relativePath': 'ours.jpg'},
        {'relativePath': '../film.mkv'},
        {'relativePath': '..'},
        {'relativePath': '.'},
        {'relativePath': ''},
        {'url': 'https://a.example/1'},
        'no record',
      ]),
    );
    put(temp, 'libCachedImageData/ours.jpg');
    put(temp, 'libCachedImageData/of another app.jpg');
    put(temp, 'film.mkv');
    await deleteFiles(files());
    expect(filesIn(temp), {
      'film.mkv',
      p.join('libCachedImageData', 'of another app.jpg'),
    });
  });

  test('records that are broken name nothing, and go', () async {
    put(support, 'libCachedImageData.json', '{');
    put(temp, 'libCachedImageData/a.jpg');
    expect((await deleteFiles(files())).vital, isFalse);
    expect(filesIn(support), isEmpty);
    expect(filesIn(temp), hasLength(1));
  });

  test("the web views' folders go, a file among them, and one that isn't there "
      'is no harm', () async {
    final pages = Directory(p.join(root.path, 'WebKit'))..createSync();
    put(pages, 'a/b');
    final cookies = put(root, 'app.binarycookies');
    await deleteFiles(
      files(
        elsewhere: [pages.path, cookies.path, p.join(root.path, 'nothing')],
      ),
    );
    expect([pages.existsSync(), cookies.existsSync()], [false, false]);
  });

  group('what cannot go', () {
    for (final (name, vital, v2Boxes) in [
      ('skystream.db', true, false),
      ('skystream.db-wal', true, false),
      ('skystream-${'1' * 32}.db', true, false),
      ('flutter_secure_storage.dat', false, false),
      ('flutter_secure_storage.dat.kept', true, false),
      ('skystream_preferences.json', true, false),
      ('skystream_preferences.json.new', true, false),
      ('shared_preferences.json', true, false),
      ('favorites.hive', false, true),
      ('favorites.hivec', false, true),
      ('favorites.hive.corrupt-12', false, true),
      ('favorites.lock', false, false),
    ]) {
      test('$name: vital $vital, v2 $v2Boxes', () async {
        put(support, name);
        lock(support);
        expect(await deleteFiles(files()), (
          vital: vital,
          v2Boxes: v2Boxes,
          names: name,
        ));
      });
    }

    test('of what always stays nothing is said', () async {
      put(support, 'instance.lock');
      lock(support);
      expect(await deleteFiles(files()), _nothing);
    });

    test('doesn\'t keep what lies beside it', () async {
      final held = Directory(p.join(support.path, 'extensions', 'held'));
      put(held, 'a.cs3');
      put(support, 'extensions/free/b.cs3');
      put(support, 'skystream.db');
      put(cache, 'c');
      lock(held);
      expect(await deleteFiles(files()), (
        vital: false,
        v2Boxes: false,
        names: 'extensions',
      ));
      expect(filesIn(support), {p.join('extensions', 'held', 'a.cs3')});
      expect(filesIn(cache), isEmpty);
    });

    test('is tried again until it is free', () async {
      put(support, 'skystream.db');
      lock(support);
      Future<void>.delayed(
        const Duration(milliseconds: 60),
        () => lock(support, locked: false),
      ).ignore();
      expect(
        await deleteFiles(
          files(),
          patience: const Duration(seconds: 10),
          pause: const Duration(milliseconds: 20),
        ),
        _nothing,
      );
      expect(filesIn(support), isEmpty);
    });

    test('is given up when the time is over', () async {
      put(support, 'skystream.db');
      lock(support);
      expect(
        (await deleteFiles(
          files(),
          patience: const Duration(milliseconds: 50),
          pause: const Duration(milliseconds: 20),
        )).vital,
        isTrue,
      );
    });

    test('a folder that nobody can look into may hold anything', () async {
      put(support, 'skystream.db');
      lock(support, as: '000');
      expect((await deleteFiles(files())).vital, isTrue);
    });
  }, skip: Platform.isWindows ? 'it locks folders by chmod' : null);

  test('folders that are not there are empty', () async {
    support.deleteSync();
    cache.deleteSync();
    expect(await deleteFiles(files()), _nothing);
  });

  test(
    'one folder for both is gone through once, and keeps its note',
    () async {
      put(support, 'factory_reset.json');
      put(support, 'skystream.db');
      await deleteFiles(OwnFiles(support: support.path, cache: support.path));
      expect(filesIn(support), {'factory_reset.json'});
    },
  );

  group('the folders of', () {
    /// What the system says, by the name of the question. A question that isn't
    /// here fails, as for a cache folder that belongs to somebody else.
    late Map<String, String> says;

    const id = 'dev.akash.skystream';

    // path_provider asks nobody for the library folder on other systems.
    final onApple = Platform.isMacOS ? null : 'needs a Mac';

    setUp(() {
      TestWidgetsFlutterBinding.ensureInitialized();
      says = {
        'getApplicationCacheDirectory': '/me/caches/$id',
        'getLibraryDirectory': '/me/Library',
        'getTemporaryDirectory': '/tmp',
      };
      const channel = MethodChannel('plugins.flutter.io/path_provider');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            ..setMockMethodCallHandler(
              channel,
              (call) async =>
                  says[call.method] ??
                  (throw FileSystemException('no', call.method)),
            );
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    });

    Future<OwnFiles> on(
      TargetPlatform platform, {
      String support = '/me/$id',
    }) => OwnFiles.ofThisDevice(Directory(support), platform);

    test('a Mac bear its id, also below a folder named Containers', () async {
      final own = await on(
        TargetPlatform.macOS,
        support: '/Containers/me/Library/Application Support/$id',
      );
      expect(own.cache, '/me/caches/$id');
      expect(own.sharedTemp, isNull);
      expect(own.elsewhere, isNotEmpty);
      expect(own.elsewhere.map(p.basename), everyElement(startsWith(id)));
    }, skip: onApple);

    test('an iPhone are all its own', () async {
      says['getApplicationCacheDirectory'] = '/me/Library/Caches';
      final own = await on(
        TargetPlatform.iOS,
        support: '/me/Library/Application Support',
      );
      expect(own.cache, '/me/Library/Caches');
      expect(own.sharedTemp, isNull);
      expect(own.elsewhere, [
        '/me/Library/WebKit',
        '/me/Library/Cookies',
        '/me/Library/HTTPStorages',
      ]);
    }, skip: onApple);

    for (final platform in [TargetPlatform.linux, TargetPlatform.windows]) {
      test('${platform.name} have a temporary one that is shared', () async {
        final own = await on(platform);
        expect([own.support, own.cache], ['/me/$id', '/me/caches/$id']);
        expect(own.sharedTemp, '/tmp');
        expect(own.elsewhere, [
          if (platform == TargetPlatform.windows)
            OwnFiles.windowsPages('/me/caches/$id'),
        ]);
      });
    }

    for (final platform in [
      TargetPlatform.macOS,
      TargetPlatform.linux,
      TargetPlatform.windows,
    ]) {
      test(
        "${platform.name}: the folder of all apps isn't the app's",
        () async {
          await expectLater(
            on(platform, support: '/me/Library/Application Support'),
            throwsStateError,
          );
          says['getApplicationCacheDirectory'] = '/me/Library/Caches';
          final own = await on(platform);
          expect(own.cache, isNull);
          expect(
            own.elsewhere.where((path) => path.contains('WebView2')),
            isEmpty,
          );
          await on(platform, support: '/me/SkyStream Preview');
        },
      );
    }

    for (final platform in TargetPlatform.values) {
      test(
        '${platform.name}: one that can\'t be had keeps no reset from getting '
        'through',
        () async {
          says = {};
          final ours = Directory(p.join(support.path, id))..createSync();
          put(ours, 'skystream.db');
          final own = await on(platform, support: ours.path);
          expect([own.cache, own.sharedTemp, ...own.elsewhere], [null, null]);
          expect(await deleteFiles(own), _nothing);
          expect(filesIn(ours), isEmpty);
        },
      );
    }
  });

  test('it works away from the UI isolate', () async {
    put(support, 'skystream.db');
    expect(await files().delete(), _nothing);
    expect(filesIn(support), isEmpty);
  });

  test("the web views' folders: all of an app's own, and by its id where the "
      "folder is the person's", () {
    expect(OwnFiles.applePages(library: '/L', id: 'a.b', isOwn: true), [
      '/L/WebKit',
      '/L/Cookies',
      '/L/HTTPStorages',
    ]);
    expect(OwnFiles.applePages(library: '/L', id: 'a.b', isOwn: false), [
      '/L/WebKit/a.b',
      '/L/WebKit/a.b.binarycookies',
      '/L/Cookies/a.b',
      '/L/Cookies/a.b.binarycookies',
      '/L/HTTPStorages/a.b',
      '/L/HTTPStorages/a.b.binarycookies',
    ]);
    expect(
      OwnFiles.windowsPages('/Local/company/SkyStream'),
      '/Local/SkyStream/WebView2',
    );
  });
}
