import 'dart:math' as math;
import 'dart:typed_data';

import 'package:path/path.dart' as p;

import '../files/byte_ranges.dart';
import '../files/engine_disk.dart';
import '../files/engine_folder.dart';
import '../files/journal.dart';
import '../files/part_place.dart';
import '../files/part_record.dart';
import '../files/recipe.dart';
import '../files/versioned_file.dart';
import '../limits.dart';

/// What opening a film's part has come to.
sealed class PartOpened {
  const PartOpened();
}

/// It can go on, or begin.
final class PartOpen extends PartOpened {
  const PartOpen(this.part);

  final Part part;
}

/// The film is there already, whole and under its name.
final class PartInPlace extends PartOpened {
  const PartInPlace(this.path, {required this.size});

  final String path;
  final int size;
}

/// A newer app has written its journal. Nothing was changed, and nothing may be.
final class PartUnknown extends PartOpened {
  const PartUnknown();
}

/// A film's part as the engine works at it: what comes is held against what is
/// there, and written where nothing is.
///
/// The order in which film and journal are written is `PartRecord`'s. Here is
/// what a film needs beside that: one place to write from, the comparing, and
/// the end, when the part gets its name.
final class Part {
  Part._(this._disk, this._recipe, this._record, this._limits);

  /// Opens the part of [recipe]. After a kill in the middle of its end it is
  /// brought to that end.
  static Future<PartOpened> open(
    EngineFolder folder,
    Recipe recipe, {
    EngineLimits limits = const EngineLimits(),
  }) async {
    var isNotRenamed = false;
    while (true) {
      final found = await folder.openPart(
        recipe,
        isNotRenamed: isNotRenamed,
        limits: limits,
      );
      switch (found) {
        case PartOfNewerApp():
          return const PartUnknown();
        case PartReady(:final record):
          return PartOpen(Part._(folder.disk, recipe, record, limits));
        case PartRenamed(:final journal):
          final file = journal.file!;
          if (journal.isWhole &&
              await folder.disk.length(file) == journal.size) {
            await folder.noteInPlace(recipe.id, journal);
            return PartInPlace(file, size: journal.size!);
          }
          isNotRenamed = true;
      }
    }
  }

  /// Deletes what there is of a download: its part, the name that was claimed
  /// for it, and then what the engine's folder knows of it. Nobody may be at
  /// work at it.
  ///
  /// **A film that has its name already stays, and so does what is known of it:**
  /// the answer says where it is. It is the app's to delete, and until the app
  /// has taken it over ([EngineFolder.forget]) nobody else could say that this
  /// file is ours, and not another one's of the same name.
  ///
  /// A part on a drive that isn't there is noted ([EngineFolder.noteAway]), and
  /// goes once that is swept ([sweepParts]). When it may be a film by now, this
  /// throws that the drive is [DiskTrouble.gone].
  static Future<PartInPlace?> remove(EngineFolder folder, String id) async {
    final disk = folder.disk;
    final known = await folder.known(id);
    if (known.journal case FileFound(value: final journal)
        when journal.file != null) {
      final file = journal.file!;
      if (await _isInPlace(disk, known, journal)) {
        try {
          if (journal.phase != JournalPhase.done) {
            await folder.noteInPlace(id, journal);
          }
        } on DiskException {
          // The next look finds the same.
        }
        return PartInPlace(file, size: journal.size!);
      }
      await _dropClaim(disk, file);
      // Before the part goes: else a kill behind that would leave a journal by
      // which whatever comes to this name later looks like this film.
      try {
        await folder.changeJournal(id, (it) => it.going().named(null));
      } on DiskException {
        // A full drive keeps nobody from deleting.
      }
    }
    if (known.recipe case FileFound(value: Recipe(:final part, :final place))) {
      await disk.delete(part);
      try {
        if (!await disk.hasFolder(place.folder)) {
          await folder.noteAway(id, place.folder);
        }
      } on DiskException {
        // A full drive keeps nobody from deleting.
      }
    }
    await folder.forget(id);
    return null;
  }

  /// Whether the film of [known] stands under the name in its [journal]. While
  /// its part is there nothing was renamed, and what isn't as long as the film
  /// isn't the film.
  static Future<bool> _isInPlace(
    EngineDisk disk,
    KnownDownload known,
    Journal journal,
  ) async {
    if (!journal.isWhole) return false;
    if (known.recipe case FileFound(value: final recipe)) {
      if (await disk.length(recipe.part) != null) return false;
      if (!await disk.hasFolder(recipe.place.folder)) {
        throw const DiskException(DiskTrouble.gone);
      }
    } else if (journal.phase != JournalPhase.done) {
      // Nobody knows whether its part is still there.
      return false;
    }
    return await disk.length(journal.file!) == journal.size;
  }

  final EngineDisk _disk;
  final Recipe _recipe;
  final PartRecord _record;
  final EngineLimits _limits;

  /// The open file of each connection, by its number.
  final Map<int, PartWriter> _writers = {};
  int _heldUp = 0;
  bool _isSyncing = false;

  Journal get journal => _record.journal;

