// Where the player's bars stand on each device, how large they are, and
// whether they can be read over a white picture.
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show TargetPlatform;
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart' show NavChrome, NfSizes;
import 'package:skystream/features/player/presentation/view_models/player_metrics.dart';

const _white = Color(0xFFFFFFFF);

/// Windows people have, from the smallest to the largest of each device.
const _windows = <String, PlayerMetrics>{
  'small phone on its side': PlayerMetrics(
    device: DeviceClass.phone,
    window: Size(568, 320),
  ),
  'phone on its side': PlayerMetrics(
    device: DeviceClass.phone,
    window: Size(640, 360),
  ),
  'iPhone on its side, notch and home bar': PlayerMetrics(
    device: DeviceClass.phone,
    window: Size(844, 390),
    safeArea: EdgeInsets.fromLTRB(47, 0, 47, 21),
  ),
  'phone on its side, a camera in one edge': PlayerMetrics(
    device: DeviceClass.phone,
    window: Size(915, 412),
    safeArea: EdgeInsets.only(left: 52),
  ),
  'small upright phone': PlayerMetrics(
    device: DeviceClass.phone,
    window: Size(320, 568),
  ),
  'upright phone': PlayerMetrics(
    device: DeviceClass.phone,
    window: Size(360, 780),
  ),
  'upright iPhone, notch and home bar': PlayerMetrics(
    device: DeviceClass.phone,
    window: Size(390, 844),
    safeArea: EdgeInsets.fromLTRB(0, 47, 0, 34),
  ),
  'tablet': PlayerMetrics(
    device: DeviceClass.tablet,
    window: Size(1194, 834),
    safeArea: EdgeInsets.only(top: 24, bottom: 20),
  ),
  'upright tablet': PlayerMetrics(
    device: DeviceClass.tablet,
    window: Size(800, 1280),
  ),
  'tablet in a narrow window, a camera in one edge': PlayerMetrics(
    device: DeviceClass.tablet,
    window: Size(400, 800),
    safeArea: EdgeInsets.only(left: 44, bottom: 20),
  ),
  'smallest desktop window': PlayerMetrics(
    device: DeviceClass.desktop,
    window: Size(360, 400),
  ),
  'narrow desktop window': PlayerMetrics(
    device: DeviceClass.desktop,
    window: Size(400, 800),
  ),
  'desktop window': PlayerMetrics(
    device: DeviceClass.desktop,
    window: Size(1440, 810),
  ),
  'desktop, full screen': PlayerMetrics(
    device: DeviceClass.desktop,
    window: Size(2560, 1440),
  ),
  'very wide monitor': PlayerMetrics(
    device: DeviceClass.desktop,
    window: Size(5120, 1440),
  ),
  'very wide and low monitor': PlayerMetrics(
    device: DeviceClass.desktop,
    window: Size(3840, 1080),
  ),
  'monitor on its side': PlayerMetrics(
    device: DeviceClass.desktop,
    window: Size(1080, 1920),
  ),
  'TV': PlayerMetrics(device: DeviceClass.tv, window: Size(960, 540)),
};

/// The same window with the largest text, which a TV doesn't have.
final Map<String, PlayerMetrics> _largeText = {
  for (final MapEntry(key: name, value: metrics) in _windows.entries)
    if (metrics.device != DeviceClass.tv)
      '$name, large text': PlayerMetrics(
        device: metrics.device,
        window: metrics.window,
        safeArea: metrics.safeArea,
        textScaler: const TextScaler.linear(2),
      ),
};

bool _byFinger(PlayerMetrics metrics) =>
    metrics.device == DeviceClass.phone || metrics.device == DeviceClass.tablet;

/// The discs in the middle of the picture.
Rect _middle(PlayerMetrics metrics) => Rect.fromCenter(
  center: metrics.window.center(Offset.zero),
  width: metrics.playFace + 2 * (metrics.middleFace + metrics.middleGap),
  height: metrics.playFace,
);

