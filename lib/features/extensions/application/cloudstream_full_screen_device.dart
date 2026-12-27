import 'package:flutter/services.dart' show DeviceOrientation;
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'cloudstream_full_screen_device.g.dart';

/// What the plain host's full screen asks of the device while a CloudStream
/// plugin's full-screen window shows (plan 2F-10, Ruling 2F-72): v2's
/// `FullScreenDevice`.
///
/// The full screen asks [enter] as it opens, and again whenever what its
/// window wants changes and on a return from the background while a window
/// still wants the full screen. Once it has asked [enter], it asks [leave]
/// exactly once, on whichever way it goes. One device serves one full screen;
/// two full screens up at once (one on its way out as the next comes) have one
/// each, and the app's devices share what they hold, so that one leaving
/// undoes nothing the other still asks.
///
/// The app supplies the device that does the asking
/// (`cloudStreamFullScreenDevicesProvider`); the feature only says what is
/// wanted.
abstract interface class CloudStreamFullScreenDevice {
  /// The system's bars hidden, the screen kept on when [keepScreenOn], and
  /// [orientations] held, or the device's own orientation when null.
  Future<void> enter({
    required bool keepScreenOn,
    List<DeviceOrientation>? orientations,
  });

  /// What [enter] asked, given back as the rest of the app wants it, unless
  /// another full screen still asks for it.
  Future<void> leave();
}

/// Makes the device for one full screen.
typedef CloudStreamFullScreenDevices = CloudStreamFullScreenDevice Function();

/// The devices the plain host's full screens ask (Ruling 2F-72): one for each
/// full screen.
///
/// Here a device that asks nothing, which serves a test, and a host with no
/// platform behind it. The app overrides this with devices of the device
/// itself (`SystemCloudStreamFullScreen` in `lib/app/extensions/`), one holder
/// for the app that its full screens share, which follows the player and goes
/// through the player's own orientation hand-back: the feature does not import
/// the player.
@Riverpod(keepAlive: true)
CloudStreamFullScreenDevices cloudStreamFullScreenDevices(Ref ref) =>
    () => const _NoDevice();

/// A device that asks nothing.
final class _NoDevice implements CloudStreamFullScreenDevice {
  const _NoDevice();

  @override
  Future<void> enter({
    required bool keepScreenOn,
    List<DeviceOrientation>? orientations,
  }) => Future<void>.value();

  @override
  Future<void> leave() => Future<void>.value();
}

/// What an iPhone holds for an Android `SCREEN_ORIENTATION_*` that a plugin's
/// window asked for (v2's `orientationsFor`; Phase 7c's §5): its landscape
/// values (landscape, sensor landscape, reverse landscape, user landscape)
/// turn it sideways, its portrait values hold it upright, and the rest, and
/// none, leave it to the device.
List<DeviceOrientation>? cloudStreamOrientationsFor(int? requested) =>
    switch (requested) {
      0 || 6 || 8 || 11 => const [
        DeviceOrientation.landscapeLeft,
        DeviceOrientation.landscapeRight,
      ],
      1 || 7 || 9 || 12 => const [DeviceOrientation.portraitUp],
      _ => null,
    };
