/// Whether a play built v2's JS worker (plan 2I, Task 2I-1; Ruling 2I-12),
/// for the memory tour's `play-template` line.
///
/// Until Task 2I-9 it read `ProviderContainer.exists` on two of v2's
/// providers in the app's container: the keep-alive `extensionManagerProvider`,
/// whose build spawned v2's JS worker isolate, and the auto-dispose
/// `jsEngineProvider` that held it. Task 2I-9 deleted v2's engine, so no play
/// can build that worker, and the line says `gone`.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderContainer;

/// Whether a play built v2's JS worker (Ruling 2I-12): 'gone', since Task 2I-9
/// deleted v2's engine. Before it, 'none', 'held' or 'dropped'.
String v2EngineState(ProviderContainer container) => 'gone';
