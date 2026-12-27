import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

import 'origin.dart';

/// Serves prog.mp4 on the device itself as a phone records it that is held
/// upright: the same pictures of 1920 x 1080, and a header that has them turned.
///
/// It is served from [at], one of the device's own addresses.
Future<Uri> serveUpright({InternetAddress? at}) async {
  final client = HttpClient();
  final film = mediaUri('picture-upright', 'prog.mp4');
  Future<HttpClientResponse> ask(String? range) async {
    final request = await client.getUrl(film);
    if (range != null) request.headers.set(HttpHeaders.rangeHeader, range);
    return request.close();
  }

  // The matrix in the header of the first track, 44 bytes behind its name: a
  // quarter of a turn, and back into the frame.
  final head = await ask('bytes=0-1023');
  final name = String.fromCharCodes((await head.toList()).expand((it) => it))
      .indexOf('tkhd');
  final turn = ByteData(36)
    ..setInt32(4, 0x10000)
    ..setInt32(12, -0x10000)
    ..setInt32(24, 1080 << 16)
    ..setInt32(32, 0x40000000);

  final server = await HttpServer.bind(at ?? InternetAddress.loopbackIPv4, 0);
  addTearDown(() async {
    await server.close(force: true);
    client.close(force: true);
  });
  server.listen((request) async {
    final theirs = await ask(request.headers.value(HttpHeaders.rangeHeader));
    final range = theirs.headers.value(HttpHeaders.contentRangeHeader);
    final ours = request.response
      ..statusCode = theirs.statusCode
      ..contentLength = theirs.contentLength
      ..headers.set(HttpHeaders.acceptRangesHeader, 'bytes');
    if (range != null) ours.headers.set(HttpHeaders.contentRangeHeader, range);
    var at = int.parse(RegExp(r'\d+').firstMatch(range ?? '0')![0]!);
    try {
      await ours.addStream(
        theirs.map((bytes) {
          final turned = Uint8List.fromList(bytes);
          for (var i = 0; i < 36; i++) {
            final place = name + 44 + i - at;
            if (place >= 0 && place < turned.length) {
              turned[place] = turn.getUint8(i);
            }
          }
          at += turned.length;
          return turned;
        }),
      );
      await ours.close();
    } on IOException {
      // The player wants no more of it.
    }
  });
  return Uri(
    scheme: 'http',
    host: server.address.address,
    port: server.port,
    path: '/upright.mp4',
  );
}
