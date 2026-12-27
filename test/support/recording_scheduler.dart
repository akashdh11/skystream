// Plan 2I (its final fix wave; Ruling 2I-32): a scheduler of the app's own
// kind that notes the calls it runs, for the tests that check what their calls
// were asked at. sources_calls_test.dart, title_service_test.dart,
// debrid_service_test.dart and the player's addon_registry_test.dart each had
// a copy of their own; each now reads what it records from this one.
import 'package:sky_core/sky_core.dart' show DeviceFacts;
import 'package:sky_extensions/sky_extensions.dart'
    show
        CallPriority,
        CallResult,
        ExtensionCall,
        ExtensionLane,
        ExtensionScheduler,
        LaneLimits,
        LaneScheduler,
        SchedulerStats;

/// A [LaneScheduler], the app's own kind, that notes every call [run] is
/// given, in order: each call as it was given ([runs]), and its lane and its
/// priority ([calls], [on]). With [noteAsRunEnds], it also notes what that
/// gives as each call's own run ends, before the call's result reaches its
/// caller ([notedAsRunsEnded]).
///
/// The calls of [runAll] run as they are, and are not noted.
final class RecordingScheduler implements ExtensionScheduler {
  /// Over a [LaneScheduler] with [limits].
  RecordingScheduler(LaneLimits limits, {this.noteAsRunEnds})
    : _inner = LaneScheduler(limits: limits);

  /// Over a [LaneScheduler] sized for [facts], as the app sizes its own.
  RecordingScheduler.sizedFor(DeviceFacts facts)
    : this(LaneLimits.forDevice(facts.limits, facts.ramClass));

  final LaneScheduler _inner;

  /// What is noted as each call's run ends, or null for nothing.
  final Object? Function()? noteAsRunEnds;

  /// Every call run, as it was given, in order.
  final runs = <ExtensionCall<Object?>>[];

  /// What [noteAsRunEnds] gave as each call's run ended, in order: empty
  /// without it.
  final notedAsRunsEnded = <Object?>[];

  /// Every call run, as its lane and its priority, in order.
  List<(ExtensionLane, CallPriority)> get calls => [
    for (final call in runs) (call.lane, call.priority),
  ];

  /// The priorities of the calls run on [lane], in order.
  List<CallPriority> on(ExtensionLane lane) => [
    for (final call in runs)
      if (call.lane == lane) call.priority,
  ];

  @override
  Future<T> run<T>(ExtensionCall<T> call) {
    runs.add(call);
    final note = noteAsRunEnds;
    if (note == null) return _inner.run(call);
    return _inner.run(
      ExtensionCall<T>(
        extension: call.extension,
        lane: call.lane,
        priority: call.priority,
        timeout: call.timeout,
        scope: call.scope,
        exclusiveKey: call.exclusiveKey,
        run: (context) async {
          try {
            return await call.run(context);
          } finally {
            notedAsRunsEnded.add(note());
          }
        },
      ),
    );
  }

  @override
  Stream<CallResult<T>> runAll<T>(Iterable<ExtensionCall<T>> calls) =>
      _inner.runAll(calls);

  @override
  void resize(LaneLimits limits) => _inner.resize(limits);

  @override
  SchedulerStats get stats => _inner.stats;

  @override
  void pause() => _inner.pause();

  @override
  void resume() => _inner.resume();

  /// Closes the scheduler under it.
  Future<void> close() => _inner.close();
}
