// The keys at work: on the bars, with a real focus and an engine of the port.
// What each key means is in `player_shortcuts_test.dart`.
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nightfall/nightfall.dart' show NfTheme;
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';
import 'package:sky_player_platform_interface/testing.dart';
import 'package:skystream/features/player/application/playback_notifier.dart';
import 'package:skystream/features/player/application/player_ui_controller.dart';
import 'package:skystream/features/player/application/volume_controller.dart';
import 'package:skystream/features/player/domain/volume_routing.dart';
import 'package:skystream/features/player/presentation/input/player_focus.dart';
import 'package:skystream/features/player/presentation/input/player_input.dart';
import 'package:skystream/features/player/presentation/input/player_readout.dart';
import 'package:skystream/features/player/presentation/input/seek_steps.dart';
import 'package:skystream/features/player/presentation/input/speed_hold.dart';
import 'package:skystream/features/player/presentation/player_keys.dart';
import 'package:skystream/features/player/presentation/screen/player_bars.dart';
import 'package:skystream/features/player/presentation/seek_bar_controller.dart';
import 'package:skystream/features/player/presentation/view_models/player_bar.dart';
import 'package:skystream/features/player/presentation/view_models/player_metrics.dart';
import 'package:skystream/features/player/presentation/view_models/player_seek_bar.dart';
import 'package:skystream/features/player/presentation/view_models/player_stops.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

const _hour = Duration(hours: 1);
const _ok = LogicalKeyboardKey.select;
const _left = LogicalKeyboardKey.arrowLeft;
const _right = LogicalKeyboardKey.arrowRight;
const _upKey = LogicalKeyboardKey.arrowUp;
const _downKey = LogicalKeyboardKey.arrowDown;

/// What the screen is asked for.
class _Commands implements PlayerCommands {
  _Commands(this.playback);

  final PlaybackNotifier playback;
  final said = <String>[];
  SaidTrack? next;

  @override
  void play() => said.add('play');
  @override
  void pause() => said.add('pause');
  @override
  void togglePlay() => said.add('toggle');
  @override
  void nextEpisode() => said.add('next');
  @override
  void previousEpisode() => said.add('previous');
  @override
  SaidTrack? nextTrack({required bool audio}) {
    said.add(audio ? 'audio' : 'subtitle');
    return next;
  }

  @override
  void openOptions() => said.add('options');
  @override
  void toggleStats() => said.add('stats');
  @override
  void toggleFullscreen() => said.add('fullscreen');
  @override
  SaidFit? fill({required bool all}) => throw StateError('no key asks for it');
  @override
  void back() => said.add('back');
  @override
  void leave() => said.add('leave');
}

class _Player {
  _Player(this.device, {bool live = false, Duration? window})
    : remote = device == DeviceClass.tv {
    seekBar = SeekBarController(
      playback,
      facts: SeekFacts(device: device, live: live),
    );
    steps = SeekSteps(seekBar, readout);
    input = PlayerInput(
      playback: playback,
      ui: ui,
      focus: focus,
      steps: steps,
      volume: VolumeController(
        routing: () => VolumeRouting.engineOnly,
        maxVolume: () => 200,
        engineVolume: () => 100,
        setEngineVolume: (percent) => engine.setVolume(percent / 100),
        systemFactory: () => throw StateError('not on a desktop'),
      ),
      hold: SpeedHold(playback, readout, hasOwnSpeed: () => live),
      commands: commands = _Commands(playback),
      ownsVolumeKeys: device == DeviceClass.desktop,
    )..remote = remote;
    engine.emit(
      PlayerSnapshot(
        state: PlaybackState.ready,
        clock: PlaybackClock.zero.stoppedAt(const Duration(minutes: 30)),
        duration: _hour,
        isLive: live,
        isSeekable: !live || window != null,
        seekableStart: window == null ? null : Duration.zero,
        seekableEnd: window,
      ),
    );
  }

