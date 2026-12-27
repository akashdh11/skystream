// What a finger, a mouse and a trackpad do on the picture, with an engine of
// the port under it.
import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';
import 'package:sky_player_platform_interface/testing.dart';
import 'package:skystream/features/player/application/playback_notifier.dart';
import 'package:skystream/features/player/application/player_ui_controller.dart';
import 'package:skystream/features/player/application/volume_controller.dart';
import 'package:skystream/features/player/data/player_brightness.dart';
import 'package:skystream/features/player/domain/volume_routing.dart';
import 'package:skystream/features/player/presentation/input/level_swipe.dart';
import 'package:skystream/features/player/presentation/input/player_focus.dart';
import 'package:skystream/features/player/presentation/input/player_gestures.dart';
import 'package:skystream/features/player/presentation/input/player_input.dart';
import 'package:skystream/features/player/presentation/input/player_readout.dart';
import 'package:skystream/features/player/presentation/input/seek_steps.dart';
import 'package:skystream/features/player/presentation/input/speed_hold.dart';
import 'package:skystream/features/player/presentation/seek_bar_controller.dart';
import 'package:skystream/features/player/presentation/view_models/player_metrics.dart';
import 'package:skystream/features/player/presentation/view_models/player_seek_bar.dart';
import 'package:skystream/features/settings/presentation/player_settings_provider.dart'
    show PlayerGesture;
import 'package:skystream/l10n/generated/app_localizations.dart';

import '../../support/finger.dart';

const _window = Size(800, 400);
const _leftHalf = Offset(200, 200);
const _rightHalf = Offset(600, 200);

class _Commands implements PlayerCommands {
  final said = <String>[];

  @override
  void togglePlay() => said.add('toggle');
  @override
  void toggleFullscreen() => said.add('fullscreen');
  @override
  SaidFit? fill({required bool all}) {
    said.add(all ? 'all' : 'fill');
    return SaidFit(all ? VideoFit.fit : VideoFit.crop);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw StateError('no gesture asks for ${invocation.memberName}');
}

class _Brightness implements PlayerBrightness {
  final set_ = <double>[];
  int resets = 0;
  double? now = 0.4;

  /// Holds [read] back until it completes.
  Completer<void>? gate;

  @override
  Future<double?> read() async {
    await gate?.future;
    return now;
  }

  @override
  void set(double level) => set_.add(level);
  @override
  void reset() => resets++;
}

/// A film of an hour that stands at half past, 800 by 400.
class _Picture {
  _Picture({
    this.switches = (
      left: PlayerGesture.brightness,
      right: PlayerGesture.volume,
      doubleTap: true,
      swipeSeek: true,
    ),
    this.volume = 50,
    this.playing = true,
    this.live = false,
    Duration? window,
  }) {
    seekBar = SeekBarController(
      playback,
      facts: SeekFacts(device: DeviceClass.phone, live: live),
    );
    input = PlayerInput(
      playback: playback,
      ui: ui,
      focus: PlayerFocus(),
      steps: SeekSteps(seekBar, readout),
      volume: volumes,
      hold: SpeedHold(playback, readout, hasOwnSpeed: () => live),
      commands: commands,
    );
    levels = LevelSwipe(
      volume: volumes,
      brightness: brightness,
      readout: readout,
      maxVolume: () => 200,
      kept: ui.kept,
    );
    ui.kept.screen(() => brightness);
    engine.emit(
      PlayerSnapshot(
        state: PlaybackState.ready,
        paused: !playing,
        clock: PlaybackClock.zero.stoppedAt(const Duration(minutes: 30)),
        duration: live ? Duration.zero : const Duration(hours: 1),
        isLive: live,
        isSeekable: !live || window != null,
        seekableStart: window == null ? null : Duration.zero,
        seekableEnd: window,
      ),
    );
  }

