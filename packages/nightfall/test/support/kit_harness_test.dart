import 'dart:async' show unawaited;
import 'dart:ui' show AccessibilityFeatures;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart'
    show RenderParagraph, RenderRepaintBoundary;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart';
import 'package:sky_test/sky_test.dart';

import 'kit_harness.dart';

void main() {
  testWidgets(
    'pumpKit applies the preset, direction, Reduce Motion and text scale',
    (tester) async {
      late BuildContext c;
      await pumpKit(
        tester,
        Builder(
          builder: (ctx) {
            c = ctx;
            return const SizedBox();
          },
        ),
        preset: FormFactorPreset.tv,
        direction: TextDirection.rtl,
        reduceMotion: true,
        textScale: 2.0,
      );
      expect(
        [
          MediaQuery.sizeOf(c),
          Directionality.of(c),
          MediaQuery.disableAnimationsOf(c),
          c.nf.device,
          FormFactor.of(c).isTv,
        ],
        [const Size(960, 540), TextDirection.rtl, true, DeviceClass.tv, true],
      );
      expect(MediaQuery.textScalerOf(c).scale(10), 10);
    },
  );
  kitGolden(
    'harness_swatch',
    () => Builder(
      builder: (c) => Container(
        width: 96,
        height: 32,
        color: c.nf.colors.surface4,
        alignment: AlignmentDirectional.centerStart,
        child: Text(
          'Aa',
          style: c.nf.typography.label.copyWith(color: c.nf.colors.text1),
        ),
      ),
    ),
  );

  // Beyond the brief: what the harness promises and its one test leaves open.

  /// Pumps a spy under [pumpKit] and returns the spy's context.
  Future<BuildContext> pumpSpy(
    WidgetTester tester, {
    FormFactorPreset preset = FormFactorPreset.phonePortrait,
    double textScale = 1.0,
    Widget Function(Widget navigator)? around,
  }) async {
    late BuildContext spied;
    await pumpKit(
      tester,
      Builder(
        builder: (ctx) {
          spied = ctx;
          return const SizedBox();
        },
      ),
      preset: preset,
      textScale: textScale,
      around: around,
    );
    return spied;
  }

  testWidgets(
    'without arguments it is a phone, left to right, at rest, at 1×',
    (tester) async {
      final c = await pumpSpy(tester);
      expect(
        [
          MediaQuery.sizeOf(c),
          Directionality.of(c),
          MediaQuery.disableAnimationsOf(c),
          c.nf.device,
          Theme.of(c).brightness,
        ],
        [
          const Size(390, 844),
          TextDirection.ltr,
          false,
          DeviceClass.phone,
          Brightness.dark,
        ],
      );
      expect(MediaQuery.textScalerOf(c).scale(10), 10);
    },
  );

  testWidgets('every preset gets the Nightfall theme of its device class', (
    tester,
  ) async {
    for (final preset in FormFactorPreset.values) {
      final c = await pumpSpy(tester, preset: preset);
      // Theme.of hands out a copy with the locale's text geometry, so what is
      // compared is the token bundle that the theme carries.
      expect(
        c.nf,
        same(NfTheme.build(device: preset.device).extension<NfTokens>()),
        reason: preset.name,
      );
    }
  });

  testWidgets(
    'off TV the text follows the system size up to 200 %, and the kit scrolls its own way',
    (tester) async {
      Future<double> tenAt(double textScale) async =>
          MediaQuery.textScalerOf(await pumpSpy(tester, textScale: textScale))
              .scale(10);

      expect(
        [await tenAt(1.5), await tenAt(2.0), await tenAt(3.0)],
        [15, 20, 20],
      );
      expect(
        ScrollConfiguration.of(await pumpSpy(tester)),
        isA<NfScrollBehavior>(),
      );
    },
  );

  testWidgets('the page is a black ColoredBox, not a Material', (tester) async {
    await pumpKit(tester, const SizedBox(key: ValueKey('child')));
    final page = find.ancestor(
      of: find.byKey(const ValueKey('child')),
      matching: find.byType(ColoredBox),
    );
    expect(
      tester.widget<ColoredBox>(page.first).color,
      const Color(0xFF000000),
    );
    expect(find.byType(Material), findsNothing);
  });

  testWidgets(
    'the text scale goes back to the platform\'s when the test ends',
    (tester) async {
      final before = tester.platformDispatcher.textScaleFactor;
      // Tear-downs run last-in first-out, so this one runs after pumpKit's own.
      addTearDown(
        () => expect(tester.platformDispatcher.textScaleFactor, before),
      );
      await pumpSpy(tester, textScale: 1.75);
      expect(tester.platformDispatcher.textScaleFactor, 1.75);
    },
  );

  testWidgets(
    'every call is pumpNf underneath: an empty tree, both Reduce Motion flags, the app\'s shortcuts',
    (tester) async {
      final first = FocusNode(), second = FocusNode();
      addTearDown(first.dispose);
      addTearDown(second.dispose);
      await pumpKit(
        tester,
        Focus(focusNode: first, autofocus: true, child: const SizedBox()),
        reduceMotion: true,
      );
      expect(first.hasPrimaryFocus, isTrue);
      expect(
        [
          tester.platformDispatcher.accessibilityFeatures.disableAnimations,
          tester.platformDispatcher.accessibilityFeatures.reduceMotion,
        ],
        [true, true],
      );
      await pumpKit(
        tester,
        Focus(focusNode: second, autofocus: true, child: const SizedBox()),
      );
      expect(second.hasPrimaryFocus, isTrue, reason: 'a fresh tree');
      expect(first.hasFocus, isFalse);
      final shortcuts = tester
          .widget<MaterialApp>(find.byType(MaterialApp))
          .shortcuts!;
      expect(
        shortcuts.keys
            .whereType<SingleActivator>()
            .where((activator) => isActivationKey(activator.trigger))
            .where((activator) => activator.includeRepeats),
        isEmpty,
        reason: 'an activation key fires once',
      );
    },
  );

  // Plan 3C, Ruling 3C-67: the kit tests' one Reduce Motion switch.
  testWidgets(
    'setReduceMotion turns both Reduce Motion flags on and off in the middle of a test, keeps the other features, and the platform\'s come back when the test ends',
    (tester) async {
      final dispatcher = tester.platformDispatcher;
      final before = dispatcher.accessibilityFeatures;
      List<bool> others(AccessibilityFeatures f) => [
        f.accessibleNavigation,
        f.invertColors,
        f.boldText,
        f.highContrast,
        f.onOffSwitchLabels,
        f.supportsAnnounce,
        f.autoPlayAnimatedImages,
        f.autoPlayVideos,
        f.deterministicCursor,
      ];
      // No pumpKit, so its own clear can't stand in for the helper's. The
      // tear-downs run last-in first-out, so this one runs after the helper's.
      addTearDown(
        () => expect(
          [
            dispatcher.accessibilityFeatures.disableAnimations,
            dispatcher.accessibilityFeatures.reduceMotion,
            ...others(dispatcher.accessibilityFeatures),
          ],
          [before.disableAnimations, before.reduceMotion, ...others(before)],
        ),
      );
      for (final on in [true, false, true]) {
        setReduceMotion(tester, on);
        final now = dispatcher.accessibilityFeatures;
        expect(
          [now.disableAnimations, now.reduceMotion, ...others(now)],
          [on, on, ...others(before)],
          reason: 'Reduce Motion $on',
        );
      }
    },
  );

  testWidgets(
    'around sits inside the kit\'s scopes and above every route, so a pushed route sees it',
    (tester) async {
      late BuildContext inAround, inPushed;
      final home = await pumpSpy(
        tester,
        textScale: 3.0,
        around: (navigator) => Builder(
          builder: (ctx) {
            inAround = ctx;
            return _Marker(child: navigator);
          },
        ),
      );
      expect(
        MediaQuery.textScalerOf(inAround).scale(10),
        20,
        reason: 'inside NfTextScaling',
      );
      expect(ScrollConfiguration.of(inAround), isA<NfScrollBehavior>());
      expect(_Marker.exists(home), isTrue, reason: 'the home route');
      unawaited(
        Navigator.of(home).push(
          MaterialPageRoute<void>(
            builder: (ctx) {
              inPushed = ctx;
              return const SizedBox();
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(_Marker.exists(inPushed), isTrue, reason: 'a pushed route');
    },
  );

  // What a golden captures (1C Ruling 56): the specimen 500 ms of fake time
  // after its first frame. The golden tests themselves run on Linux only, so
  // these read the specimen as pumpSpecimen leaves it, which is what kitGolden
  // pumps and compares, on every machine.
  group('what a golden captures (1C Ruling 56)', () {
    testWidgets(
      'an entrance that takes 150 ms is finished, in the tree and in the picture',
      (tester) async {
        var shown = -1.0;
        final shot = await pumpSpecimen(
          tester,
          TweenAnimationBuilder<double>(
            tween: Tween<double>(begin: 0, end: 1),
            duration: const Duration(milliseconds: 150),
            builder: (context, value, _) {
              shown = value;
              return _Swatch(Color.lerp(_black, _white, value)!);
            },
          ),
        );
        expect(shown, 1.0);
        expect(await _centreOf(tester, shot), _white);
      },
    );

    testWidgets('an entrance that starts a frame or two late is finished too', (
      tester,
    ) async {
      // A reveal starts so, when its content arrives after the first frames.
      var shown = -1.0;
      await pumpSpecimen(tester, _Late(onValue: (value) => shown = value));
      expect(shown, 1.0);
    });

    testWidgets('a loop stands where 500 ms leave it, the same on every run', (
      tester,
    ) async {
      final turned = <double>[];
      for (var run = 0; run < 2; run++) {
        late AnimationController turn;
        await pumpSpecimen(tester, _Turning(onCreated: (c) => turn = c));
        turned.add(turn.value);
      }
      // 500 ms of a turn that takes 800.
      expect(turned, [closeTo(0.625, 1e-9), closeTo(0.625, 1e-9)]);
    });

    testWidgets('the 500 ms are fake time, taken after the first frame', (
      tester,
    ) async {
      final before = tester.binding.clock.now();
      await pumpSpecimen(tester, const SizedBox(width: 8, height: 8));
      expect(
        tester.binding.clock.now().difference(before),
        const Duration(milliseconds: 500),
      );
    });

    testWidgets(
      'it is drawn as kitGolden draws it: its own size, centred, over black',
      (tester) async {
        final shot = await pumpSpecimen(
          tester,
          const SizedBox(width: 8, height: 8),
        );
        expect(tester.widget(shot), isA<RepaintBoundary>());
        expect(tester.getSize(shot), const Size(8, 8));
        // The middle of a 390 × 844 window.
        expect(tester.getCenter(shot), const Offset(195, 422));
        expect(await _centreOf(tester, shot), _black, reason: 'not clear');
      },
    );

    testWidgets(
      'a bare Text in a specimen takes the theme\'s style, under the page\'s transparent Material, and not the debug one with its underline (1C-5 review)',
      (tester) async {
        late BuildContext seen;
        await pumpSpecimen(
          tester,
          Builder(
            builder: (context) {
              seen = context;
              return const Text('Glass Harbor');
            },
          ),
        );
        final style = DefaultTextStyle.of(seen).style;
        // WidgetsApp's fallback is a double yellow underline; a Material gives
        // the theme's body style, which has none.
        expect(style.decoration, isNot(TextDecoration.underline));
        expect(style.decorationStyle, isNot(TextDecorationStyle.double));
        expect(style.fontSize, Theme.of(seen).textTheme.bodyMedium!.fontSize);
        expect(
          tester
              .renderObject<RenderParagraph>(find.text('Glass Harbor'))
              .text
              .style!
              .decoration,
          isNot(TextDecoration.underline),
        );
      },
    );

    testWidgets('the preset and the direction reach the specimen', (
      tester,
    ) async {
      late BuildContext seen;
      await pumpSpecimen(
        tester,
        Builder(
          builder: (context) {
            seen = context;
            return const SizedBox();
          },
        ),
        preset: FormFactorPreset.tv,
        direction: TextDirection.rtl,
      );
      expect(
        [Directionality.of(seen), seen.nf.device],
        [TextDirection.rtl, DeviceClass.tv],
      );
    });
  });
}

const Color _black = Color(0xFF000000);
const Color _white = Color(0xFFFFFFFF);

/// A square of one colour, 8 × 8.
class _Swatch extends StatelessWidget {
  const _Swatch(this.color);

  final Color color;

  @override
  Widget build(BuildContext context) =>
      SizedBox(width: 8, height: 8, child: ColoredBox(color: color));
}

/// What the picture a golden compares holds at its middle: the boundary is read
/// as `matchesGoldenFile` reads it, an image at a pixel ratio of 1.
Future<Color> _centreOf(WidgetTester tester, Finder boundary) async {
  final render = tester.renderObject<RenderRepaintBoundary>(boundary);
  final pixel = await tester.runAsync(() async {
    final image = await render.toImage();
    final data = (await image.toByteData())!;
    final at = ((image.height ~/ 2) * image.width + image.width ~/ 2) * 4;
    final rgba = [for (var i = 0; i < 4; i++) data.getUint8(at + i)];
    image.dispose();
    return rgba;
  });
  final [r, g, b, a] = pixel!;
  return Color.fromARGB(a, r, g, b);
}

/// A specimen that turns round for good, as a spinner does: an 800 ms turn.
class _Turning extends StatefulWidget {
  const _Turning({required this.onCreated});

  final void Function(AnimationController turn) onCreated;

  @override
  State<_Turning> createState() => _TurningState();
}

class _TurningState extends State<_Turning>
    with SingleTickerProviderStateMixin {
  late final AnimationController _turn = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 800),
  )..repeat();

  @override
  void initState() {
    super.initState();
    widget.onCreated(_turn);
  }

  @override
  void dispose() {
    _turn.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      RotationTransition(turns: _turn, child: const _Swatch(_white));
}

/// A specimen whose entrance (a 150 ms rise from 0 to 1) is set off two frames
/// after the first: by a post-frame callback of a post-frame callback.
class _Late extends StatefulWidget {
  const _Late({required this.onValue});

  final void Function(double value) onValue;

  @override
  State<_Late> createState() => _LateState();
}

class _LateState extends State<_Late> {
  bool _go = false;

  @override
  void initState() {
    super.initState();
    final binding = WidgetsBinding.instance;
    binding.addPostFrameCallback(
      (_) => binding.addPostFrameCallback((_) {
        if (mounted) setState(() => _go = true);
      }),
    );
  }

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween<double>(begin: 0, end: _go ? 1 : 0),
    duration: const Duration(milliseconds: 150),
    builder: (context, value, _) {
      widget.onValue(value);
      return _Swatch(Color.lerp(_black, _white, value)!);
    },
  );
}

/// A scope that a test puts above the navigator.
class _Marker extends InheritedWidget {
  const _Marker({required super.child});

  static bool exists(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_Marker>() != null;

  @override
  bool updateShouldNotify(_Marker old) => false;
}
