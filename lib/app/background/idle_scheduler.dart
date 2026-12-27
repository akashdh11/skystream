import 'dart:async';

import 'package:clock/clock.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart' show ValueListenable, setEquals;
import 'package:sky_core/sky_core.dart'
    show IdleContext, IdleScheduler, IdleTask;
import 'package:skystream/core/logger/app_logger.dart' show talker;

/// Whether the connection costs money by the byte, and when it may have
/// changed.
///
/// - **[isMetered]** reaches the features as `networkIsMeteredProvider`: the
///   player asks it before it gets the next episode ready, and an extensions
///   page before it checks for updates by itself.
/// - **[changes]** is what start-up listens to for the whole session: at each
///   one it forgets the dead artwork hosts, and DNS over HTTPS starts over.
abstract interface class NetworkCostProbe {
  /// Whether the connection is metered. It does not throw: a connection that
  /// cannot be read reads as unmetered. It asks the platform, which may never
  /// answer, so whoever asks sets a limit to the wait.
  Future<bool> isMetered();

  /// An event whenever the connection may have changed.
  ///
  /// It has to be a broadcast stream, so that any number can listen, together
  /// or one after the other. A probe may watch the platform only while
  /// something listens.
  Stream<void> get changes;
}

/// The network cost as connectivity_plus reports it.
///
/// The connection is metered when the check holds mobile data and neither
/// Wi-Fi nor Ethernet. A device on mobile data and Wi-Fi at once reads as
/// unmetered, and so does one whose only link is a VPN, or that has none. A
/// check that fails, synchronously or not, reads as unmetered too: where the
/// plugin is missing the first call throws, and such a device would otherwise
/// count as being on mobile data for good.
///
/// **The two platform calls** are the constructor's `check` and `results`, and
/// default to `Connectivity().checkConnectivity()` and
/// `Connectivity().onConnectivityChanged`. Each is made only on use, so
/// building the probe touches nothing, and a test that passes its own never
/// reaches the platform.
///
/// **Lazy.** [changes] is a broadcast stream that follows `results`. It
/// subscribes only while something listens: its `onListen` opens the source
/// and starts the subscription, its `onCancel` ends it, and the next listener
/// opens the source again. An error event is dropped, as it says nothing about
/// the connection, and a source that cannot be opened leaves a quiet stream.
///
/// **Only a real change.** connectivity_plus sends the connection types it
/// sees the moment it is listened to, on every platform (Android's
/// `ConnectivityBroadcastReceiver.onListen`, Darwin's `onListen`, Windows'
/// `OnListenInternal`, Linux's `_startListenConnectivity`), and Android sends
/// them again after each change, from `onAvailable` and `onCapabilitiesChanged`.
/// So the first event after each listen is taken as the state as it stands and
/// passed on as nothing, and after it an event is a change only when its set of
/// types differs from the last one's. Whoever starts to listen therefore hears
/// no change that did not happen: start-up, which forgets the dead artwork
/// hosts at each change, does not forget them just because it began to listen
/// (the W1 re-review's N1). A change made while nobody listened is no change to
/// the next listener either: it opens on the state as it then stands.
///
/// **What it cannot keep from the app.** On a host without the plugin, the
/// EventChannel's activation failure goes to `FlutterError.reportError`, never
/// to the stream. On Linux without NetworkManager, the plugin's async
/// `onListen` rethrows into the zone. This class can do nothing about either.
/// So the probe subscribes lazily, start-up listens to [changes] in a guarded
/// zone, where what Linux rethrows ends, and the app's tests override
/// `networkCostProbeProvider` with a fake.
final class ConnectivityCostProbe implements NetworkCostProbe {
  /// A probe over [check] and [results], which stand in for connectivity_plus's
  /// `checkConnectivity` and `onConnectivityChanged`.
  ConnectivityCostProbe({
    Future<List<ConnectivityResult>> Function()? check,
    Stream<List<ConnectivityResult>> Function()? results,
  }) : _check = check ?? _platformCheck,
       _results = results ?? _platformResults;

  static Future<List<ConnectivityResult>> _platformCheck() =>
      Connectivity().checkConnectivity();

