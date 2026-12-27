import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:meta/meta.dart';

import '../portable/portable_fields.dart';
import '../portable/portable_record.dart';
import '../portable/portable_records.dart';
import '../seal/code.dart';
import '../seal/seal_key.dart';
import '../seal/slow_key.dart';
import '../stores/extension_records.dart' show ExtensionRepository;
import 'sync_bundle.dart';
import 'sync_client.dart';
import 'sync_memory.dart';
import 'sync_space.dart';

/// How a round ended.
enum SyncResult {
  /// All that is new here was told, and all that is new there taken in.
  done,

  /// This device is in no space, or was taken out of it meanwhile.
  off,

  /// It has joined, and the other device hasn't told anything yet.
  waiting,

  /// The space is gone, ended on another device or unused for too long, or this
  /// device has lost its key. Only a new code helps.
  gone,

  /// The log is full, and this app is too old to put it together.
  tooOld,

  /// The server can't be reached, or wants to be left alone for a while.
  later,

  /// This device can't go on by itself: its secure store won't say what the key
  /// is.
  stuck,
}

/// What a round did.
@immutable
final class SyncRound {
  const SyncRound(
    this.result, {
    this.merged = const MergeOutcome(),
    this.retry,
  });

  final SyncResult result;

  /// What came from the others.
  final MergeOutcome merged;

  /// With [SyncResult.later]: how long the server wants to be left alone, where
  /// it says so.
  final Duration? retry;
}

/// Why no code came, or why one was not taken.
enum SyncTrouble {
  /// Not the letters of a code, no such code, or not any more.
  wrongCode,

  /// Too many tries, or too many spaces, from this address: for an hour.
  tooMany,

  /// The same, for the rest of the day.
  tooManyToday,

  /// No room for new ones on the server.
  full,

  /// The space of this device is gone: [SyncResult.gone].
  gone,

  /// It can't be reached, or is switched off.
  unreachable,

  /// This device can't: its secure store won't say, or refuses the key.
  stuck,
}

/// A code to be typed or scanned on another device, or why there is none.
typedef SyncInvitation = ({
  String? code,
  DateTime? until,
  SyncTrouble? trouble,
});

/// Takes the space of [shelf] away from this device, and has the [records] know that
/// it is in none: for [SyncEngine.endHere], and for where no engine can be made
/// because there is no server any more.
Future<void> forgetSpace(SyncShelf shelf, PortableRecords records) async {
  final wasWaiting = shelf.memory()?.isWaiting ?? false;
  await shelf.clear();
  if (wasWaiting) await records.noteNotJoined();
  await records.noteLeft();
}

/// The sync of one device: what it asks the server, when it is told to, and what
/// it makes of the answers. One thing at a time, in the order asked for.
///
/// **A round** sends what was changed here since the last one, and takes in what
/// the others have told, in one request where there is something to tell, and in
/// one where there isn't. The server only numbers what it gets. The merge is
/// [PortableRecords.mergeIn]'s, and does no harm twice: so every step is kept
/// after it is done, and whatever breaks off is done again.
///
/// **The time** that changes are stamped with is the server's. It is known from
/// the last answer, as long as this device's clock and its stopwatch agree on how
/// long ago that was. Else a round asks first and tells after.
final class SyncEngine {
  SyncEngine({
    required this._client,
    required this._records,
    required this._shelf,
    required this._device,
    required this._appVersion,
    this._onMerged,
    this._clock = DateTime.now,
    this._newStopwatch = Stopwatch.new,
    @visibleForTesting this._slowKey = _pairKey,
    @visibleForTesting this._mostCopy = kSyncMostPart * kSyncMostParts,
  });

  /// How many records go into one bundle at first.
  static const int _batch = 1000;

  final SyncClient _client;
  final PortableRecords _records;
  final SyncShelf _shelf;
  final ({String name, SyncDeviceKind kind}) Function() _device;
  final String Function() _appVersion;

  /// Hears what a merge asks for, before that counts as taken in: what is asked
  /// for once doesn't come again.
  final Future<void> Function(MergeOutcome outcome)? _onMerged;
  final DateTime Function() _clock;
  final Stopwatch Function() _newStopwatch;
  final Future<SealKey> Function(String code) _slowKey;
  final int _mostCopy;

  Future<void> _last = Future.value();

  /// Counts the ends: what was begun before one stops at its next step.
  int _epoch = 0;

  /// Whether the database was found to have all that the shelf says was taken in.
  /// Nobody changes the file while the app runs, so once is enough.
  bool _hasFile = false;

  /// What is being taken in, which nothing can stop.
  Future<void> _merging = Future.value();

  ({DateTime server, DateTime here, Stopwatch since})? _heard;

  /// The code that was typed last, and its key. That one takes a weak device
  /// seconds, so another try with the same code doesn't make it anew.
  ({String code, Future<SealKey> key})? _typed;

  static Future<SealKey> _pairKey(String code) => slowKey(code, salt: pairSalt);

  Future<SealKey> _keyOfTyped(String code) {
    if (_typed case (code: final typed, :final key) when typed == code) {
      return key;
    }
    final key = _slowKey(code);
    _typed = (code: code, key: key);
    key.then<void>(
      (_) {},
      onError: (_) {
        if (_typed?.key == key) _typed = null;
      },
    );
    return key;
  }

