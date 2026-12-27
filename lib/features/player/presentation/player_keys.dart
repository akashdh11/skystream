import 'package:flutter/foundation.dart' show Key, ValueKey;

import '../application/panel_data.dart' show PlayerPanelTab;
import 'view_models/player_stops.dart' show PlayerStop;

/// The player's stable ids: what a test finds a part of the player by,
/// whichever widget draws that part.
///
/// Every key sits on a widget that is a single child or always present, never
/// on a member of a list whose members come and go: a key there changes which
/// element Flutter keeps. So [video] is on the `Offstage` around the engine's
/// surface and not on the surface itself, which has a key of its own.
abstract final class PlayerKeys {
  /// The whole screen, in every stage.
  static const Key screen = Key('player-screen');

  /// The video surface's slot. Always in the tree, and offstage until the
  /// media is handed over.
  static const Key video = Key('player-video');

  /// The view up whenever there is no picture: links being fetched, checked
  /// and opened, and the dead end when none of them played.
  static const Key startupView = Key('player-opening-overlay');

  /// The startup view's own Back. [backButton] is the controls' one.
  static const Key startupBack = Key('player-startup-back');

  /// Row [index] of the startup view's source list.
  static Key startupRow(int index) =>
      ValueKey<String>('player-startup-row-$index');

  /// Everything drawn over a playing picture: bars, gestures and chips.
  static const Key controls = Key('player-controls');

  /// All the controls of a window too small for the bars.
  static const Key smallWindow = Key('player-small-window');

  /// What stands in the picture's place while that is in a window beside the app.
  static const Key elsewhere = Key('player-elsewhere');
  static const Key topBar = Key('player-top-bar');
  static const Key backButton = Key('player-back-button');
  static const Key bottomBar = Key('player-bottom-bar');
  static const Key seekBar = Key('player-seek-bar');

  /// The room of the clock, which is drawn by itself.
  static const Key clock = Key('player-clock');

  /// The button of the bars that is [stop]. Also what keeps it the same button
  /// while others come and go.
  static Key button(PlayerStop stop) => ValueKey<PlayerStop>(stop);

  /// The touch build's play/pause disc and the two seek steps beside it.
  static const Key centreCluster = Key('player-centre-cluster');

  static const Key skipChip = Key('player-skip-chip');
  static const Key unlockChip = Key('player-unlock-chip');
  static const Key bufferingIndicator = Key('player-buffering-indicator');
  static const Key torrentStatsCard = Key('player-torrent-stats-card');

  /// The line over a picture that is up: "Reconnecting…" and the like.
  static const Key statusNotice = Key('player-status-notice');

  static const Key resumeHint = Key('player-resume-hint');

  /// The offer that comes in its place.
  static const Key goOnHint = Key('player-go-on-hint');
  static const Key upNextCard = Key('player-up-next-card');
  static const Key endedCard = Key('player-ended-card');

  /// The side panel, on whichever tab it is.
  static const Key panel = Key('player-panel');

  /// What the panel shows under its tab strip while [tab] is the open one. A
  /// key per tab is also what gives each tab a list of its own.
  static Key panelBody(PlayerPanelTab tab) => ValueKey<PlayerPanelTab>(tab);

  /// What people who watch together have: their panel, beside the film or over
  /// it, and what they say and whom it waits for over the picture.
  static const Key party = Key('player-party');
  static const Key partyMessages = Key('player-party-messages');
  static const Key partySign = Key('player-party-sign');

  /// The dialog that sets the speed and the volume.
  static const Key sliderDialog = Key('player-slider-dialog');

  // Focus node labels, for asking where the remote is.

  static const String playPauseFocus = 'player-play-pause';

  /// Where keys land while no control has focus.
  static const String keySinkFocus = 'player-key-sink';
  static const String seekBarFocus = 'player-seek-bar';
}