  /// What is there, also what a power cut could still take.
  ByteRanges get have => _record.have;

  /// The film's size, when it is known.
  int? get size => journal.size;

  /// The first stretch that is missing, or null when all is there.
  ByteGap? get firstGap => have.firstGap(size);

  Future<Uint8List> read(int at, int count) => _record.read(at, count);

  /// The place of the first of [bytes] that differs from what is there, when
  /// they stand from the place [at] on. Null when all are the same.
  Future<int?> firstDifference(int at, Uint8List bytes) async {
    var done = 0;
    while (done < bytes.length) {
      final there = await _record.read(
        at + done,
        math.min(bytes.length - done, _limits.stretchBytes),
      );
      if (there.isEmpty) return at + done;
      for (var i = 0; i < there.length; i++) {
        if (there[i] != bytes[done + i]) return at + done + i;
      }
      done += there.length;
    }
    return null;
  }

  /// Writes [bytes] from the place [at] on, where nothing is yet. Each
  /// connection that writes at the same time as others does it by a [hand] of
  /// its own.
  Future<void> write(int at, Uint8List bytes, {int hand = 0}) async {
    final writer = _writers[hand] ??= await _open();
    await _upTo(at + bytes.length, () => writer.write(at, bytes));
  }

  /// Does [work], which needs the film to reach up to the byte [end].
  ///
  /// A drive that takes no larger file says so in many ways, Windows for example
  /// with "no room", and one that writes late says it at the sync. So an error
  /// counts as that when it comes where no byte behind the limit has ever
  /// lasted. But not from a file that somebody holds, nor from a drive that has
  /// gone.
  Future<void> _upTo(int end, Future<void> Function() work) async {
    try {
      await work();
    } on DiskException catch (error) {
      final most = _limits.fat32MostBytes;
      if (end <= most || journal.have.end > most) rethrow;
      final isIt = switch (error.trouble) {
        DiskTrouble.noSpace || DiskTrouble.other || DiskTrouble.refused => true,
        DiskTrouble.gone || DiskTrouble.missing => await _isThere(),
        DiskTrouble.tooLarge || DiskTrouble.heldUp => false,
      };
      if (!isIt) rethrow;
      throw DiskException(DiskTrouble.tooLarge, code: error.code);
    }
  }

  Future<bool> _isThere() async {
    try {
      return await _disk.length(_recipe.part) != null;
    } on DiskException {
      return false;
    }
  }

  Future<PartWriter> _open() async {
    try {
      return await _record.writer();
    } on DiskException catch (error) {
      if (error.trouble != DiskTrouble.missing) rethrow;
      // Deleted, or its drive is gone. The sync says which.
      await _record.sync();
      rethrow;
    }
  }

  /// Whether [syncWhenDue] would sync now.
  bool get syncIsDue => !_isSyncing && _record.syncIsDue;

  /// Syncs when it is time to, with a [change] of what else the journal says.
  Future<void> syncWhenDue({Journal Function(Journal journal)? change}) async {
    if (syncIsDue) await trySync(change: change);
  }

  /// Syncs now, with a [change] of what else the journal says.
  ///
  /// When only the journal can't be replaced at the moment, because Windows'
  /// virus scanner looks at it, nothing is lost, and the next sync does it. But
  /// not for ever.
  Future<void> trySync({Journal Function(Journal journal)? change}) async {
    if (_isSyncing) return;
    _isSyncing = true;
    final before = have.bytes;
    try {
      await sync(change: change);
      _heldUp = 0;
    } on DiskException catch (error) {
      final mayPass =
          error.trouble == DiskTrouble.heldUp ||
          error.trouble == DiskTrouble.refused;
      if (!mayPass || have.bytes < before || ++_heldUp > _heldUpMost) rethrow;
    } finally {
      _isSyncing = false;
    }
  }

  /// Syncs, with a [change] of what else the journal says. After a
  /// [PartCutShort] the journal then knows what is left.
  Future<void> sync({Journal Function(Journal journal)? change}) =>
      _upTo(have.end, () => _record.sync(change: change));

  /// Changes what the journal says beside the bytes.
  Future<void> note(Journal Function(Journal journal) change) =>
      _record.note(change);

  /// Gives up what lies behind the byte [offset], with a [change] of what else
  /// the journal says.
  Future<void> cutBackTo(
    int offset, {
    Journal Function(Journal journal)? change,
  }) async {
    final claimed = journal.file;
    await _record.cutBackTo(
      offset,
      change: (it) => (change?.call(it) ?? it).named(null),
    );
    if (claimed != null) await _dropClaim(_disk, claimed);
  }

  /// Gives the film, all of which is there, its name with this [ending], and
  /// says which that is. The part is closed after it.
  ///
  /// It never takes the place of a file that isn't ours: then the film gets the
  /// next name that is free.
  Future<String> putIntoPlace(String ending) async {
    await sync();
    if (firstGap != null) throw const PartCutShort();
    await _closeWriters();
    final file = await _claim(ending);
    await _record.moveTo(file);
    return file;
  }

