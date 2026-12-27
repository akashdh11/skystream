import 'dart:async';
import 'dart:math' as math;

import 'package:clock/clock.dart';

import '../fault.dart';
import '../files/engine_disk.dart';
import '../files/engine_folder.dart';
import '../files/engine_waits.dart';
import '../files/journal.dart';
import '../files/part_place.dart' show isDownloadId;
import '../files/recipe.dart';
import '../files/versioned_file.dart';
import '../limits.dart';
import '../port.dart';
import 'ahead_room.dart';
import 'answer.dart';
import 'asker.dart';
import 'engine_need.dart';
import 'film.dart';
import 'part.dart';
import 'queue.dart';
import 'site_cookies.dart';
import 'speed.dart';
import 'stream_run.dart';
import 'waiting.dart';

/// The engine: a [DownloadExecutor] that fetches the films itself, in the
/// isolate that it is called in.
///
/// What it decides stands elsewhere: `FilmQueue` says which film is next, and
/// `Patience` when one is tried again. Here is what acts: one [DownloadRun] for
/// each film at work, the timers, and what is told.
///
/// What is ordered for one film is done one after the other, and answered when
/// the film stands still and its files are closed. No film waits for another
/// one's orders.
final class EngineExecutor implements DownloadExecutor {
  EngineExecutor(
    this._folder, {
    required this._asker,
    required this._settings,
    required this._isInternetThere,
    this._limits = const EngineLimits(),
    this._hasNetwork = true,
    this._isAppThere = true,
    this._givenUp = const {},
    this._onNames,
    this._onNeed,
    this._onFault,
  }) : _queue = FilmQueue(
         filmsAtOnce: _settings.filmsAtOnce,
         waitMost: _limits.siteWaitMost,
       );

  final EngineFolder _folder;
  final Asker _asker;
  final EngineLimits _limits;
  final FilmQueue _queue;
  ExecutorSettings _settings;

  /// Whether anybody at all can be reached. It is asked when a site can't be.
  final Future<bool> Function() _isInternetThere;

  /// The films at which the engine has died too often. They have failed.
  final Set<String> _givenUp;

  /// Hears of another setting for looking up names.
  final void Function(ExecutorSettings settings)? _onNames;

  /// Hears what there is to do, each time that this changes.
  final void Function(EngineNeed need)? _onNeed;

  /// Hears of each error that nobody has thought of, as [faultOf] tells it.
  final void Function(String fault)? _onFault;

  final StreamController<ExecutorEvent> _events = StreamController.broadcast();
  final Map<String, _Film> _films = {};

  /// Those whose files a newer app has written. Nothing happens to them.
  final Map<String, ExecutorState> _unknown = {};
  final Map<String, Future<void>> _turns = {};

  /// When the last line was closed over which each site gave a film.
  final Map<String, DateTime> _closedAt = {};
  final NoInternet _noInternet = NoInternet();

  /// For the parts of all streams.
  late final AheadRoom _room = AheadRoom(
    () => _settings.aheadBytes ?? _limits.aheadBytes,
  );

  /// Where everything of the engine's own happens. A film runs in a zone of its
  /// own, and what follows from its steps must not.
  final Zone _zone = Zone.current;

  bool _isOpen = false;
  bool _hasNetwork;

  /// Whether the app has been there since this engine began.
  bool _isAppThere;
  bool _isWanted = false;
  EngineNeed? _lastNeed;

  /// How many are being handed over at this moment.
  int _adding = 0;
  Timer? _wake;
  Timer? _ticker;

  /// Runs while a film that is being watched needs the line ([makeWay]).
  Timer? _way;

  /// Runs after that, until all may load again.
  Timer? _back;
  final StreamController<bool> _madeWay = StreamController.broadcast();
  bool _hasMadeWay = false;
  Future<bool>? _looking;

  @override
  Stream<ExecutorEvent> get events => _events.stream;

  @override
  Future<Map<String, ExecutorState>> attach() async {
    if (!_isOpen) {
      if (await _folder.take() == FolderHold.inUse) throw const ExecutorInUse();
      try {
        final waits = await _folder.waits();
        _noInternet.know(
          since: waits.noInternetSince,
          last: waits.noInternetLast,
        );
        for (final known in await _folder.all()) {
          await _takeUp(known, waits.tries[known.id]);
        }
        _queue.know(waits.sites, now: clock.now());
        // It counts once. After a kill the journals know better.
        if (!waits.isEmpty) await _noteWaits(const EngineWaits());
      } on Object {
        // Or nobody could attach to the folder again.
        _films.clear();
        _unknown.clear();
        await _folder.letGo();
        rethrow;
      }
      _isOpen = true;
      for (final film in _films.values) {
        final isGivenUp =
            _givenUp.contains(film.id) || film.begun >= _limits.begunMost * 2;
        if (film.isToGoOn && isGivenUp) {
          _ended(film, const FilmStopped(StopReason.other));
        }
      }
      // Whoever has attached hears first what there is.
      Timer.run(_look);
    }
    return {
      ..._unknown,
      for (final MapEntry(key: id, value: film) in _films.entries)
        id: film.state,
    };
  }

