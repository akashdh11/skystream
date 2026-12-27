// Which film is next (plan 5B, R4). Whole evenings pass here without a clock: a
// town of sites answers, and the queue says who asks.
import 'package:sky_downloads/sky_downloads.dart';
import 'package:test/test.dart';

final _begin = DateTime.utc(2026, 12, 22, 20);

void main() {
  late FilmQueue queue;
  setUp(() => queue = FilmQueue(filmsAtOnce: 3));

  DateTime added(int number) => _begin.add(Duration(seconds: number));

  void put(int number, {String site = 'a', DateTime? when}) =>
      queue.put('$number', added: added(number), site: site, when: when);

  List<String> takeAll([DateTime? now]) => [
    for (
      var id = queue.take(now ?? _begin);
      id != null;
      id = queue.take(now ?? _begin)
    )
      id,
  ];

  group('as many as it may, the oldest first', () {
    for (final limit in [1, 3, 10]) {
      test('$limit of 12 films of one site', () {
        queue.filmsAtOnce = limit;
        for (final number in [7, 3, 11, 0, 5, 9, 1, 8, 2, 10, 4, 6]) {
          put(number);
        }
        final begun = takeAll();
        expect(begun, [for (var i = 0; i < limit; i++) '$i']);
        // One goes, and the next one comes.
        final order = [...begun];
        while (queue.atWork.isNotEmpty) {
          queue.leave(queue.atWork.first);
          order.addAll(takeAll());
        }
        expect(order, [for (var i = 0; i < 12; i++) '$i']);
      });
    }

    test('a lower number stops nobody, a higher one starts more at once', () {
      for (var i = 0; i < 9; i++) {
        put(i);
      }
      expect(takeAll(), ['0', '1', '2']);
      queue.filmsAtOnce = 1;
      expect(queue.atWork, hasLength(3));
      queue.leave('0');
      queue.leave('1');
      expect(takeAll(), isEmpty);
      queue.leave('2');
      expect(takeAll(), ['3']);
      queue.filmsAtOnce = 4;
      expect(takeAll(), ['4', '5', '6']);
    });

    test('one that has waited has its old place', () {
      final later = _begin.add(const Duration(minutes: 2));
      for (var i = 0; i < 5; i++) {
        put(i);
      }
      expect(takeAll(), ['0', '1', '2']);
      put(1, when: later);
      expect(takeAll(), ['3']);
      expect(queue.wakeAt(_begin), later);
      queue.leave('0');
      expect(takeAll(later), ['1']);
      expect(queue.wakeAt(later), isNull);
    });

    test('200 of seven sites all get their turn', () {
      for (var i = 0; i < 200; i++) {
        put(i, site: 'site ${i % 7}');
      }
      var count = takeAll().length;
      while (queue.atWork.isNotEmpty) {
        queue.leave(queue.atWork.first);
        count += takeAll().length;
      }
      expect(count, 200);
    });

    test('a clock that was set back holds nobody up', () {
      put(0, when: _begin.add(const Duration(days: 3)));
      expect(takeAll(), ['0']);
    });
  });

  group('one that waits for a word', () {
    void putWaiting(int number) => queue.put(
      '$number',
      added: added(number),
      site: 'a',
      waitsForWord: true,
    );

    test('is started by no time, and wakes nobody', () {
      putWaiting(0);
      expect(takeAll(), isEmpty);
      expect(queue.isHeld('0', _begin), isTrue);
      expect(queue.wakeAt(_begin), isNull);
      expect(takeAll(_begin.add(const Duration(days: 9))), isEmpty);
      queue.hurry(['0']);
      expect(takeAll(), ['0']);
    });

    test('holds up no other film of its site, also a busy one', () {
      putWaiting(0);
      put(1);
      put(2);
      expect(takeAll(), ['1', '2']);
      final until = _begin.add(const Duration(minutes: 5));
      for (final id in ['1', '2']) {
        queue.siteIsBusy(id, until: until, now: _begin);
      }
      expect(queue.wakeAt(_begin), until);
      expect(takeAll(until), ['1']);
    });

    test('and is ordered anew waits for nothing', () {
      putWaiting(0);
      put(0);
      expect(takeAll(), ['0']);
    });
  });

  group('what the sites have said, the next queue knows', () {
    /// A queue with the same films, after the one of this test has ended.
    FilmQueue next(Iterable<int> numbers, {Duration after = Duration.zero}) {
      final sites = EngineWaits.fromPlain(
        EngineWaits(sites: queue.sitesAt(_begin)).toPlain(),
      ).sites;
      queue = FilmQueue(filmsAtOnce: 3);
      for (final number in numbers) {
        put(number);
      }
      return queue..know(sites, now: _begin.add(after));
    }

    test('a busy one is left alone, and then asked for one film, the next in '
        'line', () {
      for (var i = 0; i < 5; i++) {
        put(i);
      }
      final until = _begin.add(const Duration(minutes: 5));
      for (final id in takeAll()) {
        queue.siteIsBusy(id, until: until, now: _begin);
      }
      next([0, 1, 2, 3, 4]);
      expect(takeAll(), isEmpty);
      expect(queue.wakeAt(_begin), until);
      expect(takeAll(until), ['3']);
      // It gives something: then all may.
      expect(queue.served('3'), isTrue);
      expect(takeAll(until), ['0', '1']);
    });

    test('one whose time is over still counts as busy', () {
      put(0);
      final until = _begin.add(const Duration(minutes: 5));
      queue.siteIsBusy(takeAll().single, until: until, now: _begin);
      next([0, 1, 2]);
      expect(takeAll(_begin.add(const Duration(days: 2))), ['1']);
    });

    test('one that gives one film at a time gets one', () {
      put(0);
      put(1);
      takeAll();
      queue
        ..served('0')
        ..refusedInCompany('1')
        ..leave('0');
      expect(takeAll(), ['1']);
      queue.served('1');
      next([1, 2, 3]);
      expect(takeAll(), ['1']);
      // A day after it was found out it is tried again, however many engines
      // have come and gone.
      next([1, 2, 3], after: const Duration(hours: 23));
      expect(takeAll(), ['1']);
      next([1, 2, 3], after: const Duration(hours: 25));
      expect(takeAll(), ['1', '2', '3']);
    });

    test('and of one that has said nothing there is nothing to say', () {
      put(0);
      takeAll();
      queue.served('0');
      expect(queue.sitesAt(_begin), isEmpty);
      next([0]);
      expect(takeAll(), ['0']);
    });
  });

  group('a site that gives one film at a time', () {
    test('is found out by a refusal in company, and then gets one', () {
      for (var i = 0; i < 4; i++) {
        put(i);
      }
      put(9, site: 'b');
      expect(takeAll(), ['0', '1', '2']);
      expect(queue.served('0'), isFalse);
      queue
        ..refusedInCompany('1')
        ..refusedInCompany('2');
      // Another site's film goes on, and no other of this one starts.
      expect(takeAll(), ['9']);
      expect(queue.isHeld('1', _begin), isTrue);
      expect(queue.isHeld('3', _begin), isTrue);
      queue.leave('0');
      expect(takeAll(), ['1']);
      queue.served('1');
      expect(takeAll(), isEmpty);
      queue.leave('1');
      expect(takeAll(), ['2']);
      queue
        ..served('2')
        ..leave('2');
      expect(takeAll(), ['3']);
    });

    test('a dead link among them holds nobody up', () {
      for (var i = 0; i < 5; i++) {
        put(i);
      }
      expect(takeAll(), ['0', '1', '2']);
      queue
        ..served('0')
        ..served('2')
        ..refusedInCompany('1');
      expect(takeAll(), isEmpty);
      queue
        ..leave('0')
        ..leave('2');
      expect(takeAll(), ['1']);
      // Refused alone too: it is dead, and the others go side by side again.
      queue.leave('1');
      expect(takeAll(), ['3', '4']);
    });

    test('goes on when the others are paused, or it is paused itself', () {
      for (var i = 0; i < 3; i++) {
        put(i);
      }
      expect(takeAll(), ['0', '1', '2']);
      queue
        ..refusedInCompany('2')
        ..leave('0')
        ..leave('1');
      expect(takeAll(), ['2']);

      for (var i = 0; i < 2; i++) {
        put(i);
      }
      queue.leave('2');
      expect(takeAll(), ['0', '1']);
      queue
        ..refusedInCompany('1')
        ..leave('1');
      put(3);
      expect(takeAll(), ['3']);
    });

    test('that is asked for alone and cut, it lets the others go', () {
      for (var i = 0; i < 3; i++) {
        put(i);
      }
      takeAll();
      queue
        ..refusedInCompany('1')
        ..leave('0')
        ..leave('2');
      expect(takeAll(), ['1']);
      put(1, when: _begin.add(const Duration(minutes: 1)));
      put(4);
      put(5);
      expect(takeAll(), ['4', '5']);
    });
  });

  group('a site that is busy', () {
    DateTime minute(num minutes) =>
        _begin.add(Duration(seconds: (minutes * 60).round()));

    bool busy(String id, num until, {num at = 0}) =>
        queue.siteIsBusy(id, until: minute(until), now: minute(at));

    test('is so for all its films, and then one asks, each time the next', () {
      queue.filmsAtOnce = 2;
      for (var i = 0; i < 4; i++) {
        put(i);
      }
      put(9, site: 'b');
      expect(takeAll(), ['0', '1']);
      expect(busy('0', 1), isTrue);
      expect(takeAll(), ['9']);
      queue.leave('9');
      // Told together, that is one time.
      expect(busy('1', 1), isFalse);
      expect(takeAll(), isEmpty);
      expect(queue.wakeAt(_begin), minute(1));
      final asked = <String>[];
      for (var time = 1; time < 7; time++) {
        final now = takeAll(minute(time));
        asked.addAll(now);
        expect(now, hasLength(1));
        expect(takeAll(minute(time + 0.5)), isEmpty);
        expect(busy(now.single, time + 1, at: time), isTrue);
      }
      expect(asked, ['2', '3', '0', '1', '2', '3']);
      // The first that is served ends it for all.
      expect(takeAll(minute(7)), ['0']);
      expect(queue.served('0'), isTrue);
      expect(takeAll(minute(7)), ['1']);
    });

    test('and the one that asks goes: the next one may', () {
      for (var i = 0; i < 3; i++) {
        put(i);
      }
      queue.filmsAtOnce = 1;
      expect(takeAll(), ['0']);
      busy('0', 1);
      expect(takeAll(minute(1)), ['1']);
      queue.leave('1');
      expect(takeAll(minute(1)), ['2']);
      // Or it hears nothing at all.
      put(2, when: minute(3));
      expect(takeAll(minute(1)), ['0']);
    });

    test('is asked at once for the film that a person starts', () {
      queue.filmsAtOnce = 1;
      for (var i = 0; i < 4; i++) {
        put(i);
      }
      expect(takeAll(), ['0']);
      busy('0', 15);
      expect(takeAll(minute(1)), isEmpty);
      queue.askNow('3');
      expect(takeAll(minute(1)), ['3']);
      // It still is. The others weren't asked for, so that is no news for them,
      // and they wait as long as before.
      expect(busy('3', 2, at: 1), isFalse);
      expect(takeAll(minute(14)), isEmpty);
      expect(takeAll(minute(15)), ['0']);
      expect(busy('0', 30, at: 15), isTrue);
    });

    test('and eight that a person starts cost the others nothing', () {
      queue.filmsAtOnce = 3;
      put(0);
      expect(takeAll(), ['0']);
      expect(busy('0', 1), isTrue);
      for (var i = 1; i < 9; i++) {
        put(i);
        queue.askNow('$i');
        expect(takeAll(_begin), ['$i']);
        expect(busy('$i', 1), isFalse);
      }
      expect(takeAll(minute(0.9)), isEmpty);
      expect(takeAll(minute(1)), hasLength(1));
    });

    test('and one that is taken back leaves the site alone again', () {
      put(0);
      put(1);
      expect(takeAll(), ['0', '1']);
      busy('0', 15);
      busy('1', 15);
      queue.askNow('1');
      expect(takeAll(minute(1)), ['1']);
      queue.leave('1');
      expect(takeAll(minute(1)), isEmpty);
      expect(takeAll(minute(15)), ['0']);
    });

    test('and one that is taken back before its turn, too', () {
      queue.filmsAtOnce = 1;
      for (var i = 0; i < 3; i++) {
        put(i);
      }
      put(9, site: 'b');
      expect(takeAll(), ['0']);
      busy('0', 15);
      expect(takeAll(minute(1)), ['9']);
      queue.askNow('2');
      expect(takeAll(minute(1)), isEmpty);
      queue
        ..leave('2')
        ..leave('9');
      expect(takeAll(minute(1)), isEmpty);
      expect(takeAll(minute(15)), ['1']);
    });

    test('beside two: it is asked again when the first of them has ended', () {
      queue.filmsAtOnce = 3;
      for (var i = 0; i < 4; i++) {
        put(i);
      }
      expect(takeAll(), ['0', '1', '2']);
      queue
        ..served('0')
        ..served('1')
        ..siteIsBusy('2', until: minute(15), now: minute(0), isBeside: true);
      expect(takeAll(minute(1)), isEmpty);
      queue.leave('0');
      expect(takeAll(minute(1)), ['3']);
    });

    test(
      'since it gives another one: it is asked again when that has ended',
      () {
        put(0);
        put(1);
        put(2);
        queue.filmsAtOnce = 2;
        expect(takeAll(), ['0', '1']);
        queue.served('0');
        expect(
          queue.siteIsBusy(
            '1',
            until: minute(15),
            now: minute(0),
            isBeside: true,
          ),
          isTrue,
        );
        expect(takeAll(minute(5)), isEmpty);
        queue.leave('0');
        expect(takeAll(minute(5)), ['2']);
        expect(queue.served('2'), isTrue);
        expect(takeAll(minute(5)), ['1']);
      },
    );

    test('and one that isn\'t has nothing to be asked', () {
      put(0);
      put(1);
      queue.askNow('1');
      expect(takeAll(), ['0', '1']);
    });

    test('hears of 24 films eight times in an hour, and then of none', () {
      final patience = {for (var i = 0; i < 24; i++) '$i': Patience()};
      for (var i = 0; i < 24; i++) {
        put(i);
      }
      var now = _begin;
      final asked = <DateTime>[];
      while (patience.isNotEmpty) {
        for (final id in takeAll(now)) {
          asked.add(now);
          final next = patience[id]!.after(
            const TryAgain(TryAgainReason.busy, status: 429),
            further: 0,
            ranges: null,
            network: NetworkLook.there,
            now: now,
          );
          final wait = next is WaitsFor
              ? next.after!
              : const Duration(minutes: 15);
          if (queue.siteIsBusy(id, until: now.add(wait), now: now)) {
            for (final other in queue.waitingBeside(id)) {
              if (!patience[other]!.siteWasBusy()) continue;
              patience.remove(other);
              queue.leave(other);
            }
          }
          if (next is GivesUp) {
            patience.remove(id);
            queue.leave(id);
          }
        }
        final wake = queue.wakeAt(now);
        if (wake == null) break;
        now = wake;
      }
      expect(patience, isEmpty);
      // Three at the beginning, and then one each time.
      expect(asked, hasLength(10));
      expect(asked.last.difference(_begin).inMinutes, 63);
    });
  });
}
