/// iOS's two executors behind one port (plan 5D, 5D-R12): the system's own
/// downloader for films, and our engine for streams.
library;

import 'dart:async';
import 'dart:io' show Directory;

import 'package:sky_downloads/sky_downloads.dart';
import 'package:skystream/common/downloads/package_executor.dart'
    show SystemCancel, SystemProgress, underDocuments;

/// Shares the downloads out between the system, which goes on while the app
/// sleeps but knows only whole files, and our own engine, which can put a stream
/// together but stands still with the app.
///
/// **What one of the two has, it keeps.** Both write the same part, so the other
/// one gets a download only with a link that needs it, and not before the first
/// one has given it up. A link can look like a film's and lead to a list: then
/// the system finds that out, and our engine gets it without a word to anybody.
/// The other way round, a stream that gets a link of which nobody knows yet where
/// it leads stays with our engine, and so does what is there of it, until the
/// link has shown a film. That one goes to the system.
///
/// A stream is shown in the system's own progress like a film
/// ([SystemProgress]). Where the system has that, the app isn't put to sleep as
/// long as it moves, and the stream goes on too.
final class SharedExecutor implements DownloadExecutor {
  /// [systemFolder] is where the recipes of what the [system] has stand, and
  /// [streamFolder] our engine's. That one is there once a stream was saved:
  /// [makeStreamFolder] makes it, or prepares the one that is there.
  SharedExecutor({
    required this._system,
    required this._streams,
    required String systemFolder,
    required String streamFolder,
    required this._documents,
    this._makeStreamFolder,
    this._wordsOf,
    this._progress,
    this._onFault,
  }) : _systemFolder = EngineFolder(const RealDisk(), systemFolder),
       _streamFolder = EngineFolder(const RealDisk(), streamFolder);

  final DownloadExecutor _system;
  final IsolateExecutor _streams;
  final EngineFolder _systemFolder;
  final EngineFolder _streamFolder;

  /// The app's documents, where all films lie.
  final String _documents;
  final Future<void> Function()? _makeStreamFolder;

  /// What the system's progress says of a download.
  final Future<OrderWords?> Function(String id)? _wordsOf;
  final SystemProgress? _progress;

  /// Hears what went wrong here, without a word of a film or a link.
  final void Function(String fault)? _onFault;

  /// Whoever has given an order has heard all that was told of it when it ends,
  /// so what the two say is passed on at once.
  final StreamController<ExecutorEvent> _events = StreamController.broadcast(
    sync: true,
  );
  final List<StreamSubscription<void>> _heard = [];
  final Map<String, Future<void>> _turns = {};

  /// Who has each download.
  final Map<String, _Side> _where = {};

  /// The link of each stream ([Recipe.linkMark]).
  final Map<String, String> _links = {};

  /// The orders of our engine whose link nobody has read yet, and what it has
  /// last said of each download.
  final Map<String, DownloadOrder> _unread = {};
  final Map<String, ExecutorState> _said = {};

  /// Those that change hands: what is still said of them counts no more.
  final Set<String> _changing = {};

  /// Those of the system that have brought a list in place of a film. Our engine
  /// gets each, unless something else is ordered for it before.
  final Set<String> _lists = {};

  /// What the system has said while our engine was still beginning.
  Map<String, ExecutorState>? _starting;

  bool _hasStreams = false;
  Future<void>? _preparing;
  bool _hasNetwork = true;
  bool _isWanted = false;

  @override
  Stream<ExecutorEvent> get events => _events.stream;

  @override
  Future<Map<String, ExecutorState>> attach() async {
    if (_heard.isEmpty) {
      _heard
        ..add(_system.events.listen(_onSystem))
        ..add(_streams.events.listen(_onStreams));
      if (_progress case final progress?) {
        _heard.add(progress.cancelled.listen(_onCancel));
      }
    }
    final known = _starting = <String, ExecutorState>{};
    try {
      final films = await _system.attach();
      for (final MapEntry(key: id, value: state) in films.entries) {
        _where[id] ??= _Side.system;
        known.putIfAbsent(id, () => state);
      }
      await _attachStreams(known);
    } finally {
      _starting = null;
    }
    for (final id in [..._unread.keys]) {
      if (known[id] case final state?) _sawUnread(id, state);
    }
    for (final MapEntry(key: id, value: state) in known.entries.toList()) {
      if (_where[id] != _Side.system || !_isList(state)) continue;
      // The app has ended before our engine got it.
      known[id] = const StateQueued();
      _lists.add(id);
      Timer.run(() => _handOver(id));
    }
    return known;
  }