  static Stream<List<ConnectivityResult>> _platformResults() =>
      Connectivity().onConnectivityChanged;

  final Future<List<ConnectivityResult>> Function() _check;
  final Stream<List<ConnectivityResult>> Function() _results;

  late final StreamController<void> _changes = StreamController<void>.broadcast(
    onListen: _watch,
    onCancel: _unwatch,
  );

  StreamSubscription<List<ConnectivityResult>>? _subscription;

  /// The types of the source's last event since the listen began, or null
  /// before its first.
  Set<ConnectivityResult>? _types;

  @override
  Future<bool> isMetered() async {
    try {
      final results = await _check();
      return results.contains(ConnectivityResult.mobile) &&
          !results.contains(ConnectivityResult.wifi) &&
          !results.contains(ConnectivityResult.ethernet);
    } on Object {
      return false;
    }
  }

  @override
  Stream<void> get changes => _changes.stream;

  void _watch() {
    _types = null; // the next event is the state as it stands
    try {
      _subscription = _results().listen(
        _told,
        // An error event says nothing about the connection: the next change
        // event carries the state.
        onError: (Object _, StackTrace _) {},
      );
    } on Object {
      // A source that cannot be opened leaves a quiet stream: the connection
      // cannot be watched.
    }
  }

  /// One event of the source: a change when its types differ from the last
  /// event's, and nothing when they do not, or when it is the first since the
  /// listen began.
  void _told(List<ConnectivityResult> results) {
    final last = _types;
    final types = _types = results.toSet();
    if (last == null || setEquals(last, types)) return;
    _changes.add(null);
  }

  Future<void>? _unwatch() {
    final subscription = _subscription;
    _subscription = null;
    return subscription?.cancel();
  }
}

/// The app's idle scheduler: it runs deferred work, one task at a time, once
/// the app has been still.
///
/// **Idle** means no input (pointer, key or scroll, reported through
/// [reportActivity]) for [quietPeriod]; the app resumed or inactive (`foreground`
/// true: an unfocused desktop window still counts); and the player not on top
/// (`playerOnTop` false). Input, the background or the player ends it, and
/// coming back (the foreground again, the player closed) starts the count again.
///
/// **The queue.** [schedule] replaces a pending task with the same id; if that
/// id is running, the new task queues behind it. Pending tasks start by
/// priority, then in the order they were scheduled, and never inside the call
/// that scheduled them, so tasks scheduled one after the other are all in the
/// queue before the first is chosen. A task is passed over while its
/// [IdleTask.notBefore] is in the future.
///
/// **A run.** A run that throws is logged, and the next task starts. A run
/// sees [IdleContext.shouldYield] turn true when idle ends, and lets the app
/// have its way with [IdleContext.yieldNow]. A run that has neither ended nor
/// returned from `yieldNow` within its [IdleTask.runLimit] is given up: its
/// context reads cancelled, a warning names it, and the next task starts. What
/// the given-up run does after that changes nothing in the queue.
///
/// **Timers.** The scheduler keeps no timer that nothing needs, so an app with
/// nothing to wait for, once the first idle moment has passed, has none at all:
///
/// - one quiet timer, re-armed for the time that is left rather than restarted
///   by each input, while a task is pending, a run is going or the first idle
///   moment is still to come;
/// - one timer for the earliest [IdleTask.notBefore] among the pending tasks
///   that are still early;
/// - one timer for the limit of the run that is going, stopped while it waits
///   in `yieldNow`.
class AppIdleScheduler implements IdleScheduler {
  /// A scheduler over the app's [foreground] and [playerOnTop] signals. The
  /// count to the first idle moment starts here.
  AppIdleScheduler({
    required ValueListenable<bool> foreground,
    required ValueListenable<bool> playerOnTop,
    this.quietPeriod = kQuietPeriod,
  }) : _foreground = foreground,
       _playerOnTop = playerOnTop {
    _foreground.addListener(_signalsChanged);
    _playerOnTop.addListener(_signalsChanged);
    _armQuietTimer(); // the first idle moment
  }

  /// How long the app has to be quiet to count as idle: 2 seconds.
  static const Duration kQuietPeriod = Duration(seconds: 2);

