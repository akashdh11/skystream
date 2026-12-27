import 'dart:async';
import 'dart:isolate';

import 'engine/engine_need.dart';
import 'executor_client.dart';
import 'isolate_executor.dart';
import 'port.dart';

/// Where the engine of this process can be found (plan 5C, R1). A name stays
/// there when its engine has died.
abstract interface class EngineName {
  /// The port of the engine that has the name. Null when nobody has it.
  SendPort? lookUp();

  /// Gives the name to the engine at [port]. False when somebody has it.
  bool give(SendPort port);

  /// Takes the name away from whoever has it.
  void take();
}

/// Makes the engine that a server serves, with the two that hear of its faults
/// and of what it has to do.
typedef MakeEngine = IsolateExecutor Function({
  required void Function(String fault) onFault,
  required void Function(EngineNeed need) onNeed,
});

/// The engine's end of an app that comes and goes (plan 5C, R1): it lives in an
/// engine without a screen, and loads on whether anybody listens or not. The
/// other end is `RemoteExecutor`.
///
/// Several apps can be there, since one that is started anew inside its process
/// may leave without a word. All of them hear what happens.
final class ExecutorServer {
  ExecutorServer(
    MakeEngine make, {
    required this._name,
    this._onNeed,
    this._onGone,
    this._onExpects,
    this._leavesWithin = const Duration(seconds: 12),
    this._expectsFor = const Duration(minutes: 2),
    this._hearsWithin = const Duration(seconds: 5),
  }) {
    _executor = make(
      onFault: (fault) => _tellAll(['fault', fault]),
      onNeed: _onLoaderNeeds,
    );
    _executor
      ..events.listen(_onEvent)
      ..madeWay.listen((hasMadeWay) {
        _hasMadeWay = hasMadeWay;
        _tellAll(['madeWay', hasMadeWay]);
      });
  }

  final EngineName _name;

  /// Hears what there is to do, each time that this changes. Nothing before the
  /// loader has read what lies there, or an app says that more is coming: whoever
  /// keeps the engine would else make ready for work that there isn't.
  final void Function(EngineNeed need)? _onNeed;

  /// Hears of each download that an app has had removed or forgotten. No event
  /// tells of that.
  final void Function(String id)? _onGone;

  /// Hears each time that an app says what it expects ([isSearching]). The need
  /// may stay the same.
  final void Function()? _onExpects;

  /// How long an engine that was asked to leave may take. A loader has ten
  /// seconds to close its files, and is ended then: this has to be longer, or
  /// the next one would begin while that one still writes.
  final Duration _leavesWithin;

  /// How long something counts as coming that an app expects.
  final Duration _expectsFor;

  /// How long an app may take to hear that the loader doesn't work any more. One
  /// that is silent for longer hangs, or has gone.
  final Duration _hearsWithin;

  late final IsolateExecutor _executor;
  final ReceivePort _ears = ReceivePort();
  final List<_App> _apps = [];

  /// What the loader has said last.
  EngineNeed? _need;
  EngineNeed? _toldNeed;

  /// How often the loader has said that it doesn't work any more.
  int _rests = 0;

  /// Runs while an app hasn't heard the last of these times.
  Timer? _hearing;
  bool _isWanted = false;
  bool _hasMadeWay = false;
  bool _isLeaving = false;
  Future<bool>? _leaving;

  /// Ends when this engine has the name, or won't get it any more.
  final Completer<void> _hasBegun = Completer();

  /// What happens to the downloads. There are no ticks for this alone ([ticks]).
  Stream<ExecutorEvent> get events => _executor.events;

  /// Takes the engine's name, and goes on with all that is to go on. It ends when
  /// an app can find it.
  ///
  /// **Never two at a time:** an engine that has the name is asked to leave, and
  /// has closed its files when it answers. One that doesn't answer is dead, or
  /// is by then.
  Future<void> start() => _start().whenComplete(_nowBegun);

