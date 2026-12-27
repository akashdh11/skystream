import 'dart:async';
import 'dart:ui' show AppExitResponse;

import 'package:flutter/foundation.dart' show ValueListenable, ValueNotifier;
import 'package:flutter/widgets.dart'
    show AppLifecycleListener, AppLifecycleState, WidgetsBinding;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_core/sky_core.dart' show Pausable;
import 'package:skystream/core/logger/app_logger.dart' show talker;

part 'app_lifecycle_controller.g.dart';

/// Whether the app is in front, and what the things that registered with it are
/// told when the app goes to the background, comes back and is asked to exit.
///
/// One `AppLifecycleListener` carries all of it:
///
/// - **[foreground]** is true in `resumed` and `inactive`: a desktop window that
///   lost focus is still in front. It is also true while the state is still
///   null, because a launched app is in front: every widget test starts with no
///   state, and some platforms report none until after their first frame.
/// - **A [Pausable]** is paused once when the app goes from the foreground to
///   `hidden`, `paused` or `detached`, and resumed once when it comes back. The
///   steps from one of those states to another change nothing, so going on from
///   `hidden` to `paused` does not pause again. The controller keeps the set of
///   the pausables it has paused and not resumed, and each call goes through it:
///   one that is paused is not paused again, and one that is not paused is not
///   resumed. Each is told what the foreground reads when its turn comes, so a
///   pausable that adds, removes or changes the state inside its own call
///   leaves every pausable as the app now is (backlog g1).
/// - **An exit hook** runs when the platform asks the app to exit, and again
///   when the app is `detached`. The platform's request waits for the hooks, but
///   no longer than `exitHookTimeout`, and then lets the app exit: a disk that
///   stalled must not hold up the exit of a desktop window. A hook that is still
///   running by then is left to run on, as nothing can stop it. `detached` waits
///   for nothing.
///
/// Whatever a pausable or an exit hook throws is logged, and never keeps the
/// next one from being told.
class AppLifecycleController {
  /// Starts from [initialState], which is the binding's own state unless given:
  /// null before the platform has reported one.
  ///
  /// Needs a binding, so a test builds it in a `testWidgets` body.
  AppLifecycleController({
    AppLifecycleState? initialState,
    Duration exitHookTimeout = const Duration(milliseconds: 500),
  }) : _exitHookTimeout = exitHookTimeout,
       _foreground = ValueNotifier<bool>(
         _inFront(initialState ?? WidgetsBinding.instance.lifecycleState),
       ) {
    _listener = AppLifecycleListener(
      onStateChange: _onStateChange,
      onExitRequested: _onExitRequested,
    );
  }

  final Duration _exitHookTimeout;
  final ValueNotifier<bool> _foreground;
  late final AppLifecycleListener _listener;

  /// In the order they were added, and each once.
  final Set<Pausable> _pausables = <Pausable>{};

  /// The pausables this has paused and not resumed since. One that is removed
  /// while it is paused stays here, as it stays paused: added again in the
  /// background it is not paused a second time, and the next return resumes
  /// it.
  final Set<Pausable> _paused = <Pausable>{};
  final List<Future<void> Function()> _exitHooks = [];

  /// Whether the app is in front.
  ///
  /// It changes when the app leaves the foreground or comes back, and not for
  /// the steps inside either: `resumed` to `inactive` is no change. Its value is
  /// already the new one when it notifies, and when the pausables are told.
  ValueListenable<bool> get foreground => _foreground;

  /// Pauses [p] when the app goes to the background and resumes it when the app
  /// comes back, until it is removed.
  ///
  /// A pausable that is added while the app is in the background is paused at
  /// once, so that it is paused exactly while the app is out of sight, unless
  /// it is paused already: one removed while paused and added again is not
  /// paused twice. Adding one that is added already changes nothing.
  void addPausable(Pausable p) {
    if (!_pausables.add(p)) return;
    if (!_foreground.value) _tell(p, inFront: false);
  }

  /// Stops telling [p] anything. It is left as it is: a pausable that is paused
  /// stays paused, and counts as paused if it is added again.
  void removePausable(Pausable p) => _pausables.remove(p);

