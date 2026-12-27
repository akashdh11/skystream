import 'dart:async';

import 'package:flutter/services.dart' show PlatformException;

import 'secure_store.dart';

/// A [SecureStore] over one whose calls may have the system ask the person for
/// a password, as the Linux plugin's do while the key ring is locked. For what
/// the app wants by itself the person is asked once a launch.
///
/// A key ring is locked when nobody typed a password to log in: with an
/// automatic login, or with a fingerprint. `flutter_secure_storage_linux`
/// (3.0.3) then has the system ask for it at every call, and the app stands
/// still until it is answered. Somebody who says no would have to say it again
/// for each thing the app wants to read or to keep.
///
/// So the calls go one after another, which is how the plugin answers them
/// anyway, and once one of them was told that the key ring stays locked
/// ([lockedCode]), the ones after it fail the same way without asking. The next
/// launch asks again, and before that a press of the person's that needs the key
/// ring ([askAgain]): they may have unlocked it meanwhile. Until then
/// `AppSecrets` keeps what is new in a plain copy.
///
/// So there is one object of this class in a process, never two. Factory Reset
/// goes past it on purpose, to the plugin itself: each of its tries has to ask.
final class KeyRingStore implements SecureStore {
  /// The store [_store], which keeps its values in the system's key ring.
  KeyRingStore(this._store);

  /// The code of the plugin's [PlatformException] when the key ring is locked and
  /// the person didn't unlock it.
  static const String lockedCode = 'KeyringLocked';

  final SecureStore _store;

  /// The answer that the key ring stays locked, once there was one.
  PlatformException? _locked;

  /// Has the next call ask the key ring again. Says whether there was a no to
  /// take back.
  bool askAgain() {
    final hadNo = _locked != null;
    _locked = null;
    return hadNo;
  }

  /// Whether it was left locked at the last call that reached it.
  bool _wasLocked = false;

  final Set<void Function()> _listeners = {};

  /// Calls [opened] each time the key ring gives an answer again after it was left
  /// locked, until the function it gives back is called.
  ///
  /// Whoever was told that it stays locked can look again then: a press of the
  /// person's, for something else, has had them unlock it, and nobody is asked.
  void Function() whenOpened(void Function() opened) {
    // A closure of its own, so that one function can listen twice.
    void listener() => opened();
    _listeners.add(listener);
    return () => _listeners.remove(listener);
  }

  /// After the answer that it goes with, which no listener can spoil.
  void _tellOpened() {
    for (final listener in _listeners) {
      scheduleMicrotask(() {
        if (_listeners.contains(listener)) listener();
      });
    }
  }

  /// The end of the last call.
  Future<void> _last = Future.value();

  @override
  Future<String?> read(String key) => _ask(() => _store.read(key));

  @override
  Future<void> write(String key, String value) =>
      _ask(() => _store.write(key, value));

  @override
  Future<void> delete(String key) => _ask(() => _store.delete(key));

  Future<T> _ask<T>(Future<T> Function() ask) {
    final answer = _last.then((_) async {
      if (_locked case final locked?) throw locked;
      final T answer;
      try {
        answer = await ask();
      } on PlatformException catch (error) {
        if (error.code == lockedCode) {
          _locked = error;
          _wasLocked = true;
        }
        rethrow;
      }
      if (_wasLocked) {
        _wasLocked = false;
        _tellOpened();
      }
      return answer;
    });
    _last = answer.then((_) {}, onError: (Object _) {});
    return answer;
  }
}