  void _nowBegun() {
    if (!_hasBegun.isCompleted) _hasBegun.complete();
  }

  Future<void> _start() async {
    _ears.listen(_hear);
    while (!_isLeaving) {
      final before = _name.lookUp();
      if (before == null) {
        if (_name.give(_ears.sendPort)) break;
        continue;
      }
      final answer = ReceivePort();
      before.send(['leave', answer.sendPort]);
      await answer.first.timeout(_leavesWithin, onTimeout: () => null);
      answer.close();
      if (!_isLeaving && _name.lookUp() == before) _name.take();
    }
    if (_isLeaving) return;
    // When it can't, each order says why.
    _executor.attach().ignore();
  }

  /// Ends it. What is still open the apps give to the next one.
  ///
  /// It ends with true when the files are closed. With false the loader had to be
  /// ended, and the system may still be at a write of it: the next one doesn't
  /// begin at once.
  Future<bool> leave() => _leaving ??= _leave();

  Future<bool> _leave() async {
    _isLeaving = true;
    _nowBegun();
    _hearing?.cancel();
    await _executor.close();
    if (_name.lookUp() == _ears.sendPort) _name.take();
    _tellAll(const ['over']);
    for (final app in _apps) {
      app.close();
    }
    _apps.clear();
    _ears.close();
    return !_executor.wasCut;
  }

  /// Says whether there is a network, or that it is another one now.
  void network({required bool isThere}) => _executor.network(isThere: isThere);

  /// Pauses all that is to go on, since the person has said so outside the app.
  ///
  /// Not before [start] has ended: the loader would begin beside the one of an
  /// engine that is still leaving.
  ///
  /// When this one leaves, it ends with an error: nothing was paused, and
  /// whoever keeps the engines tells the next one.
  Future<void> pauseAll() async {
    await _hasBegun.future;
    if (_isLeaving) throw StateError('The engine leaves.');
    await _executor.pauseAll(PausedBy.notification);
  }

  /// Ends when the loader has answered. When it doesn't, it hangs.
  Future<void> answers() => _executor.answers();

  /// Says whether somebody here looks at the numbers, whatever the apps do.
  void ticks({required bool wanted}) {
    _isWanted = wanted;
    _tick();
  }

  void _hear(Object? message) {
    switch (message) {
      case ['hello', final SendPort port, final SendPort control]:
        if (_isLeaving) return port.send(const ['over']);
        final app = _App(port, heard: _rests);
        _apps.add(app);
        app.orders.listen((message) => _onOrder(app, message));
        app.tell(['ready', app.orders.sendPort, Isolate.current.controlPort]);
        if (_hasMadeWay) app.tell(const ['madeWay', true]);
        Isolate(control)
            .addOnExitListener(_ears.sendPort, response: ['bye', port]);
        _executor.appIsThere();
      case ['bye', final SendPort port]:
        for (final app in [..._apps.where((app) => app.port == port)]) {
          _apps.remove(app..close());
          if (app.needsLine) _makeWay();
        }
        _tick();
        _tellOfNeed();
      case ['there', final SendPort answer]:
        // Whoever finds the name can't see whether its engine lives.
        answer.send(null);
      case ['leave', final SendPort answer]:
        // Without an answer the other one waits for a little longer.
        unawaited(
          leave().then((hasClosed) => hasClosed ? answer.send(null) : null),
        );
    }
  }

  void _onOrder(_App app, Object? message) {
    switch (message) {
      case ['order', final int number, final String verb, final Object? what]:
        unawaited(_carryOut(app, number, verb, what));
      case ['configure', final Object plain]:
        _executor.configure(ExecutorSettings.fromPlain(plain));
      case ['ticks', final bool wanted]:
        app.isLooking = wanted;
        _tick();
      case ['makeWay', final bool wanted]:
        app.needsLine = wanted;
        _makeWay();
      case ['expects', final bool more, final bool isSearching]:
        app.isSearching = isSearching;
        app.expecting?.cancel();
        app.expecting = more
            ? Timer(_expectsFor, () {
                app.expecting = null;
                _tellOfNeed();
              })
            : null;
        _tellOfNeed();
        _onExpects?.call();
      case ['rests', final int times]:
        app.heard = times;
        _tellOfNeed();
    }
  }

