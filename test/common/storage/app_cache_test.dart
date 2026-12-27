import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/common/storage/app_cache.dart';
import 'package:talker/talker.dart' show LogLevel;

import '../../support/test_logging.dart';

void main() {
  OwnedCache cache(
    String id, {
    int bytes = 0,
    Object? error,
    List<String>? order,
    Future<void>? until,
  }) => OwnedCache(
    id,
    bytes: () async => error == null ? bytes : throw error,
    clear: () async {
      order?.add(id);
      await until;
      if (error != null) throw error;
    },
  );

  testLogging('the size is all of them together, and one that fails counts as '
      'nothing', (tester) async {
    final caches = AppCaches([
      cache('a', bytes: 5),
      cache('b', error: const FormatException('/Users/someone/film.srt')),
      cache('c', bytes: 7),
    ]);
    expect(await caches.bytes(), 12);
    expect(loggedMessages(LogLevel.warning), [
      'Cache b: its size could not be read (FormatException)',
    ]);
    expect(await AppCaches(const []).bytes(), 0);
  });

  testLogging(
    'one that fails does not keep the ones after it, and the answer says '
    'that something stayed',
    (tester) async {
      final order = <String>[];
      final caches = AppCaches([
        cache('a', order: order),
        cache('b', order: order, error: StateError('a film\'s name')),
        cache('c', order: order),
      ]);
      expect(await caches.clear(), isFalse);
      expect(order, ['a', 'b', 'c']);
      expect(loggedMessages(LogLevel.warning), [
        'Cache b: not all of it could be cleared (StateError)',
      ]);
      expect(await AppCaches([cache('a')]).clear(), isTrue);
    },
  );

  testLogging(
    'one that never ends does not keep the ones after it, and counts as not '
    'emptied',
    (tester) async {
      final order = <String>[];
      final caches = AppCaches([
        cache('a', order: order, until: Completer<void>().future),
        cache('b', order: order),
      ]);
      final cleared = caches.clear(limit: const Duration(seconds: 2));
      await tester.pump(const Duration(seconds: 1));
      expect(order, ['a']);
      await tester.pump(const Duration(seconds: 1));
      expect(await cleared, isFalse);
      expect(order, ['a', 'b']);
      expect(loggedMessages(LogLevel.warning), [
        'Cache a: not all of it could be cleared (TimeoutException)',
      ]);
    },
  );

  test('a second call joins the clear that runs, and a later one clears '
      'again', () async {
    final order = <String>[];
    final held = Completer<void>();
    final caches = AppCaches([
      cache('a', order: order, until: held.future),
      cache('b', order: order),
    ]);
    final first = caches.clear();
    final second = caches.clear();
    await pumpEventQueue();
    expect(order, ['a']);
    held.complete();
    expect(await Future.wait([first, second]), [true, true]);
    expect(order, ['a', 'b']);
    await caches.clear();
    expect(order, ['a', 'b', 'a', 'b']);
  });
}
