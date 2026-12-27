// The strip at the top of the app's window on Windows and Linux: the window's own
// buttons always stand in its corner, two more come with the mouse, the rest of it
// moves the window, and in full screen nothing shows until a mouse rests at the
// very top (the owner, 29 December 2026). With it F11, on all three desktops, and
// what the strip keeps clear for the app below it. Where the buttons stand and how
// they are drawn is `window_strip_test.dart`'s.
//
// The platform is set by each test (`TargetPlatformVariant`), never taken from
// the preset (1E Ruling 50), and right to left is the locale Arabic (1E Ruling
// 30).
import 'dart:async' show Completer;

import 'package:flutter/foundation.dart' show debugPrint, defaultTargetPlatform;
import 'package:flutter/gestures.dart'
    show PointerDeviceKind, kDoubleTapMinTime, kDoubleTapTimeout;
import 'package:flutter/rendering.dart' show RendererBinding;
import 'package:flutter/services.dart'
    show
        KeyDownEvent,
        LogicalKeyboardKey,
        MethodCall,
        MethodChannel,
        MouseCursor,
        PlatformException,
        SystemMouseCursors;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart'
    show DeviceClass, FocusStop, NfTheme, NfToastClearance;
import 'package:sky_test/sky_test.dart'
    show FormFactorPreset, MaterialUiFinders, pumpNf, skipGoldens;
import 'package:skystream/app/shell/desktop_platform.dart'
    show debugWaylandSession, debugWindowsBuild;
import 'package:skystream/app/shell/desktop_title_bar.dart';
import 'package:skystream/common/desktop/window_strip.dart';
import 'package:skystream/core/logger/app_logger.dart' show talker;
import 'package:skystream/l10n/generated/app_localizations.dart';
import 'package:talker/talker.dart' as talker_api show LogLevel;
import 'package:window_manager/window_manager.dart'
    show
        kWindowEventEnterFullScreen,
        kWindowEventLeaveFullScreen,
        kWindowEventMaximize,
        kWindowEventUnmaximize;

import '../../support/app_golden.dart' show loadAppTestFonts;
import '../../support/pump_router_app.dart' show pumpRouterApp;
import '../../support/test_logging.dart';

const _window = MethodChannel('window_manager');

/// What was asked of the window, and how it stands. What it is asked to do it
/// does, and says nothing of it.
final _calls = <MethodCall>[];
var _fullScreen = false;
var _maximized = false;
var _onTop = false;

Iterable<String> _methods() => _calls.map((call) => call.method);

int _asked(String method) => _methods().where((m) => m == method).length;

Object? _argumentsOf(String method) =>
    _calls.singleWhere((call) => call.method == method).arguments;

void _answer(Future<Object?>? Function(MethodCall call) handler) =>
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_window, (call) {
          _calls.add(call);
          return handler(call);
        });

Future<Object?> _obey(MethodCall call) async {
  bool of(String name) =>
      (call.arguments as Map<Object?, Object?>)[name]! as bool;
  switch (call.method) {
    case 'isFullScreen':
      return _fullScreen;
    case 'isMaximized':
      return _maximized;
    case 'isAlwaysOnTop':
      return _onTop;
    case 'setFullScreen':
      _fullScreen = of('isFullScreen');
    case 'setAlwaysOnTop':
      _onTop = of('isAlwaysOnTop');
    case 'maximize':
      _maximized = true;
    case 'unmaximize':
      _maximized = false;
  }
  return null;
}

/// The window manager reports [event], as it does when the window changes.
Future<void> _report(WidgetTester tester, String event) =>
    tester.binding.defaultBinaryMessenger.handlePlatformMessage(
      _window.name,
      _window.codec.encodeMethodCall(
        MethodCall('onEvent', <String, Object?>{'eventName': event}),
      ),
      (_) {},
    );

const Duration _rest = Duration(milliseconds: 300);

Future<void> _pump(
  WidgetTester tester, {
  Widget child = const ColoredBox(color: Color(0xFF000000)),
  Future<void> Function()? onToggleAlwaysOnTop,
  Locale locale = const Locale('en'),
  bool reduceMotion = false,
}) async {
  await pumpNf(
    tester,
    DesktopTitleBar(onToggleAlwaysOnTop: onToggleAlwaysOnTop, child: child),
    preset: FormFactorPreset.desktop,
    locale: locale,
    textDirection: locale.languageCode == 'ar'
        ? TextDirection.rtl
        : TextDirection.ltr,
    reduceMotion: reduceMotion,
    theme: NfTheme.build(device: DeviceClass.desktop),
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
  );
  await tester.pump(_rest);
}

/// The strip's bare part, and a place on the page.
const Offset _bare = Offset(700, 20);
const Offset _page = Offset(700, 400);

