/// The player's system calls, on every platform the app has today.
library;

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../application/player_system.dart';
import 'player_platform_service.dart';

/// Makes the system calls of one player session. A test overrides it to see
/// what the player asked for.
final playerSystemFactoryProvider = Provider<PlayerSystem Function()>(
  (ref) =>
      () => ClassicPlayerSystem(PlayerPlatformService()),
);

/// [PlayerSystem] over the app's own platform service and its plugins.
final class ClassicPlayerSystem implements PlayerSystem {
  ClassicPlayerSystem(this._platform);

  final PlayerPlatformService _platform;

  @override
  Future<void> keepScreenOn(bool on) =>
      on ? WakelockPlus.enable() : WakelockPlus.disable();

  @override
  void hideSystemUi() =>
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);

  @override
  void restoreSystemUi() => SystemChrome.setEnabledSystemUIMode(
    SystemUiMode.manual,
    overlays: SystemUiOverlay.values,
  );

  @override
  Duration get pipSeekStep => PlayerPlatformService.pipSeekStep;

  @override
  Future<bool> enterPip(bool isPlaying, {Size? videoSize}) =>
      _platform.enterPip(isPlaying, videoSize: videoSize);

  @override
  void syncPip(bool isPlaying, {Size? videoSize, bool whenLeft = false}) =>
      _platform.syncPipState(
        isPlaying,
        videoSize: videoSize,
        whenLeft: whenLeft,
      );

  @override
  void attachPip({
    required void Function(PipAction action) onAction,
    required void Function(bool inPip) onModeChanged,
  }) => _platform.attachPipListener(
    onAction: onAction,
    onModeChanged: onModeChanged,
  );

  @override
  void detachPip() => _platform.detachPipListener();

  @override
  void expectFilm(PlayerFormFactor form) => _platform.expectFilm(form);

  @override
  void applyVideoOrientation(
    PlayerFormFactor form, {
    required Size? renderedSize,
  }) => _platform.applyVideoOrientation(form, renderedSize: renderedSize);

  @override
  void flipOrientation(PlayerFormFactor form) =>
      _platform.flipOrientation(form);

  @override
  bool get viewerChoseOrientation => _platform.viewerChoseOrientation;

  @override
  void restoreOrientation({bool forNow = false}) =>
      _platform.restoreOrientation(forNow: forNow);

  @override
  Future<void> toggleFullscreen() => _platform.toggleFullscreen();

  @override
  Future<void> restoreFullscreen() => _platform.restoreFullscreen();

  @override
  Future<bool> isFullscreen() => _platform.isFullscreen();

  @override
  ValueListenable<bool?> get fullscreenAhead => _platform.fullscreenAhead;

  @override
  void addWindowListener(WindowListener listener) =>
      _platform.addWindowListener(listener);

  @override
  void removeWindowListener(WindowListener listener) =>
      _platform.removeWindowListener(listener);
}
