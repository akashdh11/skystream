import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart';

class _Probe extends StatelessWidget {
  const _Probe();
  static int builds = 0;
  static late FormFactor seen;
  @override
  Widget build(BuildContext context) {
    builds++;
    seen = FormFactor.of(context);
    return const SizedBox();
  }
}

Widget _app(
  Size size, {
  bool tv = false,
  bool desktop = false,
  EdgeInsets insets = EdgeInsets.zero,
}) => MediaQuery(
  data: MediaQueryData(size: size, viewInsets: insets),
  child: FormFactorScope(isTv: tv, isDesktopOs: desktop, child: const _Probe()),
);

void main() {
  setUp(() => _Probe.builds = 0);
  testWidgets('recomputes on every size change', (tester) async {
    await tester.pumpWidget(_app(const Size(1440, 900), desktop: true));
    expect(_Probe.seen.navChrome, NavChrome.labelledTopPill);
    await tester.pumpWidget(_app(const Size(500, 700), desktop: true));
    expect(_Probe.seen.navChrome, NavChrome.bottomPill);
  });
  testWidgets('a window without a size keeps the layout it had', (
    tester,
  ) async {
    // What Windows says of a window that is minimised.
    await tester.pumpWidget(_app(const Size(1440, 900), desktop: true));
    final before = _Probe.seen;
    await tester.pumpWidget(_app(Size.zero, desktop: true));
    expect(_Probe.seen, before);
    await tester.pumpWidget(_app(const Size(1440, 900), desktop: true));
    expect(_Probe.builds, 1);
    // One that comes back narrower gets the layout of that.
    await tester.pumpWidget(_app(Size.zero, desktop: true));
    await tester.pumpWidget(_app(const Size(500, 700), desktop: true));
    expect(_Probe.seen.navChrome, NavChrome.bottomPill);
  });
  testWidgets(
    'a television learnt after the first frame switches to the rail',
    (tester) async {
      await tester.pumpWidget(_app(const Size(960, 540)));
      expect(_Probe.seen.isTv, isFalse);
      await tester.pumpWidget(_app(const Size(960, 540), tv: true));
      expect(_Probe.seen.navChrome, NavChrome.tvRail);
    },
  );
  testWidgets(
    'the keyboard opening rebuilds nothing that reads the form factor',
    (tester) async {
      await tester.pumpWidget(_app(const Size(390, 844)));
      await tester.pumpWidget(
        _app(const Size(390, 844), insets: const EdgeInsets.only(bottom: 300)),
      );
      expect(_Probe.builds, 1);
    },
  );
  testWidgets('a mouse plugged into a tablet gives it a pointer', (
    tester,
  ) async {
    await tester.pumpWidget(_app(const Size(1194, 834)));
    expect(_Probe.seen.hasPointer, isFalse);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    addTearDown(mouse.removePointer);
    await mouse.addPointer(location: const Offset(5, 5));
    await tester.pump();
    expect(_Probe.seen.hasPointer, isTrue);
  });

  // The tests below pin behaviour the brief states in prose and the four above
  // leave open.

  testWidgets(
    'FormFactor.of and maybeOf answer with the value the scope resolved',
    (tester) async {
      await tester.pumpWidget(_app(const Size(960, 540), tv: true));
      final context = tester.element(find.byType(_Probe));
      final expected = FormFactor.resolve(
        isTv: true,
        isDesktopOs: false,
        windowSize: const Size(960, 540),
        hasPointer: false,
      );
      expect(FormFactor.maybeOf(context), expected);
      expect(FormFactor.of(context), expected);
    },
  );

  testWidgets(
    'FormFactor.peek answers as of does, and does not build its context again',
    (tester) async {
      var builds = 0;
      late BuildContext asked;
      final probe = Builder(
        builder: (context) {
          builds++;
          asked = context;
          FormFactor.peek(context);
          return const SizedBox();
        },
      );
      Widget window(Size size, {required bool scope, bool tv = false}) =>
          MediaQuery(
            data: MediaQueryData(size: size),
            child: scope
                ? FormFactorScope(isTv: tv, isDesktopOs: false, child: probe)
                : probe,
          );

      await tester.pumpWidget(window(const Size(390, 844), scope: true));
      expect(FormFactor.peek(asked).device, DeviceClass.phone);
      await tester.pumpWidget(
        window(const Size(960, 540), scope: true, tv: true),
      );
      expect(builds, 1);
      expect(FormFactor.peek(asked).device, DeviceClass.tv);
      expect(FormFactor.peek(asked), FormFactor.of(asked));

      // With no scope above it, from the window alone.
      builds = 0;
      await tester.pumpWidget(window(const Size(390, 844), scope: false));
      expect(FormFactor.peek(asked).device, DeviceClass.phone);
      await tester.pumpWidget(window(const Size(834, 1194), scope: false));
      expect(builds, 1);
      expect(FormFactor.peek(asked).device, DeviceClass.tablet);
      expect(FormFactor.peek(asked), FormFactor.of(asked));
    },
  );

  testWidgets('the device class follows isTv, isDesktopOs and the window', (
    tester,
  ) async {
    final cases = [
      (const Size(390, 844), false, false, DeviceClass.phone),
      (const Size(834, 1194), false, false, DeviceClass.tablet),
      (const Size(500, 700), false, true, DeviceClass.desktop),
      (const Size(960, 540), true, false, DeviceClass.tv),
    ];
    for (final (size, tv, desktop, device) in cases) {
      await tester.pumpWidget(_app(size, tv: tv, desktop: desktop));
      expect(
        _Probe.seen.device,
        device,
        reason: '$size tv: $tv desktop: $desktop',
      );
    }
  });

  testWidgets(
    'a desktop OS has a pointer before any mouse arrives, a television does not',
    (tester) async {
      await tester.pumpWidget(_app(const Size(1440, 900), desktop: true));
      expect(_Probe.seen.hasPointer, isTrue);
      await tester.pumpWidget(_app(const Size(960, 540), tv: true));
      expect(_Probe.seen.hasPointer, isFalse);
    },
  );

  testWidgets(
    'the safe area is the view padding, and a new view padding recomputes',
    (tester) async {
      Widget app(EdgeInsets viewPadding) => MediaQuery(
        data: MediaQueryData(
          size: const Size(390, 844),
          viewPadding: viewPadding,
          // With the keyboard up the padding loses its bottom inset; the view
          // padding does not.
          padding: viewPadding - const EdgeInsets.only(bottom: 34),
          viewInsets: const EdgeInsets.only(bottom: 300),
        ),
        child: const FormFactorScope(
          isTv: false,
          isDesktopOs: false,
          child: _Probe(),
        ),
      );
      await tester.pumpWidget(app(const EdgeInsets.only(top: 24, bottom: 34)));
      expect(_Probe.seen.safeArea, const EdgeInsets.only(top: 24, bottom: 34));
      await tester.pumpWidget(app(const EdgeInsets.only(top: 48, bottom: 34)));
      expect(_Probe.seen.safeArea, const EdgeInsets.only(top: 48, bottom: 34));
      expect(_Probe.builds, 2);
    },
  );

  testWidgets(
    'a mouse connected before the scope mounts counts from its first frame',
    (tester) async {
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      addTearDown(mouse.removePointer);
      await mouse.addPointer(location: const Offset(5, 5));
      await tester.pumpWidget(_app(const Size(1194, 834)));
      expect(_Probe.seen.hasPointer, isTrue);
    },
  );

  testWidgets('unplugging the mouse takes the pointer away again', (
    tester,
  ) async {
    await tester.pumpWidget(_app(const Size(1194, 834)));
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: const Offset(5, 5));
    await tester.pump();
    expect(_Probe.seen.hasPointer, isTrue);
    await mouse.removePointer();
    await tester.pump();
    expect(_Probe.seen.hasPointer, isFalse);
  });

  testWidgets('a mouse unplugged from a desktop leaves its pointer', (
    tester,
  ) async {
    await tester.pumpWidget(_app(const Size(1440, 900), desktop: true));
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: const Offset(5, 5));
    await tester.pump();
    await mouse.removePointer();
    await tester.pump();
    expect(_Probe.seen.hasPointer, isTrue);
  });

  testWidgets('a scope that leaves the tree stops listening to the mouse', (
    tester,
  ) async {
    await tester.pumpWidget(_app(const Size(1194, 834)));
    await tester.pumpWidget(const SizedBox());
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    addTearDown(mouse.removePointer);
    // A scope that still listened would call setState after dispose, and the
    // test would fail on the error the mouse tracker reports.
    await mouse.addPointer(location: const Offset(5, 5));
    await tester.pump();
  });
}