Future<TestGesture> _mouse(WidgetTester tester, {Offset at = _page}) async {
  final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
  addTearDown(mouse.removePointer);
  await mouse.addPointer(location: at);
  await tester.pump();
  return mouse;
}

/// A mouse at the very top, long enough for whatever comes with it.
Future<TestGesture> _mouseAtTop(WidgetTester tester) async {
  final mouse = await _mouse(tester, at: const Offset(700, 4));
  await tester.pump(_rest);
  await tester.pumpAndSettle();
  return mouse;
}

Finder _button(WindowButton button) =>
    find.byKey(DesktopTitleBar.keyOf(button));

/// The buttons that stand there now.
Set<WindowButton> _shown() => {
  for (final button in WindowButton.values)
    if (_button(button).evaluate().isNotEmpty) button,
};

final Finder _strip = find.byKey(DesktopTitleBar.stripKey);

double _height(WidgetTester tester) => tester.getSize(_strip).height;

Future<void> _press(WidgetTester tester, WindowButton button) async {
  await tester.tap(_button(button));
  await tester.pump(_rest);
}

Future<void> _doubleClick(WidgetTester tester, Offset at) async {
  await tester.tapAt(at);
  await tester.pump(kDoubleTapMinTime);
  await tester.tapAt(at);
  await tester.pump(_rest);
}

double _opacityOf(WidgetTester tester, WindowButton button) => tester
    .widget<FadeTransition>(
      find.descendant(
        of: _button(button),
        matching: find.byType(FadeTransition),
      ),
    )
    .opacity
    .value;

/// The line round the window, or none.
bool _hasEdge(WidgetTester tester) {
  final line = find
      .byWidgetPredicate(
        (it) => it is CustomPaint && '${it.painter.runtimeType}' == '_Edge',
      )
      .evaluate()
      .single
      .renderObject!;
  final drawn = paints..rect(color: WindowStrip.edge, strokeWidth: 1);
  return (drawn as Matcher).matches(line, <Object?, Object?>{});
}

/// A child that says when its State is made and when it is unmade.
class _Life extends StatefulWidget {
  const _Life(this.log);

  final List<String> log;

  @override
  State<_Life> createState() => _LifeState();
}

class _LifeState extends State<_Life> {
  @override
  void initState() {
    super.initState();
    widget.log.add('made');
  }

