import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:clock/clock.dart';
import 'package:path/path.dart' as p;

import '../limits.dart';
import 'byte_ranges.dart';
import 'engine_disk.dart';
import 'journal.dart';
import 'recipe.dart';
import 'small_file.dart';
import 'versioned_file.dart';

/// What opening a part has found.
sealed class PartFound {
  const PartFound();
}

/// It can go on, or begin.
final class PartReady extends PartFound {
  const PartReady(this.record);

  final PartRecord record;
}

/// There is no part, but the [journal] names the film's final path: the part
/// may have been renamed already. Look there first. Nothing was changed.
final class PartRenamed extends PartFound {
  const PartRenamed(this.journal);

  final Journal journal;
}

/// A newer app has written the journal. Nothing was changed: neither the
/// journal nor the part may be touched.
final class PartOfNewerApp extends PartFound {
  const PartOfNewerApp();
}

/// The part was deleted while it was open. Its journal says so already; the
/// film starts over with a part that is opened anew.
final class PartDeleted implements Exception {
  const PartDeleted();

  @override
  String toString() => 'PartDeleted';
}

/// Somebody has cut the part short while it was open, so what lies behind its
/// new end is gone. Nothing was written. After a `sync` the journal knows it.
final class PartCutShort implements Exception {
  const PartCutShort();

  @override
  String toString() => 'PartCutShort';
}

/// Makes the folder [path] below [folder], and nothing where a link leads out of
/// it: the engine doesn't write there.
Future<void> makeFolderWithin(
  EngineDisk disk,
  String path, {
  required String folder,
}) async {
  // Before it too, or the folder is made where the link leads.
  if (await disk.staysWithin(folder, path)) {
    await disk.makeFolder(path, below: folder);
    if (await disk.staysWithin(folder, path)) return;
  }
  throw const DiskException(DiskTrouble.refused);
}

/// A film's part and its journal. **Nobody else writes either of them,** since
/// the order in which the two are written is what everything stands on: the
/// journal never names a byte that the disk doesn't have after a power cut.
///
/// - **Bytes that are new:** first the film is synced, then the journal lists
///   them ([sync]).
/// - **Bytes that go:** first the journal is cut back and lasts, then they are
///   overwritten or cut off ([cutBackTo]). A [PartWriter] refuses a byte that a
///   journal on the disk may still list, so that nobody can forget it.
/// - **When the journal lists all bytes of the film,** the part is as long as
///   the film, and holds nothing else.
///
/// What was written since the last sync is only counted, not listed. A sync
/// that fails loses all of it, also what the next one would seem to save.
final class PartRecord {
  PartRecord._(
    this._disk,
    this._recipe,
    this._journalPath,
    this._limits,
    this._film,
    this._journal,
  ) : _onDisk = _journal,
      _lasting = _journal,
      _synced = _journal.have,
      _listed = _journal.have,
      _reached = _journal.have.end;

