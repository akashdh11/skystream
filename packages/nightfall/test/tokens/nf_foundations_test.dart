import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart';

import '../support/contrast.dart';

/// How Android 14 scales text at one of its settings: small text by all of it,
/// the largest not at all.
class _Android14 extends TextScaler {
  const _Android14.at130()
    : textScaleFactor = 1.3,
      _dp = const {
        8: 10.4, 10: 13, 12: 15.6, 14: 18.8, 18: 21.6, 20: 23.6, 24: 26.4, //
        30: 30, 100: 100,
      };
  const _Android14.at150()
    : textScaleFactor = 1.5,
      _dp = const {
        8: 12, 10: 15, 12: 18, 14: 22, 18: 24, 20: 26, 24: 28, 30: 30, //
        100: 100,
      };
  const _Android14.at200()
    : textScaleFactor = 2,
      _dp = const {
        8: 16, 10: 20, 12: 24, 14: 26, 18: 30, 20: 34, 24: 36, 30: 38, //
        100: 100,
      };

  final Map<int, double> _dp;

  @override
  double scale(double fontSize) {
    final above = _dp.keys.firstWhere((sp) => sp >= fontSize);
    final below = _dp.keys.lastWhere((sp) => sp <= fontSize);
    if (above == below) return _dp[above]!;
    final part = (fontSize - below) / (above - below);
    return _dp[below]! + part * (_dp[above]! - _dp[below]!);
  }

  @override
  final double textScaleFactor;
}

