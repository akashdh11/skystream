import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nightfall/nightfall.dart' show isActivationKey;
import 'package:riverpod_annotation/experimental/scope.dart';
import 'package:sky_data/sky_data.dart' show PrefKeys;

import '../../../../common/device/device_facts_provider.dart';
import '../../../../common/playback/film_party.dart';
import '../../../../common/playback/running_film.dart' show RunningFilm;
import '../../../../common/settings/setting_value.dart' show storedPrefProvider;
import '../../../../l10n/generated/app_localizations.dart';
import '../../../settings/settings.dart' show playerSettingsProvider;
import '../../application/player_controller.dart';
import '../../application/player_providers.dart';
import '../../application/player_session.dart';
import '../../application/player_ui_controller.dart';
import '../../application/player_view_state.dart';
import '../../application/plays_next_provider.dart';
import '../../data/player_brightness.dart';
import '../../data/player_platform_service.dart' show PlayerFormFactor;
import '../../data/system_volume.dart';
import '../film_controls.dart';
import '../input/player_focus.dart';
import '../input/player_gestures.dart';
import '../leave_player.dart';
import '../player_form_factor_scope.dart';
import '../player_keys.dart';
import '../resting_unseen.dart';
import '../view_models/player_dial.dart';
import '../view_models/player_panel_model.dart' show filmKeysInPanel;
import '../view_models/player_shortcuts.dart' show PlayerKey;
import '../view_models/player_stops.dart' show PlayerStop;
import '../view_models/small_window.dart';
import '../view_models/startup_model.dart' show StartupModel;
import 'film_elsewhere_note.dart';
import 'panel/player_panel.dart';
import 'party/party_over_film.dart';
import 'party/party_panel.dart';
import 'party/party_room.dart';
import 'player_bars.dart';
import 'player_feedback.dart';
import 'player_lock.dart';
import 'player_prompts_view.dart';
import 'small_window_buttons.dart';
import 'stats_overlay.dart';
import 'torrent_card.dart';
import 'tv_look_scale.dart';
import 'value_dial_view.dart';

/// All that lies over a film that plays: the controls, what a finger and the
/// keys do, what the player asks and what it tells, the lock and the card of a
/// torrent. It is there for as long as there is a picture, and also when that has
/// come to its end.
///
/// It only draws them. What they show and do is in [FilmControls], and what a
/// part looks like is its own.
@Dependencies([playerSession])
class PlayerOverFilm extends ConsumerStatefulWidget {
  const PlayerOverFilm({
    super.key,
    required this.view,
    required this.controller,
    required this.ui,
    this.onControls,
    this.running,
    @visibleForTesting this.systemVolume = PlatformSystemVolume.new,
    @visibleForTesting this.brightness = PlatformPlayerBrightness.new,
  });

  final PlayerViewState view;
  final PlayerController controller;
  final PlayerUiController ui;

  /// Hears of the controls as they come, and null as they go.
  final ValueChanged<FilmControls?>? onControls;

  /// The film as others see it, for the people who watch it together.
  final RunningFilm? running;

  final SystemVolume Function() systemVolume;
  final PlayerBrightness Function() brightness;

  @override
  ConsumerState<PlayerOverFilm> createState() => PlayerOverFilmState();
}

