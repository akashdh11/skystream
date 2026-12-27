/// A secure store in memory (plan 3H, Task 3H-3a; Ruling 3H-3), which the
/// host tests and the device suites share: a suite that signs Home in to
/// Trakt's stand-in overrides `secureStoreProvider` with one holding the
/// stand-in's made-up token, so no run reads or writes a keychain or a
/// keystore. It sits here, beside the suites, rather than in sky_test, which
/// would need sky_data for [SecureStore], and no dependency is added (M23).
/// The host tests reach it through `test/support/memory_secure_store.dart`.
library;

import 'package:flutter/services.dart' show PlatformException;
import 'package:sky_data/sky_data.dart' show SecureStore;

/// A [SecureStore] over a map, that counts what it is asked.
///
/// - **[entries]** are what it holds, by key: a copy of what it was made
///   with, which a test may change between calls, uncounted, as the player's
///   tracker would write a refreshed token.
/// - **[reads], [writes] and [deletes]** count the calls, whatever each
///   found or did: so a test can check that the code under test only reads.
/// - **[failReads]** makes each read throw, as a locked keyring or a Linux
///   without libsecret does: a [PlatformException], as the platform's store
///   throws, whose text names no key and no value. The read is counted all
///   the same. **[failDeletes]** does it to each delete.
///
/// A test plants made-up values only, and compares them as truth values:
/// nothing here prints what it holds.
final class MemorySecureStore implements SecureStore {
  /// A store holding a copy of [entries].
  MemorySecureStore([Map<String, String> entries = const {}])
    : entries = {...entries};

  /// What it holds, by key.
  final Map<String, String> entries;

  /// Whether each read throws, as a locked keyring's does.
  bool failReads = false;

  /// Whether each delete throws, and leaves what it held.
  bool failDeletes = false;

  int _reads = 0;
  int _writes = 0;
  int _deletes = 0;

  /// How many reads it was asked, those that threw among them.
  int get reads => _reads;

  /// How many writes it was asked.
  int get writes => _writes;

  /// How many deletes it was asked, those of a key it didn't hold among them.
  int get deletes => _deletes;

  @override
  Future<String?> read(String key) async {
    _reads++;
    if (failReads) {
      throw PlatformException(
        code: 'MemorySecureStore',
        message: 'Reads fail: the store is locked.',
      );
    }
    return entries[key];
  }

  @override
  Future<void> write(String key, String value) async {
    _writes++;
    entries[key] = value;
  }

  @override
  Future<void> delete(String key) async {
    _deletes++;
    if (failDeletes) {
      throw PlatformException(
        code: 'MemorySecureStore',
        message: 'Deletes fail: the store is locked.',
      );
    }
    entries.remove(key);
  }
}