  /// Asks and tells. With [mayPack] it also puts the log together, when the
  /// server says it is long: that reads everything there is.
  Future<SyncRound> round({bool mayPack = true}) => _inTurn(
    (epoch) => _Run(this, epoch).round(mayPack: mayPack),
    ended: const SyncRound(SyncResult.off),
  );

  /// Makes a space for a device that is in none. The server hears of it with the
  /// first [invite].
  Future<void> beginHere() =>
      _inTurn((epoch) => _Run(this, epoch).beginHere(), ended: null);

  /// A code for another device: makes the space first, where this is the first
  /// one, and puts what is here into it.
  ///
  /// [left] is done once nobody looks for the code any more: then none is made.
  Future<SyncInvitation> invite({Future<void>? left}) => _inTurn(
    (epoch) => _Run(this, epoch, left).invite(),
    ended: (code: null, until: null, trouble: SyncTrouble.unreachable),
  );

  /// Comes into the space of the device that shows [typed]. Null when it has:
  /// the next [round] takes in what the others have. For a device that is in no
  /// space, or alone in one: that one goes by itself, after a week.
  ///
  /// [left] is done once whoever typed it has gone: then it comes into nothing.
  Future<SyncTrouble?> join(String typed, {Future<void>? left}) => _inTurn(
    (epoch) => _Run(this, epoch, left).join(typed),
    ended: SyncTrouble.unreachable,
  );

  /// Takes [names] off [SyncMemory.addonsWithoutAddress]: the person knows of
  /// them.
  Future<void> forgetAddons(Set<String> names) =>
      _inTurn((epoch) => _Run(this, epoch).forgetAddons(names), ended: null);

  /// Ends the sync here, at once: what runs stops at its next step, and nothing
  /// comes in after this is done. It asks the server nothing, and what was synced
  /// stays.
  Future<void> endHere() async {
    _epoch++;
    _client.giveUp();
    _heard = null;
    _typed = null;
    await _merging;
    await forgetSpace(_shelf, _records);
  }

  /// Stops what runs, and nothing else: another engine goes on from what was
  /// kept.
  Future<void> stop() async {
    _epoch++;
    _client.giveUp();
    await _merging;
  }

  /// Says goodbye to the other devices, if that is quickly done, and ends the
  /// sync here.
  Future<void> leave() async {
    final goodbye = _inTurn(
      (epoch) => _Run(this, epoch).sayGoodbye(),
      ended: null,
    );
    await goodbye.timeout(const Duration(seconds: 5), onTimeout: () {});
    await endHere();
  }

  /// Deletes the space on the server, and with it the sync on all devices. False
  /// when the server couldn't be asked: then nothing has changed.
  Future<bool> endEverywhere() async {
    final isGone = await _inTurn((epoch) async {
      final SyncSpace? space;
      try {
        space = await _shelf.space();
      } on Object {
        return false;
      }
      if (space == null) return true;
      return switch (await _client.forget(space)) {
        null || SyncRefused(why: SyncRefusal.gone) => true,
        _ => false,
      };
    }, ended: true);
    if (isGone) await endHere();
    return isGone;
  }

  Future<T> _inTurn<T>(Future<T> Function(int epoch) work, {required T ended}) {
    final epoch = _epoch;
    final done = _last.then((_) async {
      try {
        return epoch == _epoch ? await work(epoch) : ended;
      } on _Ended {
        return ended;
      }
    });
    _last = done.then((_) {}, onError: (_) {});
    return done;
  }

  /// The server's time, or null when it isn't sure enough.
  DateTime? get _now {
    final heard = _heard;
    if (heard == null) return null;
    final passed = heard.since.elapsed;
    final here = _clock().difference(heard.here);
    if ((here - passed).abs() > const Duration(minutes: 2)) return null;
    return heard.server.add(passed);
  }

  void _hear(DateTime server) => _heard = (
    server: server,
    here: _clock(),
    since: _newStopwatch()..start(),
  );
}

/// The sync was ended while something ran, or nobody waits for it any more.
final class _Ended implements Exception {
  const _Ended();
}

/// The copy on the server is damaged, and nothing else has what stands in it.
final class _Damaged implements Exception {
  const _Damaged();
}

typedef _Id = (PortableKind, String?, String);

/// When something was said of a thing, and whether that set it.
typedef _LastWord = ({int atMs, bool isSet});

/// What a device has of a space.
enum _Hold {
  /// All that it needs.
  whole,

  /// Nothing: it is in none.
  none,

  /// Its place in the space, but not the key any more.
  lost,

  /// The secure store won't say.
  locked,
}

/// One thing that the engine does, in its turn.
final class _Run {
  _Run(this._engine, this._epoch, [this._left]) {
    _left?.then((_) => _hasLeft = true).ignore();
  }

  final SyncEngine _engine;
  final int _epoch;

  /// Done once whoever waits for this has gone.
  final Future<void>? _left;
  bool _hasLeft = false;

  late SyncSpace _space;
  late SyncMemory _memory;
  MergeOutcome _merged = const MergeOutcome();

  /// Whether the server has already said what is new, and that its log is long.
  bool _hasAsked = false;
  bool _shallPack = false;

  /// Whether the server knew less than this device, so that all has to be told
  /// again.
  bool _hasLost = false;

