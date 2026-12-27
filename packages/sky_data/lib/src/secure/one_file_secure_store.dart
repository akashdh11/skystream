import 'dart:io';
import 'dart:typed_data';

import 'secure_store.dart';

/// A [SecureStore] over one that keeps all of its values in one file, as the
/// Windows plugin does: it is asked only while that file can be read, and for a
/// change only while it can be written.
///
/// flutter_secure_storage_windows (4.2.2) changes a value by reading the file,
/// changing its one entry and writing the file anew. A file that it isn't
/// allowed to read, because a virus scanner or a backup holds it, it takes for
/// an empty one: a read finds nothing, a deletion does nothing and doesn't say
/// so, and a write puts its one entry in the place of all the others. A file it
/// may read but not write it tries to write for ever, without a pause.
///
/// So this class opens the file itself first, tries again for a second when
/// that fails, and then fails as the file did: the caller hears of a store that
/// refuses, not of a value that isn't there. It keeps the file open until the
/// store has answered. Windows gives nobody a file for himself alone that
/// somebody else has open, so nobody can take it between the look and the call.
/// Only a lock on a part of it still could, which nothing is known to use here.
///
/// **A change that is cut off loses nothing.** The plugin empties the file and
/// then writes it, so an app that is killed in between, a power cut or a full
/// disk would leave a file that nobody can decrypt, which the plugin deletes.
/// So the file as it was lies beside it ([keptEnding]) for as long as a change
/// runs: the plugin's own encrypted bytes. It goes as soon as the new file has
/// been read back, so nothing that was deleted lives on in it. The first call of
/// a launch looks for one that is still there, and puts it back when the file is
/// missing, empty or can't be decrypted, else deletes it.
///
/// So there is one object of this class for a file in a process, never two.
final class OneFileSecureStore implements SecureStore {
  /// The store [_store], which keeps its values in the file that [_file] names.
  OneFileSecureStore(this._store, this._file);

  /// The name of the plugin's file, in the application support directory.
  static const String windowsFileName = 'flutter_secure_storage.dat';

  /// What the name of the kept file has behind that of the plugin's.
  static const String keptEnding = '.kept';

  /// How long it waits before each new try at a file that is held.
  static const List<Duration> pauses = [
    Duration(milliseconds: 50),
    Duration(milliseconds: 150),
    Duration(milliseconds: 300),
    Duration(milliseconds: 500),
  ];

  final SecureStore _store;
  final Future<File> Function() _file;

  /// Whether no kept file lies there. False before the first look of a launch,
  /// while a change runs, and as long as one couldn't be deleted.
  bool _isSettled = false;

  /// The look that every call waits for that comes meanwhile.
  Future<void>? _looking;

  /// The end of the last change or look. They go one after another, since there
  /// is one kept file, which a look must not take from a change.
  Future<void> _last = Future.value();

  @override
  Future<String?> read(String key) async {
    final file = await _file();
    if (!_isSettled) {
      await (_looking ??= _alone(() async {
        if (!_isSettled) await _settle(key, file);
      }).whenComplete(() => _looking = null));
    }
    return _readFrom(key, file);
  }

  Future<String?> _readFrom(String key, File file) async {
    final open = await _patiently(() => _open(file));
    if (open == null) return _store.read(key);
    try {
      try {
        return await _readHeld(key, file);
      } finally {
        await open.handle.close();
      }
    } on Object {
      await _letItGo(key);
      rethrow;
    }
  }

  @override
  Future<void> write(String key, String value) =>
      _alone(() => _change(key, () => _store.write(key, value)));

  @override
  Future<void> delete(String key) =>
      _alone(() => _change(key, () => _store.delete(key)));

  Future<void> _alone(Future<void> Function() act) {
    final now = _last.then((_) => act());
    _last = now.then((_) {}, onError: (Object _) {});
    return now;
  }

