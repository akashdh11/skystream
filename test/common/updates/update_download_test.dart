// The file of a newer version: fetched, checked, kept, known again and handed
// over (plan 6F, ruling R16), over real files.
import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' show sha256;
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:skystream/common/app_info/app_version.dart'
    show keptAppVersionProvider;
import 'package:skystream/common/net/net_providers.dart' show skyDioProvider;
import 'package:skystream/common/updates/release.dart';
import 'package:skystream/common/updates/update_download.dart';
import 'package:skystream/common/updates/update_folder.dart';

/// Sends what [answer] makes, and counts the questions.
final class _GitHub implements HttpClientAdapter {
  late Stream<Uint8List> Function() answer;
  int status = 200;
  int? length;
  int asked = 0;

  /// The `Range` of each question, null for the whole file.
  final List<String?> ranges = [];

  /// Set, it answers in place of the rest.
  ResponseBody Function(int from)? reply;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    asked++;
    final range = options.headers['Range'] as String?;
    ranges.add(range);
    if (reply case final reply?) {
      return reply(int.parse(range?.split(RegExp('[=-]'))[1] ?? '0'));
    }
    return ResponseBody(
      answer(),
      status,
      headers: {
        if (length != null) Headers.contentLengthHeader: ['$length'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

/// 200,000 bytes, more than the worker reads at once.
final _bytes = Uint8List.fromList([
  for (var i = 0; i < 200000; i++) (i * 7 + i ~/ 251) & 0xff,
]);

/// What the release says of a file, by default the truth about [_bytes].
ReleaseFile _file({int? size = 200000, String? sum = 'its own'}) => ReleaseFile(
  name: 'skystream-android-universal-3.1.0.apk',
  address: Uri.parse('https://github.example/a.apk'),
  size: size,
  sha256: sum == 'its own' ? '${sha256.convert(_bytes)}' : sum,
);

void main() {
  late Directory root;
  late Directory cache;
  late Directory documents;
  late _GitHub github;

  setUp(() {
    root = Directory.systemTemp.createTempSync('sky_update_');
    addTearDown(() => root.deleteSync(recursive: true));
    cache = Directory(p.join(root.path, 'cache'))..createSync();
    documents = Directory(p.join(root.path, 'app_flutter'))..createSync();
    github = _GitHub()
      ..length = _bytes.length
      ..answer = () => Stream.fromIterable([
        Uint8List.sublistView(_bytes, 0, 90000),
        Uint8List.sublistView(_bytes, 90000),
      ]);
  });

  List<String> kept() => [
    for (final entry in cache.listSync(recursive: true))
      if (entry is File) p.relative(entry.path, from: cache.path),
  ]..sort();

  /// A start of the app at version [own], over the same folders.
  ProviderContainer start({
    String own = '3.0.0 +120',
    Future<InstallAnswer> Function(File file)? installer,
    Future<Directory> Function()? folder,
  }) {
    final app = ProviderContainer(
      overrides: [
        keptAppVersionProvider.overrideWith((ref) async => own),
        updateFolderProvider.overrideWithValue(
          UpdateFolder(
            folder ?? () async => cache,
            leftByV2: () async => documents,
          ),
        ),
        updateInstallerProvider.overrideWithValue(
          installer ?? (_) async => InstallAnswer.begun,
        ),
        skyDioProvider.overrideWith((ref) {
          final dio = Dio()..httpClientAdapter = github;
          ref.onDispose(dio.close);
          return dio;
        }),
      ],
    );
    addTearDown(app.dispose);
    return app;
  }

  UpdateDownload download(ProviderContainer app) =>
      app.read(updateDownloadProvider.notifier)
        ..pauses = List.filled(3, Duration.zero);

  /// What a start finds, once it has looked.
  Future<UpdateFile> found(ProviderContainer app) async {
    await download(app).whenLooked();
    return app.read(updateDownloadProvider);
  }

  test('a file is fetched, checked, and kept under a name of ours', () async {
    final app = start();
    final states = <UpdateFile>[];
    app.listen(updateDownloadProvider, (_, now) => states.add(now));

    await download(app).fetch('v3.1.0', _file());

    expect(states, [
      const UpdateFileComing('v3.1.0', 0),
      const UpdateFileComing('v3.1.0', 45),
      const UpdateFileComing('v3.1.0', 100),
      isA<UpdateFileReady>().having((ready) => ready.tag, 'tag', 'v3.1.0'),
    ]);
    final ready = states.last as UpdateFileReady;
    expect(ready.file.readAsBytesSync(), _bytes);
    expect(kept(), ['update/update.apk', 'update/update.json']);
  });

  test('a fault is told once its part is gone, so that a press on Retry finds '
      'nothing on its way', () async {
    final clearing = Completer<void>();
    var asked = 0;
    final app = start(
      folder: () async {
        // For the look at the start, for the new part, and to clear it.
        if (++asked == 3) await clearing.future;
        return cache;
      },
    );
    final first = download(app).fetch('v3.1.0', _file(sum: 'another'));
    while (asked < 3) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    await pumpEventQueue();
    expect(app.read(updateDownloadProvider), isA<UpdateFileComing>());
    clearing.complete();
    await first;
    expect(app.read(updateDownloadProvider), isA<UpdateFileFailed>());
    expect(kept(), isEmpty);
    await download(app).fetch('v3.1.0', _file());
    expect(github.asked, 2);
    expect(app.read(updateDownloadProvider), isA<UpdateFileReady>());
  });

  test(
    'its state changes when the percent does, not with every piece',
    () async {
      github.answer = () => Stream.fromIterable([
        for (var at = 0; at < _bytes.length; at += 500)
          Uint8List.sublistView(_bytes, at, at + 500),
      ]);
      final app = start();
      var changes = 0;
      app.listen(updateDownloadProvider, (_, _) => changes++);

      await download(app).fetch('v3.1.0', _file());

      expect(changes, 102, reason: '0 to 100, and ready');
    },
  );

  test('a second ask while it comes joins the first, and one for a file that '
      'is there fetches nothing', () async {
    final app = start();
    await Future.wait([
      download(app).fetch('v3.1.0', _file()),
      download(app).fetch('v3.1.0', _file()),
    ]);
    await download(app).fetch('v3.1.0', _file());

    expect(github.asked, 1);
    expect(app.read(updateDownloadProvider), isA<UpdateFileReady>());
  });

  test('without a size from anybody nobody claims a percent', () async {
    github.length = null;
    final app = start();
    final states = <UpdateFile>[];
    app.listen(updateDownloadProvider, (_, now) => states.add(now));

    await download(app).fetch('v3.1.0', _file(size: null, sum: null));

    expect(states, [
      const UpdateFileComing('v3.1.0', 0),
      const UpdateFileComing('v3.1.0', null),
      isA<UpdateFileReady>(),
    ]);
  });

  group('a download that breaks off', () {
    /// The file from [from] on, broken off at [to] when that is given, as a
    /// server that knows parts sends it, or [whole] from one that doesn't.
    ResponseBody part(int from, {int? to, bool whole = false}) {
      final start = whole ? 0 : from;
      return ResponseBody(
        () async* {
          yield Uint8List.sublistView(_bytes, start, to);
          if (to != null) throw const HttpException('Connection closed');
        }(),
        start == 0 ? 200 : 206,
        headers: {
          Headers.contentLengthHeader: ['${_bytes.length - start}'],
          if (start > 0)
            'content-range': ['bytes $start-199999/${_bytes.length}'],
        },
      );
    }

    Future<List<int?>> percents(ProviderContainer app) async {
      final seen = <int?>[];
      app.listen(updateDownloadProvider, (_, now) {
        if (now is UpdateFileComing) seen.add(now.percent);
      });
      await download(app).fetch('v3.1.0', _file());
      return seen;
    }

    test('goes on where it was', () async {
      final ends = [90000, 140000, null];
      github.reply = (from) => part(from, to: ends.removeAt(0));
      final app = start();

      expect(await percents(app), [0, 45, 70, 100]);
      final ready = app.read(updateDownloadProvider) as UpdateFileReady;
      expect(ready.file.readAsBytesSync(), _bytes);
      expect(github.ranges, [null, 'bytes=90000-', 'bytes=140000-']);
    });

    test('begins again where the server sends everything', () async {
      final ends = [90000, null];
      github.reply = (from) => part(from, to: ends.removeAt(0), whole: true);
      final app = start();

      await percents(app);
      final ready = app.read(updateDownloadProvider) as UpdateFileReady;
      expect(ready.file.readAsBytesSync(), _bytes);
    });

    test('is over when three tries in a row bring nothing more', () async {
      github.reply = (from) => from == 0
          ? part(0, to: 90000)
          : throw DioException.connectionError(
              requestOptions: RequestOptions(),
              reason: 'no route',
            );
      final app = start();
      await percents(app);

      final end = app.read(updateDownloadProvider) as UpdateFileFailed;
      expect(end.why, UpdateFileProblem.noNetwork);
      expect(github.asked, 4);
      expect(kept(), isEmpty);
    });

    test('is over when every try breaks off at the same place', () async {
      github.reply = (from) => part(from, to: 90000, whole: true);
      final app = start();
      await percents(app);

      expect(app.read(updateDownloadProvider), isA<UpdateFileFailed>());
      expect(github.asked, 4);
      expect(kept(), isEmpty);
    });

    test('is asked for once where nothing came at all', () async {
      github.reply = (_) => throw DioException.connectionError(
        requestOptions: RequestOptions(),
        reason: 'no route',
      );
      final app = start();
      await percents(app);
      expect(github.asked, 1);
    });

    test('is not asked for again when the device is full', () async {
      github.reply = (_) => ResponseBody(() async* {
        yield Uint8List.sublistView(_bytes, 0, 90000);
        throw const FileSystemException(
          'write',
          '',
          OSError('No space left', 28),
        );
      }(), 200);
      final app = start();
      await percents(app);
      expect(github.asked, 1);
    });
  });

  group('a file that does not come whole leaves nothing behind:', () {
    Future<UpdateFileFailed> failed(ReleaseFile file) async {
      final app = start();
      await download(app).fetch('v3.1.0', file);
      expect(kept(), isEmpty);
      return app.read(updateDownloadProvider) as UpdateFileFailed;
    }

    test('another size than the release says', () async {
      expect(
        (await failed(_file(size: 200001))).why,
        UpdateFileProblem.damaged,
      );
    });

    test('another sum', () async {
      expect(
        (await failed(_file(sum: '0' * 64))).why,
        UpdateFileProblem.damaged,
      );
    });

    test('the network goes half way', () async {
      github.answer = () async* {
        yield Uint8List.sublistView(_bytes, 0, 90000);
        throw const HttpException('Connection closed while receiving data');
      };
      expect((await failed(_file())).why, UpdateFileProblem.stopped);
    });

    test('GitHub has no such file', () async {
      github.status = 404;
      expect((await failed(_file())).why, UpdateFileProblem.stopped);
    });

    test('there is no network', () async {
      github.answer = () => throw DioException.connectionError(
        requestOptions: RequestOptions(),
        reason: 'no route',
      );
      expect((await failed(_file())).why, UpdateFileProblem.noNetwork);
    });

    test('the device is full, and says how much it needs', () async {
      github.answer = () => Stream.error(
        const FileSystemException('write', '', OSError('No space left', 28)),
      );
      final end = await failed(_file());
      expect(end.why, UpdateFileProblem.noRoom);
      expect(end.size, 200000);
    });

    test('and it can be tried again', () async {
      github.status = 503;
      final app = start();
      await download(app).fetch('v3.1.0', _file());
      expect(app.read(updateDownloadProvider), isA<UpdateFileFailed>());

      github.status = 200;
      await download(app).fetch('v3.1.0', _file());
      expect(app.read(updateDownloadProvider), isA<UpdateFileReady>());
    });
  });

  group('the next start', () {
    setUp(() async {
      final app = start();
      await download(app).fetch('v3.1.0', _file());
      app.dispose();
    });

    test('knows the file again: the system may end the app as a person lets it '
        'install others', () async {
      final app = start();
      expect(
        await found(app),
        isA<UpdateFileReady>().having((ready) => ready.tag, 'tag', 'v3.1.0'),
      );
      expect(await download(app).install('v3.1.0'), InstallAnswer.begun);
      expect(github.asked, 1);
    });

    test('deletes it once it is installed', () async {
      expect(await found(start(own: '3.1.0 +130')), const NoUpdateFile());
      expect(kept(), isEmpty);
    });

    test('deletes one that is not as it was kept', () async {
      File(p.join(cache.path, 'update/update.apk')).writeAsBytesSync([1, 2]);
      expect(await found(start()), const NoUpdateFile());
      expect(kept(), isEmpty);
    });

    test('deletes one whose note is cut off', () async {
      File(p.join(cache.path, 'update/update.json')).writeAsStringSync('{"t');
      expect(await found(start()), const NoUpdateFile());
      expect(kept(), isEmpty);
    });

    test('puts a newer release in its place', () async {
      final app = start();
      await download(app).fetch('v3.2.0', _file());
      expect(
        app.read(updateDownloadProvider),
        isA<UpdateFileReady>().having((ready) => ready.tag, 'tag', 'v3.2.0'),
      );
      expect(github.asked, 2);
      expect(kept(), ['update/update.apk', 'update/update.json']);
    });
  });

  test('a start deletes a part that was left', () async {
    File(p.join(cache.path, 'update/update.part'))
      ..createSync(recursive: true)
      ..writeAsBytesSync([1, 2, 3]);
    expect(await found(start()), const NoUpdateFile());
    expect(kept(), isEmpty);
  });

  test(
    "a start deletes v2's files in Documents, and nothing else there",
    () async {
      for (final name in [
        'skystream-android-arm64-v8a-2.8.0.apk',
        'skystream-android-universal-2.9.0.apk',
        'other.apk',
        'streams.hive',
      ]) {
        File(p.join(documents.path, name)).writeAsStringSync('x');
      }
      await found(start());
      expect([
        for (final entry in documents.listSync()) p.basename(entry.path),
      ], unorderedEquals(['other.apk', 'streams.hive']));
    },
  );

  test('a file the system took away can be fetched again', () async {
    final app = start();
    await download(app).fetch('v3.1.0', _file());
    cache.listSync().single.deleteSync(recursive: true);

    expect(await download(app).install('v3.1.0'), InstallAnswer.gone);
    expect(app.read(updateDownloadProvider), const NoUpdateFile());
  });

  test(
    'only the file of the release that was asked for is installed',
    () async {
      var installed = 0;
      final app = start(
        installer: (_) async {
          installed++;
          return InstallAnswer.begun;
        },
      );
      await download(app).fetch('v3.1.0', _file());
      expect(await download(app).install('v3.2.0'), InstallAnswer.gone);
      expect(installed, 0);
      expect(app.read(updateDownloadProvider), isA<UpdateFileReady>());
      expect(await download(app).install('v3.1.0'), InstallAnswer.begun);
    },
  );

  test('a person who does not allow it keeps the file', () async {
    final app = start(installer: (_) async => InstallAnswer.notAllowed);
    await download(app).fetch('v3.1.0', _file());

    expect(await download(app).install('v3.1.0'), InstallAnswer.notAllowed);
    expect(app.read(updateDownloadProvider), isA<UpdateFileReady>());
  });

  test('an installer that fails is an answer', () async {
    final app = start(installer: (_) => throw StateError('no plugin'));
    await download(app).fetch('v3.1.0', _file());
    expect(await download(app).install('v3.1.0'), InstallAnswer.refused);
  });

  test(
    '"Clear cache" counts and empties it, but leaves one on its way',
    () async {
      final app = start();
      final folder = app.read(updateFolderProvider);
      final rest = Completer<void>();
      github.answer = () async* {
        yield Uint8List.sublistView(_bytes, 0, 90000);
        await rest.future;
        yield Uint8List.sublistView(_bytes, 90000);
      };
      final half = Completer<void>();
      app.listen(updateDownloadProvider, (_, now) {
        if (now == const UpdateFileComing('v3.1.0', 45)) half.complete();
      });
      final fetching = download(app).fetch('v3.1.0', _file());
      await half.future;

      await folder.clear();
      expect(await folder.totalBytes(), 90000);
      rest.complete();
      await fetching;
      expect(app.read(updateDownloadProvider), isA<UpdateFileReady>());
      expect(await folder.totalBytes(), greaterThan(200000));

      await folder.clear();
      expect(await folder.totalBytes(), 0);
      expect(app.read(updateDownloadProvider), const NoUpdateFile());
    },
  );

  test('a download whose app is gone changes nothing any more', () async {
    final rest = Completer<void>();
    github.answer = () async* {
      yield Uint8List.sublistView(_bytes, 0, 90000);
      await rest.future;
      yield Uint8List.sublistView(_bytes, 90000);
    };
    final app = start();
    final half = Completer<void>();
    app.listen(updateDownloadProvider, (_, now) {
      if (now == const UpdateFileComing('v3.1.0', 45)) half.complete();
    });
    final fetching = download(app).fetch('v3.1.0', _file());
    await half.future;

    app.dispose();
    rest.complete();
    await fetching;

    expect(kept(), isNot(contains('update/update.apk')));
  });
}
