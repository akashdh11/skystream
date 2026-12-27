import 'dart:developer' show Timeline;

import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:skystream/core/logger/app_logger.dart' show talker;

part 'startup_timeline.g.dart';

/// What every mark's name starts with. [StartupMarks] spells each name out in
/// full, so that a name can be searched for; [StartupTimeline.summary] drops
/// this part.
const String _namespace = 'skystream.startup.';

/// The start-up steps that [StartupTimeline] marks, listed in [all] in the
/// order a launch usually marks them in, and [homeCached], which a launch
/// makes only when Home has saved rows to show.
///
/// Each name is namespaced, so that the marks stand apart from the engine's own
/// events in a `--trace-startup` timeline. A launch makes only the marks it
/// reaches: one that runs no import never marks [migration]. One that does
/// marks it before [database], and [firstIdle] may come before either, so
/// [StartupTimeline.order] has the order a launch took.
abstract final class StartupMarks {
  /// `bootstrap()` begins. The timeline starts counting here, so this reads
  /// about 0 ms.
  static const String bootstrap = 'skystream.startup.bootstrap';

  /// `WidgetsFlutterBinding.ensureInitialized()` has returned.
  static const String binding = 'skystream.startup.binding';

  /// Error capture and the log file are installed.
  static const String errorCapture = 'skystream.startup.errorCapture';

  /// The device facts are read, or, past their bound, the saved facts or the
  /// stand-in take their place (Ruling P1).
  ///
  /// Marked together with [preferences] after their parallel reads, so the two
  /// read the same time. Neither is that read's own cost.
  static const String deviceFacts = 'skystream.startup.deviceFacts';

  /// The preferences are open. Marked together with [deviceFacts], so the two
  /// read the same time.
  static const String preferences = 'skystream.startup.preferences';

  /// The app is handed to `runApp`.
  static const String runApp = 'skystream.startup.runApp';

  /// The first frame is rasterized: the shell is on screen.
  static const String firstFrame = 'skystream.startup.firstFrame';

  /// The v2 import has finished.
  static const String migration = 'skystream.startup.migration';

  /// The data layer is ready.
  static const String database = 'skystream.startup.database';

  /// Start-up is complete: the first idle moment, or 20 s in the foreground if
  /// that comes first.
  static const String firstIdle = 'skystream.startup.firstIdle';

  /// Home's saved rows are on screen: the raster end of the frame that first
  /// built a provider rail of Home's snapshot, which Home marks once a launch
  /// (plan 3E, Ruling 3E-22), at the time that frame's timing names
  /// ([StartupTimeline.markAt]). Not among [all]: a launch with no snapshot,
  /// or whose first rails land live, never makes it.
  static const String homeCached = 'skystream.startup.homeCached';

  /// Every mark, in the order a launch usually marks them in.
  static const List<String> all = [
    bootstrap,
    binding,
    errorCapture,
    deviceFacts,
    preferences,
    runApp,
    firstFrame,
    migration,
    database,
    firstIdle,
  ];
}

/// When each start-up step happened, counted from the moment the timeline was
/// made.
///
/// `bootstrap()` makes one first thing and hands it on through
/// [startupTimelineProvider]. The steps call [mark] with a [StartupMarks]
/// name. Plan 1J's performance harness reads the times to measure cold start
/// against the budgets, and at first idle the app logs [summary], so that field
/// logs carry start-up times.
///
/// The times come from Dart's monotonic [Stopwatch] (1G Ruling 31), so a wall
/// clock that steps during start-up moves no mark: a TV stick that boots with
/// the wrong time corrects it by NTP within seconds of joining the network.
/// `package:clock`'s `clock.stopwatch()` would not do outside a test, since it
/// measures differences of `clock.now()`, which is the wall clock.
class StartupTimeline {
  /// Starts counting now.
  ///
  /// [newStopwatch] makes the stopwatch that counts, and the timeline starts it
  /// here, not at the first mark. The default is Dart's monotonic [Stopwatch].
  /// A test passes `clock.stopwatch`, taken inside its `fakeAsync` callback (a
  /// tear-off taken outside binds the real clock), so that fake time moves the
  /// timeline.
  ///
  /// [instant] puts each first mark on the VM timeline (1G Ruling 32). The
  /// default is [Timeline.instantSync], which returns at its first check while
  /// the timeline stream is off, as in every release build, so a mark costs one
  /// indirect call there. A test passes a recorder, to read each event's name
  /// and arguments.
  StartupTimeline({
    Stopwatch Function() newStopwatch = Stopwatch.new,
    void Function(String name, {Map<String, Object?>? arguments}) instant =
        Timeline.instantSync,
  }) : _stopwatch = newStopwatch()..start(),
       _instant = instant;

