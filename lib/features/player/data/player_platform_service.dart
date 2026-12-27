/// Platform plumbing the player screen needs but should not own: Android
/// picture-in-picture, device orientation, and desktop full screen.
///
/// Every entry point is a no-op where the platform has no equivalent, never a
/// throw, so call sites need no capability checks of their own.
library;

import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:window_manager/window_manager.dart';

import '../../../common/desktop/full_screen_window.dart';
import '../../../core/providers/device_info_provider.dart';

/// Re-exported so a screen can mirror window state without importing the
/// window plugin itself.
export 'package:window_manager/window_manager.dart' show WindowListener;

/// Set while the app is in full screen mode — the ten-foot mode a desktop is
/// put into when it is plugged into a television.
///
/// Written from the setting, as the app starts and as the desktop's window is
/// set up. It lives here because [playerFormFactorOf] is a plain function with
/// no `ref` to read a provider through.
final ValueNotifier<bool> fullScreenModeActive = ValueNotifier<bool>(false);

/// The orientation policy a device wants from the player.
///
/// Derived from [DeviceProfile] rather than [Platform]: an Android TV and an
/// Android phone are both `Platform.isAndroid`, and pinning a television to
/// portrait is nonsense.
enum PlayerFormFactor {
  /// Rotates to match the video, and is handed back to the system on exit.
  phone,

  /// Rotates to match the video, and is handed back to the system on exit.
  tablet,

  /// A fixed landscape panel. Orientation requests are meaningless.
  tv,

  /// A window, not a screen. Orientation requests are meaningless.
  desktop,

  /// The device profile has not resolved yet. Treated as "do not touch": the
  /// player pins nothing, so there is nothing to restore either.
  unknown;

  /// Whether the player is allowed to pin this device to an orientation.
  ///
  /// Doubles as the platform gate for the orientation API: [phone] and
  /// [tablet] are only ever produced from an Android or iOS device profile, so
  /// no separate `Platform` check is needed.
  bool get pinsOrientation =>
      this == PlayerFormFactor.phone || this == PlayerFormFactor.tablet;

  /// Whether a finger is the only thing that drives this player.
  ///
  /// The gate for anything that defends against accidental contact, the screen
  /// lock above all. A remote has no accidental surface, a mouse has no
  /// pocket, and [unknown] is still "do not touch".
  ///
  /// A second getter rather than a use of [pinsOrientation], which names the
  /// same two members today and means something else entirely.
  bool get isTouch =>
      this == PlayerFormFactor.phone || this == PlayerFormFactor.tablet;
}

/// Maps the app-wide device profile onto the player's orientation policy.
///
/// Takes the nullable value straight off `deviceProfileProvider.asData`. A
/// profile that has not resolved yet is [PlayerFormFactor.unknown] rather than
/// a guess: guessing "phone" on a television would pin a TV to portrait for
/// the life of the process, and full screen mode is no substitute for a
/// verdict either.
PlayerFormFactor playerFormFactorOf(DeviceProfile? profile) {
  if (kIsWeb || profile == null) return PlayerFormFactor.unknown;
  // isTv wins: a leanback device also measures wide enough to set isTablet.
  // Full screen mode reaches the same verdict by choice, not by hardware.
  if (profile.isTv || fullScreenModeActive.value) return PlayerFormFactor.tv;
  if (profile.isDesktopOS) return PlayerFormFactor.desktop;
  return profile.isTablet ? PlayerFormFactor.tablet : PlayerFormFactor.phone;
}

/// A transport command issued from the picture-in-picture window's buttons.
///
/// Delivered by `MainActivity`'s broadcast receiver while the app is in PiP
/// and the Flutter UI is not being touched at all.
enum PipAction { play, pause, seekForward, seekBackward }

class PlayerPlatformService {
  /// Shared with `MainActivity.CHANNEL`. Traffic runs both ways over it:
  /// `enterPip`/`setPipState` out, transport actions and `pipModeChanged` back.
  static const MethodChannel _pipChannel = MethodChannel(
    'dev.akash.skystream.player/pip',
  );

  /// `AppDelegate.swift`'s: asks iOS to turn to the device's orientation.
  static const MethodChannel _orientationChannel = MethodChannel(
    'dev.akash.skystream/orientation',
  );