  /// What was taken in by a device that has just come in, and when each was
  /// changed: that much it needn't tell.
  Map<_Id, int>? _known;

  /// Whether this device is just coming in, and has told nothing yet. What the
  /// others have set last stands on it, whatever was set here before: that may have
  /// a later time by nothing but this device's first look at it. Once it has told
  /// something the times alone count, as they do for the others.
  bool _comesIn = false;

  /// Whether this round has taken something in.
  bool _hasMerged = false;

  /// The last word of the others on each thing that they have set, for a device
  /// that is just coming in: when that was, and whether it is set by it.
  final Map<_Id, _LastWord> _last = {};

  /// What that comes from: the last word of the people and of each restore, and the
  /// restores that were undone, which can be told of later than their words.
  final Map<_Id, Map<String?, _LastWord>> _words = {};
  final Set<String> _undone = {};

  /// Why the server refused what was asked last, when that ended the round.
  SyncAnswer? _refusal;

  PortableRecords get _records => _engine._records;

  /// Looks up the space. Everything else needs a [_Hold.whole] one.
  Future<_Hold> _begin() async {
    final memory = _engine._shelf.memory();
    if (memory == null) return _Hold.none;
    final SyncSpace? space;
    try {
      space = await _still(_engine._shelf.space());
    } on _Ended {
      rethrow;
    } on Object {
      return _Hold.locked;
    }
    if (space == null) return _Hold.lost;
    _space = space;
    _memory = memory;
    // An app that is newer now reads what the older one couldn't.
    final newer = memory.newerSince;
    if (newer != null && newer != _engine._appVersion()) {
      await _keep(memory.copyWith(n: 0, newerSince: () => null));
    }
    // An older file was put in the place of the database, or it was made anew:
    // everything is taken in once more, and what the others lack is told from the
    // start. The places in the file count anew, so the cursor says nothing there.
    if (!_engine._hasFile && _memory.n > 0) {
      final taken = await _still(_records.takenUpTo(_memory.deviceId));
      if (taken < _memory.n) {
        await _keep(
          _memory.copyWith(n: 0, cursor: () => null, hasToldAll: false),
        );
        _known = {};
      }
      _engine._hasFile = true;
    }
    return _Hold.whole;
  }

  Future<T> _still<T>(Future<T> work) async {
    final result = await work;
    if (_engine._epoch != _epoch) throw const _Ended();
    return result;
  }

  /// [_still], for a step that is only for whoever waits: once they have gone it
  /// isn't begun, or its end isn't waited for.
  Future<T> _whileWanted<T>(Future<T> Function() work) async {
    if (_hasLeft) throw const _Ended();
    final left = _left;
    if (left == null) return _still(work());
    return _still(
      Future.any([work(), left.then<T>((_) => throw const _Ended())]),
    );
  }

  Future<void> _keep(SyncMemory memory) async {
    _memory = memory;
    await _still(_engine._shelf.keep(memory));
  }

  SyncRound _end(SyncResult result, {Duration? retry}) =>
      SyncRound(result, merged: _merged, retry: retry);

  /// The end of a round that [answer] stops.
  SyncRound _stopped(SyncAnswer answer) {
    _refusal = answer;
    return switch (answer) {
      SyncRefused(why: SyncRefusal.gone) => _end(SyncResult.gone),
      SyncRefused(:final retry) => _end(SyncResult.later, retry: retry),
      _ => _end(SyncResult.later),
    };
  }

  Future<SyncRound> round({
    required bool mayPack,
    bool isInviting = false,
  }) async {
    try {
      return await _round(mayPack: mayPack, isInviting: isInviting);
    } on _Damaged {
      // The next one who puts the log together mends it, and nothing counts as
      // taken in until then.
      return _end(
        _memory.isWaiting ? SyncResult.waiting : SyncResult.later,
        retry: const Duration(hours: 1),
      );
    }
  }

  Future<SyncRound> _round({
    required bool mayPack,
    required bool isInviting,
  }) async {
    switch (await _begin()) {
      case _Hold.whole:
        break;
      case _Hold.none:
        return const SyncRound(SyncResult.off);
      case _Hold.lost:
        return const SyncRound(SyncResult.gone);
      case _Hold.locked:
        return const SyncRound(SyncResult.stuck);
    }
    final isLonely = _memory.isAlone && !isInviting;
    // Nobody can have come yet.
    if (isLonely && !_memory.hasInvited) return _end(SyncResult.done);
    if (_memory.isWaiting || isLonely || _engine._now == null) {
      if (await _look() case final SyncRound stopped) {
        if (!isLonely || stopped.result != SyncResult.gone) return stopped;
        // Nobody came within a week. The next code makes it anew.
        await _keep(SyncMemory.fresh());
        return _end(SyncResult.done);
      }
    }
    // Nobody is there to hear it.
    if (_memory.isAlone && !isInviting) return _finish();
    final now = _engine._now;
    if (now == null) return _end(SyncResult.later);
    // Nothing is there yet: what is here begins it.
    if (_memory.n == 0) {
      if (await _copy(now) case final SyncRound stopped) return stopped;
      // Else another device was first, and hasn't what is here.
      if (_memory.n == 0 || _memory.cursor != null) return _finish();
    }
    return await _tell(now, mayPack: mayPack) ?? await _finish();
  }