  /// Takes up a download, and first does what the app has left for it: it was
  /// ordered while there was no engine.
  Future<void> _takeUp(KnownDownload known, int? tries) async {
    final id = known.id;
    var isToGoOn = false;
    try {
      final left = await _folder.leftOrder(id);
      isToGoOn = left == null;
      switch (left) {
        case null:
          break;
        case LeftOrder.cancelled:
          // A film that has its name already stays, until the app says what is
          // to become of it.
          if (await Part.remove(_folder, id) == null) return;
        case LeftOrder.paused:
          await _folder.changeJournal(
            id,
            (it) => it.isToGoOn ? it.paused() : it,
          );
          await _dropPause(id);
      }
    } on DiskException {
      // The next engine tries again. In this one it doesn't go on all the same.
    }
    _remember(
      isToGoOn ? known : await _folder.known(id),
      tries,
      isToGoOn: isToGoOn,
    );
  }

  /// Knows what a download left when the engine ended. One whose recipe can't be
  /// read isn't known here: it is handed over once more, and is then right.
  void _remember(KnownDownload known, int? tries, {required bool isToGoOn}) {
    final id = known.id;
    if (known.recipe is FileNewer || known.journal is FileNewer) {
      _unknown[id] = const StateStopped(StopReason.other);
      return;
    }
    if (known.recipe case FileFound(value: final recipe)) {
      final journal = switch (known.journal) {
        FileFound(:final value) => value,
        _ => const Journal(),
      };
      final film = _films[id] = _filmOf(
        recipe,
        tries == null ? journal : journal.withTries(tries),
      );
      if (!film.isToGoOn) return;
      if (!isToGoOn) {
        film.state = StatePaused(
          PausedBy.order,
          bytes: film.bytes,
          total: film.total,
          isSizeGuess: film.isSizeGuess,
        );
      } else if (film.begun >= _limits.begunMost && !_isAppThere) {
        film.state = StateWaiting(
          WaitReason.app,
          bytes: film.bytes,
          total: film.total,
          isSizeGuess: film.isSizeGuess,
        );
      } else {
        _enqueue(film, when: journal.next);
      }
    }
  }

  _Film _filmOf(Recipe recipe, Journal journal) {
    final bytes = journal.have.bytes;
    final isStream =
        recipe.isStream ||
        journal.stream != null && journal.link == recipe.linkMark;
    // How large a stream was about says nothing of a film in its place.
    final guess = isStream && journal.size == null
        ? journal.stream?.total
        : null;
    final total = journal.size ?? guess ?? recipe.size;
    final isSizeGuess = guess != null;
    return _Film(
      recipe,
      patience: Patience(
        limits: _limits,
        tries: journal.tries,
        noInternet: _noInternet,
      ),
      speed: Speed(over: _limits.speedOver),
      begun: journal.begun,
      isStream: isStream,
      bytes: bytes,
      total: total,
      isSizeGuess: isSizeGuess,
      state: switch (journal.phase) {
        JournalPhase.going => StateQueued(
          bytes: bytes,
          total: total,
          isSizeGuess: isSizeGuess,
        ),
        JournalPhase.waiting => StateWaiting(
          journal.waitsFor!,
          bytes: bytes,
          total: total,
          isSizeGuess: isSizeGuess,
        ),
        JournalPhase.paused => StatePaused(
          journal.pausedBy!,
          bytes: bytes,
          total: total,
          isSizeGuess: isSizeGuess,
        ),
        JournalPhase.stopped => StateStopped(
          journal.stoppedBy!,
          bytes: bytes,
          total: total,
          isSizeGuess: isSizeGuess,
        ),
        JournalPhase.done => StateDone(journal.file!, size: journal.size!),
      },
    );
  }

  // -- Orders ----------------------------------------------------------------

  @override
  Future<void> add(DownloadOrder order) => _inTurn(order.id, () async {
    _adding++;
    _tellOfNeed();
    try {
      await _add(order);
    } finally {
      _adding--;
      // When it went wrong, the place of the one that was halted for it is free
      // all the same.
      _look();
    }
  });

