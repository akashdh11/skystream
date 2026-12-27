// The seek bar as a finger, a mouse, a remote and a screen reader find it.
import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart' show RendererBinding;
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart'
    hide MediaType;
import 'package:sky_player_platform_interface/testing.dart';
import 'package:sky_test/sky_test.dart' show skipGoldens;
import 'package:skystream/features/player/application/playback_notifier.dart';
import 'package:skystream/features/player/presentation/screen/seek_bar.dart';
import 'package:skystream/features/player/presentation/seek_bar_controller.dart';
import 'package:skystream/features/player/presentation/view_models/player_metrics.dart';
import 'package:skystream/features/player/presentation/view_models/player_seek_bar.dart';
import 'package:skystream/features/skip/data/skip_service.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

import '../../../support/app_golden.dart' show loadAppTestFonts;
import '../support/finger.dart';

const _hour = Duration(hours: 1);

const _phone = PlayerMetrics(device: DeviceClass.phone, window: Size(844, 390));
const _desktop = PlayerMetrics(
  device: DeviceClass.desktop,
  window: Size(1440, 810),
);
const _tv = PlayerMetrics(device: DeviceClass.tv, window: Size(960, 540));

final _bar = find.byType(SeekBar);

/// Where [place] is on the screen, 0 at the start of the line and 1 at its end.
Offset _at(double place, [PlayerMetrics metrics = _phone]) => Offset(
  metrics.seekTrack.left + place * metrics.seekTrack.width,
  metrics.seekTrack.center.dy,
);