class PlayerOverFilmState extends ConsumerState<PlayerOverFilm>
    implements ControlsWindow {
  late final PlayerSession _session = ref.read(playerSessionProvider);
  late final _focus = PlayerFocus(
    isElsewhere: () => widget.ui.partyFocus.hasFocus,
  );
  final _bars = GlobalKey();
  late final FilmParty? _party = widget.running == null
      ? null
      : ref.read(filmPartyProvider);
  late final _film = FilmControls(
    session: _session,
    controller: widget.controller,
    ui: widget.ui,
    focus: _focus,
    window: this,
    l10n: AppLocalizations.of(context)!,
    playsNext: () => ref.read(playsNextProvider),
    setRemaining: (remaining) => unawaited(
      ref.read(playerSettingsProvider.notifier).setShowRemainingTime(remaining),
    ),
    systemVolume: widget.systemVolume,
    brightness: widget.ui.kept.screen(widget.brightness),
    party: _party,
  );

  /// What they show and do.
  FilmControls get film => _film;

  /// The dial that is open. What it shows and sets is this film's, so it goes
  /// with the controls.
  ModalRoute<Object?>? _dial;

  /// While it runs, an OK or an arrow of a remote was meant for the start-up
  /// view, which stood here until the picture came.
  Timer? _settles;

  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_onAnyKey);
    if (_session.form == PlayerFormFactor.tv) {
      _settles = Timer(StartupModel.settles, () {});
    }
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if ((_settles?.isActive ?? false) && _isForTheList(event.logicalKey)) {
      return KeyEventResult.handled;
    }
    return _film.input.onKey(node, event);
  }

  static bool _isForTheList(LogicalKeyboardKey key) =>
      isActivationKey(key) ||
      key == LogicalKeyboardKey.arrowUp ||
      key == LogicalKeyboardKey.arrowDown ||
      key == LogicalKeyboardKey.arrowLeft ||
      key == LogicalKeyboardKey.arrowRight;

  /// Some keys are the film's whatever has the focus: also while the panel or a
  /// dial is open, which get the keys before the film does.
  bool _onAnyKey(KeyEvent event) {
    final film = _focus.film;
    if (!widget.ui.chrome.hasOpened || film.hasFocus) return false;
    return filmKeysInPanel.contains(PlayerKey.flutter(event.logicalKey)) &&
        _film.input.onKey(film, event) == KeyEventResult.handled;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _film
      ..l10n = AppLocalizations.of(context)!
      ..covered = !(ModalRoute.isCurrentOf(context) ?? true)
      ..small = SmallWindow.holds(MediaQuery.sizeOf(context));
    widget.onControls?.call(_film);
  }

  @override
  void didUpdateWidget(PlayerOverFilm oldWidget) {
    super.didUpdateWidget(oldWidget);
    assert(oldWidget.ui == widget.ui, 'A player keeps its controls.');
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_onAnyKey);
    _settles?.cancel();
    if (_dial case final dial?) {
      // No route can go while the tree is built.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (dial.isActive) dial.navigator?.removeRoute(dial);
      });
    }
    widget.onControls?.call(null);
    _film.dispose();
    _focus.dispose();
    super.dispose();
  }

  /// Back, however it arrives. As a key it comes here by itself.
  void back() => _film.commands.back();

  // What the controls leave to this window.

  @override
  Future<void> openPanel(PlayerPanelTab tab) async {
    final controller = widget.controller;
    final capabilities = _session.capabilities;
    final ui = widget.ui;
    await showPlayerPanel(
      context,
      playback: _session.playback,
      actions: controller,
      sideCars: _session.tracks.sideCars,
      secondSubtitle: _session.secondSubtitle,
      initialTab: tab,
      device: capabilities.form.device,
      focusOnOpen: capabilities.panelFocusOnOpen,
      weak: _film.weak,
      // [PlayerFocus] knows where it goes by then.
      givesFocusBack: false,
      data: _session.panelData,
      onPickSource: (index) => controller.pickSource(index, onTrial: true),
      onPickQuality: controller.pickQuality,
      onPickEpisode: controller.pickEpisode,
      episodeProgress: _session.episodeProgress,
      onPickFile: controller.pickTorrentFile,
      onOpened: (panel) => ui.sheetContext = panel,
    );
    ui.sheetContext = null;
  }

  @override
  Future<void> openDial(PlayerDial dial) async {
    // One that the bar has no room for is behind "More".
    final button = [dial.from, PlayerStop.more]
        .map(_focus.node)
        .where((node) => node.context?.mounted ?? false)
        .firstOrNull;
    if (button == null) return;
    // What has the focus as it opens would have it again after it. [PlayerFocus]
    // knows better by then: the next episode may be offered.
    FocusManager.instance
      ..primaryFocus?.unfocus()
      ..applyFocusChangesIfNeeded();
    await showValueDial(
      // Below the player's look, which this widget isn't.
      button.context!,
      dial: dial.shown,
      set: dial.set,
      anchor: button.rect,
      onOpened: (dial) => _dial = ModalRoute.of(dial),
    );
    _dial = null;
  }

  @override
  bool get hasRoomBeside => PartyRoom.isWide(context);

  @override
  Future<void> openParty() async {
    final (party, running) = (_party, widget.running);
    if (party == null || running == null) return;
    final capabilities = _session.capabilities;
    final ui = widget.ui;
    await showPartyPanel(
      context,
      party: party,
      film: running,
      device: capabilities.form.device,
      weak: _film.weak,
      focusOnOpen: capabilities.panelFocusOnOpen,
      onOpened: (panel) => ui.sheetContext = panel,
    );
    ui.sheetContext = null;
  }

  @override
  void leave() {
    if (mounted) leavePlayer(context, widget.controller);
  }

  @override
  Widget build(BuildContext context) {
    final weak = _film.weak = ref.watch(
      deviceFactsProvider.select((facts) => facts.isWeak),
    );
    _film.wants = (
      pictures: ref.watch(storedPrefProvider(PrefKeys.playerSeekPictures)),
      figures: ref.watch(storedPrefProvider(PrefKeys.playerStatsOverlay)),
    );
    final PlayerOverFilm(:view, :ui) = widget;
    final device = view.capabilities.form.device;
    final all = RepaintBoundary(
      child: Focus(
        focusNode: _focus.film,
        onKeyEvent: _onKey,
        includeSemantics: false,
        child: ListenableBuilder(
          listenable: Listenable.merge([ui.locked, _session.settings]),
          builder: (context, _) => Stack(
            fit: StackFit.expand,
            children: [
              if (!_film.small)
                ValueListenableBuilder(
                  key: const ValueKey('figures'),
                  valueListenable: _film.figures,
                  builder: (context, shown, _) => shown
                      ? StatsOverlay(
                          device: device,
                          playback: _session.playback,
                        )
                      : const SizedBox.shrink(),
                ),
              if (view.ended == null || _film.small)
                RestingUnseen(
                  key: PlayerKeys.controls,
                  isAway: _session.isAppAway,
                  child: _controls(),
                ),
              ValueListenableBuilder(
                key: const ValueKey('torrent'),
                valueListenable: _film.torrent,
                builder: (context, stats, _) => stats == null
                    ? const SizedBox.shrink()
                    : TorrentCard(
                        device: device,
                        stats: stats,
                        mode: _film.mode,
                        noticeUp: view.notice != null,
                      ),
              ),
              PlayerPrompts(
                key: const ValueKey('prompts'),
                device: device,
                prompts: _film.prompts,
                mode: _film.mode,
                focus: _focus,
                weak: weak,
              ),
              if ((_party, widget.running) case (final party?, final running?)
                  when !_film.small && view.ended == null)
                PartyOverFilm(
                  key: const ValueKey('party'),
                  party: party,
                  film: running,
                  device: device,
                  controls: _film,
                  ui: ui,
                  hasNotice: view.notice != null,
                ),
              if (!_film.small)
                PlayerFeedback(
                  key: const ValueKey('feedback'),
                  device: device,
                  readout: _film.readout,
                  mode: _film.mode,
                  seekBar: _film.seekBar,
                  maxVolume: _film.maxVolume,
                  notice: view.ended == null ? view.notice : null,
                ),
              if (ui.locked.value)
                PlayerLock(
                  device: device,
                  chrome: ui.chrome,
                  focus: _focus,
                  onUnlock: () => _film.press(PlayerStop.unlock),
                  weak: weak,
                ),
            ],
          ),
        ),
      ),
    );
    return TvLookScale(device: device, child: all);
  }

  /// The bars, and round them what a finger and a mouse do on the picture. Behind
  /// the lock they do nothing, and the bars are only there for the sign that the
  /// film waits.
  Widget _controls() {
    final settings = _session.settings.value;
    final small = _film.small;
    Widget bars = ValueListenableBuilder(
      key: _bars,
      valueListenable: _film.bar,
      builder: (context, shown, _) => small
          ? SmallWindowButtons(
              device: shown.$1.device,
              mode: _film.mode,
              focus: _focus,
              playing: shown.$1.playing,
              paused: shown.$1.paused,
              weak: _film.weak,
              onPressed: _film.press,
            )
          : PlayerBars(
              chrome: widget.ui.chrome,
              mode: _film.mode,
              focus: _focus,
              facts: shown.$1,
              heading: shown.$2,
              seekBar: _film.seekBar,
              remaining: settings.showRemainingTime,
              weak: _film.weak,
              prompts: _film.prompts,
              onPressed: _film.press,
              onStep: _film.input.steps.by,
            ),
    );
    if (widget.view.pipBeside && !small) {
      bars = FilmElsewhereNote(
        device: widget.view.capabilities.form.device,
        // Behind the lock there is one button, which opens it.
        onBringBack: widget.ui.locked.value ? null : widget.controller.leavePip,
        controls: bars,
      );
    }
    if (widget.ui.locked.value) return bars;
    return PlayerGestures(
      input: _film.input,
      levels: _film.levels,
      switches: (
        left: settings.leftGesture,
        right: settings.rightGesture,
        doubleTap: settings.doubleTapEnabled,
        swipeSeek: settings.swipeSeekEnabled,
      ),
      child: bars,
    );
  }
}
