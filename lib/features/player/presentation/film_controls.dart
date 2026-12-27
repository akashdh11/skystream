import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show AppLifecycleListener;
import 'package:sky_core/sky_core.dart';

import '../../../common/playback/film_party.dart' show FilmParty;
import '../../../common/playback/running_film.dart' show FilmVolume, JumpAct;
import '../../../l10n/generated/app_localizations.dart';
import '../../settings/settings.dart' show PlayerSettings;
import '../../skip/skip.dart' show SkipSegment;
import '../application/panel_data.dart' show PlayerPanelTab;
import '../application/playback_notifier.dart';
import '../application/player_controller.dart';
import '../application/player_session.dart';
import '../application/player_ui_controller.dart';
import '../application/player_view_state.dart';
import '../application/volume_controller.dart';
import '../data/player_brightness.dart';
import '../data/player_platform_service.dart' show PlayerFormFactor;
import '../data/system_volume.dart';
import '../domain/playback_progress.dart' show ResumePoint;
import '../domain/playback_value.dart' show PlaybackPhase;
import '../domain/skip_segments.dart' show segmentAt;
import '../domain/subtitle_style.dart' show SubtitlesOn;
import '../domain/volume_routing.dart';
import 'film_commands.dart';
import 'film_prompts.dart';
import 'input/film_focus.dart';
import 'input/level_swipe.dart';
import 'input/player_input.dart';
import 'input/player_readout.dart';
import 'input/seek_steps.dart';
import 'input/speed_hold.dart';
import 'player_form_factor_scope.dart';
import 'seek_bar_controller.dart';
import 'view_models/player_bar.dart';
import 'view_models/player_dial.dart';
import 'view_models/player_labels.dart';
import 'view_models/player_prompts.dart';
import 'view_models/player_seek_bar.dart';
import 'view_models/player_stops.dart';
import 'view_models/torrent_stats.dart';
import 'view_models/value_dial.dart';

/// What the controls of a film leave to the window that draws them.
abstract interface class ControlsWindow {
  /// Opens the options panel on [tab]. The future ends as it closes.
  Future<void> openPanel(PlayerPanelTab tab);

  /// Opens [dial]. The future ends as it closes.
  Future<void> openDial(PlayerDial dial);

  /// Whether it has room for the people who watch together beside the film.
  bool get hasRoomBeside;

  /// Opens their panel over the film. The future ends as it closes.
  Future<void> openParty();

  /// Closes the player.
  void leave();
}

/// The controls of a film, without anything drawn: what they show, and what a
/// key, a finger, a button and an answer do. The app's own window and mpv's draw
/// the same from it.
///
/// What changes while the film plays it follows by itself, through listenables:
/// while mpv's window is in front the app's draws no frame, and nothing that
/// waits for one would happen.
final class FilmControls {
  FilmControls({
    required this.session,
    required this.controller,
    required this.ui,
    required this.focus,
    required this.window,
    required AppLocalizations l10n,
    required bool Function() playsNext,
    required void Function(bool remaining) setRemaining,
    required SystemVolume Function() systemVolume,
    required PlayerBrightness brightness,
    this.party,
  }) : _l10n = l10n,
       _playsNext = playsNext,
       _setRemaining = setRemaining,
       _systemVolume = systemVolume,
       _brightness = brightness {
    _playback.addListener(_onPlayback);
    session.viewState.addListener(_onView);
    ui.locked.addListener(_onLock);
    seekBar.addListener(_onSeekBar);
    prompts.cornerAt.addListener(_onCorner);
    _news.addListener(_refresh);
    _played = _playback.value.isPlaying;
    _stands = _standsNow;
    // It may have been paused while none of this was there, in Android's small
    // window. Not at once: this is made while the page is built.
    if (_stands) scheduleMicrotask(_showStanding);
    // Nobody tells an app in the background that a key or a finger came up.
    _lifecycle = AppLifecycleListener(onInactive: () => input.letGo());
    _onView();
  }

  final PlayerSession session;
  final PlayerController controller;
  final PlayerUiController ui;
  final FilmFocus focus;
  final ControlsWindow window;

  /// What people who watch together have here, if the app has that and [window]
  /// can show it.
  final FilmParty? party;
  final bool Function() _playsNext;
  final void Function(bool remaining) _setRemaining;
  final SystemVolume Function() _systemVolume;
  final PlayerBrightness _brightness;

  // What is drawn.