/// The bar at its place in the window, and the steps it asked for. The keys it
/// had no use for come into [leftOver].
Future<List<Duration>> _show(
  WidgetTester tester,
  SeekBarController bar, {
  PlayerMetrics metrics = _phone,
  FocusNode? focus,
  List<LogicalKeyboardKey>? leftOver,
  bool timed = false,
  Locale locale = const Locale('en'),
  Color behind = const Color(0xFF000000),
}) async {
  tester.view
    ..physicalSize = metrics.window
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final steps = <Duration>[];
  await tester.pumpWidget(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      locale: locale,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: ColoredBox(
        color: behind,
        child: Stack(
          children: [
            Positioned.fromRect(
              rect: metrics.seekTarget,
              child: Focus(
                canRequestFocus: false,
                includeSemantics: false,
                onKeyEvent: (_, event) {
                  if (event is KeyDownEvent) leftOver?.add(event.logicalKey);
                  return KeyEventResult.ignored;
                },
                child: SeekBar(
                  controller: bar,
                  metrics: metrics,
                  focusNode: focus,
                  timed: timed,
                  onStep: steps.add,
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
  await tester.pump();
  return steps;
}

/// A film of an hour, or a live stream, on an engine of the port. Paused, so no
/// clock runs unless a test moves it.
class _Port {
  _Port({
    SeekFacts facts = const SeekFacts(device: DeviceClass.phone),
    EngineCapabilities? capabilities,
    Duration position = const Duration(minutes: 30),
    Duration? window,
    ValueListenable<double>? loaded,
  }) : engine = FakePlayerEngine(
         capabilities:
             capabilities ??
             FakePlayerEngine.everything.copyWith(
               scrubbing: false,
               seekPreviews: false,
             ),
       ) {
    playback = PlaybackNotifier(engine);
    bar = SeekBarController(playback, facts: facts, bufferedFraction: loaded);
    unawaited(engine.configure(const EngineOptions(seekPreviews: true)));
    engine.emit(
      PlayerSnapshot(
        state: PlaybackState.ready,
        paused: true,
        clock: PlaybackClock.zero.stoppedAt(position),
        duration: _hour,
        isLive: facts.live,
        isSeekable: true,
        seekableStart: window == null ? null : Duration.zero,
        seekableEnd: window,
      ),
    );
    engine.calls.clear();
  }

  final FakePlayerEngine engine;
  late final PlaybackNotifier playback;
  late final SeekBarController bar;

  /// The engine reports that it is at [position].
  Future<void> tick(WidgetTester tester, Duration position) async {
    engine.emit(
      engine.current.copyWith(clock: engine.current.clock.stoppedAt(position)),
    );
    await tester.idle();
    await tester.pump();
  }

  /// In the body of a test, not after it: a timer that is left then is an error.
  Future<void> dispose(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    bar.dispose();
    playback.dispose();
    await engine.dispose();
  }
}

/// What the render objects under [_bar] paint is asked of the first one that
/// draws the line.
RenderObject _drawing(WidgetTester tester) => tester.renderObject(
  find
      .descendant(
        of: _bar,
        matching: find.byElementPredicate(
          (element) => element.renderObject?.isRepaintBoundary ?? false,
        ),
      )
      .last,
);

SemanticsData _slider(WidgetTester tester) =>
    tester.getSemantics(_bar).getSemanticsData();

void main() {
  group('a finger', () {
    testWidgets('that taps seeks there, when it lifts', (tester) async {
      final port = _Port();
      await _show(tester, port.bar);
      final finger = await tester.startGesture(_at(0.25));
      await tester.pump(const Duration(milliseconds: 200));
      expect(port.engine.calls, isEmpty);
      await finger.up();
      await tester.pump();
      expect(port.engine.calls, ['seek:900000']);
      await port.dispose(tester);
    });

    testWidgets('leaves no line of a mouse where it has tapped', (
      tester,
    ) async {
      final port = _Port();
      await _show(tester, port.bar);
      final line = Rect.fromCenter(
        center: _at(0.25),
        width: _phone.pointerLine,
        height: _phone.trackAimed,
      );
      await fingerMovesOverTo(tester, _at(0.25));
      await tester.tapAt(_at(0.25));
      await tester.pump();
      expect(port.engine.calls, ['seek:900000']);
      expect(_drawing(tester), isNot(_paintsAt(line)));
      await port.dispose(tester);
    });

    testWidgets('that rests, drags and lifts seeks once, where it lifts', (
      tester,
    ) async {
      final port = _Port();
      await _show(tester, port.bar);
      final finger = await tester.startGesture(_at(0.25));
      await tester.pump(const Duration(milliseconds: 200));
      for (final place in [0.3, 0.5, 0.75]) {
        await finger.moveTo(_at(place));
        await tester.pump();
      }
      expect(port.bar.value.scrub.on, isTrue);
      expect(port.bar.value.position.inMinutes, 45);
      expect(port.engine.calls, isEmpty);
      await finger.up();
      await tester.pump();
      expect(port.engine.calls, ['seek:2700000']);
      expect(port.bar.value.scrub.on, isFalse);
      await port.dispose(tester);
    });

    testWidgets('that the system takes away seeks nowhere', (tester) async {
      final port = _Port();
      await _show(tester, port.bar);
      final finger = await tester.startGesture(_at(0.25));
      await finger.moveTo(_at(0.5));
      await finger.moveTo(_at(0.75));
      await tester.pump();
      expect(port.bar.value.scrub.on, isTrue);
      await finger.cancel();
      await tester.pump(const Duration(seconds: 1));
      expect(port.engine.calls, isEmpty);
      expect(port.bar.value.scrub.on, isFalse);
      expect(port.bar.value.position.inMinutes, 30);
      await port.dispose(tester);
    });

    // The lock takes the bars away under a finger. The clock listens too.
    testWidgets('under which the bar goes leaves no drag behind', (
      tester,
    ) async {
      final port = _Port();
      await _show(tester, port.bar);
      var told = 0;
      port.bar.addListener(() => told++);
      final finger = await tester.startGesture(_at(0.25));
      await finger.moveTo(_at(0.5));
      await finger.moveTo(_at(0.75));
      await tester.pump();
      told = 0;
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
      expect(port.bar.value.scrub.on, isFalse);
      expect(told, 1);
      await finger.up();
      expect(port.engine.calls, isEmpty);
      await port.dispose(tester);
    });

    testWidgets('has 48 dp to hit, the ends of the line too', (tester) async {
      final port = _Port();
      await _show(tester, port.bar);
      expect(tester.getSize(_bar).height, 48);
      final target = tester.getRect(_bar);
      await tester.tapAt(target.topLeft + const Offset(1, 1));
      await tester.pump();
      await tester.tapAt(target.bottomRight - const Offset(1, 1));
      await tester.pump();
      expect(port.engine.calls, ['seek:0', 'seek:3600000']);
      await port.dispose(tester);
    });

    testWidgets('sees the film over the thumb', (tester) async {
      final port = _Port(capabilities: FakePlayerEngine.everything);
      final bytes = await _pixels(tester);
      port.engine.pictureAt = (_) => bytes;
      await _show(tester, port.bar);
      final finger = await tester.startGesture(_at(0.25));
      await finger.moveTo(_at(0.5));
      await finger.moveTo(_at(0.75));
      await tester.pump();
      expect(port.engine.calls.first, endsWith(':240'));
      expect(_drawing(tester), isNot(paints..something(_isImage)));
      await _decoded(tester);
      expect(_drawing(tester), paints..something(_isImage));
      await finger.up();
      await tester.pump();
      expect(_drawing(tester), isNot(paints..something(_isImage)));
      await port.dispose(tester);
    });
  });

  group('a mouse', () {
    testWidgets('that moves over the bar moves the line and builds nothing', (
      tester,
    ) async {
      final port = _Port();
      await _show(tester, port.bar, metrics: _desktop);
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: Offset.zero);
      addTearDown(mouse.removePointer);
      Rect line(double place) => Rect.fromCenter(
        center: Offset(_at(place, _desktop).dx, _desktop.seekTrack.center.dy),
        width: _desktop.pointerLine,
        height: _desktop.trackAimed,
      );
      expect(_drawing(tester), isNot(paints..rect(rect: line(0.25))));

      await mouse.moveTo(_at(0.25, _desktop));
      await tester.pump();
      expect(_drawing(tester), _paintsAt(line(0.25)));
      final built = _countBuilds();
      await mouse.moveTo(_at(0.5, _desktop));
      await tester.pump();
      expect(_drawing(tester), _paintsAt(line(0.5)));
      expect(built(), isEmpty);
      expect(
        RendererBinding.instance.mouseTracker.debugDeviceActiveCursor(1),
        SystemMouseCursors.click,
      );
      expect(port.engine.calls, isEmpty);

      await mouse.moveTo(Offset.zero);
      await tester.pump();
      expect(_drawing(tester), isNot(_paintsAt(line(0.5))));
      await port.dispose(tester);
    });

    testWidgets('that clicks seeks there, and one that drags seeks once', (
      tester,
    ) async {
      final port = _Port(facts: const SeekFacts(device: DeviceClass.desktop));
      await _show(tester, port.bar, metrics: _desktop);
      await tester.tapAt(_at(0.25, _desktop), kind: PointerDeviceKind.mouse);
      await tester.pump();
      expect(port.engine.calls, ['seek:900000']);
      port.engine.calls.clear();
      final mouse = await tester.startGesture(
        _at(0.25, _desktop),
        kind: PointerDeviceKind.mouse,
      );
      await mouse.moveTo(_at(0.4, _desktop));
      await mouse.moveTo(_at(0.5, _desktop));
      await tester.pump();
      expect(port.bar.value.position.inMinutes, 30);
      await mouse.up();
      await tester.pump();
      expect(port.engine.calls, ['seek:1800000']);
      await port.dispose(tester);
    });

    testWidgets('its wheel asks for steps: up and right are forward', (
      tester,
    ) async {
      final port = _Port();
      final steps = await _show(tester, port.bar, metrics: _desktop);
      final mouse = TestPointer(1, PointerDeviceKind.mouse)
        ..hover(_at(0.5, _desktop));
      const notches = [
        Offset(0, -20),
        Offset(0, 20),
        Offset(20, 0),
        Offset(-20, 0),
      ];
      for (final notch in notches) {
        await tester.sendEventToBinding(mouse.scroll(notch));
      }
      const step = Duration(seconds: 10);
      expect(steps, [step, -step, step, -step]);
      await port.dispose(tester);
    });
  });

  group('the focus', () {
    testWidgets('of a keyboard or a remote shows a ring, and the arrows step', (
      tester,
    ) async {
      _steering(tester);
      final port = _Port(
        facts: const SeekFacts(
          device: DeviceClass.tv,
          step: Duration(seconds: 45),
        ),
      );
      final focus = FocusNode();
      addTearDown(focus.dispose);
      final leftOver = <LogicalKeyboardKey>[];
      final steps = await _show(
        tester,
        port.bar,
        metrics: _tv,
        focus: focus,
        leftOver: leftOver,
      );
      expect(_drawing(tester), isNot(paints..circle()));
      await _focus(tester, focus);
      expect(_drawing(tester), paints..circle(radius: 9 + 2 + 3));

      await tester.sendKeyDownEvent(LogicalKeyboardKey.arrowRight);
      await tester.sendKeyRepeatEvent(LogicalKeyboardKey.arrowRight);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.arrowRight);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      const step = Duration(seconds: 45);
      expect(steps, [step, step, -step]);

      // At the end there is no step left, and the arrow is still the bar's: it
      // must not take the focus elsewhere.
      await port.tick(tester, _hour);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      expect(leftOver, isEmpty);
      // Up and Down are the way out, and Shift makes it another shortcut.
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      expect(leftOver, [
        LogicalKeyboardKey.arrowUp,
        LogicalKeyboardKey.shiftLeft,
        LogicalKeyboardKey.arrowLeft,
      ]);
      expect(steps, hasLength(3));
      await port.dispose(tester);
    });

    testWidgets('is not shown under a finger', (tester) async {
      final port = _Port();
      final focus = FocusNode();
      addTearDown(focus.dispose);
      await _show(tester, port.bar, focus: focus);
      await _focus(tester, focus);
      expect(focus.hasFocus, isTrue);
      expect(_drawing(tester), isNot(paints..circle()));
      await port.dispose(tester);
    });

    testWidgets('finds the bar once there is something to seek in', (
      tester,
    ) async {
      final port = _Port();
      final focus = FocusNode();
      addTearDown(focus.dispose);
      port.engine.emit(port.engine.current.copyWith(duration: Duration.zero));
      await _show(tester, port.bar, focus: focus);
      expect(focus.canRequestFocus, isFalse);
      expect(focus.skipTraversal, isTrue);
      port.engine.emit(port.engine.current.copyWith(duration: _hour));
      await tester.pump();
      await tester.pump();
      expect(focus.canRequestFocus, isTrue);
      expect(focus.skipTraversal, isFalse);
      await port.dispose(tester);
    });
  });

  // A film plays for hours, on a TV that has little to spare.
  testWidgets('a tick paints the bar anew and builds nothing', (tester) async {
    final semantics = tester.ensureSemantics();
    final port = _Port();
    await _show(tester, port.bar);
    expect(_slider(tester).value, '30 minutes of 1 hour');
    final built = _countBuilds();
    final box = _drawing(tester);
    expect(box.debugNeedsPaint, isFalse);
    port.engine.emit(
      port.engine.current.copyWith(
        clock: port.engine.current.clock.stoppedAt(const Duration(minutes: 45)),
      ),
    );
    await tester.idle();
    expect(box.debugNeedsPaint, isTrue);
    await tester.pump();
    expect(built(), isEmpty);
    // The line is played as far as the film is, and a screen reader hears it.
    final track = _phone.seekTrack;
    expect(
      box,
      _paintsAt(
        Rect.fromLTWH(track.left, track.top, track.width * 0.75, track.height),
      ),
    );
    expect(_slider(tester).value, '45 minutes of 1 hour');

    // Gone from the screen, it is told of nothing.
    await tester.pumpWidget(const SizedBox());
    await port.tick(tester, const Duration(minutes: 46));
    expect(tester.takeException(), isNull);
    semantics.dispose();
    await port.dispose(tester);
  });

  group('a screen reader', () {
    testWidgets('finds a slider with a time, and moves it by a step', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      final port = _Port(position: const Duration(seconds: 30));
      final steps = await _show(tester, port.bar);
      final slider = _slider(tester);
      expect(slider.flagsCollection.isSlider, isTrue);
      expect(slider.label, 'Seek bar');
      expect(slider.value, '30 seconds of 1 hour');
      expect(slider.increasedValue, '40 seconds of 1 hour');
      expect(slider.decreasedValue, '20 seconds of 1 hour');
      final node = tester.getSemantics(_bar);
      node.owner!
        ..performAction(node.id, SemanticsAction.increase)
        ..performAction(node.id, SemanticsAction.decrease);
      const step = Duration(seconds: 10);
      expect(steps, [step, -step]);
      semantics.dispose();
      await port.dispose(tester);
    });

    testWidgets('is offered no step where there is none', (tester) async {
      final semantics = tester.ensureSemantics();
      final port = _Port(position: Duration.zero);
      await _show(tester, port.bar);
      expect(_slider(tester).hasAction(SemanticsAction.decrease), isFalse);
      expect(_slider(tester).hasAction(SemanticsAction.increase), isTrue);
      await port.tick(tester, _hour);
      expect(_slider(tester).hasAction(SemanticsAction.decrease), isTrue);
      expect(_slider(tester).hasAction(SemanticsAction.increase), isFalse);
      semantics.dispose();
      await port.dispose(tester);
    });
  });

  testWidgets('a live stream without a window takes no seek from anything', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    final port = _Port(
      facts: const SeekFacts(device: DeviceClass.phone, live: true),
      capabilities: FakePlayerEngine.everything,
    );
    final focus = FocusNode();
    addTearDown(focus.dispose);
    final steps = await _show(tester, port.bar, focus: focus);
    await tester.tapAt(_at(0.5));
    await tester.dragFrom(_at(0.2), const Offset(200, 0));
    final mouse = TestPointer(1, PointerDeviceKind.mouse);
    await tester.sendEventToBinding(mouse.hover(_at(0.5)));
    await tester.sendEventToBinding(mouse.scroll(const Offset(0, -20)));
    await _focus(tester, focus);
    expect(focus.hasFocus, isFalse);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    final slider = _slider(tester);
    expect(slider.flagsCollection.isSlider, isFalse);
    expect(slider.hasAction(SemanticsAction.increase), isFalse);
    expect(slider.hasAction(SemanticsAction.decrease), isFalse);
    await tester.pump(const Duration(seconds: 1));
    expect(port.engine.calls, isEmpty);
    expect(steps, isEmpty);
    // The line alone: nothing is played of it, and no thumb is on it.
    expect(_drawing(tester), paintsExactlyCountTimes(#drawRRect, 1));
    expect(_drawing(tester), paintsExactlyCountTimes(#drawRect, 0));
    semantics.dispose();
    await port.dispose(tester);
  });

  testWidgets('Arabic leaves it as it is', (tester) async {
    final port = _Port(position: const Duration(minutes: 15));
    final steps = await _show(tester, port.bar, locale: const Locale('ar'));
    expect(Directionality.of(tester.element(_bar)), TextDirection.rtl);
    final track = _phone.seekTrack;
    expect(
      _drawing(tester),
      _paintsAt(
        Rect.fromLTWH(track.left, track.top, track.width / 4, track.height),
      ),
    );
    await tester.tapAt(_at(0.75));
    await tester.pump();
    expect(port.engine.calls, ['seek:2700000']);
    await tester.sendEventToBinding(
      (TestPointer(
        1,
        PointerDeviceKind.mouse,
      )..hover(_at(0.5))).scroll(const Offset(20, 0)),
    );
    expect(steps, [const Duration(seconds: 10)]);
    await port.dispose(tester);
  });

  testWidgets('another film\'s bar takes over: the old one says no more', (
    tester,
  ) async {
    final first = _Port(), second = _Port(position: Duration.zero);
    await _show(tester, first.bar);
    final finger = await tester.startGesture(_at(0.25));
    await finger.moveTo(_at(0.5));
    await finger.moveTo(_at(0.75));
    await tester.pump();
    await _show(tester, second.bar);
    expect(first.bar.value.scrub.on, isFalse);
    await finger.moveTo(_at(0.9));
    await finger.up();
    await tester.pump();
    expect(first.engine.calls, isEmpty);
    expect(second.engine.calls, isEmpty);

    final box = _drawing(tester);
    first.engine.emit(first.engine.current.copyWith(duration: _hour * 2));
    await tester.idle();
    expect(box.debugNeedsPaint, isFalse);
    await second.dispose(tester);
    await first.dispose(tester);
  });

  group('golden', () {
    setUpAll(loadAppTestFonts);

    final segments = [
      SkipSegment(startTime: 0, endTime: 105, type: SkipType.intro),
      SkipSegment(startTime: 3312, endTime: 3600, type: SkipType.outro),
    ];
    final loaded = ValueNotifier(0.8);
    tearDownAll(loaded.dispose);

    _Port film(PlayerMetrics metrics, {EngineCapabilities? capabilities}) =>
        _Port(
          facts: SeekFacts(device: metrics.device, segments: segments),
          capabilities: capabilities,
          loaded: loaded,
        );

    for (final (device, metrics) in const [
      ('phone', _phone),
      ('desktop', _desktop),
      ('tv', _tv),
    ]) {
      // On grey, as over a bright picture that the bars' scrim darkens.
      testWidgets('golden: seek bar, $device, at rest', (tester) async {
        final port = film(metrics);
        await _show(
          tester,
          port.bar,
          metrics: metrics,
          behind: const Color(0xFF404040),
        );
        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile('goldens/seek_bar_${device}_rest.png'),
        );
        await port.dispose(tester);
      }, skip: skipGoldens);

      testWidgets('golden: seek bar, $device, with the focus', (tester) async {
        _steering(tester);
        final port = film(metrics);
        final focus = FocusNode();
        addTearDown(focus.dispose);
        await _show(tester, port.bar, metrics: metrics, focus: focus);
        await _focus(tester, focus);
        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile('goldens/seek_bar_${device}_focus.png'),
        );
        await port.dispose(tester);
      }, skip: skipGoldens);
    }

    testWidgets('golden: seek bar, phone, dragged', (tester) async {
      final port = film(_phone);
      await _show(tester, port.bar);
      final finger = await tester.startGesture(_at(0.5));
      await finger.moveTo(_at(0.6));
      await finger.moveTo(_at(0.75));
      await tester.pump();
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/seek_bar_phone_dragged.png'),
      );
      await finger.cancel();
      await port.dispose(tester);
    }, skip: skipGoldens);

    for (final (name, end) in const [('new', 0.75), ('old', 0.98)]) {
      testWidgets('golden: seek bar, phone, dragged, with a picture, $name', (
        tester,
      ) async {
        final port = film(_phone, capabilities: FakePlayerEngine.everything);
        final bytes = await _pixels(tester);
        port.engine.pictureAt = (of) => of.inMinutes == 45 ? bytes : null;
        await _show(tester, port.bar);
        final finger = await tester.startGesture(_at(0.5));
        await finger.moveTo(_at(0.6));
        await finger.moveTo(_at(0.75));
        await tester.pump();
        await _decoded(tester);
        await finger.moveTo(_at(end));
        await tester.pump();
        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile('goldens/seek_bar_phone_picture_$name.png'),
        );
        await finger.cancel();
        await port.dispose(tester);
      }, skip: skipGoldens);
    }

    testWidgets('golden: seek bar, desktop, under a mouse', (tester) async {
      final port = film(_desktop);
      await _show(tester, port.bar, metrics: _desktop);
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: _at(0.18, _desktop));
      addTearDown(mouse.removePointer);
      await tester.pump();
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/seek_bar_desktop_mouse.png'),
      );
      await port.dispose(tester);
    }, skip: skipGoldens);

    testWidgets('golden: seek bar, tv, alone while a remote seeks', (
      tester,
    ) async {
      final port = film(_tv);
      await _show(tester, port.bar, metrics: _tv, timed: true);
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/seek_bar_tv_alone.png'),
      );
      await port.dispose(tester);
    }, skip: skipGoldens);

    for (final (name, window) in const [
      ('window', Duration(minutes: 20)),
      ('channel', null),
    ]) {
      testWidgets('golden: seek bar, phone, live, $name', (tester) async {
        final port = _Port(
          facts: const SeekFacts(device: DeviceClass.phone, live: true),
          position: const Duration(minutes: 15),
          window: window,
        );
        await _show(tester, port.bar, timed: true);
        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile('goldens/seek_bar_phone_live_$name.png'),
        );
        await port.dispose(tester);
      }, skip: skipGoldens);
    }

    testWidgets('golden: seek bar, phone, Arabic', (tester) async {
      final port = film(_phone);
      await _show(tester, port.bar, locale: const Locale('ar'), timed: true);
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/seek_bar_phone_rtl.png'),
      );
      await port.dispose(tester);
    }, skip: skipGoldens);
  });
}