  final DeviceClass device;
  final bool remote;
  final engine = FakePlayerEngine();
  late final playback = PlaybackNotifier(engine);
  final ui = PlayerUiController(isPlaying: () => true, isWaiting: () => false);
  final focus = PlayerFocus();
  final readout = PlayerReadout();
  late final SeekBarController seekBar;
  late final SeekSteps steps;
  late final PlayerInput input;
  late final _Commands commands;
  final pressed = <PlayerStop>[];

  List<String> get seeks => [
    for (final call in engine.calls)
      if (call.startsWith('seek:')) call.substring(5),
  ];

  Future<void> show(WidgetTester tester) async {
    tester.view
      ..physicalSize = device == DeviceClass.tv
          ? const Size(960, 540)
          : const Size(1280, 720)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    FocusManager.instance.highlightStrategy =
        FocusHighlightStrategy.alwaysTraditional;
    addTearDown(
      () => FocusManager.instance.highlightStrategy =
          FocusHighlightStrategy.automatic,
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: NfTheme.build(device: device),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Focus(
          focusNode: focus.film,
          onKeyEvent: input.onKey,
          child: PlayerBars(
            chrome: ui.chrome,
            mode: ui.chromeMode,
            focus: focus,
            facts: BarFacts(
              device: device,
              engine: FakePlayerEngine.everything,
              hasPrevious: true,
              hasNext: true,
              canFullscreen: device == DeviceClass.desktop,
              playing: true,
            ),
            heading: (title: 'Harbour Lights', rest: null),
            seekBar: seekBar,
            onPressed: pressed.add,
            onStep: steps.by,
          ),
        ),
      ),
    );
    await settle(tester);
    engine.calls.clear();
  }

  /// Until everything that fades or takes the focus has done so.
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  Future<void> key(WidgetTester tester, LogicalKeyboardKey key) async {
    await tester.sendKeyEvent(key);
    await tester.pump();
    await tester.pump();
  }

  /// The controls go as their time runs out.
  Future<void> hide(WidgetTester tester) async {
    await tester.pump(const Duration(seconds: 4));
    await settle(tester);
    expect(ui.chromeMode.value, ChromeMode.hidden);
  }

  /// The seek that is under way has landed.
  ///
  /// The film stands there: its clock is the real one, whatever a test pumps.
  Future<void> land(WidgetTester tester) async {
    await tester.idle();
    final landed = engine.current;
    engine.emit(
      landed.copyWith(
        state: PlaybackState.ready,
        clock: landed.clock.stopped(),
      ),
    );
    await tester.idle();
    await tester.pump();
  }

  Future<void> dispose(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    input.dispose();
    readout.dispose();
    seekBar.dispose();
    focus.dispose();
    ui.dispose();
    playback.dispose();
    await engine.dispose();
  }
}

String? get _focused => FocusManager.instance.primaryFocus?.debugLabel;