  Future<void> _add(DownloadOrder order) async {
    final DownloadOrder(:id, :recipe) = order;
    // It is newer than whatever was left for it.
    await _folder.takeBackOrders(id);
    final old = _films[id];
    if (old != null && old.isToGoOn && old.recipe == recipe) {
      return _tell(id, old.state);
    }
    if (old != null) {
      await _halt(old);
      // Nothing runs any more. When the disk refuses what follows, the same
      // order comes again, and must not be answered with what was.
      _films.remove(id);
    }
    var known = await _folder.known(id);
    if (known.recipe is FileNewer || known.journal is FileNewer) {
      return _tell(id, _unknown[id] = const StateStopped(StopReason.other));
    }
    _unknown.remove(id);
    if (known.part case final part? when part != recipe.part) {
      // It goes elsewhere now. What is at the old place would stay for good, but
      // for a film.
      try {
        await Part.remove(_folder, id);
      } on DiskException {
        // Its drive is off, or can only be read by now, and that is why it goes
        // elsewhere. What is there goes once the drive is swept. Only what may be
        // a film already has to wait for it.
        if (known.journal case FileFound(value: Journal(file: _?))) rethrow;
        if (known.recipe case FileFound(value: Recipe(:final place))) {
          await _folder.noteAway(id, place.folder);
        }
      }
      await _folder.forget(id);
      known = await _folder.known(id);
    }
    if (order.list case final list?) {
      await _folder.writeMadeUpList(id, list, link: recipe.linkMark);
    }
    if (order.words case final words?) await _folder.writeName(id, words.name);
    await _folder.writeRecipe(recipe);
    var journal = switch (known.journal) {
      FileFound(:final value) => value,
      _ => const Journal(),
    };
    final isStarted =
        known.journal is! FileFound ||
        journal.phase != JournalPhase.going &&
            journal.phase != JournalPhase.waiting;
    if (isStarted && _way == null && _back != null) _letOneBeside();
    if (journal.phase case JournalPhase.paused || JournalPhase.stopped) {
      // The person has started it: it counts from the beginning, and what it
      // waited for is over.
      Journal afresh(Journal journal) =>
          journal.withTries(0).withRestarts(0).withBegun(0).going();
      journal = afresh(journal);
      await _folder.changeJournal(id, afresh);
    }
    final film = _films[id] = _filmOf(recipe, journal);
    if (old != null && old.recipe.address == recipe.address) {
      film
        ..wantsOne = old.wantsOne
        ..lines = old.lines;
    }
    if (!film.isToGoOn) {
      // Its journal says that it is done. The run finds out whether it still is.
      film.state = film.queued;
    }
    _enqueue(film, when: journal.next);
    if (isStarted) _queue.askNow(id);
    _say(film, film.state);
  }

  /// Pauses it, and says that it was paused [by] somebody else than the app.
  @override
  Future<void> pause(String id, {PausedBy by = PausedBy.order}) =>
      _pause(id, by);

  /// Pauses all that is to go on. It ends when nothing runs any more, and none
  /// of them gets the place of another one meanwhile.
  Future<void> pauseAll(PausedBy by) => Future.wait([
    for (final film in _films.values)
      if (film.isToGoOn) _pause(film.id, by),
  ]);

  Future<void> _pause(String id, PausedBy by) => _inTurn(id, () async {
    final film = _films[id];
    // What has ended can't be paused any more.
    if (film == null || !film.isToGoOn) return _dropPause(id);
    film.pausing = by;
    final end = await _halt(film);
    film.pausing = null;
    switch (end) {
      case FilmDone() || FilmStopped():
        // It came to its end in that moment.
        _ended(film, end!);
      case _:
        await _note(id, (journal) => journal.paused(by));
        _say(
          film,
          StatePaused(
            by,
            bytes: film.bytes,
            total: film.total,
            isSizeGuess: film.isSizeGuess,
          ),
        );
    }
    await _dropPause(id);
    _look();
  });

  /// The next engine need not pause [id] any more, when its journal says that it
  /// stands still. Who pauses it hasn't cancelled it.
  Future<void> _dropPause(String id) async {
    if (!isDownloadId(id)) return;
    try {
      final KnownDownload(:journal) = await _folder.known(id);
      if (journal case FileFound(:final value) when !value.isToGoOn) {
        await _folder.takeBackOrders(id);
      }
    } on DiskException {
      // It finds the same once more.
    }
  }

  @override
  Future<void> remove(String id) => _inTurn(id, () async {
    // One of v2's can have an id that no download here can have.
    if (!isDownloadId(id)) return;
    final film = _films[id];
    await _letGo(id);
    final there = await Part.remove(_folder, id);
    if (there == null) return;
    // It lies under its own name, perhaps since this very moment. Only whoever
    // ordered it may delete it, and has to know where it is.
    final done = StateDone(there.path, size: there.size);
    if (film == null) return _tell(id, done);
    _films[id] = film;
    _say(film, done);
  });

  @override
  Future<void> forget(String id) => _inTurn(id, () async {
    if (!isDownloadId(id)) return;
    await _letGo(id);
    await _folder.forget(id);
  });

  /// Stops the film [id], and knows nothing of it any more.
  Future<void> _letGo(String id) async {
    if (_films[id] case final film?) {
      await _halt(film);
      _films.remove(id);
    }
    _unknown.remove(id);
    _look();
  }

  @override
  void configure(ExecutorSettings settings) {
    _settings = settings;
    _queue.filmsAtOnce = _isHoldingBack
        ? math.min(_queue.filmsAtOnce, settings.filmsAtOnce)
        : settings.filmsAtOnce;
    _room.wake();
    _onNames?.call(settings);
    _look();
  }

  @override
  void network({required bool isThere}) {
    _hasNetwork = isThere;
    if (!isThere) return _tellOfNeed();
    _queue.hurry([
      for (final film in _films.values)
        if (film.state case StateWaiting(reason: WaitReason.noNetwork)) film.id,
    ]);
    _look();
    // The lines of the network before can hang for minutes without an error.
    final now = {
      for (final run in _films.values.map((film) => film.run).nonNulls)
        if (!run.isAside) run: run.received,
    };
    Timer(_limits.otherNetworkQuiet, () {
      for (final MapEntry(key: run, value: received) in now.entries) {
        final isStill = _films.values.any((film) => film.run == run);
        // It goes on at once, and no try counts.
        if (isStill && !run.isAside && run.received == received) {
          run.stop().ignore();
        }
      }
    });
  }

