import 'dart:async';

import 'package:meta/meta.dart';

import 'files/engine_disk.dart';
import 'port.dart';

/// An executor whose engine lives somewhere else: in an isolate of its own, or
/// in an engine without a screen. It sends orders, and hears how each went and
/// what happens meanwhile, all of it in plain form.
///
/// **No order is lost when an engine ends.** It stays open until it is answered,
/// and the next engine gets it again. All of them can be carried out twice.
abstract base class ExecutorClient implements DownloadExecutor {
  ExecutorClient({this._onFault});

  /// Hears of each error that nobody has thought of: its type and where it came
  /// up, never its text.
  final void Function(String fault)? _onFault;

  final StreamController<ExecutorEvent> _events = StreamController.broadcast();
  final StreamController<bool> _madeWay = StreamController.broadcast();
  bool _hasMadeWay = false;

  /// How each download stands, as it was told last.
  @protected
  final Map<String, ExecutorState> states = {};

  /// What was ordered and isn't answered yet, in order.
  final Map<int, _Order> _orders = {};
  int _lastOrder = 0;

  /// Whether [close] was called.
  @protected
  bool get isClosed;

  /// Sends [message] to the engine, or gets one when there is none: the open
  /// orders are all sent once it is ready.
  @protected
  void deliver(List<Object?> message);

  @override
  Stream<ExecutorEvent> get events => _events.stream;

  @override
  Stream<bool> get madeWay => _madeWay.stream;

  /// Says whether a download has left the line. An engine that has gone has none
  /// that did.
  @protected
  void sayMadeWay({required bool hasMadeWay}) {
    if (hasMadeWay == _hasMadeWay || _madeWay.isClosed) return;
    _hasMadeWay = hasMadeWay;
    _madeWay.add(hasMadeWay);
  }

  @override
  Future<Map<String, ExecutorState>> attach() async {
    await order('attach');
    return Map.of(states);
  }

  @override
  Future<void> add(DownloadOrder order) => this.order('add', order.toPlain());

  @override
  Future<void> pause(String id) => order('pause', id);

  @override
  @mustCallSuper
  Future<void> remove(String id) async {
    // Only what is said of it from now on counts.
    final before = states[id];
    if (before is StateDone) states.remove(id);
    try {
      await order('remove', id);
    } on Object {
      if (before is StateDone) states.putIfAbsent(id, () => before);
      rethrow;
    }
    // One whose film has its name is known until it is forgotten.
    if (states[id] is! StateDone) states.remove(id);
  }

  @override
  @mustCallSuper
  Future<void> forget(String id) async {
    await order('forget', id);
    states.remove(id);
  }

  @protected
  Future<void> order(String verb, [Object? what]) {
    if (isClosed) throw StateError('The engine was closed.');
    final number = ++_lastOrder;
    final order = _orders[number] = (
      verb: verb,
      what: what,
      answer: Completer<void>(),
    );
    deliver(['order', number, verb, what]);
    return order.answer.future;
  }

  /// The orders that are open, as they are sent.
  @protected
  List<List<Object?>> get openOrders => [
    for (final MapEntry(key: number, value: order) in _orders.entries)
      ['order', number, order.verb, order.what],
  ];

  @protected
  bool get hasOpenOrders => _orders.isNotEmpty;

  /// Whether an order [verb] is open, for [what] when that is given.
  @protected
  bool isOpen(String verb, [Object? what]) => _orders.values.any(
    (order) => order.verb == verb && (what == null || order.what == what),
  );

  /// Takes in what an engine has said. [isFirst] is the first one that there
  /// was: how things stand there, whoever attaches is given. Of a later one it
  /// hears what has changed.
  @protected
  void hear(Object? message, {required bool isFirst}) {
    switch (message) {
      case ['state', final String id, final Object plain]:
        final state = ExecutorState.fromPlain(plain);
        // Where its film is, the removal itself says: it looks.
        if (state is StateDone && isOpen('remove', id)) return;
        final isNew = states[id] != state;
        states[id] = state;
        if (isNew && !isFirst) _tell(ExecutorEvent(id, state));
      case ['event', final Object plain]:
        final event = ExecutorEvent.fromPlain(plain);
        states[event.id] = event.state;
        _tell(event);
      case ['madeWay', final bool hasMadeWay]:
        sayMadeWay(hasMadeWay: hasMadeWay);
      case ['fault', final String fault]:
        _onFault?.call(fault);
      case ['done', final int number, final Object? trouble]:
        final order = _orders.remove(number);
        if (order == null) return;
        trouble == null
            ? order.answer.complete()
            : order.answer.completeError(errorOf(trouble));
    }
  }

  /// Says that the download [id] is in the [state], which no engine has told.
  @protected
  void say(String id, ExecutorState state) {
    states[id] = state;
    _tell(ExecutorEvent(id, state));
  }

  void _tell(ExecutorEvent event) {
    if (!_events.isClosed) _events.add(event);
  }

  /// Answers all open orders with [error].
  @protected
  void failOrders(Object error) {
    final orders = [..._orders.values];
    _orders.clear();
    for (final order in orders) {
      order.answer.completeError(error);
    }
  }

  /// Answers the open orders [verb]: it has turned out that there is nothing to
  /// do for them.
  @protected
  void settle(String verb) {
    final settled = {
      for (final MapEntry(key: number, value: order) in _orders.entries)
        if (order.verb == verb) number: order,
    };
    for (final MapEntry(key: number, value: order) in settled.entries) {
      _orders.remove(number);
      order.answer.complete();
    }
  }

  /// Fails what is still open, and tells nothing any more.
  @protected
  Future<void> end() async {
    failOrders(StateError('The engine was closed.'));
    sayMadeWay(hasMadeWay: false);
    await _madeWay.close();
    await _events.close();
  }

  /// Whether a download in this [state] goes on by itself.
  @protected
  static bool goesOn(ExecutorState? state) => switch (state) {
    StateQueued() ||
    StateStarting() ||
    StateRunning() ||
    StateWaiting() => true,
    _ => false,
  };

  /// What may be told of an [error] of an order. Its text can hold an address or
  /// a path.
  static Object troubleOf(Object error) => switch (error) {
    DiskException(:final trouble, :final code) => ['disk', trouble.name, code],
    ExecutorInUse() => const ['inUse'],
    _ => const ['other'],
  };

  /// The error that [troubleOf] has told of.
  static Object errorOf(Object trouble) => switch (trouble) {
    ['disk', final String name, final int? code] => DiskException(
      DiskTrouble.values.asNameMap()[name] ?? DiskTrouble.other,
      code: code,
    ),
    ['inUse'] => const ExecutorInUse(),
    _ => StateError('The engine could not do that.'),
  };
}

typedef _Order = ({String verb, Object? what, Completer<void> answer});
