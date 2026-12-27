import 'dart:async';
import 'dart:isolate';

import 'executor_client.dart';
import 'port.dart';

/// The way to an engine that somebody else starts and ends: on Android the
/// system does, through Kotlin (plan 5C, R1).
abstract interface class EngineDoor {
  /// The port of the engine (`ExecutorServer`). When there is none, one is
  /// started, as soon as the one before has gone.
  ///
  /// An engine that has died can leave its name behind. The door gives only one
  /// that lives, or it would give the dead one each time that it is asked.
  Future<SendPort> open();

  /// The port of each engine that gets ready, also when nobody here has asked for
  /// it, and null each time that one has gone.
  Stream<SendPort?> get engines;
}

/// There was no engine for an order in all the time that one may take to come.
/// Nothing has failed by that: the order can be given again.
final class ExecutorAway implements Exception {
  const ExecutorAway();

  @override
  String toString() => 'ExecutorAway';
}

/// The app's end of an engine without a screen (plan 5C, R1).
///
/// The engine comes and goes: it is there for what is to go on, and not for the
/// app. An order that finds none asks for one and waits for it. One that is
/// still open when the engine goes is sent to the next.
///
/// **[close] only lets go.** What loads goes on.
final class RemoteExecutor extends ExecutorClient {
  RemoteExecutor(
    this._door, {
    required this._settings,
    this._within = const Duration(seconds: 40),
    this._answersWithin = const Duration(seconds: 8),
    this._pause = const Duration(milliseconds: 500),
    super.onFault,
  });

  final EngineDoor _door;

  /// How long an order waits for an engine.
  final Duration _within;

  /// How long an engine may take to answer the first word. One that has died
  /// without a word doesn't, and then the door is asked for another.
  final Duration _answersWithin;

  /// How long after an engine has gone, or didn't come, the next is asked for.
  final Duration _pause;

  ExecutorSettings _settings;
  bool _isWanted = false;
  bool _isMoreComing = false;
  bool _isSearching = false;
  bool _isWayWanted = false;

  /// Whether somebody has attached. From then on each engine is heard, also one
  /// that nobody here has asked for.
  bool _isAttached = false;
  bool _isClosed = false;

  _Line? _line;
  int _lines = 0;

  /// The time that is left for an engine to come.
  Timer? _away;
  Timer? _again;

  /// What was asked of the door last, while it hasn't answered.
  Object? _asking;
  StreamSubscription<SendPort?>? _engines;

  @override
  bool get isClosed => _isClosed;

  @override
  Future<Map<String, ExecutorState>> attach() {
    _isAttached = true;
    return super.attach();
  }

  @override
  void configure(ExecutorSettings settings) {
    _settings = settings;
    _line?.tell(['configure', settings.toPlain()]);
  }

  /// The system tells the engine itself. A second word of the same network would
  /// say that there is another one.
  @override
  void network({required bool isThere}) {}

  @override
  void expects({required bool more, bool isSearching = true}) {
    _isMoreComing = more;
    _isSearching = more && isSearching;
    _line?.tell(['expects', _isMoreComing, _isSearching]);
  }

  @override
  void ticks({required bool wanted}) {
    _isWanted = wanted;
    _line?.tell(['ticks', wanted]);
  }

  @override
  void makeWay({required bool wanted}) {
    _isWayWanted = wanted;
    _line?.tell(['makeWay', wanted]);
  }

  /// Lets go of the engine. It loads on.
  @override
  Future<void> close() async {
    if (_isClosed) return;
    _isClosed = true;
    _away?.cancel();
    _again?.cancel();
    _line?.leave();
    _line = null;
    unawaited(_engines?.cancel());
    await end();
  }

  @override
  void deliver(List<Object?> message) {
    _engines ??= _door.engines.listen(_onEngine);
    final line = _line;
    if (line == null) return _open();
    // One that isn't ready yet gets all that is open then. It may never be.
    if (line.orders == null) _away ??= Timer(_within, _isAway);
    line.tell(message);
  }