  @override
  void dispose() {
    widget.log.add('unmade');
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => const SizedBox.expand();
}

final _onWindows = TargetPlatformVariant.only(TargetPlatform.windows);
final _onLinux = TargetPlatformVariant.only(TargetPlatform.linux);
const _onBoth = TargetPlatformVariant({
  TargetPlatform.windows,
  TargetPlatform.linux,
});

void main() {
  setUpAll(loadAppTestFonts);
  setUp(() {
    talker.cleanHistory();
    _calls.clear();
    _fullScreen = _maximized = _onTop = false;
    _answer(_obey);
  });

  group('in a window:', () {
    testWidgets('the three stand there at rest, and each does what it says', (
      tester,
    ) async {
      await _pump(tester);
      expect(_height(tester), WindowStrip.here!.height);
      expect(_shown(), WindowButton.always);
      for (final (button, method) in const [
        (WindowButton.minimize, 'minimize'),
        (WindowButton.maximize, 'maximize'),
        (WindowButton.close, 'close'),
      ]) {
        await _press(tester, button);
        expect(_methods(), contains(method));
      }
    }, variant: _onBoth);

    testWidgets('a screen reader hears each by its name', (tester) async {
      final semantics = tester.ensureSemantics();
      try {
        await _pump(tester);
        for (final name in ['Minimize', 'Maximize', 'Close']) {
          expect(
            tester.getSemantics(find.bySemanticsLabel(name)),
            isSemantics(label: name, isButton: true, hasTapAction: true),
          );
        }
      } finally {
        semantics.dispose();
      }
    }, variant: _onBoth);

    testWidgets(
      'they stand in the corner at the end, and in Arabic at the left',
      (tester) async {
        final width = FormFactorPreset.desktop.logicalSize.width;
        for (final (locale, isMirrored) in const [
          (Locale('en'), false),
          (Locale('ar'), true),
        ]) {
          await _pump(tester, locale: locale);
          final close = tester.getRect(_button(WindowButton.close));
          expect(
            isMirrored ? close.topLeft : close.topRight,
            isMirrored ? Offset.zero : Offset(width, 0),
          );
          final minimize = tester.getRect(_button(WindowButton.minimize));
          expect(minimize.left > close.left, isMirrored);
        }
      },
      variant: _onBoth,
    );

    testWidgets(
      'the pin and full screen come beside them with the mouse, and go with it: the three never move',
      (tester) async {
        await _pump(tester);
        final before = tester.getRect(_button(WindowButton.minimize));
        final mouse = await _mouse(tester, at: _bare);
        expect(_shown(), WindowButton.values.toSet());
        expect(_opacityOf(tester, WindowButton.pin), 0);
        await tester.pump(const Duration(milliseconds: 150));
        expect(_opacityOf(tester, WindowButton.pin), 1);
        expect(tester.getRect(_button(WindowButton.minimize)), before);
        await mouse.moveTo(_page);
        await tester.pump();
        expect(_shown(), WindowButton.always);
      },
      variant: _onBoth,
    );

    testWidgets('they are there at once under Reduce Motion', (tester) async {
      await _pump(tester, reduceMotion: true);
      await _mouse(tester, at: _bare);
      expect(_opacityOf(tester, WindowButton.fullScreen), 1);
      expect(tester.hasRunningAnimations, isFalse);
    }, variant: _onWindows);

    testWidgets(
      'a second mouse coming into the strip does not start the fade again',
      (tester) async {
        await _pump(tester);
        await _mouseAtTop(tester);
        final other = TestGesture(
          dispatcher: tester.sendEventToBinding,
          pointer: 2,
          kind: PointerDeviceKind.mouse,
          device: 2,
        );
        addTearDown(other.removePointer);
        await other.addPointer(location: const Offset(900, 4));
        await tester.pump();
        expect(_opacityOf(tester, WindowButton.pin), 1);
      },
      variant: _onWindows,
    );

    testWidgets(
      'its free part moves the window, and a double click there maximises it and restores it',
      (tester) async {
        await _pump(tester);
        final drag = await tester.startGesture(_bare);
        await drag.moveBy(const Offset(40, 0));
        await drag.up();
        await tester.pump(_rest);
        expect(_methods(), contains('startDragging'));

        await _doubleClick(tester, _bare);
        expect(_methods(), contains('maximize'));
        // By how the window stands and not by what the strip last read.
        _calls.clear();
        _maximized = true;
        await _doubleClick(tester, _bare);
        expect(_methods(), contains('unmaximize'));
        expect(_methods(), isNot(contains('maximize')));
      },
      variant: _onBoth,
    );

    testWidgets(
      'a click in the strip is not the page\'s, and one right under it is',
      (tester) async {
        var clicks = 0;
        await _pump(
          tester,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => clicks++,
          ),
        );
        final height = WindowStrip.here!.height;
        await tester.tapAt(Offset(700, height - 1));
        await tester.pump(kDoubleTapTimeout);
        expect(clicks, 0);
        await tester.tapAt(Offset(700, height + 1));
        expect(clicks, 1);
      },
      variant: _onBoth,
    );

    testWidgets('no key ever lands in it', (tester) async {
      await _pump(tester);
      await _mouseAtTop(tester);
      expect(
        find.descendant(of: _strip, matching: find.byType(FocusStop)),
        findsNothing,
      );
      for (var press = 0; press < 6; press++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
        final focus = FocusManager.instance.primaryFocus?.context;
        expect(
          focus?.findAncestorWidgetOfExactType<CustomPaint>()?.painter,
          isNull,
          reason: 'Tab, press $press',
        );
        expect(
          find.descendant(
            of: _strip,
            matching: find.byWidgetPredicate((it) => it == focus?.widget),
          ),
          findsNothing,
          reason: 'Tab, press $press',
        );
      }
    }, variant: _onWindows);

    testWidgets(
      'under the mouse close turns red, and its name shows below the strip',
      (tester) async {
        // As the app has it, above the navigator, where there is no Overlay but
        // the strip's own.
        await pumpRouterApp(tester, preset: FormFactorPreset.desktop);
        await _mouse(tester, at: tester.getCenter(_button(WindowButton.close)));
        await tester.pump(const Duration(milliseconds: 600));
        await tester.pump();
        expect(
          find.descendant(
            of: _button(WindowButton.close),
            matching: find.byType(CustomPaint),
          ),
          paints..rect(color: const Color(0xFFC42B1C)),
        );
        final name = tester.getRect(find.text('Close'));
        final window = Offset.zero & FormFactorPreset.desktop.logicalSize;
        expect(window.intersect(name), name);
        expect(name.top, greaterThanOrEqualTo(WindowStrip.here!.height));
      },
      variant: _onWindows,
    );
  });

