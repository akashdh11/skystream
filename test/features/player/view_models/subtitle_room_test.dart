// Where two full lines of the film stand while the controls are up: between the
// discs and the thumb of the seek bar, whatever the viewer has set. That they
// are drawn there is in player_subtitles_test.dart, and what the engine is told
// in neutral_subtitle_place_test.dart.
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/features/player/domain/subtitle_style.dart'
    show LinesPlace, SubtitleRoom;
import 'package:skystream/features/player/presentation/view_models/player_metrics.dart';
import 'package:skystream/features/settings/settings.dart' show PlayerSettings;

import '../support/android_text.dart';

const _phones = [
  Size(640, 360),
  Size(780, 360),
  Size(914, 411),
  Size(360, 640),
  Size(360, 780),
  Size(411, 914),
];
const _tablets = [Size(1280, 800), Size(800, 1280)];

final _touched = [
  for (final window in _phones)
    PlayerMetrics(device: DeviceClass.phone, window: window),
  for (final window in _tablets)
    PlayerMetrics(device: DeviceClass.tablet, window: window),
];

/// The two who draw lines on a device that is touched.
typedef _Painter = SubtitleRoom Function(PlayerSettings settings, Size window);

final _painters = <String, _Painter>{
  'the app': SubtitleRoom.app,
  'the engine': (settings, window) =>
      SubtitleRoom.android(settings, window, TextScaler.noScaling),
  'the engine, text at 200 %': (settings, window) =>
      SubtitleRoom.android(settings, window, const AndroidText.at200()),
};

double _bars(PlayerMetrics metrics) =>
    metrics.window.height - metrics.seekTarget.top;

Rect _cueAt(
  PlayerMetrics metrics,
  ({double bottom, double size, Size cue}) at,
) {
  final window = metrics.window;
  return Rect.fromLTWH(
    (window.width - at.cue.width) / 2,
    window.height - at.bottom - at.cue.height,
    at.cue.width,
    at.cue.height,
  );
}

void main() {
  test('two full lines stand between the discs and the thumb at every size of '
      'the setting, however high they are raised', () {
    var (kept, lowered, smaller, full) = (0, 0, 0, 0);
    for (final MapEntry(key: who, value: room) in _painters.entries) {
      for (final metrics in _touched) {
        final PlayerMetrics(:window, :linesRoom) = metrics;
        final thumb = metrics.seekTrack.center.dy - metrics.thumb.height / 2;
        for (final raise in [0.0, .5]) {
          for (var size = 10.0; size <= 80; size++) {
            final reason = '$who, $window, size $size, raised by $raise';
            PlayerSettings settings(double size) =>
                PlayerSettings(subtitleSize: size, subtitleRaise: raise);
            final lines = room(settings(size), window);
            final usual = lines.place(bars: _bars(metrics));
            final place = lines.place(bars: _bars(metrics), between: linesRoom);
            final cue = _cueAt(metrics, place);

            expect(
              cue.top,
              greaterThan(metrics.playDisc.bottom),
              reason: reason,
            );
            // But for what is lost in the sums.
            expect(
              metrics.clearsDiscs(cue.deflate(.001)),
              isTrue,
              reason: reason,
            );
            expect(cue.bottom, lessThan(thumb), reason: reason);

            // One that nearly fills the window may be broken once more, so it has
            // the room for that.
            bool isFull(Size cue) => cue.width > window.width * .9 / 1.1;
            final broken = usual.cue.width > window.width * .9 - .001;
            if (isFull(usual.cue) && !broken) {
              full++;
            } else if (metrics.clearsDiscs(_cueAt(metrics, usual)) &&
                _cueAt(metrics, usual).top > metrics.playDisc.bottom) {
              expect(place, usual, reason: 'as ever: $reason');
              kept++;
            } else if (place.size == usual.size) {
              // No lower than it has to be.
              expect(
                cue.top,
                closeTo(metrics.playDisc.bottom + metrics.discGap, .01),
                reason: reason,
              );
              lowered++;
            } else {
              expect(place.size, lessThan(usual.size), reason: reason);
              // No smaller either: a little larger, it has no room.
              final little = place.size / usual.size * size * 1.01;
              final (:low, :high) = linesRoom!;
              final larger = room(settings(little), window).cue;
              expect(
                larger.height > high - low || isFull(larger),
                isTrue,
                reason: reason,
              );
              smaller++;
            }
          }
        }
      }
    }
    expect([kept, lowered, smaller], everyElement(greaterThan(100)));
    expect(full, lessThan(kept / 3));
  });

  test('the usual size stays what it is on a lying phone, and an upright one '
      'keeps its place, too', () {
    for (final who in ['the app', 'the engine']) {
      for (final (window, stays) in const [
        (Size(914, 411), false),
        (Size(360, 780), true),
        (Size(411, 914), true),
      ]) {
        final metrics = PlayerMetrics(
          device: DeviceClass.phone,
          window: window,
        );
        final lines = _painters[who]!(const PlayerSettings(), window);
        final usual = lines.place(bars: _bars(metrics));
        final place = lines.place(
          bars: _bars(metrics),
          between: metrics.linesRoom,
        );
        expect(place.size, usual.size, reason: '$who, $window');
        if (stays) expect(place, usual, reason: '$who, $window');
      }
    }
  });

  test('what is covered at a side makes the letters smaller only while the '
      'discs are up', () {
    const window = Size(844, 390);
    const metrics = PlayerMetrics(device: DeviceClass.phone, window: window);
    for (final MapEntry(key: who, value: room) in _painters.entries) {
      final lines = room(const PlayerSettings(subtitleSize: 60), window);
      LinesPlace at({double left = 0, double right = 0, bool up = true}) =>
          lines.place(
            bars: _bars(metrics),
            between: up ? metrics.linesRoom : null,
            left: left,
            right: right,
          );
      final usual = at(up: false);
      final beside = at(right: 278, up: false);
      expect((beside.size, beside.bottom), (usual.size, usual.bottom));
      expect(beside.cue.width, lessThan(window.width - 278), reason: who);

      final small = at(right: 278);
      expect(small.size, lessThan(at().size), reason: who);
      expect(small, at(left: 278), reason: who);
      expect(
        small.bottom + small.cue.height,
        lessThanOrEqualTo(metrics.linesRoom!.high + .001),
        reason: who,
      );
    }
  });

  test('a TV and a computer have no discs, and nothing changes there', () {
    for (final device in [DeviceClass.tv, DeviceClass.desktop]) {
      final metrics = PlayerMetrics(
        device: device,
        window: const Size(960, 540),
      );
      expect(metrics.linesRoom, isNull);
    }
  });

  test('in a window lower than any phone the letters can still be read', () {
    for (final (height, size) in [(320.0, 16.2), (280.0, 11), (200.0, 11)]) {
      final metrics = PlayerMetrics(
        device: DeviceClass.phone,
        window: Size(568, height),
      );
      final place = SubtitleRoom.app(
        const PlayerSettings(subtitleSize: 80),
        metrics.window,
      ).place(bars: _bars(metrics), between: metrics.linesRoom);
      expect(place.size, closeTo(size, .1), reason: '$height');
      final cue = _cueAt(metrics, place);
      expect(cue.bottom, lessThan(metrics.seekTrack.top), reason: '$height');
      // The lowest phone there is.
      if (height == 320) expect(cue.overlaps(metrics.playDisc), isFalse);
    }
  });
}
