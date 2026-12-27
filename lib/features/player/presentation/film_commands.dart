import 'dart:async';

import 'package:sky_player_platform_interface/sky_player_platform_interface.dart'
    show VideoFit;

import '../../../l10n/generated/app_localizations.dart';
import '../application/panel_data.dart' show PlayerPanelTab;
import '../application/player_controller.dart';
import '../application/player_session.dart';
import '../application/player_ui_controller.dart';
import '../application/player_view_state.dart';
import '../domain/side_car_subtitles.dart' show SideCarStatus, SideCarTrack;
import 'input/film_focus.dart';
import 'input/player_input.dart' show PlayerCommands;
import 'input/player_readout.dart' show SaidFit, SaidTrack;
import 'seek_bar_controller.dart';
import 'track_choices.dart';
import 'view_models/player_bar.dart' show offeredFits;
import 'view_models/player_panel_model.dart' show PanelMemory, tabToOpen;
import 'view_models/player_prompts.dart';
import 'view_models/player_stops.dart' show PlayerStop;

/// What a key, a button or an answer comes to while a film plays, for whatever
/// draws the controls.
///
/// It knows no widget. What takes one it is given: [openPanel], [toggleStats],
/// [leave] and what is asked just now ([prompt]).
final class FilmCommands implements PlayerCommands {
  FilmCommands({
    required this.session,
    required this.controller,
    required this.ui,
    required this.focus,
    required this.seekBar,
    required this.l10n,
    required this.prompt,
    required void Function(PlayerPanelTab tab) openPanel,
    required void Function() toggleStats,
    required void Function() leave,
    required void Function() onBack,
    required bool Function() cardJustCame,
  }) : _openPanel = openPanel,
       _toggleStats = toggleStats,
       _leave = leave,
       _onBack = onBack,
       _cardJustCame = cardJustCame;

  final PlayerSession session;
  final PlayerController controller;
  final PlayerUiController ui;
  final FilmFocus focus;
  final SeekBarController seekBar;
  final AppLocalizations Function() l10n;

  /// What the viewer is asked at this moment, and not as it was last drawn.
  final PlayerPrompt? Function() prompt;

  final void Function(PlayerPanelTab tab) _openPanel;
  final void Function() _toggleStats;
  final void Function() _leave;

  /// Back goes first, before whatever it does.
  final void Function() _onBack;

  /// Whether what is asked has come so lately that Back can't be the answer.
  final bool Function() _cardJustCame;

  PlayerViewState get _view => session.viewState.value;

  late final _tracks = TrackChoices(
    session: session,
    controller: controller,
    l10n: l10n,
  );

  // Playing.

  @override
  void play() => controller.play();

  @override
  void pause() => controller.pause();

  /// Once the film is over, from its start. Only a small window has the button
  /// then: a larger one asks.
  @override
  void togglePlay() =>
      _view.ended == null ? controller.togglePlay() : controller.startOver();

  /// Only where there is one: without it, going on means that the series is
  /// finished, and the history forgets it. Once the film is over, only where its
  /// card offers it.
  @override
  void nextEpisode() {
    final view = _view;
    if (!view.hasNext) return;
    if (view.ended case final ended?) {
      if (ended == EndedKind.declinedNext) controller.nextFromEnded();
      return;
    }
    view.upNext == null ? controller.next() : controller.acceptUpNext();
  }

  @override
  void previousEpisode() {
    if (_view.hasPrevious) controller.previous();
  }

  // Tracks.

  @override
  SaidTrack? nextTrack({required bool audio}) {
    final tracks = audio ? _tracks.audio : _tracks.subtitles;
    if (tracks.length < (audio ? 2 : 1)) return null;
    var now = tracks.indexWhere((track) => track.on);
    if (now < 0 && !audio) now = _failedIn(tracks);
    final next = now + 1;
    // As in the options panel: from here on the viewer chooses, and no rule.
    controller.panelOpened();
    if (next == tracks.length && !audio) {
      _asked = null;
      controller.disableSubtitles().ignore();
      return const SaidTrack(null, audio: false);
    }
    final to = tracks[next % tracks.length];
    if (!audio) _asked = to.file;
    to.select().ignore();
    return SaidTrack(to.name, audio: audio);
  }