Future<void> _focus(WidgetTester tester, FocusNode node) async {
  node.requestFocus();
  await tester.idle();
  await tester.pump();
}

/// Something that isn't a touch was pressed last, so focus shows.
void _steering(WidgetTester tester) {
  FocusManager.instance.highlightStrategy =
      FocusHighlightStrategy.alwaysTraditional;
  addTearDown(
    () => FocusManager.instance.highlightStrategy =
        FocusHighlightStrategy.automatic,
  );
}

/// The widgets that are built from now on, by the function it returns.
List<Type> Function() _countBuilds() {
  final built = <Type>[];
  debugOnRebuildDirtyWidget = (element, _) =>
      built.add(element.widget.runtimeType);
  addTearDown(() => debugOnRebuildDirtyWidget = null);
  return () {
    debugOnRebuildDirtyWidget = null;
    return built;
  };
}

bool _isImage(Symbol method, List<Object?> arguments) =>
    method == #drawImageRect;

/// A rectangle at [rect], give or take what a double loses.
PaintPattern _paintsAt(Rect rect) => paints
  ..something(
    (method, arguments) =>
        method == #drawRect &&
        rectMoreOrLessEquals(rect, epsilon: 0.01).matches(arguments[0], {}),
  );

/// A picture of 16 : 9, as an engine gives it.
Future<Uint8List> _pixels(WidgetTester tester) async =>
    (await tester.runAsync(() async {
      final recorder = ui.PictureRecorder();
      Canvas(recorder)
        ..drawColor(const Color(0xFF3B6EA8), BlendMode.src)
        ..drawCircle(
          const Offset(16, 9),
          6,
          Paint()..color = const Color(0xFFFFD27F),
        );
      final image = await recorder.endRecording().toImage(32, 18);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      return bytes!.buffer.asUint8List();
    }))!;

/// Lets the engine's other threads read a picture that has come.
Future<void> _decoded(WidgetTester tester) async {
  for (var i = 0; i < 100; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
    await tester.pump();
    if (_isPictured(tester)) return;
  }
  fail('no picture after a second');
}

bool _isPictured(WidgetTester tester) =>
    ((paints..something(_isImage)) as Matcher).matches(
      _drawing(tester),
      <dynamic, dynamic>{},
    );
