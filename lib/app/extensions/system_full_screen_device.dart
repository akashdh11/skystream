import 'dart:async' show unawaited;
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/services.dart'
    show DeviceOrientation, SystemChrome, SystemUiMode, SystemUiOverlay;
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:skystream/app/router/player_on_top.dart'
    show playerOnTopProvider;
import 'package:skystream/features/extensions/extensions.dart'
    show CloudStreamFullScreenDevice, cloudStreamFullScreenDevicesProvider;
import 'package:skystream/features/player/player.dart'
    show PlayerPlatformService;
import 'package:wakelock_plus/wakelock_plus.dart' show WakelockPlus;

/// The override that gives the plain host's full screens the device itself
/// (Ruling 2F-72): one [SystemCloudStreamFullScreen] for the app, a device of
/// it for each full screen, following the player (`playerOnTopProvider`).
/// Start-up's root scope takes it (`appOverrides`); a test's scope leaves the
/// feature's own, which asks nothing.
Override systemFullScreenDeviceOverride() =>
    cloudStreamFullScreenDevicesProvider.overrideWith((ref) {
      final screens = SystemCloudStreamFullScreen(
        playerOnTop: ref.watch(playerOnTopProvider),
      );
      ref.onDispose(screens.dispose);
      return screens.device;
    });

/// What the plain host's full screens ask of the device itself (plan 2F-10,
/// Ruling 2F-72): v2's `SystemFullScreenDevice`, made one holder for the app
/// that counts the full screens holding it, so that two of them never undo
/// each other (the re-review's N2). Each full screen asks through a
/// [device] of its own.
///
/// - **Who holds it.** A full screen holds the device from its first `enter`
///   to its `leave`. The first that holds it changes the device; while any
///   holds it, the wants of the latest to ask apply, and a full screen that
///   leaves undoes nothing another still holds; the last to leave gives
///   everything back. Two full screens hold it at once when two screens are
///   stacked, or for a moment as one goes and the next comes. A device that
///   has left asks nothing more.
/// - **The bars.** On Android and iOS they are hidden each time the wants are
///   applied, since the system may have shown them again, as the player hides
///   them (immersive sticky), and shown again at the end.
/// - **The screen kept on.** While the latest wants it, the wakelock is taken,
///   noting the first time whether it was held before (over the player, the
///   player's own does not count: the player gives it back as it goes); when
///   the wants no longer ask it, and at the end, it is released only if it
///   was not.
/// - **The orientation** is held through the player's own
///   `PlayerPlatformService.pinOrientation`, the hook it keeps for an
///   extension's full-screen window on an iPhone, and given back through its
///   `restoreOrientation` when the wants ask none, and at the end. A service
///   of its own: the player's own service knows nothing of it.
/// - **Over the player** ([playerOnTop] true), the bars, the orientation and
///   the wakelock's release are the player's: nothing here touches them,
///   whether the full screen asks or ends (the re-review's N1). The player
///   going while a full screen still holds the device applies that full
///   screen's wants again: the player gives back what it held as it goes.
///
/// A system call that fails (a platform with no such plugin) is left at that:
/// the others are still made, and nothing reaches a full screen. The calls run
/// one after another.
///
/// The system's calls are parameters for the tests, the platform's own unless
/// given.
final class SystemCloudStreamFullScreen {
  /// The holder of a device that stands down while [playerOnTop] is true, and
  /// hides the bars only when [mobile]: Android or iOS, unless a test says.
  SystemCloudStreamFullScreen({
    required ValueListenable<bool> playerOnTop,
    bool? mobile,
    Future<void> Function(bool hidden)? setBarsHidden,
    Future<bool> Function()? wakelockHeld,
    Future<void> Function(bool on)? setWakelock,
    void Function(List<DeviceOrientation> orientations)? pinOrientation,
    void Function()? restoreOrientation,
  }) : _playerOnTop = playerOnTop,
       _mobile = mobile ?? (Platform.isAndroid || Platform.isIOS),
       _setBarsHidden = setBarsHidden ?? _systemBars,
       _wakelockHeld = wakelockHeld ?? (() => WakelockPlus.enabled),
       _setWakelock = setWakelock ?? _systemWakelock {
    final PlayerPlatformService? platform =
        pinOrientation == null || restoreOrientation == null
        ? PlayerPlatformService()
        : null;
    _pin = pinOrientation ?? platform!.pinOrientation;
    _restore = restoreOrientation ?? platform!.restoreOrientation;
  }

  final ValueListenable<bool> _playerOnTop;
  final bool _mobile;
  final Future<void> Function(bool hidden) _setBarsHidden;
  final Future<bool> Function() _wakelockHeld;
  final Future<void> Function(bool on) _setWakelock;
  late final void Function(List<DeviceOrientation> orientations) _pin;
  late final void Function() _restore;

  /// The wants of each full screen that holds the device, the latest to ask
  /// last.
  final _held = <_Device, _Wants>{};

  /// The system's calls, one after another.
  Future<void> _calls = Future<void>.value();

  /// Whether the player is followed: while any full screen holds the device.
  bool _following = false;

  /// Whether this hid the bars.
  bool _barsHidden = false;

