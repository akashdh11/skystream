import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_mpv/src/engine/mpv_picture.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

void main() {
  test('a fit maps to keepaspect, panscan and video-unscaled', () {
    for (final (fit, keepAspect, panscan, unscaled) in [
      (VideoFit.fit, true, 0.0, false),
      (VideoFit.crop, true, 1.0, false),
      (VideoFit.stretch, false, 0.0, false),
      (VideoFit.original, true, 0.0, true),
    ]) {
      expect(fitOptions(fit), {
        'keepaspect': keepAspect,
        'panscan': panscan,
        'video-unscaled': unscaled ? 'yes' : 'no',
      }, reason: '$fit');
    }
  });

  group('beside a part of the window that is left free', () {
    Map<String, Object> options({
      double left = 0,
      double right = 0,
      VideoFit fit = VideoFit.fit,
      Size area = const Size(1280, 720),
      Size video = const Size(1920, 1080),
    }) => roomOptions(
      left: left,
      right: right,
      fit: fit,
      area: area,
      video: video,
    );

    test('the picture has the rest', () {
      expect(options(left: 0.1, right: 0.25), {
        'video-margin-ratio-left': 0.1,
        'video-margin-ratio-right': 0.25,
        'keepaspect': true,
        'video-scale-x': 1.0,
        'video-scale-y': 1.0,
      });
      // mpv takes no more than this.
      expect(
        options(left: -1, right: 7),
        allOf(
          containsPair('video-margin-ratio-left', 0.0),
          containsPair('video-margin-ratio-right', 1.0),
        ),
      );
    });

    test('and is stretched over it, where it is to be', () {
      // mpv has no margins without its shape, so that is kept, and undone.
      final wide = options(right: 0.25, fit: VideoFit.stretch);
      expect(wide['keepaspect'], true);
      expect(wide['video-scale-x'], 1.0);
      expect(wide['video-scale-y'], closeTo(720 / 540, 1e-9));
      final high = options(
        right: 0.25,
        fit: VideoFit.stretch,
        video: const Size(720, 720),
      );
      expect(high['video-scale-x'], closeTo(960 / 720, 1e-9));
      expect(high['video-scale-y'], 1.0);
      // Until a size is known it keeps its shape.
      for (final early in [
        options(right: 0.25, fit: VideoFit.stretch, area: Size.zero),
        options(right: 0.25, fit: VideoFit.stretch, video: Size.zero),
        options(right: 1, fit: VideoFit.stretch),
      ]) {
        expect(early['video-scale-x'], 1.0);
        expect(early['video-scale-y'], 1.0);
      }
    });

    test('with nothing left free all is as it was', () {
      expect(options(fit: VideoFit.stretch), {
        'video-margin-ratio-left': 0.0,
        'video-margin-ratio-right': 0.0,
        'keepaspect': false,
        'video-scale-x': 1.0,
        'video-scale-y': 1.0,
      });
    });
  });

  group('the transform', () {
    const area = Size(1920, 1080);

    Map<String, Object> options({
      double scale = 1,
      double panX = 0,
      double panY = 0,
      VideoFit fit = VideoFit.fit,
      Size area = area,
      Size video = const Size(640, 480),
    }) => transformOptions(
      scale: scale,
      panX: panX,
      panY: panY,
      fit: fit,
      area: area,
      video: video,
    );

    test('zoom is a power of two', () {
      for (final (scale, zoom) in [
        (1.0, 0.0),
        (2.0, 1.0),
        (0.25, -2.0),
        (1.5, 0.58496),
        // As far as mpv goes.
        (0.0, -20.0),
      ]) {
        expect(options(scale: scale)['video-zoom'], closeTo(zoom, 1e-5));
      }
    });

    test('a pan is a fraction of the area', () {
      // What mpv counts in: the picture as it is shown. 4:3 on a screen of 16:9
      // is 1440 pixels wide when it fits, and 1440 high when it covers.
      for (final (fit, scale, panX, panY) in [
        (VideoFit.fit, 1.0, 480 / 1440, 270 / 1080),
        (VideoFit.fit, 2.0, 480 / 2880, 270 / 2160),
        (VideoFit.crop, 1.0, 480 / 1920, 270 / 1440),
        (VideoFit.original, 1.0, 480 / 640, 270 / 480),
        (VideoFit.original, 0.5, 480 / 320, 270 / 240),
        (VideoFit.stretch, 1.0, 480 / 1920, 270 / 1080),
      ]) {
        final moved = options(scale: scale, panX: 0.25, panY: 0.25, fit: fit);
        expect(moved['video-pan-x'], closeTo(panX, 1e-9), reason: '$fit');
        expect(moved['video-pan-y'], closeTo(panY, 1e-9), reason: '$fit');
      }
      final back = options(panX: -0.25, panY: -0.25);
      expect(back['video-pan-x'], closeTo(-480 / 1440, 1e-9));
      expect(back['video-pan-y'], closeTo(-270 / 1080, 1e-9));
    });

    test('while a size is not known, nothing moves', () {
      for (final moved in [
        options(panX: 0.25, panY: 0.25, area: Size.zero),
        options(panX: 0.25, panY: 0.25, video: Size.zero),
        options(panX: 0.25, panY: 0.25, scale: 0),
      ]) {
        expect(moved['video-pan-x'], 0.0);
        expect(moved['video-pan-y'], 0.0);
      }
    });
  });
}
