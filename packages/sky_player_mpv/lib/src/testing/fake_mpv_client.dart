import 'dart:async';

import 'package:collection/collection.dart';

import '../client/mpv_client.dart';
import '../client/mpv_error.dart';
import '../client/mpv_event.dart';

/// An mpv that plays nothing. It records what the engine asks for, and tells
/// what a test has it tell.
///
/// It carries every request out at once: a write changes [properties], a read
/// comes from there, `loadfile` names a new playlist entry. [errors], [results]
/// and [hold] change that.
///
/// What comes together arrives as one batch, in mpv's own order: the answers and
/// events as they were made, then every observed property that has another value
/// than was told last, then the log lines, then an [MpvSettled]. Each has a turn
/// of the event loop of its own. `await pumpEventQueue()` lets them all arrive;
/// on a `fakeAsync` clock `elapse(Duration.zero)` does. If a listener asks for
/// something at every [MpvSettled], mpv never rests: after 20,000 things it ends,
/// with a [StateError] that says so.
///
/// What a listener asks for meanwhile comes in the next batch, or with [isQuick]
/// in the same one. A real mpv does both: run a test about order both ways.
///
/// A property keeps the value it was given. mpv makes it one of the property's
/// own kind: it tells `true` where `'yes'` was written.
final class FakeMpvClient implements MpvClient {
  /// The start-up options the engine gave to [factory].
  Map<String, String> initialOptions = const {};

  /// What [factory] fails with. Null, and mpv starts.
  MpvStartException? startError;

  /// Whether mpv is quick enough to answer in the middle of a batch. The answer
  /// then comes ahead of the changes and log lines that still wait, and the
  /// [MpvSettled] only when nothing is left.
  bool isQuick = false;

  @override
  String clientName = 'main';

  @override
  Map<String, int> refusedOptions = {};

  /// Every request in order, in the words of [MpvException.what], those made
  /// too late included.
  final List<String> requests = [];

  /// The commands: each a name and its arguments, named ones as one map.
  final List<List<Object?>> commands = [];

  /// The property writes, those mpv refused too.
  final List<(String, Object)> sets = [];

  /// The properties mpv was asked to tell about.
  final Set<String> observed = {};

  /// The values of the properties. One that is null or not in here has none.
  /// [change] has a new one told at once; one written here is told along with
  /// whatever comes next.
  final Map<String, Object?> properties = {};

  /// The commands and properties mpv refuses, each with one of [MpvError].
  final Map<String, int> errors = {};

  /// What the commands answer, by name. A function gets its command as it is in
  /// [commands]. A command without one answers null.
  late final Map<String, Object? Function(List<Object?> command)> results = {
    'loadfile': (_) => {'playlist_entry_id': _newEntry()},
  };

  /// What else mpv does when a property is written, by name: a new `aid` changes
  /// the `track-list` too. Each gets the value, once the property has it.
  final Map<String, void Function(Object value)> reactions = {};

  /// The newest playlist entry, and that of the file that started last.
  int? _newest;
  int? _started;

  final _events = StreamController<MpvEvent>.broadcast();
  bool _isAlive = true;

  /// The answers mpv still owes.
  final Set<Completer<Object?>> _owed = {};

  /// The requests that [hold] keeps waiting, by name.
  final Map<String, List<void Function()>> _held = {};

  /// The answers and events that wait, each as what lets it arrive.
  final List<void Function()> _queue = [];

  /// The log lines that wait.
  final List<MpvLogMessage> _log = [];

  /// The value of each observed property that was told last.
  final Map<String, Object?> _told = {};

  /// What is left of the batch under way, its [MpvSettled] included.
  List<void Function()> _batch = [];

  /// How many things mpv has told without a rest, and so the number of the next.
  int _count = 0;

  /// The highest number that has a turn of the event loop already.
  int _booked = 0;

  /// Starts this mpv: `MpvEngineConfig(clientFactory: fake.factory)`.
  Future<MpvClient> factory(Map<String, String> initialOptions) async {
    this.initialOptions = initialOptions;
    if (startError case final error?) throw error;
    return this;
  }

  /// The names of [commands].
  List<String> get commandNames => [
    for (final command in commands) command.first! as String,
  ];

  /// Whether mpv has been freed: by [destroy], or by the client itself after an
  /// [MpvShutdown].
  bool get isDestroyed => !_isAlive;

  @override
  Stream<MpvEvent> get events => _events.stream;

  @override
  bool get isAlive => _isAlive;

  @override
  Future<Object?> command(List<Object?> command) {
    final name = command.first! as String;
    commands.add(command);
    return _request('command', name, () => results[name]?.call(command));
  }

  @override
  Future<Object?> commandNamed(String name, Map<String, Object?> args) =>
      command([name, args]);

  @override
  Future<void> setProperty(String name, Object value) {
    sets.add((name, value));
    return _request('set', name, () {
      change(name, value);
      reactions[name]?.call(value);
      return null;
    });
  }

  @override
  Future<Object?> getProperty(String name) => _request(
    'get',
    name,
    () =>
        properties[name] ??
        (throw MpvException(MpvError.propertyUnavailable, 'get $name')),
  );

  @override
  void observeProperty(String name) {
    if (!_isAlive) throw _gone();
    observed.add(name);
    _tellSoon();
  }

  @override
  Future<void> destroy() async => _end();

