// PosterServer on the host: the posters the kit's perf suites show, served
// over loopback HTTP from the test's own process. The posters are drawn
// through dart:ui, which flutter_tester runs, so no device is needed.

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart'
    show consolidateHttpClientResponseBytes;
import 'package:flutter/painting.dart' show HSVColor;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_test/sky_test.dart' show AniListStandIn;

import '../../integration_test/perf/support/poster_server.dart';

/// What the server at [baseUrl] answers to a [method] request for [path]: the
/// status, the content type and the body.
///
/// It takes the URL and not the server, since a closed `HttpServer` has no
/// address to read.
Future<({int status, ContentType? type, Uint8List body})> _request(
  String baseUrl,
  String path, {
  String method = 'GET',
}) async {
  final client = HttpClient();
  try {
    final request = await client.openUrl(method, Uri.parse('$baseUrl$path'));
    final response = await request.close();
    return (
      status: response.statusCode,
      type: response.headers.contentType,
      body: await consolidateHttpClientResponseBytes(response),
    );
  } finally {
    client.close(force: true);
  }
}

/// The size of the image [png] holds, and the hue of its first pixel, in
/// degrees.
Future<({int width, int height, double hue})> _decode(Uint8List png) async {
  final codec = await ui.instantiateImageCodec(png);
  final image = (await codec.getNextFrame()).image;
  try {
    final rgba = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    final pixel = ui.Color.fromARGB(
      255,
      rgba!.getUint8(0),
      rgba.getUint8(1),
      rgba.getUint8(2),
    );
    return (
      width: image.width,
      height: image.height,
      hue: HSVColor.fromColor(pixel).hue,
    );
  } finally {
    image.dispose();
    codec.dispose();
  }
}

/// The size of the image [file] holds, the hue of its first pixel in degrees,
/// and whether every pixel is that one's colour.
Future<({int width, int height, double hue, bool oneColour})> _decodeWhole(
  Uint8List file,
) async {
  final codec = await ui.instantiateImageCodec(file);
  final image = (await codec.getNextFrame()).image;
  try {
    final rgba = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    final pixels = rgba!.buffer.asUint32List(
      rgba.offsetInBytes,
      rgba.lengthInBytes ~/ 4,
    );
    final first = pixels.first;
    return (
      width: image.width,
      height: image.height,
      hue: HSVColor.fromColor(
        ui.Color.fromARGB(
          255,
          rgba.getUint8(0),
          rgba.getUint8(1),
          rgba.getUint8(2),
        ),
      ).hue,
      oneColour: pixels.every((pixel) => pixel == first),
    );
  } finally {
    image.dispose();
    codec.dispose();
  }
}

/// The CRC-32 of [bytes], as a PNG chunk ends in it, worked out bit by bit:
/// another way than the server's table, so that a wrong table is caught.
int _crc32(List<int> bytes) {
  var crc = 0xFFFFFFFF;
  for (final byte in bytes) {
    crc ^= byte;
    for (var bit = 0; bit < 8; bit++) {
      crc = (crc & 1) == 1 ? (crc >> 1) ^ 0xEDB88320 : crc >> 1;
    }
  }
  return crc ^ 0xFFFFFFFF;
}

/// The chunks of [png] after its 8-byte signature, in order: each one's type,
/// its data, and whether the CRC-32 it ends in is that of its type and data.
List<({String type, Uint8List data, bool crcRight})> _chunks(Uint8List png) {
  final bytes = ByteData.sublistView(png);
  final chunks = <({String type, Uint8List data, bool crcRight})>[];
  var at = 8;
  while (at < png.length) {
    final length = bytes.getUint32(at);
    final typeAndData = Uint8List.sublistView(png, at + 4, at + 8 + length);
    chunks.add((
      type: String.fromCharCodes(typeAndData, 0, 4),
      data: Uint8List.sublistView(typeAndData, 4),
      crcRight: bytes.getUint32(at + 8 + length) == _crc32(typeAndData),
    ));
    at += 12 + length;
  }
  return chunks;
}

