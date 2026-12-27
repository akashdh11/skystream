/// What follows the CloudStream engine besides the runtime (plan 2F-7,
/// Ruling 2F-50): the web port's link today, and the extension screens (2F-9)
/// and pages (2F-11) next. Not exported: the runtime builds its listeners.
library;

import 'package:cs3_engine/cs3_engine.dart' show Cs3Client;

/// Something that follows the CloudStream engine's life. `CloudStreamRuntime`
/// keeps the engine's lifecycle (its start, its death, its restart) and tells
/// each of its listeners, in order:
/// - [engineStarted] as an engine starts, before any call goes to it;
/// - [onEvent] for each event of the engine running now (an earlier engine's
///   are not heard);
/// - [engineStopped] once that engine has stopped by itself: it died, or a
///   desktop's `java` exited;
/// - [close] as the runtime closes, which shuts the engine running then. That
///   engine gets no [engineStopped]: [close] stands in for it, so a listener
///   lets go of everything in [close], that engine's share included.
///
/// A listener should not throw: the runtime logs a throw by its type and goes
/// on to the next listener.
abstract interface class CloudStreamEngineListener {
  /// A new engine, [client]: what it must be told before any call. The start
  /// waits for this, so each send must be bounded.
  Future<void> engineStarted(Cs3Client client);

  /// One event of the engine running now, [client]. Every event comes here,
  /// the runtime's own included: a listener takes its own.
  void onEvent(Cs3Client client, Map<String, dynamic> event);

  /// [client] has stopped by itself, and what was its went with it. An engine
  /// the runtime closes gets no call here: see [close].
  void engineStopped(Cs3Client client);

  /// The runtime is closing, and shuts the engine running now, which gets no
  /// [engineStopped]: let go of everything, that engine's share included.
  /// Nothing more is heard or sent.
  Future<void> close();
}