  /// The app is there. What waited for it is tried once more.
  void appIsThere() {
    if (_isAppThere) return;
    _isAppThere = true;
    for (final film in _films.values) {
      if (!film.waitsForApp) continue;
      _enqueue(film);
      _say(film, film.queued);
    }
    _look();
  }

  /// Whoever ends this engine hears of it before the order does.
  @override
  void expects({required bool more, bool isSearching = true}) {}

  @override
  void ticks({required bool wanted}) {
    if (wanted && !_isWanted) {
      // What was counted before nobody looked says nothing of now.
      for (final film in _films.values) {
        film.speed.forget();
      }
    }
    _isWanted = wanted;
    _tickWhenWanted();
  }

  @override
  Stream<bool> get madeWay => _madeWay.stream;

  @override
  void makeWay({required bool wanted}) {
    if (!_isOpen) return;
    if (!wanted) {
      if (_way != null) _comeBack();
      return;
    }
    _way?.cancel();
    _way = Timer(_limits.makesWayFor, _comeBack);
    _back?.cancel();
    _back = null;
    _queue.filmsAtOnce = 0;
    for (final id in _queue.atWork) {
      _stepAside(_films[id]!);
    }
    _look();
  }

  /// Whether not all that could load may.
  bool get _isHoldingBack => _way != null || _back != null;

  /// Lets [film] leave its line, unless it would lose what it has. It keeps its
  /// place.
  void _stepAside(_Film film) {
    if (film.isHalting || film.isAside) return;
    if (!(film.run?.canStepAside ?? true)) return;
    film
      ..isAside = true
      ..speed.forget()
      ..growsSince = null;
    if (film.run case final run?) {
      if (run.isArriving) _closedAt[film.recipe.site] = clock.now();
      run.stepAside();
      if (run.hasPart) film.took(run);
    }
    _say(film, film.queued);
  }

  /// The film that is being watched has enough, or nobody says any more that it
  /// hasn't.
  void _comeBack() {
    _way?.cancel();
    _way = null;
    _letOneMore();
  }

  /// Lets one more film load, first of those that have left their line for it,
  /// and the next one after a while.
  void _letOneMore() {
    _back = null;
    final aside = _films.values.where((film) => film.isAside).toList()
      ..sort((a, b) => a.recipe.added.compareTo(b.recipe.added));
    if (aside.firstOrNull case final film?) {
      _goOn(film);
    } else {
      _letOneBeside();
    }
    if (aside.length > 1 || _queue.filmsAtOnce < _settings.filmsAtOnce) {
      _back = Timer(_limits.comesBackEvery, _letOneMore);
    }
    _look();
  }

  /// Has room for one more beside those that have a place, as far as the person
  /// lets so many load at once. A film that is started while the others still
  /// come back doesn't wait for these. The oldest that may start has the place,
  /// as always in the queue. An order doesn't say who gave it, so one that the
  /// app itself has found a new link for counts as started too.
  void _letOneBeside() => _queue.filmsAtOnce = math.min(
    _settings.filmsAtOnce,
    math.max(_queue.filmsAtOnce, _queue.atWork.length) + 1,
  );

  void _goOn(_Film film) {
    film.isAside = false;
    final run = film.run;
    if (run != null && film.hasGrown) film.growsSince = clock.now();
    _say(
      film,
      run != null && film.hasGrown
          ? StateRunning(
              bytes: run.bytes,
              total: run.total,
              isSizeGuess: run.isSizeGuess,
            )
          : StateStarting(
              bytes: film.bytes,
              total: film.total,
              isSizeGuess: film.isSizeGuess,
            ),
    );
    run?.goOn();
  }

  void _tellOfWay() {
    final hasMadeWay =
        _way != null && _films.values.any((film) => film.isAside);
    if (hasMadeWay == _hasMadeWay) return;
    _hasMadeWay = hasMadeWay;
    _madeWay.add(hasMadeWay);
  }

  @override
  Future<void> close() async {
    if (!_isOpen) return;
    _isOpen = false;
    _wake?.cancel();
    _ticker?.cancel();
    _way?.cancel();
    _back?.cancel();
    await Future.wait([for (final film in _films.values) _halt(film)]);
    await Future.wait([..._turns.values]);
    await _noteWaits(
      EngineWaits(
        sites: _queue.sitesAt(clock.now()),
        tries: {
          for (final film in _films.values)
            if (film.isToGoOn && film.patience.tries > 0)
              film.id: film.patience.tries,
        },
        noInternetSince: _noInternet.since,
        noInternetLast: _noInternet.last,
      ),
    );
    await _folder.letGo();
    await _events.close();
    await _madeWay.close();
  }

  // -- What runs -------------------------------------------------------------

  void _enqueue(_Film film, {DateTime? when, bool waitsForWord = false}) =>
      _queue.put(
        film.id,
        added: film.recipe.added,
        site: film.recipe.site,
        when: when,
        waitsForWord: waitsForWord,
      );

