// The controls on mpv's screen go on without the app's frames: its window is
// hidden then, and on Linux none come.

import 'package:fake_async/fake_async.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart' show DeviceClass, NfToast;
import 'package:sky_player_mpv/osd.dart'
    show FakeOsdTextMeasurer, OsdTextMeasurer, lineLift;
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart'
    hide MediaType;
import 'package:sky_player_platform_interface/testing.dart';
import 'package:skystream/features/player/application/engine_settings.dart'
    show engineSubtitleStyleFrom;
import 'package:skystream/features/player/application/playback_notifier.dart';
import 'package:skystream/features/player/application/player_notice.dart';
import 'package:skystream/features/player/application/player_ui_controller.dart'
    show ChromeMode;
import 'package:skystream/features/player/presentation/film_prompts.dart';
import 'package:skystream/features/player/presentation/input/player_readout.dart';
import 'package:skystream/features/player/presentation/osd/osd_focus.dart';
import 'package:skystream/features/player/presentation/osd/osd_dial.dart';
import 'package:skystream/features/player/presentation/osd/osd_host.dart';
import 'package:skystream/features/player/presentation/osd/osd_look.dart';
import 'package:skystream/features/player/presentation/osd/osd_menu.dart';
import 'package:skystream/features/player/presentation/osd/osd_parts.dart'
    show OsdTouch;
import 'package:skystream/features/player/presentation/osd/osd_player.dart';
import 'package:skystream/features/player/presentation/osd/panel/osd_panel.dart';
import 'package:skystream/features/player/presentation/osd/window_band.dart';
import 'package:skystream/features/player/presentation/seek_bar_controller.dart';
import 'package:skystream/features/player/presentation/view_models/player_bar.dart';
import 'package:skystream/features/player/presentation/view_models/player_prompts.dart';
import 'package:skystream/features/player/presentation/view_models/player_seek_bar.dart';
import 'package:skystream/features/player/presentation/view_models/player_stats.dart';
import 'package:skystream/features/player/presentation/view_models/player_stops.dart';
import 'package:skystream/features/player/presentation/view_models/torrent_stats.dart';
import 'package:skystream/features/settings/presentation/player_settings_provider.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

OsdWords _words([Locale locale = const Locale('en')]) => (
  l10n: lookupAppLocalizations(locale),
  back: 'Back',
  direction: locale.languageCode == 'ar'
      ? TextDirection.rtl
      : TextDirection.ltr,
  scaler: TextScaler.noScaling,
);

BarFacts _buttons({bool playing = true}) => BarFacts(
  device: DeviceClass.desktop,
  engine: const EngineCapabilities(name: 'fake', maxRate: 4),
  hasNext: true,
  playing: playing,
);

const PlayerHeading _harbour = (title: 'Harbour Lights', rest: null);

/// A player on a fake mpv.
class _Player {
  _Player(this.time) {
    playback = PlaybackNotifier(engine);
    seekBar = SeekBarController(
      playback,
      facts: const SeekFacts(device: DeviceClass.desktop),
    );
    prompts = FilmPrompts(
      playback: playback,
      focus: focus,
      device: () => DeviceClass.desktop,
      onAnswer: answers.add,
      onChip: () {},
    );
    player = make();
    at(30);
  }

  late final facts = OsdFacts(
    mode: mode,
    lines: lines,
    settings: settings,
    bar: bar,
    remaining: remaining,
    waits: waits,
    seekBar: seekBar,
    touch: touch,
    pointer: pointer,
    said: readout,
    maxVolume: () => 100,
    prompts: prompts,
    window: window,
    torrent: torrent,
    notice: notice,
    toast: toast,
    panelUp: panelUp,
    figures: figures,
  );

  OsdPlayer make() => OsdPlayer(
    osd,
    facts,
    _words(),
    menu: menu,
    panel: panel,
    dial: OsdDial(l10n: () => _words().l10n, onFilmKey: (_, _, _) {}),
  );

