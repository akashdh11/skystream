/// The queue of the reports that must not get lost (plan 6E, Rulings 6E-R15 to
/// 6E-R17), with the app's own clients on a network that a test takes away.
///
/// Each case says what the four services were told, and what waits for whom.
/// What a MyAnimeList or AniList entry shows afterwards is in
/// `anime_lists_test.dart`.
library;

import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart'
    show Episode, MultimediaItem, kTmdbItemSource;
import 'package:skystream/common/tracking/tracker.dart';
import 'package:skystream/core/logger/app_logger.dart' show talker;
import 'package:skystream/features/accounts/application/tracker_reports.dart';
import 'package:skystream/features/accounts/application/tracker_teller.dart'
    show kTrackerBreath;

import 'support/anime_lists_stand_in.dart' hide HeldCall;
import 'support/reports_rig.dart';

/// The entries of the show 'tt9' on both lists.
const AnimeIds _entries = (aniList: 2, mal: 1);

/// A row of v2's queue, which knows neither `lookedUpFit` nor `owed`.
Map<String, Object?> _oldRow(
  int number, {
  required DateTime at,
  String op = 'markWatched',
  int attempts = 1,
  List<String> delivered = const [],
  Map<String, Object?> more = const {},
}) => {
  'key': '$op|show|1x$number|s1e$number|',
  'op': op,
  'progress': 1.0,
  'at': at.millisecondsSinceEpoch,
  'attempts': attempts,
  'next': at.add(const Duration(days: 2)).millisecondsSinceEpoch,
  'delivered': delivered,
  'item': {
    'title': 'A show nobody may read of',
    'url': 'show',
    'type': 'anime',
    'tmdbId': null,
    'imdbId': 'tt9',
    'syncData': null,
  },
  'episode': {
    'name': 'E$number',
    'url': 's1e$number',
    'season': 1,
    'number': number,
  },
  ...more,
};