  /// Starts what can start now, and looks again when that can change by itself.
  void _look() {
    if (!_isOpen) return;
    final now = clock.now();
    for (var id = _queue.take(now); id != null; id = _queue.take(now)) {
      _work(_films[id]!).ignore();
    }
    for (final film in _films.values) {
      // What it waited for is over, and now it waits for a place.
      if (film.state is StateWaiting &&
          !film.waitsForApp &&
          !_queue.isHeld(film.id, now)) {
        _say(film, film.queued);
      }
    }
    _wake?.cancel();
    _wake = switch (_queue.wakeAt(now)) {
      null => null,
      final at => Timer(
        at.difference(now) + const Duration(milliseconds: 1),
        _look,
      ),
    };
    _tellOfWay();
    _tellOfNeed();
  }

  /// Runs [film] until it ends, however that is, and does what follows.
  Future<void> _work(_Film film) async {
    final order = film.order;
    if (film.state is! StateRunning && !film.isAside) {
      _say(
        film,
        StateStarting(
          bytes: film.bytes,
          total: film.total,
          isSizeGuess: film.isSizeGuess,
        ),
      );
    }
    // What was noted of it last is on its way to the disk, and nobody else may
    // write its journal meanwhile.
    for (var turn = _turns[film.id]; turn != null; turn = _turns[film.id]) {
      await turn;
      if (order != film.order) return;
    }
    final still = Completer<void>();
    film.still = still.future;
    DownloadRun run;
    FilmEnd? end;
    var next = film.isStream ? _streamRun(film) : _filmRun(film);
    while (true) {
      run = film.run = next;
      film.hasGrown = false;
      if (film.isAside) run.stepAside();
      end = await _guarded(run);
      if (run.isArriving) _closedAt[film.recipe.site] = clock.now();
      if (end case FilmIsWhole(isMadeUp: false) when film.recipe.isStream) {
        // Its link was known to be a stream, and has something else now. A list
        // that an extension has written says each time what it said at first.
        end = const FilmStopped(StopReason.refused);
      }
      if (order != film.order) break;
      if (end is FilmIsStream) {
        film.isStream = true;
        next = _streamRun(film);
      } else if (end case FilmIsWhole(:final link, :final cookies)) {
        film.isStream = false;
        next = _filmRun(film, link: link, cookies: cookies);
      } else {
        break;
      }
    }
    film
      ..run = null
      ..end = end
      ..hasReached = run.hasReached;
    if (run.hasPart) {
      if (run.bytes > film.bytes) film.surprises = 0;
      film.took(run);
    }
    still.complete();
    // Whoever has given an order meanwhile does what follows itself.
    if (order != film.order) return;
    // A stream counts its lines itself ([_Film.lines]), and what it says of a
    // refusal is what one line alone was told.
    final fell = run is FilmRun && run.wantsOne && !film.wantsOne;
    if (fell) film.wantsOne = true;
    try {
      await _follow(film, end, fell: fell);
    } on Object catch (error, trace) {
      _onFault?.call(faultOf(error, trace));
      // It must not keep its place for ever.
      if (order == film.order) {
        _ended(film, const FilmStopped(StopReason.other));
        _look();
      }
    }
  }

  /// The run that fetches what the link of [film] leads to as it is, or what a
  /// list has led to: another [link].
  FilmRun _filmRun(_Film film, {SiteLink? link, SiteCookies? cookies}) =>
      FilmRun(
        _folder,
        film.recipe,
        asker: _asker,
        link: link,
        cookies: cookies,
        limits: _limits,
        isInCompany: () => _isInCompany(film),
        mayOpen: () => _mayOpen(film),
        onStep: _stepsOf(film),
        closing: (journal, end) => _closing(film, journal, end),
      );

  StreamRun _streamRun(_Film film) => StreamRun(
    _folder,
    film.recipe,
    asker: _asker,
    room: _room,
    lines: film.lines,
    limits: _limits,
    isInCompany: () => _isInCompany(film),
    mayOpen: () => _mayOpen(film),
    onStep: _stepsOf(film),
    closing: (journal, end) => _closing(film, journal, end),
  );

  void Function(FilmStep step) _stepsOf(_Film film) {
    final order = film.order;
    return (step) {
      if (order == film.order) _zone.run(() => _onStep(film, step));
    };
  }

  /// Runs in a zone of its own, so that a fault in it stops this film alone. Null
  /// when something happened that nobody has thought of.
  Future<FilmEnd?> _guarded(DownloadRun run) {
    final ended = Completer<FilmEnd?>();
    var isFaulty = false;
    runZonedGuarded(
      () async {
        FilmEnd? end;
        try {
          end = await run.run();
        } on Object catch (error, trace) {
          _onFault?.call(faultOf(error, trace));
          end = null;
        }
        // Nobody has ordered that pause: the fault has.
        ended.complete(isFaulty && end is FilmPaused ? null : end);
      },
      (error, trace) {
        _onFault?.call(faultOf(error, trace));
        // Something that nobody waited for. The run ends by itself now, once its
        // files are closed. Nothing here may wait for it: an error that crosses
        // from its zone into this one comes back here, and so without end.
        if (isFaulty) return;
        isFaulty = true;
        run.stop().ignore();
      },
    );
    return ended.future;
  }

  /// The other films of the site of [film] that run at this moment.
  Iterable<DownloadRun> _companyOf(_Film film) => _films.values
      .where((it) => it != film && it.recipe.site == film.recipe.site)
      .map((it) => it.run)
      .nonNulls
      .where((run) => !run.isAside);