  final GestureSwitches switches;
  int volume;
  final bool playing;
  final bool live;
  final engine = FakePlayerEngine();
  late final playback = PlaybackNotifier(engine);
  late final ui = PlayerUiController(
    isPlaying: () => playing,
    isWaiting: () => false,
  );
  final readout = PlayerReadout();
  final commands = _Commands();
  final brightness = _Brightness();
  late final volumes = VolumeController(
    routing: () => VolumeRouting.engineOnly,
    maxVolume: () => 200,
    engineVolume: () => volume,
    setEngineVolume: (percent) async => volume = percent,
    systemFactory: () => throw StateError('the engine has the volume here'),
  );
  late final SeekBarController seekBar;
  late final PlayerInput input;
  late final LevelSwipe levels;

  bool get controls => ui.chrome.value;
  PlayerSaid? get said => readout.value;
  List<String> get seeks => [
    for (final call in engine.calls)
      if (call.startsWith('seek:')) call.substring(5),
  ];
  List<String> get rates => [
    for (final call in engine.calls)
      if (call.startsWith('rate:')) call.substring(5),
  ];

  Future<void> show(
    WidgetTester tester, {
    bool controls = false,
    EdgeInsets system = EdgeInsets.zero,
  }) async {
    tester.view
      ..physicalSize = _window
      ..devicePixelRatio = 1
      ..systemGestureInsets = FakeViewPadding(
        left: system.left,
        top: system.top,
        right: system.right,
        bottom: system.bottom,
      );
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: PlayerGestures(
          input: input,
          levels: levels,
          switches: switches,
          child: const SizedBox.expand(),
        ),
      ),
    );
    await tester.pump();
    if (!controls) ui.chrome.toggle();
    await tester.pump();
    engine.calls.clear();
  }

  Future<void> tap(WidgetTester tester, Offset at) async {
    await tester.tapAt(at);
    await tester.pump(const Duration(milliseconds: 60));
  }

  Future<TestGesture> mouse(WidgetTester tester, Offset at) async {
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: at);
    addTearDown(mouse.removePointer);
    await tester.pump();
    return mouse;
  }

  Future<void> click(WidgetTester tester, TestGesture mouse, Offset at) async {
    await mouse.down(at);
    await mouse.up();
    await tester.pump(const Duration(milliseconds: 60));
  }

  /// A drag in ten pieces after the few pixels that make it one, which it loses.
  Future<TestGesture> drag(
    WidgetTester tester,
    Offset from,
    Offset by, {
    bool lift = true,
  }) async {
    final finger = await tester.startGesture(from);
    final slop = by / by.distance * (kTouchSlop + 1);
    await finger.moveBy(slop);
    await tester.pump();
    for (var i = 0; i < 10; i++) {
      await finger.moveBy(by / 10);
    }
    await tester.pump();
    if (lift) {
      await finger.up();
      await tester.pump();
    }
    return finger;
  }

  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    levels.dispose();
    input.dispose();
    ui.dispose();
    seekBar.dispose();
    readout.dispose();
    playback.dispose();
    await engine.dispose();
  }
}

void _test(
  String name,
  _Picture Function() make,
  Future<void> Function(WidgetTester tester, _Picture picture) body,
) => testWidgets(name, (tester) async {
  final picture = make();
  await body(tester, picture);
  await picture.close(tester);
});

GestureSwitches _switches({
  PlayerGesture left = PlayerGesture.brightness,
  PlayerGesture right = PlayerGesture.volume,
  bool doubleTap = true,
  bool swipeSeek = true,
}) => (left: left, right: right, doubleTap: doubleTap, swipeSeek: swipeSeek);

