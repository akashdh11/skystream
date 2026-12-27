// Plan 5D (Task 5D-6; R13, R15): which download's link is looked for next.
import 'dart:async';

import 'package:clock/clock.dart' show clock;
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart'
    show DownloadPhase, DownloadProblem, StreamResult;
import 'package:sky_data/sky_data.dart' show DownloadRecord;
import 'package:skystream/common/downloads/download_link.dart' show DebridFetch;
import 'package:skystream/common/downloads/link_finder.dart';
import 'package:skystream/common/downloads/link_searches.dart';
import 'package:skystream/common/extensions/debrid_service.dart' show DebridWhy;

import 'support/download_bench.dart' show BenchFinder, filmOf;

const _none = NoLinkFound();
const _late = NotNow(NotNowReason.timeUp);
const _offline = NotNow(NotNowReason.noInternet);
const _fetches = DebridCant(DebridWhy.fetching);
const _found = LinkFound(
  StreamResult(url: 'https://cdn.site.test/a.mkv', source: '1080p'),
);

/// The searches over a finder that a test plays.
class _Desk {
  _Desk() {
    searches = LinkSearches(
      finder: finder,
      isNear: (title) => isNear && title != crowded,
      isInCompany: (_) => false,
      onLook: (id, need) async {
        told.add('look $id');
        return isWanted(id) ? _record(id) : null;
      },
      onAnswer: (id, need, answer) async {
        told.add('${answer is LinkFound ? 'found' : 'none'} $id');
        answers.add(answer);
        wasNeeded.add(searches.contains(id));
        if (drops) searches.drop(id);
      },
      onLater: (id, need, why) async => told.add('${why.name} $id'),
      pauses: const [Duration(seconds: 30), Duration(minutes: 5)],
    );
  }

  late final LinkSearches searches;
  final BenchFinder finder = BenchFinder();
  bool isNear = true;

  /// The title whose downloads have no place near.
  String? crowded;
  bool drops = true;
  bool Function(String id) isWanted = (_) => true;
  final told = <String>[];
  final answers = <LinkSearch>[];

  /// Whether the need was still there at each answer.
  final wasNeeded = <bool>[];

  /// Each is of a [title] of its own, unless one is given.
  void add(
    String id, {
    String? title,
    int since = 0,
    bool isFirst = false,
    bool isAsked = false,
    bool isDebrid = false,
    DebridFetch? wait,
  }) => searches
    ..add(
      id,
      LinkNeed(
        title: title ?? id,
        since: since,
        isFirst: isFirst,
        isAsked: isAsked,
        isDebrid: isDebrid,
        wait: wait,
      ),
    )
    ..look();

  /// Those that were looked for, in that order.
  List<String> get looked => [
    for (final line in told)
      if (line.startsWith('look ')) line.substring(5),
  ];

  static DownloadRecord _record(String id) => DownloadRecord.of(
    taskId: id,
    item: filmOf(1),
    createdAtMs: 1,
    phase: DownloadPhase.queued,
  );
}