  /// Whether this took the wakelock, and whether it was held before then.
  bool _wakelockTaken = false;
  bool? _wakelockBefore;

  /// Whether this holds an orientation.
  bool _pinned = false;

  /// A device for one full screen, which holds this from its first `enter` to
  /// its `leave`.
  CloudStreamFullScreenDevice device() => _Device(this);

  /// Stops following the player. What is held stays as it is.
  void dispose() => _follow(on: false);

  Future<void> _enter(_Device device, _Wants wants) {
    // Asked again, its wants are the latest.
    _held
      ..remove(device)
      ..[device] = wants;
    _follow(on: true);
    return _serially(_apply);
  }

  Future<void> _leave(_Device device) {
    if (_held.remove(device) == null) return Future<void>.value();
    if (_held.isNotEmpty) return _serially(_apply);
    _follow(on: false);
    return _serially(_giveBack);
  }

  void _follow({required bool on}) {
    if (on == _following) return;
    _following = on;
    if (on) {
      _playerOnTop.addListener(_playerMoved);
    } else {
      _playerOnTop.removeListener(_playerMoved);
    }
  }

  /// The player has come or gone: once it has gone, what the full screens
  /// hold is theirs again.
  void _playerMoved() {
    if (!_playerOnTop.value && _held.isNotEmpty) {
      unawaited(_serially(_apply));
    }
  }

  Future<void> _serially(Future<void> Function() step) =>
      _calls = _calls.then((_) => step()).catchError((Object _) {});

  /// The latest wants, as far as the player leaves them to the full screens.
  Future<void> _apply() async {
    if (_held.isEmpty) return;
    final wants = _held.values.last;
    final player = _playerOnTop.value;
    if (_mobile && !player) {
      _barsHidden = true;
      await _quietly(() => _setBarsHidden(true));
    }
    if (wants.keepScreenOn) {
      await _takeWakelock();
    } else if (!player) {
      await _dropWakelock();
    }
    if (player) return;
    if (wants.orientations case final orientations?) {
      try {
        _pin(orientations);
        _pinned = true;
      } on Object {
        // The platform holds no orientation: nothing to give back.
      }
    } else if (_pinned) {
      _pinned = false;
      await _quietly(() async => _restore());
    }
  }

  /// Everything given back, as far as the player leaves it to the full
  /// screens: what is the player's stays as it is.
  Future<void> _giveBack() async {
    final player = _playerOnTop.value;
    if (_pinned && !player) await _quietly(() async => _restore());
    _pinned = false;
    if (!player) await _dropWakelock();
    _wakelockTaken = false;
    _wakelockBefore = null;
    if (_barsHidden && !player) await _quietly(() => _setBarsHidden(false));
    _barsHidden = false;
  }

  Future<void> _takeWakelock() async {
    if (!_wakelockTaken) {
      if (_playerOnTop.value) {
        // A wakelock held over the player is the player's, which it gives
        // back as it goes: once it has gone, this one is the full screens'.
        _wakelockBefore = false;
      } else {
        try {
          _wakelockBefore = await _wakelockHeld();
        } on Object {
          // Unknown: taken as held, so giving it back lets go of nothing.
          _wakelockBefore = true;
        }
      }
      _wakelockTaken = true;
    }
    await _quietly(() => _setWakelock(true));
  }

  Future<void> _dropWakelock() async {
    if (!_wakelockTaken) return;
    if (_wakelockBefore == false) await _quietly(() => _setWakelock(false));
    _wakelockTaken = false;
    _wakelockBefore = null;
  }

  /// [call], whose failure stops nothing.
  static Future<void> _quietly(Future<void> Function() call) async {
    try {
      await call();
    } on Object {
      // The platform has none of it.
    }
  }

  /// The bars hidden as the player hides them, or given back as it gives them
  /// back.
  static Future<void> _systemBars(bool hidden) => hidden
      ? SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky)
      : SystemChrome.setEnabledSystemUIMode(
          SystemUiMode.manual,
          overlays: SystemUiOverlay.values,
        );

  static Future<void> _systemWakelock(bool on) =>
      on ? WakelockPlus.enable() : WakelockPlus.disable();
}

/// What one full screen wants of the device.
typedef _Wants = ({bool keepScreenOn, List<DeviceOrientation>? orientations});

/// One full screen's device: its requests, to the holder they share. Once it
/// has left it asks nothing more (the second re-review's N5): a late `enter`
/// would hold the device again, and the last real `leave` would then give
/// nothing back.
final class _Device implements CloudStreamFullScreenDevice {
  _Device(this._screens);

  final SystemCloudStreamFullScreen _screens;

  /// Whether it has left: from then on, its `enter` and `leave` do nothing.
  bool _left = false;

  @override
  Future<void> enter({
    required bool keepScreenOn,
    List<DeviceOrientation>? orientations,
  }) {
    if (_left) return Future<void>.value();
    return _screens._enter(this, (
      keepScreenOn: keepScreenOn,
      orientations: orientations,
    ));
  }

  @override
  Future<void> leave() {
    if (_left) return Future<void>.value();
    _left = true;
    return _screens._leave(this);
  }
}