  /// Asks for an engine.
  void _open() {
    if (_isClosed || _line != null) return;
    _away ??= Timer(_within, _isAway);
    if (_asking != null) return;
    final asking = _asking = Object();
    unawaited(() async {
      SendPort? engine;
      try {
        engine = await _door.open();
      } on Object {
        // It is asked again, for as long as somebody waits.
      }
      if (_asking != asking) return;
      _asking = null;
      if (_isClosed || _line != null) return;
      engine == null ? _openSoon() : _greet(engine);
    }());
  }

  void _openSoon() {
    if (!hasOpenOrders) return;
    _away ??= Timer(_within, _isAway);
    _again?.cancel();
    _again = Timer(_pause, _open);
  }

  /// No engine has come. Whoever has ordered something hears it, and what goes
  /// on goes on with the next engine.
  void _isAway() {
    _away = null;
    _asking = null;
    _again?.cancel();
    _line?.leave();
    _line = null;
    failOrders(const ExecutorAway());
  }

  void _onEngine(SendPort? engine) {
    final line = _line;
    if (engine != null && engine == line?.engine) return;
    if (line != null) _hasGone(line);
    if (engine != null && _isAttached) _greet(engine);
  }

  void _greet(SendPort engine) {
    _again?.cancel();
    final line = _line = _Line(engine);
    line.ears.listen((message) => _hear(line, message));
    line.silent = Timer(_answersWithin, () {
      if (_line == line) _hasGone(line);
    });
    engine.send([
      'hello',
      line.ears.sendPort,
      // So that it hears when this isolate ends without a word.
      Isolate.current.controlPort,
    ]);
  }

  void _hear(_Line line, Object? message) {
    if (_line != line) return;
    switch (message) {
      case ['ready', final SendPort orders, final SendPort control]:
        _away?.cancel();
        _away = null;
        line
          ..silent?.cancel()
          ..orders = orders
          ..isFirst = _lines++ == 0;
        Isolate(control)
            .addOnExitListener(line.ears.sendPort, response: const ['over']);
        line
          ..tell(['configure', _settings.toPlain()])
          ..tell(['ticks', _isWanted])
          ..tell(['expects', _isMoreComing, _isSearching]);
        if (_isWayWanted) line.tell(const ['makeWay', true]);
        final open = openOrders;
        if (_isAttached && !isOpen('attach')) {
          // How things stand there, nobody here has asked for.
          order('attach').ignore();
        }
        open.forEach(line.tell);
      case ['rests', final int times]:
        // Whoever listens here has heard the events before it by now, and has
        // said what it [expects].
        line.tell(['rests', times]);
      case ['over']:
        _hasGone(line);
      case _:
        hear(message, isFirst: line.isFirst);
    }
  }

  /// The engine has gone, whoever wanted that. The next one goes on with what
  /// was running, and that waits for it now.
  void _hasGone(_Line line) {
    line.leave();
    _line = null;
    sayMadeWay(hasMadeWay: false);
    for (final MapEntry(key: id, value: state) in states.entries.toList()) {
      if (state is! StateStarting && state is! StateRunning) continue;
      say(
        id,
        StateQueued(
          bytes: state.bytes,
          total: state.total,
          isSizeGuess: state.isSizeGuess,
        ),
      );
    }
    _openSoon();
  }
}

/// The line to one engine.
final class _Line {
  _Line(this.engine);

  /// Where the engine listens to everybody.
  final SendPort engine;

  /// Whether it is the first one that got ready.
  bool isFirst = false;
  final ReceivePort ears = ReceivePort();

  /// Where it listens to this app alone. Null until it is ready.
  SendPort? orders;

  /// The time it has left to get ready.
  Timer? silent;

  void tell(List<Object?> message) => orders?.send(message);

  void leave() {
    silent?.cancel();
    engine.send(['bye', ears.sendPort]);
    ears.close();
  }
}