  // The window package takes the system's whole border away at the top, so what
  // resizes the window there is the strip's.
  group('the upper edge:', () {
    const top = Offset(400, 2);

    Future<void> pull(WidgetTester tester, Offset at) async {
      _calls.clear();
      final drag = await tester.startGesture(at, kind: PointerDeviceKind.mouse);
      await drag.moveBy(const Offset(0, 40));
      await drag.up();
      await tester.pump(_rest);
    }

    testWidgets(
      'resizes the window, the corners both ways, under the arrow that says so',
      (tester) async {
        await _pump(tester, locale: const Locale('ar'));
        final width = tester.getSize(_strip).width;
        final mouse = await _mouse(tester);
        for (final (at, edge, cursor) in <(Offset, String, MouseCursor)>[
          (top, 'top', SystemMouseCursors.resizeUp),
          (const Offset(1, 1), 'topLeft', SystemMouseCursors.resizeUpLeft),
          (Offset(width - 1, 1), 'topRight', SystemMouseCursors.resizeUpRight),
        ]) {
          await mouse.moveTo(at);
          await tester.pump();
          expect(
            RendererBinding.instance.mouseTracker.debugDeviceActiveCursor(1),
            cursor,
            reason: edge,
          );
          await pull(tester, at);
          expect(
            _argumentsOf('startResizing'),
            containsPair('resizeEdge', edge),
          );
          expect(_methods(), isNot(contains('startDragging')));
        }
        await pull(tester, const Offset(400, 6));
        expect(_methods(), contains('startDragging'));
        expect(_methods(), isNot(contains('startResizing')));
      },
      variant: _onWindows,
    );

    testWidgets('lies over the buttons, and a double click there makes the '
        'window as high as the screen', (tester) async {
      await _pump(tester);
      final close = tester.getRect(_button(WindowButton.close));
      await tester.tapAt(Offset(close.center.dx, 2));
      await tester.pump(_rest);
      expect(_methods(), isNot(contains('close')));
      await tester.tapAt(Offset(close.center.dx, 6));
      await tester.pump(_rest);
      expect(_methods(), contains('close'));

      await _doubleClick(tester, top);
      expect(_argumentsOf('maximize'), containsPair('vertically', true));
    }, variant: _onWindows);

    testWidgets('is the button\'s where the window fills the screen', (
      tester,
    ) async {
      await _pump(tester);
      for (final event in [kWindowEventMaximize, kWindowEventEnterFullScreen]) {
        _maximized = event == kWindowEventMaximize;
        _fullScreen = !_maximized;
        await _report(tester, event);
        await tester.pump(_rest);
        final mouse = await _mouseAtTop(tester);
        await tester.tapAt(
          Offset(tester.getRect(_button(WindowButton.close)).center.dx, 2),
        );
        await tester.pump(_rest);
        expect(_methods(), contains('close'), reason: event);
        await pull(tester, top);
        expect(_methods(), isNot(contains('startResizing')), reason: event);
        await mouse.removePointer();
      }
    }, variant: _onWindows);

    testWidgets('is the system\'s on Linux', (tester) async {
      await _pump(tester);
      await pull(tester, top);
      expect(_methods(), contains('startDragging'));
      expect(_methods(), isNot(contains('startResizing')));
    }, variant: _onLinux);
  });

  group('maximised:', () {
    testWidgets(
      'the middle one restores, at the same place, and there is no pin; both follow the window at once',
      (tester) async {
        await _pump(tester);
        await _mouseAtTop(tester);
        final place = tester.getRect(_button(WindowButton.maximize));
        expect(find.byMaterialTooltip('Maximize'), findsOneWidget);

        _maximized = true;
        await _report(tester, kWindowEventMaximize);
        await tester.pump();
        expect(find.byMaterialTooltip('Restore'), findsOneWidget);
        expect(tester.getRect(_button(WindowButton.maximize)), place);
        expect(_shown(), isNot(contains(WindowButton.pin)));
        await _press(tester, WindowButton.maximize);
        expect(_methods(), contains('unmaximize'));

        await _report(tester, kWindowEventUnmaximize);
        await tester.pump();
        expect(find.byMaterialTooltip('Maximize'), findsOneWidget);
        expect(_shown(), contains(WindowButton.pin));
        await tester.pump(_rest);
      },
      variant: _onBoth,
    );
  });

  group('the pin:', () {
    tearDown(() => debugWaylandSession = null);

    testWidgets('is a toggle that says how the window stands', (tester) async {
      final semantics = tester.ensureSemantics();
      try {
        await _pump(tester);
        await _mouseAtTop(tester);
        for (final isOn in [false, true]) {
          expect(
            tester.getSemantics(find.bySemanticsLabel('Stay on top')),
            isSemantics(
              label: 'Stay on top',
              hasToggledState: true,
              isToggled: isOn,
            ),
          );
          _calls.clear();
          await _press(tester, WindowButton.pin);
          expect(
            _argumentsOf('setAlwaysOnTop'),
            containsPair('isAlwaysOnTop', !isOn),
          );
        }
      } finally {
        semantics.dispose();
      }
    }, variant: _onWindows);

    testWidgets(
      'given a way to save it, it takes that and only looks at the window',
      (tester) async {
        var toggles = 0;
        await _pump(tester, onToggleAlwaysOnTop: () async => toggles++);
        await _mouseAtTop(tester);
        _calls.clear();
        await _press(tester, WindowButton.pin);
        expect(toggles, 1);
        expect(_methods(), isNot(contains('setAlwaysOnTop')));
        expect(_methods(), contains('isAlwaysOnTop'));
      },
      variant: _onWindows,
    );

    // Plan 1G's final wave, W3's D4: Wayland lets no client keep its window on
    // top.
    for (final isWayland in [true, false]) {
      testWidgets(
        isWayland ? 'not on Linux in a Wayland session' : 'on Linux under X11',
        (tester) async {
          debugWaylandSession = isWayland;
          await _pump(tester);
          await _mouseAtTop(tester);
          expect(_shown().contains(WindowButton.pin), !isWayland);
          expect(_shown(), contains(WindowButton.fullScreen));
        },
        variant: _onLinux,
      );
    }
  });