void main() {
  testWidgets('behind the lock a key shows the way out, and that is all', (
    tester,
  ) async {
    final player = _Player(DeviceClass.desktop);
    await player.show(tester);
    await player.hide(tester);
    player.ui.locked.value = true;
    for (final key in [
      LogicalKeyboardKey.keyK,
      LogicalKeyboardKey.space,
      LogicalKeyboardKey.keyL,
      _right,
    ]) {
      await player.key(tester, key);
    }
    expect(player.commands.said, isEmpty);
    expect(player.seeks, isEmpty);
    expect(player.ui.chrome.value, isTrue);
    await player.dispose(tester);
  });

  testWidgets('once the film is over no key seeks or brings the controls up, '
      'and Space alone plays it', (tester) async {
    final player = _Player(DeviceClass.desktop);
    await player.show(tester);
    await player.hide(tester);
    player.input.ended = true;
    for (final key in [
      LogicalKeyboardKey.keyK,
      LogicalKeyboardKey.keyJ,
      LogicalKeyboardKey.keyL,
      LogicalKeyboardKey.keyO,
      LogicalKeyboardKey.tab,
      _right,
    ]) {
      await player.key(tester, key);
    }
    expect(player.commands.said, isEmpty);
    expect(player.seeks, isEmpty);
    await player.key(tester, LogicalKeyboardKey.space);
    await player.key(tester, LogicalKeyboardKey.keyN);
    expect(player.commands.said, ['toggle', 'next']);
    expect(player.ui.chromeMode.value, ChromeMode.hidden);
    await player.dispose(tester);
  });

  group('on a TV', () {
    testWidgets('the controls that are up have the focus, and none does once '
        'they have gone', (tester) async {
      final player = _Player(DeviceClass.tv);
      await player.show(tester);
      expect(player.focus.at, PlayerStop.playPause);
      await player.hide(tester);
      expect(player.focus.at, isNull);
      expect(_focused, PlayerKeys.keySinkFocus);
      await player.dispose(tester);
    });

    testWidgets('OK plays or pauses, with the focus where the next one does '
        'the same', (tester) async {
      final player = _Player(DeviceClass.tv);
      await player.show(tester);
      await player.hide(tester);
      await player.key(tester, _ok);
      expect(player.commands.said, ['toggle']);
      expect(player.ui.chromeMode.value, ChromeMode.full);
      expect(player.focus.at, PlayerStop.playPause);

      await player.key(tester, _ok);
      expect(player.pressed, [PlayerStop.playPause]);
      expect(player.commands.said, hasLength(1));
      await player.dispose(tester);
    });

    testWidgets('Up shows them without pausing', (tester) async {
      final player = _Player(DeviceClass.tv);
      await player.show(tester);
      await player.hide(tester);
      await player.key(tester, _upKey);
      expect(player.commands.said, isEmpty);
      expect(player.focus.at, PlayerStop.playPause);
      await player.dispose(tester);
    });

    testWidgets('Right seeks with the seek bar alone, again and again, and the '
        'bar goes 3 s after the last', (tester) async {
      final player = _Player(DeviceClass.tv);
      await player.show(tester);
      await player.hide(tester);
      for (var i = 0; i < 3; i++) {
        await player.key(tester, _right);
        await player.land(tester);
        expect(player.ui.chromeMode.value, ChromeMode.seekBar);
        expect(_focused, PlayerKeys.keySinkFocus);
        await tester.pump(const Duration(seconds: 2));
      }
      expect(player.seeks, ['1810000', '1820000', '1830000']);
      expect(find.byKey(PlayerKeys.seekBar), findsOneWidget);
      expect(find.byKey(PlayerKeys.topBar), findsNothing);
      await player.hide(tester);
      expect(find.byKey(PlayerKeys.seekBar), findsNothing);
      await player.dispose(tester);
    });

    testWidgets(
      'Right held stops before the film\'s end, and goes there anew',
      (tester) async {
        final player = _Player(DeviceClass.tv);
        player.engine.emit(
          player.engine.current.copyWith(
            clock: PlaybackClock.zero.stoppedAt(
              const Duration(minutes: 59, seconds: 35),
            ),
          ),
        );
        await player.show(tester);
        await player.hide(tester);
        await tester.sendKeyDownEvent(_right);
        await player.land(tester);
        for (var i = 0; i < 5; i++) {
          await tester.sendKeyRepeatEvent(_right);
          await player.land(tester);
        }
        await tester.sendKeyUpEvent(_right);
        expect(player.seeks, ['3585000']);
        await player.key(tester, _right);
        await player.land(tester);
        expect(player.seeks, ['3585000', '3595000']);
        await player.dispose(tester);
      },
    );

    testWidgets('a remote gets to every band and back to where it was', (
      tester,
    ) async {
      final player = _Player(DeviceClass.tv);
      await player.show(tester);
      await player.key(tester, _right);
      await player.key(tester, _right);
      final there = player.focus.at;
      expect(there, PlayerStop.next);
      await player.key(tester, _upKey);
      expect(player.focus.at, PlayerStop.seekBar);
      await player.key(tester, _upKey);
      expect(player.focus.at, PlayerStop.seekBar, reason: 'the top');
      await player.key(tester, _right);
      await tester.idle();
      expect(player.seeks, ['1810000']);
      await player.key(tester, _ok);
      expect(player.commands.said, ['toggle']);
      await player.key(tester, _downKey);
      expect(player.focus.at, there);
      await player.key(tester, _downKey);
      expect(player.focus.at, there, reason: 'the bottom');
      await player.dispose(tester);
    });

    testWidgets('the focus on a button that goes is on Play/Pause', (
      tester,
    ) async {
      final player = _Player(DeviceClass.tv);
      await player.show(tester);
      await player.key(tester, _right);
      expect(player.focus.at, PlayerStop.previous);
      player.focus.present(
        rows: const [
          [PlayerStop.playPause, PlayerStop.next],
        ],
      );
      await player.settle(tester);
      expect(player.focus.at, PlayerStop.playPause);
      await player.dispose(tester);
    });

    testWidgets('the shoulder buttons seek and show the controls', (
      tester,
    ) async {
      final player = _Player(DeviceClass.tv);
      await player.show(tester);
      await player.hide(tester);
      await player.key(tester, LogicalKeyboardKey.gameButtonLeft1);
      await tester.idle();
      expect(player.seeks, ['1790000']);
      expect(player.ui.chromeMode.value, ChromeMode.full);
      expect(player.focus.at, PlayerStop.playPause);
      await player.dispose(tester);
    });

    testWidgets('a key the player has no use for shows nothing', (
      tester,
    ) async {
      final player = _Player(DeviceClass.tv);
      await player.show(tester);
      await player.hide(tester);
      for (final key in [
        LogicalKeyboardKey.gameButtonB,
        LogicalKeyboardKey.digit5,
        LogicalKeyboardKey.audioVolumeUp,
      ]) {
        final handled = await tester.sendKeyEvent(key);
        expect(handled, isFalse, reason: key.keyLabel);
      }
      await tester.pump();
      expect(player.ui.chromeMode.value, ChromeMode.hidden);
      await player.dispose(tester);
    });
  });

  group('on a desktop', () {
    testWidgets('the focus comes with Tab alone and goes with the controls', (
      tester,
    ) async {
      final player = _Player(DeviceClass.desktop);
      await player.show(tester);
      expect(player.focus.at, isNull);
      await player.key(tester, LogicalKeyboardKey.keyK);
      expect(player.focus.at, isNull);
      await player.key(tester, LogicalKeyboardKey.tab);
      expect(player.focus.at, PlayerStop.back);
      await player.key(tester, LogicalKeyboardKey.tab);
      expect(player.focus.at, PlayerStop.seekBar);
      await player.key(tester, LogicalKeyboardKey.tab);
      expect(player.focus.at, PlayerStop.playPause);
      await player.key(tester, LogicalKeyboardKey.space);
      expect(player.pressed, [PlayerStop.playPause]);
      expect(player.commands.said, ['toggle'], reason: 'K alone');

      await player.hide(tester);
      expect(player.focus.at, isNull);
      await player.key(tester, LogicalKeyboardKey.space);
      expect(player.commands.said, ['toggle', 'toggle']);
      await player.dispose(tester);
    });

    testWidgets('Esc lets go of the button first, then goes back', (
      tester,
    ) async {
      final player = _Player(DeviceClass.desktop);
      await player.show(tester);
      await player.key(tester, LogicalKeyboardKey.tab);
      await player.key(tester, LogicalKeyboardKey.escape);
      expect(player.focus.at, isNull);
      expect(_focused, PlayerKeys.keySinkFocus);
      expect(player.commands.said, isEmpty);
      await player.key(tester, LogicalKeyboardKey.escape);
      expect(player.commands.said, ['back']);
      await player.dispose(tester);
    });

    testWidgets('the bars stay for a screen reader from Tab to Esc', (
      tester,
    ) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(accessibleNavigation: true);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      final player = _Player(DeviceClass.desktop);
      await player.show(tester);
      await player.hide(tester);
      await player.key(tester, LogicalKeyboardKey.tab);
      expect(player.focus.at, PlayerStop.back);
      await tester.pump(const Duration(minutes: 1));
      expect(player.ui.chromeMode.value, ChromeMode.full);
      await player.key(tester, LogicalKeyboardKey.escape);
      await player.hide(tester);
      await player.dispose(tester);
    }, variant: TargetPlatformVariant.desktop());

    testWidgets('in the television\'s layout they stay once a key has moved on '
        'from where the focus began', (tester) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(accessibleNavigation: true);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      final player = _Player(DeviceClass.tv);
      await player.show(tester);
      expect(player.focus.at, PlayerStop.playPause);
      await player.hide(tester);

      await player.key(tester, LogicalKeyboardKey.arrowDown);
      await player.key(tester, LogicalKeyboardKey.arrowRight);
      expect(player.focus.at, isNot(PlayerStop.playPause));
      await tester.pump(const Duration(minutes: 1));
      expect(player.ui.chromeMode.value, ChromeMode.full);
      player.ui.chrome.dismiss();
      await tester.pump();

      await player.key(tester, LogicalKeyboardKey.arrowDown);
      await player.hide(tester);
      await player.dispose(tester);
    }, variant: TargetPlatformVariant.desktop());

    testWidgets('Space held plays at double speed, and its release doesn\'t '
        'pause', (tester) async {
      final player = _Player(DeviceClass.desktop);
      await player.show(tester);
      await player.hide(tester);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.space);
      expect(player.engine.calls, isEmpty);
      await tester.sendKeyRepeatEvent(LogicalKeyboardKey.space);
      await tester.sendKeyRepeatEvent(LogicalKeyboardKey.space);
      expect(player.engine.calls, ['rate:2.0']);
      expect(player.readout.value, const SaidRate(2, held: true));
      await tester.sendKeyUpEvent(LogicalKeyboardKey.space);
      expect(player.engine.calls, ['rate:2.0', 'rate:1.0']);
      expect(player.readout.value, isNull);
      expect(player.commands.said, isEmpty);
      expect(player.ui.chromeMode.value, ChromeMode.hidden);
      await player.dispose(tester);
    });

    for (final before in [2.0, 3.0]) {
      testWidgets(
        'Space held at ${before}x is a hold too, and pauses nothing',
        (tester) async {
          final player = _Player(DeviceClass.desktop);
          await player.show(tester);
          final now = player.engine.current;
          player.engine.emit(
            now.copyWith(clock: now.clock.copyWith(rate: before)),
          );
          await tester.sendKeyDownEvent(LogicalKeyboardKey.space);
          await tester.sendKeyRepeatEvent(LogicalKeyboardKey.space);
          await tester.sendKeyUpEvent(LogicalKeyboardKey.space);
          expect(player.engine.calls, ['rate:2.0', 'rate:$before']);
          expect(player.commands.said, isEmpty);
          await player.dispose(tester);
        },
      );
    }

    testWidgets('Space held on a paused film is a press', (tester) async {
      final player = _Player(DeviceClass.desktop);
      await player.show(tester);
      player.engine.emit(player.engine.current.copyWith(paused: true));
      await tester.pump();
      expect(player.playback.value.isPlaying, isFalse);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.space);
      await tester.sendKeyRepeatEvent(LogicalKeyboardKey.space);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.space);
      expect(player.engine.calls, isEmpty);
      expect(player.commands.said, ['toggle']);
      await player.dispose(tester);
    });

    testWidgets('Space held on a live channel does nothing at all', (
      tester,
    ) async {
      final player = _Player(DeviceClass.desktop, live: true);
      await player.show(tester);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.space);
      await tester.sendKeyRepeatEvent(LogicalKeyboardKey.space);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.space);
      expect(player.engine.calls, isEmpty);
      expect(player.commands.said, isEmpty);
      for (final key in [_left, _right, LogicalKeyboardKey.keyJ]) {
        await player.key(tester, key);
      }
      expect(player.engine.calls, isEmpty, reason: 'nothing to seek in');
      expect(player.readout.value, isNull);
      await player.dispose(tester);
    });

    testWidgets('a hold ends with the focus of the app', (tester) async {
      final player = _Player(DeviceClass.desktop);
      await player.show(tester);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.space);
      await tester.sendKeyRepeatEvent(LogicalKeyboardKey.space);
      player.input.letGo();
      expect(player.engine.calls.last, 'rate:1.0');
      await tester.sendKeyUpEvent(LogicalKeyboardKey.space);
      expect(player.commands.said, isEmpty, reason: 'nobody waits for it');
      await player.dispose(tester);
    });

    testWidgets('what the other keys change, they say', (tester) async {
      final player = _Player(DeviceClass.desktop);
      await player.show(tester);
      await player.hide(tester);
      for (final (key, call, said) in [
        (_upKey, 'volume:1.05', const SaidVolume(105)),
        (
          LogicalKeyboardKey.audioVolumeDown,
          'volume:1.0',
          const SaidVolume(100),
        ),
        (LogicalKeyboardKey.keyM, 'volume:0.0', const SaidVolume(0)),
        (LogicalKeyboardKey.bracketRight, 'rate:1.1', const SaidRate(1.1)),
        (LogicalKeyboardKey.bracketRight, 'rate:1.2', const SaidRate(1.2)),
        (LogicalKeyboardKey.equal, 'rate:1.0', const SaidRate(1)),
        (
          LogicalKeyboardKey.keyG,
          null,
          const SaidSubtitleDelay(Duration(milliseconds: -50)),
        ),
        (LogicalKeyboardKey.keyH, null, const SaidSubtitleDelay(Duration.zero)),
      ]) {
        await player.key(tester, key);
        await tester.idle();
        if (call != null) expect(player.engine.calls.last, call);
        expect(player.readout.value, said, reason: key.keyLabel);
      }
      expect(player.ui.chromeMode.value, ChromeMode.hidden);
      await tester.pump(PlayerReadout.stays);
      expect(player.readout.value, isNull);

      player.commands.next = const SaidTrack(null, audio: false);
      await player.key(tester, LogicalKeyboardKey.keyV);
      expect(player.readout.value, player.commands.next);
      await player.key(tester, LogicalKeyboardKey.keyE);
      expect(player.engine.calls.last, 'frame-step:forward');
      await player.dispose(tester);
    });

    testWidgets('the focus comes back from wherever it has gone', (
      tester,
    ) async {
      final player = _Player(DeviceClass.desktop);
      await player.show(tester);
      FocusManager.instance.primaryFocus!.unfocus();
      await player.settle(tester);
      expect(_focused, PlayerKeys.keySinkFocus);

      final context = player.focus.film.context!;
      showDialog<void>(
        context: context,
        builder: (_) =>
            const Center(child: Material(child: TextField(autofocus: true))),
      ).ignore();
      await tester.pumpAndSettle();
      expect(player.focus.film.hasFocus, isFalse);
      player.focus.enter(WayIn.tab);
      await player.settle(tester);
      expect(player.focus.film.hasFocus, isFalse, reason: 'the dialog has it');
      Navigator.of(context).pop();
      await tester.pumpAndSettle();
      expect(player.focus.film.hasFocus, isTrue);
      await player.dispose(tester);
    });
  });

  group('the skip chip', () {
    testWidgets('that has just come leaves OK to the film, and a held OK never '
        'presses it', (tester) async {
      final player = _Player(DeviceClass.tv);
      await player.show(tester);
      await player.hide(tester);
      player.input.chipCame();
      await player.key(tester, _ok);
      expect(player.commands.said, ['toggle']);
      await tester.pump(PlayerInput.chipSettles);
      await player.dispose(tester);
    });
  });
}