  /// Adds what our engine has to those that are [known]. When it can't begin,
  /// the system's films go on all the same: whoever orders a stream then hears
  /// why.
  Future<void> _attachStreams(Map<String, ExecutorState> known) async {
    if (!await Directory(_streamFolder.path).exists()) return;
    try {
      for (final download in await _streamFolder.all()) {
        final KnownDownload(:id, :recipe) = download;
        _where[id] = _Side.streams;
        if (recipe case FileFound(value: final recipe)) {
          if (_isKnownStream(download)) {
            _links[id] = recipe.linkMark;
          } else {
            _unread[id] = DownloadOrder(recipe.movedBy(_today));
          }
        }
      }
      await _prepareStreams();
      final streams = await _streams.attach();
      for (final MapEntry(key: id, value: state) in streams.entries) {
        _where[id] = _Side.streams;
        known[id] = _said[id] = state;
      }
    } on Object catch (error, trace) {
      _onFault?.call(faultOf(error, trace));
    }
  }

  /// Whether the link of [download], which our engine has, leads to a stream.
  static bool _isKnownStream(KnownDownload download) => switch (download) {
    KnownDownload(recipe: FileFound(value: Recipe(isStream: true))) => true,
    KnownDownload(
      recipe: FileFound(value: Recipe(:final linkMark)),
      journal: FileFound(value: Journal(stream: _?, :final link)),
    ) =>
      link == linkMark,
    _ => false,
  };

  /// Makes the folder of our engine, or gets the one that is there ready for a
  /// new start. Before that our engine hears nothing: it would look for its
  /// parts where they were before an update.
  Future<void> _prepareStreams() async {
    if (_hasStreams) return;
    await (_preparing ??= _prepare().whenComplete(() => _preparing = null));
  }

  Future<void> _prepare() async {
    final isThere = await Directory(_streamFolder.path).exists();
    await _makeStreamFolder?.call();
    if (isThere) {
      if (await _streamFolder.take() == FolderHold.inUse) {
        throw const ExecutorInUse();
      }
      try {
        await _streamFolder.moveBy(_today);
      } finally {
        await _streamFolder.letGo();
      }
    }
    _hasStreams = true;
  }

  String _today(String path) => underDocuments(path, _documents);

  /// Whether a list came where the system had asked for a film.
  static bool _isList(ExecutorState state) =>
      state is StateStopped && state.reason == StopReason.playlist;

  // -- Orders ----------------------------------------------------------------

  @override
  Future<void> add(DownloadOrder order) => _inTurn(order.id, () async {
    final DownloadOrder(:id, :recipe) = order;
    _lists.remove(id);
    _unread.remove(id);
    final isOurs = _where[id] == _Side.streams;
    // Our engine can know what the row doesn't: that this link leads to a list.
    if (recipe.isStream || isOurs && _links[id] == recipe.linkMark) {
      return _addStream(order);
    }
    // How large it is, only a film says.
    if (isOurs && recipe.size == null) return _addUnread(order);
    await _giveUp(id, _Side.streams);
    _where[id] = _Side.system;
    await _system.add(order);
  });

  Future<void> _addStream(DownloadOrder order) async {
    final DownloadOrder(:id, :recipe, :words, :list) = order;
    await _prepareStreams();
    await _giveUp(id, _Side.system);
    _where[id] = _Side.streams;
    _links[id] = recipe.linkMark;
    if (words != null) _words[id] = words;
    await _streams.add(DownloadOrder(recipe.asStream, list: list));
  }

  /// Gives our engine a link that nobody has read, for a stream that it has. It
  /// keeps what is there until the link has shown what it leads to, which the
  /// system can't: with that, the film would begin anew even when the link is
  /// dead.
  Future<void> _addUnread(DownloadOrder order) async {
    final DownloadOrder(:id, :recipe, :words, :list) = order;
    await _prepareStreams();
    _links.remove(id);
    _unread[id] = order;
    if (words != null) _words[id] = words;
    await _streams.add(DownloadOrder(recipe, list: list));
  }

  /// Looks whether [state] says where the link of [id] leads. A film whose size
  /// its site doesn't tell stays where it is: it could be a stream.
  void _sawUnread(String id, ExecutorState state) {
    final order = _unread[id];
    if (order == null || _starting != null) return;
    switch (state) {
      case StateRunning(isSizeGuess: true):
        _unread.remove(id);
        _links[id] = order.recipe.linkMark;
      case StateRunning(total: _?):
        _handBack(id).ignore();
      case _:
    }
  }