  Future<SyncRound> _finish() async {
    await _keep(_memory.copyWith(syncedAt: _engine._clock()));
    return _end(SyncResult.done);
  }

  /// Asks what is new, and tells nothing. A round that stops here, or null.
  Future<SyncRound?> _look() async {
    final answer = await _ask();
    if (answer is! SyncTold) return _stopped(answer);
    if (_memory.isWaiting) {
      if (answer.n == 0) {
        await _still(_engine._records.noteWaiting(now: answer.now));
        return _end(SyncResult.waiting);
      }
      _known = {};
      _comesIn = true;
      // From the first word of the others on, also where the rest comes later:
      // what somebody deletes in between is told ([_isOwnMatter]).
      if (_memory.cameAtMs == null) {
        await _keep(
          _memory.copyWith(cameAtMs: answer.now.millisecondsSinceEpoch),
        );
      }
    }
    await _take(answer);
    _comesIn = false;
    if (_memory.isWaiting) await _keep(_memory.copyWith(isWaiting: false));
    return null;
  }

  Future<SyncAnswer> _ask({
    bool make = false,
    String? add,
    ({int upto, String body})? copy,
  }) async {
    var answer = await _still(
      _engine._client.ask(
        _space,
        after: _memory.n,
        make: make,
        add: add,
        copy: copy,
      ),
    );
    final told = switch (answer) {
      final SyncTold told => told,
      SyncRefused(:final told) => told,
      SyncUnreachable() => null,
    };
    if (told == null) return answer;
    _engine._hear(told.now);
    if (told.n < _memory.n) {
      // The server has lost something, or the space was made anew: from the
      // start, with all that is here.
      _hasLost = true;
      await _keep(
        _memory.copyWith(n: 0, cursor: () => null, hasToldAll: false),
      );
      if (told.n > 0) {
        answer = await _still(_engine._client.ask(_space, after: 0));
      }
    }
    return answer;
  }

  /// Takes in what [told] says is new. Throws [_Damaged].
  Future<void> _take(SyncTold told) async {
    if (_comesIn) await _hearLast(told);
    if (told.copy case (:final upto, :final body)) {
      if (!await _open(body, now: told.now)) throw const _Damaged();
      await _took(upto);
    }
    for (final news in told.news) {
      await _open(news.body, now: told.now, at: news.at);
      await _took(news.n);
    }
    await _took(told.n, isAlone: told.isAlone);
    _hasAsked = true;
    _shallPack = told.shallPack;
  }

  /// Everything up to the bundle [n] is taken in. The database says so before the
  /// shelf does: an app that ends in between only takes that one in once more.
  Future<void> _took(int n, {bool? isAlone}) async {
    if (await _still(_records.takenUpTo(_memory.deviceId)) != n) {
      await _still(_records.noteTaken(_memory.deviceId, n));
    }
    await _keep(_memory.copyWith(n: n, isAlone: isAlone));
  }

  /// Takes in what is in [body]: news told [at] that time, or a copy. False when
  /// it is damaged.
  Future<bool> _open(String body, {required DateTime now, DateTime? at}) async {
    try {
      await for (final piece in openSyncBundle(
        _space.key,
        body,
        isCopy: at == null,
      )) {
        if (_engine._epoch != _epoch) throw const _Ended();
        if (piece.head case final head?) _meet(head, at);
        if (piece.unknown > 0 || piece.isNewer) _meetNewer(piece.unknown);
        if (piece.records.isEmpty) continue;
        final records = _comesIn
            ? [
                for (final one in piece.records)
                  // Nobody knows when it was set, as after a backup from a device
                  // that was in no sync. It is what they have all the same, and
                  // comes before what gives way here.
                  one.changedAtMs <= 0 && _isSet(one)
                      ? one.at(1, one.body)
                      : one,
              ]
            : piece.records;
        // The first merge puts a mark that is ahead back to the time that this
        // device came in at. What somebody deletes while the rest is taken in is
        // later than that ([_isOwnMatter]), if only by a moment.
        final time = _hasMerged
            ? _engine._now ?? now.add(const Duration(milliseconds: 1))
            : now;
        _hasMerged = true;
        final merging = _records.mergeIn(
          records,
          now: time,
          setByOthers: {
            if (_comesIn)
              for (final one in records)
                if (_last[one.id]?.isSet ?? false) one.id,
          },
        );
        _engine._merging = merging.then((_) {}, onError: (_) {});
        final merged = await _still(merging);
        _merged += merged;
        if (_engine._onMerged case final hear?) await _still(hear(merged));
        if (merged.addonsWithoutAddress.isNotEmpty) {
          _memory = _memory.copyWith(
            addonsWithoutAddress: {
              ..._memory.addonsWithoutAddress,
              ...merged.addonsWithoutAddress,
            },
          );
        }
        for (final record in records) {
          _known?[record.id] = record.changedAtMs;
        }
      }
    } on SealNewer {
      _meetNewer(0);
    } on SealBroken {
      // Nobody can open that. What follows some news is worth as much.
      return false;
    }
    return true;
  }

