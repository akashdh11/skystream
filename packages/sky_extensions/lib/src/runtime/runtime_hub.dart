import 'package:sky_core/sky_core.dart';

import '../logging/extension_log.dart';
import 'extension_runtime.dart';

/// Holds every [ExtensionRuntime] and passes the app's signals on to each.
///
/// The app registers one hub with its lifecycle controller, as a [Pausable],
/// and with its memory-pressure bus, through [onMemoryPressure]. Each signal
/// reaches the runtimes one after another, in the order they were added. A
/// runtime that throws is logged as a warning naming it, and the others still
/// hear.
final class RuntimeHub implements Pausable {
  /// Makes an empty hub. Failures go to [log] when it is given.
  RuntimeHub({this._log});

  final ExtensionLog? _log;
  final List<ExtensionRuntime> _runtimes = [];
  var _paused = false;

  /// The runtimes now held, in the order they were added. A copy, and
  /// unmodifiable: a change to it throws.
  List<ExtensionRuntime> get runtimes => List.unmodifiable(_runtimes);

  /// Adds [runtime]. Does nothing if it is already here. If the hub is
  /// paused, the runtime is paused at once.
  void add(ExtensionRuntime runtime) {
    if (_runtimes.contains(runtime)) return;
    _runtimes.add(runtime);
    if (_paused) _guard(runtime, 'pause', runtime.pause);
  }

  /// Removes [runtime] without closing it. Does nothing if it is not here.
  void remove(ExtensionRuntime runtime) {
    _runtimes.remove(runtime);
  }

  /// Tells every runtime about memory pressure at [level].
  void onMemoryPressure(MemoryPressureLevel level) {
    for (final runtime in List.of(_runtimes)) {
      _guard(runtime, 'memory pressure', () => runtime.onMemoryPressure(level));
    }
  }

  /// The app left the foreground: pauses every runtime, and any added later.
  @override
  void pause() {
    _paused = true;
    for (final runtime in List.of(_runtimes)) {
      _guard(runtime, 'pause', runtime.pause);
    }
  }

  /// The app is back: resumes every runtime.
  @override
  void resume() {
    _paused = false;
    for (final runtime in List.of(_runtimes)) {
      _guard(runtime, 'resume', runtime.resume);
    }
  }

  /// Closes every runtime in turn, logging each failure, and empties the hub.
  ///
  /// The hub stays usable: a runtime added after [close] is held and told as
  /// before, and the paused state is kept, so one added while the hub is
  /// paused is paused at once.
  ///
  /// The runtimes are closed one after another, so a runtime whose `close()`
  /// never completes holds up the ones after it.
  Future<void> close() async {
    final all = List.of(_runtimes);
    _runtimes.clear();
    for (final runtime in all) {
      try {
        await runtime.close();
      } catch (error, stack) {
        _logFailure(runtime, 'close', error, stack);
      }
    }
  }

  void _guard(ExtensionRuntime runtime, String what, void Function() call) {
    try {
      call();
    } catch (error, stack) {
      _logFailure(runtime, what, error, stack);
    }
  }

  void _logFailure(
    ExtensionRuntime runtime,
    String what,
    Object error,
    StackTrace stack,
  ) {
    final frame = stack
        .toString()
        .split('\n')
        .firstWhere((l) => l.trim().isNotEmpty, orElse: () => '');
    try {
      final text = redactSecrets(redactAddresses('$error'));
      _log?.call(
        'Runtime "${runtime.name}" failed on $what: $text'
        '${frame.isEmpty ? '' : ' ($frame)'}',
        warning: true,
      );
    } catch (_) {
      // A logger that throws must not stop the signal reaching the rest.
    }
  }
}