/// Expects [wav] to be 10 s of 8 kHz, 16-bit mono PCM silence: the canonical
/// 44-byte RIFF header, field by field, then 160,000 bytes of zeros.
void _expectSilentWav(Uint8List wav) {
  const dataLength = 8000 * 2 * 10;
  expect(wav, hasLength(44 + dataLength));
  final header = ByteData.sublistView(wav, 0, 44);
  String text(int offset) => String.fromCharCodes(wav, offset, offset + 4);
  int u32(int offset) => header.getUint32(offset, Endian.little);
  int u16(int offset) => header.getUint16(offset, Endian.little);
  expect(text(0), 'RIFF');
  expect(u32(4), 36 + dataLength, reason: 'the RIFF chunk: the file less 8');
  expect(text(8), 'WAVE');
  expect(text(12), 'fmt ');
  expect(u32(16), 16, reason: "the fmt chunk's size, for PCM");
  expect(u16(20), 1, reason: 'the format: PCM');
  expect(u16(22), 1, reason: 'the channels: mono');
  expect(u32(24), 8000, reason: 'the sample rate');
  expect(u32(28), 8000 * 2, reason: 'the bytes a second');
  expect(u16(32), 2, reason: 'the bytes a frame');
  expect(u16(34), 16, reason: 'the bits a sample');
  expect(text(36), 'data');
  expect(u32(40), dataLength, reason: "the data chunk's size");
  expect(
    wav.indexWhere((byte) => byte != 0, 44),
    -1,
    reason: 'every sample is silence',
  );
}

