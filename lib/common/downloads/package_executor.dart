/// iOS's executor (plan 5B, R21): the system downloads, also while the app
/// sleeps, and this says what is to be fetched, asks the site before it goes on
/// with a part, waits, and looks at what has arrived.
library;

import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart' show immutable, mapEquals;
import 'package:path/path.dart' as p;
import 'package:sky_downloads/sky_downloads.dart';
import 'package:sky_net/sky_net.dart' show kDefaultBrowserUserAgent;

/// What the system says of a download when it ends or begins, in the app's
/// words. It takes them at the hand-over and never asks again.
typedef SystemWords = ({String title, String finished, String? stopped});

/// A download as the system gets it.
@immutable
final class SystemOrder {
  const SystemOrder({
    required this.id,
    required this.number,
    required this.linkMark,
    required this.address,
    required this.headers,
    required this.file,
    this.words,
  });

  /// The row's id. The system has one download of an id at most.
  final String id;

  /// Which hand-over of the app's it is. What the system says of an earlier one
  /// counts no more.
  final int number;

  /// Of which link it is ([Recipe.linkMark]): the [address] can be one that the
  /// link has led to.
  final String linkMark;
  final String address;
  final Map<String, String> headers;

  /// Where the system puts the film once it is whole.
  final String file;

  /// What its notifications say. Without [SystemWords.stopped] there is none
  /// when it fails.
  final SystemWords? words;

  @override
  String toString() => 'SystemOrder($id, $number)';
}

/// What the system has kept of a download that was cut off, and the request
/// that it would send again to go on: the old one, with its old cookies.
@immutable
final class KeptPart {
  const KeptPart({
    required this.address,
    required this.headers,
    this.linkMark,
    this.bytes,
  });

  /// As it was handed over ([SystemOrder.linkMark]), or null for one of v2's.
  final String? linkMark;
  final String address;
  final Map<String, String> headers;

  /// How much it was when the system last said something of it. It has at least
  /// that. Null when nobody knows.
  final int? bytes;

  @override
  String toString() => 'KeptPart($bytes)';
}

/// Something that the system says of the download [id].
sealed class SystemNews {
  const SystemNews(this.id, this.number);

  final String id;

  /// Of which hand-over it is ([SystemOrder.number]), or null when it is none of
  /// this app's.
  final int? number;

  @override
  String toString() => '$runtimeType($id, $number)';
}

/// Something arrives: a film, or the page of a refusal. Without numbers when the
/// site gives no size.
final class SystemRuns extends SystemNews {
  const SystemRuns(super.id, super.number, {this.bytes, this.total});

  final int? bytes;
  final int? total;
}

/// It has ended: nothing follows for this hand-over.
sealed class SystemEnd extends SystemNews {
  const SystemEnd(super.id, super.number);
}

/// The answer is whole, and lies at [SystemOrder.file].
final class SystemArrived extends SystemEnd {
  const SystemArrived(super.id, super.number);
}

/// It stands still. What has arrived is kept.
final class SystemPaused extends SystemEnd {
  const SystemPaused(super.id, super.number);
}

/// It was cancelled, and nothing is kept.
final class SystemCancelled extends SystemEnd {
  const SystemCancelled(super.id, super.number);
}

/// It has failed: the site answered with [status], or without one the line or
/// the disk was at fault.
final class SystemFailed extends SystemEnd {
  const SystemFailed(super.id, super.number, {this.status});

  final int? status;
}

/// The system's own downloader. It goes on while nobody listens and after the
/// app was ended, and knows no reasons.
abstract interface class SystemDownloader {
  /// What it says, from [open] on.
  Stream<SystemNews> get news;

  /// Listens, and gives what the system still has: the ids, each with the number
  /// of its hand-over ([SystemOrder.number]).
  Future<Map<String, int?>> open();

  /// Hands [order] over, from the first byte or with what was kept of it. That
  /// is used up by it, whatever the site then says. Answers whether the system
  /// took it.
  ///
  /// With what was kept the system sends its last request again: the old headers,
  /// to where the link had led by then. When it [leadsElsewhere] today, [order]'s
  /// own request has to take that one's place, and where that can't be done the
  /// system gets nothing.
  Future<bool> hand(
    SystemOrder order, {
    required bool withPart,
    bool leadsElsewhere = false,
  });

  /// What is kept of [id], or null.
  Future<KeptPart?> partOf(String id);

  /// Deletes what is kept of [id].
  Future<void> dropPart(String id);

  /// Stops [id], and ends when it stands still and all [news] of it were told.
  Future<void> stop(String id, {required bool keepsPart});

  /// Listens no more. What runs goes on.
  Future<void> close();
}

/// A Cancel on the system's display: of which download, and whom to tell once it
/// stands still. Until then the system lets the app run.
typedef SystemCancel = ({String id, void Function() isPaused});

/// The system's own display of what downloads, as iOS 26 has it. It takes calls
/// at any time, and does nothing where the system has none.
abstract interface class SystemProgress {
  /// Those that a person has cancelled there, or that the system has ended: they
  /// look the same.
  Stream<SystemCancel> get cancelled;

  /// Shows how far [id] is. Only one whose size is known: iOS ends a display that
  /// doesn't move, as if the person had cancelled it. With [isAnew] it begins
  /// again when the system has ended it.
  void show(
    String id,
    OrderWords words, {
    required int bytes,
    required int total,
    bool isAnew = false,
  });

  /// Whether something is at work that stands still with the app. The system is
  /// then asked for the half minute that it gives an app which goes out of
  /// sight.
  void keepAwake({required bool isOn});

  /// Takes [id] away: it [isDone], it has failed, or it only stands still
  /// (null).
  void end(String id, OrderWords? words, {bool? isDone});
}

/// The headers that the system sends for [headers], a link's own.
///
/// What each request says for itself is left out, as in the engine's: a
/// `Range` would make the system take a part for the whole.
Map<String, String> systemHeadersOf(Map<String, String> headers) {
  const saidByEachRequest = {
    ...{'accept-encoding', 'connection', 'content-length', 'expect', 'host'},
    ...{'if-match', 'if-modified-since', 'if-none-match', 'if-range'},
    ...{'if-unmodified-since', 'range', 'transfer-encoding'},
  };
  final own = {
    for (final MapEntry(key: name, :value) in headers.entries)
      if (value.trim().isNotEmpty &&
          !saidByEachRequest.contains(name.toLowerCase()))
        name: value,
  };
  final names = {for (final name in own.keys) name.toLowerCase()};
  return {
    ...own,
    if (!names.contains('user-agent')) 'User-Agent': kDefaultBrowserUserAgent,
    if (!names.contains('accept')) 'Accept': '*/*',
    'Accept-Encoding': 'identity',
  };
}

