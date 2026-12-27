/// The device around the player, which only writes down what it was asked.
library;

import 'dart:ui' show Size;

import 'package:flutter/foundation.dart' show ValueNotifier;
import 'package:skystream/features/player/application/player_system.dart';
import 'package:skystream/features/player/data/player_platform_service.dart'
    show PipAction, PlayerFormFactor, WindowListener;

/// Every call by its name, in order, with the argument where one says which.
/// It is never full screen, and always shrinks to a small window when asked.
class RecordingPlayerSystem implements PlayerSystem {
  final List<String> log = <String>[];

  @override
  bool viewerChoseOrientation = false;

  @override
  Duration get pipSeekStep => const Duration(seconds: 10);

  @override
  Future<void> keepScreenOn(bool on) async => log.add('keepScreenOn($on)');

  @override
  void hideSystemUi() => log.add('hideSystemUi');

  @override
  void restoreSystemUi() => log.add('restoreSystemUi');

  @override
  Future<bool> enterPip(bool isPlaying, {Size? videoSize}) async {
    log.add('enterPip');
    return true;
  }

  @override
  void syncPip(bool isPlaying, {Size? videoSize, bool whenLeft = false}) =>
      log.add('syncPip');

  @override
  void attachPip({
    required void Function(PipAction action) onAction,
    required void Function(bool inPip) onModeChanged,
  }) => log.add('attachPip');

  @override
  void detachPip() => log.add('detachPip');

  @override
  void expectFilm(PlayerFormFactor form) => log.add('expectFilm');

  @override
  void applyVideoOrientation(
    PlayerFormFactor form, {
    required Size? renderedSize,
  }) => log.add('applyVideoOrientation');

  @override
  void flipOrientation(PlayerFormFactor form) => log.add('flipOrientation');

  @override
  void restoreOrientation({bool forNow = false}) =>
      log.add('restoreOrientation${forNow ? ' for now' : ''}');

  @override
  Future<void> toggleFullscreen() async => log.add('toggleFullscreen');

  @override
  Future<void> restoreFullscreen() async => log.add('restoreFullscreen');

  @override
  Future<bool> isFullscreen() async => false;

  @override
  final ValueNotifier<bool?> fullscreenAhead = ValueNotifier(null);

  @override
  void addWindowListener(WindowListener listener) =>
      log.add('addWindowListener');

  @override
  void removeWindowListener(WindowListener listener) =>
      log.add('removeWindowListener');
}