  /// How much of the controls is drawn: [PlayerUiController.shown].
  ValueListenable<ChromeMode> get mode => _mode;
  late final _mode = ValueNotifier(ui.shown.value);

  /// The buttons and the title.
  ValueListenable<(BarFacts, PlayerHeading)> get bar => _bar;
  late final _bar = ValueNotifier(_barNow);

  /// What the viewer is asked.
  late final prompts = FilmPrompts(
    playback: _playback,
    focus: focus,
    device: () => _view.capabilities.form.device,
    onAnswer: commands.answer,
    onChip: () => input.chipCame(),
    onCard: (from, {required takesFocus}) =>
        input.cardCame(from, tookFocus: takesFocus),
  );

  /// The card of the torrent that plays, while it is up.
  ValueListenable<TorrentStats?> get torrent => _torrent;
  late final _torrent = ValueNotifier(_torrentNow);

  /// Whether the engine's figures are up: where Settings have them on, until
  /// the key for them takes them away.
  ValueListenable<bool> get figures => _figures;
  late final _figures = ValueNotifier(false);

  /// What has just changed.
  final readout = PlayerReadout();

  late final seekBar = SeekBarController(
    _playback,
    facts: _seekFacts,
    bufferedFraction: session.bufferedFraction,
    isInHand: () => session.isInHand,
    mayJump: (place) => session.may(JumpAct(place)),
  );

  // What is done.

  late final PlayerInput input = PlayerInput(
    playback: _playback,
    ui: ui,
    focus: focus,
    steps: SeekSteps(seekBar, readout),
    volume: _volume,
    hold: SpeedHold(
      _playback,
      readout,
      hasOwnSpeed: () => _view.isLive || _view.isInHand,
    ),
    commands: commands,
    onPress: press,
    mac: defaultTargetPlatform == TargetPlatform.macOS,
    ownsVolumeKeys: _view.capabilities.ownsVolumeKeys,
  );
  late final LevelSwipe levels = LevelSwipe(
    volume: _volume,
    brightness: _brightness,
    readout: readout,
    maxVolume: () => maxVolume,
    kept: ui.kept,
  );
  late final FilmCommands commands = FilmCommands(
    session: session,
    controller: controller,
    ui: ui,
    focus: focus,
    seekBar: seekBar,
    l10n: () => _l10n,
    prompt: () => prompts.prompt,
    openPanel: (tab) => unawaited(_openPanel(tab)),
    toggleStats: () {
      _figuresAway = !_figuresAway;
      _refresh();
    },
    leave: window.leave,
    onBack: () => input.spendKeys(),
    cardJustCame: () => input.cardJustCame,
  );
  late final VolumeController _volume = VolumeController(
    routing: () => _routing,
    maxVolume: () => maxVolume,
    engineVolume: () => (_playback.value.volume * 100).round(),
    setEngineVolume: (percent) => _playback.setVolume(percent / 100),
    systemFactory: _systemVolume,
    onSystemChange: (level) => levels.onSystemVolume(level),
    kept: ui.kept,
  );

  // What is told from outside.

  /// The texts, in the viewer's language.
  AppLocalizations get l10n => _l10n;
  AppLocalizations _l10n;
  set l10n(AppLocalizations l10n) {
    if (l10n == _l10n) return;
    _l10n = l10n;
    _refresh();
  }

  /// Whether nothing is to move over the film, for the device's sake
  /// (`PlayerFade.on`).
  bool weak = false;

  /// Whether the viewer wants pictures while they seek, and the engine's figures
  /// over the film: two rows of Settings.
  set wants(({bool pictures, bool figures}) wants) {
    if (wants == _wants) return;
    _wants = wants;
    _refresh();
  }

  ({bool pictures, bool figures}) _wants = (pictures: true, figures: false);

  /// Whether something lies over the player, so that the viewer can't get at it.
  bool get covered => _covered;
  bool _covered = false;
  set covered(bool covered) {
    if (covered == _covered) return;
    _covered = covered;
    if (covered) input.letGo();
    _refresh();
  }

  /// Whether the window is too small for the bars (`SmallWindow`). It has two
  /// buttons, and nothing is asked or told in it.
  bool get small => _small;
  bool _small = false;
  set small(bool small) {
    if (small == _small) return;
    _small = small;
    _onView();
  }

  // What it follows.

  PlaybackNotifier get _playback => session.playback;
  PlayerViewState get _view => session.viewState.value;
  PlayerSettings get _settings => session.settings.value;

