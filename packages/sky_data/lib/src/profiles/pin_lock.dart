/// The PIN of a profile: what is kept of it, and how often somebody may try.
///
/// It is a lock on a screen, not on the data. Four digits are ten thousand
/// PINs, which no hash hides from somebody who has the device's files. What it
/// has to do is to keep those at home out of each other's profile: so the wait
/// after wrong PINs grows, outlives the app's end, and a clock that is set back
/// doesn't shorten it. One that is set forward while the app is closed does skip
/// it: no clock but the device's own goes on then.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:meta/meta.dart';

import '../sealing/slow_hash.dart';
import 'profile_store.dart';

/// How many digits a PIN has.
const int kPinLength = 4;

/// How many wrong ones are free, before the first wait.
const int kPinFreeTries = 5;

/// How long the wait is after the fifth wrong PIN, the sixth, and so on; the
/// last one holds for all that follow.
const List<Duration> kPinWaits = [
  Duration(seconds: 30),
  Duration(minutes: 1),
  Duration(minutes: 5),
  Duration(minutes: 15),
  Duration(hours: 1),
];

/// Whether [text] can be a PIN: four digits, 0 to 9.
bool isPin(String text) => RegExp(r'^[0-9]{4}$').hasMatch(text);

/// How the hash is made: enough to be slow, little enough for a TV's memory.
const int _memoryKiB = 8 * 1024;
const int _passes = 3;

/// The most that a hash from another device may ask of this one: room for a
/// slower one than ours in a later version, and no TV that stands still.
const int _mostMemoryKiB = 32 * 1024;
const int _mostPasses = 6;

/// A PIN as it is kept: slow, salted, and never the PIN. This is what goes along
/// with the profile into a sync and into a sealed backup, so that a profile
/// locked here is locked there too.
///
/// Not into an open file, a log or the text of an error: with it in hand, ten
/// thousand tries are quickly made.
@immutable
final class PinHash {
  const PinHash._(
    this._salt,
    this._hash,
    this._usedMemoryKiB,
    this._usedPasses,
  );

  /// The hash of the new PIN [pin]. Slow: for an isolate.
  factory PinHash.of(String pin, {@visibleForTesting Random? random}) {
    if (!isPin(pin)) throw ArgumentError('A PIN has four digits');
    final salt = randomBytes(16, random: random);
    return PinHash._(
      salt,
      slowHash(pin, salt: salt, memoryKiB: _memoryKiB, passes: _passes),
      _memoryKiB,
      _passes,
    );
  }

  /// The hash that [json] is, or null for anything else: it may come from a file
  /// that somebody else made.
  static PinHash? tryParse(Object? json) {
    if (json
        case {
          'salt': final String salt,
          'hash': final String hash,
          'memory': final int memoryKiB,
          'passes': final int passes,
        }
        when memoryKiB >= 8 &&
            memoryKiB <= _mostMemoryKiB &&
            passes >= 1 &&
            passes <= _mostPasses) {
      try {
        final saltBytes = base64.decode(salt);
        final hashBytes = base64.decode(hash);
        if (saltBytes.length == 16 && hashBytes.length == 32) {
          return PinHash._(saltBytes, hashBytes, memoryKiB, passes);
        }
      } on FormatException {
        // No base64.
      }
    }
    return null;
  }

  final Uint8List _salt;
  final Uint8List _hash;
  final int _usedMemoryKiB;
  final int _usedPasses;

  Map<String, Object?> toJson() => {
    'salt': base64.encode(_salt),
    'hash': base64.encode(_hash),
    'memory': _usedMemoryKiB,
    'passes': _usedPasses,
  };

  /// Whether [pin] is the one. Slow: for an isolate.
  bool fits(String pin) => sameBytes(
    _hash,
    slowHash(pin, salt: _salt, memoryKiB: _usedMemoryKiB, passes: _usedPasses),
  );

  @override
  bool operator ==(Object other) =>
      other is PinHash &&
      sameBytes(other._salt, _salt) &&
      sameBytes(other._hash, _hash) &&
      other._usedMemoryKiB == _usedMemoryKiB &&
      other._usedPasses == _usedPasses;

  @override
  int get hashCode => Object.hashAll(_salt);

  /// Nothing of it: this may land in a log.
  @override
  String toString() => 'PinHash';
}

