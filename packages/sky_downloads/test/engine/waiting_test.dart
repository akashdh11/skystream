// When a film is tried again (plan 5B, R9). The clock is the test's own: a night
// takes no time here.
import 'package:sky_downloads/sky_downloads.dart';
import 'package:test/test.dart';

const _mb = 1024 * 1024;
const _busy = TryAgain(TryAgainReason.busy, status: 500);
const _cut = TryAgain(TryAgainReason.cut);
const _unreachable = TryAgain(TryAgainReason.unreachable);

void main() {
  late DateTime now;
  late Patience patience;

  setUp(() {
    now = DateTime.utc(2026, 12, 22, 22);
    patience = Patience();
  });

  WhatNext after(
    TryAgain why, {
    int further = 0,
    bool? ranges = true,
    NetworkLook network = NetworkLook.there,
  }) => patience.after(
    why,
    further: further,
    ranges: ranges,
    network: network,
    now: now,
  );

  Duration waits(WhatNext next, WaitReason reason) {
    expect(next, isA<WaitsFor>());
    expect((next as WaitsFor).reason, reason);
    return next.after!;
  }

  test(
    'eight tries that bring nothing are the end, an hour after the first',
    () {
      final all = <int>[];
      var next = after(_busy);
      while (next is WaitsFor) {
        all.add(waits(next, WaitReason.busy).inMinutes);
        now = now.add(next.after!);
        next = after(_busy);
      }
      expect(next, isA<GivesUp>());
      expect(all, [1, 2, 5, 10, 15, 15, 15]);
      expect(now.difference(DateTime.utc(2026, 12, 22, 22)).inMinutes, 63);
    },
  );

  test('one that gets further in between is tried as often again', () {
    for (var i = 0; i < 7; i++) {
      expect(after(_busy), isA<WaitsFor>());
    }
    expect(after(_cut, further: 1), isA<OnceMore>());
    expect(patience.tries, 0);
    for (var i = 0; i < 7; i++) {
      expect(after(_unreachable), isA<WaitsFor>());
    }
    // Busy at the second gap, after the first was filled: that is one try.
    expect(waits(after(_busy, further: 5), WaitReason.busy).inMinutes, 1);
    expect(patience.tries, 1);
  });

  test('what was tried before a kill counts', () {
    patience = Patience(tries: 6);
    expect(waits(after(_busy), WaitReason.busy).inMinutes, 15);
    expect(after(_busy), isA<GivesUp>());
  });

  test('started by the person it counts from the beginning', () {
    for (var i = 0; i < 7; i++) {
      after(_busy);
    }
    patience.beginAnew();
    expect(waits(after(_busy), WaitReason.busy).inMinutes, 1);
  });

  group('a cut line', () {
    List<int> pauses(List<int> further) => [
      for (final bytes in further)
        (after(_cut, further: bytes) as OnceMore).after.inSeconds,
    ];

    test('that got far is no news', () {
      expect(pauses(List.filled(9, 300 * _mb)), everyElement(1));
      expect(patience.tries, 0);
    });

    test('that comes soon again takes longer each time, a minute at most', () {
      expect(pauses(List.filled(9, _mb)), [1, 2, 4, 8, 16, 32, 60, 60, 60]);
      expect(pauses([16 * _mb, _mb, _mb]), [1, 2, 4]);
    });

    test('is a try each time where all has to come once more', () {
      for (var i = 0; i < 7; i++) {
        final next = after(_cut, further: 300 * _mb, ranges: false);
        expect(next, isA<WaitsFor>());
      }
      expect(after(_cut, further: 300 * _mb, ranges: false), isA<GivesUp>());
    });
  });

  group('without a network', () {
    test('nothing counts, however long it lasts', () {
      for (var i = 0; i < 2000; i++) {
        final next = after(_unreachable, network: NetworkLook.none);
        expect(waits(next, WaitReason.noNetwork).inMinutes, 2);
        now = now.add(const Duration(minutes: 2));
      }
      expect(patience.tries, 0);
      // A cut that got further waits for it too.
      final next = after(_cut, further: 5, network: NetworkLook.none);
      waits(next, WaitReason.noNetwork);
    });

    test('but with one that leads nowhere, for a day at most', () {
      WhatNext next() =>
          after(_unreachable, network: NetworkLook.withoutInternet);
      final begun = now;
      while (now.difference(begun) < const Duration(days: 1)) {
        waits(next(), WaitReason.noNetwork);
        now = now.add(const Duration(minutes: 30));
      }
      expect(patience.tries, 0);
      for (var i = 0; i < 7; i++) {
        waits(next(), WaitReason.busy);
      }
      expect(next(), isA<GivesUp>());
    });

    test('that somebody tells of: no time brings it back', () {
      patience = Patience(limits: EngineLimits.withoutScreen);
      final next = after(_unreachable, network: NetworkLook.none);
      expect((next as WaitsFor).reason, WaitReason.noNetwork);
      expect(next.after, isNull);
      expect(patience.tries, 0);
    });

    test('one that leads nowhere is tried less and less often, whatever '
        'engine that is', () {
      final since = NoInternet();
      final begun = now;
      final tried = <int>[];
      while (now.difference(begun) < const Duration(hours: 3)) {
        // Each time another film, and another engine that knows since when.
        patience = Patience(
          limits: EngineLimits.withoutScreen,
          noInternet: NoInternet()..know(since: since.since, last: since.last),
        );
        final next = after(_unreachable, network: NetworkLook.withoutInternet);
        since.goneAt(now);
        now = now.add(waits(next, WaitReason.noNetwork));
        tried.add(now.difference(begun).inMinutes);
      }
      expect(tried, [2, 7, 17, 32, 62, 92, 122, 152, 182]);
    });

    test('what one film finds out goes for all', () {
      final shared = NoInternet();
      final [one, two] = [
        for (var i = 0; i < 2; i++) Patience(noInternet: shared),
      ];
      void look(Patience film, NetworkLook network) => film.after(
        _unreachable,
        further: 0,
        ranges: true,
        network: network,
        now: now,
      );
      look(one, NetworkLook.withoutInternet);
      expect(shared.since, now);
      look(two, NetworkLook.there);
      expect(shared.since, isNull);
    });

    test('what nobody has looked at for hours counts anew: a film paused in a '
        'bad evening has its day again a week later', () {
      WhatNext next() =>
          after(_unreachable, network: NetworkLook.withoutInternet);
      waits(next(), WaitReason.noNetwork);
      now = now.add(const Duration(days: 7));
      final since = now;
      while (now.difference(since) < const Duration(days: 1)) {
        waits(next(), WaitReason.noNetwork);
        // As late as a device that sleeps is.
        now = now.add(const Duration(hours: 5));
      }
      expect(patience.tries, 0);
      waits(next(), WaitReason.busy);
    });

    test('a clock that is set back: it counts from then on, and is tried less '
        'and less often all the same', () {
      final shared = NoInternet()..know(since: now, last: now);
      now = now.subtract(const Duration(days: 300));
      expect(shared.goneAt(now), Duration.zero);
      expect(
        shared.goneAt(now.add(const Duration(hours: 2))),
        const Duration(hours: 2),
      );
    });

    test('a day begins anew when somebody was reached in between', () {
      WhatNext next() =>
          after(_unreachable, network: NetworkLook.withoutInternet);
      waits(next(), WaitReason.noNetwork);
      now = now.add(const Duration(hours: 23));
      waits(after(_unreachable), WaitReason.busy);
      waits(next(), WaitReason.noNetwork);
      now = now.add(const Duration(hours: 23));
      waits(next(), WaitReason.noNetwork);
      expect(patience.tries, 1);
    });
  });

  group('a site that says when', () {
    WaitsFor told(Duration time, {int status = 429}) =>
        after(TryAgain(TryAgainReason.busy, status: status, after: time))
            as WaitsFor;

    test('is asked then, an hour later at most', () {
      expect(told(const Duration(minutes: 20)).after!.inMinutes, 20);
      expect(told(const Duration(days: 2)).after, const Duration(hours: 1));
    });

    test('and wants it soon, is asked soon once, and never at once', () {
      expect(told(const Duration(seconds: 7)).after!.inSeconds, 7);
      // Else all tries would be over in a minute.
      expect(told(const Duration(seconds: 7)).after!.inMinutes, 2);
      patience.beginAnew();
      expect(told(Duration.zero).after, const Duration(seconds: 1));
    });

    test('says it for all its films with 429 and 503', () {
      expect(told(Duration.zero).isTheSites, isTrue);
      expect(told(Duration.zero, status: 503).isTheSites, isTrue);
      expect(told(Duration.zero, status: 500).isTheSites, isFalse);
    });
  });

  test('a site that is giving another film can be asked for hours', () {
    WaitsFor beside() => patience.after(
      const TryAgain(TryAgainReason.busy, status: 429),
      further: 0,
      ranges: null,
      network: NetworkLook.there,
      now: now,
      isBeside: true,
    ) as WaitsFor;
    final minutes = [for (var i = 0; i < 20; i++) beside().after!.inMinutes];
    expect(minutes.take(6), [1, 2, 5, 10, 15, 15]);
    expect(patience.tries, 0);
    // Alone it counts, from the beginning.
    expect(waits(after(_busy), WaitReason.busy).inMinutes, 1);
    expect(patience.tries, 1);
  });

  test('the site told another of its films: that counts here too', () {
    for (var i = 0; i < 7; i++) {
      expect(patience.siteWasBusy(), isFalse);
    }
    expect(patience.siteWasBusy(), isTrue);
  });
}
