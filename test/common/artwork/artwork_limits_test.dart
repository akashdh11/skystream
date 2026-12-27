import 'dart:async';
import 'dart:convert' show ChunkedConversionSink;
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:file/local.dart' show LocalFileSystem;
import 'package:file/file.dart'
    as f
    show
        Directory,
        File,
        FileSystem,
        ForwardingFile,
        ForwardingFileSystemEntity,
        Link;
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart'
    show ArtworkTooLarge, kArtworkMaxBytes;
import 'package:path/path.dart' as p;
import 'package:sky_net/sky_net.dart' show createSkyDio;
import 'package:skystream/common/artwork/sky_image_cache_manager.dart';
import 'package:skystream/common/artwork/whole_file_system.dart';
import 'package:skystream/core/logger/app_logger.dart' show talker;

/// What the artwork cache does with a file that is larger than any picture
/// drawn here (`kArtworkMaxBytes`): anybody's repository or add-on names pictures.
/// The server is a real one, on the loopback, for the counting is of what comes
/// out of the client.
void main() {
  late HttpServer server;
  late Dio dio;
  late SkyImageFileService images;
  late Directory folder;

  /// How often the server was asked, and what it answers with.
  var asked = 0;
  late Future<void> Function(HttpRequest request) answer;

  setUp(() async {
    asked = 0;
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) {
      asked++;
      request.response.headers.contentType = ContentType('image', 'png');
      // A client that hangs up ends the answer in an error.
      answer(request).catchError((Object _) {});
    });
    dio = createSkyDio(artworkHttpConfig);
    images = SkyImageFileService(dio: dio);
    folder = Directory.systemTemp.createTempSync('artwork_limits');
    addTearDown(() async {
      dio.close(force: true);
      await server.close(force: true);
      folder.deleteSync(recursive: true);
    });
  });

  String url([String path = 'icon.png']) =>
      'http://127.0.0.1:${server.port}/$path';

  Future<int> lengthOf(FileServiceResponse response) async {
    var length = 0;
    await for (final chunk in response.content) {
      length += chunk.length;
    }
    return length;
  }

  /// Writes [first] to [request] and then zeros until the client hangs up, and
  /// completes then. Over the bare socket, since an `HttpResponse` whose client is
  /// gone takes every byte.
  Future<void> endless(
    HttpRequest request, {
    List<int> first = const [],
  }) async {
    request.response.headers
      ..chunkedTransferEncoding = false
      ..persistentConnection = false;
    final socket = await request.response.detachSocket();
    var isOpen = true;
    void ended([Object? _]) => isOpen = false;
    socket.listen((_) {}, onError: ended, onDone: ended);
    unawaited(socket.done.then(ended, onError: ended));
    socket.add(first);
    final chunk = Uint8List(1 << 16);
    while (isOpen) {
      socket.add(chunk);
      await socket.flush().catchError(ended);
      await Future<void>.delayed(Duration.zero);
    }
    socket.destroy();
  }

  group('a body over 20 MB', () {
    test('is stopped as it comes, when nothing says how long it is, and the '
        'client hangs up', () async {
      final hungUp = Completer<void>();
      answer = (request) => endless(request).whenComplete(hungUp.complete);
      final response = await images.get(url());
      expect(response.contentLength, isNull);
      await expectLater(
        lengthOf(response),
        throwsA(
          isA<ArtworkTooLarge>().having(
            (e) => e.bytes,
            'bytes',
            greaterThan(kArtworkMaxBytes),
          ),
        ),
      );
      await hungUp.future.timeout(const Duration(seconds: 10));
    });

    test('is counted unpacked, whatever length the server names', () async {
      final packed = gzip.encode(Uint8List(kArtworkMaxBytes + 1));
      expect(packed.length, lessThan(100000));
      answer = (request) {
        request.response
          ..headers.set(HttpHeaders.contentEncodingHeader, 'gzip')
          ..contentLength = packed.length
          ..add(packed);
        return request.response.close();
      };
      await expectLater(
        lengthOf(await images.get(url())),
        throwsA(isA<ArtworkTooLarge>()),
      );
    });

    test('is not begun when the server says so', () async {
      final hungUp = Completer<void>();
      answer = (request) {
        request.response.contentLength = kArtworkMaxBytes + 1;
        return endless(request).whenComplete(hungUp.complete);
      };
      await expectLater(
        images.get(url()),
        throwsA(
          isA<ArtworkTooLarge>().having(
            (e) => e.bytes,
            'bytes',
            kArtworkMaxBytes + 1,
          ),
        ),
      );
      await hungUp.future.timeout(const Duration(seconds: 10));
    });

    test('is asked for once a run', () async {
      answer = endless;
      await expectLater(
        lengthOf(await images.get(url())),
        throwsA(isA<ArtworkTooLarge>()),
      );
      await expectLater(images.get(url()), throwsA(isA<ArtworkTooLarge>()));
      expect(asked, 1);
    });

    test('and one of just 20 MB comes whole', () async {
      answer = (request) {
        request.response.add(Uint8List(kArtworkMaxBytes));
        return request.response.close();
      };
      expect(await lengthOf(await images.get(url())), kArtworkMaxBytes);
    });
  });

  group('a body that nobody reads', () {
    for (final (name, status, type, answered) in [
      ('of an error', 404, ContentType('image', 'png'), true),
      ('of a refusal', 503, ContentType.html, true),
      ('of a page where a picture was expected', 200, ContentType.html, false),
    ]) {
      test('$name is not kept, and one without an end is hung up on', () async {
        final hungUp = Completer<void>();
        answer = (request) {
          request.response
            ..statusCode = status
            ..headers.contentType = type;
          return endless(request).whenComplete(hungUp.complete);
        };
        if (answered) {
          final response = await images.get(url());
          expect([response.statusCode, await lengthOf(response)], [status, 0]);
        } else {
          await expectLater(
            images.get(url()),
            throwsA(
              isA<HttpExceptionWithStatus>().having(
                (e) => e.statusCode,
                'statusCode',
                200,
              ),
            ),
          );
        }
        await hungUp.future.timeout(const Duration(seconds: 10));
      });
    }

    test(
      'leaves the connection for the next picture when it is small',
      () async {
        final ports = <int>[];
        answer = (request) {
          ports.add(request.connectionInfo!.remotePort);
          request.response
            ..statusCode = 404
            ..add(Uint8List(60000));
          return request.response.close();
        };
        for (var i = 0; i < 3; i++) {
          await images.get(url('$i.png'));
          // Its last bytes come after the answer.
          await Future<void>.delayed(const Duration(milliseconds: 100));
        }
        expect(ports, hasLength(3));
        expect(ports.toSet(), hasLength(1));
      },
    );
  });

  group('a packed body', () {
    /// Answers with [packed], as gzip.
    void answerPacked(List<int> packed) => answer = (request) {
      expect(request.headers.value(HttpHeaders.acceptEncodingHeader), 'gzip');
      request.response
        ..headers.set(HttpHeaders.contentEncodingHeader, 'gzip')
        ..contentLength = packed.length
        ..add(packed);
      return request.response.close();
    };

    test('comes unpacked', () async {
      final bytes = [for (var i = 0; i < 300000; i++) i * i % 251];
      answerPacked(gzip.encode(bytes));
      final response = await images.get(url());
      expect([
        for (final chunk in await response.content.toList()) ...chunk,
      ], bytes);
      answerPacked(const []);
      expect(await lengthOf(await images.get(url('empty.png'))), 0);
    });

    test('fails when it broke off, or is something else', () async {
      final packed = gzip.encode([for (var i = 0; i < 9000; i++) i * i % 251]);
      answer = (request) async {
        final socket = await request.response.detachSocket(writeHeaders: false);
        socket
          ..write(
            'HTTP/1.1 200 OK\r\nContent-Encoding: gzip\r\n'
            'Content-Length: ${packed.length}\r\n\r\n',
          )
          ..add(packed.sublist(0, packed.length ~/ 2));
        await socket.flush();
        socket.destroy();
      };
      await expectLater(
        lengthOf(await images.get(url('half.png'))),
        throwsA(isA<Exception>()),
      );
      answerPacked([1, 2, 3, 4]);
      await expectLater(
        lengthOf(await images.get(url('other.png'))),
        throwsA(isA<FormatException>()),
      );
    });

    test('in more than one member comes whole', () async {
      answerPacked([
        ...gzip.encode([1, 2, 3]),
        ...gzip.encode([4, 5]),
      ]);
      final response = await images.get(url());
      expect(
        [for (final chunk in await response.content.toList()) ...chunk],
        [1, 2, 3, 4, 5],
      );
    });

    // Else it would hold one of the few places for downloads until the app ends.
    for (final (name, first) in [
      ('ended and goes on', gzip.encode([1, 2, 3])),
      ('is something else', const [1, 2, 3, 4]),
    ]) {
      test('that $name without an end fails, and is hung up on', () async {
        final hungUp = Completer<void>();
        answer = (request) {
          request.response.headers.set(
            HttpHeaders.contentEncodingHeader,
            'gzip',
          );
          return endless(request, first: first).whenComplete(hungUp.complete);
        };
        await expectLater(
          lengthOf(await images.get(url())),
          throwsA(isA<FormatException>()),
        );
        await hungUp.future.timeout(const Duration(seconds: 10));
      });
    }

    // A gzip's head can name a file, and the name ends at the first zero.
    test('that never comes to its content is counted as it comes', () async {
      final many = Uint8List(kArtworkMaxBytes + (1 << 16))
        ..fillRange(10, kArtworkMaxBytes + (1 << 16), 0x61)
        ..setAll(0, const [0x1f, 0x8b, 8, 8, 0, 0, 0, 0, 0, 0xff]);
      final hungUp = Completer<void>();
      answer = (request) {
        request.response.headers.set(HttpHeaders.contentEncodingHeader, 'gzip');
        return endless(request, first: many).whenComplete(hungUp.complete);
      };
      await expectLater(
        lengthOf(await images.get(url())),
        throwsA(isA<ArtworkTooLarge>()),
      );
      await hungUp.future.timeout(const Duration(seconds: 10));
    });

    // 300 MB of nothing are 300 KB, which come in a few reads.
    test('is unpacked a piece at a time', () async {
      final out = <List<int>>[];
      final sink = gzip.encoder.startChunkedConversion(
        ChunkedConversionSink.withCallback(out.addAll),
      );
      final zeros = Uint8List(1 << 20);
      for (var i = 0; i < 300; i++) {
        sink.add(zeros);
      }
      sink.close();
      answerPacked([for (final chunk in out) ...chunk]);
      final before = ProcessInfo.maxRss;
      await expectLater(
        lengthOf(await images.get(url())),
        throwsA(isA<ArtworkTooLarge>()),
      );
      expect(ProcessInfo.maxRss - before, lessThan(100 << 20));
    });
  });

  group('on the disk', () {
    late SkyImageCacheManager cache;

    setUp(() {
      cache = SkyImageCacheManager(
        dio: dio,
        repo: JsonCacheInfoRepository.withFile(
          File(p.join(folder.path, 'records.json')),
        ),
        fileSystem: WholeFileSystem(
          _In(Directory(p.join(folder.path, 'files'))),
        ),
      );
      addTearDown(cache.dispose);
    });

    List<File> files() => [
      for (final entry in Directory(p.join(folder.path, 'files')).listSync())
        entry as File,
    ];

    Future<List<FileResponse>> load() => cache.getFileStream(url()).toList();

    test('nothing is left of a download that was stopped, or that broke '
        'off', () async {
      answer = endless;
      await expectLater(load(), throwsA(isA<ArtworkTooLarge>()));
      expect(files(), isEmpty);
      final half = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(half.close);
      half.listen((socket) async {
        socket.write(
          'HTTP/1.1 200 OK\r\ncontent-type: image/png\r\n'
          'content-length: 100\r\n\r\nhalf',
        );
        await socket.flush();
        socket.destroy();
      });
      await expectLater(
        cache.getFileStream('http://127.0.0.1:${half.port}/a.png').toList(),
        throwsA(isNot(isA<ArtworkTooLarge>())),
      );
      expect(files(), isEmpty);
    });

    test('a picture whose refresh is too large stays, and is refreshed no '
        'more', () async {
      answer = (request) {
        request.response
          // Stale at once: each load asks for it again.
          ..headers.set(HttpHeaders.cacheControlHeader, 'no-cache')
          ..add([1, 2, 3]);
        return request.response.close();
      };
      await load();
      final before = files().single.path;
      answer = endless;
      for (var i = 0; i < 3; i++) {
        final file = (await load()).single as FileInfo;
        expect(await file.file.readAsBytes(), [1, 2, 3]);
      }
      expect([files().single.path, asked], [before, 2]);
    });

    test(
      'a file is there whole or not at all, and else like any other',
      () async {
        final name = await WholeFileSystem(
          _In(Directory(p.join(folder.path, 'files'))),
        ).createFile('a.png');
        Stream<List<int>> bytes({required bool breaksOff}) async* {
          yield [1, 2];
          if (breaksOff) throw const SocketException('gone');
          yield [3];
        }

        await expectLater(
          bytes(breaksOff: true).pipe(name.openWrite()),
          throwsA(isA<SocketException>()),
        );
        expect(name.existsSync(), isFalse);
        await bytes(breaksOff: false).pipe(name.openWrite());
        expect(
          [await name.length(), await name.readAsBytes(), name.parent.path],
          [
            3,
            [1, 2, 3],
            p.join(folder.path, 'files'),
          ],
        );
        await name.delete();
        expect(name.existsSync(), isFalse);
      },
    );

    // Windows deletes no file that is still open.
    test('a piece that can\'t go at once goes a moment later', () async {
      final held = _Held(await _In(folder).createFile('b.png'), refusals: 2);
      final name = await WholeFileSystem(_One(held)).createFile('b.png');
      await expectLater(
        Stream<List<int>>.error(const SocketException('gone'))
            .pipe(name.openWrite()),
        throwsA(isA<SocketException>()),
      );
      expect([held.asked, held.delegate.existsSync()], [3, false]);
    });
  });

  test('a refused picture is told once for each host, with no more of its '
      'address, and for 20 hosts at most', () {
    final cache = SkyImageCacheManager.storedIn(
      repo: NonStoringObjectProvider(),
      fileSystem: MemoryCacheSystem(),
      fileService: images,
    );
    talker.cleanHistory();
    const why = ArtworkTooLarge.pixels(64000000);
    cache
      ..artworkRefused('https://img.example/first/a.png?b=second', why)
      ..artworkRefused('https://img.example/third/c.png', why);
    List<String?> told() => [for (final entry in talker.history) entry.message];
    expect(told(), [
      'Artwork from img.example is too large and is not shown: '
          'ArtworkTooLarge(pixels: 64000000)',
    ]);
    for (var i = 0; i < 100; i++) {
      cache.artworkRefused('https://img$i.example/a.png', why);
    }
    expect(told(), hasLength(20));
  });
}

