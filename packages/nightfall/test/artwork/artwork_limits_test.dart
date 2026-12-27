import 'dart:async';
import 'dart:convert' show ascii, base64Decode;
import 'dart:io' as io show zlib;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:file/file.dart' show File, FileSystemException;
import 'package:flutter/foundation.dart'
    show TargetPlatform, debugDefaultTargetPlatformOverride;
import 'package:flutter/widgets.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart'
    show FileResponse;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/src/artwork/artwork_limits.dart';
import 'package:nightfall/src/artwork/nf_artwork_image.dart'
    show NfArtworkImage;

import '../support/artwork_fixtures.dart';
import '../support/fake_cache_manager.dart';

/// Anybody's repository or add-on names pictures, and one of 8,000 × 8,000 pixels
/// can lie in a file of 8 KB. These are plain tests, in real time: they wait for
/// files and for the engine.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  tearDown(() => PaintingBinding.instance.imageCache.clear());

  group('a picture that is too large', () {
    test(
      'of 8,000 × 8,000 pixels is refused by its head, and its file goes out '
      'of the cache',
      () async {
        final log = <String>[];
        final cache = _Cache({_url: await writeTemp(_png(8000, 8000))});
        final outcome = await _outcome(_Watched(_url, cache, log: log));
        expect(
          [outcome, log, cache.removed],
          [
            isA<ArtworkTooLarge>().having((e) => e.pixels, 'pixels', 64000000),
            isEmpty,
            [_url],
          ],
        );
      },
    );

    test('is one of more than 25 megapixels', () async {
      for (final (height, refused) in [(5000, false), (5001, true)]) {
        final outcome = await _outcome(
          _Watched(
            _url,
            _Cache({
              _url: await writeTemp(_avif([_ispe(5000, height)])),
            }),
            as: await _codec(),
          ),
        );
        expect(
          outcome,
          refused ? isA<ArtworkTooLarge>() : isA<ui.Image>(),
          reason: '5000 × $height',
        );
      }
    });

    // A decoder takes each for what its first bytes say, or finds a size that the
    // head doesn't name, and would have the whole of it in memory by then.
    test('is one that keeps its size to itself, or passes for another '
        'kind', () async {
      final jpeg = base64Decode(_turnedJpeg);
      for (final (name, bytes) in [
        ('an AVIF with no size', _avif([])),
        (
          'one of more boxes than are looked at',
          [
            ..._avif([]),
            for (var i = 0; i < 10000; i++) ..._box('free', const []),
            ..._avif([_ispe(8000, 8000)]),
          ],
        ),
        (
          'a small size, and a large one behind so many',
          _avif([
            ..._ispe(30, 20),
            for (var i = 0; i < 10000; i++) ..._box('free', const []),
            ..._ispe(8000, 8000),
          ]),
        ),
        (
          'a JPEG whose first part has the letters',
          [
            ...jpeg.sublist(0, 2),
            ...const [0xFF, 0xE0],
            ...ascii.encode('ftyp'),
            ...List.filled(0x6674 - 4, 0),
            ...jpeg.sublist(2),
          ],
        ),
        (
          'an icon with the head of a small AVIF in it',
          [
            ...const [0, 0, 1, 0],
            ...ascii.encode('ftyp'),
            ...List.filled(0x100 - 8, 0),
            ..._avif([_ispe(30, 20)]).sublist(16),
          ],
        ),
      ]) {
        final log = <String>[];
        final cache = _Cache({
          _url: await writeTemp(Uint8List.fromList(bytes)),
        });
        final outcome = await _outcome(
          _Watched(_url, cache, as: await _codec(), log: log),
        );
        expect(
          [outcome, log, cache.removed, cache.told],
          [
            isA<ArtworkSizeUnsaid>(),
            isEmpty,
            [_url],
            isEmpty,
          ],
          reason: name,
        );
      }
    });

    test('is on Android one that the engine leaves to the system, which '
        'decodes the whole to find its size', () async {
      for (final raw in ['II*\x00', 'MM\x00*', 'IIRO', 'IIU\x00', 'FUJIFILM']) {
        final log = <String>[];
        final cache = _Cache({
          _url: await writeTemp(
            Uint8List.fromList([...ascii.encode(raw), ...List.filled(64, 0)]),
          ),
        });
        final outcome = await _outcome(_Watched(_url, cache, log: log));
        expect(
          [outcome, log, cache.removed, cache.told],
          [
            isA<ArtworkSizeUnsaid>(),
            isEmpty,
            [_url],
            isEmpty,
          ],
          reason: raw,
        );
      }
    });

    test('is fetched once more when it only doesn\'t say its size', () async {
      final whole = _avif([_ispe(30, 20)]);
      final cache = _Cache({_url: await writeTemp(whole.sublist(0, 40))});
      Future<Object> load() async =>
          _outcome(_Watched(_url, cache, as: await _codec()));
      expect(await load(), isA<ArtworkSizeUnsaid>());
      expect(cache.removed, [_url]);
      cache.files[_url] = [await writeTemp(whole)];
      expect(await load(), isA<ui.Image>());
    });

    test('is one whose file has more than 20 MB, which is not read', () async {
      final over = _File(kArtworkMaxBytes + 1);
      final cache = _Cache({_url: over});
      final outcome = await _outcome(_Watched(_url, cache));
      expect(
        [outcome, over.reads, cache.removed],
        [
          isA<ArtworkTooLarge>().having((e) => e.bytes, 'bytes', 20971521),
          0,
          [_url],
        ],
      );
      final most = _File(kArtworkMaxBytes, bytes: _png(3, 2));
      expect(
        await _outcome(_Watched(_url, _Cache({_url: most}))),
        isA<ui.Image>(),
      );
    });

    test('is asked for once a run, and told once, by each cache', () async {
      final file = await writeTemp(_png(8000, 8000));
      for (final cache in [
        _Cache({_url: file}),
        _Cache({_url: file}),
      ]) {
        for (var i = 0; i < 3; i++) {
          final outcome = await _outcome(
            NfArtworkImage(_url, cacheManager: cache),
          );
          expect(outcome, isA<ArtworkTooLarge>());
        }
        expect(
          [cache.requestedUrls, cache.removed, cache.told],
          [
            [_url],
            [_url],
            [_url],
          ],
        );
      }
    });

    test('that the download stopped is remembered and told as well', () async {
      final cache = _Stopped();
      for (var i = 0; i < 3; i++) {
        expect(
          await _outcome(NfArtworkImage(_url, cacheManager: cache)),
          isA<ArtworkTooLarge>(),
        );
      }
      expect(
        [cache.asked, cache.told],
        [
          1,
          [_url],
        ],
      );
    });

    test('says how large, and nothing of the address', () {
      expect(
        [
          '${const ArtworkTooLarge.pixels(64000000)}',
          '${const ArtworkTooLarge.bytes(20971521)}',
          '${const ArtworkSizeUnsaid()}',
        ],
        [
          'ArtworkTooLarge(pixels: 64000000)',
          'ArtworkTooLarge(bytes: 20971521)',
          'ArtworkSizeUnsaid()',
        ],
      );
    });
  });

  group('large pictures', () {
    late File large;
    setUp(() async => large = await writeTemp(_png(2001, 2000)));

    test('are decoded one at a time, and hold up no small one', () async {
      final log = <String>[];
      final first = Completer<void>();
      final cache = _Cache({
        'a': large,
        'b': large,
        'small': await writeTemp(_png(2000, 2000)),
        'poster': _File(3 << 20, bytes: _png(1000, 1500)),
      });
      final a = _outcome(_Watched('a', cache, log: log, gate: first.future));
      await _until(() => log.isNotEmpty);
      final b = _outcome(_Watched('b', cache, log: log));
      expect(
        await _outcome(_Watched('small', cache, log: log)),
        isA<ui.Image>(),
      );
      expect(
        await _outcome(_Watched('poster', cache, log: log)),
        isA<ui.Image>(),
      );
      await _aWhile();
      expect(log, ['a', 'small', 'poster']);
      first.complete();
      expect([await a, await b], [isA<ui.Image>(), isA<ui.Image>()]);
      expect(log, ['a', 'small', 'poster', 'b']);
    });

    test('that fail let the next one go on', () async {
      final log = <String>[];
      final cache = _Cache({'a': large, 'b': large});
      final a = _outcome(_Watched('a', cache, log: log, fails: true));
      final b = _outcome(_Watched('b', cache, log: log));
      expect([await a, await b], [isA<StateError>(), isA<ui.Image>()]);
      expect(cache.removed, ['a']);
    });

    test('that were let go while they waited are not decoded', () async {
      final log = <String>[];
      final first = Completer<void>();
      final cache = _Cache({'a': large, 'b': large, 'c': large});
      final a = _outcome(_Watched('a', cache, log: log, gate: first.future));
      await _until(() => log.isNotEmpty);
      final b = _Watched('b', cache, log: log);
      final listener = ImageStreamListener((_, _) => fail('b was let go'));
      final stream = b.resolve(ImageConfiguration.empty)..addListener(listener);
      await _until(() => cache.requestedUrls.contains('b'));
      final c = _outcome(_Watched('c', cache, log: log));
      await _aWhile();
      stream.removeListener(listener);
      await b.evict();
      first.complete();
      expect([await a, await c], [isA<ui.Image>(), isA<ui.Image>()]);
      expect(log, ['a', 'c']);
    });

    test('wait before they are read when their file is large', () async {
      final log = <String>[];
      final first = Completer<void>();
      final file = _File(kArtworkFreeBytes + 1, bytes: _png(3, 2));
      final cache = _Cache({'a': large, 'b': file});
      final a = _outcome(_Watched('a', cache, log: log, gate: first.future));
      await _until(() => log.isNotEmpty);
      final b = _outcome(_Watched('b', cache, log: log));
      await _aWhile();
      expect(file.reads, 0);
      first.complete();
      expect([await a, await b], [isA<ui.Image>(), isA<ui.Image>()]);
      expect(file.reads, 1);
    });

    test(
      'whose file is large are not read once they were let go in line',
      () async {
        final log = <String>[];
        final first = Completer<void>();
        final file = _File(kArtworkFreeBytes + 1, bytes: _png(3, 2));
        final cache = _Cache({'a': large, 'b': file, 'c': large});
        final a = _outcome(_Watched('a', cache, log: log, gate: first.future));
        await _until(() => log.isNotEmpty);
        final b = _Watched('b', cache, log: log);
        final listener = ImageStreamListener((_, _) => fail('b was let go'));
        final stream = b.resolve(ImageConfiguration.empty)
          ..addListener(listener);
        await _until(() => cache.requestedUrls.contains('b'));
        final c = _outcome(_Watched('c', cache, log: log));
        await _aWhile();
        stream.removeListener(listener);
        await b.evict();
        first.complete();
        expect([await a, await c], [isA<ui.Image>(), isA<ui.Image>()]);
        expect(file.reads, 0);
        expect(log, ['a', 'c']);
      },
    );

    test('are asked for again when a refresh took their file while they '
        'waited', () async {
      final cache = _Cache({});
      final fresh = await writeTemp(_png(3, 2));
      cache.files['a'] = [
        _File(kArtworkFreeBytes + 1, onRead: () => cache.files['a'] = [fresh]),
      ];
      expect(await _outcome(_Watched('a', cache)), isA<ui.Image>());
      expect(cache.requestedUrls, ['a', 'a']);
    });

    test('hold up nobody while they are asked for again', () async {
      final cache = _Endless('a', {
        'a': _File(kArtworkFreeBytes + 1),
        'b': large,
      });
      final a = NfArtworkImage('a', cacheManager: cache);
      final listener = ImageStreamListener((_, _) => fail('it never comes'));
      final stream = a.resolve(ImageConfiguration.empty)..addListener(listener);
      await _until(() => cache.asked == 2);
      expect(await _outcome(_Watched('b', cache)), isA<ui.Image>());
      stream.removeListener(listener);
      await a.evict();
    });

    test('wait again for what came then, when that is large too', () async {
      final log = <String>[];
      final first = Completer<void>(), again = Completer<void>();
      final fresh = _File(kArtworkFreeBytes + 1, bytes: _png(3, 2));
      final cache = _Endless('b', {
        'a': large,
        'b': _File(kArtworkFreeBytes + 1),
      }, again: again.future);
      final b = _outcome(_Watched('b', cache, log: log));
      await _until(() => cache.asked == 2);
      final a = _outcome(_Watched('a', cache, log: log, gate: first.future));
      await _until(() => log.isNotEmpty);
      cache.files['b'] = [fresh];
      again.complete();
      await _aWhile();
      expect(
        [log, fresh.reads],
        [
          ['a'],
          0,
        ],
      );
      first.complete();
      expect([await a, await b], [isA<ui.Image>(), isA<ui.Image>()]);
      expect(fresh.reads, 1);
    });

    test('are not asked for without an end', () async {
      final cache = _Cache({'a': _File(kArtworkFreeBytes + 1), 'b': large});
      expect(await _outcome(_Watched('a', cache)), isA<FileSystemException>());
      expect(cache.requestedUrls, ['a', 'a', 'a']);
      expect(await _outcome(_Watched('b', cache)), isA<ui.Image>());
    });

    test('and a small one whose file is gone fails, as ever', () async {
      final cache = _Cache({'a': _File(100)});
      expect(await _outcome(_Watched('a', cache)), isA<FileSystemException>());
      expect(
        [cache.requestedUrls, cache.removed],
        [
          ['a'],
          isEmpty,
        ],
      );
    });
  });

  group('what is under the limits loads as before', () {
    for (final (name, bytes, size) in [
      ('PNG', _png(6, 4), (6, 4)),
      ('GIF', base64Decode(twoFrameGifBase64), (1, 1)),
      ('WebP', base64Decode(_webp), (1, 1)),
      ('BMP', _bmp, (1, 1)),
      ('WBMP', const [0, 0, 8, 1, 0xAA], (8, 1)),
      (
        'icon',
        [
          ...const [0, 0, 1, 0, 1, 0, 6, 4, 0, 0, 1, 0, 32, 0],
          ...[_png(6, 4).length, 0, 0, 0, 22, 0, 0, 0],
          ..._png(6, 4),
        ],
        (6, 4),
      ),
      // Its pixels lie 6 × 4, and its EXIF turns it.
      ('JPEG that is turned', base64Decode(_turnedJpeg), (4, 6)),
    ]) {
      test(name, () async {
        final outcome = await _outcome(
          NfArtworkImage(
            _url,
            cacheManager: _Cache({
              _url: await writeTemp(Uint8List.fromList(bytes)),
            }),
          ),
        );
        expect(
          outcome,
          isA<ui.Image>().having((i) => (i.width, i.height), 'size', size),
        );
      });
    }

    // The engine of the tests decodes no AVIF: what it is given is looked at.
    test('AVIF', () async {
      final bytes = _avif([_ispe(512, 512), _ispe(2000, 1500)]);
      final given = <int>[];
      final outcome = await _outcome(
        _Watched(
          _url,
          _Cache({_url: await writeTemp(bytes)}),
          as: await _codec(),
          lengths: given,
        ),
      );
      expect(
        [outcome, given],
        [
          isA<ui.Image>(),
          [bytes.length],
        ],
      );
    });

    test('and one whose head can\'t be read fails by its decoder, and goes out '
        'of the cache', () async {
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      for (final (platform, bytes) in [
        (TargetPlatform.iOS, const [1, 2, 3, 4]),
        (TargetPlatform.android, _png(6, 4).sublist(0, 20)),
      ]) {
        debugDefaultTargetPlatformOverride = platform;
        final log = <String>[];
        final cache = _Cache({_url: await writeTemp(bytes)});
        final outcome = await _outcome(_Watched(_url, cache, log: log));
        expect(
          [outcome, log, cache.removed, cache.told],
          [
            allOf(isNot(isA<ui.Image>()), isNot(isA<ArtworkSizeUnsaid>())),
            [_url],
            [_url],
            isEmpty,
          ],
        );
      }
    });
  });

  group('the head of an AVIF', () {
    Future<int?> pixels(List<int> bytes) async {
      final data = Uint8List.fromList(bytes);
      final buffer = await ui.ImmutableBuffer.fromUint8List(data);
      addTearDown(buffer.dispose);
      return artworkPixelsOf(data, buffer);
    }

    final refused = throwsA(isA<ArtworkSizeUnsaid>());

    test('gives the whole of a picture that is made of tiles', () async {
      expect(
        await pixels(_avif([_ispe(512, 512), _ispe(8000, 8000), _ispe(9, 9)])),
        64000000,
      );
    });

    test(
      'is found behind other boxes, and in a box with a long size',
      () async {
        final whole = _avif([
          ..._box('free', List.filled(9, 0)),
          ..._ispe(30, 20),
        ]);
        expect(await pixels(whole), 600);
        final (head, meta) = (whole.sublist(0, 16), whole.sublist(16));
        expect(
          await pixels([
            ...head,
            ..._uint32(1),
            ...meta.sublist(4, 8),
            ..._uint32(0),
            ..._uint32(meta.length + 8),
            ...meta.sublist(8),
          ]),
          600,
        );
      },
    );

    test('that is cut short or untrue ends, and is refused', () async {
      final whole = _avif([_ispe(30, 20)]);
      for (var i = 12; i < whole.length; i++) {
        await expectLater(
          pixels(whole.sublist(0, i)),
          refused,
          reason: '$i bytes',
        );
      }
      for (final size in [
        _uint32(0),
        _uint32(7),
        _uint32(0xFFFFFFFF),
        [..._uint32(1), ...ascii.encode('free'), ...List.filled(8, 0xFF)],
      ]) {
        await expectLater(
          pixels([...whole.sublist(0, 16), ...size, ...List.filled(64, 0)]),
          refused,
          reason: '$size',
        );
      }
    });

    test('is looked for in 10,000 boxes and no more, nor as deep as they '
        'lie', () async {
      final empty = _box('free', const []);
      List<int> behind(int boxes) => [
        for (var i = 0; i < boxes; i++) ...empty,
        ..._avif([_ispe(30, 20)]),
      ];
      final head = _box('ftyp', const [0, 0, 0, 0]);
      expect(await pixels([...head, ...behind(9000)]), 600);
      await expectLater(pixels([...head, ...behind(10000)]), refused);
      // Each `meta` goes to the end, with the next one in it.
      await expectLater(
        pixels([
          ...head,
          for (var i = 0; i < 9000; i++) ...[
            ..._uint32(0),
            ...ascii.encode('meta'),
            ..._uint32(0),
          ],
        ]),
        refused,
      );
    });

    test(
      'whose sides multiply to more than a number holds is too large',
      () async {
        expect(
          await pixels(_avif([_ispe(0xFFFFFFFF, 0xFFFFFFFF)])),
          greaterThan(kArtworkMaxPixels),
        );
      },
    );
  });
}

