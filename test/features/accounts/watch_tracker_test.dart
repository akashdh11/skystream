/// What the player says of a play right now (Ruling 6E-R16): told once, to whom
/// it may concern, and never kept. And what it asks: where other devices stopped
/// (Ruling 6E-R19).
library;

import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart'
    show MultimediaContentType, MultimediaItem, kTmdbItemSource;
import 'package:skystream/common/tracking/sync_progress_item.dart';
import 'package:skystream/common/tracking/tracker.dart';

import 'support/anime_lists_stand_in.dart' hide HeldCall;
import 'support/reports_rig.dart';

void main() {
  reportsTest('a start and a pause are told once, and a lost one is lost', (
    rig,
  ) {
    rig.signIn([Tracker.trakt, Tracker.simkl]);
    rig
      ..started(showOf(), episodeAt(1, 4), 0.1)
      ..done(rig.tracker.scrobblePause(showOf(), episodeAt(1, 4), 0.255));
    // Simkl has no word for a pause.
    expect(rig.services.told, [
      'trakt start 10 tt9 s1e4',
      'simkl watching #9',
      'trakt pause 26 tt9 s1e4',
    ]);

    rig.services
      ..told.clear()
      ..down.addAll([Asked.trakt, Asked.simkl]);
    rig.started(showOf(), episodeAt(1, 5));
    rig.services.down.clear();
    rig
      ..online()
      ..wait(const Duration(hours: 3));
    expect(rig.services.told, isEmpty);
    expect(rig.waiting, isEmpty);
    expect(rig.writes, 0);
  });

  // The app may end right after the last word (`PlayerSession.endWithApp`).
  reportsTest('it is settled once each end is on the disk, sent or not', (rig) {
    rig.signIn([Tracker.trakt]);
    rig.services.down.add(Asked.trakt);
    final held = rig.diskHeld = Completer<void>();
    unawaited(
      rig.tracker.markWatched(showOf(), episodeAt(1, 4), sessionKey: 'a'),
    );
    unawaited(
      rig.tracker.scrobbleStop(showOf(), episodeAt(1, 5), 0.4, sessionKey: 'b'),
    );
    var isSettled = false;
    unawaited(rig.tracker.settled().then((_) => isSettled = true));
    rig.settle();
    expect(isSettled, isFalse);
    held.complete();
    rig.settle();
    expect(isSettled, isTrue);
    expect(rig.disk, allOf(contains('markWatched'), contains('scrobbleStop')));
  });

  // It would count one that was opened for a minute as watched.
  reportsTest('Simkl hears of a film once it was watched, not at its start', (
    rig,
  ) {
    rig.signIn([Tracker.simkl]);
    rig.started(filmOf(), null);
    expect(rig.services.count(Asked.simkl), 0);
    rig.watched(filmOf(), null);
    expect(rig.services.told, hasLength(1));
    expect(rig.services.told.single, startsWith('simkl watched '));
  });

  reportsTest(
    'TMDB hears of what was watched to its end, and of nothing else',
    (rig) {
      final film = filmOf();
      rig
        ..started(film, null)
        ..done(rig.tracker.scrobblePause(film, null, 0.5))
        ..done(rig.tracker.scrobbleStop(film, null, 0.6, sessionKey: 'one'));
      expect(rig.toldTmdb, isEmpty);
      // A series whose extension calls it a film.
      rig.watched(film, episodeAt(1, 4));
      expect(rig.toldTmdb, isEmpty);
      rig.watched(film, null);
      expect(rig.toldTmdb, [film]);
    },
  );

  reportsTest('nobody is asked who has nobody signed in, or an ended sign-in', (
    rig,
  ) {
    rig.sessions[Tracker.trakt]!.account = TrackerAccount.ended;
    rig.started(showOf(), episodeAt(1, 4));
    expect(rig.services.asked, isEmpty);
  });

  // After an update from v2, and for good where the device's store refuses every
  // question: the ids of a title are looked up at Simkl, which needs no sign-in.
  reportsTest(
    'Simkl is asked for no ids while nobody is known to be signed in',
    (rig) {
      for (final session in rig.sessions.values) {
        session.account = TrackerAccount.unknown;
      }
      rig
        ..started(filmOf(), null)
        ..started(showOf(), episodeAt(1, 4))
        ..watched(showOf(), episodeAt(1, 4));
      expect(rig.services.asked, isEmpty);
      for (final session in rig.sessions.values) {
        expect(session.looks, isNotEmpty);
        expect(session.looks, everyElement(isFalse), reason: 'nobody pressed');
      }

      // A look that finds somebody is all it takes.
      rig.sessions[Tracker.aniList]!.found = TrackerAccount.connected;
      rig.services.lists.add((aniList: 2, mal: 1), episodes: 25);
      rig.started(showOf(), episodeAt(1, 5));
      expect(rig.services.count(Asked.lookup), greaterThan(0));
      expect(rig.services.count(Asked.aniList), greaterThan(0));
    },
  );

  reportsTest('Simkl is asked for no ids for somebody who signed out while a '
      'start waited for its turn', (rig) {
    rig.signIn([Tracker.aniList]);
    rig.services.lists.add((aniList: 2, mal: 1), episodes: 25);
    final held = rig.services.hold(Asked.aniList);
    rig.tracker.scrobbleStart(showOf(), episodeAt(1, 4), 0).ignore();
    rig.settle();
    expect(held.hasArrived, isTrue);
    final lookups = rig.services.count(Asked.lookup);

    final other = showOf(imdbId: 'tt8', url: 'other');
    rig.tracker.scrobbleStart(other, episodeAt(1, 1), 0).ignore();
    rig
      ..settle()
      ..sessions[Tracker.aniList]!.signOut().ignore();
    held.letGo();
    rig.settle();
    expect(rig.services.count(Asked.lookup), lookups);
  });

  reportsTest('one that hangs holds up none of the others', (rig) {
    rig.signIn([Tracker.trakt, Tracker.aniList]);
    rig.services.lists.add((aniList: 2, mal: 1), episodes: 25);
    final held = rig.services.hold(Asked.trakt);
    rig.tracker.scrobbleStart(showOf(), episodeAt(1, 4), 0).ignore();
    rig.settle();
    expect(held.hasArrived, isTrue);
    expect(rig.services.lists.entriesOf((aniList: 2, mal: 1)).first, (
      Standing.watching,
      0,
    ));
    held.letGo();
    rig.settle();
  });

  // While somebody watches, the next try of a report mustn't be what decides.
  reportsTest('a start goes out although the queue waits for the service', (
    rig,
  ) {
    rig.signIn([Tracker.trakt]);
    rig.services.down.add(Asked.trakt);
    rig.watched(showOf(), episodeAt(1, 4));
    rig.services.down.clear();
    rig.started(showOf(), episodeAt(1, 5));
    expect(rig.services.told, ['trakt start 1 tt9 s1e5']);
  });

  // AnimeSkip knows titles by AniList's id alone, and has nothing to do with a
  // sign-in there.
  group("AniList's id", () {
    MultimediaItem title() => MultimediaItem(
      title: 'Frieren',
      url: 'tmdb:tv:209867',
      posterUrl: '',
      contentType: MultimediaContentType.series,
      tmdbId: 209867,
      source: kTmdbItemSource,
    );

    reportsTest('is looked up without an account, and only for an episode that '
        'it names', (rig) {
      rig.services.ids['tv 209867'] = {
        'simkl': 77,
        'mal': 52991,
        'anilist': 154587,
      };
      String? of(int season) =>
          rig.done(rig.tracker.lookUpAniListId(title(), episodeAt(season, 4)));
      expect(of(1), '154587');
      final asked = rig.services.asked.length;
      expect(rig.services.asked, everyElement(Asked.lookup));
      expect(of(2), isNull, reason: "it is the first season's");
      expect(of(1), '154587');
      expect(rig.services.asked, hasLength(asked), reason: 'it is kept');
      expect(rig.services.told, isEmpty);
      expect(rig.writes, 0);
    });

    reportsTest(
      'is none where Simkl knows none, and where it gives no answer',
      (rig) {
        String? of(MultimediaItem item) =>
            rig.done(rig.tracker.lookUpAniListId(item, episodeAt(1, 4)));
        expect(of(title()), isNull);
        rig.services.down.add(Asked.lookup);
        expect(of(title()), isNull);
      },
    );

    // What IntroDB has found for the episode waits with it.
    reportsTest('is given up after 15 seconds, and there once Simkl has '
        'answered after all', (rig) {
      rig.services.ids['tv 209867'] = {'simkl': 77, 'anilist': 154587};
      final held = rig.services.hold(Asked.lookup);
      Future<String?> look() =>
          rig.tracker.lookUpAniListId(title(), episodeAt(1, 4));
      var isOver = false;
      String? id;
      look().then<void>((it) {
        id = it;
        isOver = true;
      }).ignore();
      rig.wait(const Duration(milliseconds: 14999));
      expect(held.hasArrived, isTrue);
      expect(isOver, isFalse);
      rig.wait(const Duration(milliseconds: 1));
      expect(isOver, isTrue);
      expect(id, isNull);
      held.letGo();
      rig.settle();
      final asked = rig.services.asked.length;
      expect(rig.done(look()), '154587');
      expect(rig.services.asked, hasLength(asked), reason: 'it was kept');
    });
  });

  group('the places of other devices', () {
    final at = rigStart.subtract(const Duration(days: 1));
    DateTime minutes(int after) => at.add(Duration(minutes: after));

    /// Each place as `film 11 40.0`, `series 12 s1e3 20.0`.
    List<String> placesOf(List<SyncProgressItem> items) => [
      for (final item in items)
        [
          item.type == MultimediaContentType.movie ? 'film' : 'series',
          item.tmdbId,
          if (item.season != null) 's${item.season}e${item.episode}',
          item.progressPercentage,
        ].join(' '),
    ];

    reportsTest('are every film and every episode once, the newest first, '
        'whatever this device has watched', (rig) {
      rig
        ..signIn([Tracker.trakt])
        ..stopped(filmOf(), null, 0.3);
      rig.services.paused
        ..clear()
        ..addAll([
          pausedFilm(11, 10, minutes(1)),
          pausedEpisode(12, 1, 3, 20, minutes(2)),
          pausedFilm(9, 55, minutes(3)),
          pausedEpisode(12, 1, 4, 60, minutes(4)),
          pausedFilm(11, 40, minutes(5)),
          pausedEpisode(12, 1, 3, 15, minutes(0)),
        ]);
      final writes = rig.writes;
      final places = rig.done(rig.tracker.progress());
      expect(placesOf(places), [
        'film 11 40.0',
        'series 12 s1e4 60.0',
        'film 9 55.0',
        'series 12 s1e3 20.0',
      ]);
      final (film, episode) = (places.first, places[1]);
      expect((film.title, film.imdbId), ('Film 11', 'tt11'));
      expect(film.pausedAt, minutes(5));
      expect((episode.title, episode.imdbId), ('Series 12', 'tt12'));
      expect(rig.writes, writes, reason: 'it only tells');

      // Asked anew each time.
      rig.services.paused.clear();
      expect(rig.done(rig.tracker.progress()), isEmpty);
    });

    reportsTest('are none where nobody is signed in at Trakt', (rig) {
      rig.signIn([Tracker.simkl, Tracker.aniList]);
      expect(rig.done(rig.tracker.progress()), isEmpty);
      rig.sessions[Tracker.trakt]!.account = TrackerAccount.ended;
      expect(rig.done(rig.tracker.progress()), isEmpty);
      expect(rig.services.asked, isEmpty);
    });

    // A late one is offered while the film plays, but not for ever.
    reportsTest('are given up after ten seconds', (rig) {
      rig.signIn([Tracker.trakt]);
      rig.services.paused.add(pausedFilm(11, 40, at));
      final held = rig.services.hold(Asked.places);
      List<SyncProgressItem>? places;
      rig.tracker.progress().then<void>((it) => places = it).ignore();
      rig.wait(const Duration(milliseconds: 9999));
      expect(held.hasArrived, isTrue);
      expect(places, isNull);
      rig.wait(const Duration(milliseconds: 1));
      expect(places, isEmpty);
      held.letGo();
      rig.settle();
      expect(places, isEmpty);
    });

    reportsTest('wait for no report that is on its way', (rig) {
      rig.signIn([Tracker.trakt]);
      rig.services.paused.add(pausedFilm(11, 40, at));
      final held = rig.services.hold(Asked.trakt);
      rig.watched(showOf(), episodeAt(1, 4));
      expect(held.hasArrived, isTrue);
      expect(rig.done(rig.tracker.progress()), hasLength(1));
      held.letGo();
      rig.settle();
      expect(rig.waiting, isEmpty);
    });

    reportsTest('are none when Trakt fails, and that puts no report off', (
      rig,
    ) {
      rig.signIn([Tracker.trakt]);
      rig.services.reply(Asked.places, status: 503);
      expect(rig.done(rig.tracker.progress()), isEmpty);
      rig.services.reply(Asked.places, status: 200, body: {'no': 'list'});
      expect(rig.done(rig.tracker.progress()), isEmpty);
      rig.watched(showOf(), episodeAt(1, 4));
      expect(rig.services.told, ['trakt stop 100 tt9 s1e4']);
    });

    reportsTest("aren't asked for while Trakt has too much of us", (rig) {
      rig.signIn([Tracker.trakt]);
      rig.services.reply(
        Asked.places,
        status: 429,
        headers: {
          'retry-after': ['60'],
        },
      );
      expect(rig.done(rig.tracker.progress()), isEmpty);
      expect(rig.done(rig.tracker.progress()), isEmpty);
      expect(rig.services.count(Asked.places), 1);
      rig.watched(showOf(), episodeAt(1, 4));
      expect(rig.services.told, isEmpty);
      rig.wait(const Duration(seconds: 61));
      expect(rig.services.told, ['trakt stop 100 tt9 s1e4']);
      expect(rig.done(rig.tracker.progress()), isEmpty);
      expect(rig.services.count(Asked.places), 2);
    });
  });
}
