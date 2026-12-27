import 'package:flutter/foundation.dart'
    show TargetPlatform, ValueListenable, defaultTargetPlatform;
import 'package:flutter/services.dart'
    show MethodCall, MethodChannel, MissingPluginException;
import 'package:flutter/widgets.dart'
    show WidgetsBinding, WidgetsBindingObserver;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_core/sky_core.dart'
    show MemoryPressureHandler, MemoryPressureLevel;
import 'package:skystream/common/lifecycle/app_lifecycle_controller.dart';
import 'package:skystream/core/logger/app_logger.dart' show talker;

part 'memory_pressure.g.dart';

/// Tells whatever registered when the system says that memory is short, and
/// how much it asks for.
///
/// It is the app's only observer of memory pressure: it adds itself to the
/// binding, and everything else that reacts to a warning registers here. A
/// warning reaches each handler once, in the order they registered, with its
/// [MemoryPressureLevel].
///
/// **Android: the system's trim level** (backlog g14). Each `onTrimMemory` comes
/// with a level, and MainActivity sends it on [trimChannel], as `trim` with the
/// level, after the embedding has had the call. The bus maps the level
/// ([levelOfTrim]):
///
/// - `TRIM_MEMORY_RUNNING_LOW` (10) and `TRIM_MEMORY_RUNNING_CRITICAL` (15),
///   which come while the app runs, are [MemoryPressureLevel.critical];
/// - `TRIM_MEMORY_UI_HIDDEN` (20), which comes on every trip to the background,
///   and `TRIM_MEMORY_BACKGROUND` (40), the process put on the cached list, are
///   [MemoryPressureLevel.background];
/// - `TRIM_MEMORY_MODERATE` (60) and `TRIM_MEMORY_COMPLETE` (80), the process in
///   the middle of that list or next to be killed, are
///   [MemoryPressureLevel.critical];
/// - `TRIM_MEMORY_RUNNING_MODERATE` (5), and anything below 10, is told to
///   nobody.
///
/// The embedding sends its own bare warning for the same call, from level 10
/// and once the first frame is on screen ([didHaveMemoryPressure]). On Android
/// that warning only counts ([warnings]): the trim that follows it is the one
/// that is told, once. Nothing is kept from one message for the next.
///
/// **iOS: by the foreground.** Its warning carries no level, so the bus reads
/// the foreground when the warning arrives: in front it is
/// [MemoryPressureLevel.critical], and out of sight
/// [MemoryPressureLevel.background]. iOS sends the warning on every trip to the
/// background, so the second is the common one there.
///
/// **macOS, Windows and Linux never warn.**
///
/// **What comes first.** With each bare warning the framework clears its image
/// cache and `rootBundle`'s cache before any observer is told, so a handler
/// finds both empty. On Android the warning goes before the trim, so this holds
/// for every trim the embedding warns of; a trim before the first frame, or
/// below 10, comes with no warning and clears nothing first.
///
/// **What it does not do.** It only tells its handlers: it clears no cache of
/// its own and asks for no frame. A handler does its own work, including asking
/// for a frame while frames are off, as they are in the background.
///
/// A handler that throws is logged, and the rest are still told.
///
/// Needs a binding, so a test builds it in a `testWidgets` body. On Android the
/// bus is the one handler of [trimChannel]: one bus at a time.
class MemoryPressureBus with WidgetsBindingObserver {
  /// Starts listening to the platform. [foreground] says whether the app is in
  /// front, and is read when each warning arrives, not now. [platform] is
  /// `defaultTargetPlatform` unless a test gives one, read now: on Android the
  /// bus also takes the trims of [trimChannel].
  MemoryPressureBus({
    required ValueListenable<bool> foreground,
    TargetPlatform? platform,
  }) : _foreground = foreground,
       _byTrimLevel =
           (platform ?? defaultTargetPlatform) == TargetPlatform.android {
    WidgetsBinding.instance.addObserver(this);
    if (_byTrimLevel) trimChannel.setMethodCallHandler(_onTrim);
  }

  /// Where MainActivity sends each trim level, as `trim` with the level.
  static const MethodChannel trimChannel = MethodChannel(
    'skystream/memory_trim',
  );

  /// The level of an Android trim of [trimLevel], or null for one that is told
  /// to nobody: below `TRIM_MEMORY_RUNNING_LOW` (10). Running low or critical
  /// (10 to 19) and the process near its end (60 and up) are critical; the UI
  /// hidden and the process cached (20 to 59) are a background trim.
  static MemoryPressureLevel? levelOfTrim(int trimLevel) {
    if (trimLevel < 10) return null;
    if (trimLevel < 20 || trimLevel >= 60) return MemoryPressureLevel.critical;
    return MemoryPressureLevel.background;
  }

  final ValueListenable<bool> _foreground;

  /// Whether the level comes from the trims of [trimChannel], as on Android,
  /// and not from the foreground.
  final bool _byTrimLevel;

