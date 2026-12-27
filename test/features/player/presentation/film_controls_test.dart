// The controls of a film with nothing that draws them, as mpv's window has them:
// no widget, no frame, and a focus that is only told.
import 'dart:async';
import 'dart:ui' show Locale, Rect;

import 'package:flutter/scheduler.dart' show SchedulerBinding;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';
import 'package:skystream/features/player/application/panel_data.dart';
import 'package:skystream/features/player/application/player_controller.dart';
import 'package:skystream/features/player/application/player_session.dart';
import 'package:skystream/features/player/application/player_ui_controller.dart';
import 'package:skystream/features/player/data/player_platform_service.dart';
import 'package:skystream/features/player/presentation/film_controls.dart';
import 'package:skystream/features/player/presentation/input/film_focus.dart';
import 'package:skystream/features/player/presentation/input/player_input.dart';
import 'package:skystream/features/player/presentation/input/player_readout.dart';
import 'package:skystream/features/player/presentation/player_form_factor_scope.dart';
import 'package:skystream/features/player/presentation/view_models/focus_rules.dart';
import 'package:skystream/features/player/presentation/view_models/player_audio.dart';
import 'package:skystream/features/player/presentation/view_models/player_dial.dart';
import 'package:skystream/features/player/presentation/view_models/player_metrics.dart'
    show DeviceClass;
import 'package:skystream/features/player/presentation/view_models/player_panel_model.dart'
    show PanelContent, PanelOption;
import 'package:skystream/features/player/presentation/view_models/player_prompts.dart';
import 'package:skystream/features/player/presentation/view_models/player_shortcuts.dart';
import 'package:skystream/features/player/presentation/view_models/player_stops.dart';
import 'package:skystream/features/player/presentation/view_models/player_subtitles.dart';
import 'package:skystream/features/settings/presentation/player_settings_provider.dart';
import 'package:skystream/features/skip/data/skip_service.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

import '../support/film_session.dart';
import '../support/neutral_player_harness.dart';
import '../vlc_screen_harness.dart';

/// A focus that nothing has: it goes at once to where the rules say.
class _Focus implements FilmFocus {
  final rules = FocusRules();

  @override
  PlayerStop? at;

  /// How often it was told what there is.
  int told = 0;

  @override
  void present({
    DeviceClass? device,
    bool? controls,
    List<List<PlayerStop>>? rows,
    bool? seekable,
    bool? startOver,
    bool? skip,
    bool? unlock,
    List<PlayerStop>? answers,
  }) {
    told++;
    final changed = rules.present(
      at: at,
      device: device,
      controls: controls,
      rows: rows,
      seekable: seekable,
      startOver: startOver,
      skip: skip,
      unlock: unlock,
      answers: answers,
    );
    if (changed) at = rules.settle(at);
  }

  @override
  void enter(WayIn way) {
    rules.enter(way);
    at = rules.settle(at);
  }

  @override
  void returnTo(PlayerStop stop) {
    rules.returnTo(stop);
    at = rules.settle(at);
  }

  @override
  void park() {
    rules.park();
    at = null;
  }

  @override
  void move(StopMove key) => at = rules.move(at!, key);
}

/// A minute of intro, from 1:00 to 2:00.
final _intro = SkipSegment(startTime: 60, endTime: 120, type: SkipType.intro);

class _Window extends FilmSession implements ControlsWindow {
  _Window({
    PlayerFormFactor form = PlayerFormFactor.desktop,
    super.episode,
    super.segments,
    this.starts = true,
  }) : super(form);

  /// Whether the film is started at all.
  final bool starts;
  final focus = _Focus();
  late FilmControls film;
  PlayerPanelTab? panel;
  PlayerDial? dial;
  Completer<void> _open = Completer();
  int left = 0;
  bool playsNext = true;

  FilmControls controls() => FilmControls(
    session: session,
    controller: PlayerController(session),
    ui: ui,
    focus: focus,
    window: this,
    l10n: lookupAppLocalizations(const Locale('en')),
    playsNext: () => playsNext,
    setRemaining: (_) {},
    systemVolume: () => volume,
    brightness: QuietBrightness(),
  );

  Future<void> show(WidgetTester tester) async {
    make();
    if (starts) await play(tester);
    film = controls();
    focus.present(
      device: form.device,
      controls: true,
      rows: const [
        [PlayerStop.playPause, PlayerStop.options, PlayerStop.speed],
      ],
      seekable: true,
    );
    await tester.pumpAndSettle();
  }

