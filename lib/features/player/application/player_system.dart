/// What the player asks of the device, and of the window it plays in.
library;

import 'dart:ui' show Size;

import 'package:flutter/foundation.dart' show ValueListenable;

import '../data/player_platform_service.dart'
    show PipAction, PlayerFormFactor, WindowListener;

/// The device around one player: its display, its system bars, its
/// orientation, picture-in-picture, and a desktop's window.
///
/// Every call does nothing where the device has no such thing. None throws.
abstract interface class PlayerSystem {
  /// Keeps the display on, or lets it sleep again.
  Future<void> keepScreenOn(bool on);

  /// Hides the system's bars while the player is open.
  void hideSystemUi();

  /// Shows the system's bars again.
  void restoreSystemUi();

  /// How far one press of the picture-in-picture window's seek buttons goes.
  Duration get pipSeekStep;

  /// Shrinks the app to a picture-in-picture window, shaped like [videoSize].
  /// False when the device didn't.
  Future<bool> enterPip(bool isPlaying, {Size? videoSize});

  /// Keeps that window's play button, and its shape, true. [whenLeft]: the
  /// system opens it by itself as the viewer leaves the app.
  void syncPip(bool isPlaying, {Size? videoSize, bool whenLeft = false});

  /// Hears that window's buttons, and when the window comes and goes. There is
  /// one listener for the whole app, so [detachPip] has to follow.
  void attachPip({
    required void Function(PipAction action) onAction,
    required void Function(bool inPip) onModeChanged,
  });

  void detachPip();

  /// Turns a phone or a tablet sideways for a film that has no picture yet.
  /// Nothing where the player holds the device one way already.
  void expectFilm(PlayerFormFactor form);

  /// Turns the device the way the video is shaped. [renderedSize] is the size
  /// the picture has on the screen, its rotation applied; null while it isn't
  /// known.
  void applyVideoOrientation(
    PlayerFormFactor form, {
    required Size? renderedSize,
  });

  /// Turns the device the other way, until the viewer leaves the player: the
  /// next episode is watched the way this one was.
  void flipOrientation(PlayerFormFactor form);

  /// Whether [flipOrientation] holds the device against the video's shape.
  bool get viewerChoseOrientation;

  /// Gives the device's orientation back to the system. [forNow]: the player is
  /// still there, and will want it again.
  void restoreOrientation({bool forNow = false});

  /// Asks the window to flip in or out of full screen. A [WindowListener]
  /// hears what came of it.
  Future<void> toggleFullscreen();

  /// Puts the window back as the app has it outside a video: full screen while
  /// Full screen mode is on, and out of it otherwise.
  Future<void> restoreFullscreen();

  Future<bool> isFullscreen();

  /// Where the window is going: true for full screen. macOS takes about a second
  /// for that, and a [WindowListener] hears of it only at the end. Null once the
  /// window is there, and always null elsewhere.
  ValueListenable<bool?> get fullscreenAhead;

  void addWindowListener(WindowListener listener);

  void removeWindowListener(WindowListener listener);
}