  static const List<DeviceOrientation> _landscape = [
    DeviceOrientation.landscapeLeft,
    DeviceOrientation.landscapeRight,
  ];

  /// portraitDown is honoured on Android and quietly dropped on iPhone, whose
  /// Info.plist declares only portrait, landscapeLeft and landscapeRight.
  static const List<DeviceOrientation> _portrait = [
    DeviceOrientation.portraitUp,
    DeviceOrientation.portraitDown,
  ];

  /// The seek distance the PiP buttons advertise — `ic_replay_10` and
  /// `ic_forward_10` in `MainActivity.createPipActions`. Exposed so the
  /// handler cannot drift from the icons on screen.
  static const Duration pipSeekStep = Duration(seconds: 10);

  /// How long a shape has to hold before the player believes it.
  ///
  /// A duration and not a count of readings: a paused engine has nothing new to
  /// report, so a player paused on its first frame would never see a second
  /// reading and never settle.
  static const Duration shapeSettleDelay = Duration(milliseconds: 750);

  /// The shape the player is waiting on, and the clock it is waiting out.
  ///
  /// Dropped, not carried, the moment the rendered size becomes unknown again,
  /// so the next episode settles on its own readings.
  Orientation? _shapeCandidate;
  Timer? _shapeSettleTimer;

  /// The orientation this service actually asked the OS for, or null if it
  /// never has.
  ///
  /// Nothing is re-sent while the verdict is unchanged, so a resolution change
  /// inside one landscape film is silent, and nothing is restored unless
  /// something was pinned.
  Orientation? _pinnedOrientation;

  /// Which way up the app was when this session first turned it: the system's
  /// own choice, since nothing else in the app pins. iOS goes back to it on
  /// the way out when the device can't say which way up it is.
  Orientation? _orientationBeforePin;

  /// The orientation the viewer's rotate press asked for, or null while the
  /// video decides.
  ///
  /// Held until [restoreOrientation]: whoever watches a series upright doesn't
  /// want to be turned at each episode.
  Orientation? _chosenByViewer;

  /// Whether a rotate press is holding the device against the video's shape.
  bool get viewerChoseOrientation => _chosenByViewer != null;

  /// Returns whether the window actually shrank. False covers pre-Oreo, a
  /// device that refuses, and a user who has turned PiP off for this app,
  /// which Android reports as a plain `false`.
  ///
  /// [videoSize] shapes the window; without it Android keeps whatever shape it
  /// used last, so a 2.39:1 film is letterboxed inside an already small
  /// window. Null and zero sizes are not sent at all.
  ///
  /// The platform gate reads [defaultTargetPlatform] rather than
  /// `Platform.isAndroid` because only the former can be overridden by a test.
  Future<bool> enterPip(bool isPlaying, {Size? videoSize}) async {
    if (defaultTargetPlatform != TargetPlatform.android) return false;
    try {
      final entered = await _pipChannel.invokeMethod<bool>('enterPip', {
        'isPlaying': isPlaying,
        ..._videoSizeArgs(videoSize),
      });
      return entered ?? false;
    } catch (e) {
      // Pre-Oreo answers UNSUPPORTED, and a TV or a locked device can refuse
      // outright. Failing to shrink is not worth interrupting playback for.
      if (kDebugMode) debugPrint('PlayerPlatformService.enterPip: $e');
      return false;
    }
  }

  /// The video's shape as MainActivity wants it, or nothing at all.
  ///
  /// Absent rather than zero before the first frame is decoded: Android throws
  /// IllegalArgumentException out of `enterPictureInPictureMode` for an aspect
  /// ratio it does not like.
  static Map<String, int> _videoSizeArgs(Size? size) {
    if (size == null || size.width <= 0 || size.height <= 0) {
      return const <String, int>{};
    }
    return <String, int>{
      'videoWidth': size.width.round(),
      'videoHeight': size.height.round(),
    };
  }

