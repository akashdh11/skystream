import 'dart:async';
import 'dart:isolate';

import 'package:meta/meta.dart';
import 'package:sky_net/sky_net.dart' show DohResolver, trustNewerRoots;

import 'engine/answer.dart';
import 'engine/asker.dart';
import 'engine/engine_executor.dart';
import 'engine/engine_need.dart';
import 'executor_client.dart';
import 'fault.dart';
import 'files/engine_disk.dart';
import 'files/engine_folder.dart';
import 'files/real_disk.dart';
import 'files/watched_disk.dart';
import 'limits.dart';
import 'port.dart';

/// The engine in an isolate of its own, so that the one of the app only hears
/// what happens (plan 5B, R3).
///
/// The isolate is there for a reason: it begins with the first order, ends a
/// while after its last download, and is started again when it is wanted once
/// more. When it dies it is started again too, and goes on from what stands on
/// the disk. A film at which it has died too often has failed.
final class IsolateExecutor extends ExecutorClient {
  /// The engine whose own folder is [folder]. When a site can't be reached, it
  /// asks the [witnesses] whether anybody can: addresses that the app uses
  /// anyway.
  ///
  /// [isAppThere] is false where it can run without the app: then that has to
  /// say when it is there ([appIsThere]).
  IsolateExecutor({
    required this._folder,
    required this._settings,
    required this._witnesses,
    this._limits = const EngineLimits(),
    this._isAppThere = true,
    this._closesWithin = const Duration(seconds: 10),
    this._onNeed,
    super.onFault,
  });

  final String _folder;
  final List<String> _witnesses;
  final EngineLimits _limits;

  /// How long it may take to close its files, before it is ended.
  final Duration _closesWithin;

  /// Hears what there is to do, each time that this changes.
  final void Function(EngineNeed need)? _onNeed;

  ExecutorSettings _settings;
  bool _hasNetwork = true;
  bool _isAppThere;
  bool _isWanted = false;
  bool _isWayWanted = false;
  bool _isClosed = false;
  bool _wasCut = false;
  Future<void>? _closing;

  _Home? _home;
  int _lives = 0;

  /// How often the isolate has died at a film, and how often at none.
  final Map<String, int> _deaths = {};
  int _otherDeaths = 0;

  @override
  bool get isClosed => _isClosed;

  /// Whether [close] had to end the isolate, since it didn't close its files in
  /// time. The system may still be at a write of it then.
  bool get wasCut => _wasCut;

  @override
  Future<void> add(DownloadOrder order) {
    // The person starts it again, so it may be tried as often as before.
    if (!ExecutorClient.goesOn(states[order.id])) _deaths.remove(order.id);
    return super.add(order);
  }

  /// Pauses it, and says that it was paused [by] somebody else than the app.
  @override
  Future<void> pause(String id, {PausedBy by = PausedBy.order}) =>
      order('pause', [id, by.name]);

  /// Pauses all that is to go on, for [by].
  Future<void> pauseAll(PausedBy by) => order('pauseAll', by.name);

  /// Ends when the loader has answered. One that isn't there has nothing to do.
  Future<void> answers() async {
    if (_home != null) await order('answer');
  }

  @override
  Future<void> remove(String id) async {
    await super.remove(id);
    _deaths.remove(id);
  }

  @override
  Future<void> forget(String id) async {
    await super.forget(id);
    _deaths.remove(id);
  }

  @override
  void configure(ExecutorSettings settings) {
    _settings = settings;
    _home?.tellOrKeep(['configure', settings.toPlain()]);
  }

  @override
  void network({required bool isThere}) {
    _hasNetwork = isThere;
    _home?.tellOrKeep(['network', isThere]);
  }

  /// The app is there, for a while at least. What has waited for it is tried.
  void appIsThere() {
    if (_isAppThere) return;
    _isAppThere = true;
    _home?.tellOrKeep(['app']);
  }

  /// This one isn't ended for having nothing to do.
  @override
  void expects({required bool more, bool isSearching = true}) {}

  @override
  void ticks({required bool wanted}) {
    _isWanted = wanted;
    _home?.tellOrKeep(['ticks', wanted]);
  }

