import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_mpv/src/engine/mpv_cache_plan.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

const mib = 1 << 20;

/// What the app gives a film on a computer.
const film = BufferBudget(
  maxBytes: 512 * mib,
  minBuffer: Duration(seconds: 15),
  maxBuffer: Duration(seconds: 180),
  startBuffer: Duration(seconds: 1),
  afterRebuffer: Duration(seconds: 3),
  backBuffer: Duration(seconds: 30),
  diskCacheBytes: 0,
);

void main() {
  test('a budget maps to cache options', () {
    const plan = MpvCachePlan(film);
    expect(plan.readAhead, {
      'cache-secs': '180.000000',
      'demuxer-hysteresis-secs': '15.000000',
      'demuxer-max-bytes': '${437 * mib}',
      'demuxer-max-back-bytes': '${75 * mib}',
    });
    expect(plan.startWait, '1.000000');
    expect(plan.stallWait(), '3.000000');
  });

  test('back bytes never exceed a third of the budget', () {
    (int, int) bytes(BufferBudget budget) {
      final options = MpvCachePlan(budget).readAhead;
      return (
        int.parse(options['demuxer-max-bytes']!),
        int.parse(options['demuxer-max-back-bytes']!),
      );
    }

    // Thirty seconds are 75 MiB, more than a third of this.
    expect(bytes(film.copyWith(maxBytes: 90 * mib)), (60 * mib, 30 * mib));
    expect(bytes(film.copyWith(backBuffer: const Duration(days: 99999))), (
      512 * mib - 512 * mib ~/ 3,
      512 * mib ~/ 3,
    ));
    // A file on this device is there anyway.
    expect(bytes(film.copyWith(backBuffer: Duration.zero)), (512 * mib, 0));
    for (final maxBytes in [1, 2, 3, 100, mib, 100 * mib + 1]) {
      final (ahead, back) = bytes(film.copyWith(maxBytes: maxBytes));
      expect(ahead + back, maxBytes, reason: 'no byte is lost or added');
      expect(back * 3, lessThanOrEqualTo(maxBytes));
    }
  });

  test('equal min and max buffer means no hysteresis', () {
    String hysteresis(BufferBudget budget) =>
        MpvCachePlan(budget).readAhead['demuxer-hysteresis-secs']!;

    const max = Duration(seconds: 60);
    expect(
      hysteresis(film.copyWith(minBuffer: max, maxBuffer: max)),
      '0.000000',
    );
    expect(
      hysteresis(
        film.copyWith(minBuffer: const Duration(seconds: 59), maxBuffer: max),
      ),
      '59.000000',
    );
  });

  test('no open or seek waits for less than a second', () {
    for (final short in [Duration.zero, const Duration(milliseconds: 999)]) {
      final hasty = film.copyWith(startBuffer: short, afterRebuffer: short);
      expect(MpvCachePlan(hasty).startWait, '1.000000');
      expect(MpvCachePlan(hasty).stallWait(), mpvSeconds(short));
    }
  });

  test('a live open waits for at least six seconds', () {
    const live = MpvCachePlan(film, isLive: true);
    expect(live.startWait, '6.000000');
    final patient = film.copyWith(startBuffer: const Duration(seconds: 8));
    expect(MpvCachePlan(patient, isLive: true).startWait, '8.000000');
    // After a stall the budget's own number counts, and so does all else.
    expect(live.stallWait(), '3.000000');
    expect(live.readAhead, const MpvCachePlan(film).readAhead);
  });

  test('more has to be there after each stall', () {
    List<String> waits(MpvCachePlan plan) => [
      for (var stalls = 0; stalls < 6; stalls++) plan.stallWait(stalls),
    ];
    List<String> seconds(List<int> all) => [
      for (final one in all) mpvSeconds(Duration(seconds: one)),
    ];
    expect(waits(const MpvCachePlan(film)), seconds([3, 6, 10, 15, 15, 15]));
    // A live stream comes no faster than it plays.
    expect(
      waits(const MpvCachePlan(film, isLive: true)),
      seconds([3, 6, 6, 6, 6, 6]),
    );
    // Never less than the budget says, and never more than is held.
    final patient = film.copyWith(afterRebuffer: const Duration(seconds: 8));
    expect(waits(MpvCachePlan(patient)), seconds([8, 8, 10, 15, 15, 15]));
    final small = film.copyWith(maxBuffer: const Duration(seconds: 7));
    expect(waits(MpvCachePlan(small)), seconds([3, 6, 7, 7, 7, 7]));
  });

  test('stalls count until there was none for five minutes', () {
    int at(num minutes) => (minutes * Duration.microsecondsPerMinute).round();
    final stalls = RecentStalls();
    expect(stalls.countAt(at(0)), 0);
    stalls.add(at(1));
    stalls.add(at(5));
    expect(stalls.countAt(at(9.9)), 2);
    stalls.add(at(9.9));
    expect(stalls.countAt(at(14.8)), 3);
    expect(stalls.countAt(at(14.9)), 0);
    stalls.add(at(20));
    expect(stalls.countAt(at(21)), 1);
  });

  test('a playlist that may grow is read on at each part', () {
    const plan = MpvCachePlan(film, mayGrow: true);
    expect(plan.readAhead, {
      ...const MpvCachePlan(film).readAhead,
      'demuxer-hysteresis-secs': '180.000000',
    });
    expect(plan.startWait, '1.000000');
    expect(plan.stallWait(), '3.000000');
  });

  test('a DASH film reads ahead like any other', () {
    expect(
      const MpvCachePlan(film, isDash: true).readAhead,
      const MpvCachePlan(film).readAhead,
    );
  });

  test('a live DASH stream reads five seconds ahead', () {
    const plan = MpvCachePlan(film, isDash: true, isLive: true);
    expect(plan.readAhead, {
      'cache-secs': '5.000000',
      'demuxer-hysteresis-secs': '5.000000',
      'demuxer-max-bytes': '${437 * mib}',
      'demuxer-max-back-bytes': '${75 * mib}',
    });
    // More than that would never be there.
    expect(plan.startWait, '2.000000');
    expect(plan.stallWait(), '2.000000');
  });

  test('seconds keep all their decimals and never have an exponent', () {
    expect(mpvSeconds(Duration.zero), '0.000000');
    expect(mpvSeconds(const Duration(microseconds: 1)), '0.000001');
    expect(
      mpvSeconds(const Duration(hours: 2, milliseconds: 40, microseconds: 7)),
      '7200.040007',
    );
    expect(mpvSeconds(const Duration(days: 36500)), '3153600000.000000');
    // A minus would count from the end of the film.
    expect(mpvSeconds(const Duration(seconds: -5)), '0.000000');
  });
}