  /// Syncs a last time, with a [change] of what the journal says, and closes
  /// the part. It is closed also when that fails.
  Future<void> close({Journal Function(Journal journal)? change}) async {
    try {
      await _closeWriters();
    } on DiskException {
      // The sync hears of what was lost.
    }
    await _record.close(change: change);
  }

  Future<void> _closeWriters() async {
    final writers = [..._writers.values];
    _writers.clear();
    await Future.wait([for (final writer in writers) writer.close()]);
  }

  Future<String> _claim(String ending) async {
    final folder = _recipe.place.folder;
    final own = p.dirname(_recipe.target);
    // The title's own folder may be made again, those above never.
    if (own != folder) await makeFolderWithin(_disk, own, folder: folder);
    // The name that the journal has already, from a run that was cut off here.
    final named = journal.file;
    if (named != null && named.startsWith(_recipe.target)) {
      final length = await _disk.length(named);
      if (length == 0 || length == null && await _disk.claim(named)) {
        return named;
      }
    }
    for (var number = 1; number <= _namesMost; number++) {
      final file = '${_recipe.target}${number == 1 ? '' : ' ($number)'}$ending';
      if (await _isTaken(file)) continue;
      // Written down first: a kill leaves no empty file that nobody knows.
      await _record.note((journal) => journal.named(file));
      if (await _disk.claim(file)) return file;
    }
    throw const DiskException(DiskTrouble.refused);
  }

  /// Whether something is at [file]. What nobody may look at counts as there,
  /// and so does a folder.
  Future<bool> _isTaken(String file) async {
    try {
      return await _disk.length(file) != null;
    } on DiskException catch (error) {
      if (error.trouble
          case DiskTrouble.refused || DiskTrouble.heldUp || DiskTrouble.other) {
        return true;
      }
      rethrow;
    }
  }

  /// Deletes the empty [file] that was to become the film. One that has
  /// something in it is somebody's.
  static Future<void> _dropClaim(EngineDisk disk, String file) async {
    try {
      if (await disk.length(file) == 0) await disk.delete(file);
    } on DiskException {
      // It is empty, and in nobody's way.
    }
  }

  /// How often in a row the journal may be held up.
  static const int _heldUpMost = 3;

  /// How many names are tried.
  static const int _namesMost = 100;
}

/// Deletes the parts in [folder], the one that films go to, which nobody wants
/// any more: those of this [installation] that none of the [ids] has, which are
/// the ids of all rows there are. A part with a row stays, also when the engine
/// knows nothing of it: it may be on its way from another downloader.
///
/// When [isOurs], as the app's usual folder is, the parts that an earlier
/// installation of the same app has left go too. In a folder that a person has
/// chosen they can be those of another device.
///
/// **Without [ids] nothing is deleted:** the rows could not be read, and any
/// part may be wanted.
///
/// It answers whether nothing is left there that nobody wants. False also means
/// that nobody can say.
Future<bool> sweepParts(
  EngineDisk disk, {
  required String folder,
  required String installation,
  required Set<String>? ids,
  required bool isOurs,
}) async {
  if (ids == null) return false;
  final parts = partsFolder(folder);
  var isClean = true;
  try {
    if (!await disk.hasFolder(folder)) return false;
    if (!await disk.hasFolder(parts)) return true;
    if (!await disk.staysWithin(folder, parts)) return false;
    for (final (:name, :isFolder) in await disk.list(parts)) {
      final isThis = name == installation;
      final isEarlier = isOurs && EngineFolder.areOfOneApp(installation, name);
      if (!isFolder || !(isThis || isEarlier)) continue;
      final own = p.join(parts, name);
      if (!await disk.staysWithin(folder, own)) continue;
      for (final file in await disk.list(own)) {
        final path = p.join(own, file.name);
        final place = file.isFolder ? null : partPlaceOf(path);
        if (place == null || isThis && ids.contains(place.id)) continue;
        try {
          await disk.delete(path);
        } on DiskException {
          // It is there again at the next sweep, and the others go.
          isClean = false;
        }
      }
      if (isEarlier) await _dropFolder(disk, own);
    }
  } on DiskException {
    // The drive has just gone.
    return false;
  }
  return isClean;
}

/// Deletes the hidden folder with the parts of this [installation] in [folder],
/// the one that films go to, when nothing is in it, and then the one with those
/// of all installations, when it had the last ones. It never throws.
///
/// Call it when there are no downloads any more. One that begins meanwhile makes
/// its folder again.
Future<void> dropPartsFolder(
  EngineDisk disk, {
  required String folder,
  required String installation,
}) async {
  final parts = partsFolder(folder);
  try {
    if (!await disk.hasFolder(parts)) return;
    if (!await disk.staysWithin(folder, parts)) return;
  } on DiskException {
    // The drive has just gone.
    return;
  }
  await _dropFolder(disk, p.join(parts, installation));
  await _dropFolder(disk, parts);
}

/// Deletes a folder when it is empty.
Future<void> _dropFolder(EngineDisk disk, String folder) async {
  try {
    await disk.deleteFolder(folder);
  } on DiskException {
    // Something is in it.
  }
}