  @override
  void makeWay({required bool wanted}) {
    _isWayWanted = wanted;
    _home?.tellOrKeep(['makeWay', wanted]);
  }

  /// Ends the isolate as the system would, without a word, or by an error in it
  /// that nobody has thought of.
  @visibleForTesting
  void die({required bool isByError}) => isByError
      ? _home?.tell(['die'])
      : _home?.isolate?.kill(priority: Isolate.immediate);

  /// Whether there is an isolate now.
  @visibleForTesting
  bool get isAtHome => _home != null;

  /// Ends when the isolate has, also for whoever calls it a second time: only
  /// then may another engine take the folder.
  @override
  Future<void> close() => _closing ??= _close();

  Future<void> _close() async {
    _isClosed = true;
    final home = _home;
    if (home != null) {
      home.tellOrKeep(['close']);
      // When it takes longer, a kill costs no more than a few seconds of film.
      await home.over.future.timeout(
        _closesWithin,
        onTimeout: () => _wasCut = true,
      );
      home.end();
    }
    await end();
  }

  @override
  void deliver(List<Object?> message) {
    final home = _home;
    // One that isn't ready yet gets all that is open then.
    home == null ? unawaited(_start()) : home.tell(message);
  }

  Future<void> _start() async {
    final home = _home = _Home(isFirst: _lives++ == 0);
    home.port.listen((message) => _hear(home, message));
    try {
      home.isolate = await Isolate.spawn(
        _engineIsolate,
        [
          home.port.sendPort,
          _folder,
          _limits.toPlain(),
          _settings.toPlain(),
          _witnesses,
          _hasNetwork,
          _isWanted,
          _isWayWanted,
          [
            for (final MapEntry(key: id, value: deaths) in _deaths.entries)
              if (deaths >= _limits.deathsMost) id,
          ],
          _isAppThere,
          Isolate.current.controlPort,
        ],
        onExit: home.port.sendPort,
        // Its text can hold an address. Nobody reads it.
        onError: home.port.sendPort,
        debugName: 'downloads',
      );
      // Nobody waited for it any longer.
      if (home.isEnded) home.end();
    } on IsolateSpawnException {
      _hasEnded(home);
    }
  }

  void _hear(_Home home, Object? message) {
    switch (message) {
      case ['ready', final SendPort orders]:
        home.begin(orders);
        openOrders.forEach(home.tell);
      case ['need', final Object plain]:
        _onNeed?.call(EngineNeed.fromPlain(plain));
      case ['inUse']:
        home.isOver = true;
        _failAll(const ExecutorInUse());
      case ['failed', final Object trouble]:
        home.isOver = true;
        _failAll(ExecutorClient.errorOf(trouble));
      case ['over']:
        home.isOver = true;
      case ['died'] || null:
        _hasEnded(home);
      case _:
        hear(message, isFirst: home.isFirst);
    }
  }

  /// The isolate is gone: by itself, since nothing was left to do, or it died.
  void _hasEnded(_Home home) {
    home.end();
    if (!home.over.isCompleted) home.over.complete();
    if (_home != home) return;
    _home = null;
    sayMadeWay(hasMadeWay: false);
    if (_isClosed) return;
    if (!home.isOver) {
      final atWork = [
        for (final MapEntry(key: id, value: state) in states.entries)
          if (state is StateStarting || state is StateRunning) id,
      ];
      for (final id in atWork) {
        _deaths[id] = (_deaths[id] ?? 0) + 1;
      }
      if (atWork.isEmpty && ++_otherDeaths >= _limits.deathsMost) {
        _otherDeaths = 0;
        return _failAll(StateError('The engine can not run.'));
      }
      if (hasOpenOrders || states.values.any(ExecutorClient.goesOn)) {
        Timer(_limits.cutPause, () {
          if (_home == null && !_isClosed) unawaited(_start());
        });
      } else {
        _onNeed?.call(const NothingLeft());
      }
    } else {
      // Nobody has to answer any more.
      settle('answer');
      // The others came in the moment in which it went.
      if (hasOpenOrders) unawaited(_start());
    }
  }