  /// How long the app has to be quiet to count as idle.
  final Duration quietPeriod;

  final ValueListenable<bool> _foreground;
  final ValueListenable<bool> _playerOnTop;

  final List<_Queued> _pending = [];

  /// How many tasks have been scheduled: the turn of the next one.
  int _scheduled = 0;

  /// The run that is going, or that waits in `yieldNow`, or null.
  _Run? _run;

  /// The last input, or the last time the app came back or the count began.
  DateTime _lastActivity = clock.now();

  /// Whether the quiet period has run out since the last input, as the quiet
  /// timer saw it. [isIdle] reads the clock itself, so it holds when no timer
  /// watches, except after the clock was set back: then it reads not idle until
  /// the count starts again ([_noticeClockSetBack]).
  bool _idle = false;

  bool _disposed = false;

  final Completer<void> _firstIdle = Completer<void>();

  Timer? _quiet;

  Timer? _notBeforeTimer;

  /// The time [_notBeforeTimer] is set for, or null when it is not set.
  DateTime? _notBeforeAt;

  /// Whether a look at the queue has been asked for and is still to come.
  bool _lookAsked = false;

  /// Whether the app is idle now: it has had no input for [quietPeriod], it is
  /// in the foreground and the player is not on top.
  ///
  /// Read from the clock, so it holds even while nothing waits for an idle
  /// moment and no timer is watching, and reading it changes nothing. A clock
  /// that was set back reads as not idle until the count has started again,
  /// which happens when the scheduler next waits for an idle moment (see
  /// [_noticeClockSetBack]).
  bool get isIdle => _canBeIdle && _quietFor() >= quietPeriod;

  /// Completes at the first idle moment of the session, even when nothing is
  /// scheduled, and only once.
  ///
  /// It never completes on a scheduler that is disposed before that moment.
  Future<void> get firstIdle => _firstIdle.future;

  /// Notes that the user did something (a pointer event, a key, a scroll): the
  /// app is not idle, and the quiet count starts again.
  ///
  /// It is cheap enough to call for every pointer event: it notes the time, and
  /// makes no timer. The quiet timer that is armed already looks at the time
  /// when it fires, and sets itself again for the time that is left.
  void reportActivity() {
    if (_disposed) return;
    _lastActivity = clock.now();
    if (!_idle) return;
    _idle = false;
    _armQuietTimer();
  }

  @override
  void schedule(IdleTask task) {
    if (_disposed) return;
    _pending
      ..removeWhere((queued) => queued.task.id == task.id)
      ..add(_Queued(task, _scheduled++));
    _syncNotBeforeTimer();
    _look();
  }

  @override
  void cancel(String id) {
    if (_disposed) return;
    _pending.removeWhere((queued) => queued.task.id == id);
    final run = _run;
    if (run != null && run.task.id == id) run.cancel();
    _syncNotBeforeTimer();
    _look();
  }