  /// Gives the system the film that our engine has found behind an unread link:
  /// only there it goes on out of sight.
  Future<void> _handBack(String id) => _inTurn(id, () async {
    if (!_unread.containsKey(id)) return;
    final isStream = _isKnownStream(await _streamFolder.known(id));
    // It was paused meanwhile, or it is done.
    if (_said[id] is! StateRunning) return;
    final order = _unread.remove(id)!;
    if (isStream) {
      _links[id] = order.recipe.linkMark;
      return;
    }
    try {
      _changing.add(id);
      try {
        await _streams.remove(id);
      } finally {
        _changing.remove(id);
      }
      if (_said[id] case final StateDone done) {
        return _onStreams(ExecutorEvent(id, done));
      }
      await _giveUp(id, _Side.streams);
      _where[id] = _Side.system;
      await _system.add(order);
    } on Object catch (error, trace) {
      _onFault?.call(faultOf(error, trace));
      // Whoever presses Retry orders it anew.
      _tell(ExecutorEvent(id, const StateStopped(StopReason.other)));
    }
  });

  /// Has [side] forget [id] with its part, when it has that. A film of it that
  /// has its name stays, as with an engine whose download goes elsewhere.
  Future<void> _giveUp(String id, _Side side) async {
    if (_where[id] != side) return;
    final executor = await _ready(side);
    _changing.add(id);
    try {
      await executor.remove(id);
      await executor.forget(id);
      _where.remove(id);
      _links.remove(id);
    } finally {
      _changing.remove(id);
    }
    if (side == _Side.streams) _showOnSystem(id, const StateCancelled());
  }

  /// Gives our engine a download of the system's that has turned out to be a
  /// stream.
  Future<void> _handOver(String id) => _inTurn(id, () async {
    if (!_lists.remove(id)) return;
    try {
      switch ((await _systemFolder.known(id)).recipe) {
        case FileFound(value: final recipe):
          await _addStream(DownloadOrder(recipe.movedBy(_today)));
        case _:
          _tell(ExecutorEvent(id, const StateStopped(StopReason.playlist)));
      }
    } on Object {
      // Whoever presses Retry orders it anew.
      _tell(ExecutorEvent(id, const StateStopped(StopReason.other)));
    }
  });

  @override
  Future<void> pause(String id) => _inTurn(
    id,
    () async => (await _ready(_where[id] ?? _Side.system)).pause(id),
  );

  @override
  Future<void> remove(String id) => _inTurn(id, () async {
    _lists.remove(id);
    _unread.remove(id);
    for (final side in _whoeverHas(id)) {
      await (await _ready(side)).remove(id);
    }
  });

  @override
  Future<void> forget(String id) => _inTurn(id, () async {
    _lists.remove(id);
    _unread.remove(id);
    for (final side in _whoeverHas(id)) {
      await (await _ready(side)).forget(id);
    }
    _where.remove(id);
    _links.remove(id);
    _words.remove(id);
    _said.remove(id);
  });

  /// When nobody says that he has [id], either can have something of it all the
  /// same whose recipe can't be read.
  List<_Side> _whoeverHas(String id) => switch (_where[id]) {
    final side? => [side],
    null => [_Side.system, if (_hasStreams) _Side.streams],
  };

  /// The executor of [side], which can be given an order then.
  Future<DownloadExecutor> _ready(_Side side) async {
    if (side == _Side.system) return _system;
    await _prepareStreams();
    return _streams;
  }

  /// Does [work] for [id] when what was ordered for it before is done.
  Future<void> _inTurn(String id, Future<void> Function() work) async {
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
  }

  @override
  void configure(ExecutorSettings settings) {
    _system.configure(settings);
    _streams.configure(settings);
  }

  @override
  void network({required bool isThere}) {
    _hasNetwork = isThere;
    _system.network(isThere: isThere);
    _streams.network(isThere: isThere);
  }

  /// The app is in front again. It may have been put to sleep, and then the
  /// lines of our engine are dead without having said so.
  void isBack() {
    _streams.network(isThere: _hasNetwork);
    _again.addAll(_running.keys);
  }

  @override
  void expects({required bool more, bool isSearching = true}) {
    _system.expects(more: more, isSearching: isSearching);
    _streams.expects(more: more, isSearching: isSearching);
  }

  @override
  void ticks({required bool wanted}) {
    _isWanted = wanted;
    _system.ticks(wanted: wanted);
    _tickStreams();
  }