  group('in full screen:', () {
    Future<void> enter(WidgetTester tester) async {
      _fullScreen = true;
      await _report(tester, kWindowEventEnterFullScreen);
      await tester.pump(_rest);
    }

    testWidgets(
      'nothing shows at rest, and a rest of 300 ms at the very top brings the strip, with the button that leaves',
      (tester) async {
        await _pump(tester);
        await enter(tester);
        expect(_shown(), isEmpty);
        expect(_height(tester), 8);

        final mouse = await _mouse(tester, at: const Offset(700, 4));
        await tester.pump(const Duration(milliseconds: 290));
        expect(_shown(), isEmpty);
        await tester.pump(const Duration(milliseconds: 10));
        expect(_shown(), {WindowButton.fullScreen, ...WindowButton.always});
        expect(_height(tester), WindowStrip.here!.height);
        await tester.pumpAndSettle();
        expect(
          find.descendant(of: _strip, matching: find.byType(DecoratedBox)),
          findsOneWidget,
          reason: 'its own shade, over whatever the page shows',
        );
        await mouse.moveTo(_page);
        await tester.pump();
        expect(_shown(), isEmpty);

        await mouse.moveTo(const Offset(700, 4));
        await tester.pump(_rest);
        await tester.pumpAndSettle();
        _calls.clear();
        await _press(tester, WindowButton.fullScreen);
        expect(
          _argumentsOf('setFullScreen'),
          containsPair('isFullScreen', false),
        );
        expect(_height(tester), WindowStrip.here!.height);
        expect(_shown(), WindowButton.always);
      },
      variant: _onBoth,
    );

    testWidgets('the middle one and a double click leave it too', (
      tester,
    ) async {
      for (final byButton in [true, false]) {
        await _pump(tester);
        await enter(tester);
        final mouse = await _mouseAtTop(tester);
        expect(find.byMaterialTooltip('Restore'), findsOneWidget);
        _calls.clear();
        if (byButton) {
          await _press(tester, WindowButton.maximize);
        } else {
          await _doubleClick(tester, _bare);
        }
        expect(_fullScreen, isFalse);
        expect(_methods(), isNot(contains('maximize')));
        await mouse.moveTo(_page);
        await mouse.removePointer();
        await tester.pumpWidget(const SizedBox());
      }
    }, variant: _onWindows);

    testWidgets('it can\'t be dragged there', (tester) async {
      await _pump(tester);
      await enter(tester);
      await _mouseAtTop(tester);
      final drag = await tester.startGesture(_bare);
      await drag.moveBy(const Offset(40, 0));
      await drag.up();
      await tester.pump(_rest);
      expect(_methods(), isNot(contains('startDragging')));
    }, variant: _onWindows);

    testWidgets(
      'a mouse that only passes, or is still moving, brings nothing',
      (tester) async {
        await _pump(tester);
        await enter(tester);
        final mouse = await _mouse(tester, at: const Offset(700, 4));
        await tester.pump(const Duration(milliseconds: 200));
        await mouse.moveTo(const Offset(705, 4));
        await tester.pump(const Duration(milliseconds: 200));
        expect(_shown(), isEmpty, reason: 'the wait began again');
        await mouse.moveTo(const Offset(705, 60));
        await tester.pump(const Duration(seconds: 1));
        expect(_shown(), isEmpty);
      },
      variant: _onWindows,
    );

    // window_manager 0.5.2 on Windows reports full screen only for a window that
    // is maximised: from any other, neither the way in nor the way out.
    testWidgets(
      'a window that says nothing of it: the button brings it and F11 takes it back',
      (tester) async {
        await _pump(tester);
        final mouse = await _mouseAtTop(tester);
        await _press(tester, WindowButton.fullScreen);
        expect(_fullScreen, isTrue);
        expect(_shown(), isEmpty, reason: 'the mouse is still there');
        await mouse.moveTo(_page);
        await tester.sendKeyEvent(LogicalKeyboardKey.f11);
        await tester.pump(_rest);
        expect(_fullScreen, isFalse);
        expect(_shown(), WindowButton.always);
      },
      variant: _onWindows,
    );
  });