  /// Stops the scheduler: nothing starts any more, the timers end, the app's
  /// signals are let go of, and the run that is going reads cancelled.
  /// [firstIdle] stays pending if its moment has not come.
  ///
  /// A call to [schedule] or [reportActivity] after this does nothing.
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _foreground.removeListener(_signalsChanged);
    _playerOnTop.removeListener(_signalsChanged);
    _quiet?.cancel();
    _quiet = null;
    _pending.clear();
    _syncNotBeforeTimer();
    final run = _run;
    _run = null;
    run?.cancel();
    run?.stopLimit();
  }

  bool get _canBeIdle => _foreground.value && !_playerOnTop.value;

  /// Whether anything needs to know when the app next becomes idle: a task is
  /// pending, a run is going (it may wait in `yieldNow`, or read `shouldYield`),
  /// or the first idle moment is still to come.
  bool get _hasReasonToWatch =>
      _pending.isNotEmpty || _run != null || !_firstIdle.isCompleted;

  /// How long the app has had no input: negative when the clock reads earlier
  /// than the last input, because it was set back ([_noticeClockSetBack]).
  Duration _quietFor() => clock.now().difference(_lastActivity);

  /// A clock that is set back counts as input: the idle moment is over, and the
  /// count goes on from the time the clock now shows.
  ///
  /// Without it a clock set back past the last input would leave that input in
  /// the future, and the count would hold every task until the clock caught up;
  /// and the idle flag, which nothing refreshes while nobody waits, would stay
  /// true while the clock says the app is busy, so that a run in `yieldNow`
  /// would wait with no timer to wake it. [isIdle] changes nothing, so a set
  /// back is taken in here, where every wait for an idle moment begins.
  void _noticeClockSetBack() {
    final now = clock.now();
    if (now.isBefore(_lastActivity)) _lastActivity = now;
    if (_idle && _quietFor() < quietPeriod) _idle = false;
  }

  /// The foreground or the player changed. Either way the idle moment is over,
  /// and when the app can be idle again the count starts from now.
  void _signalsChanged() {
    _lastActivity = clock.now();
    _idle = false;
    _armQuietTimer();
  }

  /// One quiet timer at a time, re-armed for the time that is left; none at all
  /// when nothing waits.
  void _armQuietTimer() {
    _noticeClockSetBack();
    if (_quiet != null ||
        _idle ||
        _disposed ||
        !_canBeIdle ||
        !_hasReasonToWatch) {
      return; // pending, yielded, running or first idle
    }
    final left = quietPeriod - _quietFor();
    _quiet = Timer(left.isNegative ? Duration.zero : left, () {
      _quiet = null;
      if (!_canBeIdle) return;
      if (_quietFor() < quietPeriod) return _armQuietTimer();
      _becomeIdle();
    });
  }

  /// Drops the quiet timer when nothing is left to wait for it.
  void _dropQuietTimerIfUnneeded() {
    if (_hasReasonToWatch) return;
    _quiet?.cancel();
    _quiet = null;
  }

  void _becomeIdle() {
    _idle = true;
    if (!_firstIdle.isCompleted) _firstIdle.complete();
    _run?.wake();
    _look();
  }

  /// Keeps one timer for the earliest [IdleTask.notBefore] among the pending
  /// tasks that are still early, and none when no pending task is.
  ///
  /// A step of the wall clock does not move the timer: it keeps the real delay
  /// it was armed with, on the monotonic clock. So after a jump forward the
  /// task waits that delay, unless a look comes sooner and finds its notBefore
  /// passed by the wall clock, and runs "late" only against its now stale
  /// wall-clock notBefore. That is right for every user of notBefore, since
  /// each means a delay from scheduling, and the scheduler fuzz checks this
  /// bound on purpose (idle_scheduler_fuzz_test.dart).
  void _syncNotBeforeTimer() {
    final now = clock.now();
    DateTime? earliest;
    for (final queued in _pending) {
      final at = queued.task.notBefore;
      if (at == null || !at.isAfter(now)) continue;
      if (earliest == null || at.isBefore(earliest)) earliest = at;
    }
    if (earliest == _notBeforeAt) return;
    _notBeforeTimer?.cancel();
    _notBeforeAt = earliest;
    _notBeforeTimer = earliest == null
        ? null
        : Timer(earliest.difference(now), _notBeforeFired);
  }

  void _notBeforeFired() {
    _notBeforeTimer = null;
    _notBeforeAt = null;
    _syncNotBeforeTimer(); // a task that is still early, since the clock moved
    _look();
  }

  /// Asks for a look at the queue. Whatever may let a task start asks for one:
  /// a task scheduled, a notBefore time or an idle moment arriving, a run
  /// ending. So does a cancel, which may leave the quiet timer without a
  /// reason.
  ///
  /// The look comes in a microtask of its own: not inside the call that asked,
  /// and once for all the calls of one turn, so tasks scheduled in a row are
  /// all queued before the queue is looked at.
  void _look() {
    if (_lookAsked) return;
    _lookAsked = true;
    scheduleMicrotask(_lookNow);
  }

  /// Looks at the queue, and starts the next task that may start, if the app is
  /// idle and no run is going.
  void _lookNow() {
    // Before anything else, so that a look asked for during this one comes
    // after it: a task that throws at once has ended before [_start] returns.
    _lookAsked = false;
    if (_run != null) return; // its end asks for the next look
    if (!_idle) {
      _armQuietTimer(); // the idle moment asks for the next look
      _dropQuietTimerIfUnneeded();
      return;
    }
    final next = _pickNext();
    if (next != null) _start(next);
  }

  /// The pending task to start next, or null when none may start now.
  ///
  /// Tasks are taken by priority, then in the order they were scheduled. One
  /// whose [IdleTask.notBefore] is still ahead is passed over.
  _Queued? _pickNext() {
    // Tasks that are early again, since the clock was set back: one whose
    // notBefore had passed has no timer, and would otherwise wait for the next
    // look (backlog g6).
    _syncNotBeforeTimer();
    final now = clock.now();
    final byTurn = [..._pending]
      ..sort((a, b) {
        final byPriority = a.task.priority.index - b.task.priority.index;
        return byPriority != 0 ? byPriority : a.order - b.order;
      });
    for (final queued in byTurn) {
      final notBefore = queued.task.notBefore;
      if (notBefore == null || !notBefore.isAfter(now)) return queued;
    }
    return null;
  }

  void _start(_Queued queued) {
    _pending.remove(queued);
    final run = _Run(this, queued.task);
    _run = run;
    _syncNotBeforeTimer();
    run.startLimit();
    unawaited(_execute(run));
  }

  Future<void> _execute(_Run run) async {
    try {
      await run.task.run(run);
    } on Object catch (error, stack) {
      talker.error('Idle task ${run.task.id} failed', error, stack);
    }
    _ended(run);
  }

  void _ended(_Run run) {
    if (_run != run) return; // given up, or the scheduler was disposed
    run.stopLimit();
    _run = null;
    _look();
  }

  void _giveUp(_Run run) {
    if (_run != run) return;
    _run = null;
    run.cancel();
    run.stopLimit();
    talker.warning(
      'Idle task ${run.task.id} did not finish within '
      '${_limitText(run.task.runLimit)}; going on without it',
    );
    _look();
  }
}