  /// Only what our engine loads can leave the line. The system goes on with its
  /// films.
  @override
  void makeWay({required bool wanted}) => _streams.makeWay(wanted: wanted);

  @override
  Stream<bool> get madeWay => _streams.madeWay;

  @override
  Future<void> close() async {
    for (final heard in _heard) {
      await heard.cancel();
    }
    _heard.clear();
    await Future.wait([_system.close(), _streams.close()]);
    await _events.close();
  }

  // -- What is told ----------------------------------------------------------

  void _onSystem(ExecutorEvent event) {
    final ExecutorEvent(:id, :state) = event;
    if (_changing.contains(id) || _where[id] == _Side.streams) return;
    if (_starting case final starting?) {
      starting[id] = state;
      return;
    }
    if (_isList(state)) {
      _lists.add(id);
      _handOver(id).ignore();
      return;
    }
    _tell(event);
  }

  void _onStreams(ExecutorEvent event) {
    final ExecutorEvent(:id, :state, :isTick) = event;
    _said[id] = state;
    if (_changing.contains(id) || _where[id] == _Side.system) return;
    _sawUnread(id, state);
    _showOnSystem(id, state, isTick: isTick);
    // Whoever attaches is given it.
    if (_starting != null || isTick && !_isWanted) return;
    _tell(event);
  }

  void _tell(ExecutorEvent event) {
    if (!_events.isClosed) _events.add(event);
  }

  /// Pauses what was cancelled on the system's display. The system waits for the
  /// answer, and lets the app run until then.
  void _onCancel(SystemCancel it) {
    switch (_where[it.id]) {
      case _Side.streams:
        _streams
            .pause(it.id, by: PausedBy.systemProgress)
            .whenComplete(it.isPaused)
            .ignore();
      case _Side.system:
        // It pauses its own, and says so.
        break;
      case null:
        it.isPaused();
    }
  }

  // -- What the system shows of a stream -------------------------------------

  /// The streams that run, by the last numbers of each. One that is cut and
  /// goes on in a moment stays: without its progress the app would be put to
  /// sleep meanwhile. iOS ends one by itself that moves no more.
  final Map<String, StateRunning> _running = {};

  /// What the system's progress says of each stream, null while that is asked
  /// for, or when nobody knows it.
  final Map<String, OrderWords?> _words = {};

  /// Those whose progress has to begin anew when the system has ended it: it
  /// didn't move for a while, or the app was out of sight.
  final Set<String> _again = {};

  void _showOnSystem(String id, ExecutorState state, {bool isTick = false}) {
    final progress = _progress;
    if (progress == null) return;
    final bool? isDone;
    switch (state) {
      case StateRunning():
        final isNew = !_running.containsKey(id);
        _running[id] = state;
        if (isNew) {
          if (_running.length == 1) _keepAwake(isOn: true);
          _askForWords(id);
        } else if (!isTick) {
          _again.add(id);
        }
        return _showRunning(id);
      case StateQueued() || StateStarting() || StateWaiting():
        return;
      case StatePaused() || StateCancelled():
        isDone = null;
      case StateDone():
        isDone = true;
      case StateStopped():
        isDone = false;
    }
    _again.remove(id);
    final wasRunning = _running.remove(id) != null;
    if (wasRunning && _running.isEmpty) _keepAwake(isOn: false);
    if (wasRunning || isDone != null) {
      progress.end(id, _words[id], isDone: isDone);
    }
  }

  /// Has the system let the app run on for a moment when it goes out of sight,
  /// while a stream runs.
  void _keepAwake({required bool isOn}) {
    _progress?.keepAwake(isOn: isOn);
    _tickStreams();
  }

  void _askForWords(String id) {
    final ask = _wordsOf;
    if (ask == null || _words.containsKey(id)) return;
    _words[id] = null;
    ask(id).then<void>((words) {
      _words[id] = words;
      _showRunning(id);
      // It comes without them too.
    }, onError: (Object _) {});
  }

  void _showRunning(String id) {
    if ((_running[id], _words[id]) case (
      StateRunning(:final bytes, :final total?),
      final words?,
    )) {
      _progress?.show(
        id,
        words,
        bytes: bytes ?? 0,
        total: total,
        isAnew: _again.remove(id),
      );
    }
  }

  /// The system's progress has to move, whether anybody looks or not.
  void _tickStreams() =>
      _streams.ticks(wanted: _isWanted || _running.isNotEmpty);
}

enum _Side { system, streams }
