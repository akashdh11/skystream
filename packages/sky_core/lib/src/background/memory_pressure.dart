/// How much a memory warning asks of a handler, as the app's memory-pressure bus
/// tells it to whatever registered.
///
/// On Android it is the system's own trim level, which MainActivity hands the
/// bus: the level says how hard the system is pressed, and how near the process
/// is to being killed. iOS gives its warning no level, so there the bus goes by
/// whether the app is in front when the warning comes. macOS, Windows and Linux
/// never warn.
///
/// The framework has cleared its image cache and `rootBundle`'s cache before
/// a handler hears of a warning that the platform sent bare (every iOS warning,
/// and every Android trim from level 10 once the first frame is on screen).
enum MemoryPressureLevel {
  /// The app is out of sight, and the system has time.
  ///
  /// On Android, the UI was hidden (`TRIM_MEMORY_UI_HIDDEN`, every trip to the
  /// background) or the process went on the list of cached ones
  /// (`TRIM_MEMORY_BACKGROUND`). On iOS, a warning while the app is hidden, which
  /// iOS sends on every trip to the background.
  ///
  /// It is no sign that the process is about to go. A handler lets go of what
  /// is cheap to get back, and may keep what a quick return to the app needs: a
  /// plugin's state survives a short app switch (spec §5.11).
  background,

  /// The system needs memory now.
  ///
  /// On Android, it runs low or critically low while the app runs
  /// (`TRIM_MEMORY_RUNNING_LOW` or `_CRITICAL`), or the process is in the middle
  /// of the cached list or next to be killed (`TRIM_MEMORY_MODERATE` or
  /// `_COMPLETE`). On iOS, a warning while the app is in front.
  ///
  /// A handler lets go of everything that can be rebuilt.
  critical,
}

/// What the app's memory-pressure bus calls, with the level, for each warning.
///
/// It runs inside the platform's report, so it returns quickly: slow work is
/// started and not waited for. What it throws before it returns is logged, and
/// the handlers after it are still told. An `async` handler catches its own
/// errors after its first `await`: nothing else sees them.
typedef MemoryPressureHandler = void Function(MemoryPressureLevel level);