  group('the app below it:', () {
    late BuildContext inside;
    final page = Builder(
      builder: (context) {
        inside = context;
        // Both are read here, so that this builds again with either.
        MediaQuery.of(context);
        return const SizedBox.expand();
      },
    );

    testWidgets(
      'has the strip at its top as a phone has its status bar, and nothing in full screen',
      (tester) async {
        await _pump(tester, child: page);
        final height = WindowStrip.here?.height ?? 0;
        double toast() =>
            tester.widget<NfToastClearance>(find.byType(NfToastClearance)).top;
        expect(MediaQuery.paddingOf(inside).top, height);
        expect(MediaQuery.viewPaddingOf(inside).top, height);
        if (height > 0) expect(toast(), height);

        _fullScreen = true;
        await _report(tester, kWindowEventEnterFullScreen);
        // With the event, and not 150 ms after it.
        await tester.pump();
        expect(MediaQuery.paddingOf(inside).top, 0);
        expect(MediaQuery.viewPaddingOf(inside).top, 0);
        if (height > 0) expect(toast(), 0);
        await tester.pump(_rest);

        // The strip that a mouse brings lies over the page, which stays.
        await _mouseAtTop(tester);
        expect(MediaQuery.viewPaddingOf(inside).top, 0);
      },
      variant: const TargetPlatformVariant({
        TargetPlatform.windows,
        TargetPlatform.linux,
        TargetPlatform.macOS,
      }),
    );

    testWidgets('has it on top of what the system takes there', (tester) async {
      tester.view.padding = const FakeViewPadding(top: 10);
      tester.view.viewPadding = const FakeViewPadding(top: 10);
      addTearDown(tester.view.resetPadding);
      addTearDown(tester.view.resetViewPadding);
      await _pump(tester, child: page);
      expect(MediaQuery.paddingOf(inside).top, 42);
      expect(MediaQuery.viewPaddingOf(inside).top, 42);
    }, variant: _onWindows);

    testWidgets(
      'a page that takes the view\'s own media gets it too, and in full screen none',
      (tester) async {
        await _pump(
          tester,
          child: Builder(
            builder: (context) => MediaQuery.fromView(
              view: View.of(context),
              child: DesktopTitleBar.keptClear(child: page),
            ),
          ),
        );
        final height = WindowStrip.here?.height ?? 0;
        expect(MediaQuery.viewPaddingOf(inside).top, height);
        expect(MediaQuery.paddingOf(inside).top, height);
        _fullScreen = true;
        await _report(tester, kWindowEventEnterFullScreen);
        await tester.pump(_rest);
        expect(MediaQuery.viewPaddingOf(inside).top, 0);
      },
      variant: const TargetPlatformVariant({
        TargetPlatform.windows,
        TargetPlatform.linux,
        TargetPlatform.macOS,
      }),
    );

    testWidgets('is never built anew: numbers change, not the tree', (
      tester,
    ) async {
      final life = <String>[];
      await _pump(tester, child: _Life(life));
      for (final (isFull, event) in const [
        (true, kWindowEventEnterFullScreen),
        (false, kWindowEventLeaveFullScreen),
      ]) {
        _fullScreen = isFull;
        await _report(tester, event);
        await tester.pump(_rest);
        await _mouseAtTop(tester).then((mouse) => mouse.removePointer());
      }
      expect(life, ['made']);
    }, variant: _onWindows);
  });

  group('the line round the window:', () {
    tearDown(() => debugWindowsBuild = null);

    testWidgets(
      'stands on Linux and on Windows 10, and Windows 11 draws its own',
      (tester) async {
        for (final build in [19045, 22000]) {
          debugWindowsBuild = build;
          await _pump(tester);
          expect(
            _hasEdge(tester),
            defaultTargetPlatform == TargetPlatform.linux || build < 22000,
            reason: '$build',
          );
          await tester.pumpWidget(const SizedBox());
        }
      },
      variant: _onBoth,
    );

    testWidgets('not where the window fills the screen', (tester) async {
      await _pump(tester);
      for (final (event, isThere) in const [
        (kWindowEventMaximize, false),
        (kWindowEventUnmaximize, true),
        (kWindowEventEnterFullScreen, false),
        (kWindowEventLeaveFullScreen, true),
      ]) {
        _maximized = event == kWindowEventMaximize;
        _fullScreen = event == kWindowEventEnterFullScreen;
        await _report(tester, event);
        await tester.pump(_rest);
        expect(_hasEdge(tester), isThere, reason: event);
      }
    }, variant: _onLinux);
  });