/// [path] as it is today, when it was written down for an earlier place of the
/// app's [documents]: iOS gives the app another folder with an update.
String underDocuments(String path, String documents) {
  if (p.isWithin(documents, path)) return path;
  final parts = p.split(path);
  final at = parts.indexOf(p.basename(documents));
  return at < 0 ? path : p.joinAll([documents, ...parts.skip(at + 1)]);
}

/// Fetches films with the [SystemDownloader].
///
/// **All go to the system at once,** which runs as many as it likes, in an order
/// of its own: a queue of ours would sleep with the app. Only what a site allows
/// is followed here, while the app is open (R4), and what went wrong is tried
/// again (R9).
///
/// **A new download goes over without a question. To go on with a part, Dart
/// asks first:** the system sends the old request, and a refusal uses up what it
/// has kept. So only an answer from the right place hands the part over, and with
/// a link that redirects it gets the link's own request again
/// ([SystemDownloader.hand]): where that led when the part was cut off can be
/// over.
///
/// **And Dart asks first for a link that has an `Authorization` or cookies of
/// the app's browser** (R10): the system follows redirects by itself, and sends
/// everything along to wherever they lead. So it gets the address where they
/// end, with only what may go there.
///
/// The film arrives as `<id>.part` and gets its name here, so the system never
/// writes over a file that has one.
final class PackageExecutor implements DownloadExecutor {
  PackageExecutor({
    required this._system,
    required String folder,
    required this._documents,
    required this._asker,
    required this._isInternetThere,
    this._wordsOf,
    this._progress,
    this._freeAt,
    this._disk = const RealDisk(),
    this._limits = const EngineLimits(),
    this._onFault,
  }) : _folder = EngineFolder(_disk, folder),
       _queue = FilmQueue(filmsAtOnce: _all, waitMost: _limits.siteWaitMost);

  final SystemDownloader _system;

  /// The app's documents, where all films lie.
  final String _documents;
  final Asker _asker;
  final Future<bool> Function() _isInternetThere;

  /// The words for an order that brings none.
  final Future<OrderWords?> Function(String id)? _wordsOf;
  final SystemProgress? _progress;

  /// How much room there is in a folder, when that is known.
  final Future<int?> Function(String folder)? _freeAt;
  final EngineDisk _disk;
  final EngineLimits _limits;
  final void Function(String fault)? _onFault;

  /// The recipes and how each download stands, as our own engine has them.
  final EngineFolder _folder;
  final FilmQueue _queue;

  /// The system says how many run.
  static const int _all = 1 << 30;

  /// An answer as large as this is no page of a refusal.
  static const int _surelyAFilm = 1024 * 1024;

  final StreamController<ExecutorEvent> _events = StreamController.broadcast();
  final Map<String, _Film> _films = {};

  /// Those whose files a newer app has written. Nothing happens to them.
  final Map<String, ExecutorState> _unknown = {};
  final Map<String, Future<void>> _turns = {};

  /// What the system has said before the films were known.
  final List<SystemNews> _early = [];
  final List<StreamSubscription<void>> _heard = [];

  /// Those that were stopped in the system's own progress. Only a person starts
  /// them again, also after a kill.
  final Set<String> _stoppedThere = {};

  bool _isOpen = false;
  bool _hasNetwork = true;
  bool _isWanted = false;
  int _lastNumber = 0;
  Timer? _wake;
  Timer? _ticker;
  Future<bool>? _looking;

  /// When the last line of a film to its site was closed ([_closed]).
  final Map<({String site, String id}), DateTime> _closedAt = {};

  @override
  Stream<ExecutorEvent> get events => _events.stream;

  @override
  Future<Map<String, ExecutorState>> attach() async {
    if (!_isOpen) {
      if (await _folder.take() == FolderHold.inUse) throw const ExecutorInUse();
      try {
        for (final known in await _folder.all()) {
          _remember(known);
        }
        _stoppedThere.addAll(await _readStoppedThere());
        _heard.add(_system.news.listen(_onNews));
        await _find(await _system.open());
      } on Object {
        // Or nobody could attach to the folder and to the system again.
        await _forgetAll();
        await _system.close();
        await _folder.letGo();
        rethrow;
      }
      if (_progress case final progress?) {
        _heard.add(
          progress.cancelled.listen((it) {
            // One of our engine's (`SharedExecutor`).
            if (!_films.containsKey(it.id)) return;
            _pause(
              it.id,
              PausedBy.systemProgress,
            ).whenComplete(it.isPaused).ignore();
          }),
        );
      }
      _isOpen = true;
      // Whoever has attached hears first what there is.
      Timer.run(() {
        _early
          ..forEach(_onNews)
          ..clear();
        _look();
      });
    }
    return {
      ..._unknown,
      for (final MapEntry(key: id, value: film) in _films.entries)
        id: film.state,
    };
  }