  /// Fills [_last] from [told], before anything of it is taken in.
  Future<void> _hearLast(SyncTold told) async {
    for (final (body, isCopy) in [
      if (told.copy case final copy?) (copy.body, true),
      for (final news in told.news) (news.body, false),
    ]) {
      try {
        await for (final piece in openSyncBundle(
          _space.key,
          body,
          isCopy: isCopy,
        )) {
          if (_engine._epoch != _epoch) throw const _Ended();
          for (final one in piece.records) {
            if (one.kind == PortableKind.undone) _undone.add(one.key);
            if (!_canBeSet(one.kind)) continue;
            final word = (
              atMs: min(one.changedAtMs, told.now.millisecondsSinceEpoch),
              isSet: _isSet(one),
            );
            final words = _words[one.id] ??= {};
            final last = words[one.restore];
            if (last == null || _isLater(word, last)) {
              words[one.restore] = word;
            }
          }
        }
      } on SealNewer {
        // [_open] says so.
      } on SealBroken {
        // The same.
      }
    }
    _last.clear();
    for (final MapEntry(key: id, value: words) in _words.entries) {
      for (final MapEntry(key: restore, value: word) in words.entries) {
        if (_undone.contains(restore)) continue;
        final last = _last[id];
        if (last == null || _isLater(word, last)) _last[id] = word;
      }
    }
  }

  static bool _isLater(_LastWord one, _LastWord other) =>
      one.atMs > other.atMs || one.atMs == other.atMs && one.isSet;

  static bool _canBeSet(PortableKind kind) =>
      kind == PortableKind.setting ||
      kind == PortableKind.extension ||
      kind == PortableKind.repository;

  static bool _isSet(PortableRecord record) =>
      _canBeSet(record.kind) &&
      record.body != null &&
      (record.kind != PortableKind.repository ||
          record.body!['state'] != ExtensionRepository.removedState);

  void _meet(SyncHead head, DateTime? at) {
    final device = head.device;
    // Who wrote a copy knew who was there. Who isn't in it has left.
    var memory = at == null ? _memory.copyWith(others: const []) : _memory;
    for (final one in head.others) {
      memory = memory.withDevice(one);
    }
    _memory = head.isLeaving
        ? memory.withoutDevice(device.id)
        : memory.withDevice(
            SyncDevice(
              id: device.id,
              name: device.name,
              kind: device.kind,
              seenAt: at ?? device.seenAt,
            ),
          );
  }

  void _meetNewer(int unknown) {
    _merged += MergeOutcome(unknown: unknown);
    _memory = _memory.copyWith(newerSince: _engine._appVersion);
  }

  SyncDevice get _me {
    final (:name, :kind) = _engine._device();
    return SyncDevice(
      id: _memory.deviceId,
      name: name,
      kind: kind,
      seenAt: _engine._now,
    );
  }

  /// The records that changed here after [cursor], [SyncEngine._batch] at a time,
  /// and where to go on after each.
  Stream<(List<PortableRecord>, String)> _changes(
    DateTime now,
    String? cursor,
  ) async* {
    var some = <PortableRecord>[];
    for (var after = cursor; ;) {
      final page = await _still(
        _records.read(scope: PortableScope.sync, now: now, after: after),
      );
      some.addAll(page.records);
      after = page.next;
      if (page.isLast || some.length >= SyncEngine._batch) {
        yield (some, page.next);
        some = [];
      }
      if (page.isLast) return;
    }
  }

  /// Whether [one] is a deletion from before this device came: somebody who
  /// cleared a TV's history last month didn't mean the phone's.
  bool _isOwnMatter(PortableRecord one) =>
      one.isDeleted && one.changedAtMs <= (_memory.cameAtMs ?? 0);

  /// Tells what was changed here, and takes in what is new. A round that stops
  /// here, or null.
  Future<SyncRound?> _tell(DateTime now, {required bool mayPack}) async {
    _hasLost = false;
    await for (final (all, next) in _changes(now, _memory.cursor)) {
      final some = [
        for (final one in all)
          if (_known?[one.id] != one.changedAtMs &&
              (_memory.hasToldAll || !_isOwnMatter(one)))
            one,
      ];
      if (some.isNotEmpty || !_memory.hasToldSelf) {
        for (final body in await _bundles(some)) {
          if (await _add(body, now) case final SyncRound stopped) {
            return stopped;
          }
          // Not from here on, but from the start.
          if (_hasLost) return _tell(now, mayPack: mayPack);
        }
        _memory = _memory.copyWith(hasToldSelf: true);
      }
      await _keep(_memory.copyWith(cursor: () => next));
    }
    if (!_memory.hasToldAll) await _keep(_memory.copyWith(hasToldAll: true));
    if (!_hasAsked) {
      final answer = await _ask();
      if (answer is! SyncTold) return _stopped(answer);
      await _take(answer);
      if (_hasLost) return _tell(now, mayPack: mayPack);
    }
    if (_shallPack && mayPack) {
      // Whether that is taken matters to nobody now.
      await _copy(now);
    }
    return null;
  }

  /// Hangs [body] on the log, which is put together first when it is full. A
  /// round that stops here, or null.
  Future<SyncRound?> _add(String body, DateTime now) async {
    for (var tries = 0; ; tries++) {
      final answer = await _ask(add: body);
      if (answer is SyncTold) {
        await _take(answer);
        return null;
      }
      if (answer case SyncRefused(why: SyncRefusal.pack, :final told?)
          when tries < 2) {
        await _take(told);
        if (_memory.newerSince != null) return _end(SyncResult.tooOld);
        if (await _copy(now) case final SyncRound stopped) return stopped;
        continue;
      }
      return _stopped(answer);
    }
  }

