// What passes by itself over the film: the app's own toast, flat, clear of the
// bars, in nobody's way and read out.
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nightfall/nightfall.dart' show NfToast, NfToastController;
import 'package:skystream/features/player/application/player_ui_controller.dart'
    show ChromeMode;
import 'package:skystream/features/player/presentation/screen/player_toasts.dart';
import 'package:skystream/features/player/presentation/view_models/next_card.dart';
import 'package:skystream/features/player/presentation/view_models/player_metrics.dart';
import 'package:skystream/features/player/presentation/view_models/player_places.dart';
import 'package:skystream/features/player/presentation/view_models/player_panel_metrics.dart';
import 'package:skystream/features/player/presentation/view_models/startup_places.dart';

const _windows = {
  DeviceClass.phone: Size(844, 390),
  DeviceClass.tablet: Size(1180, 820),
  DeviceClass.desktop: Size(1440, 810),
  DeviceClass.tv: Size(960, 540),
};

void main() {
  late NfToastController toasts;
  late ValueNotifier<ChromeMode> mode;
  late ValueNotifier<bool> unlockUp;
  late ValueNotifier<bool> panelUp;
  late ValueNotifier<Rect?> cornerAt;
  late int touched;

  setUp(() {
    toasts = NfToastController();
    mode = ValueNotifier(ChromeMode.hidden);
    unlockUp = ValueNotifier(false);
    panelUp = ValueNotifier(false);
    cornerAt = ValueNotifier(null);
    touched = 0;
  });
  tearDown(() {
    toasts.dispose();
    mode.dispose();
    unlockUp.dispose();
    panelUp.dispose();
    cornerAt.dispose();
  });

  Future<void> show(
    WidgetTester tester,
    DeviceClass device, {
    Size? window,
    double textScale = 1,
    String says = 'Back to the source before',
    TextDirection direction = TextDirection.ltr,
    bool starting = false,
  }) async {
    tester.view
      ..physicalSize = window ?? _windows[device]!
      ..devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) =>
            Directionality(textDirection: direction, child: child!),
        home: Stack(
          fit: StackFit.expand,
          children: [
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => touched++,
            ),
            PlayerToasts(
              device: device,
              toasts: toasts,
              starting: starting,
              mode: mode,
              unlockUp: unlockUp,
              panelUp: panelUp,
              cornerAt: cornerAt,
            ),
          ],
        ),
      ),
    );
    toasts.show(NfToast(says));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
  }

  final card = find.byKey(const ValueKey('nf.toast'));

  testWidgets('a window too small for the bars has no room for it', (
    tester,
  ) async {
    await show(tester, DeviceClass.desktop, window: const Size(260, 180));
    expect(card, findsNothing);
    expect(tester.takeException(), isNull);
  });

  for (final device in _windows.keys) {
    testWidgets('it stands above the bars, and lower without them: '
        '${device.name}', (tester) async {
      await show(tester, device);
      final window = _windows[device]!;
      final alone = tester.getRect(card);
      expect(alone.bottom, lessThanOrEqualTo(window.height));

      mode.value = ChromeMode.full;
      await tester.pumpAndSettle(const Duration(milliseconds: 100));
      final above = tester.getRect(card);
      expect(
        above.bottom,
        lessThan(
          window.height -
              playerBarsHeight(
                window,
                device: device,
                platform: TargetPlatform.android,
              ),
        ),
      );
      expect(above.bottom, lessThan(alone.bottom));
    });
  }

  for (final (device, window) in const [
    (DeviceClass.phone, Size(568, 320)),
    (DeviceClass.phone, Size(640, 360)),
    (DeviceClass.phone, Size(844, 390)),
    (DeviceClass.phone, Size(932, 430)),
    (DeviceClass.phone, Size(390, 844)),
    (DeviceClass.phone, Size(320, 568)),
    (DeviceClass.tablet, Size(960, 420)),
    (DeviceClass.tablet, Size(1180, 820)),
  ]) {
    testWidgets('it leaves Play and the two steps free: ${device.name}, '
        '${window.width} x ${window.height}', (tester) async {
      final metrics = PlayerMetrics(device: device, window: window);
      for (final (textScale, says) in const [
        (1.0, 'Back to the source before'),
        (1.0, 'That source would not play. Back to the one before it again.'),
        (2.0, 'That source would not play. Back to the one before it again.'),
      ]) {
        mode.value = ChromeMode.full;
        await show(
          tester,
          device,
          window: window,
          textScale: textScale,
          says: says,
        );
        final box = tester.getRect(card);
        expect(
          metrics.clearsDiscs(box.deflate(0.01)),
          isTrue,
          reason: '$textScale: $box over ${metrics.discs}',
        );
        expect((Offset.zero & window).intersect(box), box);

        // In large letters all of it is read where the window has the room. Over
        // Play a small phone has none for seven lines.
        if (textScale > 1 && window.height > 600) {
          expect(
            tester
                .renderObject<RenderParagraph>(find.text(says))
                .didExceedMaxLines,
            isFalse,
          );
        }

        // The seek bar alone has no discs.
        mode.value = ChromeMode.seekBar;
        await tester.pumpAndSettle(const Duration(milliseconds: 100));
        expect(tester.getRect(card).bottom, lessThan(metrics.seekTarget.top));
        expect(tester.getRect(card).bottom, greaterThanOrEqualTo(box.bottom));

        toasts.dismissCurrent();
        await tester.pumpAndSettle(const Duration(milliseconds: 100));
        await tester.pumpWidget(const SizedBox());
      }
    });
  }

  // The card in its corner, as large as it is with a short title.
  for (final (device, window, size) in const [
    (DeviceClass.phone, Size(844, 390), Size(236, 113)),
    (DeviceClass.phone, Size(640, 360), Size(150, 160)),
    (DeviceClass.phone, Size(390, 844), Size(350, 148)),
    (DeviceClass.tablet, Size(1180, 820), Size(372, 157)),
    (DeviceClass.tablet, Size(800, 1280), Size(372, 157)),
    (DeviceClass.desktop, Size(1440, 810), Size(372, 157)),
    (DeviceClass.desktop, Size(480, 400), Size(372, 157)),
    (DeviceClass.tv, Size(960, 540), Size(340, 144)),
  ]) {
    testWidgets('it lies on neither the card of the next episode nor a disc: '
        '${device.name}, ${window.width} x ${window.height}', (tester) async {
      final metrics = PlayerMetrics(device: device, window: window);
      for (final bars in const [ChromeMode.hidden, ChromeMode.full]) {
        final place = NextCardForm.placeOf(
          size,
          metrics,
          bottom: metrics.askBottom(bars: bars == ChromeMode.full),
          direction: TextDirection.ltr,
        );
        mode.value = bars;
        cornerAt.value = place;
        await show(tester, device, window: window);
        await tester.pumpAndSettle(const Duration(milliseconds: 100));
        final box = tester.getRect(card);
        expect(box.overlaps(place), isFalse, reason: '$bars: $box, $place');
        expect((Offset.zero & window).intersect(box), box);
        if (bars == ChromeMode.full) {
          expect(
            metrics.clearsDiscs(box.deflate(0.01)),
            isTrue,
            reason: '$box',
          );
        }
        cornerAt.value = null;
        toasts.dismissCurrent();
        await tester.pumpAndSettle(const Duration(milliseconds: 100));
        await tester.pumpWidget(const SizedBox());
      }
    });
  }

  // As wide as "Next episode" is, over the seek bar or in the corner.
  for (final (device, window) in const [
    (DeviceClass.phone, Size(844, 390)),
    (DeviceClass.phone, Size(390, 844)),
    (DeviceClass.phone, Size(320, 568)),
    (DeviceClass.tablet, Size(800, 1280)),
    (DeviceClass.desktop, Size(480, 400)),
    (DeviceClass.tv, Size(960, 540)),
  ]) {
    testWidgets('it lies not on the chip that skips either: ${device.name}, '
        '${window.width} x ${window.height}', (tester) async {
      final metrics = PlayerMetrics(device: device, window: window);
      for (final bars in const [ChromeMode.hidden, ChromeMode.full]) {
        mode.value = bars;
        cornerAt.value = metrics.chipPlace(
          Size(150, metrics.chip),
          direction: TextDirection.ltr,
          bars: bars == ChromeMode.full,
          discsUp: bars == ChromeMode.full,
        );
        await show(
          tester,
          device,
          window: window,
          says: 'That source would not play. Back to the one before it again.',
        );
        await tester.pumpAndSettle(const Duration(milliseconds: 100));
        final box = tester.getRect(card);
        final chip = cornerAt.value!;
        expect(box.overlaps(chip), isFalse, reason: '$bars: $box, $chip');
        expect((Offset.zero & window).intersect(box), box);
        cornerAt.value = null;
        toasts.dismissCurrent();
        await tester.pumpAndSettle(const Duration(milliseconds: 100));
        await tester.pumpWidget(const SizedBox());
      }
    });
  }

  testWidgets('it stays low under a chip that has gone up out of the way of '
      'the lines', (tester) async {
    await show(tester, DeviceClass.phone, window: const Size(390, 844));
    final alone = tester.getRect(card);
    cornerAt.value = const Rect.fromLTWH(200, 500, 150, 36);
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    expect(tester.getRect(card), alone);
  });

  for (final (device, window) in [
    for (final MapEntry(:key, :value) in _windows.entries) (key, value),
    (DeviceClass.phone, const Size(390, 844)),
  ]) {
    testWidgets(
      'before the first picture it stands beside the links, or on their '
      'foot where the buttons have the room: ${device.name}, '
      '${window.width} x ${window.height}',
      (tester) async {
        await show(tester, device, window: window, starting: true);
        final places = StartupPlaces.of(
          PlayerMetrics(device: device, window: window),
          rtl: false,
          listed: true,
        );
        final box = tester.getRect(card);
        final list = places.list!;
        final onList = places.fromBelow || window.height < 480;
        expect(list.expandToInclude(box) == list, onList);
        expect(box.overlaps(list), onList);
        expect((Offset.zero & window).intersect(box), box);
        // The middle of the window is for what goes on.
        expect(box.top, greaterThan(window.height / 2));
      },
    );
  }

  for (final starting in [false, true]) {
    testWidgets('it leaves the chip that unlocks free, '
        '${starting ? 'before the picture' : 'over it'}', (tester) async {
      unlockUp.value = true;
      await show(tester, DeviceClass.phone, starting: starting);
      final window = _windows[DeviceClass.phone]!;
      final metrics = PlayerMetrics(device: DeviceClass.phone, window: window);
      expect(
        tester.getRect(card).bottom,
        lessThan(window.height - metrics.unlockBottom - metrics.chip),
      );
    });
  }

  for (final (device, window) in [
    for (final MapEntry(:key, :value) in _windows.entries) (key, value),
    (DeviceClass.phone, const Size(390, 844)),
    (DeviceClass.desktop, const Size(560, 700)),
  ]) {
    for (final direction in TextDirection.values) {
      testWidgets('it stands clear of the open options panel: ${device.name}, '
          '${window.width} x ${window.height}, ${direction.name}', (
        tester,
      ) async {
        mode.value = ChromeMode.full;
        await show(
          tester,
          device,
          window: window,
          says: 'This video is too heavy for this device. Lighter: Options',
          direction: direction,
        );
        final alone = tester.getRect(card);

        panelUp.value = true;
        await tester.pumpAndSettle(const Duration(milliseconds: 100));
        final panel = PanelMetrics(
          device: device,
          window: window,
          rtl: direction == TextDirection.rtl,
        );
        final covered = panel.fromBelow
            ? Rect.fromLTRB(
                0,
                window.height - panel.size.height,
                window.width,
                window.height,
              )
            : panel.rtl
            ? Offset.zero & panel.size
            : Offset(window.width - panel.size.width, 0) & panel.size;
        final beside = tester.getRect(card);
        expect(beside.overlaps(covered), isFalse, reason: '$beside, $covered');
        expect((Offset.zero & window).intersect(beside), beside);

        // The same toast goes back to its place.
        panelUp.value = false;
        await tester.pumpAndSettle(const Duration(milliseconds: 100));
        expect(tester.getRect(card), alone);
      });
    }
  }

  testWidgets('it casts no blurred shadow over the picture', (tester) async {
    await show(tester, DeviceClass.phone);
    final boxes = tester.widgetList<DecoratedBox>(
      find.descendant(of: card, matching: find.byType(DecoratedBox)),
    );
    for (final box in [
      ...boxes,
      if (tester.widget(card) case final DecoratedBox box) box,
    ]) {
      final decoration = box.decoration;
      if (decoration is BoxDecoration) expect(decoration.boxShadow, isNull);
    }
  });

  testWidgets('it takes no touch but on itself, and goes', (tester) async {
    await show(tester, DeviceClass.phone);
    await tester.tapAt(const Offset(40, 40));
    expect(touched, 1);
    await tester.pump(const Duration(seconds: 3));
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump();
    expect(card, findsNothing);
  });

  testWidgets(
    'beside the panel, which has the screen reader, it is announced',
    (tester) async {
      await show(tester, DeviceClass.phone, says: 'Without the panel');
      expect(tester.takeAnnouncements(), isEmpty, reason: 'its card says it');

      // One that is up as the panel opens has been read.
      panelUp.value = true;
      await tester.pump();
      expect(tester.takeAnnouncements(), isEmpty);
      toasts.dismissCurrent();
      await tester.pumpAndSettle(const Duration(milliseconds: 100));

      toasts.show(const NfToast("Couldn't save this", title: 'Settings'));
      await tester.pumpAndSettle(const Duration(milliseconds: 100));
      expect(
        [for (final said in tester.takeAnnouncements()) said.message],
        ["Settings, Couldn't save this"],
      );
    },
  );

  testWidgets('a screen reader reads it out', (tester) async {
    final semantics = tester.ensureSemantics();
    await show(tester, DeviceClass.phone);
    final node = tester.getSemantics(
      find.bySemanticsLabel('Back to the source before'),
    );
    expect(node.flagsCollection.isLiveRegion, isTrue);
    semantics.dispose();
  });
}