  /// Opens the part of [recipe], whose journal is at [journalPath].
  ///
  /// Of the bytes that the journal lists, those count that the part is long
  /// enough for. Without any journal those count that the recipe says are there
  /// (`Recipe.there`), and the first journal lists them. When the folder that
  /// the film goes to isn't there, its drive is [DiskTrouble.gone], and nothing
  /// is changed: the part may come back with it.
  ///
  /// A part whose journal lists the whole film goes to its place without
  /// another look. So it is made as long as the film first, and lasts so: the
  /// end of a larger one may have come back with a power cut.
  ///
  /// With [isNotRenamed] the caller has looked after a [PartRenamed], and the
  /// film isn't under its name: then it begins anew.
  static Future<PartFound> open(
    EngineDisk disk,
    Recipe recipe, {
    required String journalPath,
    bool isNotRenamed = false,
    EngineLimits limits = const EngineLimits(),
  }) async {
    final folder = recipe.place.folder;
    final Journal? written;
    var there = 0;
    switch (Journal.read(await disk.read(journalPath))) {
      case FileNewer():
        return const PartOfNewerApp();
      case FileFound(:final value):
        written = value;
      case FileMissing():
        written = null;
        there = recipe.there;
      case FileBroken():
        // The part stays as it is. Its bytes only count for nothing: nobody
        // knows any more which of them were given up.
        written = null;
    }
    final length = await disk.length(recipe.part);
    if (length == null) {
      if (!await disk.hasFolder(folder)) {
        throw const DiskException(DiskTrouble.gone);
      }
      if (written != null && written.file != null && !isNotRenamed) {
        return PartRenamed(written);
      }
    }

    var journal = written ?? const Journal();
    final have = journal.have.add(0, there).cutBackTo(length ?? 0);
    if (written != null && have == written.have) {
      // After a kill its rename may not last yet. A power cut could then bring
      // back an older one, which lists what is overwritten from now on.
      await makeSmallFileLast(disk, journalPath);
    } else {
      // One that is done has lost bytes, so it is to go on.
      if (journal.phase == JournalPhase.done) journal = journal.going();
      journal = journal.having(have);
      await replaceSmallFile(disk, journalPath, journal.toBytes());
    }
    final film = await _openPart(disk, recipe);
    if (journal.isWhole) {
      try {
        if (await film.length() > journal.size!) {
          await film.cutTo(journal.size!);
        }
        await film.sync();
      } on Object {
        await film.close();
        rethrow;
      }
    }
    return PartReady(
      PartRecord._(disk, recipe, journalPath, limits, film, journal),
    );
  }

  /// Opens the file of the part, and makes it and its folder when they aren't
  /// there. The folder can go in between, when the last other download goes at
  /// this very moment (`dropPartsFolder`): then it is made once more.
  static Future<DiskFile> _openPart(EngineDisk disk, Recipe recipe) async {
    final Recipe(:part, :place) = recipe;
    for (var isAgain = false; ; isAgain = true) {
      try {
        await makeFolderWithin(disk, p.dirname(part), folder: place.folder);
        if (!await disk.staysWithin(place.folder, part)) {
          // The part can be such a link itself.
          throw const DiskException(DiskTrouble.refused);
        }
        return await disk.open(part, create: true);
      } on DiskException catch (error) {
        if (isAgain || error.trouble != DiskTrouble.missing) rethrow;
      }
    }
  }

  final EngineDisk _disk;
  final Recipe _recipe;
  final String _journalPath;
  final EngineLimits _limits;

  /// The open part through which everything is synced. It stays open, so it
  /// hears of every write that was lost.
  final DiskFile _film;

  Journal _journal;

  /// The journal that is on the disk for good, or null when that isn't sure.
  Journal? _onDisk;

  /// The last one of which that was sure.
  Journal _lasting;

  /// What was synced. The journal lists it, or will at the next sync.
  ByteRanges _synced;

  /// What the sync that is running makes last. It is there all along, so it
  /// belongs to [have]: whoever loads beside a sync must not fetch it again.
  ByteRanges _syncing = ByteRanges.none;

  /// What was written since the last sync began.
  ByteRanges _loose = ByteRanges.none;

  /// What a journal on the disk may list, after a power cut too. While one is
  /// being replaced, that is what either of the two lists.
  ByteRanges _listed;

  /// The place behind the last byte that must be in the file. When the file is
  /// shorter, somebody has cut it.
  int _reached;

  /// Whether the film is as long for good as it is now, or longer by what was
  /// written since. Nobody knows that of a part that was just opened.
  bool _cutLasts = false;

  /// Goes up with each sync that failed: what was being written at that moment
  /// doesn't count either.
  int _failures = 0;

  /// Whether a write has found the drive full.
  bool _isFull = false;

  /// How much was given back for that.
  int _givenBack = 0;

