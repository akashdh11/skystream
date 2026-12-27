// The store whose key ring may be locked: the person is asked for its password
// once a launch. The plugin is played by [_KeyRing], which counts the questions.
import 'dart:async';

import 'package:flutter/services.dart' show PlatformException;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:sky_data/sky_data.dart';

/// What the plugin says of a key ring that stays locked, as it stands in its own
/// source (3.0.3, linux/include/Secret.hpp).
const _lockedCode = 'KeyringLocked';

/// A key ring that asks at each call for as long as it is locked.
class _KeyRing implements SecureStore {
  final Map<String, String> values = {};

  bool isLocked = true;

  /// How often the person was asked.
  int questions = 0;

  /// The calls that run at this moment, and the most there were.
  int _running = 0;
  int most = 0;

  /// What the person does with the question. Null: they press Cancel.
  FutureOr<void> Function()? unlocks;

  /// The next call fails with this, whatever the lock.
  Object? fails;

  Future<T> _call<T>(T Function() act) async {
    _running++;
    if (_running > most) most = _running;
    try {
      await Future<void>.delayed(Duration.zero);
      if (fails case final error?) {
        fails = null;
        throw error;
      }
      if (isLocked) {
        questions++;
        if (unlocks == null) {
          throw PlatformException(code: _lockedCode);
        }
        await unlocks!();
        isLocked = false;
      }
      return act();
    } finally {
      _running--;
    }
  }

  @override
  Future<String?> read(String key) => _call(() => values[key]);

  @override
  Future<void> write(String key, String value) =>
      _call(() => values[key] = value);

  @override
  Future<void> delete(String key) => _call(() => values.remove(key));
}

/// What a call fails with when the key ring stays locked.
final _staysLocked = throwsA(
  isA<PlatformException>().having((error) => error.code, 'code', _lockedCode),
);

void main() {
  late _KeyRing ring;
  late KeyRingStore store;

  setUp(() {
    ring = _KeyRing();
    store = KeyRingStore(ring);
  });

  test('somebody who leaves it locked is asked once, whatever comes', () async {
    await expectLater(store.read('a'), _staysLocked);
    await expectLater(store.read('b'), _staysLocked);
    await expectLater(store.write('a', 'one'), _staysLocked);
    await expectLater(store.delete('b'), _staysLocked);
    expect(ring.questions, 1);
    expect(ring.values, isEmpty);
  });

  test('once too when everything is wanted at the same moment', () async {
    await Future.wait([
      for (final name in ['a', 'b', 'c', 'd'])
        expectLater(store.read(name), _staysLocked),
    ]);
    expect(ring.questions, 1);
  });

  test('a password opens it for all that wait', () async {
    ring
      ..values.addAll({'a': 'one', 'b': 'two'})
      ..unlocks = () {};
    expect(await Future.wait([store.read('a'), store.read('b')]), [
      'one',
      'two',
    ]);
    await store.write('c', 'three');
    await store.delete('a');
    expect(ring.values, {'b': 'two', 'c': 'three'});
    expect(ring.questions, 1);
    expect(ring.most, 1);
  });

  test('a call that fails for another reason stops none after it', () async {
    ring
      ..isLocked = false
      ..values['a'] = 'one'
      ..fails = PlatformException(code: 'Libsecret error');
    await expectLater(
      store.read('a'),
      throwsA(
        isA<PlatformException>().having(
          (error) => error.code,
          'code',
          'Libsecret error',
        ),
      ),
    );
    expect(await store.read('a'), 'one');
  });

  test('one that is locked in the middle of a launch asks once more', () async {
    ring
      ..unlocks = () {}
      ..values['a'] = 'one';
    expect(await store.read('a'), 'one');
    ring
      ..isLocked = true
      ..unlocks = null;
    await expectLater(store.read('a'), _staysLocked);
    await expectLater(store.read('a'), _staysLocked);
    expect(ring.questions, 2);
  });

  test(
    'a press has it asked again, and a second no holds as the first did',
    () async {
      await expectLater(store.read('a'), _staysLocked);
      expect(store.askAgain(), isTrue);
      await expectLater(store.read('a'), _staysLocked);
      await expectLater(store.read('a'), _staysLocked);
      expect(ring.questions, 2);

      // Unlocked elsewhere: the store can't know, until the next press.
      ring
        ..isLocked = false
        ..values['a'] = 'one';
      await expectLater(store.read('a'), _staysLocked);
      expect(store.askAgain(), isTrue);
      expect(await store.read('a'), 'one');
      expect(store.askAgain(), isFalse, reason: 'there was no other no');
      expect(ring.questions, 2);
    },
  );

  test(
    'whoever listens is told once that it opened, and only after it was left '
    'locked',
    () async {
      var told = 0;
      final end = store.whenOpened(() => told++);
      ring.isLocked = false;
      await store.write('a', 'one');
      expect(told, 0, reason: 'it was never locked');

      ring.isLocked = true;
      await expectLater(store.read('a'), _staysLocked);
      ring.isLocked = false;
      await expectLater(store.read('a'), _staysLocked);
      await pumpEventQueue();
      expect(told, 0, reason: 'nobody has pressed anything');
      store.askAgain();
      ring.fails = PlatformException(code: 'Libsecret error');
      await expectLater(store.read('a'), throwsA(isA<PlatformException>()));
      expect(told, 0, reason: 'that says nothing of the lock');
      expect(await store.read('a'), 'one');
      expect(await store.read('a'), 'one');
      await pumpEventQueue();
      expect(told, 1);

      end();
      ring.isLocked = true;
      await expectLater(store.read('a'), _staysLocked);
      ring.isLocked = false;
      store.askAgain();
      expect(await store.read('a'), 'one');
      await pumpEventQueue();
      expect(told, 1);
    },
  );

  test('after a press the key ring takes what was kept in the open', () async {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    final secrets = AppSecrets(
      store: store,
      copies: SecretCopies.among(await Preferences.open()),
    );
    await secrets.write(SecureKeys.traktAccessToken, 'one');
    await secrets.write(SecureKeys.simklAccessToken, 'two');
    expect((ring.questions, secrets.unprotected), (1, true));

    ring.isLocked = false;
    await secrets.settle();
    expect(ring.values, isEmpty, reason: 'the app by itself asks no more');
    secrets.askAgain();
    await pumpEventQueue();
    expect(ring.values, {
      SecureKeys.traktAccessToken: 'one',
      SecureKeys.simklAccessToken: 'two',
    });
    expect((ring.questions, secrets.unprotected), (1, false));
  });

  test('a press asks once, whatever waits in the open, and a no leaves all as '
      'it was', () async {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    final secrets = AppSecrets(
      store: store,
      copies: SecretCopies.among(await Preferences.open()),
    );
    await secrets.write(SecureKeys.traktAccessToken, 'one');
    await secrets.write(SecureKeys.simklAccessToken, 'two');
    secrets.askAgain();
    await secrets.write(SecureKeys.anilistAccessToken, 'three');
    await pumpEventQueue();
    expect(ring.questions, 2);
    expect(ring.values, isEmpty);
    for (final (name, text) in [
      (SecureKeys.traktAccessToken, 'one'),
      (SecureKeys.simklAccessToken, 'two'),
      (SecureKeys.anilistAccessToken, 'three'),
    ]) {
      expect(await secrets.read(name) == text, isTrue);
    }
    expect(ring.questions, 2);
  });
}
