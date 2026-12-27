import 'package:sky_core/sky_core.dart';

/// One extension system's runtime: the JS pool, the CloudStream bridge and so
/// on. The app registers every runtime with a [RuntimeHub], which tells it
/// about memory pressure and about the app leaving and returning to the
/// foreground.
///
/// [onMemoryPressure], [pause] and [resume] run inside the platform's reports,
/// so they return quickly: slow work is started and not waited for.
abstract interface class ExtensionRuntime {
  /// A short name for this runtime, used in log lines when it fails.
  String get name;

  /// The system warns of low memory. The runtime lets go of what it can,
  /// as hard as [level] asks.
  void onMemoryPressure(MemoryPressureLevel level);

  /// The app left the foreground: the runtime goes quiet.
  void pause();

  /// The app is back in the foreground: the runtime takes up its work again.
  void resume();

  /// Shuts the runtime down and frees everything it holds.
  Future<void> close();
}
