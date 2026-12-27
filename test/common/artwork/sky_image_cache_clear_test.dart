import 'dart:io';

import 'package:dio/dio.dart' show Dio;
import 'package:flutter/services.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:skystream/common/artwork/sky_image_cache_manager.dart';

import '../../support/pictures_of.dart';
import '../../support/sqflite_on_host.dart';

/// The size and the clear of the pictures (plan 6F, R7), with files on the disk
/// and the records kept both ways the platforms keep them.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('plugins.flutter.io/path_provider');

  late Directory temp;
  late Directory pictures;

  setUp(() {
    temp = Directory.systemTemp.createTempSync('sky_image_clear_');
    pictures = Directory(p.join(temp.path, 'libCachedImageData'));
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          ..setMockMethodCallHandler(channel, (call) async => temp.path);
    addTearDown(() {
      messenger.setMockMethodCallHandler(channel, null);
      temp.deleteSync(recursive: true);
    });
  });

  String url(int i) => 'https://img.example/$i.jpg';

  Set<String> filesLeft() => {
    if (pictures.existsSync())
      for (final entry in pictures.listSync(recursive: true))
        if (entry is File) p.relative(entry.path, from: pictures.path),
  };

  for (final (name, records) in <(String, CacheInfoRepository Function())>[
    (
      'sqflite',
      () {
        useSqfliteOnHost();
        return CacheObjectProvider(path: p.join(temp.path, 'records.db'));
      },
    ),
    (
      'a JSON file',
      () => JsonCacheInfoRepository.withFile(
        File(p.join(temp.path, 'records.json')),
      ),
    ),
  ]) {
    group('records in $name:', () {
      late CacheInfoRepository repo;
      late SkyImageCacheManager cache;
      late PicturesOf web;

      setUp(() {
        repo = records();
        web = PicturesOf(10);
        cache = SkyImageCacheManager(
          dio: Dio()..httpClientAdapter = web,
          repo: repo,
        );
      });

      Future<void> fetch(int i, {int bytes = 10}) {
        web.bytes = bytes;
        return cache.downloadFile(url(i));
      }

      test('the size is the files\' own, and a clear takes files and records, '
          'and leaves a cache that works', () async {
        expect(await cache.totalBytes(), 0);
        await cache.emptyCache();

        // More than one read of sqflite's records.
        await Future.wait([for (var i = 0; i < 1100; i++) fetch(i)]);
        expect(await cache.totalBytes(), 11000);
        expect(filesLeft(), hasLength(1100));

        await cache.emptyCache();

        expect(filesLeft(), isEmpty);
        expect(await cache.totalBytes(), 0);
        expect(await repo.getAllObjects(), isEmpty);
        expect(await cache.getFileFromCache(url(3)), isNull);

        await fetch(3, bytes: 7);
        final found = await cache.getFileFromCache(url(3));
        expect(await found!.file.length(), 7);
        expect(await cache.totalBytes(), 7);
      });

      test('a file that no record names stays, and one that is gone already '
          'costs nothing', () async {
        await fetch(1);
        await fetch(2);
        final gone = await cache.getFileFromCache(url(2));
        gone!.file.deleteSync();
        File(p.join(pictures.path, 'someone-elses.jpg')).writeAsBytesSync([1]);

        await cache.emptyCache();

        expect(filesLeft(), {'someone-elses.jpg'});
        expect(await repo.getAllObjects(), isEmpty);
      });

      test('a file that cannot be deleted keeps its record and does not keep '
          'the others; the next clear takes it', () async {
        await fetch(1);
        // A folder that nothing can be deleted from.
        final locked = Directory(p.join(pictures.path, 'locked'))..createSync();
        File(p.join(locked.path, 'kept.jpg')).writeAsBytesSync([1, 2, 3]);
        await repo.insert(
          CacheObject(
            url(2),
            relativePath: 'locked/kept.jpg',
            validTill: DateTime(2030),
            length: 3,
          ),
        );
        await fetch(3);
        Process.runSync('chmod', ['500', locked.path]);
        addTearDown(() => Process.runSync('chmod', ['700', locked.path]));

        await expectLater(
          cache.emptyCache(),
          throwsA(isA<FileSystemException>()),
        );
        expect(filesLeft(), {'locked/kept.jpg'});
        expect([for (final o in await repo.getAllObjects()) o.url], [url(2)]);
        expect(await cache.totalBytes(), 3);

        Process.runSync('chmod', ['700', locked.path]);
        await cache.emptyCache();
        expect(filesLeft(), isEmpty);
        expect(await repo.getAllObjects(), isEmpty);
      }, skip: Platform.isWindows);

      test('a picture that is fetched anew while the clear runs keeps its file '
          'and its record', () async {
        final files = _HeldFiles();
        cache = SkyImageCacheManager(
          dio: Dio()..httpClientAdapter = web,
          repo: repo,
          fileSystem: files,
        );
        await fetch(1);
        await fetch(2);
        final before = {
          for (final o in await repo.getAllObjects()) o.url: o.relativePath,
        };

        // The clear has read the records, and its worker hasn't begun.
        files.atClear = () => fetch(1, bytes: 20);
        await cache.emptyCache();

        final after = (await repo.getAllObjects()).single;
        expect(after.url, url(1));
        expect(after.relativePath, isNot(before[url(1)]));
        expect(filesLeft(), {after.relativePath});
        expect(await cache.totalBytes(), 20);
      });
    });
  }
}

/// The platform's files, with a stop where a clear asks for their folder.
final class _HeldFiles extends IOFileSystem {
  _HeldFiles() : super(SkyImageCacheManager.key);

  Future<void> Function()? atClear;

  // Its type is package:file's own File, which the app names nowhere.
  @override
  // ignore: always_declare_return_types
  createFile(String name) async {
    if (name == 'any') {
      final work = atClear;
      atClear = null;
      await work?.call();
    }
    return super.createFile(name);
  }
}