  late final _news = Listenable.merge([
    _playback,
    session.panelData,
    session.tracks.sideCars,
    session.settings,
    readout,
    ui.chromeMode,
    ui.panelUp,
    party,
  ]);

  /// The episode after this one.
  Episode? _next;
  bool _figuresAway = false;
  bool _played = false;
  bool _stands = false;
  Timer? _paused;
  late final AppLifecycleListener _lifecycle;
  bool _disposed = false;

  void _refresh() {
    if (_disposed) return;
    seekBar.facts = _seekFacts;
    final wasUp = _mode.value == ChromeMode.full;
    _mode.value = ui.shown.value;
    _bar.value = _barNow;
    prompts.ask(
      _promptNow,
      _hintNow,
      subtitles: _subtitlesNow,
      part: _partNow,
      controls: _mode.value == ChromeMode.full,
    );
    _showOffer();
    // Not under the panel or the lock, which come back to them.
    final gone = wasUp && ui.chromeMode.value == ChromeMode.hidden;
    if (gone && !input.holds) prompts.takeFocus();
    _torrent.value = _torrentNow;
    _figures.value =
        _wants.figures &&
        !_figuresAway &&
        _playback.capabilities.stats &&
        _view.ended == null;
    _speed.value = _speedNow;
    _loudness.value = _loudnessNow;
  }

  void _onView() {
    final view = _view;
    final over = view.ended != null;
    _next = view.hasNext ? session.nextEpisode : null;
    if (over && !input.ended) input.letGo();
    // Its answers are all there is now, where there is room for them.
    if (over && !_small) focus.present(controls: false, rows: const []);
    input
      ..ended = over
      ..small = _small
      ..remote = view.capabilities.form == PlayerFormFactor.tv;
    _followStanding();
    _volume.watchSystem();
    _refresh();
  }

  void _onSeekBar() => prompts.dragged = seekBar.value.scrub.on;

  void _onCorner() {
    final at = prompts.cornerAt.value;
    ui.cornerAt.value = at;
    ui.cardAt.value = prompts.prompt is UpNextPrompt ? at : null;
  }

  void _onLock() {
    if (ui.locked.value) input.letGo();
    _refresh();
  }

  void _onPlayback() {
    final plays = _playback.value.isPlaying;
    _followStanding();
    // iOS stops telling of the volume while nothing plays. Asked a moment after
    // that has begun, it does again, and says what it is by then.
    if (_played && !plays) {
      _paused?.cancel();
      _paused = Timer(
        const Duration(milliseconds: 300),
        () => unawaited(_volume.readSystem()),
      );
    }
    _played = plays;
  }

  /// One that waits for others says so itself.
  bool get _standsNow => _playback.value.paused && !session.waitsForOthers;

  void _followStanding() {
    final stands = _standsNow;
    if (stands && !_stands && !input.takeOneMore()) _showStanding();
    _stands = stands;
  }

  /// Whoever paused it, a headset or the system's own controls among them: a
  /// picture that stands still with nothing over it looks like a fault.
  void _showStanding() {
    if (_disposed || ui.locked.value || _view.ended != null) return;
    ui.chrome.poke();
  }

  /// The offer of another place that the controls have come up with.
  ResumePoint? _offered;

  /// The controls come up with an offer of another place, which stands among them,
  /// and stay while it is read. Once for each: not again as the panel closes.
  void _showOffer() {
    final offer = _view.otherPlace ?? _view.resumeHint;
    if (offer == _offered || offer != null && prompts.hint == null) return;
    _offered = offer;
    if (offer == null) return;
    // Not at once: this may be while the page is built.
    scheduleMicrotask(() {
      if (!_disposed) ui.chrome.show(atLeast: PlaceHint.stays);
    });
  }

  bool get _unanswerable => _covered || _small || ui.locked.value;

  PlayerPrompt? get _promptNow {
    final view = _view;
    return PlayerPrompt.of(
      view,
      _playback.value,
      l10n: _l10n,
      next: _next,
      covered: _unanswerable,
      playsNext: view.upNext != null && _playsNext(),
    );
  }

  /// The part that can be skipped where the film is. While a source is waited for
  /// that is the one it was in.
  SkipSegment? get _partNow {
    final view = _view;
    return view.pictureUp && view.stage == PlayerStage.playing
        ? segmentAt(view.skipSegments, _playback.value.position)
        : prompts.part;
  }

