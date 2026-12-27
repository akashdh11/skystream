// The window's own buttons in mpv's window are those of the app's window
// (`WindowStrip`), to the pixel: the viewer sees one window, and nothing may jump
// when a film opens or ends.
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart' show DeviceClass;
import 'package:sky_player_mpv/osd.dart';
import 'package:skystream/common/desktop/window_strip.dart';
import 'package:skystream/features/player/presentation/osd/osd_look.dart';
import 'package:skystream/features/player/presentation/osd/window_corner.dart';
import 'package:skystream/features/player/presentation/view_models/small_window.dart';
import 'package:skystream/l10n/generated/app_localizations_en.dart';

import '../../support/osd_corner.dart';
import '../../support/osd_scene_painter.dart';
import 'osd_long_words.dart' show lookFor;

final _l10n = AppLocalizationsEn();

/// The upper [size] of what [draw] makes, on the grey of a film.
Future<Uint8List> _pixels(Size size, void Function(Canvas canvas) draw) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder)
    ..drawRect(Offset.zero & size, Paint()..color = const Color(0xFF406080));
  draw(canvas);
  final picture = recorder.endRecording();
  final image = await picture.toImage(size.width.toInt(), size.height.toInt());
  final bytes = await image.toByteData();
  image.dispose();
  picture.dispose();
  return bytes!.buffer.asUint8List();
}

void main() {
  setUpAll(OsdTextMeasurer.load);

  const both = TargetPlatformVariant({
    TargetPlatform.windows,
    TargetPlatform.linux,
  });
  const window = Size(640, 400);

  OsdLook look({
    Size size = window,
    double scale = 1,
    TextDirection direction = TextDirection.ltr,
    DeviceClass device = DeviceClass.desktop,
  }) => lookFor(
    size,
    device: device,
    scale: scale,
    direction: direction,
    top: WindowStrip.here!.height,
  );

  for (final direction in TextDirection.values) {
    for (final scale in const [1.0, 2.0]) {
      testWidgets(
        'they look as in the app\'s window, ${direction.name}, $scale '
        'pixels to a dp',
        variant: both,
        (tester) async {
          final strip = WindowStrip.here!;
          final screen = Size(window.width, strip.height) * scale;
          for (final (hovered, isPressed, isOn) in [
            (null, false, false),
            (null, false, true),
            for (final button in WindowButton.values) ...[
              (button, false, false),
              (button, true, true),
            ],
          ]) {
            // A window that is maximized has no pin.
            if (isOn && hovered == WindowButton.pin) continue;
            final scene = cornerScene(
              look(scale: scale, direction: direction),
              _l10n,
              hovered: hovered,
              isPressed: isPressed,
              isMaximized: isOn,
            )!;
            final drawn = _pixels(
              screen,
              (canvas) => OsdScenePainter([scene]).paint(canvas, screen),
            );
            final shown = _pixels(screen, (canvas) {
              canvas.scale(scale);
              final places = strip.placesIn(
                window.width,
                mirrored: direction == TextDirection.rtl,
                shown: {
                  if (hovered != null) ...{
                    if (!isOn) WindowButton.pin,
                    WindowButton.fullScreen,
                  },
                  ...WindowButton.always,
                },
              );
              for (final MapEntry(key: button, value: place)
                  in places.entries) {
                strip.paint(
                  canvas,
                  button,
                  place.face,
                  isOn: isOn && button == WindowButton.maximize,
                  isHovered: button == hovered,
                  isPressed: button == hovered && isPressed,
                );
              }
            });
            final [mine, its] = (await tester.runAsync(
              () => Future.wait([drawn, shown]),
            ))!;
            var most = 0;
            for (final (index, byte) in mine.indexed) {
              most = math.max(most, (byte - its[index]).abs());
            }
            expect(
              most,
              lessThan(24),
              reason: '$hovered, pressed $isPressed, on $isOn',
            );
          }
        },
      );
    }
  }

  testWidgets(
    'they keep their size where the player is drawn as on a TV',
    variant: both,
    (tester) async {
      const size = Size(1920, 1080);
      final scene = cornerScene(
        look(size: size, device: DeviceClass.tv),
        _l10n,
      )!;
      expect(
        {
          for (final (part, _) in partsOf(scene))
            if (part case OsdBox(:final id?, :final rect)
                when id != WindowCorner.groundId)
              id: rect,
        },
        {
          for (final MapEntry(key: button, value: place)
              in WindowStrip.here!
                  .placesIn(size.width, mirrored: false)
                  .entries)
            WindowCorner.idOf(button): place.target,
        },
      );
    },
  );

  testWidgets(
    'a window too small for the player\'s controls can be moved and closed by '
    'them all the same',
    variant: both,
    (tester) async {
      final strip = WindowStrip.here!;
      for (final size in [
        SmallWindow.least,
        Size(SmallWindow.least.width - 60, 120),
      ]) {
        final parts = partsOf(cornerScene(look(size: size), _l10n)!);
        final targets = {
          for (final (part, _) in parts)
            if (part case OsdBox(:final id?, :final rect)) id: rect,
        };
        expect(
          targets[WindowCorner.idOf(WindowButton.close)],
          strip
              .placesIn(size.width, mirrored: false)[WindowButton.close]!
              .target,
        );
        expect(targets.keys, contains(WindowCorner.groundId));
        expect(
          targets.values.map((it) => it.left),
          everyElement(isNonNegative),
        );
        // There is no title that would bring one.
        expect(parts.any((found) => found.$1 is OsdGradient), isTrue);
      }
    },
  );

  testWidgets(
    'over a panel that comes from below they bring a shade, since the picture '
    'behind them can be white',
    variant: both,
    (tester) async {
      bool isShaded(Size size, CornerGround ground) =>
          partsOf(cornerScene(look(size: size), _l10n, ground: ground)!)
              .any((found) => found.$1 is OsdGradient);
      expect(isShaded(const Size(360, 640), CornerGround.panel), isTrue);
      expect(isShaded(const Size(360, 640), CornerGround.shade), isFalse);
      expect(isShaded(const Size(1280, 720), CornerGround.panel), isFalse);
    },
  );
}