  @override
  Future<void> openPanel(PlayerPanelTab tab) {
    panel = tab;
    return (_open = Completer()).future;
  }

  @override
  bool hasRoomBeside = false;
  int parties = 0;

  @override
  Future<void> openParty() {
    parties++;
    return (_open = Completer()).future;
  }

  @override
  Future<void> openDial(PlayerDial opened) {
    dial = opened;
    return (_open = Completer()).future;
  }

  void closeIt() => _open.complete();

  /// A key as another window hands it on: it presses its own buttons.
  void key(PlayerKey key) {
    if (film.input.press(key, KeyPhase.down).does != KeyDoes.press) return;
    film.press(focus.at!);
  }

  @override
  void leave() => left++;

  Future<void> close(WidgetTester tester) async {
    film.dispose();
    await dispose(tester);
  }
}

void _test(
  String name,
  _Window Function() make,
  Future<void> Function(WidgetTester tester, _Window window) body,
) => testWidgets(name, (tester) async {
  final window = make();
  await window.show(tester);
  await body(tester, window);
  await window.close(tester);
});

void main() {
  setUp(installEngineMocks);
  tearDown(removeEngineMocks);

  _test('follow the session and the settings without a frame', _Window.new, (
    tester,
    window,
  ) async {
    final film = window.film;
    expect(film.bar.value.$1.playing, isTrue);
    expect(film.bar.value.$2.title, 'Harbour Lights');
    expect(film.bar.value.$1.fullscreen, isFalse);

    window.session
      ..onFullscreen(full: true)
      ..onPlayerSettings(
        const PlayerSettings(showPlaybackSpeed: false, maxVolumePercent: 130),
      );
    expect(film.bar.value.$1.fullscreen, isTrue);
    expect(film.bar.value.$1.switches.speed, isFalse);
    expect(film.maxVolume, 130);

    film.input.press(PlayerKey.k, KeyPhase.down);
    await tester.idle();
    expect(window.engine.calls, contains('pause'));
    expect(film.bar.value.$1.playing, isFalse);
    expect(SchedulerBinding.instance.hasScheduledFrame, isFalse);
  });

  _test('keep the panel company, and give the focus back', _Window.new, (
    tester,
    window,
  ) async {
    final film = window.film;
    window.focus.at = PlayerStop.options;
    film.press(PlayerStop.options);
    expect(window.panel, PlayerPanelTab.sources);
    expect(film.mode.value, ChromeMode.hidden);
    expect(window.ui.chrome.isHeld, isTrue);
    window.focus.at = null;

    window.closeIt();
    await tester.idle();
    expect(film.mode.value, ChromeMode.full);
    expect(window.ui.chrome.isHeld, isFalse);
    expect(window.focus.at, PlayerStop.options);
  });

  _test(
    'hand out a dial that is the same in each window, and close it when '
    'there is nothing to choose',
    _Window.new,
    (tester, window) async {
      window.film.press(PlayerStop.speed);
      final PlayerDial(:from, :shown, :set) = window.dial!;
      expect(from, PlayerStop.speed);
      final dial = shown.value!;
      expect((dial.value, dial.min, dial.max), (100, 25, 400));
      expect(dial.textOf(125), '1.25x');
      await set(150);
      await tester.idle();
      expect(window.rates, ['1.5']);
      expect(shown.value!.value, 150);
      // It stands in the dial already.
      expect(window.film.readout.value, isNull);

      window.engine.changeCapabilities(const EngineCapabilities(name: 'web'));
      await tester.idle();
      expect(shown.value, isNull);
      window.closeIt();
      await tester.idle();
    },
  );

  _test(
    'hand out the volume as it is, above 100 % where the viewer allows that',
    _Window.new,
    (tester, window) async {
      window.session.onPlayerSettings(
        const PlayerSettings(maxVolumePercent: 150),
      );
      window.film.press(PlayerStop.volume);
      final PlayerDial(:from, :shown, :set) = window.dial!;
      expect(from, PlayerStop.volume);
      expect((shown.value!.value, shown.value!.max), (100, 150));
      await set(140);
      await tester.idle();
      expect(window.callsOf('volume'), ['1.4']);
      expect(shown.value!.value, 140);
      expect(window.film.readout.value, const SaidVolume(140));
      // A key that changes it moves the dial too.
      window.key(PlayerKey.m);
      await tester.idle();
      expect(shown.value!.value, 0);
      window.closeIt();
      await tester.idle();
    },
  );

  _test(
    'have the volume of a TV begin at the set\'s own',
    () => _Window(form: PlayerFormFactor.tv),
    (tester, window) async {
      window.film.press(PlayerStop.volume);
      final dial = window.dial!.shown.value!;
      expect((dial.value, dial.min, dial.max), (100, 100, 200));
      expect(
        [for (final level in dial.presets) dial.textOf(level)],
        ['100%', '125%', '150%', '175%', '200%'],
      );
      window.closeIt();
      await tester.idle();
    },
  );

  // Once nothing plays, iOS tells of the volume no more until it is asked.
  _test(
    'ask the device for its volume a moment after a pause',
    () => _Window(form: PlayerFormFactor.phone),
    (tester, window) async {
      final asked = window.volume.reads;
      window.film.commands.togglePlay();
      await tester.pump(const Duration(milliseconds: 299));
      expect(window.volume.reads, asked);
      await tester.pump(const Duration(milliseconds: 1));
      expect(window.volume.reads, asked + 1);
      window.film.commands.togglePlay();
      await tester.pump(const Duration(seconds: 1));
      expect(window.volume.reads, asked + 1, reason: 'it plays again');
    },
  );

  _test(
    'come up when a headset or the system pauses the film, but not on a lock',
    () => _Window(form: PlayerFormFactor.phone),
    (tester, window) async {
      final PlayerUiController(:chrome, :locked) = window.ui;
      chrome.dismiss();
      await window.engine.pause();
      await tester.idle();
      expect(chrome.value, isTrue);

      await window.engine.play();
      await tester.idle();
      chrome.dismiss();
      expect(chrome.value, isFalse);
      locked.value = true;
      chrome.dismiss();
      await window.engine.pause();
      await tester.idle();
      expect(chrome.value, isFalse);
      locked.value = false;
    },
  );

  _test(
    'stay away while somebody goes from picture to picture',
    () => _Window(form: PlayerFormFactor.desktop),
    (tester, window) async {
      final chrome = window.ui.chrome..dismiss();
      void next() {
        window.film.input
          ..press(PlayerKey.e, KeyPhase.down)
          ..press(PlayerKey.e, KeyPhase.up);
      }

      // The engine pauses with the first.
      next();
      await tester.idle();
      expect(window.engine.current.paused, isTrue);
      next();
      await tester.idle();
      expect(
        window.engine.calls.where((it) => it.startsWith('frame')).length,
        2,
      );
      expect(chrome.value, isFalse);

      // A pause after that is somebody's own again.
      await window.engine.play();
      await tester.idle();
      await window.engine.pause();
      await tester.idle();
      expect(chrome.value, isTrue);
    },
  );

  // Before the first source is found there is no list of them to show.
  _test(
    'open the options where there is something to choose',
    () => _Window(starts: false),
    (tester, window) async {
      final tabs = window.session.panelData.value.tabs;
      expect(tabs, isNot(contains(PlayerPanelTab.sources)));
      window.film.press(PlayerStop.options);
      expect(window.panel, PlayerPanelTab.audio);
      window.closeIt();
      await tester.idle();
    },
  );

  _test(
    'ask the viewer nothing while they are covered',
    () {
      return _Window(
        episode: firstEpisode,
        segments: [
          SkipSegment(startTime: 60, endTime: 120, type: SkipType.intro),
        ],
      );
    },
    (tester, window) async {
      final film = window.film;
      await report(
        tester,
        window.engine,
        position: const Duration(seconds: 70),
      );
      expect(film.prompts.prompt, isA<SkipPrompt>());
      film.covered = true;
      expect(film.prompts.prompt, isNull);
      film.covered = false;
      expect(film.prompts.prompt, isA<SkipPrompt>());
    },
  );

  _test(
    'skip a part of a film without a length too',
    () {
      return _Window(
        episode: firstEpisode,
        segments: [
          SkipSegment(startTime: 60, endTime: 120, type: SkipType.intro),
        ],
      );
    },
    (tester, window) async {
      window.engine.emit(
        window.engine.current.copyWith(
          clock: window.engine.current.clock.stoppedAt(
            const Duration(seconds: 70),
          ),
          duration: Duration.zero,
        ),
      );
      await tester.idle();
      expect(window.film.prompts.prompt, isA<SkipPrompt>());
      window.film.press(PlayerStop.skip);
      expect(window.engine.calls, contains('seek:120000'));
    },
  );

  _test(
    'ask whether the next one plays by itself when it is offered',
    () {
      return _Window(episode: firstEpisode);
    },
    (tester, window) async {
      window.playsNext = false;
      await report(
        tester,
        window.engine,
        position: filmLength - const Duration(seconds: 10),
      );
      expect(
        window.film.prompts.prompt,
        isA<UpNextPrompt>().having(
          (prompt) => prompt.counts,
          'counts',
          isFalse,
        ),
      );
      await tester.pump(PlayerInput.chipSettles);
      window.film.input.press(PlayerKey.escape, KeyPhase.down);
      expect(window.film.prompts.prompt, isNot(isA<UpNextPrompt>()));
      expect(window.left, 0);
    },
  );

  _test(
    'give a card the focus and do what it is answered, without a frame',
    () {
      return _Window(episode: firstEpisode);
    },
    (tester, window) async {
      final film = window.film;
      await report(
        tester,
        window.engine,
        position: filmLength - const Duration(seconds: 10),
      );
      expect(film.prompts.countdown?.value, UpNextPrompt.seconds);
      expect(window.focus.at, isNull, reason: 'the film plays on');
      window
        ..key(PlayerKey.tab)
        ..key(PlayerKey.down);
      expect(window.focus.at, PlayerStop.notNext);
      window.key(PlayerKey.ok);
      expect(film.prompts.prompt, isNot(isA<UpNextPrompt>()));
      expect(film.prompts.countdown, isNull);
      expect(window.focus.at, isNull);
      expect(SchedulerBinding.instance.hasScheduledFrame, isFalse);
    },
  );

  // The session outlives them at every next episode.
  _test('hear nothing more once they are gone', _Window.new, (
    tester,
    window,
  ) async {
    window.film.dispose();
    final told = window.focus.told;
    await report(tester, window.engine, position: filmLength);
    window.engine.end();
    await settle(tester);
    expect(window.session.viewState.value.ended, isNotNull);
    expect(window.focus.told, told);
    window.film = window.controls();
  });

  _test(
    'have the torrent\'s card as the viewer left it, in the next film too',
    _Window.new,
    (tester, window) async {
      window.film.press(PlayerStop.torrentStats);
      expect(window.film.bar.value.$1.statsShown, isTrue);
      window.film.dispose();
      window.film = window.controls();
      expect(window.film.bar.value.$1.statsShown, isTrue);
    },
  );

  _test('go on past a subtitle file that is gone', _Window.new, (
    tester,
    window,
  ) async {
    window.session.tracks.sideCars
      ..addViewerTrack(Uri.parse('gone:a.srt'), label: 'A')
      ..addViewerTrack(Uri.parse('gone:b.srt'), label: 'B');
    final said = <String?>[];
    for (var i = 0; i < 4; i++) {
      window.film.input.press(PlayerKey.v, KeyPhase.down);
      said.add((window.film.readout.value! as SaidTrack).name);
      await settle(tester);
      expect(window.session.tracks.sideCars.active, isNull);
    }
    expect(said, ['A', 'B', null, 'A']);
  });

  _test('ask over the subtitles that are on', _Window.new, (
    tester,
    window,
  ) async {
    final FilmControls(:prompts) = window.film;
    Future<void> put({required bool on}) async {
      window.engine.setTracks([
        TrackInfo(
          ref: const TrackRef(TrackType.text, '1'),
          label: 'English',
          selected: on,
        ),
      ]);
      await tester.idle();
    }

    await put(on: false);
    expect(prompts.subtitles, isNull);
    await put(on: true);
    expect(prompts.subtitles, (
      settings: window.session.settings.value,
      byEngine: true,
    ));
    await put(on: false);
    expect(prompts.subtitles, isNull);

    // A file that the app draws is no track of the engine's.
    final files = window.session.tracks.sideCars;
    final read = files.select(files.addViewerTrack(Uri.parse('file:///a.srt')));
    expect(prompts.subtitles?.byEngine, isFalse);
    await read;
  });

  group('the button that skips a part', () {
    _Window within(PlayerFormFactor form) =>
        _Window(form: form, episode: firstEpisode, segments: [_intro]);
    bool shows(_Window window) => window.film.prompts.prompt is SkipPrompt;

    /// The film is at [second] now, and has played there for less than one.
    Future<void> goTo(
      WidgetTester tester,
      _Window window,
      int second, {
      bool paused = false,
    }) async {
      await report(
        tester,
        window.engine,
        position: Duration(seconds: second),
        paused: paused,
      );
      await settle(tester);
    }

    Future<void> hide(WidgetTester tester, _Window window) async {
      window.ui.chrome.dismiss();
      await tester.pump();
      expect(window.film.mode.value, ChromeMode.hidden);
    }

    /// Its ten seconds go by in the part, with the controls away.
    Future<void> outlast(WidgetTester tester, _Window window) async {
      await hide(tester, window);
      await goTo(tester, window, 70);
      expect(shows(window), isTrue);
      await playFor(tester, const Duration(seconds: 10));
      expect(shows(window), isFalse);
    }

    for (final form in PlayerFormFactor.values) {
      _test(
        'shows for ten seconds, then with the controls alone: ${form.name}',
        () => within(form),
        (tester, window) async {
          final FilmControls(:prompts) = window.film;
          await hide(tester, window);
          await goTo(tester, window, 70);
          prompts.placed(const Rect.fromLTWH(600, 400, 120, 40));
          expect(prompts.cornerAt.value, isNotNull);
          await playFor(tester, const Duration(seconds: 9));
          expect(shows(window), isTrue);
          await playFor(tester, const Duration(seconds: 1));
          expect(shows(window), isFalse);
          expect(prompts.cornerAt.value, isNull);

          window.ui.showSeekBar();
          expect(window.film.mode.value, ChromeMode.seekBar);
          expect(shows(window), isFalse);
          window.ui.chrome.poke();
          expect(shows(window), isTrue);
          await hide(tester, window);
          expect(shows(window), isFalse);

          window.ui.chrome.poke(hold: true);
          await goTo(tester, window, 119);
          expect(shows(window), isTrue);
          await goTo(tester, window, 121);
          expect(shows(window), isFalse, reason: 'the part is over');
          window.ui.chrome.release();
        },
      );
    }

    _test(
      'counts neither a pause, nor a drag, nor while something lies over it',
      () => within(PlayerFormFactor.phone),
      (tester, window) async {
        final FilmControls(:prompts) = window.film;
        const long = Duration(seconds: 15);
        await hide(tester, window);
        await goTo(tester, window, 70, paused: true);
        await hide(tester, window);
        await playFor(tester, long);
        expect(shows(window), isTrue);

        await goTo(tester, window, 70);
        window.film.seekBar.scrubStart(.02);
        expect(prompts.dragged, isTrue);
        await playFor(tester, long);
        window.film.seekBar.scrubCancel();
        await hide(tester, window);
        expect(shows(window), isTrue);

        window.film.covered = true;
        expect(shows(window), isFalse);
        await playFor(tester, long);
        window.film.covered = false;
        expect(shows(window), isTrue);

        await playFor(tester, const Duration(seconds: 10));
        expect(shows(window), isFalse);
      },
    );

    _test(
      'has them once more where the film comes into the part again',
      () => within(PlayerFormFactor.phone),
      (tester, window) async {
        await outlast(tester, window);
        await goTo(tester, window, 62);
        expect(shows(window), isFalse, reason: 'it was in it all along');
        for (final outside in const [30, 130]) {
          await goTo(tester, window, outside);
          await outlast(tester, window);
        }
      },
    );

    _test(
      'has them only once where the film opens anew',
      () => within(PlayerFormFactor.phone),
      (tester, window) async {
        await outlast(tester, window);
        window.session.pickSource(1, onTrial: false);
        await settle(tester);
        expect(window.session.viewState.value.pictureUp, isFalse);
        await goTo(tester, window, 75);
        expect(window.session.viewState.value.pictureUp, isTrue);
        await hide(tester, window);
        expect(shows(window), isFalse);
        window.ui.chrome.poke();
        expect(shows(window), isTrue);
      },
    );

    _test(
      "doesn't go from under the pointer or the keyboard",
      () => within(PlayerFormFactor.desktop),
      (tester, window) async {
        final FilmControls(:prompts) = window.film;
        const long = Duration(seconds: 12);
        await hide(tester, window);
        await goTo(tester, window, 70);
        prompts.hovered = true;
        await playFor(tester, long);
        expect(shows(window), isTrue);
        prompts.hovered = false;
        expect(shows(window), isFalse);

        await goTo(tester, window, 30);
        await goTo(tester, window, 70);
        window.focus.at = PlayerStop.skip;
        await playFor(tester, long);
        await hide(tester, window);
        expect(shows(window), isTrue);
        window.focus.at = null;
        window.ui.chrome.poke();
        await hide(tester, window);
        expect(shows(window), isFalse);
      },
    );

    _test(
      'gives a TV the film back, and is one step over the seek bar then',
      () => within(PlayerFormFactor.tv),
      (tester, window) async {
        final _Window(:focus, :film) = window;
        // What draws them tells the focus of the controls.
        void follow() =>
            focus.present(controls: film.mode.value == ChromeMode.full);
        film.mode.addListener(follow);
        await hide(tester, window);
        await goTo(tester, window, 70);
        expect(focus.at, PlayerStop.skip);
        await playFor(tester, const Duration(seconds: 10));
        expect(shows(window), isFalse);
        expect(focus.at, isNull);

        // OK is the film's again, and brings the controls as ever.
        window.engine.calls.clear();
        window.key(PlayerKey.ok);
        await tester.idle();
        expect(told(window.engine), contains('pause'));
        expect(window.film.mode.value, ChromeMode.full);
        expect(shows(window), isTrue);
        expect(focus.at, PlayerStop.playPause);
        focus
          ..move(StopMove.up)
          ..move(StopMove.up);
        expect(focus.at, PlayerStop.skip);
        await hide(tester, window);
        expect(shows(window), isFalse);
        expect(focus.at, isNull);
      },
    );

    _test('is news once in its part', () => within(PlayerFormFactor.phone), (
      tester,
      window,
    ) async {
      final FilmControls(:prompts) = window.film;
      await hide(tester, window);
      await goTo(tester, window, 70);
      expect(prompts.isNews, isTrue);
      await playFor(tester, const Duration(seconds: 10));
      window.ui.chrome.poke();
      expect(shows(window), isTrue);
      expect(prompts.isNews, isFalse);
      await goTo(tester, window, 30);
      await goTo(tester, window, 70);
      expect(prompts.isNews, isTrue);
    });
  });

  _test('leave through their window', _Window.new, (tester, window) async {
    window.film.input.press(PlayerKey.stop, KeyPhase.down);
    expect(window.left, 1);
  });

  _test('call a track and a file what the panel calls them', _Window.new, (
    tester,
    window,
  ) async {
    final l10n = window.film.l10n;
    final commands = window.film.commands;
    // The names of the rows that pick something, without "Off".
    List<String> named(PanelContent<Object> panel) => [
      for (final row in panel.rows)
        if (row case PanelOption(:final does, :final title)
            when does is PickAudio ||
                does is PickSubtitle && does.track != null ||
                does is PickSubtitleFile)
          title,
    ];
    List<TrackInfo> tracks(TrackType type, int on) => [
      TrackInfo(ref: TrackRef.off(type), label: 'Disable'),
      for (final (i, (label, language)) in const [
        ('', null),
        ('Track 2', 'hi'),
        ('', null),
        ('eng', null),
      ].indexed)
        TrackInfo(
          ref: TrackRef(type, '${type.name}$i'),
          label: label,
          language: language,
          selected: i == on,
        ),
    ];
    Future<void> play(TrackType type, int on) async {
      window.engine.setTracks(tracks(type, on));
      await tester.idle();
    }

    const own = ['Track 1', 'Hindi', 'Track 3', 'English'];
    await play(TrackType.audio, 0);
    expect(
      named(
        audioContent(
          AudioFacts(tracks: window.engine.tracks),
          television: true,
          l10n: l10n,
        ),
      ),
      own,
    );
    for (var on = 0; on < own.length; on++) {
      await play(TrackType.audio, on);
      expect(commands.nextTrack(audio: true)?.name, own[(on + 1) % own.length]);
    }

    final files = window.session.tracks.sideCars
      ..replaceSourceTracks([
        for (final (address, label) in [
          ('https://site.test/caf%C3%A9.srt', null),
          ('https://site.test/100%25.srt', null),
          ('https://site.test/x.srt', 'Commentary'),
        ])
          (
            url: Uri.parse(address),
            label: label,
            language: null,
            headersFor: null,
          ),
      ]);
    await play(TrackType.text, 3);
    final all = named(
      subtitlesContent(
        SubtitleFacts(
          tracks: window.engine.tracks,
          files: [
            for (final file in files.tracks) (file, files.statusOf(file)),
          ],
        ),
        television: true,
        l10n: l10n,
      ),
    );
    expect(all, [...own, 'café.srt', '100%.srt', 'Commentary']);
    for (var on = 0; on < own.length; on++) {
      await play(TrackType.text, on);
      expect(commands.subtitle, all[on]);
    }
    for (var next = own.length; next < all.length; next++) {
      expect(commands.nextTrack(audio: false)?.name, all[next]);
      await tester.idle();
      expect(commands.subtitle, all[next]);
    }
  });
}
