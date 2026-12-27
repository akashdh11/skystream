import 'dart:async';
import 'dart:ui' show AccessibilityFeatures;

import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart' show MaterialLocalizations;
import 'package:nightfall/nightfall.dart' show DeviceClass, NfLive, NfToast;
import 'package:riverpod_annotation/experimental/scope.dart';
import 'package:sky_data/sky_data.dart' show PrefKey, PrefKeys;
import 'package:sky_player_mpv/osd.dart' show OsdScene;

import '../../../../common/device/device_facts_provider.dart';
import '../../../../common/extensions/host_checks.dart';
import '../../../../common/net/net_providers.dart' show clearanceProvider;
import '../../../../common/playback/film_party.dart'
    show FilmParty, filmPartyProvider;
import '../../../../common/playback/running_film.dart' show runningFilmProvider;
import '../../../../common/playback/window_party.dart'
    show WindowParty, windowPartyProvider;
import '../../../../common/settings/setting_value.dart' show storedPrefProvider;
import '../../../../l10n/generated/app_localizations.dart';
import '../../../settings/settings.dart'
    show playerSettingsProvider, settingSaver;
import '../../application/device_subtitle.dart';
import '../../application/every_second.dart';
import '../../application/panel_data.dart' show PlayerPanelTab;
import '../../application/player_capabilities.dart';
import '../../application/player_controller.dart';
import '../../application/player_providers.dart';
import '../../application/player_session.dart';
import '../../application/player_ui_controller.dart';
import '../../application/player_view_state.dart';
import '../../application/plays_next_provider.dart';
import '../../data/player_brightness.dart';
import '../../data/system_volume.dart';
import '../film_controls.dart';
import '../leave_player.dart';
import '../links_check.dart';
import '../player_form_factor_scope.dart';
import '../screen/panel/panel_host.dart' show PanelParts;
import '../view_models/player_bar.dart' show PlayerHeading;
import '../view_models/player_dial.dart';
import '../view_models/player_labels.dart' show playerTitle;
import '../view_models/player_stops.dart' show PlayerStop;
import '../view_models/startup_facts.dart';
import '../view_models/startup_model.dart';
import 'osd_between.dart';
import 'osd_film.dart';
import 'osd_focus.dart';
import 'osd_host.dart' show OsdLayer;
import 'osd_motion.dart';
import 'osd_party_room.dart';
import 'osd_player.dart';
import 'osd_speech.dart';
import 'panel/panel_pane.dart' show PanelApp;
import 'party/osd_party_panel.dart';

typedef _Film = ({OsdFocus focus, FilmControls controls, OsdFilm drawn});

typedef _Between = ({
  ValueNotifier<StartupModel> tries,
  ValueNotifier<PlayerHeading> heading,
  ValueListenable<bool>? isAppAway,
  ProviderSubscription<int> ticks,
  OsdBetween drawn,
});

/// What `PlayerOverFilm` is in the app's own window, for an engine that draws
/// the controls in a window of its own: `EngineCapabilities.controlsDrawnByEngine`.
///
/// It shows nothing in the app's window, which is hidden behind the film's. It
/// is a widget because it lives as long as the player's page, and for the
/// language and the size of letters, which the app has.
///
/// **It minds for itself whether there is a picture.** Behind the film's window
/// the page may not be built for as long as that is up, so nothing here may wait
/// for it. With a picture the film has its controls ([OsdFilm]); between two
/// videos a line says what is being tried ([OsdBetween]); and where the viewer is
/// needed for that, the app's window comes back.
@Dependencies([playerSession])
class OsdPlayerView extends ConsumerStatefulWidget {
  const OsdPlayerView({
    super.key,
    required this.controller,
    required this.ui,
    this.onControls,
    @visibleForTesting this.systemVolume = PlatformSystemVolume.new,
    @visibleForTesting this.brightness = PlatformPlayerBrightness.new,
    @visibleForTesting this.pickSubtitleFile = pickDeviceSubtitle,
  });

  final PlayerController controller;
  final PlayerUiController ui;