  /// It can't run. Those who have ordered something hear why, and what was going
  /// on has stopped. On the disk it hasn't: a later start goes on with it.
  void _failAll(Object error) {
    for (final MapEntry(key: id, value: state) in states.entries.toList()) {
      if (!ExecutorClient.goesOn(state)) continue;
      say(
        id,
        StateStopped(StopReason.other, bytes: state.bytes, total: state.total),
      );
    }
    _onNeed?.call(const NothingLeft());
    failOrders(error);
  }
}

/// One life of the isolate, as the app sees it.
final class _Home {
  _Home({required this.isFirst});

  final bool isFirst;
  final ReceivePort port = ReceivePort();
  final Completer<void> over = Completer<void>();
  Isolate? isolate;
  SendPort? orders;

  /// What was said while it began.
  final List<List<Object?>> _kept = [];

  /// Whether it has said itself that it ends.
  bool isOver = false;

  /// Whether nobody listens to it any more.
  bool isEnded = false;

  void begin(SendPort port) {
    orders = port;
    _kept
      ..forEach(port.send)
      ..clear();
  }

  void tell(List<Object?> message) => orders?.send(message);

  void tellOrKeep(List<Object?> message) =>
      orders == null ? keep(message) : tell(message);

  void keep(List<Object?> message) => _kept.add(message);

  void end() {
    isEnded = true;
    port.close();
    isolate?.kill(priority: Isolate.immediate);
  }
}

/// Where the engine lives.
///
/// An error in it that nobody has thought of ends it. But first it closes its
/// files and lets go of its folder, which a dead isolate would hold on to until
/// somebody tidies up its memory.
void _engineIsolate(List<Object?> message) {
  trustNewerRoots();
  final app = message.first! as SendPort;
  EngineExecutor? engine;
  var isDying = false;
  runZonedGuarded(() => _liveIn(message, (made) => engine = made), (
    error,
    trace,
  ) async {
    app.send(['fault', faultOf(error, trace)]);
    if (isDying) return;
    isDying = true;
    try {
      await engine?.close().timeout(const Duration(seconds: 5));
    } on Object {
      // It ends all the same.
    }
    Isolate.exit(app, ['died']);
  });
}

