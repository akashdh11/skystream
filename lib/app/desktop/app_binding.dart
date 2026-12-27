import 'dart:async' show StreamSubscription;
import 'dart:ui' show AccessibilityFeatures;

import 'package:flutter/foundation.dart'
    show
        TargetPlatform,
        ValueListenable,
        ValueNotifier,
        defaultTargetPlatform,
        visibleForTesting;
import 'package:flutter/semantics.dart' show debugSemanticsDisableAnimations;
import 'package:flutter/widgets.dart'
    show AppLifecycleState, WidgetsBinding, WidgetsFlutterBinding;
import 'package:skystream/app/desktop/system_access.dart'
    show SystemAccess, SystemAccessSource, nobodyAsked;
import 'package:skystream/core/logger/app_logger.dart' show talker;

/// Lets the app count as in front while its window is hidden behind the
/// player's, where the film shows in a window of its own.
///
/// To Flutter a hidden window is an app out of sight. It draws no frame then,
/// and all that waits for the viewer to come back waits: a dead link isn't
/// replaced, the extensions' work stands still. But the viewer is there, at the
/// film. So while [isBehindFilm], `hidden` is passed on as `inactive`, which is
/// what the app would be if its window stood behind the player's. It happens
/// here alone, before anybody hears of it: the frames, every observer and
/// `AppLifecycleController` go by what this passes on.
///
/// Nothing is changed while [isBehindFilm] is false.
mixin AppBehindFilmBinding on WidgetsBinding {
  /// Whether the app's window is out of sight for the player's, and only for
  /// it. The guard of the two windows says so: before it hides the app's, and
  /// until that is back.
  bool get isBehindFilm => _isBehindFilm;
  bool _isBehindFilm = false;
  set isBehindFilm(bool value) {
    _isBehindFilm = value;
    // The viewer had minimised it before the film came up. The system has said
    // so already, and won't say it again.
    if (value && lifecycleState == AppLifecycleState.hidden) {
      super.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    }
    // Nothing the other way: the window comes back with this, and the system
    // tells of that.
  }

  @override
  void handleAppLifecycleStateChanged(AppLifecycleState state) {
    if (_isBehindFilm && state == AppLifecycleState.hidden) {
      // The binding goes there by way of `inactive`, which everybody has heard,
      // unless this is the first word of the system's there is.
      if (lifecycleState == null) {
        super.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      }
      return;
    }
    // The app ends. Listeners count on hearing of `hidden` before `paused`.
    if (state == AppLifecycleState.paused &&
        lifecycleState == AppLifecycleState.inactive) {
      super.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    }
    super.handleAppLifecycleStateChanged(state);
  }
}

/// Adds to what the engine says of the person what [SystemAccessSource] knows:
/// that a screen reader runs, and that they want less motion.
///
/// Flutter's animations ask the binding and not the `MediaQuery`, so it has to
/// be said here. `SystemAccessScope` says the same to the widgets. The engine's
/// own "yes" always stands.
mixin SystemAccessBinding on WidgetsBinding {
  /// What was heard last.
  ValueListenable<SystemAccess> get systemAccess => _systemAccess;
  final ValueNotifier<SystemAccess> _systemAccess = ValueNotifier(nobodyAsked);
  StreamSubscription<SystemAccess>? _heard;

  /// Whether the computer has said anything yet, be it that there is nothing.
  bool _isAnswered = false;

  /// Goes by what [source] says from now on. Nobody waits for its first word,
  /// and one that fails leaves everything as it was.
  void hearSystemAccess(SystemAccessSource source) {
    _heard?.cancel().ignore();
    _heard = source.watch().listen(
      _hear,
      onError: (Object error) =>
          talker.info('accessibility: no answer (${error.runtimeType})'),
    );
  }

  void _hear(SystemAccess access) {
    final isNews = access != _systemAccess.value;
    if (_isAnswered && !isNews) return;
    _isAnswered = true;
    // A report holds the log, so it says what the computer answered.
    talker.info(
      'accessibility: screen reader ${access.isReaderOn ? 'on' : 'off'}, '
      '${access.wantsLessMotion ? 'less motion' : 'usual motion'}',
    );
    if (!isNews) return;
    _systemAccess.value = access;
    // Everybody who follows the engine's flags is told as by the engine.
    handleAccessibilityFeaturesChanged();
  }

  @override
  AccessibilityFeatures get accessibilityFeatures {
    final said = super.accessibilityFeatures;
    final access = _systemAccess.value;
    return access == nobodyAsked ? said : _MoreFeatures(said, access);
  }

  /// A test's own word on it goes first.
  @override
  bool get disableAnimations =>
      super.disableAnimations ||
      debugSemanticsDisableAnimations == null &&
          _systemAccess.value.wantsLessMotion;
}

/// The engine's flags with [_more] on top.
final class _MoreFeatures implements AccessibilityFeatures {
  const _MoreFeatures(this._said, this._more);

  final AccessibilityFeatures _said;
  final SystemAccess _more;

  @override
  bool get accessibleNavigation =>
      _said.accessibleNavigation || _more.isReaderOn;
  @override
  bool get disableAnimations =>
      _said.disableAnimations || _more.wantsLessMotion;
  @override
  bool get reduceMotion => _said.reduceMotion || _more.wantsLessMotion;

  @override
  bool get invertColors => _said.invertColors;
  @override
  bool get boldText => _said.boldText;
  @override
  bool get highContrast => _said.highContrast;
  @override
  bool get onOffSwitchLabels => _said.onOffSwitchLabels;
  @override
  bool get supportsAnnounce => _said.supportsAnnounce;
  @override
  bool get autoPlayAnimatedImages => _said.autoPlayAnimatedImages;
  @override
  bool get autoPlayVideos => _said.autoPlayVideos;
  @override
  bool get deterministicCursor => _said.deterministicCursor;
}

class _TwoWindowsAppBinding extends WidgetsFlutterBinding
    with AppBehindFilmBinding, SystemAccessBinding {}

class _MacAppBinding extends WidgetsFlutterBinding with SystemAccessBinding {}

/// `WidgetsFlutterBinding.ensureInitialized()`, with [SystemAccessBinding] on
/// the three desktops, and on Windows and Linux with [AppBehindFilmBinding]:
/// nowhere else does the film have a window of its own.
///
/// A binding that is there already stays: a test's own, or that of a start
/// before this one.
void ensureAppBinding({
  @visibleForTesting
  SystemAccessSource? Function() source = SystemAccessSource.ofThisComputer,
}) {
  if (!_hasBinding) {
    switch (defaultTargetPlatform) {
      case TargetPlatform.windows || TargetPlatform.linux:
        _TwoWindowsAppBinding();
      case TargetPlatform.macOS:
        _MacAppBinding();
      case _:
    }
    if (WidgetsFlutterBinding.ensureInitialized()
        case final SystemAccessBinding binding) {
      if (source() case final computer?) binding.hearSystemAccess(computer);
    }
  }
  WidgetsFlutterBinding.ensureInitialized();
}

/// Flutter has no question for it: without one, `instance` throws.
bool get _hasBinding {
  try {
    WidgetsBinding.instance;
    return true;
  } on Object {
    return false;
  }
}