  /// The subtitles that are on: those of a file that the app reads, or a track.
  SubtitlesOn? get _subtitlesNow {
    final isFile = session.tracks.sideCars.active != null;
    if (!isFile && _playback.value.activeTextId == null) return null;
    final byEngine = !isFile && _playback.capabilities.rendersTextSubtitles;
    return (settings: _settings, byEngine: byEngine);
  }

  PlaceHint? get _hintNow =>
      PlaceHint.of(_view, l10n: _l10n, covered: _unanswerable);

  TorrentStats? get _torrentNow {
    final PlayerViewState(:torrentStatus, :ended, :upNext) = _view;
    return !_small &&
            ui.kept.torrentCard &&
            torrentStatus != null &&
            ended == null &&
            upNext == null
        ? TorrentStats.of(torrentStatus)
        : null;
  }

  SeekFacts get _seekFacts {
    final view = _view;
    return SeekFacts(
      device: view.capabilities.form.device,
      live: view.isLive,
      segments: view.skipSegments,
      step: Duration(seconds: _settings.seekDuration),
      pictures: _wants.pictures,
    );
  }

  (BarFacts, PlayerHeading) get _barNow {
    final view = _view;
    final value = _playback.value;
    final settings = _settings;
    final capabilities = view.capabilities;
    final panel = session.panelData.value;
    return (
      BarFacts(
        device: capabilities.form.device,
        engine: view.engine,
        switches: BarSwitches(
          episodes: settings.showEpisodes,
          volume: settings.showVolume,
          speed: settings.showPlaybackSpeed && !view.isInHand,
          pip: settings.showPip,
          rotate: settings.showRotate,
          resize: settings.showResize,
        ),
        hasPrevious: view.hasPrevious,
        hasNext: view.hasNext,
        live: view.isLive,
        torrent: view.torrentStatus != null,
        torrentFiles: panel.files.length,
        party: _partyNow,
        devicePip: capabilities.pip,
        inPip: view.pipBeside,
        canRotate: capabilities.rotate,
        canFullscreen: capabilities.fullscreen,
        canLock: capabilities.lock,
        hasVolume: _loudnessNow != null,
        // A press while it opens again under its last picture pauses it.
        playing:
            value.isRunning ||
            session.waitsForOthers ||
            view.pictureUp && value.opensPlaying,
        paused: value.phase == PlaybackPhase.paused && !session.waitsForOthers,
        muted: _volume.level == 0,
        rate: value.rate,
        fit: view.fit,
        subtitle: commands.subtitle,
        statsShown: ui.kept.torrentCard,
        rotationHeld: view.rotationHeld,
        fullscreen: view.isFullscreen,
      ),
      playerTitle(
        _l10n,
        item: view.item,
        episode: view.episode,
        torrentFileLabel: view.torrentFileLabel,
      ),
    );
  }

  bool? get _partyNow => switch (party) {
    final party? when party.isFor(session.filmNow) => party.isOn,
    _ => null,
  };

  // The volume and the speed.

  VolumeRouting get _routing => VolumeRouting.of(
    _view.capabilities.form,
    systemFixed: _volume.systemFixed,
  );

  /// The loudest there is, in percent: what the viewer allows, as far as the
  /// engine goes.
  int get maxVolume => math
      .min(
        _settings.maxVolumePercent,
        (_playback.capabilities.maxVolume * 100).round(),
      )
      .clamp(100, 200);

  /// What the two dials show: the value in force and what can be chosen, or null
  /// when there is nothing to choose, which closes the one that is open.
  late final _speed = ValueNotifier(_speedNow);
  late final _loudness = ValueNotifier(_loudnessNow);

  ValueDial? get _speedNow {
    if (_view.isInHand) return null;
    final can = _playback.capabilities;
    return ValueDial.speed(
      _l10n,
      rate: _playback.value.rate,
      minRate: can.minRate,
      maxRate: can.maxRate,
    );
  }

  ValueDial? get _loudnessNow => ValueDial.volume(
    _l10n,
    level: _volume.level,
    min: _routing.minimum,
    max: maxVolume,
  );

  /// The dial says the speed itself, so nothing else does.
  late final _speedDial = PlayerDial(
    from: PlayerStop.speed,
    shown: _speed,
    set: (speed) => _playback.setRate(speed / 100),
  );

  late final _volumeDial = PlayerDial(
    from: PlayerStop.volume,
    shown: _loudness,
    set: (level) async => setVolume(level),
  );

