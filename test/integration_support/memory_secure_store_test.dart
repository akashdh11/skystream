// The secure store in memory the host tests and the device suites share
// (plan 3H, Task 3H-3a; Ruling 3H-3; M23): it holds a copy of what it is
// given, counts every read, write and delete, and with failReads each read
// throws, as a locked keyring's does. Every key and value is made up.
//
// The store holds the token in every other suite, so each value is compared
// as a truth value, as planted ones are (Ruling 3A-30; Task 3H-3a's review,
// M2, Ruling 3H-26): a failing case names what it checked, never a value.
import 'package:flutter/foundation.dart' show mapEquals;
import 'package:flutter/services.dart' show PlatformException;
import 'package:flutter_test/flutter_test.dart';

import '../../integration_test/support/memory_secure_store.dart';

/// Whether [store] holds [entries] and nothing else: a truth value.
bool _holds(MemorySecureStore store, Map<String, String> entries) =>
    mapEquals(store.entries, entries);

/// Whether [store]'s read of [key] gives [value]: a truth value, null being
/// no entry.
Future<bool> _reads(MemorySecureStore store, String key, String? value) async =>
    await store.read(key) == value;

void main() {
  test(
    'it counts reads, writes and deletes, and failReads makes a read throw',
    () async {
      final given = {'fake-key-a': 'fake-value-a'};
      final store = MemorySecureStore(given);
      // It holds a copy: the map it was given changes nothing in it.
      given['fake-key-b'] = 'fake-value-b';
      expect(
        _holds(store, {'fake-key-a': 'fake-value-a'}),
        isTrue,
        reason: 'it holds a copy of what it was given',
      );
      expect((store.reads, store.writes, store.deletes), (0, 0, 0));

      expect(
        await _reads(store, 'fake-key-a', 'fake-value-a'),
        isTrue,
        reason: 'a read gives what it holds',
      );
      expect(
        await _reads(store, 'fake-key-none', null),
        isTrue,
        reason: 'a read of no entry gives none',
      );
      expect(store.reads, 2, reason: 'a read that finds nothing counts too');

      await store.write('fake-key-b', 'fake-value-b');
      await store.write('fake-key-a', 'fake-value-c');
      expect(
        _holds(store, {
          'fake-key-a': 'fake-value-c',
          'fake-key-b': 'fake-value-b',
        }),
        isTrue,
        reason: 'a write adds an entry, or replaces one',
      );
      expect(store.writes, 2);

      await store.delete('fake-key-a');
      await store.delete('fake-key-none');
      expect(
        _holds(store, {'fake-key-b': 'fake-value-b'}),
        isTrue,
        reason: 'a delete takes its entry',
      );
      expect(store.deletes, 2, reason: 'a delete of no entry counts too');

      // An entry a test sets by hand, as v2's tracker would write a refreshed
      // token, is read as it is, and is no write of the store's.
      store.entries['fake-key-a'] = 'fake-value-d';
      expect(
        await _reads(store, 'fake-key-a', 'fake-value-d'),
        isTrue,
        reason: 'an entry set by hand is read as it is',
      );
      expect((store.reads, store.writes, store.deletes), (3, 2, 2));

      store.failReads = true;
      Object? thrown;
      try {
        await store.read('fake-key-b');
      } on Object catch (error) {
        thrown = error;
      }
      expect(thrown, isA<PlatformException>());
      // Its text names neither the key asked nor a value held.
      final text = '$thrown';
      expect(
        ['fake-key', 'fake-value'].any(text.contains),
        isFalse,
        reason: "the failure's text holds no key and no value",
      );
      expect(store.reads, 4, reason: 'a read that throws counts too');
      // Writes and deletes still go: only reads fail.
      await store.write('fake-key-c', 'fake-value-e');
      await store.delete('fake-key-b');
      expect(
        _holds(store, {
          'fake-key-a': 'fake-value-d',
          'fake-key-c': 'fake-value-e',
        }),
        isTrue,
        reason: 'writes and deletes go while reads fail',
      );

      store.failReads = false;
      expect(
        await _reads(store, 'fake-key-c', 'fake-value-e'),
        isTrue,
        reason: 'reads go again',
      );
      expect((store.reads, store.writes, store.deletes), (5, 3, 3));
    },
  );
}