  /// Keeps the PiP window's middle button showing the right play/pause icon.
  ///
  /// Fire-and-forget: it is driven from a playback-state listener, and a
  /// dropped icon refresh is not worth making that listener async. The catch
  /// is load-bearing — without it a missing native handler surfaces as an
  /// unhandled async error far from this call.
  ///
  /// Carries [videoSize] because the next episode can be shaped differently
  /// from the one that opened the window, and [whenLeft]: whether Android
  /// opens the window by itself as the viewer leaves the app. It holds until
  /// the next call.
  void syncPipState(bool isPlaying, {Size? videoSize, bool whenLeft = false}) {
    if (defaultTargetPlatform != TargetPlatform.android) return;
    unawaited(
      _pipChannel
          .invokeMethod<void>('setPipState', {
            'isPlaying': isPlaying,
            'whenLeft': whenLeft,
            ..._videoSizeArgs(videoSize),
          })
          .catchError((Object e) {
            if (kDebugMode) {
              debugPrint('PlayerPlatformService.syncPipState: $e');
            }
          }),
    );
  }

  /// Routes the PiP window's transport buttons and mode changes back to the
  /// screen.
  ///
  /// Callback-based and state-free: this class has no idea what "play" should
  /// do. The screen owns the controller and decides.
  ///
  /// Not gated on Android: a handler on a channel no other platform sends to
  /// is already inert, and a runtime gate would make the routing untestable.
  ///
  /// The handler is keyed by channel name, so it is process-wide and a second
  /// call replaces the first. [detachPipListener] must run on teardown, or the
  /// handler closes over a dead screen while Android tears the PiP window
  /// down.
  void attachPipListener({
    required void Function(PipAction action) onAction,
    required void Function(bool inPip) onModeChanged,
  }) {
    _pipChannel.setMethodCallHandler((call) async {
      switch (call.method) {
        case 'pipModeChanged':
          // `== true` rather than a cast: the argument crosses the channel as
          // a dynamic, and a malformed one should not throw into the engine.
          onModeChanged(call.arguments == true);
        case 'play':
          onAction(PipAction.play);
        case 'pause':
          onAction(PipAction.pause);
        case 'seekForward':
          onAction(PipAction.seekForward);
        case 'seekBackward':
          onAction(PipAction.seekBackward);
        // Anything else is ignored rather than answered with
        // notImplemented(): MainActivity invokes these with no result
        // callback, so the exception would have nowhere to go.
      }
      return null;
    });
  }

  void detachPipListener() => _pipChannel.setMethodCallHandler(null);

  /// Turns the device sideways for a film whose picture is still to come: nearly
  /// all are wider than they are high, and a device that turns under the first
  /// picture takes the viewer's eyes off it. A clip shot upright turns it back
  /// ([applyVideoOrientation]).
  ///
  /// Does nothing where the device is held one way already: between two episodes
  /// it stays as it is.
  void expectFilm(PlayerFormFactor form) {
    if (!form.pinsOrientation || _pinnedOrientation != null) return;
    _pin(Orientation.landscape);
  }

  /// Points the device the way the video is shaped, once the video's shape has
  /// stopped changing.
  ///
  /// The player's own decision, until the viewer presses rotate: from then to
  /// the end of that video [flipOrientation] has the say.
  ///
  /// [renderedSize] is the picture as it stands on the screen, with its
  /// rotation and its pixels' shape: a clip shot in portrait on a handset is
  /// stored as landscape frames, and would turn the device the wrong way.
  /// Without one it stays as [expectFilm] has it.
  ///
  /// A shape has to hold for [shapeSettleDelay] before it is believed. An
  /// unknown size — what every source has while it opens — drops the candidate
  /// but leaves [_pinnedOrientation] alone, so the device does not swing back
  /// between two episodes; and only a changed verdict is sent, so an HLS
  /// variant switch inside one landscape film stays silent.
  ///
  /// This overrides the OS rotation lock, which neither platform exposes a way
  /// to detect. The pin is always a pair, so the handset can still be turned
  /// end for end, and [restoreOrientation] undoes it on the way out.
  void applyVideoOrientation(
    PlayerFormFactor form, {
    required Size? renderedSize,
  }) {
    // Full screen mode can turn a phone into a `tv` between two ticks, and a
    // candidate armed a moment earlier must not go on to rotate a television.
    // An automatic turn that undoes the viewer's press reads as a bug.
    if (!form.pinsOrientation || _chosenByViewer != null) {
      return _dropShapeCandidate();
    }
    if (renderedSize == null ||
        renderedSize.width <= 0 ||
        renderedSize.height <= 0) {
      return _dropShapeCandidate();
    }
    // Square counts as landscape: a 1:1 clip fits either way and landscape is
    // where the controls have room. Decoder buffers are padded up to a
    // multiple of sixteen, so a near-square picture can round across the line
    // either way, and either verdict serves it.
    final wanted = renderedSize.width >= renderedSize.height
        ? Orientation.landscape
        : Orientation.portrait;
    // Already waiting on this verdict. Let the clock run rather than restart
    // it, or a film that ticks four times a second would never settle.
    if (wanted == _shapeCandidate) return;
    _dropShapeCandidate();
    if (wanted == _pinnedOrientation) return;
    _shapeCandidate = wanted;
    _shapeSettleTimer = Timer(shapeSettleDelay, () {
      _shapeSettleTimer = null;
      _shapeCandidate = null;
      _pin(wanted);
    });
  }