  /// Has mpv tell [event], in its place in the batch. Nothing arrives after an
  /// [MpvShutdown].
  void emit(MpvEvent event) {
    switch (event) {
      case MpvPropertyChange(:final name, :final value):
        properties[name] = value;
      case MpvLogMessage():
        _log.add(event);
      case MpvSettled():
        throw ArgumentError('It comes by itself.');
      case MpvShutdown():
        _queue.add(() => _end(event));
      default:
        if (event is MpvStartFile) _started = event.entryId;
        _queue.add(() => _events.add(event));
    }
    _tellSoon();
  }

  /// Gives a property another value. The engine is told if it observes the
  /// property and wasn't told this value last. A list or map has to be a new one:
  /// one changed in place is compared with itself, and nobody is told.
  void change(String name, Object? value) =>
      emit(MpvPropertyChange(name, value));

  /// Has mpv take its time with every request called [name], a command or a
  /// property. The function this returns has it carry them out, in order.
  void Function() hold(String name) {
    _held.putIfAbsent(name, () => []);
    return () => _held.remove(name)?.forEach((carryOut) => carryOut());
  }

  /// mpv begins to load the file of the last `loadfile`, or after a redirect the
  /// one that took its place.
  void startFile() => emit(
    MpvStartFile(_newest ?? (throw StateError('No loadfile has come yet.'))),
  );

  /// The file is open.
  void fileLoaded() => emit(const MpvFileLoaded());

  /// The file begins to play, or a seek has landed.
  void playbackRestart() => emit(const MpvPlaybackRestart());

  /// The file that started last has ended.
  void endFile(MpvEndFileReason reason, {int error = MpvError.success}) => emit(
    MpvEndFile(
      entryId: _started ?? (throw StateError('No file has started yet.')),
      reason: reason,
      error: error,
      replacedBy: reason == MpvEndFileReason.redirect ? _newEntry() : null,
    ),
  );

  int _newEntry() => _newest = (_newest ?? 0) + 1;

  Future<Object?> _request(String kind, String name, Object? Function() work) {
    final what = '$kind $name';
    requests.add(what);
    if (!_isAlive) return Future.error(_gone());
    final answer = Completer<Object?>();
    _owed.add(answer);

    void carryOut() {
      Object? value;
      MpvException? refusal;
      // Before the work is done: an event it causes comes after the answer.
      _queue.add(() {
        _owed.remove(answer);
        refusal == null
            ? answer.complete(value)
            : answer.completeError(refusal);
      });
      _tellSoon();
      try {
        if (errors[name] case final code?) throw MpvException(code, what);
        value = work();
      } on MpvException catch (e) {
        refusal = e;
      }
    }

    final held = _held[name];
    held == null ? carryOut() : held.add(carryOut);
    return answer.future;
  }

  /// Asks for a turn of the event loop to tell the next thing in, or one further
  /// [ahead]. If that has been told by then, the turn passes: if it told another
  /// one instead, a listener that asks for something at every [MpvSettled] would
  /// set off more and more turns.
  void _tellSoon([int ahead = 0]) {
    final number = _count + ahead;
    Timer.run(() {
      if (_isAlive && _count == number) _tellNext();
    });
  }

  /// Tells one thing. A quick mpv looks anew each time, a slow one only when it is
  /// through with a batch.
  void _tellNext() {
    if (isQuick || _batch.isEmpty) _batch = _look();
    if (_batch.isEmpty) {
      _count = _booked = 0; // A rest.
      return;
    }
    if (_count == 20000) {
      _end();
      throw StateError(
        'mpv has told 20,000 things without a rest. Does a listener ask for '
        'something at every MpvSettled?',
      );
    }
    // A turn for each, so that one `pumpEventQueue()` is enough for them all. But
    // only one: thousands of log lines would take for ever otherwise.
    while (_booked < _count + _batch.length - 1) {
      _booked++;
      _tellSoon(_booked - _count);
    }
    final arrive = _batch.removeAt(0);
    _count++;
    // There may be more by then, and the other turns may be on another clock.
    _tellSoon();
    arrive();
  }

  /// All there is to tell now, in the order of mpv's `mpv_wait_event`. Each thing
  /// stays where it is until it is told.
  List<void Function()> _look() {
    final batch = [
      for (final _ in _queue) () => _queue.removeAt(0)(),
      // In the order the engine asked for them. So does mpv, but one that changes
      // when its turn is over waits for the others.
      for (final name in observed)
        if (properties[name] case final value when _isNews(name, value))
          () {
            _told[name] = value;
            _events.add(MpvPropertyChange(name, value));
          },
      for (final _ in _log) () => _events.add(_log.removeAt(0)),
    ];
    // A batch under way needs its settled too, even if nothing else is left.
    if (batch.isNotEmpty || _batch.isNotEmpty) {
      batch.add(() => _events.add(const MpvSettled()));
    }
    return batch;
  }

  /// Whether a property has another value than was told last.
  bool _isNews(String name, Object? value) =>
      !_told.containsKey(name) ||
      !const DeepCollectionEquality().equals(_told[name], value);

  /// mpv has gone. What it still owes fails, and nothing arrives any more.
  void _end([MpvShutdown? last]) {
    if (!_isAlive) return;
    _isAlive = false;
    _held.clear();
    for (final answer in _owed) {
      answer.completeError(_gone());
    }
    _owed.clear();
    if (last != null) _events.add(last);
    unawaited(_events.close());
  }

  StateError _gone() => StateError('mpv has gone.');
}