  /// Runs [hook] when the app is asked to exit, and when it is `detached`.
  ///
  /// A hook runs again each time, so it has to do no harm when run twice. All
  /// the hooks start together, in the order they were added, so one that never
  /// finishes does not keep another from starting.
  ///
  /// The cap on the exit request's wait (`exitHookTimeout`, 500 ms unless given)
  /// is a timer, and a timer cannot cut into code that runs without awaiting. A
  /// hook that blocks holds the answer for as long as it blocks: one whose
  /// 800 ms of work is synchronous has the request answered after 800 ms, not
  /// 500, and what a hook does before its first `await` runs before the cap has
  /// even started. So a hook keeps its synchronous part short, and does its slow
  /// work through I/O it awaits.
  void addExitHook(Future<void> Function() hook) => _exitHooks.add(hook);

  /// Stops listening to the platform. Call it once.
  void dispose() {
    _listener.dispose();
    _foreground.dispose();
  }

  static bool _inFront(AppLifecycleState? state) => switch (state) {
    null || AppLifecycleState.resumed || AppLifecycleState.inactive => true,
    AppLifecycleState.hidden ||
    AppLifecycleState.paused ||
    AppLifecycleState.detached => false,
  };

  void _onStateChange(AppLifecycleState state) {
    final front = _inFront(state);
    if (front != _foreground.value) {
      // The ones that are registered now, taken before anyone is told: whoever
      // registers in the meantime sees the new value, and is dealt with by
      // [addPausable].
      final told = List<Pausable>.of(_pausables);
      _foreground.value = front;
      for (final p in told) {
        // Not one that an earlier call removed. Each is told what the
        // foreground reads now: a call before it may have changed the state.
        if (_pausables.contains(p)) _tell(p, inFront: _foreground.value);
      }
    }
    if (state == AppLifecycleState.detached) unawaited(_runExitHooks());
  }

  /// Resumes [p] when [inFront] and it is paused, and pauses it when not and it
  /// is not paused: telling it twice the same thing tells it once.
  void _tell(Pausable p, {required bool inFront}) {
    // Noted before the call, so that a call nested inside it sees it.
    if (inFront ? !_paused.remove(p) : !_paused.add(p)) return;
    try {
      if (inFront) {
        p.resume();
      } else {
        p.pause();
      }
    } catch (error, stack) {
      talker.error(
        '${p.runtimeType} failed to ${inFront ? 'resume' : 'pause'}',
        error,
        stack,
      );
    }
  }

  Future<AppExitResponse> _onExitRequested() async {
    await runExitHooks();
    return AppExitResponse.exit;
  }

  /// Runs the exit hooks as at a request to exit, for an end that the platform
  /// may not ask about. The cap ends the wait, not the hooks: one still running
  /// is left to run.
  Future<void> runExitHooks() =>
      _runExitHooks().timeout(_exitHookTimeout, onTimeout: () {});

  /// Starts every hook, then waits for all of them. It never throws: a hook
  /// that fails is logged where it failed, so an error that comes after the exit
  /// request stopped waiting is handled too, and not left to the zone.
  ///
  /// It is `async` so that what it returns is a `Future<void>`: `timeout`
  /// checks `onTimeout` against the type of the future it is called on, and
  /// `Future.wait`'s is `Future<List<void>>`.
  Future<void> _runExitHooks() async {
    await Future.wait([
      for (final hook in List<Future<void> Function()>.of(_exitHooks))
        _runExitHook(hook),
    ]);
  }

  Future<void> _runExitHook(Future<void> Function() hook) async {
    try {
      await hook();
    } catch (error, stack) {
      talker.error('An exit hook failed', error, stack);
    }
  }
}

/// The app's one [AppLifecycleController], for the life of the app.
///
/// The container disposes it, which ends its listening. Reading it needs a
/// binding.
@Riverpod(keepAlive: true)
AppLifecycleController appLifecycleController(Ref ref) {
  final controller = AppLifecycleController();
  ref.onDispose(controller.dispose);
  return controller;
}
