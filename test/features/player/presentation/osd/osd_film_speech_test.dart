// What a screen reader says of a film that mpv's own window shows: what a key
// has changed, what the film does by itself, what the viewer is asked and what
// the keys have reached. Each once, and nothing while nothing happens.

import 'dart:async' show scheduleMicrotask, unawaited;

import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart' show NfToast;
import 'package:sky_core/sky_core.dart'
    show Episode, MultimediaItem, StreamResult;
import 'package:sky_player_mpv/osd.dart' show OsdTextMeasurer;
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';
import 'package:sky_player_platform_interface/testing.dart';
import 'package:skystream/core/models/torrent_status.dart';
import 'package:skystream/core/storage/history_repository.dart';
import 'package:skystream/features/player/application/panel_data.dart';
import 'package:skystream/features/player/application/player_controller.dart';
import 'package:skystream/features/player/application/player_session.dart';
import 'package:skystream/features/player/application/player_ui_controller.dart'
    show ChromeMode;
import 'package:skystream/features/player/data/player_platform_service.dart';
import 'package:skystream/features/player/presentation/film_controls.dart';
import 'package:skystream/features/player/presentation/input/player_readout.dart';
import 'package:skystream/features/player/presentation/osd/osd_film.dart';
import 'package:skystream/features/player/presentation/osd/osd_focus.dart';
import 'package:skystream/features/player/presentation/osd/osd_speech.dart';
import 'package:skystream/features/player/presentation/osd/panel/panel_face.dart';
import 'package:skystream/features/player/presentation/screen/panel/panel_host.dart'
    show PanelParts;
import 'package:skystream/features/player/presentation/view_models/player_dial.dart';
import 'package:skystream/features/player/presentation/view_models/player_panel_model.dart'
    show PanelEpisode, PanelOption, PanelStepper, PanelTag;
import 'package:skystream/features/player/presentation/view_models/player_stops.dart';
import 'package:skystream/features/settings/presentation/player_settings_provider.dart';
import 'package:skystream/features/skip/data/skip_service.dart';
import 'package:skystream/l10n/generated/app_localizations_en.dart';

import '../../support/film_session.dart';
import '../../support/neutral_player_harness.dart';
import '../../support/osd_corner.dart';
import '../../support/osd_panel_app.dart';
import '../../vlc_screen_harness.dart';

final _l10n = AppLocalizationsEn();

final _torrent = TorrentStatus(
  title: 'Harbour Lights 1080p',
  status: 'Torrent working',
  downloadSpeed: 2500000,
  uploadSpeed: 0,
  seeds: 142,
  peers: 180,
  totalSize: 1000000000,
  bytesRead: 3000000,
  loadedBytes: 250000000,
  data: const {},
);

/// Longer than anything waits to be said.
const _longer = Duration(milliseconds: 600);

/// Where every title was left.
class _LeftAt extends NoHistory {
  _LeftAt(this.place);

  final Duration place;

  @override
  ({int positionMs, int durationMs, int updatedAtMs})? placeOf(
    MultimediaItem item, [
    Episode? episode,
  ]) => (
    positionMs: place.inMilliseconds,
    durationMs: filmLength.inMilliseconds,
    updatedAtMs: 0,
  );
}

/// A film in a window of mpv's, which is a fake, and what is said of it.
class _Film extends FilmSession implements ControlsWindow {
  _Film(super.form, {super.episode, super.segments, super.links, this.leftAt})
    : super(
        overrides: [
          if (leftAt != null)
            historyRepositoryProvider.overrideWithValue(_LeftAt(leftAt)),
        ],
        capabilities: FakePlayerEngine.everything.copyWith(
          controlsDrawnByEngine: true,
          ownsWindow: true,
          pip: false,
        ),
      );

  /// Where the viewer had left it, if they had.
  final Duration? leftAt;

  final focus = OsdFocus(direction: () => TextDirection.ltr);
  late final FilmControls film;
  late final OsdFilm drawn;
  final _said = <String>[];
  late final speech = OsdSpeech(say: _hear, back: () => 'Back');
  FakeEngineOsd get osd => engine.osd!;

  /// What was said since the last call.
  List<String> get heard {
    final said = [..._said];
    _said.clear();
    _messages.clear();
    return said;
  }