  bool _hasCompany(_Film film) => _companyOf(film).isNotEmpty;

  bool _isInCompany(_Film film) =>
      _hasCompany(film) || _hadCompany(film.recipe.site);

  /// Whether a line to [site] was closed only just now. It may still count it.
  bool _hadCompany(String site) {
    final at = _closedAt[site];
    if (at == null) return false;
    final since = clock.now().difference(at);
    return !since.isNegative && since < _limits.companyLingers;
  }

  int _mayOpen(_Film film) {
    if (film.wantsOne) return 1;
    final others = _films.values
        .where((other) => other != film && !other.isAside)
        .fold(0, (sum, other) => sum + (other.run?.connections ?? 0));
    final left = _settings.connectionsInAll - others;
    return math.max(1, math.min(_settings.connections, left));
  }

  void _onStep(_Film film, FilmStep step) {
    switch (step) {
      case FilmStep.served:
        if (_queue.served(film.id)) {
          for (final id in _queue.waitingBeside(film.id)) {
            _films[id]!.patience.beginAnew();
          }
        }
        _look();
      case FilmStep.grows:
        film.hasGrown = true;
        if (film.isAside) return;
        // Only now is it known whether its site can go on in the middle.
        if (_way != null) {
          _stepAside(film);
          if (film.isAside) return _tellOfWay();
        }
        film.growsSince ??= clock.now();
        if (film.state is! StateRunning) {
          final run = film.run!;
          _say(
            film,
            StateRunning(
              bytes: run.bytes,
              total: run.total,
              isSizeGuess: run.isSizeGuess,
            ),
          );
        }
        _tickWhenWanted();
    }
  }

  /// What the journal says at the end of a run. What a film waits for, and how
  /// often it was tried, comes a moment later ([_follow]).
  Journal _closing(_Film film, Journal journal, FilmEnd end) => switch (end) {
    FilmDone() => journal,
    FilmStopped(:final reason) => journal.stopped(reason),
    FilmPaused() => switch (film.pausing) {
      null => journal.going(),
      final by => journal.paused(by),
    },
    FilmCut(:final further, :final ranges)
        when further > 0 && ranges != false =>
      journal.withTries(0).going(),
    FilmCut() ||
    FilmRefusedInCompany() ||
    FilmIsStream() ||
    FilmIsWhole() => journal.going(),
  };

  /// Does what follows the [end] of a run that nobody has ordered.
  Future<void> _follow(_Film film, FilmEnd? end, {required bool fell}) async {
    switch (end) {
      case null:
        if (++film.surprises >= _limits.surprisesMost) {
          _ended(film, const FilmStopped(StopReason.other));
        } else {
          _again(film, _limits.cutPause);
        }
      case FilmDone() || FilmStopped():
        _ended(film, end);
      case FilmPaused():
        // Its line belonged to another network.
        _again(film, Duration.zero);
      case FilmRefusedInCompany() when fell:
        // The company were its own connections. Now it has one.
        _again(film, _limits.cutPause);
      case FilmRefusedInCompany() when !_hasCompany(film):
        // The company has just left. A moment later it is a verdict.
        _again(film, _limits.companyLingers);
      case FilmRefusedInCompany():
        _queue.refusedInCompany(film.id);
        _waits(film, WaitReason.busy);
      case FilmCut():
        await _followCut(film, end);
      case FilmIsStream() || FilmIsWhole():
        throw StateError('Another run has taken over.');
    }
    _look();
  }

  Future<void> _followCut(_Film film, FilmCut end) async {
    final order = film.order;
    final network = await _networkFor(film, end);
    if (order != film.order) return;
    final now = clock.now();
    final isBeside =
        end.why.isTheSites && _companyOf(film).any((run) => run.isArriving);
    final next = film.patience.after(
      end.why,
      further: end.further,
      ranges: end.ranges,
      network: network,
      now: now,
      isBeside: isBeside,
    );
    switch (next) {
      case OnceMore(:final after):
        _again(film, after);
      case WaitsFor(:final reason, :final after?, isTheSites: true):
        final until = now.add(after);
        _siteIsBusy(film, until: until, now: now, isBeside: isBeside);
        _waits(film, reason, until: until);
      case WaitsFor(:final reason, :final after):
        final until = after == null ? null : now.add(after);
        _enqueue(film, when: until, waitsForWord: until == null);
        _waits(film, reason, until: until);
      case GivesUp():
        if (end.why.isTheSites) {
          _siteIsBusy(film, until: now.add(_limits.busyWaits.last), now: now);
        }
        _ended(film, const FilmStopped(StopReason.busy));
    }
  }

  /// The site of [film] is busy, and for its other films too: those that wait
  /// have been tried with this one, but not when it was giving another one.
  void _siteIsBusy(
    _Film film, {
    required DateTime until,
    required DateTime now,
    bool isBeside = false,
  }) {
    final isNews = _queue.siteIsBusy(
      film.id,
      until: until,
      now: now,
      isBeside: isBeside,
    );
    if (!isNews || isBeside) return;
    for (final id in _queue.waitingBeside(film.id)) {
      final other = _films[id]!;
      if (other.patience.siteWasBusy()) {
        _ended(other, const FilmStopped(StopReason.busy));
      }
    }
  }