  /// [some] as bundles, each of a length that the server takes.
  Future<List<String>> _bundles(List<PortableRecord> some) async {
    final writer = SyncBundleWriter(_space.key, SyncHead(device: _me));
    await _still(writer.add(some));
    final body = await _still(writer.close());
    if (body.length <= kSyncMostAdd) return [body];
    // One that is too long by itself stays here: nothing of what travels is.
    if (some.length < 2) return const [];
    final half = some.length ~/ 2;
    return [
      ...await _bundles(some.sublist(0, half)),
      ...await _bundles(some.sublist(half)),
    ];
  }

  /// Puts everything that is here in the place of what the server has up to now,
  /// but not where a newer app has told something. A round that stops here, or
  /// null.
  Future<SyncRound?> _copy(DateTime now) async {
    for (var tries = 0; ; tries++) {
      // What it couldn't read would be lost with the log.
      if (_memory.newerSince != null && _memory.n > 0) return null;
      if (_memory.cameAtMs == null) {
        _memory = _memory.copyWith(cameAtMs: now.millisecondsSinceEpoch);
      }
      final isFirst = _memory.n == 0;
      final there = _There();
      if (!isFirst) {
        await for (final (some, _) in _changes(now, null)) {
          there.own.addAll([
            for (final one in some)
              if (_isOwnMatter(one)) one.id,
          ]);
        }
        final answer = await _still(_engine._client.ask(_space, after: 0));
        if (answer is! SyncTold) return _stopped(answer);
        // Another device has just done it.
        if ((answer.copy?.upto ?? 0) >= _memory.n) return null;
        await _lookAt(answer, there);
      }
      final (body, next) = await _fitting(now, there);
      if (body == null) return _end(SyncResult.later);
      // The server takes no more than that until a second device has come.
      if (_memory.isAlone && body.length > kSyncMostPart) return null;
      final answer = await _ask(copy: (upto: _memory.n, body: body));
      if (answer case SyncRefused(why: SyncRefusal.pack, :final told?)
          when tries < 2) {
        // Another device was first: with what that one has told, once more.
        await _take(told);
        continue;
      }
      if (answer is! SyncTold) return _stopped(answer);
      if (isFirst && answer.isKept) {
        _memory = _memory.copyWith(
          cursor: () => next,
          hasToldSelf: true,
          hasToldAll: true,
        );
      }
      await _take(answer);
      return null;
    }
  }

  /// Notes in [there] what of [told] a copy by this device would lose.
  Future<void> _lookAt(SyncTold told, _There there) async {
    final bodies = [
      if (told.copy case (upto: _, :final body)) (body, true),
      for (final one in told.news)
        if (one.n <= _memory.n) (one.body, false),
    ];
    for (final (body, isCopy) in bodies) {
      try {
        await for (final piece in openSyncBundle(
          _space.key,
          body,
          isCopy: isCopy,
        )) {
          if (_engine._epoch != _epoch) throw const _Ended();
          piece.records.forEach(there.note);
        }
      } on SealBroken {
        // As when it was taken in.
      }
    }
    there.noteRestored();
  }

  /// All that is here, sealed, and where to go on after it. When that is more than
  /// the server takes it leaves out what is missed least ([_Weights.cut]). Null
  /// when nothing helps.
  Future<(String?, String)> _fitting(DateTime now, _There there) async {
    var cut = const _Cut();
    for (var tries = 0; ; tries++) {
      final weights = _Weights();
      final (body, next) = await _everything(now, there, cut, weights);
      if (body.length <= _engine._mostCopy) return (body, next);
      if (tries == 4) return (null, next);
      cut = weights.cut(
        to: 0.9 * weights.all * _engine._mostCopy / body.length,
        after: cut,
      );
    }
  }

  /// One copy of all that is here, without what [cut] says.
  Future<(String, String)> _everything(
    DateTime now,
    _There there,
    _Cut cut,
    _Weights weights,
  ) async {
    final writer = SyncBundleWriter(
      _space.key,
      SyncHead(device: _me, others: _memory.others),
      isCopy: true,
    );
    Future<void> add(List<PortableRecord> all) async {
      final some = cut.isShort ? [for (final one in all) _short(one)] : all;
      weights.add(some, await _still(writer.add(some)));
    }

    final met = <_Id>{};
    var next = '';
    await for (final (some, after) in _changes(now, null)) {
      final records = <PortableRecord>[];
      for (final one in some) {
        if (_isOwnMatter(one) && !there.gone.contains(one.id)) continue;
        if (there.has(one.id)) met.add(one.id);
        if (!cut.leavesOut.contains(one.id)) records.add(there.whole(one));
      }
      if (records.isNotEmpty) await add(records);
      next = after;
    }
    final only = [
      for (final one in there.only(met))
        if (!cut.leavesOut.contains(one.id)) one,
    ];
    if (only.isNotEmpty) await add(only);
    return (await _still(writer.close()), next);
  }

  /// [record] without its description, which the other side keeps, or finds with
  /// the title itself.
  static PortableRecord _short(PortableRecord record) => switch (record.body) {
    final body? when body.containsKey(_Weights.description) => record.at(
      record.changedAtMs,
      {...body}..remove(_Weights.description),
    ),
    _ => record,
  };