  /// The same as the system is told it: what is said in one go is one message
  /// (`NfLive.say`).
  List<String> get messages {
    final told = [for (final lines in _messages) lines.join('\n')];
    heard;
    return told;
  }

  final _messages = <List<String>>[];
  bool _isGoing = false;

  void _hear(String words) {
    _said.add(words);
    if (_isGoing) return _messages.last.add(words);
    _isGoing = true;
    _messages.add([words]);
    scheduleMicrotask(() => _isGoing = false);
  }

  Future<void> show(WidgetTester tester) async {
    make();
    leftAt == null ? await play(tester) : await play(tester, from: leftAt!);
    osd.resize(const Size(1440, 810));
    film = FilmControls(
      session: session,
      controller: PlayerController(session),
      ui: ui,
      focus: focus,
      window: this,
      l10n: _l10n,
      playsNext: () => true,
      setRemaining: (remaining) => container
          .read(playerSettingsProvider.notifier)
          .setShowRemainingTime(remaining),
      systemVolume: () => volume,
      brightness: QuietBrightness(),
    );
    drawn = OsdFilm(
      film,
      focus,
      osd: osd,
      window: engine.window,
      app: StandInApp(),
      words: (
        l10n: _l10n,
        back: 'Back',
        direction: TextDirection.ltr,
        scaler: TextScaler.noScaling,
      ),
      moves: (_) => false,
      onKey: speech.key,
    );
    speech.film(film, focus, drawn);
  }

  Future<void> key(WidgetTester tester, String key) async {
    osd.press(key);
    await tester.pump(const Duration(milliseconds: 40));
  }

  @override
  Future<void> openPanel(PlayerPanelTab tab) => drawn.openPanel(
    PanelParts(
      playback: session.playback,
      actions: film.controller,
      data: session.panelData,
    ),
    app: panelAppOf(container),
    tab: tab,
  );

  @override
  bool get hasRoomBeside => false;
  @override
  Future<void> openParty() async {}

  @override
  Future<void> openDial(PlayerDial dial) => drawn.openDial(dial);

  /// The controls come, and the keys are at [stop].
  Future<void> goTo(WidgetTester tester, PlayerStop stop) async {
    ui.chrome.poke();
    await tester.pump(_longer);
    focus.returnTo(stop);
    await tester.pump(_longer);
    heard;
  }

  @override
  void leave() {}

  Future<void> close(WidgetTester tester) async {
    speech.leave();
    drawn.dispose();
    film.dispose();
    focus.dispose();
    await dispose(tester);
  }
}

void _test(
  String name,
  Future<void> Function(WidgetTester tester, _Film film) body, {
  _Film Function() make = _desktop,
}) => testWidgets(name, (tester) async {
  final film = make();
  await film.show(tester);
  await body(tester, film);
  await film.close(tester);
});

_Film _desktop() => _Film(PlayerFormFactor.desktop);