  /// Hears of the controls as they come, and null as they go.
  final ValueChanged<FilmControls?>? onControls;

  final SystemVolume Function() systemVolume;
  final PlayerBrightness Function() brightness;
  final PickDeviceSubtitle pickSubtitleFile;

  @override
  ConsumerState<OsdPlayerView> createState() => OsdPlayerViewState();
}

class OsdPlayerViewState extends ConsumerState<OsdPlayerView>
    implements ControlsWindow, BetweenActions {
  late final PlayerSession _session = ref.read(playerSessionProvider);
  late OsdWords _words;
  bool _isWeak = false;
  bool _isCovered = false;

  /// Whether the controls fade and the panel slides, by the rules of the app's
  /// own window (`PlayerFade.on`, `showPlayerPanel`). The system is asked each
  /// time whether the person wants less motion: a page behind the film's window
  /// may not hear of a change.
  @visibleForTesting
  bool moves(OsdMotion motion) {
    final AccessibilityFeatures(:disableAnimations, :reduceMotion) =
        WidgetsBinding.instance.accessibilityFeatures;
    return mayMove &&
        !_isWeak &&
        !disableAnimations &&
        !reduceMotion &&
        (motion == OsdMotion.slide ||
            _view.capabilities.form.device != DeviceClass.tv);
  }

  /// For the round that measures what that costs a film.
  @visibleForTesting
  bool mayMove = true;

  /// With a picture, and between two of them. Never both, and neither before the
  /// first one and while the app's window is in front.
  _Film? _film;
  _Between? _between;

  /// Runs while the film has no picture and is there for its panel only.
  ProviderSubscription<int>? _panelTicks;

  /// The app's window says it, though it is hidden: a screen reader hears that
  /// one alone.
  late final _speech = OsdSpeech(
    say: (words) {
      // It paces its words itself, and answers keys that the app's window never
      // sees.
      if (mounted) NfLive.say(context, words, atOnce: true);
    },
    back: () => _words.back,
  );

  PlayerViewState get _view => _session.viewState.value;

  /// What mpv's window shows now, for a test.
  @visibleForTesting
  Map<OsdLayer, OsdScene> get scenes =>
      _film?.drawn.scenes ?? _between?.drawn.scenes ?? const {};

  /// The button that has the focus there, for a test.
  @visibleForTesting
  PlayerStop? get focused => _film?.focus.at;

  /// What the controls over the film show and do, or null while there are none.
  FilmControls? get film => _film?.controls;

  /// Two rows of Settings. They tell of a change by themselves, so this waits
  /// for no build either.
  late final ProviderSubscription<bool> _pictures = _setting(
    PrefKeys.playerSeekPictures,
  );
  late final ProviderSubscription<bool> _figures = _setting(
    PrefKeys.playerStatsOverlay,
  );

  ProviderSubscription<bool> _setting(PrefKey<bool> key) =>
      ref.listenManual(storedPrefProvider(key), (_, _) => _tellWants());

  void _tellWants() => _film?.controls.wants = _wants;

  /// [look] once a second, for what the time alone changes. It needs no frame of
  /// the app's either, whose window is hidden.
  ProviderSubscription<int> _everySecond(void Function() look) =>
      ref.listenManual(everySecondProvider, (_, _) => look());

  ({bool pictures, bool figures}) get _wants =>
      (pictures: _pictures.read(), figures: _figures.read());

  @override
  void initState() {
    super.initState();
    _session.viewState.addListener(_onView);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _words = (
      l10n: AppLocalizations.of(context)!,
      back: MaterialLocalizations.of(context).backButtonTooltip,
      direction: Directionality.of(context),
      scaler: MediaQuery.textScalerOf(context),
    );
    _isCovered = !(ModalRoute.isCurrentOf(context) ?? true);
    if (_film case final film?) {
      film.controls
        ..l10n = _words.l10n
        ..covered = _isCovered;
      film.drawn.words = _words;
    }
    _between?.drawn.words = _words;
    _room?.look();
    _follow();
  }

  @override
  void didUpdateWidget(OsdPlayerView oldWidget) {
    super.didUpdateWidget(oldWidget);
    assert(oldWidget.ui == widget.ui, 'A player keeps its controls.');
  }

  /// The app is ending: nothing is drawn or asked of the engine any more.
  void end() {
    _isOver = true;
    _panelTicks?.close();
    _panelTicks = null;
    _endFilm();
    _endBetween();
  }

  bool _isOver = false;

  @override
  void dispose() {
    _session.viewState.removeListener(_onView);
    _panelTicks?.close();
    _endFilm();
    _endBetween();
    _room?.dispose();
    super.dispose();
  }

  bool _isDue = false;

  /// Not at once: it can be a button of the film's that brings the next one, and
  /// that has to come to its end before the button goes.
  void _onView() {
    if (_isDue) return;
    _isDue = true;
    scheduleMicrotask(() {
      _isDue = false;
      if (!mounted) return;
      _follow();
      _room?.look();
    });
  }

  void _follow() {
    if (_isOver) return;
    final view = _view;
    final plays =
        view.stage == PlayerStage.playing && !view.inPip && view.pictureUp;
    // The options panel stays as it is while another source is tried under it,
    // and while a dialog of the system's asks for a file for it.
    final keepsPanel =
        !plays &&
        (_film?.drawn.hasPanel ?? false) &&
        view.stage != PlayerStage.failed &&
        !_tries.full;
    if (keepsPanel) {
      // Whether the viewer is needed can change with the time alone.
      _panelTicks ??= _everySecond(_follow);
      return;
    }
    _panelTicks?.close();
    _panelTicks = null;
    if (plays) {
      _endBetween();
      _film ??= _startFilm();
    } else if (_film != null) {
      _endFilm();
      // Nothing plays any more: the app's window says why.
      if (view.stage != PlayerStage.failed) _between = _startBetween();
    }
    _tellBetween();
  }

  /// Where the party's panel stands beside the film, over one film and the next.
  /// Null without a party in this app.
  late final OsdPartyRoom? _room = _roomOf(
    ref.read(filmPartyProvider),
    ref.read(windowPartyProvider),
  );

  OsdPartyRoom? _roomOf(FilmParty? party, WindowParty? drawn) =>
      party == null || drawn == null
      ? null
      : OsdPartyRoom(
          OsdPartyPanel(
            drawn,
            l10n: () => _words.l10n,
            film: () => ref.read(runningFilmProvider).value,
            onFilmKey: (key, phase, mods) =>
                _film?.controls.input.press(key, phase, mods: mods),
            onCopied: () => toast(NfToast(_words.l10n.titleNameCopied)),
          ),
          party: party,
          osd: _session.playback.engine.osd!,
          ui: widget.ui,
          device: () => _view.capabilities.form.device,
          isForFilm: () => party.isFor(_session.filmNow),
          direction: () => _words.direction,
          isByKey: () => _film?.drawn.isByKey ?? false,
        );

  _Film _startFilm() {
    final focus = OsdFocus(direction: () => _words.direction);
    final controls = FilmControls(
      session: _session,
      controller: widget.controller,
      ui: widget.ui,
      focus: focus,
      window: this,
      l10n: _words.l10n,
      playsNext: () => ref.read(playsNextProvider),
      setRemaining: (remaining) => unawaited(
        ref
            .read(playerSettingsProvider.notifier)
            .setShowRemainingTime(remaining),
      ),
      systemVolume: widget.systemVolume,
      brightness: widget.ui.kept.screen(widget.brightness),
      // Nothing here would answer its button without the other.
      party: ref.read(windowPartyProvider) == null
          ? null
          : ref.read(filmPartyProvider),
    );
    controls
      ..weak = _isWeak
      ..covered = _isCovered
      ..wants = _wants;
    final engine = _session.playback.engine;
    final drawn = OsdFilm(
      controls,
      focus,
      osd: engine.osd!,
      window: engine.window,
      app: this,
      words: _words,
      moves: moves,
      onKey: _speech.key,
      party: ref.read(windowPartyProvider),
      running: () => ref.read(runningFilmProvider).value,
      say: toast,
      room: _room,
    );
    _speech.film(controls, focus, drawn);
    if (_unsaid case (:final toast, :final until, :final isHeard)
        when until == null || clock.now().isBefore(until)) {
      drawn.toast(toast);
      if (!isHeard) _speech.toast(toast);
    }
    _unsaid = null;
    widget.onControls?.call(controls);
    return (focus: focus, controls: controls, drawn: drawn);
  }

  void _endFilm() {
    final film = _film;
    if (film == null) return;
    _film = null;
    widget.onControls?.call(null);
    _speech.leave();
    film.drawn.dispose();
    film.controls.dispose();
    film.focus.dispose();
  }

  // Between two videos.

  StartupModel get _tries {
    final l10n = _words.l10n;
    // Asked again every second, since its seconds run.
    final check = checkOfLinks(
      ref.read(hostChecksProvider),
      _session,
      ref.read,
    );
    return StartupModel.of(
      factsBetween(
        _view,
        l10n,
        check: check == null
            ? null
            : saidOfCheck(check, l10n, ref.read(clearanceProvider)),
      ),
      l10n,
      device: _view.capabilities.form.device,
    );
  }

  PlayerHeading get _heading {
    final view = _view;
    return playerTitle(
      _words.l10n,
      item: view.item,
      episode: view.episode,
      torrentFileLabel: view.torrentFileLabel,
    );
  }

  _Between _startBetween() {
    final tries = ValueNotifier(_tries);
    final heading = ValueNotifier(_heading);
    final engine = _session.playback.engine;
    return (
      tries: tries,
      heading: heading,
      isAppAway: _session.isAppAway?..addListener(_onAppAway),
      ticks: _everySecond(_tellBetween),
      drawn: OsdBetween(
        engine.osd!,
        window: engine.window,
        words: _words,
        device: _view.capabilities.form.device,
        model: tries,
        heading: heading,
        actions: this,
        room: _room,
      ),
    );
  }

  void _tellBetween() {
    final between = _between;
    if (between == null) return;
    final tries = _tries;
    // Somebody has to do something for it, or nothing plays.
    if (tries.full) {
      _session.bringAppBack();
      return _endBetween();
    }
    between.tries.value = tries;
    between.heading.value = _heading;
    // While the film is held, a dialog has the word.
    if (!_session.isHeld) _speech.tries(tries);
  }

  /// The app's window is back, and the film's comes up again only with a picture.
  void _onAppAway() {
    if (!(_between?.isAppAway?.value ?? true)) _endBetween();
  }

  void _endBetween() {
    final between = _between;
    if (between == null) return;
    _between = null;
    _speech.leave();
    // What was to be said over the next film is old by the time one comes after
    // all. A picture that is there now takes it at once ([_startFilm]).
    if (_unsaid case final kept? when kept.until == null) {
      _unsaid = (
        toast: kept.toast,
        until: _untilOver(kept.toast),
        isHeard: false,
      );
    }
    between.isAppAway?.removeListener(_onAppAway);
    between.ticks.close();
    between.drawn.dispose();
    between.tries.dispose();
    between.heading.dispose();
  }

  @override
  void toggleFullscreen() {
    if (_view.capabilities.fullscreen) widget.controller.toggleFullscreen();
  }

  // What the app does for the window's own buttons.

  @override
  ValueListenable<bool>? get staysOnTop => _session.staysOnTop;

  @override
  void toggleStayOnTop() => _session.toggleStayOnTop();

  @override
  void closeApp() => _session.closeApp();

  /// Back, however it arrives.
  @override
  void back() {
    // One that has no picture is behind the app's window, with its panel.
    if (_film case final film? when _panelTicks == null) {
      return film.controls.commands.back();
    }
    final view = _view;
    if (widget.ui.back(fromChrome: false, view: view) != PlayerBackStep.leave) {
      return;
    }
    // As over a film: out of full screen first.
    final PlayerCapabilities(:fullscreen, :backHidesChrome) = view.capabilities;
    final isLarge = view.isFullscreen && fullscreen && !backHidesChrome;
    isLarge && _between != null ? toggleFullscreen() : leave();
  }

  /// Says [toast] for a moment, and whether that is enough: the app's own
  /// messages are in a window that is hidden behind the film's. Between two
  /// videos it waits for the next one. While the app's window is in front the
  /// app says it, and the film again if it comes at that very moment.
  bool toast(NfToast toast) {
    if (_film case final film?) {
      film.drawn.toast(toast);
      _speech.toast(toast);
      return true;
    }
    final waits = _between != null;
    _unsaid = (
      toast: toast,
      until: waits ? null : _untilOver(toast),
      isHeard: !waits,
    );
    return waits;
  }

  /// What the film's window says at this moment.
  NfToast? get debugToast => _film?.drawn.debugToast;

  DateTime _untilOver(NfToast toast) =>
      clock.now().add(toast.effectiveDuration);

  /// What the next film shows, and whether a screen reader has heard it: that is
  /// told what the app's own window says.
  ({NfToast toast, DateTime? until, bool isHeard})? _unsaid;

  // What the controls leave to this window.

  @override
  Future<void> openPanel(PlayerPanelTab tab) async {
    final controller = widget.controller;
    await _film?.drawn.openPanel(
      PanelParts(
        playback: _session.playback,
        actions: controller,
        sideCars: _session.tracks.sideCars,
        secondSubtitle: _session.secondSubtitle,
        pickSubtitleFile: (kinds, {required title}) => _session.withPerson(
          () => widget.pickSubtitleFile(kinds, title: title),
        ),
        data: _session.panelData,
        onPickSource: (index) => controller.pickSource(index, onTrial: true),
        onPickQuality: controller.pickQuality,
        onPickEpisode: controller.pickEpisode,
        episodeProgress: _session.episodeProgress,
        onPickFile: controller.pickTorrentFile,
        weak: _isWeak,
      ),
      app: PanelApp(
        container: ProviderScope.containerOf(context, listen: false),
        saver: (setting, {required rowId}) =>
            settingSaver(context, setting, rowId: rowId),
        act: (row) => row.onPressed(context, ref),
        words: () => MaterialLocalizations.of(context),
      ),
      tab: tab,
    );
    // It may have been all that was left of the film.
    if (mounted) _follow();
  }

  @override
  bool get hasRoomBeside => _room?.hasRoom ?? false;

  /// Opens the watch party's panel over the film, and ends as it closes.
  @override
  Future<void> openParty() async {
    await _film?.drawn.openParty();
    if (mounted) _follow();
  }

  @override
  Future<void> openDial(PlayerDial dial) async => _film?.drawn.openDial(dial);

  /// The film's window goes only after the app's is back, and takes keys and
  /// clicks until then: one of them must not take the page below too, or what
  /// has come up over the player meanwhile.
  @override
  void leave() {
    if (!mounted || _hasLeft) return;
    final page = ModalRoute.of(context);
    if (page != null && !page.isCurrent) {
      // It waits for the viewer in the app's window. The page says so itself,
      // but only with its next frame, and a hidden window may have none.
      if (page.isActive) _comeForward(page);
      return;
    }
    _hasLeft = true;
    leavePlayer(context, widget.controller);
  }

  bool _hasLeft = false;

  /// Has the app's window up for what lies over [page]. If that has gone by the
  /// next frame, the page never saw it, and would never say that it has.
  void _comeForward(ModalRoute<Object?> page) {
    _session.onCovered(covered: true);
    WidgetsBinding.instance
      ..addPostFrameCallback((_) {
        if (mounted && page.isCurrent) _session.onCovered(covered: false);
      })
      ..ensureVisualUpdate();
  }

  @override
  Widget build(BuildContext context) {
    _isWeak = ref.watch(deviceFactsProvider.select((facts) => facts.isWeak));
    _film?.controls.weak = _isWeak;
    return const SizedBox.shrink();
  }
}
