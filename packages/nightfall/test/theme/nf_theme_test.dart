import 'package:cupertino_ui/cupertino_ui.dart'
    show CupertinoPageTransitionsBuilder;
import 'package:flutter/foundation.dart'
    show debugDefaultTargetPlatformOverride, defaultTargetPlatform;
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart';
import 'package:sky_test/sky_test.dart';

void main() {
  test(
    'dark only, one instance per device class, every token extension installed',
    () {
      for (final d in DeviceClass.values) {
        final t = NfTheme.build(device: d);
        expect(identical(t, NfTheme.build(device: d)), isTrue);
        expect(
          [
            t.brightness,
            t.useMaterial3,
            t.scaffoldBackgroundColor,
            t.colorScheme.primary,
            t.colorScheme.onSurface,
          ],
          [
            Brightness.dark,
            true,
            const Color(0xFF000000),
            const Color(0xFFE6E6E6),
            const Color(0xFFF5F5F5),
          ],
        );
        for (final type in [
          NfTokens,
          NfColors,
          NfStates,
          NfSpacing,
          NfRadii,
          NfType,
          NfElevation,
          NfMotion,
          NfSizes,
        ]) {
          expect(t.extensions.containsKey(type), isTrue, reason: '$type');
        }
        expect(
          [t.extension<NfTokens>()!.device, t.textTheme.bodyLarge!.fontFamily],
          [d, NfFonts.qualifiedFamily],
        );
      }
      expect(
        NfTheme.build(device: DeviceClass.tv).textTheme.bodyLarge!.fontSize,
        12,
      );
    },
  );
  test('ripple: InkRipple off TV, none on TV, never InkSparkle (spec §6)', () {
    for (final d in [
      DeviceClass.phone,
      DeviceClass.tablet,
      DeviceClass.desktop,
    ]) {
      expect(NfTheme.build(device: d).splashFactory, InkRipple.splashFactory);
    }
    expect(
      NfTheme.build(device: DeviceClass.tv).splashFactory,
      NoSplash.splashFactory,
    );
  });
  test('page transitions per platform and device class', () {
    for (final d in DeviceClass.values) {
      final b = NfTheme.build(device: d).pageTransitionsTheme.builders;
      expect(
        [b[TargetPlatform.iOS], b[TargetPlatform.macOS]],
        [
          isA<CupertinoPageTransitionsBuilder>(),
          isA<CupertinoPageTransitionsBuilder>(),
        ],
        reason: '$d',
      );
      for (final p in [
        TargetPlatform.windows,
        TargetPlatform.linux,
        TargetPlatform.fuchsia,
      ]) {
        expect(
          (b[p]! as NfPageTransitionsBuilder).predictiveBack,
          isFalse,
          reason: '$d $p',
        );
      }
      expect(
        (b[TargetPlatform.android]! as NfPageTransitionsBuilder).predictiveBack,
        d == DeviceClass.phone || d == DeviceClass.tablet,
        reason: '$d',
      );
    }
    const f = NfPageTransitionsBuilder();
    expect(
      [f.transitionDuration, f.reverseTransitionDuration],
      const [Duration(milliseconds: 200), Duration(milliseconds: 200)],
    );
  });
  test('tooltips per Appendix A §2 (IX-22)', () {
    final desk = NfTheme.build(device: DeviceClass.desktop).tooltipTheme;
    expect(
      [desk.waitDuration, desk.exitDuration, desk.showDuration],
      const [
        Duration(milliseconds: 500),
        Duration(milliseconds: 100),
        Duration(milliseconds: 1500),
      ],
    );
    expect(
      NfTheme.build(device: DeviceClass.tv).tooltipTheme.triggerMode,
      TooltipTriggerMode.manual,
    );
  });
  test('component themes: solid #101010 overlays, field outline (IX-25), state colours (IX-03, IX-06)', () {
    final t = NfTheme.build(device: DeviceClass.desktop),
        i = t.inputDecorationTheme;
    expect(
      [
        t.dialogTheme.backgroundColor,
        t.bottomSheetTheme.backgroundColor,
        i.fillColor,
      ],
      const [Color(0xFF101010), Color(0xFF101010), Color(0xFF141414)],
    );
    expect(
      [
        (i.focusedBorder! as OutlineInputBorder).borderSide,
        (i.errorBorder! as OutlineInputBorder).borderSide,
      ],
      const [
        BorderSide(color: Color(0xFFF5F5F5), width: 2),
        BorderSide(color: Color(0xFFFF8A8A), width: 2),
      ],
    );
    expect(
      [t.hoverColor.a, t.focusColor.a, t.highlightColor.a],
      [closeTo(.08, .005), closeTo(.10, .005), closeTo(.10, .005)],
    );
  });
  Future<GlobalKey<NavigatorState>> pushSecond(
    WidgetTester tester,
    DeviceClass device,
  ) async {
    applyPreset(
      tester,
      FormFactorPreset.phonePortrait,
    ); // 390 dp: the gesture tests measure a phone
    final nav = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      MaterialApp(
        theme: NfTheme.build(device: device),
        navigatorKey: nav,
        home: const Text('first'),
      ),
    );
    nav.currentState!.push(
      MaterialPageRoute<void>(
        builder: (_) => const SizedBox.expand(
          key: ValueKey('second'),
          child: Text('second'),
        ),
      ),
    );
    await tester.pump();
    return nav;
  }

  testWidgets(
    'navigation fades the incoming page in over 200 ms; the page underneath does not move',
    (tester) async {
      final devices = defaultTargetPlatform == TargetPlatform.android
          ? [DeviceClass.tv, DeviceClass.phone]
          : [DeviceClass.desktop];
      for (final device in devices) {
        await pushSecond(tester, device);
        await tester.pump(const Duration(milliseconds: 100));
        // .last = the outermost fade, ours; on phones Flutter's predictive-back builder sits inside it, held still
        FadeTransition fadeOf(String s) => tester.widget<FadeTransition>(
          find
              .ancestor(of: find.text(s), matching: find.byType(FadeTransition))
              .last,
        );
        expect(
          fadeOf('second').opacity.value,
          closeTo(const Cubic(0.2, 0, 0, 1).transform(.5), .02),
          reason: '$device',
        );
        expect(fadeOf('first').opacity.value, 1.0, reason: '$device');
        for (final s in tester.widgetList<SlideTransition>(
          find.byType(SlideTransition),
        )) {
          expect(s.position.value, Offset.zero);
        }
        await tester.pump(
          const Duration(milliseconds: 101),
        ); // a controller ends strictly after its duration
        expect(tester.binding.hasScheduledFrame, isFalse);
      }
    },
    variant: const TargetPlatformVariant({
      TargetPlatform.android,
      TargetPlatform.windows,
      TargetPlatform.linux,
    }),
  );
  testWidgets(
    'Android phones: a back gesture shows predictive back and pops on commit',
    (tester) async {
      Future<void> gesture(String method, [double progress = 0]) =>
          tester.binding.defaultBinaryMessenger.handlePlatformMessage(
            SystemChannels.backGesture.name,
            SystemChannels.backGesture.codec.encodeMethodCall(
              MethodCall(
                method,
                method.startsWith('commit')
                    ? null
                    : {
                        'touchOffset': [5.0, 300.0],
                        'progress': progress,
                        'swipeEdge': 0,
                      },
              ),
            ),
            (_) {},
          );
      await pushSecond(tester, DeviceClass.phone);
      await tester.pumpAndSettle();
      await gesture('startBackGesture');
      await gesture('updateBackGestureProgress', .5);
      await tester.pump();
      final page = find.byKey(const ValueKey('second'));
      expect(
        tester.getRect(page).width,
        lessThan(390),
      ); // the page shrinks with the gesture: Android's predictive back
      await gesture('commitBackGesture');
      await tester.pumpAndSettle();
      expect(
        [page.evaluate().length, find.text('first').evaluate().length],
        [0, 1],
      );
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );
  testWidgets(
    'iOS keeps the native transition, and a swipe from the edge pops the route',
    (tester) async {
      await pushSecond(tester, DeviceClass.phone);
      await tester.pumpAndSettle();
      await tester.dragFrom(const Offset(5, 300), const Offset(300, 0));
      await tester.pumpAndSettle();
      expect(
        [
          find.byKey(const ValueKey('second')).evaluate().length,
          find.text('first').evaluate().length,
        ],
        [0, 1],
      );
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );
  testWidgets(
    'scrolling: native bounce on iOS and macOS, clamping elsewhere; never a stretch or glow',
    (tester) async {
      late BuildContext ctx;
      await tester.pumpWidget(
        MaterialApp(
          scrollBehavior: const NfScrollBehavior(),
          home: Builder(
            builder: (c) {
              ctx = c;
              return ListView(children: const [SizedBox(height: 4000)]);
            },
          ),
        ),
      );
      final apple =
          defaultTargetPlatform == TargetPlatform.iOS ||
          defaultTargetPlatform == TargetPlatform.macOS;
      expect(
        ScrollConfiguration.of(ctx).getScrollPhysics(ctx),
        apple ? isA<BouncingScrollPhysics>() : isA<ClampingScrollPhysics>(),
      );
      await tester.drag(find.byType(ListView), const Offset(0, 300));
      await tester.pump();
      expect(find.byType(StretchingOverscrollIndicator), findsNothing);
      expect(find.byType(GlowingOverscrollIndicator), findsNothing);
    },
    variant: TargetPlatformVariant.all(),
  );
  testWidgets('text scale: kept from 50 % to 200 % off TV, ignored on TV '
      '(System-Foundations Units; 3G-10a N1)', (tester) async {
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    Future<double> scaled(double person, {required bool tv}) async {
      tester.platformDispatcher.textScaleFactorTestValue = person;
      late TextScaler seen;
      await tester.pumpWidget(
        MediaQuery.fromView(
          view: tester.view,
          child: FormFactorScope(
            isTv: tv,
            isDesktopOs: false,
            child: NfTextScaling(
              child: Builder(
                builder: (c) {
                  seen = MediaQuery.textScalerOf(c);
                  return const SizedBox();
                },
              ),
            ),
          ),
        ),
      );
      return seen.scale(10);
    }

    // Above the kit's top and below its floor, the scale is held at the
    // limit; between them, the person's scale is kept.
    expect(await scaled(3, tv: false), 20);
    expect(await scaled(0.25, tv: false), 5);
    expect(await scaled(0.85, tv: false), 8.5);
    expect(await scaled(1.5, tv: false), 15);
    for (final person in [3.0, 0.25, 0.85]) {
      expect(await scaled(person, tv: true), 10, reason: '$person on TV');
    }
  });

  // Beyond the brief: the parts of the task its tests leave open.

  test(
    'the cache keys on the platform too, and each theme carries its own',
    () {
      final android = NfTheme.build(device: DeviceClass.phone);
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      try {
        final ios = NfTheme.build(device: DeviceClass.phone);
        expect(
          [
            android.platform,
            ios.platform,
            identical(ios, NfTheme.build(device: DeviceClass.phone)),
          ],
          [TargetPlatform.android, TargetPlatform.iOS, true],
        );
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    },
  );
  test('text slots are the type ramp as it is, its tracking and leading included, never Material\'s', () {
    // The ramp's own tracking reaches the slot unchanged (1C Ruling 39).
    expect(
      NfTheme.build(device: DeviceClass.desktop)
          .textTheme
          .displayLarge!
          .letterSpacing,
      -0.88,
    );
    for (final d in DeviceClass.values) {
      final t = NfTheme.build(device: d), ty = NfTokens.forDevice(d).typography;
      for (final script in ScriptCategory.values) {
        // What a widget reads: Theme.of localizes the theme for the script.
        final s = ThemeData.localize(
          t,
          t.typography.geometryThemeFor(script),
        ).textTheme;
        // bodyMedium is Material's default text, so it is body 400, and the
        // 600 label sits in labelMedium (1C Ruling 43).
        for (final (slot, role) in [
          (s.displayLarge, ty.display),
          (s.titleLarge, ty.titleL),
          (s.titleMedium, ty.titleM),
          (s.bodyLarge, ty.body),
          (s.bodyMedium, ty.body),
          (s.bodySmall, ty.caption),
          (s.labelLarge, ty.buttonM),
          (s.labelMedium, ty.label),
        ]) {
          expect(
            [
              slot!.fontFamily,
              slot.fontSize,
              slot.height,
              slot.fontWeight,
              slot.letterSpacing,
              slot.leadingDistribution,
              slot.color,
            ],
            [
              role.fontFamily,
              role.fontSize,
              role.height,
              role.fontWeight,
              role.letterSpacing,
              role.leadingDistribution,
              const Color(0xFFF5F5F5),
            ],
            reason: '$d $script',
          );
        }
        // The slots the boards do not define are Instrument Sans too.
        for (final other in [
          s.displayMedium,
          s.displaySmall,
          s.headlineLarge,
          s.headlineMedium,
          s.headlineSmall,
          s.titleSmall,
          s.labelSmall,
        ]) {
          expect(
            [other!.fontFamily, other.fontFamilyFallback],
            [NfFonts.qualifiedFamily, NfFonts.fallback],
            reason: '$d $script',
          );
        }
      }
    }
  });
  test('the other component values: field radius and borders, flat sheets, progress, tooltip, touch target', () {
    for (final d in DeviceClass.values) {
      final t = NfTheme.build(device: d),
          nf = NfTokens.forDevice(d),
          i = t.inputDecorationTheme;
      // The hairline is the device's token: 1 dp, and 0.75 on a TV (1C
      // Ruling 163).
      final hairline = BorderSide(
        color: const Color(0x14FFFFFF),
        width: nf.sizes.hairline,
      );
      final fields = [
        i.border,
        i.enabledBorder,
        i.focusedBorder,
        i.errorBorder,
        i.focusedErrorBorder,
      ].cast<OutlineInputBorder>();
      expect(
        fields.map((b) => b.borderRadius),
        everyElement(BorderRadius.circular(nf.radii.card)),
        reason: '$d',
      );
      expect(
        [
          i.filled,
          fields[0].borderSide,
          fields[1].borderSide,
          fields[4].borderSide,
        ],
        [
          true,
          hairline,
          hairline,
          const BorderSide(color: Color(0xFFFF8A8A), width: 2),
        ],
        reason: '$d',
      );
      expect(
        [t.dialogTheme.elevation, t.bottomSheetTheme.elevation],
        [0, 0],
        reason: '$d',
      );
      final p = t.progressIndicatorTheme;
      expect(
        [p.color, p.linearTrackColor, p.circularTrackColor],
        const [Color(0xFFE6E6E6), Color(0xFF232323), Color(0xFF232323)],
        reason: '$d',
      );
      final tip = t.tooltipTheme.decoration! as BoxDecoration,
          label = t.tooltipTheme.textStyle!;
      expect(
        [
          tip.color,
          tip.border,
          tip.borderRadius,
          label.fontSize,
          label.fontWeight,
        ],
        [
          const Color(0xFF232323),
          Border.fromBorderSide(hairline),
          const BorderRadius.all(Radius.circular(8)),
          nf.typography.label.fontSize,
          FontWeight.w600,
        ],
        reason: '$d',
      );
      expect(
        t.materialTapTargetSize,
        d == DeviceClass.tv
            ? MaterialTapTargetSize.shrinkWrap
            : MaterialTapTargetSize.padded,
      );
    }
  });
  testWidgets(
    'Apple platforms keep their own deceleration: normal on iOS, fast on macOS',
    (tester) async {
      late BuildContext ctx;
      await tester.pumpWidget(
        MaterialApp(
          scrollBehavior: const NfScrollBehavior(),
          home: Builder(
            builder: (c) {
              ctx = c;
              return const SizedBox();
            },
          ),
        ),
      );
      final physics = ScrollConfiguration.of(
        ctx,
      ).getScrollPhysics(ctx) as BouncingScrollPhysics;
      expect(
        physics.decelerationRate,
        defaultTargetPlatform == TargetPlatform.macOS
            ? ScrollDecelerationRate.fast
            : ScrollDecelerationRate.normal,
      );
    },
    variant: const TargetPlatformVariant({
      TargetPlatform.iOS,
      TargetPlatform.macOS,
    }),
  );
  testWidgets(
    'Android phones: the page follows a back gesture from its first frame, and a cancelled one leaves it be',
    (tester) async {
      final nav = await pushSecond(tester, DeviceClass.phone);
      await tester.pumpAndSettle();
      final page = find.byKey(const ValueKey('second'));
      await _backGesture(tester, 'startBackGesture');
      await tester.pump(); // a device draws frames between the start and the first progress event
      await _backGesture(tester, 'updateBackGestureProgress', .5);
      await tester.pump();
      expect(tester.getRect(page).width, lessThan(390));
      await _backGesture(tester, 'cancelBackGesture');
      await tester.pumpAndSettle();
      expect(tester.getRect(page), const Rect.fromLTWH(0, 0, 390, 844));
      // The gesture is over, so a pop by the back button fades the page out.
      nav.currentState!.pop();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      final fade = tester.widget<FadeTransition>(
        find.ancestor(of: page, matching: find.byType(FadeTransition)).last,
      );
      expect(
        fade.opacity.value,
        closeTo(const Cubic(0.2, 0, 0, 1).transform(.5), .02),
      );
      for (final s in tester.widgetList<SlideTransition>(
        find.byType(SlideTransition),
      )) {
        expect(s.position.value, Offset.zero);
      }
      await tester.pumpAndSettle();
      expect(page, findsNothing);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );
  testWidgets(
    'Android phones: a gesture cancelled at progress 0 leaves nothing wired to the route; a later pop only fades (1C Ruling 42)',
    (tester) async {
      final nav = await pushSecond(tester, DeviceClass.phone);
      await tester.pumpAndSettle();
      final page = find.byKey(const ValueKey('second'));
      // Android springs the progress back to 0 before it reports a cancel, so the
      // gesture ends with the route's animation complete, and no tick follows.
      await _backGesture(tester, 'startBackGesture');
      await _backGesture(tester, 'updateBackGestureProgress', .3);
      await tester.pump();
      await _backGesture(tester, 'updateBackGestureProgress', 0);
      await tester.pump();
      await _backGesture(tester, 'cancelBackGesture');
      await tester.pumpAndSettle();
      // Another page comes and goes on top.
      nav.currentState!.push(
        MaterialPageRoute<void>(builder: (_) => const Text('third')),
      );
      await tester.pumpAndSettle();
      nav.currentState!.pop();
      await tester.pumpAndSettle();
      // Then the page is popped: only our fade moves, over 200 ms.
      nav.currentState!.pop();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      final fades = tester
          .widgetList<FadeTransition>(
            find.ancestor(of: page, matching: find.byType(FadeTransition)),
          )
          .toList();
      expect(
        fades.last.opacity.value,
        closeTo(const Cubic(0.2, 0, 0, 1).transform(.5), .02),
      );
      expect([
        for (final f in fades.take(fades.length - 1)) f.opacity.value,
      ], everyElement(1.0));
      for (final s in tester.widgetList<SlideTransition>(
        find.byType(SlideTransition),
      )) {
        expect(s.position.value, Offset.zero);
      }
      await tester.pumpAndSettle();
      expect(page, findsNothing);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );
  testWidgets(
    'one visual density on every platform: desktop OSes get standard, not compact (1C Ruling 44)',
    (tester) async {
      for (final d in DeviceClass.values) {
        expect(
          NfTheme.build(device: d).visualDensity,
          VisualDensity.standard,
          reason: '$d',
        );
      }
    },
    variant: const TargetPlatformVariant({
      TargetPlatform.linux,
      TargetPlatform.macOS,
      TargetPlatform.windows,
    }),
  );
}

/// Sends a back-gesture event from the engine, as Android 14 and later do.
Future<void> _backGesture(
  WidgetTester tester,
  String method, [
  double progress = 0,
]) => tester.binding.defaultBinaryMessenger.handlePlatformMessage(
  SystemChannels.backGesture.name,
  SystemChannels.backGesture.codec.encodeMethodCall(
    MethodCall(
      method,
      const {'startBackGesture', 'updateBackGestureProgress'}.contains(method)
          ? {
              'touchOffset': [5.0, 300.0],
              'progress': progress,
              'swipeEdge': 0,
            }
          : null,
    ),
  ),
  (_) {},
);