void main() {
  setUpAll(OsdTextMeasurer.load);
  setUp(installEngineMocks);
  tearDown(removeEngineMocks);

  test('a toast is said with its title', () {
    final heard = <String>[];
    OsdSpeech(say: heard.add, back: () => 'Back')
      ..toast(const NfToast('Kept for later', title: 'Harbour Lights'))
      ..toast(const NfToast('Kept for later', title: 'Harbour Lights'))
      ..toast(const NfToast('It has gone'));
    expect(heard, ['Harbour Lights, Kept for later', 'It has gone']);
  });

  group('what a key has changed', () {
    _test('is said once it stands still, and only as it is then', (
      tester,
      film,
    ) async {
      film.osd.down('DOWN');
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 200));
        film.osd.repeat('DOWN');
      }
      film.osd.up('DOWN');
      await tester.pump(const Duration(milliseconds: 100));
      expect(film.heard, isEmpty);
      final now = (film.film.readout.value! as SaidVolume).level;
      await tester.pump(_longer);
      expect(film.heard, [_l10n.playerNameAndState('Volume', '$now%')]);
      await tester.pump(const Duration(seconds: 3));
      expect(film.heard, isEmpty);
    });

    _test('is said of a seek as all of its steps, with the new place', (
      tester,
      film,
    ) async {
      for (var i = 0; i < 3; i++) {
        await film.key(tester, 'RIGHT');
        await tester.pump(const Duration(milliseconds: 200));
      }
      final place = film.film.seekBar.value.spoken(_l10n);
      await tester.pump(_longer);
      expect(film.heard, ['${_l10n.playerForwardSeconds(30)}\n$place']);
    });

    _test('is not said when it has not happened', (tester, film) async {
      film.film.readout.say(const SaidSeek(Duration(seconds: 10)));
      await tester.pump(const Duration(milliseconds: 100));
      film.film.readout.clear();
      await tester.pump(_longer);
      expect(film.heard, isEmpty);
    });

    _test('is said at once where it is a choice', (tester, film) async {
      film.film.press(PlayerStop.resize);
      final fit = film.film.readout.value! as SaidFit;
      expect(fit.fit, VideoFit.crop);
      expect(film.heard, [_l10n.zoom]);
      // From one to the next: the first, and where it ends.
      for (final name in ['Hindi', 'Kannada', 'Tamil']) {
        film.film.readout.say(SaidTrack(name, audio: true));
        await tester.pump(const Duration(milliseconds: 100));
      }
      await tester.pump(_longer);
      expect(film.heard, [_l10n.playerNameAndState(_l10n.audio, 'Tamil')]);
    });

    _test('is not said any more once the film has gone', (tester, film) async {
      await film.key(tester, 'm');
      film.speech.leave();
      await tester.pump(_longer);
      await film.key(tester, 'm');
      await tester.pump(_longer);
      expect(film.heard, isEmpty);
    });
  });

  _test('what the film waits for is said once', (tester, film) async {
    await playFor(tester, const Duration(seconds: 20));
    film.engine.fail(FailureKind.network);
    await settle(tester);
    expect(film.heard, [_l10n.playerReconnecting]);
    await tester.pump(const Duration(seconds: 3));
    expect(film.heard, isEmpty);
  });

  group('paused and playing', () {
    _test('are said as the viewer does it, and not as the film starts', (
      tester,
      film,
    ) async {
      await tester.pump(_longer);
      expect(film.heard, isEmpty);
      await film.key(tester, 'SPACE');
      await tester.pump(_longer);
      expect(film.heard, [_l10n.paused]);
      await film.key(tester, 'SPACE');
      await tester.pump(_longer);
      expect(film.heard, [_l10n.playing]);
    });

    _test('are said as a headset or the system does it', (tester, film) async {
      await film.engine.pause();
      await tester.pump(_longer);
      expect(film.heard, [_l10n.paused]);
    });

    _test('are not said of a moment, nor of a wait for data', (
      tester,
      film,
    ) async {
      await film.engine.pause();
      await tester.pump(const Duration(milliseconds: 300));
      await film.engine.play();
      await tester.pump(_longer);
      for (final state in [PlaybackState.buffering, PlaybackState.ready]) {
        await report(tester, film.engine, state: state);
        await tester.pump(_longer);
      }
      expect(film.heard, isEmpty);
    });

    _test('a wait for data that goes on is said, and once', (
      tester,
      film,
    ) async {
      const wait = PlaybackState.buffering;
      for (var i = 1; i < 3; i++) {
        final place = Duration(minutes: i);
        await report(tester, film.engine, position: place);
        await tester.pump(_longer);
        await report(tester, film.engine, state: wait, position: place);
        await tester.pump(const Duration(milliseconds: 2400));
        expect(film.heard, isEmpty);
        await tester.pump(const Duration(milliseconds: 200));
        expect(film.heard, [_l10n.loading]);
        await tester.pump(const Duration(seconds: 15));
        expect(film.heard, isEmpty);
        await report(tester, film.engine, position: place);
        await tester.pump(_longer);
        expect(film.heard, isEmpty);
      }
      // The viewer has paused it: they wait for nothing.
      await film.engine.pause();
      await tester.pump(_longer);
      expect(film.heard, [_l10n.paused]);
      await report(tester, film.engine, state: wait, paused: true);
      await tester.pump(const Duration(seconds: 3));
      expect(film.heard, isEmpty);
    });

    _test('are not said as it comes to its end', (tester, film) async {
      await report(tester, film.engine, paused: true, position: filmLength);
      await tester.pump(const Duration(milliseconds: 100));
      await report(
        tester,
        film.engine,
        state: PlaybackState.ended,
        paused: true,
        position: filmLength,
      );
      await tester.pump(_longer);
      expect(film.heard, isNot(contains(_l10n.paused)));
    });
  });

  group('what the viewer is asked', () {
    _Film withIntro(PlayerFormFactor form) => _Film(
      form,
      episode: firstEpisode,
      segments: [
        SkipSegment(startTime: 60, endTime: 120, type: SkipType.intro),
      ],
    );

    Future<void> goTo(WidgetTester tester, _Film film, Duration place) async {
      await report(tester, film.engine, position: place);
      await tester.pump(const Duration(milliseconds: 40));
    }

    _test(
      'to skip is said once, however long it stands there',
      make: () => withIntro(PlayerFormFactor.desktop),
      (tester, film) async {
        await goTo(tester, film, const Duration(seconds: 70));
        expect(film.heard, [_l10n.skipIntro]);
        for (var at = 72; at < 130; at += 2) {
          await goTo(tester, film, Duration(seconds: at));
          await tester.pump(_longer);
        }
        expect(film.film.prompts.prompt, isNull);
        expect(film.heard, isEmpty);
      },
    );

    _test(
      'to skip is not said again as the controls bring it back',
      make: () => withIntro(PlayerFormFactor.desktop),
      (tester, film) async {
        await goTo(tester, film, const Duration(seconds: 70));
        expect(film.heard, [_l10n.skipIntro]);
        await playFor(tester, const Duration(seconds: 10));
        expect(film.film.prompts.prompt, isNull);
        film.showControls();
        await tester.pump(_longer);
        expect(film.film.prompts.prompt, isNotNull);
        expect(film.heard, isEmpty);

        await goTo(tester, film, const Duration(seconds: 30));
        await goTo(tester, film, const Duration(seconds: 70));
        expect(film.heard, [_l10n.skipIntro]);
      },
    );

    _test(
      'to skip is said once where it takes the focus',
      make: () => withIntro(PlayerFormFactor.tv),
      (tester, film) async {
        film.osd.leave();
        await tester.pump(const Duration(seconds: 5));
        expect(film.film.mode.value, ChromeMode.hidden);
        film.heard;
        await goTo(tester, film, const Duration(seconds: 70));
        await tester.pump(_longer);
        expect(film.focus.at, PlayerStop.skip);
        expect(film.heard, [_l10n.skipIntro]);
      },
    );

    _test(
      'about the beginning is said with why',
      make: () =>
          _Film(PlayerFormFactor.desktop, leftAt: const Duration(minutes: 20)),
      (tester, film) async {
        expect(film.heard, ['${_l10n.startOver}\nPaused at 20:00']);
        // The controls go, and come back with it.
        await tester.pump(const Duration(seconds: 8));
        expect(film.heard, isEmpty);
      },
    );

    _test(
      'of the next episode is said once, and not each second',
      make: () => _Film(PlayerFormFactor.desktop, episode: firstEpisode),
      (tester, film) async {
        await goTo(tester, film, filmLength - const Duration(seconds: 10));
        expect(film.heard, [
          '${_l10n.upNext}: S1 E2 · The Hollow\nStarts by itself after 15 seconds',
        ]);
        await playFor(tester, const Duration(seconds: 6));
        expect(film.film.prompts.countdown!.value, lessThan(15));
        expect(film.heard, isEmpty);
      },
    );

    _test('at the end comes before its first button', (tester, film) async {
      await report(
        tester,
        film.engine,
        state: PlaybackState.ended,
        position: filmLength,
      );
      await settle(tester);
      expect(film.heard, [_l10n.playerFinished('Harbour Lights'), _l10n.close]);
      await film.key(tester, 'RIGHT');
      expect(film.heard, [_l10n.startOver]);
    });
  });

  group('the button that the keys have reached', () {
    _test('is said by its name, with its state', (tester, film) async {
      final seekBar = film.film.seekBar.value.spoken(_l10n);
      final heard = <String>[];
      for (var i = 0; i < 10; i++) {
        await film.key(tester, 'TAB');
        heard.addAll(film.heard);
        await tester.pump(_longer);
        expect(film.heard, isEmpty);
      }
      expect(heard, [
        'Back',
        seekBar,
        'Pause',
        // The clock.
        '$seekBar, Show time left',
        'Options',
        'Volume',
        'Speed: 1x',
        'Resize: Fit',
        'Fullscreen',
        'Back',
      ]);
    });

    _test('is said of a held key as the first and the last', (
      tester,
      film,
    ) async {
      film.osd.down('TAB');
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(milliseconds: 100));
        film.osd.repeat('TAB');
      }
      film.osd.up('TAB');
      await tester.pump(_longer);
      expect(film.focus.at, PlayerStop.options);
      expect(film.heard, ['Back', 'Options']);
    });

    _test('is said anew as a press changes it', (tester, film) async {
      await film.seeds(tester, _torrent);
      film.ui.chrome.poke();
      await tester.pump(_longer);
      film.focus.returnTo(PlayerStop.torrentStats);
      expect(film.heard, ['Torrent stats: Off']);
      await tester.pump(_longer);
      await film.key(tester, 'ENTER');
      await tester.pump(_longer);
      expect(film.heard, ['Torrent stats: On']);
    });

    _test('is said as the clock goes to what is left', (tester, film) async {
      film.ui.chrome.poke();
      await tester.pump(_longer);
      film.focus.returnTo(PlayerStop.clock);
      await tester.pump(_longer);
      final model = film.film.seekBar.value;
      expect(film.heard, ['${model.spoken(_l10n)}, Show time left']);
      await film.key(tester, 'ENTER');
      await settle(tester);
      expect(film.heard, [
        '${model.spoken(_l10n, remaining: true)}, Show time played',
      ]);
    });

    _test('is not said for what changes elsewhere', (tester, film) async {
      await film.goTo(tester, PlayerStop.clock);
      await playFor(tester, const Duration(seconds: 1));
      await film.key(tester, 'm');
      await tester.pump(_longer);
      expect(film.focus.at, PlayerStop.clock);
      expect(film.heard, ['Volume: 0%']);
    });

    _test('is not said as the focus only leaves', (tester, film) async {
      await film.key(tester, 'TAB');
      expect(film.heard, ['Back']);
      await tester.pump(_longer);
      await film.key(tester, 'ESC');
      expect(film.focus.at, isNull);
      await tester.pump(_longer);
      expect(film.heard, isEmpty);
    });

    _test(
      'is said again as the controls come back to it',
      make: () => _Film(PlayerFormFactor.tv),
      (tester, film) async {
        for (var i = 0; i < 2; i++) {
          await tester.pump(const Duration(seconds: 6));
          expect(film.film.mode.value, ChromeMode.hidden);
          expect(film.focus.at, isNull);
          film.heard;
          await film.key(tester, 'UP');
          expect(film.focus.at, PlayerStop.playPause);
          expect(film.heard, ['Pause']);
        }
      },
    );

    _test('says nothing as time goes by', (tester, film) async {
      await film.key(tester, 'TAB');
      await film.key(tester, 'TAB');
      expect(film.focus.at, PlayerStop.seekBar);
      await tester.pump(_longer);
      expect(film.heard, hasLength(2));
      await playFor(tester, const Duration(seconds: 3));
      expect(film.heard, isEmpty);
    });
  });

  group('the options panel', () {
    _test('says its tab, and then the row that has the focus', (
      tester,
      film,
    ) async {
      await film.key(tester, 'o');
      expect(film.heard, [
        _l10n.sources,
        allOf(startsWith('One, '), contains(_l10n.playerNowPlaying)),
      ]);
      await tester.pump(_longer);
      await film.key(tester, 'DOWN');
      expect(film.heard, [startsWith('Two')]);
      await tester.pump(const Duration(seconds: 3));
      expect(film.heard, isEmpty);
    });

    // It asks the engine who decodes the film, and has its answer a moment later.
    // Said, that would cut off the name of the tab.
    _test('does not say its first row anew for what comes at once', (
      tester,
      film,
    ) async {
      film.engine.statsNow = const PlaybackStats(
        route: 'fake',
        hardwareVideo: false,
      );
      await film.key(tester, 'o');
      expect(film.heard, [
        _l10n.sources,
        isNot(contains(_l10n.playerPanelSourceSoftware)),
      ]);
      await tester.pump(const Duration(seconds: 6));
      expect(film.heard, isEmpty);
      final row = film.drawn.over!.says!;
      expect(row, contains(_l10n.playerPanelSourceSoftware));
      await film.key(tester, 'DOWN');
      await tester.pump(_longer);
      await film.key(tester, 'UP');
      await tester.pump(_longer);
      expect(film.heard, [startsWith('Two'), row]);
    });

    _test('says the button that has opened it, once it has closed', (
      tester,
      film,
    ) async {
      await film.goTo(tester, PlayerStop.options);
      await film.key(tester, 'ENTER');
      await tester.pump(_longer);
      film.heard;
      await film.key(tester, 'ESC');
      await tester.pump(_longer);
      expect(film.heard, [_l10n.options]);
    });

    _test('says nothing of a row to somebody with a mouse', (
      tester,
      film,
    ) async {
      film.film.press(PlayerStop.options);
      await tester.pump(_longer);
      expect(film.heard, [_l10n.sources]);
    });

    _test(
      'says each of two rows that say the same',
      make: () => _Film(
        PlayerFormFactor.desktop,
        links: [
          for (final file in ['a', 'b', 'c', 'd'])
            StreamResult(url: 'https://site.test/$file.mp4', source: 'Nimbus'),
        ],
      ),
      (tester, film) async {
        await film.key(tester, 'o');
        await tester.pump(_longer);
        film.heard;
        for (var i = 0; i < 2; i++) {
          await film.key(tester, 'DOWN');
          await tester.pump(_longer);
          expect(film.heard, [startsWith('Nimbus')]);
        }
        // Faster than words are read: the last one is heard.
        await film.key(tester, 'UP');
        await tester.pump(const Duration(milliseconds: 200));
        await film.key(tester, 'DOWN');
        film.heard;
        await tester.pump(_longer);
        expect(film.heard, [startsWith('Nimbus')]);
      },
    );

    _test('says which tab the keys are at, and which is open', (
      tester,
      film,
    ) async {
      await film.key(tester, 'o');
      await tester.pump(_longer);
      film.heard;
      while (!film.drawn.over!.isNamed) {
        await film.key(tester, 'UP');
        await tester.pump(_longer);
      }
      expect(film.heard.last, 'Sources, Selected');
      await film.key(tester, 'RIGHT');
      final [next] = film.heard;
      expect(next, isNot(contains('Selected')));
      await tester.pump(_longer);
      await film.key(tester, 'ENTER');
      await tester.pump(_longer);
      expect(film.heard, ['$next, Selected']);
    });
  });

  group('a dial', () {
    _test('says its name with its value, and that once it stands still', (
      tester,
      film,
    ) async {
      await film.goTo(tester, PlayerStop.volume);
      await film.key(tester, 'ENTER');
      final level = film.drawn.over!.name!;
      expect(level, startsWith('Volume: '));
      expect(film.heard, [level, 'Decrease']);
      await tester.pump(_longer);
      await film.key(tester, 'RIGHT');
      expect(film.heard, [level]);
      await tester.pump(_longer);
      film.osd.down('LEFT');
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 200));
        film.osd.repeat('LEFT');
      }
      film.osd.up('LEFT');
      expect(film.heard, isEmpty);
      await tester.pump(_longer);
      final now = film.drawn.over!.name!;
      expect(now, isNot(level));
      expect(film.heard, [now]);
    });

    _test('says a value that can be chosen, and the one that is', (
      tester,
      film,
    ) async {
      await film.goTo(tester, PlayerStop.speed);
      await film.key(tester, 'ENTER');
      await tester.pump(_longer);
      film.heard;
      await film.key(tester, 'DOWN');
      expect(film.heard, ['1x, Selected']);
      await tester.pump(_longer);
      await film.key(tester, 'RIGHT');
      expect(film.heard, ['1.25x']);
      await tester.pump(_longer);
      await film.key(tester, 'ENTER');
      await tester.pump(_longer);
      expect(film.heard, ['${_l10n.playbackSpeed}: 1.25x', '1.25x, Selected']);
      await film.key(tester, 'ESC');
      await tester.pump(_longer);
      expect(film.heard, ['Speed: 1.25x']);
    });
  });

  _test('the menu says the row that the keys are at', (tester, film) async {
    film.osd.resize(const Size(400, 300));
    await film.goTo(tester, PlayerStop.more);
    await film.key(tester, 'ENTER');
    final [first] = film.heard;
    await tester.pump(_longer);
    await film.key(tester, 'DOWN');
    final [second] = film.heard;
    expect(second, isNot(first));
    await tester.pump(_longer);
    await film.key(tester, 'ESC');
    await tester.pump(_longer);
    expect(film.heard, ['More']);
  });

  group('what belongs together is one message', () {
    _test('a card and its first button', (tester, film) async {
      await film.key(tester, 'TAB');
      await tester.pump(const Duration(milliseconds: 100));
      film.heard;
      // Not long after a button was said.
      await report(
        tester,
        film.engine,
        state: PlaybackState.ended,
        position: filmLength,
      );
      await tester.pump(_longer);
      expect(film.messages, [
        '${_l10n.playerFinished('Harbour Lights')}\n${_l10n.close}',
      ]);
    });

    _test('a choice in the menu, and the button it hangs on', (
      tester,
      film,
    ) async {
      film.osd.resize(const Size(400, 300));
      await film.goTo(tester, PlayerStop.more);
      await film.key(tester, 'ENTER');
      for (var i = 0; film.drawn.over!.says != 'Resize: Fit'; i++) {
        expect(i, lessThan(10));
        await film.key(tester, 'DOWN');
      }
      await tester.pump(_longer);
      film.heard;
      await film.key(tester, 'ENTER');
      await tester.pump(_longer);
      expect(film.messages, ['${_l10n.zoom}\nMore']);
    });

    _test('the value of a dial and the part that chose it', (
      tester,
      film,
    ) async {
      await film.goTo(tester, PlayerStop.speed);
      await film.key(tester, 'ENTER');
      await film.key(tester, 'DOWN');
      await film.key(tester, 'RIGHT');
      await tester.pump(_longer);
      film.heard;
      await film.key(tester, 'ENTER');
      await tester.pump(_longer);
      expect(film.messages, ['${_l10n.playbackSpeed}: 1.25x\n1.25x, Selected']);
    });
  });

  group('while a toast is read', () {
    // Half a second, and 0.4 s for each word: 2.5 s.
    const toast = NfToast('Kept for you until later');
    const toEnd = Duration(milliseconds: 2500);

    _test('the last of each small thing waits, and is one message', (
      tester,
      film,
    ) async {
      void seek() =>
          film.film.readout.say(const SaidSeek(Duration(seconds: 30)));
      film.speech.toast(toast);
      await tester.pump(const Duration(milliseconds: 200));
      // By a click, or a button of the keyboard's that the system hears.
      film.film.press(PlayerStop.playPause);
      seek();
      await tester.pump(toEnd - const Duration(milliseconds: 250));
      expect(film.messages, [toast.message]);
      final place = film.film.seekBar.value.spoken(_l10n);
      expect(film.film.readout.value, isNull, reason: 'it is seen no more');
      await tester.pump(const Duration(milliseconds: 100));
      expect(film.messages, [
        '${_l10n.playerForwardSeconds(30)}\n$place\n${_l10n.paused}',
      ]);
      await tester.pump(const Duration(seconds: 5));
      expect(film.heard, isEmpty);
      // The same once more is news.
      seek();
      await tester.pump(_longer);
      expect(film.heard, ['${_l10n.playerForwardSeconds(30)}\n$place']);
    });

    _test('nothing is kept that is not so any more', (tester, film) async {
      film.speech.toast(toast);
      await tester.pump(const Duration(milliseconds: 200));
      film.film.press(PlayerStop.playPause);
      film.film.readout.say(const SaidSeek(Duration(seconds: 10)));
      await tester.pump(const Duration(milliseconds: 700));
      // It can't be gone to, and the film plays again.
      film.film.readout.clear();
      film.film.press(PlayerStop.playPause);
      await tester.pump(toEnd);
      expect(film.heard, [toast.message]);
    });

    // A screen reader stops at a key, in the middle of a word.
    _test('a key has its answer, and what has waited goes with it', (
      tester,
      film,
    ) async {
      film.speech.toast(toast);
      await tester.pump(const Duration(milliseconds: 100));
      film.film.press(PlayerStop.playPause);
      await tester.pump(const Duration(seconds: 1));
      expect(film.messages, [toast.message]);
      await film.key(tester, 'TAB');
      expect(film.messages, ['Back\n${_l10n.paused}']);
      await tester.pump(toEnd);
      expect(film.heard, isEmpty);
    });

    _test('a key that pauses the film is answered', (tester, film) async {
      film.speech.toast(toast);
      await tester.pump(const Duration(milliseconds: 100));
      film.heard;
      await film.key(tester, 'SPACE');
      await tester.pump(_longer);
      expect(film.heard, [_l10n.paused]);
    });

    _test('a row that changes by itself waits, and a key is answered', (
      tester,
      film,
    ) async {
      TrackInfo text(String id, String label, {bool selected = false}) =>
          TrackInfo(
            ref: TrackRef(TrackType.text, id),
            label: label,
            language: 'hi',
            selected: selected,
          );
      film.engine.setTracks([
        text('one', 'Whole'),
        text('two', 'Signs', selected: true),
      ]);
      await tester.pump(_longer);
      await film.key(tester, 'TAB');
      unawaited(film.openPanel(PlayerPanelTab.subtitles));
      await tester.pump(_longer);
      for (var i = 0; !film.drawn.over!.says!.contains('Selected'); i++) {
        expect(i, lessThan(10));
        await film.key(tester, 'DOWN');
        await tester.pump(_longer);
      }
      film.heard;
      // The track can't be had, and the toast says why.
      film.speech.toast(toast);
      film.engine.setTracks([text('one', 'Whole'), text('two', 'Signs')]);
      await tester.pump(toEnd - const Duration(milliseconds: 100));
      expect(film.drawn.over!.says, isNot(contains('Selected')));
      expect(film.heard, [toast.message]);
      await tester.pump(const Duration(milliseconds: 200));
      expect(film.heard, [film.drawn.over!.says]);
      film.speech.toast(toast);
      await tester.pump(_longer);
      film.heard;
      await film.key(tester, 'UP');
      expect(film.heard, [film.drawn.over!.says]);
    });

    _test('a newer one is said at once, and read whole', (tester, film) async {
      film.speech.toast(toast);
      await tester.pump(const Duration(milliseconds: 2000));
      await film.key(tester, 'm');
      film.speech.toast(const NfToast('It has gone'));
      expect(film.heard, [toast.message, 'It has gone']);
      await tester.pump(const Duration(milliseconds: 1600));
      expect(film.heard, isEmpty);
      await tester.pump(const Duration(milliseconds: 200));
      expect(film.heard, ['Volume: 0%']);
    });

    _test('a dial answers, and nothing says it again', (tester, film) async {
      await film.goTo(tester, PlayerStop.volume);
      await film.key(tester, 'ENTER');
      await tester.pump(_longer);
      film.speech.toast(toast);
      film.heard;
      await film.key(tester, 'RIGHT');
      await film.key(tester, 'ENTER');
      await tester.pump(_longer);
      final level = film.drawn.over!.name!;
      expect(film.heard, contains(level));
      await tester.pump(toEnd);
      expect(film.heard, isEmpty);
    });
  });

  test('a row says what the same one says in the app, with its state', () {
    String said(RowFace face) => face.spoken(_l10n);
    expect(
      said(
        WordsFace.option(
          const PanelOption(
            id: 'hi',
            does: 'hi',
            title: 'Hindi',
            line: 'Opus, stereo',
            tags: [PanelTag('Default')],
            chosen: true,
          ),
        ),
      ),
      'Hindi, Opus, stereo, Default, Selected',
    );
    expect(
      said(
        LateFace(
          () => WordsFace.episode(
            const PanelEpisode(
              id: '1',
              does: 'one',
              title: 'Whiteout',
              progress: 0.45,
            ),
          ),
        ),
      ),
      'Whiteout, 45% watched',
    );
    expect(
      said(
        WordsFace.option(
          const PanelOption(id: 'ka', does: 'ka', title: 'Kannada', busy: true),
        ),
      ),
      'Kannada, ${_l10n.loading}',
    );
    expect(said(const SwitchFace('Outline', isOn: false)), 'Outline: Off');
    expect(
      said(
        const StepperFace(
          PanelStepper(id: 'delay', title: 'Delay', value: '+250 ms'),
        ),
      ),
      'Delay: +250 ms',
    );
  });
}