/// A file system that has one file.
class _One implements FileSystem {
  _One(this.file);

  final f.File file;

  @override
  Future<f.File> createFile(String name) async => file;
}

/// A file that can't be deleted the first times.
class _Held extends f.ForwardingFileSystemEntity<f.File, File>
    with f.ForwardingFile {
  _Held(this.delegate, {required this.refusals});

  @override
  final f.File delegate;
  final int refusals;
  int asked = 0;

  @override
  f.FileSystem get fileSystem => delegate.fileSystem;

  @override
  f.File wrapFile(File delegate) => fileSystem.file(delegate.path);

  @override
  f.Directory wrapDirectory(Directory delegate) =>
      fileSystem.directory(delegate.path);

  @override
  f.Link wrapLink(Link delegate) => fileSystem.link(delegate.path);

  @override
  Future<f.File> delete({bool recursive = false}) async {
    if (asked++ < refusals) throw const FileSystemException('open');
    return wrapFile(await delegate.delete(recursive: recursive) as File);
  }
}

/// The files of [folder], as the platform's file system of the cache has them.
class _In implements FileSystem {
  _In(this.folder);

  final Directory folder;

  @override
  Future<f.File> createFile(String name) async {
    folder.createSync(recursive: true);
    return const LocalFileSystem().directory(folder.path).childFile(name);
  }
}
