import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/features/player/application/player_capabilities.dart';
import 'package:skystream/features/player/data/player_platform_service.dart'
    show PlayerFormFactor;

/// What the player offers on each kind of device: the platform and the form
/// factor in, one answer for every button and habit out.
void main() {
  ({
    bool pip,
    bool fullscreen,
    bool rotate,
    bool lock,
    bool focus,
    bool backHides,
    bool keys,
  })
  row(
    TargetPlatform platform,
    PlayerFormFactor form, {
    bool obeysOrientation = true,
  }) {
    final c = PlayerCapabilities.resolve(
      platform: platform,
      form: form,
      obeysOrientationRequests: obeysOrientation,
    );
    expect(c.form, form);
    return (
      pip: c.pip,
      fullscreen: c.fullscreen,
      rotate: c.rotate,
      lock: c.lock,
      focus: c.panelFocusOnOpen,
      backHides: c.backHidesChrome,
      keys: c.ownsVolumeKeys,
    );
  }

  test('an Android phone: PiP, lock and rotate; no fullscreen', () {
    expect(row(TargetPlatform.android, PlayerFormFactor.phone), (
      pip: true,
      fullscreen: false,
      rotate: true,
      lock: true,
      focus: false,
      backHides: false,
      keys: false,
    ));
  });

  test('a tablet has rotate where it turns when asked: not an iPad, and not on '
      'Android 16', () {
    expect(row(TargetPlatform.android, PlayerFormFactor.tablet).rotate, isTrue);
    expect(
      row(
        TargetPlatform.android,
        PlayerFormFactor.tablet,
        obeysOrientation: false,
      ),
      (
        pip: true,
        fullscreen: false,
        rotate: false,
        lock: true,
        focus: false,
        backHides: false,
        keys: false,
      ),
    );
  });

  test('an iPhone has no PiP button', () {
    expect(row(TargetPlatform.iOS, PlayerFormFactor.phone), (
      pip: false,
      fullscreen: false,
      rotate: true,
      lock: true,
      focus: false,
      backHides: false,
      keys: false,
    ));
  });

  test('an Android TV: focus on open, Back hides the bars, nothing touch', () {
    expect(row(TargetPlatform.android, PlayerFormFactor.tv), (
      pip: false,
      fullscreen: false,
      rotate: false,
      lock: false,
      focus: true,
      backHides: true,
      keys: false,
    ));
  });

  test('a Mac: fullscreen and the keyboard volume keys', () {
    expect(row(TargetPlatform.macOS, PlayerFormFactor.desktop), (
      pip: false,
      fullscreen: true,
      rotate: false,
      lock: false,
      focus: true,
      backHides: false,
      keys: true,
    ));
  });

  test('a Windows desktop in Full screen mode is a television that keeps '
      'fullscreen', () {
    expect(row(TargetPlatform.windows, PlayerFormFactor.tv), (
      pip: false,
      fullscreen: true,
      rotate: false,
      lock: false,
      focus: true,
      backHides: true,
      keys: true,
    ));
  });

  test('before the device has said what it is, only what its platform '
      'decides', () {
    expect(row(TargetPlatform.android, PlayerFormFactor.unknown), (
      pip: true,
      fullscreen: false,
      rotate: false,
      lock: false,
      focus: false,
      backHides: false,
      keys: false,
    ));
    expect(row(TargetPlatform.linux, PlayerFormFactor.unknown), (
      pip: false,
      fullscreen: true,
      rotate: false,
      lock: false,
      focus: false,
      backHides: false,
      keys: true,
    ));
  });

  test('an Android without picture-in-picture has no button for it', () {
    for (final form in [PlayerFormFactor.phone, PlayerFormFactor.tablet]) {
      final offers = PlayerCapabilities.resolve(
        platform: TargetPlatform.android,
        form: form,
        obeysOrientationRequests: true,
        hasSmallWindow: false,
      );
      expect(offers.pip, isFalse);
    }
  });

  test('two answers are equal when nothing in them differs', () {
    PlayerCapabilities on(
      TargetPlatform platform,
      PlayerFormFactor form, {
      bool obeys = true,
    }) => PlayerCapabilities.resolve(
      platform: platform,
      form: form,
      obeysOrientationRequests: obeys,
    );
    final phone = on(TargetPlatform.android, PlayerFormFactor.phone);

    expect(phone, on(TargetPlatform.android, PlayerFormFactor.phone));
    expect(
      phone.hashCode,
      on(TargetPlatform.android, PlayerFormFactor.phone).hashCode,
    );
    // One field apart: the form, the PiP button, the rotate button, and what
    // a desktop's platform brings.
    for (final other in [
      on(TargetPlatform.android, PlayerFormFactor.tablet),
      on(TargetPlatform.iOS, PlayerFormFactor.phone),
      on(TargetPlatform.android, PlayerFormFactor.phone, obeys: false),
      on(TargetPlatform.linux, PlayerFormFactor.phone),
    ]) {
      expect(phone, isNot(other));
    }
  });
}