  /// The subtitle file that was asked for last, one after the other.
  SideCarTrack? _asked;

  /// Where that one stands among [tracks] if it can't be shown, so that the next
  /// one comes after it. -1 for every other.
  int _failedIn(List<TrackChoice> tracks) {
    final asked = _asked;
    return asked != null &&
            session.tracks.sideCars.statusOf(asked) == SideCarStatus.failed
        ? tracks.indexWhere((track) => track.file == asked)
        : -1;
  }

  /// The subtitles that are on, by their name in the options panel, "Off" among
  /// them. Null where there are none to choose from, and for one the engine
  /// hasn't listed.
  String? get subtitle {
    final tracks = _tracks.subtitles;
    if (tracks.isEmpty) return null;
    for (final track in tracks) {
      if (track.on) return track.name;
    }
    return session.playback.value.activeTextId == null ? l10n().off : null;
  }

  // What opens and closes.

  /// On the tab that was used last.
  @override
  void openOptions() {
    final tabs = session.panelData.value.tabs;
    if (tabs.isEmpty) return;
    _openPanel(tabToOpen(tabs, last: PanelMemory.app.last));
  }

  void openFiles() => _openPanel(PlayerPanelTab.files);

  @override
  void toggleStats() => _toggleStats();

  @override
  void toggleFullscreen() {
    if (_view.capabilities.fullscreen) controller.toggleFullscreen();
  }

  /// Only between the fits that the engine has, and kept as the button's choice
  /// is.
  @override
  SaidFit? fill({required bool all}) {
    final fit = all ? VideoFit.fit : VideoFit.crop;
    if (_view.fit == fit ||
        !offeredFits(session.playback.capabilities).contains(fit)) {
      return null;
    }
    controller.setFit(fit);
    return SaidFit(fit);
  }

  /// One press is one step, though it can arrive twice, as a key and as a pop.
  @override
  void back() {
    _onBack();
    if (prompt() is UpNextPrompt && !_cardJustCame()) {
      controller.declineUpNext();
      return ui.backTaken();
    }
    _step(ui.back(fromChrome: false, view: _view));
  }

  /// The arrow in the title, which has only one meaning.
  void backFromBar() =>
      _step(ui.back(fromChrome: true, view: _view), out: true);

  void _step(PlayerBackStep step, {bool out = false}) {
    if (step != PlayerBackStep.leave) return;
    final view = _view;
    // A window that is a TV is always full screen.
    final window =
        view.capabilities.fullscreen && !view.capabilities.backHidesChrome;
    if (!out && window && view.isFullscreen && view.ended == null) {
      return controller.toggleFullscreen();
    }
    _leave();
  }

  @override
  void leave() => _leave();

  // What the player asks.

  /// Does what [answer] says.
  void answer(PlayerStop answer) {
    switch (answer) {
      case PlayerStop.playNext when prompt() is EndedPrompt:
        controller.nextFromEnded();
      case PlayerStop.playNext:
        controller.acceptUpNext();
      case PlayerStop.notNext:
        controller.declineUpNext();
      case PlayerStop.startAgain:
        controller.startOver();
      case PlayerStop.close:
        _leave();
      case PlayerStop.skip:
        switch (prompt()) {
          case final SkipPrompt part:
            _skip(part);
          case SignInPrompt():
            controller.signIn();
          case _:
            break;
        }
      case PlayerStop.startOver when _view.otherPlace != null:
        controller.goOnFromOtherPlace();
      case PlayerStop.startOver:
        controller
          ..startOverFromHint()
          ..dismissResumeHint();
      case _:
        assert(false, '$answer answers nothing.');
    }
  }

  void _skip(SkipPrompt part) {
    ui.chrome.keepAlive();
    final length = seekBar.value.length;
    if (length > Duration.zero) {
      seekBar.seekTo(part.to.inMicroseconds / length.inMicroseconds);
    } else {
      // The bar has no places then, but the film has.
      unawaited(controller.jumpTo(part.to));
    }
    // After the seek: what the card leads to counts the episode by its place.
    if (part.advances) controller.offerUpNextNow();
  }
}