  final FakeAsync time;
  final engine = FakePlayerEngine();
  final osd = FakeEngineOsd();
  final mode = ValueNotifier(ChromeMode.full);
  final lines = ValueNotifier(const <TextCue>[]);
  final settings = ValueNotifier(const PlayerSettings());
  final bar = ValueNotifier((_buttons(), _harbour));
  final remaining = ValueNotifier(false);
  final waits = ValueNotifier(false);
  final touch = ValueNotifier(const OsdTouch());
  final pointer = ValueNotifier<double?>(null);
  final readout = ValueNotifier<PlayerSaid?>(null);
  final window = ValueNotifier<WindowLooks>(framedWindow);
  final torrent = ValueNotifier<TorrentStats?>(null);
  final notice = ValueNotifier<PlayerNotice?>(null);
  final toast = ValueNotifier<NfToast?>(null);
  final panelUp = ValueNotifier(false);
  final figures = ValueNotifier<PlayerStatsModel?>(null);
  final menu = OsdMenu(onFilmKey: (_, _, _) {});
  final panel = OsdPanel(
    l10n: () => _words().l10n,
    back: () => _words().back,
    onFilmKey: (_, _, _) {},
  );
  final focus = OsdFocus(direction: () => TextDirection.ltr);
  final answers = <PlayerStop>[];
  late final FilmPrompts prompts;
  late final PlaybackNotifier playback;
  late final SeekBarController seekBar;
  late final OsdPlayer player;

  /// The film is [minutes] in, and stands.
  void at(int minutes) {
    engine.emit(
      PlayerSnapshot(
        state: PlaybackState.ready,
        paused: true,
        clock: PlaybackClock.zero.stoppedAt(Duration(minutes: minutes)),
        duration: const Duration(hours: 1),
        isSeekable: true,
      ),
    );
    pass(100);
  }

  void pass(int milliseconds) =>
      time.elapse(Duration(milliseconds: milliseconds));

  String? shown(OsdLayer layer) => osd.layers[layer.index];

  /// The words among that.
  String? said(OsdLayer layer) => shown(layer)?.replaceAll(_ass, '');
  static final _ass = RegExp('{[^}]*}|[\u200e\u200f\u2060]');