  /// Whose fault it is that the site of [film] couldn't be asked.
  Future<NetworkLook> _networkFor(_Film film, FilmCut end) async {
    final wasReached = switch (end.why.why) {
      TryAgainReason.busy || TryAgainReason.notUnderstood => true,
      TryAgainReason.unreachable ||
      TryAgainReason.cut ||
      TryAgainReason.signIn => false,
    };
    if (wasReached) return NetworkLook.there;
    if (!_hasNetwork) return NetworkLook.none;
    if (end.further > 0 && film.hasReached) return NetworkLook.there;
    final isAnother = _films.values.any(
      (other) =>
          other != film && !other.isAside && (other.run?.hasReached ?? false),
    );
    if (isAnother) return NetworkLook.there;
    // Several that fail together ask once.
    final looking = _looking ??= _isInternetThere().whenComplete(
      () => _looking = null,
    );
    return await looking ? NetworkLook.there : NetworkLook.withoutInternet;
  }

  /// Lets [film] go on [after] a moment. It keeps its place, and looks as if
  /// nothing had happened.
  void _again(_Film film, Duration after) {
    final order = film.order;
    film.again?.cancel();
    film.again = Timer(after, () {
      if (_isOpen && order == film.order) _work(film).ignore();
    });
  }

  void _waits(_Film film, WaitReason reason, {DateTime? until}) {
    film
      ..isAside = false
      ..restNumbers();
    final order = film.order;
    _say(
      film,
      StateWaiting(
        reason,
        bytes: film.bytes,
        total: film.total,
        isSizeGuess: film.isSizeGuess,
      ),
    );
    _inTurn(film.id, () async {
      if (order != film.order) return;
      await _note(
        film.id,
        (journal) =>
            journal.withTries(film.patience.tries).waiting(reason, next: until),
      );
    }).ignore();
  }

  /// That [film] doesn't go on by itself.
  void _ended(_Film film, FilmEnd end) {
    film
      ..isAside = false
      ..restNumbers();
    _queue.leave(film.id);
    switch (end) {
      case FilmDone(:final path, :final size):
        _say(film, StateDone(path, size: size));
      case FilmStopped(:final reason):
        final order = film.order;
        _say(
          film,
          StateStopped(
            reason,
            bytes: film.bytes,
            total: film.total,
            isSizeGuess: film.isSizeGuess,
          ),
        );
        // Mostly the run has said it, but not of one that was only waiting.
        _inTurn(film.id, () async {
          if (order != film.order) return;
          await _note(film.id, (journal) => journal.stopped(reason));
        }).ignore();
      case _:
        throw StateError('That is no end.');
    }
  }

  /// Stops [film] in whatever it does, and gives the end of the run that was
  /// still going. Its files are closed then, it has no place any more, and
  /// nothing follows by itself.
  Future<FilmEnd?> _halt(_Film film) async {
    film
      ..order = film.order + 1
      ..isHalting = true
      ..isAside = false
      ..again?.cancel()
      ..restNumbers();
    final run = film.run;
    if (run != null) {
      run.stop().ignore();
      await film.still;
    }
    _queue.leave(film.id);
    film.isHalting = false;
    return run == null ? null : film.end;
  }

  Future<void> _noteWaits(EngineWaits waits) async {
    try {
      await _folder.noteWaits(waits);
    } on DiskException {
      // A site is asked once more than it had to be.
    }
  }

  Future<void> _note(
    String id,
    Journal Function(Journal journal) change,
  ) async {
    try {
      await _folder.changeJournal(
        id,
        (journal) =>
            journal.phase == JournalPhase.done ? journal : change(journal),
      );
    } on DiskException {
      // The engine's own folder can't be written at the moment. After a kill
      // the film would go on, and the app says what it wants then.
    }
  }

  /// Does [work] for the film [id] when what was ordered for it before is done.
  ///
  /// Whoever gave the order has heard all that was told of it when this ends: a
  /// stream tells a moment after something was put into it, and the end of a
  /// future would overtake that.
  Future<void> _inTurn(String id, Future<void> Function() work) async {
    if (!_isOpen) throw StateError('The engine is not attached.');
    final before = _turns[id];
    final done = Completer<void>();
    final turn = _turns[id] = done.future;
    try {
      await before;
      await work();
    } finally {
      if (identical(_turns[id], turn)) _turns.remove(id)?.ignore();
      done.complete();
    }
    await Future<void>.delayed(Duration.zero);
  }

  // -- What is told ----------------------------------------------------------

  void _say(_Film film, ExecutorState state, {bool isTick = false}) {
    film.state = state;
    _tell(film.id, state, isTick: isTick);
    if (!isTick) _tickWhenWanted();
  }

  void _tell(String id, ExecutorState state, {bool isTick = false}) {
    if (_events.isClosed) return;
    _events.add(ExecutorEvent(id, state, isTick: isTick));
  }

  void _tellOfNeed() {
    if (!_isOpen) return;
    final need = _need;
    if (need == _lastNeed) return;
    _lastNeed = need;
    _onNeed?.call(need);
  }