Future<void> _liveIn(
  List<Object?> message,
  void Function(EngineExecutor engine) onMade,
) async {
  final [
    app as SendPort,
    folder as String,
    plainLimits,
    plainSettings,
    witnesses as List<Object?>,
    hasNetwork as bool,
    isWanted as bool,
    isWayWanted as bool,
    givenUp as List<Object?>,
    isAppThere as bool,
    owner as SendPort,
  ] = message;
  final limits = EngineLimits.fromPlain(plainLimits);
  final settings = ExecutorSettings.fromPlain(plainSettings);
  final names = DohResolver()..apply(settings.names);
  final asker = Asker.through(names, limits: limits);
  final orders = ReceivePort();
  // Dart lets an isolate live on when its owner has gone, and nobody promises
  // that Flutter ends it while another engine of the app lives. The next loader
  // would write into the same part.
  Isolate(owner).addOnExitListener(orders.sendPort, response: const ['alone']);

  Timer? leaving;
  var rests = false;
  var open = 0;
  late final EngineExecutor engine;

  /// What the disk refuses has been thought of, and is told with its reason.
  void tellOfFault(Object error, StackTrace trace) {
    if (error is! DiskException) app.send(['fault', faultOf(error, trace)]);
  }

  Future<void> leave() async {
    leaving?.cancel();
    orders.close();
    await engine.close();
    asker.close();
    await names.close();
    Isolate.exit(app, ['over']);
  }

  void leaveAfterAWhile() {
    leaving?.cancel();
    leaving = rests && open == 0 ? Timer(limits.isolateStays, leave) : null;
  }

  engine = EngineExecutor(
    EngineFolder(
      WatchedDisk(const RealDisk(), within: limits.writeWithin),
      folder,
    ),
    asker: asker,
    settings: settings,
    limits: limits,
    hasNetwork: hasNetwork,
    isAppThere: isAppThere,
    givenUp: {...givenUp.cast<String>()},
    isInternetThere: () => _isAnybodyThere(asker, witnesses.cast<String>()),
    onNames: (settings) => names.apply(settings.names),
    onNeed: (need) {
      // After the events that it comes of: these take a stream's way.
      Timer.run(() => app.send(['need', need.toPlain()]));
      rests = need is NothingLeft;
      leaveAfterAWhile();
    },
    onFault: (fault) => app.send(['fault', fault]),
  );
  onMade(engine);
  engine
    ..events.listen((event) => app.send(['event', event.toPlain()]))
    ..madeWay.listen((hasMadeWay) => app.send(['madeWay', hasMadeWay]))
    ..ticks(wanted: isWanted);
  try {
    final states = await engine.attach();
    // Before the next turn, in which it starts what is to go on.
    if (isWayWanted) engine.makeWay(wanted: true);
    for (final MapEntry(key: id, value: state) in states.entries) {
      app.send(['state', id, state.toPlain()]);
    }
  } on ExecutorInUse {
    Isolate.exit(app, ['inUse']);
  } on Object catch (error, trace) {
    tellOfFault(error, trace);
    Isolate.exit(app, ['failed', ExecutorClient.troubleOf(error)]);
  }

  Future<void> carryOut(int number, String verb, Object? what) async {
    open++;
    leaving?.cancel();
    Object? trouble;
    try {
      switch (verb) {
        case 'add':
          await engine.add(DownloadOrder.fromPlain(what));
        case 'pause':
          final [id as String, by as String] = what! as List<Object?>;
          await engine.pause(id, by: PausedBy.values.byName(by));
        case 'pauseAll':
          await engine.pauseAll(PausedBy.values.byName(what! as String));
        case 'remove':
          await engine.remove(what! as String);
        case 'forget':
          await engine.forget(what! as String);
      }
    } on Object catch (error, trace) {
      tellOfFault(error, trace);
      trouble = ExecutorClient.troubleOf(error);
    }
    app.send(['done', number, trouble]);
    open--;
    leaveAfterAWhile();
  }

  orders.listen((message) {
    switch (message) {
      case ['order', final int number, 'answer', _]:
        // Beside all others: it holds nothing up, and nothing holds it up.
        app.send(['done', number, null]);
      case ['order', final int number, final String verb, final Object? what]:
        carryOut(number, verb, what).ignore();
      case ['configure', final Object plain]:
        engine.configure(ExecutorSettings.fromPlain(plain));
      case ['network', final bool isThere]:
        engine.network(isThere: isThere);
      case ['app']:
        engine.appIsThere();
      case ['ticks', final bool wanted]:
        engine.ticks(wanted: wanted);
      case ['makeWay', final bool wanted]:
        engine.makeWay(wanted: wanted);
      case ['close'] || ['alone']:
        leaving?.cancel();
        unawaited(leave());
      case ['die']:
        throw StateError('A test has asked for it.');
    }
  });
  app.send(['ready', orders.sendPort]);
}

/// Whether one of the [witnesses] answers, whatever that is. A page that came
/// over http can be a hotel's, which stands in the place of anybody.
Future<bool> _isAnybodyThere(Asker asker, List<String> witnesses) async {
  final found = Completer<bool>();
  final enough = Completer<void>();
  void say({required bool isThere}) {
    if (!found.isCompleted) found.complete(isThere);
    if (!enough.isCompleted) enough.complete();
  }

  final limit = Timer(const Duration(seconds: 10), () => say(isThere: false));
  var left = witnesses.length;
  for (final address in witnesses) {
    unawaited(() async {
      final answered = await asker.ask(
        SiteLink(address, site: ''),
        const Standing.nothing(),
        stopped: enough.future,
      );
      await answered.body?.close();
      final isThere = switch (answered.verdict) {
        TryAgain(:final why) =>
          why == TryAgainReason.busy || why == TryAgainReason.notUnderstood,
        _ => true,
      };
      if (isThere) say(isThere: true);
      if (--left == 0) say(isThere: false);
    }());
  }
  final isThere = await found.future;
  limit.cancel();
  return isThere;
}