  Future<void> beginHere() async {
    if (await _begin() == _Hold.none) await _make();
  }

  Future<void> forgetAddons(Set<String> names) async {
    if (await _begin() != _Hold.whole) return;
    await _keep(
      _memory.copyWith(
        addonsWithoutAddress: _memory.addonsWithoutAddress.difference(names),
      ),
    );
  }

  Future<void> _make() async {
    _space = SyncSpace.fresh();
    _memory = SyncMemory.fresh();
    await _still(_engine._shelf.begin(_space, _memory));
  }

  Future<SyncInvitation> invite() async {
    SyncInvitation troubled(SyncTrouble trouble) =>
        (code: null, until: null, trouble: trouble);
    SyncInvitation none(SyncAnswer answer) => troubled(_troubleOf(answer));
    final hold = await _begin();
    final isNew = hold == _Hold.none;
    switch (hold) {
      case _Hold.whole:
        break;
      case _Hold.none:
        await _make();
      case _Hold.lost:
        return none(const SyncRefused(SyncRefusal.gone));
      case _Hold.locked:
        return troubled(SyncTrouble.stuck);
    }
    if (_memory.isAlone) {
      // It may have gone since: a space that nobody joins lasts a week.
      final made = await _ask(make: true);
      if (made is! SyncTold) {
        if (isNew) await _still(_engine._shelf.clear());
        return none(made);
      }
      await _take(made);
    }
    final before = await round(mayPack: true, isInviting: true);
    if (before.result != SyncResult.done) {
      return none(
        before.result == SyncResult.gone
            ? const SyncRefused(SyncRefusal.gone)
            : _refusal ?? const SyncUnreachable(),
      );
    }
    // Kept before the code is out: somebody may come with it even if this ends
    // here.
    await _keep(_memory.copyWith(hasInvited: true));
    for (var tries = 0; ; tries++) {
      final code = newCode(kDeviceCodeLetters);
      final key = await _whileWanted(() => _engine._slowKey(code));
      final until = _engine._clock().add(const Duration(minutes: 10));
      final answer = await _still(
        _engine._client.leave(
          _space,
          key.idFor('pair'),
          key
              .derive('pair')
              .seal(
                utf8.encode(jsonEncode({'v': 1, 's': _space.toSecret()})),
                of: 'pair',
              ),
        ),
      );
      if (answer == null) return (code: code, until: until, trouble: null);
      if (answer case SyncRefused(why: SyncRefusal.taken) when tries < 2) {
        continue;
      }
      return none(answer);
    }
  }

  SyncTrouble _troubleOf(SyncAnswer answer) => switch (answer) {
    SyncRefused(why: SyncRefusal.unknown) => SyncTrouble.wrongCode,
    SyncRefused(why: SyncRefusal.limit, :final retry)
        when retry != null && retry > const Duration(hours: 1) =>
      SyncTrouble.tooManyToday,
    SyncRefused(why: SyncRefusal.limit) => SyncTrouble.tooMany,
    SyncRefused(why: SyncRefusal.full) => SyncTrouble.full,
    SyncRefused(why: SyncRefusal.gone) => SyncTrouble.gone,
    _ => SyncTrouble.unreachable,
  };

  Future<SyncTrouble?> join(String typed) async {
    final code = readCode(typed, kDeviceCodeLetters);
    if (code == null) return SyncTrouble.wrongCode;
    // Whoever types another code while the first one waits has been joining since
    // the first, and still is where the second is wrong.
    bool isWaiting() => _engine._shelf.memory()?.isWaiting ?? false;
    try {
      // Before the key, which a weak device takes seconds for.
      if (!isWaiting()) await _whileWanted(_records.noteJoining);
      return await _joinBy(code);
    } finally {
      // What was changed here meanwhile has its time, however long the server
      // can't be reached.
      isWaiting()
          ? await _records.noteWaiting()
          : await _records.noteNotJoined();
    }
  }

  Future<SyncTrouble?> _joinBy(String code) async {
    final key = await _whileWanted(() => _engine._keyOfTyped(code));
    final (body, refused) = await _whileWanted(
      () => _engine._client.take(key.idFor('pair')),
    );
    if (body == null) return _troubleOf(refused!);
    final SyncSpace? space;
    try {
      final open = key.derive('pair').open(body, of: 'pair');
      space = switch (jsonDecode(utf8.decode(open))) {
        {'v': 1, 's': final String secret} => SyncSpace.fromSecret(secret),
        _ => null,
      };
    } on SealBroken {
      return SyncTrouble.wrongCode;
    }
    if (space == null) return SyncTrouble.wrongCode;
    await _still(_records.noteJoiningOther());
    await _still(
      _engine._shelf.begin(space, SyncMemory.fresh(isWaiting: true)),
    );
    _engine._typed = null;
    return null;
  }

  Future<void> sayGoodbye() async {
    if (await _begin() != _Hold.whole) return;
    if (_memory.isAlone || _memory.isWaiting) return;
    final writer = SyncBundleWriter(
      _space.key,
      SyncHead(device: _me, isLeaving: true),
    );
    await _ask(add: await _still(writer.close()));
  }
}

