import 'dart:math' as math;

import 'package:sky_player_platform_interface/sky_player_platform_interface.dart'
    show BufferBudget;

/// How much memory a computer has, in bytes, and how much of it programs could
/// get now without others being swapped out.
typedef HostMemory = ({int total, int free});

/// How much of its budget a film may hold.
///
/// What mpv has read ahead is the one thing here that can give way when the
/// computer runs short of memory: with less of it a film plays as well, only an
/// outage has to be shorter. Without that everything gets slow, and Linux ends
/// the largest program, which is this one.
final class MemoryShare {
  int? _limit;
  int _cutAt = 0;
  int _looksAt = 0;
  int? _roomSince;

  /// Whether it is time to look at the memory again.
  bool isDue(int now) => now >= _looksAt;

  /// A film opens at [now], and gets the room there is. The [held] bytes of the
  /// one before are given back. If it is the same film once more ([isAgain]), what
  /// it had to do without stays away.
  void begin(
    HostMemory? memory,
    int now, {
    required int held,
    bool isAgain = false,
  }) {
    _looksAt = now + _lookTime;
    _cutAt = now - _pause;
    _roomSince = null;
    if (memory == null) {
      _limit = null;
      return;
    }
    final room = math.max(_least, memory.free + held - _leastOf(memory));
    final before = _limit;
    _limit = isAgain && before != null ? math.min(before, room) : room;
  }

  /// The computer has so much [memory] at [now], in microseconds, null when nobody
  /// knows, and the film holds [held] bytes.
  void look(HostMemory? memory, int now, {required int held}) {
    _looksAt = now + _lookTime;
    if (memory == null) return;
    final limit = _limit;
    if (isShort(memory)) {
      _roomSince = null;
      // What lies ahead of the film goes only as it plays: until then the last cut
      // hasn't shown yet.
      final isDown = limit == null || held <= limit + _around;
      if (!isDown || now - _cutAt < _pause) return;
      _limit = math.max(_least, held ~/ 2);
      _cutAt = now;
    } else if (limit != null) {
      if (memory.free - _leastOf(memory) < 2 * limit) {
        _roomSince = null;
      } else if (now - (_roomSince ??= now) >= _calm) {
        _limit = 2 * limit;
        _roomSince = now;
      }
    }
  }

  static bool isShort(HostMemory memory) => memory.free < _leastOf(memory);

  /// How much has to stay free.
  static int _leastOf(HostMemory memory) =>
      (memory.total ~/ 16).clamp(_leastFree, _mostFree);

  /// What is left of [budget].
  BufferBudget of(BufferBudget budget) {
    final limit = _limit;
    return limit == null || limit >= budget.maxBytes
        ? budget
        : budget.copyWith(maxBytes: limit);
  }

  static const _mib = 1 << 20;

  /// Below that even a film with little data would stand at each hiccup.
  static const _least = 64 * _mib;
  static const _leastFree = 300 * _mib;
  static const _mostFree = 1024 * _mib;

  /// mpv reads a little more than it is told to.
  static const _around = 16 * _mib;
  static const _lookTime = 10 * Duration.microsecondsPerSecond;
  static const _pause = 30 * Duration.microsecondsPerSecond;

  /// So long there has to be room before the film may hold twice as much again.
  static const _calm = 3 * Duration.microsecondsPerMinute;
}
