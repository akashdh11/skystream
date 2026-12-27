// The small pictures for the seek bar: the right ones, in time, and nothing for
// them where nobody wants any.
//
// The films are made by tool/acceptance/formats.sh. Each ten seconds have a
// colour of their own, and a white band lies along the top.
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import 'support/films.dart';
import 'support/harness.dart';

const _second = Duration(seconds: 1);

/// As in the script.
const _colours = [
  0xff0000, 0x00c000, 0x0000ff, 0xffff00, 0xff00ff, 0x00ffff, //
  0x000000, 0x808080, 0xff8000, 0x8000ff, 0x005000, 0xffa0c0,
];
const _white = 0xffffff;

void main() {
  startDeviceTests();

  testWidgets('each is of its place, small and in time', (tester) async {
    final (rig, _) = await _film(tester, 'formats/colours.mp4');
    expect(rig.engine.capabilities.seekPreviews, isTrue);
    // Those behind it are there only once the film is loaded so far.
    for (final at in [3, 15, 27, 39, 55, 75, 95, 115]) {
      final picture = await _picture(rig, _second * at, _colours[at ~/ 10]);
      expect((picture.width, picture.height), (160, 90));
      expect(picture.at(0.5, 0.08), _white, reason: 'the top');
    }
    // It has gone on meanwhile, without a break.
    await rig.playsOn();
    expect(rig.failures, isEmpty);
    expect((await rig.engine.stats()).droppedFrames, lessThan(5));
  });

  testWidgets('they have the shape that the film is shown in', (tester) async {
    final (rig, _) = await _film(tester, 'anamorphic.mp4');
    final picture = await _picture(rig, _second * 3);
    expect(picture.width / picture.height, closeTo(2560 / 1080, 0.02));
  });

  // The engine's own way of showing films, the simulator's, knows of no turn: the
  // film itself lies on its side there.
  testWidgets('a phone held upright, and they are upright', (tester) async {
    final (rig, _) = await _film(tester, 'formats/turned.mp4');
    expect((rig.now.videoWidth, rig.now.videoHeight), (360, 640));
    final picture = await _picture(rig, _second * 15, _colours[1]);
    expect(picture.width, inInclusiveRange(150, 160));
    expect(picture.width / picture.height, closeTo(360 / 640, 0.02));
    expect(picture.at(0.08, 0.5), _white, reason: 'the band');
    expect(picture.at(0.92, 0.5), _colours[1]);
  }, skip: isSimulator);

  testWidgets('a newer question ends the one before', (tester) async {
    final (rig, _) = await _film(tester, 'formats/colours.mp4');
    await _picture(rig, _second * 25);
    final old = rig.engine.seekPreview(_second * 5, maxWidth: 120);
    final next = rig.engine.seekPreview(_second * 25, maxWidth: 120);
    expect(await old, isNull);
    expect(await next, isNotNull);
    // Nobody waits for an answer once the film is gone.
    final last = rig.engine.seekPreview(_second * 15, maxWidth: 200);
    await rig.engine.stop();
    expect(await last, isNull);
  });

  testWidgets(
    'far away one comes too, and only where they are wanted',
    (tester) async {
      final far = _second * 500;
      final (rig, origin) = await _film(tester, 'prog.mp4');
      final waiting = Stopwatch()..start();
      await _picture(rig, far);
      debugPrint('PICTURES 500 s away after ${waiting.elapsedMilliseconds} ms');
      await rig.engine.stop();
      final wanted = await origin.requests();

      // Without the setting nothing is read for them, whoever asks.
      final (other, unasked) = await _film(tester, 'prog.mp4', wants: false);
      while (waiting.elapsed < const Duration(seconds: 80)) {
        expect(await other.engine.seekPreview(far, maxWidth: 160), isNull);
        await Future<void>.delayed(_second);
      }
      final all = await unasked.requests();
      debugPrint(
        'PICTURES requests: ${wanted.length} with, ${all.length} without',
      );
      expect(all.length, lessThan(wanted.length));
    },
    skip: isSimulator,
    timeout: const Timeout(Duration(minutes: 3)),
  );

  testWidgets('a channel has none, and says so', (tester) async {
    final origin = await Origin.start('channel');
    final channel = await origin.broadcast(
      'hls',
      playlist: 'index.m3u8',
      parts: '.ts',
    );
    final rig = Rig();
    await rig.show(tester);
    await rig.engine.configure(const EngineOptions(seekPreviews: true));
    await rig.open(
      RemoteSource(uri: channel, mediaType: MediaType.hls, isLiveHint: true),
    );
    await rig.playsOn();
    expect(rig.engine.capabilities.seekPreviews, isFalse);
    expect(await rig.engine.seekPreview(rig.place, maxWidth: 160), isNull);
  });
}

Future<(Rig, Origin)> _film(
  WidgetTester tester,
  String path, {
  bool wants = true,
}) async {
  final origin = await Origin.start('pictures$wants');
  final rig = Rig();
  await rig.show(tester);
  await rig.engine.configure(EngineOptions(seekPreviews: wants));
  await rig.open(origin.film(path));
  await rig.playsOn();
  return (rig, origin);
}

/// Asks as the app does while the viewer holds the bar: again and again. Far from
/// what is loaded the first one may be from up to a minute beside it; with a
/// [colour] this waits for the right one.
Future<_Picture> _picture(Rig rig, Duration at, [int? colour]) async {
  final waiting = Stopwatch()..start();
  while (waiting.elapsed < _second * 60) {
    final asked = Stopwatch()..start();
    final file = await rig.engine.seekPreview(at, maxWidth: 160);
    expect(asked.elapsed, lessThan(const Duration(milliseconds: 1500)));
    final picture = file == null ? null : await _Picture.read(file);
    final shows = picture?.at(0.6, 0.6);
    if (picture != null && (colour == null || shows == colour)) {
      debugPrint('PICTURES at $at after ${waiting.elapsedMilliseconds} ms');
      return picture;
    }
    if (shows != null) {
      final away = _colours.indexOf(shows) - _colours.indexOf(colour!);
      expect(away.abs(), lessThanOrEqualTo(6), reason: 'at $at');
    }
    await Future<void>.delayed(const Duration(milliseconds: 200));
  }
  fail('no picture of $at within a minute');
}

class _Picture {
  _Picture(this.width, this.height, this._bytes);

  final int width;
  final int height;
  final ByteData _bytes;

  static Future<_Picture> read(Uint8List file) async {
    final codec = await ui.instantiateImageCodec(file);
    final image = (await codec.getNextFrame()).image;
    return _Picture(image.width, image.height, (await image.toByteData())!);
  }

  /// The one of our colours that is nearest to what shows there. Both are parts of
  /// the whole width and height.
  int at(double x, double y) {
    final place = ((height * y).floor() * width + (width * x).floor()) * 4;
    int away(int colour) {
      final [red, green, blue] = [
        for (final (i, shift) in [16, 8, 0].indexed)
          (_bytes.getUint8(place + i) - (colour >> shift & 0xff)).abs(),
      ];
      return red + green + blue;
    }

    return [
      ..._colours,
      _white,
    ].reduce((best, it) => away(it) < away(best) ? it : best);
  }
}