  Future<void> _change(String key, Future<void> Function() ask) async {
    final file = await _file();
    if (!_isSettled) await _settle(key, file);
    final open = await _patiently(() => _open(file, changes: true));
    if (open == null) return ask();
    final kept = _keptOf(file);
    try {
      try {
        if (open.bytes.isNotEmpty) {
          _isSettled = false;
          // On the disk before the plugin empties its own.
          await _patiently(() => kept.writeAsBytes(open.bytes, flush: true));
        }
        await ask();
        // While the file is open here the plugin can read it, so an answer of
        // any kind says that it could decrypt what it has just written.
        await _readHeld(key, file);
      } finally {
        await open.handle.close();
      }
    } on Object {
      // An empty file, of which there is no copy, holds nothing, and one that
      // was put back may be spoilt too. A whole one is never asked unheld here.
      if (_isSettled || await _settle(key, file)) await _readFrom(key, file);
      rethrow;
    }
    if (!_isSettled) await _drop(kept);
  }

  /// Asks the plugin while [file] is open here, and again for a second when it
  /// fails: it deletes a file that it can't decrypt, and can't delete this one, so
  /// one that Windows refuses to decrypt for a moment outlives that.
  Future<String?> _readHeld(String key, File file) async {
    for (final pause in pauses) {
      try {
        return await _store.read(key);
      } on Object {
        if (!await file.exists()) rethrow;
        await Future<void>.delayed(pause);
      }
    }
    return _store.read(key);
  }

  /// The plugin deletes a file that it can't decrypt, such as one from before a
  /// new Windows password, and Windows deletes no file that is open. This read
  /// lets it, and fails with the true reason.
  Future<void> _letItGo(String key) => _store.read(key);

  // -- What a change that was cut off has left --------------------------------

  static File _keptOf(File file) => File('${file.path}$keptEnding');

  /// Looks for a kept file, and puts it back or deletes it: whether it was put
  /// back.
  Future<bool> _settle(String key, File file) async {
    final kept = _keptOf(file);
    final open = await _patiently(() => _open(kept));
    await open?.handle.close();
    if (open == null) {
      _isSettled = true;
    } else if (open.bytes.isEmpty || await _isWhole(key, file)) {
      await _drop(kept);
    } else {
      // One step: a cut leaves both, or the kept one in the other's place.
      await _patiently(() => kept.rename(file.path));
      return _isSettled = true;
    }
    return false;
  }

  /// Deletes the kept file. One that somebody holds is left to the next call.
  Future<void> _drop(File kept) async {
    try {
      await _patiently(kept.delete);
    } on PathNotFoundException {
      // Gone is gone.
    } on FileSystemException {
      return;
    }
    _isSettled = true;
  }

  /// Whether the plugin can decrypt [file]. False when there is none, when it is
  /// empty, and when the plugin has deleted it, which it does with one that it
  /// can't decrypt and with no other.
  Future<bool> _isWhole(String key, File file) async {
    final open = await _patiently(() => _open(file));
    if (open == null) return false;
    try {
      try {
        if (open.bytes.isEmpty) return false;
        await _readHeld(key, file);
        return true;
      } finally {
        await open.handle.close();
      }
    } on Object {
      try {
        await _letItGo(key);
      } on Object {
        // What counts is whether the file is there.
      }
      if (await file.exists()) rethrow;
      return false;
    }
  }

  // -- The files --------------------------------------------------------------

  /// What [act] comes to, tried again for a second while the file is held.
  Future<T> _patiently<T>(Future<T> Function() act) async {
    for (final pause in pauses) {
      try {
        return await act();
      } on FileSystemException {
        await Future<void>.delayed(pause);
      }
    }
    return act();
  }

  /// Opens [file] and reads all of it, since a part of it may be locked. Null
  /// when there is no file yet.
  Future<_Open?> _open(File file, {bool changes = false}) async {
    final RandomAccessFile reading;
    try {
      reading = await file.open();
    } on PathNotFoundException {
      // A folder on a server that can't be reached has no files either.
      if (await file.parent.exists()) return null;
      rethrow;
    }
    try {
      final length = await reading.length();
      final bytes = await reading.read(length);
      if (bytes.length < length) {
        throw FileSystemException('It could be read in part only', file.path);
      }
      if (!changes) return (handle: reading, bytes: bytes);
      // It would make a file that isn't there, but this one is, and is open.
      final writing = await file.open(mode: FileMode.append);
      await reading.close();
      return (handle: writing, bytes: bytes);
    } on Object {
      await reading.close();
      rethrow;
    }
  }
}

/// A file that is open, and what was in it.
typedef _Open = ({RandomAccessFile handle, Uint8List bytes});