void main() {
  const c = NfColors();
  test("text is large from a setting of 150 % on, Android 14's too, which leaves 100 dp as they are", () {
    for (final device in DeviceClass.values) {
      final type = NfTokens.forDevice(device).typography;
      expect(
        [
          for (final factor in [1.0, 1.3, 1.35, 1.5, 2.0])
            type.isLarge(TextScaler.linear(factor)),
        ],
        [false, false, false, true, true],
        reason: device.name,
      );
    }
    expect(const _Android14.at200().scale(100), 100);
    for (final device in [DeviceClass.phone, DeviceClass.tablet]) {
      final type = NfTokens.forDevice(device).typography;
      expect(
        [
          for (final scaler in const [
            _Android14.at130(),
            _Android14.at150(),
            _Android14.at200(),
          ])
            type.isLarge(scaler),
        ],
        [false, true, true],
        reason: device.name,
      );
    }
  });
  test('colours carry the System-Foundations values', () {
    expect(
      [
        c.base,
        c.surface1,
        c.sheet,
        c.surface2,
        c.surface3,
        c.surface4,
        c.outline,
      ],
      const [
        Color(0xFF000000),
        Color(0xFF0D0D0D),
        Color(0xFF101010),
        Color(0xFF141414),
        Color(0xFF1A1A1A),
        Color(0xFF232323),
        Color(0xFF3D3D3D),
      ],
    );
    expect(
      [c.text1, c.text2, c.text3, c.tvCaption, c.accent],
      const [
        Color(0xFFF5F5F5),
        Color(0xFFABABAB),
        Color(0xFF808080),
        Color(0xFFCCCCCC),
        Color(0xFFE6E6E6),
      ],
    );
    expect(
      [c.success, c.skip, c.danger, c.dangerText, c.dangerOnWhite, c.liveText],
      const [
        Color(0xFF3DD68C),
        Color(0xFFFFC107),
        Color(0xFFFF5D5D),
        Color(0xFFFF8A8A),
        Color(0xFFB3261E),
        Color(0xFF1A0505),
      ],
    );
    expect(
      [c.onWhite1, c.onWhite2, c.onWhite3, c.whiteHover, c.whitePressed],
      const [
        Color(0xFF000000),
        Color(0xFF3D3D3D),
        Color(0xFF5C5C5C),
        Color(0xFFE1E1E1),
        Color(0xFFDDDDDD),
      ],
    );
    expect(
      [
        c.hairline,
        c.barTrack,
        c.barTrackArt,
        c.badgeLineArt,
        c.spinnerRing,
        c.trackSurface,
      ],
      const [
        Color(0x14FFFFFF),
        Color(0x29FFFFFF),
        Color(0xCC646464),
        Color(0x52FFFFFF),
        Color(0x1FFFFFFF),
        Color(0xFF232323),
      ],
    );
    expect(
      [c.accentSoft.a, c.accentTint.a, c.dangerTonal.a, c.successTint.a],
      [
        for (final a in [.16, .08, .14, .14]) closeTo(a, .005),
      ],
    );
    expect([tvPx(96), tvPx(224), tvPx(72)], [48, 112, 36]);
  });
  // Plan 6A, Task 6A-1 (§4): the two colours a settings row adds.
  test("a settings row's own two: the line between rows, white at 6 %, and a focused row's tile, black at 8 %", () {
    expect(
      [c.rowDivider, c.tileOnWhite],
      const [Color(0x0FFFFFFF), Color(0x14000000)],
    );
    // A glyph on that tile, on the white and on the white while OK is held.
    for (final white in [c.text1, c.whitePressed]) {
      final tile = Color.alphaBlend(c.tileOnWhite, white);
      for (final glyph in [c.onWhite1, c.dangerOnWhite]) {
        expect(
          contrastRatio(glyph, tile),
          greaterThanOrEqualTo(3),
          reason: '$glyph on $white',
        );
      }
    }
  });
  // Plan 6A, after the review of Task 6A-2.
  test('the thumb beside a long list can be seen on a sheet', () {
    expect(c.scrollThumb, const Color(0x57FFFFFF));
    expect(contrastRatio(c.scrollThumb, c.sheet), greaterThanOrEqualTo(3));
  });
  test('state layers and scrims (Kit-Focus tokens; side sheet from Kit-Extensions-4 EXT-SIDESHEET)', () {
    const s = NfStates();
    expect(
      [
        s.hover,
        s.focus,
        s.pressed,
        s.dragged,
        s.disabledContainer,
        s.disabledContent,
      ],
      [.08, .10, .10, .16, .12, .38],
    );
    expect(
      [
        s.scrimPhone,
        s.scrimLarge,
        s.scrimSideSheet,
        s.scrimTvAlert,
        s.scrimTvPanel,
      ],
      [.50, .45, .25, .60, .45],
    );
  });
  test('every text token clears WCAG AA where it may sit', () {
    final surfaces = [
      c.base,
      c.surface1,
      c.sheet,
      c.surface2,
      c.surface3,
      c.surface4,
    ];
    for (final fg in [
      c.text1,
      c.text2,
      c.dangerText,
      c.tvCaption,
      c.accent,
      c.success,
    ]) {
      for (final bg in surfaces) {
        expect(
          contrastRatio(fg, bg),
          greaterThanOrEqualTo(4.5),
          reason: '$fg on $bg',
        );
      }
    }
    for (final bg in NfColors.text3Surfaces) {
      expect(contrastRatio(c.text3, bg), greaterThanOrEqualTo(4.5));
    }
    for (final fg in [c.onWhite1, c.onWhite2, c.onWhite3, c.dangerOnWhite]) {
      expect(
        contrastRatio(fg, c.text1),
        greaterThanOrEqualTo(4.5),
      ); // TV focus fill
      expect(
        contrastRatio(fg, c.whitePressed),
        greaterThanOrEqualTo(4.5),
      ); // OK held
    }
    expect(contrastRatio(c.liveText, c.danger), greaterThanOrEqualTo(4.5));
  });
  // Plan 7C, 7C-R8: WCAG 1.4.11 asks 3:1 of what shows where a field is.
  test("a text field's edge, #666666, holds 3:1 on every surface up to surface-3, where the chips' outline has under 2:1", () {
    expect(c.fieldOutline, const Color(0xFF666666));
    for (final bg in [c.base, c.surface1, c.sheet, c.surface2, c.surface3]) {
      expect(contrastRatio(c.fieldOutline, bg), greaterThanOrEqualTo(3));
      expect(contrastRatio(c.outline, bg), lessThan(2));
    }
  });
  test('text-3 never sits on surface-3 or surface-4', () {
    expect(NfColors.text3Surfaces, [c.base, c.surface1, c.sheet, c.surface2]);
    expect(contrastRatio(c.text3, c.surface3), closeTo(4.41, .01));
    expect(contrastRatio(c.text3, c.surface4), closeTo(3.98, .01));
  });
  test(
    'motion: the contract durations, three movement curves, nothing overshoots',
    () {
      const m = NfMotion();
      expect(
        [
          m.standard,
          m.enter,
          m.pageFade,
          m.exit,
          m.stateLayer,
          m.focusRing,
          m.tvScale,
          m.imageFade,
          m.sectionFade,
          m.pressedLayer,
          m.okHeld,
          m.artHover,
          m.railHint,
          m.toastEnter,
          m.toastLinger,
          m.spinnerTurn,
        ].map((d) => d.inMilliseconds),
        [
          240,
          400,
          200,
          120,
          50,
          150,
          150,
          120,
          150,
          200,
          100,
          200,
          150,
          400,
          1500,
          800,
        ],
      );
      // Cubic has no ==: a failure here prints two Cubics that look the same,
      // and the difference is that one is not the canonical constant. The
      // curves are the const instances, so they compare identical.
      expect(
        [m.standardCurve, m.enterCurve, m.exitCurve],
        const [Cubic(0.2, 0, 0, 1), Cubic(0, 0, 0, 1), Cubic(0.3, 0, 1, 1)],
      );
      expect(
        [m.standard, m.standardCurve],
        [kFocusRevealDuration, kFocusRevealCurve],
      ); // one value with 1D's reveal (contract §3.4)
      for (final curve in [
        m.standardCurve,
        m.enterCurve,
        m.exitCurve,
        m.artHoverCurve,
      ]) {
        for (var i = 0; i <= 100; i++) {
          expect(curve.transform(i / 100), inInclusiveRange(0.0, 1.0));
        }
      }
    },
  );

  // Beyond the brief's tests above: what its step 3 asks for and they do not
  // reach (the tints, copyWith, lerp, Reduce Motion, the contrast helper).
  int rgb(Color color) => color.toARGB32() & 0x00FFFFFF;
  test('the tints keep their colour and change only the alpha', () {
    const blue = Color(0xFF3366FF);
    const custom = NfColors(accent: blue);
    expect(
      [custom.accentSoft.toARGB32(), custom.accentTint.toARGB32()],
      [0x293366FF, 0x143366FF],
    );
    expect(
      [rgb(c.accentSoft), rgb(c.accentTint)],
      [rgb(c.accent), rgb(c.accent)],
    );
    expect(
      [rgb(c.successTint), rgb(c.dangerTonal)],
      [rgb(c.success), rgb(c.danger)],
    );
    // 14 % of 255 is 36, 0x24.
    expect(
      [c.successTint.toARGB32() >> 24, c.dangerTonal.toARGB32() >> 24],
      [0x24, 0x24],
    );
  });
  test(
    'copyWith keeps or replaces the accent; colours with one accent are equal',
    () {
      const red = Color(0xFFFF0000), blue = Color(0xFF0000FF);
      // Built at run time, so not a shared constant.
      NfColors withAccent(Color accent) => NfColors(accent: accent);
      final a = withAccent(red);
      expect(
        [a.copyWith().accent, a.copyWith(accent: blue).accent],
        [red, blue],
      );
      expect([a, a.hashCode], [withAccent(red), withAccent(red).hashCode]);
      expect(a, isNot(withAccent(blue)));
      // So two themes that carry them are equal, and an app that builds its
      // theme anew with the same accent sees no change (1C-1 review).
      expect(
        ThemeData(extensions: [withAccent(red)]),
        ThemeData(extensions: [withAccent(red)]),
      );
      expect(
        ThemeData(extensions: [withAccent(red)]),
        isNot(ThemeData(extensions: [withAccent(blue)])),
      );
    },
  );
  test('they install as theme extensions, and a theme change steps at halfway instead of blending', () {
    const red = Color(0xFFFF0000);
    final before = ThemeData(
      extensions: const [NfColors(), NfStates(), NfMotion()],
    );
    final after = ThemeData(
      extensions: const [
        NfColors(accent: red),
        NfStates(),
        NfMotion(),
      ],
    );
    expect(
      [
        before.extension<NfColors>(),
        before.extension<NfStates>(),
        before.extension<NfMotion>(),
      ],
      const [NfColors(), NfStates(), NfMotion()],
    );
    ThemeData at(double t, [ThemeData? to]) =>
        ThemeData.lerp(before, to ?? after, t);
    expect(
      [at(0.49).extension<NfColors>(), at(0.5).extension<NfColors>()],
      const [NfColors(), NfColors(accent: red)],
    );
    // A theme without them leaves them as they are.
    expect(at(0.9, ThemeData()).extension<NfColors>(), const NfColors());
    expect(
      [
        at(0.9, ThemeData()).extension<NfStates>(),
        at(0.9, ThemeData()).extension<NfMotion>(),
      ],
      const [NfStates(), NfMotion()],
    );
  });
  testWidgets(
    'NfMotion.reduced is on for either platform flag: Android Remove animations, iOS Reduce Motion',
    (tester) async {
      late BuildContext context;
      await tester.pumpWidget(
        Builder(
          builder: (c) {
            context = c;
            return const SizedBox();
          },
        ),
      );
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      expect(NfMotion.reduced(context), isFalse);
      for (final flags in const [
        FakeAccessibilityFeatures(disableAnimations: true),
        FakeAccessibilityFeatures(reduceMotion: true),
      ]) {
        tester.platformDispatcher.accessibilityFeaturesTestValue = flags;
        await tester.pump();
        expect(NfMotion.reduced(context), isTrue, reason: '$flags');
      }
    },
  );
  test('contrastRatio is WCAG 2.x: 21 for black on white, 4.54 for #767676 on white, translucent foregrounds composited', () {
    const black = Color(0xFF000000), white = Color(0xFFFFFFFF);
    expect(
      [
        contrastRatio(black, white),
        contrastRatio(white, black),
        contrastRatio(c.surface3, c.surface3),
      ],
      [closeTo(21, 1e-9), closeTo(21, 1e-9), 1],
    );
    // #767676 is the lightest grey that clears AA on white.
    expect(contrastRatio(const Color(0xFF767676), white), closeTo(4.54, .005));
    expect(contrastRatio(const Color(0xFF777777), white), lessThan(4.5));
    expect(
      contrastRatio(const Color(0x80FFFFFF), black),
      closeTo(contrastRatio(const Color(0xFF808080), black), 1e-9),
    );
    // Nothing drawn: the background alone.
    expect(contrastRatio(const Color(0x00FFFFFF), c.surface3), 1);
    expect(
      () => contrastRatio(white, const Color(0x80000000)),
      throwsAssertionError,
    );
  });
}