  Future<void> _carryOut(
    _App app,
    int number,
    String verb,
    Object? what,
  ) async {
    Object? trouble;
    try {
      switch (verb) {
        case 'attach':
          final states = await _executor.attach();
          for (final MapEntry(key: id, value: state) in states.entries) {
            app.tell(['state', id, state.toPlain()]);
          }
        case 'add':
          await _executor.add(DownloadOrder.fromPlain(what));
        case 'pause':
          await _executor.pause(what! as String);
        case 'remove':
          await _executor.remove(what! as String);
          _onGone?.call(what as String);
        case 'forget':
          await _executor.forget(what! as String);
          _onGone?.call(what as String);
      }
    } on Object catch (error) {
      // It hasn't failed: the next engine does it.
      if (_isLeaving) return;
      trouble = ExecutorClient.troubleOf(error);
    }
    app.tell(['done', number, trouble]);
  }

  void _onEvent(ExecutorEvent event) {
    final message = ['event', event.toPlain()];
    if (!event.isTick) return _tellAll(message);
    if (_newest case final app? when app.isLooking) app.tell(message);
  }

  /// Whether what an app expects is something that it looks for.
  bool get isSearching =>
      _apps.any((app) => app.expecting != null && app.isSearching);

  /// The app that came last. The one before may have gone without a word, and
  /// nobody looks at that any more.
  _App? get _newest => _apps.lastOrNull;

  void _tick() =>
      _executor.ticks(wanted: _isWanted || (_newest?.isLooking ?? false));

  void _makeWay() =>
      _executor.makeWay(wanted: _apps.any((app) => app.needsLine));

  void _onLoaderNeeds(EngineNeed need) {
    _need = need;
    if (need is! AtWork) _tellAll(['rests', ++_rests]);
    _tellOfNeed();
  }

  /// **That the work is over is said once all apps have heard why.** One film
  /// has stopped, and the app is about to go on with it, or with the next. From
  /// Android 14 on whoever keeps the engine couldn't come back for that.
  void _tellOfNeed() {
    if (_isLeaving) return;
    final need = _apps.any((app) => app.expecting != null)
        ? const AtWork()
        : _need;
    final isEnd = _toldNeed is AtWork && need is! AtWork;
    if (isEnd && _apps.any((app) => app.heard < _rests)) {
      _hearing ??= Timer(_hearsWithin, () {
        _hearing = null;
        for (final app in _apps) {
          app.heard = _rests;
        }
        _tellOfNeed();
      });
      return;
    }
    _hearing?.cancel();
    _hearing = null;
    if (need == null || need == _toldNeed) return;
    _toldNeed = need;
    _onNeed?.call(need);
  }

  void _tellAll(List<Object?> message) {
    for (final app in _apps) {
      app.tell(message);
    }
  }
}

/// An app that listens.
final class _App {
  _App(this.port, {required this.heard});

  /// Where it listens.
  final SendPort port;

  /// Where its orders come in.
  final ReceivePort orders = ReceivePort();

  /// Whether somebody looks at the numbers there.
  bool isLooking = false;

  /// Whether a film that is being watched there needs the line.
  bool needsLine = false;

  /// Runs while it expects more to come.
  Timer? expecting;

  /// Whether it looks for that, and doesn't only see what comes of a film that
  /// has ended.
  bool isSearching = false;

  /// Which of the loader's rests it has heard of last ([ExecutorServer._rests]).
  /// What it says to the events before that has come by then.
  int heard;

  void tell(List<Object?> message) => port.send(message);

  void close() {
    expecting?.cancel();
    orders.close();
  }
}
