// Plan 5B (Task 5B-8): a downloader that a test plays by hand.
import 'dart:async';
import 'dart:io' show Directory;

import 'package:sky_downloads/sky_downloads.dart';
import 'package:skystream/common/downloads/download_executor.dart';

/// Cuts a run off between two steps, as a kill of the app does: from then on
/// nothing that goes through [step] begins, and nothing that began ends.
class KillSwitch {
  /// Kills at step number [at], counted from 1: before what it does, or with
  /// [isAfter] right behind it, so that it is done and nobody hears of it.
  KillSwitch({this.at, this.isAfter = false});

  int? at;
  bool isAfter;

  /// What was begun, in order.
  final steps = <String>[];
  bool isDead = false;

  Future<T> step<T>(String what, Future<T> Function() action) async {
    if (isDead) return Completer<T>().future;
    steps.add(what);
    final isIt = steps.length == at;
    if (isIt && !isAfter) {
      isDead = true;
      return Completer<T>().future;
    }
    final result = await action();
    if (isIt) isDead = true;
    return isDead ? Completer<T>().future : result;
  }
}

/// What the downloader has on the device: it outlives the app. Each start of the
/// app gets a [handle] of its own.
class FakeExecutorWorld {
  /// How each download stands. A test can write into it what a kill has left.
  final states = <String, ExecutorState>{};

  /// The last order of each.
  final orders = <String, DownloadOrder>{};

  /// What it was told by whichever handle, in order: `add a`, `pause a`,
  /// `remove a`, `forget a`, `ticks true`.
  final told = <String>[];

  /// Whether it has ever run on this device.
  bool hasFolder = true;

  /// Runs when somebody has attached: what was at work goes on by itself.
  void Function()? onAttach;

  /// Runs before whoever attaches has the answer.
  void Function()? whileAttaching;

  /// How long it takes to find out: the engine of the root before may still be
  /// ending.
  Future<void>? folderTakes;

  /// How many handles were made, by whichever start of the app.
  int made = 0;

  /// The ids it doesn't take.
  final refused = <String>{};
  bool refusesAll = false;

  /// What it can't write an order down for, when that is the reason.
  Object? refusal;

  /// Whether another copy of the app has it.
  bool isInUse = false;

  /// Whether no engine gets ready: no order reaches it.
  bool isAway = false;

  /// How many orders found none.
  int inVain = 0;

  /// Whether its engine goes on without the app, as Android's: what is left for
  /// the next one is in [left], by the id, and in [withoutLink]. A pause that is
  /// left after a cancel changes nothing, as with the files of the real one.
  bool isAlone = false;
  final left = <String, LeftOrder>{};
  int? withoutLink;

  /// Tells of an engine that is there now.
  final StreamController<void> ready = StreamController.broadcast(sync: true);

  /// Whether one is there though the app hasn't asked for it.
  bool isEngineThere = false;

  /// Whoever hears of a pause that no engine hears.
  Future<void> Function()? pauseAll;

  /// What it was told of more to come, in order.
  final expected = <bool>[];

  /// Whether it looks for what it expects, as it has said last.
  bool isSearching = false;

  /// What happens while an order is under way, before it is confirmed.
  Future<void> Function(String order, String id)? meanwhile;

  /// What it says when it is handed a download: at first that it waits for its
  /// turn.
  ExecutorState Function(DownloadOrder order, ExecutorState? before) onAdd = (
    order,
    before,
  ) => StateQueued(bytes: before?.bytes, total: before?.total);

  /// Whether a removal is told as a cancel too, as iOS does.
  bool tellsRemovals = false;

  /// The orders of [verb], by id.
  List<String> toldTo(String verb) => [
    for (final line in told)
      if (line.startsWith('$verb ')) line.substring(verb.length + 1),
  ];

  /// Whether [id] is at work or in the queue there.
  bool isAtWork(String id) => switch (states[id]) {
    StateQueued() ||
    StateStarting() ||
    StateRunning() ||
    StateWaiting() => true,
    _ => false,
  };

  FakeDownloadExecutor? _current;

  /// Tells whether a download has left the line.
  final StreamController<bool> madeWay = StreamController.broadcast();

  /// Lets the download [id] stand as [state] says, and tells the app that
  /// listens.
  void say(String id, ExecutorState state, {bool isTick = false}) {
    states[id] = state;
    _current?._tell(ExecutorEvent(id, state, isTick: isTick));
  }

  /// A maker of handles, for one start of the app.
  FakeExecutorMaker handle({KillSwitch? kill, bool isForPaused = false}) =>
      isAlone
      ? _FakeAlone(this, kill ?? KillSwitch())
      : FakeExecutorMaker(this, kill ?? KillSwitch(), isForPaused: isForPaused);
}

class FakeExecutorMaker implements ExecutorMaker {
  FakeExecutorMaker(this.world, this.kill, {required this.isForPaused});

  final FakeExecutorWorld world;
  final KillSwitch kill;

  @override
  final bool isForPaused;

  /// How many executors this start of the app has made.
  int made = 0;

  @override
  Future<bool> hasFolder() async {
    await world.folderTakes;
    return world.hasFolder;
  }

