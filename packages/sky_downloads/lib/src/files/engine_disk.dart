import 'dart:typed_data';

/// What went wrong with a file, as far as it matters for a download.
enum DiskTrouble {
  /// The drive is full.
  noSpace,

  /// The drive can't hold a file of that size.
  tooLarge,

  /// The system says no: a right is missing, or the drive can't be written.
  refused,

  /// There is no such file or folder.
  missing,

  /// The drive doesn't answer any more.
  gone,

  /// Somebody else has the file open, on Windows mostly a virus scanner. A
  /// moment later it may work.
  heldUp,

  /// Anything else.
  other,
}

/// A file couldn't be read, written or moved.
///
/// It says what kind of trouble that is and the system's number for it, and
/// never which file: its name is a title.
final class DiskException implements Exception {
  const DiskException(this.trouble, {this.code});

  final DiskTrouble trouble;

  /// The system's error number, when there is one.
  final int? code;

  @override
  String toString() =>
      'DiskException(${trouble.name}${code == null ? '' : ', $code'})';
}

/// What is in a folder.
typedef DiskEntry = ({String name, bool isFolder});

/// The few things that the engine does with files, so that a test can play a
/// drive that is full, slow, gone, or that loses its power.
///
/// What goes wrong ends as a [DiskException]. **Nothing here lasts by itself:**
/// what was written, and that a file has its name, can be gone after a power
/// cut until [DiskFile.sync] of that file has returned.
abstract interface class EngineDisk {
  /// Opens a file for reading and writing. What is in it stays. When it isn't
  /// there, it is made with [create], in a folder that has to be there, and is
  /// [DiskTrouble.missing] without.
  Future<DiskFile> open(String path, {required bool create});

  /// The whole of a small file, or null when there is none.
  Future<Uint8List?> read(String path);

  /// How long the file at [path] is, or null when there is none.
  Future<int?> length(String path);

  /// Whether there is a folder at [path].
  Future<bool> hasFolder(String path);

  /// What is in a folder, in no order.
  Future<List<DiskEntry>> list(String folder);

  /// Makes an empty file at [path] when nothing is there, and says whether it
  /// did. Two that want one name can't both get it.
  Future<bool> claim(String path);

  /// Moves a file. One that is at [to] is replaced, and at no moment is there
  /// none. Windows moves no file that is open.
  Future<void> rename(String from, String to);

  /// Deletes a file. It is fine when there is none.
  Future<void> delete(String path);

  /// Deletes a folder when it is empty. It is fine when there is none.
  Future<void> deleteFolder(String path);

  /// Makes the folder [path] and those above it, but only below the folder
  /// [below]. When that one isn't there, its drive is [DiskTrouble.gone]: it
  /// must not become a folder on another one.
  Future<void> makeFolder(String path, {required String below});

  /// Whether [path], a file or a folder below [folder] by its name, also lies in
  /// it when the links on the way are followed, itself included. A link can lead
  /// anywhere. What isn't there yet is no link.
  Future<bool> staysWithin(String folder, String path);

  /// Locks the file [path] against another process, and makes it when it isn't
  /// there. Null when another one has it: then nothing was changed.
  ///
  /// The system counts by process: two in one process both get it, and when
  /// one of them lets go, the lock of the other may be gone with it. The same
  /// happens when anybody in this process opens that file and closes it.
  Future<DiskLock?> lock(String path);
}

/// An open file. Its calls are done one after the other.
abstract interface class DiskFile {
  /// Writes [bytes] from the place [at] on. Behind the end that leaves a hole,
  /// which some drives fill with zeros.
  Future<void> write(int at, Uint8List bytes);

  /// Up to [count] bytes from the place [at] on: fewer at the end.
  Future<Uint8List> read(int at, int count);

  /// How long the file is.
  Future<int> length();

  /// Takes away what lies behind the first [length] bytes. A file that is
  /// shorter stays as it is.
  Future<void> cutTo(int length);

  /// Makes what was written until now last, whoever wrote it, and the file's
  /// name too.
  ///
  /// When it fails, nothing that was written since the last good one counts,
  /// also when the next one succeeds: a system reports a lost write once.
  Future<void> sync();

  Future<void> close();
}

/// A lock that holds until [letGo], or until the process ends.
abstract interface class DiskLock {
  Future<void> letGo();
}