/// What stands on the server and would be lost with it when a copy of what this
/// device has takes its place.
final class _There {
  final Map<_Id, PortableRecord> _shared = {};

  /// What was deleted in this space.
  final Set<_Id> gone = {};

  /// What this device had deleted before it came, and the others may well have.
  final Set<_Id> own = {};

  /// Whether a device may have been told of something of [kind] that it couldn't
  /// keep: an extension that isn't installed here, an add-on without its address,
  /// a setting that this version doesn't take.
  static bool isKept(PortableKind kind) =>
      kind == PortableKind.extension ||
      kind == PortableKind.repository ||
      kind == PortableKind.setting;

  /// What restores have written, until it is known which of them were undone.
  final List<PortableRecord> _restored = [];
  final Set<String> _undone = {};

  void note(PortableRecord record) {
    if (record.kind == PortableKind.undone) {
      _undone.add(record.key);
    } else if (record.restore == null) {
      _note(record);
    } else if (record.isDeleted ||
        isKept(record.kind) ||
        own.contains(record.id)) {
      _restored.add(record);
    }
  }

  /// Everything was noted: what the restores have written counts too, but for those
  /// that were undone.
  void noteRestored() {
    _restored
      ..removeWhere((record) => _undone.contains(record.restore))
      ..forEach(_note)
      ..clear();
  }

  void _note(PortableRecord record) {
    if (record.isDeleted) gone.add(record.id);
    if (!isKept(record.kind) && !own.contains(record.id)) return;
    final before = _shared[record.id];
    if (before == null || record.changedAtMs >= before.changedAtMs) {
      _shared[record.id] = record;
    }
  }

  bool has(_Id id) => _shared.containsKey(id);

  /// What nobody else would hear of, as this device has none of [met]. Nothing of
  /// a profile that was deleted: it would make that one anew, without a name.
  List<PortableRecord> only(Set<_Id> met) => [
    for (final MapEntry(key: id, value: record) in _shared.entries)
      if (!met.contains(id) &&
          !gone.contains((PortableKind.profile, null, record.profile ?? '')))
        record,
  ];

  /// [here], an extension that another device has installed and this one hasn't,
  /// as installed all the same: each device looks after its own.
  PortableRecord whole(PortableRecord here) {
    final (body, told) = (here.body, _shared[here.id]?.body);
    if (here.kind != PortableKind.extension ||
        body == null ||
        told?[PortableFields.isInstalled] != true ||
        body[PortableFields.isInstalled] == true) {
      return here;
    }
    return here.at(here.changedAtMs, {
      ...body,
      PortableFields.isInstalled: true,
      PortableFields.origin: ?told![PortableFields.origin],
    });
  }
}

/// What a copy leaves out.
final class _Cut {
  const _Cut({this.isShort = false, this.leavesOut = const {}});

  /// Whether titles go without their descriptions.
  final bool isShort;
  final Set<_Id> leavesOut;
}

/// How long the records of a copy are, before they are packed.
final class _Weights {
  static const String description = 'description';

  int all = 0;
  int _descriptions = 0;

  /// The places in episodes, the marks and the deletions, and the titles.
  final List<_Weight> _light = [], _titles = [];

  void add(List<PortableRecord> records, List<int> lengths) {
    for (final (i, record) in records.indexed) {
      final length = lengths[i];
      all += length;
      final text = record.body?[description];
      final short = text is String ? text.length : 0;
      _descriptions += short;
      final weight = (
        id: record.id,
        atMs: record.changedAtMs,
        length: length - short,
      );
      switch (record.kind) {
        case PortableKind.title || PortableKind.bookmark when !record.isDeleted:
          _titles.add(weight);
        case PortableKind.episode || PortableKind.watched:
          _light.add(weight);
        case PortableKind.profile:
          break;
        case _ when record.isDeleted:
          _light.add(weight);
        case _:
          break;
      }
    }
  }

  /// What to leave out [after] an earlier cut, so that [to] letters are left:
  /// first the descriptions, then the oldest places, marks and deletions, and the
  /// oldest titles only where those alone are too much.
  _Cut cut({required double to, required _Cut after}) {
    int sum(List<_Weight> some) =>
        some.fold(0, (sum, weight) => sum + weight.length);
    final (light, titles) = (sum(_light), sum(_titles));
    final always = all - _descriptions - light - titles;
    final room = to - always;
    final leavesOut = {...after.leavesOut};
    // Three quarters for the titles, or more where the rest needs less.
    final forTitles = max(room * 0.75, room - light);
    final kept = _newest(_titles, forTitles, leavesOut);
    _newest(_light, room - kept, leavesOut);
    return _Cut(isShort: true, leavesOut: leavesOut);
  }

  /// Puts what doesn't fit into [room] letters into [leavesOut], the oldest first,
  /// and answers how many the others are.
  static int _newest(List<_Weight> some, double room, Set<_Id> leavesOut) {
    var kept = 0;
    var isFull = false;
    some.sort((a, b) => b.atMs.compareTo(a.atMs));
    for (final weight in some) {
      isFull = isFull || kept + weight.length > room;
      if (isFull) {
        leavesOut.add(weight.id);
      } else {
        kept += weight.length;
      }
    }
    return kept;
  }
}

typedef _Weight = ({_Id id, int atMs, int length});