void main() {
  group('a finger', () {
    _test(
      'taps once for the controls, and once more to hide them',
      _Picture.new,
      (tester, picture) async {
        await picture.show(tester);
        await picture.tap(tester, _leftHalf);
        expect(picture.controls, isFalse, reason: 'a second tap may follow');
        await tester.pump(kDoubleTapTimeout);
        expect(picture.controls, isTrue);

        await picture.tap(tester, _leftHalf);
        await tester.pump(kDoubleTapTimeout);
        expect(picture.controls, isFalse);
        expect(picture.commands.said, isEmpty);
        expect(picture.seeks, isEmpty);
      },
    );

    _test(
      'taps twice on a half for a step, and each tap after that is one more',
      _Picture.new,
      (tester, picture) async {
        await picture.show(tester);
        await picture.tap(tester, _rightHalf);
        // Not on the same spot.
        await picture.tap(tester, _rightHalf + const Offset(150, 100));
        expect(picture.said, const SaidSeek(Duration(seconds: 10)));
        await tester.pump(const Duration(milliseconds: 400));
        await picture.tap(tester, _rightHalf);
        expect(picture.said, const SaidSeek(Duration(seconds: 20)));
        expect(picture.controls, isFalse);
        expect(picture.seeks.first, '1810000');

        await tester.pump(const Duration(seconds: 2));
        expect(picture.said, isNull);
        await picture.tap(tester, _rightHalf);
        await tester.pump(kDoubleTapTimeout);
        expect(picture.controls, isTrue, reason: 'the count is over');
        expect(picture.seeks.last, '1820000');
      },
    );

    _test('goes back on the left half', _Picture.new, (tester, picture) async {
      await picture.show(tester);
      await picture.tap(tester, _leftHalf);
      await picture.tap(tester, _leftHalf);
      expect(picture.said, const SaidSeek(Duration(seconds: -10)));
      expect(picture.seeks, ['1790000']);
      await tester.pump(const Duration(seconds: 2));
    });

    _test('that taps once on each half has not tapped twice', _Picture.new, (
      tester,
      picture,
    ) async {
      await picture.show(tester);
      await picture.tap(tester, const Offset(390, 200));
      await picture.tap(tester, const Offset(410, 200));
      await tester.pump(kDoubleTapTimeout);
      expect(picture.seeks, isEmpty);
      expect(picture.controls, isTrue);
    });

    _test(
      'gets the controls at once when a double tap is off',
      () => _Picture(switches: _switches(doubleTap: false)),
      (tester, picture) async {
        await picture.show(tester);
        await picture.tap(tester, _rightHalf);
        expect(picture.controls, isTrue);
        await picture.tap(tester, _rightHalf);
        expect(picture.controls, isFalse);
        expect(picture.seeks, isEmpty);
      },
    );

    for (final doubleTap in [true, false]) {
      _test(
        'gets controls that stay wherever it taps, '
        'double tap ${doubleTap ? 'on' : 'off'}',
        () => _Picture(switches: _switches(doubleTap: doubleTap)),
        (tester, picture) async {
          await picture.show(tester);
          for (final at in const [_leftHalf, _rightHalf, Offset(650, 90)]) {
            await fingerMovesOverTo(tester, at);
            expect(picture.controls, isFalse, reason: 'it has only come');
            await picture.tap(tester, at);
            await tester.pump(kDoubleTapTimeout);
            expect(picture.controls, isTrue);
            await tester.pump(const Duration(seconds: 2));
            expect(picture.controls, isTrue);
            await tester.pump(const Duration(seconds: 2));
            expect(picture.controls, isFalse);
          }
        },
      );
    }

    _test('that rests plays at double speed until it lifts', _Picture.new, (
      tester,
      picture,
    ) async {
      await picture.show(tester);
      final finger = await tester.startGesture(_rightHalf);
      await tester.pump(kLongPressTimeout + const Duration(milliseconds: 10));
      expect(picture.said, const SaidRate(2, held: true));
      expect(picture.rates, ['2.0']);
      await tester.pump(const Duration(seconds: 5));
      expect(picture.said, isNotNull, reason: 'it goes on');
      await finger.up();
      await tester.pump();
      expect(picture.said, isNull);
      expect(picture.rates, ['2.0', '1.0']);
      expect(picture.controls, isFalse);
    });

    _test(
      'that rests on a paused film changes no speed',
      () => _Picture(playing: false),
      (tester, picture) async {
        await picture.show(tester);
        await tester.longPressAt(_rightHalf);
        await tester.pump();
        expect(picture.rates, isEmpty);
      },
    );

    _test(
      'changes the volume on the right, by the picture\'s height',
      _Picture.new,
      (tester, picture) async {
        await picture.show(tester);
        // A tenth of the height is a tenth of 200 %.
        final finger = await picture.drag(
          tester,
          _rightHalf,
          const Offset(0, -40),
          lift: false,
        );
        expect(picture.volume, 70);
        expect(picture.said, const SaidVolume(70));
        await tester.pump(const Duration(seconds: 3));
        expect(picture.said, isNotNull, reason: 'the finger is still down');
        await finger.up();
        await tester.pump(PlayerReadout.stays);
        expect(picture.said, isNull);
        expect(picture.brightness.set_, isEmpty);
        expect(picture.controls, isFalse);
      },
    );

    _test(
      'stops at 100 %, and only the next swipe goes past it',
      _Picture.new,
      (tester, picture) async {
        await picture.show(tester);
        await picture.drag(tester, _rightHalf, const Offset(0, -150));
        expect(picture.volume, 100);
        expect(picture.said, const SaidVolume(100, held: true));
        await picture.drag(tester, _rightHalf, const Offset(0, -40));
        expect(picture.volume, 120);
        expect(picture.said, const SaidVolume(120));
        await tester.pump(PlayerReadout.stays);
      },
    );

    _test(
      'changes the brightness on the left, and it is given back as the player '
      'closes',
      _Picture.new,
      (tester, picture) async {
        addTearDown(() => expect(picture.brightness.resets, 1));
        await picture.show(tester);
        await picture.drag(tester, _leftHalf, const Offset(0, 40));
        expect(picture.brightness.set_.last, closeTo(0.3, 0.001));
        expect(picture.volume, 50);
        picture.levels.dispose();
        expect(picture.brightness.resets, 0);
        await tester.pump(PlayerReadout.stays);
      },
    );

    _test('leaves a brightness alone that it has not set', _Picture.new, (
      tester,
      picture,
    ) async {
      await picture.show(tester);
      await picture.drag(tester, _rightHalf, const Offset(0, -80));
      picture.levels.dispose();
      expect(picture.brightness.set_, isEmpty);
      expect(picture.brightness.resets, 0);
      await tester.pump(PlayerReadout.stays);
    });

    _test(
      'is not lost when it is faster than the system\'s answer',
      _Picture.new,
      (tester, picture) async {
        final gate = picture.brightness.gate = Completer<void>();
        await picture.show(tester);
        await picture.drag(tester, _leftHalf, const Offset(0, -80));
        expect(picture.brightness.set_, isEmpty);
        gate.complete();
        await tester.pump();
        expect(picture.brightness.set_.single, closeTo(0.6, 0.001));
        expect(picture.said, isA<SaidBrightness>());
        await tester.pump(PlayerReadout.stays);
        expect(picture.said, isNull);
      },
    );

    _test(
      'changes nothing up and down where the viewer wants nothing',
      () => _Picture(
        switches: _switches(
          left: PlayerGesture.none,
          right: PlayerGesture.none,
        ),
      ),
      (tester, picture) async {
        await picture.show(tester);
        await picture.drag(tester, _leftHalf, const Offset(0, -80));
        await picture.drag(tester, _rightHalf, const Offset(0, -80));
        expect(picture.volume, 50);
        expect(picture.brightness.set_, isEmpty);
        expect(picture.said, isNull);
      },
    );

    _test(
      'goes sideways through the film, and seeks once as it lifts',
      _Picture.new,
      (tester, picture) async {
        await picture.show(tester);
        // Half the width is 45 s.
        final finger = await picture.drag(
          tester,
          _leftHalf,
          const Offset(400, 0),
          lift: false,
        );
        expect(picture.seeks, isEmpty);
        final said = picture.said! as SaidSwipe;
        expect(said.by.inMilliseconds, closeTo(45000, 5));
        expect(
          picture.seekBar.value.position.inMilliseconds,
          closeTo(1845000, 5),
          reason: 'the seek bar goes along',
        );
        await finger.up();
        await tester.pump();
        expect(int.parse(picture.seeks.single), closeTo(1845000, 5));
        expect(picture.said, isNull);
        expect(picture.controls, isFalse);
      },
    );

    _test(
      'gives up its swipe to a second one, and seeks nowhere',
      _Picture.new,
      (tester, picture) async {
        await picture.show(tester);
        final finger = await picture.drag(
          tester,
          _leftHalf,
          const Offset(200, 0),
          lift: false,
        );
        expect(picture.said, isA<SaidSwipe>());
        final second = await tester.startGesture(_rightHalf);
        await tester.pump();
        expect(picture.said, isNull);
        // What the two do from here on is no swipe, and neither is what the
        // one that stays does.
        for (var i = 0; i < 10; i++) {
          await finger.moveBy(const Offset(10, 0));
          await second.moveBy(const Offset(10, 0));
        }
        await finger.up();
        await second.moveBy(const Offset(-100, 40));
        await second.up();
        await tester.pump(kDoubleTapTimeout);
        expect(picture.said, isNull);
        expect(picture.seeks, isEmpty);
        expect(picture.controls, isFalse, reason: 'nor was it a tap');

        await picture.drag(tester, _leftHalf, const Offset(200, 0));
        expect(picture.seeks, hasLength(1), reason: 'one alone swipes again');
      },
    );

    _test(
      'leaves the volume where it is by the time a second one comes',
      _Picture.new,
      (tester, picture) async {
        await picture.show(tester);
        final finger = await picture.drag(
          tester,
          _rightHalf,
          const Offset(0, 40),
          lift: false,
        );
        expect(picture.volume, 30);
        final second = await tester.startGesture(_leftHalf);
        await finger.moveBy(const Offset(0, 40));
        await second.moveBy(const Offset(0, 40));
        await tester.pump(PlayerReadout.stays);
        expect(picture.volume, 30);
        expect(picture.brightness.set_, isEmpty);
        expect(picture.said, isNull);
        await finger.up();
        await second.up();
      },
    );

    group('and a second one', () {
      Future<(TestGesture, TestGesture)> two(WidgetTester tester) async => (
        await tester.startGesture(_leftHalf),
        await tester.startGesture(_rightHalf),
      );

      _test('fill the window going apart, once', _Picture.new, (
        tester,
        picture,
      ) async {
        await picture.show(tester);
        final (one, other) = await two(tester);
        await other.moveBy(const Offset(30, 0));
        expect(picture.commands.said, isEmpty, reason: 'nobody holds still');
        await one.moveBy(const Offset(-30, 0));
        expect(picture.commands.said, ['fill']);
        expect(picture.said, const SaidFit(VideoFit.crop));
        await other.moveBy(const Offset(-200, 0));
        await one.moveBy(const Offset(-30, 0));
        await one.up();
        await other.up();
        await tester.pump(kDoubleTapTimeout);
        expect(picture.commands.said, ['fill']);
        expect(picture.controls, isFalse, reason: 'neither was a tap');
        expect(picture.seeks, isEmpty);
        await tester.pump(PlayerReadout.stays);
      });

      _test('show all of it coming together', _Picture.new, (
        tester,
        picture,
      ) async {
        await picture.show(tester);
        final (one, other) = await two(tester);
        await one.moveBy(const Offset(50, 0));
        expect(picture.commands.said, ['all']);
        await one.up();
        await other.up();
        await tester.pump(PlayerReadout.stays);
      });

      _test('are no hold, however long they rest', _Picture.new, (
        tester,
        picture,
      ) async {
        await picture.show(tester);
        final (one, other) = await two(tester);
        await tester.pump(const Duration(seconds: 2));
        expect(picture.rates, isEmpty);
        await one.up();
        await other.up();
        expect(picture.commands.said, isEmpty);
      });

      _test('leave double speed to the first', _Picture.new, (
        tester,
        picture,
      ) async {
        await picture.show(tester);
        final one = await tester.startGesture(_leftHalf);
        await tester.pump(const Duration(seconds: 1));
        expect(picture.rates, ['2.0']);
        final other = await tester.startGesture(_rightHalf);
        await other.moveBy(const Offset(100, 0));
        expect(picture.commands.said, isEmpty);
        expect(picture.rates, ['2.0']);
        await other.up();
        await one.up();
        expect(picture.rates, ['2.0', '1.0']);
      });
    });

    _test('that the system takes away seeks nowhere', _Picture.new, (
      tester,
      picture,
    ) async {
      await picture.show(tester);
      final finger = await picture.drag(
        tester,
        _leftHalf,
        const Offset(200, 0),
        lift: false,
      );
      await finger.cancel();
      await tester.pump();
      expect(picture.seeks, isEmpty);
      expect(picture.seekBar.value.scrub.on, isFalse);
      expect(picture.said, isNull);
    });

    _test(
      'goes nowhere sideways when that is off',
      () => _Picture(switches: _switches(swipeSeek: false)),
      (tester, picture) async {
        await picture.show(tester);
        await picture.drag(tester, _leftHalf, const Offset(200, 0));
        expect(picture.seeks, isEmpty);
        expect(picture.said, isNull);
      },
    );

    _test(
      'seeks nowhere in a channel that one can\'t go back in',
      () => _Picture(live: true),
      (tester, picture) async {
        await picture.show(tester);
        await picture.drag(tester, _leftHalf, const Offset(-200, 0));
        await picture.tap(tester, _leftHalf);
        await picture.tap(tester, _leftHalf);
        await tester.pump(const Duration(seconds: 2));
        expect(picture.seeks, isEmpty);
        expect(picture.said, isNull);
      },
    );

    _test(
      'goes back in a channel with a window',
      () => _Picture(live: true, window: const Duration(minutes: 40)),
      (tester, picture) async {
        await picture.show(tester);
        await picture.drag(tester, _rightHalf, const Offset(-400, 0));
        expect(int.parse(picture.seeks.single), closeTo(1755000, 5));
      },
    );

    for (final (where, from, by) in [
      ('the top', const Offset(600, 20), const Offset(0, 120)),
      ('the bottom', const Offset(600, 380), const Offset(0, -120)),
      ('the left', const Offset(20, 200), const Offset(200, 0)),
      ('the right', const Offset(780, 200), const Offset(-200, 0)),
      ('the left, upwards', const Offset(20, 200), const Offset(0, -120)),
    ]) {
      _test('that comes in from $where is the system\'s', _Picture.new, (
        tester,
        picture,
      ) async {
        await picture.show(
          tester,
          system: const EdgeInsets.symmetric(horizontal: 30),
        );
        await picture.drag(tester, from, by);
        expect(picture.volume, 50);
        expect(picture.brightness.set_, isEmpty);
        expect(picture.seeks, isEmpty);
        expect(picture.said, isNull);
      });
    }

    _test('keeps the controls that are up, and brings up none', _Picture.new, (
      tester,
      picture,
    ) async {
      await picture.show(tester, controls: true);
      final finger = await picture.drag(
        tester,
        _rightHalf,
        const Offset(0, -20),
        lift: false,
      );
      await tester.pump(const Duration(seconds: 10));
      expect(picture.controls, isTrue);
      await finger.up();
      await tester.pump(const Duration(seconds: 4));
      expect(picture.controls, isFalse);
      await picture.drag(tester, _rightHalf, const Offset(0, -20));
      expect(picture.controls, isFalse);
      await tester.pump(PlayerReadout.stays);
    });

    _test('that is down as the player goes leaves nothing held', _Picture.new, (
      tester,
      picture,
    ) async {
      await picture.show(tester, controls: true);
      final finger = await tester.startGesture(_rightHalf);
      await tester.pump();
      expect(picture.ui.chrome.isHeld, isTrue);
      await tester.pumpWidget(const SizedBox());
      expect(picture.ui.chrome.isHeld, isFalse);
      await finger.up();
    });
  });

  group('a mouse', () {
    _test('clicks to pause at once, and shows the controls', _Picture.new, (
      tester,
      picture,
    ) async {
      await picture.show(tester);
      final mouse = await picture.mouse(tester, _leftHalf);
      await picture.click(tester, mouse, _leftHalf);
      expect(picture.commands.said, ['toggle']);
      expect(picture.controls, isTrue);
      await tester.pump(kDoubleTapTimeout);
      expect(picture.commands.said, ['toggle']);
      expect(picture.controls, isTrue);
    });

    _test('clicks twice for full screen, and the film goes on', _Picture.new, (
      tester,
      picture,
    ) async {
      await picture.show(tester);
      final mouse = await picture.mouse(tester, _leftHalf);
      await picture.click(tester, mouse, _leftHalf);
      await picture.click(tester, mouse, _leftHalf);
      expect(picture.commands.said, ['toggle', 'toggle', 'fullscreen']);
      expect(picture.seeks, isEmpty);

      await tester.pump(kDoubleTapTimeout);
      await picture.click(tester, mouse, _leftHalf);
      await tester.pump(kDoubleTapTimeout);
      await picture.click(tester, mouse, _leftHalf);
      expect(picture.commands.said.skip(3), ['toggle', 'toggle']);
      await tester.pump(kDoubleTapTimeout);
    });

    _test('that is dragged changes nothing', _Picture.new, (
      tester,
      picture,
    ) async {
      await picture.show(tester);
      final mouse = await picture.mouse(tester, _rightHalf);
      for (final by in const [Offset(0, -100), Offset(100, 0)]) {
        await mouse.down(_rightHalf);
        for (var i = 0; i < 10; i++) {
          await mouse.moveBy(by / 10);
        }
        await mouse.up();
        await tester.pump();
      }
      expect(picture.volume, 50);
      expect(picture.seeks, isEmpty);
      expect(picture.commands.said, isEmpty);
    });

    _test('held plays at double speed, and pauses nothing', _Picture.new, (
      tester,
      picture,
    ) async {
      await picture.show(tester);
      final mouse = await picture.mouse(tester, _rightHalf);
      await mouse.down(_rightHalf);
      await tester.pump(kLongPressTimeout + const Duration(milliseconds: 10));
      expect(picture.rates, ['2.0']);
      await mouse.up();
      await tester.pump();
      expect(picture.rates, ['2.0', '1.0']);
      expect(picture.commands.said, isEmpty);
    });

    _test('turns its wheel for the volume, 5 % a notch', _Picture.new, (
      tester,
      picture,
    ) async {
      await picture.show(tester);
      final mouse = await picture.mouse(tester, _rightHalf);
      expect(mouse, isNotNull);
      final wheel = TestPointer(9, PointerDeviceKind.mouse)..hover(_rightHalf);
      await tester.sendEventToBinding(wheel.scroll(const Offset(0, -120)));
      expect(picture.volume, 55);
      await tester.sendEventToBinding(wheel.scroll(const Offset(0, 3)));
      expect(picture.volume, 50);
      expect(picture.said, const SaidVolume(50));
      await tester.pump(PlayerReadout.stays);
    });

    _test('seeks with its wheel sideways, or with Shift', _Picture.new, (
      tester,
      picture,
    ) async {
      await picture.show(tester);
      final wheel = TestPointer(9, PointerDeviceKind.mouse)..hover(_rightHalf);
      await tester.sendEventToBinding(wheel.scroll(const Offset(60, 0)));
      expect(picture.said, const SaidSeek(Duration(seconds: 10)));
      await tester.pump(const Duration(seconds: 2));
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendEventToBinding(wheel.scroll(const Offset(0, 60)));
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      expect(picture.said, const SaidSeek(Duration(seconds: -10)));
      expect(picture.volume, 50);
      expect(picture.controls, isTrue);
      await tester.pump(const Duration(seconds: 2));
    });

    _test(
      'that moves brings up the controls; one that rests does not',
      _Picture.new,
      (tester, picture) async {
        await picture.show(tester);
        final mouse = await picture.mouse(tester, _rightHalf);
        await mouse.moveTo(_leftHalf);
        expect(picture.controls, isTrue);
        await tester.pump(const Duration(seconds: 4));
        expect(picture.controls, isFalse);
        await mouse.moveTo(_leftHalf);
        expect(picture.controls, isFalse);
      },
    );

    _test('has no pointer while the controls are hidden', _Picture.new, (
      tester,
      picture,
    ) async {
      await picture.show(tester);
      final mouse = await picture.mouse(tester, _rightHalf);
      MouseCursor? cursor() =>
          RendererBinding.instance.mouseTracker.debugDeviceActiveCursor(1);
      expect(cursor(), SystemMouseCursors.none);
      await mouse.moveTo(_leftHalf);
      await tester.pump();
      expect(cursor(), SystemMouseCursors.basic);
      await tester.pump(const Duration(seconds: 4));
      await tester.pump();
      expect(cursor(), SystemMouseCursors.none);
    });
  });

  _test('two fingers on a trackpad take a step every 40 pixels', _Picture.new, (
    tester,
    picture,
  ) async {
    await picture.show(tester);
    final pad = await tester.createGesture(kind: PointerDeviceKind.trackpad);
    await pad.panZoomStart(_rightHalf);
    await pad.panZoomUpdate(_rightHalf, pan: const Offset(0, -30));
    expect(picture.volume, 50);
    await pad.panZoomUpdate(_rightHalf, pan: const Offset(0, -45));
    expect(picture.volume, 55);
    await pad.panZoomUpdate(_rightHalf, pan: const Offset(50, -45));
    expect(picture.said, const SaidSeek(Duration(seconds: 10)));
    await pad.panZoomEnd();
    await tester.pump(const Duration(seconds: 2));
  });

  group('a screen reader', () {
    _test('has a way to the controls while they are hidden', _Picture.new, (
      tester,
      picture,
    ) async {
      final semantics = tester.ensureSemantics();
      await picture.show(tester);
      final shows = find.bySemanticsLabel('Show controls');
      expect(
        tester.getSemantics(shows),
        isSemantics(isButton: true, hasTapAction: true),
      );
      tester.semantics.tap(find.semantics.byLabel('Show controls'));
      await tester.pump();
      expect(picture.controls, isTrue);
      expect(shows, findsNothing);
      semantics.dispose();
    });

    _test(
      'switched on in the middle of a film brings them back, to stay',
      _Picture.new,
      (tester, picture) async {
        await picture.show(tester);
        tester.platformDispatcher.accessibilityFeaturesTestValue =
            const FakeAccessibilityFeatures(accessibleNavigation: true);
        addTearDown(
          tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
        );
        await tester.pump();
        expect(picture.controls, isTrue);
        await tester.pump(const Duration(minutes: 1));
        expect(picture.controls, isTrue);
      },
    );
  });

  _test(
    'the device\'s own keys are told, and a swipe goes on from there',
    () {
      return _Picture(volume: 20);
    },
    (tester, picture) async {
      await picture.show(tester);
      picture.levels.onSystemVolume(30);
      expect(picture.said, const SaidVolume(30));
      await tester.pump(PlayerReadout.stays);
      expect(picture.said, isNull);

      // A quarter of the height is a quarter of 200 %.
      final finger = await picture.drag(
        tester,
        _rightHalf,
        const Offset(0, -100),
        lift: false,
      );
      expect(picture.volume, 70);
      picture.levels.onSystemVolume(40);
      await tester.pump(PlayerReadout.stays);
      expect(picture.said, const SaidVolume(40), reason: 'the finger is down');
      await finger.moveBy(const Offset(0, -20));
      await tester.pump();
      expect(picture.said, const SaidVolume(50));
      await finger.up();
      await tester.pump(PlayerReadout.stays);
      expect(picture.said, isNull);
    },
  );

  _test('what is held is let go as the app leaves the front', _Picture.new, (
    tester,
    picture,
  ) async {
    await picture.show(tester);
    final finger = await tester.startGesture(_rightHalf);
    await tester.pump(kLongPressTimeout + const Duration(milliseconds: 10));
    expect(picture.rates, ['2.0']);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    expect(picture.rates, ['2.0', '1.0']);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await finger.up();
    await tester.pump();
    expect(picture.rates, ['2.0', '1.0']);
  });
}
