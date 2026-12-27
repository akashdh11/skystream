import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_android/sky_player_android.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import 'support/device.dart';
import 'support/harness.dart';
import 'support/host.dart';
import 'support/origin.dart';

const _second = Duration(seconds: 1);

/// More than the second that tests have elsewhere. A decoder that gives no picture
/// is found out only with two seconds loaded, and then FFmpeg goes on.
const _fewSeconds = BufferBudget(
  maxBytes: 16 << 20,
  minBuffer: Duration(seconds: 5),
  maxBuffer: Duration(seconds: 5),
  startBuffer: _second,
  afterRebuffer: _second,
  backBuffer: _second,
  diskCacheBytes: 0,
);

/// Who decodes: the device or FFmpeg, and what happens when one of them can't.
void main() {
  useDevice();
  tearDown(() => failSound(false));

  testWidgets('the device names its own decoders without a player', (
    tester,
  ) async {
    final decoders = await SkyPlayerAndroid.pictureDecoders();
    debugPrint('DECODERS $decoders');
    for (final MapEntry(key: format, value: decoder) in decoders.entries) {
      if (!decoder.isHardware) continue;
      // Android asks this much of a chip that it lists at all.
      expect(decoder.maxHeight, greaterThanOrEqualTo(480), reason: format.name);
    }
  });

  testWidgets('the display tells its size without a player', (tester) async {
    final size = await SkyPlayerAndroid.displaySize();
    final menus = tester.view.physicalSize;
    debugPrint('DISPLAY $size, the menus $menus');
    // The menus can be drawn smaller, and lose the bars of the system.
    expect(size.shortestSide, greaterThanOrEqualTo(menus.shortestSide));
    expect(size.longestSide, greaterThanOrEqualTo(menus.longestSide));
  });

  for (final film in ['hevc_ac3.mkv', 'hevc_eac3.mkv', 'seekhead.mkv']) {
    testWidgets('A02: $film plays and seeks', (tester) async {
      final player = await Harness.start(tester);
      await player.open(_film('a02', 'accept/$film'));
      await player.until(
        '3 s in',
        (it) => it.clock.playing && it.clock.now >= _second * 3,
      );
      // An emulator has no decoder for it.
      final sound = await player.event<DecoderSelected>(where: _forSound);
      debugPrint('DECODER of $film: ${sound.name}');
      expect(sound.name, startsWith('ffmpeg'));
      expect(sound.hardware, isFalse);
      final picture = await player.event<DecoderSelected>(where: _forPicture);
      debugPrint('DECODER of $film: ${picture.name}, ${picture.hardware}');

      await player.engine.seekTo(_second * 40);
      await player.until(
        'on again',
        (it) => it.clock.playing && it.clock.now >= _second * 42,
      );
      expect(player.said.whereType<Failed>(), isEmpty);
    });
  }

  for (final (name, path) in [
    ('one stream', 'all.ts'),
    ('HLS', 'index.m3u8'),
  ]) {
    testWidgets('H.264 with no mark between its pictures plays as $name', (
      tester,
    ) async {
      final server = await _serveUnmarked();
      final player = await Harness.start(tester);
      await player.open(
        RemoteSource(
          uri: server.resolve(path),
          mediaType: path == 'all.ts' ? MediaType.progressive : MediaType.hls,
        ),
        budget: _fewSeconds,
      );
      await player.until('2 s in', (it) => it.clock.now >= _second * 2);
      final before = await player.engine.stats();
      await player.until('8 s in', (it) => it.clock.now >= _second * 8);
      final after = await player.engine.stats();
      final shown = after.renderedFrames! - (before.renderedFrames ?? 0);
      debugPrint(
        'UNMARKED $name: $shown shown in 6 s, '
        '${after.droppedFrames - before.droppedFrames} dropped',
      );
      // It has 24 in a second, and an emulator may drop some.
      expect(shown, greaterThan(6 * 24 ~/ 2));

      await player.engine.seekTo(_second * 15);
      await player.until(
        'on again',
        (it) => it.clock.playing && it.clock.now >= _second * 17,
      );
      expect(player.said.whereType<Failed>(), isEmpty);
    });
  }

  testWidgets("a view that FFmpeg has painted in takes the device's picture", (
    tester,
  ) async {
    if (await isTv()) return markTestSkipped('A TV has no FFmpeg pictures.');
    final player = await Harness.start(tester);
    await player.open(_film('view', 'accept/hi10p.mkv'));
    await player.until(
      'High 10 playing',
      (it) => it.clock.playing && it.clock.now >= _second * 3,
    );
    final first = await player.event<DecoderSelected>(where: _forPicture);
    expect(first.name, startsWith('ffmpeg'));

    // Android 9's emulator says that 1080p in H.264 is too much for its decoder.
    await player.open(_film('view', 'accept/hevc_ac3.mkv'));
    await player.until(
      '8 bits playing',
      (it) => it.clock.playing && it.clock.now >= _second * 3,
    );
    final second = await player.event<DecoderSelected>(where: _forPicture);
    debugPrint('DECODER after High 10: ${second.name}, ${second.hardware}');
    expect(second.name, isNot(startsWith('ffmpeg')));
    expect(player.said.whereType<Failed>(), isEmpty);
    expect(await ownLog(), isNot(contains('already connected')));
  });

  testWidgets('a sound decoder that fails gives way to FFmpeg, at its place', (
    tester,
  ) async {
    final player = await Harness.start(tester);
    await player.open(_film('fails', 'prog.mp4'), start: _second * 60);
    await player.until(
      '5 s on',
      (it) => it.clock.playing && it.clock.now >= _second * 65,
    );
    final before = await player.event<DecoderSelected>(where: _forSound);
    expect(before.name, isNot(startsWith('ffmpeg')));

    final since = player.said.length;
    final at = player.engine.current.clock.now;
    await failSound(true);
    final failed = await player.event<Failed>(after: since);
    expect((failed.kind, failed.recoverable), (FailureKind.decoder, true));
    final after = await player.event<DecoderSelected>(
      where: _forSound,
      after: since,
    );
    expect(after.name, startsWith('ffmpeg'));
    final again = await player.until('on again', (it) => it.clock.playing);
    debugPrint('FFMPEG took over at ${again.clock.anchor}, after $at');
    expect(
      again.clock.anchor - at,
      allOf(greaterThan(-_second), lessThan(_second * 3)),
    );
    await player.until('5 s on', (it) => it.clock.now >= at + _second * 5);
    // Nothing but the state has jumped.
    for (final it in player.said.skip(since).whereType<PlayerSnapshot>()) {
      expect(it.duration, again.duration);
      expect(it.clock.anchor, greaterThan(at - _second));
    }
  });

  testWidgets('twice as loud and back, and half as fast again', (tester) async {
    final player = await Harness.start(tester);
    await player.open(_film('loud', 'prog.mp4'));
    await player.until('playing', (it) => it.clock.playing);
    await player.engine.setVolume(2);
    await player.until('twice as loud', (it) => it.volume == 2);
    await player.engine.setRate(1.5);
    final from = await player.until(
      'faster',
      (it) => it.clock.playing && it.clock.rate == 1.5,
    );
    final to = await player.until(
      '9 s on',
      (it) => it.clock.anchor > from.clock.anchor + _second * 9,
    );
    final ran = to.clock.anchor - from.clock.anchor;
    final took = to.clock.anchorMicros - from.clock.anchorMicros;
    expect(ran.inMicroseconds / took, closeTo(1.5, 0.1));
    await player.engine.setVolume(1);
    await player.until('as loud as the film', (it) => it.volume == 1);
    expect(player.said.whereType<Failed>(), isEmpty);
  });

  // An emulator's decoders say little about a device's. So either end is right,
  // but the film has to come to one, and say so.
  for (final sample in [
    'HEVC-HDR10-5M',
    'AV1-HDR10-5M',
    'DV-P5',
    'DV-P8.1',
    'DV-P8.4',
  ]) {
    testWidgets('$sample plays, or fails for want of a decoder', (
      tester,
    ) async {
      final player = await Harness.start(tester);
      await player.open(
        _film('sample', 'accept/samples/Test-Jellyfin-1080p-$sample.mp4'),
      );
      await waitUntil(
        () =>
            player.said.whereType<Failed>().any((it) => !it.recoverable) ||
            player.engine.current.clock.playing &&
                player.engine.current.clock.now >= _second * 2,
        orSay: () => 'it neither plays nor fails',
      );
      final failed = player.said.whereType<Failed>().lastOrNull;
      final decoders = [
        for (final it in player.said.whereType<DecoderSelected>())
          '${it.name} (${it.hardware ? 'hardware' : 'software'})',
      ];
      if (player.engine.current.state != PlaybackState.failed) {
        debugPrint('SAMPLE $sample plays with ${decoders.join(', ')}');
        // It would be green and purple there.
        final forPicture = player.said.whereType<DecoderSelected>().where(
          _forPicture,
        );
        expect(
          forPicture.map((it) => it.name),
          everyElement(isNot(startsWith('ffmpeg'))),
        );
      } else {
        debugPrint('SAMPLE $sample fails: ${failed!.message}');
        expect((failed.kind, failed.recoverable), (FailureKind.decoder, false));
        expect(failed.message, contains('video/'));
      }
    });
  }
}

