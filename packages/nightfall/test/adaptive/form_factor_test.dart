import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart';

FormFactor _r(Size s, {bool tv = false, bool desktop = false}) =>
    FormFactor.resolve(
      isTv: tv,
      isDesktopOs: desktop,
      windowSize: s,
      hasPointer: desktop,
    );

void main() {
  test(
    'each layout resolves its device, window class, chrome and Settings panes',
    () {
      // The table is data, one layout to a line. `dart format` would break
      // every row into seven.
      // dart format off
      final cases = <(FormFactor, DeviceClass, WindowClass, NavChrome, bool)>[
        (_r(const Size(390, 844)), DeviceClass.phone, WindowClass.compact, NavChrome.bottomPill, false),
        (_r(const Size(844, 390)), DeviceClass.phone, WindowClass.expanded, NavChrome.landscapeTopPill, false),
        (_r(const Size(834, 1194)), DeviceClass.tablet, WindowClass.medium, NavChrome.iconTopPill, false),
        (_r(const Size(1194, 834)), DeviceClass.tablet, WindowClass.expanded, NavChrome.iconTopPill, true),
        (_r(const Size(1440, 900), desktop: true), DeviceClass.desktop, WindowClass.large, NavChrome.labelledTopPill, true),
        (_r(const Size(500, 700), desktop: true), DeviceClass.desktop, WindowClass.compact, NavChrome.bottomPill, false),
        (_r(const Size(1000, 450), desktop: true), DeviceClass.desktop, WindowClass.expanded, NavChrome.landscapeTopPill, true),
        (_r(const Size(960, 540), tv: true), DeviceClass.tv, WindowClass.expanded, NavChrome.tvRail, true),
        // A box whose density could not be normalised is still a TV.
        (_r(const Size(1920, 1080), tv: true), DeviceClass.tv, WindowClass.large, NavChrome.tvRail, true),
      ];
      // dart format on
      for (final (ff, device, window, chrome, twoPane) in cases) {
        final why = '${ff.windowSize}';
        expect(ff.device, device, reason: why);
        expect(ff.window, window, reason: why);
        expect(ff.navChrome, chrome, reason: why);
        expect(ff.twoPaneSettings, twoPane, reason: why);
        expect(ff.isTv, device == DeviceClass.tv, reason: why);
      }
    },
  );

  test('window classes break at 600, 840 and 1200 dp', () {
    expect(
      <double>[599.9, 600, 839.9, 840, 1199.9, 1200].map(WindowClass.forWidth),
      [
        WindowClass.compact,
        WindowClass.medium,
        WindowClass.medium,
        WindowClass.expanded,
        WindowClass.expanded,
        WindowClass.large,
      ],
    );
  });

  test(
    'the device follows the current window and the orientation its shape',
    () {
      expect(
        _r(const Size(500, 834)).device,
        DeviceClass.phone,
      ); // a tablet in split screen
      expect(_r(const Size(844, 390)).orientation, Orientation.landscape);
      expect(_r(const Size(390, 844)).orientation, Orientation.portrait);
    },
  );

  test('overlay kinds per device and intent (Appendix A §5)', () {
    final tablet = _r(const Size(1194, 834)),
        tv = _r(const Size(960, 540), tv: true);
    expect(
      OverlayIntent.values.map(_r(const Size(390, 844)).overlayFor),
      everyElement(OverlayKind.bottomSheet),
    );
    expect(
      OverlayIntent.values.map(
        _r(const Size(500, 700), desktop: true).overlayFor,
      ),
      everyElement(OverlayKind.bottomSheet),
    );
    expect(
      {for (final i in OverlayIntent.values) i: tablet.overlayFor(i)},
      {
        OverlayIntent.form: OverlayKind.dialog560,
        OverlayIntent.picker: OverlayKind.dialog560,
        OverlayIntent.detail: OverlayKind.sideSheet400,
        OverlayIntent.menu: OverlayKind.popover,
        OverlayIntent.browseSurface: OverlayKind.dialog560,
      },
    );
    expect(
      {for (final i in OverlayIntent.values) i: tv.overlayFor(i)},
      {
        for (final i in OverlayIntent.values)
          i: i == OverlayIntent.browseSurface
              ? OverlayKind.fullScreen
              : OverlayKind.tvPanel720,
      },
    );
  });

  test('value equality', () {
    expect(_r(const Size(390, 844)), _r(const Size(390, 844)));
    expect(
      _r(const Size(390, 844)).hashCode,
      _r(const Size(390, 844)).hashCode,
    );
    expect(
      _r(const Size(1440, 900), desktop: true) == _r(const Size(1440, 900)),
      isFalse,
    );
  });

  testWidgets(
    'without a scope, FormFactor.of reads the window and is never a TV',
    (tester) async {
      late FormFactor ff;
      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(size: Size(960, 540)),
          child: Builder(
            builder: (c) {
              ff = FormFactor.of(c);
              return const SizedBox();
            },
          ),
        ),
      );
      expect(ff.isTv, isFalse);
      expect(ff.windowSize, const Size(960, 540));
      expect(FormFactor.maybeOf(tester.element(find.byType(SizedBox))), isNull);
    },
  );

  // The tests below pin behaviour the brief states in prose and the six above
  // leave open.

  test('the 600 dp and 480 dp lines are exclusive', () {
    expect(_r(const Size(599.9, 900)).device, DeviceClass.phone);
    expect(_r(const Size(600, 900)).device, DeviceClass.tablet);
    expect(_r(const Size(900, 479.9)).navChrome, NavChrome.landscapeTopPill);
    expect(_r(const Size(900, 480)).navChrome, NavChrome.iconTopPill);
    // A browse surface follows the same 600 dp line on the shortest side.
    expect(
      _r(const Size(900, 599.9)).overlayFor(OverlayIntent.browseSurface),
      OverlayKind.bottomSheet,
    );
    expect(
      _r(const Size(900, 600)).overlayFor(OverlayIntent.browseSurface),
      OverlayKind.dialog560,
    );
  });

  test('the device outranks the OS and the window: a TV and a sideways phone keep their own', () {
    // A TV is a TV even on a desktop OS.
    expect(
      _r(const Size(960, 540), tv: true, desktop: true).device,
      DeviceClass.tv,
    );
    // 800 x 450 dp is medium wide and under 480 dp tall. A phone has the
    // landscape pill and one Settings pane there; a TV has its rail and two.
    const window = Size(800, 450);
    expect(_r(window).navChrome, NavChrome.landscapeTopPill);
    expect(_r(window).twoPaneSettings, isFalse);
    expect(_r(window, tv: true).navChrome, NavChrome.tvRail);
    expect(_r(window, tv: true).twoPaneSettings, isTrue);
    // A phone turned sideways has an expanded window and still opens sheets.
    final sideways = _r(const Size(844, 390));
    expect(sideways.window, WindowClass.expanded);
    expect(
      OverlayIntent.values.map(sideways.overlayFor),
      everyElement(OverlayKind.bottomSheet),
    );
  });

  test('equality and hashCode cover every field', () {
    final base = _with();
    expect(_with(), base);
    expect(_with().hashCode, base.hashCode);
    final changed = <String, FormFactor>{
      'device': _with(device: DeviceClass.desktop),
      'window': _with(window: WindowClass.large),
      'windowSize': _with(windowSize: const Size(834, 1195)),
      'orientation': _with(orientation: Orientation.landscape),
      'hasPointer': _with(hasPointer: true),
      'safeArea': _with(safeArea: const EdgeInsets.only(top: 24)),
    };
    for (final MapEntry(:key, :value) in changed.entries) {
      expect(
        value,
        isNot(base),
        reason: 'a different $key is a different value',
      );
    }
  });

  testWidgets(
    'without a scope, FormFactor.of reads the safe area from the view padding',
    (tester) async {
      // With the keyboard up the padding loses its bottom inset; the view padding
      // does not, so the safe area must come from the view padding.
      const viewPadding = EdgeInsets.only(top: 24, bottom: 34);
      final ff = await _ofUnder(
        tester,
        const MediaQueryData(
          size: Size(390, 844),
          viewPadding: viewPadding,
          padding: EdgeInsets.only(top: 24),
        ),
      );
      expect(ff.safeArea, viewPadding);
    },
  );

  testWidgets(
    'without a scope, FormFactor.of makes only macOS, Windows and Linux a desktop with a pointer',
    (tester) async {
      const desktopOses = {
        TargetPlatform.macOS,
        TargetPlatform.windows,
        TargetPlatform.linux,
      };
      final desktop = desktopOses.contains(defaultTargetPlatform);
      final ff = await _ofUnder(
        tester,
        const MediaQueryData(size: Size(1194, 834)),
      );
      expect(ff.device, desktop ? DeviceClass.desktop : DeviceClass.tablet);
      expect(ff.hasPointer, desktop);
    },
    variant: TargetPlatformVariant.all(),
  );
}

/// A tablet form factor with the given fields changed.
FormFactor _with({
  DeviceClass device = DeviceClass.tablet,
  WindowClass window = WindowClass.medium,
  Size windowSize = const Size(834, 1194),
  Orientation orientation = Orientation.portrait,
  bool hasPointer = false,
  EdgeInsets safeArea = EdgeInsets.zero,
}) => FormFactor(
  device: device,
  window: window,
  windowSize: windowSize,
  orientation: orientation,
  hasPointer: hasPointer,
  safeArea: safeArea,
);

/// Pumps [data] as the ambient media and returns what [FormFactor.of] reads
/// under it.
Future<FormFactor> _ofUnder(WidgetTester tester, MediaQueryData data) async {
  late FormFactor ff;
  await tester.pumpWidget(
    MediaQuery(
      data: data,
      child: Builder(
        builder: (c) {
          ff = FormFactor.of(c);
          return const SizedBox();
        },
      ),
    ),
  );
  return ff;
}