  /// The volume as the viewer sees it, and what can be set here, in percent.
  FilmVolume get volume => FilmVolume(
    level: _volume.level,
    least: _routing.minimum,
    most: maxVolume,
  );

  /// Tells that [volume] may be another one.
  Listenable get volumeNews => _loudness;

  void setVolume(int percent) => readout.say(SaidVolume(_volume.set(percent)));

  void toggleMute() => readout.say(SaidVolume(_volume.toggleMute()));

  // What opens over the player.

  /// Keeps the controls while something is open. The button that has opened it,
  /// [from], has the focus again after that.
  Future<void> _over(
    Future<void> Function() open, {
    required PlayerStop? from,
  }) async {
    await ui.chrome.whileHeld(open);
    if (!_disposed && from != null) focus.returnTo(from);
  }

  void _openDial(PlayerDial dial) =>
      unawaited(_over(() => window.openDial(dial), from: focus.onBars));

  Future<void> _openPanel(PlayerPanelTab tab) async {
    if (ui.panelUp.value) return;
    // As it opens and not as it closes: a rule for the tracks would take back
    // what the viewer chooses in it.
    controller.panelOpened();
    await _openOver(() => window.openPanel(tab));
  }

  /// Beside the film they come and go at a press, and the bars stay.
  Future<void> _openParty() async {
    if (window.hasRoomBeside) {
      return ui.onPartyBeside(up: !ui.partyBeside.value);
    }
    if (!ui.panelUp.value) await _openOver(window.openParty);
  }

  /// [open] ends as the panel closes that it opens over the film.
  Future<void> _openOver(Future<void> Function() open) async {
    // The bars go as the panel comes, and the focus with them.
    final from = focus.onBars;
    ui.onPanel(up: true);
    await _over(() async {
      try {
        await open();
      } finally {
        ui.onPanel(up: false);
      }
    }, from: from);
  }

  // The bar, the lock and what is asked.

  /// One of the buttons, the clock or an answer was pressed.
  void press(PlayerStop stop) {
    if (stop.isAnswer) return prompts.answer(stop);
    ui.chrome.poke();
    final view = _view;
    switch (stop) {
      case PlayerStop.back:
        commands.backFromBar();
      case PlayerStop.playPause:
        commands.togglePlay();
      case PlayerStop.previous:
        commands.previousEpisode();
      case PlayerStop.next:
        commands.nextEpisode();
      case PlayerStop.clock:
        _setRemaining(!_settings.showRemainingTime);
      case PlayerStop.goLive:
        controller.goLive();
      case PlayerStop.people:
        unawaited(_openParty());
      case PlayerStop.options:
        commands.openOptions();
      case PlayerStop.torrentFiles:
        commands.openFiles();
      case PlayerStop.volume:
        _openDial(_volumeDial);
      case PlayerStop.speed:
        _openDial(_speedDial);
      case PlayerStop.lock:
        if (view.capabilities.lock) ui.locked.value = true;
      case PlayerStop.pip:
        controller.enterPip();
      case PlayerStop.torrentStats:
        ui.kept.torrentCard = !ui.kept.torrentCard;
        _refresh();
      case PlayerStop.rotate:
        controller.flipOrientation();
      case PlayerStop.resize:
        final fits = offeredFits(_playback.capabilities);
        final fit = fits[(fits.indexOf(view.fit) + 1) % fits.length];
        controller.setFit(fit);
        readout.say(SaidFit(fit));
      case PlayerStop.fullscreen:
        commands.toggleFullscreen();
      case PlayerStop.unlock:
        ui.locked.value = false;
      // The seek bar and the menu do it themselves, and what is asked has been
      // answered.
      case _:
        break;
    }
  }

  /// Before [ui] and the session.
  void dispose() {
    _playback.removeListener(_onPlayback);
    session.viewState.removeListener(_onView);
    ui.locked.removeListener(_onLock);
    _news.removeListener(_refresh);
    _paused?.cancel();
    _lifecycle.dispose();
    // What is held goes back to what it was, which is told no more.
    _disposed = true;
    input
      ..letGo()
      ..dispose();
    levels.dispose();
    _volume.dispose();
    seekBar.dispose();
    readout.dispose();
    prompts.dispose();
    for (final shown in [_mode, _bar, _torrent, _figures, _speed, _loudness]) {
      shown.dispose();
    }
  }
}
