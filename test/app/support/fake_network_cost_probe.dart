import 'dart:async';

import 'package:skystream/app/background/idle_scheduler.dart'
    show NetworkCostProbe;

/// A [NetworkCostProbe] that a test drives by hand.
///
/// Every test that runs the app's start-up overrides `networkCostProbeProvider`
/// with one of these, as start-up listens to [changes] for the whole session:
/// the real probe's EventChannel reports a missing plugin to
/// `FlutterError.reportError` once real event-loop turns run, and that fails
/// the test.
class FakeNetworkCostProbe implements NetworkCostProbe {
  /// What [isMetered] answers. Starts unmetered.
  bool metered = false;

  /// How many times something started listening to [changes].
  int listens = 0;

  late final StreamController<void> _changes = StreamController<void>.broadcast(
    sync: true,
    onListen: () => listens++,
  );

  @override
  Future<bool> isMetered() async => metered;

  /// A synchronous broadcast stream: each listener is told of an event before
  /// [change] returns, and any number can listen, together or one after the
  /// other.
  @override
  Stream<void> get changes => _changes.stream;

  /// Whether anything listens to [changes] now.
  bool get listening => _changes.hasListener;

  /// Emits one event on [changes].
  void change() => _changes.add(null);
}