  final Stopwatch _sinceSync = clock.stopwatch()..start();
  Future<void> _lastTurn = Future.value();
  Completer<void>? _cutting;
  int _writing = 0;
  Completer<void>? _allWritten;
  bool _closed = false;

  /// The journal as it is, or as it will be after the next sync. It lists only
  /// what was synced.
  Journal get journal => _journal;

  /// What is there, also what isn't synced yet. What is missing has to be
  /// loaded: a sync that fails makes this smaller.
  ByteRanges get have => _synced.addAll(_syncing).addAll(_loose);

  /// Whether it is time for a [sync].
  bool get syncIsDue =>
      _loose.bytes >= _limits.syncBytes ||
      _loose.isNotEmpty && _sinceSync.elapsed >= _limits.syncEvery;

  /// Opens the part for one connection. Each has its own, and closes it before
  /// this record is closed.
  Future<PartWriter> writer() async =>
      PartWriter._(this, await _disk.open(_recipe.part, create: false));

  /// Up to [count] bytes of the part from the place [at] on.
  Future<Uint8List> read(int at, int count) => _film.read(at, count);

  /// Makes what was written until now last, and then writes the journal, with a
  /// [change] of what else it says.
  ///
  /// When the film's sync fails, all that was written since the last one is
  /// loaded again. When only the journal can't be written, nothing is lost: the
  /// next sync writes it with all it should say.
  ///
  /// Throws a [PartDeleted] when somebody has deleted the part. The [change] is
  /// written then too, so it has to be true of nothing as well.
  Future<void> sync({Journal Function(Journal journal)? change}) =>
      _inTurn(() async {
        // The list first: others go on writing while the film is synced.
        _syncing = _loose;
        _loose = ByteRanges.none;
        final length = await _orAllIsLost(() async {
          if (_syncing.isNotEmpty) await _makeFilmLast();
          final length = await _disk.length(_recipe.part);
          if (length == null && !await _disk.hasFolder(_recipe.place.folder)) {
            throw const DiskException(DiskTrouble.gone);
          }
          return length;
        });
        final deleted = length == null;
        _sinceSync.reset();
        _synced = _synced.addAll(_syncing).cutBackTo(length ?? 0);
        _syncing = ByteRanges.none;
        _reached = math.min(_reached, length ?? 0);
        if (deleted) {
          _closed = true;
          _loose = ByteRanges.none;
        }
        await _write(change);
        if (deleted) throw const PartDeleted();
      });

  /// Gives up what lies behind the byte [offset], with a [change] of what else
  /// the journal says: 0 gives up the whole part. After that these places can
  /// be written anew.
  ///
  /// Whoever is writing ends that write first; what lay behind [offset] doesn't
  /// count. When this throws, nothing behind [offset] may be written: it is
  /// called again, or the film stops.
  Future<void> cutBackTo(
    int offset, {
    Journal Function(Journal journal)? change,
  }) => _inTurn(() async {
    final cutting = _cutting = Completer<void>();
    try {
      if (_writing > 0) await (_allWritten = Completer<void>()).future;
      _loose = _loose.cutBackTo(offset);
      _synced = _synced.cutBackTo(offset);
      _reached = math.min(_reached, offset);
      await _write(change);
      _cutLasts = false;
      await _film.cutTo(offset);
    } finally {
      _cutting = null;
      cutting.complete();
    }
  });

  /// Writes the journal with a [change] of what it says. What was written since
  /// the last [sync] isn't in it.
  Future<void> note(Journal Function(Journal journal) change) =>
      _inTurn(() => _write(change));