/// A run limit as the log shows it: whole seconds, as in `30 s`, or
/// milliseconds when it is not a whole number of seconds.
String _limitText(Duration limit) => limit.inMilliseconds % 1000 == 0
    ? '${limit.inSeconds} s'
    : '${limit.inMilliseconds} ms';

/// A task in the queue, with its turn.
final class _Queued {
  _Queued(this.task, this.order);

  final IdleTask task;

  /// Which task it was to be scheduled: of two pending tasks of one priority,
  /// the lower order starts first.
  final int order;
}

/// One run of a task: the context it is given, and the limit that guards it.
final class _Run implements IdleContext {
  _Run(this._scheduler, this.task);

  final AppIdleScheduler _scheduler;
  final IdleTask task;

  bool _cancelled = false;

  /// The timer of the run's limit: set while the run is going, and not while it
  /// waits in [yieldNow].
  Timer? _limit;

  /// What a run waits on in [yieldNow] for the next idle moment.
  Completer<void>? _waiting;

  @override
  bool get shouldYield => !_scheduler.isIdle;

  @override
  bool get isCancelled => _cancelled;

  @override
  Future<void> yieldNow() async {
    stopLimit(); // the time in here does not count against the limit
    await Future<void>.delayed(Duration.zero);
    // Only the run that is going waits. One that was given up, or that ended,
    // is let through: nothing would ever wake it.
    if (!_cancelled && _scheduler._run == this && !_scheduler.isIdle) {
      final waiting = _waiting ??= Completer<void>();
      _scheduler._armQuietTimer();
      await waiting.future;
    }
    startLimit(); // counted again from here
  }

  /// Starts the limit, for as long as this is the run that is going.
  void startLimit() {
    if (_scheduler._run != this) return;
    _limit?.cancel();
    _limit = Timer(task.runLimit, () => _scheduler._giveUp(this));
  }

  void stopLimit() {
    _limit?.cancel();
    _limit = null;
  }

  /// Ends the wait in [yieldNow], if there is one.
  void wake() {
    final waiting = _waiting;
    _waiting = null;
    waiting?.complete();
  }

  /// Marks the run cancelled, and ends its wait in [yieldNow]. The run goes on
  /// until it ends or its limit passes.
  void cancel() {
    _cancelled = true;
    wake();
  }
}
