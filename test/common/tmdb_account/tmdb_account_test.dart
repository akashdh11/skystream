// The service over somebody's account at TMDB (batch 2, part B): what it reads and
// changes, who hears of a change, and the watched films that wait for a network.
import 'dart:async' show unawaited;
import 'dart:convert' show jsonDecode;

import 'package:fake_async/fake_async.dart' show fakeAsync;
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show TmdbKind;
import 'package:sky_data/sky_data.dart'
    show TmdbTitleState, TrackerOffline, TrackerRefused, TrackerSyncStore;
import 'package:skystream/common/tmdb_account/tmdb_account.dart';
import 'package:skystream/common/tracking/tracker.dart' show TrackerAccount;

import '../../support/tmdb_account_stand_in.dart';

void main() {
  late StandInTmdb tmdb;
  late TmdbAccount account;
  late List<TmdbAccountChange> changes;

  setUp(() async {
    final printing = debugPrint;
    debugPrint = (String? message, {int? wrapWidth}) {};
    addTearDown(() => debugPrint = printing);
    tmdb = StandInTmdb(listed: [film(1), show(2), film(3)]);
    tmdb.session.owner = '548';
    account = tmdb.account;
    changes = [];
    account.changes.listen(changes.add);
    await tmdb.store.warm();
  });

  /// What is kept of the films that wait.
  Object? waiting() => switch (tmdb.store.peek(
    TrackerSyncStore.outboxService,
    'tmdb-watched-films',
  )) {
    null => null,
    final text => jsonDecode(text),
  };

  test('reads the films and the series, or one of them', () async {
    final lists = await account.watchlist();
    expect([for (final item in lists[TmdbKind.movie]!.items) item.id], [1, 3]);
    expect(lists[TmdbKind.tv]!.items.single.title, 'Show 2');
    final films = await account.watchlist(page: 2, wanted: {TmdbKind.movie});
    expect(films.keys, [TmdbKind.movie]);
    expect(tmdb.asked, [
      'GET /account/548/watchlist/movies?page=1',
      'GET /account/548/watchlist/tv?page=1',
      'GET /account/548/watchlist/movies?page=2',
    ]);
  });

  test('asks whose it is where nobody knows yet', () async {
    tmdb.session.owner = null;
    await account.setListed(film(9), isListed: true);
    expect(tmdb.asked, ['GET /account', 'POST /account/548/watchlist']);
    await account.learnOwner();
    expect(tmdb.session.owner, '548');
  });

  test('a change is told once TMDB has taken it, and one it refuses is '
      'not', () async {
    await account.setListed(show(9), isListed: true);
    await account.removeRating(film(1));
    await pumpEventQueue();
    expect(tmdb.listed.first, show(9));
    expect(
      [for (final change in changes) (change.title, change.isListed)],
      [(show(9), true), (film(1), null)],
    );
    tmdb.status = 0;
    await expectLater(
      account.setListed(film(1), isListed: false),
      throwsA(isA<TrackerOffline>()),
    );
    expect(changes, hasLength(2));
    // And the next one goes out all the same.
    tmdb.status = null;
    await account.setListed(film(1), isListed: false);
    await pumpEventQueue();
    expect(
      changes.last.on(const TmdbTitleState(isListed: true, rating: 7)),
      const TmdbTitleState(isListed: false, rating: 7),
    );
  });

  test('changes go out in the order they were asked for', () async {
    tmdb.hold();
    final done = [
      account.setListed(film(1), isListed: false),
      account.setListed(film(1), isListed: true),
      account.setListed(film(1), isListed: false),
    ];
    await pumpEventQueue();
    expect(tmdb.asked, hasLength(1));
    tmdb.letGo();
    await done.wait;
    expect(tmdb.listed, isNot(contains(film(1))));
  });

  test('it is for one sign-in: once somebody else is in, nothing goes out '
      'through it', () async {
    tmdb.status = 0;
    await account.filmWatched('1');
    tmdb.status = null;
    final before = tmdb.asked.length;
    tmdb.session
      ..begin(2)
      ..owner = '777';
    await account.filmWatched('3');
    await expectLater(
      account.setListed(show(9), isListed: true),
      throwsA(isA<TrackerRefused>()),
    );
    await expectLater(account.watchlist(), throwsA(isA<TrackerRefused>()));
    await expectLater(account.stateOf(film(1)), throwsA(isA<TrackerRefused>()));
    expect(tmdb.asked, hasLength(before));
    expect(waiting(), {
      'owner': '548',
      'films': ['1'],
    });
  });

  group('A rating', () {
    /// Rates film 1 with eight stars and lets an hour go by. What the app hears must be
    /// [told]: how many seconds after, the stars, and whether the film is on the list. And
    /// it must have looked that many times, [looks], whether it is.
    void rates({
      required Duration? leavesAfter,
      required List<(int, double?, bool?)> told,
      required int looks,
      void Function(StandInTmdb tmdb)? then,
    }) => fakeAsync((async) {
      final tmdb = StandInTmdb(listed: [film(1), show(2)])
        ..takesRatedOff = leavesAfter;
      final heard = <(int, double?, bool?)>[];
      tmdb.account.changes.listen(
        (it) => heard.add((async.elapsed.inSeconds, it.rating, it.isListed)),
      );
      unawaited(tmdb.account.rate(film(1), 8));
      async.elapse(Duration.zero);
      then?.call(tmdb);
      async.elapse(const Duration(hours: 1));
      expect(tmdb.ratings, {film(1): 8});
      expect(heard, told);
      expect(
        tmdb.asked.where((it) => it.endsWith('account_states')),
        hasLength(looks),
      );
      expect(async.pendingTimers, isEmpty);
    });

    test('is told at once, and that the title has left the list once TMDB has '
        'taken it off, which is a moment later', () {
      rates(
        leavesAfter: const Duration(milliseconds: 800),
        told: [(0, 8, null), (2, null, false)],
        looks: 1,
      );
      rates(
        leavesAfter: const Duration(seconds: 5),
        told: [(0, 8, null), (10, null, false)],
        looks: 2,
      );
    });

    test(
      'leaves the title there for whoever has it so at TMDB, and nobody goes '
      'on looking',
      () {
        rates(leavesAfter: null, told: [(0, 8, null)], looks: 2);
      },
    );

    test('stands also when nobody can say what became of the list', () {
      rates(
        leavesAfter: Duration.zero,
        then: (tmdb) =>
            tmdb.refuses = (request) => request.contains('account_states'),
        told: [(0, 8, null)],
        looks: 2,
      );
      const before = TmdbTitleState(isListed: true, rating: 3);
      expect(
        TmdbAccountChange.rated(film(1), rating: 8).on(before),
        const TmdbTitleState(isListed: true, rating: 8),
      );
    });

    test(
      'is looked after no more once somebody says themselves whether the title '
      'is on the list',
      () {
        rates(
          leavesAfter: Duration.zero,
          then: (tmdb) =>
              unawaited(tmdb.account.setListed(film(1), isListed: true)),
          told: [(0, 8, null), (0, null, true)],
          looks: 0,
        );
      },
    );

    test('is looked after no more once nobody hears of it', () {
      rates(
        leavesAfter: Duration.zero,
        then: (tmdb) => tmdb.account.close(),
        told: [(0, 8, null)],
        looks: 0,
      );
    });
  });

  group('A film watched to its end', () {
    test('leaves the list, by its number or by its IMDb id', () async {
      tmdb.found['tt0900001'] = film(3);
      await account.filmWatched('1');
      await account.filmWatched('tt0900001');
      expect(tmdb.listed, [show(2)]);
      expect(changes.map((change) => change.title), [film(1), film(3)]);
      expect(waiting(), isNull);
    });

    test('is nothing where the id is no film, or is unknown', () async {
      tmdb.found['tt0900002'] = show(2);
      await account.filmWatched('tt0900002');
      await account.filmWatched('tt0900003');
      expect(tmdb.changed, isEmpty);
      expect(waiting(), isNull);
    });

    test(
      'waits for a network, and goes before the list is read next',
      () async {
        tmdb.status = 0;
        await account.filmWatched('1');
        await account.filmWatched('3');
        expect(waiting(), {
          'owner': '548',
          'films': ['1', '3'],
        });
        tmdb.status = null;
        final lists = await account.watchlist();
        expect(lists[TmdbKind.movie]!.items, isEmpty);
        expect(waiting(), isNull);
      },
    );

    test('holds up nobody who looks at the list for long, and says it when it '
        'has gone', () async {
      tmdb.status = 0;
      await account.filmWatched('1');
      tmdb
        ..status = null
        ..hold(only: (request) => request.startsWith('POST '));
      final lists = await account.watchlist();
      expect(lists[TmdbKind.movie]!.items, hasLength(2));
      expect(changes, isEmpty);
      tmdb.letGo();
      await pumpEventQueue();
      expect(changes.single.title, film(1));
      expect(waiting(), isNull);
    });

    test('goes before the film is put on the list anew', () async {
      tmdb.status = 0;
      await account.filmWatched('1');
      tmdb.status = null;
      await account.setListed(film(1), isListed: true);
      await account.watchlist();
      expect(tmdb.listed.first, film(1));
    });

    test("never takes anything off somebody else's list", () async {
      tmdb.status = 0;
      await account.filmWatched('1');
      tmdb
        ..status = null
        ..session.owner = '777';
      await account.setListed(show(9), isListed: true);
      expect(tmdb.listed, contains(film(1)));
      tmdb.session.owner = '548';
      await account.forgetWaiting();
      expect(waiting(), isNull);
    });

    test('is kept for the newest fifty', () async {
      tmdb.status = 0;
      for (var film = 1; film <= 53; film++) {
        await account.filmWatched('$film');
      }
      final films = (waiting()! as Map)['films'] as List;
      expect((films.length, films.first, films.last), (50, '4', '53'));
    });

    test('is nothing while nobody is signed in', () async {
      tmdb.session.account = TrackerAccount.notConnected;
      await account.filmWatched('1');
      expect(tmdb.asked, isEmpty);
      expect(waiting(), isNull);
      await expectLater(
        account.stateOf(film(1)),
        throwsA(isA<TrackerRefused>()),
      );
    });
  });
}
