/// An episode of a later season, at a service that counts otherwise than the
/// source (plan 6E, task 6E-9): Trakt goes by TMDB, which has some series as one
/// season, and Simkl keeps each season of an anime apart.
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show MultimediaItem, kTmdbItemSource;
import 'package:skystream/common/tracking/tracker.dart';
import 'package:skystream/features/accounts/application/tracker_teller.dart'
    show kTrackerBreath;

import 'support/reports_rig.dart';

/// 28 episodes and 10, which Trakt has as 38.
MultimediaItem _twoSeasons({Map<String, String>? ids}) =>
    showOf(episodes: [...seasonOf(1, 1, 28), ...seasonOf(2, 1, 10)], ids: ids);

void main() {
  void oneSeasonAtTrakt(ReportsRig rig) =>
      rig.services.traktSeasons['tt9'] = [38];

  pacedTest('Trakt is asked once more, by the number over all seasons, and '
      'then goes by that', (rig) {
    oneSeasonAtTrakt(rig);
    rig.signIn([Tracker.trakt]);
    rig
      ..watched(_twoSeasons(), episodeAt(2, 1))
      ..wait(kTrackerBreath);
    expect(rig.services.told, ['trakt stop 100 tt9 s1e29']);
    expect(rig.waiting, isEmpty);
    final [first, second] = rig.services.traktToldAt;
    expect(second.difference(first), greaterThanOrEqualTo(kTrackerBreath));

    rig
      ..wait(const Duration(minutes: 1))
      ..started(_twoSeasons(), episodeAt(2, 2), 0.2);
    expect(rig.services.on, 'tt9 s1e30');
    expect(rig.services.traktToldAt, hasLength(3), reason: 'asked at once');
  });

  reportsTest('a season that Trakt has goes there as it is', (rig) {
    rig.services.traktSeasons['tt9'] = [28, 10];
    rig.signIn([Tracker.trakt]);
    rig.watched(_twoSeasons(), episodeAt(2, 1));
    expect(rig.services.told, ['trakt stop 100 tt9 s2e1']);
  });

  reportsTest('one that has come to Trakt since is found by its own number '
      'again', (rig) {
    oneSeasonAtTrakt(rig);
    rig.signIn([Tracker.trakt]);
    rig
      ..watched(_twoSeasons(), episodeAt(2, 1))
      ..wait(const Duration(minutes: 1));
    rig.services.traktSeasons['tt9'] = [28, 10];
    rig
      ..watched(_twoSeasons(), episodeAt(2, 2))
      ..wait(kTrackerBreath);
    expect(rig.services.told.last, 'trakt stop 100 tt9 s2e2');
  });

  reportsTest('a report that waited over a launch still knows that number', (
    rig,
  ) {
    oneSeasonAtTrakt(rig);
    rig.signIn([Tracker.trakt]);
    rig.services.cut.add(Asked.trakt);
    rig
      ..watched(_twoSeasons(), episodeAt(2, 10))
      ..launch()
      ..signIn([Tracker.trakt]);
    rig.services.cut.clear();
    rig.wait(const Duration(minutes: 5));
    expect(rig.services.told, ['trakt stop 100 tt9 s1e38']);
    expect(rig.waiting, isEmpty);
  });

  reportsTest('nobody guesses where the list has a gap: it waits, as before', (
    rig,
  ) {
    oneSeasonAtTrakt(rig);
    rig.signIn([Tracker.trakt]);
    final show = showOf(
      episodes: [
        ...seasonOf(1, 1, 12),
        ...seasonOf(1, 14, 28),
        episodeAt(2, 1),
      ],
    );
    rig
      ..watched(show, episodeAt(2, 1))
      ..wait(kTrackerBreath);
    expect(rig.services.told, isEmpty);
    expect(rig.waiting, ['watched tt9 s2e1: trakt']);
  });

  reportsTest('the end of a play that was hardly begun is told by the same '
      'number, and its place forgotten', (rig) {
    oneSeasonAtTrakt(rig);
    rig.signIn([Tracker.trakt]);
    rig.tracker.scrobbleStart(_twoSeasons(), episodeAt(2, 1), 0).ignore();
    rig.wait(kTrackerBreath);
    expect(rig.services.on, 'tt9 s1e29');
    rig
      ..stopped(_twoSeasons(), episodeAt(2, 1), 0.003)
      ..wait(const Duration(seconds: 5));
    expect(rig.services.on, isNull);
    expect(rig.services.paused, isEmpty);
  });

  reportsTest('Simkl is told whose the numbers of a later season are', (rig) {
    rig.services.simklSplits.addAll(['tt9', '#9']);
    rig.signIn([Tracker.simkl]);
    rig
      ..watched(_twoSeasons(), episodeAt(1, 3))
      ..watched(_twoSeasons(), episodeAt(2, 1));
    expect(rig.services.told, [
      'simkl watched #9 s1e3',
      'simkl watched tt9 s2e1 by tvdb',
    ]);
    expect(rig.waiting, isEmpty);
  });

  reportsTest("Simkl is told of TMDB's numbers by TMDB's id", (rig) {
    rig.signIn([Tracker.simkl]);
    final show = showOf(
      tmdbId: 5,
      source: kTmdbItemSource,
      episodes: seasonOf(1, 1, 38),
    );
    rig.watched(show, episodeAt(1, 29));
    expect(rig.services.told, ['simkl watched 5 s1e29 by tmdb']);
  });

  reportsTest("a title's own id at Simkl has that title's numbers", (rig) {
    rig.signIn([Tracker.simkl]);
    rig.watched(_twoSeasons(ids: {'simkl': '7'}), episodeAt(2, 1));
    expect(rig.services.told, ['simkl watched #7 s2e1']);
  });

  // The title that is found is the first season's, which they may have finished.
  reportsTest('Simkl hears no start of a later season of an anime, and one of '
      'another series', (rig) {
    rig.services.ids['tt8'] = {'simkl': 8};
    rig.signIn([Tracker.simkl]);
    rig.started(_twoSeasons(), episodeAt(2, 1));
    expect(rig.services.told, isEmpty);
    rig.started(
      showOf(imdbId: 'tt8', url: 'other', episodes: _twoSeasons().episodes),
      episodeAt(2, 1),
    );
    expect(rig.services.told, ['simkl watching #8']);
  });

  // TMDB has 28 episodes and 10 as one season, and Simkl as two titles.
  reportsTest(
    'nor of a later episode of an anime by TMDB, but of its first, and '
    'of any of another series',
    (rig) {
      MultimediaItem show(int tmdbId) => showOf(
        imdbId: null,
        tmdbId: tmdbId,
        source: kTmdbItemSource,
        url: '$tmdbId',
        episodes: seasonOf(1, 1, 38),
      );
      rig.services.ids['tv 5'] = {'simkl': 5, 'mal': '1', 'anilist': '2'};
      rig.services.ids['tv 6'] = {'simkl': 6};
      rig.signIn([Tracker.simkl]);
      rig
        ..started(show(5), episodeAt(1, 29))
        ..started(show(5), episodeAt(1, 1))
        ..started(show(6), episodeAt(1, 29));
      expect(rig.services.told, ['simkl watching #5', 'simkl watching #6']);
    },
  );

  for (final source in [null, kTmdbItemSource]) {
    reportsTest(
      'nor one by TMDB alone, nor while nobody knows whether it is one '
      '(${source ?? 'any source'})',
      (rig) {
        final show = showOf(
          imdbId: null,
          tmdbId: 5,
          source: source,
          episodes: _twoSeasons().episodes,
        );
        rig.services.ids['tv 5'] = {'simkl': 5, 'mal': '1', 'anilist': '2'};
        rig.signIn([Tracker.simkl]);
        rig.started(show, episodeAt(2, 1));
        expect(rig.services.asked, contains(Asked.lookup));
        expect(rig.services.told, isEmpty);

        final other = showOf(
          imdbId: null,
          tmdbId: 6,
          source: source,
          url: 'other',
          episodes: _twoSeasons().episodes,
        );
        rig.services.ids['tv 6'] = {'simkl': 6};
        rig.services.down.add(Asked.lookup);
        rig
          ..started(other, episodeAt(2, 1))
          ..started(other, episodeAt(2, 1));
        expect(rig.services.told, isEmpty);

        rig.services.down.clear();
        rig
          ..wait(const Duration(minutes: 5))
          ..started(other, episodeAt(2, 1));
        expect(rig.services.told, ['simkl watching #6']);
      },
    );
  }
}