  EngineNeed get _need {
    if (_adding > 0) return const AtWork();
    final left = _films.values.where(
      (film) => film.isToGoOn && !film.waitsForApp,
    );
    if (left.isEmpty) return const NothingLeft();
    if (_queue.atWork.isNotEmpty) return const AtWork();
    // What has a time would find no network then.
    if (!_hasNetwork) return const AllWait(forNetwork: true);
    // Those that are held back start by themselves.
    if (_isHoldingBack) return const AtWork();
    final until = _queue.wakeAt(clock.now());
    final isForNetwork = left.any(
      (film) => switch (film.state) {
        StateWaiting(reason: WaitReason.noNetwork) => true,
        _ => false,
      },
    );
    // One that nothing would wake must not be left alone.
    if (until == null && !isForNetwork) return const AtWork();
    return AllWait(until: until, forNetwork: isForNetwork);
  }

  /// One timer for all films, and only while somebody looks and something runs.
  void _tickWhenWanted() {
    final isNeeded =
        _isOpen &&
        _isWanted &&
        _films.values.any((film) => film.state is StateRunning);
    if (!isNeeded) {
      _ticker?.cancel();
      _ticker = null;
    } else {
      _ticker ??= Timer.periodic(_limits.tickEvery, (_) => _tick());
    }
  }

  void _tick() {
    final now = clock.now();
    for (final film in _films.values) {
      if (film.state is! StateRunning) continue;
      // Its line was cut, and the next one comes in a moment or in a minute
      // ([_again]). Until that has opened the part nothing arrives, and the speed
      // falls.
      final (have, total, isSizeGuess) = switch (film.run) {
        final run? when run.hasPart => (run.bytes, run.total, run.isSizeGuess),
        _ => (film.bytes, film.total, film.isSizeGuess),
      };
      // What is being compared is in the part and in the hand.
      final bytes = total == null ? have : math.min(have, total);
      final speed = (film.speed..saw(bytes, now)).perSecond;
      final since = film.growsSince;
      final canTell =
          total != null &&
          speed != null &&
          speed > 0 &&
          since != null &&
          now.difference(since) >= _limits.timeLeftAfter;
      final state = StateRunning(
        bytes: bytes,
        total: total,
        isSizeGuess: isSizeGuess,
        speed: speed,
        timeLeft: canTell
            ? Duration(seconds: ((total - bytes) / speed).ceil())
            : null,
      );
      if (state != film.state) _say(film, state, isTick: true);
    }
  }
}

final class _Film {
  _Film(
    this.recipe, {
    required this.patience,
    required this.speed,
    required this.begun,
    required this.isStream,
    required this.bytes,
    required this.total,
    required this.isSizeGuess,
    required this.state,
  });

  final Recipe recipe;
  final Patience patience;
  final Speed speed;

  /// How often the process had ended with it when this engine began.
  final int begun;

  /// Whether its link leads to lists, as far as anybody knows.
  bool isStream;

  /// How much is there and how much there is, as of the end of its last run.
  int bytes;
  int? total;
  bool isSizeGuess;

  /// What was told of it last.
  ExecutorState state;

  /// Goes up with each order. What was begun before that has nothing more to say.
  int order = 0;

  DownloadRun? run;
  Timer? again;

  /// Ends when the files of its [run] are closed.
  Future<void> still = Future.value();

  /// How its last run ended, null when that was a fault.
  FilmEnd? end;

  /// Who is pausing it, while its run ends for that.
  PausedBy? pausing;

  /// Whether its site gives it to one connection only.
  bool wantsOne = false;

  /// How many its site gives it when it is a stream. That can change.
  LinesGiven lines = LinesGiven();

  /// How often it ended with an error that nobody has thought of since it last
  /// got further.
  int surprises = 0;

  /// Since when it has been arriving.
  DateTime? growsSince;

  /// Whether its [run] has brought something new.
  bool hasGrown = false;

  /// Whether it has left the line to a film that is being watched. It has its
  /// place all the same.
  bool isAside = false;

  /// Whether it is being stopped. Until its files are closed it has its place,
  /// but it leaves nothing for anybody any more.
  bool isHalting = false;

  /// Whether the site had been reached when its last run ended
  /// ([DownloadRun.hasReached]).
  bool hasReached = false;

  String get id => recipe.id;

  /// Whether it goes on by itself.
  bool get isToGoOn => switch (state) {
    StateQueued() ||
    StateStarting() ||
    StateRunning() ||
    StateWaiting() => true,
    StatePaused() || StateCancelled() || StateDone() || StateStopped() => false,
  };

  /// Whether only the app lets it go on.
  bool get waitsForApp => switch (state) {
    StateWaiting(reason: WaitReason.app) => true,
    _ => false,
  };

  /// What it says while it waits for a place.
  StateQueued get queued =>
      StateQueued(bytes: bytes, total: total, isSizeGuess: isSizeGuess);

  /// Takes the numbers of a [run] that has ended.
  void took(DownloadRun run) {
    bytes = run.bytes;
    if (run.total case final known?) {
      total = known;
      isSizeGuess = run.isSizeGuess;
    }
  }

  void restNumbers() {
    speed.forget();
    growsSince = null;
  }
}
