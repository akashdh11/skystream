import 'package:flutter/foundation.dart';

import '../data/player_platform_service.dart' show PlayerFormFactor;

/// What the player offers on this device, and how it behaves there: every
/// question about the platform and the form factor, answered in one place.
///
/// About the device alone. What an engine can do is `EngineCapabilities`, the
/// player API's.
@immutable
class PlayerCapabilities {
  const PlayerCapabilities._({
    required this.form,
    required this.pip,
    required this.fullscreen,
    required this.rotate,
    required this.lock,
    required this.panelFocusOnOpen,
    required this.backHidesChrome,
    required this.ownsVolumeKeys,
  });

  /// What [form] offers on [platform]. [obeysOrientationRequests] is the
  /// device profile's: whether the OS turns the screen when an app asks. So is
  /// [hasSmallWindow]: whether this Android has picture-in-picture.
  ///
  /// [platform] is `defaultTargetPlatform`, never dart:io's: the same on every
  /// device, and the only one a widget test can state.
  static PlayerCapabilities resolve({
    required TargetPlatform platform,
    required PlayerFormFactor form,
    required bool obeysOrientationRequests,
    bool hasSmallWindow = true,
  }) {
    final isTv = form == PlayerFormFactor.tv;
    final isDesktopOs = switch (platform) {
      TargetPlatform.macOS ||
      TargetPlatform.windows ||
      TargetPlatform.linux => true,
      TargetPlatform.android ||
      TargetPlatform.iOS ||
      TargetPlatform.fuchsia => false,
    };
    return PlayerCapabilities._(
      form: form,
      pip: platform == TargetPlatform.android && !isTv && hasSmallWindow,
      fullscreen: isDesktopOs,
      rotate: form.pinsOrientation && obeysOrientationRequests,
      lock: form.isTouch,
      panelFocusOnOpen: isTv || form == PlayerFormFactor.desktop,
      backHidesChrome: isTv,
      ownsVolumeKeys: isDesktopOs,
    );
  }

  /// The form factor the rest was decided for.
  final PlayerFormFactor form;

  /// Picture-in-picture is an Android activity mode; there is no equivalent on
  /// the other platforms this ships to, and it is meaningless on a television.
  final bool pip;

  /// Only a desktop window can change size; mobile and TV are already full
  /// screen, so the affordance is absent rather than inert.
  final bool fullscreen;

  /// Whether a press on the rotate button would do anything: only where the
  /// player turns the device at all, and the OS obeys the request.
  final bool rotate;

  /// The screen lock is a defence against a stray touch, so it is offered only
  /// where touch is what drives the player.
  final bool lock;

  /// Whether the panel takes the focus as it opens. A remote and a keyboard
  /// need it there to use the panel at all; a thumb does not.
  final bool panelFocusOnOpen;

  /// Whether Back puts the bars away before it leaves the player. A phone has
  /// a tap for that, and a swipe that only cleared the bars would read as the
  /// gesture failing.
  final bool backHidesChrome;

  /// Whether the AudioVolumeUp/Down keys are the player's to claim. Only a
  /// desktop keyboard's are.
  ///
  /// On Android the same logical key is the hardware rocker, and the embedder
  /// gives the framework first refusal: FlutterView.dispatchKeyEvent returns
  /// true the moment the framework says handled, so the DecorView,
  /// PhoneWindow's volume fallback and the system HUD never run, and the
  /// handset's own volume would never move. Returning ignored is what sends the
  /// press back out. iOS never delivers the buttons to an app at all; on TV,
  /// volume belongs to the television or the AVR.
  final bool ownsVolumeKeys;

  @override
  bool operator ==(Object other) =>
      other is PlayerCapabilities &&
      other.form == form &&
      other.pip == pip &&
      other.fullscreen == fullscreen &&
      other.rotate == rotate &&
      other.lock == lock &&
      other.panelFocusOnOpen == panelFocusOnOpen &&
      other.backHidesChrome == backHidesChrome &&
      other.ownsVolumeKeys == ownsVolumeKeys;

  @override
  int get hashCode => Object.hash(
    form,
    pip,
    fullscreen,
    rotate,
    lock,
    panelFocusOnOpen,
    backHidesChrome,
    ownsVolumeKeys,
  );
}