/// What of the seek bar is drawn: the track with its thumb. A remote never holds
/// the thumb, and while it is on the bar no button shows its name.
Rect _drawnSeekBar(PlayerMetrics metrics) => Rect.fromCenter(
  center: metrics.seekTrack.center,
  width: metrics.seekTrack.width,
  height: metrics.device == DeviceClass.tv
      ? metrics.thumb.height
      : math.max(metrics.thumb.height, metrics.thumbHeld.height),
);

/// How black [scrim] makes the picture [distance] dp in from its edge.
double _black(PlayerScrim scrim, double distance) {
  final points = scrim.points;
  for (var i = 1; i < points.length; i++) {
    final (near, far) = (points[i - 1], points[i]);
    if (distance <= far.distance) {
      final t = (distance - near.distance) / (far.distance - near.distance);
      return near.opacity + (far.opacity - near.opacity) * t;
    }
  }
  return 0;
}

double _contrast(Color ink, Color ground) {
  final a = Color.alphaBlend(ink, ground).computeLuminance();
  final b = ground.computeLuminance();
  return (math.max(a, b) + 0.05) / (math.min(a, b) + 0.05);
}

void main() {
  test('on a TV what comes up over the film is as large as on the board', () {
    final metrics = _windows['TV']!;
    // Its px, halved: read from the other end of the room.
    expect(metrics.said.fontSize, 14);
    expect(metrics.about.fontSize, 14);
    expect(metrics.small.fontSize, 12);
    expect(metrics.burstText.fontSize, 26);
    expect(metrics.endedTitle.fontSize, 30);
    // A button's name stands beside its glyph.
    expect(metrics.name.fontSize, 11);
  });

  group('on a', () {
    _windows.forEach((name, metrics) {
      test('$name everything has its own place', () {
        final places = [
          metrics.titleBand,
          if (_byFinger(metrics)) _middle(metrics),
          metrics.seekTarget,
          ...metrics.rows,
        ];
        var above = 0.0;
        for (final place in places) {
          expect(place.top, greaterThanOrEqualTo(above), reason: '$places');
          expect(place.left, greaterThanOrEqualTo(0));
          expect(place.right, lessThanOrEqualTo(metrics.window.width));
          above = place.bottom;
        }
        expect(above, lessThanOrEqualTo(metrics.window.height));
      });

      test('$name all one sees is inside the safe area', () {
        final safe = metrics.safeArea;
        final side = metrics.side;
        expect(side, greaterThanOrEqualTo(math.max(safe.left, safe.right)));
        final isTv = metrics.device == DeviceClass.tv;
        expect(metrics.seekTrack.left, moreOrLessEquals(side));
        expect(
          metrics.seekTrack.right,
          moreOrLessEquals(metrics.window.width - side),
        );
        // What the buttons stand on goes a little further out, as the thumb does.
        final out = isTv ? 0 : 4;
        for (final row in metrics.rows) {
          expect(row.left, moreOrLessEquals(side - out));
          expect(
            row.right,
            moreOrLessEquals(metrics.window.width - side + out),
          );
        }
        if (!isTv) {
          // Back's disc is where the app's own pages have it in such a window: in
          // the line of the bar at the top. Where those have it at the bottom, it
          // begins where the seek bar does, and the title ends where that ends.
          final sizes = NfSizes.forDevice(metrics.device);
          final window = metrics.window;
          final barBelow = window.width < 600 && window.height >= 480;
          final inBox = (metrics.button - metrics.face) / 2;
          expect(
            metrics.titleBand.left + inBox,
            moreOrLessEquals(
              barBelow ? metrics.seekTrack.left : math.max(32, safe.left),
            ),
          );
          if (barBelow) {
            expect(
              metrics.titleBand.right - inBox,
              moreOrLessEquals(metrics.seekTrack.right),
            );
          }
          expect(
            metrics.titleBand.top + metrics.backInset + metrics.button / 2,
            moreOrLessEquals(
              safe.top +
                  sizes.barMiddle(
                    barBelow ? NavChrome.bottomPill : NavChrome.iconTopPill,
                  ),
            ),
          );
        }
        expect(metrics.titleBand.top, greaterThanOrEqualTo(safe.top));
        // The box round a glyph may reach into it: nobody drags there.
        final drawn = isTv ? metrics.face : metrics.glyph;
        expect(
          metrics.rows.last.center.dy + drawn / 2,
          lessThanOrEqualTo(metrics.window.height - safe.bottom),
        );
      });

      test('$name the picture stays to be seen behind the bars', () {
        final height = metrics.window.height;
        final (top, bottom) = (metrics.topScrim, metrics.bottomScrim);
        // Never so dark that nothing is seen, and never as far as the middle.
        expect(_black(top, 0), lessThanOrEqualTo(0.62));
        expect(_black(bottom, 0), lessThanOrEqualTo(0.62));
        expect(top.height, lessThanOrEqualTo(height * 0.45));
        expect(bottom.height, lessThanOrEqualTo(height * 0.45));
        var all = 0.0;
        for (var dp = 0.5; dp < height; dp++) {
          all += _black(top, dp) + _black(bottom, height - dp);
        }
        // About a third at most. On the smallest phone the title is as far down as
        // on the app's pages, and the episode below it, small and quiet, has to be
        // read there, too.
        expect(all / height, lessThan(0.36));
      });
    });

    test('phone or a tablet all one touches is 48 dp', () {
      for (final metrics in _windows.values.where(_byFinger)) {
        expect(metrics.button, 48);
        expect(metrics.titleBand.height, greaterThanOrEqualTo(48));
        expect(metrics.seekTarget.height, 48);
        for (final row in metrics.rows) {
          expect(row.height, 48);
        }
        // The thumb can be taken at both ends too.
        final (target, line) = (metrics.seekTarget, metrics.seekTrack);
        expect(target.left, lessThan(line.left));
        expect(target.right, greaterThan(line.right));
        // What one sees of a button is lower than what one presses on a phone.
        expect(metrics.pillOnBar, lessThanOrEqualTo(metrics.face));
        // Below the line are the buttons, above it only the picture.
        expect(target.bottom - line.center.dy, greaterThanOrEqualTo(12));
        expect(line.center.dy - target.top, greaterThan(24));
      }
    });

    test('phone or a tablet no drag begins where the system takes it', () {
      for (final metrics in _windows.values.where(_byFinger)) {
        // Android's way home begins in the lowest 48 dp at most.
        expect(
          metrics.window.height - metrics.seekTarget.bottom,
          greaterThanOrEqualTo(48),
        );
        expect(
          metrics.window.height - metrics.seekTarget.bottom,
          greaterThan(metrics.safeArea.bottom),
        );
      }
    });

    test('what is asked stands as far over the line as the buttons below', () {
      for (final MapEntry(key: name, value: metrics) in _windows.entries) {
        final line = metrics.seekTrack.center.dy;
        final below = metrics.rows.first.center.dy - metrics.pillOnBar / 2;
        final PlayerMetrics(:window, :side, :safeArea) = metrics;
        expect(
          window.height - metrics.askBottom(bars: true),
          moreOrLessEquals(line - (below - line)),
          reason: name,
        );
        expect(
          metrics.askBottom(bars: false),
          moreOrLessEquals(
            // Below the picture it stays where it is.
            metrics.twoRows
                ? metrics.askBottom(bars: true)
                : math.max(side, safeArea.bottom),
          ),
          reason: name,
        );
      }
      final gaps = {
        for (final metrics in _windows.values)
          metrics.device: metrics.askGap.toStringAsFixed(1),
      };
      expect(gaps, {
        DeviceClass.phone: '18.0',
        DeviceClass.tablet: '16.0',
        DeviceClass.desktop: '13.0',
        DeviceClass.tv: '17.0',
      });
    });

    test('desktop the bar takes no click that is meant for the picture', () {
      final metrics = _windows['desktop window']!;
      expect(metrics.seekTarget.height, lessThan(48));
      // Thin at rest, and more where the mouse is and where one drags.
      expect(metrics.seekTrack.height, 4);
      expect(metrics.trackAimed, 6);
      expect(metrics.trackHeld, 12);
    });

    test('the picture over the thumb fits above the bar, or there is none', () {
      for (final MapEntry(key: name, value: metrics) in _windows.entries) {
        final top =
            metrics.seekTrack.center.dy -
            metrics.bubbleAbove -
            metrics.bubble -
            metrics.pictureGap -
            metrics.picture.height;
        expect(top, greaterThanOrEqualTo(metrics.safeArea.top), reason: name);
        expect(metrics.picture.width, 240, reason: name);
      }
      PlayerMetrics low(double height) =>
          PlayerMetrics(device: DeviceClass.phone, window: Size(320, height));
      expect(low(220).picture.width, inExclusiveRange(96, 240));
      expect(low(220).picture.aspectRatio, closeTo(16 / 9, 1e-9));
      expect(low(150).picture, Size.zero);
    });

    test('the bubble grows with the text it holds', () {
      PlayerMetrics scaled(double scale) => PlayerMetrics(
        device: DeviceClass.phone,
        window: const Size(844, 390),
        textScaler: TextScaler.linear(scale),
      );
      expect(scaled(1).bubble, 28);
      expect(scaled(2).bubble, 28 + 18);
    });

    test('TV all stays 5 % off the edges, which some sets cut off', () {
      final metrics = _windows['TV']!;
      const inside = Rect.fromLTRB(48, 27, 960 - 48, 540 - 27);
      expect(metrics.titleBand.top, greaterThanOrEqualTo(inside.top));
      expect(metrics.side, greaterThanOrEqualTo(inside.left));
      final row = metrics.rows.single;
      expect(
        row.center.dy + metrics.face / 2,
        lessThanOrEqualTo(inside.bottom),
      );
    });

    test('TV the seek bar stands right above the buttons', () {
      final metrics = _windows['TV']!;
      final (row, seekBar) = (metrics.rows.single, _drawnSeekBar(metrics));
      expect(seekBar.bottom, lessThanOrEqualTo(row.top));
      expect(row.top - metrics.seekTrack.bottom, lessThan(20));
    });
  });

  test('two rows on an upright phone, one everywhere else', () {
    expect(
      {
        for (final MapEntry(key: name, value: metrics) in _windows.entries)
          if (metrics.twoRows) name,
      },
      {
        'small upright phone',
        'upright phone',
        'upright iPhone, notch and home bar',
      },
    );
    for (final metrics in _windows.values) {
      expect(metrics.rows, hasLength(metrics.twoRows ? 2 : 1));
    }
  });

  test('the two lines of the title fit in their band, in large text too', () {
    ({..._windows, ..._largeText}).forEach((name, metrics) {
      double height(TextStyle style) {
        final painter = TextPainter(
          text: TextSpan(text: 'Ag', style: style),
          textDirection: TextDirection.ltr,
          textScaler: metrics.textScaler,
        )..layout();
        final height = painter.height;
        painter.dispose();
        return height;
      }

      expect(
        height(metrics.title) + metrics.titleGap + height(metrics.episode),
        lessThanOrEqualTo(metrics.titleBand.height),
        reason: name,
      );
    });
  });

  // Black is all that parts white words from a white picture: no word, sign or
  // line has an outline.
  test('the shade is dark as far as the title and the seek bar go', () {
    ({..._windows, ..._largeText}).forEach((name, metrics) {
      final seekBar = metrics.window.height - metrics.seekTrack.center.dy;
      expect(
        _black(metrics.bottomScrim, seekBar),
        closeTo(0.52, 0.01),
        reason: name,
      );
      final band = metrics.titleBand;
      double high(TextStyle style) =>
          metrics.textScaler.scale(style.fontSize! * style.height!);
      final both =
          high(metrics.title) + metrics.titleGap + high(metrics.episode);
      // The lower line is the small one.
      final foot = band.center.dy + both / 2;
      expect(_black(metrics.topScrim, foot), closeTo(0.6, 0.01), reason: name);
    });
  });

  // The bars themselves: player_bars_test.dart, by their pixels.
  group('over a white picture', () {
    test('what is in the middle has 3 : 1 on its disc, without a scrim', () {
      for (final metrics in _windows.values) {
        final disc = Color.alphaBlend(metrics.middleFill, _white);
        expect(_contrast(metrics.icon, disc), greaterThanOrEqualTo(3));
        // On every device, whatever accent the viewer has.
        final own = PlayerMetrics(
          device: metrics.device,
          window: metrics.window,
          colors: const NfColors(accent: Color(0xFF8C7BFF)),
        );
        expect(_contrast(own.waits, disc), greaterThanOrEqualTo(3));
      }
    });

    test('text in the middle has 4.5 : 1 on its ground', () {
      for (final metrics in _windows.values) {
        for (final (text, fill) in [
          (metrics.burstText, metrics.burstFill),
          (metrics.said, metrics.sayFill),
          (metrics.figures, metrics.sayFill),
        ]) {
          final ground = Color.alphaBlend(fill, _white);
          expect(_contrast(text.color!, ground), greaterThanOrEqualTo(4.5));
        }
      }
    });

    test('what has a fill of its own is read on that', () {
      for (final metrics in _windows.values) {
        // Nothing of the picture shows through these, and a little of it through
        // what is no TV's.
        expect([metrics.live.a, metrics.focusFill.a], [1, 1]);
        expect(metrics.plate.a, metrics.device == DeviceClass.tv ? 1 : 0.72);
        final plate = Color.alphaBlend(metrics.plate, _white);
        expect(_contrast(metrics.name.color!, plate), greaterThan(4.5));
        expect(_contrast(metrics.small.color!, plate), greaterThan(4.5));
        expect(_contrast(metrics.onLive, metrics.live), greaterThan(4.5));
        expect(_contrast(metrics.icon, plate), greaterThan(3));
        expect(_contrast(metrics.on, plate), greaterThan(3));
        // The chip that skips.
        for (final lit in [false, true]) {
          for (final pressed in [false, true]) {
            final fill = metrics.chipFill(lit: lit, pressed: pressed);
            expect(fill.a, 1);
            expect(
              _contrast(metrics.chipInk(lit: lit), fill),
              greaterThan(4.5),
            );
          }
        }
        expect(
          _contrast(metrics.focusGlyph, metrics.focusFill),
          greaterThan(3),
        );
      }
    });
  });

  group('"Full screen mode" on a desktop', () {
    double scale(
      Size window, {
      DeviceClass device = DeviceClass.tv,
      TargetPlatform platform = TargetPlatform.windows,
    }) => tvLookScale(window, device: device, platform: platform);

    test('is laid out as on a TV and drawn as large as the screen is', () {
      expect(scale(const Size(1920, 1080)), 2);
      expect(
        scale(const Size(2560, 1440), platform: TargetPlatform.macOS),
        2560 / 960,
      );
      expect(scale(const Size(1440, 900), platform: TargetPlatform.linux), 1.5);
      // The side that has less room decides.
      expect(scale(const Size(3440, 1080)), 2);
      expect(scale(const Size(1080, 1920)), 1080 / 960);
    });

    test('never becomes smaller', () {
      expect(scale(const Size(800, 500)), 1);
      expect(scale(const Size(960, 540)), 1);
    });

    test('has bars that take as much more of the lower edge', () {
      double bars(
        Size window, {
        DeviceClass device = DeviceClass.tv,
        TargetPlatform platform = TargetPlatform.windows,
        EdgeInsets safeArea = EdgeInsets.zero,
        TextScaler textScaler = TextScaler.noScaling,
      }) => playerBarsHeight(
        window,
        device: device,
        platform: platform,
        safeArea: safeArea,
        textScaler: textScaler,
      );
      final onTv = bars(const Size(960, 540), platform: TargetPlatform.android);
      expect(onTv, greaterThan(50));
      expect(bars(const Size(1920, 1080)), 2 * onTv);
      // A real one with as many dp draws them as they are.
      expect(
        bars(const Size(1920, 1080), platform: TargetPlatform.android),
        lessThan(1.5 * onTv),
      );
      for (final metrics in _windows.values) {
        if (metrics.device == DeviceClass.tv) continue;
        expect(
          bars(
            metrics.window,
            device: metrics.device,
            safeArea: metrics.safeArea,
            textScaler: metrics.textScaler,
          ),
          metrics.window.height - metrics.seekTarget.top,
        );
      }
    });

    test('is no real TV, and none of the other layouts', () {
      const window = Size(1920, 1080);
      for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
        expect(scale(window, platform: platform), 1);
      }
      for (final device in DeviceClass.values) {
        if (device == DeviceClass.tv) continue;
        expect(scale(window, device: device), 1);
      }
    });
  });

  // A film is paused to read them, and Android's engine draws them under the
  // scrim.
  test('the lines over the seek bar can be read', () {
    for (final MapEntry(key: name, value: metrics) in _windows.entries) {
      if (metrics.device == DeviceClass.desktop) continue;
      final height = metrics.window.height;
      final (:low, :high) =
          metrics.linesRoom ??
          (low: height - metrics.seekTarget.top, high: height / 2);
      // From the feet of the lowest line's letters up.
      for (var dp = low + 12; dp <= high; dp++) {
        final black = _black(metrics.bottomScrim, dp);
        final line = Color.alphaBlend(
          Color.fromRGBO(0, 0, 0, black),
          const Color(0xFFFFFFFF),
        );
        expect(
          _contrast(line, const Color(0xFF000000)),
          greaterThanOrEqualTo(4.5),
          reason: '$name, ${dp - low} dp over the seek bar',
        );
      }
    }
  });

  test('a scrim runs out softly, without an edge in the picture', () {
    for (final metrics in _windows.values) {
      for (final scrim in [metrics.topScrim, metrics.bottomScrim]) {
        expect(scrim.points.length, greaterThan(24));
        var before = _black(scrim, 0);
        for (var dp = 1.0; dp < scrim.height; dp++) {
          final black = _black(scrim, dp);
          // Nowhere level: where that begins, one sees a line.
          expect(black, lessThan(before), reason: '$dp dp in');
          // A step the eye would take for a line.
          expect(before - black, lessThan(0.04), reason: '$dp dp in');
          before = black;
        }
        expect(_black(scrim, scrim.height), 0);
      }
    }
  });

  test('is equal by value', () {
    PlayerMetrics metrics({
      DeviceClass device = DeviceClass.phone,
      double width = 640,
      double notch = 0,
      double text = 1,
      Color accent = const Color(0xFFE6E6E6),
    }) => PlayerMetrics(
      device: device,
      window: Size(width, 360),
      safeArea: EdgeInsets.only(left: notch),
      textScaler: TextScaler.linear(text),
      colors: NfColors(accent: accent),
    );
    expect(metrics(), metrics());
    expect(metrics().hashCode, metrics().hashCode);
    expect({
      metrics(),
      metrics(device: DeviceClass.tablet),
      metrics(width: 641),
      metrics(notch: 40),
      metrics(text: 1.3),
      metrics(accent: const Color(0xFF5AB0FF)),
    }, hasLength(6));
    expect(metrics().bottomScrim, metrics().bottomScrim);
    expect(metrics().bottomScrim.hashCode, metrics().bottomScrim.hashCode);
    expect(metrics().bottomScrim, isNot(metrics().topScrim));
  });
}