  /// In the order they were registered.
  final List<_Registration> _registrations = [];
  int _warnings = 0;

  /// Whether [dispose] has run: a registration after it is kept by nobody.
  bool _disposed = false;

  /// How many bare warnings the platform has sent since the bus was made,
  /// whether or not a handler was registered to hear them. A trim of
  /// [trimChannel] and a call of [emit] are none of them.
  ///
  /// It is mostly a count of app switches, and no count of shortages: Android
  /// warns at every `TRIM_MEMORY_UI_HIDDEN`, and iOS at every trip to the
  /// background.
  int get warnings => _warnings;

  /// Adds [handler], which is told of every warning from now on, after the
  /// handlers that were registered before it. Returns the function that removes
  /// it again.
  ///
  /// Each call is a registration of its own: a handler that is registered twice
  /// is told twice, and each returned function ends only its own registration.
  /// Calling one again does nothing.
  ///
  /// A handler registered while a warning is being delivered is first told of
  /// the next one. One registered after [dispose] is not kept, and the function
  /// returned for it does nothing.
  void Function() register(MemoryPressureHandler handler) {
    if (_disposed) return () {};
    final registration = _Registration(handler);
    _registrations.add(registration);
    return () => _registrations.remove(registration);
  }

  /// Tells every handler, at [level], in the order they registered, and returns
  /// once each has run.
  ///
  /// The platform's warnings come through here: on Android each trim of
  /// [trimChannel] at its mapped level, and elsewhere [didHaveMemoryPressure]
  /// at the foreground's. A test calls it to drive the handlers without the
  /// binding; it counts as no warning of the platform's, so [warnings] does not
  /// change.
  ///
  /// A handler that throws is logged, and the ones after it are still told. One
  /// that an earlier handler unregistered meanwhile is not told.
  ///
  /// Each call logs one debug line with [level] and [source], where the warning
  /// came from, since a device shows the level only there.
  ///
  /// A handler may ask for a frame or rebuild widgets, so never call this from
  /// inside a build.
  void emit(MemoryPressureLevel level, {String source = 'a call of emit'}) {
    talker.debug('Memory pressure: ${level.name}, from $source');
    // The ones that are registered now, taken before anyone is told: whoever
    // registers in the meantime waits for the next warning.
    for (final registration in List<_Registration>.of(_registrations)) {
      // Not one that an earlier handler removed.
      if (!_registrations.contains(registration)) continue;
      try {
        registration.handler(level);
      } catch (error, stack) {
        talker.error(
          'A memory-pressure handler failed at level ${level.name}',
          error,
          stack,
        );
      }
    }
  }

  /// Stops listening to the platform and drops every handler, and every one
  /// registered after it. Doing it again does nothing.
  void dispose() {
    if (_byTrimLevel && !_disposed) trimChannel.setMethodCallHandler(null);
    _disposed = true;
    WidgetsBinding.instance.removeObserver(this);
    _registrations.clear();
  }

  /// The embedding's bare warning. On Android it only counts, since the trim
  /// that follows it carries the level; elsewhere it is told at the
  /// foreground's level.
  @override
  void didHaveMemoryPressure() {
    _warnings++;
    if (_byTrimLevel) return;
    emit(
      _foreground.value
          ? MemoryPressureLevel.critical
          : MemoryPressureLevel.background,
      source: "the platform's warning",
    );
  }

  /// A trim from MainActivity: told at its mapped level, or to nobody.
  Future<void> _onTrim(MethodCall call) async {
    if (call.method != 'trim') throw MissingPluginException();
    final trimLevel = call.arguments as int;
    final level = levelOfTrim(trimLevel);
    if (level != null) emit(level, source: 'Android trim $trimLevel');
  }
}

/// One call of [MemoryPressureBus.register]: an object of its own, so that two
/// calls with the same handler stay two registrations.
final class _Registration {
  _Registration(this.handler);

  final MemoryPressureHandler handler;
}

/// The app's one [MemoryPressureBus], for the life of the app.
///
/// It reads the foreground from [appLifecycleControllerProvider]'s controller,
/// and on Android the trims of `skystream/memory_trim`. The container disposes
/// it, which ends its listening. Reading it needs a binding.
///
/// **A rebuilt controller replaces it, handlers and all.** The controller is
/// watched: when it is built again, a new bus is built over the new one, and
/// the old bus is disposed with every handler registered on it. Nothing moves
/// them across and nothing says so, so whoever registered has to register
/// again. The controller is kept alive and nothing invalidates it, so this does
/// not happen in the app today.
@Riverpod(keepAlive: true)
MemoryPressureBus memoryPressureBus(Ref ref) {
  final bus = MemoryPressureBus(
    foreground: ref.watch(appLifecycleControllerProvider).foreground,
  );
  ref.onDispose(bus.dispose);
  return bus;
}