  /// Takes up what was written down of a download. One whose recipe can't be
  /// read isn't known here: it is handed over once more, and is then right.
  void _remember(KnownDownload known) {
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
      _films[id] = _filmOf(
        recipe.movedBy((path) => underDocuments(path, _documents)),
        journal,
      );
    }
  }

  _Film _filmOf(Recipe recipe, Journal journal) {
    final total = journal.size ?? recipe.size;
    final file = switch (journal.file) {
      final file? => underDocuments(file, _documents),
      null => null,
    };
    return _Film(
      recipe,
      patience: Patience(limits: _limits, tries: journal.tries),
      speed: Speed(over: _limits.speedOver),
      total: total,
      next: journal.next,
      file: file,
      state: switch (journal.phase) {
        JournalPhase.going => StateQueued(total: total),
        JournalPhase.waiting => StateWaiting(journal.waitsFor!, total: total),
        JournalPhase.paused => StatePaused(PausedBy.order, total: total),
        JournalPhase.stopped => StateStopped(journal.stoppedBy!, total: total),
        JournalPhase.done => StateDone(file!, size: journal.size!),
      },
    );
  }

  /// Compares what was written down with what the system still has, [there]: this
  /// finds each end that nobody has heard. The system's own words for it can be
  /// lost, so the disk decides.
  Future<void> _find(Map<String, int?> there) async {
    final waiting = <_Film>[];
    final isEnded = {
      for (final news in _early)
        if (news is SystemEnd) news.id,
    };
    for (final film in [..._films.values]) {
      final id = film.id;
      if (film.state is StateDone) continue;
      if (there.containsKey(id) && film.isToGoOn) {
        film
          ..isWithSystem = true
          ..number = there[id]
          ..state = StateQueued(total: film.total);
        _enqueue(film);
        // Nothing is known of any site yet, so each gets its place.
        _queue.take(clock.now());
        continue;
      }
      if (there.containsKey(id)) await _system.stop(id, keepsPart: true);
      if (await _isThere(film)) {
        await _guarded(film, () async {
          if (await _takeIn(film) == null || !film.isToGoOn) return;
          // A page, or half a film, or nobody knows. The site is asked.
          film.mustAsk = true;
          waiting.add(film);
        });
        continue;
      }
      if (film.file case final file? when film.isToGoOn) {
        // It got its name just before the end.
        final size = await _lengthOf(file);
        if (size != null && size > 0) {
          await _guarded(film, () => _noteDone(film, file, size));
          continue;
        }
      }
      final part = await _system.partOf(id);
      film.bytes = part?.bytes ?? 0;
      if (film.isToGoOn && film.state is! StateWaiting) {
        if (isEnded.contains(id)) {
          // Its end is told in a moment, with the reason.
          film.isWithSystem = true;
          _enqueue(film);
          _queue.take(clock.now());
          continue;
        }
        // The person has swiped the app away, and the system has ended it.
        film.state = part == null
            ? const StateCancelled()
            : StatePaused(
                PausedBy.nobody,
                bytes: film.bytes,
                total: film.total,
              );
        await _note(id, (journal) => journal.paused());
        continue;
      }
      film.state = switch (film.state) {
        StateWaiting(:final reason) => StateWaiting(
          reason,
          bytes: film.bytes,
          total: film.total,
        ),
        StateStopped(:final reason) => StateStopped(
          reason,
          bytes: film.bytes,
          total: film.total,
        ),
        StatePaused() => StatePaused(
          _stoppedThere.contains(id) ? PausedBy.systemProgress : PausedBy.order,
          bytes: film.bytes,
          total: film.total,
        ),
        final state => state,
      };
      if (film.isToGoOn) {
        film.mustAsk = true;
        waiting.add(film);
      }
    }
    for (final film in waiting) {
      _enqueue(film, when: film.next);
    }
    // Nobody can see or stop one of ours that nothing is known of. One of v2's
    // is left alone.
    for (final MapEntry(key: id, value: number) in there.entries) {
      if (number != null && !_films.containsKey(id) && _unknown[id] == null) {
        await _system.stop(id, keepsPart: false);
        await _system.dropPart(id);
      }
    }
  }

  Future<void> _forgetAll() async {
    for (final heard in _heard) {
      await heard.cancel();
    }
    _heard.clear();
    _early.clear();
    _films.clear();
    _unknown.clear();
    _stoppedThere.clear();
  }

  // -- Orders ----------------------------------------------------------------

  @override
  Future<void> add(DownloadOrder order) => _inTurn(order.id, () async {
    try {
      await _add(order);
    } on Object {
      // The place of the one that was halted for it is free all the same.
      _look();
      rethrow;
    }
  });

  Future<void> _add(DownloadOrder order) async {
    final DownloadOrder(:id, :recipe) = order;
    final old = _films[id];
    if (old != null && old.isToGoOn && old.recipe == recipe) {
      old.words = order.words ?? old.words;
      return _tell(id, old.state);
    }
    if (old != null) {
      await _halt(old, keepsPart: true);
      _films.remove(id);
    }
    final known = await _folder.known(id);
    if (known.recipe is FileNewer || known.journal is FileNewer) {
      return _tell(id, _unknown[id] = const StateStopped(StopReason.other));
    }
    _unknown.remove(id);
    final before = known.part;
    if (before != null && before != recipe.part) {
      // It goes elsewhere now, or was written down for an earlier place of the
      // documents. What the system has kept of it lies at neither, and goes on.
      // A film that has its name stays, and so does one that has arrived here.
      final there = underDocuments(before, _documents);
      if (there != recipe.part) await _disk.delete(there);
      await _folder.forget(id);
    } else if (known.journal case FileFound(
      value: Journal(phase: JournalPhase.done),
    )) {
      // Its file is gone, and it is fetched anew.
      await _folder.forget(id);
    }
    if (known.recipe case FileFound(value: final last)
        when !_isSameAddress(last.address, recipe.address)) {
      // The new link can't say whether all of the old one's film has arrived,
      // when nobody could. So that film goes, for it may have been cut.
      final arrived = await _lengthOf(recipe.part);
      final size = switch (known.journal) {
        FileFound(:final value) => value.size ?? old?.total,
        _ => old?.total,
      };
      if (arrived != null && arrived != size) await _disk.delete(recipe.part);
    }
    await _folder.writeRecipe(recipe);
    await _folder.changeJournal(
      id,
      (journal) => journal.withTries(0).named(null).going(),
    );
    await _markStoppedThere(id, isSo: false);
    final part = await _system.partOf(id);
    final film = _films[id] = _Film(
      recipe,
      patience: Patience(limits: _limits),
      speed: Speed(over: _limits.speedOver),
      total: old?.total ?? recipe.size,
      state: const StateQueued(),
    )..words = order.words;
    film
      ..bytes = part == null ? 0 : part.bytes ?? old?.bytes ?? 0
      ..mustAsk = old?.state is StateStopped;
    // Only the app makes that folder, when a person asks for a film. Without it
    // the whole film would come and then have no place to go.
    if (!await _disk.hasFolder(recipe.place.folder)) {
      return _ended(film, StopReason.noAccess);
    }
    _enqueue(film);
    if (old == null || !old.isToGoOn) _queue.askNow(id);
    _say(film, StateQueued(bytes: film.bytes, total: film.total));
    _look();
  }

  @override
  Future<void> pause(String id) => _pause(id, PausedBy.order);

  Future<void> _pause(String id, PausedBy by) => _inTurn(id, () async {
    final film = _films[id];
    // What has ended can't be paused any more.
    if (film == null || !film.isToGoOn) return;
    await _halt(film, keepsPart: true);
    // It may have come to its end in that moment.
    if (await _isThere(film)) await _guarded(film, () => _takeIn(film));
    if (film.isToGoOn) {
      final part = await _system.partOf(id);
      // A site that gives no ranges leaves nothing to go on with. Or all has
      // arrived, and only its end was still to be asked for.
      film.bytes =
          await _lengthOf(film.recipe.part) ??
          (part == null ? 0 : part.bytes ?? film.bytes);
      await _markStoppedThere(id, isSo: by == PausedBy.systemProgress);
      await _note(id, (journal) => journal.sized(film.total).paused());
      _say(film, StatePaused(by, bytes: film.bytes, total: film.total));
    }
    _look();
  });

  @override
  Future<void> remove(String id) => _inTurn(id, () async {
    // One of v2's can have an id that no download here can have.
    if (!isDownloadId(id)) return;
    final film = _films[id];
    if (film?.state case final StateDone done) {
      // Its film has its name. Only whoever ordered it may delete that, and has
      // to know where it is; it is known here until [forget].
      return _tell(id, done);
    }
    if (film != null) {
      await _halt(film, keepsPart: false);
      if (film.state is StateRunning) _progress?.end(id, film.words);
      if (await _hasItsName(film)) return _tellWhereItIs(film);
    } else {
      await _system.stop(id, keepsPart: false);
    }
    _films.remove(id);
    _unknown.remove(id);
    await _system.dropPart(id);
    if (film != null) await _disk.delete(film.recipe.part);
    await Part.remove(_folder, id);
    await _markStoppedThere(id, isSo: false);
    _look();
  });

  /// Whether [film] lies under its own name though nobody has written that down,
  /// as when the drive was full in that moment. The name is claimed with an
  /// empty file, and the system's file is gone from its place once it has it.
  Future<bool> _hasItsName(_Film film) async =>
      film.file != null &&
      !await _isThere(film) &&
      (await _lengthOf(film.file!) ?? 0) > 0;

  /// Says that [film] is done: only the app may delete it now, and it is known
  /// here until [forget].
  Future<void> _tellWhereItIs(_Film film) async {
    final file = film.file!;
    final size = (await _lengthOf(file))!;
    try {
      await _noteDone(film, file, size);
    } on DiskException {
      // The next start finds the same.
      _say(film, StateDone(file, size: size));
    }
    _look();
  }

  @override
  Future<void> forget(String id) => _inTurn(id, () async {
    if (!isDownloadId(id)) return;
    if (_films[id] case final film?) await _halt(film, keepsPart: false);
    _films.remove(id);
    _unknown.remove(id);
    await _system.dropPart(id);
    await _folder.forget(id);
    await _markStoppedThere(id, isSo: false);
    _look();
  });

  /// The system decides how many run, and looks names up by itself. What Dart
  /// asks goes through the app's own [Asker], which follows the setting.
  @override
  void configure(ExecutorSettings settings) {}

  /// The system loads on whatever the app does.
  @override
  void expects({required bool more, bool isSearching = true}) {}

  /// The system waits for a network by itself, but says nothing of it.
  @override
  void network({required bool isThere}) {
    final isNew = isThere != _hasNetwork;
    _hasNetwork = isThere;
    if (!_isOpen) return;
    if (isThere) {
      _queue.hurry([
        for (final film in _films.values)
          if (film.state case StateWaiting(reason: WaitReason.noNetwork))
            film.id,
      ]);
    }
    if (isNew) {
      for (final film in _films.values.where((film) => film.isWithSystem)) {
        film.restNumbers();
        _say(
          film,
          isThere
              ? StateQueued(bytes: film.bytes, total: film.total)
              : StateWaiting(
                  WaitReason.noNetwork,
                  bytes: film.bytes,
                  total: film.total,
                ),
        );
      }
    }
    _look();
  }

  @override
  void ticks({required bool wanted}) {
    _isWanted = wanted;
    _tickWhenWanted();
  }

  /// The system fetches the films, and nobody can tell it to wait for a while.
  @override
  void makeWay({required bool wanted}) {}

  @override
  Stream<bool> get madeWay => const Stream.empty();

  /// What the system has goes on.
  @override
  Future<void> close() async {
    if (!_isOpen) return;
    _isOpen = false;
    _wake?.cancel();
    _ticker?.cancel();
    for (final film in _films.values) {
      film.leave();
    }
    await Future.wait([for (final film in _films.values) film.work]);
    await Future.wait([..._turns.values]);
    await _forgetAll();
    await _system.close();
    await _folder.letGo();
    await _events.close();
  }

  // -- What goes to the system -----------------------------------------------

  void _enqueue(_Film film, {DateTime? when, bool waitsForWord = false}) =>
      _queue.put(
        film.id,
        added: film.recipe.added,
        site: film.recipe.site,
        when: when,
        waitsForWord: waitsForWord,
      );

  /// Starts what may start now, and looks again when that can change by itself.
  void _look() {
    if (!_isOpen) return;
    final now = clock.now();
    for (var id = _queue.take(now); id != null; id = _queue.take(now)) {
      _begin(_films[id]!);
    }
    for (final film in _films.values) {
      // What it waited for is over, and now it waits for its turn.
      if (film.state is StateWaiting &&
          !film.isWithSystem &&
          !_queue.isHeld(film.id, now)) {
        _say(film, StateQueued(bytes: film.bytes, total: film.total));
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
  }

  void _begin(_Film film) {
    final order = film.order;
    () async {
      // What was ordered or noted of it last is on its way.
      for (var turn = _turns[film.id]; turn != null; turn = _turns[film.id]) {
        await turn;
      }
      if (!_isOpen || order != film.order) return;
      film.work = _guarded(film, () => _work(film, order));
    }().ignore();
  }

  /// Asks the site when that is needed, and hands [film] over.
  Future<void> _work(_Film film, int order) async {
    if (await _isThere(film)) {
      // It has arrived, and could not get its name.
      _inTurn(film.id, () => _finish(film, order)).ignore();
      return;
    }
    final part = await _system.partOf(film.id);
    if (order != film.order) return;
    if (part == null && !film.mustAsk && !_mustFollow(film.recipe)) {
      return _hand(film, order, SiteLink.of(film.recipe), withPart: false);
    }
    if (film.state is! StateRunning) {
      _say(film, StateStarting(bytes: film.bytes, total: film.total));
    }
    final (:verdict, :withPart, :leadsElsewhere, :link) = await _ask(
      film,
      part,
    );
    if (order != film.order) return;
    if (verdict is! FilmFollows) return _followVerdict(film, verdict);
    if (film.turnedAway >= _turnedAwayMost) {
      // The site gives it to Dart, and never to the system.
      return _ended(film, StopReason.refused);
    }
    _served(film);
    await _hand(
      film,
      order,
      link,
      withPart: withPart,
      leadsElsewhere: leadsElsewhere,
    );
  }

  static const int _turnedAwayMost = 2;

  /// Whether redirects of [recipe]'s link must not be left to the system.
  static bool _mustFollow(Recipe recipe) =>
      recipe.homeCookies.isNotEmpty || _hasSignIn(recipe.headers);

  static bool _hasSignIn(Map<String, String> headers) =>
      headers.keys.any((name) => name.toLowerCase() == 'authorization');

  /// The names of the cookies in [headers].
  static Set<String> _cookiesIn(Map<String, String> headers) => {
    for (final MapEntry(key: name, :value) in headers.entries)
      if (name.toLowerCase() == 'cookie')
        for (final pair in value.split(';')) pair.split('=').first.trim(),
  };

  /// What the site says of [film], whether the system may go on with [part], what
  /// it is to ask for, and whether that redirects.
  Future<({Verdict verdict, bool withPart, bool leadsElsewhere, SiteLink link})>
  _ask(_Film film, KeptPart? part) async {
    final recipe = film.recipe;
    final own = SiteLink.of(recipe);
    final stopped = film.stopped = Completer<void>();
    ({Verdict verdict, bool withPart, bool leadsElsewhere, SiteLink link}) anew(
      Verdict verdict, [
      SiteLink? link,
    ]) => (
      verdict: verdict,
      withPart: false,
      leadsElsewhere: false,
      link: link ?? own,
    );
    final isItsOwn =
        part != null && _isSameAddress(part.address, recipe.address);
    if (part != null && (isItsOwn || part.linkMark == recipe.linkMark)) {
      final from = math.max(1, part.bytes ?? 1);
      final asItWas = SiteLink(
        part.address,
        site: recipe.site,
        headers: part.headers,
        // Those that the link has no more can be the browser's of that time.
        homeCookies: {
          ...recipe.homeCookies,
          ..._cookiesIn(part.headers).difference(_cookiesIn(recipe.headers)),
        },
      );
      final (:verdict, :ledTo) = await _askSite(
        film,
        asItWas,
        ({required inCompany}) =>
            Standing.part(size: film.total, inCompany: inCompany),
        from: from,
      );
      if (verdict is FilmFollows) {
        // The system would follow a redirect with all that the part has.
        final maySend =
            ledTo == null ||
            !_hasSignIn(part.headers) &&
                !_cookiesIn(part.headers).any(asItWas.homeCookies.contains);
        if (maySend && verdict is ToCompare && verdict.from == from) {
          return (
            verdict: verdict,
            withPart: true,
            leadsElsewhere: ledTo != null,
            link: asItWas,
          );
        }
        if (!_mustFollow(recipe)) {
          return anew(verdict);
        }
      } else {
        // The part asks with the old cookies, or at an address that the link had
        // led to and that can be over. As the link is today, it starts over: the
        // system can't change what it sends.
        final isToday =
            isItsOwn &&
            mapEquals(
              systemHeadersOf(part.headers),
              systemHeadersOf(recipe.headers),
            );
        if (isToday || verdict is TryAgain) {
          return anew(verdict);
        }
      }
      if (stopped.isCompleted) return anew(verdict);
    }
    // Also with a new address: what the system has kept is of the old one, and
    // it would write one film's end behind another's beginning.
    final (:verdict, :ledTo) = await _askSite(
      film,
      own,
      ({required inCompany}) => film.total == null
          ? Standing.nothing(inCompany: inCompany)
          : Standing.part(
              size: film.total,
              justChosen: recipe.justChosen,
              inCompany: inCompany,
            ),
    );
    return anew(verdict, _mustFollow(recipe) ? ledTo : null);
  }

  /// Asks the site of [film] for what is at [link] from the place [from] on, and
  /// closes the line. [_Film.stopped] ends it before its time.
  Future<({Verdict verdict, SiteLink? ledTo})> _askSite(
    _Film film,
    SiteLink link,
    Standing Function({required bool inCompany}) standing, {
    int from = 0,
  }) async {
    bool isInCompany() => _hasCompany(film) || _hadCompany(film);
    final Answered answered;
    final before = isInCompany();
    film.isAsking = true;
    try {
      answered = await _asker.ask(
        link,
        standing(inCompany: before),
        from: from,
        stopped: film.stopped?.future,
      );
      await answered.body?.close();
    } finally {
      film.isAsking = false;
    }
    final Answered(:verdict, :ledTo) = answered;
    if (verdict is FilmFollows) _closed(film);
    return (
      // Others can have come while it was asked.
      verdict: verdict is Refused && !verdict.inCompany && isInCompany()
          ? Refused(status: verdict.status, inCompany: true)
          : verdict,
      ledTo: ledTo,
    );
  }

  /// v2 kept an address as the site had written it, and ours is what a [Uri]
  /// makes of that.
  static bool _isSameAddress(String one, String other) =>
      one == other ||
      switch (Uri.tryParse(one)) {
        final address? => address == Uri.tryParse(other),
        null => false,
      };

  /// Hands [film] over, to be fetched from [link]: its recipe's own, or what the
  /// site has said of that.
  Future<void> _hand(
    _Film film,
    int order,
    SiteLink link, {
    required bool withPart,
    bool leadsElsewhere = false,
  }) async {
    final words = film.words ??= await _wordsFor(film);
    if (order != film.order) return;
    if (!withPart) {
      await _system.dropPart(film.id);
      film.bytes = 0;
    }
    film
      ..number = _nextNumber()
      ..isWithSystem = true
      ..said = null
      ..from = film.bytes;
    if (film.state is! StateRunning) {
      _say(film, StateQueued(bytes: film.bytes, total: film.total));
    }
    final isTaken = await _system.hand(
      SystemOrder(
        id: film.id,
        number: film.number!,
        linkMark: film.recipe.linkMark,
        address: link.address,
        headers: systemHeadersOf(link.headers),
        file: film.recipe.part,
        words: words == null
            ? null
            : (
                title: words.name,
                finished: words.finished,
                // A try of its own (R9) that fails is no news.
                stopped: film.patience.tries > 0 || film.isAnotherTry
                    ? null
                    : words.stopped,
              ),
      ),
      withPart: withPart,
      leadsElsewhere: leadsElsewhere,
    );
    if (isTaken || order != film.order) return;
    film.isWithSystem = false;
    if (!withPart) return _ended(film, StopReason.other);
    // What was kept is no use. Without it the system has no reason to refuse.
    await _system.dropPart(film.id);
    film.bytes = 0;
    if (order != film.order) return;
    return _mustFollow(film.recipe)
        ? _work(film, order)
        : _hand(film, order, SiteLink.of(film.recipe), withPart: false);
  }

  Future<OrderWords?> _wordsFor(_Film film) async {
    try {
      return await _wordsOf?.call(film.id);
    } on Object catch (error, trace) {
      // A film without a notification is better than none.
      _onFault?.call(faultOf(error, trace));
      return null;
    }
  }

  /// One that is higher than all before, also those of an earlier run.
  int _nextNumber() => _lastNumber = math.max(
    _lastNumber + 1,
    clock.now().microsecondsSinceEpoch,
  );

  /// Stops [film] in whatever it does. Nothing follows by itself then, and it
  /// has no place any more.
  Future<void> _halt(_Film film, {required bool keepsPart}) async {
    film.leave();
    await film.work;
    if (film.isWithSystem) {
      if (film.isArriving) _closed(film);
      // Before it stops: an end that was ordered is no news, and a site without
      // ranges makes a failure of a pause.
      film.isWithSystem = false;
      await _system.stop(film.id, keepsPart: keepsPart);
    }
    _queue.leave(film.id);
  }

  // -- What the system says --------------------------------------------------

  void _onNews(SystemNews news) {
    if (!_isOpen) return _early.add(news);
    final film = _films[news.id];
    if (film == null || !film.isWithSystem) return;
    // It is of an earlier hand-over, or of v2's.
    if (film.number != null && news.number != film.number) return;
    switch (news) {
      case SystemRuns(:final bytes, :final total):
        _runs(film, bytes: bytes, total: total);
      case SystemEnd():
        if (film.isArriving) _closed(film);
        film
          ..isWithSystem = false
          ..beginning?.cancel();
        final order = film.order;
        _inTurn(film.id, () async {
          // Whoever has given an order meanwhile does what follows itself.
          if (order != film.order) return;
          await _guarded(film, () => _follow(film, news, order));
        }).ignore();
    }
  }

  void _runs(_Film film, {int? bytes, int? total}) {
    if (bytes != null) film.bytes = math.max(bytes, film.from);
    if (total != null) film.said = film.total = total;
    if (film.said case final said? when said >= _surelyAFilm) {
      _served(film);
      film.turnedAway = 0;
    }
    if (film.state is StateRunning) {
      _showProgress(film);
      return;
    }
    if (film.beginning?.isActive ?? false) return;
    // The page of a refusal arrives like a film, and is over at once.
    final order = film.order;
    film.beginning = Timer(_beginsAfter, () {
      bool isOver() =>
          order != film.order ||
          !film.isWithSystem ||
          film.state is StateRunning;
      _inTurn(film.id, () async {
        if (isOver()) return;
        // The film may come to its end while the app is away, and nobody is told
        // then how long it had to be.
        if (film.said case final said?) {
          await _note(film.id, (journal) => journal.sized(said));
          if (isOver()) return;
        }
        film.growsSince = clock.now();
        _say(film, StateRunning(bytes: film.bytes, total: film.total));
      }).ignore();
    });
  }

  static const Duration _beginsAfter = Duration(milliseconds: 300);

  /// The site gives something: what it had said to its films is over.
  void _served(_Film film) {
    if (!_queue.served(film.id)) return;
    for (final id in _queue.waitingBeside(film.id)) {
      final other = _films[id]!;
      other.patience.beginAnew();
      other.mustAsk = false;
    }
    Timer.run(_look);
  }

  /// Does what follows an end that nobody has ordered.
  Future<void> _follow(_Film film, SystemEnd end, int order) async {
    if (end is SystemArrived || await _isThere(film)) {
      return _finish(film, order);
    }
    final had = film.bytes;
    final part = await _system.partOf(film.id);
    film.bytes = part == null ? 0 : part.bytes ?? had;
    switch (end) {
      case SystemPaused() || SystemCancelled():
        // Nobody here has ordered it. Whoever knows the row decides.
        _queue.leave(film.id);
        film.restNumbers();
        await _note(film.id, (journal) => journal.sized(film.total).paused());
        _say(
          film,
          part == null
              ? const StateCancelled()
              : StatePaused(
                  PausedBy.nobody,
                  bytes: film.bytes,
                  total: film.total,
                ),
        );
      case SystemFailed(:final status?)
          when status == 408 || status == 429 || status >= 500:
        await _followCut(film, TryAgain(TryAgainReason.busy, status: status));
      case SystemFailed(:final status?) when status >= 400:
        // It can be a bot check, or meant for a second film, or only the address
        // is over that the link has led to. Dart asks.
        film.mustAsk = true;
        if (_hasCompany(film)) {
          _queue.refusedInCompany(film.id);
          _waits(film, WaitReason.busy);
        } else if (_hadCompany(film)) {
          _again(film, _limits.companyLingers);
        } else {
          film.turnedAway += 1;
          _again(film, _limits.cutPause);
        }
      case SystemFailed():
        if (await _isFull(film)) return _ended(film, StopReason.noSpace);
        await _followCut(
          film,
          const TryAgain(TryAgainReason.cut),
          further: math.max(0, had - film.from),
          ranges: part != null ? true : (had > film.from ? false : null),
        );
      case SystemArrived():
        break;
    }
    _look();
  }

  Future<bool> _isFull(_Film film) async {
    final total = film.total;
    if (total == null || _freeAt == null) return false;
    try {
      final free = await _freeAt(film.recipe.place.folder);
      return free != null && free < total - film.bytes;
    } on Object {
      return false;
    }
  }

  Future<void> _followVerdict(_Film film, Verdict verdict) async {
    switch (verdict) {
      case Refused(inCompany: true) when _hasCompany(film):
        film.mustAsk = true;
        _queue.refusedInCompany(film.id);
        _waits(film, WaitReason.busy);
      case Refused(inCompany: true):
        // The company has just left. A moment later it is a verdict.
        _again(film, _limits.companyLingers);
      case BotCheck():
        _ended(film, StopReason.botCheck);
      case Refused():
        _ended(film, StopReason.refused);
      case PlaylistInstead():
        _ended(film, StopReason.playlist);
      case TryAgain():
        await _followCut(film, verdict);
      case AskAgain() || FilmFollows():
        _again(film, _limits.cutPause);
    }
    _look();
  }

  /// Tries [film] again, now or later, or no more (R9).
  Future<void> _followCut(
    _Film film,
    TryAgain why, {
    int further = 0,
    bool? ranges,
  }) async {
    final order = film.order;
    film.mustAsk = true;
    final network = await _networkFor(film, why, further: further);
    if (order != film.order) return;
    final now = clock.now();
    final isBeside =
        why.isTheSites && _besides(film).any((it) => it.isWithSystem);
    final next = film.patience.after(
      why,
      further: further,
      ranges: ranges,
      network: network,
      now: now,
      isBeside: isBeside,
    );
    film.isAnotherTry = true;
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
        if (why.isTheSites) {
          _siteIsBusy(film, until: now.add(_limits.busyWaits.last), now: now);
        }
        _ended(film, StopReason.busy);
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
      if (other.patience.siteWasBusy()) _ended(other, StopReason.busy);
    }
  }

  /// Whose fault it is that [film] did not come.
  Future<NetworkLook> _networkFor(
    _Film film,
    TryAgain why, {
    required int further,
  }) async {
    final wasReached = switch (why.why) {
      TryAgainReason.busy || TryAgainReason.notUnderstood => true,
      TryAgainReason.unreachable ||
      TryAgainReason.cut ||
      TryAgainReason.signIn => false,
    };
    if (wasReached) return NetworkLook.there;
    if (!_hasNetwork) return NetworkLook.none;
    if (further > 0) return NetworkLook.there;
    if (_films.values.any((it) => it != film && it.state is StateRunning)) {
      return NetworkLook.there;
    }
    // Several that fail together ask once.
    final looking = _looking ??= _isInternetThere().whenComplete(
      () => _looking = null,
    );
    return await looking ? NetworkLook.there : NetworkLook.withoutInternet;
  }

  /// The other films of the site of [film].
  Iterable<_Film> _besides(_Film film) => _films.values.where(
    (it) => it != film && it.recipe.site == film.recipe.site,
  );

  /// Whether another film of its site is open at this moment: the system has it,
  /// or Dart asks about it. A site that serves one at a time refuses the others
  /// (R4).
  bool _hasCompany(_Film film) =>
      _besides(film).any((it) => it.isWithSystem || it.isAsking);

  /// Whether a line to its site was closed for another film only just now. The
  /// site may still count it.
  bool _hadCompany(_Film film) => _closedAt.entries.any(
    (it) =>
        it.key.site == film.recipe.site &&
        it.key.id != film.id &&
        _lingers(it.value),
  );

  bool _lingers(DateTime closedAt) {
    final since = clock.now().difference(closedAt);
    return !since.isNegative && since < _limits.companyLingers;
  }

  /// A line on which the site has given something of [film] is closed.
  void _closed(_Film film) => _closedAt
    ..removeWhere((_, at) => !_lingers(at))
    ..[(site: film.recipe.site, id: film.id)] = clock.now();

  // -- What has arrived ------------------------------------------------------

  /// Whether the system has put something at the part's place: it does that only
  /// with an answer that is whole.
  Future<bool> _isThere(_Film film) async =>
      await _lengthOf(film.recipe.part) != null;

  Future<int?> _lengthOf(String file) async {
    try {
      return await _disk.length(file);
    } on DiskException {
      return null;
    }
  }

  Future<void> _finish(_Film film, int order) async {
    if (order != film.order) return;
    final verdict = await _takeIn(film);
    if (order != film.order) return;
    if (verdict case AskAgain(from: final last?)) {
      // Not in its turn: nobody who pauses or removes it now waits for a site.
      film.work = _guarded(film, () => _askForItsEnd(film, order, last));
    } else if (verdict != null) {
      await _followVerdict(film, verdict);
    }
    _look();
  }

  /// Asks for the [last] byte that has arrived of [film], since nobody has said
  /// how long it is: an answer that just ends may have been cut (R15).
  ///
  /// Only a site that has more to give says that it was. The system took the
  /// answer for whole, and a refusal, as from a link that is good for one time,
  /// is no word against that.
  Future<void> _askForItsEnd(_Film film, int order, int last) async {
    final have = last + 1;
    film.stopped = Completer<void>();
    final (:verdict, ledTo: _) = await _askSite(
      film,
      SiteLink.of(film.recipe),
      ({required inCompany}) =>
          Standing.part(least: have, inCompany: inCompany),
      from: last,
    );
    if (order != film.order) return;
    switch (verdict) {
      case TryAgain() || Refused(inCompany: true):
        // What has arrived stays, and only its end is asked for again.
        return _followVerdict(film, verdict);
      case FilmFollows(:final size, :final until)
          when (size ?? until ?? 0) > have:
        // The system goes on only with what it has kept itself. This is no such
        // part, so the film begins anew, and its size is known now.
        await _disk.delete(film.recipe.part);
        film
          ..total = size ?? film.total
          ..bytes = 0;
        return _followVerdict(film, const TryAgain(TryAgainReason.cut));
      case FilmFollows() ||
          Refused() ||
          BotCheck() ||
          PlaylistInstead() ||
          AskAgain():
        film.total = have;
        _inTurn(film.id, () => _finish(film, order)).ignore();
    }
  }

  /// Looks at what has arrived, and gives the film its name. What isn't one is
  /// deleted: then this says what it was. An [AskAgain] says that nobody knows
  /// whether it is whole; it stays where it is then.
  Future<Verdict?> _takeIn(_Film film) async {
    final Recipe(:part, :address) = film.recipe;
    final size = await _disk.length(part) ?? 0;
    final first = await _firstOf(part);
    var verdict = verdictOn(
      SiteAnswer(
        status: 200,
        headers: const {},
        first: first,
        isAllHttps: Uri.tryParse(address)?.isScheme('https') ?? false,
      ),
      Standing.nothing(inCompany: _hasCompany(film)),
      askedFrom: 0,
    );
    if (verdict is FilmFollows) {
      if (size < (film.said ?? 0)) {
        verdict = const TryAgain(TryAgainReason.cut);
      } else if (_isAClip(film.recipe, size)) {
        verdict = const Refused(status: 200, inCompany: false);
      } else if (film.said == null && film.total != size) {
        film.bytes = size;
        return AskAgain(from: size - 1);
      }
    }
    if (verdict is! FilmFollows) {
      await _disk.delete(part);
      film.bytes = 0;
      return verdict;
    }
    try {
      final ending = endingOf(first, addresses: [?Uri.tryParse(address)]);
      final file = await _nameFor(film, ending);
      await _disk.rename(part, file);
      _served(film);
      await _noteDone(film, file, size);
    } on DiskException catch (error) {
      // The film stays where it is, and gets its name at the next start.
      _ended(film, switch (error.trouble) {
        DiskTrouble.noSpace => StopReason.noSpace,
        DiskTrouble.tooLarge => StopReason.tooLarge,
        _ => StopReason.noAccess,
      });
    }
    return null;
  }

  /// Some sites give a short clip in the place of a film that is gone.
  bool _isAClip(Recipe recipe, int size) =>
      !recipe.justChosen &&
      recipe.size != null &&
      size < recipe.size! * _limits.clipShare;

  Future<List<int>> _firstOf(String file) async {
    final open = await File(file).open();
    try {
      return await open.read(_limits.pageLookBytes);
    } finally {
      await open.close();
    }
  }

  /// A free name for the film with this [ending], claimed. It never takes the
  /// place of a file that isn't ours.
  Future<String> _nameFor(_Film film, String ending) async {
    final Recipe(:target, place: (:folder, installation: _, id: _)) =
        film.recipe;
    final own = p.dirname(target);
    if (own != folder) await _disk.makeFolder(own, below: folder);
    // The name that it had already before a kill.
    if (film.file case final file? when file.startsWith(target)) {
      final size = await _disk.length(file);
      if (size == 0 || size == null && await _disk.claim(file)) return file;
    }
    for (var number = 1; number <= 100; number++) {
      final file = '$target${number == 1 ? '' : ' ($number)'}$ending';
      if (await _disk.length(file) != null) continue;
      // Written down first: a kill leaves no empty file that nobody knows.
      await _folder.changeJournal(film.id, (journal) => journal.named(file));
      if (await _disk.claim(file)) return film.file = file;
    }
    throw const DiskException(DiskTrouble.refused);
  }

  Future<void> _noteDone(_Film film, String file, int size) async {
    await _folder.noteInPlace(
      film.id,
      const Journal()
          .sized(size)
          .having(ByteRanges.none.add(0, size))
          .named(file),
    );
    await _system.dropPart(film.id);
    _queue.leave(film.id);
    film
      ..bytes = size
      ..total = size
      ..restNumbers();
    if (film.state is! StateRunning) {
      _say(film, StateRunning(bytes: size, total: size));
    }
    _say(film, StateDone(file, size: size));
  }

  // -- What follows ----------------------------------------------------------

  /// Runs [step], and lets a fault in it stop this film alone.
  Future<void> _guarded(_Film film, Future<void> Function() step) async {
    final order = film.order;
    try {
      await step();
    } on Object catch (error, trace) {
      _onFault?.call(faultOf(error, trace));
      if (order == film.order) _ended(film, StopReason.other);
    }
  }

  /// Lets [film] go on [after] a moment. It keeps its place, and looks as if
  /// nothing had happened.
  void _again(_Film film, Duration after) {
    final order = film.order;
    film.isAnotherTry = true;
    film.again?.cancel();
    film.again = Timer(after, () {
      if (_isOpen && order == film.order) _begin(film);
    });
  }

  void _waits(_Film film, WaitReason reason, {DateTime? until}) {
    film.restNumbers();
    final order = film.order;
    _say(film, StateWaiting(reason, bytes: film.bytes, total: film.total));
    _inTurn(film.id, () async {
      if (order != film.order) return;
      await _note(
        film.id,
        (journal) => journal
            .sized(film.total)
            .withTries(film.patience.tries)
            .waiting(reason, next: until),
      );
    }).ignore();
  }

  /// That [film] doesn't go on by itself, for [reason].
  void _ended(_Film film, StopReason reason) {
    film
      ..isWithSystem = false
      ..restNumbers();
    _queue.leave(film.id);
    final order = film.order;
    _say(film, StateStopped(reason, bytes: film.bytes, total: film.total));
    if (!_isOpen) return;
    _inTurn(film.id, () async {
      if (order != film.order) return;
      await _note(
        film.id,
        (journal) => journal.sized(film.total).stopped(reason),
      );
    }).ignore();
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
      // After a kill the film would go on, and the app says what it wants then.
    }
  }

  /// Does [work] for the film [id] when what was ordered for it before is done.
  /// Whoever gave the order has heard all that was told of it when this ends.
  Future<void> _inTurn(String id, Future<void> Function() work) async {
    if (!_isOpen) throw StateError('The executor is not attached.');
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

  // -- Those that were stopped in the system's progress ----------------------

  File get _stoppedThereFile => File(p.join(_folder.path, 'stopped_there'));

  Future<List<String>> _readStoppedThere() async {
    try {
      final lines = await _stoppedThereFile.readAsLines();
      return [
        for (final line in lines)
          if (isDownloadId(line)) line,
      ];
    } on FileSystemException {
      return const [];
    }
  }

  Future<void> _markStoppedThere(String id, {required bool isSo}) async {
    if (!(isSo ? _stoppedThere.add(id) : _stoppedThere.remove(id))) return;
    try {
      final beside = File('${_stoppedThereFile.path}.new');
      await beside.writeAsString(_stoppedThere.join('\n'), flush: true);
      await beside.rename(_stoppedThereFile.path);
    } on FileSystemException {
      // After a kill it would go on by itself, once.
    }
  }

  // -- What is told ----------------------------------------------------------

  void _say(_Film film, ExecutorState state, {bool isTick = false}) {
    final wasRunning = film.state is StateRunning;
    film.state = state;
    _tell(film.id, state, isTick: isTick);
    if (isTick) return;
    _tickWhenWanted();
    if (state is StateRunning) return _showProgress(film);
    final isDone = switch (state) {
      StateDone() => true,
      // Our engine goes on with it (`SharedExecutor`).
      StateStopped(reason: StopReason.playlist) => null,
      StateStopped() => false,
      _ => null,
    };
    if (wasRunning || isDone != null) {
      _progress?.end(film.id, film.words, isDone: isDone);
    }
  }

  void _showProgress(_Film film) {
    if (film case _Film(:final words?, :final total?)) {
      _progress?.show(film.id, words, bytes: film.bytes, total: total);
    }
  }

  void _tell(String id, ExecutorState state, {bool isTick = false}) {
    // What [attach] finds is its answer. Told as well, it would come after that,
    // and be older.
    if (!_isOpen || _events.isClosed) return;
    _events.add(ExecutorEvent(id, state, isTick: isTick));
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
      if (film.state is! StateRunning || !film.isWithSystem) continue;
      final _Film(:bytes, :total) = film;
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
        speed: speed,
        timeLeft: canTell
            ? Duration(seconds: math.max(0, ((total - bytes) / speed).ceil()))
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
    required this.total,
    required this.state,
    this.next,
    this.file,
  });

  final Recipe recipe;
  final Patience patience;
  final Speed speed;

  /// How much the system has of it, by what it last said.
  int bytes = 0;
  int? total;

  /// The size that the site gave for the answer that runs.
  int? said;

  /// What was told of it last.
  ExecutorState state;

  /// When a waiting one is tried again.
  final DateTime? next;

  /// The film's final path, once it has one.
  String? file;

  OrderWords? words;

  /// Goes up with each order. What was begun before that has nothing more to say.
  int order = 0;

  /// Whether Dart asks its site at this moment.
  bool isAsking = false;

  /// Whether the site has given something for the hand-over that runs.
  bool get isArriving => said != null || state is StateRunning;

  /// Whether the system has it, and by which hand-over.
  bool isWithSystem = false;
  int? number;

  /// How much there was at that hand-over.
  int from = 0;

  /// Whether the site is asked before the next one.
  bool mustAsk = false;

  /// Whether the next one is a try of its own, that nobody has ordered.
  bool isAnotherTry = false;

  /// How often in a row the site has refused it to the system.
  int turnedAway = 0;

  /// Ends when nothing asks for it or hands it over any more.
  Future<void> work = Future.value();
  Completer<void>? stopped;
  Timer? again;
  Timer? beginning;

  /// Since when it has been arriving.
  DateTime? growsSince;

  String get id => recipe.id;

  /// Whether it goes on by itself.
  bool get isToGoOn => switch (state) {
    StateQueued() ||
    StateStarting() ||
    StateRunning() ||
    StateWaiting() => true,
    StatePaused() || StateCancelled() || StateDone() || StateStopped() => false,
  };

  /// Ends what was begun here, but not what the system does.
  void leave() {
    order++;
    again?.cancel();
    beginning?.cancel();
    if (stopped case final stopped? when !stopped.isCompleted) {
      stopped.complete();
    }
    restNumbers();
  }

  void restNumbers() {
    beginning?.cancel();
    speed.forget();
    growsSince = null;
  }
}