void main() {
  test('one after the other: a dead one or one that a person asks for first, '
      'then those that never had a link, each the oldest first', () async {
    final desk = _Desk();
    final gate = Completer<LinkSearch>();
    desk.finder.onFind = (_, _) => gate.future;
    desk
      ..add('running', since: 9)
      ..add('first-2', since: 2, isFirst: true)
      ..add('first-1', since: 1, isFirst: true)
      ..add('dead-4', since: 4)
      ..add('asked-3', since: 3, isFirst: true, isAsked: true);
    await pumpEventQueue();
    expect(desk.told, ['look running']);
    gate.complete(_none);
    await pumpEventQueue();
    expect(desk.told.where((line) => line.startsWith('look')), [
      'look running',
      'look asked-3',
      'look dead-4',
      'look first-1',
      'look first-2',
    ]);
  });

  test('of several that are added together the oldest comes first, whichever '
      'is added first', () async {
    final desk = _Desk();
    await desk.searches.adding(() async {
      for (final since in [3, 1, 2]) {
        desk.add('$since', since: since, isFirst: true);
        await pumpEventQueue();
      }
      expect(desk.told, isEmpty);
    });
    await pumpEventQueue();
    expect(desk.told.where((line) => line.startsWith('look')), [
      ...['look 1', 'look 2', 'look 3'],
    ]);
  });

  test("a first link is looked for only when its download's turn is "
      'near', () async {
    final desk = _Desk()..isNear = false;
    desk.add('first', isFirst: true);
    await pumpEventQueue();
    expect(desk.told, isEmpty);
    desk.add('dead');
    await pumpEventQueue();
    expect(desk.told, ['look dead', 'none dead']);
    desk.isNear = true;
    desk.searches.look();
    await pumpEventQueue();
    expect(desk.told.last, 'none first');
  });

  test("a title whose site is busy waits alone: another's are looked "
      'for', () async {
    final desk = _Desk()..crowded = 'A';
    desk
      ..add('a1', title: 'A', since: 1, isFirst: true)
      ..add('b1', title: 'B', since: 2, isFirst: true);
    await pumpEventQueue();
    expect(desk.looked, ['b1']);
    desk.crowded = null;
    desk.searches.look();
    await pumpEventQueue();
    expect(desk.looked, ['b1', 'a1']);
  });

  test('it is needed until whoever is told has it', () async {
    final desk = _Desk();
    desk.finder.onFind = (_, _) => _found;
    desk.add('a');
    await pumpEventQueue();
    expect(desk.told, ['look a', 'found a']);
    expect(desk.wasNeeded, [true]);
    expect(desk.searches.contains('a'), isFalse);
  });

  test('an answer that nobody could take is not looked for on and '
      'on', () async {
    final desk = _Desk()..drops = false;
    desk.add('a');
    await pumpEventQueue();
    expect(desk.told, ['look a', 'none a']);
  });

  test('one that needs none any more is passed over, and dropped ends its '
      'search', () async {
    final desk = _Desk()..isWanted = (id) => id != 'gone';
    final never = Completer<LinkSearch>();
    desk.finder.onFind = (_, _) => never.future;
    desk
      ..add('gone', since: 1)
      ..add('a', since: 2)
      ..add('b', since: 3);
    await pumpEventQueue();
    expect(desk.told, ['look gone', 'look a']);
    desk.searches.drop('a');
    expect(desk.finder.scopes.single.isCancelled, isTrue);
    await pumpEventQueue();
    expect(desk.told, ['look gone', 'look a', 'look b'], reason: 'at once');
    never.complete(_found);
    await pumpEventQueue();
    expect(desk.told.last, 'found b');
    expect(desk.told, isNot(contains('found a')));
  });

  test('asked for anew, the answer of the search before counts for '
      'nothing', () async {
    final desk = _Desk();
    final gates = [Completer<LinkSearch>(), Completer<LinkSearch>()];
    desk.finder.onFind = (_, _) => gates[desk.finder.asked.length - 1].future;
    desk.add('a');
    await pumpEventQueue();
    desk.add('a', isAsked: true);
    gates[0].complete(_none);
    await pumpEventQueue();
    expect(desk.told, ['look a', 'look a']);
    expect(desk.finder.asked.last.isAsked, isTrue);
    gates[1].complete(_found);
    await pumpEventQueue();
    expect(desk.told.last, 'found a');
  });

  test('a finder that throws has found none', () async {
    final desk = _Desk();
    desk.finder.onFind = (_, _) => throw StateError('made up');
    desk.add('a');
    await pumpEventQueue();
    expect(desk.told, ['look a', 'none a']);
  });

  group('no answer', () {
    test('comes again after pauses that grow, and a person never waits for '
        'one', () {
      fakeAsync((async) {
        final desk = _Desk();
        desk.finder.onFind = (_, _) => _offline;
        int looked() => desk.finder.asked.length;
        desk.add('a');
        async.flushMicrotasks();
        expect(desk.told, ['look a', 'noInternet a']);
        async.elapse(const Duration(seconds: 29));
        expect(looked(), 1);
        async.elapse(const Duration(seconds: 1));
        expect(looked(), 2);
        for (var times = 3; times <= 6; times++) {
          async.elapse(const Duration(minutes: 4, seconds: 59));
          expect(looked(), times - 1);
          async.elapse(const Duration(seconds: 1));
          expect(looked(), times);
        }
        desk.finder.onFind = (_, _) => _found;
        desk.add('b', isAsked: true);
        async.flushMicrotasks();
        expect(desk.told, containsAll(['found a', 'found b']));
        expect(async.pendingTimers, isEmpty);
      });
    });

    test('for one, whose extension never loads: the others have their '
        'turn', () {
      fakeAsync((async) {
        final desk = _Desk();
        desk.finder.onFind = (_, _) => desk.told.last == 'look 1'
            ? const NotNow(NotNowReason.noExtensions)
            : _found;
        desk
          ..add('1', since: 1)
          ..add('2', since: 2, isAsked: true)
          ..add('3', since: 3);
        async.elapse(const Duration(minutes: 1));
        expect(desk.told.where((line) => line.startsWith('found')), [
          'found 2',
          'found 3',
        ]);
        expect(desk.searches.contains('1'), isTrue);
      });
    });

    test('in time, after each of the pauses: it has no link, and the next of '
        'its title gets one pause', () {
      fakeAsync((async) {
        final desk = _Desk();
        desk.finder.onFind = (_, _) => _late;
        desk.add('a1', title: 'A', since: 1);
        async.elapse(const Duration(seconds: 1));
        desk.add('a2', title: 'A', since: 2);
        async.elapse(const Duration(minutes: 5, seconds: 28));
        expect(desk.told, ['look a1', 'timeUp a1', 'look a1', 'timeUp a1']);
        async.elapse(const Duration(seconds: 1));
        const second = ['look a2', 'timeUp a2'];
        expect(desk.told.skip(4), ['look a1', 'none a1', ...second]);
        async.elapse(const Duration(minutes: 5));
        expect(desk.told.skip(8), ['look a2', 'none a2']);
        expect(async.pendingTimers, isEmpty);
      });
    });

    for (final (name, answer) in [
      ('nobody answers', _late),
      ('nobody can be asked', const NotNow(NotNowReason.noExtensions)),
    ]) {
      test('when $name, a person who has an old link waits for one pause, and '
          'the others of the title lose none of theirs', () {
        fakeAsync((async) {
          final desk = _Desk();
          desk.finder.onFind = (_, _) => answer;
          desk.add('a1', title: 'A', since: 1);
          async.elapse(const Duration(seconds: 1));
          for (var press = 0; press < 3; press++) {
            desk.told.clear();
            desk.add('a2', title: 'A', since: 2, isAsked: true);
            async.flushMicrotasks();
            expect(desk.told, ['look a2', '${answer.why.name} a2']);
            desk.told.clear();
            async.elapse(const Duration(seconds: 30));
            expect(desk.told.where((it) => it.endsWith(' a2')), [
              'look a2',
              'none a2',
            ]);
          }
          // The first one had 30 seconds, and has five minutes now.
          expect(desk.looked.where((it) => it == 'a1').length, lessThan(2));
          expect(desk.searches.contains('a1'), isTrue);
          desk.told.clear();
          async.elapse(const Duration(minutes: 5));
          expect(desk.looked, contains('a1'));
          desk.searches.close();
          expect(async.pendingTimers, isEmpty);
        });
      });
    }

    test('for one title: no other waits for it, and once it has one its own '
        'are in their order again', () {
      fakeAsync((async) {
        final desk = _Desk();
        var isDown = true;
        desk.finder.onFind = (_, _) =>
            isDown && desk.looked.last.startsWith('a') ? _late : _found;
        desk
          ..add('a1', title: 'A', since: 1, isFirst: true)
          ..add('a2', title: 'A', since: 2, isFirst: true)
          ..add('b1', title: 'B', since: 3, isFirst: true)
          ..add('b2', title: 'B', since: 4, isFirst: true);
        async.elapse(const Duration(seconds: 1));
        expect(desk.looked, ['a1', 'b1', 'b2'], reason: 'at once');
        isDown = false;
        async.elapse(const Duration(seconds: 30));
        expect(desk.looked.skip(3), ['a1', 'a2']);
      });
    });

    test('a person who asks meanwhile waits for no pause, not even for one '
        'that begins then', () {
      fakeAsync((async) {
        final desk = _Desk();
        final gate = Completer<LinkSearch>();
        desk.finder.onFind = (_, _) => gate.future;
        desk
          ..add('a1', title: 'A', since: 1)
          ..add('a2', title: 'A', since: 2, isAsked: true);
        async.flushMicrotasks();
        desk.finder.onFind = (_, _) => _found;
        gate.complete(_late);
        async.flushMicrotasks();
        expect(desk.told, [
          ...['look a1', 'timeUp a1', 'look a2', 'found a2'],
          // The site is there again, so nothing keeps the first one waiting.
          ...['look a1', 'found a1'],
        ]);
      });
    });
  });

  group('a site that is down has none of anything:', () {
    /// A season of twenty is needed at a site that has nothing.
    _Desk season() {
      final desk = _Desk();
      for (var n = 1; n <= 20; n++) {
        desk.searches.add('a$n', LinkNeed(title: 'A', since: n, isFirst: true));
      }
      return desk..searches.look();
    }

    test('after three in a row it rests, and the season is not lost', () {
      fakeAsync((async) {
        final desk = season();
        async.elapse(const Duration(seconds: 29));
        expect(desk.looked, ['a1', 'a2', 'a3']);
        async.elapse(const Duration(seconds: 1));
        expect(desk.looked.skip(3), ['a4']);
        desk.finder.onFind = (_, _) => _found;
        desk.add('b', title: 'B');
        async.flushMicrotasks();
        expect(desk.looked.last, 'b', reason: 'another title');
        async.elapse(const Duration(minutes: 5));
        expect(desk.looked, hasLength(4 + 1 + 16));
        expect(async.pendingTimers, isEmpty);
      });
    });

    test('after the last pause it is taken at its word', () {
      fakeAsync((async) {
        final desk = season();
        async.elapse(const Duration(minutes: 5, seconds: 29));
        expect(desk.looked, hasLength(4));
        async.elapse(const Duration(seconds: 1));
        expect(desk.looked, hasLength(20));
        expect(async.pendingTimers, isEmpty);
      });
    });

    test('a few without a link among others are no reason to rest', () {
      fakeAsync((async) {
        final desk = _Desk();
        desk.finder.onFind = (_, _) =>
            desk.looked.length % 3 == 0 ? _found : _none;
        for (var n = 1; n <= 12; n++) {
          desk.add('a$n', title: 'A', since: n);
        }
        async.flushMicrotasks();
        expect(desk.looked, hasLength(12));
        expect(async.pendingTimers, isEmpty);
      });
    });
  });

  group('while the app is out of sight', () {
    test('nobody is asked', () async {
      final desk = _Desk();
      desk.searches.pause();
      desk.add('a');
      await pumpEventQueue();
      expect(desk.told, isEmpty);
      desk.searches.resume();
      await pumpEventQueue();
      expect(desk.told, ['look a', 'none a']);
    });

    for (final (name, answer) in [('none', _none), ('too late', _late)]) {
      test('an answer, $name, says nothing, however often: it is asked again '
          'when the app is back', () async {
        final desk = _Desk();
        for (var times = 1; times <= 5; times++) {
          final gate = Completer<LinkSearch>();
          desk.finder.onFind = (_, _) => gate.future;
          times == 1 ? desk.add('a') : desk.searches.resume();
          await pumpEventQueue();
          desk.searches.pause();
          gate.complete(answer);
          await pumpEventQueue();
          expect(desk.finder.asked, hasLength(times));
          expect(desk.told.last, 'timeUp a');
        }
        desk.finder.onFind = (_, _) => _found;
        desk.searches.resume();
        await pumpEventQueue();
        expect(desk.told.last, 'found a');
      });
    }

    test('a link that was found all the same is taken', () async {
      final desk = _Desk();
      final gate = Completer<LinkSearch>();
      desk.finder.onFind = (_, _) => gate.future;
      desk.add('a');
      await pumpEventQueue();
      desk.searches.pause();
      gate.complete(_found);
      await pumpEventQueue();
      expect(desk.told, ['look a', 'found a']);
    });
  });

  group('what debrid fetches', () {
    test('is looked at at growing distances, for a day', () {
      Duration? of(Duration since) => LinkSearches.untilNextLook(since);
      const minute = Duration(minutes: 1);
      for (final (since, next) in [
        (-5, 2), (0, 2), (1, 1), (2, 5), (7, 15), (22, 30), (52, 60), //
        (112, 120), (113, 119), (232, 120), (1432, 8), (1439, 1),
      ]) {
        expect(of(minute * since), minute * next, reason: '$since');
      }
      expect(of(const Duration(days: 1)), isNull);

      fakeAsync((async) {
        final desk = _Desk();
        final at = <int>[];
        desk.finder.onFind = (_, _) {
          at.add(async.elapsed.inMinutes);
          return _fetches;
        };
        desk.add('a', isFirst: true, isDebrid: true);
        async.elapse(const Duration(days: 2));
        expect(at.take(7), [0, 2, 7, 22, 52, 112, 232]);
        expect(at.last, 24 * 60);
        expect(at, hasLength(18));
        expect(desk.told.last, 'none a');
        expect(async.pendingTimers, isEmpty);
      });
    });

    test('is not given up while debrid is too busy to say more, before its day '
        'is over', () {
      for (final isAsked in [false, true]) {
        fakeAsync((async) {
          final desk = _Desk();
          final at = <int>[];
          desk.finder.onFind = (_, _) {
            at.add(async.elapsed.inMinutes);
            return at.length == 1
                ? _fetches
                : const NotNow(NotNowReason.debridFetches);
          };
          // One whose dead link is still there, and one that never had any.
          desk.add('a', isFirst: !isAsked, isAsked: isAsked, isDebrid: true);
          async.elapse(const Duration(days: 2));
          expect(at.take(7), [0, 2, 7, 22, 52, 112, 232], reason: '$isAsked');
          expect(at, hasLength(18));
          expect(desk.told.last, 'none a');
          expect((desk.answers.single as DebridCant).why, DebridWhy.fetching);
          expect(async.pendingTimers, isEmpty);
        });
      }
    });

    test(
      'fetches a lower one in its place: that one is waited for, and the day '
      'goes on',
      () {
        fakeAsync((async) {
          final desk = _Desk();
          StreamResult torrent(String name) =>
              StreamResult(url: 'magnet:?xt=urn:btih:$name', source: name);
          desk.finder.onFind = (_, _) => DebridCant(
            DebridWhy.fetching,
            torrent: torrent(desk.looked.length == 1 ? 'high' : 'low'),
          );
          desk.add('a', isFirst: true, isDebrid: true);
          async.elapse(Duration.zero);
          final since = desk.searches['a']!.wait!.sinceMs;
          expect(desk.searches['a']!.wait!.torrent!.source, 'high');
          async.elapse(const Duration(minutes: 2));
          expect(desk.searches['a']!.wait!.torrent!.source, 'low');
          expect(desk.searches['a']!.wait!.sinceMs, since);
          async.elapse(const Duration(days: 1));
          expect(desk.told.last, 'none a');
          expect(async.pendingTimers, isEmpty);
        });
      },
    );

    test('nobody says anything of another than the one for which there is no '
        'room: that one is the answer at the end', () {
      for (final why in [NotNowReason.timeUp, NotNowReason.debridFetches]) {
        fakeAsync((async) {
          final desk = _Desk();
          desk.finder.onFind = (_, _) => NotNow(why, tooLarge: _found);
          desk.add(
            'a',
            isFirst: true,
            isDebrid: true,
            // Only of one that it was sent before debrid can say so.
            wait: why == NotNowReason.debridFetches
                ? DebridFetch(sinceMs: clock.now().millisecondsSinceEpoch)
                : null,
          );
          async.elapse(const Duration(days: 2));
          expect(desk.looked.length, greaterThan(1), reason: why.name);
          expect(desk.answers.single, same(_found), reason: why.name);
          expect(async.pendingTimers, isEmpty);
        });
      }
    });

    test('begins its day anew when the clock was ahead and is right '
        'again', () {
      fakeAsync((async) {
        final desk = _Desk();
        final at = <int>[];
        desk.finder.onFind = (_, _) {
          at.add(async.elapsed.inMinutes);
          return _fetches;
        };
        final ahead = clock.now().add(const Duration(days: 400));
        desk.add(
          'a',
          isFirst: true,
          isDebrid: true,
          wait: DebridFetch(sinceMs: ahead.millisecondsSinceEpoch),
        );
        async.elapse(const Duration(hours: 1));
        expect(at, [0, 2, 7, 22, 52]);
        desk.searches.drop('a');
      });
    });

    test('holds up nobody, and a title is no poorer for it', () {
      fakeAsync((async) {
        final desk = _Desk();
        desk.finder.onFind = (_, _) => switch (desk.looked.last) {
          'a1' => _fetches,
          _ => _found,
        };
        desk
          ..add('a1', title: 'A', since: 1, isFirst: true, isDebrid: true)
          ..add('a2', title: 'A', since: 2, isFirst: true, isDebrid: true)
          ..add('b', since: 3, isFirst: true);
        async.elapse(Duration.zero);
        expect(desk.told, [
          'look a1', 'debridFetches a1', //
          'look a2', 'found a2', 'look b', 'found b',
        ]);
        desk.finder.onFind = (_, _) => _found;
        async.elapse(const Duration(minutes: 2));
        expect(desk.told.last, 'found a1');
        expect(async.pendingTimers, isEmpty);
      });
    });

    test('by itself no more than three at a time; a person is not kept '
        'waiting', () {
      fakeAsync((async) {
        final desk = _Desk();
        desk.finder.onFind = (_, _) => _fetches;
        for (var n = 1; n <= 5; n++) {
          desk.add('e$n', title: 'A', since: n, isFirst: true, isDebrid: true);
        }
        async.elapse(const Duration(minutes: 1));
        expect(desk.looked, ['e1', 'e2', 'e3']);
        // Whoever needs none of debrid isn't concerned.
        desk
          ..add('other', since: 9, isFirst: true)
          ..add('dead', since: 9, isDebrid: true)
          ..add('asked', isFirst: true, isAsked: true, isDebrid: true);
        async.elapse(Duration.zero);
        expect(desk.looked.skip(3).toSet(), {'other', 'dead', 'asked'});
        for (final id in ['asked', 'dead', 'other', 'e1', 'e2']) {
          desk.searches.drop(id);
        }
        desk.searches.look();
        async.elapse(Duration.zero);
        expect(desk.looked.skip(6), ['e4', 'e5']);
      });
    });

    test('after a new start of the app is looked at once, and its day goes '
        'on', () {
      fakeAsync((async) {
        final desk = _Desk();
        desk.finder.onFind = (_, _) => _fetches;
        final began = clock.now().subtract(const Duration(hours: 23));
        desk.add(
          'a',
          isFirst: true,
          isDebrid: true,
          wait: DebridFetch(sinceMs: began.millisecondsSinceEpoch),
        );
        async.elapse(Duration.zero);
        expect(desk.told, ['look a', 'debridFetches a']);
        expect(desk.searches['a']!.wait!.sinceMs, began.millisecondsSinceEpoch);
        async.elapse(const Duration(hours: 1));
        expect(desk.told.last, 'none a');
      });
    });

    test('is not looked at any sooner because the app comes back', () {
      fakeAsync((async) {
        final desk = _Desk();
        desk.finder.onFind = (_, _) => _fetches;
        desk.add('a', isFirst: true, isDebrid: true);
        async.elapse(const Duration(minutes: 1));
        for (var times = 0; times < 5; times++) {
          desk.searches
            ..pause()
            ..resume();
          async.elapse(Duration.zero);
        }
        expect(desk.looked, ['a']);
        async.elapse(const Duration(minutes: 1));
        expect(desk.looked, ['a', 'a']);
      });
    });

    test('may be sent there once more after a Retry, until debrid has been '
        'asked', () {
      fakeAsync((async) {
        final desk = _Desk();
        final sentAnew = <bool>[];
        desk.finder.onFind = (wanted, _) {
          sentAnew.add(wanted.isSentAnew);
          // The first look reaches nobody.
          return sentAnew.length == 1 ? _offline : _fetches;
        };
        final wait = DebridFetch(sinceMs: clock.now().millisecondsSinceEpoch);
        desk.add('a', isFirst: true, isDebrid: true, isAsked: true, wait: wait);
        async.elapse(const Duration(minutes: 8));
        expect(sentAnew.take(2), [true, true]);
        expect(sentAnew.skip(2), isNotEmpty);
        expect(sentAnew.skip(2), everyElement(isFalse));
        desk.searches.drop('a');

        // Nobody has pressed anything.
        sentAnew.clear();
        desk.add('b', isFirst: true, isDebrid: true, wait: wait);
        async.elapse(const Duration(minutes: 8));
        expect(sentAnew.length, greaterThan(1));
        expect(sentAnew, everyElement(isFalse));
      });
    });

    test('what stands in the way of the account is an answer', () async {
      final desk = _Desk();
      desk.finder.onFind = (_, _) => const DebridCant(DebridWhy.account);
      desk.add('a', isFirst: true, isDebrid: true);
      await pumpEventQueue();
      expect(desk.told, ['look a', 'none a']);
    });
  });

  test('closed, it asks nobody and tells nobody', () {
    fakeAsync((async) {
      final desk = _Desk();
      final gate = Completer<LinkSearch>();
      desk.finder.onFind = (_, _) => gate.future;
      desk.add('a');
      async.flushMicrotasks();
      desk.searches.close();
      expect(desk.finder.scopes.single.isCancelled, isTrue);
      gate.complete(_found);
      desk.add('b');
      async.elapse(const Duration(hours: 1));
      expect(desk.told, ['look a']);
      expect(async.pendingTimers, isEmpty);
    });
  });

  test('why it fails without one', () {
    DownloadProblem of({required bool isFirst}) =>
        LinkNeed(title: 'A', since: 0, isFirst: isFirst).problem;
    expect(of(isFirst: true), DownloadProblem.noLink);
    expect(of(isFirst: false), DownloadProblem.linkExpired);
  });
}