const String _url = 'https://img.example/a/icon.png?b=c';

/// What [provider] ends in: its image, or its error.
Future<Object> _outcome(ImageProvider provider) {
  final done = Completer<Object>();
  provider
      .resolve(ImageConfiguration.empty)
      .addListener(
        ImageStreamListener(
          (info, _) {
            if (!done.isCompleted) done.complete(info.image);
          },
          onError: (error, _) {
            if (!done.isCompleted) done.complete(error);
          },
        ),
      );
  return done.future.timeout(const Duration(seconds: 20));
}

Future<void> _until(bool Function() done) async {
  for (var i = 0; i < 1000 && !done(); i++) {
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
  expect(done(), isTrue, reason: 'it never came');
}

Future<void> _aWhile() =>
    Future<void>.delayed(const Duration(milliseconds: 100));

/// An [NfArtworkImage] that writes into [log] when its bytes are decoded, once
/// [gate] is over: to [as], or to what the engine makes of them.
class _Watched extends NfArtworkImage {
  const _Watched(
    super.url,
    FakeArtworkCacheManager cache, {
    this.log,
    this.gate,
    this.fails = false,
    this.as,
    this.lengths,
  }) : super(cacheManager: cache);

  final List<String>? log;
  final Future<void>? gate;
  final bool fails;
  final ui.Codec? as;
  final List<int>? lengths;

  @override
  ImageStreamCompleter loadImage(
    NfArtworkImage key,
    ImageDecoderCallback decode,
  ) => super.loadImage(key, (buffer, {getTargetSize}) async {
    log?.add(url);
    lengths?.add(buffer.length);
    await gate;
    if (fails) throw StateError('no codec');
    return as ?? await decode(buffer, getTargetSize: getTargetSize);
  });
}

class _Cache extends FakeArtworkCacheManager implements ArtworkRefusals {
  _Cache(Map<String, File> files)
    : super(
        files: {
          for (final MapEntry(:key, :value) in files.entries) key: [value],
        },
      );

  final List<String> told = [];

  @override
  void artworkRefused(String url, ArtworkTooLarge why) => told.add(url);
}

/// Its download is stopped for its size.
class _Stopped extends _Cache {
  _Stopped() : super({});

  int asked = 0;

  @override
  Stream<Never> getFileStream(
    String url, {
    String? key,
    Map<String, String>? headers,
    bool withProgress = false,
  }) {
    asked++;
    return Stream.error(const ArtworkTooLarge.bytes(kArtworkMaxBytes + 1));
  }
}

/// A cache that answers [_url] once, and then not before [again]: never, when
/// there is none.
class _Endless extends _Cache {
  _Endless(this._url, super.files, {this.again});

  final String _url;
  final Future<void>? again;
  int asked = 0;

  @override
  Stream<FileResponse> getFileStream(
    String url, {
    String? key,
    Map<String, String>? headers,
    bool withProgress = false,
  }) async* {
    if (url == _url && asked++ > 0) await (again ?? Completer<void>().future);
    yield* super.getFileStream(url, headers: headers);
  }
}

/// A file that says it is [_length] long, and gives [bytes] when it is read; with
/// none it is gone by then.
class _File extends Fake implements File {
  _File(this._length, {this.bytes, this.onRead});

  final int _length;
  final Uint8List? bytes;
  final void Function()? onRead;
  int reads = 0;

  @override
  Future<int> length() async => _length;

  @override
  Future<Uint8List> readAsBytes() async {
    reads++;
    onRead?.call();
    return bytes ?? (throw const FileSystemException('gone'));
  }
}

/// A codec of a small picture, for bytes that the engine of the tests can't read.
Future<ui.Codec> _codec() => ui.instantiateImageCodec(_png(2, 2));

List<int> _uint32(int value) => [
  value >> 24 & 0xFF,
  value >> 16 & 0xFF,
  value >> 8 & 0xFF,
  value & 0xFF,
];

/// A PNG of [width] by [height] black pixels of one bit, which pack to nearly
/// nothing.
Uint8List _png(int width, int height) {
  List<int> chunk(String type, List<int> data) {
    final body = [...ascii.encode(type), ...data];
    return [..._uint32(data.length), ...body, ..._uint32(_crc32(body))];
  }

  return Uint8List.fromList([
    ...const [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A],
    ...chunk('IHDR', [..._uint32(width), ..._uint32(height), 1, 0, 0, 0, 0]),
    ...chunk(
      'IDAT',
      io.zlib.encode(Uint8List(((width + 7) ~/ 8 + 1) * height)),
    ),
    ...chunk('IEND', const []),
  ]);
}

int _crc32(List<int> bytes) {
  var crc = 0xFFFFFFFF;
  for (final byte in bytes) {
    crc ^= byte;
    for (var i = 0; i < 8; i++) {
      crc = crc.isOdd ? crc >> 1 ^ 0xEDB88320 : crc >> 1;
    }
  }
  return crc ^ 0xFFFFFFFF;
}

List<int> _box(String type, List<int> inside) => [
  ..._uint32(8 + inside.length),
  ...ascii.encode(type),
  ...inside,
];

/// The box that names a size of [width] by [height].
List<int> _ispe(int width, int height) =>
    _box('ispe', [..._uint32(0), ..._uint32(width), ..._uint32(height)]);

/// The head of an AVIF with [properties], and no picture.
Uint8List _avif(List<Object> properties) => Uint8List.fromList([
  ..._box('ftyp', [...ascii.encode('avif'), ..._uint32(0)]),
  ..._box('meta', [
    ..._uint32(0),
    ..._box(
      'iprp',
      _box('ipco', [
        for (final property in properties)
          if (property is int) property else ...property as List<int>,
      ]),
    ),
  ]),
]);

/// One black pixel of 24 bits.
final List<int> _bmp = [
  ...'BM'.codeUnits,
  ...const [58, 0, 0, 0, 0, 0, 0, 0, 54, 0, 0, 0],
  ...const [40, 0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0, 1, 0, 24, 0],
  ...List.filled(24, 0),
  ...const [0, 0, 0, 0],
];

const String _webp = 'UklGRiIAAABXRUJQVlA4IBYAAAAwAQCdASoBAAEADsD+JaQAA3AAAAAA';

const String _turnedJpeg =
    '/9j/4QAiRXhpZgAATU0AKgAAAAgAAQESAAMAAAABAAYAAAAAAAD/wAARCAAEAAYDASIAAhEB'
    'AxEB/8QAHwAAAQUBAQEBAQEAAAAAAAAAAAECAwQFBgcICQoL/8QAtRAAAgEDAwIEAwUFBAQA'
    'AAF9AQIDAAQRBRIhMUEGE1FhByJxFDKBkaEII0KxwRVS0fAkM2JyggkKFhcYGRolJicoKSo0'
    'NTY3ODk6Q0RFRkdISUpTVFVWV1hZWmNkZWZnaGlqc3R1dnd4eXqDhIWGh4iJipKTlJWWl5iZ'
    'mqKjpKWmp6ipqrKztLW2t7i5usLDxMXGx8jJytLT1NXW19jZ2uHi4+Tl5ufo6erx8vP09fb3'
    '+Pn6/8QAHwEAAwEBAQEBAQEBAQAAAAAAAAECAwQFBgcICQoL/8QAtREAAgECBAQDBAcFBAQA'
    'AQJ3AAECAxEEBSExBhJBUQdhcRMiMoEIFEKRobHBCSMzUvAVYnLRChYkNOEl8RcYGRomJygp'
    'KjU2Nzg5OkNERUZHSElKU1RVVldYWVpjZGVmZ2hpanN0dXZ3eHl6goOEhYaHiImKkpOUlZaX'
    'mJmaoqOkpaanqKmqsrO0tba3uLm6wsPExcbHyMnK0tPU1dbX2Nna4uPk5ebn6Onq8vP09fb3'
    '+Pn6/9sAQwAbGxsbGxsvGxsvQi8vL0JZQkJCQllwWVlZWVlwiHBwcHBwcIiIiIiIiIiIo6Oj'
    'o6Ojvr6+vr7V1dXV1dXV1dXV/9sAQwEhIyM2MjZdMjJd35d8l9/f39/f39/f39/f39/f39/f'
    '39/f39/f39/f39/f39/f39/f39/f39/f39/f39/f39/f/90ABAAB/9oADAMBAAIRAxEAPwCh'
    'RRRXKe+f/9k=';