  group('looks at the window:', () {
    testWidgets(
      'once when it is mounted and once for a burst of events, 150 ms after the last',
      (tester) async {
        Map<String, int> asked() => {
          for (final method in ['isMaximized', 'isFullScreen', 'isAlwaysOnTop'])
            method: _asked(method),
        };
        const once = {'isMaximized': 1, 'isFullScreen': 1, 'isAlwaysOnTop': 1};
        await _pump(tester);
        expect(asked(), once);

        _calls.clear();
        await _report(tester, kWindowEventMaximize);
        await tester.pump(const Duration(milliseconds: 100));
        await _report(tester, kWindowEventUnmaximize);
        await tester.pump(const Duration(milliseconds: 100));
        expect(_calls, isEmpty, reason: 'the second began the wait again');
        await tester.pump(const Duration(milliseconds: 60));
        expect(asked(), once);
      },
      variant: _onWindows,
    );

    testWidgets('what it then answers holds, whatever the event said', (
      tester,
    ) async {
      await _pump(tester);
      await _report(tester, kWindowEventMaximize);
      await tester.pump();
      expect(find.byMaterialTooltip('Restore'), findsOneWidget);
      await tester.pump(_rest);
      expect(find.byMaterialTooltip('Maximize'), findsOneWidget);
    }, variant: _onWindows);

    // 1E's e28: nothing awaits a look, so one that fails had no one to catch it.
    testWidgets('one that fails changes nothing, and says so', (tester) async {
      final said = <String?>[];
      // Put back inside the body: the test binding checks the debug variables
      // before the tear-downs run.
      final original = debugPrint;
      debugPrint = (message, {wrapWidth}) => said.add(message);
      try {
        _maximized = true;
        await _pump(tester);
        _answer((_) => throw PlatformException(code: 'gone'));
        await _report(tester, kWindowEventMaximize);
        await tester.pump(_rest);
        expect(tester.takeException(), isNull);
        expect(find.byMaterialTooltip('Restore'), findsOneWidget);
        expect(said, [
          'DesktopTitleBar: the look at the window failed: '
              'PlatformException(gone, null, null, null)',
        ]);
      } finally {
        debugPrint = original;
      }
    }, variant: _onWindows);
  });

  testWidgets(
    'a window manager that fails leaves every button and the free part doing nothing, and no error escapes',
    (tester) async {
      final said = <String?>[];
      final original = debugPrint;
      debugPrint = (message, {wrapWidth}) => said.add(message);
      try {
        _answer(
          (call) async => call.method.startsWith('is')
              ? false
              : throw PlatformException(code: 'failed'),
        );
        await _pump(tester);
        await _mouseAtTop(tester);
        for (final button in WindowButton.values) {
          await _press(tester, button);
        }
        final drag = await tester.startGesture(_bare);
        await drag.moveBy(const Offset(40, 0));
        await drag.up();
        await tester.pump(_rest);
        expect(tester.takeException(), isNull);
        for (final what in [
          'pin',
          'minimize',
          'maximize',
          'close',
          'dragging',
        ]) {
          expect(said.join('\n'), contains(what));
        }
        expect(loggedMessages(talker_api.LogLevel.warning), [
          'Full screen: the window did not follow (PlatformException)',
        ]);
      } finally {
        debugPrint = original;
      }
    },
    variant: _onWindows,
  );

  group('F11:', () {
    testWidgets(
      'enters full screen from a window and leaves it from full screen, on all three desktops',
      (tester) async {
        await _pump(tester);
        for (final (goes, event) in const [
          (true, kWindowEventEnterFullScreen),
          (false, kWindowEventLeaveFullScreen),
        ]) {
          _calls.clear();
          await tester.sendKeyEvent(LogicalKeyboardKey.f11);
          await tester.pump(_rest);
          expect(
            _argumentsOf('setFullScreen'),
            containsPair('isFullScreen', goes),
          );
          // A Mac's window is there once it says so.
          await _report(tester, event);
          await tester.pump(_rest);
        }
      },
      variant: const TargetPlatformVariant({
        TargetPlatform.windows,
        TargetPlatform.linux,
        TargetPlatform.macOS,
      }),
    );

    testWidgets(
      'pressed again while a Mac\'s window still goes, it leads back',
      (tester) async {
        List<Object?> asked() => [
          for (final call in _calls)
            if (call.method == 'setFullScreen')
              (call.arguments as Map<Object?, Object?>)['isFullScreen'],
        ];
        await _pump(tester);
        await tester.sendKeyEvent(LogicalKeyboardKey.f11);
        await tester.pump(_rest);
        await tester.sendKeyEvent(LogicalKeyboardKey.f11);
        await tester.pump(_rest);
        // AppKit would lose a second change on the way.
        expect(asked(), [true]);
        await _report(tester, kWindowEventEnterFullScreen);
        await tester.pump();
        expect(asked(), [true, false]);
        await _report(tester, kWindowEventLeaveFullScreen);
      },
      variant: TargetPlatformVariant.only(TargetPlatform.macOS),
    );

    testWidgets('toggles once for a press, however long the key is held', (
      tester,
    ) async {
      await _pump(tester);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.f11);
      await tester.sendKeyRepeatEvent(LogicalKeyboardKey.f11);
      await tester.sendKeyRepeatEvent(LogicalKeyboardKey.f11);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.f11);
      await tester.pump(_rest);
      expect(_asked('setFullScreen'), 1);
    }, variant: _onWindows);