  /// Turns the device the other way until the player is left: the rotate
  /// button.
  ///
  /// At once, with no settle: the viewer asked. The way it is now is the
  /// viewer's last press if there was one, since a second press can land
  /// before the window has finished turning from the first, and otherwise the
  /// window's own shape, which is what the viewer is looking at.
  ///
  /// Holds against [applyVideoOrientation] until [restoreOrientation]. Like
  /// every pin here it is a pair, so the handset can still be turned end for
  /// end.
  void flipOrientation(PlayerFormFactor form) {
    if (!form.pinsOrientation) return;
    _dropShapeCandidate();
    final now =
        _chosenByViewer ??
        _viewOrientation() ??
        _pinnedOrientation ??
        Orientation.portrait;
    final wanted = now == Orientation.landscape
        ? Orientation.portrait
        : Orientation.landscape;
    _chosenByViewer = wanted;
    _pin(wanted);
  }

  void _pin(Orientation wanted) {
    _orientationBeforePin ??= _viewOrientation();
    _pinnedOrientation = wanted;
    unawaited(
      SystemChrome.setPreferredOrientations(
        wanted == Orientation.landscape ? _landscape : _portrait,
      ),
    );
  }

  /// Forgets the shape being waited on and stops the clock waiting on it.
  ///
  /// Never touches [_pinnedOrientation]: what has already been asked of the OS
  /// is a fact about the device, not part of the settle.
  void _dropShapeCandidate() {
    _shapeSettleTimer?.cancel();
    _shapeSettleTimer = null;
    _shapeCandidate = null;
  }

  /// Hands orientation back to the system on the way out.
  ///
  /// An empty list: whatever the manifest and Info.plist allow, chosen by the
  /// system, the user's rotation lock included. Outside the player the app
  /// follows the device, as a native app does. On Android that is
  /// `SCREEN_ORIENTATION_UNSPECIFIED`; `DeviceOrientation.values` would be
  /// `FULL_USER`, which also turns a phone upside down.
  ///
  /// Gated on [_pinnedOrientation]: a player that pinned nothing has nothing to
  /// hand back.
  ///
  /// Also the only thing that stops the settle clock, so it has to run on the
  /// way out of every session: a [shapeSettleDelay] timer outliving the screen
  /// would rotate the device under whatever came next.
  ///
  /// [forNow] is while something stands over the player. The next pin may come
  /// before the window has turned back, and would take the player's own way up
  /// for the one before it, so that one is kept until the player is left.
  void restoreOrientation({bool forNow = false}) {
    _dropShapeCandidate();
    _chosenByViewer = null;
    final before = _orientationBeforePin;
    if (!forNow) _orientationBeforePin = null;
    if (_pinnedOrientation == null) return;
    _pinnedOrientation = null;
    unawaited(_handBackToSystem(before));
  }