  /// Puts the part, all of which has to be there and synced, into its place: it
  /// becomes [file], a name that was claimed and that the journal names. After
  /// that the record is closed, and the journal says that the film is done.
  ///
  /// Every connection has closed its writer by then, since Windows moves no file
  /// that is open. When a virus scanner has it open, before or right after it
  /// got its name, it is tried again for as long as the limits allow. When this
  /// throws, the part is still there, or it has its new name already: the next
  /// [open] finds out.
  Future<void> moveTo(String file) => _inTurn(() async {
    final onDisk = _onDisk;
    if (onDisk == null || !onDisk.isWhole || onDisk.file != file) {
      throw StateError('The part is not ready for its place.');
    }
    _closed = true;
    await _film.close();
    await _patiently(() => _disk.rename(_recipe.part, file));
    await _patiently(() => makeSmallFileLast(_disk, file));
    await _patiently(() => _write((journal) => journal.done()));
  });

  /// Does [work], and tries it again for as long as the limits allow when
  /// somebody has a file of it open.
  Future<void> _patiently(Future<void> Function() work) async {
    final since = clock.stopwatch()..start();
    while (true) {
      try {
        return await work();
      } on DiskException catch (error) {
        final mayPass =
            error.trouble == DiskTrouble.heldUp ||
            error.trouble == DiskTrouble.refused;
        if (!mayPass || since.elapsed >= _limits.renameWithin) rethrow;
      }
      await Future<void>.delayed(_limits.renameWithin ~/ 40);
    }
  }

  /// Syncs a last time, with a [change] of what the journal says, and closes
  /// the part. It is closed also when that fails, and then the journal learns
  /// the [change] all the same if it can be written: it may lie on another
  /// drive. So it has to be true without the last bytes too.
  ///
  /// When the drive is full, it leaves some room behind (`roomBytes`), so that
  /// the journal and the app's database can say so.
  Future<void> close({Journal Function(Journal journal)? change}) async {
    try {
      if (!_closed) {
        if (_isFull) await _leaveRoom();
        await sync(change: change);
      } else if (change != null) {
        await note(change);
      }
    } on DiskException catch (error) {
      if (error.trouble == DiskTrouble.noSpace && !_closed) await _leaveRoom();
      if (change != null) await note(change);
      rethrow;
    } finally {
      _closed = true;
      await _film.close();
    }
  }

  Future<void> _write(Journal Function(Journal journal)? change) async {
    var next = _journal;
    if (next.phase == JournalPhase.done && next.have != _synced) {
      next = next.going();
    }
    // With the first byte that is safe it has got further than its last start.
    if (next.have.addAll(_synced) != next.have) next = next.withBegun(0);
    next = next.having(_synced);
    if (change != null) next = change(next).having(_synced);
    _journal = next;
    if (next == _onDisk) return;
    if (next.isWhole && !(_onDisk?.isWhole ?? false)) {
      await _cutTail(next.size!);
    }
    _onDisk = null;
    _listed = _listed.addAll(_synced);
    await replaceSmallFile(_disk, _journalPath, next.toBytes());
    _listed = _synced;
    _onDisk = _lasting = next;
  }

  /// Takes away what lies behind the film's end, for good. A larger film that
  /// was given up can still be there: a power cut brings back what was cut off,
  /// and a journal that was lost says nothing of it.
  Future<void> _cutTail(int size) async {
    if (await _film.length() > size) {
      _cutLasts = false;
      await _film.cutTo(size);
    }
    // One before this may have been made, and its sync have failed.
    if (!_cutLasts) await _orAllIsLost(_makeFilmLast);
  }

  Future<void> _makeFilmLast() async {
    await _film.sync();
    _cutLasts = true;
  }

  /// Does [work], a sync of the film. When it fails, nothing counts that was
  /// written since the last good one.
  Future<T> _orAllIsLost<T>(Future<T> Function() work) async {
    try {
      return await work();
    } on Object {
      _failures++;
      _syncing = ByteRanges.none;
      _loose = ByteRanges.none;
      rethrow;
    }
  }