  void close() {
    player.dispose();
    menu.dispose();
    panel.dispose();
    prompts.dispose();
    focus.dispose();
    seekBar.dispose();
    playback.dispose();
    engine.dispose();
    time.flushMicrotasks();
  }
}

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  // Kept for the whole app from then on.
  setUpAll(OsdTextMeasurer.load);

  /// [body] on a player, without one frame of the app's.
  void run(String name, void Function(_Player it) body) => test(name, () {
    // One that the test before it has asked for.
    if (binding.hasScheduledFrame) {
      binding
        ..handleBeginFrame(Duration.zero)
        ..handleDrawFrame();
    }
    fakeAsync((time) {
      final it = _Player(time);
      body(it);
      it.close();
      expect(it.osd.layers, isEmpty);
      expect(time.pendingTimers, isEmpty);
    });
    expect(binding.hasScheduledFrame, isFalse);
  });

  run('what changes is drawn without a frame of the app', (it) {
    expect(it.said(OsdLayer.times), contains('30:00'));
    expect(it.said(OsdLayer.title), contains('Harbour Lights'));
    it.at(31);
    expect(it.said(OsdLayer.times), contains('31:00'));
    it.remaining.value = true;
    it.pass(100);
    expect(it.said(OsdLayer.times), contains('-29:00'));
    final before = it.shown(OsdLayer.buttons);
    it.bar.value = (
      _buttons(playing: false),
      (title: 'The Old Pier', rest: 'S1 E2'),
    );
    it.pass(100);
    expect(it.said(OsdLayer.title), contains('The Old Pier'));
    expect(it.said(OsdLayer.title), isNot(contains('Local shelf')));
    expect(it.shown(OsdLayer.buttons), isNot(before));
  });

  run('the same while the app counts as hidden', (it) {
    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
    ]) {
      binding.handleAppLifecycleStateChanged(state);
    }
    addTearDown(() {
      for (final state in [
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        binding.handleAppLifecycleStateChanged(state);
      }
    });
    expect(SchedulerBinding.instance.framesEnabled, isFalse);
    it.at(45);
    expect(it.said(OsdLayer.times), contains('45:00'));
    it.waits.value = true;
    it.pass(100);
    final first = it.shown(OsdLayer.spinner);
    it.pass(200);
    expect(it.shown(OsdLayer.spinner), isNot(first));
  });

  run('hidden controls draw nothing, hear nothing and wait for nothing', (it) {
    it.mode.value = ChromeMode.hidden;
    it.pass(100);
    expect(it.osd.layers, isEmpty);
    // ignore: invalid_use_of_protected_member
    expect(it.seekBar.hasListeners, isFalse);
    // ignore: invalid_use_of_protected_member
    expect(it.bar.hasListeners, isFalse);
    expect(it.time.pendingTimers, isEmpty);

    // What changed meanwhile is there when they come back.
    it.at(50);
    it.mode.value = ChromeMode.full;
    it.pass(100);
    expect(it.said(OsdLayer.times), contains('50:00'));
  });

  run('a remote that seeks brings up the bar alone, with its time', (it) {
    it.mode.value = ChromeMode.seekBar;
    it.pass(100);
    expect(it.osd.layers.keys, {OsdLayer.scrims.index, OsdLayer.times.index});
    expect(it.said(OsdLayer.times), contains('30:00'));
    expect(it.said(OsdLayer.times), isNot(contains('/')));
  });

  run('the spinner turns while the film waits, and rests after it', (it) {
    expect(it.shown(OsdLayer.spinner), isNull);
    it.waits.value = true;
    final seen = <String?>{};
    for (var i = 0; i < 10; i++) {
      it.pass(80);
      seen.add(it.shown(OsdLayer.spinner));
    }
    expect(seen, hasLength(greaterThan(8)));
    it.waits.value = false;
    it.pass(100);
    expect(it.shown(OsdLayer.spinner), isNull);
    expect(it.time.pendingTimers, isEmpty);
  });

  run('what the player asks, says and counts comes and goes', (it) {
    it.mode.value = ChromeMode.hidden;
    it.pass(100);
    void isAlone(OsdLayer layer, String text) {
      it.pass(100);
      expect(it.osd.layers.keys, [layer.index]);
      expect(it.said(layer), contains(text));
    }

    it.readout.value = const SaidRate(1.5);
    isAlone(OsdLayer.feedback, '1.5x');
    it.readout.value = null;
    it.notice.value = const ReconnectingNotice();
    isAlone(OsdLayer.notice, 'Reconnecting');
    // What the viewer has just done goes first where it stands in the same
    // place, and only there.
    it.readout.value = const SaidRate(1.5);
    isAlone(OsdLayer.feedback, '1.5x');
    it.readout.value = const SaidVolume(40);
    it.pass(100);
    expect(it.osd.layers.keys, [
      OsdLayer.feedback.index,
      OsdLayer.notice.index,
    ]);
    it.readout.value = null;
    it.notice.value = null;
    it.toast.value = const NfToast('Back to the source before');
    isAlone(OsdLayer.toast, 'source');
    it.toast.value = null;

    it.prompts.ask(
      const UpNextPrompt(title: 'The Hollow', number: 'S1 E2'),
      null,
    );
    isAlone(OsdLayer.prompts, 'The Hollow');
    // The seconds tell for themselves, once the film plays.
    final before = it.shown(OsdLayer.prompts);
    it.engine.emit(
      PlayerSnapshot(
        state: PlaybackState.ready,
        paused: false,
        clock: PlaybackClock.zero.stoppedAt(const Duration(minutes: 59)),
        duration: const Duration(hours: 1),
        isSeekable: true,
      ),
    );
    it.pass(1100);
    expect(it.shown(OsdLayer.prompts), isNot(before));
    it.prompts.ask(null, null);
    it.pass(100);
    expect(it.osd.layers, isEmpty);
    expect(it.time.pendingTimers, isEmpty);
  });

  run('the chip goes over the subtitles as they come on, and back', (it) {
    const skip = SkipPrompt(said: 'Skip', to: Duration(minutes: 31));
    it.mode.value = ChromeMode.hidden;
    it.prompts.ask(skip, null);
    it.pass(100);
    final before = it.shown(OsdLayer.prompts);
    expect(before, isNotNull);
    // So large that a full line leaves no room beside it.
    it.prompts.ask(
      skip,
      null,
      subtitles: (
        settings: const PlayerSettings(subtitleSize: 44),
        byEngine: true,
      ),
    );
    it.pass(100);
    expect(it.shown(OsdLayer.prompts), isNot(before));
    it.prompts.ask(skip, null);
    it.pass(100);
    expect(it.shown(OsdLayer.prompts), before);
  });

  run('another size or scale draws every layer anew', (it) {
    final before = {...it.osd.layers};
    it.osd.resize(const Size(1280, 720));
    it.pass(100);
    expect(it.osd.layers.keys, before.keys);
    for (final MapEntry(key: layer, value: text) in before.entries) {
      expect(it.osd.layers[layer], isNot(text), reason: '$layer');
    }
    final small = {...it.osd.layers};
    it.osd.rescale(1.5);
    it.pass(100);
    for (final MapEntry(key: layer, value: text) in small.entries) {
      expect(it.osd.layers[layer], isNot(text), reason: '$layer');
    }
  });

  run('a window without room for them shows the picture alone', (it) {
    it.osd.resize(const Size(200, 120));
    it.waits.value = true;
    it.pass(100);
    expect(it.osd.layers, isEmpty);
    it.osd.resize(Size.zero);
    it.pass(100);
    expect(it.osd.layers, isEmpty);
    it.osd.resize(const Size(1920, 1080));
    it.pass(100);
    expect(it.shown(OsdLayer.title), isNotNull);
  });

  run('a line that the app draws goes out of the way of the panel', (it) {
    it.lines.value = [
      TextCue([CueSpan('word ' * 16)]),
    ];
    it.osd.resize(const Size(1920, 1080));
    it.pass(100);
    final alone = it.shown(OsdLayer.lines);
    it.panelUp.value = true;
    it.pass(100);
    expect(it.shown(OsdLayer.lines), isNot(alone));
    it.panelUp.value = false;
    it.pass(100);
    expect(it.shown(OsdLayer.lines), alone);
  });

  run('a line and its box end over the card of the next episode', (it) {
    it.prompts.ask(
      const UpNextPrompt(title: 'The Hollow', number: 'S1 E2'),
      null,
    );
    final l10n = _words().l10n;
    for (final screen in const [Size(800, 450), Size(1264, 711)]) {
      for (final mode in [ChromeMode.hidden, ChromeMode.full]) {
        for (final size in const [22.0, 28.0]) {
          it.mode.value = mode;
          final settings = PlayerSettings(subtitleSize: size);
          it.settings.value = settings;
          final look = OsdLook.onScreen(
            screen,
            device: DeviceClass.desktop,
            scale: 1,
            measure: const FakeOsdTextMeasurer(),
            scaler: TextScaler.noScaling,
            direction: TextDirection.ltr,
          );
          final style = engineSubtitleStyleFrom(settings);
          final (:lift, aside: _) = it.facts.clear(look, l10n);
          final end =
              screen.height *
              (1 - style.bottomOffsetFraction - lineLift(lift, style));
          // The box is mpv's, and it reaches 4 of 720 beyond letters of the usual size.
          final box = 4 * style.fontScale * screen.height / 720;
          final card = it.facts.corner(look, l10n)!;
          expect(
            card.top - end - box,
            greaterThan(7.9),
            reason: '$screen, $mode, letters of $size',
          );
        }
      }
    }
  });

  run('a line that the app draws is there in any window, and goes', (it) {
    it.mode.value = ChromeMode.hidden;
    it.osd.resize(const Size(200, 120));
    it.lines.value = const [
      TextCue([CueSpan('One')]),
    ];
    it.pass(100);
    expect(it.osd.layers.keys, [OsdLayer.lines.index]);
    expect(it.said(OsdLayer.lines), contains('One'));

    it.osd.resize(const Size(1920, 1080));
    it.pass(100);
    final low = it.shown(OsdLayer.lines);
    it.mode.value = ChromeMode.full;
    it.pass(100);
    final lifted = it.shown(OsdLayer.lines);
    expect(lifted, isNot(low));
    it.settings.value = const PlayerSettings(subtitleSize: 40);
    it.pass(100);
    expect(it.shown(OsdLayer.lines), isNot(lifted));

    it.lines.value = const [];
    it.pass(100);
    expect(it.shown(OsdLayer.lines), isNull);
    // ignore: invalid_use_of_protected_member
    expect(it.settings.hasListeners, isFalse);
  });

  run('another language is there at once', (it) {
    final before = it.shown(OsdLayer.title);
    it.player.words = _words(const Locale('ar'));
    it.pass(100);
    expect(it.shown(OsdLayer.title), isNot(before));
  });

  test('nothing is drawn after the end, also when that comes first', () {
    fakeAsync((time) {
      final it = _Player(time);
      it.make().dispose();
      it.player.dispose();
      it.pass(100);
      expect(it.osd.layers, isEmpty);
      it
        ..at(31)
        ..mode.value = ChromeMode.hidden
        ..mode.value = ChromeMode.full;
      it.pass(100);
      expect(it.osd.layers, isEmpty);
      // ignore: invalid_use_of_protected_member
      expect(it.mode.hasListeners, isFalse);
      it.close();
    });
  });
}