  /// Holds [orientations] until [restoreOrientation]: an extension's full-screen window that asked for them, on an
  /// iPhone (Phase 7c's §5; the owner's one exception to no pins outside the player, 2026-10-08).
  void pinOrientation(List<DeviceOrientation> orientations) {
    _dropShapeCandidate();
    _orientationBeforePin ??= _viewOrientation();
    _pinnedOrientation = orientations.contains(DeviceOrientation.portraitUp)
        ? Orientation.portrait
        : Orientation.landscape;
    unawaited(SystemChrome.setPreferredOrientations(orientations));
  }

  /// The release, then on iOS a request to follow the device.
  ///
  /// iOS keeps a turned interface for as long as it is still allowed, so a
  /// handset held upright stayed sideways after the player until it was
  /// moved, and for good under the rotation lock. Android re-reads its own
  /// settings at once. The request waits for the release, because iOS refuses
  /// an orientation the player's pin still excludes.
  ///
  /// [before] is where iOS goes when the device has no reading: face up, face
  /// down, or a simulator, which has no accelerometer.
  Future<void> _handBackToSystem(Orientation? before) async {
    await SystemChrome.setPreferredOrientations(const []);
    if (defaultTargetPlatform != TargetPlatform.iOS) return;
    try {
      await _orientationChannel.invokeMethod<void>('followDevice', {
        'fallback': ?before?.name,
      });
    } catch (e) {
      if (kDebugMode) debugPrint('PlayerPlatformService.followDevice: $e');
    }
  }

  /// Which way up the app's window is, or null before it has a size.
  static Orientation? _viewOrientation() {
    final size =
        WidgetsBinding.instance.platformDispatcher.implicitView?.physicalSize;
    if (size == null || size.isEmpty) return null;
    return size.width > size.height
        ? Orientation.landscape
        : Orientation.portrait;
  }

  /// Puts the window back as the app has it outside a video: full screen while
  /// [fullScreenModeActive], and out of it otherwise, whatever put it there.
  ///
  /// Not a toggle: the OS window controls can change the state behind us, so
  /// mirrored state would be wrong and leave the viewer stranded in a
  /// chrome-less full-screen window after the video closes.
  Future<void> restoreFullscreen() async {
    if (Platform.isAndroid || Platform.isIOS) return;
    final full = fullScreenModeActive.value;
    try {
      if (await fullScreenWindow.stands() != full) {
        await fullScreenWindow.put(fullScreen: full);
      }
    } catch (e) {
      if (kDebugMode) debugPrint('PlayerPlatformService.restoreFullscreen: $e');
    }
  }

  /// Asks the window to change state. It answers by calling back.
  ///
  /// Nothing is returned: F11 and the macOS green button move the window without
  /// coming through here. Callers mirror the state from
  /// [WindowListener.onWindowEnterFullScreen] instead, and from
  /// [fullscreenAhead] while the window is on its way.
  Future<void> toggleFullscreen() async {
    if (Platform.isAndroid || Platform.isIOS) return;
    try {
      await fullScreenWindow.put(fullScreen: !await fullScreenWindow.stands());
    } catch (e) {
      if (kDebugMode) debugPrint('PlayerPlatformService.toggleFullscreen: $e');
    }
  }

  /// Where the window is going, for as long as the system takes it there.
  ValueListenable<bool?> get fullscreenAhead => fullScreenWindow.ahead;

  /// Whether the window is full screen right now.
  ///
  /// For seeding a mirror on the way in: the window may already have been put
  /// there by F11 or the green button long before the player opened. False
  /// where there is no window at all, which is also the right answer.
  Future<bool> isFullscreen() async {
    if (Platform.isAndroid || Platform.isIOS) return false;
    try {
      return await fullScreenWindow.stands();
    } catch (e) {
      if (kDebugMode) debugPrint('PlayerPlatformService.isFullscreen: $e');
      return false;
    }
  }

  /// Subscribes [listener] to the window's own state changes.
  ///
  /// The indirection exists for the platform gate: window_manager's Dart side
  /// happily registers a listener on Android, where nothing will ever call it.
  void addWindowListener(WindowListener listener) {
    if (Platform.isAndroid || Platform.isIOS) return;
    windowManager.addListener(listener);
  }

  void removeWindowListener(WindowListener listener) {
    if (Platform.isAndroid || Platform.isIOS) return;
    windowManager.removeListener(listener);
  }
}