  /// Counts from the moment the timeline is made. It is started in the
  /// initializer list, so that the first mark reads the time since the
  /// timeline was made, not zero.
  final Stopwatch _stopwatch;

  /// Where each first mark's event goes.
  final void Function(String name, {Map<String, Object?>? arguments}) _instant;

  /// Each mark's first time, in the order the marks were first made: a map
  /// keeps the order its keys went in.
  final Map<String, Duration> _marks = <String, Duration>{};

  /// How long the process had run when the timeline was made: the age
  /// Android gives for the process, from its record of the process's start,
  /// less the timeline's [elapsed] time read as that answer arrived (plan 3E,
  /// Ruling 3E-22, M22). Null until then, and on every platform but Android,
  /// where nothing gives it. Bootstrap sets it, once.
  ///
  /// A mark's time since the process started is this plus the mark's own, as
  /// [reportHomeCached] logs Home's.
  Duration? sinceProcessStart;

  /// Whether [reportHomeCached] has logged this timeline's line.
  bool _homeCachedLogged = false;

  /// The time since the timeline was made, now.
  Duration get elapsed => _stopwatch.elapsed;

  /// Records that the step [name] has happened, at the time since the timeline
  /// was made.
  ///
  /// A name keeps its first time: marking it again changes nothing, and adds
  /// no second event to the trace. Each first mark is also an instant event on
  /// the VM timeline, with its microseconds since bootstrap as the argument
  /// `sinceBootstrapUs`, so that the marks show in `--trace-startup` timelines
  /// next to the engine's own.
  void mark(String name) => markAt(name, _stopwatch.elapsed);

  /// Records that the step [name] happened at [since], the time since the
  /// timeline was made, as [mark] records one now: a step whose time is known
  /// only later, as a frame's raster end is once the engine reports the
  /// frame's timing (Ruling 3E-22).
  ///
  /// A name keeps its first time, as [mark]'s does: a name marked already
  /// changes nothing, and adds no event. A first mark goes on the VM timeline
  /// as [mark]'s does, `sinceBootstrapUs` its time given. [order] lists it
  /// where it was first marked, which may come after a mark of a later time.
  void markAt(String name, Duration since) {
    if (_marks.containsKey(name)) return;
    _marks[name] = since;
    _instant(name, arguments: {'sinceBootstrapUs': '${since.inMicroseconds}'});
  }

  /// The time since the timeline was made at which [name] was first marked, or
  /// null when it has not been marked.
  ///
  /// [name] is the full name that [mark] was given, such as
  /// [StartupMarks.firstFrame].
  Duration? operator [](String name) => _marks[name];

  /// The names that have been marked, in the order they were first marked.
  List<String> get order => List<String>.unmodifiable(_marks.keys);

  /// One line with every mark, in order, each by its short name and its time in
  /// whole milliseconds, such as
  /// `bootstrap 0 ms · binding 12 ms · errorCapture 15 ms · …`. A part of a
  /// millisecond is dropped, as [Duration.inMilliseconds] does.
  ///
  /// Empty while nothing is marked. A name outside the `skystream.startup.`
  /// namespace is listed as it is.
  String summary() => [
    for (final MapEntry(:key, :value) in _marks.entries)
      '${_shortName(key)} ${value.inMilliseconds} ms',
  ].join(' · ');

  static String _shortName(String name) =>
      name.startsWith(_namespace) ? name.substring(_namespace.length) : name;
}

/// Logs `Home cached: +<n> ms`, through [talker], once a timeline: `n` the
/// whole milliseconds from the process's start to Home's saved rows on screen,
/// [StartupTimeline.sinceProcessStart] plus [StartupMarks.homeCached]'s time
/// (plan 3E, Ruling 3E-22), which `tool/perf/home_cached.sh` reads from the
/// device's log for `startup.home_cached_ms`.
///
/// It logs as soon as both are known, whichever comes last (M22): Home calls
/// it after its mark, and bootstrap after the process's age arrives. While
/// either isn't known, and once the line is logged, it does nothing.
void reportHomeCached(StartupTimeline timeline) {
  if (timeline._homeCachedLogged) return;
  final sinceProcessStart = timeline.sinceProcessStart;
  final cached = timeline[StartupMarks.homeCached];
  if (sinceProcessStart == null || cached == null) return;
  timeline._homeCachedLogged = true;
  talker.info(
    'Home cached: +${(sinceProcessStart + cached).inMilliseconds} ms',
  );
}

/// The launch's timeline, which start-up marks its steps on and plan 1J reads.
///
/// Bootstrap makes the timeline when it begins and overrides this provider with
/// it. Until then the provider throws an [UnimplementedError], which a reader
/// gets wrapped in Riverpod's `ProviderException`.
@Riverpod(keepAlive: true)
StartupTimeline startupTimeline(Ref ref) => throw UnimplementedError(
  'startupTimelineProvider is overridden at start-up',
);