/// What this device alone keeps of a PIN: its hash, and the wrong ones since the
/// last right one. Those never travel, or a wrong PIN on the TV would lock a
/// phone.
@immutable
final class PinRecord {
  const PinRecord(this.hash, {this.misses = 0, this.missedAt = 0});

  /// The record that [text] is, or null for anything else.
  static PinRecord? tryParse(String text) {
    try {
      if (jsonDecode(text)
          case {
            'pin': final Object pin,
            'misses': final int misses,
            'missedAt': final int missedAt,
          }
          when misses >= 0) {
        final hash = PinHash.tryParse(pin);
        if (hash == null) return null;
        return PinRecord(hash, misses: misses, missedAt: missedAt);
      }
    } on FormatException {
      // Cut short, say.
    }
    return null;
  }

  final PinHash hash;

  /// How many wrong PINs came since the last right one.
  final int misses;

  /// When the last of them came, in milliseconds since 1970 by the device's
  /// clock.
  final int missedAt;

  /// The text to keep.
  String get text => jsonEncode({
    'pin': hash.toJson(),
    'misses': misses,
    'missedAt': missedAt,
  });

  /// How long nobody may try, counted from the last wrong PIN.
  Duration get wait => misses < kPinFreeTries
      ? Duration.zero
      : kPinWaits[min(misses - kPinFreeTries, kPinWaits.length - 1)];

  @override
  String toString() => 'PinRecord($misses wrong)';
}

/// The lock of one profile.
///
/// A try is written down as a wrong one **before** it is looked at, so that
/// ending the app in between gives nobody a free one.
final class PinLock {
  PinLock({
    required this._record,
    required this.save,
    required this.fits,
    required this.now,
    Stopwatch? running,
  }) : _running = running ?? (Stopwatch()..start());

  /// Keeps the record. When it can't, the lock goes on with what it has in
  /// memory: a full disk must not lock somebody out of their profile.
  final Future<void> Function(PinRecord record) save;

  /// [PinHash.fits], off the UI's isolate.
  final Future<bool> Function(PinHash hash, String pin) fits;

  /// The device's clock.
  final DateTime Function() now;

  /// Goes on whatever is done to the clock, as long as the app runs.
  final Stopwatch _running;

  /// Where [_running] stood at the last wrong PIN of this run of the app.
  Duration? _missedWhile;

  PinRecord _record;
  Future<void> _turn = Future.value();

  /// How long until somebody may try again.
  Duration get left {
    final wait = _record.wait;
    if (wait == Duration.zero) return wait;
    final since = _missedWhile;
    // Seen by this run of the app: the clock has no say.
    if (since != null) return _rest(wait, _running.elapsed - since);
    final passed = now().millisecondsSinceEpoch - _record.missedAt;
    if (passed < 0) {
      // The clock stands before the miss: the whole wait, from now on.
      _missedWhile = _running.elapsed;
      return wait;
    }
    return _rest(wait, Duration(milliseconds: passed));
  }

  /// Tries [pin]. One try at a time: a second one waits for the first.
  Future<PinAnswer> attempt(String pin) {
    final answer = _turn.then((_) => _attempt(pin));
    _turn = answer.then<void>((_) {}, onError: (Object _) {});
    return answer;
  }

  Future<PinAnswer> _attempt(String pin) async {
    final before = left;
    if (before > Duration.zero) return PinWait(before);
    final misses = _record.misses + 1;
    await _keep(
      PinRecord(
        _record.hash,
        misses: misses,
        missedAt: now().millisecondsSinceEpoch,
      ),
    );
    _missedWhile = _running.elapsed;
    if (await fits(_record.hash, pin)) {
      await _keep(PinRecord(_record.hash));
      return const PinRight();
    }
    // The wait begins with the answer, not with the slow look before it.
    _missedWhile = _running.elapsed;
    return misses < kPinFreeTries
        ? PinWrong(kPinFreeTries - misses)
        : PinWait(_record.wait);
  }

  Future<void> _keep(PinRecord record) async {
    _record = record;
    try {
      await save(record);
    } on Exception {
      // Kept in memory; see [save].
    }
  }

  static Duration _rest(Duration wait, Duration passed) =>
      passed >= wait ? Duration.zero : wait - passed;
}
