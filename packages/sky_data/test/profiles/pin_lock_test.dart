import 'dart:async';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_data/src/profiles/pin_lock.dart';
import 'package:sky_data/src/profiles/profile_store.dart';

final class _Clock implements Stopwatch {
  @override
  Duration elapsed = Duration.zero;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// A device: what it keeps, its clock, and the app that is started on it.
final class _Device {
  DateTime clock = DateTime.utc(2026, 12, 27, 23);
  _Clock running = _Clock();
  PinRecord kept = PinRecord(PinHash.of('4711', random: Random(1)));
  bool diskFull = false;
  int looks = 0;
  Completer<void>? hold;

  late PinLock lock = _lock();

  PinLock _lock() => PinLock(
    record: PinRecord.tryParse(kept.text)!,
    save: (record) async {
      if (diskFull) throw Exception('full');
      kept = record;
    },
    // The real hash has tests of its own.
    fits: (_, pin) async {
      looks++;
      await hold?.future;
      return pin == '4711';
    },
    now: () => clock,
    running: running,
  );

  void restart() {
    running = _Clock();
    lock = _lock();
  }

  void pass(Duration time) {
    clock = clock.add(time);
    running.elapsed += time;
  }

  Future<PinAnswer> wrong([int times = 1]) async {
    late PinAnswer last;
    for (var i = 0; i < times; i++) {
      last = await lock.attempt('0000');
    }
    return last;
  }
}

Matcher _isWrong({required int left}) =>
    isA<PinWrong>().having((a) => a.triesLeft, 'triesLeft', left);

Matcher _isWait(Duration left) =>
    isA<PinWait>().having((a) => a.left, 'left', left);

void main() {
  test('a PIN is four digits, 0 to 9', () {
    for (final good in ['0000', '4711', '9999']) {
      expect(isPin(good), isTrue, reason: good);
    }
    for (final bad in ['', '123', '12345', '12a4', ' 123', '1234\n', '١٢٣٤']) {
      expect(isPin(bad), isFalse, reason: bad);
      expect(() => PinHash.of(bad), throwsArgumentError);
    }
  });

  test('a hash knows its PIN and no other, also after it was kept', () {
    final made = PinHash.of('4711');
    final kept = PinRecord.tryParse(PinRecord(made).text)!;
    expect(kept.hash, made);
    expect(kept.hash.fits('4711'), isTrue);
    expect(kept.hash.fits('4712'), isFalse);
    expect(kept.text, isNot(contains('4711')));
    expect('$made $kept', 'PinHash PinRecord(0 wrong)');
  });

  test('the same PIN twice is kept as two different hashes', () {
    expect(PinHash.of('4711'), isNot(PinHash.of('4711')));
  });

  test('what travels has no wrong tries in it', () {
    expect(PinHash.of('4711').toJson().keys, [
      'salt',
      'hash',
      'memory',
      'passes',
    ]);
  });

  test('what is no record is none', () {
    for (final text in ['', '{', '{}', '[]', 'null', '{"pin": {}}']) {
      expect(PinRecord.tryParse(text), isNull, reason: text);
    }
    final good = PinRecord(PinHash.of('4711', random: Random(1))).text;
    expect(PinRecord.tryParse(good), isNotNull);
    expect(
      PinRecord.tryParse(good.replaceFirst('"misses":0', '"misses":-9')),
      isNull,
    );
    expect(PinRecord.tryParse(good.substring(0, good.length - 3)), isNull);
  });

  test('a hash from elsewhere that asks too much of this device is none', () {
    final good = PinHash.of('4711', random: Random(1)).toJson();
    expect(PinHash.tryParse(good), isNotNull);
    expect(
      PinHash.tryParse({...good, 'memory': 32 * 1024, 'passes': 6}),
      isNotNull,
    );
    for (final change in <String, Object?>{
      'memory': 32 * 1024 + 1,
      'passes': 7,
      'salt': '',
      'hash': 'AAAA',
    }.entries) {
      expect(
        PinHash.tryParse({...good, change.key: change.value}),
        isNull,
        reason: change.key,
      );
      expect(PinHash.tryParse({...good}..remove(change.key)), isNull);
    }
    for (final other in [null, 3, 'x', const <Object?>[]]) {
      expect(PinHash.tryParse(other), isNull);
    }
  });

  test(
    'four wrong ones are free, the fifth waits, and the waits grow',
    () async {
      final device = _Device();
      for (final left in [4, 3, 2, 1]) {
        expect(await device.wrong(), _isWrong(left: left));
        expect(device.lock.left, Duration.zero);
      }
      for (final wait in [...kPinWaits, kPinWaits.last, kPinWaits.last]) {
        expect(await device.wrong(), _isWait(wait));
        expect(device.lock.left, wait);
        device.pass(wait);
        expect(device.lock.left, Duration.zero);
      }
    },
  );

  test('a try in the wait is not looked at and does not lengthen it', () async {
    final device = _Device();
    await device.wrong(5);
    final looks = device.looks;
    device.pass(const Duration(seconds: 10));
    expect(
      await device.lock.attempt('4711'),
      _isWait(const Duration(seconds: 20)),
    );
    expect(device.looks, looks);
    expect(device.kept.misses, 5);
    device.pass(const Duration(seconds: 20));
    expect(await device.lock.attempt('4711'), isA<PinRight>());
  });

  test('the right one makes all five free again', () async {
    final device = _Device();
    await device.wrong(4);
    expect(await device.lock.attempt('4711'), isA<PinRight>());
    expect(device.kept.misses, 0);
    expect(await device.wrong(), _isWrong(left: 4));
  });

  test('the count and the wait outlive the app', () async {
    final device = _Device();
    await device.wrong(3);
    device.restart();
    expect(await device.wrong(), _isWrong(left: 1));
    await device.wrong();
    device
      ..pass(const Duration(seconds: 12))
      ..restart();
    expect(device.lock.left, const Duration(seconds: 18));
  });

  test('ending the app while a PIN is looked at gives no free try', () async {
    final device = _Device();
    await device.wrong(4);
    device.hold = Completer();
    unawaited(device.lock.attempt('0000'));
    await pumpEventQueue();
    expect(device.kept.misses, 5);
    device.restart();
    expect(device.lock.left, kPinWaits.first);
  });

  test('a clock that is set back does not shorten the wait', () async {
    final device = _Device();
    await device.wrong(5);
    device.clock = device.clock.subtract(const Duration(days: 1));
    expect(device.lock.left, kPinWaits.first);
    device.pass(const Duration(seconds: 10));
    expect(device.lock.left, const Duration(seconds: 20));
    // Nor does it lock for a day after a new start.
    device.restart();
    expect(device.lock.left, kPinWaits.first);
    device.pass(kPinWaits.first);
    expect(device.lock.left, Duration.zero);
  });

  test('nor one that is set on, while the app runs', () async {
    final device = _Device();
    await device.wrong(5);
    device.clock = device.clock.add(const Duration(days: 1));
    expect(device.lock.left, kPinWaits.first);
  });

  test('two tries at once are two tries', () async {
    final device = _Device();
    await device.wrong(3);
    final answers = await Future.wait([
      device.lock.attempt('0000'),
      device.lock.attempt('1111'),
      device.lock.attempt('4711'),
    ]);
    expect(answers[0], _isWrong(left: 1));
    expect(answers[1], _isWait(kPinWaits.first));
    expect(answers[2], _isWait(kPinWaits.first));
  });

  test('a full disk locks nobody out, and still counts', () async {
    final device = _Device()..diskFull = true;
    expect(await device.wrong(4), _isWrong(left: 1));
    expect(await device.lock.attempt('4711'), isA<PinRight>());
    expect(await device.wrong(5), _isWait(kPinWaits.first));
  });

  test('a look that fails leaves the lock usable', () async {
    var fail = true;
    final lock = PinLock(
      record: PinRecord(PinHash.of('4711', random: Random(1))),
      save: (_) async {},
      fits: (_, pin) async => fail ? throw StateError('gone') : pin == '4711',
      now: () => DateTime.utc(2026),
    );
    await expectLater(lock.attempt('4711'), throwsStateError);
    fail = false;
    expect(await lock.attempt('4711'), isA<PinRight>());
  });
}