/// The five art addresses AniList's stand-in [aniList] gives title [id],
/// asked of it over HTTP, as a client reads them: its cover's two sizes and
/// its banner from its `Details`, then ani.zip's fanart and clear logo from
/// its mappings. The stand-in reads only the operation's name.
Future<List<Uri>> _aniListArtOf(AniListStandIn aniList, int id) async {
  final client = HttpClient();
  try {
    Future<Map<String, Object?>> json(HttpClientRequest request) async {
      final response = await request.close();
      expect(response.statusCode, HttpStatus.ok, reason: 'title $id');
      final text = await response.transform(utf8.decoder).join();
      return jsonDecode(text) as Map<String, Object?>;
    }

    final details = await json(
      await client.postUrl(aniList.graphQl)
        ..headers.contentType = ContentType.json
        ..write(
          jsonEncode({
            'query': r'query Details($id: Int) { Media(id: $id) { id } }',
            'variables': {'id': id},
          }),
        ),
    );
    final media =
        (details['data']! as Map<String, Object?>)['Media']!
            as Map<String, Object?>;
    final cover = media['coverImage']! as Map<String, Object?>;
    final mapping = await json(
      await client.getUrl(
        aniList.aniZip.replace(
          path: '/mappings',
          queryParameters: {'anilist_id': '$id'},
        ),
      ),
    );
    return [
      Uri.parse(cover['extraLarge']! as String),
      Uri.parse(cover['large']! as String),
      Uri.parse(media['bannerImage']! as String),
      for (final image
          in (mapping['images']! as List<Object?>).cast<Map<String, Object?>>())
        Uri.parse(image['url']! as String),
    ];
  } finally {
    client.close(force: true);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    // flutter_test answers every HttpClient's request with a 400 and opens no
    // connection, once its binding is up.
    final mocked = HttpOverrides.current;
    HttpOverrides.global = null;
    addTearDown(() => HttpOverrides.global = mocked);
  });

  group('a server of the default 50 posters', () {
    late PosterServer server;
    setUpAll(() async => server = await PosterServer.start());
    tearDownAll(() => server.close());

    test('serves on loopback IPv4, at a base URL with no slash at its end', () {
      final base = Uri.parse(server.baseUrl);
      expect(base.scheme, 'http');
      expect(base.host, InternetAddress.loopbackIPv4.address);
      expect(base.port, isNonZero);
      expect(base.path, isEmpty);
    });

    test('poster i is a 342 × 513 PNG of hue i × 7°', () async {
      for (final i in [0, 1, 25, 49]) {
        final answer = await _request(server.baseUrl, '/poster/$i.png');
        expect(answer.status, HttpStatus.ok, reason: 'poster $i');
        expect(answer.type?.mimeType, 'image/png', reason: 'poster $i');
        final poster = await _decode(answer.body);
        expect((poster.width, poster.height), (342, 513), reason: 'poster $i');
        expect(
          poster.hue,
          // Every poster decodes within 0.4° of its hue on the host.
          moreOrLessEquals(i * 7.0, epsilon: 0.5),
          reason: 'poster $i',
        );
      }
    });

    test('/media/silence.wav is 10 s of 8 kHz, 16-bit mono silence: a '
        '44-byte RIFF header, then zeros', () async {
      final answer = await _request(server.baseUrl, '/media/silence.wav');
      expect(answer.status, HttpStatus.ok);
      expect(answer.type?.mimeType, 'audio/wav');
      _expectSilentWav(answer.body);
    });

    test('anything but a GET of a poster it has, or of the WAV, is a '
        '404', () async {
      for (final path in [
        '/',
        '/poster',
        '/poster/',
        '/poster/x.png',
        '/poster/-1.png',
        '/poster/1.jpg',
        '/posters/1.png',
        '/poster/50.png',
        '/poster/99999999999999999999.png',
        '/media',
        '/media/',
        '/silence.wav',
        '/media/silence',
        '/media/silence.WAV',
        '/media/silence.wav/',
        '/media/noise.wav',
      ]) {
        expect(
          (await _request(server.baseUrl, path)).status,
          HttpStatus.notFound,
          reason: path,
        );
      }
      for (final path in ['/poster/0.png', '/media/silence.wav']) {
        for (final method in ['POST', 'PUT', 'DELETE', 'HEAD']) {
          expect(
            (await _request(server.baseUrl, path, method: method)).status,
            HttpStatus.notFound,
            reason: '$method $path',
          );
        }
      }
    });

    // Plan 3H (Ruling 3H-15): the synced row's posters are TMDB's art
    // addresses, '<images>/<size><art path>', with the stand-in's art paths,
    // '/poster/<m|t><id>.png', on tmdbImages: poster id % count answers each,
    // at each of TMDB's poster widths.
    test('/tmdb/w500/poster/m3.png and /tmdb/w342/poster/t1004.png answer '
        'posters by id mod count; any other /tmdb path but a PNG logo is '
        '404', () async {
      expect(server.tmdbImages, '${server.baseUrl}/tmdb');
      for (final (path, index) in [
        ('/tmdb/w500/poster/m3.png', 3),
        ('/tmdb/w342/poster/t1004.png', 4),
        ('/tmdb/w92/poster/m50.png', 0),
        ('/tmdb/w154/poster/t1049.png', 49),
        ('/tmdb/w185/poster/m1.png', 1),
        ('/tmdb/w780/poster/t1012.png', 12),
      ]) {
        final answer = await _request(server.baseUrl, path);
        expect(answer.status, HttpStatus.ok, reason: path);
        expect(answer.type?.mimeType, 'image/png', reason: path);
        expect(
          answer.body,
          (await _request(server.baseUrl, '/poster/$index.png')).body,
          reason: '$path is poster $index',
        );
      }
      for (final path in [
        '/tmdb',
        '/tmdb/',
        '/tmdb/w500',
        '/tmdb/w500/poster',
        '/tmdb/w500/poster/',
        // No kind, or one but a film's or a series': a season's poster, a
        // person's, a letter in upper case.
        '/tmdb/w500/poster/3.png',
        '/tmdb/w500/poster/x3.png',
        '/tmdb/w500/poster/p3.png',
        '/tmdb/w500/poster/M3.png',
        '/tmdb/w500/poster/mt3.png',
        '/tmdb/w500/poster/t1001s1.png',
        // No id TMDB gives.
        '/tmdb/w500/poster/m.png',
        '/tmdb/w500/poster/m0.png',
        '/tmdb/w500/poster/m03.png',
        '/tmdb/w500/poster/m-3.png',
        '/tmdb/w500/poster/m99999999999999999999.png',
        '/tmdb/w500/poster/m3.jpg',
        '/tmdb/w500/poster/m3.png/',
        // Art that is not a poster: a backdrop, with none to serve, the Hindi
        // SVG logo, which is never served, and a still.
        '/tmdb/w500/backdrop/m3.png',
        '/tmdb/w500/logo/m3-hi.svg',
        '/tmdb/w500/still/t1001s1e1.png',
        // A size that is none of TMDB's poster widths: a still's, a
        // backdrop's, one TMDB has not, or no width.
        '/tmdb/w300/poster/m3.png',
        '/tmdb/w1280/poster/m3.png',
        '/tmdb/w999/poster/m3.png',
        '/tmdb/w0500/poster/m3.png',
        '/tmdb/W500/poster/m3.png',
        '/tmdb/original/poster/m3.png',
        '/tmdb/w/poster/m3.png',
        '/tmdb/500/poster/m3.png',
        '/tmdb/w500/m3.png',
        '/tmdb/w500/poster/poster/m3.png',
        // Another root: in upper case, the stand-in's own, or none.
        '/TMDB/w500/poster/m3.png',
        '/t/p/w500/poster/m3.png',
        '/w500/poster/m3.png',
        '/poster/m3.png',
      ]) {
        expect(
          (await _request(server.baseUrl, path)).status,
          HttpStatus.notFound,
          reason: path,
        );
      }
      for (final method in ['POST', 'PUT', 'DELETE', 'HEAD']) {
        expect(
          (await _request(
            server.baseUrl,
            '/tmdb/w500/poster/m3.png',
            method: method,
          )).status,
          HttpStatus.notFound,
          reason: method,
        );
      }
      // By id mod the server's own count: 10 and 1,004 are poster 3 of 7.
      final seven = await PosterServer.start(count: 7);
      addTearDown(seven.close);
      for (final path in [
        '/tmdb/w500/poster/m10.png',
        '/tmdb/w500/poster/t1004.png',
      ]) {
        final answer = await _request(seven.baseUrl, path);
        expect(answer.status, HttpStatus.ok, reason: path);
        expect(
          answer.body,
          (await _request(seven.baseUrl, '/poster/3.png')).body,
          reason: '$path is poster 3 of 7',
        );
      }
      // And a server of none answers none.
      final none = await PosterServer.start(count: 0);
      addTearDown(none.close);
      expect(none.tmdbImages, '${none.baseUrl}/tmdb');
      expect(
        (await _request(none.baseUrl, '/tmdb/w500/poster/m3.png')).status,
        HttpStatus.notFound,
        reason: 'no poster to answer with',
      );
    });
  });

  // Plan 3C (Rulings 3C-25 and 3C-39): the kit perf screen's hero shows
  // backdrops served at 4,096 px, past the 4K TV band's 3,923 px decode.
  group('a server of 2 backdrops', () {
    late PosterServer server;
    setUpAll(
      () async => server = await PosterServer.start(count: 1, backdrops: 2),
    );
    tearDownAll(() => server.close());

    test('backdrop i is a 4,096 × 2,304 PNG of its own colour, and decodes '
        'with no error', () async {
      expect(
        (PosterServer.backdropWidth, PosterServer.backdropHeight),
        (4096, 2304),
      );
      for (final i in [0, 1]) {
        final answer = await _request(server.baseUrl, '/backdrop/$i.png');
        expect(answer.status, HttpStatus.ok, reason: 'backdrop $i');
        expect(answer.type?.mimeType, 'image/png', reason: 'backdrop $i');
        final png = answer.body;
        // The file: the PNG signature, then an IHDR, one IDAT and an IEND,
        // each ending in its CRC-32.
        expect(png.sublist(0, 8), [137, 80, 78, 71, 13, 10, 26, 10]);
        final chunks = _chunks(png);
        expect(
          [for (final chunk in chunks) chunk.type],
          ['IHDR', 'IDAT', 'IEND'],
          reason: 'backdrop $i',
        );
        expect(
          [for (final chunk in chunks) chunk.crcRight],
          everyElement(isTrue),
          reason: 'backdrop $i: every chunk ends in its CRC-32',
        );
        final header = chunks.first.data;
        expect(header, hasLength(13), reason: 'backdrop $i');
        final sides = ByteData.sublistView(header);
        expect((sides.getUint32(0), sides.getUint32(4)), (4096, 2304));
        expect(
          header.sublist(8),
          [8, 2, 0, 0, 0],
          reason:
              'backdrop $i: 8 bits a channel, colour type 2 (RGB), deflate, '
              'the standard filters, no interlace',
        );
        expect(chunks.last.data, isEmpty, reason: 'backdrop $i: the IEND');
        expect(
          png.length,
          lessThan(64 * 1024),
          reason:
              'backdrop $i is ${png.length} bytes: its rows are deflated, and '
              'raw they are 28 MB',
        );
        // The picture: every pixel the colour of hue 200 + i × 40°.
        final backdrop = await _decodeWhole(png);
        expect((backdrop.width, backdrop.height), (4096, 2304));
        expect(
          backdrop.hue,
          moreOrLessEquals(200.0 + i * 40, epsilon: 0.5),
          reason: 'backdrop $i',
        );
        expect(backdrop.oneColour, isTrue, reason: 'backdrop $i');
      }
    });
  });

  // The title page's suites (plan 4B, §6) show a backdrop as a site's is.
  test(
    'with jpegs, backdrop i is a 1,920 × 1,080 JPEG of the same colour, at a '
    '.jpg address',
    () async {
      final server = await PosterServer.start(
        count: 1,
        backdrops: 5,
        jpegs: true,
      );
      addTearDown(server.close);
      for (var i = 0; i < 5; i++) {
        final answer = await _request(server.baseUrl, '/backdrop/$i.jpg');
        expect(answer.status, HttpStatus.ok, reason: 'backdrop $i');
        expect(answer.type?.mimeType, 'image/jpeg', reason: 'backdrop $i');
        final backdrop = await _decodeWhole(answer.body);
        expect((backdrop.width, backdrop.height), (1920, 1080));
        expect(
          // The last one's hue is 360°, which is 0° too.
          (backdrop.hue - (200 + i * 40) + 180) % 360,
          moreOrLessEquals(180, epsilon: 1.5),
          reason: 'backdrop $i: its hue is ${backdrop.hue}',
        );
        expect(backdrop.oneColour, isTrue, reason: 'backdrop $i');
      }
      expect(server.backdropRequests, 5);
      final tmdb = await _request(
        server.baseUrl,
        '/tmdb/w1280/backdrop/m6.png',
      );
      expect(tmdb.type?.mimeType, 'image/jpeg', reason: 'by its bytes');
      final png = await _request(server.baseUrl, '/backdrop/0.png');
      expect(png.status, HttpStatus.notFound);
      final poster = await _request(server.baseUrl, '/poster/0.png');
      expect(
        poster.type?.mimeType,
        'image/png',
        reason: 'the posters stay PNGs',
      );
    },
  );

  test('backdropRequests counts each backdrop served', () async {
    final server = await PosterServer.start(count: 1, backdrops: 2);
    addTearDown(server.close);
    expect(server.backdropRequests, 0);
    // None of these serves a backdrop.
    await _request(server.baseUrl, '/poster/0.png');
    await _request(server.baseUrl, '/media/silence.wav');
    await _request(server.baseUrl, '/backdrop/2.png');
    for (final method in ['POST', 'PUT', 'DELETE', 'HEAD']) {
      await _request(server.baseUrl, '/backdrop/0.png', method: method);
    }
    expect(server.backdropRequests, 0);
    await _request(server.baseUrl, '/backdrop/0.png');
    expect(server.backdropRequests, 1);
    await _request(server.baseUrl, '/backdrop/1.png');
    await _request(server.baseUrl, '/backdrop/0.png');
    expect(server.backdropRequests, 3);
    expect(server.silenceRequests, 1, reason: 'the WAV is counted apart');
  });

  test('a backdrop past the last, and any backdrop with none asked for, is a '
      '404', () async {
    final server = await PosterServer.start(count: 1, backdrops: 2);
    addTearDown(server.close);
    for (final path in [
      '/backdrop/2.png',
      '/backdrop/99999999999999999999.png',
      '/backdrop/-1.png',
      '/backdrop/x.png',
      '/backdrop/0.jpg',
      '/backdrop/0.png/',
      '/backdrops/0.png',
      '/backdrop/',
      '/backdrop',
    ]) {
      expect(
        (await _request(server.baseUrl, path)).status,
        HttpStatus.notFound,
        reason: path,
      );
    }
    expect(server.backdropRequests, 0, reason: 'a 404 serves nothing');
    final none = await PosterServer.start(count: 1);
    addTearDown(none.close);
    for (final path in ['/backdrop/0.png', '/backdrop/1.png']) {
      expect(
        (await _request(none.baseUrl, path)).status,
        HttpStatus.notFound,
        reason: 'none asked for: $path',
      );
    }
    expect(
      (await _request(none.baseUrl, '/poster/0.png')).status,
      HttpStatus.ok,
      reason: 'its posters are served as before',
    );
  });

  // Plan 3F (Ruling 3F-26): Explore's hero shows TMDB's backdrops, at
  // '<tmdbImages>/<size>/backdrop/<m|t><id>.png', the stand-in's art path:
  // backdrop id % backdrops answers each, at each of TMDB's backdrop widths
  // but `original`, and counts in backdropRequests, as a hero's fetch.
  test(
    "TMDB's backdrops are served while it has backdrops, else 404",
    () async {
      final server = await PosterServer.start(count: 1, backdrops: 3);
      addTearDown(server.close);
      final backdrops = [
        for (var i = 0; i < 3; i++)
          (await _request(server.baseUrl, '/backdrop/$i.png')).body,
      ];
      final counted = server.backdropRequests;
      final served = [
        ('/tmdb/w1280/backdrop/m3.png', 0),
        ('/tmdb/w780/backdrop/t1004.png', 2),
        ('/tmdb/w300/backdrop/m1.png', 1),
        ('/tmdb/w1280/backdrop/t1030.png', 1),
        ('/tmdb/w1280/backdrop/m60.png', 0),
      ];
      for (final (path, index) in served) {
        final answer = await _request(server.baseUrl, path);
        expect(answer.status, HttpStatus.ok, reason: path);
        expect(answer.type?.mimeType, 'image/png', reason: path);
        expect(
          answer.body,
          backdrops[index],
          reason: '$path is backdrop $index',
        );
      }
      expect(
        server.backdropRequests,
        counted + served.length,
        reason: 'each counted as a backdrop served',
      );
      for (final path in [
        '/tmdb/w1280/backdrop',
        '/tmdb/w1280/backdrop/',
        // No kind, or one but a film's or a series'.
        '/tmdb/w1280/backdrop/3.png',
        '/tmdb/w1280/backdrop/x3.png',
        '/tmdb/w1280/backdrop/M3.png',
        '/tmdb/w1280/backdrop/t1001s1.png',
        // No id TMDB gives.
        '/tmdb/w1280/backdrop/m0.png',
        '/tmdb/w1280/backdrop/m03.png',
        '/tmdb/w1280/backdrop/m99999999999999999999.png',
        '/tmdb/w1280/backdrop/m3.jpg',
        '/tmdb/w1280/backdrop/m3.png/',
        // A size that is none of TMDB's backdrop widths: a poster's, one TMDB
        // has not, or the original.
        '/tmdb/w500/backdrop/m3.png',
        '/tmdb/w342/backdrop/m3.png',
        '/tmdb/w999/backdrop/m3.png',
        '/tmdb/W1280/backdrop/m3.png',
        '/tmdb/original/backdrop/m3.png',
        // Another root.
        '/TMDB/w1280/backdrop/m3.png',
        '/t/p/w1280/backdrop/m3.png',
        '/backdrop/m3.png',
      ]) {
        expect(
          (await _request(server.baseUrl, path)).status,
          HttpStatus.notFound,
          reason: path,
        );
      }
      for (final method in ['POST', 'PUT', 'DELETE', 'HEAD']) {
        expect(
          (await _request(
            server.baseUrl,
            '/tmdb/w1280/backdrop/m3.png',
            method: method,
          )).status,
          HttpStatus.notFound,
          reason: method,
        );
      }
      expect(
        server.backdropRequests,
        counted + served.length,
        reason: 'a 404 serves nothing',
      );
      // A server of no backdrops answers none, and counts none.
      final none = await PosterServer.start(count: 1);
      addTearDown(none.close);
      for (final path in [
        '/tmdb/w1280/backdrop/m3.png',
        '/tmdb/w780/backdrop/t1004.png',
      ]) {
        expect(
          (await _request(none.baseUrl, path)).status,
          HttpStatus.notFound,
          reason: 'none to serve: $path',
        );
      }
      expect(none.backdropRequests, 0);
    },
  );

  // Plan 3F (Ruling 3F-26): Explore's hero shows each slide's logo, the one
  // bestTmdbLogo picks from the stand-in's: the language's PNG, else its
  // SVG, else English's, else the textless one. Each PNG logo the stand-in
  // lists is one made-up logo; the Hindi SVG is never served, so a hero in
  // Hindi opens on the kit's grey box, not on its title as text.
  test("TMDB's PNG logos are served, and the Hindi SVG is a 404", () async {
    final server = await PosterServer.start(count: 1);
    addTearDown(server.close);
    final logos = <Uint8List>[];
    for (final path in [
      '/tmdb/w500/logo/m3-en.png',
      '/tmdb/w500/logo/m3-kn.png',
      '/tmdb/w500/logo/m3-textless.png',
      '/tmdb/w500/logo/t1004-en.png',
      '/tmdb/w45/logo/t1030-textless.png',
      '/tmdb/w92/logo/m1-en.png',
      '/tmdb/w154/logo/m1-kn.png',
      '/tmdb/w185/logo/t1001-en.png',
      '/tmdb/w300/logo/m60-kn.png',
    ]) {
      final answer = await _request(server.baseUrl, path);
      expect(answer.status, HttpStatus.ok, reason: path);
      expect(answer.type?.mimeType, 'image/png', reason: path);
      logos.add(answer.body);
    }
    expect(logos, everyElement(logos.first), reason: 'one made-up logo');
    // The logo: a PNG wider than it is tall, of one colour, decoded with no
    // error, and no poster.
    final logo = await _decodeWhole(logos.first);
    expect(
      (logo.width, logo.height),
      (PosterServer.logoWidth, PosterServer.logoHeight),
    );
    expect(logo.width, greaterThan(logo.height));
    expect(logo.oneColour, isTrue);
    expect(
      logos.first,
      isNot((await _request(server.baseUrl, '/poster/0.png')).body),
    );
    for (final path in [
      // The Hindi SVG, and a logo in any other form or language.
      '/tmdb/w500/logo/m3-hi.svg',
      '/tmdb/w500/logo/t1004-hi.svg',
      '/tmdb/w500/logo/m3-hi.png',
      '/tmdb/w500/logo/m3-en.svg',
      '/tmdb/w500/logo/m3-textless.svg',
      '/tmdb/w500/logo/m3-fr.png',
      '/tmdb/w500/logo/m3-EN.png',
      '/tmdb/w500/logo/m3-.png',
      '/tmdb/w500/logo/m3.png',
      // No kind or id TMDB gives.
      '/tmdb/w500/logo/3-en.png',
      '/tmdb/w500/logo/p3-en.png',
      '/tmdb/w500/logo/m0-en.png',
      '/tmdb/w500/logo/m03-en.png',
      '/tmdb/w500/logo/m3-en.png/',
      // A size that is none of TMDB's logo widths, or the original.
      '/tmdb/w342/logo/m3-en.png',
      '/tmdb/w1280/logo/m3-en.png',
      '/tmdb/original/logo/m3-en.png',
      // Another root.
      '/t/p/w500/logo/m3-en.png',
      '/logo/m3-en.png',
    ]) {
      expect(
        (await _request(server.baseUrl, path)).status,
        HttpStatus.notFound,
        reason: path,
      );
    }
    for (final method in ['POST', 'PUT', 'DELETE', 'HEAD']) {
      expect(
        (await _request(
          server.baseUrl,
          '/tmdb/w500/logo/m3-en.png',
          method: method,
        )).status,
        HttpStatus.notFound,
        reason: method,
      );
    }
    expect(server.backdropRequests, 0, reason: 'a logo is no backdrop');
  });

  // Plan 3S (Task 3S-13): a Stremio page's cards and hero show an add-on's
  // art, which the add-on's stand-in puts under the server's stremioArt.
  test("an add-on's posters and backdrops are served under stremioArt at the "
      "stand-in's paths", () async {
    final server = await PosterServer.start(count: 7, backdrops: 3);
    addTearDown(server.close);
    expect(server.stremioArt, Uri.parse('${server.baseUrl}/stremio'));
    Future<Uint8List> bodyOf(String path) async {
      final answer = await _request(server.baseUrl, path);
      expect(answer.status, HttpStatus.ok, reason: path);
      expect(answer.type?.mimeType, 'image/png', reason: path);
      return answer.body;
    }

    for (final n in [1, 7, 250]) {
      expect(
        await bodyOf('/stremio/poster/$n.png'),
        await bodyOf('/poster/${n % 7}.png'),
      );
      final counted = server.backdropRequests;
      expect(
        await bodyOf('/stremio/backdrop/$n.png'),
        await bodyOf('/backdrop/${n % 3}.png'),
      );
      expect(server.backdropRequests, counted + 2);
    }
    for (final path in [
      '/stremio/poster/0.png',
      '/stremio/poster/x.png',
      '/stremio/poster/1.jpg',
      '/stremio/logo/1.png',
    ]) {
      final answer = await _request(server.baseUrl, path);
      expect(answer.status, HttpStatus.notFound, reason: path);
    }
  });

  // Plan 3F (Ruling 3F-26): Anime mode's cards and hero show AniList's art,
  // which AniList's stand-in, given the server's aniListArt, puts under it at
  // its own paths: a cover is poster id % count, a banner and a fanart
  // backdrop id % backdrops, each counted as a backdrop served, and a clear
  // logo the made-up logo. PNG bytes all, at a banner's and a fanart's .jpg
  // paths too, labelled image/png.
  test("AniList's covers, banners, fanart and clear logos are served under "
      "aniListArt at the stand-in's paths", () async {
    final server = await PosterServer.start(count: 7, backdrops: 3);
    addTearDown(server.close);
    expect(server.aniListArt, Uri.parse('${server.baseUrl}/anilist'));
    final aniList = await AniListStandIn.start(
      anime: 12,
      art: server.aniListArt,
    );
    addTearDown(aniList.close);
    Future<Uint8List> bodyOf(String path) async =>
        (await _request(server.baseUrl, path)).body;
    final posters = [
      for (var i = 0; i < 7; i++) await bodyOf('/poster/$i.png'),
    ];
    final backdrops = [
      for (var i = 0; i < 3; i++) await bodyOf('/backdrop/$i.png'),
    ];
    final logo = await bodyOf('/tmdb/w500/logo/m1-en.png');
    final counted = server.backdropRequests;
    for (var id = 1; id <= 12; id++) {
      final art = await _aniListArtOf(aniList, id);
      expect(
        [for (final address in art) '$address'],
        everyElement(startsWith('${server.aniListArt}/')),
        reason: 'title $id',
      );
      final bodies = <Uint8List>[];
      for (final address in art) {
        final answer = await _request(server.baseUrl, address.path);
        expect(answer.status, HttpStatus.ok, reason: '$address');
        expect(answer.type?.mimeType, 'image/png', reason: '$address');
        bodies.add(answer.body);
      }
      expect(bodies, [
        posters[id % 7],
        posters[id % 7],
        backdrops[id % 3],
        backdrops[id % 3],
        logo,
      ], reason: 'title $id: its cover twice, its banner, fanart and logo');
    }
    expect(
      server.backdropRequests,
      counted + 12 * 2,
      reason: 'each banner and each fanart counted',
    );
    for (final path in [
      '/anilist',
      '/anilist/',
      '/anilist/cover/',
      // No id AniList gives, or a kind or form the stand-in never gives.
      '/anilist/cover/0.png',
      '/anilist/cover/03.png',
      '/anilist/cover/x.png',
      '/anilist/cover/1.jpg',
      '/anilist/cover/1-small.png',
      '/anilist/cover/1-large.jpg',
      '/anilist/cover/1.png/',
      '/anilist/banner/0.jpg',
      '/anilist/banner/1.png',
      '/anilist/fanart/1.png',
      '/anilist/clearlogo/1.jpg',
      '/anilist/poster/1.png',
      '/anilist/cover/99999999999999999999.png',
      // Another root.
      '/ANILIST/cover/1.png',
      '/anilist/anilist/cover/1.png',
      '/cover/1.png',
      '/banner/1.jpg',
    ]) {
      expect(
        (await _request(server.baseUrl, path)).status,
        HttpStatus.notFound,
        reason: path,
      );
    }
    for (final method in ['POST', 'PUT', 'DELETE', 'HEAD']) {
      expect(
        (await _request(
          server.baseUrl,
          '/anilist/cover/1.png',
          method: method,
        )).status,
        HttpStatus.notFound,
        reason: method,
      );
    }
    // With no posters and no backdrops, a cover, a banner and a fanart are
    // 404s; the clear logo needs neither.
    final bare = await PosterServer.start(count: 0);
    addTearDown(bare.close);
    for (final path in [
      '/anilist/cover/1.png',
      '/anilist/cover/1-large.png',
      '/anilist/banner/1.jpg',
      '/anilist/fanart/1.jpg',
    ]) {
      expect(
        (await _request(bare.baseUrl, path)).status,
        HttpStatus.notFound,
        reason: 'none to serve: $path',
      );
    }
    expect(
      (await _request(bare.baseUrl, '/anilist/clearlogo/1.png')).status,
      HttpStatus.ok,
    );
  });

  test('silenceRequests counts the GETs of the WAV, and nothing '
      'else', () async {
    final server = await PosterServer.start(count: 1);
    addTearDown(server.close);
    expect(server.silenceRequests, 0);
    await _request(server.baseUrl, '/poster/0.png');
    await _request(server.baseUrl, '/media/silence.wav', method: 'HEAD');
    await _request(server.baseUrl, '/media/silence.wav', method: 'POST');
    await _request(server.baseUrl, '/media/noise.wav');
    expect(server.silenceRequests, 0);
    await _request(server.baseUrl, '/media/silence.wav');
    expect(server.silenceRequests, 1);
    await _request(server.baseUrl, '/media/silence.wav');
    expect(server.silenceRequests, 2);
  });

  test('while failSilence is set the WAV answers 404 and counts nothing; '
      'cleared, it serves and counts again', () async {
    final server = await PosterServer.start(count: 1);
    addTearDown(server.close);
    expect(server.failSilence, isFalse, reason: 'a server starts serving it');
    await _request(server.baseUrl, '/media/silence.wav');
    expect(server.silenceRequests, 1);

    server.failSilence = true;
    for (var i = 0; i < 2; i++) {
      final failed = await _request(server.baseUrl, '/media/silence.wav');
      expect(failed.status, HttpStatus.notFound, reason: 'GET ${i + 1}');
      expect(failed.body, isEmpty, reason: 'GET ${i + 1}');
    }
    expect(server.silenceRequests, 1, reason: 'a failed GET counts nothing');
    expect(
      (await _request(server.baseUrl, '/poster/0.png')).status,
      HttpStatus.ok,
      reason: 'the posters are served as before',
    );

    server.failSilence = false;
    final answer = await _request(server.baseUrl, '/media/silence.wav');
    expect(answer.status, HttpStatus.ok);
    expect(answer.type?.mimeType, 'audio/wav');
    _expectSilentWav(answer.body);
    expect(server.silenceRequests, 2);
  });

  test('a server of no posters, as the memory tour starts, still serves the '
      'WAV', () async {
    final server = await PosterServer.start(count: 0);
    addTearDown(server.close);
    expect(
      (await _request(server.baseUrl, '/poster/0.png')).status,
      HttpStatus.notFound,
    );
    final answer = await _request(server.baseUrl, '/media/silence.wav');
    expect(answer.status, HttpStatus.ok);
    _expectSilentWav(answer.body);
  });

  test('close ends the server, and a later request fails to connect', () async {
    final server = await PosterServer.start(count: 1);
    // Closes it if the test fails first. A second close does nothing.
    addTearDown(server.close);
    final baseUrl = server.baseUrl;
    expect((await _request(baseUrl, '/poster/0.png')).status, HttpStatus.ok);
    await server.close();
    await expectLater(
      _request(baseUrl, '/poster/0.png'),
      throwsA(isA<SocketException>()),
    );
    expect(
      server.baseUrl,
      baseUrl,
      reason: 'the URL it served at still reads, as a closed server has none',
    );
  });
}