void main() {
  group('a report outlives', () {
    reportsTest('a network that is gone: it goes out when it is back', (rig) {
      rig.signIn([Tracker.trakt]);
      rig.services.down.add(Asked.trakt);
      rig.watched(showOf(), episodeAt(1, 4));
      expect(rig.waiting, ['watched tt9 s1e4: trakt']);
      expect(rig.disk, isNotNull);

      rig.services.down.clear();
      rig.online();
      expect(rig.services.told, ['trakt stop 100 tt9 s1e4']);
      expect(rig.waiting, isEmpty);
      expect(rig.disk, isNull);
    });

    reportsTest('a stop keeps its place', (rig) {
      rig.signIn([Tracker.trakt]);
      rig.services.down.add(Asked.trakt);
      rig.stopped(filmOf(), null, 0.42);
      rig.services.down.clear();
      rig
        ..launch()
        ..done(rig.reports.wake());
      expect(rig.services.told, ['trakt stop 42 tt9']);
    });

    // Killed between an answer and the next report: a second stop would be a
    // second play.
    reportsTest(
      'the app: three go out without a film, and after the second only '
      'the third',
      (rig) {
        rig.signIn([Tracker.trakt]);
        rig.services.down.add(Asked.trakt);
        for (final number in [1, 2, 3]) {
          rig.watched(showOf(), episodeAt(1, number));
        }
        rig.services.down.clear();
        rig.launch();
        expect(rig.services.told, isEmpty);

        final first = rig.services.hold(Asked.trakt);
        final second = rig.services.hold(Asked.trakt);
        final third = rig.services.hold(Asked.trakt);
        rig.reports.wake().ignore();
        rig.settle();
        first.letGo();
        rig.settle();
        second.letGo();
        rig.settle();
        expect(third.hasArrived, isTrue);
        expect(rig.services.told, hasLength(2));

        rig.launch();
        rig.done(rig.reports.wake());
        expect(rig.services.told, [
          'trakt stop 100 tt9 s1e1',
          'trakt stop 100 tt9 s1e2',
          'trakt stop 100 tt9 s1e3',
        ]);
        third.letGo();
      },
    );

    reportsTest('a restart with what was said of the whole title, and with no '
        'list of its episodes', (rig) {
      rig.signIn([Tracker.myAnimeList]);
      rig.services.lists.add(_entries, episodes: 25);
      rig.services.down.add(Asked.mal);
      // Its list says that its second season is numbered straight on.
      rig.watched(
        showOf(episodes: [...seasonOf(1, 1, 12), ...seasonOf(2, 13, 24)]),
        episodeAt(2, 14),
      );
      expect(rig.disk!.length, lessThan(600));

      rig.services.down.clear();
      rig
        ..launch()
        ..done(rig.reports.wake());
      expect(rig.services.lists.entriesOf(_entries).last, (
        Standing.watching,
        14,
      ));
    });

    reportsTest('a disk that fails: it is sent, and nothing is written over '
        "what couldn't be read", (rig) {
      final kept = jsonEncode([_oldRow(1, at: rigStart)]);
      rig
        ..disk = kept
        ..diskFails = true
        ..signIn([Tracker.trakt])
        ..watched(showOf(), episodeAt(1, 2));
      expect(rig.services.told, ['trakt stop 100 tt9 s1e2']);

      rig
        ..diskFails = false
        ..watched(showOf(), episodeAt(1, 3));
      expect(rig.services.told, [
        'trakt stop 100 tt9 s1e2',
        'trakt stop 100 tt9 s1e1',
        'trakt stop 100 tt9 s1e3',
      ]);
      expect(rig.disk, isNull);
    });
  });

  group('a report belongs to those who were there:', () {
    reportsTest('every service but one nobody is signed in at', (rig) {
      rig
        ..signIn([Tracker.trakt])
        ..sessions[Tracker.simkl]!.account = TrackerAccount.ended
        ..sessions[Tracker.aniList]!.account = TrackerAccount.unknown
        ..watched(showOf(), episodeAt(1, 4));
      expect(rig.services.told, ['trakt stop 100 tt9 s1e4']);
      expect(rig.waiting, ['watched tt9 s1e4: simkl anilist']);
      expect(rig.services.asked, [Asked.trakt], reason: 'nobody else is asked');

      // Signed in at the one again, and found not to be at the other.
      rig.services.lists.add(_entries, episodes: 25);
      rig.signIn([Tracker.simkl]);
      rig.sessions[Tracker.aniList]!.account = TrackerAccount.notConnected;
      rig.settle();
      expect(rig.services.told.last, 'simkl watched #9 s1e4');
      expect(rig.waiting, isEmpty);
      expect(rig.services.count(Asked.aniList), 0);
      expect(rig.services.count(Asked.trakt), 1);
    });

    reportsTest('two people one after the other', (rig) {
      rig.signIn([Tracker.trakt]);
      rig.services.down.add(Asked.trakt);
      rig
        ..watched(showOf(), episodeAt(1, 4))
        ..signOut(Tracker.trakt);
      expect(rig.waiting, isEmpty);
      expect(rig.disk, isNull);

      rig.services.down.clear();
      rig
        ..signIn([Tracker.trakt])
        ..online();
      expect(rig.services.told, isEmpty);
    });

    reportsTest('also when the one signs out before the disk was read', (rig) {
      rig
        ..disk = jsonEncode([
          _oldRow(
            1,
            at: rigStart,
            more: {
              'owed': ['trakt', 'simkl'],
            },
          ),
        ])
        ..sessions[Tracker.simkl]!.account = TrackerAccount.ended
        ..signOut(Tracker.trakt)
        ..signIn([Tracker.trakt]);
      expect(rig.services.told, isEmpty);
      expect(rig.waiting, ['watched tt9 s1e1: simkl']);
      expect(rig.disk, isNot(contains('trakt')));
    });

    reportsTest('also when the disk cannot be read until the other is in', (
      rig,
    ) {
      rig
        ..disk = jsonEncode([
          _oldRow(
            1,
            at: rigStart,
            more: {
              'owed': ['trakt'],
            },
          ),
        ])
        ..diskFails = true
        ..signOut(Tracker.trakt)
        ..signIn([Tracker.trakt])
        ..diskFails = false
        ..watched(showOf(), episodeAt(1, 4));
      expect(rig.services.told, ['trakt stop 100 tt9 s1e4']);
      expect(rig.waiting, isEmpty);
    });

    reportsTest('nothing is kept where nobody is signed in', (rig) {
      rig.watched(showOf(), episodeAt(1, 4));
      expect(rig.waiting, isEmpty);
      expect(rig.writes, 0);
    });

    reportsTest("a service that can't name the title isn't among them", (rig) {
      rig.signIn(Tracker.values);
      rig.services.down.addAll(Asked.values);
      final all = Tracker.values.map((tracker) => tracker.storedName).join(' ');
      for (final (item, episode, owed) in [
        (showOf(), episodeAt(1, 4), all),
        (filmOf(), null, all),
        // Its source lists a film as one episode.
        (filmOf(), episodeAt(0, 0), all),
        // No number to find it by.
        (showOf(), episodeAt(0, 0), ''),
        (showOf(), null, ''),
        // The lists alone, or one of them.
        (showOf(imdbId: null, ids: {'mal': '1'}), episodeAt(1, 4), 'mal'),
        (
          showOf(imdbId: null, ids: {'anilist': '2'}),
          episodeAt(0, 4),
          'anilist',
        ),
        (showOf(imdbId: null, ids: {'mal': 'one'}), episodeAt(1, 4), ''),
        // Another season than the one a lookup finds.
        (showOf(), episodeAt(2, 4), 'trakt simkl'),
        (showOf(imdbId: null), episodeAt(1, 4), ''),
      ]) {
        rig.watched(item, episode);
        expect(
          rig.reports.waiting
              .expand((report) => report.owed)
              .map((tracker) => tracker.storedName)
              .join(' '),
          owed,
          reason: '${item.imdbId} ${item.syncData} ${episode?.url}',
        );
        for (final tracker in Tracker.values) {
          rig.signOut(tracker);
        }
        rig.signIn(Tracker.values);
      }
    });

    // Season 0 is the specials there, and 0 is also what a source says that
    // names no season.
    reportsTest('Simkl hears of a special as one, and of an episode without a '
        'season as one of the first', (rig) {
      rig.signIn([Tracker.simkl]);
      rig
        ..watched(
          showOf(
            url: 'with seasons',
            episodes: [...seasonOf(0, 1, 4), ...seasonOf(1, 1, 12)],
          ),
          episodeAt(0, 3),
        )
        ..watched(showOf(url: 'tmdb', source: kTmdbItemSource), episodeAt(0, 3))
        ..watched(
          showOf(url: 'without', episodes: seasonOf(0, 1, 12)),
          episodeAt(0, 3),
        );
      expect(rig.services.told, [
        'simkl watched #9 s0e3',
        'simkl watched #9 s0e3',
        'simkl watched #9 s1e3',
      ]);
    });

    reportsTest('a stop is for Trakt alone, and a live channel for nobody', (
      rig,
    ) {
      rig.signIn(Tracker.values);
      rig.services.down.addAll(Asked.values);
      rig.stopped(showOf(), episodeAt(1, 4), 0.4);
      expect(rig.waiting, ['stopped tt9 s1e4: trakt']);
      rig.watched(
        MultimediaItem.fromJson(const {
          'title': 'A channel',
          'url': 'channel',
          'posterUrl': '',
          'contentType': 'livestream',
          'tmdbId': 5,
        }),
        null,
      );
      expect(rig.waiting, hasLength(1));
    });
  });

  group('the ids of a list', () {
    reportsTest('are asked for again: an episode finished offline with '
        'MyAnimeList alone arrives', (rig) {
      rig.signIn([Tracker.myAnimeList]);
      rig.services.lists.add(_entries, episodes: 25);
      rig.services.down.addAll([Asked.lookup, Asked.mal]);
      rig.watched(showOf(), episodeAt(1, 4));
      expect(rig.waiting, ['watched tt9 s1e4: mal']);
      expect(rig.services.count(Asked.mal), 0, reason: 'by which id?');

      rig.services.down.clear();
      rig.online();
      expect(rig.services.lists.entriesOf(_entries).last, (
        Standing.watching,
        4,
      ));
      expect(rig.waiting, isEmpty);
    });

    reportsTest("that Simkl doesn't know let the report go", (rig) {
      rig.signIn([Tracker.myAnimeList, Tracker.aniList]);
      rig.services.ids['tt7'] = {'simkl': 7, 'anilist': '2'};
      rig.services.lists.add(_entries, episodes: 25);
      rig.watched(showOf(imdbId: 'tt7'), episodeAt(1, 4));
      expect(rig.waiting, isEmpty);
      expect(rig.services.count(Asked.mal), 0);
      expect(rig.services.lists.entriesOf(_entries).first, (
        Standing.watching,
        4,
      ));
      rig.watched(showOf(imdbId: 'tt8'), episodeAt(1, 4));
      expect(rig.waiting, isEmpty);
    });

    reportsTest("don't hold up Simkl, which knows the title by another", (rig) {
      rig.signIn([Tracker.simkl]);
      rig.services.down.add(Asked.lookup);
      rig.watched(showOf(), episodeAt(1, 4));
      expect(rig.services.told, ['simkl watched tt9 s1e4']);
    });

    reportsTest("don't hold up a title that brings its own", (rig) {
      rig.signIn([Tracker.myAnimeList]);
      rig.services.lists.add(_entries, episodes: 25);
      rig.services.down.add(Asked.lookup);
      rig
        ..watched(showOf(), episodeAt(1, 3))
        ..watched(showOf(url: 'own', ids: {'mal': '1'}), episodeAt(1, 4));
      expect(rig.waiting, ['watched tt9 s1e3: mal']);
      expect(rig.services.lists.entriesOf(_entries).last, (
        Standing.watching,
        4,
      ));
    });
  });

  group('nobody hears a report twice:', () {
    reportsTest("one service down for two days doesn't hold up another, nor "
        'count a film twice at Trakt', (rig) {
      rig.signIn([Tracker.trakt, Tracker.myAnimeList]);
      rig.services.lists.add(_entries, episodes: 1);
      rig.services.down.add(Asked.mal);
      rig.watched(filmOf(), null);
      expect(rig.services.told, ['trakt stop 100 tt9']);

      rig
        ..wait(const Duration(days: 1))
        ..launch()
        ..done(rig.reports.wake())
        ..watched(showOf(imdbId: 'tt5'), episodeAt(1, 1))
        ..wait(const Duration(days: 1));
      rig.services.down.clear();
      rig.online();
      expect(rig.services.told, [
        'trakt stop 100 tt9',
        'trakt stop 100 tt5 s1e1',
      ]);
      expect(rig.services.lists.entriesOf(_entries).last, (
        Standing.finished,
        0,
      ));
      expect(rig.waiting, isEmpty);
    });

    reportsTest('"I have it already" is a yes', (rig) {
      rig.signIn([Tracker.trakt]);
      rig.services.reply(Asked.trakt, status: 409, body: {'watched_at': 'x'});
      rig.watched(filmOf(), null);
      expect(rig.waiting, isEmpty);
      expect(rig.disk, isNull);
    });

    reportsTest(
      'the same end of one viewing is one report, and another viewing '
      'makes its own',
      (rig) {
        rig.signIn([Tracker.trakt]);
        rig.services.down.add(Asked.trakt);
        rig
          ..watched(showOf(), episodeAt(1, 4), session: 'a')
          ..watched(showOf(), episodeAt(1, 4), session: 'a')
          ..watched(showOf(), episodeAt(1, 4), session: 'b');
        expect(rig.waiting, hasLength(2));
        // Two at once, before either is on the disk.
        final both = [
          rig.tracker.markWatched(showOf(), episodeAt(1, 5), sessionKey: 'c'),
          rig.tracker.markWatched(showOf(), episodeAt(1, 5), sessionKey: 'c'),
        ];
        both.forEach(rig.done);
        expect(rig.waiting, hasLength(3));
      },
    );

    // Both lie in one write, and the second mustn't take it for done.
    reportsTest('two that come at once wait for the disk, both', (rig) {
      rig
        ..signIn([Tracker.trakt])
        ..done(rig.reports.wake())
        ..diskHeld = Completer<void>();
      rig.tracker
          .markWatched(showOf(), episodeAt(1, 1), sessionKey: '')
          .ignore();
      rig.tracker
          .markWatched(showOf(), episodeAt(1, 2), sessionKey: '')
          .ignore();
      rig.settle();
      expect(rig.services.asked, isEmpty);
      rig.diskHeld!.complete();
      rig
        ..diskHeld = null
        ..settle();
      expect(rig.services.told, hasLength(2));
      expect(rig.disk, isNull);
    });

    reportsTest('what comes in while the queue is told goes along once', (rig) {
      rig.signIn([Tracker.trakt]);
      final held = rig.services.hold(Asked.trakt);
      rig
        ..watched(showOf(), episodeAt(1, 1))
        ..watched(showOf(), episodeAt(1, 2))
        ..online();
      expect(held.hasArrived, isTrue);
      expect(rig.services.asked, hasLength(1));
      held.letGo();
      rig.settle();
      expect(rig.services.told, [
        'trakt stop 100 tt9 s1e1',
        'trakt stop 100 tt9 s1e2',
      ]);
    });
  });

  group('only a no to the report itself is a try:', () {
    reportsTest('twenty of them let it go', (rig) {
      rig.signIn([Tracker.trakt]);
      rig.services.reply(Asked.trakt, status: 404, times: 50);
      rig.watched(showOf(), episodeAt(1, 4));
      expect(rig.waiting, hasLength(1));

      // It waits longer each time, and nothing makes it hurry.
      rig.online();
      expect(rig.services.asked, hasLength(1));
      rig.wait(const Duration(seconds: 31));
      expect(rig.services.asked, hasLength(2));
      rig.wait(const Duration(seconds: 58));
      expect(rig.services.asked, hasLength(2));
      rig.wait(const Duration(seconds: 2));
      expect(rig.services.asked, hasLength(3));

      rig.wait(const Duration(days: 2));
      expect(rig.services.asked, hasLength(TrackerReports.mostRefusals));
      expect(rig.waiting, isEmpty);
      expect(rig.disk, isNull);
    });

    reportsTest('they are counted over restarts, by service', (rig) {
      rig.signIn([Tracker.trakt, Tracker.simkl]);
      rig.services
        ..reply(Asked.trakt, status: 404, times: 50)
        ..down.add(Asked.simkl);
      rig.watched(showOf(), episodeAt(1, 4));
      for (var day = 0; day < 3; day++) {
        rig
          ..wait(const Duration(days: 1))
          ..launch()
          ..done(rig.reports.wake());
      }
      expect(rig.services.count(Asked.trakt), TrackerReports.mostRefusals);
      expect(rig.waiting, ['watched tt9 s1e4: simkl']);
    });

    for (final (name, status, body) in [
      ('a server that is down', 503, null),
      ('a bot check', 403, '<html></html>'),
      ('an app the service refuses', 403, {'error': 'x'}),
    ]) {
      reportsTest('$name costs none, for five days', (rig) {
        rig.signIn([Tracker.trakt]);
        rig.services.reply(
          Asked.trakt,
          status: status,
          body: body,
          times: 1000,
        );
        rig
          ..watched(showOf(), episodeAt(1, 4))
          ..wait(const Duration(days: 5));
        expect(rig.waiting, hasLength(1));
        // Not in a hurry either: every two hours in the end.
        expect(rig.services.asked.length, inInclusiveRange(60, 70));
      });
    }

    reportsTest('what waited for a network goes in its order: the last stop is '
        'the place', (rig) {
      rig.signIn([Tracker.trakt]);
      rig.services.down.add(Asked.trakt);
      rig
        ..stopped(showOf(), episodeAt(1, 1), 0.3)
        ..watched(showOf(), episodeAt(1, 1))
        ..stopped(showOf(), episodeAt(1, 2), 0.4)
        ..wait(const Duration(minutes: 20));
      rig.services.down.clear();
      rig.online();
      expect(rig.services.told, [
        'trakt stop 30 tt9 s1e1',
        'trakt stop 100 tt9 s1e1',
        'trakt stop 40 tt9 s1e2',
      ]);
    });

    reportsTest('two stops of one episode keep their order whatever the '
        "service's trouble: the newer place is the last it hears", (rig) {
      rig.signIn([Tracker.trakt]);
      rig.services.reply(Asked.trakt, status: 503);
      rig
        ..stopped(showOf(), episodeAt(1, 1), 0.3, session: 'one')
        ..stopped(showOf(), episodeAt(1, 1), 0.6, session: 'two')
        ..stopped(showOf(), episodeAt(1, 2), 0.4)
        ..wait(const Duration(minutes: 20));
      expect(rig.waiting, isEmpty);
      expect(rig.services.told.where((told) => told.endsWith('s1e1')), [
        'trakt stop 30 tt9 s1e1',
        'trakt stop 60 tt9 s1e1',
      ]);
      expect(rig.services.told, hasLength(3));
    });

    // Else the newer one is told once the older one's wait is over: after half a
    // minute at first, and after two hours in the end.
    reportsTest(
      'a stop that was refused lets a newer one of its title go first, '
      'and goes',
      (rig) {
        rig.signIn([Tracker.trakt]);
        rig.services.reply(Asked.trakt, status: 422, body: {'errors': 'x'});
        rig.stopped(showOf(), episodeAt(1, 1), 0.3, session: 'one');
        expect(rig.waiting, ['stopped tt9 s1e1: trakt'], reason: 'tried again');
        rig.stopped(showOf(), episodeAt(1, 1), 0.5, session: 'two');
        expect(rig.services.told, ['trakt stop 50 tt9 s1e1']);
        expect(rig.waiting, isEmpty);

        // Also one that is refused while the newer one waits already.
        rig.services
          ..told.clear()
          ..down.add(Asked.trakt);
        rig
          ..stopped(showOf(), episodeAt(1, 2), 0.3, session: 'one')
          ..stopped(showOf(), episodeAt(1, 2), 0.5, session: 'two');
        rig.services
          ..down.clear()
          ..reply(Asked.trakt, status: 422, body: {'errors': 'x'});
        rig.online();
        expect(rig.services.told, ['trakt stop 50 tt9 s1e2']);
        expect(rig.waiting, isEmpty);
        expect(rig.disk, isNull);
      },
    );

    reportsTest('one near the end is a play at Trakt, and stays', (rig) {
      rig.signIn([Tracker.trakt]);
      rig.services.reply(Asked.trakt, status: 422, body: {'errors': 'x'});
      rig
        ..stopped(showOf(), episodeAt(1, 1), 0.85, session: 'one')
        ..stopped(showOf(), episodeAt(1, 1), 0.1, session: 'two');
      expect(rig.waiting, hasLength(2));
      rig.wait(const Duration(minutes: 2));
      expect(rig.services.told, [
        'trakt stop 85 tt9 s1e1',
        'trakt stop 10 tt9 s1e1',
      ]);
    });

    // From 80 % on Trakt makes a play of any stop, and the app's line is later.
    reportsTest(
      'one short of our line, and past Trakt\'s own, is a pause there, '
      'and a place',
      (rig) {
        rig.signIn([Tracker.trakt]);
        rig.services.reply(Asked.trakt, status: 422, body: {'errors': 'x'});
        rig
          ..stopped(showOf(), episodeAt(1, 1), 0.8, session: 'one')
          ..stopped(showOf(), episodeAt(1, 1), 0.84, session: 'two');
        expect(rig.services.told, ['trakt pause 84 tt9 s1e1']);
        expect(rig.waiting, isEmpty, reason: 'the later one is the place');
        rig
          ..services.told.clear()
          ..stopped(showOf(), episodeAt(1, 2), 0.79);
        expect(rig.services.told, ['trakt stop 79 tt9 s1e2']);
      },
    );

    // Trakt's contract: a 422, and the stop is ignored.
    reportsTest('a stop under one percent is no place, and is not sent', (rig) {
      rig
        ..signIn([Tracker.trakt])
        ..stopped(showOf(), episodeAt(1, 1), 0.004);
      expect(rig.services.asked, isEmpty);
      expect(rig.waiting, isEmpty);
      rig.stopped(showOf(), episodeAt(1, 2), 0.01);
      expect(rig.services.told, ['trakt stop 1 tt9 s1e2']);
    });

    reportsTest("a report the service breaks over isn't in the others' way", (
      rig,
    ) {
      rig.signIn([Tracker.trakt]);
      rig.services
        ..down.add(Asked.trakt)
        ..breaksOver = 'tt5';
      rig
        ..watched(showOf(imdbId: 'tt5'), episodeAt(1, 1))
        ..watched(showOf(), episodeAt(1, 2))
        ..watched(showOf(), episodeAt(1, 3));
      rig.services.down.clear();
      rig.wait(const Duration(hours: 1));
      expect(rig.services.told, [
        'trakt stop 100 tt9 s1e2',
        'trakt stop 100 tt9 s1e3',
      ]);
      expect(rig.waiting, ['watched tt5 s1e1: trakt']);
    });
  });

  reportsTest('a service is tried again in its time while another one hangs', (
    rig,
  ) {
    rig.signIn([Tracker.trakt, Tracker.simkl]);
    rig.services.down.add(Asked.trakt);
    final held = rig.services.hold(Asked.lookup);
    rig.watched(showOf(), episodeAt(1, 1));
    expect(held.hasArrived, isTrue);
    rig.services.down.clear();
    rig.wait(const Duration(seconds: 30));
    expect(rig.services.told, ['trakt stop 100 tt9 s1e1']);
    held.letGo();
    rig.settle();
  });

  // Somebody pauses and plays on while Trakt is down for a moment.
  reportsTest('an outage puts nothing off for longer than it lasts, and what '
      'happens after it goes out at once', (rig) {
    rig.signIn([Tracker.trakt]);
    rig.services.down.add(Asked.trakt);
    rig.watched(showOf(), episodeAt(1, 1));
    for (var i = 0; i < 9; i++) {
      rig.started(showOf(), episodeAt(1, 2));
    }
    rig.services.down.clear();
    rig.wait(const Duration(seconds: 30));
    expect(rig.services.told, ['trakt stop 100 tt9 s1e1']);

    rig.services.down.add(Asked.trakt);
    rig
      ..watched(showOf(), episodeAt(1, 3))
      ..wait(const Duration(hours: 12));
    rig.services.down.clear();
    rig.stopped(showOf(imdbId: 'tt8'), episodeAt(1, 1), 0.4);
    expect(rig.services.told.skip(1), [
      'trakt stop 40 tt8 s1e1',
      'trakt stop 100 tt9 s1e3',
    ]);
    expect(rig.waiting, isEmpty);
  });

  reportsTest('a sign-in is waited for no longer than it takes', (rig) {
    rig.signIn([Tracker.trakt, Tracker.myAnimeList]);
    rig.services
      ..oldAppOver = true
      ..lists.add(_entries, episodes: 25);
    rig.sessions[Tracker.trakt]!.account = TrackerAccount.stuck;
    rig
      ..watched(showOf(), episodeAt(1, 1))
      ..wait(const Duration(hours: 12));
    expect(rig.waiting, ['watched tt9 s1e1: trakt mal']);

    rig.signIn([Tracker.trakt, Tracker.simkl]);
    expect(rig.services.told, ['trakt stop 100 tt9 s1e1']);
    expect(rig.waiting, isEmpty);
  });

  reportsTest('a stop that waits is let go once Trakt has a newer place of the '
      'same episode', (rig) {
    rig.signIn([Tracker.trakt]);
    void pause(Episode episode, double at) =>
        rig.done(rig.tracker.scrobblePause(showOf(), episode, at));
    rig.services.down.add(Asked.trakt);
    rig
      ..stopped(showOf(), episodeAt(1, 1), 0.4)
      ..stopped(showOf(), episodeAt(1, 2), 0.2);
    rig.wait(const Duration(seconds: 1));
    pause(episodeAt(1, 1), 0.5);
    expect(rig.waiting, hasLength(2), reason: 'Trakt has not heard of it');

    rig.services.down.clear();
    pause(episodeAt(1, 1), 0.6);
    rig.wait(const Duration(minutes: 1));
    expect(rig.services.told, [
      'trakt pause 60 tt9 s1e1',
      'trakt stop 20 tt9 s1e2',
    ]);
    expect(rig.waiting, isEmpty);
  });

  reportsTest('a pause overtakes a stop of an earlier start, which nobody has '
      'read yet', (rig) {
    rig.signIn([Tracker.trakt]);
    rig.services.down.add(Asked.trakt);
    rig
      ..stopped(showOf(), episodeAt(1, 1), 0.3)
      ..wait(const Duration(seconds: 1))
      ..launch();
    rig.services.down.clear();
    rig
      ..done(rig.tracker.scrobblePause(showOf(), episodeAt(1, 1), 0.6))
      ..done(rig.reports.wake())
      ..wait(const Duration(minutes: 40));
    expect(rig.services.told, ['trakt pause 60 tt9 s1e1']);
  });

  reportsTest('a new report takes the older ones of its title along, which go '
      'before it', (rig) {
    rig.signIn([Tracker.trakt]);
    rig.services.down.add(Asked.trakt);
    rig
      ..stopped(showOf(), episodeAt(1, 1), 0.3, session: 'one')
      ..wait(const Duration(minutes: 50));
    final asked = rig.services.count(Asked.trakt);
    rig.stopped(showOf(), episodeAt(1, 1), 0.5, session: 'two');
    expect(rig.services.count(Asked.trakt), asked + 1, reason: 'once, no more');
    rig.services.down.clear();
    rig.stopped(showOf(), episodeAt(1, 1), 0.6, session: 'three');
    expect(rig.services.told, [
      'trakt stop 30 tt9 s1e1',
      'trakt stop 50 tt9 s1e1',
      'trakt stop 60 tt9 s1e1',
    ]);
  });

  // Each was new once, and was tried then.
  reportsTest('a full queue asks a service that is down once at each return of '
      'the network', (rig) {
    rig.signIn([Tracker.trakt]);
    rig.services.down.add(Asked.trakt);
    for (var number = 1; number <= 9; number++) {
      rig.watched(
        showOf(imdbId: 'tt$number', url: 'show $number'),
        episodeAt(1, 1),
      );
    }
    expect(rig.services.count(Asked.trakt), 9);
    rig.online();
    expect(rig.services.count(Asked.trakt), 10);
  });

  group('a service that asks for quiet', () {
    reportsTest(
      'gets it from every report and every start, as long as it says, '
      'and no other does',
      (rig) {
        rig.signIn([Tracker.trakt, Tracker.simkl]);
        rig.services.reply(
          Asked.trakt,
          status: 429,
          headers: {
            'retry-after': ['3600'],
          },
        );
        rig
          ..watched(showOf(), episodeAt(1, 1))
          ..watched(showOf(), episodeAt(1, 2))
          ..started(showOf(), episodeAt(1, 3))
          ..online()
          ..wait(const Duration(minutes: 59));
        expect(rig.services.count(Asked.trakt), 1);
        expect(rig.services.told, [
          'simkl watched #9 s1e1',
          'simkl watched #9 s1e2',
          'simkl watching #9',
        ]);

        rig.wait(const Duration(minutes: 2));
        expect(rig.services.told.skip(3), [
          'trakt stop 100 tt9 s1e1',
          'trakt stop 100 tt9 s1e2',
        ]);
        expect(rig.waiting, isEmpty);
      },
    );

    // As every date is where this device's clock runs ahead of the service's.
    reportsTest('and names none, or one that is over, is asked less often each '
        'time', (rig) {
      rig.signIn([Tracker.trakt]);
      rig.services.reply(
        Asked.trakt,
        status: 429,
        headers: {
          'retry-after': ['0'],
        },
        times: 3,
      );
      rig.watched(showOf(), episodeAt(1, 1));
      expect(rig.services.count(Asked.trakt), 1);
      rig.wait(const Duration(minutes: 3));
      expect(rig.services.count(Asked.trakt), 3);
      rig.wait(const Duration(minutes: 1));
      expect(rig.services.told, ['trakt stop 100 tt9 s1e1']);
      expect(rig.waiting, isEmpty);
    });

    reportsTest('hears of its reports in their order after it', (rig) {
      rig.signIn([Tracker.trakt]);
      rig.services.reply(
        Asked.trakt,
        status: 429,
        headers: {
          'retry-after': ['600'],
        },
      );
      rig
        ..watched(showOf(), episodeAt(1, 1))
        ..watched(showOf(imdbId: 'tt8', url: 'another'), episodeAt(1, 1))
        ..wait(const Duration(minutes: 11));
      expect(rig.services.told, [
        'trakt stop 100 tt9 s1e1',
        'trakt stop 100 tt8 s1e1',
      ]);
    });

    reportsTest('is not asked for ids either, as Simkl is', (rig) {
      rig.signIn([Tracker.simkl, Tracker.myAnimeList]);
      rig.services.lists.add(_entries, episodes: 25);
      rig.services.reply(
        Asked.simkl,
        status: 429,
        headers: {
          'retry-after': ['600'],
        },
      );
      rig
        // It brings its ids along.
        ..watched(showOf(ids: {'simkl': '9', 'mal': '1'}), episodeAt(1, 1))
        ..watched(showOf(imdbId: 'tt8', url: 'another'), episodeAt(1, 1))
        ..wait(const Duration(minutes: 9));
      expect(rig.services.count(Asked.lookup), 0);
      rig.wait(const Duration(minutes: 2));
      expect(rig.services.count(Asked.lookup), isPositive);
      expect(rig.waiting, isEmpty);
    });

    reportsTest('gets it over its lookups too, and the lists wait', (rig) {
      rig.signIn([Tracker.simkl, Tracker.myAnimeList]);
      rig.services.lists.add(_entries, episodes: 25);
      rig.services.reply(
        Asked.lookup,
        status: 429,
        headers: {
          'retry-after': ['600'],
        },
      );
      rig
        ..watched(showOf(), episodeAt(1, 4))
        ..wait(const Duration(minutes: 9));
      // A start doesn't ask either.
      rig.started(showOf(imdbId: 'tt8'), episodeAt(1, 1));
      expect(rig.services.asked, [Asked.lookup]);
      expect(rig.waiting, ['watched tt9 s1e4: simkl mal']);
      rig.wait(const Duration(minutes: 2));
      expect(rig.waiting, isEmpty);
      expect(rig.services.told, ['simkl watched #9 s1e4']);
    });
  });

  group('the queue', () {
    // Some lists give a season and no number.
    reportsTest('tells episodes without a number apart by their address', (
      rig,
    ) {
      rig.signIn([Tracker.trakt]);
      rig.services.down.add(Asked.trakt);
      for (final url in ['a', 'b', 'a']) {
        rig.watched(
          showOf(),
          Episode(name: '', url: url, season: 1, episode: 0),
        );
      }
      expect(rig.reports.waiting.map((report) => report.episode?.url), [
        'a',
        'b',
      ]);
      expect(
        {for (final report in rig.reports.waiting) report.subject},
        hasLength(2),
        reason: 'neither waits for the other',
      );
    });

    reportsTest('drops the oldest over a hundred', (rig) {
      rig.signIn([Tracker.trakt]);
      rig.services.down.add(Asked.trakt);
      for (var number = 1; number <= TrackerReports.most + 3; number++) {
        rig.watched(showOf(), episodeAt(1, number));
      }
      expect(rig.waiting, hasLength(TrackerReports.most));
      expect(rig.waiting.first, 'watched tt9 s1e4: trakt');
    });

    reportsTest('drops what only a service is owed that nobody knows of first, '
        'as on a Mac whose store refuses every question', (rig) {
      rig.sessions[Tracker.myAnimeList]!.account = TrackerAccount.unknown;
      rig.signIn([Tracker.trakt]);
      rig.services.down.add(Asked.trakt);
      rig.watched(showOf(), episodeAt(1, 1));
      for (var number = 1; number <= TrackerReports.most + 1; number++) {
        rig.watched(
          showOf(imdbId: null, url: 'anime', ids: {'mal': '1'}),
          episodeAt(1, number),
        );
      }
      expect(rig.waiting, hasLength(TrackerReports.most));
      expect(rig.waiting.first, 'watched tt9 s1e1: trakt mal');
      expect(rig.waiting[1], 'watched anime s1e3: mal');
    });

    reportsTest('keeps a mark for a week and a stop for an hour', (rig) {
      rig.signIn([Tracker.trakt]);
      rig.services.down.add(Asked.trakt);
      rig
        ..watched(showOf(), episodeAt(1, 1))
        ..stopped(showOf(), episodeAt(1, 2), 0.3)
        ..wait(const Duration(minutes: 59))
        ..done(rig.reports.wake());
      expect(rig.waiting, hasLength(2));
      rig
        ..wait(const Duration(minutes: 2))
        ..done(rig.reports.wake());
      expect(rig.waiting, ['watched tt9 s1e1: trakt']);

      rig
        ..wait(const Duration(days: 6, hours: 22))
        ..done(rig.reports.wake());
      expect(rig.waiting, hasLength(1));
      rig
        ..wait(const Duration(hours: 2))
        ..done(rig.reports.wake());
      expect(rig.waiting, isEmpty);
      expect(rig.disk, isNull);
    });

    reportsTest('keeps an ended sign-in its place for that week too', (rig) {
      rig.sessions[Tracker.trakt]!.account = TrackerAccount.ended;
      rig
        ..watched(showOf(), episodeAt(1, 1))
        ..wait(const Duration(days: 6))
        ..launch()
        ..done(rig.reports.wake());
      expect(rig.services.asked, isEmpty);
      rig.signIn([Tracker.trakt]);
      expect(rig.services.told, ['trakt stop 100 tt9 s1e1']);
    });

    reportsTest('gives a mark of 1970 the time it is, and drops a stop from '
        'then', (rig) {
      final then = DateTime.utc(1970, 1, 1, 0, 4);
      rig
        ..disk = jsonEncode([
          _oldRow(1, at: then),
          _oldRow(2, at: then, op: 'scrobbleStop'),
        ])
        ..services.down.add(Asked.trakt)
        ..signIn([Tracker.trakt]);
      expect(rig.waiting, ['watched tt9 s1e1: trakt']);
      expect(rig.reports.waiting.single.at, rigStart);
    });

    reportsTest('sends one that was made in 1970 by a box that has the time '
        'since', (rig) {
      rig.signIn([Tracker.trakt]);
      rig.services.down.add(Asked.trakt);
      rig.stopped(showOf(), episodeAt(1, 1), 0.3);
      rig.reports.waiting.single.at = DateTime.utc(1970);
      rig.services.down.clear();
      rig.online();
      expect(rig.services.told, ['trakt stop 30 tt9 s1e1']);
    });
  });

  group('the queue of an older version', () {
    reportsTest('goes to those who are signed in: a hundred of v2', (rig) {
      rig.disk = jsonEncode([
        for (var number = 1; number <= 100; number++)
          _oldRow(
            number,
            at: rigStart.subtract(const Duration(days: 1)),
            // As good as given up, by v2's count.
            attempts: 19,
            delivered: [if (number == 1) 'trakt'],
          ),
      ]);
      rig.services.lists.add(_entries, episodes: null);
      rig.signIn([Tracker.trakt, Tracker.myAnimeList]);
      expect(rig.services.told, [
        for (var number = 2; number <= 100; number++)
          'trakt stop 100 tt9 s1e$number',
      ]);
      expect(rig.services.lists.entriesOf(_entries).last, (
        Standing.watching,
        100,
      ));
      expect(rig.services.count(Asked.lookup), 2, reason: 'one title');
      expect(rig.waiting, isEmpty);
      expect(rig.disk, isNull);
    });

    reportsTest('keeps what 3F said of the whole title', (rig) {
      rig.disk = jsonEncode([
        _oldRow(1, at: rigStart, more: {'lookedUpFit': false}),
      ]);
      rig.signIn([Tracker.simkl, Tracker.myAnimeList]);
      rig.done(rig.reports.wake());
      expect(rig.services.told, ['simkl watched #9 s1e1']);
      expect(rig.services.count(Asked.mal), 0);
      expect(rig.waiting, isEmpty);
    });

    // It doesn't say whether a looked-up entry fits: that is the first season's.
    reportsTest('is written to the lists where it is of season 1, and not '
        'where it is of season 2', (rig) {
      rig.disk = jsonEncode([
        _oldRow(4, at: rigStart),
        _oldRow(
          7,
          at: rigStart,
          more: {
            'key': 'a mark of season 2',
            'episode': {'name': 'E7', 'url': 's2e7', 'season': 2, 'number': 7},
          },
        ),
      ]);
      rig.services.lists.add(_entries, episodes: 25);
      rig
        ..signIn([Tracker.simkl, Tracker.aniList, Tracker.myAnimeList])
        ..done(rig.reports.wake());
      expect(rig.services.lists.entriesOf(_entries), [
        for (final _ in ['AniList', 'MyAnimeList']) (Standing.watching, 4),
      ]);
      expect(rig.services.told, [
        'simkl watched #9 s1e4',
        'simkl watched tt9 s2e7 by tvdb',
      ]);
      expect(rig.waiting, isEmpty);
    });

    reportsTest('costs a row that nobody can read, and not the others', (rig) {
      rig.disk = jsonEncode([
        'a word',
        _oldRow(1, at: rigStart, op: 'addToPlan'),
        {..._oldRow(2, at: rigStart), 'item': null},
        _oldRow(3, at: rigStart),
      ]);
      rig
        ..signIn([Tracker.trakt])
        ..done(rig.reports.wake());
      expect(rig.services.told, ['trakt stop 100 tt9 s1e3']);
    });

    for (final (name, text) in [
      ('no JSON', 'a word'),
      ('no list', '{}'),
      ('empty', ''),
    ]) {
      reportsTest('is given up when it is $name', (rig) {
        rig
          ..disk = text
          ..signIn([Tracker.trakt])
          ..watched(showOf(), episodeAt(1, 1));
        expect(rig.services.told, ['trakt stop 100 tt9 s1e1']);
        expect(rig.disk, isNull);
      });
    }
  });

  reportsTest('the log never says what somebody watches', (rig) {
    rig.signIn(Tracker.values);
    rig.services
      ..down.add(Asked.trakt)
      ..reply(Asked.simkl, status: 404, times: 50)
      ..reply(Asked.lookup, status: 400, times: 3);
    rig.disk = jsonEncode([
      {..._oldRow(2, at: rigStart), 'item': 'A show nobody may read of'},
    ]);
    for (var number = 1; number <= 102; number++) {
      rig.watched(showOf(), episodeAt(1, number));
    }
    rig
      ..started(filmOf(), null)
      ..wait(const Duration(days: 8))
      ..done(rig.reports.wake());
    final said = [
      for (final entry in talker.history) entry.generateTextMessage(),
    ];
    expect(said, isNotEmpty);
    for (final word in ['nobody may read', 'tt9', 'show', 'film', 's1e']) {
      expect(said.where((line) => line.contains(word)), isEmpty, reason: word);
    }
  });

  // Simkl shuts out who sends more, and perhaps the app with them.
  pacedTest(
    'Trakt and Simkl are told one thing a second, whatever has waited',
    (rig) {
      rig.signIn([Tracker.trakt, Tracker.simkl]);
      rig.services.cut.addAll([Asked.trakt, Asked.simkl]);
      for (var number = 1; number <= 4; number++) {
        rig
          ..watched(showOf(), episodeAt(1, number))
          ..wait(const Duration(seconds: 2));
      }
      rig.services
        ..cut.clear()
        ..traktToldAt.clear()
        ..simklToldAt.clear();
      rig
        ..online()
        ..wait(const Duration(minutes: 5));
      expect(rig.services.told, hasLength(8));
      expect(rig.waiting, isEmpty);
      for (final times in [
        rig.services.traktToldAt,
        rig.services.simklToldAt,
      ]) {
        expect(times, hasLength(4));
        for (var i = 1; i < times.length; i++) {
          expect(
            times[i].difference(times[i - 1]),
            greaterThanOrEqualTo(kTrackerBreath),
          );
        }
      }
    },
  );
}