    testWidgets(
      'is taken before any focus sees it, and any other key goes through',
      (tester) async {
        final seen = <LogicalKeyboardKey>[];
        await _pump(
          tester,
          child: Focus(
            autofocus: true,
            onKeyEvent: (_, event) {
              if (event is KeyDownEvent) seen.add(event.logicalKey);
              return KeyEventResult.ignored;
            },
            child: const SizedBox.expand(),
          ),
        );
        await tester.sendKeyEvent(LogicalKeyboardKey.keyA);
        await tester.sendKeyEvent(LogicalKeyboardKey.f11);
        await tester.pump(_rest);
        expect(seen, [LogicalKeyboardKey.keyA]);
        expect(_methods(), contains('setFullScreen'));
      },
      variant: _onWindows,
    );
  });

  testWidgets('macOS keeps its own title bar: there is no strip', (
    tester,
  ) async {
    await _pump(tester);
    expect(_strip, findsNothing);
    expect(_calls, isEmpty);
  }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));

  testWidgets(
    'on any other platform the child is alone, and F11 is nobody\'s',
    (tester) async {
      await _pump(tester);
      expect(_strip, findsNothing);
      await tester.sendKeyEvent(LogicalKeyboardKey.f11);
      await tester.pump(_rest);
      expect(_calls, isEmpty);
    },
    variant: const TargetPlatformVariant({
      TargetPlatform.android,
      TargetPlatform.iOS,
      TargetPlatform.fuchsia,
    }),
  );

  group('gone from the tree:', () {
    testWidgets(
      'it hears neither F11 nor the window, and what still waited is off',
      (tester) async {
        await _pump(tester);
        _fullScreen = true;
        await _report(tester, kWindowEventEnterFullScreen);
        await tester.pump(_rest);
        // A mouse that still rests, and a look that is still to come.
        await _mouse(tester, at: const Offset(700, 4));
        await _report(tester, kWindowEventMaximize);
        await tester.pumpWidget(const SizedBox.shrink());
        _calls.clear();
        await tester.sendKeyEvent(LogicalKeyboardKey.f11);
        await _report(tester, kWindowEventLeaveFullScreen);
        await tester.pump(_rest);
        expect(_calls, isEmpty);
        expect(tester.takeException(), isNull);
      },
      variant: _onWindows,
    );

    testWidgets('a look that is under way tells nobody when it ends', (
      tester,
    ) async {
      await _pump(tester);
      final answered = Completer<void>();
      _answer((call) async {
        if (call.method != 'isFullScreen') return false;
        await answered.future;
        return true;
      });
      await _report(tester, kWindowEventUnmaximize);
      await tester.pump(const Duration(milliseconds: 160));
      expect(_methods(), contains('isFullScreen'));
      await tester.pumpWidget(const SizedBox.shrink());
      // A state that is disposed must not notify.
      answered.complete();
      await tester.pump();
    }, variant: _onWindows);
  });

  testWidgets(
    'golden: at rest and with a mouse, on Windows and on Linux, and mirrored',
    (tester) async {
      // On Linux the pin comes with the mouse under X11 alone, whatever session
      // draws the pictures.
      debugWaylandSession = true;
      addTearDown(() => debugWaylandSession = null);
      // Half the page is white: what is read there is read anywhere.
      const page = Row(
        textDirection: TextDirection.ltr,
        children: [
          Expanded(child: ColoredBox(color: Color(0xFF000000))),
          Expanded(child: ColoredBox(color: Color(0xFF55606E))),
        ],
      );
      final system = defaultTargetPlatform.name;
      final mouse = await _mouse(tester);
      for (final (locale, name) in const [
        (Locale('en'), 'ltr'),
        (Locale('ar'), 'rtl'),
      ]) {
        await _pump(tester, locale: locale, reduceMotion: true, child: page);
        await mouse.moveTo(_page);
        await tester.pumpAndSettle();
        await expectLater(
          _strip,
          matchesGoldenFile('goldens/window_strip_${system}_$name.png'),
        );
        await mouse.moveTo(tester.getCenter(_button(WindowButton.close)));
        await tester.pump();
        await expectLater(
          _strip,
          matchesGoldenFile('goldens/window_strip_${system}_${name}_mouse.png'),
        );
      }
    },
    variant: _onBoth,
    skip: skipGoldens,
  );
}
