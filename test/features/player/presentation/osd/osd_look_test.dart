import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_mpv/osd.dart';
import 'package:skystream/features/player/presentation/osd/osd_look.dart';
import 'package:skystream/features/player/presentation/osd/osd_party_room.dart'
    show inFilmsRoom;
import 'package:skystream/features/player/presentation/view_models/player_metrics.dart'
    show DeviceClass;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(OsdTextMeasurer.load);

  // The device's own scale is 1.5 in all of them.
  for (final (what, screen, device, window, scale) in [
    (
      '"Full screen mode" is laid out for a TV and drawn larger',
      const Size(3840, 2160),
      DeviceClass.tv,
      const Size(960, 540),
      4.0,
    ),
    (
      'and in a window of another shape as large as it fits',
      const Size(2160, 1620),
      DeviceClass.tv,
      const Size(960, 720),
      2.25,
    ),
    (
      'never smaller than it is',
      const Size(1200, 750),
      DeviceClass.tv,
      const Size(800, 500),
      1.5,
    ),
    (
      'the look for a desk keeps its size',
      const Size(3840, 2160),
      DeviceClass.desktop,
      const Size(2560, 1440),
      1.5,
    ),
  ]) {
    test(what, () {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      final look = OsdLook.onScreen(
        screen,
        device: device,
        scale: 1.5,
        measure: OsdTextMeasurer.loaded!,
        scaler: TextScaler.noScaling,
        direction: TextDirection.ltr,
      );
      expect(look.metrics.window, window);
      expect(look.scale, scale);
    });
  }

  group('With others beside the film', () {
    OsdLook look(TextDirection direction) => OsdLook.onScreen(
      const Size(2160, 1215),
      device: DeviceClass.desktop,
      scale: 1.5,
      measure: OsdTextMeasurer.loaded!,
      scaler: TextScaler.noScaling,
      direction: direction,
    );

    test('it has the rest of the screen, from where its part begins', () {
      final whole = look(TextDirection.ltr);
      expect(whole.leaving(0), same(whole));

      final part = whole.leaving(320);
      expect(part.metrics.window, const Size(1120, 810));
      expect(part.screen, whole.metrics.window);
      expect((part.beside, part.from), (320, 0));

      final mirrored = look(TextDirection.rtl).leaving(320);
      expect(mirrored.metrics.window, const Size(1120, 810));
      expect(mirrored.from, 480);
    });

    test('the mouse is told where it is in that part', () {
      const at = Offset(700, 100);
      const part = Offset(220, 100);
      const half = .5;
      for (final (event, moved) in <(OsdPointerEvent, Matcher)>[
        (const OsdMove('a', at, half), isA<OsdMove>()),
        (const OsdPress('a', at, half, OsdButton.left), isA<OsdPress>()),
        (const OsdDrag('a', at, half, OsdButton.left), isA<OsdDrag>()),
        (const OsdRelease('a', at, half, OsdButton.left), isA<OsdRelease>()),
        (
          const OsdPressCancel('a', at, half, OsdButton.left),
          isA<OsdPressCancel>(),
        ),
        (const OsdClick('a', at, half), isA<OsdClick>()),
        (const OsdDoubleClick('a', at, half), isA<OsdDoubleClick>()),
        (
          const OsdWheel('a', at, half, 'WHEEL_UP'),
          isA<OsdWheel>().having((turn) => turn.name, 'name', 'WHEEL_UP'),
        ),
      ]) {
        final there = inFilmsRoom(event, 480) as OsdPointerEvent;
        expect(there, moved);
        expect((there.id, there.at, there.fraction), ('a', part, half));
        expect(inFilmsRoom(event, 0), same(event));
      }
    });
  });
}