  @override
  Future<String> installation() async {
    world.hasFolder = true;
    return 'app.test-0123456789ab';
  }

  /// The ids that were given to each sweep.
  final swept = <Set<String>>[];

  @override
  Future<void> sweep(Set<String> ids) async => swept.add(ids);

  /// How often it was told that there are no downloads any more.
  int tidied = 0;

  @override
  Future<void> tidy() async => tidied++;

  @override
  DownloadExecutor make() {
    made++;
    world.made++;
    return world._current = FakeDownloadExecutor._(world, kill);
  }
}

class _FakeAlone extends FakeExecutorMaker implements RunsAlone {
  _FakeAlone(super.world, super.kill) : super(isForPaused: false);

  @override
  Future<void> leaveOrder(String id, LeftOrder? order) async {
    if (order == null) {
      world.left.remove(id);
    } else if (world.left[id] != LeftOrder.cancelled) {
      world.left[id] = order;
    }
  }

  @override
  Future<void> leaveCount(int withoutLink) async =>
      world.withoutLink = withoutLink;

  @override
  Stream<void> get ready => world.ready.stream;

  @override
  bool get isThere => world.isEngineThere;

  @override
  void Function() onPauseAll(Future<void> Function() pauseAll) {
    world.pauseAll = pauseAll;
    return () {
      if (world.pauseAll == pauseAll) world.pauseAll = null;
    };
  }
}

class FakeDownloadExecutor implements DownloadExecutor {
  FakeDownloadExecutor._(this._world, this._kill);

  final FakeExecutorWorld _world;
  final KillSwitch _kill;
  final _events = StreamController<ExecutorEvent>.broadcast();

  void _tell(ExecutorEvent event) {
    if (!_kill.isDead && !_events.isClosed) _events.add(event);
  }

  /// The last order of each: the next one waits until it is done, as with the
  /// real one.
  final _turns = <String, Future<void>>{};

  Future<void> _order(String verb, String id, void Function() action) async {
    final before = _turns[id];
    final done = Completer<void>();
    _turns[id] = done.future;
    try {
      if (before != null) await before;
      if (_world.isAway) {
        _world.inVain++;
        throw const ExecutorAway();
      }
      await _kill.step('$verb there', () async {
        _world.told.add('$verb $id');
        await _world.meanwhile?.call(verb, id);
        action();
      });
    } finally {
      done.complete();
    }
    // Whoever gave the order has heard all that was told of it when this ends,
    // as with the real one.
    await Future<void>.delayed(Duration.zero);
  }

  @override
  Stream<ExecutorEvent> get events => _events.stream;

  @override
  Future<Map<String, ExecutorState>> attach() => _kill.step('attach', () async {
    if (_world.isInUse) throw const ExecutorInUse();
    if (_world.isAway) throw const ExecutorAway();
    _world.hasFolder = true;
    _world.whileAttaching?.call();
    if (_world.onAttach case final goOn?) Timer.run(goOn);
    return Map.of(_world.states);
  });

  @override
  Future<void> add(DownloadOrder order) => _order('add', order.id, () {
    if (_world.refusal case final Object refusal) throw refusal;
    if (_world.refusesAll || _world.refused.contains(order.id)) {
      throw StateError('not taken: ${order.recipe.address}');
    }
    final before = _world.states[order.id];
    _world.orders[order.id] = order;
    // It never makes that folder itself: its drive may be what is missing.
    final isThere = Directory(order.recipe.place.folder).existsSync();
    _world.say(
      order.id,
      isThere
          ? _world.onAdd(order, before)
          : StateStopped(
              StopReason.noAccess,
              bytes: before?.bytes,
              total: before?.total,
            ),
    );
  });

  @override
  Future<void> pause(String id) => _order('pause', id, () {
    final before = _world.states[id];
    // What has ended can't be paused any more.
    if (before == null || !_world.isAtWork(id)) return;
    _world.say(
      id,
      StatePaused(PausedBy.order, bytes: before.bytes, total: before.total),
    );
  });

  @override
  Future<void> remove(String id) => _order('remove', id, () {
    // A film that has its name is the app's. It is only forgotten when the app
    // says so.
    if (_world.states[id] case final StateDone done) {
      return _world.say(id, done);
    }
    final isKnown = _world.states.remove(id) != null;
    _world.orders.remove(id);
    if (_world.tellsRemovals && isKnown) {
      _tell(ExecutorEvent(id, const StateCancelled()));
    }
  });

  @override
  Future<void> forget(String id) => _order('forget', id, () {
    _world.states.remove(id);
    _world.orders.remove(id);
  });

  @override
  void configure(ExecutorSettings settings) {}

  @override
  void network({required bool isThere}) {}

  @override
  void expects({required bool more, bool isSearching = true}) {
    _world.expected.add(more);
    _world.isSearching = more && isSearching;
  }

  @override
  void ticks({required bool wanted}) => _world.told.add('ticks $wanted');

  @override
  void makeWay({required bool wanted}) => _world.told.add('makeWay $wanted');

  @override
  Stream<bool> get madeWay => _world.madeWay.stream;

  @override
  Future<void> close() => _events.close();
}