  Future<void> _put(DiskFile file, int at, Uint8List bytes) async {
    while (_cutting != null) {
      await _cutting!.future;
    }
    final to = at + bytes.length;
    final size = _journal.size;
    if (_closed) throw StateError('The part is closed.');
    if (size != null && to > size) {
      throw StateError('A byte behind the end of the film.');
    }
    if (_listed.overlaps(at, to) ||
        _synced.overlaps(at, to) ||
        _syncing.overlaps(at, to)) {
      throw StateError('The journal lists one of these bytes, or soon will.');
    }
    final failures = _failures;
    _writing++;
    try {
      // Written behind the new end of a file that was cut, the bytes would
      // leave a hole, and its length would show nothing of that.
      if (await file.length() < _reached) throw const PartCutShort();
      await file.write(at, bytes);
      _reached = math.max(_reached, to);
      if (failures == _failures && !_closed) _loose = _loose.add(at, to);
    } on DiskException catch (error) {
      if (error.trouble == DiskTrouble.noSpace) {
        _isFull = true;
        await _makeRoom(file);
      }
      rethrow;
    } finally {
      if (--_writing == 0) {
        _allWritten?.complete();
        _allWritten = null;
      }
    }
  }

  /// Gives up the end of what no journal lists yet, after a write that found the
  /// drive full. The journal and the app's database mostly lie on the same
  /// drive, and else couldn't say any more how far the film is and why it has
  /// stopped.
  Future<void> _makeRoom(DiskFile file) async {
    // Another connection may be writing behind that place.
    if (_writing > 1) return;
    final keeps = math.max(
      math.max(_listed.end, _synced.end),
      _reached - _limits.roomBytes,
    );
    // Of what is being synced too: else the journal would list what goes here.
    _syncing = _syncing.cutBackTo(keeps);
    _loose = _loose.cutBackTo(keeps);
    await _giveBack(file, keeps);
  }

  /// Gives up the end of the film, after everybody has stopped writing: also
  /// what a journal lists, since the next [open] counts only what the part is
  /// long enough for. [_makeRoom] may have found nothing that it could take,
  /// right after a sync, or when only the journal was refused.
  ///
  /// A stream would begin anew without a byte of what it stands on, so it gives
  /// up only what came after the last journal that is there for good, and then
  /// stands where that one says.
  Future<void> _leaveRoom() => _inTurn(() async {
    final stands = _journal.stream != null;
    final keeps = math.max<int>(
      stands ? _lasting.have.end : 0,
      _reached - math.max(0, _limits.roomBytes - _givenBack),
    );
    if (keeps >= _reached) return;
    if (stands) _journal = _journal.withStream(_lasting.stream);
    _synced = _synced.cutBackTo(keeps);
    _loose = _loose.cutBackTo(keeps);
    _cutLasts = false;
    await _giveBack(_film, keeps);
  });

  Future<void> _giveBack(DiskFile file, int keeps) async {
    _givenBack += math.max(0, _reached - keeps);
    _reached = math.min(_reached, keeps);
    try {
      await file.cutTo(keeps);
    } on DiskException {
      // Then it says less.
    }
  }

  /// Does [work] when what came before it has ended. A list that a sync has
  /// taken must not come into the journal after it was cut back.
  Future<void> _inTurn(Future<void> Function() work) async {
    final before = _lastTurn;
    final ended = Completer<void>();
    _lastTurn = ended.future;
    await before;
    try {
      await work();
    } finally {
      ended.complete();
    }
  }
}

/// The part as one connection writes it.
final class PartWriter {
  PartWriter._(this._record, this._file);

  final PartRecord _record;
  final DiskFile _file;

  /// Writes [bytes] from the place [at] on. They are in [PartRecord.have] when
  /// this returns, unless a sync has failed meanwhile.
  ///
  /// Throws a [StateError] for a byte that the journal may still list, and for
  /// one behind the end of the film: [PartRecord.cutBackTo] comes first.
  Future<void> write(int at, Uint8List bytes) => _record._put(_file, at, bytes);

  Future<void> close() => _file.close();
}