bool _forSound(DecoderSelected it) => it.type == TrackType.audio;
bool _forPicture(DecoderSelected it) => it.type == TrackType.video;

RemoteSource _film(String tag, String path) =>
    RemoteSource(uri: mediaUri(tag, path), mediaType: MediaType.progressive);

/// Serves the first 24 s of a film on the device itself, as one stream and as
/// HLS, without the delimiters that ffmpeg has put in front of its pictures.
Future<Uri> _serveUnmarked() async {
  final client = HttpClient();
  final segments = <List<int>>[];
  for (var i = 0; i < 4; i++) {
    final uri = mediaUri('unmarked', 'hls/v480/seg00$i.ts');
    final bytes = Uint8List.fromList([
      for (final part in await (await (await client.getUrl(
        uri,
      )).close()).toList())
        ...part,
    ]);
    var marks = 0;
    for (var at = 0; at + 6 <= bytes.length; at++) {
      if (bytes[at] != 0 || bytes[at + 1] != 0 || bytes[at + 2] != 0) continue;
      if (bytes[at + 3] != 1 || bytes[at + 4] & 0x1F != 9) continue;
      bytes.fillRange(at, at + 6, 0);
      marks++;
    }
    expect(marks, greaterThan(100), reason: 'one for each picture');
    segments.add(bytes);
  }
  client.close();

  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  addTearDown(() => server.close(force: true));
  server.listen((request) async {
    final name = request.uri.pathSegments.last;
    final answer = request.response;
    try {
      if (name == 'index.m3u8') {
        answer.write(
          '#EXTM3U\n#EXT-X-VERSION:3\n#EXT-X-TARGETDURATION:6\n'
          '#EXT-X-PLAYLIST-TYPE:VOD\n'
          '${[for (var i = 0; i < 4; i++) '#EXTINF:6.0,\n$i.ts\n'].join()}'
          '#EXT-X-ENDLIST\n',
        );
      } else {
        final body = name == 'all.ts'
            ? [for (final it in segments) ...it]
            : segments[int.parse(name.split('.').first)];
        final range = request.headers.value(HttpHeaders.rangeHeader);
        final from = int.parse(RegExp(r'\d+').firstMatch(range ?? '0')![0]!);
        answer.headers.set(HttpHeaders.acceptRangesHeader, 'bytes');
        if (range != null) {
          answer
            ..statusCode = HttpStatus.partialContent
            ..headers.set(
              HttpHeaders.contentRangeHeader,
              'bytes $from-${body.length - 1}/${body.length}',
            );
        }
        answer
          ..contentLength = body.length - from
          ..add(body.sublist(from));
      }
      await answer.close();
    } on IOException {
      // The player wants no more of it.
    }
  });
  return Uri.parse('http://127.0.0.1:${server.port}/');
}
